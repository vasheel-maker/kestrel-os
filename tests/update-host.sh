#!/bin/bash
# =============================================================================
# Host side of the update-channel VM test (D-27), called from
# tests/update-steps.txt through the "host" step of qemu-install.sh.
# The VM reaches this machine at http://10.0.2.2:8000/.
#
#   prepare      throwaway "publisher" key, kestrel-core 0.1.9+t1, signed repo,
#                plus the setup tool and the publisher's public key; serve it
#   publish-v2   publish kestrel-core 0.1.9+t2 (a normal Kestrel update)
#   attack       replace the repo with 0.1.9+t3 signed by a different key
#                (what an attacker controlling the download server could do)
# =============================================================================
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
U="${KESTREL_UPDATE_TEST_DIR:-/tmp/kestrel-update-test}"
export GNUPGHOME="$U/gnupg"

newkey() { # newkey NAME -> fingerprint
    gpg --batch --quiet --passphrase '' --quick-gen-key "$1 <test@localhost>" ed25519 sign 2d 2>/dev/null
    gpg --batch --with-colons --list-keys "$1" | awk -F: '/^fpr/{print $10; exit}'
}
publish() { # publish VERSION FINGERPRINT
    rm -rf "$U/debs"; mkdir -p "$U/debs"
    KESTREL_CORE_VERSION="$1" bash "$here/packaging/build-kestrel-core.sh" "$U/debs" >/dev/null
    find "$U/www" -maxdepth 1 -type f \( -name 'kestrel-core_*' -o -name 'Packages*' -o -name 'Release*' -o -name InRelease \) -delete
    bash "$here/packaging/make-apt-repo.sh" "$U/debs" "$U/www" "$2" >/dev/null
    echo "published kestrel-core $1 signed by $2"; ls "$U/www"
}

case "${1:?prepare|publish-v2|attack}" in
    prepare)
        rm -rf "$U"; mkdir -p "$U/www"; mkdir -m 700 "$GNUPGHOME"
        fpr=$(newkey "Kestrel publisher test")
        echo "$fpr" > "$U/publisher.fpr"
        gpg --batch --armor --export "$fpr" > "$U/www/kestrel-archive-keyring.asc"
        install -m 0644 "$here/tools/kestrel-setup-updates" "$U/www/kestrel-setup-updates"
        publish 0.1.9+t1 "$fpr"
        setsid -f python3 -m http.server 8000 --bind 0.0.0.0 --directory "$U/www" > "$U/http.log" 2>&1
        sleep 1; curl -fsS http://127.0.0.1:8000/InRelease | head -3 ;;
    publish-v2)
        publish 0.1.9+t2 "$(cat "$U/publisher.fpr")" ;;
    attack)
        publish 0.1.9+t3 "$(newkey "Attacker test")" ;;
    *) echo "unknown: $1"; exit 2 ;;
esac
