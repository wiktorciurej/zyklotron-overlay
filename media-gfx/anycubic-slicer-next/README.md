# media-gfx/anycubic-slicer-next

[![Update Anycubic Slicer Next](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml/badge.svg?branch=master)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml)

[Anycubic Slicer Next](https://wiki.anycubic.com/en/software-and-app/anycubic-slicer-next-linux),
Anycubic's OrcaSlicer-based slicer for their FDM printers, repackaged from the
official Ubuntu 24.04 `.deb`.

## Installation

```sh
echo "media-gfx/anycubic-slicer-next ~amd64" >> /etc/portage/package.accept_keywords/anycubic
echo "media-gfx/anycubic-slicer-next all-rights-reserved" >> /etc/portage/package.license/anycubic
emerge --ask media-gfx/anycubic-slicer-next
```

Start it with `AnycubicSlicerNext` (or `anycubic-slicer-next`), or from the
desktop menu. It also registers itself for STL/3MF files and `acnext://`
links from Anycubic's website.

## How it is packaged

Upstream only supports Ubuntu 24.04 through its APT repository. The ebuild
takes the `.deb` from that repository and installs:

- the binary and the bundled private libraries (cloud, MQTT, SSDP) into
  `/opt/anycubic-slicer-next`; the libraries are found via `RUNPATH`, so they
  do not end up in `/usr/lib`;
- the resources into `/usr/share/AnycubicSlicerNext`, because that path is
  hard-coded in the binary.

Everything else comes from Gentoo packages, most notably
`net-libs/webkit-gtk:4.1`.

Notes:

- `amd64` only, because upstream only ships amd64.
- The license is AGPL-3 for the slicer plus `all-rights-reserved` for the
  bundled closed Anycubic libraries, so the package is `RESTRICT="bindist mirror"`.
- Anycubic keeps only the latest build on its CDN, so the overlay only
  carries the latest version as well.
- At start-up it logs `Failed to add custom font "/opt/resources/fonts/..."`.
  This is harmless (it happens on Ubuntu too); system fonts are used instead.
- The launcher sets `WEBKIT_DISABLE_DMABUF_RENDERER=1`, because otherwise
  the login dialog can stay black. Set the variable yourself to override it,
  e.g. `WEBKIT_DISABLE_DMABUF_RENDERER=0 AnycubicSlicerNext`.
- Logs are in `~/.config/AnycubicSlicerNext/log/`.

## Automatic updates

[`update.yml`](../../.github/workflows/update.yml) runs every day and calls
[`scripts/update-anycubic-slicer-next.sh`](../../scripts/update-anycubic-slicer-next.sh),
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
locally, from the repository root:

```sh
./scripts/update-anycubic-slicer-next.sh
```

Maintenance notes for whoever changes the package are in [AGENTS.md](AGENTS.md).
