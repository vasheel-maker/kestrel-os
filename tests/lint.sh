#!/usr/bin/env bash
# Static checks for the repository (brief section 27).
# Usage: bash tests/lint.sh    Exit 0 = clean.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
fail=0
err() { echo "FAIL: $*"; fail=1; }
okm() { echo "ok:   $*"; }

# 1. Shell syntax
for f in build.sh tools/*.sh tests/*.sh config/includes.chroot/usr/local/bin/* config/includes.chroot/usr/local/sbin/*; do bash -n "$f" || err "bash syntax: $f"; done
for f in auto/* config/hooks/normal/*.hook.chroot config/includes.chroot/usr/lib/live/config/*; do sh -n "$f" || err "sh syntax: $f"; done
okm "shell syntax"

# 2. ShellCheck (if installed; CI installs it)
if command -v shellcheck >/dev/null; then
    sc_ok=1
    shellcheck -S warning build.sh tools/*.sh tests/*.sh config/includes.chroot/usr/local/bin/* config/includes.chroot/usr/local/sbin/* || { err "shellcheck (bash scripts)"; sc_ok=0; }
    shellcheck -S warning -s sh auto/* config/hooks/normal/*.hook.chroot config/includes.chroot/usr/lib/live/config/* || { err "shellcheck (sh scripts)"; sc_ok=0; }
    [ "$sc_ok" = 1 ] && okm "shellcheck"
else
    echo "skip: shellcheck not installed"
fi

# 3. Interpreters and executable bits
for f in build.sh tools/*.sh tests/*.sh auto/* config/hooks/normal/*.hook.chroot config/includes.chroot/usr/local/bin/* config/includes.chroot/usr/local/sbin/*; do
    head -c2 "$f" | grep -q '#!' || err "no shebang: $f"
    [ -x "$f" ] || err "not executable: $f"
done
okm "shebangs and permissions"

# 4. XML validity (xfconf, SVG)
if command -v xmllint >/dev/null; then
    while IFS= read -r -d '' f; do
        xmllint --noout "$f" || err "xml: $f"
    done < <(find config \( -name '*.xml' -o -name '*.svg' \) -print0)
else
    python3 - <<'PY' || err "xml validation"
import glob, xml.dom.minidom, sys
bad = 0
for f in glob.glob("config/**/*.xml", recursive=True) + glob.glob("config/**/*.svg", recursive=True) \
       + glob.glob("config/**/.config/**/*.xml", recursive=True):
    try: xml.dom.minidom.parse(f)
    except Exception as e: print("bad xml", f, e); bad = 1
sys.exit(bad)
PY
fi
okm "xml"

# 4b. ALSA UCM override files: balanced braces/brackets and quotes
python3 - <<'PY' || err "UCM syntax"
import glob, sys
bad = 0
for f in glob.glob("config/includes.chroot/usr/share/alsa/ucm2/**/*.conf", recursive=True) + \
         glob.glob("config/includes.chroot/usr/share/kestrel/ucm2/*.conf"):
    t = "".join(l for l in open(f) if not l.lstrip().startswith("#"))
    if t.count("{") != t.count("}") or t.count("[") != t.count("]") or t.count('"') % 2:
        print("unbalanced:", f); bad = 1
sys.exit(bad)
PY
okm "ucm syntax (balance)"

# 5. Package lists: no duplicates, no blank-with-spaces, plausible names
all="$(cat config/package-lists/*.list.chroot | sed 's/#.*//' | awk 'NF{print $1}')"
dups="$(echo "$all" | sort | uniq -d)"
[ -z "$dups" ] || err "duplicate packages: $dups"
echo "$all" | grep -vqE '^[a-z0-9][a-z0-9+.-]+$' && err "invalid package name syntax"
okm "package lists ($(echo "$all" | wc -l) packages)"

# 6. No CRLF line endings, no secrets
if grep -rlI $'\r' --exclude-dir=.git . >/dev/null; then err "CRLF line endings present"; fi
if grep -rIiE '(password|passwd|secret|api[_-]?key)\s*[:=]\s*[^ <$]' --exclude-dir=.git --exclude=lint.sh . ; then
    err "possible hard-coded credential"
fi
okm "line endings and credentials"

# 7. Hardware profile status reflected honestly
. config/hardware-profile.env
[ "$PROFILE_STATUS" = provisional ] || [ "$PROFILE_STATUS" = confirmed ] || err "PROFILE_STATUS must be provisional|confirmed"
okm "hardware profile status: $PROFILE_STATUS"

[ "$fail" -eq 0 ] && echo "LINT: PASS" || echo "LINT: FAIL"
exit $fail
