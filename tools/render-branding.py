#!/usr/bin/env python3
"""Render Kestrel's installer branding PNGs from the logo geometry in
config/includes.chroot/usr/share/kestrel/branding/logo.svg (original, CC0).
Usage: python3 tools/render-branding.py   (needs Pillow; Inter font optional)"""
import os
from PIL import Image, ImageDraw, ImageFont

OUT = "config/includes.chroot/etc/calamares/branding/kestrel"
S = 4  # supersampling factor for smooth edges

def bezier(p0, p1, p2, p3, n=60):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1-t)**3*p0[0] + 3*(1-t)**2*t*p1[0] + 3*(1-t)*t**2*p2[0] + t**3*p3[0]
        y = (1-t)**3*p0[1] + 3*(1-t)**2*t*p1[1] + 3*(1-t)*t**2*p2[1] + t**3*p3[1]
        pts.append((x, y))
    return pts

def stroke(d, pts, width, fill):
    """Round-capped stroke: stamp discs densely along the path (no seams)."""
    r = width / 2
    dense = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        steps = max(1, int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 / 2))
        dense += [(x0 + (x1 - x0) * i / steps, y0 + (y1 - y0) * i / steps) for i in range(steps)]
    dense.append(pts[-1])
    for x, y in dense:
        d.ellipse((x - r, y - r, x + r, y + r), fill=fill)

def logo(size):
    k = size * S / 256
    img = Image.new("RGBA", (size * S, size * S), (0, 0, 0, 0))
    # diagonal gradient #D9683A -> #A9431F inside a rounded square
    grad = Image.new("RGBA", img.size)
    gp = grad.load()
    a, b = (0xD9, 0x68, 0x3A), (0xA9, 0x43, 0x1F)
    w = img.size[0]
    for y in range(w):
        for x in range(w):
            t = (x + y) / (2 * (w - 1))
            gp[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((8*k, 8*k, 248*k, 248*k), radius=56*k, fill=255)
    img.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(img)
    cream = (0xFF, 0xF7, 0xEE, 255)
    stroke(d, [(84*k, 60*k), (84*k, 196*k)], int(22*k), cream)
    stroke(d, bezier((96*k, 140*k), (130*k, 112*k), (158*k, 86*k), (188*k, 62*k)), int(22*k), cream)
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    stroke(ImageDraw.Draw(layer), bezier((124*k, 136*k), (148*k, 156*k), (168*k, 176*k), (186*k, 196*k)),
           int(18*k), cream)
    layer.putalpha(layer.getchannel("A").point(lambda v: int(v * 0.78)))
    img = Image.alpha_composite(img, layer)
    return img.resize((size, size), Image.LANCZOS)

def font(px, bold=False):
    for f in ("/usr/share/fonts/opentype/inter/Inter-SemiBold.otf" if bold else
              "/usr/share/fonts/opentype/inter/Inter-Regular.otf",
              "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else
              "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()

def banner(w, h, title, subtitle):
    img = Image.new("RGBA", (w, h), (0xF4, 0xEB, 0xE2, 255))
    d = ImageDraw.Draw(img)
    # soft dune shapes echoing the desktop wallpaper
    d.polygon([(0, h*0.72), (w*0.35, h*0.62), (w*0.7, h*0.66), (w, h*0.5), (w, h), (0, h)], fill=(0xE6, 0xC3, 0xAE, 255))
    d.polygon([(0, h*0.84), (w*0.4, h*0.78), (w, h*0.80), (w, h), (0, h)], fill=(0xDD, 0xA8, 0x8C, 255))
    lg = logo(int(h * 0.36))
    img.alpha_composite(lg, ((w - lg.width) // 2, int(h * 0.10)))
    f1, f2 = font(int(h * 0.11), True), font(int(h * 0.055))
    for text, f, y in ((title, f1, h * 0.50), (subtitle, f2, h * 0.64)):
        tw = d.textlength(text, font=f)
        d.text(((w - tw) / 2, y), text, font=f, fill=(0x3A, 0x2A, 0x22, 255))
    return img

os.makedirs(OUT, exist_ok=True)
logo(128).save(f"{OUT}/kestrel-logo.png")
banner(900, 520, "Kestrel OS", "Light, simple and yours").save(f"{OUT}/welcome.png")
banner(934, 560, "Installing Kestrel OS", "Please wait, and keep the charger plugged in.").save(f"{OUT}/slide1.png")
print("rendered:", sorted(os.listdir(OUT)))
