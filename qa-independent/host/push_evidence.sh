#!/bin/bash
# Commit one job's evidence to the qa-evidence branch (runs/<run id>/), as
# soon as the job ends. Screenshots are stored as JPEG to keep the branch small.
# Usage: push_evidence.sh EVIDENCE-DIR   (needs GH_TOKEN, GITHUB_* variables)
set -u
src=$(realpath "$1")
url="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
w=$(mktemp -d)
python3 - "$src" <<'PY'
import os, sys
try:
    from PIL import Image
except ImportError:
    sys.exit(0)
for dp, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        if f.endswith(".png"):
            p = os.path.join(dp, f)
            try:
                Image.open(p).convert("RGB").save(p[:-4] + ".jpg", quality=80); os.remove(p)
            except Exception as e:  # noqa: BLE001
                print("keep", p, e)
PY
find "$src" -name '*.pcap' -exec gzip -9f {} \;
# GitHub refuses files over 100 MB: keep a record (size, SHA-256) instead.
find "$src" -type f -size +90M | while read -r f; do
    printf '%s\t%s bytes\tsha256 %s\n' "${f#$src/}" "$(stat -c %s "$f")" "$(sha256sum "$f" | cut -d' ' -f1)" >> "$src/OVERSIZE-NOT-STORED.txt"
    rm -f "$f"
done
for attempt in 1 2 3 4 5 6; do
    rm -rf "$w/ev"
    if ! git clone -q --depth 1 --branch qa-evidence "$url" "$w/ev" 2>/dev/null; then
        git init -q "$w/ev"; git -C "$w/ev" checkout -q --orphan qa-evidence; git -C "$w/ev" remote add origin "$url"
        printf '# Kestrel OS independent QA evidence\n\nOne folder per workflow run: runs/<run id>/<configuration>/.\n' > "$w/ev/README.md"
    fi
    mkdir -p "$w/ev/runs/$GITHUB_RUN_ID"
    cp -r "$src"/. "$w/ev/runs/$GITHUB_RUN_ID/"
    git -C "$w/ev" add -A
    git -C "$w/ev" -c user.name=kestrel-qa -c user.email=qa@localhost commit -q -m "QA evidence: run $GITHUB_RUN_ID $(ls "$src" | tr '\n' ' ')" || { echo "nothing to commit"; exit 0; }
    if git -C "$w/ev" push -q origin qa-evidence 2>/dev/null; then echo "pushed (attempt $attempt)"; exit 0; fi
    sleep $((attempt * 7 + RANDOM % 10))
done
echo "push failed after retries"; exit 1
