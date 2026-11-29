#!/usr/bin/env bash
# =============================================================================
# Build kestrel-core_<version>_all.deb (D-27): Kestrel's own system files, so
# installed machines receive Kestrel changes through normal updates (Software
# app -> Updates, and unattended-upgrades).
#
# Usage: bash packaging/build-kestrel-core.sh [out-dir]
# Version: <VERSION>+<number of commits>, so every commit sorts newer.
# =============================================================================
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:-$here/out}")
inc="$here/config/includes.chroot"
ver_base=$(tr -d ' \n' < "$here/VERSION")
count=$(git -C "$here" rev-list --count HEAD 2>/dev/null || echo 0)
commit=$(git -C "$here" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)
version="${KESTREL_CORE_VERSION:-${ver_base}+${count}}"   # override: tests only
pkg=kestrel-core

work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
root="$work/root"; mkdir -p "$root/DEBIAN" "$out"

# Everything Kestrel ships in the image, except installer-only, live-only and
# per-user starter files (those only apply when a system or user is created).
(cd "$inc" && find . -type f \
    ! -path './etc/calamares/*' ! -path './etc/skel/*' ! -path './usr/lib/live/*' \
    ! -path './etc/kestrel/release' -print0) |
while IFS= read -r -d '' f; do
    install -D -m "$(stat -c %a "$inc/$f")" "$inc/$f" "$root/$f"
done

# Update channel: source and public key, once the signing key exists.
key="$here/packaging/kestrel-archive-keyring.asc"
if [ -f "$key" ]; then
    install -d "$root/usr/share/keyrings" "$root/etc/apt/sources.list.d"
    gpg --batch --dearmor < "$key" > "$root/usr/share/keyrings/kestrel-archive-keyring.gpg"
    chmod 0644 "$root/usr/share/keyrings/kestrel-archive-keyring.gpg"
    install -m 0644 "$here/packaging/kestrel.sources" "$root/etc/apt/sources.list.d/kestrel.sources"
fi

install -d "$root/etc/kestrel"
cat > "$root/etc/kestrel/release" <<EOF
NAME="Kestrel OS"
VERSION="$version"
COMMIT="$commit"
BASE="Debian 13 (trixie)"
TARGET="Acer Chromebook R11 (CB5-132T, board CYAN)"
HOME_URL="https://github.com/vasheel-maker/kestrel-os"
EOF

size=$(du -sk "$root" | cut -f1)
cat > "$root/DEBIAN/control" <<EOF
Package: $pkg
Version: $version
Architecture: all
Maintainer: Kestrel OS <kestrel@localhost>
Installed-Size: $size
Depends: python3, python3-gi, gir1.2-gtk-3.0, gir1.2-wnck-3.0, zenity, curl, pkexec, flatpak, util-linux, powermgmt-base
Section: misc
Priority: optional
Homepage: https://github.com/vasheel-maker/kestrel-os
Description: Kestrel OS system files and fixes
 Kestrel's own settings, tools and hardware fixes for the Acer Chromebook R11
 (launch animation, USB Creator, Chrome/Zoom installer, tablet rotation,
 keyboard map, audio profile, update settings). Updating this package brings
 Kestrel improvements to an installed system.
EOF
install -m 0755 "$here/packaging/kestrel-core.postinst" "$root/DEBIAN/postinst"

# Reproducible-ish: fixed owner and modification times.
find "$root" -exec touch -h -d "@$(git -C "$here" log -1 --format=%ct 2>/dev/null || echo 0)" {} +
deb="$out/${pkg}_${version}_all.deb"
dpkg-deb --root-owner-group -Zxz --build "$root" "$deb" >/dev/null
echo "$deb"
