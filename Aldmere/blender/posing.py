# Pose authoring helpers: describe a pose with directions in ROBLOX space, key it onto the rig's bones.
#
# Pose fields (all optional; missing ones come from the style's base pose):
#   root_pos (x,y,z)  pelvis offset in studs        root_rot (pitch_fwd, yaw_left, roll_right) degrees
#   torso    (pitch_fwd, yaw_left, roll_right)       relative to the pelvis
#   head     (pitch_fwd, yaw_left, roll_right)       default: counters torso/pelvis so the eyes stay on target
#   lleg/rleg  direction hip->foot in pelvis space
#   rarm/larm  direction shoulder->hand in torso space
#   blade    direction of the weapon (grip +Y) in torso space;  edge: direction the edge faces (grip +X)
#   shield   direction the shield face points in torso space; shield_up: its up direction
#   lgrip    two-handed: the left hand reaches for the point this far along the weapon from the right hand
#   lgrip_axis "forearm": lgrip runs along the forearm instead (the crossbow stock), lifted lgrip_lift above the fist
#   bow      direction the bow's limbs point (left fist, bow +Y) in torso space: chooses the left arm's twist
import math
import bpy
from mathutils import Matrix, Vector, Quaternion
import rig as R

SHOULDER = {"RightArm": Vector((1.25, 0.5, 0)), "LeftArm": Vector((-1.25, 0.5, 0))}
# shoulder pivot -> hand (bottom of the arm), in the arm's rest frame
HAND = {"RightArm": Vector((0.25, -1.45, 0)), "LeftArm": Vector((-0.25, -1.45, 0))}
GRIP_ROT = Matrix.Rotation(-math.pi / 2, 3, "X")
SHIELD_ROT = Matrix.Rotation(math.pi / 2, 3, "Y")


def V(*a):
    return Vector(a).normalized()


def eul(pitch_fwd=0.0, yaw_left=0.0, roll_right=0.0):
    r = math.radians
    return (Matrix.Rotation(r(yaw_left), 3, "Y") @ Matrix.Rotation(r(-pitch_fwd), 3, "X")
            @ Matrix.Rotation(r(-roll_right), 3, "Z"))


def aim(d, rest=Vector((0, -1, 0))):
    return rest.normalized().rotation_difference(Vector(d).normalized()).to_matrix()


def frame_from(y_axis, x_hint):
    y = Vector(y_axis).normalized()
    x = Vector(x_hint) - y * y.dot(Vector(x_hint))
    if x.length < 1e-3:
        x = Vector((0, 0, 1)) - y * y.z
    x.normalize()
    z = x.cross(y)
    return Matrix((x, y, z)).transposed()


def shield_frame(normal, up):
    zf = -Vector(normal).normalized()          # grip -Z is the face
    y = Vector(up) - zf * zf.dot(Vector(up))
    y.normalize()
    x = y.cross(zf)
    return Matrix((x, y, zf)).transposed()


def orient(rest_u, rest_w, d, hint):
    """Rotation taking the limb's rest direction rest_u to d, while turning rest_w (a side of the limb)
    as close to hint as the limb allows."""
    u = Vector(rest_u).normalized()
    w = Vector(rest_w) - u * u.dot(Vector(rest_w))
    w.normalize()
    D = Vector(d).normalized()
    H = None
    for h in (hint, (0, 0, -1), (0, 1, 0)):
        h = Vector(h)
        c = h - D * D.dot(h)
        if c.length > 0.2:
            H = c.normalized()
            break
    rest = Matrix((u, w, u.cross(w))).transposed()
    tgt = Matrix((D, H, D.cross(H))).transposed()
    return tgt @ rest.transposed()


IDENT = Matrix.Identity(3)

# The game keeps the legs on the original procedural walk (user direction 2026-11-26) and plays the clips on the
# upper body only: the torso turns and leans about the pelvis, the pelvis never moves and the legs stay straight.
# With UPPER_ONLY the rig previews exactly that: root_rot folds into the torso, and root_pos and the legs are ignored.
UPPER_ONLY = True


def solve(p):
    """pose dict -> {bone: (rot3 roblox, translation roblox or None)}
    The weapon and shield are rigid on the arms: `blade` / `shield` only choose how each arm twists."""
    out = {}
    root_rot = eul(*p.get("root_rot", (0, 0, 0)))
    torso = eul(*p.get("torso", (0, 0, 0)))
    if UPPER_ONLY:
        torso = root_rot @ torso
        root_rot = IDENT
        p = dict(p, root_pos=(0, 0, 0), lleg=(0, -1, 0), rleg=(0, -1, 0))
    out["Root"] = (root_rot, Vector(p.get("root_pos", (0, 0, 0))))
    out["Torso"] = (torso, None)
    if "head" in p:
        head = eul(*p["head"])
    else:
        rp, ry, rr = p.get("root_rot", (0, 0, 0))
        tp, ty, tr = p.get("torso", (0, 0, 0))
        head = eul(-(rp + tp) * 0.7, -(ry + ty) * 0.85, -(rr + tr) * 0.6)
    out["Head"] = (head, None)
    out["RightLeg"] = (aim(p["rleg"]), None)
    out["LeftLeg"] = (aim(p["lleg"]), None)
    ra = orient(HAND["RightArm"], (0, 0, -1), p["rarm"], p["blade"])
    out["RightArm"] = (ra, None)
    # wrist (0..1): 0 = the square grip (blade sticks forward out of the fist), 1 = the blade turned into line with
    # the forearm. Tried for in-line horizontal slices on 2026-11-26; the user then chose straight-down chops for
    # the side swings, so no clip uses it at the moment. With wrist = 1 the arm direction IS the blade direction,
    # and `blade` is the opposite of the way the edge faces (the edge ends up on the arm's +Z).
    wrist = Quaternion().slerp(Vector((0, 0, -1)).rotation_difference(HAND["RightArm"].normalized()),
                               p.get("wrist", 0.0)).to_matrix()
    if "grip" in p:
        # free wrist (the 2H horizontal swings, user direction 2026-11-26): the blade points exactly along `grip`
        # (torso space), whatever the forearm does. Pass the same direction as `blade` so the arm twist gets
        # close first and the wrist only makes up the rest.
        want = ra.transposed() @ Vector(p["grip"]).normalized()
        wrist = Vector((0, 0, -1)).rotation_difference(want).to_matrix()
    out["Weapon"] = (wrist, None)
    if p.get("lgrip"):
        # left hand takes the point on the handle (lgrip = (from, to) along the weapon) it reaches best
        blade = ra @ wrist @ Vector((0, 0, -1))
        hand = SHOULDER["RightArm"] + ra @ HAND["RightArm"]
        if p.get("lgrip_axis") == "forearm":
            hand = hand + blade * p.get("lgrip_lift", 0.3)
            blade = ra @ wrist @ Vector((0, -1, 0))
        reach = HAND["LeftArm"].length
        lo, hi = p["lgrip"]
        best, err = None, 1e9
        for i in range(21):
            s = lo + (hi - lo) * i / 20
            q = hand + blade * s
            e = abs((q - SHOULDER["LeftArm"]).length - reach)
            if e < err:
                best, err = q, e
        la = orient(HAND["LeftArm"], (-1, 0, 0), best - SHOULDER["LeftArm"], (0, 0, -1))
    elif "bow" in p:
        la = orient(HAND["LeftArm"], (0, 0, -1), p["larm"], p["bow"])
    else:
        la = orient(HAND["LeftArm"], (-1, 0, 0), p["larm"], p.get("shield", (0, 0, -1)))
    out["LeftArm"] = (la, None)
    out["Shield"] = (IDENT, None)
    return out


def apply(rig, solved, frame=None, prev=None):
    """Write bone bases; key them when frame is given."""
    for name, (rot, trans) in solved.items():
        pb = rig.pose.bones[name]
        rest = pb.bone.matrix_local.to_3x3()
        rb = R.A3 @ rot @ R.A3
        basis = rest.inverted() @ rb @ rest
        q = basis.to_quaternion()
        if prev is not None and name in prev:
            q.make_compatible(prev[name])
        pb.rotation_quaternion = q
        if prev is not None:
            prev[name] = q.copy()
        if trans is not None:
            pb.location = rest.inverted() @ (R.A3 @ trans)
        if frame is not None:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            if name == "Root":
                pb.keyframe_insert("location", frame=frame)


def merged(base, over):
    d = dict(base)
    d.update(over)
    return d


def ground(p):
    """Drop the pelvis so the lower foot touches the ground (y = -3)."""
    if UPPER_ONLY:
        return p
    lowest = min(Vector(p["lleg"]).normalized().y, Vector(p["rleg"]).normalized().y)
    drop = 2 * (1 + lowest)  # lowest is about -1 for a straight leg
    pos = Vector(p.get("root_pos", (0, 0, 0)))
    pitch = math.radians(p.get("root_rot", (0, 0, 0))[0])
    pos.y -= drop + abs(math.sin(pitch)) * 0.3
    q = dict(p)
    q["root_pos"] = tuple(pos)
    return q


def make_clip(rig, name, keys, base, style, loop=False, marks=None, interp=None):
    """keys: list of (frame, pose overrides). Creates (or replaces) an action and keys every bone."""
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    rig.animation_data_create()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    prev = {}
    for frame, over in keys:
        p = ground(merged(base, over))
        apply(rig, solve(p), frame, prev)
    act["style"] = style
    act["loop"] = 1 if loop else 0
    act["first"] = keys[0][0]
    act["last"] = keys[-1][0]
    for k, v in (marks or {}).items():
        act[k] = v
    return act
