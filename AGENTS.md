# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this is

A personal Gentoo ebuild repository (overlay), repo name `zyklotron`
(`profiles/repo_name`), master repository `gentoo`. Ebuilds live in
`<category>/<package>/`. See [README.md](README.md) for the package list.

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
  just to get EAPI 9. `media-gfx/anycubic-slicer-next` stays on 8 until
  `xdg`/`xdg-utils` (and `unpacker`, `wrapper`) support 9; check with
  `grep @SUPPORTED_EAPIS /var/db/repos/gentoo/eclass/{xdg,xdg-utils,unpacker,wrapper}.eclass`.
- Copyright header: `# Copyright <year> Wiktor Ciurej` and
  `# Distributed under the terms of the GNU General Public License v2`.
- Every package has a `metadata.xml` with the maintainer and, where possible,
  an `<upstream>` remote-id.
- Binary repackages install into `/opt/<PN>`, set `QA_PREBUILT`, and use
  `RESTRICT="bindist mirror strip"` when the license requires it. Bundled
  private libraries stay under `/opt/<PN>/lib` and are found through
  `RUNPATH` (set with `patchelf`), never installed to `/usr/lib`.
- Thin manifests (`metadata/layout.conf`): `Manifest` only has `DIST`
  lines, with BLAKE2B and SHA512.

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

## media-gfx/anycubic-slicer-next

- Source: Anycubic's APT repository for Ubuntu 24.04,
  `https://cdn-universe-slicer.anycubic.com/prod`, suite `noble`,
  component `main`, package `anycubicslicernext`.
- The `.deb` file name carries a build timestamp; the ebuild keeps it in
  `MY_BUILD`. Anycubic only keeps the latest build in the pool, so the
  overlay only carries the latest version.
- Updates are automated: `.github/workflows/update.yml` runs
  `scripts/update-anycubic-slicer-next.sh` daily and pushes the bump. To
  change how the ebuild is built, edit the latest ebuild in place; the
  script copies it for the next version and only rewrites `MY_BUILD`.
- The binary cannot be run without `net-libs/webkit-gtk:4.1`; say so when a
  change was only checked with the smoke test.
