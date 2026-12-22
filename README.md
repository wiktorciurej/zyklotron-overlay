# zyklotron-overlay

[![CI](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml)

A personal [Gentoo](https://www.gentoo.org/) ebuild repository with packages
that are not in the main tree.

## Packages

| Package | Description | Updates |
| --- | --- | --- |
| [`app-misc/claude-desktop-bin`](app-misc/claude-desktop-bin) | Claude Desktop, Anthropic's app with Chat, Cowork and Claude Code, repackaged from the official `.deb` | automatic, checked daily |
| [`media-gfx/anycubic-slicer-next`](media-gfx/anycubic-slicer-next) | Anycubic Slicer Next, Anycubic's OrcaSlicer-based slicer, repackaged from the official Ubuntu `.deb` | automatic, checked daily |

Each package directory has a `README.md` with installation notes; follow
the link in the table.

## Installation

With [`eselect repository`](https://wiki.gentoo.org/wiki/Eselect/Repository):

```sh
eselect repository add zyklotron git https://github.com/wiktorciurej/zyklotron-overlay.git
emaint sync -r zyklotron
```

Or by hand, in `/etc/portage/repos.conf/zyklotron.conf`:

```ini
[zyklotron]
location = /var/db/repos/zyklotron
sync-type = git
sync-uri = https://github.com/wiktorciurej/zyklotron-overlay.git
auto-sync = yes
```

## Development

### Automatic updates

[`update.yml`](.github/workflows/update.yml) runs every day (and from the
*Actions* tab, *Run workflow*). It calls [`scripts/update.py`](scripts/update.py),
which checks every package listed in [`scripts/update.toml`](scripts/update.toml):

1. it reads the upstream repository index and compares the latest version
   with the newest ebuild;
2. for a new version it copies the newest ebuild to the new version number
   (a `-rN` revision when only the pool file name changed), downloads the
   file, checks it against the size and checksum in the index and writes
   the `Manifest`; older ebuilds beyond the package's `keep` are removed;
3. if the new `.deb` changes its `Depends` or `Recommends`, it does not bump
   the package: the workflow opens an issue with the difference instead.

Then the workflow runs `pkgcheck` and the smoke test, commits each updated
package on its own and pushes to `master`. A package that fails to update
does not stop the others; the run is marked as failed at the end.

To add a package, give it a table in `scripts/update.toml` (the keys are
described at the top of the file), with the current `Depends` and
`Recommends` under `reviewed`. Only APT repositories are supported so far;
another kind of source is a new function in `update.py`, not a new script.

To check for updates locally, from the repository root (it changes the
working tree like the workflow, without committing):

```sh
scripts/update.py
```

### Tests


Every push and pull request runs [`ci.yml`](.github/workflows/ci.yml):
`pkgcheck` and [`scripts/smoke-test.sh`](scripts/smoke-test.sh), which runs
`ebuild … install` for every ebuild. To run the smoke test locally:

```sh
podman run --rm -v /var/db/repos/gentoo:/var/db/repos/gentoo:ro -v "$PWD:/overlay:ro" \
  docker.io/gentoo/stage3 bash /overlay/scripts/smoke-test.sh
```

## License

Ebuilds and scripts are distributed under the terms of the
[GNU General Public License v2](LICENSE).
The packaged software keeps its own licenses.
