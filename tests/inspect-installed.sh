#!/usr/bin/env bash
# Read-only inspection of a disk image produced by tests/qemu-install.sh.
# Prints what the installer left behind, then a PASS/FAIL list of checks.
# Usage: bash tests/inspect-installed.sh disk.qcow2
#        bash tests/inspect-installed.sh --from-dump FILE   (check logic only;
#        used by tests/test_inspect.sh)
set -uo pipefail
if [ "${1:-}" = --from-dump ]; then
    dump="${2:?dump file}"
else
DISK="${1:?usage: inspect-installed.sh disk.qcow2}"
[ -f "$DISK" ] || { echo "FAIL: no disk image"; exit 1; }
G=(sudo guestfish --ro -a "$DISK" -i)
# Encrypted installs: the test passphrase (VM only) unlocks every LUKS volume.
[ -n "${KESTREL_LUKS_KEY:-}" ] && G+=(--key "all:key:$KESTREL_LUKS_KEY")
dump=$(mktemp)
"${G[@]}" > "$dump" 2>&1 <<'GF'
echo "== filesystems"
-list-filesystems
-df-h
echo "== /etc/fstab"
-cat /etc/fstab
echo "== release"
-cat /etc/kestrel/release
-cat /etc/os-release
echo "== EFI"
-mount-ro /dev/sda1 /boot/efi
-find /boot/efi/EFI
echo "== /etc/default/grub"
-cat /etc/default/grub
echo "== sudoers.d"
-ls /etc/sudoers.d
echo "== users (uid >= 1000)"
-grep ":[0-9][0-9][0-9][0-9]:" /etc/passwd
-grep ^sudo: /etc/group
echo "== lightdm autologin"
-grep autologin /etc/lightdm/lightdm.conf
echo "== live/installer packages still installed"
-egrep "^Package: (calamares|live-boot|live-config|user-setup|calamares-settings-debian)$" /var/lib/dpkg/status
echo "== diversions"
-cat /var/lib/dpkg/diversions
echo "== kestrel files"
-ls /usr/local/bin
-ls /usr/local/sbin
-ls /etc/systemd/system/timers.target.wants
-cat /etc/apt/apt.conf.d/52kestrel-unattended-upgrades
echo "hwdb-bin:"
-is-file /etc/udev/hwdb.bin
echo "== identity"
-cat /etc/hostname
-filesize /etc/machine-id
-glob ls /etc/ssh/ssh_host_*
echo "snakeoil-key:"
-is-file /etc/ssl/private/ssl-cert-snakeoil.key
echo "== encryption"
-cat /etc/crypttab
-ll /boot
-ll /crypto_keyfile.bin
echo "== ufw"
-grep ^ENABLED /etc/ufw/ufw.conf
GF
if grep -q "no operating system was found" "$dump"; then
    cat "$dump"; echo "FAIL: no installed system on the disk (did the installation run?)"; exit 1
fi
fi
cat "$dump"
echo
echo "== checks"
fail=0
pass() { echo "PASS: $1"; }
bad()  { echo "FAIL: $1"; fail=1; }
# has LABEL REGEX: the dump must contain REGEX
has()  { if grep -qE -- "$2" "$dump"; then pass "$1"; else bad "$1"; fi; }
# lacks LABEL REGEX: the dump must not contain REGEX
lacks() { if grep -qE -- "$2" "$dump"; then bad "$1"; else pass "$1"; fi; }
# value after a "name:" marker line (guestfish prints true/false on the next line)
after() { grep -A1 -- "^$1:\$" "$dump" | sed -n 2p; }
# Sanity: the dump must come from a real inspection, or every check is void.
grep -q '^== /etc/fstab$' "$dump" || { echo "FAIL: inspection output incomplete"; exit 1; }
# A guestfish command the tool doesn't know means a check silently read nothing.
if grep -qE 'unknown command|syntax error' "$dump"; then
    grep -E 'unknown command|syntax error' "$dump"; echo "FAIL: inspection script used an invalid command (results void)"; exit 1
fi
has   "root filesystem in fstab"                 '[[:space:]]/[[:space:]]+ext4'
has   "EFI partition in fstab"                   '/boot/efi[[:space:]]+vfat'
has   "Kestrel release file"                     '^KESTREL_|^NAME="?Kestrel'
has   "GRUB EFI binary installed"                '^/[Dd]ebian/grubx64\.efi$'
has   "EFI fallback loader (survives lost NVRAM)" '^/(BOOT|boot)/(BOOTX64|bootx64)\.(EFI|efi)$'
has   "audio jack fallback diversion kept"       'chtmax98090/HiFi\.conf\.debian'
has   "flatpak update timer enabled"             '^kestrel-flatpak-update\.timer$'
has   "kestrel-install-app present"              '^kestrel-install-app$'
has   "USB Creator present"                      '^kestrel-usb-creator$'
has   "ufw enabled"                              '^ENABLED=yes'
lacks "no live sudo rule"                        '^live$'
lacks "installer settings removed"               '^Package: calamares-settings-debian$'
lacks "live-boot removed"                        '^Package: live-boot$'
lacks "live-config removed"                      '^Package: live-config$'
lacks "no SSH host keys"                         '^/etc/ssh/ssh_host_'
lacks "no automatic login"                       '^autologin-user=[^[:space:]]'
# Encrypted installs keep an unlock key inside the initramfs, so every initramfs
# and the key file must be readable by root only (CVE-2019-13179).
if grep -qE '^[^#[:space:]]+[[:space:]]+UUID=' <(sed -n '/^== encryption$/,/^== ufw$/p' "$dump"); then
    lsl() { grep -E '^[-l][rwxsStT-]{9}[.+]? ' "$dump"; }   # file-listing lines only
    if lsl | grep -E 'initrd\.img' | grep -qvE '^-rw-------'; then bad "initramfs readable by root only (encrypted)"; else pass "initramfs readable by root only (encrypted)"; fi
    if ! lsl | grep -qE 'crypto_keyfile\.bin' || lsl | grep -E 'crypto_keyfile\.bin' | grep -qvE '^-r[w-]-------'; then bad "unlock key file readable by root only"; else pass "unlock key file readable by root only"; fi
fi
[ "$(after snakeoil-key)" = false ] && pass "no snakeoil TLS key" || bad "no snakeoil TLS key"
[ "$(after hwdb-bin)" = true ] && pass "keyboard hwdb compiled" || bad "keyboard hwdb compiled"
exit $fail
