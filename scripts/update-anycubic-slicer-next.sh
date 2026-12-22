#!/usr/bin/env bash
# Check Anycubic's APT repository for a new Anycubic Slicer Next build and
# bump media-gfx/anycubic-slicer-next accordingly.
#
# - new upstream version  -> new ebuild file, older ones removed
# - same version, rebuilt -> revision bump (the .deb name carries a timestamp)
# - nothing new           -> no changes
#
# The Manifest is written directly (BLAKE2B + SHA512), so no Gentoo system is
# needed. The SHA512 is verified against the APT Packages index.
#
# Outputs (also written to $GITHUB_OUTPUT when set): changed, version, ebuild.

set -euo pipefail

REPO_URL="https://cdn-universe-slicer.anycubic.com/prod"
INDEX_URL="${REPO_URL}/dists/noble/main/binary-amd64/Packages"
APT_PKG="anycubicslicernext"
PN="anycubic-slicer-next"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKGDIR="${ROOT}/media-gfx/${PN}"

out() {
	echo "$1=$2"
	if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
		echo "$1=$2" >>"${GITHUB_OUTPUT}"
	fi
}

field() {
	# Print a field of the anycubicslicernext stanza from a Packages file.
	awk -v pkg="${APT_PKG}" -v key="$2" '
		/^Package: / { inpkg = ($2 == pkg) }
		inpkg && index($0, key ": ") == 1 { sub("^" key ": ", ""); print; exit }
	' "$1"
}

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

curl -fsSL --retry 3 -o "${tmp}/Packages" "${INDEX_URL}"

version="$(field "${tmp}/Packages" Version)"
filename="$(field "${tmp}/Packages" Filename)"
size="$(field "${tmp}/Packages" Size)"
sha512="$(field "${tmp}/Packages" SHA512)"

if [[ -z "${version}" || -z "${filename}" || -z "${sha512}" ]]; then
	echo "error: ${APT_PKG} not found in ${INDEX_URL}" >&2
	exit 1
fi

new_pv="${version#*:}" # drop the Debian epoch
if [[ ! "${filename}" =~ _linux-v${new_pv//./\\.}-([0-9]+)\.deb$ ]]; then
	echo "error: unexpected file name: ${filename}" >&2
	exit 1
fi
new_build="${BASH_REMATCH[1]}"

current="$(find "${PKGDIR}" -maxdepth 1 -name "${PN}-*.ebuild" -printf '%f\n' | sort -V | tail -n1)"
if [[ -z "${current}" ]]; then
	echo "error: no ebuild found in ${PKGDIR}" >&2
	exit 1
fi
cur_pvr="${current#"${PN}"-}"
cur_pvr="${cur_pvr%.ebuild}"
cur_pv="${cur_pvr%-r*}"
cur_rev=0
[[ "${cur_pvr}" == *-r* ]] && cur_rev="${cur_pvr##*-r}"
cur_build="$(sed -n 's/^MY_BUILD="\([0-9]*\)"$/\1/p' "${PKGDIR}/${current}")"

echo "upstream: ${new_pv} (build ${new_build})"
echo "overlay:  ${cur_pvr} (build ${cur_build})"

if [[ "${new_pv}" == "${cur_pv}" && "${new_build}" == "${cur_build}" ]]; then
	out changed false
	out version "${cur_pvr}"
	out ebuild "${current}"
	exit 0
fi

if [[ "${new_pv}" == "${cur_pv}" ]]; then
	new_pvr="${new_pv}-r$((cur_rev + 1))"
elif [[ "$(printf '%s\n%s\n' "${cur_pv}" "${new_pv}" | sort -V | tail -n1)" == "${new_pv}" ]]; then
	new_pvr="${new_pv}"
else
	echo "warning: upstream ${new_pv} is older than ${cur_pv}, not touching anything" >&2
	out changed false
	out version "${cur_pvr}"
	out ebuild "${current}"
	exit 0
fi

new_ebuild="${PN}-${new_pvr}.ebuild"
distfile="${PN}-${new_pv}.deb"

echo "downloading ${filename} ..."
curl -fsSL --retry 3 -o "${tmp}/${distfile}" "${REPO_URL}/${filename}"

actual_size="$(stat -c %s "${tmp}/${distfile}")"
actual_sha512="$(sha512sum "${tmp}/${distfile}" | cut -d' ' -f1)"
if [[ "${actual_size}" != "${size}" || "${actual_sha512}" != "${sha512}" ]]; then
	echo "error: downloaded file does not match the Packages index" >&2
	exit 1
fi
blake2b="$(b2sum -l 512 "${tmp}/${distfile}" | cut -d' ' -f1)"

sed -e "s/^MY_BUILD=\"[0-9]*\"$/MY_BUILD=\"${new_build}\"/" \
	"${PKGDIR}/${current}" >"${tmp}/${new_ebuild}"
grep -q "^MY_BUILD=\"${new_build}\"$" "${tmp}/${new_ebuild}"

# Anycubic keeps only the latest .deb in the pool, so older ebuilds would
# not be fetchable anymore.
find "${PKGDIR}" -maxdepth 1 -name "${PN}-*.ebuild" -delete
mv "${tmp}/${new_ebuild}" "${PKGDIR}/${new_ebuild}"
echo "DIST ${distfile} ${actual_size} BLAKE2B ${blake2b} SHA512 ${actual_sha512}" >"${PKGDIR}/Manifest"

echo "updated ${current} -> ${new_ebuild}"
out changed true
out version "${new_pvr}"
out ebuild "${new_ebuild}"
