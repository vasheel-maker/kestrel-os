#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Flow tests for kestrel-usb-creator with scripted dialog answers.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
app="$here/config/includes.chroot/usr/local/bin/kestrel-usb-creator"
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }

w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin" "$w/home/Downloads"
log="$w/calls"; q="$w/answers"
img="$w/home/Downloads/kestrel-test.iso"
head -c 2000000 /dev/urandom > "$img"
(cd "$w/home/Downloads" && sha256sum kestrel-test.iso > kestrel-test.iso.sha256)

# zenity: log the call; answer from the queue ("rc|stdout" per line).
cat > "$w/bin/zenity" <<'S'
#!/bin/bash
printf 'zenity' >> "$CALLS"; printf ' [%s]' "$@" >> "$CALLS"; echo >> "$CALLS"
case "$*" in *--progress*) cat >/dev/null; exit 0 ;; esac
a=$(head -n1 "$ANSWERS"); sed -i 1d "$ANSWERS"
printf '%s' "${a#*|}"; exit "${a%%|*}"
S
cat > "$w/bin/lsblk" <<'S'
#!/bin/bash
case "$*" in
  *-dnbP*) cat <<'L'
NAME="mmcblk0" TYPE="disk" TRAN="" RM="0" HOTPLUG="0" RO="0" SIZE="31000000000" VENDOR="" MODEL=""
NAME="sda" TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="8000000000" VENDOR="Kingston" MODEL="DataTraveler"
NAME="sdb" TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="16000000000" VENDOR="SanDisk " MODEL="Ultra <b>&amp $(touch /tmp/pwned)"
NAME="sdc" TYPE="disk" TRAN="usb" RM="1" HOTPLUG="1" RO="0" SIZE="1000000" VENDOR="Tiny" MODEL="Stick"
L
  ;;
  *-nslo*) case "${*: -1}" in /dev/sda1) printf 'sda1 part\nsda disk\n' ;; /dev/mmcblk0p2) printf 'mmcblk0p2 part\nmmcblk0 disk\n' ;; esac ;;
esac
S
cat > "$w/bin/findmnt" <<'S'
#!/bin/bash
case "${*: -1}" in /) echo /dev/mmcblk0p2 ;; /run/live/medium) echo /dev/sda1 ;; esac
S
printf '#!/bin/bash\necho "helper $*" >> "$CALLS"; echo 100; exit "${HELPER_RC:-0}"\n' > "$w/bin/pkexec-helper"
printf '#!/bin/bash\necho "pkexec $*" >> "$CALLS"; exec "$@"\n' > "$w/bin/pkexec"
printf '#!/bin/bash\nexit 1\n' > "$w/bin/sudo"
printf '#!/bin/bash\necho "%s/home/Downloads"\n' "$w" > "$w/bin/xdg-user-dir"
chmod +x "$w/bin/"*
# Point the app at the stub helper.
sed "s#^HELPER=.*#HELPER=$w/bin/pkexec-helper#" "$app" > "$w/app"

run() { : > "$log"; printf '%s\n' "$@" > "$q"
    HOME="$w/home" CALLS="$log" ANSWERS="$q" PATH="$w/bin:/usr/bin:/bin" bash "$w/app" >"$w/out" 2>&1; echo $?; }

# 1. Happy path: local file with checksum, pick the offered stick, type ERASE.
rm -f /tmp/pwned
rc=$(run "0|Use an image file (.iso) on this computer" "0|$img" "0|/dev/sdb" "0|" "0|ERASE" "0|")
t "write flow exits 0" '[ "$rc" = 0 ]'
t "helper called to write chosen stick" 'grep -q "^helper write $img /dev/sdb$" "$log"'
t "via pkexec (no passwordless sudo)" 'grep -q "^pkexec " "$log"'
list=$(grep -- "--radiolist" "$log" | sed -n 2p)
t "USB stick sdb offered" 'grep -q "\[/dev/sdb\]" <<< "$list"'
t "internal eMMC never offered" '! grep -q mmcblk0 <<< "$list"'
t "live medium (sda) never offered" '! grep -q "\[/dev/sda\]" <<< "$list"'
t "too-small stick never offered" '! grep -q "\[/dev/sdc\]" <<< "$list"'
t "device names are not executed" '[ ! -e /tmp/pwned ]'
t "checksum reported as verified" 'grep -q "Checksum verified" "$log"'
t "device name escaped for markup" 'grep -q "Ultra &lt;b&gt;&amp;amp" "$log"'
t "warning names device and says cannot be undone" 'grep -q "/dev/sdb.*cannot be undone" "$log"'

# 2. Wrong confirmation word: nothing written.
rc=$(run "0|Use an image file (.iso) on this computer" "0|$img" "0|/dev/sdb" "0|" "0|erase" "0|")
t "wrong word: no write" '! grep -q "^helper write" "$log"'

# 3. Cancel at the warning: nothing written.
rc=$(run "0|Use an image file (.iso) on this computer" "0|$img" "0|/dev/sdb" "1|")
t "cancel at warning: no write" '! grep -q "^helper write" "$log"'

# 4. Damaged image (checksum mismatch): stops before choosing a stick.
cp "$img" "$w/home/Downloads/bad.iso"; echo "0000000000000000000000000000000000000000000000000000000000000000  bad.iso" > "$w/home/Downloads/bad.iso.sha256"
rc=$(run "0|Use an image file (.iso) on this computer" "0|$w/home/Downloads/bad.iso" "0|")
t "damaged image refused" '[ "$rc" = 1 ] && ! grep -q "^helper" "$log"'

# 5. Helper reports verification failure: error shown.
export HELPER_RC=6
rc=$(run "0|Use an image file (.iso) on this computer" "0|$img" "0|/dev/sdb" "0|" "0|ERASE" "0|")
t "verification failure surfaces as error" '[ "$rc" = 6 ] && grep -q "does not match the image" "$log"'
unset HELPER_RC

# latest_release (QA-029): API refused -> public release feed and asset page.
sed -n '/^latest_release() {/,/^}/p' "$app" > "$w/lr.sh"
cat > "$w/bin/curl" <<'S'
#!/bin/bash
u="${*: -1}"
case "$u" in
  *api.github.com*) [ "${API_OK:-0}" = 1 ] && cat "$FIX/api.json" && exit 0; exit 22 ;;
  *releases.atom) cat "$FIX/feed.xml" ;;
  *expanded_assets/v0.2.0-pre-abc) cat "$FIX/assets-new.html" ;;
  *expanded_assets/*) cat "$FIX/assets-old.html" ;;
  *.iso) printf 'HTTP/2 302\r\nlocation: x\r\n\r\nHTTP/2 200\r\ncontent-length: 1109803008\r\n\r\n' ;;
  *) exit 6 ;;
esac
S
chmod +x "$w/bin/curl"; mkdir -p "$w/fix"
cat > "$w/fix/feed.xml" <<'X'
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
<entry><link rel="alternate" type="text/html" href="https://github.com/vasheel-maker/kestrel-os/releases/tag/v0.2.0-pre-abc"/></entry>
<entry><link rel="alternate" type="text/html" href="https://github.com/vasheel-maker/kestrel-os/releases/tag/v0.1.9-pre-9d69356"/></entry>
</feed>
X
printf '<a href="/vasheel-maker/kestrel-os/releases/download/v0.2.0-pre-abc/kestrel-os-0.2.0-x-amd64.iso" rel="nofollow">\n<a href="/vasheel-maker/kestrel-os/releases/download/v0.2.0-pre-abc/kestrel-os-0.2.0-x-amd64.iso.sha256" rel="nofollow">\n' > "$w/fix/assets-new.html"
printf '<a href="/vasheel-maker/kestrel-os/releases/download/v0.1.9-pre-9d69356/old.iso" rel="nofollow">\n' > "$w/fix/assets-old.html"
out=$(REPO=vasheel-maker/kestrel-os FIX="$w/fix" PATH="$w/bin:/usr/bin:/bin" bash -c ". '$w/lr.sh'; latest_release")
t "API refused: newest release found from the feed" '[ "$out" = "kestrel-os-0.2.0-x-amd64.iso https://github.com/vasheel-maker/kestrel-os/releases/download/v0.2.0-pre-abc/kestrel-os-0.2.0-x-amd64.iso 1109803008 https://github.com/vasheel-maker/kestrel-os/releases/download/v0.2.0-pre-abc/kestrel-os-0.2.0-x-amd64.iso.sha256" ]'
printf '<a href="/vasheel-maker/kestrel-os/releases/download/v0.2.0-pre-abc/k.iso" rel="nofollow">\n' > "$w/fix/assets-new.html"
printf '<a href="/vasheel-maker/kestrel-os/releases/download/v0.1.9-pre-9d69356/old.iso" rel="nofollow">\n<a href="/vasheel-maker/kestrel-os/releases/download/v0.1.9-pre-9d69356/old.iso.sha256" rel="nofollow">\n' > "$w/fix/assets-old.html"
out=$(REPO=vasheel-maker/kestrel-os FIX="$w/fix" PATH="$w/bin:/usr/bin:/bin" bash -c ". '$w/lr.sh'; latest_release")
t "release without a checksum file skipped" 'grep -q "^old.iso .*/v0.1.9-pre-9d69356/old.iso 1109803008 " <<< "$out"'
echo '[{"draft":false,"published_at":"2026-11-30T01:00:00Z","assets":[{"name":"a.iso","browser_download_url":"https://x/a.iso","size":5},{"name":"a.iso.sha256","browser_download_url":"https://x/a.iso.sha256","size":1}]}]' > "$w/fix/api.json"
out=$(API_OK=1 REPO=vasheel-maker/kestrel-os FIX="$w/fix" PATH="$w/bin:/usr/bin:/bin" bash -c ". '$w/lr.sh'; latest_release")
t "API answer used when available" '[ "$out" = "a.iso https://x/a.iso 5 https://x/a.iso.sha256" ]'

echo "usb creator tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
