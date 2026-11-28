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
# What this proves: the ISO boots to a graphical screen in a VM.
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
boot_one() {
    local mode="$1" sock="$SOCK_DIR/qmp-$1.sock" extra=()
    [ "$mode" = uefi ] && { [ -n "$OVMF" ] || { echo "SKIP uefi: OVMF not found"; return 0; }; extra=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF"); }
    rm -f "$sock"
    qemu-system-x86_64 -accel "$ACCEL" -m 4096 -smp 2 -cpu Westmere \
        -cdrom "$ISO" -boot d -vga std -display none \
        -qmp "unix:$sock,server,nowait" -no-reboot "${extra[@]}" &
    local pid=$!
    local t
    for t in 60 120 "$WAIT"; do
        sleep $(( t == 60 ? 60 : (t == 120 ? 60 : WAIT - 120) ))
        kill -0 "$pid" 2>/dev/null || { echo "FAIL $mode: QEMU exited before ${t}s"; rc_all=1; return; }
        printf '{"execute":"qmp_capabilities"}{"execute":"screendump","arguments":{"filename":"%s"}}' \
            "$OUT/$mode-${t}s.ppm" | timeout 5 socat - "UNIX-CONNECT:$sock" >/dev/null 2>&1 || true
    done
    kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    # A black or uniform final frame means no desktop was drawn.
    python3 - "$OUT/$mode-${WAIT}s.ppm" "$mode" <<'PY' || rc_all=1
import sys
try:
    from PIL import Image, ImageStat
    im = Image.open(sys.argv[1]).convert("L")
    sd = ImageStat.Stat(im).stddev[0]
    im.convert("RGB").save(sys.argv[1].replace(".ppm", ".png"))
    print(f"{'PASS' if sd > 8 else 'FAIL'} {sys.argv[2]}: final screen stddev={sd:.1f} (needs > 8)")
    sys.exit(0 if sd > 8 else 1)
except FileNotFoundError:
    print(f"FAIL {sys.argv[2]}: no screenshot captured"); sys.exit(1)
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
