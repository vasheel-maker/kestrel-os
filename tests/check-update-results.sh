#!/bin/bash
# shellcheck disable=SC2034  # variables are used inside eval'd test expressions
# Update-channel VM test (D-27): read the logs the test left on the installed
# disk (read-only) and decide pass/fail. Usage: check-update-results.sh DISK
set -uo pipefail
disk="${1:?disk image}"
logs=(apt-foreignkey core1 uu core2 apt-attack uu-attack core3)
cmds=""
for l in "${logs[@]}"; do cmds+="echo ===== $l"$'\n'"-cat /var/tmp/$l.log"$'\n'; done
cmds+="echo ===== files"$'\n'"-is-file /usr/local/lib/kestrel/launch-feedback.py"$'\n'"-is-file /var/lib/dpkg/info/kestrel-core.list"$'\n'
out=$(guestfish --ro -a "$disk" -i <<< "$cmds" 2>&1)
echo "$out"
section() { awk -v s="===== $1" '$0==s{f=1;next} /^===== /{f=0} f' <<< "$out"; }

pass=0; fail=0
t() { if eval "$2"; then pass=$((pass+1)); echo "PASS: $1"; else fail=$((fail+1)); echo "FAIL: $1"; fi; }
# Older apt says NO_PUBKEY / not signed; Debian 13's apt (sqv) says "signature verification failed".
sigerr='NO_PUBKEY|is not signed|signatures couldn.t be verified|BADSIG|invalid signature|OpenPGP signature verification failed'
t "channel signed by a key the laptop does not trust is refused" 'section apt-foreignkey | grep -qE "$sigerr"'
t "one-time job installed kestrel-core 0.1.9+t1" 'section core1 | grep -qE "^ii +kestrel-core +0\.1\.9\+t1 "'
t "one-time job switched itself off" 'section core1 | grep -qx disabled'
t "automatic update ran for kestrel-core" 'section uu | grep -q kestrel-core'
t "automatic update installed 0.1.9+t2" 'section core2 | grep -qE "^ii +kestrel-core +0\.1\.9\+t2 "'
t "system reports the new Kestrel version" 'section core2 | grep -qx "VERSION=\"0.1.9+t2\""'
t "attacker-signed channel is refused" 'section apt-attack | grep -qE "$sigerr"'
t "attacker package not installed (still 0.1.9+t2)" 'section core3 | grep -qE "^ii +kestrel-core +0\.1\.9\+t2 " && ! section uu-attack | grep -q "0.1.9+t3"'
t "package files on disk" '[ "$(section files | tr "\n" " ")" = "true true " ]'
echo "update channel VM test: $pass passed, $fail failed"
[ "$fail" = 0 ]
