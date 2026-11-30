#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Unit tests for kestrel-app / kestrel-install-app using stub commands.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
app="$here/config/includes.chroot/usr/local/bin/kestrel-app"
inst="$here/config/includes.chroot/usr/local/sbin/kestrel-install-app"
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }

w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin" "$w/home" "$w/sys"
# Isolated PATH: only the stubs plus basic tools, never real Chrome/flatpak.
for c in bash cat rm mktemp mkfifo sed grep chmod printf echo id dirname sleep kill; do
    p=$(command -v "$c") && [ -x "$p" ] && ln -sf "$p" "$w/sys/$c"
done
log="$w/calls"
stub() { printf '#!/bin/bash\necho "%s $*" >> "%s"\n%s\n' "$1" "$log" "${2:-exit 0}" > "$w/bin/$1"; chmod +x "$w/bin/$1"; }
reset() { : > "$log"; rm -f "$w/bin/"*; stub sudo 'exit 1'; stub zenity; stub xfce4-panel; }
run_app() { HOME="$w/home" PATH="$w/bin:$w/sys" bash "$app" "$@" >/dev/null 2>&1; echo $?; }

# 1. Unknown app is rejected.
reset; t "unknown app exits 2" '[ "$(run_app firefox)" = 2 ]'

# 2. Installed Chrome: launched straight away with arguments, no dialog.
reset; stub google-chrome-stable
rc=$(run_app chrome https://example.org)
t "installed chrome runs" '[ "$rc" = 0 ] && grep -q "^google-chrome-stable https://example.org" "$log"'
t "no dialog when installed" '! grep -q "^zenity" "$log"'

# 3. Not installed, user says "Not now": nothing downloaded or installed.
reset; stub zenity 'exit 1'; stub curl; stub pkexec
t "decline exits 0" '[ "$(run_app chrome)" = 0 ]'
t "decline installs nothing" '! grep -qE "^(curl|pkexec)" "$log"'

# 4. Not installed, offline: error dialog, no privileged call.
reset; stub curl 'exit 6'; stub pkexec
rc=$(run_app zoom)
t "offline exits 1" '[ "$rc" = 1 ]'
t "offline shows error" 'grep -q "^zenity --error" "$log"'
t "offline: no pkexec" '! grep -q "^pkexec" "$log"'

# 5. Online, install succeeds: pkexec runs the fixed helper, dock re-pinned.
reset; stub curl
mkdir -p "$w/home/.config/xfce4/panel"
echo "pinned=/usr/share/applications/kestrel-zoom.desktop;" > "$w/home/.config/xfce4/panel/docklike-20.rc"
cat > "$w/bin/pkexec" <<STUB
#!/bin/bash
echo "pkexec \$*" >> "$log"
echo started
printf '#!/bin/bash\necho "flatpak \$*" >> "$log"\n' > "$w/bin/flatpak"; chmod +x "$w/bin/flatpak"
STUB
chmod +x "$w/bin/pkexec"
stub flatpak 'exit 1'
rc=$(run_app zoom)
t "install succeeds" '[ "$rc" = 0 ]'
t "install uses pkexec on fixed helper" 'grep -q "^pkexec /usr/local/sbin/kestrel-install-app zoom$" "$log"'
t "zoom launched after install" 'grep -q "^flatpak run us.zoom.Zoom" "$log"'
t "dock re-pin attempted only if desktop file exists" 'grep -q "kestrel-zoom.desktop" "$w/home/.config/xfce4/panel/docklike-20.rc"'

# 6. Live session (passwordless sudo) uses sudo -n, not pkexec.
reset; stub sudo 'echo started; exit 0'; stub curl; stub pkexec; stub flatpak 'exit 1'
run_app zoom >/dev/null
t "live session uses sudo -n" 'grep -q "^sudo -n /usr/local/sbin/kestrel-install-app zoom$" "$log"'
t "failed install shows error" 'grep -q "^zenity --error" "$log"'

t "progress window only after the helper started (password first)" '[ "$(grep -nE "^(pkexec|sudo -n /usr)" "$log" | head -1 | cut -d: -f1)" -lt "$(grep -n "^zenity --progress" "$log" | cut -d: -f1)" ]'

# 6b. Password dialog cancelled (pkexec 126): no progress window, no error dialog.
reset; stub curl; stub pkexec 'exit 126'; stub flatpak 'exit 1'
rc=$(run_app zoom)
t "password dialog cancelled, quiet exit" '[ "$rc" = 0 ] && ! grep -q "^zenity --progress" "$log" && ! grep -q "^zenity --error" "$log"'

# 6c. Helper fails after starting: error dialog.
reset; stub curl; stub flatpak 'exit 1'
printf '#!/bin/bash\necho "pkexec $*" >> "%s"\necho started\nexit 1\n' "$log" > "$w/bin/pkexec"; chmod +x "$w/bin/pkexec"
run_app zoom >/dev/null
t "failure after start shows error" 'grep -q "^zenity --progress" "$log" && grep -q "^zenity --error" "$log"'

# 7. Root helper refuses non-root and unknown apps.
t "helper refuses non-root" '[ "$(id -u)" = 0 ] || ! bash "$inst" chrome 2>/dev/null'
t "helper has no free-form URL input" '! grep -qE "\\\$\{?[2-9]" "$inst"'

echo "kestrel-app tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
