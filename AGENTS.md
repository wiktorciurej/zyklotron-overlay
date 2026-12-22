# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this is

A personal Gentoo ebuild repository (overlay), repo name `zyklotron`
(`profiles/repo_name`), master repository `gentoo`. Ebuilds live in
`<category>/<package>/`. See [README.md](README.md) for the package list.

Package-specific documentation lives next to the ebuilds:
`<category>/<package>/README.md` for users and
`<category>/<package>/AGENTS.md` (with a `CLAUDE.md` that imports it) for
whoever maintains the package. Read the package's `AGENTS.md` before changing
it, and put new package-specific knowledge there; this file only holds rules
for the whole repository.

## Workflow

- Trunk-based: commit directly to `master`. A ruleset blocks force pushes and
  deleting `master`, so never rewrite pushed history.
- One logical change per commit. Commit subjects follow Gentoo style:
  - `<category>/<package>: add <version>`, `drop <version>`, `new package, add <version>`
  - `<category>/<package>: treeclean` when removing a package
  - plain imperative sentence for repository-wide changes (CI, README, scripts)
- Do not commit distfiles, build output or `metadata/md5-cache/`.
- Push only when the user asks.

## Ebuild conventions

- Use `EAPI=9` for new ebuilds. Fall back to `EAPI=8` only when an inherited
  eclass does not list 9 in `@SUPPORTED_EAPIS` yet; do not drop an eclass
  just to get EAPI 9.
- Copyright header: `# Copyright <year> Wiktor Ciurej` and
  `# Distributed under the terms of the GNU General Public License v2`.
- Every package has a `metadata.xml` with the maintainer and, where possible,
  an `<upstream>` remote-id.
- Binary repackages install into `/opt/<PN>`, set `QA_PREBUILT`, and use
  `RESTRICT="bindist mirror strip"` when the license requires it. Bundled
  private libraries stay under `/opt/<PN>/lib` and are found through
  `RUNPATH` (set with `patchelf`), never installed to `/usr/lib`.
- Besides ebuilds, `Manifest`, `metadata.xml` and `files/`, a package
  directory may hold `README.md`, `AGENTS.md` and `CLAUDE.md`. PMS allows
  extra files and Portage ignores them; only `::gentoo` forbids them, so drop
  them if a package ever moves to GURU or `::gentoo`. Keep them out of
  `files/`, which ends up in `FILESDIR`. A new package gets a row in the
  README table.
- Do not add top-level directories other than `scripts/` and dot
  directories: pkgcheck treats any other one as an unknown category, and CI
  fails on it.
- Thin manifests (`metadata/layout.conf`): `Manifest` only has `DIST`
  lines, with BLAKE2B and SHA512.

## Automatic updates

- Packages that follow upstream automatically have a table in
  `scripts/update.toml`; `scripts/update.py` and
  `.github/workflows/update.yml` handle all of them. Add a package there
  instead of writing a new update script or workflow. A new kind of
  upstream source is a new function in `update.py`.
- The script copies the newest ebuild, so a change to such a package goes
  into its newest ebuild.
- `reviewed` in `update.toml` holds the `.deb` dependencies the ebuild was
  checked against. Update it only after checking the ebuild's dependencies
  against the new `.deb`.

## Validate before committing

```sh
pkgdev manifest                 # in the package directory, after changing SRC_URI
pkgcheck scan                   # whole repository, must be clean
```

Fetch-and-install smoke test, in a container (no root needed on the host):

```sh
podman run --rm -v /var/db/repos/gentoo:/var/db/repos/gentoo:ro -v "$PWD:/overlay:ro" \
  docker.io/gentoo/stage3 bash /overlay/scripts/smoke-test.sh
```

CI (`.github/workflows/ci.yml`) runs both on every push.
