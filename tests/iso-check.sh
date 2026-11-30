#!/usr/bin/env bash
# =============================================================================
# Kestrel OS - ISO structural and integrity verification (brief section 28)
# Usage: bash tests/iso-check.sh path/to/image.iso [--full]
#   --full  also extracts the whole SquashFS (slow, needs ~6 GB free)
# Writes a Markdown report to stdout. Exit status 0 only if every check passes.
# Requires: xorriso, unsquashfs, file, fdisk; lsinitramfs optional.
# =============================================================================
set -uo pipefail
ISO="${1:?usage: iso-check.sh image.iso [--full]}"
FULL=0; [ "${2:-}" = "--full" ] && FULL=1

PASS=0; FAIL=0; WARN=0
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

ok()   { echo "| PASS | $1 | ${2:-} |"; PASS=$((PASS+1)); }
bad()  { echo "| FAIL | $1 | ${2:-} |"; FAIL=$((FAIL+1)); }
warn() { echo "| WARN | $1 | ${2:-} |"; WARN=$((WARN+1)); }
check() { local name="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name" "command: $*"; fi; }

# Extract a single file from the ISO into $WORK (path relative to ISO root).
iso_get() { xorriso -osirrox on -indev "$ISO" -extract "/$1" "$WORK/$(basename "$1")" >/dev/null 2>&1; }
iso_has() { xorriso -indev "$ISO" -find "/$1" -maxdepth 0 2>/dev/null | grep -q .; }

echo "# ISO structural verification"
echo
echo "- Image: \`$(basename "$ISO")\`"
echo "- Checked (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
echo
echo "| Result | Check | Detail |"
echo "|---|---|---|"

# --- 1. File-level -----------------------------------------------------------
if [ -f "$ISO" ]; then ok "ISO file exists"; else bad "ISO file exists"; echo; echo "**Result: FAIL**"; exit 1; fi
SIZE=$(stat -c %s "$ISO")
if [ "$SIZE" -gt $((700*1024*1024)) ] && [ "$SIZE" -lt $((4*1024*1024*1024)) ]; then
    ok "Size plausible (0.7-4 GiB)" "$SIZE bytes"
else
    bad "Size plausible (0.7-4 GiB)" "$SIZE bytes"
fi
FT="$(file -b "$ISO")"
case "$FT" in *"ISO 9660"*) ok "ISO 9660 filesystem signature" "$FT" ;; *) bad "ISO 9660 filesystem signature" "$FT" ;; esac
case "$FT" in *"DOS/MBR boot sector"*|*"bootable"*) ok "Hybrid MBR boot sector present (USB boot)" ;; *) bad "Hybrid MBR boot sector present (USB boot)" "$FT" ;; esac

# --- 2. Boot records ---------------------------------------------------------
ELT="$(xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null)"
grep -qi "El Torito boot img.*BIOS" <<< "$ELT" && ok "El Torito BIOS boot entry" || bad "El Torito BIOS boot entry"
grep -qi "El Torito boot img.*UEFI" <<< "$ELT" && ok "El Torito UEFI boot entry" || bad "El Torito UEFI boot entry"
SYS="$(xorriso -indev "$ISO" -report_system_area plain 2>/dev/null)"
grep -qiE "MBR|isohybrid" <<< "$SYS" && ok "System area: MBR/isohybrid structure" || bad "System area: MBR/isohybrid structure"
PT="$(fdisk -l "$ISO" 2>/dev/null)"
grep -qE "EFI|ef " <<< "$PT" && ok "Partition table exposes EFI partition" || warn "Partition table exposes EFI partition" "not found by fdisk; UEFI boot via El Torito only"

# --- 3. Required files ---------------------------------------------------------
for f in live/filesystem.squashfs EFI/boot/bootx64.efi boot/grub/grub.cfg isolinux/isolinux.bin isolinux/isolinux.cfg; do
    if iso_has "$f"; then ok "Present: /$f"; else bad "Present: /$f"; fi
done
KERNELS="$(xorriso -indev "$ISO" -find /live -name 'vmlinuz*' 2>/dev/null | tr -d "'")"
INITRDS="$(xorriso -indev "$ISO" -find /live -name 'initrd.img*' 2>/dev/null | tr -d "'")"
[ -n "$KERNELS" ] && ok "Kernel present" "$KERNELS" || bad "Kernel present"
[ -n "$INITRDS" ] && ok "initramfs present" "$INITRDS" || bad "initramfs present"

# --- 4. Boot menu entries reference existing files ---------------------------
iso_get boot/grub/grub.cfg
for p in $(grep -hoE '/live/[^ ]+' "$WORK/grub.cfg" 2>/dev/null | sort -u); do
    if iso_has "${p#/}"; then ok "GRUB reference exists: $p"; else bad "GRUB reference exists: $p"; fi
done
grep -qiE 'menuentry' "$WORK/grub.cfg" 2>/dev/null && ok "GRUB menu has entries" || bad "GRUB menu has entries"

# --- 5. SquashFS --------------------------------------------------------------
iso_get live/filesystem.squashfs
SQ="$WORK/filesystem.squashfs"
if unsquashfs -s "$SQ" >"$WORK/sq.super" 2>&1; then
    ok "SquashFS superblock readable" "$(grep -m1 -i 'compression' "$WORK/sq.super")"
else
    bad "SquashFS superblock readable"
fi
unsquashfs -lls "$SQ" > "$WORK/sq.list" 2>/dev/null && ok "SquashFS directory listing readable" "$(wc -l < "$WORK/sq.list") entries" || bad "SquashFS directory listing readable"

must_contain() { grep -qE "$2" "$WORK/sq.list" && ok "Live FS contains: $1" || bad "Live FS contains: $1"; }
must_contain "Wi-Fi firmware (iwlwifi-7265D)"  'lib/firmware/iwlwifi-7265D-[0-9]+\.ucode'
must_contain "Bluetooth firmware (ibt-hw-37.8)" 'lib/firmware/intel/ibt-hw-37\.8'
must_contain "SST audio firmware (22a8)"       'lib/firmware/intel/fw_sst_22a8\.bin'
must_contain "wireless regulatory database"    'lib/firmware/regulatory\.db'
must_contain "Calamares installer"             'usr/bin/calamares$'
must_contain "Xfce session"                    'usr/bin/xfce4-session$'
must_contain "NetworkManager"                  'usr/sbin/NetworkManager$'
must_contain "BlueZ"                           'usr/libexec/bluetooth/bluetoothd$|usr/lib/bluetooth/bluetoothd$'
must_contain "PipeWire"                        'usr/bin/pipewire$'
must_contain "Flatpak"                         'usr/bin/flatpak$'
must_contain "Flathub remote configured"       'var/lib/flatpak/repo/config$'
must_contain "VLC media player"                'usr/bin/vlc$'
must_contain "Chrome/Zoom one-click installer"  'usr/local/sbin/kestrel-install-app$'
must_contain "USB Creator"                      'usr/local/bin/kestrel-usb-creator$'
must_contain "GNOME Software PackageKit plugin" 'gnome-software/plugins-[0-9]+/libgs_plugin_packagekit\.so$'
must_contain "LibreOffice Writer"              'usr/lib/libreoffice/program/swriter$'
must_contain "Tablet: rotation helper"         'usr/local/bin/kestrel-autorotate$'
must_contain "Tablet: sensor service"          'usr/libexec/iio-sensor-proxy$|usr/sbin/iio-sensor-proxy$'
must_contain "Tablet: on-screen keyboard"      'usr/bin/onboard$'
must_contain "Kestrel branding"                'usr/share/kestrel/branding/logo\.svg$'
must_contain "Kestrel wallpaper"               'usr/share/kestrel/branding/wallpaper-light\.jpg$'
must_contain "Kestrel boot splash theme"       'usr/share/plymouth/themes/kestrel/kestrel\.script$'
must_contain "Desktop defaults in /etc/skel"   'etc/skel/\.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel\.xml$'

# --- 6. Things that must NOT be there -----------------------------------------
grep -qE 'etc/ssl/private/ssl-cert-snakeoil\.key' "$WORK/sq.list" && bad "No baked-in TLS private key" || ok "No baked-in TLS private key"
grep -qE 'etc/ssh/ssh_host_.*_key$' "$WORK/sq.list" && bad "No baked-in SSH host keys" || ok "No baked-in SSH host keys"
grep -qE 'root/\.bash_history' "$WORK/sq.list" && bad "No root shell history" || ok "No root shell history"
ABSENT="$(grep -oE '[^ ]*(nvidia|amdgpu-pro|broadcom-sta)[^ ]*' "$WORK/sq.list" | grep -vE '^usr/lib/modules/|^lib/modules/' | head -3 | tr '\n' ' ')"
if [ -n "$ABSENT" ]; then warn "No userspace drivers for absent GPUs/Wi-Fi" "e.g. $ABSENT"; else ok "No userspace drivers for absent GPUs/Wi-Fi (kernel modules ignored: they cost disk, not RAM - D-05)"; fi
SNAPD=$(grep -cE 'usr/lib/snapd/snapd$' "$WORK/sq.list"); [ "$SNAPD" -eq 0 ] && ok "snapd not pre-installed (on-demand by design)" || warn "snapd not pre-installed" "present"

# --- 6b. Package pool the installer needs offline (DEF-032) --------------------
POOL="$(xorriso -indev "$ISO" -find /pool -name '*.deb' 2>/dev/null | tr -d "'")"
grep -qE '/grub-efi-amd64_[^/]*\.deb$' <<< "$POOL" && ok "ISO pool has grub-efi-amd64 (installer bootloader step)" || bad "ISO pool has grub-efi-amd64 (installer bootloader step)" "$(echo "$POOL" | grep -c .) packages in pool"
grep -qE '/grub-efi_[^/]*\.deb$' <<< "$POOL" && ok "ISO pool has grub-efi" || bad "ISO pool has grub-efi"
grep -qE '/grub-pc_[^/]*\.deb$' <<< "$POOL" && grep -qE '/grub-pc-bin_[^/]*\.deb$' <<< "$POOL" && ok "ISO pool has grub-pc and grub-pc-bin (legacy BIOS installs, QA-001)" || bad "ISO pool has grub-pc and grub-pc-bin (legacy BIOS installs, QA-001)"
xorriso -indev "$ISO" -find /dists -name 'Packages*' 2>/dev/null | grep -q . && ok "ISO pool has a package index" || bad "ISO pool has a package index"

# --- 7. initramfs can boot from USB ------------------------------------------
# (Here-strings, not "echo | grep -q": with pipefail, grep -q stopping early
# makes echo die of SIGPIPE on long input and the check fail although the
# file is there. That was DEF-031, seen again in build 06f16de.)
FIRST_INITRD="$(echo "$INITRDS" | head -n1)"
if command -v lsinitramfs >/dev/null && [ -n "$FIRST_INITRD" ]; then
    iso_get "${FIRST_INITRD#/}"
    IRD="$WORK/$(basename "$FIRST_INITRD")"
    IL="$(lsinitramfs "$IRD" 2>"$WORK/lsi.err")"
    # On failure, say why (file type, size, tool error) instead of guessing.
    IDIAG="type: $(file -b "$IRD" 2>/dev/null | cut -c1-80); size: $(stat -c %s "$IRD" 2>/dev/null); files listed: $(echo "$IL" | grep -c .); error: $(head -c 300 "$WORK/lsi.err" | tr '\n|' '  ')"
    grep -q 'scripts/live' <<< "$IL"   && ok "initramfs contains live-boot scripts" || bad "initramfs contains live-boot scripts" "$IDIAG"
    grep -qE 'usb-storage|uas' <<< "$IL" && ok "initramfs has USB storage drivers" || warn "initramfs has USB storage drivers" "may be built-in; verify by boot test"
    grep -qE 'squashfs' <<< "$IL"      && ok "initramfs has squashfs support" || warn "initramfs has squashfs support" "may be built-in"
    grep -q 'plymouth/themes/kestrel/kestrel.script' <<< "$IL" && ok "initramfs has the Kestrel boot splash (D-28)" || bad "initramfs has the Kestrel boot splash (D-28)" "$IDIAG"
else
    warn "initramfs content check" "lsinitramfs unavailable"
fi

# --- 8. Optional full extraction ---------------------------------------------
if [ "$FULL" -eq 1 ]; then
    if unsquashfs -q -d "$WORK/root" "$SQ" >/dev/null 2>&1; then
        ok "SquashFS fully extracts" "$(du -sh "$WORK/root" | cut -f1)"
        BROKEN=$(find "$WORK/root" -xtype l ! -path '*/proc/*' ! -path '*/dev/*' 2>/dev/null | wc -l)
        echo "| INFO | Dangling symlinks (many resolve only at runtime) | $BROKEN |"
    else
        bad "SquashFS fully extracts"
    fi
fi

echo
echo "**Summary:** $PASS passed, $FAIL failed, $WARN warnings."
[ "$FAIL" -eq 0 ] && echo "**Result: PASS**" || echo "**Result: FAIL - release blocker**"
[ "$FAIL" -eq 0 ]
