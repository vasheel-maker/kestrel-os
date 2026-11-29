#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Owner setup tool (D-27), run without a desktop: the clipboard window, sudo,
# systemctl and the browser are replaced by stand-ins, and every system path is
# redirected into a scratch folder. Then the "pasted" private key goes through
# exactly the import-and-sign steps of publish-updates.yml, and the result must
# verify against the public key the tool installed.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL: $1"; fi; }
w=$(mktemp -d); trap 'rm -rf "$w"' EXIT
ROOT="$w/root"; mkdir -p "$ROOT" "$w/bin" "$w/home" "$w/tmp"

cat > "$w/bin/python3" <<'EOF'
#!/bin/bash
# Stand-in for the clipboard window: the owner pastes the key into GitHub.
cat >/dev/null
printf '%s' "$KESTREL_KEYDATA" > "$KT_CLIP"
EOF
cat > "$w/bin/sudo" <<'EOF'
#!/bin/bash
# Stand-in for sudo: run as-is, but with system paths moved into $KT_ROOT.
if [ "$1" = systemctl ]; then shift; echo "systemctl $*" >> "$KT_ROOT/systemctl.log"; exit 0; fi
args=()
for a in "$@"; do
    case "$a" in /etc/*|/usr/share/*) a="$KT_ROOT$a"; mkdir -p "$(dirname "$a")" ;; esac
    args+=("$a")
done
exec "${args[@]}"
EOF
cat > "$w/bin/xdg-open" <<'EOF'
#!/bin/bash
echo "$1" > "$KT_ROOT/opened-url"
EOF
cat > "$w/bin/id" <<'EOF'
#!/bin/bash
[ "${1:-}" = -u ] && { echo 1000; exit 0; }
exec /usr/bin/id "$@"
EOF
chmod +x "$w/bin/"*

export KT_ROOT="$ROOT" KT_CLIP="$w/clip"
PATH="$w/bin:$PATH" HOME="$w/home" TMPDIR="$w/tmp" \
    bash "$here/tools/kestrel-setup-updates" > "$w/out.txt" 2>&1
rc=$?
t "tool completes" '[ "$rc" = 0 ] || { cat "$w/out.txt"; false; }'
t "GitHub secret page opened" 'grep -qx "https://github.com/vasheel-maker/kestrel-os/settings/secrets/actions/new" "$ROOT/opened-url"'
t "key was handed to the clipboard window" '[ -s "$w/clip" ]'
t "no private key left on disk (temp)" '[ -z "$(ls -A "$w/tmp")" ]'
t "no keyring created in the home folder" '[ ! -e "$w/home/.gnupg" ]'
t "public key saved for the owner" 'grep -q "BEGIN PGP PUBLIC KEY BLOCK" "$w/home/kestrel-archive-keyring.asc"'
t "public key has no secret part" '! grep -q "PRIVATE KEY" "$w/home/kestrel-archive-keyring.asc"'
t "keyring installed" '[ -s "$ROOT/usr/share/keyrings/kestrel-archive-keyring.gpg" ]'
t "source points at the GitHub channel" 'grep -qx "URIs: https://github.com/vasheel-maker/kestrel-os/releases/download/kestrel-updates/" "$ROOT/etc/apt/sources.list.d/kestrel.sources" && grep -qx "Signed-By: /usr/share/keyrings/kestrel-archive-keyring.gpg" "$ROOT/etc/apt/sources.list.d/kestrel.sources"'
t "source matches packaging/kestrel.sources (apart from comments)" 'diff <(grep -v "^#" "$ROOT/etc/apt/sources.list.d/kestrel.sources") <(grep -v "^#" "$here/packaging/kestrel.sources")'
t "automatic-update rule includes Kestrel" 'grep -q "\"origin=Kestrel OS,label=Kestrel\";" "$ROOT/etc/apt/apt.conf.d/52kestrel-unattended-upgrades"'
t "automatic-update rule kept \${distro_codename} literal" 'grep -q "codename=\${distro_codename}-updates" "$ROOT/etc/apt/apt.conf.d/52kestrel-unattended-upgrades"'
t "automatic-update rule identical to the shipped one" 'diff -q "$ROOT/etc/apt/apt.conf.d/52kestrel-unattended-upgrades" "$here/config/includes.chroot/etc/apt/apt.conf.d/52kestrel-unattended-upgrades" >/dev/null'
t "one-time job installed (identical units)" 'diff -q "$ROOT/etc/systemd/system/kestrel-core-bootstrap.service" "$here/packaging/kestrel-core-bootstrap.service" >/dev/null && diff -q "$ROOT/etc/systemd/system/kestrel-core-bootstrap.timer" "$here/packaging/kestrel-core-bootstrap.timer" >/dev/null'
t "one-time job enabled and started" 'grep -qx "systemctl enable --now kestrel-core-bootstrap.timer" "$ROOT/systemctl.log"'

# The workflow's steps, with the pasted secret.
export GNUPGHOME="$w/ci-gnupg"; mkdir -m 700 "$GNUPGHOME"
t "secret imports as the workflow does" 'printf "%s" "$(cat "$w/clip")" | base64 -d | gpg --batch --import 2>/dev/null'
fpr=$(gpg --batch --with-colons --list-secret-keys 2>/dev/null | awk -F: '/^fpr/{print $10; exit}')
t "imported key is a secret key" '[ -n "$fpr" ]'
t "fingerprint printed to the owner matches" 'grep -q "Fingerprint: $fpr" "$w/out.txt"'
deb=$(bash "$here/packaging/build-kestrel-core.sh" "$w/debs")
bash "$here/packaging/make-apt-repo.sh" "$w/debs" "$w/repo" "$fpr" >/dev/null 2>&1
t "repo signed with it verifies against the laptop's keyring" 'gpgv --keyring "$ROOT/usr/share/keyrings/kestrel-archive-keyring.gpg" "$w/repo/InRelease" 2>/dev/null'
t "key does not expire" '! gpg --batch --with-colons --list-keys "$fpr" | awk -F: "/^pub/{print \$7}" | grep -q .'
t "key can sign only (not encrypt)" 'gpg --batch --with-colons --list-keys "$fpr" | awk -F: "/^pub/{print \$12}" | grep -qv "[eE]"'

# Refuses to run with sudo (the private key must not end up in root's files).
PATH="$w/bin:$PATH" bash -c 'id() { echo 0; }; export -f id; bash "$1"' _ "$here/tools/kestrel-setup-updates" > "$w/root-out.txt" 2>&1
t "refuses to run as root" 'grep -q "without sudo" "$w/root-out.txt"'

# Test mode for the VM test: other repo URL, no browser.
rm -rf "$ROOT" "$w/clip"; mkdir -p "$ROOT"
PATH="$w/bin:$PATH" HOME="$w/home" TMPDIR="$w/tmp" KESTREL_NO_BROWSER=1 KESTREL_REPO_URL=http://10.0.2.2:8000/ \
    bash "$here/tools/kestrel-setup-updates" > /dev/null 2>&1
t "test mode: repo URL used" 'grep -qx "URIs: http://10.0.2.2:8000/" "$ROOT/etc/apt/sources.list.d/kestrel.sources"'
t "test mode: browser not opened" '[ ! -e "$ROOT/opened-url" ]'

echo "setup tool tests: $pass passed, $fail failed"
[ "$fail" = 0 ]
