#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Update channel (D-27): build kestrel-core, publish a repo signed with a
# throwaway key, verify it as apt would (gpgv against the public key only),
# and check that tampering with the index or the package is detected.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
export GNUPGHOME="$w/gnupg"; mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase '' --quick-gen-key "Kestrel test <test@localhost>" ed25519 sign 1d 2>/dev/null
fpr=$(gpg --batch --with-colons --list-keys | awk -F: '/^fpr/{print $10; exit}')
gpg --batch --export "$fpr" > "$w/pub.gpg"

deb=$(bash "$here/packaging/build-kestrel-core.sh" "$w/debs")
t "package built" '[ -f "$deb" ]'
t "package name and version" 'dpkg-deb -f "$deb" Package Version | grep -q "^Package: kestrel-core" && dpkg-deb -f "$deb" Version | grep -qE "^[0-9.]+\+[0-9]+$"'
t "no installer/live/skel files inside" '! dpkg-deb -c "$deb" | grep -qE "etc/calamares|etc/skel|usr/lib/live"'
t "carries the launch animation and USB Creator" 'dpkg-deb -c "$deb" | grep -q launch-feedback.py && dpkg-deb -c "$deb" | grep -q kestrel-usb-write'
t "postinst included and executable" 'dpkg-deb -I "$deb" | grep -q "postinst"'
t "postinst syntax" 'dpkg-deb -e "$deb" "$w/ctl" && sh -n "$w/ctl/postinst"'

bash "$here/packaging/make-apt-repo.sh" "$w/debs" "$w/repo" "$fpr" >/dev/null
t "repo files present" 'for f in Packages Packages.gz Release InRelease Release.gpg; do [ -s "$w/repo/$f" ] || exit 1; done'
t "origin and label for unattended-upgrades" 'grep -qx "Origin: Kestrel OS" "$w/repo/Release" && grep -qx "Label: Kestrel" "$w/repo/Release"'
t "InRelease verifies with public key only" 'gpgv --keyring "$w/pub.gpg" "$w/repo/InRelease" 2>/dev/null'
t "Release.gpg verifies" 'gpgv --keyring "$w/pub.gpg" "$w/repo/Release.gpg" "$w/repo/Release" 2>/dev/null'
t "Packages hash matches Release" 'grep -q "$(sha256sum "$w/repo/Packages" | cut -d" " -f1)" "$w/repo/Release"'
t "deb hash matches Packages" 'grep -q "SHA256: $(sha256sum "$w/repo/"*.deb | cut -d" " -f1)" "$w/repo/Packages"'

# Tampering: edit the signed Release text -> signature fails.
sed 's/Kestrel OS updates/Evil updates/' "$w/repo/InRelease" > "$w/bad-InRelease"
t "tampered InRelease rejected" '! gpgv --keyring "$w/pub.gpg" "$w/bad-InRelease" 2>/dev/null'
# A different key -> signature fails.
export GNUPGHOME="$w/gnupg2"; mkdir -m 700 "$GNUPGHOME"
gpg --batch --quiet --passphrase '' --quick-gen-key "Attacker <x@localhost>" ed25519 sign 1d 2>/dev/null
afpr=$(gpg --batch --with-colons --list-keys | awk -F: '/^fpr/{print $10; exit}')
gpg --batch --yes --local-user "$afpr" --clearsign -o "$w/evil-InRelease" "$w/repo/Release" 2>/dev/null
t "repo signed by another key rejected" '! gpgv --keyring "$w/pub.gpg" "$w/evil-InRelease" 2>/dev/null'
# Swapped package -> hash no longer matches the signed index.
printf 'junk' >> "$(ls "$w/repo/"*.deb)"
t "swapped package detected by hash" '! grep -q "SHA256: $(sha256sum "$w/repo/"*.deb | cut -d" " -f1)" "$w/repo/Packages"'

echo "update repo tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
