#!/usr/bin/env bash
# =============================================================================
# Kestrel OS - read-only hardware diagnostic for the Acer Chromebook N15Q8
# =============================================================================
#
# WHAT THIS DOES
#   Collects a sanitised hardware and driver report from the existing Lubuntu
#   installation so the operating system can be configured for the exact
#   hardware in this machine.
#
# WHAT THIS DOES NOT DO (by design)
#   - It does not install, remove or upgrade any package.
#   - It does not load or unload kernel modules.
#   - It does not read, flash or modify firmware.
#   - It does not change any setting (no mixer changes, no rfkill changes).
#   - It does not read Wi-Fi passwords or NetworkManager connection files.
#   - It does not collect IP addresses, browser data or personal files.
#   It only writes into one new output folder (see below).
#
# PRIVACY
#   MAC addresses, serial numbers, UUIDs, asset tags, Wi-Fi network names,
#   your hostname and your user name are replaced with placeholders before
#   anything is written. Please still skim report.txt before sending it.
#
# HOW TO RUN (on the Chromebook, in Lubuntu)
#   1. Open a terminal (Ctrl+Alt+T).
#   2. Go to the folder containing this file, e.g.:   cd ~/Downloads
#   3. Run:                                           sudo bash hw-diagnose.sh
#      (sudo is needed to read firmware tables and kernel logs. The script
#       still runs without it, but the report will be less complete.)
#   4. When it finishes it prints the location of a .tar.gz file.
#      Send that file back in the chat. If attaching a .tar.gz is not
#      possible, send the report.txt file from the same folder instead.
#
# Exit status: 0 on success (individual missing tools are recorded, not fatal).
# =============================================================================

set -u
set -o pipefail
export LC_ALL=C
export LANG=C

SCRIPT_VERSION="1.1.0"
CMD_TIMEOUT=25

# Identity used by the sanitiser (who ran the script, which machine).
REAL_USER="${SUDO_USER:-${USER:-$(id -un)}}"
HOST_NAME="$(hostname 2>/dev/null || true)"

# ----------------------------------------------------------------------------
# Sanitiser. Reads stdin, writes stdout. Kept as one function so it can be
# unit-tested (tests/test_sanitise.sh sources this file with HW_SOURCE_ONLY=1).
# ----------------------------------------------------------------------------
sanitise() {
    local host_re="" user_re=""
    # Only redact host/user names that are distinctive; replacing a generic
    # word such as "lubuntu" would corrupt package names in the report.
    case "${HOST_NAME,,}" in
        ""|localhost|lubuntu|ubuntu|debian|linux|chromebook|computer|laptop) ;;
        *) [ "${#HOST_NAME}" -ge 3 ] && host_re="$(printf '%s' "$HOST_NAME" | sed 's/[][\.*^$/]/\\&/g')" ;;
    esac
    case "${REAL_USER,,}" in
        ""|root|user|lubuntu|ubuntu|admin|linux) ;;
        *) [ "${#REAL_USER}" -ge 3 ] && user_re="$(printf '%s' "$REAL_USER" | sed 's/[][\.*^$/]/\\&/g')" ;;
    esac

    sed -E \
        -e 's/([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}/XX:XX:XX:XX:XX:XX/g' \
        -e 's/[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}/<UUID>/g' \
        -e 's/((Serial|serial|SERIAL)[ _]?([Nn]umber|NUMBER)?|Asset Tag|UUID|uuid|PARTUUID|PTUUID)([[:space:]]*[:=][[:space:]]*).*/\1\4<REDACTED>/' \
        -e 's/(POWER_SUPPLY_SERIAL_NUMBER=).*/\1<REDACTED>/' \
        -e "s/(SSID|ssid|Ssid)([=: ]+)('[^']*'|\"[^\"]*\"|[^ ,)]+)/\1\2<SSID>/g" \
        -e "s/(ESSID|essid)([=: ]+)('[^']*'|\"[^\"]*\"|[^ ,)]+)/\1\2<SSID>/g" \
        -e 's/(root=|resume=)[^ ]+/\1<REDACTED>/g' \
        -e 's/\b[0-9a-f]{32}\b/<ID>/g' \
        -e 's/(cryptdevice=|luks\.uuid=)[^ ]+/\1<REDACTED>/g' |
    {
        if [ -n "$host_re" ]; then sed -E "s/$host_re/<HOSTNAME>/g"; else cat; fi
    } |
    {
        if [ -n "$user_re" ]; then sed -E -e "s#/home/$user_re#/home/<USER>#g" -e "s/\\b$user_re\\b/<USER>/g"; else cat; fi
    }
}

# Allow the test suite to load sanitise() without running the collection.
if [ "${HW_SOURCE_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

# ----------------------------------------------------------------------------
# Friendly start when double-clicked / "Run in Terminal":
#  - ask for administrator access ourselves instead of failing quietly;
#  - keep the window open at the end so the result can be read.
# ----------------------------------------------------------------------------
pause_end() {
    if [ -t 0 ] && [ -t 1 ]; then
        echo
        read -r -p "Press Enter to close this window... " _ || true
    fi
}
trap pause_end EXIT

if [ "$(id -u)" -ne 0 ] && [ -t 0 ] && command -v sudo >/dev/null 2>&1; then
    echo "This check needs administrator access to read the firmware and kernel logs."
    echo "It changes nothing on your computer."
    echo "Please type your Lubuntu password and press Enter."
    echo "(Nothing appears on screen while you type the password - that is normal.)"
    echo
    if sudo -v; then
        trap - EXIT
        exec sudo bash "$(readlink -f "$0")" "$@"
    fi
    echo
    echo "Administrator access was not given. Continuing with a less complete report."
    echo
fi

# ----------------------------------------------------------------------------
# Output location: the invoking user's home, even under sudo.
# ----------------------------------------------------------------------------
REAL_HOME="$(getent passwd "$REAL_USER" 2>/dev/null | cut -d: -f6)"
[ -n "$REAL_HOME" ] && [ -d "$REAL_HOME" ] || REAL_HOME="$PWD"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT_DIR="${HW_OUT_DIR:-$REAL_HOME/kestrel-hw-report-$STAMP}"
REPORT="$OUT_DIR/report.txt"
RAW="$OUT_DIR/raw"

umask 077
mkdir -p "$RAW" || { echo "Cannot create $OUT_DIR" >&2; exit 1; }

IS_ROOT=0
[ "$(id -u)" -eq 0 ] && IS_ROOT=1


# Prefix used to run user-session commands (audio server, X display) as the
# real user. Empty when not root, so we never trigger a password prompt.
if [ "$IS_ROOT" -eq 1 ] && [ "$REAL_USER" != "root" ]; then
    ASU="sudo -n -u $REAL_USER"
else
    ASU=""
fi
REAL_UID="$(id -u "$REAL_USER" 2>/dev/null || id -u)"
export REAL_USER REAL_HOME REAL_UID RAW ASU

# ----------------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------------
have() { command -v "$1" >/dev/null 2>&1; }

MISSING_TOOLS=()

section() {
    printf '\n\n%s\n## %s\n%s\n' \
        "================================================================================" \
        "$1" \
        "================================================================================" >> "$REPORT"
}

# run "Label" command [args...]  -> runs with a timeout, records exit status.
run() {
    local label="$1"; shift
    local tool="$1"
    printf '\n----- %s\n$ %s\n' "$label" "$*" >> "$REPORT"
    if ! have "$tool"; then
        printf '[not available: %s is not installed]\n' "$tool" >> "$REPORT"
        MISSING_TOOLS+=("$tool")
        return 0
    fi
    local rc=0
    timeout "$CMD_TIMEOUT" "$@" 2>&1 | sanitise >> "$REPORT" || rc=$?
    [ "$rc" -ne 0 ] && printf '[exit status %s]\n' "$rc" >> "$REPORT"
    return 0
}

# runsh "Label" 'shell snippet' -> for pipelines; snippet must be read-only.
runsh() {
    local label="$1" snippet="$2"
    printf '\n----- %s\n$ %s\n' "$label" "$snippet" >> "$REPORT"
    local rc=0
    timeout "$CMD_TIMEOUT" bash -c "$snippet" 2>&1 | sanitise >> "$REPORT" || rc=$?
    [ "$rc" -ne 0 ] && printf '[exit status %s]\n' "$rc" >> "$REPORT"
    return 0
}

# showfile path... -> print readable sysfs/proc files with their names.
showfiles() {
    local f
    for f in "$@"; do
        [ -r "$f" ] && [ -f "$f" ] || continue
        printf '%s: %s\n' "$f" "$(head -c 400 "$f" 2>/dev/null | tr '\n' ' ')"
    done | sanitise >> "$REPORT"
}

progress() { printf '  - %s\n' "$1"; }

# ----------------------------------------------------------------------------
echo "Kestrel OS hardware diagnostic v$SCRIPT_VERSION"
echo "Read-only. Output folder: $OUT_DIR"
[ "$IS_ROOT" -eq 1 ] || echo "NOTE: not running as root; some sections will be incomplete (use: sudo bash $0)"
echo

{
    echo "Kestrel OS hardware report"
    echo "Script version : $SCRIPT_VERSION"
    echo "Generated (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "Run as root    : $([ "$IS_ROOT" -eq 1 ] && echo yes || echo NO - report incomplete)"
    echo "Sanitised      : MAC addresses, serials, UUIDs, SSIDs, hostname, user name"
} > "$REPORT"

# ---------------------------------------------------------------- 1. Identity
progress "System identity and firmware"
section "1. SYSTEM IDENTITY"
showfiles /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name \
          /sys/class/dmi/id/product_version /sys/class/dmi/id/product_family \
          /sys/class/dmi/id/product_sku /sys/class/dmi/id/board_vendor \
          /sys/class/dmi/id/board_name /sys/class/dmi/id/board_version \
          /sys/class/dmi/id/chassis_type
run "OS release" cat /etc/os-release
run "Kernel" uname -a
run "Kernel command line" cat /proc/cmdline
run "hostnamectl (chassis/firmware fields)" hostnamectl
if [ "$IS_ROOT" -eq 1 ]; then
    run "DMI system/baseboard" dmidecode -t system -t baseboard
fi

# ---------------------------------------------------------------- 2. Firmware
section "2. FIRMWARE AND BOOT MODE"
showfiles /sys/class/dmi/id/bios_vendor /sys/class/dmi/id/bios_version \
          /sys/class/dmi/id/bios_date /sys/class/dmi/id/bios_release
runsh "Boot mode" 'if [ -d /sys/firmware/efi ]; then echo "UEFI boot"; cat /sys/firmware/efi/fw_platform_size 2>/dev/null | sed "s/^/EFI platform size: /"; else echo "Legacy BIOS boot (no /sys/firmware/efi) - typical of RW_LEGACY/SeaBIOS"; fi'
runsh "Firmware interpretation hints" 'v=$(cat /sys/class/dmi/id/bios_version 2>/dev/null); b=$(cat /sys/class/dmi/id/bios_vendor 2>/dev/null); echo "vendor=$b version=$v"; case "$v" in MrChromebox*) echo "Looks like MrChromebox firmware";; Google_*) echo "Looks like stock Google firmware (RW_LEGACY/SeaBIOS path likely)";; esac; [ -d /sys/firmware/efi ] && echo "UEFI => consistent with UEFI Full ROM" || echo "Legacy => consistent with RW_LEGACY (SeaBIOS) or legacy Full ROM"'
if [ "$IS_ROOT" -eq 1 ]; then
    run "DMI BIOS" dmidecode -t bios
    run "EFI boot entries (read-only)" efibootmgr -v
fi
runsh "ChromeOS EC / firmware interfaces" 'ls -la /dev/cros_ec* 2>/dev/null; ls /sys/class/chromeos 2>/dev/null; ls /sys/bus/platform/devices 2>/dev/null | grep -iE "cros|chrome|gsmi|coreboot|GOOG" ; ls /sys/firmware 2>/dev/null'
runsh "Bootloader in use" 'ls /boot /boot/efi/EFI 2>/dev/null; [ -f /boot/grub/grub.cfg ] && grep -E "^(set (default|timeout)|menuentry)" /boot/grub/grub.cfg | head -20'

# ---------------------------------------------------------------- 3. CPU
progress "Processor and memory"
section "3. PROCESSOR"
run "lscpu" lscpu
runsh "CPU flags (first core)" 'grep -m1 -E "^flags" /proc/cpuinfo | tr " " "\n" | sort | tr "\n" " "; echo'
runsh "x86-64 microarchitecture level" '/lib64/ld-linux-x86-64.so.2 --help 2>/dev/null | grep -E "x86-64-v[0-9]" || echo "not determinable"'
runsh "CPU frequency scaling" 'for f in scaling_driver scaling_governor scaling_available_governors cpuinfo_min_freq cpuinfo_max_freq energy_performance_preference; do p=/sys/devices/system/cpu/cpu0/cpufreq/$f; [ -r $p ] && echo "$f: $(cat $p)"; done'
runsh "CPU idle states" 'cat /sys/devices/system/cpu/cpuidle/current_driver 2>/dev/null; for s in /sys/devices/system/cpu/cpu0/cpuidle/state*; do [ -d "$s" ] && echo "$(basename $s): $(cat $s/name) disabled=$(cat $s/disable)"; done'
runsh "CPU vulnerabilities / mitigations" 'grep -r . /sys/devices/system/cpu/vulnerabilities/ 2>/dev/null'
runsh "Microcode" 'grep -m1 microcode /proc/cpuinfo'

# ---------------------------------------------------------------- 4. Memory
section "4. MEMORY"
run "free" free -m
runsh "meminfo" 'head -25 /proc/meminfo'
run "swap" swapon --show
runsh "zram" 'ls /sys/block | grep zram; for z in /sys/block/zram*; do [ -d "$z" ] && echo "$z algo=$(cat $z/comp_algorithm) disksize=$(cat $z/disksize)"; done'
runsh "VM tunables" 'for k in swappiness vfs_cache_pressure dirty_ratio dirty_background_ratio page-cluster; do echo "$k=$(cat /proc/sys/vm/$k)"; done'
[ "$IS_ROOT" -eq 1 ] && run "DMI memory" dmidecode -t memory

# ---------------------------------------------------------------- 5. Storage
progress "Storage"
section "5. STORAGE"
run "lsblk" lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL,TRAN,ROTA,DISC-GRAN,DISC-MAX,RM
run "df" df -hT -x tmpfs -x devtmpfs -x squashfs
runsh "MMC/eMMC device info" 'for d in /sys/bus/mmc/devices/*; do [ -d "$d" ] || continue; echo "$d type=$(cat $d/type 2>/dev/null) name=$(cat $d/name 2>/dev/null) manfid=$(cat $d/manfid 2>/dev/null) oemid=$(cat $d/oemid 2>/dev/null) rev=$(cat $d/rev 2>/dev/null) fwrev=$(cat $d/fwrev 2>/dev/null) pre_eol=$(cat $d/pre_eol_info 2>/dev/null) life_time=$(cat $d/life_time 2>/dev/null)"; done'
runsh "I/O schedulers" 'for q in /sys/block/*/queue/scheduler; do echo "$q: $(cat $q)"; done'
runsh "fstab (filesystem types and options only)" 'awk "!/^#/ && NF {print \$2, \$3, \$4}" /etc/fstab'
runsh "TRIM timer" 'systemctl is-enabled fstrim.timer 2>&1; systemctl is-active fstrim.timer 2>&1'

# ---------------------------------------------------------------- 6. Buses
progress "PCI, USB, ACPI, I2C, SPI, SDIO"
section "6. PCI / USB / PLATFORM BUSES"
run "lspci -nnk" lspci -nnk
run "lsusb" lsusb
run "lsusb tree" lsusb -t
runsh "ACPI devices (HID, status)" 'for d in /sys/bus/acpi/devices/*; do h=$(cat $d/hid 2>/dev/null) || continue; s=$(cat $d/status 2>/dev/null); echo "$(basename $d) hid=$h status=${s:-n/a}"; done | sort -u'
runsh "I2C devices" 'for d in /sys/bus/i2c/devices/*; do echo "$(basename $d): name=$(cat $d/name 2>/dev/null) driver=$(basename $(readlink $d/driver 2>/dev/null) 2>/dev/null)"; done'
runsh "SPI devices" 'for d in /sys/bus/spi/devices/*; do [ -e "$d" ] && echo "$(basename $d): modalias=$(cat $d/modalias 2>/dev/null) driver=$(basename $(readlink $d/driver 2>/dev/null) 2>/dev/null)"; done; echo "(none listed means no SPI devices exposed)"'
runsh "SDIO devices" 'for d in /sys/bus/sdio/devices/*; do [ -e "$d" ] && echo "$(basename $d): vendor=$(cat $d/vendor) device=$(cat $d/device) driver=$(basename $(readlink $d/driver 2>/dev/null) 2>/dev/null)"; done; echo "(none listed means no SDIO devices)"'
runsh "Platform devices with drivers" 'for d in /sys/bus/platform/devices/*; do dr=$(readlink $d/driver 2>/dev/null) && echo "$(basename $d) -> $(basename $dr)"; done'
[ "$IS_ROOT" -eq 1 ] && run "lshw (short)" lshw -short -sanitize
run "inxi (full, filtered)" inxi -Fxxz -c0

# ---------------------------------------------------------------- 7. Graphics
progress "Graphics and display"
section "7. GRAPHICS AND DISPLAY"
runsh "DRM connectors and modes" 'for c in /sys/class/drm/card*-*; do [ -d "$c" ] || continue; echo "$(basename $c): status=$(cat $c/status) enabled=$(cat $c/enabled 2>/dev/null) modes=$(tr "\n" " " < $c/modes)"; done'
runsh "i915 parameters of interest" 'for p in enable_psr enable_fbc enable_guc modeset; do f=/sys/module/i915/parameters/$p; [ -r $f ] && echo "$p=$(cat $f)"; done'
runsh "Session type" 'echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unknown}"; loginctl list-sessions --no-legend 2>/dev/null | wc -l | sed "s/^/sessions: /"'
runsh "xrandr (if a graphical session is reachable)" 'command -v xrandr >/dev/null || { echo "xrandr not installed"; exit 0; }; $ASU env DISPLAY="${DISPLAY:-:0}" xrandr --query 2>&1 || echo "no X display reachable"'
runsh "OpenGL renderer" 'command -v glxinfo >/dev/null || { echo "glxinfo not installed (mesa-utils)"; exit 0; }; $ASU env DISPLAY="${DISPLAY:-:0}" glxinfo -B 2>&1'
runsh "VA-API (hardware video decode)" 'if command -v vainfo >/dev/null; then vainfo 2>&1 | head -40; else echo "vainfo not installed"; fi'
runsh "Backlight" 'for b in /sys/class/backlight/*; do [ -d "$b" ] && echo "$(basename $b): type=$(cat $b/type) max=$(cat $b/max_brightness) current=$(cat $b/brightness)"; done'

# ---------------------------------------------------------------- 8. Wi-Fi
progress "Wi-Fi and Bluetooth"
section "8. WI-FI"
runsh "Network interfaces (names, state, no addresses)" 'ip -br link'
run "rfkill" rfkill list
runsh "Wireless device and driver" 'for n in /sys/class/net/*; do [ -d "$n/wireless" ] || [ -d "$n/phy80211" ] || continue; echo "$(basename $n): driver=$(basename $(readlink $n/device/driver)) modalias=$(cat $n/device/modalias 2>/dev/null)"; done'
runsh "iwlwifi module info" 'modinfo iwlwifi 2>/dev/null | grep -E "^(filename|version|firmware)" | head -40 || echo "iwlwifi not present"'
runsh "Wireless capabilities (iw list, trimmed)" 'iw list 2>/dev/null | grep -E "Wiphy|Supported interface modes|\* (managed|AP|monitor)|Band|Cipher|00-0f-ac|SAE|WPA|VHT|HT Capabilities" | head -60 || echo "iw not installed"'
runsh "NetworkManager state (no connection names)" 'nmcli -t -f RUNNING,STATE,WIFI-HW,WIFI general 2>&1; nmcli -t -f DEVICE,TYPE,STATE device 2>&1'
runsh "Wi-Fi power save" 'grep -rh wifi.powersave /etc/NetworkManager/conf.d/ 2>/dev/null || echo "default"'
runsh "Kernel log: wireless" 'dmesg 2>/dev/null | grep -iE "iwlwifi|ath[0-9k]|brcm|rtw|wlan|cfg80211|firmware" | tail -60'

# ---------------------------------------------------------------- 9. Bluetooth
section "9. BLUETOOTH"
runsh "Bluetooth controller (sysfs)" 'for h in /sys/class/bluetooth/*; do [ -e "$h" ] && echo "$(basename $h): driver=$(basename $(readlink $h/device/driver 2>/dev/null) 2>/dev/null)"; done; echo "---"; lsusb 2>/dev/null | grep -iE "bluetooth|8087:|0cf3:|0a5c:|13d3:"'
runsh "bluetoothctl show" 'timeout 8 bluetoothctl show 2>&1 | grep -vE "^\s*(Name|Alias):" || echo "bluetoothctl not available or no controller"'
runsh "BlueZ service" 'systemctl is-enabled bluetooth 2>&1; systemctl is-active bluetooth 2>&1; bluetoothd --version 2>/dev/null'
runsh "Kernel log: bluetooth" 'dmesg 2>/dev/null | grep -iE "bluetooth|btusb|btintel|hci[0-9]" | tail -40'

# ---------------------------------------------------------------- 10. Audio
progress "Audio (detailed)"
section "10. AUDIO"
run "Sound cards" cat /proc/asound/cards
run "Playback devices" aplay -l
run "Capture devices" arecord -l
runsh "ALSA PCM list" 'cat /proc/asound/pcm 2>/dev/null'
runsh "Codec / component identification" 'for c in /proc/asound/card*; do [ -d "$c" ] || continue; echo "== $c"; cat $c/id 2>/dev/null; ls $c; for f in $c/codec#*; do [ -r "$f" ] && head -5 "$f"; done; done; echo "--- ASoC components (debugfs, root only)"; cat /sys/kernel/debug/asoc/components 2>/dev/null || true; cat /sys/kernel/debug/asoc/dais 2>/dev/null | head -40 || true'
runsh "Mixer controls (read-only listing, each card)" 'for c in $(awk "/^ *[0-9]+ \\[/{print \$1}" /proc/asound/cards); do echo "== card $c"; amixer -c "$c" scontents 2>&1 | head -400; done'
runsh "ALSA UCM: cards known to UCM" 'alsaucm listcards 2>&1 | head -20 || echo "alsaucm not installed"'
runsh "ALSA UCM: verbs/devices per card" 'for c in $(awk "/^ *[0-9]+ \\[/{print \$1}" /proc/asound/cards); do echo "== card $c"; alsaucm -c hw:$c list _verbs 2>&1 | head -20; alsaucm -c hw:$c list _devices/HiFi 2>&1 | head -30; done'
runsh "UCM config files relevant to Bay Trail / max98090" 'ls -la /usr/share/alsa/ucm2 2>/dev/null | head -5; find /usr/share/alsa/ucm* /etc/alsa 2>/dev/null -iname "*byt*" -o -iname "*cht*" -o -iname "*max98090*" -o -iname "*bsw*" -o -iname "*sst*" 2>/dev/null | head -40'
runsh "Custom audio configuration (system)" 'ls -la /etc/modprobe.d/ 2>/dev/null; grep -rhvE "^\s*(#|$)" /etc/modprobe.d/ 2>/dev/null | grep -iE "snd|sof|sst|dsp|audio" ; ls -la /etc/asound.conf 2>/dev/null; ls -la /etc/pipewire /etc/wireplumber 2>/dev/null; find /etc/wireplumber /etc/pipewire -type f 2>/dev/null | head -20'
runsh "Custom audio configuration (user, existence only)" 'h="$REAL_HOME"; for f in .asoundrc .config/pipewire .config/wireplumber .config/pulse; do [ -e "$h/$f" ] && echo "present: ~/$f"; done; echo done'
runsh "Traces of Chromebook audio scripts (e.g. chromebook-linux-audio)" 'grep -rlsiE "chromebook|max98090|weirdtreething|eupnea" /etc/modprobe.d /etc/wireplumber /etc/pipewire /usr/share/alsa/ucm2/conf.d /usr/share/alsa/ucm2/Intel 2>/dev/null | head -20; ls /usr/share/alsa/ucm2/conf.d 2>/dev/null | grep -iE "byt|cht|bsw|max" ; echo "(empty above = none found)"'
runsh "Sound modules loaded" 'lsmod | grep -iE "^snd|sof|sst|max98090|ts3a227|rt5|soundwire|^ac97|hdmi_lpe" '
runsh "Module info: Bay Trail / max98090 related" 'for m in snd_soc_sst_atom_hifi2_platform snd_soc_sst_acpi snd_intel_sst_acpi snd_intel_sst_core snd_soc_sst_byt_cht_max98090 snd_soc_sst_cht_bsw_max98090_ti snd_soc_max98090 snd_soc_ts3a227e snd_sof_acpi_intel_byt snd_intel_dspcfg snd_hdmi_lpe_audio; do echo "== $m"; modinfo -F filename $m 2>&1 | head -1; modinfo -F firmware $m 2>/dev/null; done'
runsh "Module parameters: snd_intel_dspcfg / sof" 'for p in /sys/module/snd_intel_dspcfg/parameters/* /sys/module/snd_sof*/parameters/*; do [ -r "$p" ] && echo "$p=$(cat $p)"; done; echo done'
runsh "Kernel log: audio" 'dmesg 2>/dev/null | grep -iE "snd|sound|audio|sst|sof|max98090|ts3a227|asoc|dsp|hdmi.lpe|byt|cht-bsw" | tail -120'
runsh "Audio firmware files present" 'ls -la /lib/firmware/intel 2>/dev/null | grep -iE "sst|fw_sst|sof|0f28|22a8" ; ls -la /lib/firmware/intel/sof* 2>/dev/null | head -20'
runsh "Audio server" 'for s in pipewire pipewire-pulse wireplumber pulseaudio; do printf "%-15s " $s; $ASU env XDG_RUNTIME_DIR=/run/user/$REAL_UID systemctl --user is-active $s 2>/dev/null || echo "inactive/unknown"; done'
runsh "PipeWire/WirePlumber status" 'command -v wpctl >/dev/null || { echo "wpctl not installed"; exit 0; }; $ASU env XDG_RUNTIME_DIR=/run/user/$REAL_UID wpctl status 2>&1 | head -80'
runsh "Pulse-compatible view" 'command -v pactl >/dev/null || { echo "pactl not installed"; exit 0; }; P="$ASU env XDG_RUNTIME_DIR=/run/user/$REAL_UID pactl"; $P info 2>&1; $P list short sinks 2>&1; $P list short sources 2>&1; $P list cards 2>&1 | grep -E "Name:|Active Profile|Ports:|Speaker|Headphone|Mic|HDMI" | head -60'

# ---------------------------------------------------------------- 11. Input
progress "Keyboard and touchpad"
section "11. KEYBOARD AND TOUCHPAD"
runsh "Input devices" 'grep -E "^(N|P|S|H|B: EV)" /proc/bus/input/devices'
run "libinput devices" libinput list-devices
runsh "Keyboard layout" 'localectl status 2>&1; grep -vE "^\s*(#|$)" /etc/default/keyboard 2>/dev/null'
runsh "Chromebook keyboard mapping (hwdb / keyd / xkb)" 'ls /etc/udev/hwdb.d/ /usr/lib/udev/hwdb.d/ 2>/dev/null | grep -iE "chrom|keyboard|google" ; grep -rlsi "chromebook\|GOOGLE" /etc/udev/hwdb.d 2>/dev/null; command -v keyd >/dev/null && echo "keyd installed" ; ls /etc/keyd 2>/dev/null; echo done'
runsh "Keyboard udev properties" 'for e in /dev/input/event*; do p=$(udevadm info -q property -n $e 2>/dev/null); echo "$p" | grep -q "ID_INPUT_KEYBOARD=1" || continue; echo "== $e"; echo "$p" | grep -E "^(NAME|ID_INPUT|KEYBOARD_KEY|ID_PATH|ID_BUS|ID_VENDOR_ID|ID_MODEL_ID)"; done'
runsh "Touchpad driver" 'lsmod | grep -iE "elan_i2c|cyapa|atmel_mxt|i2c_hid|psmouse|synaptics"; for e in /dev/input/event*; do p=$(udevadm info -q property -n $e 2>/dev/null); echo "$p" | grep -q "ID_INPUT_TOUCHPAD=1" && { echo "== $e"; echo "$p" | grep -E "^(NAME|ID_PATH|ID_BUS|ID_INPUT)"; }; done'
runsh "Kernel log: input" 'dmesg 2>/dev/null | grep -iE "elan|cyapa|atmel|i8042|touchpad|keyboard|cros_ec" | tail -40'

# ---------------------------------------------------------------- 12. Camera
progress "Webcam, USB, SD, power, thermal"
section "12. WEBCAM, USB CONTROLLERS, SD CARD READER"
runsh "Video devices" 'for v in /sys/class/video4linux/*; do [ -d "$v" ] && echo "$(basename $v): $(cat $v/name)"; done; command -v v4l2-ctl >/dev/null && v4l2-ctl --list-devices 2>&1'
runsh "USB host controllers" 'lspci -nnk 2>/dev/null | grep -A3 -iE "usb|xhci|ehci"'
runsh "SD/MMC host controllers" 'for h in /sys/class/mmc_host/*; do [ -e "$h" ] && echo "$(basename $h): driver=$(basename $(readlink $h/device/driver 2>/dev/null) 2>/dev/null) parent=$(basename $(readlink -f $h/device))"; done'

# ---------------------------------------------------------------- 13. Power
section "13. BATTERY, CHARGING, POWER MANAGEMENT"
runsh "Power supplies" 'for p in /sys/class/power_supply/*; do echo "== $(basename $p)"; grep -vE "SERIAL" $p/uevent 2>/dev/null; done'
run "upower" upower -d
runsh "Suspend capabilities" 'echo "state: $(cat /sys/power/state)"; echo "mem_sleep: $(cat /sys/power/mem_sleep 2>/dev/null)"; echo "disk: $(cat /sys/power/disk 2>/dev/null)"'
runsh "Lid and power-key handling" 'grep -vE "^\s*(#|$)" /etc/systemd/logind.conf 2>/dev/null; ls /etc/systemd/logind.conf.d 2>/dev/null; cat /proc/acpi/button/lid/*/state 2>/dev/null'
runsh "Power management services running" 'systemctl list-units --type=service --state=running --no-legend 2>/dev/null | grep -iE "tlp|power|thermald|upower|auto-cpufreq|laptop-mode" '
runsh "Suspend/resume history (last boots)" 'for b in -1 0; do echo "== boot $b"; journalctl --no-pager -b $b -g "PM: suspend|PM: resume|Suspending system|System returned from sleep|ACPI: PM|Freezing|Restarting tasks" 2>/dev/null | tail -30; done; journalctl --list-boots --no-pager 2>/dev/null | tail -5'

# ---------------------------------------------------------------- 14. Thermal
section "14. THERMAL"
runsh "Thermal zones" 'for z in /sys/class/thermal/thermal_zone*; do [ -d "$z" ] && echo "$(basename $z): type=$(cat $z/type) temp_mC=$(cat $z/temp 2>/dev/null) policy=$(cat $z/policy 2>/dev/null)"; done'
runsh "Cooling devices" 'for c in /sys/class/thermal/cooling_device*; do [ -d "$c" ] && echo "$(basename $c): type=$(cat $c/type) cur=$(cat $c/cur_state) max=$(cat $c/max_state)"; done'
runsh "hwmon sensors" 'for h in /sys/class/hwmon/hwmon*; do [ -d "$h" ] && echo "$(basename $h): $(cat $h/name) $(cat $h/temp*_input 2>/dev/null | tr "\n" " ")"; done'
run "lm-sensors" sensors

# ---------------------------------------------------------------- 15. Kernel
progress "Kernel, modules, firmware, packages"
section "15. KERNEL, MODULES AND FIRMWARE"
run "Loaded modules" lsmod
runsh "Firmware requested by loaded modules" 'for m in $(lsmod | awk "NR>1{print \$1}"); do modinfo -F firmware "$m" 2>/dev/null | sed "s|^|$m: |"; done | sort -u | head -150'
runsh "Firmware load messages" 'dmesg 2>/dev/null | grep -iE "firmware|loaded fw|ucode|direct firmware" | tail -60'
runsh "Kernel config: symbols relevant to this hardware" 'cfg=/boot/config-$(uname -r); [ -r "$cfg" ] || cfg=/proc/config.gz; if [ -r "$cfg" ]; then (zcat -f "$cfg") | grep -E "CONFIG_(SND_SST|SND_SOC_INTEL|SND_SOC_SOF|SND_SOC_MAX98090|SND_SOC_TS3A227E|SND_INTEL_DSP|HDMI_LPE|IWL|BT_INTEL|BT_HCIBTUSB|DRM_I915|PINCTRL_BAYTRAIL|MMC_SDHCI_ACPI|INTEL_IDLE|X86_INTEL_LPSS|CHROME_PLATFORMS|CROS_EC|MOUSE_ELAN_I2C|MOUSE_CYAPA|TOUCHSCREEN_ATMEL|ZRAM|ZSWAP|USER_NS|SECCOMP|OVERLAY_FS|FUSE_FS|SQUASHFS|SECURITY_APPARMOR|INTEL_SOC_DTS|ACPI_THERMAL)"; else echo "kernel config not readable"; fi'
runsh "Copy of full kernel config to raw/" 'cfg=/boot/config-$(uname -r); if [ -r "$cfg" ]; then cp "$cfg" "$RAW/kernel-config.txt" && echo "saved raw/kernel-config.txt"; else echo "not available"; fi'

section "16. INSTALLED DRIVER AND HARDWARE-RELATED PACKAGES"
runsh "Distribution" 'lsb_release -a 2>/dev/null'
runsh "Relevant packages" 'dpkg-query -W -f="\${db:Status-Abbrev} \${Package} \${Version}\n" 2>/dev/null | awk "\$1==\"ii\"" | grep -iE " (linux-(image|modules|firmware|generic|headers)|firmware-|intel-microcode|alsa|pipewire|wireplumber|pulseaudio|bluez|blueman|network-manager|wpasupplicant|iwd|mesa|libgl1|xserver-xorg|xserver-xorg-video|intel-media|i965|libva|tlp|thermald|upower|systemd-zram|zram|lightdm|sddm|lxqt|xfce4|calamares|flatpak|snapd|keyd|chrome|galliumos)" | sort -k2'
runsh "Package sources (no credentials)" 'grep -rhE "^(deb|Types|URIs|Suites|Components)" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null | sed -E "s#//[^/@]+@#//<CREDENTIALS>@#" | sort -u'
runsh "Snap / Flatpak presence" 'command -v snap >/dev/null && snap list 2>/dev/null | head -20; command -v flatpak >/dev/null && flatpak list 2>/dev/null | head -20; echo done'

# ---------------------------------------------------------------- 17. Errors
progress "Errors and service health"
section "17. ERRORS, WARNINGS AND SERVICE HEALTH"
runsh "Kernel errors and warnings (this boot)" 'dmesg --level=emerg,alert,crit,err,warn 2>/dev/null | tail -120'
runsh "Journal priority 0-3 (this boot)" 'journalctl -b -p 3 --no-pager 2>/dev/null | tail -120'
run "Failed units" systemctl --failed --no-pager
runsh "Boot time" 'systemd-analyze 2>&1; systemd-analyze blame 2>/dev/null | head -25'
runsh "Enabled services" 'systemctl list-unit-files --state=enabled --type=service --no-legend --no-pager 2>/dev/null | awk "{print \$1}"'
runsh "Listening network sockets (ports only)" 'ss -H -tuln 2>/dev/null | awk "{print \$1, \$5}" | sed -E "s/^(.*) .*:([0-9]+)$/\1 port \2/" | sort -u'
runsh "Idle resource snapshot" 'uptime; ps -eo rss,comm --sort=-rss | head -20'

# ---------------------------------------------------------------- Summary
section "18. COLLECTION NOTES"
{
    if [ "${#MISSING_TOOLS[@]}" -gt 0 ]; then
        echo "Tools not installed (sections marked [not available]):"
        printf '  %s\n' "$(printf '%s\n' "${MISSING_TOOLS[@]}" | sort -u | tr '\n' ' ')"
        echo "This is fine. Nothing was installed."
    else
        echo "All optional tools were available."
    fi
    echo "End of report."
} >> "$REPORT"

# Final belt-and-braces pass over the raw folder (kernel config has no
# personal data, but sanitise anyway for consistency).
for f in "$RAW"/*; do
    [ -f "$f" ] || continue
    sanitise < "$f" > "$f.tmp" && mv "$f.tmp" "$f"
done

ARCHIVE="$OUT_DIR.tar.gz"
tar -C "$(dirname "$OUT_DIR")" -czf "$ARCHIVE" "$(basename "$OUT_DIR")"

# Hand ownership back to the real user when run with sudo.
if [ "$IS_ROOT" -eq 1 ] && [ -n "${SUDO_USER:-}" ]; then
    chown -R "$SUDO_USER": "$OUT_DIR" "$ARCHIVE" 2>/dev/null || true
fi
chmod 0644 "$ARCHIVE" "$REPORT" 2>/dev/null || true

echo
echo "=============================================================="
echo " DONE. The report was saved in your Home folder:"
echo
echo "   $(basename "$ARCHIVE")"
echo
echo " Full path: $ARCHIVE"
echo
echo " Send that file back in the chat."
echo "=============================================================="
exit 0
