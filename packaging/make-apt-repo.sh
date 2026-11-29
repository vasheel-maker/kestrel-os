#!/usr/bin/env bash
# =============================================================================
# Make a signed flat apt repository from .deb files (D-27).
#
# Usage: GNUPGHOME=... bash packaging/make-apt-repo.sh DEB-DIR REPO-DIR KEY-ID
# Writes REPO-DIR/{*.deb,Packages,Packages.gz,Release,InRelease,Release.gpg}.
# The Release file names Origin "Kestrel OS" / Label "Kestrel", which is what
# unattended-upgrades and the setup tool match on.
# =============================================================================
set -euo pipefail
debs=${1:?deb dir}; repo=${2:?repo dir}; key=${3:?signing key id}
mkdir -p "$repo"
cp "$debs"/*.deb "$repo/"
cd "$repo"
dpkg-scanpackages --multiversion . /dev/null 2>/dev/null > Packages
[ -s Packages ] || { echo "make-apt-repo: no packages" >&2; exit 1; }
gzip -9nkf Packages

{
    echo "Origin: Kestrel OS"
    echo "Label: Kestrel"
    echo "Suite: stable"
    echo "Codename: kestrel"
    echo "Architectures: all amd64"
    echo "Date: $(LC_ALL=C date -Ru)"
    echo "Description: Kestrel OS updates (signed)"
    for algo in MD5Sum:md5sum SHA256:sha256sum; do
        echo "${algo%%:*}:"
        for f in Packages Packages.gz; do
            printf ' %s %s %s\n' "$(${algo#*:} "$f" | cut -d' ' -f1)" "$(stat -c %s "$f")" "$f"
        done
    done
} > Release

rm -f InRelease Release.gpg
gpg --batch --yes --local-user "$key" --digest-algo SHA256 --clearsign -o InRelease Release
gpg --batch --yes --local-user "$key" --digest-algo SHA256 -abs -o Release.gpg Release
echo "repo: $(ls "$repo" | tr '\n' ' ')"
