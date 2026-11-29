#!/usr/bin/env python3
"""Generate the Kestrel OS boot-splash images (Plymouth script theme).
Original artwork, CC0. Drawn at 1x for the Chromebook's 768-pixel-high
panel so they are pixel-sharp there; the script enlarges them only on
clearly bigger screens. Needs rsvg-convert, Pillow and the Inter font.
Usage: python3 artwork/make_splash.py <output-dir>"""
import os, subprocess, sys
from kestrel_flight import kestrel

def svg(w, h, body):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}">{body}</svg>')

def logo(out):
    """Emblem: the flying kestrel (same drawing as the wallpaper), cropped to
    its outline and scaled to 150 px high, over the wordmark. 300 x 215 px."""
    from PIL import Image
    tmp = os.path.join(out, "_bird")
    with open(tmp + ".svg", "w") as f:
        f.write(svg(1200, 1100, f'<g transform="translate(420,700) scale(2)">{kestrel("e")}</g>'))
    subprocess.run(["rsvg-convert", tmp + ".svg", "-o", tmp + ".png"], check=True)
    bird = Image.open(tmp + ".png").convert("RGBA")
    bird = bird.crop(bird.getbbox())
    h = 150
    bird = bird.resize((round(bird.width * h / bird.height), h), Image.LANCZOS)
    with open(tmp + ".svg", "w") as f:
        f.write(svg(300, 40, '<text x="150" y="30" text-anchor="middle" font-family="Inter" '
                             'font-weight="500" font-size="28" letter-spacing="5" fill="#F4EDE4">Kestrel</text>'))
    subprocess.run(["rsvg-convert", tmp + ".svg", "-o", tmp + ".png"], check=True)
    word = Image.open(tmp + ".png").convert("RGBA")
    for e in (".svg", ".png"):
        os.remove(tmp + e)
    canvas = Image.new("RGBA", (300, 215), (0, 0, 0, 0))
    canvas.alpha_composite(bird, ((300 - bird.width) // 2, 4))
    canvas.alpha_composite(word, (0, 175))
    canvas.save(os.path.join(out, "logo.png"), optimize=True)
    print("wrote", os.path.join(out, "logo.png"))

def dot():
    return svg(10, 10, '<circle cx="5" cy="5" r="4" fill="#F4EDE4"/>')

def entry():
    return svg(280, 40, '<rect x="1" y="1" width="278" height="38" rx="19" fill="#132A40" '
                        'stroke="#2F5670" stroke-width="1.5"/>')

def bullet():
    return svg(10, 10, '<circle cx="5" cy="5" r="4" fill="#F4EDE4"/>')

def lock():
    return svg(22, 26, '<path d="M6,11 V7.5 a5,5 0 0 1 10,0 V11" fill="none" stroke="#D9683A" stroke-width="2.4"/>'
                       '<rect x="2" y="11" width="18" height="13" rx="3" fill="#D9683A"/>'
                       '<circle cx="11" cy="17.5" r="2" fill="#0B1626"/>')

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    logo(out)
    for name, fn in [("dot", dot), ("entry", entry), ("bullet", bullet), ("lock", lock)]:
        src = os.path.join(out, name + ".svg")
        with open(src, "w") as f:
            f.write(fn())
        subprocess.run(["rsvg-convert", src, "-o", os.path.join(out, name + ".png")], check=True)
        os.remove(src)
        print("wrote", os.path.join(out, name + ".png"))
