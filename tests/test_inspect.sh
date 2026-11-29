#!/bin/bash
# Checks tests/inspect-installed.sh's PASS/FAIL logic against a known-good and
# known-bad inspection output, so a broken check cannot silently pass (DEF-026).
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
insp="$here/tests/inspect-installed.sh"
pass=0; fail=0
ok()  { pass=$((pass+1)); }
no()  { fail=$((fail+1)); echo "FAIL: $1"; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT

cat > "$w/good" <<'D'
== filesystems
/dev/sda1: vfat
/dev/sda2: ext4
== /etc/fstab
UUID=AAAA-BBBB  /boot/efi  vfat  umask=0077  0 2
UUID=1234       /          ext4  defaults,noatime,discard 0 1
== release
NAME="Kestrel OS"
VERSION="0.1.8"
BUILD_ID="202611290400-abc"
== EFI
/BOOT
/BOOT/BOOTX64.EFI
/debian
/debian/grubx64.efi
== sudoers.d
README
== lightdm autologin
#autologin-user=
== live/installer packages still installed
== diversions
/usr/share/alsa/ucm2/Intel/chtmax98090/HiFi.conf
/usr/share/alsa/ucm2/Intel/chtmax98090/HiFi.conf.debian
:
== kestrel files
kestrel-app
kestrel-usb-creator
kestrel-install-app
kestrel-usb-write
kestrel-flatpak-update.timer
fstrim.timer
hwdb-bin:
true
== identity
snakeoil-key:
false
== encryption
== ufw
ENABLED=yes
D
out=$(bash "$insp" --from-dump "$w/good" 2>&1); rc=$?
[ "$rc" = 0 ] && ok || { no "good sample passes"; echo "$out" | grep FAIL; }
[ "$(grep -c '^PASS' <<< "$out")" -ge 18 ] && ok || no "good sample runs every check"

# Each defect must be caught on its own.
expect_fail() { # label sed-expression
    sed -E "$2" "$w/good" > "$w/bad"
    o=$(bash "$insp" --from-dump "$w/bad" 2>&1); r=$?
    if [ "$r" != 0 ] && grep -q "^FAIL: $1" <<< "$o"; then ok; else no "catches: $1"; fi
}
expect_fail "EFI fallback loader"   '/BOOTX64/d'
expect_fail "GRUB EFI binary"       '/grubx64/d'
expect_fail "root filesystem"       '/ext4  defaults/d'
expect_fail "no live sudo rule"     's/^README$/README\nlive/'
expect_fail "live-boot removed"     's/^== live\/installer packages still installed$/&\nPackage: live-boot/'
expect_fail "installer settings removed" 's/^== live\/installer packages still installed$/&\nPackage: calamares-settings-debian/'
expect_fail "no automatic login"    's/^#autologin-user=$/autologin-user=testu/'
expect_fail "no snakeoil TLS key"   '/^snakeoil-key:$/{n;s/false/true/}'
expect_fail "keyboard hwdb compiled" '/^hwdb-bin:$/{n;s/true/false/}'
expect_fail "audio jack fallback"   '/HiFi.conf.debian/d'
expect_fail "USB Creator present"   '/^kestrel-usb-creator$/d'
expect_fail "ufw enabled"           's/ENABLED=yes/ENABLED=no/'
expect_fail "no SSH host keys"      's/^== identity$/&\n\/etc\/ssh\/ssh_host_ed25519_key/'
# guestfish's error text mentions the glob: that alone must not fail the check
sed 's/^== identity$/&\n*stdin*:34: libguestfs: error: ls0: opendir: \/etc\/ssh\/ssh_host_*: No such file or directory/' "$w/good" > "$w/sshglob"
o=$(bash "$insp" --from-dump "$w/sshglob" 2>&1); r=$?
[ "$r" = 0 ] && ok || no "SSH check ignores guestfish's own error text"
# an invalid guestfish command voids the whole run
sed 's/^== ufw$/&\ngrep-lines: unknown command/' "$w/good" > "$w/badcmd"
o=$(bash "$insp" --from-dump "$w/badcmd" 2>&1); r=$?
[ "$r" != 0 ] && grep -q "invalid command" <<< "$o" && ok || no "invalid guestfish command voids the run"

# Encrypted install: initramfs and key file must be root-only.
enc_block='/^== encryption$/a luks-1234 UUID=abcd /crypto_keyfile.bin luks,keyscript=/bin/cat\n-rw------- 1 0 0 31000000 Nov 29 04:00 initrd.img-6.12.118+deb13-amd64\n-rw------- 1 0 0 512 Nov 29 04:00 /crypto_keyfile.bin'
sed "$enc_block" "$w/good" > "$w/enc-good"
o=$(bash "$insp" --from-dump "$w/enc-good" 2>&1); r=$?
[ "$r" = 0 ] && grep -q "PASS: initramfs readable by root only" <<< "$o" && ok || no "encrypted good sample passes"
sed "$enc_block" "$w/good" | sed 's/^-rw------- 1 0 0 31000000/-rw-r--r-- 1 0 0 31000000/' > "$w/enc-bad"
o=$(bash "$insp" --from-dump "$w/enc-bad" 2>&1); r=$?
[ "$r" != 0 ] && grep -q "FAIL: initramfs readable by root only" <<< "$o" && ok || no "catches world-readable initramfs with key inside"

# Empty or failed inspection must never pass.
printf 'guestfish: no operating system was found on this disk\n' > "$w/none"
o=$(bash "$insp" --from-dump "$w/none" 2>&1); r=$?
[ "$r" != 0 ] && ok || no "incomplete output fails"
: > "$w/empty"
o=$(bash "$insp" --from-dump "$w/empty" 2>&1); r=$?
[ "$r" != 0 ] && ok || no "empty output fails"

echo "inspect tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
