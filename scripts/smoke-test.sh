#!/usr/bin/env bash
# Run fetch -> install for every ebuild in the overlay.
# Meant to run as root inside a gentoo/stage3 container with the ::gentoo
# tree available and the overlay mounted at $1 (default: /overlay).
# Dependencies are not installed; only BDEPENDs needed by src_prepare are.

set -euo pipefail

OVERLAY="${1:-/overlay}"

mkdir -p /etc/portage/repos.conf
printf '[zyklotron]\nlocation = %s\n' "${OVERLAY}" >/etc/portage/repos.conf/zyklotron.conf

# Containers usually lack what the sandboxes need.
export FEATURES="-sandbox -usersandbox -ipc-sandbox -network-sandbox -pid-sandbox -mount-sandbox"

emerge --quiet --oneshot --getbinpkg dev-util/patchelf ||
	emerge --quiet --oneshot dev-util/patchelf

status=0
while IFS= read -r ebuild; do
	echo "::group::${ebuild#"${OVERLAY}"/}"
	if ebuild "${ebuild}" clean install; then
		ebuild "${ebuild}" clean >/dev/null
	else
		status=1
	fi
	echo "::endgroup::"
done < <(find "${OVERLAY}" -path "${OVERLAY}/.git" -prune -o -name '*.ebuild' -print | sort)

exit "${status}"
