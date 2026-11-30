#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Tests for the launch-animation plumbing (D-26): desktop-file copies and the
# kestrel-launch wrapper. The animation itself is checked in the VM test.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
gen="$here/config/includes.chroot/usr/local/sbin/kestrel-feedback-override"
launch="$here/config/includes.chroot/usr/local/bin/kestrel-launch"
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir -p "$w/usr/share/applications" "$w/usr/local/share/applications" "$w/bin"
# Run the generator with its output directory redirected into the sandbox.
sed "s#/usr/local/share/applications#$w/usr/local/share/applications#g" "$gen" > "$w/gen"
cat > "$w/usr/share/applications/org.gnome.Software.desktop" <<'D'
[Desktop Entry]
Name=Software
Icon=org.gnome.Software
Exec=gnome-software %U
TryExec=gnome-software
DBusActivatable=true
StartupNotify=true
Categories=GNOME;GTK;System;

[Desktop Action preferences]
Name=Software Preferences
Exec=gnome-software --mode=updates
D
src="$w/usr/share/applications/org.gnome.Software.desktop"
out=$(sh "$w/gen" "$src"); rc=$?
c="$w/usr/local/share/applications/org.gnome.Software.desktop"
t "generator succeeds" '[ "$rc" = 0 ] && [ "$out" = "$c" ]'
t "same file name (same app id, dock grouping kept)" '[ -f "$c" ]'
t "main Exec goes through kestrel-launch with the original file" 'grep -qx "Exec=/usr/local/bin/kestrel-launch $src %U" "$c"'
t "D-Bus activation removed (else the animation is skipped)" '! grep -q "^DBusActivatable=" "$c"'
t "TryExec removed" '! grep -q "^TryExec=" "$c"'
t "name, icon, StartupNotify kept" 'grep -qx "Name=Software" "$c" && grep -qx "Icon=org.gnome.Software" "$c" && grep -qx "StartupNotify=true" "$c"'
t "action Exec lines untouched" 'grep -qx "Exec=gnome-software --mode=updates" "$c"'
t "exactly one kestrel-launch line" '[ "$(grep -c kestrel-launch "$c")" = 1 ]'
printf '[Desktop Entry]\nName=Broken\n' > "$w/usr/share/applications/broken.desktop"
sh "$w/gen" "$w/usr/share/applications/broken.desktop" >/dev/null 2>&1; rc=$?
t "file without Exec refused, nothing written" '[ "$rc" != 0 ] && [ ! -f "$w/usr/local/share/applications/broken.desktop" ]'
sh "$w/gen" "$w/nope.desktop" >/dev/null 2>&1; rc=$?
t "missing file refused" '[ "$rc" != 0 ]'

# kestrel-launch: app first, then the animation; nothing if the app fails.
# The Software pre-check is redirected to a stub (tested separately below).
pre="$here/config/includes.chroot/usr/local/lib/kestrel/software-precheck"
printf '#!/bin/sh\nexit ${PRE_RC:-0}\n' > "$w/precheck"; chmod +x "$w/precheck"
sed "s#/usr/local/lib/kestrel/software-precheck#$w/precheck#" "$launch" > "$w/launch"; launch="$w/launch"
log="$w/calls"
printf '#!/bin/sh\necho "gio $*" >> "%s"\nexit ${GIO_RC:-0}\n' "$log" > "$w/bin/gio"
printf '#!/bin/sh\necho "setsid $*" >> "%s"\n' "$log" > "$w/bin/setsid"
chmod +x "$w/bin/"*
: > "$log"; PATH="$w/bin:/usr/bin:/bin" sh "$launch" "$src" file:///tmp/a.txt; rc=$?
t "launch ok" '[ "$rc" = 0 ]'
t "app launched first, with its arguments" '[ "$(sed -n 1p "$log")" = "gio launch $src file:///tmp/a.txt" ]'
t "animation started second, detached" 'sed -n 2p "$log" | grep -q "^setsid -f /usr/bin/python3 /usr/local/lib/kestrel/launch-feedback.py $src"'
: > "$log"; GIO_RC=1 PATH="$w/bin:/usr/bin:/bin" sh "$launch" "$src"; rc=$?
t "failed launch: error returned, no animation" '[ "$rc" = 1 ] && ! grep -q setsid "$log"'
PATH="$w/bin:/usr/bin:/bin" sh "$launch" >/dev/null 2>&1; rc=$?
t "no desktop file: usage error" '[ "$rc" = 2 ]'

: > "$log"; PRE_RC=1 PATH="$w/bin:/usr/bin:/bin" sh "$launch" "$src"; rc=$?
t "Software pre-check says no: Software not started, no error" '[ "$rc" = 0 ] && [ ! -s "$log" ]'
other="$w/usr/share/applications/other.desktop"; cp "$src" "$other"
: > "$log"; PRE_RC=1 PATH="$w/bin:/usr/bin:/bin" sh "$launch" "$other"; rc=$?
t "pre-check applies only to Software" 'grep -q "^gio launch $other" "$log"'

# software-precheck (QA-011): message only when there is neither a catalogue nor internet.
mkdir -p "$w/lists"
sed "s#/var/lib/apt/lists#$w/lists#" "$pre" > "$w/pre.sh"
printf '#!/bin/sh\necho zenity >> "%s"\n' "$log" > "$w/bin/zenity"
printf '#!/bin/sh\nexit ${CURL_RC:-0}\n' > "$w/bin/curl"; chmod +x "$w/bin/"*
: > "$log"; CURL_RC=7 PATH="$w/bin:/usr/bin:/bin" sh "$w/pre.sh"; rc=$?
t "no catalogue, offline: explains and stops" '[ "$rc" = 1 ] && grep -q zenity "$log"'
: > "$log"; CURL_RC=0 PATH="$w/bin:/usr/bin:/bin" sh "$w/pre.sh"; rc=$?
t "no catalogue, online: opens Software" '[ "$rc" = 0 ] && [ ! -s "$log" ]'
touch "$w/lists/deb.debian.org_debian_dists_trixie_main_binary-amd64_Packages"
: > "$log"; CURL_RC=7 PATH="$w/bin:/usr/bin:/bin" sh "$w/pre.sh"; rc=$?
t "catalogue present, offline: opens Software (cached list)" '[ "$rc" = 0 ] && [ ! -s "$log" ]'

# launch-feedback (QA-005): an app that already has a window ends the animation at once.
cat > "$w/lf.py" <<'PY'
import sys, types, importlib.util
gi = types.ModuleType("gi"); gi.require_version = lambda *a: None
repo = types.ModuleType("gi.repository")
class WT: NORMAL, DIALOG, DOCK = 0, 1, 2
for n in ("Gtk", "Gdk", "GLib", "Gio", "Wnck", "GdkPixbuf", "Pango", "cairo"):
    setattr(repo, n, types.SimpleNamespace(WindowType=WT))
sys.modules.update({"gi": gi, "gi.repository": repo, "cairo": types.ModuleType("cairo")})
spec = importlib.util.spec_from_file_location("lf", sys.argv[1]); lf = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(lf)
except SystemExit:
    pass
F = lf.Feedback
class Info:
    def __init__(s, i, e, w=""): s.i, s.e, s.w = i, e, w
    def get_id(s): return s.i
    def get_executable(s): return s.e
    def get_string(s, k): return s.w
class Win:
    def __init__(s, g, i, t=WT.NORMAL): s.g, s.i, s.t = g, i, t
    def get_window_type(s): return s.t
    def get_class_group_name(s): return s.g
    def get_class_instance_name(s): return s.i
tok = F.app_tokens(Info("org.gnome.Software.desktop", "gnome-software"))
ok = [F.window_matches(Win("Gnome-software", "gnome-software"), tok),
      not F.window_matches(Win("Xfce4-terminal", "xfce4-terminal"), tok),
      not F.window_matches(Win("Gnome-software", "gnome-software", WT.DOCK), tok),
      F.window_matches(Win("Thunar", "thunar"), F.app_tokens(Info("thunar.desktop", "thunar"))),
      F.app_tokens(None) == set()]
print(ok); sys.exit(0 if all(ok) else 1)
PY
python3 -B "$w/lf.py" "$here/config/includes.chroot/usr/local/lib/kestrel/launch-feedback.py" >/dev/null 2>&1; rc=$?
t "pill: matches the app's existing window by class, ignores other apps and docks" '[ "$rc" = 0 ]'

echo "launch feedback tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
