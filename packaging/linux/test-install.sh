#!/usr/bin/env bash
# Checks the packages package.sh made on this machine as people would use them:
#   - the .deb: installed with apt (which fetches what it depends on); the installed repixel-cli runs (--version,
#     commands) and the menu entry, icon and description are in place; then removed, with nothing of it left;
#   - the .rpm: the same on Fedora, in a container (docker or podman), with dnf;
#   - the .tar.gz: unpacked, and its repixel-cli runs.
# CI runs it on every package it builds. It needs sudo for apt, and docker or podman for the .rpm.
#
#   packaging/linux/test-install.sh [DIST]
set -euo pipefail

dist="$(cd "${1:-${DIST:-dist/release}}" && pwd)"
app_id="io.github.juansebsol.repixel"
installed=(
  /usr/bin/repixel
  /usr/bin/repixel-cli
  "/usr/share/applications/$app_id.desktop"
  "/usr/share/icons/hicolor/256x256/apps/$app_id.png"
  "/usr/share/metainfo/$app_id.metainfo.xml"
)

# The one file in $dist matching the pattern $1.
one() {
  local matches=("$dist"/$1)
  if [[ ${#matches[@]} != 1 || ! -f "${matches[0]}" ]]; then
    echo "error: expected one $1 in $dist" >&2
    exit 1
  fi
  echo "${matches[0]}"
}
deb="$(one '*.deb')"
rpm="$(one '*.rpm')"
tarball="$(one '*.tar.gz')"

echo "==> $(basename "$deb"): install, run, remove"
sudo apt-get install -y --no-install-recommends "$deb"
repixel-cli --version
repixel-cli commands >/dev/null
for path in "${installed[@]}"; do
  [[ -e "$path" ]] || { echo "error: the .deb did not install $path" >&2; exit 1; }
done
sudo apt-get remove -y repixel
for path in "${installed[@]}"; do
  [[ ! -e "$path" ]] || { echo "error: $path is left after the .deb is removed" >&2; exit 1; }
done

echo "==> $(basename "$rpm"): install, run, remove on Fedora"
engine="$(command -v docker || command -v podman || true)"
[[ -n "$engine" ]] || { echo "error: the .rpm is tested in a Fedora container, and neither docker nor podman is installed" >&2; exit 1; }
"$engine" run --rm -v "$dist:/dist:ro" -e RPM="/dist/$(basename "$rpm")" -e INSTALLED="${installed[*]}" \
  registry.fedoraproject.org/fedora:latest bash -euc '
    dnf install -y --setopt=install_weak_deps=False "$RPM" >/dev/null
    repixel-cli --version
    repixel-cli commands >/dev/null
    for path in $INSTALLED; do [[ -e "$path" ]] || { echo "error: the .rpm did not install $path" >&2; exit 1; }; done
    dnf remove -y repixel >/dev/null
    for path in $INSTALLED; do [[ ! -e "$path" ]] || { echo "error: $path is left after the .rpm is removed" >&2; exit 1; }; done
  '

echo "==> $(basename "$tarball"): unpack, run"
unpacked="$(mktemp -d)"
tar -xzf "$tarball" -C "$unpacked"
programs=("$unpacked"/*/bin/repixel-cli)
"${programs[0]}" --version
[[ -f "$(dirname "${programs[0]}")/../share/applications/$app_id.desktop" ]] || { echo "error: the .tar.gz has no menu entry" >&2; exit 1; }
rm -rf "$unpacked"

echo "==> every package installed, ran and was removed"
