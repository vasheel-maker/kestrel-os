#!/usr/bin/env bash
# Read-only inspection of a disk image produced by tests/qemu-install.sh.
# Prints what the installer left behind, then a PASS/FAIL list of checks.
# Usage: bash tests/inspect-installed.sh disk.qcow2
set -uo pipefail
DISK="${1:?usage: inspect-installed.sh disk.qcow2}"
[ -f "$DISK" ] || { echo "FAIL: no disk image"; exit 1; }
G=(sudo guestfish --ro -a "$DISK" -i)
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
-find /boot/efi/EFI
echo "== /etc/default/grub"
-cat /etc/default/grub
echo "== sudoers.d"
-ls /etc/sudoers.d
echo "== users (uid >= 1000)"
-grep-lines ":[0-9][0-9][0-9][0-9]:" /etc/passwd
-grep ^sudo: /etc/group
echo "== lightdm autologin"
-grep-lines autologin /etc/lightdm/lightdm.conf
echo "== live/installer packages still installed"
-grep-lines "^Package: \(calamares\|live-boot\|live-config\|user-setup\|calamares-settings-debian\)$" /var/lib/dpkg/status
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
echo "== ufw"
-grep-lines ^ENABLED /etc/ufw/ufw.conf
GF
cat "$dump"
echo
echo "== checks"
fail=0
after() { grep -A1 -- "^$1:" "$dump" | tail -n1; }
chk() { if grep -qiE -- "$2" "$dump"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }
nafter() { grep -A1 -- "^$1:" "$dump" | tail -n1; }
chk() { if grep -qiE -- "$2" "$dump"; then echo "FAIL: $1"; fail=1; else echo "PASS: $1"; fi; }
chk  "root filesystem in fstab"            '[[:space:]]/[[:space:]]+ext4'
chk  "EFI partition in fstab"              '/boot/efi[[:space:]]+vfat'
chk  "Kestrel release file"                'KESTREL|Kestrel'
chk  "GRUB EFI binary installed"           '/[a-zA-Z]+/grubx64\.efi|/[a-zA-Z]+/shimx64\.efi'
chk  "EFI fallback loader (survives lost NVRAM)" '/BOOT/BOOTX64\.EFI'
chk  "audio jack fallback diversion kept"  'chtmax98090/HiFi\.conf'
chk  "flatpak update timer enabled"        'kestrel-flatpak-update\.timer'
chk  "kestrel-install-app present"         'kestrel-install-app'
chk  "ufw enabled"                         '^ENABLED=yes'
nchk "no live sudoers file"                '^live$'
nchk "no installer left installed"         '^Package: calamares$'
nchk "no live-boot left installed"         '^Package: live-boot$'
[ "$(after snakeoil-key)" = false ] && echo "PASS: no snakeoil TLS key" || { echo "FAIL: no snakeoil TLS key"; fail=1; }
[ "$(after hwdb-bin)" = true ] && echo "PASS: keyboard hwdb compiled" || { echo "FAIL: keyboard hwdb compiled"; fail=1; }
nchk "no SSH host keys"                    'ssh_host_'
exit $fail
