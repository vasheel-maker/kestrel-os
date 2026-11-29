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

echo "launch feedback tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
