#!/usr/bin/env bash
# =============================================================================
# Kestrel OS - one-command ISO build
# =============================================================================
# Usage:
#   sudo ./build.sh                 build in a debian:trixie container (podman
#                                   or docker), or natively on Debian 13
#   sudo ./build.sh --clean         purge caches first (use for release builds)
#   KESTREL_KERNEL=backports sudo ./build.sh
#                                   use the trixie-backports kernel instead
#                                   of Debian 13's stock kernel
#   SNAPSHOT=20261128T000000Z sudo ./build.sh
#                                   pin every package to snapshot.debian.org at
#                                   that timestamp (reproducible inputs; NO
#                                   newer security fixes - for verification
#                                   rebuilds only)
#
# Outputs (in ./out/):
#   kestrel-os-<version>-<buildid>-amd64[-hwunverified].iso
#   ...iso.manifest        package list of the live system
#   CHECKSUMS.txt          SHA-256 + SHA-512, size, version, build id, date
#   build-info.txt         inputs: git commit, live-build version, mirrors,
#                          container image digest, SOURCE_DATE_EPOCH
#   iso-check-report.md    structural verification (tests/iso-check.sh)
#   build.log
#
# Requirements: ~25 GB free disk, root (live-build uses chroot and loop
# mounts), network access to Debian mirrors. Not runnable on the Chromebook
# itself (16 GB eMMC is too small); use any x86_64 Linux machine or CI.
# =============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
VERSION="$(cat VERSION)"
CLEAN=0
IN_CONTAINER=0
for a in "$@"; do
    case "$a" in
        --clean) CLEAN=1 ;;
        --in-container) IN_CONTAINER=1 ;;
        -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
        *) echo "Unknown option: $a" >&2; exit 2 ;;
    esac
done

log() { printf '[build] %s\n' "$*"; }
die() { printf '[build] ERROR: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run as root (sudo ./build.sh)"

is_trixie_host() {
    # Subshell: sourcing os-release must not overwrite this script's VERSION.
    ( [ -r /etc/os-release ] && . /etc/os-release && [ "${ID:-}" = debian ] && [ "${VERSION_CODENAME:-}" = trixie ] )
}

# ---------------------------------------------------------------------------
# 1. Choose environment: native Debian 13, or a Debian 13 container.
# ---------------------------------------------------------------------------
if [ "$IN_CONTAINER" -eq 0 ] && ! is_trixie_host; then
    ENGINE="$(command -v podman || command -v docker || true)"
    [ -n "$ENGINE" ] || die "not on Debian 13 and neither podman nor docker is installed"
    IMAGE="docker.io/library/debian:trixie"
    log "host is not Debian 13; building inside $IMAGE via $(basename "$ENGINE")"
    "$ENGINE" pull "$IMAGE"
    DIGEST="$("$ENGINE" image inspect --format '{{index .RepoDigests 0}}' "$IMAGE" 2>/dev/null || echo unknown)"
    exec "$ENGINE" run --rm --privileged \
        -e SNAPSHOT="${SNAPSHOT:-}" -e KESTREL_KERNEL="${KESTREL_KERNEL:-}" -e CONTAINER_DIGEST="$DIGEST" \
        -v "$ROOT":/src -w /src "$IMAGE" \
        bash -c "apt-get update -qq && apt-get install -y -qq live-build xorriso squashfs-tools mtools dosfstools git file fdisk initramfs-tools-core gnupg >/dev/null && ./build.sh --in-container $([ $CLEAN -eq 1 ] && echo --clean)"
fi

is_trixie_host || die "the build environment must be Debian 13 (trixie)"
for t in lb xorriso unsquashfs; do
    command -v "$t" >/dev/null || die "missing tool: $t (apt install live-build xorriso squashfs-tools)"
done

# ---------------------------------------------------------------------------
# 2. Inputs and identifiers.
# ---------------------------------------------------------------------------
git config --global --add safe.directory "$ROOT" 2>/dev/null || true
COMMIT="$(git rev-parse --short=12 HEAD 2>/dev/null || echo nogit)"
DIRTY="$(git status --porcelain 2>/dev/null | grep -q . && echo -dirty || true)"
SOURCE_DATE_EPOCH="$(git log -1 --format=%ct 2>/dev/null || date +%s)"
export SOURCE_DATE_EPOCH
BUILD_ID="$(date -u +%Y%m%d%H%M)-${COMMIT}${DIRTY}"

. config/hardware-profile.env
SUFFIX=""
if [ "$PROFILE_STATUS" != confirmed ]; then
    SUFFIX="-hwunverified"
    log "WARNING: hardware profile is '$PROFILE_STATUS'. The ISO will be labelled $SUFFIX."
fi

if [ -n "${SNAPSHOT:-}" ]; then
    export KESTREL_MIRROR="http://snapshot.debian.org/archive/debian/${SNAPSHOT}/"
    export KESTREL_SECURITY_MIRROR="http://snapshot.debian.org/archive/debian-security/${SNAPSHOT}/"
    log "pinned to snapshot $SNAPSHOT"
fi
export KESTREL_VERSION="$VERSION"

# ---------------------------------------------------------------------------
# 3. Assemble a clean build tree (the source tree is never modified).
# ---------------------------------------------------------------------------
BUILD_DIR="$ROOT/build"
OUT="$ROOT/out"
mkdir -p "$BUILD_DIR" "$OUT"
if [ "$CLEAN" -eq 1 ] && [ -d "$BUILD_DIR/config" ]; then
    log "purging previous build tree"
    (cd "$BUILD_DIR" && lb clean --purge) || true
    rm -rf "$BUILD_DIR"; mkdir -p "$BUILD_DIR"
fi
rm -rf "$BUILD_DIR/auto" "$BUILD_DIR/config"
cp -a auto "$BUILD_DIR/"
mkdir -p "$BUILD_DIR/config"
cp -a config/package-lists config/hooks config/includes.chroot "$BUILD_DIR/config/"
[ -d config/archives ] && cp -a config/archives "$BUILD_DIR/config/"

# Kernel selection (see config/hardware-profile.env).
KESTREL_KERNEL="${KESTREL_KERNEL:-$KESTREL_KERNEL_DEFAULT}"
case "$KESTREL_KERNEL" in
    stock) log "kernel: Debian 13 stock (security-team supported)" ;;
    backports)
        log "kernel: trixie-backports (newer; best-effort security support)"
        for dest in "$BUILD_DIR/config/archives/kestrel-kernel.pref.chroot" \
                    "$BUILD_DIR/config/includes.chroot/etc/apt/preferences.d/kestrel-kernel.pref"; do
            mkdir -p "$(dirname "$dest")"
            printf 'Package: linux-image-* linux-headers-* linux-kbuild-* linux-base firmware-iwlwifi\nPin: release n=trixie-backports\nPin-Priority: 990\n' > "$dest"
        done
        SUFFIX="${SUFFIX}-bpokernel" ;;
    *) die "KESTREL_KERNEL must be 'stock' or 'backports'" ;;
esac
install -D -m 0644 config/hardware-profile.env "$BUILD_DIR/config/includes.chroot/etc/kestrel/hardware-profile.env"
# Identify exactly which build this system came from.
cat > "$BUILD_DIR/config/includes.chroot/etc/kestrel/release" <<EOF
NAME="Kestrel OS"
VERSION="$VERSION"
BUILD_ID="$BUILD_ID"
COMMIT="$COMMIT$DIRTY"
BASE="Debian 13 (trixie)"
TARGET="Acer Chromebook R11 (CB5-132T, board CYAN)"
HOME_URL="https://github.com/vasheel-maker/kestrel-os"
EOF
# Kestrel update channel (D-27): once the owner's public key is committed,
# every new system is subscribed to signed Kestrel updates from first boot.
if [ -f packaging/kestrel-archive-keyring.asc ]; then
    mkdir -p "$BUILD_DIR/config/includes.chroot/usr/share/keyrings" "$BUILD_DIR/config/includes.chroot/etc/apt/sources.list.d"
    gpg --batch --yes --dearmor -o "$BUILD_DIR/config/includes.chroot/usr/share/keyrings/kestrel-archive-keyring.gpg" \
        packaging/kestrel-archive-keyring.asc
    install -m 0644 packaging/kestrel.sources "$BUILD_DIR/config/includes.chroot/etc/apt/sources.list.d/kestrel.sources"
    sd="$BUILD_DIR/config/includes.chroot/etc/systemd/system"
    install -D -m 0644 packaging/kestrel-core-bootstrap.service "$sd/kestrel-core-bootstrap.service"
    install -D -m 0644 packaging/kestrel-core-bootstrap.timer "$sd/kestrel-core-bootstrap.timer"
    mkdir -p "$sd/timers.target.wants"
    ln -sf ../kestrel-core-bootstrap.timer "$sd/timers.target.wants/kestrel-core-bootstrap.timer"
    echo "Update channel: subscribed (key $(gpg --show-keys --with-colons packaging/kestrel-archive-keyring.asc | awk -F: '/^fpr/{print $10; exit}'))"
else
    echo "Update channel: no public key committed yet; ISO not subscribed."
fi

# ---------------------------------------------------------------------------
# 4. Build.
# ---------------------------------------------------------------------------
cd "$BUILD_DIR"
log "lb config"
lb config
log "lb build (this takes 20-60 minutes)"
set +e
lb build
RC=$?
set -e
cp -f build.log "$OUT/build.log" 2>/dev/null || true
[ "$RC" -eq 0 ] || die "lb build failed with exit status $RC (see out/build.log)"

SRC_ISO="$(ls ./*.iso | head -n1)"
ISO_NAME="kestrel-os-${VERSION}-${BUILD_ID}-amd64${SUFFIX}.iso"
mv "$SRC_ISO" "$OUT/$ISO_NAME"
MANIFEST=""
for m in ./*.packages chroot.packages.live; do
    if [ -f "$m" ]; then MANIFEST="$m"; break; fi
done
if [ -n "$MANIFEST" ]; then
    cp "$MANIFEST" "$OUT/$ISO_NAME.manifest"
else
    log "WARNING: package manifest not found"
fi
cd "$ROOT"

# ---------------------------------------------------------------------------
# 5. Record inputs.
# ---------------------------------------------------------------------------
{
    echo "Kestrel OS build information"
    echo "version            : $VERSION"
    echo "build id           : $BUILD_ID"
    echo "build date (UTC)   : $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "git commit         : $COMMIT$DIRTY"
    echo "SOURCE_DATE_EPOCH  : $SOURCE_DATE_EPOCH"
    echo "hardware profile   : $PROFILE_STATUS ($BOARD_CODENAME)"
    echo "kernel choice      : $KESTREL_KERNEL"
    echo "mirror             : ${KESTREL_MIRROR:-http://deb.debian.org/debian/ (current)}"
    echo "security mirror    : ${KESTREL_SECURITY_MIRROR:-http://security.debian.org/debian-security/ (current)}"
    echo "live-build         : $(dpkg-query -W -f='${Version}' live-build)"
    echo "xorriso            : $(dpkg-query -W -f='${Version}' xorriso)"
    echo "container image    : ${CONTAINER_DIGEST:-native host}"
    echo "kernel in image    : $(grep -E '^linux-image-[0-9]' "$OUT/$ISO_NAME.manifest" 2>/dev/null | tr '\t' ' ' || echo unknown)"
} > "$OUT/build-info.txt"

# ---------------------------------------------------------------------------
# 6. Structural verification, then checksums of the verified file.
# ---------------------------------------------------------------------------
log "running ISO structural checks"
ISO_CHECK_RC=0
bash tests/iso-check.sh "$OUT/$ISO_NAME" > "$OUT/iso-check-report.md" || ISO_CHECK_RC=$?
cat "$OUT/iso-check-report.md"
[ "$ISO_CHECK_RC" -eq 0 ] || die "ISO structural checks FAILED - release blocker (see out/iso-check-report.md)"

(
    cd "$OUT"
    {
        echo "file     : $ISO_NAME"
        echo "bytes    : $(stat -c %s "$ISO_NAME")"
        echo "version  : $VERSION"
        echo "build id : $BUILD_ID"
        echo "date     : $(date -u '+%Y-%m-%d')"
        echo "sha256   : $(sha256sum "$ISO_NAME" | cut -d' ' -f1)"
        echo "sha512   : $(sha512sum "$ISO_NAME" | cut -d' ' -f1)"
        echo
        echo "Integrity only. This file is not signed; a matching checksum shows the"
        echo "file is unchanged from what was published here, not who published it."
    } > CHECKSUMS.txt
    sha256sum "$ISO_NAME" > "$ISO_NAME.sha256"
    sha256sum -c "$ISO_NAME.sha256"
)

# Hand the outputs to the invoking user (the build runs as root).
[ -n "${SUDO_USER:-}" ] && chown -R "$SUDO_USER": "$OUT" 2>/dev/null || true
log "done: out/$ISO_NAME"
