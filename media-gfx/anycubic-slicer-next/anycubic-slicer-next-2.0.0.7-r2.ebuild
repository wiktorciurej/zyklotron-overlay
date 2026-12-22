# Copyright 2026 Wiktor Ciurej
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit desktop unpacker xdg

# Anycubic publishes the .deb with a build timestamp in its file name.
# Both values are kept in sync by scripts/update.py (see scripts/update.toml).
MY_BUILD="20261126040754"
MY_PN="AnycubicSlicerNext"

DESCRIPTION="Anycubic's OrcaSlicer-based slicer for FDM printers (binary package)"
HOMEPAGE="
	https://wiki.anycubic.com/en/software-and-app/anycubic-slicer-next-linux
	https://github.com/ANYCUBIC-3D/AnycubicSlicer
"
SRC_URI="https://cdn-universe-slicer.anycubic.com/prod/pool/main/a/anycubicslicernext/${MY_PN}_linux-v${PV}-${MY_BUILD}.deb -> ${P}.deb"
S="${WORKDIR}"

# The slicer is AGPL-3 (usr/LICENSE.txt in the .deb). The bundled cloud,
# MQTT, SSDP and encryption libraries in usr/lib come with no license
# and no public source, hence all-rights-reserved. MIT covers the
# JavaScript libraries in the web resources (swiper, dom7, ssr-window).
LICENSE="AGPL-3 all-rights-reserved MIT"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

RDEPEND="
	dev-libs/expat
	dev-libs/glib:2
	media-libs/fontconfig
	media-libs/glu
	media-libs/gst-plugins-base:1.0
	media-libs/gstreamer:1.0
	media-libs/libglvnd[X]
	media-libs/tiff:0/6
	media-plugins/gst-plugins-libav:1.0
	net-libs/libpsl
	net-libs/libsoup:3.0
	net-libs/webkit-gtk:4.1
	sys-apps/dbus
	virtual/libudev
	virtual/zlib
	x11-libs/cairo
	x11-libs/gdk-pixbuf:2
	x11-libs/gtk+:3[X]
	x11-libs/libX11
	x11-libs/pango
"
BDEPEND="dev-util/patchelf"

QA_PREBUILT="opt/${PN}/*"

src_prepare() {
	default

	# Look for the bundled private libraries next to the binary instead of
	# installing them with generic names into /usr/lib.
	patchelf --set-rpath '$ORIGIN/../lib' usr/bin/${MY_PN} || die
	local lib
	for lib in usr/lib/*.so; do
		patchelf --set-rpath '$ORIGIN' "${lib}" || die
	done

	sed -i \
		-e "s|^Icon=.*|Icon=${PN}|" \
		-e "s|^Name=.*|Name=Anycubic Slicer Next|" \
		usr/share/applications/AnycubicSlicer.desktop || die
}

src_install() {
	local dest=/opt/${PN}

	exeinto ${dest}/bin
	doexe usr/bin/${MY_PN}
	exeinto ${dest}/lib
	doexe usr/lib/*.so

	# The binary looks for its resources in /usr/share/AnycubicSlicerNext,
	# whatever directory it runs from.
	insinto /usr/share
	doins -r usr/share/${MY_PN}

	# WebKitGTK's DMA-BUF renderer leaves the login dialog black (seen on
	# Intel/Mesa under Wayland). Users can override it from the environment.
	cat > "${T}/${MY_PN}" <<-EOF || die
		#!/bin/sh
		: "\${WEBKIT_DISABLE_DMABUF_RENDERER:=1}"
		export WEBKIT_DISABLE_DMABUF_RENDERER
		exec ${EPREFIX}${dest}/bin/${MY_PN} "\$@"
	EOF
	dobin "${T}/${MY_PN}"
	dosym ${MY_PN} /usr/bin/${PN}

	local images=usr/share/${MY_PN}/resources/images size
	for size in 32 128 192; do
		newicon -s ${size} ${images}/AnycubicSlicer_${size}px.png ${PN}.png
	done
	newicon -s 64 ${images}/AnycubicSlicer_64.png ${PN}.png
	newmenu usr/share/applications/AnycubicSlicer.desktop ${PN}.desktop
}
