# zyklotron-overlay

[![CI](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml/badge.svg)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/ci.yml)
[![Update Anycubic Slicer Next](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml/badge.svg)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml)

A personal [Gentoo](https://www.gentoo.org/) ebuild repository with packages
that are not in the main tree.

## Packages

| Package | Description | Updates |
| --- | --- | --- |
| [`media-gfx/anycubic-slicer-next`](media-gfx/anycubic-slicer-next) | [Anycubic Slicer Next](https://wiki.anycubic.com/en/software-and-app/anycubic-slicer-next-linux), Anycubic's OrcaSlicer-based slicer, repackaged from the official Ubuntu `.deb` | automatic, checked daily |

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

## Anycubic Slicer Next

Upstream only supports Ubuntu 24.04 through its APT repository. The ebuild
takes the `.deb` from that repository and installs it into
`/opt/anycubic-slicer-next`. The bundled private libraries (cloud, MQTT,
SSDP) stay there and are found via `RUNPATH`, so they do not end up in
`/usr/lib`. Everything else comes from Gentoo packages, most notably
`net-libs/webkit-gtk:4.1`.

```sh
echo "media-gfx/anycubic-slicer-next ~amd64" >> /etc/portage/package.accept_keywords/anycubic
echo "media-gfx/anycubic-slicer-next all-rights-reserved" >> /etc/portage/package.license/anycubic
emerge --ask media-gfx/anycubic-slicer-next
```

Start it with `AnycubicSlicerNext` (or `anycubic-slicer-next`), or from the
desktop menu.

Notes:

- `amd64` only, because upstream only ships amd64.
- The license is AGPL-3 for the slicer plus `all-rights-reserved` for the
  bundled closed Anycubic libraries, so the package is `RESTRICT="bindist mirror"`.
- Anycubic keeps only the latest build on its CDN, so the overlay only
  carries the latest version as well.

### Automatic updates

[`update.yml`](.github/workflows/update.yml) runs every day and calls
[`scripts/update-anycubic-slicer-next.sh`](scripts/update-anycubic-slicer-next.sh),
which:

1. reads the `Packages` index of Anycubic's APT repository,
2. compares the version and build timestamp with the ebuild in the overlay,
3. downloads the new `.deb`, checks it against the SHA512 from the index and
   writes the new ebuild and `Manifest`
   (a rebuild with the same version becomes a `-rN` bump),
4. runs `pkgcheck` and a fetch-and-install test in a `gentoo/stage3`
   container,
5. commits and pushes to `master`.

You can also run it by hand from the *Actions* tab (*Run workflow*) or
locally:

```sh
./scripts/update-anycubic-slicer-next.sh
```

## Development

Every push and pull request runs [`ci.yml`](.github/workflows/ci.yml):
`pkgcheck` and [`scripts/smoke-test.sh`](scripts/smoke-test.sh), which runs
`ebuild … install` for every ebuild. To run the smoke test locally:

```sh
podman run --rm -v /var/db/repos/gentoo:/var/db/repos/gentoo:ro -v "$PWD:/overlay:ro" \
  docker.io/gentoo/stage3 bash /overlay/scripts/smoke-test.sh
```

## License

Ebuilds and scripts are distributed under the terms of the
[GNU General Public License v2](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html).
The packaged software keeps its own licenses.
