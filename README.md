# zyklotron-overlay

[![CI](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml)

A personal [Gentoo](https://www.gentoo.org/) ebuild repository with packages
that are not in the main tree.

## Packages

| Package | Description | Updates |
| --- | --- | --- |
| [`app-misc/claude-desktop-bin`](app-misc/claude-desktop-bin) | Claude Desktop, Anthropic's app with Chat, Cowork and Claude Code, repackaged from the official `.deb` | manual |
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

Packages that track upstream releases automatically have their own update
workflow in [`.github/workflows`](.github/workflows) and script in
[`scripts`](scripts), described in the package's `README.md`.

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
