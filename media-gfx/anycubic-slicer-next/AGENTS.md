# AGENTS.md: media-gfx/anycubic-slicer-next

Maintenance notes for this package, for humans and agents. The
repository-wide rules in [../../AGENTS.md](../../AGENTS.md) apply as well.
User documentation is in [README.md](README.md).

## Source

- Anycubic's APT repository for Ubuntu 24.04:
  `https://cdn-universe-slicer.anycubic.com/prod`, suite `noble`,
  component `main`, package `anycubicslicernext`.
- The `.deb` file name carries a build timestamp; the ebuild keeps it in
  `MY_BUILD`. Anycubic only keeps the latest build in the pool, so the
  overlay only carries the latest version.

## Updates

- `scripts/update.py` bumps it daily (configuration in
  `scripts/update.toml`, `keep = 1`). It copies the latest ebuild for the
  next version and only rewrites `MY_BUILD`, so changes to how the package
  is built belong in the latest ebuild: revbump it (`-rN`) when the
  installed files change.
- When the `.deb` changes `Depends` or `Recommends`, the workflow opens an
  issue instead of bumping. Check the ebuild's `RDEPEND`, then copy the new
  values into the package's `reviewed` table in `scripts/update.toml`.

## EAPI

- Stays on `EAPI=8` until `xdg`, `xdg-utils` and `unpacker` support 9;
  check with
  `grep @SUPPORTED_EAPIS /var/db/repos/gentoo/eclass/{xdg,xdg-utils,unpacker}.eclass`.

## Layout

- The binary hard-codes its resource directory as
  `/usr/share/AnycubicSlicerNext/resources` and exits with code 255 right
  after start-up if it is missing, so resources are installed there and not
  under `/opt`.
- The "Failed to add custom font /opt/resources/fonts/..." warning is
  harmless: the font path is computed as `<bin>/../../resources`, which is
  wrong on Ubuntu too, and the app falls back to system fonts.

## Wrapper

- `/usr/bin/AnycubicSlicerNext` is a shell script written in `src_install`
  (not `make_wrapper`), because it has to set an environment variable.
- It sets `WEBKIT_DISABLE_DMABUF_RENDERER=1` unless the user already set it:
  with WebKitGTK's DMA-BUF renderer the login dialog stays black (seen on
  Intel HD 620, Mesa 26, KDE Wayland). The main window rendered either way.
  If another WebKit rendering problem comes up, try
  `WEBKIT_DISABLE_COMPOSITING_MODE=1` and `GDK_BACKEND=x11` next.

## Testing

- The smoke test does not run the binary. After a change that affects
  start-up, install it and run `AnycubicSlicerNext` from a terminal; the
  logs are in `~/.config/AnycubicSlicerNext/log/`. Say so when a change was
  only checked with the smoke test.
- The app ignores `SIGTERM`; stop a test instance you started with
  `kill -9`.
