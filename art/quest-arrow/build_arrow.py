# P10l: the quest navigation arrow (original Arcane Academy art).
# Run headless:  blender -b --factory-startup -P art/quest-arrow/build_arrow.py -- <out_dir>
# Writes QuestArrow.glb (two meshes: Body, gold; Glow, the inlay and tail gem) and preview.png.
# The arrow points along Blender +Y, flat in XY, so in Roblox (glTF: Y up, -Z forward) it points along -Z, as
# src/client/Presentation/QuestArrow.luau expects. QuestArrow scales it to 2.6 studs long.
import math
import os
import sys

import bmesh
import bpy

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.dirname(os.path.abspath(__file__))
os.makedirs(out, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

THICK = 0.18  # head thickness
RIDGE = 0.06  # how far the beveled center rises above the edges
TAIL_Y = -1.08  # center of the arcane ring at the tail


def material(name, color, metallic, roughness, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    return m


GOLD = material("Gold", (0.83, 0.58, 0.18), 1.0, 0.28)
GLOW = material("Glow", (1.0, 0.82, 0.45), 0.0, 0.4, emission=(1.0, 0.72, 0.3))


def outline():
    """The arrowhead's outline, tip first, going round clockwise: swept barbs and a short shaft."""
    right = [
        (0.0, 1.35),  # tip
        (0.36, 0.84),
        (0.9, 0.02),  # barb point
        (0.76, -0.24),  # barb's swept back edge
        (0.38, 0.04),  # notch
        (0.15, -0.06),  # shaft
        (0.15, -0.70),
        (0.24, -0.79),  # flare into the ring
    ]
    left = [(-x, y) for (x, y) in reversed(right[1:])]
    return right + left


def object_from(bm, name, mat):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def plate(points, z0, z1, inset=None, rise=0.0):
    """A flat plate from an outline, from z0 to z1; optionally a raised, inset center on top and bottom."""
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, z0)) for (x, y) in points]
    face = bm.faces.new(verts)
    bmesh.ops.recalc_face_normals(bm, faces=[face])
    if face.normal.z > 0:
        face.normal_flip()
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    top = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, vec=(0, 0, z1 - z0), verts=top)
    if inset:
        for f in list(bm.faces):
            if abs(f.normal.z) > 0.9:
                bmesh.ops.inset_region(bm, faces=[f], thickness=inset, depth=0)
                d = rise if f.calc_center_median().z > 0 else -rise  # raise the top's center, lower the bottom's
                bmesh.ops.translate(bm, vec=(0, 0, d), verts=list(f.verts))
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    return bm


# Body: the beveled head and shaft.
head = object_from(plate(outline(), -THICK / 2, THICK / 2, inset=0.11, rise=RIDGE), "Head", GOLD)
bev = head.modifiers.new("Bevel", "BEVEL")
bev.width = 0.035
bev.segments = 3
bev.limit_method = "ANGLE"
bev.angle_limit = math.radians(35)

# The arcane ring at the tail, with four small points (the compass of the academy's seal).
bpy.ops.mesh.primitive_torus_add(major_radius=0.3, minor_radius=0.055, major_segments=40, minor_segments=10, location=(0, TAIL_Y, 0))
ring = bpy.context.active_object
ring.name = "Ring"
ring.data.materials.append(GOLD)
spikes = []
for i in range(4):
    a = math.radians(45 + 90 * i)
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.06, depth=0.18, location=(math.cos(a) * 0.4, TAIL_Y + math.sin(a) * 0.4, 0))
    s = bpy.context.active_object
    s.rotation_euler = (0, math.radians(90), a)  # lying flat, pointing out
    s.data.materials.append(GOLD)
    spikes.append(s)

# Glow: a thin inlay on the head's raised center, and a gem in the ring.
inner = [(x * 0.42, (y - 0.5) * 0.42 + 0.62) for (x, y) in outline()[:5]]
inner = inner + [(-x, y) for (x, y) in reversed(inner[1:])]
inlay = object_from(plate(inner, THICK / 2 + RIDGE - 0.012, THICK / 2 + RIDGE + 0.018), "Inlay", GLOW)
bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.17, depth=0.14, location=(0, TAIL_Y, 0.07))
gemTop = bpy.context.active_object
bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.17, depth=0.14, location=(0, TAIL_Y, -0.07), rotation=(math.pi, 0, 0))
gemBottom = bpy.context.active_object
for g in (gemTop, gemBottom):
    g.data.materials.append(GLOW)


def join(objs, name):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    o.data.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(28))
    return o


body = join([head, ring] + spikes, "Body")
glow = join([inlay, gemTop, gemBottom], "Glow")

# Center the whole arrow on the origin (QuestArrow pivots on the model's center).
lo = [min(min((o.matrix_world @ v.co)[i] for v in o.data.vertices) for o in (body, glow)) for i in range(3)]
hi = [max(max((o.matrix_world @ v.co)[i] for v in o.data.vertices) for o in (body, glow)) for i in range(3)]
center = [(lo[i] + hi[i]) / 2 for i in range(3)]
for o in (body, glow):
    o.data.transform(__import__("mathutils").Matrix.Translation([-c for c in center]))
print("arrow size", [round(hi[i] - lo[i], 3) for i in range(3)], "tris", sum(len(o.data.polygons) for o in (body, glow)))

# Export (selected only: the two meshes).
for o in bpy.context.selected_objects:
    o.select_set(False)
body.select_set(True)
glow.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "QuestArrow.glb"), export_format="GLB", use_selection=True, export_apply=True)

# Preview: a three-quarter view from behind and above, as the player's camera sees it.
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.035, 0.04, 0.06, 1)
bg.inputs["Strength"].default_value = 1.0
bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -0.9))
floor = bpy.context.active_object
floor.data.materials.append(material("Floor", (0.16, 0.15, 0.17), 0.0, 0.6))
for loc, energy in (((2.5, -2.5, 4), 600), ((-3, 1, 2.5), 250)):
    bpy.ops.object.light_add(type="AREA", location=loc)
    light = bpy.context.active_object
    light.data.energy = energy
    light.data.size = 3
    light.rotation_euler = (math.radians(45), 0, math.atan2(loc[0], -loc[1]))
bpy.ops.object.light_add(type="POINT", location=(0, 0.2, 0.3))
bpy.context.active_object.data.energy = 30
bpy.context.active_object.data.color = (1.0, 0.75, 0.35)
bpy.ops.object.camera_add(location=(2.4, -3.6, 2.6))
cam = bpy.context.active_object
direction = __import__("mathutils").Vector((0, 0.1, 0)) - cam.location
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 50
scene.camera = cam
try:
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.device = "CPU"
except TypeError:
    pass
scene.render.resolution_x = 900
scene.render.resolution_y = 600
scene.render.filepath = os.path.join(out, "preview.png")
bpy.ops.render.render(write_still=True)
print("wrote", out)
