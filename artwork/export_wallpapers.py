#!/usr/bin/env python3
"""Export the wallpaper SVGs to the JPEGs the desktop actually loads.
JPEG + a +/-1 level dither: about 50 KB each, decodes in milliseconds, and the
dither stops the sky gradients from banding on the Chromebook's 6-bit panel.
Usage: python3 artwork/export_wallpapers.py   (needs rsvg-convert, Pillow, numpy)"""
import os, subprocess, tempfile
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "config/includes.chroot/usr/share/kestrel/branding")
W, H = 1366, 768   # the Chromebook's native panel; Xfce zooms on other screens

for mode in ("light", "dark"):
    with tempfile.NamedTemporaryFile(suffix=".png") as tmp:
        subprocess.run(["rsvg-convert", "-w", str(W), "-h", str(H),
                        os.path.join(HERE, f"wallpaper-{mode}.svg"), "-o", tmp.name], check=True)
        a = np.asarray(Image.open(tmp.name).convert("RGB")).astype(np.int16)
    rng = np.random.default_rng(7)   # fixed seed: reproducible output
    n = rng.random(a.shape[:2]) + rng.random(a.shape[:2]) - 1.0
    a = np.clip(a + np.round(n)[..., None], 0, 255).astype(np.uint8)
    dst = os.path.join(OUT, f"wallpaper-{mode}.jpg")
    Image.fromarray(a).save(dst, quality=92, subsampling=0, optimize=True)
    print("wrote", os.path.relpath(dst), os.path.getsize(dst) // 1024, "KB")
