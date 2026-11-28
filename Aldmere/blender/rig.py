# Builds the Aldmere R6 combat rig in Blender (scene "AldmereAnims").
# All authoring math is done in ROBLOX coordinates (+X right, +Y up, -Z forward) and converted
# with A: roblox (x, y, z) -> blender (-x, z, y). A is its own inverse and a proper rotation.
import bpy
from mathutils import Matrix, Vector

A3 = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
A4 = A3.to_4x4()


def b(v):
    """roblox point/vector -> blender"""
    return A3 @ Vector(v)


def to_blender(m4):
    return A4 @ m4 @ A4


def to_roblox(m4):
    return A4 @ m4 @ A4


# Joint pivots (roblox, HumanoidRootPart at origin). Part centres are the R6 defaults.
PARTS = {
    "Torso": ((0, 0, 0), (2, 2, 1), (0.64, 0.58, 0.50)),
    "Head": ((0, 1.5, 0), (1.2, 1.2, 1.2), (0.96, 0.80, 0.62)),
    "RightArm": ((1.5, 0, 0), (1, 2, 1), (0.96, 0.80, 0.62)),
    "LeftArm": ((-1.5, 0, 0), (1, 2, 1), (0.96, 0.80, 0.62)),
    "RightLeg": ((0.5, -2, 0), (1, 2, 1), (0.30, 0.33, 0.40)),
    "LeftLeg": ((-0.5, -2, 0), (1, 2, 1), (0.30, 0.33, 0.40)),
}
# bone: (head, tail, parent, part it drives)
BONES = {
    "Root": ((0, -1, 0), (0, -0.4, 0), None),
    "Torso": ((0, -1, 0), (0, 1, 0), "Root"),
    "Head": ((0, 1, 0), (0, 2, 0), "Torso"),
    "RightArm": ((1.25, 0.5, 0), (1.5, -1, 0), "Torso"),
    "LeftArm": ((-1.25, 0.5, 0), (-1.5, -1, 0), "Torso"),
    "RightLeg": ((0.5, -1, 0), (0.5, -3, 0), "Root"),
    "LeftLeg": ((-0.5, -1, 0), (-0.5, -3, 0), "Root"),
    "Weapon": ((1.5, -0.95, 0), (1.5, -0.95, -0.6), "RightArm"),
    "Shield": ((-1.85, -0.45, 0), (-2.4, -0.45, 0), "LeftArm"),
}
# Rest frames of the gear grips (roblox world space). Both are RIGID on the arm (no wrist motion):
# the weapon sticks forward out of the fist (grip +Y = arm -Z) with its edge in line with the forearm, so
# when the arm is raised the blade stands straight up and the edge faces the enemy; the shield is strapped to the outside
# of the forearm, its face (grip -Z) pointing out of the arm's outer side.
GRIP_REST = Matrix.Translation((1.5, -0.95, 0)) @ Matrix.Rotation(-1.5707963, 4, "X") @ Matrix.Rotation(1.5707963, 4, "Y")
SHIELD_REST = Matrix.Translation((-1.85, -0.45, 0)) @ Matrix.Rotation(1.5707963, 4, "Y")
# Bow in the LEFT fist (CombatService GEAR_REST.BowGrip): bow +Y = arm -Z (the limbs stand up when the arm points
# at the target), bow +Z = arm +Y (the string side faces back toward the archer). Rigid, like every grip.
BOW_REST = Matrix.Translation((-1.5, -0.95, 0)) @ Matrix.Rotation(-1.5707963, 4, "X")


def mat(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


def box(name, size, matrix_roblox, rgb, coll):
    me = bpy.data.meshes.new(name)
    sx, sy, sz = size
    hx, hy, hz = sx / 2, sy / 2, sz / 2
    verts = [b((x, y, z)) for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.materials.append(mat(name + "_m", rgb))
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    ob.matrix_world = to_blender(matrix_roblox)
    return ob


def parent_to_bone(ob, arm, bone):
    mw = ob.matrix_world.copy()
    ob.parent = arm
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = mw


def build():
    scene = bpy.data.scenes.get("AldmereAnims")
    if scene:
        for ob in list(scene.collection.all_objects):
            bpy.data.objects.remove(ob, do_unlink=True)
    else:
        scene = bpy.data.scenes.new("AldmereAnims")
    bpy.context.window.scene = scene
    scene.render.fps = 30
    coll = scene.collection

    arm_data = bpy.data.armatures.get("AldmereRig") or bpy.data.armatures.new("AldmereRig")
    rig = bpy.data.objects.new("AldmereRig", arm_data)
    coll.objects.link(rig)
    rig.show_in_front = True
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    for e in list(eb):
        eb.remove(e)
    for name, (h, t, p) in BONES.items():
        e = eb.new(name)
        e.head = b(h)
        e.tail = b(t)
        e.roll = 0
        e.use_deform = False
    for name, (h, t, p) in BONES.items():
        if p:
            eb[name].parent = eb[p]
            eb[name].use_connect = False
    bpy.ops.object.mode_set(mode="POSE")
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    bpy.ops.object.mode_set(mode="OBJECT")

    # Body parts, each riding its bone
    for name, (centre, size, rgb) in PARTS.items():
        ob = box(name, size, Matrix.Translation(centre), rgb, coll)
        parent_to_bone(ob, rig, name)
    # face marker so the front is obvious
    face = box("Face", (0.5, 0.2, 0.1), Matrix.Translation((0, 1.6, -0.62)), (0.1, 0.1, 0.1), coll)
    parent_to_bone(face, rig, "Head")

    # Grip empties: exported as the gear frames
    for gname, bone, rest in (("Grip", "Weapon", GRIP_REST), ("ShieldGrip", "Shield", SHIELD_REST)):
        e = bpy.data.objects.new(gname, None)
        e.empty_display_type = "ARROWS"
        e.empty_display_size = 0.4
        coll.objects.link(e)
        e.matrix_world = to_blender(rest)
        parent_to_bone(e, rig, bone)
    build_props(coll, rig)
    return rig


METAL = (0.75, 0.76, 0.78)
DARK = (0.27, 0.26, 0.24)
WOOD = (0.47, 0.34, 0.22)


def prop_part(prefix, name, size, local, rgb, coll, grip_rest, rig, bone):
    ob = box(prefix + name, size, grip_rest @ local, rgb, coll)
    parent_to_bone(ob, rig, bone)
    return ob


def build_props(coll, rig):
    T = Matrix.Translation
    # Representative weapons: arming sword (1H), greatsword (2H), war spear (Pole). Same layout as WeaponVisuals.
    def sword(prefix, L, handle):
        prop_part(prefix, "Handle", (0.22, handle, 0.22), T((0, handle / 2 - 0.45, 0)), DARK, coll, GRIP_REST, rig, "Weapon")
        prop_part(prefix, "Pommel", (0.32, 0.25, 0.32), T((0, -0.5, 0)), METAL, coll, GRIP_REST, rig, "Weapon")
        gy = handle - 0.35
        prop_part(prefix, "Guard", (1.1, 0.18, 0.28), T((0, gy, 0)), METAL, coll, GRIP_REST, rig, "Weapon")
        bl = L - handle
        prop_part(prefix, "Blade", (0.3, bl, 0.08), T((0, gy + bl / 2 + 0.09, 0)), METAL, coll, GRIP_REST, rig, "Weapon")

    sword("P1H_", 3.0, 0.7)
    sword("P2H_", 4.4, 1.3)
    L = 7.0
    base = -L * 0.3
    prop_part("PPole_", "Shaft", (0.2, L, 0.2), T((0, base + L / 2, 0)), WOOD, coll, GRIP_REST, rig, "Weapon")
    prop_part("PPole_", "Tip", (0.3, 1, 0.08), T((0, base + L + 0.45, 0)), METAL, coll, GRIP_REST, rig, "Weapon")
    # Round shield, face along grip -Z
    prop_part("PShield_", "Board", (2, 2, 0.22), T((0, 0, -0.25)), (0.52, 0.18, 0.16), coll, SHIELD_REST, rig, "Shield")
    prop_part("PShield_", "Boss", (0.6, 0.6, 0.3), T((0, 0, -0.45)), METAL, coll, SHIELD_REST, rig, "Shield")
    build_ranged_props(coll, rig)


def build_ranged_props(coll, rig):
    """Bow (left fist), crossbow and javelin (right fist). Same layout as WeaponVisuals."""
    T = Matrix.Translation
    for ob in list(coll.all_objects):
        if ob.name.startswith(("PBow_", "PXbow_", "PJav_")):
            bpy.data.objects.remove(ob, do_unlink=True)
    # parent in the rest pose, or the props pick up whatever pose the rig is in right now
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    # bow: limbs along +Y, string on +Z
    prop_part("PBow_", "Riser", (0.22, 0.9, 0.28), T((0, 0, 0)), WOOD, coll, BOW_REST, rig, "LeftArm")
    for s in (1, -1):
        prop_part("PBow_", f"Limb{s}", (0.16, 1.3, 0.16), T((0, s * 1.05, 0.1)), WOOD, coll, BOW_REST, rig, "LeftArm")
        prop_part("PBow_", f"Tip{s}", (0.14, 0.4, 0.14), T((0, s * 1.8, 0.28)), DARK, coll, BOW_REST, rig, "LeftArm")
    prop_part("PBow_", "String", (0.04, 3.6, 0.04), T((0, 0, 0.36)), (0.9, 0.88, 0.8), coll, BOW_REST, rig, "LeftArm")
    # crossbow: the stock runs along the forearm (+X, out past the fist), pistol grip up (+Y), prod across (+Z)
    prop_part("PXbow_", "PistolGrip", (0.2, 0.45, 0.2), T((0, 0.15, 0)), WOOD, coll, GRIP_REST, rig, "Weapon")
    prop_part("PXbow_", "Tiller", (2.6, 0.25, 0.25), T((0.3, 0.45, 0)), WOOD, coll, GRIP_REST, rig, "Weapon")
    prop_part("PXbow_", "Prod", (0.2, 0.18, 2.2), T((1.5, 0.5, 0)), METAL, coll, GRIP_REST, rig, "Weapon")
    prop_part("PXbow_", "Bolt", (1.2, 0.08, 0.08), T((0.9, 0.62, 0)), DARK, coll, GRIP_REST, rig, "Weapon")
    # javelin: along +Y, gripped a third of the way up
    prop_part("PJav_", "Shaft", (0.16, 5, 0.16), T((0, 0.8, 0)), WOOD, coll, GRIP_REST, rig, "Weapon")
    prop_part("PJav_", "Tip", (0.24, 0.7, 0.08), T((0, 3.6, 0)), METAL, coll, GRIP_REST, rig, "Weapon")
    rig.data.pose_position = "POSE"
    bpy.context.view_layer.update()


def show_props(style):
    for ob in bpy.data.scenes["AldmereAnims"].objects:
        for prefix, st in (("P1H_", "1H"), ("P2H_", "2H"), ("PPole_", "Pole"), ("PShield_", "1H"),
                           ("PBow_", "Bow"), ("PXbow_", "Crossbow"), ("PJav_", "Throw")):
            if ob.name.startswith(prefix):
                ob.hide_viewport = ob.hide_render = (st != style)
