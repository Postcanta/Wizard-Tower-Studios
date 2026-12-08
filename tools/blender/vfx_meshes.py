# Builds Arcane Academy's shared spell-effect meshes (A: VFX overhaul) in Blender, saves the editable source
# (art/vfx/ArcaneVfx.blend) and the upload file (art/vfx/ArcaneVfx.glb). Owner: A.
# Run inside Blender: exec(open(r"<repo>/tools/blender/vfx_meshes.py").read()), with REPO set to the repo path.
# Code sizes every mesh at run time (VfxKit.mesh), so only proportions matter here. Axes (glTF/Roblox): +Y in
# Blender is forward (Roblox -Z, a CFrame's LookVector) and +Z is up. Every mesh is white: Roblox tints it.
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix

REPO = globals().get("REPO") or os.getcwd()
OUT = os.path.join(REPO, "art", "vfx")
SCENE = "ArcaneVfx"


def ring(bm, major=1.0, minor=0.05, seg=48, sides=8):
    # Shockwave ring, flat on the ground (Roblox XZ).
    rows = []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        row = []
        for j in range(sides):
            b = 2 * math.pi * j / sides
            r = major + minor * math.cos(b)
            row.append(bm.verts.new((r * math.cos(a), r * math.sin(a), minor * 0.6 * math.sin(b))))
        rows.append(row)
    for i in range(seg):
        for j in range(sides):
            a, b = rows[i], rows[(i + 1) % seg]
            bm.faces.new((a[j], b[j], b[(j + 1) % sides], a[(j + 1) % sides]))


def slash(bm, radius=2.0, width=0.6, thick=0.08, arc=160, n=28):
    # Crescent blade, convex edge forward (+Y), lens-shaped cross-section, both ends tapering to points.
    quads = []
    for i in range(n + 1):
        t = i / n
        a = math.radians(-arc / 2 + arc * t)
        w = width * math.sin(math.pi * t) ** 0.8 + 0.01
        h = thick * math.sin(math.pi * t)
        outer = radius
        inner = radius - w
        mid = radius - w * 0.35
        s, c = math.sin(a), math.cos(a)
        quads.append(
            (
                bm.verts.new((outer * s, outer * c, 0)),
                bm.verts.new((mid * s, mid * c, h)),
                bm.verts.new((inner * s, inner * c, 0)),
                bm.verts.new((mid * s, mid * c, -h)),
            )
        )
    for i in range(n):
        a, b = quads[i], quads[i + 1]
        for k in range(4):
            bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))


def crystal(bm, origin, direction, radius, body, tip, back, sides=6, jitter=0.12, rng=None):
    # A faceted ice crystal along `direction`: pointed tip, prism body, short pointed back.
    from mathutils import Vector

    rng = rng or random.Random(7)
    d = Vector(direction).normalized()
    side = d.orthogonal().normalized()
    up = d.cross(side).normalized()
    o = Vector(origin)
    rings = []
    for along, scale in ((back, 1.0), (back + body, 0.92)):
        row = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            r = radius * scale * (1 + rng.uniform(-jitter, jitter))
            row.append(bm.verts.new(o + d * along + (side * math.cos(a) + up * math.sin(a)) * r))
        rings.append(row)
    back_v = bm.verts.new(o)
    tip_v = bm.verts.new(o + d * (back + body + tip))
    for k in range(sides):
        k2 = (k + 1) % sides
        bm.faces.new((rings[0][k], rings[1][k], rings[1][k2], rings[0][k2]))
        bm.faces.new((rings[1][k], tip_v, rings[1][k2]))
        bm.faces.new((rings[0][k2], back_v, rings[0][k]))


def lance(bm):
    # Frost Lance: a long main crystal with three short crystals splaying from its tail.
    rng = random.Random(11)
    crystal(bm, (0, -1.6, 0), (0, 1, 0), 0.22, 2.3, 1.1, 0.35, rng=rng)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.4
        direction = (0.45 * math.cos(a), -1, 0.45 * math.sin(a))
        crystal(bm, (0, -1.2, 0), direction, 0.09, 0.45, 0.35, 0.08, rng=rng)


def shard(bm):
    crystal(bm, (0, -0.5, 0), (0, 1, 0), 0.16, 0.6, 0.4, 0.12, jitter=0.2, rng=random.Random(3))


def petal(bm, length=1.0, width=0.46, rows=10, cols=7):
    # One cupped petal, base at the origin, reaching forward (+Y) and curling up (+Z). Solidified on export.
    grid = []
    for i in range(rows + 1):
        u = i / rows
        half = width * 0.5 * math.sin(math.pi * min(1.0, u * 1.08) ** 0.75) + 0.005
        row = []
        for j in range(cols + 1):
            v = j / cols * 2 - 1
            x = v * half
            z = 0.28 * u * u + 0.12 * (v * v) * math.sin(math.pi * u)
            y = length * u - 0.06 * (v * v) * u
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))


def flame(bm, height=1.6, sides=8, rings=12):
    # A licking flame tongue rising along +Z, base at the origin, curling as it climbs.
    rows = []
    for i in range(rings):
        h = i / (rings - 1)
        r = 0.34 * math.sin(math.pi * (0.18 + 0.82 * h)) ** 0.9 * (1 - h) ** 0.35
        cx = 0.16 * math.sin(h * 3.0)
        cy = 0.08 * math.sin(h * 5.0)
        twist = h * 1.4
        row = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + twist
            row.append(bm.verts.new((cx + r * math.cos(a), cy + r * 0.8 * math.sin(a), h * height)))
        rows.append(row)
    top = bm.verts.new((0.16 * math.sin(3.0), 0.08 * math.sin(5.0), height * 1.04))
    bottom = bm.verts.new((0, 0, -0.02))
    for i in range(rings - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rows[i][k], rows[i][k2], rows[i + 1][k2], rows[i + 1][k]))
    for k in range(sides):
        k2 = (k + 1) % sides
        bm.faces.new((rows[-1][k], rows[-1][k2], top))
        bm.faces.new((rows[0][k2], rows[0][k], bottom))


BUILDERS = {
    "VfxRing": (ring, True),
    "VfxSlash": (slash, True),
    "VfxShard": (shard, False),
    "VfxLance": (lance, False),
    "VfxPetal": (petal, True),
    "VfxFlame": (flame, True),
}


def build():
    old = bpy.data.scenes.get(SCENE)
    if old:
        for ob in list(old.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.scenes.remove(old)
    scene = bpy.data.scenes.new(SCENE)
    white = bpy.data.materials.get("VfxWhite") or bpy.data.materials.new("VfxWhite")
    white.use_nodes = True
    bsdf = next(n for n in white.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs[0].default_value = (1, 1, 1, 1)
    made = []
    for x, (name, (builder, smooth)) in enumerate(BUILDERS.items()):
        mesh = bpy.data.meshes.get(name) or bpy.data.meshes.new(name)
        bm = bmesh.new()
        builder(bm)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        for poly in mesh.polygons:
            poly.use_smooth = smooth
        mesh.materials.clear()
        mesh.materials.append(white)
        ob = bpy.data.objects.new(name, mesh)
        ob.location = (x * 3.0, 0, 0)
        if name == "VfxPetal":
            mod = ob.modifiers.new("Solidify", "SOLIDIFY")
            mod.thickness = 0.03
            mod.offset = 0
        scene.collection.objects.link(ob)
        made.append(ob)
    return scene, made


def export(scene, made):
    os.makedirs(OUT, exist_ok=True)
    window = bpy.context.window
    previous = window.scene
    window.scene = scene
    # Roblox's importer turns mesh data half a turn about the up axis (it keeps the look by turning the part,
    # which code overrides), so the file carries the opposite turn and the meshes arrive facing as authored.
    turn = Matrix.Rotation(math.pi, 4, "Z")
    for ob in made:
        ob.data.transform(turn)
    try:
        for ob in scene.objects:
            ob.select_set(ob in made)
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(OUT, "ArcaneVfx.glb"),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
        )
    finally:
        for ob in made:
            ob.data.transform(turn.inverted())
        window.scene = previous
    bpy.data.libraries.write(os.path.join(OUT, "ArcaneVfx.blend"), {scene}, fake_user=True)


def report(made):
    import bpy as _b

    deps = _b.context.evaluated_depsgraph_get()
    out = []
    for ob in made:
        ev = ob.evaluated_get(deps)
        m = ev.to_mesh()
        tris = sum(len(p.vertices) - 2 for p in m.polygons)
        xs = [v.co.x for v in m.vertices]
        ys = [v.co.y for v in m.vertices]
        zs = [v.co.z for v in m.vertices]
        out.append(
            "%s tris=%d size=(%.2f, %.2f, %.2f)"
            % (ob.name, tris, max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        )
        ev.to_mesh_clear()
    return out


SCENE_OBJ, MADE = build()
export(SCENE_OBJ, MADE)
print("\n".join(report(MADE)))
