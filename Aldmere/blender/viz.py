# Quick contact-sheet renders of the rig (Workbench) for checking poses.
import bpy
import numpy as np
from mathutils import Vector

VIEWS = {
    "front34": (Vector((-11, -12, 1.5)), Vector((0, 0, -0.5))),  # character's front-right (their right is -X)
    "side": (Vector((16, 0, 1.5)), Vector((0, 0, -0.5))),     # character's left side
    "back34": (Vector((7, 11, 4)), Vector((0, 0, -0.5))),
}


def setup(scene):
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_shadows = False
    scene.render.resolution_x = 240
    scene.render.resolution_y = 270
    scene.render.film_transparent = False
    scene.world = scene.world or bpy.data.worlds.new("W")
    cam = bpy.data.objects.get("VizCam")
    if not cam:
        cam = bpy.data.objects.new("VizCam", bpy.data.cameras.new("VizCam"))
        scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 11
    scene.camera = cam
    return cam


def look(cam, pos, target):
    cam.location = pos
    d = target - pos
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = d.to_track_quat("-Z", "Y")


def sheet(frames, views, path, action=None):
    scene = bpy.context.scene
    cam = setup(scene)
    rig = bpy.data.objects["AldmereRig"]
    if action:
        rig.animation_data_create()
        rig.animation_data.action = bpy.data.actions[action]
    tmp = bpy.app.tempdir + "viz_tile.png"
    rows = []
    for v in views:
        row = []
        for f in frames:
            scene.frame_set(f)
            look(cam, *VIEWS[v])
            scene.render.filepath = tmp
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(tmp, check_existing=False)
            w, h = img.size
            px = np.array(img.pixels[:]).reshape(h, w, 4)
            bpy.data.images.remove(img)
            row.append(px)
        rows.append(np.concatenate(row, axis=1))
    full = np.concatenate(rows[::-1], axis=0)  # blender pixel rows are bottom-up
    H, W = full.shape[:2]
    out = bpy.data.images.new("viz_sheet", W, H)
    out.pixels = full.ravel()
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    return path


def multi(rows, frames, view, path):
    """rows: list of (action, style) rendered at the same frames from one view"""
    import rig as R
    scene = bpy.context.scene
    cam = setup(scene)
    rigob = bpy.data.objects["AldmereRig"]
    tmp = bpy.app.tempdir + "viz_tile.png"
    out_rows = []
    for act, style in rows:
        R.show_props(style)
        rigob.animation_data.action = bpy.data.actions[act]
        row = []
        for f in frames:
            scene.frame_set(min(f, int(bpy.data.actions[act]["last"])))
            look(cam, *VIEWS[view])
            scene.render.filepath = tmp
            bpy.ops.render.render(write_still=True)
            img = bpy.data.images.load(tmp, check_existing=False)
            w, h = img.size
            row.append(np.array(img.pixels[:]).reshape(h, w, 4))
            bpy.data.images.remove(img)
        out_rows.append(np.concatenate(row, axis=1))
    full = np.concatenate(out_rows[::-1], axis=0)
    H, W = full.shape[:2]
    out = bpy.data.images.new("viz_sheet", W, H)
    out.pixels = full.ravel()
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
