#!/usr/bin/env bash
# Builds RePixel for this Linux machine's processor (x86_64 or aarch64) and packages it for download:
#
#   packaging/linux/package.sh [--skip-build]
#
# makes, in dist/release/ (or $DIST), where every system's packages go:
#   RePixel-<version>-linux-<arch>.tar.gz   the programs with their menu entry and icons, to unpack anywhere
#   RePixel-<version>-linux-<arch>.deb      for Debian, Ubuntu, Mint and others
#   RePixel-<version>-linux-<arch>.rpm      for Fedora, openSUSE, RHEL and others
#
# Needs cargo, readelf and objdump (binutils), and nfpm (MIT, https://nfpm.goreleaser.com) for the .deb and the .rpm.
# Build on an old distribution (CI: Ubuntu 22.04, glibc 2.35) so the programs run there and on anything newer; the
# script stops if they need a newer glibc than the packages say. desktop-file-validate (desktop-file-utils) and
# appstreamcli (appstream) check the menu entry and the software-centre description when they are installed.
# --skip-build packages what target/release already holds.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
here="$root/packaging/linux"
cd "$root"

skip_build=0
case "${1:-}" in
  "") ;;
  --skip-build) skip_build=1 ;;
  *) echo "usage: packaging/linux/package.sh [--skip-build]" >&2; exit 2 ;;
esac

name="RePixel"
app_id="io.github.juansebsol.repixel"
pkgid="$(cargo pkgid -p repixel)"
version="${pkgid##*[#@]}"
# The software-centre description dates the release by the commit it is built from.
date="$(git log -1 --format=%cs 2>/dev/null || date -u +%F)"
dist="${DIST:-$root/dist/release}"
target="${CARGO_TARGET_DIR:-$root/target}"
bin="$target/release"
# The glibc the packages ask for (nfpm.yaml), and the libraries the programs may link directly; anything else they
# load while running.
glibc_floor="2.35"
allowed_needed='^(libc\.so\.6|libm\.so\.6|libgcc_s\.so\.1|libpthread\.so\.0|libdl\.so\.2|librt\.so\.1|ld-linux-(x86-64|aarch64)\.so\.[12])$'

case "$(uname -m)" in
  x86_64) arch="x86_64"; nfpm_arch="amd64" ;;
  aarch64 | arm64) arch="aarch64"; nfpm_arch="arm64" ;;
  *) echo "error: RePixel is packaged for x86_64 and aarch64, not $(uname -m)" >&2; exit 2 ;;
esac
base="$name-$version-linux-$arch"

echo "Building $name $version for Linux $arch…"
if [[ "$skip_build" = 0 ]]; then
  cargo build --release --locked -p repixel -p repixel-cli
fi

# What the programs need from the system, checked against what the packages declare.
for tool in readelf objdump strip; do
  command -v "$tool" >/dev/null || { echo "error: $tool is not installed (binutils)" >&2; exit 1; }
done
for program in repixel repixel-cli; do
  while read -r library; do
    if [[ ! "$library" =~ $allowed_needed ]]; then
      echo "error: $program links $library, which nfpm.yaml does not depend on; add it there and to this script" >&2
      exit 1
    fi
  done < <(readelf -d "$bin/$program" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
done
glibc_needed="$(objdump -T "$bin/repixel" "$bin/repixel-cli" | grep -o 'GLIBC_[0-9][0-9.]*' | sed 's/GLIBC_//' | sort -uV | tail -n 1)"
if [[ "$(printf '%s\n%s\n' "$glibc_needed" "$glibc_floor" | sort -V | tail -n 1)" != "$glibc_floor" ]]; then
  echo "error: the programs need glibc $glibc_needed, newer than the $glibc_floor the packages ask for; build on Ubuntu 22.04" >&2
  exit 1
fi
echo "The programs need glibc $glibc_needed or newer; the packages ask for $glibc_floor."

# The installed layout, shared by every package.
work="$target/linux-package"
stage="$work/root"
rm -rf "$work"
install -Dm755 "$bin/repixel" "$stage/usr/bin/repixel"
install -Dm755 "$bin/repixel-cli" "$stage/usr/bin/repixel-cli"
strip "$stage/usr/bin/repixel" "$stage/usr/bin/repixel-cli"
install -Dm644 "$here/$app_id.desktop" "$stage/usr/share/applications/$app_id.desktop"
mkdir -p "$stage/usr/share/metainfo" "$stage/usr/share/icons"
sed -e "s/@VERSION@/$version/g" -e "s/@DATE@/$date/g" "$here/$app_id.metainfo.xml.in" >"$stage/usr/share/metainfo/$app_id.metainfo.xml"
cp -R "$root/assets/app-icon/hicolor" "$stage/usr/share/icons/"
install -Dm644 -t "$stage/usr/share/doc/repixel" NOTICE LICENSE-MIT LICENSE-APACHE ATTRIBUTION.md

if command -v desktop-file-validate >/dev/null; then
  desktop-file-validate "$stage/usr/share/applications/$app_id.desktop"
fi
if command -v appstreamcli >/dev/null; then
  appstreamcli validate --no-net --explain "$stage/usr/share/metainfo/$app_id.metainfo.xml"
fi
"$stage/usr/bin/repixel-cli" --version

mkdir -p "$dist"
rm -f "$dist/$base.tar.gz" "$dist/$base.deb" "$dist/$base.rpm"

# The .tar.gz: the same layout without /usr, so bin/repixel runs from wherever it is unpacked.
mkdir -p "$work/tar"
cp -R "$stage/usr" "$work/tar/$base"
tar -C "$work/tar" -czf "$dist/$base.tar.gz" "$base"
echo "wrote $dist/$base.tar.gz"

# The .deb and the .rpm.
command -v nfpm >/dev/null || { echo "error: nfpm is not installed (https://nfpm.goreleaser.com/install/)" >&2; exit 1; }
export VERSION="$version" NFPM_ARCH="$nfpm_arch"
sed "s|\${STAGE}|$stage|g" "$here/nfpm.yaml" >"$work/nfpm.yaml"
for format in deb rpm; do
  nfpm package -f "$work/nfpm.yaml" -p "$format" -t "$dist/$base.$format"
done

echo "Done:"
ls -lh "$dist/$base".*
