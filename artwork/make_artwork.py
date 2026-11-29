#!/usr/bin/env python3
"""Generate Kestrel OS wallpapers (SVG sources) - original artwork, CC0.
Style direction from the owner's reference (Nov 2026): a Mauritius kestrel in
flight over the lagoon at Le Morne Brabant, sunset glow behind the mountain,
teal and orange ribbons sweeping across the foreground. Two moods: dusk
(wallpaper-dark, the default) and morning (wallpaper-light). Flat shapes and gradients only - no filters or blur -
so it renders quickly and exports to a small JPEG.
Usage: python3 artwork/make_artwork.py  (writes artwork/wallpaper-*.svg)"""
import os
from kestrel_flight import kestrel

W, H = 1366, 768
HZ = 572                                  # horizon
HERE = os.path.dirname(os.path.abspath(__file__))

# Le Morne Brabant: steep basalt face on the left rising to an almost flat,
# slightly tilted summit, then a long descent to the right.
MORNE = ("M760,578 C840,574 900,568 958,560 C990,555 1008,547 1022,532 C1036,514 1046,488 1056,468 "
         "C1063,455 1072,448 1086,447 C1120,446 1160,451 1196,461 C1213,468 1227,484 1245,505 "
         "C1272,533 1310,548 1366,556 L1366,582 L760,582 Z")
MORNE_LIT = ("M1196,461 C1213,468 1227,484 1245,505 C1272,533 1310,548 1366,556 L1366,582 L1230,582 "
             "C1222,540 1210,500 1196,461 Z")
RIDGE = "M1072,449 C1110,445 1160,451 1196,461 C1213,468 1227,484 1245,505 C1272,533 1310,548 1366,556"
CLIFF = ["M1060,470 C1058,500 1054,526 1046,552", "M1076,456 C1076,490 1072,524 1066,556",
         "M1094,452 C1096,488 1094,522 1090,556", "M1118,452 C1122,486 1122,520 1118,554"]
FOOT = ("M800,580 C880,569 950,563 1010,565 C1080,567 1150,559 1220,563 C1280,566 1330,563 1366,563 "
        "L1366,582 L800,582 Z")
FAR_HILL = "M560,575 C620,568 668,557 712,557 C748,557 782,567 830,574 Z"
CLOUDS = ["M430,556 C470,549 540,546 610,550 C570,555 500,559 430,556 Z",
          "M560,566 C610,559 690,557 760,561 C710,566 630,569 560,566 Z",
          "M1180,532 C1230,524 1300,522 1366,526 L1366,532 C1300,534 1240,536 1180,532 Z",
          "M1240,548 C1280,543 1330,542 1366,544 L1366,549 C1330,551 1280,551 1240,548 Z"]
REFLECT = [(1040, 594, 120), (1100, 606, 170), (1020, 618, 90), (1150, 622, 150), (1080, 636, 110),
           (1180, 640, 120), (1110, 654, 80), (1230, 600, 90), (1260, 616, 70), (1200, 668, 60)]
MOUND_L = "M0,704 C210,698 420,728 640,768 L0,768 Z"
MOUND_R = "M1366,704 C1170,716 1010,738 870,768 L1366,768 Z"
RIB_TEAL = "M0,636 C230,624 480,684 770,768 L700,768 C460,702 230,678 0,692 Z"
RIB_ORANGE = "M1366,656 C1150,672 990,712 818,768 L890,768 C1030,730 1180,706 1366,698 Z"

PAL = {
  "dark": dict(sky=("#08121F", "#0F2338", "#1E4C5F", "#2F6E79"), glow="#F5994A", glow_op=0.95,
               morne=("#122430", "#2A3A3B"), lit=0.22, ridge=0.55, cliff=0.16, foot="#16302D", far_hill="#1A3443",
               cloud="#F2A65E", cloud_op=0.55, sea=("#1D4A5B", "#0A1C2C"), refl=0.32, shore=0.35,
               mound="#071422", teal=("#46D6D2", "#2A9CA8"), orange=("#F5A552", "#E07A3A")),
  "light": dict(sky=("#6F9CBB", "#A9C8D6", "#DCE2DC", "#F4D9BC"), glow="#FFC98E", glow_op=0.9,
                morne=("#4E6C70", "#6E8886"), lit=0.18, ridge=0.45, cliff=0.08, foot="#4C6E66", far_hill="#7E9BA6",
                cloud="#FFFFFF", cloud_op=0.6, sea=("#8DB7C3", "#4F8597"), refl=0.35, shore=0.45,
                mound="#21485A", teal=("#5FE0DA", "#2FA6B0"), orange=("#F7B062", "#E8863F")),
}

def scene(mode):
    p = PAL[mode]
    s0, s1, s2, s3 = p["sky"]
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
         f'preserveAspectRatio="xMidYMid slice">',
         f'<!-- Kestrel OS wallpaper ({mode}): a Mauritius kestrel over the lagoon at Le Morne Brabant. '
         f'Original artwork, CC0. Source: artwork/make_artwork.py -->',
         '<defs>',
         f'<linearGradient id="sky" x1="0" y1="0" x2="0" y2="{HZ}" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{s0}"/><stop offset="0.5" stop-color="{s1}"/>'
         f'<stop offset="0.85" stop-color="{s2}"/><stop offset="1" stop-color="{s3}"/></linearGradient>',
         f'<radialGradient id="glow" cx="0" cy="0" r="1" gradientUnits="userSpaceOnUse" '
         f'gradientTransform="translate(1250,{HZ}) scale(560,190)">'
         f'<stop offset="0" stop-color="{p["glow"]}" stop-opacity="{p["glow_op"]}"/>'
         f'<stop offset="0.45" stop-color="{p["glow"]}" stop-opacity="{p["glow_op"] * 0.4:.2f}"/>'
         f'<stop offset="1" stop-color="{p["glow"]}" stop-opacity="0"/></radialGradient>',
         f'<linearGradient id="morne" x1="780" y1="0" x2="1366" y2="0" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{p["morne"][0]}"/><stop offset="1" stop-color="{p["morne"][1]}"/></linearGradient>',
         f'<linearGradient id="sea" x1="0" y1="{HZ}" x2="0" y2="{H}" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{p["sea"][0]}"/><stop offset="1" stop-color="{p["sea"][1]}"/></linearGradient>',
         f'<linearGradient id="teal" x1="0" y1="0" x2="770" y2="0" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{p["teal"][0]}"/><stop offset="0.55" stop-color="{p["teal"][1]}" stop-opacity="0.75"/>'
         f'<stop offset="1" stop-color="{p["teal"][1]}" stop-opacity="0"/></linearGradient>',
         f'<linearGradient id="orange" x1="1366" y1="0" x2="818" y2="0" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{p["orange"][0]}"/><stop offset="0.55" stop-color="{p["orange"][1]}" stop-opacity="0.75"/>'
         f'<stop offset="1" stop-color="{p["orange"][1]}" stop-opacity="0"/></linearGradient>',
         f'<radialGradient id="seaglow" cx="0" cy="0" r="1" gradientUnits="userSpaceOnUse" '
         f'gradientTransform="translate(1150,{HZ + 40}) scale(260,90)">'
         f'<stop offset="0" stop-color="{p["glow"]}" stop-opacity="{p["refl"] * 0.8:.2f}"/>'
         f'<stop offset="1" stop-color="{p["glow"]}" stop-opacity="0"/></radialGradient>',
         '</defs>',
         f'<rect width="{W}" height="{HZ + 4}" fill="url(#sky)"/>',
         f'<rect width="{W}" height="{HZ + 4}" fill="url(#glow)"/>']
    o += [f'<path d="{c}" fill="{p["cloud"]}" opacity="{p["cloud_op"]}"/>' for c in CLOUDS]
    o.append(f'<path d="{FAR_HILL}" fill="{p["far_hill"]}"/>')
    o.append(f'<path d="{MORNE}" fill="url(#morne)"/>')
    o.append(f'<g stroke="#000" stroke-opacity="{p['cliff']}" stroke-width="2" fill="none">'
             + "".join(f'<path d="{c}"/>' for c in CLIFF) + '</g>')
    o.append(f'<path d="{MORNE_LIT}" fill="{p["glow"]}" opacity="{p["lit"]}"/>')
    o.append(f'<path d="{RIDGE}" fill="none" stroke="{p["glow"]}" stroke-width="2.6" '
             f'stroke-linecap="round" opacity="{p["ridge"]}"/>')
    o.append(f'<path d="{FOOT}" fill="{p["foot"]}"/>')
    o.append(f'<rect x="0" y="{HZ + 4}" width="{W}" height="{H - HZ - 4}" fill="url(#sea)"/>')
    o.append(f'<rect x="0" y="{HZ + 4}" width="{W}" height="140" fill="url(#seaglow)"/>')
    o.append(f'<path d="M790,583 L1366,583" stroke="{p["glow"]}" stroke-width="1.6" opacity="{p["shore"]}"/>')
    o.append(f'<g stroke="{p["glow"]}" stroke-linecap="round" opacity="{p["refl"]}">')
    o += [f'<path d="M{x},{y} L{x + l},{y}" stroke-width="{2.4 if l > 100 else 1.8}"/>' for x, y, l in REFLECT]
    o.append('</g>')
    o.append(f'<path d="{MOUND_L}" fill="{p["mound"]}"/><path d="{MOUND_R}" fill="{p["mound"]}"/>')
    o.append(f'<path d="{RIB_TEAL}" fill="url(#teal)"/><path d="{RIB_ORANGE}" fill="url(#orange)"/>')
    o.append(f'<g transform="translate(600,322) scale(0.88)">{kestrel("k" + mode[0])}</g>')
    o.append('</svg>')
    return "\n".join(o)

if __name__ == "__main__":
    for m in PAL:
        with open(os.path.join(HERE, f"wallpaper-{m}.svg"), "w") as f:
            f.write(scene(m))
        print("wrote", f"artwork/wallpaper-{m}.svg")
