# Arcane Academy status icons: the editable source (A batch 6).
#
# The look follows the user's reference sheet (2026-12-09): every icon is a rounded tile with a thin rim in the
# status color, a dark navy body, a slightly lighter inset and a faint circle (all drawn by build_icons.py), and on it
# one clean outlined symbol in the same color with a light see-through fill. No glow, no gloss.
#
# Glyphs are SVG path data in a 200 x 200 cell (y down, centre 100,100), so they can be edited here or in any vector
# editor (build_icons.py also writes each icon as a standalone .svg in svg/). Keep glyphs inside about 50..150 (the
# inset is 40..160) and outlines W units wide: the HUD shows these at 17 to 40 px.
#
# Layer kinds (drawn in order):
#   shape(d)  an outlined symbol with a light see-through fill
#   line(d)   a stroke only (crosses, arrows, ticks)
#   solid(d)  a fill only (sparks, sand, dots)
#   cut(d)    a stroke in the inset's color, to separate overlapping parts (linked rings)
# Colors: "main" (the icon's color), "light" (paler), "deep" (darker), "white", or a hex string.

import math

# Slot order on the sheet (5 per row). Never reorder: the registry (StatusIcons.luau) stores each icon's slot. A batch 7
# added the enemy intents (telegraph chips) and Charging, which fill the sheet; the next icons start a second sheet.
ORDER = [
    "Shield", "Burn", "Freeze", "Regen", "Charm",
    "Weakness", "Hasted", "Delayed", "Mark", "Reflect",
    "Guarded", "Storm", "Vulnerable", "Interrupt", "Taunt",
    "Evade", "Deflect", "Bond", "Vitality", "Momentum",
    "IntentAttack", "IntentWard", "IntentHeal", "IntentHex", "Charging",
]

# The second sheet (StatusIcons2.png, same 5 x 5 layout), from P16. Same rule: never reorder.
ORDER2 = [
    "Focused",
]

COLORS = {
    "Shield": "#6FA8FF",
    "Burn": "#FF9447",
    "Freeze": "#7FE6FF",
    "Regen": "#6BE08E",
    "Charm": "#F5C64F",
    "Weakness": "#B07CFF",
    "Hasted": "#56D8C4",
    "Delayed": "#9AA3C4",
    "Mark": "#FF6F6F",
    "Reflect": "#AAB4FF",
    "Guarded": "#A3ADBF",
    "Storm": "#D47BFF",
    "Vulnerable": "#FF5C78",
    "Interrupt": "#FFE066",
    "Taunt": "#FF85C8",
    "Evade": "#DDE8FF",
    "Deflect": "#7FF0C4",
    "Bond": "#3FD69A",
    "Vitality": "#C6F26B",
    "Momentum": "#5CC8FF",
    "IntentAttack": "#FF6B4A",
    "IntentWard": "#5EC8F0",
    "IntentHeal": "#7BE38F",
    "IntentHex": "#C77DFF",
    "Charging": "#FFB547",
    "Focused": "#E8C77A",
}

W = 7  # outline width (units): a touch bolder than the reference so it holds up at 17 px
THIN = 4.5  # secondary details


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


def seg(a, b):
    return f"M{f(a[0])} {f(a[1])} L{f(b[0])} {f(b[1])}"


# Layer helpers ----------------------------------------------------------------------------------------------------------

def shape(d, w=W, fill=0.22):
    return {"kind": "shape", "d": d, "w": w, "fill": fill}


def line(d, w=W, color="main", alpha=1.0):
    return {"kind": "line", "d": d, "w": w, "color": color, "alpha": alpha}


def solid(d, color="main", alpha=1.0):
    return {"kind": "solid", "d": d, "color": color, "alpha": alpha}


def cut(d, w):
    return {"kind": "cut", "d": d, "w": w}


# Glyphs -------------------------------------------------------------------------------------------------------------

SHIELD = "M100 52 C111 59 125 63 140 64 C140 101 128 127 100 148 C72 127 60 101 60 64 C75 63 89 59 100 52 Z"


def glyph_Shield():
    # A ward: a shield with a plus.
    return [shape(SHIELD, fill=0.2), line("M100 78 V116 M81 97 H119")]


def glyph_Guarded():
    # A boss's guard stance (takes less damage): a grey shield with a check.
    return [shape(SHIELD, fill=0.16), line("M82 98 L95 111 L119 85")]


def glyph_Vulnerable():
    # Laid open (takes more damage): a shield cracked by a bolt.
    return [shape(SHIELD, fill=0.2), line("M108 70 L89 99 H111 L92 128")]


def glyph_Burn():
    # A flame with a second lick at its side.
    flame = ("M102 52 C106 68 122 78 131 94 C140 110 136 132 122 142 C114 147 107 148 100 148 "
             "C84 148 70 140 65 126 C60 112 65 98 75 86 C76 98 81 106 89 109 C85 90 89 72 102 52 Z")
    return [shape(flame, fill=0.38)]


def glyph_Freeze():
    # A snowflake: six spokes, a V near each tip.
    spokes = []
    branches = []
    for k in range(6):
        a = math.radians(-90 + 60 * k)
        ux, uy = math.cos(a), math.sin(a)
        spokes.append(seg((100, 100), (100 + 47 * ux, 100 + 47 * uy)))
        bx, by = 100 + 29 * ux, 100 + 29 * uy
        for side in (-1, 1):
            b = a + side * math.radians(45)
            branches.append(seg((bx, by), (bx + 14 * math.cos(b), by + 14 * math.sin(b))))
    return [line(" ".join(spokes)), line(" ".join(branches), w=6)]


def glyph_Regen():
    # Healing over time: a heart with a pulse across it.
    heart = ("M100 142 C72 122 56 105 56 86 C56 70 67 60 81 60 C90 60 96 65 100 72 "
             "C104 65 110 60 119 60 C133 60 144 70 144 86 C144 105 128 122 100 142 Z")
    pulse = poly([(58, 100), (80, 100), (87, 88), (98, 116), (107, 92), (113, 100), (142, 100)], closed=False)
    return [shape(heart, fill=0.24), line(pulse)]


def sword(base, tip):
    # An outlined sword from its pommel (base) to its tip.
    bx, by = base
    tx, ty = tip
    L = math.hypot(tx - bx, ty - by)
    ux, uy = (tx - bx) / L, (ty - by) / L
    nx, ny = -uy, ux

    def at(s, w):
        return (bx + ux * s + nx * w, by + uy * s + ny * w)

    guard = 0.27 * L
    blade = [at(guard + 3, 7), at(L - 13, 7), at(L, 0), at(L - 13, -7), at(guard + 3, -7)]
    return [
        shape(poly(blade), w=6.5, fill=0.24),
        line(seg(at(guard, 15), at(guard, -15))),
        line(seg(at(5, 0), at(guard - 3, 0))),
    ]


def glyph_Charm():
    # Power (a damage boost): two crossed swords, tips up.
    return sword((140, 146), (62, 56)) + sword((60, 146), (138, 56))


def glyph_Weakness():
    # Weakened (deals less damage): a down arrow in a ring.
    return [shape(circle(100, 100, 41), fill=0.18), line("M100 76 V122 M82 106 L100 124 L118 106")]


def glyph_Hasted():
    # Haste (turn order, not damage): gusts of wind, the outer two curling.
    return [
        line("M56 76 H118 C130 76 137 68 133 60 C129 53 119 55 119 62"),
        line("M48 100 H140"),
        line("M60 124 H120 C132 124 139 132 135 140 C131 147 121 145 121 138"),
    ]


def glyph_Delayed():
    # Slowed (turn order, not damage): an hourglass, the sand still mostly on top.
    glass = "M74 58 C74 84 94 92 94 100 C94 108 74 116 74 142 H126 C126 116 106 108 106 100 C106 92 126 84 126 58 Z"
    return [
        shape(glass, fill=0.12),
        solid("M84 68 H116 C114 79 106 86 100 90 C94 86 86 79 84 68 Z", alpha=0.55),
        solid("M88 138 C90 129 96 124 100 120 C104 124 110 129 112 138 Z", alpha=0.35),
        line("M64 56 H136 M64 144 H136"),
    ]


def glyph_Mark():
    # Marked / trap (takes more damage): a crosshair.
    return [
        shape(circle(100, 100, 31), fill=0.14),
        line(circle(100, 100, 9)),
        line("M100 50 V80 M100 120 V150 M50 100 H80 M120 100 H150"),
    ]


def glyph_Reflect():
    # Mirror: a crystal diamond, crossed.
    return [shape(poly([(100, 52), (140, 100), (100, 148), (60, 100)]), fill=0.15), line("M100 52 V148 M60 100 H140")]


def glyph_Storm():
    # A boss's storm: a lightning bolt.
    return [shape("M112 52 L70 106 H98 L88 148 L130 92 H102 L112 52 Z", fill=0.34)]


def glyph_Interrupt():
    # Stunned: a dizzy spiral, stars reeling round it.
    pts = []
    turns = 1.45
    for i in range(80):
        t = i / 79
        a = math.radians(-90 + 360 * turns * t)
        r = 4 + 34 * t
        pts.append((100 + r * math.cos(a), 106 + r * math.sin(a)))
    return [
        line(poly(pts, closed=False)),
        solid(star4(64, 62, 12, 3.5)),
        solid(star4(138, 60, 8, 2.5), alpha=0.8),
    ]


def glyph_Taunt():
    # Taunting (enemies must aim at it): a war cry, sound waves either side.
    return [
        shape("M93 56 H107 L104 114 H96 Z", fill=0.3),
        solid(circle(100, 134, 7)),
        line(arc(100, 96, 30, 140, 220, 24) + " " + arc(100, 96, 30, -40, 40, 24)),
        line(arc(100, 96, 45, 145, 215, 24) + " " + arc(100, 96, 45, -35, 35, 24), alpha=0.6),
    ]


def glyph_Evade():
    # Veiled (the next spell misses): a wind-borne feather.
    vane = "M138 52 C142 82 128 110 102 126 C93 131 83 134 72 140 C78 122 86 106 97 92 C108 77 121 63 138 52 Z"
    return [
        shape(vane, fill=0.2),
        line("M60 150 C84 124 110 90 138 52"),
        line("M118 82 L131 86 M106 100 L122 105 M94 116 L108 121", w=THIN, alpha=0.7),
    ]


def glyph_Deflect():
    # Deflecting (the next spell hits another enemy): a spell glancing off a curved blade.
    return [
        shape("M118 52 C146 74 146 126 118 148 C128 126 128 74 118 52 Z", fill=0.26),
        line("M50 130 L110 100 L70 64"),
        line("M70 64 L86 64 M70 64 L72 80"),
    ]


def glyph_Bond():
    # Life Bond: two linked rings, a leaf above.
    # Ring b lies over ring a at the top crossing; ring a passes back over b at the bottom one, so they read linked.
    a = (84, 106)
    b = (116, 94)
    r = 26
    return [
        line(circle(*a, r)),
        line(circle(*b, r)),
        # the gap in ring b where ring a passes over it (around 28 degrees on ring a); ring a's redrawn arc runs a
        # little past the gap so no seam shows
        cut(arc(*a, r, 10, 46, 12), w=W + 6),
        line(arc(*a, r, 0, 56, 16)),
        shape("M124 70 C124 57 133 50 146 50 C146 63 137 70 124 70 Z", w=6, fill=0.3),
    ]


def glyph_Vitality():
    # Vitality (Verdant charges): a sprout rising from the soil.
    return [
        line("M100 144 C100 128 100 112 100 96"),
        shape("M100 106 C86 106 68 98 62 76 C81 74 96 84 100 106 Z", w=6.5, fill=0.24),
        shape("M100 94 C108 72 123 60 144 60 C142 81 125 96 100 96 Z", w=6.5, fill=0.24),
        line("M72 146 C87 139 113 139 128 146", alpha=0.7),
    ]


def glyph_Focused():
    # Focused (P16/P17, Steady Roots): a gold focus sight. Two rings, four cross arms reaching past the outer ring,
    # and a four-pointed star of focus at the centre (after the user's reference, 2026-12-14).
    star = poly([(100, 72), (108, 92), (128, 100), (108, 108), (100, 128), (92, 108), (72, 100), (92, 92)])
    return [
        line(circle(100, 100, 42)),
        line(circle(100, 100, 30), w=THIN),
        line("M100 46 L100 68 M100 132 L100 154 M46 100 L68 100 M132 100 L154 100"),
        solid(star, color="light"),
        solid(circle(100, 100, 5), color="white", alpha=0.8),
    ]


def glyph_Momentum():
    # Momentum (Zephyr charges): a three-armed whirl of wind round a calm eye.
    layers = []
    for k in range(3):
        pts = []
        for i in range(30):
            t = i / 29
            a = math.radians(120 * k - 90 + 140 * t)
            r = 13 + 33 * t
            pts.append((100 + r * math.cos(a), 100 + r * math.sin(a)))
        layers.append(line(poly(pts, closed=False)))
    layers.append(solid(circle(100, 100, 6)))
    return layers


# Enemy intents (A batch 7): what an enemy will do this round, on its telegraph chip.

def glyph_IntentAttack():
    # Attack: a sword driving down, sparks where it strikes.
    return sword((100, 44), (100, 130)) + [line("M84 138 L75 148 M100 141 V153 M116 138 L125 148", w=6)]


def glyph_IntentWard():
    # Ward (a shield or other help for its side): a barrier dome over the ground, a glint on it.
    dome = arc(100, 126, 44, 180, 360, 40) + " Z"
    return [
        shape(dome, fill=0.18),
        line(arc(100, 126, 27, 200, 340, 24), alpha=0.6),
        line("M50 130 H150"),
        solid(star4(124, 86, 10, 3)),
    ]


def glyph_IntentHeal():
    # Heal: a plus cross, a sparkle beside it.
    cross = [(88, 58), (112, 58), (112, 88), (142, 88), (142, 112), (112, 112), (112, 142), (88, 142), (88, 112),
             (58, 112), (58, 88), (88, 88)]
    return [shape(poly(cross), fill=0.24), solid(star4(136, 62, 11, 3.5))]


def glyph_IntentHex():
    # Hex (hurts and curses): a downturned rune triangle with an eye.
    return [
        shape(poly([(56, 60), (144, 60), (100, 144)]), fill=0.16),
        line("M78 88 Q100 72 122 88 Q100 104 78 88 Z", w=6),
        solid(circle(100, 88, 6)),
    ]


def glyph_Charging():
    # Charging (a charged attack winding up): power drawn in from all round into a bright core.
    layers = [solid(circle(100, 100, 10)), line(circle(100, 100, 19), w=5, alpha=0.7)]
    arrows = []
    for k in range(4):
        a = math.radians(45 + 90 * k)
        ux, uy = math.cos(a), math.sin(a)
        start = (100 + 50 * ux, 100 + 50 * uy)
        end = (100 + 29 * ux, 100 + 29 * uy)
        arrows.append(seg(start, end))
        for side in (-1, 1):
            b = a + side * math.radians(40)
            arrows.append(seg(end, (end[0] + 11 * math.cos(b), end[1] + 11 * math.sin(b))))
    layers.append(line(" ".join(arrows)))
    return layers


GLYPHS = {name: globals()["glyph_" + name] for name in ORDER + ORDER2}
