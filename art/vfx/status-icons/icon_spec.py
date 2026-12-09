# Arcane Academy status icons: the editable source (A batch 6).
#
# Every icon is a tile (drawn by build_icons.py from the icon's color: rim, dark inset, faint rune ring) with a glyph
# on it. Glyphs are SVG path data in a 200 x 200 cell (y down, centre 100,100), so they can be edited here or in any
# vector editor (build_icons.py also writes each icon as a standalone .svg in svg/). Keep glyphs inside about
# 48..152 and strokes bold (8 to 11 units): build_icons.py draws them GLYPH_SCALE bigger, and the HUD shows these at
# 17 to 40 px.
#
# Layer kinds (drawn in order):
#   shape(d)  the glyph's body: a soft gradient fill under a bold gradient outline, with a glow
#   line(d)   a bold stroke only (details: crosses, arrows, ticks)
#   solid(d)  a fill only (sparks, sand, dots)
#   cut(d)    a stroke in the inset's dark color, to separate overlapping parts (linked rings)
# Colors: "main" (the icon's color), "light" (paler), "deep" (darker), "white", or a hex string.

import math

# Slot order on the sheet (5 per row, room for 5 more statuses). Never reorder: the registry (StatusIcons.luau)
# stores each icon's slot.
ORDER = [
    "Shield", "Burn", "Freeze", "Regen", "Charm",
    "Weakness", "Hasted", "Delayed", "Mark", "Reflect",
    "Guarded", "Storm", "Vulnerable", "Interrupt", "Taunt",
    "Evade", "Deflect", "Bond", "Vitality", "Momentum",
]

COLORS = {
    "Shield": "#6FA8FF",
    "Burn": "#FF8A3D",
    "Freeze": "#7FE6FF",
    "Regen": "#5BE08A",
    "Charm": "#F2C14E",
    "Weakness": "#A77CFF",
    "Hasted": "#4FD8C8",
    "Delayed": "#8E96B8",
    "Mark": "#FF6B6B",
    "Reflect": "#B3BCFF",
    "Guarded": "#A9B6CC",
    "Storm": "#D07BFF",
    "Vulnerable": "#FF4D6A",
    "Interrupt": "#FFE066",
    "Taunt": "#FF7FC8",
    "Evade": "#E3EEFF",
    "Deflect": "#7FF0C4",
    "Bond": "#3FD69A",
    "Vitality": "#C6F26B",
    "Momentum": "#5CC8FF",
}


# Path helpers -------------------------------------------------------------------------------------------------------

def f(v):
    return ("%.2f" % v).rstrip("0").rstrip(".")


def poly(points, closed=True):
    d = "M" + " L".join(f"{f(x)} {f(y)}" for x, y in points)
    return d + (" Z" if closed else "")


def circle(cx, cy, r):
    k = 0.5523 * r
    return (
        f"M{f(cx)} {f(cy - r)} C{f(cx + k)} {f(cy - r)} {f(cx + r)} {f(cy - k)} {f(cx + r)} {f(cy)} "
        f"C{f(cx + r)} {f(cy + k)} {f(cx + k)} {f(cy + r)} {f(cx)} {f(cy + r)} "
        f"C{f(cx - k)} {f(cy + r)} {f(cx - r)} {f(cy + k)} {f(cx - r)} {f(cy)} "
        f"C{f(cx - r)} {f(cy - k)} {f(cx - k)} {f(cy - r)} {f(cx)} {f(cy - r)} Z"
    )


def arc(cx, cy, r, a0, a1, steps=48):
    # degrees, 0 = right, 90 = down (screen)
    pts = []
    for i in range(steps + 1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return poly(pts, closed=False)


def star4(cx, cy, R, r):
    pts = []
    for i in range(8):
        a = math.radians(-90 + 45 * i)
        rad = R if i % 2 == 0 else r
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return poly(pts)


def rotate(points, deg, cx=100, cy=100):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return [(cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c) for x, y in points]


# Layer helpers ----------------------------------------------------------------------------------------------------------

def shape(d, w=10, fill=0.5, glow=1.0):
    return {"kind": "shape", "d": d, "w": w, "fill": fill, "glow": glow}


def line(d, w=9, color="light", alpha=1.0, glow=1.0):
    return {"kind": "line", "d": d, "w": w, "color": color, "alpha": alpha, "glow": glow}


def solid(d, color="light", alpha=1.0, glow=0.6):
    return {"kind": "solid", "d": d, "color": color, "alpha": alpha, "glow": glow}


def cut(d, w):
    return {"kind": "cut", "d": d, "w": w}


# Glyphs -------------------------------------------------------------------------------------------------------------

def shield_outline():
    return "M100 48 C112 56 127 60 144 61 C144 101 131 129 100 150 C69 129 56 101 56 61 C73 60 88 56 100 48 Z"


def glyph_Shield():
    # A ward: the heater shield, a bevel inside, the healer's cross.
    return [
        shape(shield_outline()),
        line("M100 66 C108 71 118 74 129 75 C128 103 118 123 100 136 C82 123 72 103 71 75 C82 74 92 71 100 66 Z",
             w=3, alpha=0.35, glow=0),
        line("M100 80 V118 M81 99 H119", w=10),
    ]


def glyph_Guarded():
    # A boss's guard stance: a tower shield with battlements and a seal of approval (it takes less damage).
    body = ("M56 58 H72 V68 H90 V58 H110 V68 H128 V58 H144 V70 C144 106 131 131 100 150 C69 131 56 106 56 70 Z")
    return [
        shape(body),
        line("M79 102 L95 118 L123 88", w=11),
    ]


def glyph_Vulnerable():
    # Laid open: the shield split down the middle, the halves knocked apart.
    left = [(96, 50), (90, 74), (100, 92), (90, 112), (95, 146)]
    right = [(106, 52), (100, 74), (110, 92), (100, 112), (105, 145)]
    left_d = (poly(left, closed=False) + " C70 128 57 100 57 62 C73 61 86 57 96 50 Z")
    right_pts = rotate(right, 7, 120, 100)
    right_d = ("M" + " L".join(f"{f(x)} {f(y)}" for x, y in right_pts) + " " +
               "C" + " ".join(f"{f(x)} {f(y)}" for x, y in rotate([(130, 128), (143, 100), (143, 62)], 7, 120, 100)) +
               " C" + " ".join(f"{f(x)} {f(y)}" for x, y in rotate([(127, 61), (115, 58), (106, 52)], 7, 120, 100)) +
               " Z")
    return [
        shape(left_d),
        shape(right_d),
        solid(star4(104, 130, 6, 2), color="white", alpha=0.9),
    ]


def glyph_Burn():
    outer = ("M100 46 C104 62 120 72 130 88 C140 104 138 128 124 140 C114 149 104 152 100 152 "
             "C84 152 70 144 64 130 C58 114 64 98 74 88 C74 100 80 108 88 110 C84 92 88 70 100 46 Z")
    inner = "M101 102 C108 112 116 119 115 131 C114 140 108 145 100 145 C92 145 86 139 86 130 C86 121 94 112 101 102 Z"
    return [
        shape(outer, fill=0.6),
        solid(inner, color="#FFE7A8", alpha=0.95),
    ]


def glyph_Freeze():
    layers = []
    arms = []
    for k in range(3):
        a = math.radians(90 + 60 * k)
        arms.append(f"M{f(100 + 47 * math.cos(a))} {f(100 + 47 * math.sin(a))} L{f(100 - 47 * math.cos(a))} {f(100 - 47 * math.sin(a))}")
    layers.append(line(" ".join(arms), w=9))
    branches = []
    for k in range(6):
        a = math.radians(-90 + 60 * k)
        ux, uy = math.cos(a), math.sin(a)
        bx, by = 100 + 28 * ux, 100 + 28 * uy
        for side in (-1, 1):
            b = a + side * math.radians(50)
            branches.append(f"M{f(bx)} {f(by)} L{f(bx + 15 * math.cos(b))} {f(by + 15 * math.sin(b))}")
    layers.append(line(" ".join(branches), w=7))
    hexagon = [(100 + 11 * math.cos(math.radians(-90 + 60 * i)), 100 + 11 * math.sin(math.radians(-90 + 60 * i)))
               for i in range(6)]
    layers.append(shape(poly(hexagon), w=6, fill=0.9))
    return layers


def glyph_Regen():
    heart = ("M100 144 C70 122 53 104 53 84 C53 67 65 56 80 56 C90 56 96 62 100 70 "
             "C104 62 110 56 120 56 C135 56 147 67 147 84 C147 104 130 122 100 144 Z")
    return [
        shape(heart, fill=0.45),
        line(poly([(58, 98), (80, 98), (88, 84), (99, 116), (108, 90), (114, 98), (142, 98)], closed=False), w=8),
    ]


def sword(base, tip):
    # A sword from its pommel (base) to its tip, as layers.
    bx, by = base
    tx, ty = tip
    L = math.hypot(tx - bx, ty - by)
    ux, uy = (tx - bx) / L, (ty - by) / L
    nx, ny = -uy, ux

    def at(s, w):
        return (bx + ux * s + nx * w, by + uy * s + ny * w)

    guard = 0.27 * L
    blade = [at(guard + 4, 9), at(L - 18, 9), at(L, 0), at(L - 18, -9), at(guard + 4, -9)]
    g0, g1 = at(guard, 19), at(guard, -19)
    p0, p1 = at(6, 0), at(guard - 4, 0)
    return [
        shape(poly(blade), w=7, fill=0.8),
        line(f"M{f(g0[0])} {f(g0[1])} L{f(g1[0])} {f(g1[1])}", w=10, color="main"),
        line(f"M{f(p0[0])} {f(p0[1])} L{f(p1[0])} {f(p1[1])}", w=9, color="deep"),
        solid(circle(*at(3, 0), 7), color="main"),
    ]


def glyph_Charm():
    # Power (a damage boost): two crossed swords, a spark where they meet.
    return sword((144, 146), (60, 58)) + sword((56, 146), (140, 58)) + [
        solid(star4(100, 92, 15, 4), color="white", alpha=0.95),
    ]


def glyph_Weakness():
    # Weakened (less damage): a sinking arrow in a ring, a broken notch in the ring.
    return [
        shape(circle(100, 100, 42), w=9, fill=0.35),
        line("M100 72 V122 M80 104 L100 124 L120 104", w=12, color="white"),
    ]


def glyph_Hasted():
    # Haste (turn order, not damage): gusts racing forward, the middle one an arrow.
    return [
        line("M54 74 H118 C131 74 138 66 133 58 C129 52 120 54 120 61", w=9, color="main"),
        line("M46 100 H140 M126 86 L144 100 L126 114", w=10),
        line("M60 126 H120 C133 126 140 134 135 142 C131 148 122 146 122 139", w=9, color="main"),
    ]


def glyph_Delayed():
    # Slowed (turn order, not damage): an hourglass, the sand still mostly on top.
    glass = "M72 56 C72 84 94 92 94 100 C94 108 72 116 72 144 H128 C128 116 106 108 106 100 C106 92 128 84 128 56 Z"
    return [
        shape(glass, w=8, fill=0.25),
        solid("M82 66 H118 C116 78 106 86 100 90 C94 86 84 78 82 66 Z", color="light", alpha=0.9),
        solid("M86 140 C88 130 96 124 100 120 C104 124 112 130 114 140 Z", color="light", alpha=0.6),
        line("M62 52 H138 M62 148 H138", w=10, color="main"),
    ]


def glyph_Mark():
    # Marked (takes more damage): a crosshair.
    return [
        shape(circle(100, 100, 34), w=9, fill=0.2),
        solid(circle(100, 100, 9), color="light"),
        line("M100 48 V72 M100 128 V152 M48 100 H72 M128 100 H152", w=9),
    ]


def glyph_Reflect():
    # Mirror ice: a faceted crystal, a hit glancing back off it.
    return [
        shape(poly([(100, 48), (142, 100), (100, 152), (58, 100)]), w=9, fill=0.4),
        line("M100 48 V152 M58 100 H142", w=4, alpha=0.6, glow=0),
        line("M100 48 L80 100 L100 152 M100 48 L120 100 L100 152", w=3, alpha=0.35, glow=0),
    ]


def glyph_Storm():
    # A boss's storm: a thundercloud loosing a bolt.
    cloud = ("M64 94 C55 94 49 87 49 79 C49 70 56 64 65 65 C68 55 77 49 88 49 C99 49 107 55 110 64 "
             "C113 62 117 61 121 61 C133 61 143 70 143 82 C143 89 138 94 132 94 Z")
    bolt = "M106 84 L84 120 H101 L92 152 L124 108 H107 L116 84 Z"
    return [
        shape(cloud, w=8, fill=0.35),
        shape(bolt, w=6, fill=0.95),
    ]


def glyph_Interrupt():
    # Stunned: a dizzy spiral, stars reeling round it.
    pts = []
    turns = 1.45
    for i in range(80):
        t = i / 79
        a = math.radians(-90 + 360 * turns * t)
        r = 4 + 36 * t
        pts.append((100 + r * math.cos(a), 108 + r * math.sin(a)))
    return [
        line(poly(pts, closed=False), w=11),
        solid(star4(62, 62, 13, 4), color="white", alpha=0.95),
        solid(star4(140, 58, 10, 3), color="light"),
        solid(star4(146, 92, 6, 2), color="light", alpha=0.8),
    ]


def glyph_Taunt():
    # Taunting (enemies must aim at it): a war cry, sound waves either side.
    return [
        shape("M93 52 H107 L104 116 H96 Z", w=8, fill=0.9),
        solid(circle(100, 136, 8), color="light"),
        line(arc(100, 98, 32, 140, 220, 24) + " " + arc(100, 98, 32, -40, 40, 24), w=8, color="main"),
        line(arc(100, 98, 48, 145, 215, 24) + " " + arc(100, 98, 48, -35, 35, 24), w=7, color="main", alpha=0.7),
    ]


def glyph_Evade():
    # Veiled (the next spell misses): a wind-borne feather.
    vane = ("M138 50 C142 82 128 110 102 126 C93 131 83 134 72 140 C78 122 86 106 97 92 C108 77 121 62 138 50 Z")
    return [
        shape(vane, w=8, fill=0.45),
        line("M60 150 C84 124 110 90 138 50", w=7),
        line("M118 82 L132 86 M106 100 L124 106 M94 116 L110 122", w=4, alpha=0.6, glow=0),
    ]


def glyph_Deflect():
    # Deflecting (the next spell hits another enemy): a spell glancing off a curved blade.
    return [
        shape("M118 50 C146 72 146 128 118 150 C128 128 128 72 118 50 Z", w=8, fill=0.6),
        line("M48 132 L112 100 L68 62", w=9),
        line("M68 62 L86 62 M68 62 L70 80", w=9),
    ]


def glyph_Bond():
    # Life Bond: two linked rings, a leaf where they meet.
    # Ring b lies over ring a at the top crossing; ring a passes back over b at the bottom one (around 30 degrees
    # on ring a), so they read as linked.
    a = (84, 106)
    b = (116, 94)
    r = 27
    return [
        line(circle(*a, r), w=10, color="main"),
        line(circle(*b, r), w=10),
        cut(arc(*a, r, 8, 52, 12), w=19),
        line(arc(*a, r, 8, 52, 12), w=10, color="main", glow=0),
        shape("M124 70 C124 56 134 48 148 48 C148 62 138 70 124 70 Z", w=6, fill=0.9),
    ]


def glyph_Vitality():
    # Vitality (Verdant charges): a sprout rising from the soil.
    return [
        line("M100 146 C100 128 100 112 100 96", w=9, color="main"),
        shape("M100 106 C86 106 66 98 60 74 C80 72 96 82 100 106 Z", w=7, fill=0.6),
        shape("M100 94 C108 70 124 58 146 58 C144 80 126 96 100 96 Z", w=7, fill=0.6),
        line("M70 148 C86 140 114 140 130 148", w=8, color="deep"),
    ]


def glyph_Momentum():
    # Momentum (Zephyr charges): a three-armed whirl of wind round a calm eye.
    layers = []
    for k in range(3):
        pts = []
        for i in range(30):
            t = i / 29
            a = math.radians(120 * k - 90 + 140 * t)
            r = 12 + 34 * t
            pts.append((100 + r * math.cos(a), 100 + r * math.sin(a)))
        layers.append(line(poly(pts, closed=False), w=10 - 3 * 0, color="light" if k == 0 else "main"))
    layers.append(solid(circle(100, 100, 7), color="white", alpha=0.95))
    return layers


GLYPHS = {name: globals()["glyph_" + name] for name in ORDER}
