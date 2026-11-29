#!/bin/bash
# =============================================================================
# Independent QA: static analysis of a published Kestrel ISO (no VM).
# Usage: sudo bash iso_static.sh ISO-DIR OUT-DIR
# ISO-DIR holds the downloaded ISO, its .sha256, CHECKSUMS.txt and .manifest.
# Results: OUT/results.tsv (ID, component, PASS/FAIL/INFO, detail) + evidence.
# The ISO is only read (checksums before and after are compared).
# =============================================================================
set -u
D=$(realpath "$1"); O=$(realpath -m "$2"); mkdir -p "$O"
R="$O/results.tsv"; : > "$R"
r() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(printf '%s' "${4:-}" | tr '\t\n' '  ' | cut -c1-500)" >> "$R"; }
cap() { local f=$1; shift; { echo "\$ $*"; timeout 1800 "$@" 2>&1; echo "[exit $?]"; } >> "$O/$f.txt"; }
ISO=$(ls "$D"/*.iso | head -1); B=$(basename "$ISO")
W=/tmp/qa-static; rm -rf "$W"; mkdir -p "$W"; SQ="$W/sq"

# --- 1. identity and checksums ------------------------------------------------
sha256=$(sha256sum "$ISO" | cut -d' ' -f1); sha512=$(sha512sum "$ISO" | cut -d' ' -f1)
{ echo "file=$B"; echo "size_bytes=$(stat -c %s "$ISO")"; echo "sha256=$sha256"; echo "sha512=$sha512"; } > "$O/iso-identity.txt"
cat "$D"/build-info.txt >> "$O/iso-identity.txt" 2>/dev/null
grep -q "$sha256" "$D/$B.sha256" && r ISO-SHA256 integrity PASS "matches published $B.sha256" || r ISO-SHA256 integrity FAIL "does not match $B.sha256"
if [ -f "$D/CHECKSUMS.txt" ]; then
    cp "$D/CHECKSUMS.txt" "$O/"
    grep -qi "$sha256" "$D/CHECKSUMS.txt" && r ISO-CHECKSUMS integrity PASS "SHA-256 also listed in CHECKSUMS.txt" || r ISO-CHECKSUMS integrity FAIL "SHA-256 not in CHECKSUMS.txt"
    grep -qi "$sha512" "$D/CHECKSUMS.txt" && r ISO-SHA512 integrity PASS "SHA-512 published and matches" || r ISO-SHA512 integrity FAIL "no matching SHA-512 published (computed: ${sha512:0:16}…)"
else r ISO-SHA512 integrity FAIL "no CHECKSUMS.txt / SHA-512 published"; fi
ls "$D"/*.asc "$D"/*.sig "$D"/*.gpg >/dev/null 2>&1 && r ISO-SIGNED integrity INFO "signature file present" || r ISO-SIGNED integrity FAIL "no signature (authenticity cannot be verified, only integrity)"

# --- 2. layout and boot -------------------------------------------------------
cap layout file "$ISO"
cap layout fdisk -l "$ISO"
cap layout xorriso -indev "$ISO" -report_el_torito plain -report_system_area plain
xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null | grep -q "UEFI" && r BOOT-UEFI boot PASS "El Torito UEFI boot image present" || r BOOT-UEFI boot FAIL "no UEFI El Torito entry"
xorriso -indev "$ISO" -report_el_torito plain 2>/dev/null | grep -qE "BIOS|x86" && r BOOT-BIOS boot PASS "El Torito BIOS boot entry present" || r BOOT-BIOS boot FAIL "no BIOS El Torito entry"
fdisk -l "$ISO" 2>/dev/null | grep -qE "Disklabel type: (dos|gpt)" && r BOOT-HYBRID boot PASS "hybrid partition table (USB-bootable when written raw)" || r BOOT-HYBRID boot FAIL "no partition table: not USB-hybrid"
xorriso -osirrox on -indev "$ISO" -extract / "$W/iso" >/dev/null 2>&1; chmod -R u+rwX "$W/iso"
find "$W/iso" -maxdepth 3 -not -path '*/pool/*' | sed "s#$W/iso##" | sort > "$O/iso-tree.txt"
for f in boot/grub/grub.cfg boot/grub/config.cfg isolinux/isolinux.cfg isolinux/menu.cfg isolinux/live.cfg boot/grub/live-theme/theme.txt; do
    [ -f "$W/iso/$f" ] && { echo "===== $f"; cat "$W/iso/$f"; } >> "$O/boot-config.txt"
done
cat "$W"/iso/isolinux/*.cfg "$W"/iso/boot/grub/*.cfg 2>/dev/null | grep -oE '(boot=live[^"]*|components[^ ]*|quiet|splash|toram|nomodeset|memtest|failsafe|noapic|nosmp)' | sort | uniq -c > "$O/boot-options.txt"
r BOOT-ENTRIES boot INFO "menu entries: $(grep -hE '^\s*(menuentry|label)' "$W"/iso/boot/grub/*.cfg "$W"/iso/isolinux/*.cfg 2>/dev/null | sed 's/{.*//' | tr -s ' ' | tr '\n' '|' | cut -c1-400)"
efi=$(find "$W/iso" -name 'efi.img' | head -1)
[ -n "$efi" ] && cap layout mdir -/ -i "$efi" ::
find "$W/iso/EFI" -iname bootx64.efi 2>/dev/null | grep -q . && r BOOT-EFIFALLBACK boot PASS "EFI/BOOT/BOOTX64.EFI present on the ISO" || r BOOT-EFIFALLBACK boot FAIL "no EFI/BOOT/BOOTX64.EFI"
k=$(ls "$W"/iso/live/vmlinuz* | head -1); i=$(ls "$W"/iso/live/initrd* | head -1)
cap kernel file "$k" "$i"
cap kernel bash -c "lsinitramfs '$i' | grep -cE 'scripts/live|lib/live'"
lsinitramfs "$i" 2>/dev/null | grep -q 'scripts/live' && r BOOT-INITRD boot PASS "initramfs contains live-boot scripts" || r BOOT-INITRD boot FAIL "initramfs lacks live-boot scripts"
[ -f "$W/iso/.disk/info" ] && r ISO-LABEL integrity INFO "$(cat "$W/iso/.disk/info")"

# --- 3. squashfs ---------------------------------------------------------------
fs="$W/iso/live/filesystem.squashfs"
cap squashfs unsquashfs -s "$fs"
if unsquashfs -no-progress -d "$SQ" "$fs" > "$O/unsquashfs.txt" 2>&1; then r SQ-EXTRACT integrity PASS "squashfs extracts completely (every block decompresses)"
else r SQ-EXTRACT integrity FAIL "unsquashfs errors: $(tail -3 "$O/unsquashfs.txt")"; fi
r SQ-SIZE size INFO "squashfs $(du -m "$fs" | cut -f1) MiB; unpacked $(du -sm "$SQ" | cut -f1) MiB"
[ -f "$W/iso/live/filesystem.size" ] && r SQ-DECLSIZE size INFO "filesystem.size says $(( $(cat "$W/iso/live/filesystem.size") / 1048576 )) MiB"

# --- 4. packages / manifest ----------------------------------------------------
dpkg-query --admindir="$SQ/var/lib/dpkg" -W -f='${Package}\t${Version}\t${Architecture}\t${Installed-Size}\t${Section}\t${db:Status-Abbrev}\n' | sort > "$O/packages.tsv"
r PKG-COUNT packages INFO "$(wc -l < "$O/packages.tsv") packages, $(awk -F'\t' '{s+=$4} END{print int(s/1024)}' "$O/packages.tsv") MiB installed size"
bad=$(awk -F'\t' '$6!="ii "' "$O/packages.tsv" | cut -f1,6 | tr '\n' ' ')
[ -z "$bad" ] && r PKG-STATE packages PASS "every package fully installed (ii)" || r PKG-STATE packages FAIL "not fully installed: $bad"
man=$(ls "$D"/*.manifest 2>/dev/null | head -1)
if [ -n "$man" ]; then
    awk '{print $1"\t"$2}' "$man" | sed 's/:amd64//' | sort > "$W/m1"; cut -f1,2 "$O/packages.tsv" | sort > "$W/m2"
    if diff -q "$W/m1" "$W/m2" >/dev/null; then r PKG-MANIFEST packages PASS "published .manifest matches the packages in the squashfs"
    else diff "$W/m1" "$W/m2" > "$O/manifest-diff.txt"; r PKG-MANIFEST packages FAIL "manifest differs from squashfs ($(grep -c '^[<>]' "$O/manifest-diff.txt") lines, see manifest-diff.txt)"; fi
fi
awk -F'\t' '$5 ~ /non-free|contrib/' "$O/packages.tsv" > "$O/nonfree-packages.tsv"
r LIC-NONFREE licensing INFO "$(wc -l < "$O/nonfree-packages.tsv") non-free/contrib packages: $(cut -f1 "$O/nonfree-packages.tsv" | tr '\n' ' ')"
miss=""; while IFS=$'\t' read -r p _; do
    pp=${p%%:*}; [ -e "$SQ/usr/share/doc/$pp/copyright" ] || [ -L "$SQ/usr/share/doc/$pp" ] || miss="$miss $pp"
done < "$O/packages.tsv"
[ -z "$miss" ] && r LIC-COPYRIGHT licensing PASS "every package ships /usr/share/doc/<pkg>/copyright" || r LIC-COPYRIGHT licensing FAIL "missing copyright file:$miss"

# --- 5. hygiene: links, leftovers, secrets --------------------------------------
python3 - "$SQ" > "$O/broken-symlinks.txt" <<'PY'
import os, sys
root = sys.argv[1]
for d, dirs, files in os.walk(root):
    if d.startswith(os.path.join(root, "proc")) or d.startswith(os.path.join(root, "sys")): continue
    for n in dirs + files:
        p = os.path.join(d, n)
        if not os.path.islink(p): continue
        t = os.readlink(p); seen = 0; cur = p
        while os.path.islink(cur) and seen < 40:
            t = os.readlink(cur)
            cur = os.path.join(root, t.lstrip("/")) if t.startswith("/") else os.path.join(os.path.dirname(cur), t)
            cur = os.path.normpath(cur); seen += 1
            if not cur.startswith(root): cur = os.path.join(root, os.path.relpath(cur, "/"))
        if not os.path.exists(cur):
            print(p[len(root):], "->", os.readlink(p))
PY
nb=$(grep -cvE '^/(dev|proc|run|sys)/|/etc/mtab|/etc/resolv.conf|/proc/' "$O/broken-symlinks.txt")
r HYG-SYMLINKS hygiene INFO "$nb dangling symlinks (outside /dev /proc /run; see broken-symlinks.txt; many are normal runtime targets)"
{ echo "== /tmp /var/tmp"; find "$SQ/tmp" "$SQ/var/tmp" -mindepth 1 2>/dev/null
  echo "== /root"; find "$SQ/root" -mindepth 1 2>/dev/null
  echo "== editor/patch leftovers"; find "$SQ" -xdev \( -name '*.orig' -o -name '*.rej' -o -name '*~' -o -name '*.swp' -o -name '.git' \) -not -path '*/usr/share/*' 2>/dev/null | head -50
  echo "== apt caches"; find "$SQ/var/cache/apt/archives" -name '*.deb' 2>/dev/null | head; du -sh "$SQ/var/lib/apt/lists" 2>/dev/null
  echo "== machine-id"; wc -c "$SQ/etc/machine-id" "$SQ/var/lib/dbus/machine-id" 2>&1
  echo "== ssh host keys"; ls "$SQ"/etc/ssh/ssh_host_* 2>&1
  echo "== NetworkManager connections"; ls "$SQ"/etc/NetworkManager/system-connections 2>&1
  echo "== shell histories"; find "$SQ" -xdev -name '.*_history' 2>/dev/null
  echo "== hostname"; cat "$SQ/etc/hostname"
  echo "== log files"; find "$SQ/var/log" -type f -size +0 2>/dev/null | head -40
} > "$O/leftovers.txt" 2>&1
[ -z "$(find "$SQ/tmp" "$SQ/var/tmp" -mindepth 1 2>/dev/null)" ] && r HYG-TMP hygiene PASS "no files left in /tmp or /var/tmp" || r HYG-TMP hygiene FAIL "files left in /tmp or /var/tmp"
ls "$SQ"/etc/ssh/ssh_host_* >/dev/null 2>&1 && r SEC-HOSTKEYS security FAIL "SSH host keys baked into the image" || r SEC-HOSTKEYS security PASS "no SSH host keys in the image"
[ ! -s "$SQ/etc/machine-id" ] && r HYG-MACHINEID hygiene PASS "machine-id empty (generated per system)" || r HYG-MACHINEID hygiene FAIL "machine-id baked into the image: $(cat "$SQ/etc/machine-id")"
[ -z "$(ls -A "$SQ/etc/NetworkManager/system-connections" 2>/dev/null)" ] && r SEC-WIFI security PASS "no saved network connections/Wi-Fi credentials" || r SEC-WIFI security FAIL "saved connections present"
keys=$(grep -rlIE 'BEGIN (RSA |EC |OPENSSH |DSA |ENCRYPTED |)PRIVATE KEY' "$SQ/etc" "$SQ/root" "$SQ/home" "$SQ/opt" "$SQ/usr/local" "$SQ/var/lib" 2>/dev/null | grep -v '/etc/ssl/private/ssl-cert-snakeoil.key')
[ -z "$keys" ] && r SEC-PRIVKEYS security PASS "no private keys in /etc /root /home /opt /usr/local /var/lib" || r SEC-PRIVKEYS security FAIL "private key material: $keys"
ls "$SQ/etc/ssl/private/ssl-cert-snakeoil.key" >/dev/null 2>&1 && r SEC-SNAKEOIL security FAIL "a TLS snakeoil private key is baked into the image (identical on every install)"
awk -F: '($2 !~ /^[!*]/ && $2 != "") {print $1}' "$SQ/etc/shadow" > "$W/pw"
[ -s "$W/pw" ] && r SEC-PASSWORDS security FAIL "accounts with a password hash in the image: $(tr '\n' ' ' < "$W/pw")" || r SEC-PASSWORDS security PASS "no account has a usable password in the image (root locked)"
grep -rIl -iE '(password|passwd|api[_-]?key|token|secret)[[:space:]]*[=:][[:space:]]*[A-Za-z0-9/+]{8,}' "$SQ/etc" "$SQ/usr/local" 2>/dev/null | head -30 > "$O/secret-pattern-hits.txt"
r SEC-PATTERNS security INFO "$(wc -l < "$O/secret-pattern-hits.txt") files match credential-like patterns in /etc and /usr/local (manual review in secret-pattern-hits.txt)"
# Owner/group names from the IMAGE's passwd/group files (not the host's).
find "$SQ" -xdev -perm /6000 -type f -printf '%m %U %G /%P\n' 2>/dev/null | while read -r m u g p; do
    un=$(awk -F: -v i="$u" '$3==i{print $1}' "$SQ/etc/passwd"); gn=$(awk -F: -v i="$g" '$3==i{print $1}' "$SQ/etc/group")
    echo "$m ${un:-$u} ${gn:-$g} $p"; done | sort > "$O/suid-sgid.txt"
r SEC-SUID security INFO "$(wc -l < "$O/suid-sgid.txt") SUID/SGID files (suid-sgid.txt)"
find "$SQ" -xdev \( -path "$SQ/tmp" -o -path "$SQ/var/tmp" -o -path "$SQ/proc" -o -path "$SQ/dev" \) -prune -o -perm -0002 ! -type l ! -perm -1000 -printf '%m %y /%P\n' 2>/dev/null > "$O/world-writable.txt"
[ -s "$O/world-writable.txt" ] && r SEC-WORLDW security FAIL "world-writable files/dirs without sticky bit: $(head -5 "$O/world-writable.txt" | tr '\n' ' ')" || r SEC-WORLDW security PASS "no world-writable files or non-sticky directories"
{ echo "== sudoers"; grep -v '^#' "$SQ/etc/sudoers" | grep .; for f in "$SQ"/etc/sudoers.d/*; do echo "-- $f"; cat "$f"; done
  echo "== polkit rules"; for f in "$SQ"/etc/polkit-1/rules.d/* "$SQ"/usr/share/polkit-1/rules.d/*; do echo "-- $f"; cat "$f"; done
  echo "== kestrel polkit actions"; cat "$SQ"/usr/share/polkit-1/actions/*kestrel* 2>/dev/null
} > "$O/privileges.txt" 2>&1
find "$SQ/etc/systemd/system" -type l -path '*.wants/*' -printf '%h/%f\n' | sed "s#$SQ##" | sort > "$O/enabled-units.txt"
r SVC-ENABLED services INFO "$(wc -l < "$O/enabled-units.txt") enabled unit links in /etc/systemd/system"

# --- 6. desktop entries (static) -------------------------------------------------
python3 - "$SQ" > "$O/desktop-entries.tsv" <<'PY'
import configparser, glob, os, shlex, sys
root = sys.argv[1]
paths = ["usr/bin", "usr/sbin", "bin", "sbin", "usr/local/bin", "usr/local/sbin", "usr/games"]
icons = set()
for d in glob.glob(os.path.join(root, "usr/share/icons/*")) + [os.path.join(root, "usr/share/pixmaps")]:
    for dp, _, fs in os.walk(d):
        for f in fs: icons.add(os.path.splitext(f)[0])
print("file\tname\tvisible\texec_ok\ticon_ok\tcategories\texec")
for f in sorted(glob.glob(os.path.join(root, "usr/share/applications/*.desktop")) + glob.glob(os.path.join(root, "usr/local/share/applications/*.desktop"))):
    c = configparser.RawConfigParser(strict=False, interpolation=None)
    try: c.read(f, encoding="utf-8")
    except Exception as e: print("%s\tPARSE ERROR %s" % (f, e)); continue
    if "Desktop Entry" not in c: continue
    e = c["Desktop Entry"]
    vis = not (e.get("NoDisplay", "false") == "true" or e.get("Hidden", "false") == "true")
    if e.get("OnlyShowIn") and "XFCE" not in e.get("OnlyShowIn"): vis = False
    if "XFCE" in e.get("NotShowIn", ""): vis = False
    ex = e.get("Exec", ""); prog = ""
    try: prog = shlex.split(ex)[0] if ex else ""
    except ValueError: prog = ex.split()[0]
    if prog == "env":
        parts = [p for p in shlex.split(ex)[1:] if "=" not in p]; prog = parts[0] if parts else ""
    ok = (os.path.exists(os.path.join(root, prog.lstrip("/"))) if prog.startswith("/") else any(os.path.exists(os.path.join(root, p, prog)) for p in paths)) if prog else (e.get("Type") == "Link" or e.get("DBusActivatable") == "true")
    ic = e.get("Icon", ""); icok = (not ic) or (os.path.exists(os.path.join(root, ic.lstrip("/"))) if ic.startswith("/") else ic in icons)
    print("\t".join([f[len(root):], e.get("Name", ""), str(vis), str(ok), str(icok), e.get("Categories", ""), ex]))
PY
vis=$(awk -F'\t' '$3=="True"' "$O/desktop-entries.tsv" | wc -l)
badx=$(awk -F'\t' '$3=="True" && $4=="False"{print $1}' "$O/desktop-entries.tsv" | tr '\n' ' ')
badi=$(awk -F'\t' '$3=="True" && $5=="False"{print $1}' "$O/desktop-entries.tsv" | tr '\n' ' ')
r APP-STATIC-COUNT applications INFO "$vis visible launchers in /usr/share/applications and /usr/local/share/applications"
[ -z "$badx" ] && r APP-STATIC-EXEC applications PASS "every visible launcher's program exists" || r APP-STATIC-EXEC applications FAIL "launcher program missing: $badx"
[ -z "$badi" ] && r APP-STATIC-ICON applications PASS "every visible launcher's icon exists" || r APP-STATIC-ICON applications FAIL "icon not found: $badi"
# Same file name in /usr/local/share and /usr/share = one desktop ID = one menu entry (XDG);
# count names only across different IDs.
awk -F'\t' 'NR>1 && $3=="True"{n=split($1,a,"/"); print $2"\t"a[n]}' "$O/desktop-entries.tsv" | sort -u | cut -f1 | uniq -d > "$W/dup"
[ -s "$W/dup" ] && r APP-STATIC-DUP applications FAIL "duplicate menu names: $(tr '\n' ',' < "$W/dup")" || r APP-STATIC-DUP applications PASS "no duplicate visible launcher names"
cp "$SQ"/etc/xdg/autostart/*.desktop "$W/" 2>/dev/null; ls "$SQ/etc/xdg/autostart" > "$O/autostart.txt"
r APP-AUTOSTART applications INFO "$(wc -l < "$O/autostart.txt") system autostart entries: $(tr '\n' ' ' < "$O/autostart.txt")"
ls "$SQ/usr/share/fonts" -R | grep -E '\.(ttf|otf|ttc|pfb)$' | sort > "$O/fonts.txt"
r LIC-FONTS licensing INFO "$(wc -l < "$O/fonts.txt") font files (fonts.txt); all from Debian packages unless listed in kestrel files"
find "$SQ/usr/share/kestrel" "$SQ/usr/share/plymouth/themes/kestrel" "$SQ/usr/share/backgrounds" -type f 2>/dev/null | sed "s#$SQ##" > "$O/kestrel-artwork-files.txt"
du -sh "$SQ/usr/share/locale" "$SQ/usr/share/doc" "$SQ/usr/share/help" "$SQ/usr/lib/firmware" "$SQ/usr/share/icons" "$SQ/usr/lib/libreoffice" 2>/dev/null > "$O/large-dirs.txt"
du -xm --max-depth=3 "$SQ/usr" 2>/dev/null | sort -rn | head -40 >> "$O/large-dirs.txt"
r SIZE-FIRMWARE size INFO "$(du -sm "$SQ/usr/lib/firmware" 2>/dev/null | cut -f1) MiB of firmware in the image (target needs iwlwifi-7265D, ibt-hw-37.8, fw_sst_22a8, i915)"

# --- 7. SBOM and vulnerabilities --------------------------------------------------
mkdir -p "$O/sbom"
if command -v syft >/dev/null; then
    syft "dir:$SQ" -q -o spdx-json="$O/sbom/kestrel-sbom.spdx.json" -o cyclonedx-json="$O/sbom/kestrel-sbom.cdx.json" 2> "$O/sbom/syft.log" \
        && r SBOM sbom PASS "SPDX and CycloneDX SBOMs generated with syft $(syft version -o json 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin)["version"])')" \
        || r SBOM sbom FAIL "syft failed"
fi
if command -v grype >/dev/null && [ -s "$O/sbom/kestrel-sbom.spdx.json" ]; then
    grype "sbom:$O/sbom/kestrel-sbom.spdx.json" --distro debian:13 -o json > "$O/sbom/grype.json" 2> "$O/sbom/grype.log"
    python3 - "$O/sbom/grype.json" > "$O/sbom/grype-summary.txt" <<'PY'
import collections, json, sys
d = json.load(open(sys.argv[1]))
c = collections.Counter(); fixed = collections.Counter(); crit = []
for m in d.get("matches", []):
    v = m["vulnerability"]; s = v.get("severity", "Unknown"); c[s] += 1
    if v.get("fix", {}).get("state") == "fixed":
        fixed[s] += 1
        if s in ("Critical", "High"): crit.append("%s %s %s -> %s" % (s, m["artifact"]["name"], v["id"], ",".join(v["fix"].get("versions", []))))
print("by severity:", dict(c)); print("with a fixed version available:", dict(fixed))
print("\n".join(sorted(set(crit))[:200]))
PY
    r VULN-GRYPE security INFO "$(head -2 "$O/sbom/grype-summary.txt" | tr '\n' ' ')"
fi
if command -v debsecan >/dev/null; then
    debsecan --suite trixie --status "$SQ/var/lib/dpkg/status" --format detail > "$O/sbom/debsecan-all.txt" 2>&1
    debsecan --suite trixie --status "$SQ/var/lib/dpkg/status" --only-fixed --format packages > "$O/sbom/debsecan-fixed-packages.txt" 2>&1
    r VULN-DEBSECAN security INFO "Debian security tracker: $(grep -c '^CVE-' "$O/sbom/debsecan-all.txt") CVE entries open in trixie for these packages; $(grep -vc '^$' "$O/sbom/debsecan-fixed-packages.txt") packages have a fix already published (image older than the fix)"
fi

# --- 8. ISO unchanged ------------------------------------------------------------
[ "$(sha256sum "$ISO" | cut -d' ' -f1)" = "$sha256" ] && r ISO-UNCHANGED integrity PASS "ISO checksum unchanged after analysis" || r ISO-UNCHANGED integrity FAIL "ISO changed during analysis"
echo "static analysis done: $(cut -f3 "$R" | sort | uniq -c | tr '\n' ' ')"
