#!/usr/bin/env bash
# =============================================================================
# Kestrel OS - end-to-end installer test in a virtual machine.
#
# Boots the ISO (UEFI, 4 GiB RAM, Westmere CPU like the N3060) with a blank
# 29 GiB disk (the Chromebook's eMMC size), drives the live desktop and the
# Calamares installer with keystrokes and mouse clicks as a person would,
# then reboots from the disk and logs in. Every step is photographed.
#
# Usage: bash tests/qemu-install.sh image.iso steps-file [out-dir]
#
# Steps file, one action per line ('#' comments allowed):
#   wait N            sleep N seconds
#   key COMBO         QEMU qcodes joined by '-', e.g. ret, alt-n, ctrl-alt-t
#   type TEXT         type text (a-z 0-9 space . - / _ = | : > ~ , & ; and A-Z)
#   click X Y         left-click at screen pixel X,Y (1280x800 assumed)
#   move X Y          move the pointer to X,Y without clicking
#   shot NAME         save screenshot NAME.png
#   boot-disk         power off, boot from the installed disk (keep NVRAM)
#   boot-disk-fresh   power off, boot from disk with blank NVRAM (as if the
#                     firmware had lost its boot entries)
#   expect-alive      fail if the VM has stopped
#   host CMD          run CMD on the test machine (e.g. publish a test update)
#
# What this proves: the installer completes on a disk of the target's size,
# and the installed system boots (with and without its NVRAM boot entry) to
# the login screen and desktop in a VM. What it does NOT prove: anything about
# the Chromebook's own firmware, eMMC controller or peripherals.
# =============================================================================
set -uo pipefail
ISO="${1:?usage: qemu-install.sh image.iso steps-file [out-dir]}"
STEPS="${2:?steps file}"
OUT="${3:-$(dirname "$ISO")/install-test}"
mkdir -p "$OUT"
W=1280; H=800
WORK="$(mktemp -d)"
SOCK="$WORK/qmp.sock"
DISK="$OUT/disk.qcow2"
ACCEL="tcg"; [ -w /dev/kvm ] && ACCEL="kvm"
CODE=""; VARS_TEMPLATE=""
if [ -r /usr/share/OVMF/OVMF_CODE_4M.fd ]; then
    CODE=/usr/share/OVMF/OVMF_CODE_4M.fd; VARS_TEMPLATE=/usr/share/OVMF/OVMF_VARS_4M.fd
fi
[ -n "$CODE" ] || { echo "FAIL: OVMF (4M) firmware not found"; exit 1; }
cp "$VARS_TEMPLATE" "$WORK/vars.fd"
qemu-img create -f qcow2 "$DISK" 29G >/dev/null
PID=""; n=0; rc=0

qmp() {
    printf '{"execute":"qmp_capabilities"}%s' "$1" | timeout 5 socat - "UNIX-CONNECT:$SOCK" >/dev/null 2>&1 || true
}
start_vm() { # start_vm cdrom|disk
    local media=()
    [ "$1" = cdrom ] && media=(-cdrom "$ISO" -boot d)
    rm -f "$SOCK"
    qemu-system-x86_64 -accel "$ACCEL" -m 4096 -smp 2 -cpu Westmere \
        -drive "if=pflash,format=raw,readonly=on,file=$CODE" \
        -drive "if=pflash,format=raw,file=$WORK/vars.fd" \
        -drive "file=$DISK,if=virtio,format=qcow2" "${media[@]}" \
        -device qemu-xhci -device usb-tablet -vga std -display none \
        -qmp "unix:$SOCK,server,nowait" -no-reboot &
    PID=$!
    sleep 3
}
stop_vm() {
    [ -n "$PID" ] || return 0
    qmp '{"execute":"quit"}'
    for _ in 1 2 3 4 5; do kill -0 "$PID" 2>/dev/null || break; sleep 1; done
    kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; PID=""
}
shot() {
    n=$((n + 1))
    local f; f=$(printf '%s/%02d-%s.ppm' "$OUT" "$n" "$1")
    qmp "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$f\"}}"
}
key() {
    local keys="" k parts
    IFS='-' read -r -a parts <<< "$1"
    for k in "${parts[@]}"; do keys="$keys{\"type\":\"qcode\",\"data\":\"$k\"},"; done
    qmp "{\"execute\":\"send-key\",\"arguments\":{\"keys\":[${keys%,}]}}"
    sleep 0.15
}
type_text() {
    local s="$1" i c q
    for ((i = 0; i < ${#s}; i++)); do
        c="${s:i:1}"
        case "$c" in
            [a-z0-9]) q="$c" ;;
            [A-Z]) q="shift-${c,,}" ;;
            ' ') q="spc" ;; .) q="dot" ;; -) q="minus" ;; /) q="slash" ;; =) q="equal" ;;
            _) q="shift-minus" ;; '|') q="shift-backslash" ;; :) q="shift-semicolon" ;;
            '>') q="shift-dot" ;; '~') q="shift-grave_accent" ;; ,) q="comma" ;;
            '&') q="shift-7" ;; ';') q="semicolon" ;;
            *) echo "WARN: cannot type '$c'"; continue ;;
        esac
        key "$q"
    done
}
move_to() {
    local ax=$(( $1 * 32767 / (W - 1) )) ay=$(( $2 * 32767 / (H - 1) ))
    qmp "{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[{\"type\":\"abs\",\"data\":{\"axis\":\"x\",\"value\":$ax}},{\"type\":\"abs\",\"data\":{\"axis\":\"y\",\"value\":$ay}}]}}"
}
click() {
    local ax=$(( $1 * 32767 / (W - 1) )) ay=$(( $2 * 32767 / (H - 1) ))
    qmp "{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[{\"type\":\"abs\",\"data\":{\"axis\":\"x\",\"value\":$ax}},{\"type\":\"abs\",\"data\":{\"axis\":\"y\",\"value\":$ay}}]}}"
    sleep 0.3
    qmp '{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"down":true,"button":"left"}}]}}'
    sleep 0.1
    qmp '{"execute":"input-send-event","arguments":{"events":[{"type":"btn","data":{"down":false,"button":"left"}}]}}'
}

echo "Accelerator: $ACCEL"
start_vm cdrom
while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"; line="${line%"${line##*[![:space:]]}"}"
    [ -z "$line" ] && continue
    cmd="${line%% *}"; arg="${line#* }"; [ "$arg" = "$line" ] && arg=""
    echo "step: $line"
    case "$cmd" in
        wait) sleep "$arg" ;;
        key) key "$arg" ;;
        type) type_text "$arg" ;;
        click) read -r x y <<< "$arg"; click "$x" "$y" ;;
        move) read -r x y <<< "$arg"; move_to "$x" "$y" ;;
        shot) shot "$arg" ;;
        boot-disk) stop_vm; start_vm disk ;;
        boot-disk-fresh) stop_vm; cp "$VARS_TEMPLATE" "$WORK/vars.fd"; start_vm disk ;;
        host) bash -c "$arg" || { echo "FAIL: host step: $arg"; rc=1; break; } ;;
        expect-alive) kill -0 "$PID" 2>/dev/null || { echo "FAIL: VM stopped before: $line"; rc=1; break; } ;;
        *) echo "FAIL: unknown step '$cmd'"; rc=1; break ;;
    esac
done < "$STEPS"
shot final
stop_vm

python3 - "$OUT" <<'PY' || true
import glob, os, sys
from PIL import Image
for p in sorted(glob.glob(os.path.join(sys.argv[1], "*.ppm"))):
    Image.open(p).convert("RGB").save(p[:-4] + ".png"); os.remove(p)
PY
echo "Screenshots: $OUT"
exit $rc
