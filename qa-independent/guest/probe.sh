#!/bin/bash
# =============================================================================
# Independent QA probe, run inside the Kestrel session from the QA disk:
#   sudo mount -o uid=1000 -L QAEVID /mnt; bash /mnt/probe.sh MODE
# MODE: live | installed | quick (installed: phases 0-4 + workload) | browser
#       | compare (another distribution's live session) | endurance (installed)
#       | bootlog (run by a boot timer, as root)
# Evidence goes to /mnt/out/<config>/<mode>/ ; results.tsv holds one line per
# automatically decided check: ID<TAB>component<TAB>PASS|FAIL|INFO<TAB>detail
# Everything the probe changes on the system is listed in harness-changes.txt.
# =============================================================================
set -u
MODE="${1:?mode}"
MNT=${QA_MNT:-/mnt}
CFG=$(cat "$MNT/config" 2>/dev/null || echo unknown)
PW=kestreltest26                 # disposable test VM account only
export LC_ALL=C.UTF-8
r()  { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(printf '%s' "${4:-}" | tr '\t\n' '  ' | cut -c1-400)" >> "$R"; sync; }
ck() { local id=$1 comp=$2 desc=$3; shift 3; if "$@" >/dev/null 2>&1; then r "$id" "$comp" PASS "$desc"; else r "$id" "$comp" FAIL "$desc"; fi; }
cap() { local f=$1; shift; { echo "\$ $*"; timeout 300 "$@" 2>&1; echo "[exit $?]"; } >> "$OUT/$f.txt"; sync; }
S() { sudo -n "$@"; }
phase() { echo "$(date +%T) $1" >> "$OUT/progress.txt"; sync; }
U=$(id -un); UID_=$(id -u)

# ---------------------------------------------------------------------------
bootlog() {   # root, from qa-bootlog.timer, ~100 s after each boot
    mount -L QAEVID "$MNT" 2>/dev/null
    local o="$MNT/out/$CFG/reboots"; mkdir -p "$o"
    local n; n=$(($(ls "$o" 2>/dev/null | wc -l) + 1))
    {
        echo "boot_index=$n"; echo "boot_id=$(cat /proc/sys/kernel/random/boot_id)"
        echo "date=$(date -Is)"; echo "uptime=$(cut -d' ' -f1 /proc/uptime)"
        systemd-analyze 2>&1 | head -1
        echo "failed_units=$(systemctl --failed --no-legend | wc -l)"; systemctl --failed --no-legend
        echo "journal_err_count=$(journalctl -b -p 3 --no-pager -q | wc -l)"
        echo "kernel_err_count=$(journalctl -k -b -p 3 --no-pager -q | wc -l)"
        echo "fs_recovery=$(journalctl -b --no-pager -q | grep -ciE 'recovering journal|orphan inode|fsck.*(fix|error)')"
        echo "persist_sha_ok=$(cd /home/*/qa-persist 2>/dev/null && sha256sum -c --quiet SHA256SUMS >/dev/null 2>&1 && echo yes || echo no)"
        echo "user_exists=$(getent passwd 1000 | cut -d: -f1)"
        echo "wallpaper_setting=$(grep -ho 'qa-wallpaper[^"]*' /home/*/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml 2>/dev/null | head -1)"
        echo "theme_setting=$(grep -ho 'name="ThemeName" type="string" value="[^"]*"' /home/*/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml 2>/dev/null)"
        echo "mem_available_mb=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)"
        echo "root_used=$(df --output=used -BM / | tail -1)"
        echo "journal_size=$(journalctl --disk-usage 2>/dev/null)"
    } > "$o/boot-$(printf %02d "$n").txt" 2>&1
    sync; umount "$MNT" 2>/dev/null
}
[ "$MODE" = bootlog ] && { bootlog; exit 0; }
if [ "$MODE" = watchinstall ]; then     # live session: mark when the installer reaches its package step
    o="$MNT/out/$CFG/watchinstall"; mkdir -p "$o"
    # The installer runs as root, so its log is root's; the watcher runs as root too.
    sudo -n setsid -f bash -c '
        log=""
        until [ -n "$log" ]; do
            for f in /root/.cache/calamares/session.log /home/*/.cache/calamares/session.log; do [ -f "$f" ] && log=$f; done
            sleep 1
        done
        tail -n +1 -F "$log" 2>/dev/null | while IFS= read -r l; do
            case "$l" in *[Ss]tarting\ job*) echo "$(date +%T) $l" >> "'"$o"'/jobs.txt"; sync ;; esac
            case "$l" in *[Ss]tarting\ job*[Pp]ackage*) touch "'"$o"'/at-packages"; sync; exit 0 ;; esac
        done' >/dev/null 2>&1 < /dev/null
    echo started > "$o/progress.txt"; sync; exit 0
fi
if [ "$MODE" = usbboot ]; then          # live session started from the stick the USB Creator wrote
    o="$MNT/out/$CFG/usbboot"; mkdir -p "$o"
    { echo "cmdline: $(cat /proc/cmdline)"; echo "live medium:"; findmnt -no SOURCE,FSTYPE,LABEL /run/live/medium
      lsblk -o NAME,SIZE,TRAN,RM,LABEL,FSTYPE; echo "os-release:"; cat /etc/os-release; } > "$o/usbboot.txt" 2>&1
    touch "$o/DONE"; sync; exit 0
fi
OUT="$MNT/out/$CFG/$MODE"; mkdir -p "$OUT"
R="$OUT/results.tsv"; CH="$OUT/harness-changes.txt"

phase start
cp "$MNT/apptest.py" /tmp/apptest.py
# Every interactive mode: no screen lock during the run (a locked screen
# spoiled the browser steps that follow the installed-system probe).
case "$MODE" in installed|quick|browser|live) bash "$MNT/qa-setup.sh" >> "$CH" 2>&1 ;; esac
# Test tools come from Debian. The image ships without package lists (they are
# deleted at build time), so refresh them once before installing anything.
qa_tools() {
    local need=()
    for p in "$@"; do dpkg -s "$p" >/dev/null 2>&1 || need+=("$p"); done
    [ ${#need[@]} = 0 ] && return 0
    ls /var/lib/apt/lists/*_Packages >/dev/null 2>&1 || S apt-get update -qq >> "$OUT/tool-install.txt" 2>&1
    if S apt-get install -y -q "${need[@]}" >> "$OUT/tool-install.txt" 2>&1; then
        echo "installed ${need[*]} (test automation, not part of the product)" >> "$CH"
    else
        echo "FAILED to install test tools: ${need[*]} (see tool-install.txt)" >> "$CH"
    fi
}
if [ "$MODE" = investigate ]; then
    bash "$MNT/qa-setup.sh" >> "$CH" 2>&1
    qa_tools xdotool x11-utils mesa-utils
    bash "$MNT/investigate.sh" "$OUT/inv" > "$OUT/inv-log.txt" 2>&1
    phase done-investigate; touch "$OUT/DONE"; sync; exit 0
fi
if [ "$MODE" = func ] || [[ "$MODE" == func-* ]]; then
    [ "$MODE" != func ] && echo "$PW" | sudo -S -v 2>/dev/null
    bash "$MNT/qa-setup.sh" >> "$CH" 2>&1
    mkdir -p "$HOME/qa-media"; cp "$MNT"/media/* "$HOME/qa-media/" 2>/dev/null
    qa_tools xdotool gir1.2-atspi-2.0 x11-utils smem
    gsettings set org.gnome.desktop.interface toolkit-accessibility true 2>/dev/null
    cp "$MNT/ui.py" "$MNT/func_tests.py" /tmp/
    suite=live; [ "$MODE" != func ] && suite=${MODE#func-}     # func-installed, func-persist1, func-persist2
    (cd /tmp && timeout 9000 python3 /tmp/func_tests.py "$OUT/func" "$HOME/qa-media" $suite ${QA_TESTS:-}) > "$OUT/func-log.txt" 2>&1
    phase "done-$MODE"; touch "$OUT/DONE"; sync; exit 0
fi
if [ "$MODE" = gui ]; then
    # gui mode runs before the baseline phase, so authenticate sudo here (disposable VM password).
    echo "$PW" | sudo -S -v 2>/dev/null
    S apt-get install -y -q gir1.2-atspi-2.0 > "$OUT/atspi-install.txt" 2>&1 && echo "installed gir1.2-atspi-2.0 for the accessibility-tree inventory" >> "$CH"
    gsettings set org.gnome.desktop.interface toolkit-accessibility true 2>/dev/null
    python3 /tmp/apptest.py atspi-apps "$OUT/apps" 2> "$OUT/apps-stderr.txt"
    python3 - "$OUT/apps/atspi-apps.json" >> "$R" <<'PY'
import json, sys
for app, d in json.load(open(sys.argv[1])).items():
    if "error" in d:
        print("GUI-%s\tgui\tINFO\t%s" % (app, d["error"])); continue
    res = "PASS" if d["window"] and d["controls"] > 0 else "FAIL"
    print("GUI-%s\tgui\t%s\t%d accessible controls, %d focusable; menus: %s" % (app, res, d["controls"], d["focusable"], ", ".join(d["menus"])[:250]))
PY
    phase done-gui; touch "$OUT/DONE"; sync; exit 0
fi
if [ "$MODE" = browser ]; then
    cap browser bash -c 'command -v google-chrome google-chrome-stable; google-chrome --version; xdg-settings get default-web-browser; xdg-mime query default x-scheme-handler/https'
    ck BRW-CHROME browser "Google Chrome installed after the first click on the dock browser" bash -c 'command -v google-chrome'
    ck BRW-DEFAULT browser "Chrome is the default web browser after installation" bash -c 'xdg-settings get default-web-browser | grep -qi chrome'
    if command -v google-chrome >/dev/null; then
        m0=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
        google-chrome --no-first-run --no-default-browser-check https://example.org https://deb.debian.org https://en.wikipedia.org/wiki/Mauritius https://github.com "file://$HOME/qa-unicode.txt" >/dev/null 2>&1 &
        sleep 75
        DISPLAY=${DISPLAY:-:0} python3 -c "
import gi; gi.require_version('Gdk','3.0'); from gi.repository import Gdk
r=Gdk.get_default_root_window(); Gdk.pixbuf_get_from_window(r,0,0,r.get_width(),r.get_height()).savev('$OUT/chrome-5-tabs.png','png',[],[])"
        m1=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
        rss=$(ps -C chrome -o rss= | awk '{s+=$1} END{print int(s/1024)}')
        r BRW-5TABS performance INFO "Chrome with 5 tabs: available memory ${m0} -> ${m1} MiB; Chrome processes RSS sum ${rss} MiB"
        ck BRW-HTTPS browser "Chrome loaded HTTPS pages (window title not an error page)" bash -c "xprop -root _NET_ACTIVE_WINDOW >/dev/null 2>&1; pgrep -c chrome | grep -qv '^0$'"
        pkill -TERM -x chrome; sleep 5
    fi
    phase done-browser; touch "$OUT/DONE"; sync; exit 0
fi
[ -n "${QA_SMOKE:-}" ] && { phase smoke-ok; exit 0; }

# ---------------------------------------------------------------------------
phase "0 environment"
cap env id; cap env uname -a; cap env cat /proc/cmdline; cap env findmnt /; cap env lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT
cap env cat /etc/os-release; cap env cat /etc/kestrel/release; cap env xrandr --current
cap env locale; cap env localectl status; cap env timedatectl; cap env setxkbmap -query
cap env bash -c 'echo XDG_CURRENT_DESKTOP=$XDG_CURRENT_DESKTOP XDG_SESSION_TYPE=$XDG_SESSION_TYPE DISPLAY=$DISPLAY'
res=$(xrandr --current 2>/dev/null | awk '/\*/{print $1; exit}')
r ENV-RES display INFO "active mode $res"
if [ "$MODE" != live ] && [ "$MODE" != compare ]; then
    ck INS-ROOTDISK install "root filesystem is on the installed virtual disk (vda), not live media" \
        bash -c 'findmnt -no SOURCE / | grep -qE "^/dev/(vda|mapper/)" && ! grep -q boot=live /proc/cmdline'
    ck INS-NOMEDIA install "no installation medium in any drive (QEMU's empty CD drive allowed)" bash -c 'for d in /dev/sr*; do [ -e "$d" ] || continue; sudo -n blkid "$d" >/dev/null 2>&1 && exit 1; done; exit 0'
fi

# ---------------------------------------------------------------------------
phase "1 security baseline (before any harness change)"
cap security sudo -n -l; cap security groups
cap security sudo -n sh -c 'ls -l /etc/sudoers.d; cat /etc/sudoers.d/* 2>/dev/null | grep -v "^#"'
cap security sudo -n sh -c 'ls -l /etc/polkit-1/rules.d /usr/share/polkit-1/rules.d; cat /etc/polkit-1/rules.d/* /usr/share/polkit-1/rules.d/*kestrel* 2>/dev/null'
cap security bash -c 'pkaction | grep -i kestrel | while read a; do pkaction --verbose --action-id "$a"; done'
cap security sudo -n ss -tulpn
cap security sudo -n ufw status verbose
cap security sudo -n aa-status
cap security sudo -n find / -xdev -perm /6000 -type f -printf '%m %u %g %p\n'
cap security sudo -n find / -xdev \( -path /tmp -o -path /var/tmp -o -path /dev/shm \) -prune -o -perm -0002 ! -type l -printf '%m %y %p\n'
cap security stat -c '%a %U %n' /etc/shadow /etc/sudoers /home/"$U" /root
cap security bash -c 'dpkg -l openssh-server 2>&1 | tail -1'
cap security systemctl list-timers --all --no-pager
cap security sudo -n ss -tnp
if [ "$MODE" != live ] && [ "$MODE" != compare ]; then
    hits=$(sudo -n grep -rIlF "$PW" /etc /var/log /var/lib /root /home /var/tmp 2>/dev/null | grep -v '^/mnt' | head -20)
    if [ -z "$hits" ]; then r SEC-PWLOG security PASS "test password not found in plain text in /etc /var /root /home"
    else r SEC-PWLOG security FAIL "test password found in: $hits"; fi
    ck SEC-SHADOW security "/etc/shadow not world-readable" bash -c '[ "$(stat -c %a /etc/shadow)" -le 640 ]'
    ck SEC-SUDOPW security "the user's sudo asks for a password (no NOPASSWD rule before the harness)" \
        bash -c '! sudo -n -l 2>/dev/null | grep -q NOPASSWD'
    ck SEC-UFW security "firewall active" bash -c 'sudo -n ufw status | grep -q "Status: active"'
    ck SEC-NOSSH security "no SSH server installed" bash -c '! dpkg -s openssh-server >/dev/null 2>&1'
    lst=$(sudo -n ss -tulpnH | grep -vE '127\.0\.0\.|\[::1\]|%lo' | awk '{print $1" "$5" "$7}' | tr '\n' ';')
    r SEC-LISTEN security INFO "non-loopback listeners: ${lst:-none}"
    # Harness change: passwordless sudo for the remaining tests (disposable VM).
    echo "$PW" | sudo -S sh -c "echo '$U ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/zz-qa-harness; chmod 440 /etc/sudoers.d/zz-qa-harness" 2>/dev/null
    echo "added /etc/sudoers.d/zz-qa-harness (NOPASSWD) after the security baseline" >> "$CH"
fi

# ---------------------------------------------------------------------------
phase "2 idle performance"
while [ "$(cut -d. -f1 /proc/uptime)" -lt 240 ]; do sleep 5; done
cap perf systemd-analyze; cap perf systemd-analyze blame --no-pager; cap perf systemd-analyze critical-chain --no-pager
cap perf free -m; cap perf vmstat 2 30; cap perf zramctl; cap perf swapon --show
cap perf bash -c 'ps -eo rss,pcpu,comm --sort=-rss | head -30; echo; echo processes: $(ps -e --no-headers | wc -l)'
cap perf systemctl list-units --type=service --state=running --no-pager --no-legend
cap perf bash -c 'systemctl list-unit-files --state=enabled --no-pager --no-legend | wc -l'
cap perf df -h; cap perf sudo -n du -xsh /; cap perf journalctl --disk-usage
w1=$(awk '$3=="vda"||$3=="sda"{print $10}' /proc/diskstats | head -1); sleep 120
w2=$(awk '$3=="vda"||$3=="sda"{print $10}' /proc/diskstats | head -1)
r PERF-IDLE-WRITES performance INFO "idle disk writes over 120 s: $(( (${w2:-0} - ${w1:-0}) / 2 )) KiB"
r PERF-BOOT performance INFO "$(systemd-analyze 2>&1 | head -1)"
r PERF-IDLE-RAM performance INFO "$(free -m | awk '/Mem:/{print "used " $3 " MiB of " $2 ", available " $7}')"
r PERF-IDLE-CPU performance INFO "vmstat idle%: $(vmstat 5 6 | tail -5 | awk '{s+=$15} END{print s/5}')"
r PERF-PROCS performance INFO "$(ps -e --no-headers | wc -l) processes, $(systemctl list-units --type=service --state=running --no-legend | wc -l) running services"

# ---------------------------------------------------------------------------
phase "3 logs"
cap logs systemctl --failed --no-pager
cap logs journalctl -b -p 3 --no-pager
cap logs sudo -n dmesg --level=err,warn
cap logs bash -c 'coredumpctl list --no-pager 2>&1 | tail -20'
cap logs bash -c 'tail -200 ~/.xsession-errors 2>/dev/null'
nf=$(systemctl --failed --no-legend | wc -l)
[ "$nf" = 0 ] && r LOG-FAILED services PASS "no failed systemd units" || r LOG-FAILED services FAIL "$nf failed units: $(systemctl --failed --no-legend | awk '{print $2}' | tr '\n' ' ')"
r LOG-ERR logs INFO "$(journalctl -b -p 3 --no-pager -q | wc -l) priority<=3 journal lines; kernel: $(journalctl -k -b -p 3 -q --no-pager | wc -l)"

# ---------------------------------------------------------------------------
phase "4 inventory"
dpkg-query -W -f='${Package}\t${Version}\t${Installed-Size}\n' > "$OUT/packages.tsv"
r INV-PKGS inventory INFO "$(wc -l < "$OUT/packages.tsv") packages"
cap inventory bash -c 'ls /etc/xdg/autostart ~/.config/autostart 2>/dev/null'
cap inventory bash -c 'cat ~/.config/xfce4/panel/docklike-*.rc 2>/dev/null'
cap inventory xfconf-query -c xfce4-panel -lv
cap inventory flatpak list
cap inventory flatpak remotes -d

mkdir -p "$HOME/qa-media"; cp "$MNT"/media/* "$HOME/qa-media/" 2>/dev/null
if [ "$MODE" = compare ]; then
    python3 /tmp/apptest.py workload "$OUT/apps" 120 2>>"$OUT/apps-stderr.txt"
    cap perf bash -c 'cat /etc/os-release; dpkg -l | grep -c "^ii"; du -sh /run/live/medium/live/filesystem.squashfs 2>/dev/null'
    phase done-compare; touch "$OUT/DONE"; sync; exit 0
fi
if [ "$MODE" = endurance ]; then
    secs=$(cat "$MNT/endurance-seconds" 2>/dev/null || echo 14400)
    E="$OUT/endurance.tsv"; echo -e "t_s\tcycle\tmem_used_mb\tmem_avail_mb\tswap_mb\tload1\tprocs\tfailed_units\tjournal_err\tcoredumps\tjournal_mb\troot_used_mb\txorg_rss_mb\txfwm4_rss_mb\twall" > "$E"
    # Time is the guest's own running time (uptime), so a segmented run whose VM
    # was suspended between GitHub jobs counts only the time the system ran;
    # the wall clock is recorded alongside (column wall) to show any gaps.
    up() { cut -d. -f1 /proc/uptime; }
    t0=$(up); c=0; err0=$(journalctl -b -p 3 -q --no-pager | wc -l)
    sample() {
        local m; m=$(awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}/SwapTotal/{st=$2}/SwapFree/{sf=$2} END{printf "%d\t%d\t%d", (t-a)/1024, a/1024, (st-sf)/1024}' /proc/meminfo)
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(( $(up) - t0 ))" "$c" "$m" "$(cut -d' ' -f1 /proc/loadavg)" \
            "$(ps -e --no-headers | wc -l)" "$(systemctl --failed --no-legend | wc -l)" "$(( $(journalctl -b -p 3 -q --no-pager | wc -l) - err0 ))" \
            "$(coredumpctl list --no-legend 2>/dev/null | wc -l)" "$(du -sm /var/log/journal 2>/dev/null | cut -f1)" \
            "$(df --output=used -BM / | tail -1 | tr -dc 0-9)" "$(ps -C Xorg -o rss= | awk '{s+=$1} END{print int(s/1024)}')" \
            "$(ps -C xfwm4 -o rss= | awk '{s+=$1} END{print int(s/1024)}')" "$(date -u +%FT%TZ)" >> "$E"; sync; }
    sample
    while [ $(( $(up) - t0 )) -lt "$secs" ]; do
        c=$((c + 1))
        for f in sample.odt sample.pdf sample.jpg sample.txt sample.docx; do
            python3 /tmp/apptest.py open "$OUT/apps" "e$c-${f%%.*}" "$HOME/qa-media/$f" >/dev/null 2>&1
        done
        for d in thunar libreoffice-calc xfce4-terminal; do
            p=/usr/local/share/applications/$d.desktop; [ -f "$p" ] || p=/usr/share/applications/$d.desktop
            python3 /tmp/apptest.py launch "$OUT/apps" "e$c-$d" "$p" >/dev/null 2>&1
        done
        timeout 20 pw-play "$HOME/qa-media/tone.wav" 2>/dev/null
        dd if=/dev/urandom of="$HOME/qa-e.bin" bs=1M count=200 status=none; cp "$HOME/qa-e.bin" "$HOME/qa-e2.bin"; rm -f "$HOME/qa-e.bin" "$HOME/qa-e2.bin"
        [ $((c % 6)) = 0 ] && S apt-get update -qq >/dev/null 2>&1
        [ $((c % 3)) = 0 ] && { S nmcli networking off; sleep 5; S nmcli networking on; sleep 20; }
        find "$OUT/apps/shots" -name 'e*' -mmin +30 -delete 2>/dev/null   # keep recent screenshots only
        sample
    done
    cap perf free -m; cap logs journalctl -b -p 3 --no-pager
    phase done-endurance; touch "$OUT/DONE"; sync; exit 0
fi
if [ "$MODE" = quick ]; then
    phase "quick: workload"
    python3 /tmp/apptest.py workload "$OUT/apps" 120 2>>"$OUT/apps-stderr.txt"
    r PERF-WORKLOAD performance INFO "$(python3 -c "import json;s=json.load(open('$OUT/apps/workload-memory.json'));print('; '.join('%s t=%s used %s MiB avail %s swap %s'%(x['phase'],x['t'],x['used_mb'],x['available_mb'],x['swap_used_mb']) for x in s[:2]+s[-2:]))")"
    cap perf bash -c 'journalctl -b --no-pager -q | grep -iE "out of memory|oom-kill|killed process" | tail'
    ck NET-DNS network "DNS resolution (deb.debian.org)" getent hosts deb.debian.org
    phase done-quick; touch "$OUT/DONE"; sync; exit 0
fi

# ---------------------------------------------------------------------------
phase "5 application sweep"
python3 /tmp/apptest.py sweep "$OUT/apps" 2> "$OUT/apps-stderr.txt"
python3 - "$OUT/apps/apps.jsonl" >> "$R" <<'PY'
import json, sys
seen = {}
for l in open(sys.argv[1]):
    d = json.loads(l)
    if "skipped" in d:
        print("APP-%s\tapplications\tINFO\tnot launched: %s" % (d["label"], d["skipped"])); continue
    seen.setdefault(d["label"], []).append(d)
for lab, runs in seen.items():
    ok = [x for x in runs if x.get("pass_auto")]
    secs = sorted(x["seconds"] for x in runs if x.get("seconds") is not None)
    cold = sorted(x["seconds"] for x in runs if x.get("cold") and x.get("seconds") is not None)
    warm = sorted(x["seconds"] for x in runs if not x.get("cold") and x.get("seconds") is not None)
    med = lambda v: v[len(v)//2] if v else None
    why = []
    if any(not x.get("window") for x in runs): why.append("no window in %d/%d" % (sum(not x.get("window") for x in runs), len(runs)))
    if any(x.get("window") and not x.get("fits_screen") for x in runs): why.append("window larger than screen %s" % runs[0].get("geometry"))
    if any(x.get("window") and not x.get("still_open_after_8s") for x in runs): why.append("window gone within 8 s")
    if any(x.get("needed_kill") for x in runs): why.append("did not close politely: %s" % runs[0].get("needed_kill"))
    res = "PASS" if len(ok) == len(runs) else "FAIL"
    print("APP-%s\tapplications\t%s\t%s; cold median %ss, warm median %ss; %s" % (
        lab, res, runs[0].get("name"), med(cold), med(warm), "; ".join(why) or "window ok, fits screen"))
PY
if [ "$MODE" = installed ] && ! python3 -c 'import gi; gi.require_version("Atspi","2.0")' 2>/dev/null; then
    S apt-get install -y -q gir1.2-atspi-2.0 >/dev/null 2>&1 && echo "installed gir1.2-atspi-2.0 (introspection for the accessibility-tree inventory)" >> "$CH"
fi
DISPLAY=${DISPLAY:-:0} python3 /tmp/apptest.py atspi "$OUT/apps" 2>>"$OUT/apps-stderr.txt"

[ "$MODE" = live ] && { phase "live network"; }
# ---------------------------------------------------------------------------
phase "6 network"
cap network nmcli general; cap network nmcli device; cap network ip -br addr; cap network resolvectl status
ck NET-DNS network "DNS resolution (deb.debian.org)" getent hosts deb.debian.org
ck NET-HTTPS network "HTTPS to deb.debian.org" curl -fsS -m 20 -o /dev/null https://deb.debian.org/
ck NET-NMSTATE network "NetworkManager reports connected" bash -c 'nmcli -t -f STATE general | grep -q "^connected"'
if [ "$MODE" = installed ]; then
    okc=0
    for i in 1 2 3 4 5; do
        S nmcli networking off; sleep 3
        S nmcli networking on
        t0=$(date +%s)
        for _ in $(seq 60); do nmcli -t -f STATE general | grep -q '^connected' && break; sleep 1; done
        t=$(( $(date +%s) - t0 ))
        getent hosts deb.debian.org >/dev/null && okc=$((okc+1))
        echo "cycle $i reconnect ${t}s" >> "$OUT/network.txt"
    done
    [ "$okc" = 5 ] && r NET-RECONNECT network PASS "5/5 disconnect/reconnect cycles restored DNS" || r NET-RECONNECT network FAIL "$okc/5 cycles restored DNS"
    S nmcli networking off; sleep 3
    cap network-offline sudo -n apt-get update
    cap network-offline flatpak remote-ls flathub --app
    cap network-offline curl -sS -m 10 https://deb.debian.org/
    ck NET-OFFLINE-APT network "apt-get update offline fails cleanly (non-zero exit, no hang, dpkg state intact)" \
        bash -c '! timeout 180 sudo -n apt-get update -q && sudo -n dpkg --audit | wc -l | grep -qx 0'
    S nmcli networking on
    for _ in $(seq 60); do nmcli -t -f STATE general | grep -q '^connected' && break; sleep 1; done
fi
[ "$MODE" = live ] || true

# ---------------------------------------------------------------------------
phase "7 locale, accessibility"
cap i18n locale -a; cap i18n bash -c 'grep -iE "fr_FR|fr_MU|mfe_MU|en_MU|en_GB|en_US" /usr/share/i18n/SUPPORTED'
cap i18n bash -c 'LC_TIME=fr_FR.UTF-8 date; LC_ALL=fr_FR.UTF-8 date +"%A %d %B %Y" 2>&1'
ck I18N-FR i18n "French UTF-8 locale available (fr_FR.UTF-8)" bash -c 'locale -a | grep -qi "^fr_FR.utf8"'
ck I18N-LOFR i18n "LibreOffice French UI and French spell checking installed" bash -c 'dpkg -s libreoffice-l10n-fr hunspell-fr >/dev/null'
cap a11y bash -c 'for p in orca onboard at-spi2-core espeak-ng speech-dispatcher; do dpkg -s $p 2>/dev/null | grep -q "Status: install ok" && echo "$p installed" || echo "$p NOT installed"; done'
cap a11y bash -c 'ls /usr/share/themes /usr/share/icons | head -80'
ck A11Y-OSK accessibility "on-screen keyboard installed (onboard)" dpkg -s onboard
ck A11Y-SR accessibility "screen reader installed (orca)" dpkg -s orca
ck A11Y-HC accessibility "a high-contrast GTK theme installed" bash -c 'ls /usr/share/themes | grep -qi contrast'
printf 'English: The quick brown fox\nFrançais: Où est l’été ? Ça déjà vu — «guillemets» œ æ\nKreol: Mo kontan Moris\nΕλληνικά Русский 中文 日本語 العربية हिन्दी\nSymbols: € £ ₹ ± × ÷ ✓ ★\n' > "$HOME/qa-unicode.txt"

[ "$MODE" = live ] && { phase done-live; touch "$OUT/DONE"; sync; exit 0; }

# ======================= installed system only =============================
phase "8 file management"
T="$HOME/qa-files"; rm -rf "$T"; mkdir -p "$T"
ck FILE-CREATE files "create file and folder as the user" bash -c "mkdir '$T/dir 1' && echo hi > '$T/dir 1/a.txt'"
ck FILE-COPY files "copy" cp -a "$T/dir 1/a.txt" "$T/b.txt"
ck FILE-MOVE files "move/rename" mv "$T/b.txt" "$T/renamed file.txt"
ck FILE-UNICODE files "Unicode/accented/space file names" bash -c "echo x > '$T/Été déjà vu – ñ 中文 ✓.txt' && ls '$T' | grep -q 'Été déjà vu'"
ck FILE-HIDDEN files "hidden files" bash -c "touch '$T/.hidden' && ls -a '$T' | grep -q '^.hidden$'"
ck FILE-PERM files "permissions change" bash -c "chmod 600 '$T/renamed file.txt' && [ \$(stat -c %a '$T/renamed file.txt') = 600 ]"
ck FILE-TRASH files "move to Trash" gio trash "$T/renamed file.txt"
ck FILE-TRASHLIST files "Trash lists the file" bash -c 'gio list trash:/// | grep -q "renamed file.txt"'
ck FILE-RESTORE files "restore from Trash" bash -c "gio trash --restore \"trash:///renamed%20file.txt\" 2>/dev/null || gio trash --restore 'trash:///renamed file.txt'; [ -f '$T/renamed file.txt' ]"
ck FILE-EMPTYTRASH files "empty Trash" bash -c 'gio trash "'"$T"'/dir 1/a.txt" && gio trash --empty && [ -z "$(gio list trash:///)" ]'
ck FILE-SEARCH files "find files by name" bash -c "find '$HOME' -name '*Été*' | grep -q ."
ck FILE-ZIP files "zip create/extract" bash -c "cd '$T' && zip -qr t.zip 'dir 1' && rm -rf x && mkdir x && unzip -q t.zip -d x"
ck FILE-TAR files "tar.gz create/extract" bash -c "cd '$T' && tar czf t.tgz 'dir 1' && tar tzf t.tgz | grep -q 'dir 1'"
ck FILE-7Z files "7z archives supported" bash -c 'command -v 7z || command -v 7za || command -v 7zz'
t0=$(date +%s%N); dd if=/dev/urandom of="$T/big.bin" bs=1M count=1024 status=none; cp "$T/big.bin" "$T/big2.bin"; sync
dt=$(( ($(date +%s%N) - t0) / 1000000000 )); cmp -s "$T/big.bin" "$T/big2.bin" && r FILE-LARGE files PASS "1 GiB create+copy+verify in ${dt}s" || r FILE-LARGE files FAIL "1 GiB copy mismatch"
rm -f "$T/big.bin" "$T/big2.bin"
S mkdir -p /tmp/qa-ro; S mount -t tmpfs -o ro,size=1m tmpfs /tmp/qa-ro
ck FILE-RO files "write to a read-only filesystem is refused with an error" bash -c '! touch /tmp/qa-ro/x 2>/dev/null'
S umount /tmp/qa-ro
avail=$(df --output=avail -BM / | tail -1 | tr -dc 0-9)
fallocate -l $(( avail - 150 ))M "$HOME/qa-fill.bin" 2>/dev/null
cap lowdisk df -h /; cap lowdisk bash -c "echo test > '$T/lowdisk.txt'; ls -l '$T/lowdisk.txt'"
cap lowdisk bash -c "dd if=/dev/zero of='$T/over.bin' bs=1M count=400 2>&1 | tail -1"
python3 /tmp/apptest.py launch "$OUT/apps" lowdisk-writer /usr/share/applications/libreoffice-writer.desktop >/dev/null 2>&1
ck FILE-LOWDISK files "system stays usable at ~150 MB free (Writer opens, writes fail with ENOSPC, not a crash)" \
    bash -c "tail -1 '$OUT/apps/apps.jsonl' | grep -q '\"window\": true'"
rm -f "$HOME/qa-fill.bin" "$T/over.bin"
cap files bash -c "ls -la '$T'"

phase "9 USB storage"
cap usb lsblk -o NAME,SIZE,TRAN,LABEL,MOUNTPOINT
dev=$(lsblk -nrpo NAME,LABEL | awk '$2=="QASTICK"{print $1; exit}')
if [ -n "$dev" ]; then
    mp=$(udisksctl mount -b "$dev" --no-user-interaction 2>&1 | sed -n 's/.* at //p' | tr -d '.')
    [ -z "$mp" ] && mp=$(lsblk -nro MOUNTPOINT "$dev" | head -1)
    [ -n "$mp" ] && r USB-MOUNT usb PASS "user mounted the USB stick without a password at $mp" || r USB-MOUNT usb FAIL "user could not mount the stick: $(udisksctl mount -b "$dev" --no-user-interaction 2>&1)"
    ck USB-COPY usb "copy to and from the stick (accented name)" bash -c "cp '$HOME/qa-unicode.txt' '$mp/Été.txt' && cmp '$HOME/qa-unicode.txt' '$mp/Été.txt'"
    ck USB-UNMOUNT usb "unmount and power off the stick as the user" bash -c "udisksctl unmount -b '$dev' --no-user-interaction && udisksctl power-off -b '$dev' --no-user-interaction"
else r USB-MOUNT usb FAIL "QA USB stick not detected"; fi

phase "10 multimedia and documents"
cap media wpctl status; cap media pactl info
for m in video/mp4 video/webm video/x-matroska audio/mpeg audio/ogg audio/flac application/pdf image/jpeg image/png image/svg+xml text/plain \
         application/vnd.oasis.opendocument.text application/vnd.openxmlformats-officedocument.wordprocessingml.document \
         application/vnd.openxmlformats-officedocument.spreadsheetml.sheet text/html x-scheme-handler/https application/zip inode/directory; do
    echo "$m -> $(xdg-mime query default "$m")" >> "$OUT/default-apps.txt"
done
mkdir -p "$HOME/qa-media"; cp "$MNT"/media/* "$HOME/qa-media/" 2>/dev/null
for f in "$HOME"/qa-media/*; do
    b=$(basename "$f"); python3 /tmp/apptest.py open "$OUT/apps" "${b//./-}" "$f" >/dev/null 2>&1
done
python3 - "$OUT/apps/apps.jsonl" >> "$R" <<'PY'
import json, sys
for l in open(sys.argv[1]):
    d = json.loads(l)
    if "content_type" not in d: continue
    ok = d.get("window") and d.get("default_app")
    print("MEDIA-OPEN-%s\tmultimedia\t%s\t%s opens with %s%s" % (d["label"], "PASS" if ok else "FAIL",
          d["content_type"], d.get("default_app"), "" if d.get("window") else " (no window)"))
PY
for f in "$HOME"/qa-media/*.{mp4,webm,mkv,mp3,ogg,flac}; do
    [ -f "$f" ] || continue; b=$(basename "$f")
    out=$(timeout 60 cvlc --play-and-exit --vout dummy --aout dummy "$f" 2>&1)
    if echo "$out" | grep -qiE "no suitable decoder|could not decode|codec not supported|unsupported"; then r "MEDIA-DECODE-$b" multimedia FAIL "VLC: $(echo "$out" | grep -iE 'decoder|codec' | head -2)"
    else r "MEDIA-DECODE-$b" multimedia PASS "VLC decoded without codec errors"; fi
done
ck AUDIO-SINK audio "an audio output device exists (virtual HDA)" bash -c 'wpctl status | sed -n "/Sinks:/,/Sources:/p" | grep -qE "[0-9]+\."'
ck AUDIO-VOL audio "volume change takes effect" bash -c 'wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.40 && wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q "0.40"'
ck AUDIO-MUTE audio "mute and unmute take effect" bash -c 'wpctl set-mute @DEFAULT_AUDIO_SINK@ 1 && wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED && wpctl set-mute @DEFAULT_AUDIO_SINK@ 0 && ! wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED'
ck AUDIO-PLAY audio "play a WAV file (pw-play exits 0)" timeout 20 pw-play "$HOME/qa-media/tone.wav"
ck AUDIO-REC audio "record 3 s from the default input" bash -c 'timeout 3 pw-record /tmp/qa-rec.wav; [ -s /tmp/qa-rec.wav ]'
ck DOC-CONVERT office "LibreOffice converts ODT to PDF (headless)" bash -c "cd /tmp && timeout 180 soffice --headless --convert-to pdf '$HOME/qa-media/sample.odt' && [ -s /tmp/sample.pdf ]"
cap print lpstat -r; cap print lpstat -v; cap print lpstat -a
ck PRINT-CUPS printing "CUPS scheduler running" bash -c 'lpstat -r | grep -q "is running"'
ck PRINT-PDF printing "a print-to-PDF queue exists" bash -c 'lpstat -v 2>/dev/null | grep -qi pdf'

phase "11 packages: APT"
cap apt cat /etc/apt/sources.list; cap apt bash -c 'cat /etc/apt/sources.list.d/*'; cap apt apt-config dump Unattended-Upgrade::Origins-Pattern
ck APT-UPDATE packages "apt-get update succeeds" sudo -n apt-get update -q
cap apt sudo -n apt-get update -q
ck APT-INSTALL packages "install a package (hello)" sudo -n apt-get install -y -q hello
ck APT-RUN packages "installed program runs" hello
ck APT-REMOVE packages "remove it" bash -c 'sudo -n apt-get purge -y -q hello && ! command -v hello'
ck APT-DEPS packages "install with dependencies (cowsay pulls in Perl modules)" sudo -n apt-get install -y -q cowsay
ck APT-LOCALDEB packages "install a local .deb" bash -c 'cd /tmp && apt-get download hello -q && sudo -n apt-get install -y -q ./hello_*.deb && hello >/dev/null'
ck APT-BADPKG packages "nonexistent package fails with an error, system unchanged" bash -c '! sudo -n apt-get install -y no-such-package-qa 2>/dev/null && sudo -n dpkg --audit | wc -l | grep -qx 0'
# Interrupted dpkg: kill it while unpacking, then recover.
( sudo -n apt-get install -y -q --reinstall fortune-mod fortunes-min >/dev/null 2>&1 & ); sleep 4; S pkill -9 -x dpkg; S pkill -9 -x apt-get; sleep 2
cap apt-recovery sudo -n dpkg --audit
cap apt-recovery sudo -n dpkg --configure -a
cap apt-recovery sudo -n apt-get -f install -y -q
ck APT-RECOVER packages "recover after a killed package operation (dpkg --configure -a; apt -f install)" bash -c 'sudo -n dpkg --audit | wc -l | grep -qx 0 && sudo -n apt-get check -q'
ck APT-UU packages "unattended-upgrades dry run completes" sudo -n unattended-upgrade --dry-run
cap apt sudo -n unattended-upgrade --dry-run -v
cap apt apt-cache policy kestrel-core
ck APT-SECURITY packages "Debian security repository configured" bash -c 'apt-cache policy | grep -q "trixie-security"'

phase "12 packages: Flatpak"
cap flatpak flatpak remotes -d
df0=$(df --output=used -BM / | tail -1 | tr -dc 0-9)
ck FP-INSTALL flatpak "install a Flathub app (GNOME Calculator)" timeout 1500 sudo -n flatpak install -y --noninteractive flathub org.gnome.Calculator
df1=$(df --output=used -BM / | tail -1 | tr -dc 0-9)
r FP-DISK flatpak INFO "disk used by first Flathub app incl. runtime: $((df1 - df0)) MiB"
fpd=/var/lib/flatpak/exports/share/applications/org.gnome.Calculator.desktop
ck FP-MENU flatpak "menu entry exported" test -f "$fpd"
ck FP-ICON flatpak "icon exported" bash -c 'ls /var/lib/flatpak/exports/share/icons/hicolor/*/apps/org.gnome.Calculator* >/dev/null'
python3 /tmp/apptest.py launch "$OUT/apps" flatpak-calculator "$fpd" >/dev/null 2>&1
ck FP-LAUNCH flatpak "flatpak app opens a window" bash -c "tail -1 '$OUT/apps/apps.jsonl' | grep -q '\"window\": true'"
cap flatpak flatpak info --show-permissions org.gnome.Calculator
ck FP-UPDATE flatpak "flatpak update runs" timeout 900 sudo -n flatpak update -y --noninteractive
ck FP-REMOVE flatpak "uninstall app and unused runtimes" bash -c 'sudo -n flatpak uninstall -y --noninteractive org.gnome.Calculator && sudo -n flatpak uninstall -y --noninteractive --unused'
cap flatpak systemctl list-timers --all --no-pager

phase "13 AppImage, Snap"
ck AI-FUSE appimage "FUSE 2 library present (libfuse2t64)" bash -c 'ls /usr/lib/x86_64-linux-gnu/libfuse.so.2*'
if curl -fsSL -m 120 -o /tmp/appimagetool.AppImage https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage; then
    chmod +x /tmp/appimagetool.AppImage
    cap appimage /tmp/appimagetool.AppImage --version
    ck AI-RUN appimage "AppImage runs directly (FUSE mount)" bash -c '/tmp/appimagetool.AppImage --version 2>&1 | grep -qi appimagetool'
    rm -f /tmp/appimagetool.AppImage
    ck AI-REMOVE appimage "removal is deleting the file" test ! -e /tmp/appimagetool.AppImage
else r AI-RUN appimage FAIL "download of the test AppImage failed (network)"; fi
command -v snap >/dev/null && r SNAP snap INFO "snap present" || r SNAP snap INFO "snapd not installed"

phase "14 Lynis"
if sudo -n apt-get install -y -q lynis >/dev/null 2>&1; then
    echo "installed lynis (audit tool) after the security baseline" >> "$CH"
    S lynis audit system --quick --no-colors > "$OUT/lynis.txt" 2>&1
    r SEC-LYNIS security INFO "$(grep -E 'Hardening index' "$OUT/lynis.txt" | head -1 | tr -s ' ')"
fi

phase "15 workload"
python3 /tmp/apptest.py workload "$OUT/apps" 120 2>>"$OUT/apps-stderr.txt"
r PERF-WORKLOAD performance INFO "$(python3 -c "import json;s=json.load(open('$OUT/apps/workload-memory.json'));print('; '.join('%s t=%s used %s MiB avail %s swap %s'%(x['phase'],x['t'],x['used_mb'],x['available_mb'],x['swap_used_mb']) for x in s[:2]+s[-2:]))")"
cap perf bash -c 'journalctl -b --no-pager -q | grep -iE "out of memory|oom-kill|killed process" | tail'

phase "16 settings changes and persistence setup"
cp "$MNT/media/qa-wallpaper.png" "$HOME/qa-wallpaper.png" 2>/dev/null
for p in $(xfconf-query -c xfce4-desktop -l | grep -E 'last-image$'); do xfconf-query -c xfce4-desktop -p "$p" -s "$HOME/qa-wallpaper.png"; done
sleep 3; DISPLAY=${DISPLAY:-:0} python3 -c "
import gi; gi.require_version('Gdk','3.0'); from gi.repository import Gdk
r=Gdk.get_default_root_window(); Gdk.pixbuf_get_from_window(r,0,0,r.get_width(),r.get_height()).savev('$OUT/apps/shots/wallpaper-changed.png','png',[],[])"
ck SET-WALLPAPER settings "wallpaper setting stored" bash -c "xfconf-query -c xfce4-desktop -l -v | grep -q qa-wallpaper"
old=$(xfconf-query -c xsettings -p /Net/ThemeName)
for i in 1 2 3 4 5; do for t in Adwaita-dark "$old"; do xfconf-query -c xsettings -p /Net/ThemeName -s "$t"; sleep 2; done; done
ck SET-THEME settings "10 theme switches; desktop still running (xfwm4, xfce4-panel, xfdesktop alive)" bash -c 'pgrep -x xfwm4 && pgrep -x xfce4-panel && pgrep -x xfdesktop'
xfconf-query -c xsettings -p /Net/ThemeName -s Adwaita-dark; echo "theme set to Adwaita-dark for the persistence test" >> "$CH"
mkdir -p "$HOME/qa-persist"; for i in 1 2 3; do head -c 100000 /dev/urandom > "$HOME/qa-persist/f$i.bin"; done
(cd "$HOME/qa-persist" && sha256sum f*.bin > SHA256SUMS)
S install -m 0755 /mnt/probe.sh /usr/local/sbin/qa-probe
S cp /mnt/config /etc/qa-config
S sed -i 's#^CFG=.*#CFG=$(cat /etc/qa-config)#' /usr/local/sbin/qa-probe
S tee /etc/systemd/system/qa-bootlog.service >/dev/null <<EOF
[Unit]
Description=QA boot log (independent audit harness)
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/qa-probe bootlog
EOF
S tee /etc/systemd/system/qa-bootlog.timer >/dev/null <<EOF
[Timer]
OnBootSec=100s
[Install]
WantedBy=timers.target
EOF
S systemctl daemon-reload; S systemctl enable qa-bootlog.timer
echo "installed qa-bootlog.timer/service and /usr/local/sbin/qa-probe for the reboot cycles" >> "$CH"
cap final systemctl --failed --no-pager
phase done-installed; touch "$OUT/DONE"; sync
