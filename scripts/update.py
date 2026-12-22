#!/usr/bin/env python3
# Copyright 2026 Wiktor Ciurej
# Distributed under the terms of the GNU General Public License v2
"""Bump the overlay's packages to their latest upstream release.

Reads scripts/update.toml and checks every package listed there. For each one
it compares the latest upstream version with the newest ebuild, and, when
upstream is newer:

- copies the newest ebuild to the new version (or a -rN revision when only
  the pool file name changed), rewriting the configured ebuild variables;
- downloads the file, checks it against the size and checksum from the
  repository index and writes the Manifest (BLAKE2B + SHA512);
- removes ebuilds beyond the configured number of versions to keep.

A new version whose Depends or Recommends differ from the reviewed ones in
the configuration is not bumped: it is reported for review instead.

No Gentoo tools are needed. The results go to a JSON file (--results), one
entry per package, and a summary to $GITHUB_OUTPUT when that is set.
The exit status is 1 when any package failed, 0 otherwise.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
import time
import tomllib
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

USER_AGENT = "zyklotron-overlay-updater"
GENTOO_PV = re.compile(r"^[0-9]+(\.[0-9]+)*[a-z]?((_(alpha|beta|pre|rc|p)[0-9]*)*)$")


# --- version handling ------------------------------------------------------


def _dpkg_order(c: str) -> int:
    if c == "~":
        return -1
    if c.isdigit():
        return 0
    if c.isalpha():
        return ord(c)
    return ord(c) + 256


def _dpkg_verrevcmp(a: str, b: str) -> int:
    """dpkg's comparison of an upstream version or a revision."""
    i = j = 0
    while i < len(a) or j < len(b):
        first_diff = 0
        while (i < len(a) and not a[i].isdigit()) or (j < len(b) and not b[j].isdigit()):
            ac = _dpkg_order(a[i]) if i < len(a) and not a[i].isdigit() else 0
            bc = _dpkg_order(b[j]) if j < len(b) and not b[j].isdigit() else 0
            if ac != bc:
                return ac - bc
            i += 1
            j += 1
        while i < len(a) and a[i] == "0":
            i += 1
        while j < len(b) and b[j] == "0":
            j += 1
        while i < len(a) and a[i].isdigit() and j < len(b) and b[j].isdigit():
            if not first_diff:
                first_diff = ord(a[i]) - ord(b[j])
            i += 1
            j += 1
        if i < len(a) and a[i].isdigit():
            return 1
        if j < len(b) and b[j].isdigit():
            return -1
        if first_diff:
            return first_diff
    return 0


def _split_debian(v: str) -> tuple[int, str, str]:
    epoch, _, rest = v.rpartition(":") if ":" in v else ("0", "", v)
    upstream, _, revision = rest.rpartition("-") if "-" in rest else (rest, "", "")
    return int(epoch or 0), upstream, revision


def debian_cmp(a: str, b: str) -> int:
    ea, ua, ra = _split_debian(a)
    eb, ub, rb = _split_debian(b)
    if ea != eb:
        return ea - eb
    return _dpkg_verrevcmp(ua, ub) or _dpkg_verrevcmp(ra, rb)


def gentoo_key(pv: str) -> tuple:
    """Sort key for the plain versions this overlay uses (1.2.3, 1.2.3a)."""
    m = re.fullmatch(r"([0-9]+(?:\.[0-9]+)*)([a-z]?)(.*)", pv)
    if not m:
        raise ValueError(f"cannot compare version {pv!r}")
    return tuple(int(x) for x in m.group(1).split(".")), m.group(2), m.group(3)


def split_pvr(pvr: str) -> tuple[str, int]:
    m = re.fullmatch(r"(.+?)(?:-r([0-9]+))?", pvr)
    assert m
    return m.group(1), int(m.group(2) or 0)


# --- APT -------------------------------------------------------------------


def fetch(url: str, dest: Path, attempts: int = 3) -> None:
    for attempt in range(1, attempts + 1):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=60) as r, open(dest, "wb") as f:
                shutil.copyfileobj(r, f, 1 << 20)
            return
        except OSError:
            if attempt == attempts:
                raise
            time.sleep(5 * attempt)


def parse_packages(text: str) -> list[dict[str, str]]:
    stanzas, cur, key = [], {}, None
    for line in text.splitlines():
        if not line.strip():
            if cur:
                stanzas.append(cur)
            cur, key = {}, None
        elif line[0] in " \t" and key:
            cur[key] += "\n" + line.strip()
        else:
            key, _, value = line.partition(":")
            cur[key] = value.strip()
    if cur:
        stanzas.append(cur)
    return stanzas


def normalize_relations(s: str) -> str:
    return re.sub(r"\s+", " ", s).strip()


# --- overlay ---------------------------------------------------------------


@dataclass
class Result:
    package: str
    status: str  # up-to-date, updated, review, older, error
    current: str = ""
    upstream: str = ""
    new: str = ""
    message: str = ""
    review: dict = field(default_factory=dict)
    issue_title: str = ""
    issue_body: str = ""


def ebuilds(pkgdir: Path, pn: str) -> list[tuple[str, Path]]:
    """(PVR, path) of every ebuild, oldest first."""
    found = []
    for path in pkgdir.glob(f"{pn}-*.ebuild"):
        pvr = path.name[len(pn) + 1 : -len(".ebuild")]
        found.append((pvr, path))

    def key(item):
        pv, rev = split_pvr(item[0])
        return gentoo_key(pv), rev

    return sorted(found, key=key)


def read_var(text: str, name: str) -> str | None:
    m = re.search(rf'^{re.escape(name)}="([^"]*)"$', text, re.M)
    return m.group(1) if m else None


def update_apt(cpn: str, cfg: dict, root: Path, tmp: Path) -> Result:
    category, pn = cpn.split("/")
    pkgdir = root / category / pn
    res = Result(cpn, "error")

    current = ebuilds(pkgdir, pn)
    if not current:
        res.message = f"no ebuild in {pkgdir}"
        return res
    cur_pvr, cur_path = current[-1]
    cur_pv, cur_rev = split_pvr(cur_pvr)
    res.current = cur_pvr
    cur_text = cur_path.read_text()

    repo = cfg["repo"].rstrip("/")
    arch = cfg.get("arch", "amd64")
    index_url = f"{repo}/dists/{cfg['suite']}/{cfg.get('component', 'main')}/binary-{arch}/Packages"
    index = tmp / "Packages"
    fetch(index_url, index)
    stanzas = [
        s
        for s in parse_packages(index.read_text(errors="replace"))
        if s.get("Package") == cfg["package"] and s.get("Architecture") in (arch, "all")
    ]
    if not stanzas:
        res.message = f"{cfg['package']} not found in {index_url}"
        return res
    latest = stanzas[0]
    for s in stanzas[1:]:
        if debian_cmp(s["Version"], latest["Version"]) > 0:
            latest = s

    epoch, upstream, revision = _split_debian(latest["Version"])
    if revision:
        res.message = f"Debian revisions are not handled: {latest['Version']}"
        return res
    new_pv = upstream
    res.upstream = new_pv
    if not GENTOO_PV.match(new_pv):
        res.message = f"{new_pv!r} is not a valid Gentoo version"
        return res

    filename = latest["Filename"]
    new_vars = {}
    for var, pattern in cfg.get("filename-vars", {}).items():
        m = re.search(pattern, filename)
        if not m:
            res.message = f"{filename} does not match {var} = {pattern!r}"
            return res
        new_vars[var] = m.group(1)
        if read_var(cur_text, var) is None:
            res.message = f'{cur_path.name} has no {var}="..." line'
            return res

    cmp = (gentoo_key(new_pv) > gentoo_key(cur_pv)) - (gentoo_key(new_pv) < gentoo_key(cur_pv))
    if cmp < 0:
        res.status = "older"
        res.message = f"upstream {new_pv} is older than {cur_pv}"
        return res
    if cmp == 0:
        if all(read_var(cur_text, v) == val for v, val in new_vars.items()):
            res.status = "up-to-date"
            return res
        new_pvr = f"{new_pv}-r{cur_rev + 1}"
    else:
        new_pvr = new_pv

    reviewed = cfg.get("reviewed", {})
    changes = {}
    for key, deb_field in (("depends", "Depends"), ("recommends", "Recommends")):
        old = normalize_relations(reviewed.get(key, ""))
        new = normalize_relations(latest.get(deb_field, ""))
        if old != new:
            changes[key] = {"reviewed": old, "upstream": new}
    if changes:
        res.status = "review"
        res.new = new_pvr
        res.review = changes
        res.message = f"{latest['Version']} changes {' and '.join(changes)}"
        res.issue_title = f"{cpn}: review {new_pv} before updating"
        body = [
            f"The upstream .deb of {cpn} {latest['Version']} changes its dependencies,",
            "so scripts/update.py did not bump the package.",
            "",
        ]
        for key, change in changes.items():
            for label in ("reviewed", "upstream"):
                items = change[label].split(", ") if change[label] else ["(none)"]
                body += [f"**{key}, {label}:**", "", "```", *items, "```", ""]
        body += [
            "Check the ebuild against the new dependencies, then copy them into the",
            f"`reviewed` table of {cpn} in `scripts/update.toml`. The next run bumps the package.",
        ]
        res.issue_body = "\n".join(body) + "\n"
        return res

    new_p = f"{pn}-{new_pv}"
    distfile = cfg.get("distfile", "{P}.deb").format(PN=pn, PV=new_pv, P=new_p)
    deb = tmp / distfile
    fetch(f"{repo}/{filename}", deb)

    size = deb.stat().st_size
    if str(size) != latest.get("Size"):
        res.message = f"size {size} does not match the index ({latest.get('Size')})"
        return res
    sums = {}
    for algo in ("sha512", "sha256", "blake2b"):
        h = hashlib.new(algo)
        with open(deb, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
        sums[algo] = h.hexdigest()
    for algo, deb_field in (("sha512", "SHA512"), ("sha256", "SHA256")):
        if deb_field in latest:
            if latest[deb_field] != sums[algo]:
                res.message = f"{deb_field} does not match the index"
                return res
            break
    else:
        res.message = "the index has neither SHA512 nor SHA256"
        return res

    new_text = cur_text
    for var, val in new_vars.items():
        new_text, n = re.subn(rf'^{re.escape(var)}="[^"]*"$', f'{var}="{val}"', new_text, flags=re.M)
        if n != 1:
            res.message = f"{var} appears {n} times in {cur_path.name}"
            return res
    (pkgdir / f"{pn}-{new_pvr}.ebuild").write_text(new_text)

    # Keep the newest `keep` ebuilds and their Manifest lines.
    keep = int(cfg.get("keep", 1))
    remaining = ebuilds(pkgdir, pn)
    for _, path in remaining[:-keep]:
        path.unlink()
    remaining = remaining[-keep:]
    wanted = {
        cfg.get("distfile", "{P}.deb").format(PN=pn, PV=split_pvr(pvr)[0], P=f"{pn}-{split_pvr(pvr)[0]}")
        for pvr, _ in remaining
    }
    manifest = pkgdir / "Manifest"
    lines = {}
    if manifest.exists():
        for line in manifest.read_text().splitlines():
            parts = line.split()
            if len(parts) > 1 and parts[0] == "DIST" and parts[1] in wanted:
                lines[parts[1]] = line
    lines[distfile] = f"DIST {distfile} {size} BLAKE2B {sums['blake2b']} SHA512 {sums['sha512']}"
    manifest.write_text("".join(lines[k] + "\n" for k in sorted(lines)))

    res.status = "updated"
    res.new = new_pvr
    return res


SOURCES = {"apt": update_apt}


def main() -> int:
    here = Path(__file__).resolve().parent
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--config", type=Path, default=here / "update.toml")
    ap.add_argument("--root", type=Path, default=here.parent, help="overlay root")
    ap.add_argument("--results", type=Path, help="write the results as JSON here")
    ap.add_argument("packages", nargs="*", help="only these packages (category/name)")
    args = ap.parse_args()

    config = tomllib.loads(args.config.read_text())
    selected = [
        (f"{cat}/{pn}", cfg)
        for cat, pkgs in config.items()
        for pn, cfg in pkgs.items()
        if not args.packages or f"{cat}/{pn}" in args.packages
    ]
    unknown = set(args.packages) - {cpn for cpn, _ in selected}
    if unknown:
        print(f"error: not in {args.config}: {', '.join(sorted(unknown))}", file=sys.stderr)
        return 1

    results = []
    for cpn, cfg in selected:
        with tempfile.TemporaryDirectory() as tmp:
            try:
                source = SOURCES[cfg["source"]]
                res = source(cpn, cfg, args.root, Path(tmp))
            except Exception as e:  # report and go on with the next package
                res = Result(cpn, "error", message=f"{type(e).__name__}: {e}")
        results.append(res)
        detail = f" -> {res.new}" if res.new else ""
        note = f": {res.message}" if res.message else ""
        print(f"{cpn}: {res.status} ({res.current or '?'}, upstream {res.upstream or '?'}){detail}{note}")

    data = [r.__dict__ for r in results]
    if args.results:
        args.results.write_text(json.dumps(data, indent=2) + "\n")
    if out := os.environ.get("GITHUB_OUTPUT"):
        with open(out, "a") as f:
            for status in ("updated", "review", "error"):
                f.write(f"{status}={str(any(r.status == status for r in results)).lower()}\n")

    return 1 if any(r.status == "error" for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
