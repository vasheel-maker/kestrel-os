#!/usr/bin/env python3
"""Before/after pairs: baseline v0.1.9 (left) and release candidate (right),
each a full 1366x768 in-guest screenshot, with a caption bar. Usage:
make_before_after.py EVIDENCE_ROOT OUTDIR"""
import os, sys
from PIL import Image, ImageDraw, ImageFont

EV, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
B = "runs/46363001120/base-func-live-final/qa-disk/base-func-live-final/func/func/shots/"
R = "runs/46367350214/rc2-func-live/qa-disk/rc2-func-live/func/func/shots/"
BI = "runs/46357936716/p2-func-installed-r3/qa-disk/p2-func-installed-r3/func-installed/func/shots/"
RI = "runs/46367350214/rc2-func-installed/qa-disk/rc2-func-installed/func-installed/func/shots/"
PAIRS = [
    ("qa-006-scripts", "QA-006 Mauritian scripts in Mousepad", B + "072-scripts-rendered.jpg", R + "073-scripts-rendered.jpg"),
    ("qa-028-docx", "QA-028 double-clicked .docx", B + "006-WR-05-fail.jpg", R + "006-writer-docx-reopened.jpg"),
    ("qa-026-password-dialog", "QA-026 password dialog when installing Chrome", BI + "013-auth-dialog.jpg", RI + "013-auth-dialog.jpg"),
    ("qa-018-installer-welcome", "QA-018 installer welcome page",
     "runs/46284340235/inst-uefi-4g-deep/screens/003-installer-welcome.jpg", "runs/46367350214/rc2-inst-bios/screens/003-installer-welcome.jpg"),
]
try:
    font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 22)
except OSError:
    font = ImageFont.load_default()
for name, cap, before, after in PAIRS:
    a, b = Image.open(os.path.join(EV, before)).convert("RGB"), Image.open(os.path.join(EV, after)).convert("RGB")
    a, b = a.resize((1366, 768)), b.resize((1366, 768))
    W = Image.new("RGB", (1366 * 2 + 20, 768 + 50), "white")
    W.paste(a, (0, 50)); W.paste(b, (1386, 50))
    d = ImageDraw.Draw(W)
    d.text((10, 12), "BEFORE  v0.1.9-pre-9d69356 — " + cap, fill="black", font=font)
    d.text((1396, 12), "AFTER  0.2.0 release candidate", fill="black", font=font)
    W.save(os.path.join(OUT, name + ".jpg"), quality=82)
    open(os.path.join(OUT, name + ".txt"), "w").write("before: %s\nafter: %s\n" % (before, after))
    print(name)
