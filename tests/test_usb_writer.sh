#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Safety tests for kestrel-usb-write (D-24) with simulated disks.
# The helper must refuse anything that is not a removable USB whole disk,
# anything holding the running system, and images that don't fit.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
helper="$here/config/includes.chroot/usr/local/sbin/kestrel-usb-write"
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }

w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin"
cp "$helper" "$w/helper"; helper="$w/helper"
# Test mode is (rightly) refused for root, so run unprivileged.
as_user=(); [ "$(id -u)" -eq 0 ] && as_user=(setpriv --reuid=65534 --regid=65534 --clear-groups)
log="$w/calls"
head -c 3000000 /dev/zero > "$w/small.iso"     # 3 MB image

cat > "$w/bin/lsblk" <<'S'
#!/bin/bash
echo "lsblk $*" >> "$CALLS"
args="$*"; dev="${*: -1}"
case "$args" in
  *-dnbP*) echo "$FAKE_INFO" ;;
  *-nslo*) tr ';' '\n' <<< "$FAKE_ANCESTORS" | sed -n "s#^${dev}=##p" | tr ' ' '\n' ;;
  *NAME,TYPE,MOUNTPOINTS*) echo "${FAKE_MOUNTS:-}" ;;
  *NAME,MOUNTPOINT*) echo "${FAKE_MOUNTS:-}" ;;
esac
S
cat > "$w/bin/findmnt" <<'S'
#!/bin/bash
mp="${*: -1}"
tr ';' '\n' <<< "$FAKE_FINDMNT" | sed -n "s#^${mp}=##p"
S
cat > "$w/bin/dd" <<'S'
#!/bin/bash
echo "dd $*" >> "$CALLS"
printf '1000000 bytes (1 MB) copied\r3000000 bytes (3 MB) copied\n' >&2
exit "${DD_RC:-0}"
S
cat > "$w/bin/cmp" <<'S'
#!/bin/bash
echo "cmp $*" >> "$CALLS"; exit "${CMP_RC:-0}"
S
printf '#!/bin/bash\necho "umount $*" >> "$CALLS"\n' > "$w/bin/umount"
printf '#!/bin/bash\nexit 0\n' > "$w/bin/sync"
chmod +x "$w/bin/"*; chmod -R a+rX "$w"; chmod a+w "$w" "$log" 2>/dev/null; : > "$log"; chmod a+rw "$log"

USB='TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="16000000000"'
SYS_FINDMNT='/=/dev/mmcblk0p2;/boot/efi=/dev/mmcblk0p1'
SYS_ANC='/dev/mmcblk0p2=mmcblk0p2 mmcblk0;/dev/mmcblk0p1=mmcblk0p1 mmcblk0'

run() { # run MODE DEV [IMAGE]  -> sets out, rc
    : > "$log"
    out=$("${as_user[@]}" env CALLS="$log" KESTREL_USB_TEST=1 PATH="$w/bin:/usr/bin:/bin" \
          FAKE_INFO="${INFO-$USB}" FAKE_FINDMNT="${FM-$SYS_FINDMNT}" FAKE_ANCESTORS="${ANC-$SYS_ANC}" \
          FAKE_MOUNTS="${MOUNTS-}" DD_RC="${DDRC-0}" CMP_RC="${CMPRC-0}" \
          bash "$helper" "$1" "${3:-$w/small.iso}" "$2" 2>&1); rc=$?
}
reset() { unset INFO FM ANC MOUNTS DDRC CMPRC; }

# --- accepted -------------------------------------------------------------
reset; run check /dev/sdb
t "USB stick accepted" '[ "$rc" = 0 ]'
reset; INFO='TYPE="disk" TRAN="" RM="1" HOTPLUG="0" RO="0" SIZE="8000000000"'; run check /dev/sdc
t "removable card reader accepted" '[ "$rc" = 0 ]'

# --- refused: wrong kind of device --------------------------------------
reset; run check /dev/mmcblk0
t "eMMC (internal disk) refused by name" '[ "$rc" = 3 ]'
reset; run check /dev/nvme0n1
t "NVMe refused" '[ "$rc" = 3 ]'
reset; run check /dev/sdb1
t "partition refused (whole disks only)" '[ "$rc" = 3 ]'
reset; run check "/dev/sdb;rm -rf /"
t "odd device string refused" '[ "$rc" = 3 ]'
reset; INFO='TYPE="disk" TRAN="sata" RM="0" HOTPLUG="0" RO="0" SIZE="500000000000"'; run check /dev/sda
t "internal SATA disk refused" '[ "$rc" = 3 ]'
reset; INFO='TYPE="part" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="16000000000"'; run check /dev/sdb
t "non-disk type refused" '[ "$rc" = 3 ]'
reset; INFO='TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="1" SIZE="16000000000"'; run check /dev/sdb
t "write-protected stick refused" '[ "$rc" = 3 ]'
reset; INFO='TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="0"'; run check /dev/sdb
t "empty card reader refused" '[ "$rc" = 3 ]'

# --- refused: holds the running system ----------------------------------
reset; FM='/=/dev/sdb2'; ANC='/dev/sdb2=sdb2 sdb'; run check /dev/sdb
t "disk with the running / refused" '[ "$rc" = 3 ] && grep -q "running system" <<< "$out"'
reset; FM='/=overlay;/run/live/medium=/dev/sdb1'; ANC='/dev/sdb1=sdb1 sdb'; run check /dev/sdb
t "live USB (Kestrel's own stick) refused" '[ "$rc" = 3 ]'
reset; FM='/=/dev/mapper/root'; ANC='/dev/mapper/root=root sdb3 sdb'; run check /dev/sdb
t "encrypted root on the stick refused" '[ "$rc" = 3 ]'
reset; MOUNTS='sdb1 part [SWAP]'; run check /dev/sdb
t "stick used as swap refused" '[ "$rc" = 3 ]'

# --- refused: image -------------------------------------------------------
reset; run check /dev/sdb "$w/missing.iso"
t "missing image refused" '[ "$rc" = 4 ]'
reset; : > "$w/empty.iso"; run check /dev/sdb "$w/empty.iso"
t "empty image refused" '[ "$rc" = 4 ]'
reset; INFO='TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="1000000"'; run check /dev/sdb
t "image larger than stick refused" '[ "$rc" = 4 ]'

# --- check mode never writes ----------------------------------------------
reset; run check /dev/sdb
t "check mode does not call dd" '! grep -q "^dd" "$log"'

# --- write ----------------------------------------------------------------
reset; MOUNTS='sdb1 /media/kestrel/STICK'; run write /dev/sdb
t "write succeeds" '[ "$rc" = 0 ]'
t "mounted partition unmounted first" 'grep -q "^umount /dev/sdb1" "$log"'
t "dd writes image to the device" 'grep -q "^dd if=$w/small.iso of=/dev/sdb bs=4M oflag=direct conv=fsync status=progress" "$log"'
t "copy compared byte-for-byte" 'grep -q "^cmp -n 3000000 $w/small.iso /dev/sdb" "$log"'
t "progress reaches 100" 'grep -qx 100 <<< "$out"'
t "progress values are 0-100" 'grep -E "^[0-9]+$" <<< "$out" | awk "\$1>100{bad=1} END{exit bad}"'
reset; DDRC=1; run write /dev/sdb
t "dd failure reported (exit 5)" '[ "$rc" = 5 ] && ! grep -qx 100 <<< "$out"'
reset; CMPRC=1; run write /dev/sdb
t "verification mismatch reported (exit 6)" '[ "$rc" = 6 ]'
reset; INFO='TYPE="disk" TRAN="sata" RM="0" HOTPLUG="0" RO="0" SIZE="500000000000"'; run write /dev/sda
t "unsafe target never reaches dd" '[ "$rc" = 3 ] && ! grep -q "^dd" "$log"'

# --- privilege -------------------------------------------------------------
out=$("${as_user[@]}" bash "$helper" check "$w/small.iso" /dev/sdb 2>&1); rc=$?
t "refuses to run unprivileged without test mode" '[ "$rc" = 1 ] && grep -q "must run as root" <<< "$out"'
if [ "$(id -u)" -eq 0 ]; then
    out=$(KESTREL_USB_TEST=1 PATH="$w/bin:/usr/bin:/bin" bash "$helper" check "$w/small.iso" /dev/sdb 2>&1); rc=$?
    t "root ignores test mode (block-device check still applies)" '[ "$rc" = 3 ] && grep -q "not a block device" <<< "$out"' 
fi

echo "usb writer tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
