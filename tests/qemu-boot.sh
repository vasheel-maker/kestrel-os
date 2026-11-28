#!/usr/bin/env bash
# =============================================================================
# Kestrel OS - virtual machine boot smoke test (brief section 29, stage 1)
# Boots the exact ISO in QEMU with the target's constraints (4 GiB RAM,
# 2 CPUs, a Westmere CPU model: SSE4.2 + AES-NI, no AVX, matching the
# target's Celeron N3060), in BIOS and UEFI mode, and captures screenshots.
#
# Usage: bash tests/qemu-boot.sh image.iso [seconds-to-wait]
# Needs: qemu-system-x86_64, ovmf (for UEFI); KVM strongly recommended.
#
# What this proves: the ISO boots past its menu to a full-resolution
# graphical screen in a VM (screenshots must still be reviewed by a person).
# What it does NOT prove: installation, installed-system boot, or anything
# about the Chromebook's real hardware. Those are separate stages.
# =============================================================================
set -uo pipefail
ISO="${1:?usage: qemu-boot.sh image.iso [seconds]}"
WAIT="${2:-240}"
OUT="$(dirname "$ISO")/vm-tests"
mkdir -p "$OUT" 2>/dev/null && [ -w "$OUT" ] || OUT="$(mktemp -d)/vm-tests"
mkdir -p "$OUT" || { echo "FAIL: cannot create output folder"; exit 1; }
SOCK_DIR="$(mktemp -d)"   # short path: UNIX socket paths are length-limited
ACCEL="tcg"; [ -w /dev/kvm ] && ACCEL="kvm"
OVMF=""
for f in /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_CODE.fd /usr/share/ovmf/OVMF.fd; do
    [ -r "$f" ] && { OVMF="$f"; break; }
done

rc_all=0

qmp() { # qmp SOCKET JSON-COMMAND
    printf '{"execute":"qmp_capabilities"}%s' "$2" | timeout 5 socat - "UNIX-CONNECT:$1" >/dev/null 2>&1 || true
}
shot() { qmp "$1" "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$2\"}}"; }

boot_one() {
    local mode="$1" sock="$SOCK_DIR/qmp-$1.sock" extra=()
    [ "$mode" = uefi ] && { [ -n "$OVMF" ] || { echo "SKIP uefi: OVMF not found"; return 0; }; extra=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF"); }
    rm -f "$sock"
    qemu-system-x86_64 -accel "$ACCEL" -m 4096 -smp 2 -cpu Westmere \
        -cdrom "$ISO" -boot d -vga std -display none \
        -qmp "unix:$sock,server,nowait" -no-reboot "${extra[@]}" &
    local pid=$!
    sleep 15
    kill -0 "$pid" 2>/dev/null || { echo "FAIL $mode: QEMU exited during start-up"; rc_all=1; return; }
    shot "$sock" "$OUT/$mode-0-menu.ppm"
    # Choose the default "Live system" entry, as a person would.
    qmp "$sock" '{"execute":"send-key","arguments":{"keys":[{"type":"qcode","data":"ret"}]}}'
    sleep 45;  shot "$sock" "$OUT/$mode-1-60s.ppm"
    sleep 60;  shot "$sock" "$OUT/$mode-2-120s.ppm"
    sleep $(( WAIT > 120 ? WAIT - 120 : 0 ))
    kill -0 "$pid" 2>/dev/null || { echo "FAIL $mode: QEMU exited before ${WAIT}s"; rc_all=1; return; }
    shot "$sock" "$OUT/$mode-3-final.ppm"
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    # Pass only if the final screen differs from the boot menu, is not blank,
    # and is at least 1024 px wide (the menus are 640x480 / 800x600).
    python3 - "$OUT/$mode-0-menu.ppm" "$OUT/$mode-3-final.ppm" "$mode" <<'PY' || rc_all=1
import sys
from PIL import Image, ImageChops, ImageStat
menu_p, final_p, mode = sys.argv[1:4]
try:
    final = Image.open(final_p).convert("RGB")
except FileNotFoundError:
    print(f"FAIL {mode}: no final screenshot"); sys.exit(1)
try:
    menu = Image.open(menu_p).convert("RGB")
    same = menu.size == final.size and ImageChops.difference(menu, final).getbbox() is None
except FileNotFoundError:
    same = False
sd = ImageStat.Stat(final.convert("L")).stddev[0]
w, h = final.size
ok = (not same) and sd > 8 and w >= 1024
print(f"{'PASS' if ok else 'FAIL'} {mode}: final {w}x{h}, stddev={sd:.1f}, changed_from_menu={not same}")
sys.exit(0 if ok else 1)
PY
}

echo "Accelerator: $ACCEL (tcg is ~10x slower; increase wait time)"
boot_one bios
boot_one uefi
# Convert every captured frame to PNG for human review.
python3 - "$OUT" <<'PY' || true
import glob, os, sys
from PIL import Image
for p in glob.glob(os.path.join(sys.argv[1], "*.ppm")):
    Image.open(p).convert("RGB").save(p[:-4] + ".png"); os.remove(p)
PY
echo "Screenshots: $OUT  (review them - a passing pixel test is not a usability check)"
exit $rc_all
