# app-misc/claude-desktop-bin

[![Update packages](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml/badge.svg?branch=master)](https://github.com/wiktorciurej/zyklotron-overlay/actions/workflows/update.yml)

[Claude Desktop](https://code.claude.com/docs/en/desktop-linux), Anthropic's
desktop app with Chat, Cowork and Claude Code, repackaged from the official
`.deb` in Anthropic's APT repository. Anthropic supports the Linux app (beta)
only on Debian and Ubuntu; this is unofficial packaging, not affiliated with
Anthropic.

## Installation

```sh
echo "app-misc/claude-desktop-bin ~amd64" >> /etc/portage/package.accept_keywords/claude-desktop
echo "app-misc/claude-desktop-bin all-rights-reserved" >> /etc/portage/package.license/claude-desktop
emerge --ask app-misc/claude-desktop-bin
```

Start it with `claude-desktop` or from the desktop menu (*Claude*), and sign
in with a claude.ai account or your organization's SSO.

### USE flags

| Flag | Default | What it does |
| --- | --- | --- |
| `cowork` | on | Pulls in QEMU (`x86_64` target, `slirp`), UEFI firmware (`edk2-bin` or `edk2`) and `virtiofsd`, links the firmware to the paths the app looks for and loads `vhost_vsock` at boot. Without it Cowork tasks cannot run on this computer. |
| `gnome` | off | Installs the GNOME Shell search provider and pulls in `dev-libs/gjs`, which runs it. |

Optional programs, shown by `emerge` after installation:

- a Secret Service keyring (`virtual/secret-service`: KDE Wallet or GNOME
  Keyring), so the sign-in is saved;
- `sys-apps/bubblewrap` and `net-misc/socat` for sandboxed Claude Code
  sessions;
- `virtual/openssh` for Claude Code sessions over SSH.

### Cowork

Cowork runs its tasks in a small QEMU/KVM virtual machine. Besides
`USE=cowork` it needs:

- hardware virtualization enabled in the firmware (BIOS/UEFI);
- your user in the `kvm` group, for `/dev/kvm` and `/dev/vhost-vsock`:
  `gpasswd -a <user> kvm`, then log out and back in. After boot the two
  devices can be world-writable (`0666`, from udev's default rules), and
  Cowork then works without the group. But qemu's `65-kvm.rules` sets them
  to `0660 root:kvm` on the first event for the device: when `vhost_vsock`
  is loaded, or when a VM stops (for example when you quit the app). From
  then on Cowork reports `kvm_permission_denied`;
- `CONFIG_KVM` (with `KVM_INTEL` or `KVM_AMD`) and `CONFIG_VHOST_VSOCK` in
  the kernel; the package loads `vhost_vsock` at boot.

The app checks this once at launch, so restart it after a change. Since
19.39161 Cowork has no tab of its own: tasks start from the Chat tab. The
first task downloads the VM image (about 1.4 GB) into
`~/.config/Claude/vm_bundles`. The log is
`~/.config/Claude/logs/cowork_vm_node.log`.

`virtiofsd` logs a warning that the open-file hard limit (often 4096) is
below the 1000000 it asks for. Cowork works with it; to raise the limit, add
a line such as `<user> hard nofile 1048576` to `/etc/security/limits.conf`.

## Changes to Anthropic's package

The ebuild installs the `.deb` mostly as it is. Everything it does
differently, and why:

| Anthropic's `.deb` | This package | Why |
| --- | --- | --- |
| App in `/usr/lib/claude-desktop` | App in `/opt/claude-desktop` | Gentoo puts prebuilt binary bundles in `/opt`. The app finds its resources next to the executable, so it does not mind the move. |
| `/usr/bin/claude-desktop` is a symlink | `/usr/bin/claude-desktop` is a [small launcher](files/claude-desktop) that adds flags from `~/.config/claude-desktop-flags.conf` | So that Chromium flags such as `--ozone-platform=x11` or `--password-store=kwallet6` can be set once, also for starts from the menu and `claude://` links. The launcher adds no flags of its own: the app already picks Wayland or X11 by itself. |
| Bundled `resources/virtiofsd` | Removed; `app-emulation/virtiofsd` is used | The app uses its own copy only on Ubuntu 22.04, which has no `virtiofsd` package, and `/usr/libexec/virtiofsd` everywhere else. Removing it also removes its `libseccomp` and `libcap-ng` dependencies. |
| Cowork looks for the firmware at `/usr/share/OVMF/OVMF_CODE{_4M,}.fd` | With `USE=cowork`, `/usr/share/OVMF/OVMF_{CODE,VARS}.fd` link to `/usr/share/edk2/OvmfX64/` | These paths are hard-coded in the app (Debian's `ovmf` layout); Gentoo's `edk2` and `edk2-bin` install the firmware elsewhere. Without the links Cowork always reports "Cowork requires QEMU", even with QEMU installed. The VM boots its kernel directly, but the app will not start it unless the firmware is found. |
| `vhost_vsock` is left to the user | With `USE=cowork`, `/usr/lib/modules-load.d/claude-desktop.conf` loads it at boot | Cowork needs `/dev/vhost-vsock`. Both OpenRC (`modules` service) and systemd read this directory. |
| GNOME search provider always registered by `postinst` | Only with `USE=gnome`; its D-Bus unit is pointed at `/opt` | It only does something under GNOME Shell and needs `gjs`; elsewhere it would be a D-Bus service for a program that is not installed. |
| `postinst` writes an AppArmor profile | Not done | Gentoo does not use Ubuntu's AppArmor user-namespace restriction; the `chrome-sandbox` helper is installed setuid (`4711`) instead, as a fallback for kernels without user namespaces. |
| `postinst` adds Anthropic's APT repository, signing key, unattended-upgrades snippet and pin | Not done | Updates come through Portage. The app does not update itself on Linux. |
| `/usr/share/lintian` overrides | Not installed | Debian-only packaging data. |

Installed as in the `.deb`: the desktop entry
`com.anthropic.Claude.desktop` (unchanged, because its
`MimeType=x-scheme-handler/claude` is what hands the browser's sign-in back
to the app), the icons, the MIME types for `.mcpb`, `.dxt` and `.skill`
files, and the `copyright` file. When a build ships the `ccd` terminal
launcher, it is linked to `/usr/bin/ccd`, as the `postinst` does.

Other choices:

- `amd64` only, because that is what can be tested here. Upstream also ships
  `arm64`.
- No `l10n_*` flags: the Chromium locales take 8 MB of the 650 MB.
- No `appindicator` flag: the tray icon uses Chromium's own
  StatusNotifierItem support over D-Bus and does not load
  `libayatana-appindicator`.
- No `wayland` or `egl` flag: Electron picks the Ozone platform itself, and
  `--use-gl=egl` is obsolete.
- `LICENSE` is `all-rights-reserved` for Anthropic's code plus the licenses
  of the bundled Chromium runtime, so the package is
  `RESTRICT="bindist mirror"`.

## Configuration

Your own settings and data are in `~/.config/Claude/`:

- `claude_desktop_config.json`: MCP servers and app settings;
- `logs/`: `main.log`, `cowork_vm_node.log`, `mcp.log` and others.

The app shares `~/.claude` with the Claude Code CLI.

Launch flags go in `~/.config/claude-desktop-flags.conf`, for example:

```sh
# Run under XWayland instead of native Wayland
--ozone-platform=x11
```

Machine-wide policy, mostly for organizations, is read from
`/etc/claude-desktop/managed-settings.json`. The app ignores the file unless
it and its directory belong to root and are not writable by group or others.
It accepts the same keys as Anthropic's enterprise configuration, for example
`disableNonessentialTelemetry`, `egressProxyUrl`, `coworkVmDiskSizeGB`,
`secureVmFeaturesEnabled` or `isLocalDevMcpEnabled`, and the third-party
inference settings (`inferenceProvider` and related keys). The package does
not install this file. Claude Code's own managed settings stay in
`/etc/claude-code/`.

## Troubleshooting

- **The sign-in is not saved**: the app needs an unlocked Secret Service
  keyring. On KDE Plasma, KDE Wallet is enough; also having GNOME Keyring
  installed can make the app show this warning or fail to save the sign-in.
- **Cowork says "Cowork requires QEMU"**: build with `USE=cowork` and check
  that `/usr/share/OVMF/OVMF_CODE.fd` resolves to a file.
- **Cowork worked, and after a restart of the app it no longer does**: check
  `ls -l /dev/kvm`. If it is `0660 root:kvm` and you are not in the `kvm`
  group, join it and log in again. The log line is
  `[VM] no longer supported (kvm_permission_denied)`. The app then also
  deletes the downloaded VM image, which it downloads again later.
- **Cowork says it needs `vhost_vsock`**: run `modprobe vhost_vsock`, or
  reboot so that the module loads from `modules-load.d`.
- **Running as root without --no-sandbox is not supported**: start the app
  as a normal user.

## Automatic updates

The overlay's [update workflow](../../README.md#automatic-updates) checks
Anthropic's APT repository every day and commits a new version after
`pkgcheck` and an install test pass. The overlay keeps the two newest
versions, so you can go back one if a release misbehaves. If a new `.deb`
changes its dependencies, the workflow opens an issue instead, and the
update waits for a review.

Maintenance notes for whoever changes the package are in [AGENTS.md](AGENTS.md).
