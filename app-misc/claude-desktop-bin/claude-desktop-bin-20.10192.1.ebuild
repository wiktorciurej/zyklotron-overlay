# Copyright 2026 Wiktor Ciurej
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit desktop linux-info optfeature pax-utils unpacker xdg

MY_PN="${PN%-bin}"

DESCRIPTION="Claude desktop app: Chat, Cowork and Claude Code (official binary build)"
HOMEPAGE="
	https://claude.ai/
	https://code.claude.com/docs/en/desktop-linux
"
SRC_URI="https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/${MY_PN}/${MY_PN}_${PV}_amd64.deb -> ${P}-amd64.deb"
S="${WORKDIR}"

# The .deb declares Anthropic's own code only as "Proprietary", with no
# license text, hence all-rights-reserved (as dev-util/claude-code in
# ::gentoo). Using the app also needs a Claude account, and the terms of
# that account apply; they are accepted at sign-in:
#   https://www.anthropic.com/legal/consumer-terms
#   https://www.anthropic.com/legal/commercial-terms
#   https://www.anthropic.com/legal/aup
# The other licenses cover the bundled Electron/Chromium runtime
# (LICENSES.chromium.html).
LICENSE="all-rights-reserved Apache-2.0 BSD BSD-2 Boost-1.0 CC-BY-3.0 CC-BY-4.0
	FTL IJG ISC LGPL-2 LGPL-2.1 MIT MPL-1.1 MPL-2.0 Ms-PL SSLeay Unicode-3.0
	Unicode-DFS-2015 ZLIB"
SLOT="0"
KEYWORDS="-* ~amd64"
IUSE="+cowork gnome"
RESTRICT="bindist mirror strip"

# ELF NEEDED of the binaries, the libraries Electron dlopen()s (libnotify,
# libsecret) and the Depends of the .deb. libpipewire comes from the
# @ant/claude-native addon, libudev from the main binary.
RDEPEND="
	app-accessibility/at-spi2-core:2
	app-crypt/libsecret
	app-misc/ca-certificates
	dev-libs/expat
	dev-libs/glib:2
	dev-libs/nspr
	dev-libs/nss
	media-libs/alsa-lib
	media-libs/mesa[opengl]
	media-video/pipewire
	net-print/cups
	sys-apps/dbus
	sys-apps/util-linux
	sys-apps/xdg-desktop-portal
	|| (
		kde-plasma/xdg-desktop-portal-kde
		sys-apps/xdg-desktop-portal-gnome
		sys-apps/xdg-desktop-portal-gtk
	)
	virtual/libudev
	x11-libs/cairo
	x11-libs/gtk+:3
	x11-libs/libdrm
	x11-libs/libnotify
	x11-libs/libX11
	x11-libs/libXcomposite
	x11-libs/libXdamage
	x11-libs/libXext
	x11-libs/libXfixes
	x11-libs/libXrandr
	x11-libs/libXtst
	x11-libs/libxcb
	x11-libs/libxkbcommon
	x11-libs/pango
	x11-misc/xdg-utils
	cowork? (
		app-emulation/qemu[qemu_softmmu_targets_x86_64,slirp]
		app-emulation/virtiofsd
		|| (
			sys-firmware/edk2-bin[qemu_softmmu_targets_x86_64(+)]
			sys-firmware/edk2
		)
	)
	gnome? ( dev-libs/gjs )
"

QA_PREBUILT="opt/${MY_PN}/*"

pkg_setup() {
	# Warnings only: the setuid chrome-sandbox covers kernels without user
	# namespaces, and Cowork tells the user what it misses.
	local CONFIG_CHECK="~USER_NS"
	use cowork && CONFIG_CHECK+=" ~KVM ~VHOST_VSOCK"
	linux-info_pkg_setup
}

src_prepare() {
	default

	# The app only falls back to its own virtiofsd on Ubuntu 22.04 and uses
	# /usr/libexec/virtiofsd everywhere else.
	rm usr/lib/${MY_PN}/resources/virtiofsd{,.LICENSE-*} || die

	# The vendor D-Bus unit points at /usr/lib.
	sed -i -e "s|/usr/lib/${MY_PN}/|${EPREFIX}/opt/${MY_PN}/|" \
		usr/lib/${MY_PN}/resources/gnome-search-provider/com.anthropic.Claude.SearchProvider.service || die
}

src_install() {
	local dest=/opt/${MY_PN}
	local res=usr/lib/${MY_PN}/resources

	# The Electron tree is relocatable (resources are found next to the
	# executable); cp -a keeps the modes and symlinks.
	dodir /opt
	cp -a usr/lib/${MY_PN} "${ED}${dest}" || die
	fperms 4711 ${dest}/chrome-sandbox
	pax-mark m "${ED}${dest}/${MY_PN}"

	sed -e "s|@DEST@|${EPREFIX}${dest}|" "${FILESDIR}/${MY_PN}" > "${T}/${MY_PN}" || die
	dobin "${T}/${MY_PN}"

	# Terminal launcher, only in builds that ship it (as the .deb postinst).
	if [[ -x ${res}/bin/ccd ]]; then
		dosym -r ${dest}/resources/bin/ccd /usr/bin/ccd
	fi

	# Installed as is: it registers the claude:// handler that sign-in needs.
	domenu usr/share/applications/com.anthropic.Claude.desktop
	insinto /usr/share/icons
	doins -r usr/share/icons/hicolor
	doicon usr/share/pixmaps/${MY_PN}.png

	# .mcpb, .dxt and .skill file types (registered by the .deb postinst).
	insinto /usr/share/mime/packages
	doins ${res}/linux-mime/com.anthropic.Claude.xml

	if use gnome; then
		insinto /usr/share/gnome-shell/search-providers
		doins ${res}/gnome-search-provider/com.anthropic.Claude.search-provider.ini
		insinto /usr/share/dbus-1/services
		doins ${res}/gnome-search-provider/com.anthropic.Claude.SearchProvider.service
	fi

	if use cowork; then
		# The app only looks for the firmware at the Debian paths
		# /usr/share/OVMF/OVMF_CODE{_4M,}.fd and derives OVMF_VARS from the
		# name; without them Cowork reports "Cowork requires QEMU".
		dosym -r /usr/share/edk2/OvmfX64/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd
		dosym -r /usr/share/edk2/OvmfX64/OVMF_VARS.fd /usr/share/OVMF/OVMF_VARS.fd

		# Read by OpenRC's modules service and by systemd-modules-load.
		insinto /usr/lib/modules-load.d
		newins - ${MY_PN}.conf <<<"vhost_vsock"
	fi

	dodoc usr/share/doc/${MY_PN}/copyright
}

pkg_postinst() {
	xdg_pkg_postinst

	if use cowork; then
		elog "Cowork runs its tasks in a QEMU/KVM virtual machine. It needs:"
		elog "  - hardware virtualization enabled in the firmware"
		elog "  - your user in the kvm group, for /dev/kvm and /dev/vhost-vsock:"
		elog "      gpasswd -a <user> kvm   (then log out and back in)"
		elog "    They can look world-writable after boot, but qemu's udev rule makes"
		elog "    them 0660 root:kvm on the first device event, e.g. when a VM stops."
		elog "  - the vhost_vsock module: it loads at boot from"
		elog "    /usr/lib/modules-load.d/${MY_PN}.conf, or now with: modprobe vhost_vsock"
		elog "The app checks this once at launch, so restart it after a change."
		elog "The first task downloads the VM image (about 1.4 GB) into ~/.config/Claude."
		elog
	fi

	elog "Extra command-line flags are read from"
	elog "  \${XDG_CONFIG_HOME:-~/.config}/${MY_PN}-flags.conf"
	elog "(whitespace-separated, '#' starts a comment), e.g. --ozone-platform=x11."
	elog
	elog "Sign-in is kept in the Secret Service keyring (KDE Wallet or GNOME Keyring)."
	elog "On KDE Plasma, having GNOME Keyring installed as well can stop it from"
	elog "being saved."
	elog
	elog "The app does not update itself on Linux; updates come through Portage."

	optfeature "storing the sign-in in a keyring" virtual/secret-service
	optfeature "sandboxing Claude Code sessions" "sys-apps/bubblewrap net-misc/socat"
	optfeature "Claude Code sessions over SSH" virtual/openssh
}
