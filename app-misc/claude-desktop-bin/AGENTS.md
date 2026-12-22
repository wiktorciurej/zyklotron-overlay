# AGENTS.md: app-misc/claude-desktop-bin

Maintenance notes for this package, for humans and agents. The
repository-wide rules in [../../AGENTS.md](../../AGENTS.md) apply as well.
User documentation, including the table of every change to Anthropic's
package, is in [README.md](README.md): keep that table in sync with the
ebuild.

## Source

- Anthropic's APT repository:
  `https://downloads.claude.ai/claude-desktop/apt/stable`, suite `stable`,
  component `main`, package `claude-desktop`.
- `dists/stable/main/binary-amd64/Packages` lists the versions with MD5,
  SHA1 and SHA256, but no SHA512. Check a new `.deb` against the SHA256
  there before writing the Manifest.
- The pool keeps older versions too, so older ebuilds stay fetchable.

## Updates

- No automatic update workflow yet. To bump, copy the latest ebuild to the
  new version, run `pkgdev manifest` (or write the `DIST` line by hand after
  checking the SHA256) and diff the new `.deb` against the previous one:
  the control file (`Depends`/`Recommends`), `postinst`/`postrm`, the file
  list and the ELF `NEEDED` entries (`readelf -d`).

## EAPI

- Stays on `EAPI=8` until `unpacker`, `xdg`, `pax-utils` and `linux-info`
  support 9; check with
  `grep @SUPPORTED_EAPIS /var/db/repos/gentoo/eclass/{unpacker,xdg,pax-utils,linux-info}.eclass`.

## What to check on each bump

These facts come from `resources/app.asar` (search it with a binary-safe
tool, e.g. Python; `grep` with long context fails on it):

- Cowork's paths are hard-coded: `/usr/bin/qemu-system-x86_64`, firmware
  `/usr/share/OVMF/OVMF_CODE_4M.fd` then `/usr/share/OVMF/OVMF_CODE.fd`
  (`OVMF_VARS` derived by replacing `OVMF_CODE` in the name), virtiofsd
  `/usr/libexec/virtiofsd` then `/usr/bin/virtiofsd`. The bundled virtiofsd
  is used only on Ubuntu 22.04. If these lists change, update the dosyms.
- The support check (`!t.qemuPath||!t.firmwarePath||!t.virtiofsdPath`)
  runs before the KVM and vsock checks, and a missing firmware shows up as
  "Cowork requires QEMU". The log only says `workspace VM not supported
  (status=unsupported)`, with no reason.
- `cowork-linux-helper` starts QEMU with `-netdev user` (hence
  `qemu[slirp]`) and boots the bundled kernel directly (`-kernel`), so
  OVMF is only used for the EFI fallback.
- The postinst also handles `resources/bin/ccd` (link `/usr/bin/ccd`); the
  ebuild mirrors that with a guard. 19.39161.7 ships none.
- `/etc/claude-desktop/managed-settings.json` is the policy file (it must be
  owned by root and not writable by group or others). The policy keys and
  their descriptions are in `app.asar`.

## Testing

- The smoke test only runs `src_install`. Cowork needs a real install and a
  restart of the app; it was checked on 2026-12-22 with the manual OVMF links
  on KDE Plasma (Wayland), OpenRC, edk2-bin 202408_p1, qemu 10.2.3 and
  virtiofsd 1.13.2: the VM booted, the guest connected and the API was
  reachable.
- That first test passed only because `/dev/kvm` and `/dev/vhost-vsock`
  were still `0666` from udev's `50-udev-default.rules`. qemu's
  `65-kvm.rules` makes them `0660 root:kvm` on the next device event
  (`vhost_vsock` loading, or KVM's change uevent when a VM stops). After
  quitting the app, the next start reported `kvm_permission_denied` and
  deleted the VM bundle. Membership in `kvm` is required, as Anthropic's
  docs say. Test Cowork across a restart of the app, not only the first
  start.
- If Claude Code runs inside Claude Desktop, restarting the app ends that
  session, so leave the restart to the end.
