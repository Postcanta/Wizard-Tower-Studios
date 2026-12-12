"""Builds the Arcane Academy dueling circle art (P10h) in Blender and renders it to transparent textures.

The circle is our own design: an eight-pointed star in concentric gold and violet rings, an arcane script of our own
(RUNES below) and eight combatant seals. Everything is real Blender geometry (meshes and curves with emission
materials) rendered from straight above with an orthographic camera and a transparent background.

Writes, into the output folder (default: this folder):
  DuelCircleBase.png   1024 x 1024, one quarter of the floor (the circle's center at the bottom-left corner). The game
                       shows it four times, turned 0/90/180/270 degrees, so the floor is drawn at twice the detail.
  DuelCircleRunes.png  1024 x 1024, the whole outer rune band (violet band, gold runes). The game turns it slowly.
  DuelSeals.png        1024 x 1024 sheet of four 512 px cells, white and grey so the game tints them:
                       top-left player seal ring, top-right enemy seal ring (thorned), bottom-left seal star,
                       bottom-right seal glow.

Sizes are in studs and must match DuelCircle.luau (src/shared/Art): the floor art covers a square of 2 * BASE_HALF
studs, a seal cell 2 * SEAL_HALF studs. SEAL_RING must match ArenaLayout.SealRingRadius.

Run:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
      --python art/arena/duel-circle/build_circle.py [-- <output folder>]
"""

import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else HERE

# The floor is drawn for seals 15 studs out and scaled to the real ring; the seals keep their own size.
SEAL_RING = 16.0  # studs from the center to each seal (ArenaLayout.SealRingRadius)
FLOOR_SCALE = SEAL_RING / 15.0
BASE_HALF = 21.75 * FLOOR_SCALE  # studs from the circle's center to the edge of the floor art (DuelCircle.ArtHalf)
SEAL_HALF = 3.4  # studs from a seal's center to the edge of its cell (DuelCircle.SealHalf)
DRAWN_RING = 15.0  # the seal ring as the floor is drawn, before FLOOR_SCALE
SEAL_ANGLES = [22.5 + 45 * k for k in range(8)]  # where the seals sit, degrees (the floor leaves them clear)
SIZE = 1024

TAU = math.pi * 2


# Colors ----------------------------------------------------------------------------------------------------------
def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(hexcode):
    return tuple(_lin(int(hexcode[i : i + 2], 16) / 255) for i in (1, 3, 5))


GOLD_HI = "#FFE3A0"
GOLD = "#E9BA4C"
GOLD_LO = "#A9782A"
VIOLET = "#8E5CF7"
VIOLET_HI = "#BC9BFF"
BAND = "#21143F"
WHITE = "#FFFFFF"


# Scene -----------------------------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 48
scene.cycles.use_denoising = False
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.resolution_x = SIZE
scene.render.resolution_y = SIZE
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"

collections = {}
for name in ("base", "runes", "seals"):
    col = bpy.data.collections.new(name)
    scene.collection.children.link(col)
    collections[name] = col
current = collections["base"]

_materials = {}


def flat(hexcode, alpha=1.0):
    """Emission (unlit) material in this color, mixed with transparency so the PNG keeps the alpha."""
    key = (hexcode, round(alpha, 3))
    if key in _materials:
        return _materials[key]
    mat = bpy.data.materials.new(f"flat {hexcode} {alpha:.2f}")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (*rgb(hexcode), 1)
    emit.inputs["Strength"].default_value = 1.0
    clear = nodes.new("ShaderNodeBsdfTransparent")
    mix = nodes.new("ShaderNodeMixShader")
    mix.inputs["Fac"].default_value = alpha
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(emit.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], out.inputs["Surface"])
    _materials[key] = mat
    return mat


def radial(name, hexcode, radius, stops):
    """Emission whose alpha follows `stops` [(distance from the object's origin in studs, alpha), ...]."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    coords = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1 / radius, 1 / radius, 1 / radius)
    grad = nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "SPHERICAL"  # 1 at the origin, 0 at `radius`
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "EASE"
    elements = ramp.color_ramp.elements
    ordered = sorted(((1 - d / radius), a) for d, a in stops)
    while len(elements) < len(ordered):
        elements.new(0.5)
    for element, (pos, a) in zip(elements, ordered):
        element.position = max(0.0, min(1.0, pos))
        element.color = (1, 1, 1, a)
    emit = nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = (*rgb(hexcode), 1)
    clear = nodes.new("ShaderNodeBsdfTransparent")
    mix = nodes.new("ShaderNodeMixShader")
    links.new(coords.outputs["Object"], mapping.inputs["Vector"])
    links.new(mapping.outputs[0], grad.inputs["Vector"])
    links.new(grad.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Alpha"], mix.inputs["Fac"])
    links.new(clear.outputs[0], mix.inputs[1])
    links.new(emit.outputs[0], mix.inputs[2])
    links.new(mix.outputs[0], out.inputs["Surface"])
    return mat


# Geometry --------------------------------------------------------------------------------------------------------
def _link(obj):
    current.objects.link(obj)
    return obj


def mesh(name, verts, faces, mat, z, origin=(0.0, 0.0)):
    me = bpy.data.meshes.new(name)
    ox, oy = origin
    me.from_pydata([(x - ox, y - oy, 0.0) for x, y in verts], [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    obj.location = (ox, oy, z)
    obj.data.materials.append(mat)
    return _link(obj)


def annulus(r, width, mat, z, a0=0.0, a1=TAU, center=(0.0, 0.0)):
    """A ring (or an arc of one when a0..a1 is not the whole turn) of this width."""
    cx, cy = center
    full = abs(a1 - a0 - TAU) < 1e-9
    n = max(48, int(abs(a1 - a0) * r * 10))
    steps = n if full else n + 1
    verts = []
    for i in range(steps):
        a = a0 + (a1 - a0) * i / n
        for rr in (r - width / 2, r + width / 2):
            verts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    faces = []
    for i in range(n):
        j = (i + 1) % steps
        faces.append((2 * i, 2 * j, 2 * j + 1, 2 * i + 1))
    return mesh("ring", verts, faces, mat, z, origin=center)


def disc(r, mat, z, center=(0.0, 0.0)):
    cx, cy = center
    n = max(48, int(r * 24))
    verts = [(cx, cy)] + [(cx + r * math.cos(TAU * i / n), cy + r * math.sin(TAU * i / n)) for i in range(n)]
    faces = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]
    return mesh("disc", verts, faces, mat, z, origin=center)


def polygon(points, mat, z):
    return mesh("poly", points, [tuple(range(len(points)))], mat, z)


def line(points, width, mat, z, closed=False):
    """A stroke of this width through the points (a beveled curve seen from above)."""
    cu = bpy.data.curves.new("line", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = width / 2
    cu.bevel_resolution = 2
    cu.use_fill_caps = True
    spline = cu.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for i, (x, y) in enumerate(points):
        spline.points[i].co = (x, y, 0.0, 1.0)
    spline.use_cyclic_u = closed
    obj = bpy.data.objects.new("line", cu)
    obj.location = (0, 0, z)
    obj.data.materials.append(mat)
    return _link(obj)


def polar(r, degrees, center=(0.0, 0.0)):
    a = math.radians(degrees)
    return (center[0] + r * math.cos(a), center[1] + r * math.sin(a))


def arc_points(cx, cy, r, d0, d1, n=None):
    n = n or max(8, int(abs(d1 - d0) / 6))
    return [polar(r, d0 + (d1 - d0) * i / n, (cx, cy)) for i in range(n + 1)]


def diamond(r_in, r_out, width, degrees, light, dark, z, center=(0.0, 0.0)):
    """A faceted diamond pointing out from the center: the counter-clockwise half lighter, like a cut gem."""
    a = math.radians(degrees)
    ux, uy = math.cos(a), math.sin(a)
    tx, ty = -uy, ux
    mid = (r_in + r_out) / 2
    cx, cy = center[0] + ux * mid, center[1] + uy * mid
    inner = (center[0] + ux * r_in, center[1] + uy * r_in)
    outer = (center[0] + ux * r_out, center[1] + uy * r_out)
    left = (cx + tx * width / 2, cy + ty * width / 2)
    right = (cx - tx * width / 2, cy - ty * width / 2)
    polygon([inner, outer, left], flat(light), z)
    polygon([inner, right, outer], flat(dark), z)


def star(long_r, short_r, waist_r, light, dark, z, short_light=None, short_dark=None, center=(0.0, 0.0)):
    """Eight-pointed star: long points at 0/90/180/270 degrees, short ones between, each point cut in two facets."""
    for k in range(8):
        d = 45 * k
        tip_r = long_r if k % 2 == 0 else short_r
        tip = polar(tip_r, d, center)
        w_left = polar(waist_r, d + 22.5, center)
        w_right = polar(waist_r, d - 22.5, center)
        lt = light if k % 2 == 0 else (short_light or light)
        dk = dark if k % 2 == 0 else (short_dark or dark)
        z_k = z + (0.002 if k % 2 == 0 else 0.0)  # long points over short ones
        polygon([center, tip, w_left], flat(lt), z_k)
        polygon([center, w_right, tip], flat(dk), z_k)


# Our arcane script ------------------------------------------------------------------------------------------------
# Sixteen runes of our own, drawn in a box 1 wide and 1.4 tall (v up). Each is a list of strokes (lists of points).
def _circle(cx, cy, r):
    return arc_points(cx, cy, r, 0, 360, 24)


def _spiral():
    pts = []
    for i in range(40):
        t = i / 39
        a = math.radians(90 + 470 * t)
        r = 0.05 + 0.42 * t
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


RUNES = [
    [[(0, -0.7), (0, 0.25)], _circle(0, 0.45, 0.2), [(-0.25, -0.25), (0.25, -0.25)]],
    [[(-0.35, -0.7), (-0.35, 0.05)] + arc_points(0, 0.05, 0.35, 180, 0, 12) + [(0.35, -0.7)], _circle(0, -0.4, 0.07)],
    [[(0, -0.7), (0, 0.7)], [(-0.35, -0.1), (0, 0.5), (0.35, -0.1), (-0.35, -0.1)]],
    [_circle(0, 0, 0.3), [(0, -0.7), (0, -0.3)], [(0, 0.3), (0, 0.7)]],
    [[(-0.3, 0.7), (0.25, 0.2), (-0.25, -0.2), (0.3, -0.7)], _circle(0.32, 0.45, 0.07)],
    [[(0, 0.7), (0, -0.35)] + arc_points(0.25, -0.35, 0.25, 180, 360, 10), [(-0.3, 0.55), (0, 0.55)]],
    [[(0, 0.7), (0.3, 0.25), (0, -0.2), (-0.3, 0.25), (0, 0.7)], [(0, -0.2), (0, -0.7)]],
    [arc_points(0, 0, 0.45, 40, 320, 20), _circle(0, 0, 0.07)],
    [[(-0.15, 0.7), (-0.15, -0.7)], [(0.05, 0.55), (0.35, 0.35), (0.05, 0.15)], [(0.05, 0.0), (0.35, -0.2), (0.05, -0.4)]],
    [_spiral()],
    [[(0, 0.7), (0, -0.3)], _circle(0, -0.5, 0.17), [(-0.3, 0.15), (0.3, 0.45)]],
    [[(0, -0.35), (0, 0.7)], [(-0.3, 0.4), (0, 0.7), (0.3, 0.4)], _circle(0, -0.52, 0.17)],
    [arc_points(0, -0.45, 0.6, 48, 132, 10), arc_points(0, 0.45, 0.6, 228, 312, 10), _circle(0, 0, 0.07)],
    [[(0, 0.7), (0, -0.7)], [(0, 0.45), (0.3, 0.62)], [(0, 0.05), (-0.3, 0.22)], [(0, -0.35), (0.3, -0.18)]],
    [_circle(0, 0, 0.32), [(-0.5, 0), (0.5, 0)]],
    [[(-0.3, 0.6), (0.3, 0.6), (-0.3, -0.6), (0.3, -0.6), (-0.3, 0.6)]],
]


def rune(index, r_mid, degrees, height, width, mat, z, center=(0.0, 0.0)):
    """Rune `index` standing on the ring of radius r_mid at this angle, its top toward the outside."""
    a = math.radians(degrees)
    nx, ny = math.cos(a), math.sin(a)  # up (outward)
    tx, ty = ny, -nx  # right, seen from outside the ring
    s = height / 1.4
    for stroke in RUNES[index % len(RUNES)]:
        pts = [(center[0] + nx * r_mid + (tx * u + nx * v) * s, center[1] + ny * r_mid + (ty * u + ny * v) * s)
               for u, v in stroke]
        line(pts, width, mat, z)


def rune_ring(r_mid, count, height, width, mat, z, seed, center=(0.0, 0.0), gap_every=0, gap_mat=None):
    """`count` runes evenly round a ring, in a fixed pseudo-random order; a small diamond every `gap_every`."""
    state = seed
    for i in range(count):
        d = 90 - 360 * i / count
        if gap_every and i % gap_every == 0:
            diamond(r_mid - height * 0.3, r_mid + height * 0.3, height * 0.32, d, GOLD_HI, GOLD_LO, z, center)
            continue
        state = (state * 1103515245 + 12345) % 2**31
        rune(state >> 16, r_mid, d, height, width, mat, z, center)


# The floor ---------------------------------------------------------------------------------------------------------
def build_floor():
    global current
    current = collections["base"]
    gold, gold_hi, violet, violet_hi = flat(GOLD), flat(GOLD_HI), flat(VIOLET), flat(VIOLET_HI)

    # Inner field: a violet glow brightest just inside the gold ring, the "manifestation" area where spells meet.
    disc(10.4, radial("field", VIOLET, 10.4, [(0, 0.05), (6.5, 0.1), (9.4, 0.3), (10.0, 0.22), (10.4, 0.0)]), 0.0)
    # Arcane geometry under the star: an {8/3} star polygon and two crossed squares.
    octa = [polar(9.7, 22.5 + 45 * k) for k in range(8)]
    for k in range(8):
        line([octa[k], octa[(k + 3) % 8]], 0.07, flat(VIOLET_HI, 0.85), 0.01)
    for offset in (0, 45):
        line([polar(7.2, offset + 90 * k) for k in range(4)], 0.07, gold, 0.012, closed=True)
    annulus(3.3, 0.08, violet_hi, 0.014)
    annulus(5.8, 0.05, flat(VIOLET_HI, 0.7), 0.014)
    # The eight-pointed star.
    star(9.4, 5.6, 1.55, GOLD_HI, GOLD_LO, 0.03, short_light="#F2CE78", short_dark="#8F6524")
    disc(0.55, flat(GOLD_HI), 0.04)
    annulus(0.75, 0.08, flat(GOLD_LO), 0.041)

    # Ring around the field.
    annulus(10.0, 0.22, gold, 0.02)
    annulus(10.55, 0.08, violet_hi, 0.02)
    for k in range(32):  # a necklace of small gold beads
        d = 360 * k / 32
        diamond(11.2, 11.55, 0.16, d, GOLD, GOLD_LO, 0.02)

    # Spokes every 45 degrees, between the seals: gold on the axes, violet on the diagonals.
    for k in range(8):
        d = 45 * k
        start, end = polar(10.7, d), polar(18.6, d)
        line([start, end], 0.12 if k % 2 == 0 else 0.07, gold if k % 2 == 0 else violet_hi, 0.02)
        diamond(14.5, 15.5, 0.55, d, GOLD_HI, GOLD_LO, 0.03)  # a node where the spoke crosses the seal ring
    # The seal ring: short arcs between the seals only (each seal draws its own ring).
    clear = math.degrees(math.asin((SEAL_HALF + 0.25) / SEAL_RING))  # in the real ring, so after scaling too
    for k in range(8):
        d = 45 * k
        annulus(DRAWN_RING, 0.09, gold, 0.02, math.radians(d - (22.5 - clear)), math.radians(d + (22.5 - clear)))

    # Outer bands (the runes between 19 and 21 are their own texture, under this one).
    annulus(18.75, 0.08, violet_hi, 0.02)
    annulus(19.0, 0.14, gold, 0.02)
    annulus(21.05, 0.1, gold, 0.02)
    annulus(21.4, 0.24, gold, 0.02)
    for k in range(8):  # gems on the band: big on the axes, small on the diagonals
        if k % 2 == 0:
            diamond(18.55, 21.5, 1.25, 45 * k, GOLD_HI, GOLD_LO, 0.05)
            diamond(19.2, 20.85, 0.55, 45 * k, VIOLET_HI, VIOLET, 0.06)
        else:
            diamond(18.85, 21.2, 0.7, 45 * k, GOLD_HI, GOLD_LO, 0.05)


def build_runes():
    global current
    current = collections["runes"]
    annulus(20.0, 2.0, flat(BAND, 0.62), 0.0)
    rune_ring(20.0, 84, 1.3, 0.12, flat(GOLD), 0.01, seed=20261211, gap_every=7)


# The seals -----------------------------------------------------------------------------------------------------------
CELL = {"player": (-SEAL_HALF, SEAL_HALF), "enemy": (SEAL_HALF, SEAL_HALF), "core": (-SEAL_HALF, -SEAL_HALF),
        "glow": (SEAL_HALF, -SEAL_HALF)}


def build_seals():
    global current
    current = collections["seals"]
    white, soft, dim = flat(WHITE), flat("#D9D9D9"), flat("#B3B3B3")

    # Player seal ring: a bright rim, a band of small runes and an inner ring.
    c = CELL["player"]
    annulus(3.02, 0.2, white, 0.0, center=c)
    annulus(2.8, 0.05, soft, 0.0, center=c)
    rune_ring(2.5, 22, 0.36, 0.05, soft, 0.0, seed=7, center=c, gap_every=0)
    annulus(2.2, 0.06, white, 0.0, center=c)
    for k in range(8):
        disc(0.07, white, 0.0, center=polar(3.27, 45 * k, c))

    # Enemy seal ring: thorns outward, a jagged band and barbs inward, so it reads as hostile in any color.
    c = CELL["enemy"]
    annulus(2.95, 0.16, white, 0.0, center=c)
    for k in range(16):
        d = 360 * k / 16 + 11.25
        polygon([polar(2.88, d - 6.5, c), polar(3.38, d, c), polar(2.88, d + 6.5, c)], white, 0.001)
    zig = []
    for k in range(49):
        d = 90 + 360 * k / 48
        zig.append(polar(2.68 if k % 2 == 0 else 2.32, d, c))
    line(zig, 0.055, soft, 0.0)
    annulus(2.2, 0.06, white, 0.0, center=c)
    for k in range(4):
        d = 45 + 90 * k
        polygon([polar(2.17, d - 5, c), polar(1.85, d, c), polar(2.17, d + 5, c)], dim, 0.001)

    # Seal star (both sides use it): a faceted eight-pointed star in greys, so a tint keeps the cut.
    c = CELL["core"]
    star(1.95, 1.2, 0.42, WHITE, "#9E9E9E", 0.0, short_light="#E0E0E0", short_dark="#878787", center=c)
    annulus(0.3, 0.06, flat("#5C5C5C"), 0.01, center=c)
    annulus(1.45, 0.035, flat("#C8C8C8", 0.8), -0.01, center=c)

    # Glow: a soft halo on the rim and a faint fill, tinted and pulsed in the game.
    c = CELL["glow"]
    disc(SEAL_HALF - 0.02, radial("glow", WHITE, SEAL_HALF - 0.02,
                                  [(0, 0.16), (2.0, 0.2), (2.6, 0.45), (3.0, 0.9), (3.2, 0.35), (SEAL_HALF - 0.02, 0.0)]),
         0.0, center=c)


# Render ----------------------------------------------------------------------------------------------------------------
def camera(cx, cy, scale):
    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = scale
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = (cx, cy, 50)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def render(path, show):
    for name, col in collections.items():
        col.hide_render = name != show
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("wrote", path)


build_floor()
build_runes()
for name in ("base", "runes"):  # drawn for a 15-stud ring: scaled about the center to the real one
    for obj in collections[name].objects:
        obj.location = obj.location * FLOOR_SCALE
        obj.scale = obj.scale * FLOOR_SCALE
build_seals()
os.makedirs(OUT, exist_ok=True)
camera(BASE_HALF / 2, BASE_HALF / 2, BASE_HALF)
render(os.path.join(OUT, "DuelCircleBase.png"), "base")
camera(0, 0, BASE_HALF * 2)
render(os.path.join(OUT, "DuelCircleRunes.png"), "runes")
camera(0, 0, SEAL_HALF * 4)
render(os.path.join(OUT, "DuelSeals.png"), "seals")
