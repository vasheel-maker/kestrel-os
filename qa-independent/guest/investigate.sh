#!/bin/bash
# Phase II root-cause investigation (baseline ISO, live session). Writes INV/*.txt
set -u
INV="$1"; mkdir -p "$INV"; PW=kestreltest26
c() { local f=$1; shift; { echo "\$ $*"; timeout 120 "$@" 2>&1; echo "[exit $?]"; echo; } >> "$INV/$f.txt"; }
shot() { python3 -c "
import gi; gi.require_version('Gdk','3.0'); from gi.repository import Gdk
r=Gdk.get_default_root_window(); Gdk.pixbuf_get_from_window(r,0,0,r.get_width(),r.get_height()).savev('$INV/$1.png','png',[],[])"; }
wid() { xdotool search --sync --onlyvisible --name "$1" 2>/dev/null | tail -1; }

# --- QA-004: Software window size
c software gsettings list-recursively org.gnome.software
c software bash -c 'ls -la ~/.config/gnome-software ~/.local/share/gnome-software 2>&1; dpkg -l gnome-software | tail -1'
gnome-software >/dev/null 2>&1 & sleep 12
w=$(wid "Software"); c software xprop -id "$w" WM_NORMAL_HINTS _NET_WM_STATE _GTK_FRAME_EXTENTS WM_CLASS
c software xwininfo -id "$w"
c software xprop -root _NET_WORKAREA
shot software-default
xdotool key --window "$w" super+Up 2>/dev/null; sleep 2; c software xwininfo -id "$w"
pkill -f gnome-software; sleep 2

# --- QA-026: password dialog focus (mate-polkit agent)
c focus xfconf-query -c xfwm4 -lv
c focus bash -c 'ps -eo pid,args | grep -E "polkit|mate-polkit" | grep -v grep'
zenity --info --text "focus test parent" --title QAPARENT >/dev/null 2>&1 & sleep 3
p=$(wid QAPARENT); xdotool windowactivate --sync "$p"; sleep 1
c focus bash -c 'echo active-before: $(xdotool getactivewindow getwindowname)'
pkexec --disable-internal-agent true >/dev/null 2>&1 &   # uses the session's mate-polkit agent
pkexec true >/dev/null 2>&1 & sleep 5
shot polkit-dialog
c focus bash -c 'a=$(xdotool getactivewindow); echo active-after: $a $(xdotool getwindowname $a)'
d=$(xdotool search --name "Authenticate" | tail -1)
c focus xprop -id "$d" WM_HINTS _NET_WM_USER_TIME _NET_WM_WINDOW_TYPE WM_TRANSIENT_FOR _NET_WM_STATE WM_CLASS
c focus bash -c "xprop -root _NET_ACTIVE_WINDOW"
xdotool type --delay 30 "abc"; sleep 1; shot polkit-after-typing
xdotool key Escape; sleep 1; pkill -x pkexec; pkill -f QAPARENT; sleep 1

# --- QA-022: rotation lock notification actually displayed?
dbus-monitor --session "interface='org.freedesktop.Notifications'" > "$INV/notify-monitor.txt" 2>&1 & m=$!
sleep 1; kestrel-rotation-lock; sleep 0.6; shot rotation-notification-0.6s; sleep 1; shot rotation-notification-1.6s
kestrel-rotation-lock; sleep 1; kill $m

# --- QA-007: xfwm4 memory under settings variants (fresh xfwm4 each time)
rss() { ps -C xfwm4 -o rss= | awk '{s+=$1} END{print int(s/1024)}'; }
meas() { xfwm4 --replace >/dev/null 2>&1 & sleep 8; echo "$1: xfwm4 RSS $(rss) MiB" >> "$INV/xfwm4.txt"; }
c xfwm4 xfconf-query -c xfwm4 -lv
c xfwm4 bash -c 'xrandr | head -3; glxinfo -B 2>/dev/null | head -12'
meas "baseline (compositor on, Arc)"
xfconf-query -c xfwm4 -p /general/use_compositing -s false; meas "compositor off"
xfconf-query -c xfwm4 -p /general/use_compositing -s true
xfconf-query -c xfwm4 -p /general/show_popup_shadow -s false; xfconf-query -c xfwm4 -p /general/show_frame_shadow -n -t bool -s false; meas "compositor on, no shadows"
xfconf-query -c xfwm4 -p /general/show_popup_shadow -s true; xfconf-query -c xfwm4 -p /general/show_frame_shadow -s true
xfconf-query -c xfwm4 -p /general/vblank_mode -n -t string -s off; meas "vblank off"
xfconf-query -c xfwm4 -p /general/vblank_mode -s xpresent; meas "vblank xpresent (compositing and shadows kept, no OpenGL)"
c xfwm4 bash -c 'grep -c -E "libLLVM|libgallium" /proc/$(pgrep -x xfwm4)/maps; echo "(lines mapping LLVM/gallium under xpresent)"'
mousepad >/dev/null 2>&1 & sleep 4; shot xfwm4-xpresent-look; pkill -x mousepad
xfconf-query -c xfwm4 -p /general/vblank_mode -s glx; meas "vblank glx"
xfconf-query -c xfwm4 -p /general/vblank_mode -s auto
mousepad >/dev/null 2>&1 & sleep 4; shot xfwm4-auto-look; pkill -x mousepad
xfconf-query -c xfwm4 -p /general/zoom_desktop -n -t bool -s false; meas "zoom_desktop false"
xfconf-query -c xfwm4 -p /general/zoom_desktop -s true
xfconf-query -c xfwm4 -p /general/theme -s Default; meas "theme Default"
xfconf-query -c xfwm4 -p /general/theme -s Arc; meas "theme Arc again"
c xfwm4 bash -c 'pmap -x $(pgrep -x xfwm4) | sort -k3 -n | tail -15'

# --- avahi: who needs it
c avahi bash -c 'apt-cache rdepends --installed avahi-daemon; systemctl is-enabled avahi-daemon.service avahi-daemon.socket; systemctl status avahi-daemon --no-pager | head -5'
c avahi bash -c 'aptitude why avahi-daemon 2>/dev/null || apt-cache rdepends --installed --recurse avahi-daemon | head -30'

# --- packages for fixes (availability and size in Debian 13)
echo "$PW" | sudo -S apt-get update -qq >/dev/null 2>&1 || sudo apt-get update -qq >/dev/null 2>&1
for p in grub-pc grub-pc-bin fonts-noto-core fonts-noto-ui-core fonts-lohit-deva fonts-lohit-taml fonts-lohit-gujr fonts-lohit-telu \
         fonts-noto-cjk fonts-wqy-microhei fonts-noto-nastaliq-urdu fonts-noto-extra fonts-deva fonts-samyak-deva gnome-themes-extra \
         arc-theme orca zip powermgmt-base; do
  c packages bash -c "apt-cache show --no-all-versions $p 2>/dev/null | grep -E '^(Package|Version|Installed-Size|Size|Depends):' || echo '$p: NOT AVAILABLE'"
done
c packages bash -c 'ls /usr/share/themes; apt-cache policy arc-theme | head -3'
c packages bash -c 'apt-get install -s orca 2>/dev/null | grep -E "^Inst" | wc -l; apt-get install -s orca 2>/dev/null | grep -E "^Inst"'
c packages bash -c 'apt-get install -s fonts-noto-core 2>/dev/null | grep -E "^Inst"'

# --- QA-008 dual boot: Calamares partition capabilities
c dualboot bash -c 'dpkg -l | grep -iE "kpmcore|partitionmanager|calamares|ntfs|e2fsprogs|dosfstools" | awk "{print \$2, \$3}"'
c dualboot bash -c 'grep -vE "^\s*#|^\s*$" /etc/calamares/modules/partition.conf; grep -rn "alongside\|replace" /etc/calamares/ 2>/dev/null | head'
echo done > "$INV/DONE"
