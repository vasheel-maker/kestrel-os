"""Original stylised Mauritius kestrel (Falco punctatus) in flight, side-on,
facing left, wings raised. CC0, drawn for Kestrel OS (style direction from the
owner's reference image; geometry is original). Feathers are generated as
curved blades with an orange-to-cream gradient. Local units: beak at x~-14,
tail tip at x~312; far wingtips reach y~-230."""
import math

def _blade(uid, i, base, ang, length, width, bend, c0, c1, op=1.0):
    a = math.radians(ang)
    u = (math.cos(a), math.sin(a)); n = (-u[1], u[0])
    bx, by = base
    tip = (bx + u[0] * length + n[0] * bend * length * 0.35,
           by + u[1] * length + n[1] * bend * length * 0.35)
    cx, cy = bx + u[0] * length * 0.55 + n[0] * bend * length, by + u[1] * length * 0.55 + n[1] * bend * length
    w = width / 2
    p1 = (bx + n[0] * w, by + n[1] * w); p2 = (bx - n[0] * w, by - n[1] * w)
    q1 = (cx + n[0] * w * 1.15, cy + n[1] * w * 1.15); q2 = (cx - n[0] * w * 0.55, cy - n[1] * w * 0.55)
    gid = f"{uid}f{i}"
    grad = (f'<linearGradient id="{gid}" x1="{bx:.1f}" y1="{by:.1f}" x2="{tip[0]:.1f}" y2="{tip[1]:.1f}" '
            f'gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{c0}"/>'
            f'<stop offset="1" stop-color="{c1}"/></linearGradient>')
    d = (f"M{p1[0]:.1f},{p1[1]:.1f} Q{q1[0]:.1f},{q1[1]:.1f} {tip[0]:.1f},{tip[1]:.1f} "
         f"Q{q2[0]:.1f},{q2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f} Z")
    return grad, f'<path d="{d}" fill="url(#{gid})" opacity="{op}"/>'

RUST, RUST_D, CREAM, CREAM_L, GOLD = "#C8622E", "#9C4520", "#F4E4CF", "#FFF6EA", "#E9A15A"

def _bez(p0, p1, p2, t):
    return ((1-t)**2*p0[0] + 2*(1-t)*t*p1[0] + t*t*p2[0], (1-t)**2*p0[1] + 2*(1-t)*t*p1[1] + t*t*p2[1])

def _wing(uid, arm, feathers):
    """arm: (start, control, end) quadratic leading edge. feathers: list of
    (t along arm, angle, length, width, bend, c0, c1), drawn in order."""
    defs, paths = [], []
    for k, (t, ang, L, wdt, bend, c0, c1) in enumerate(feathers):
        g, p = _blade(uid, k, _bez(*arm, t), ang, L, wdt, bend, c0, c1)
        defs.append(g); paths.append(p)
    return defs, paths

def _arm(uid, arm, thick, c0, c1):
    """Crescent covering the feather bases along the leading edge."""
    (x0, y0), (cx, cy), (x1, y1) = arm
    dx, dy = x1 - x0, y1 - y0; L = (dx*dx + dy*dy) ** .5; nx, ny = -dy / L, dx / L
    d = (f"M{x0:.1f},{y0:.1f} Q{cx + nx*thick*1.3:.1f},{cy + ny*thick*1.3:.1f} {x1:.1f},{y1:.1f} "
         f"Q{cx - nx*thick*.2:.1f},{cy - ny*thick*.2:.1f} {x0:.1f},{y0:.1f} Z")
    g = (f'<linearGradient id="{uid}arm" x1="{x0}" y1="{y0}" x2="{x1}" y2="{y1}" gradientUnits="userSpaceOnUse">'
         f'<stop offset="0" stop-color="{c0}"/><stop offset="1" stop-color="{c1}"/></linearGradient>')
    return g, f'<path d="{d}" fill="url(#{uid}arm)"/>'

BODY = ("M7,-17 C27,-36 63,-33 80,-13 C94,-2 116,12 146,30 C174,47 197,65 210,80 "
        "C216,90 210,101 197,101 C158,99 108,82 68,60 C38,45 12,32 3,15 C-1,3 2,-9 7,-17 Z")
BELLY = ("M3,15 C12,32 38,45 68,60 C108,82 158,99 197,101 C205,97 205,89 197,84 "
         "C160,76 118,56 84,38 C62,26 44,14 30,4 C20,-2 10,4 3,15 Z")
MANTLE = ("M62,-30 C84,-20 100,-2 124,12 C152,28 180,46 206,72 C196,58 176,40 150,24 "
          "C120,6 94,-12 72,-22 Z")
CHEEK = "M12,6 C20,14 32,18 44,15 C40,24 28,27 16,22 C12,18 11,12 12,6 Z"
TAIL = ("M184,78 C222,90 262,108 300,124 C312,132 312,150 300,158 "
        "C268,152 226,128 186,104 Z")
BEAK = "M6,-9 C-2,-10 -11,-6 -14,2 C-15,7 -13,10 -10,11 C-10,7 -7,4 -3,4 L7,4 Z"

def _row(uid, arm, n, t0, t1, a0, a1, L0, L1, w, bend, c0, c1):
    """n feathers spread along the arm from t0 to t1, angles a0->a1 and lengths
    L0->L1 interpolated; slight shade variation so overlaps read as layers."""
    feathers = []
    for k in range(n):
        f = k / (n - 1)
        shade = c1[k % len(c1)]
        feathers.append((t0 + (t1 - t0) * f, a0 + (a1 - a0) * f, L0 + (L1 - L0) * f, w, bend, c0, shade))
    return _wing(uid, arm, feathers)

def kestrel(uid, shade=None):
    defs, back, front = [], [], []
    tips = [CREAM_L, CREAM, "#F7E8D4"]
    # far wing (behind the body): leading edge arcs up from the shoulder; the
    # flight feathers fan back from it tip-first, then a row of shorter rust
    # coverts, then the leading edge itself.
    farm = ((104, 20), (114, -70), (164, -142))
    d, p = _row(uid + "a", farm, 10, 1.0, 0.12, -62, -4, 102, 74, 31, 0.15, GOLD, tips); defs += d; back += p
    d, p = _row(uid + "b", farm, 7, 0.78, 0.10, -50, 4, 56, 46, 29, 0.12, RUST_D, [RUST, "#D47440"]); defs += d; back += p
    g, p = _arm(uid + "a", farm, -22, RUST_D, "#D9804A"); defs.append(g); back.append(p)
    # near wing (in front): reaches forward on the downstroke; outer primaries
    # point out to the wingtip, inner feathers trail down towards the body.
    narm = ((128, 58), (52, 56), (-50, 86))
    d, p = _row(uid + "c", narm, 11, 1.0, 0.06, 182, 104, 84, 62, 29, -0.13, GOLD, tips); defs += d; front += p
    d, p = _row(uid + "d", narm, 7, 0.72, 0.06, 170, 108, 50, 42, 27, -0.10, RUST_D, [RUST, "#D47440"]); defs += d; front += p
    g, p = _arm(uid + "c", narm, 20, RUST_D, "#D9804A"); defs.append(g); front.append(p)
    spots = "".join(f'<ellipse cx="{x}" cy="{y}" rx="4.2" ry="3" transform="rotate(28 {x} {y})"/>'
                    for x, y in [(48, 30), (64, 40), (82, 46), (100, 56), (60, 22), (78, 32),
                                 (96, 40), (116, 52), (134, 64), (118, 72), (150, 78)])
    shade_g = ""
    if shade:
        shade_g = f'<g fill="{shade[0]}" opacity="{shade[1]}"><path d="{BODY}"/><path d="{TAIL}"/></g>'
    return f"""<g>
  <defs>{''.join(defs)}
    <clipPath id="{uid}b"><path d="{BODY}"/></clipPath>
    <clipPath id="{uid}t"><path d="{TAIL}"/></clipPath>
    <linearGradient id="{uid}bd" x1="0" y1="-30" x2="40" y2="100" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="#D2743F"/><stop offset="1" stop-color="#A84B22"/></linearGradient>
  </defs>
  {''.join(back)}
  <path d="{TAIL}" fill="{RUST}"/>
  <g clip-path="url(#{uid}t)" stroke-linecap="butt">
    <g stroke="#2A1810" opacity="0.8"><path d="M224,88 L212,118" stroke-width="5"/>
      <path d="M248,99 L236,132" stroke-width="5"/><path d="M276,112 L262,150" stroke-width="10"/></g>
    <path d="M300,120 L284,164" stroke="{CREAM}" stroke-width="13"/>
  </g>
  <path d="{BODY}" fill="url(#{uid}bd)"/>
  <g clip-path="url(#{uid}b)">
    <path d="{BELLY}" fill="{CREAM_L}"/>
    <path d="{MANTLE}" fill="{RUST_D}" opacity="0.55"/>
    <path d="{CHEEK}" fill="{CREAM_L}"/>
    <path d="M31,4 C33,12 32,20 27,28" stroke="#2A1810" stroke-width="3.4" fill="none" stroke-linecap="round" opacity="0.85"/>
    <g fill="#2A1810" opacity="0.85">{spots}</g>
  </g>
  <path d="{BEAK}" fill="#47525C"/>
  <path d="M4,-9 C8,-9 10,-6 10,-2 C10,2 8,4 5,4 Z" fill="#F2B93B"/>
  <circle cx="30" cy="-7" r="6.8" fill="#140C08" stroke="#F2B93B" stroke-width="2.4"/>
  <circle cx="28.2" cy="-8.8" r="1.8" fill="#FFFFFF" opacity="0.9"/>
  {''.join(front)}
  {shade_g}
</g>"""
