#!/bin/bash
# Independent QA: prepare disks for one VM configuration.
#   prep.sh CONFIG-NAME DISK-KIND DISK-GB WORKDIR
# DISK-KIND: none | blank | existing (GPT with an ext4 data partition and an
# NTFS partition, as if another system were present)
# Creates WORKDIR/qa.img (FAT, label QAEVID: probe, apptest, test media,
# evidence goes back here), WORKDIR/stick.img (FAT, label QASTICK) and
# WORKDIR/disk.qcow2. All test media are generated here (no third-party files).
set -euo pipefail
NAME=$1 KIND=$2 GB=$3 W=$(realpath -m "$4")
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$W/media"
truncate -s 3G "$W/qa.img"; mkfs.vfat -F 32 -n QAEVID "$W/qa.img" >/dev/null
truncate -s 256M "$W/stick.img"; mkfs.vfat -n QASTICK "$W/stick.img" >/dev/null

M="$W/media"
ffmpeg -loglevel error -y -f lavfi -i testsrc=size=640x360:rate=25 -f lavfi -i sine=frequency=440 -t 5 -c:v libx264 -pix_fmt yuv420p -c:a aac "$M/sample.mp4"
ffmpeg -loglevel error -y -f lavfi -i testsrc=size=640x360:rate=25 -f lavfi -i sine=frequency=550 -t 5 -c:v libvpx-vp9 -b:v 500k -c:a libopus "$M/sample.webm"
ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=640x360:rate=25 -f lavfi -i sine=frequency=660 -t 5 -c:v libx264 -c:a libvorbis "$M/sample.mkv"
ffmpeg -loglevel error -y -f lavfi -i sine=frequency=440 -t 5 "$M/sample.mp3"
ffmpeg -loglevel error -y -f lavfi -i sine=frequency=440 -t 5 -c:a libvorbis "$M/sample.ogg"
ffmpeg -loglevel error -y -f lavfi -i sine=frequency=440 -t 5 "$M/sample.flac"
ffmpeg -loglevel error -y -f lavfi -i sine=frequency=440 -t 2 "$M/tone.wav"
python3 - "$M" <<'PY'
import os, sys, zipfile
from PIL import Image, ImageDraw
m = sys.argv[1]
img = Image.new("RGB", (1366, 768))
d = ImageDraw.Draw(img)
for y in range(768):
    d.line([(0, y), (1366, y)], fill=(20 + y // 6, 60 + y // 8, 120 + y // 10))
d.text((40, 40), "QA test wallpaper (independent audit)", fill=(255, 255, 255))
img.save(os.path.join(m, "qa-wallpaper.png"))
img.resize((800, 450)).save(os.path.join(m, "sample.jpg"), quality=85)
img.resize((400, 225)).save(os.path.join(m, "sample.png"))
open(os.path.join(m, "sample.svg"), "w").write('<svg xmlns="http://www.w3.org/2000/svg" width="200" height="100"><rect width="200" height="100" fill="#3a7"/><text x="20" y="55" font-size="20">QA SVG</text></svg>')
open(os.path.join(m, "sample.txt"), "w", encoding="utf-8").write("Plain text. Français : été, déjà, œuvre. Kreol: Mo kontan Moris.\n")
open(os.path.join(m, "sample.html"), "w", encoding="utf-8").write("<!doctype html><meta charset=utf-8><title>QA page</title><h1>QA page é</h1>\n")
# Minimal valid PDF (one page, text).
objs = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
        None, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
stream = b"BT /F1 24 Tf 72 760 Td (QA test document) Tj ET"
out = bytearray(b"%PDF-1.4\n"); offs = []
for i, o in enumerate(objs, 1):
    offs.append(len(out))
    body = (b"<< /Length %d >>\nstream\n" % len(stream) + stream + b"\nendstream") if o is None else o.encode()
    out += b"%d 0 obj\n" % i + body + b"\nendobj\n"
x = len(out)
out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % o for o in offs)
out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, x)
open(os.path.join(m, "sample.pdf"), "wb").write(out)
# Minimal ODT and DOCX.
def odf(path, mime, content, extra=()):
    with zipfile.ZipFile(path, "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), mime)
        z.writestr("content.xml", content, zipfile.ZIP_DEFLATED)
        z.writestr("META-INF/manifest.xml", '<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2"><manifest:file-entry manifest:full-path="/" manifest:media-type="%s"/><manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>' % mime, zipfile.ZIP_DEFLATED)
odf(os.path.join(m, "sample.odt"), "application/vnd.oasis.opendocument.text",
    '<?xml version="1.0" encoding="UTF-8"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" office:version="1.2"><office:body><office:text><text:p>QA test document. Été, déjà vu.</text:p></office:text></office:body></office:document-content>')
with zipfile.ZipFile(os.path.join(m, "sample.docx"), "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>')
    z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>')
    z.writestr("word/document.xml", '<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body><w:p><w:r><w:t>QA DOCX document</w:t></w:r></w:p></w:body></w:document>')
with zipfile.ZipFile(os.path.join(m, "sample.zip"), "w") as z:
    z.writestr("inside.txt", "zip content\n")
PY
# Phase II fixtures
ffmpeg -loglevel error -y -f lavfi -i testsrc=size=640x360:rate=25 -f lavfi -i sine=frequency=330 -t 30 -c:v libx264 -pix_fmt yuv420p -c:a aac "$M/sample-long.mp4"
printf '1\n00:00:01,000 --> 00:00:29,000\nKestrel QA subtitle line\n' > "$M/sample-long.srt"
printf 'Name,City,Value\nAlpha,Port Louis,10\nBeta,Curepipe,20\nGamma,Mahebourg,30\n' > "$M/sample.csv"
printf 'Caf\xe9 cr\xe8me \xe0 Curepipe\n' > "$M/latin1.txt"
mkdir -p "$W/enc" && printf 'top secret\n' > "$W/enc/secret.txt" && (cd "$W/enc" && 7z a -bd -bso0 -pqa-pass -mhe=on "$M/enc.7z" secret.txt)
head -c 3000 "$M/sample.zip" > "$M/corrupt.zip"; printf 'garbage' >> "$M/corrupt.zip"; dd if=/dev/urandom bs=1 count=400 seek=40 of="$M/corrupt.zip" conv=notrunc status=none
python3 - "$M" <<'PY'
import os, sys, zipfile
from PIL import Image
m = sys.argv[1]
im = Image.open(os.path.join(m, "sample.png"))
for ext in ("gif", "bmp", "webp", "tiff"):
    im.convert("RGB").save(os.path.join(m, "sample." + ext))
# 3-page PDF with a unique word per page
pages = ["QA three page document - PAGEONE", "Second page text - PAGETWO", "Third page text - PAGETHREE"]
objs = ["<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [%s] /Count 3 >>" % " ".join("%d 0 R" % (3 + 2 * i) for i in range(3))]
for i, t in enumerate(pages):
    objs.append("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents %d 0 R /Resources << /Font << /F1 9 0 R >> >> >>" % (4 + 2 * i))
    objs.append(("stream", b"BT /F1 24 Tf 72 760 Td (" + t.encode() + b") Tj ET"))
objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>")
objs.append("<< /Title (QA three page document) >>")
out = bytearray(b"%PDF-1.4\n"); offs = []
for i, o in enumerate(objs, 1):
    offs.append(len(out))
    body = (b"<< /Length %d >>\nstream\n" % len(o[1]) + o[1] + b"\nendstream") if isinstance(o, tuple) else o.encode()
    out += b"%d 0 obj\n" % i + body + b"\nendobj\n"
x = len(out)
out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % o for o in offs)
out += b"trailer\n<< /Size %d /Root 1 0 R /Info %d 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objs) + 1, len(objs), x)
open(os.path.join(m, "sample-3page.pdf"), "wb").write(out)
# Minimal XLSX: A1 "Answer", A2 42
with zipfile.ZipFile(os.path.join(m, "sample.xlsx"), "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("[Content_Types].xml", '<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
    z.writestr("_rels/.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>')
    z.writestr("xl/workbook.xml", '<?xml version="1.0" encoding="UTF-8"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>')
    z.writestr("xl/_rels/workbook.xml.rels", '<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>')
    z.writestr("xl/worksheets/sheet1.xml", '<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>Answer</t></is></c></row><row r="2"><c r="A2"><v>42</v></c></row></sheetData></worksheet>')
PY
echo "$NAME" > "$W/config"
mcopy -i "$W/qa.img" "$here/guest/probe.sh" "$here/guest/apptest.py" "$here/guest/ui.py" "$here/guest/func_tests.py" "$here/guest/qa-setup.sh" "$here/guest/qa-shot.sh" "$here/guest/investigate.sh" "$W/config" ::/
if [ -n "${QA_ENDURANCE_SECONDS:-}" ]; then echo "$QA_ENDURANCE_SECONDS" > "$W/endurance-seconds"; mcopy -i "$W/qa.img" "$W/endurance-seconds" ::/; fi
mmd -i "$W/qa.img" ::/media ::/out
if [ -n "${QA_ISO_ON_DISK:-}" ]; then      # for the USB Creator's "Use an image file" path
    mmd -i "$W/qa.img" ::/iso; mcopy -i "$W/qa.img" iso/*.iso iso/*.sha256 ::/iso/
fi
mcopy -i "$W/qa.img" "$M"/* ::/media/

case "$KIND" in
    none) ;;
    blank) qemu-img create -f qcow2 "$W/disk.qcow2" "${GB}G" >/dev/null ;;
    existing)
        truncate -s "${GB}G" "$W/disk.raw"
        parted -s "$W/disk.raw" mklabel gpt mkpart DATA ext4 1MiB 40% mkpart WIN ntfs 40% 80%
        lo=$(sudo losetup --show -fP "$W/disk.raw")
        sudo mkfs.ext4 -q -L OLDDATA "${lo}p1"; sudo mkfs.ntfs -Q -q -L OLDWIN "${lo}p2"
        sudo mkdir -p /mnt/qa-old; sudo mount "${lo}p1" /mnt/qa-old
        echo "data from a previous system" | sudo tee /mnt/qa-old/old-file.txt >/dev/null
        sudo umount /mnt/qa-old; sudo losetup -d "$lo"
        qemu-img convert -O qcow2 "$W/disk.raw" "$W/disk.qcow2"; rm -f "$W/disk.raw" ;;
esac
ls -la "$W"
