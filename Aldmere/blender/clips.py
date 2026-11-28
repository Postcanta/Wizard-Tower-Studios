# Every combat clip, keyed onto AldmereRig. Run build_all() after rig.build().
#
# Weapons and shields are RIGID on the arm (user direction 2026-11-26): the weapon sticks forward out of the
# fist and only the arm moves it. In each pose `rarm` is where the right arm points and `blade` is a hint for
# which way the arm twists (the blade ends up as close to it as the rigid grip allows, always square to the arm).
# The edge runs in line with the forearm: blade straight up and down in the guard, sharp edge toward the enemy,
# and the cuts keep the blade upright so the edge, not the flat, leads into the target.
# `larm` + `shield` do the same for the shield on the left forearm.
#
# Frame layout (30 fps):
#   attack_<Dir>: 0 guard -> 3 anticipation -> 7 wind (Ready holds here) -> 10 accelerate -> 12 whip -> 14 impact
#                 -> 17 follow-through -> 21 end (held until Recover; the sword angled back toward the opponent)
#                 Overhead is a plain 120-degree vertical chop (chop()); Right/Left are the same chop with the
#                 torso turned a little toward their side during the wind-up (side_chop()).
#                 Swing plays frames 7..21 stretched over the weapon's swingTime.
#   block_<Dir> / shieldblock: 0 guard -> 4 block (held)
#   recoil 0..11, stagger 0..10, stun 0..21, idle 0..60 (loop), walk 0..24 (loop, legs only)
#   Ranged (Bow / Crossbow / Throw) have a single attack, attack_Aim:
#     Bow:      0 hand at the bow -> 6 full draw (Wind, Ready holds) -> 8 loose -> 13 arm at the side -> 20 next arrow
#     Crossbow: 0 low -> 7 shouldered (Wind) -> 9 kick -> 16 end;   reload 0..60 (played over the reload time)
#     Throw:    0 guard -> 3 -> 9 cocked back (Wind) -> 12 release (Impact) -> 17 follow-through -> 22 end
#   The draw/aim plays over the weapon's drawTime; the release plays Wind -> end over its swingTime.
import math
from mathutils import Vector
import posing as P

V = P.V

STANCE = {"lleg": V(-0.18, -1, -0.42), "rleg": V(0.28, -1, 0.42)}
LUNGE = {"lleg": V(-0.18, -1, -0.7), "rleg": V(0.3, -1, 0.62)}
BACK = {"lleg": V(-0.22, -1, -0.25), "rleg": V(0.3, -1, 0.55)}


def L(*dicts, **kw):
    d = {}
    for x in dicts:
        d.update(x)
    d.update(kw)
    return d


def hz(phi, h=0.0):
    """direction at phi degrees round the torso (0 = forward, +90 = right), with height h"""
    r = math.radians(phi)
    return V(math.sin(r), h, -math.cos(r))



# ---------------------------------------------------------------- one-handed (+ shield on the forearm)
# guard: sword arm forward and low, blade up toward the opponent; shield arm across the front
B1 = L(STANCE, root_rot=(0, -12, 0), torso=(6, 0, 0),
       rarm=V(0.35, -0.4, -0.85), blade=V(0, 1, 0),
       larm=V(0.45, -0.7, -0.55), shield=(0.1, 0.1, -1))

SH_TUCK = dict(larm=V(0.2, -0.8, -0.5), shield=(0, 0, -1))      # shield pulled in while striking
SH_OUT = dict(larm=V(0.55, -0.45, -0.7), shield=(0, 0.1, -1))   # shield pushed out during the wind-up

# Attack keys (rework 2026-11-26, after the reference sheet): anticipation at 3, a deep coil at 7 (Ready holds
# here), the torso unwinds first at 10 while the arm still trails (drag), the arm whips through at 12, impact at 14,
# overshoot at 17, settle at 21. The blade is always square to the forearm (rigid grip), so every strike places the
# ARM so the blade lands on the target: tip toward the opponent at impact, never standing upright like a guard.
CHOP_AIM = 22  # degrees the chop's vertical plane is turned in from the right shoulder toward the opponent's centre


def chop(theta, x=0.1, aim=CHOP_AIM):
    """Sword arm at `theta` degrees in one vertical plane through the right shoulder (0 = straight forward,
    +90 = straight up), with the sword square in the fist pointing 90 degrees further round (forward-up in the
    guard, back over the shoulder at the top). The plane is turned `aim` degrees inward so the tip lands on the
    opponent's centre line."""
    r, a = math.radians(theta), math.radians(aim)
    arm = Vector((x, math.sin(r), -math.cos(r)))
    blade = Vector((0, math.cos(r), math.sin(r)))
    turn = lambda v: Vector((v.x * math.cos(a) + v.z * math.sin(a), v.y, -v.x * math.sin(a) + v.z * math.cos(a)))
    return {"rarm": turn(arm).normalized(), "blade": turn(blade).normalized()}


A1 = {
    # Overhead (user direction 2026-11-26): literally a 120-degree vertical chop. The arm swings in one vertical
    # plane at the right shoulder from +60 to -60 degrees with the sword square in the fist, like a hammer, so
    # the sword goes up and back OVER the shoulder (never behind the head) and comes down onto the opponent's
    # head at -40 (impact), finishing at -60 pointing forward at them. See chop().
    "Overhead": [
        (0, {}),
        (3, L(torso=(8, 2, 0), **chop(-30))),
        (7, L(SH_OUT, torso=(-6, -4, 0), **chop(60))),
        (10, L(SH_OUT, torso=(-2, -2, 0), **chop(35))),
        (12, L(torso=(3, 0, 0), **chop(5))),
        (14, L(SH_TUCK, torso=(8, 3, 0), **chop(-40, x=-0.05))),
        (17, L(SH_TUCK, torso=(10, 4, 0), **chop(-60, x=-0.05))),
        (21, L(torso=(8, 3, 0), **chop(-60, x=0.0))),
    ],
    "Thrust": [  # drawn back at the hip, then the arm drives forward and the tip goes into the chest
        (0, {}),
        (3, L(torso=(8, 6, 0), rarm=V(0.35, -0.55, -0.75), blade=V(0, 0.8, -0.6))),
        (7, L(SH_OUT, torso=(0, -40, -4), rarm=V(0.45, -0.6, 0.65), blade=V(0, 0.2, -1))),
        (10, L(SH_OUT, torso=(4, -22, -2), rarm=V(0.4, -0.85, 0.3), blade=V(0, 0.15, -1))),
        (12, L(torso=(10, 0, 0), rarm=V(0.3, -0.9, -0.3), blade=V(0, 0.3, -1))),
        (14, L(SH_TUCK, torso=(16, 22, 2), rarm=V(0.15, -0.55, -0.82), blade=V(0, 0.82, -0.55))),
        (17, L(SH_TUCK, torso=(20, 28, 2), rarm=V(0.1, -0.4, -0.9), blade=V(0, 0.9, -0.4))),
        (21, L(torso=(12, 14, 0), rarm=V(0.3, -0.6, -0.75), blade=V(0, 0.75, -0.6))),
    ],
}



def side_chop(keys, yaw, dx):
    """Side swings (user direction 2026-11-26): a straight-down chop like the overhead, but wound up off to one
    side. The torso turns `yaw` degrees and the sword arm shifts `dx` sideways during the wind-up; from the
    impact on it is the overhead chop, coming straight down onto the opponent's head."""
    amount = {3: 0.4, 7: 1.0, 10: 0.7, 12: 0.3}
    out = []
    for f, k in keys:
        s = amount.get(f)
        if s and k:
            k2 = dict(k)
            t = k2.get("torso", (0, 0, 0))
            k2["torso"] = (t[0], t[1] + yaw * s, t[2])
            if "rarm" in k2:
                k2["rarm"] = (Vector(k2["rarm"]) + Vector((dx * s, 0, 0))).normalized()
            out.append((f, k2))
        else:
            out.append((f, k))
    return out


A1["Right"] = side_chop(A1["Overhead"], -15, 0)  # same vertical chop, torso turned a little right
A1["Left"] = side_chop(A1["Overhead"], 15, 0)    # same vertical chop, torso turned a little left

BL1 = {  # sword parries, blade held square to the attack
    "Left": L(torso=(4, 12, 0), rarm=V(-0.3, -0.35, -0.9), blade=V(0, 1, 0)),
    "Right": L(torso=(4, -12, 0), rarm=V(0.75, -0.35, -0.6), blade=V(0, 1, 0)),
    "Overhead": L(torso=(-4, 0, 0), rarm=V(0.3, 0.85, -0.45), blade=V(-1, 0.1, 0)),
    "Thrust": L(torso=(8, 0, 0), rarm=V(0.25, -0.85, -0.45), blade=V(-0.5, -0.4, -0.6)),
}

# shield raised: forearm across the chest so the face points forward, sword cocked back ready to answer
SHIELD_BLOCK = L(root_rot=(0, -18, 0), torso=(8, -8, 0), larm=V(0.95, -0.1, -0.35), shield=(0, 0.1, -1),
                 rarm=V(0.75, 0.35, 0.35), blade=V(0, 0.6, -0.8))


# ---------------------------------------------------------------- reactions (shared shape)
def reactions(guard_rarm):
    return {
        "recoil": [
            (0, L(torso=(-4, -6, -2), rarm=V(0.5, 0.45, -0.7), blade=V(0, 0.75, 0.6))),
            (5, L(torso=(-14, -14, -5), rarm=V(0.65, 0.75, 0.15), blade=V(0, 0.15, 1))),
            (11, {}),
        ],
        "stagger": [
            (0, L(torso=(-8, 6, 4))),
            (5, L(torso=(-14, 10, 6), head=(-16, -6, 4), rarm=V(0.85, 0.15, 0.35),
                  blade=V(0, 1, 0.2), larm=V(-0.75, -0.4, 0.25), shield=(-1, 0.2, -0.3))),
            (10, {}),
        ],
        "stun": [
            (0, L(torso=(-10, -12, -4))),
            (6, L(root_rot=(0, 0, 0), torso=(-18, -26, -8), head=(-14, 16, 6), rarm=V(0.7, 0.9, 0.3), blade=V(0, 0.2, 1),
                  larm=V(-0.9, -0.15, 0.25), shield=(-1, 0.1, -0.3))),
            (14, L(root_rot=(0, -6, 0), torso=(-6, -10, -3))),
            (21, {}),
        ],
        "idle": [
            (0, {}),
            (30, L(torso=(9, 1.5, 0.5), root_pos=(0, -0.06, 0), rarm=guard_rarm)),
            (60, {}),
        ],
    }


# ---------------------------------------------------------------- two-handed (both fists on the handle)
def two_hand(arm):
    """pull the right hand in toward the centre line so both hands can share the handle"""
    sh = P.SHOULDER["RightArm"]
    h = sh + Vector(arm).normalized() * P.HAND["RightArm"].length
    target = Vector((h.x * 0.25, h.y, min(h.z, 0.2) - 0.35))
    return (target - sh).normalized()


B2 = L(STANCE, root_rot=(0, -22, 0), torso=(8, 12, 0), rarm=V(-0.6, -0.1, -0.8), blade=V(0, 1, 0),
       lgrip=(-0.4, 0.75))


def two_hand_keys(keys1, twist=1.3):
    out = []
    for f, k in keys1:
        k2 = dict(k)
        if "rarm" in k2:
            k2["rarm"] = two_hand(k2["rarm"])
        if "torso" in k2:
            t = k2["torso"]
            k2["torso"] = (t[0], t[1] * twist, t[2])
        k2.pop("larm", None)
        k2.pop("shield", None)
        out.append((f, k2))
    return out


A2 = {d: two_hand_keys(k) for d, k in A1.items()}
# 2H: both fists in front of the face would lay the greatsword back through the head, so its wind-up holds the
# blade up high and steep instead.
A2["Overhead"] = [(f, L(k, rarm=two_hand(chop(25)["rarm"]), blade=chop(25)["blade"])) if f == 7 else
                  (f, L(k, rarm=two_hand(chop(10)["rarm"]), blade=chop(10)["blade"])) if f == 10 else
                  (f, L(k, rarm=two_hand(chop(-55)["rarm"]), blade=chop(-55)["blade"])) if f == 14 else
                  (f, L(k, rarm=two_hand(chop(-72)["rarm"]), blade=chop(-72)["blade"])) if f in (17, 21) else (f, k)
                  for f, k in A2["Overhead"]]  # the longer blade lands at head height a little lower in the arc


def wide2h(yaw, hand_rel, psi, bh, pitch=6, roll=0):
    """One key of a two-handed wide horizontal swing (user direction 2026-11-26). Both fists sit on the hilt on an
    arc in front of the chest, `hand_rel` degrees round from the torso's front (+ = right); the greatsword points
    straight out from them like a spoke, toward `psi` degrees round from the legs' front with height `bh`. The
    torso turns `yaw` (left +). The blade direction is exact (free wrist, posing `grip`)."""
    a = math.radians(hand_rel)
    hands = Vector((1.1 * math.sin(a), -0.1, -1.1 * math.cos(a)))
    r = math.radians(psi)
    root_dir = Vector((math.sin(r), bh, -math.cos(r)))
    turn = math.radians(-yaw)  # root space -> torso space
    d = Vector((root_dir.x * math.cos(turn) + root_dir.z * math.sin(turn), root_dir.y,
                -root_dir.x * math.sin(turn) + root_dir.z * math.cos(turn))).normalized()
    return L(root_rot=(0, 0, 0), torso=(pitch, yaw, roll), rarm=(hands - P.SHOULDER["RightArm"]).normalized(),
             blade=d, grip=d, lgrip=(-0.65, -0.1))  # left hand below the right, toward the pommel


# 2H side swings: wide two-handed sweeps in front of the body, the greatsword out like a spoke at chest height.
A2["Right"] = [  # from the attacker's right, sweeping right to left
    (0, {}),
    (3, dict(A2["Overhead"][1][1])),
    (7, wide2h(-50, 30, 115, 0.25, pitch=2, roll=-4)),
    (10, wide2h(-35, 25, 80, 0.15, pitch=4, roll=-2)),
    (12, wide2h(-15, 15, 40, 0.12)),
    (14, wide2h(5, 0, 0, 0.2, pitch=8)),
    (17, wide2h(35, -20, -55, 0.1, pitch=10, roll=3)),
    (21, wide2h(40, -25, -70, -0.15, pitch=10, roll=3)),
]
A2["Left"] = [  # from the attacker's left, sweeping left to right
    (0, {}),
    (3, dict(A2["Overhead"][1][1])),
    (7, wide2h(45, -10, -110, 1.8, pitch=2, roll=4)),   # cocked up over the left shoulder, clear of the left arm
    (10, wide2h(32, -10, -80, 0.9, pitch=4, roll=2)),
    (12, wide2h(15, -8, -40, 0.15)),
    (14, wide2h(-5, 0, 0, 0.2, pitch=8)),
    (17, wide2h(-35, 20, 55, 0.1, pitch=10, roll=-3)),
    (21, wide2h(-40, 25, 70, -0.15, pitch=10, roll=-3)),
]

# BL2 (the 2H blocks) was missing from this file when the 2026-11-27 session opened it; the 2H block actions saved in
# AldmereAnims.blend are the real ones. This stand-in only keeps the module importable: check the 2H blocks before
# rebuilding them from it with build_all().
BL2 = {d: L(k, rarm=two_hand(k["rarm"])) for d, k in BL1.items()}

# ---------------------------------------------------------------- polearm (rear fist at the hip, front fist on the shaft)
BP = L(STANCE, root_rot=(0, -30, 0), torso=(8, 22, 0), rarm=V(0.3, -0.95, 0.2), blade=V(-0.1, 0.2, -1),
       lgrip=(0.8, 3.0))


def pole_arm(phi, h=-0.85):
    """rear hand for a shaft swung toward phi degrees (0 forward, +90 right): it sits opposite the tip"""
    r = math.radians(phi)
    return V(0.3 - math.sin(r) * 0.45, h, 0.15 + math.cos(r) * 0.45)


AP = {
    "Thrust": [
        (0, {}),
        (7, L(BACK, root_pos=(0, 0, 0.35), torso=(3, 10, 0), rarm=V(0.4, -0.75, 0.55), blade=V(-0.08, 0.15, -1))),
        (10, L(STANCE, root_pos=(0, 0, 0.1), torso=(6, 16, 0), rarm=V(0.35, -0.85, 0.3), blade=V(-0.06, 0.1, -1))),
        (14, L(LUNGE, root_pos=(0, -0.15, -0.75), torso=(16, 26, 0), rarm=V(0.2, -0.95, -0.25), blade=V(-0.04, 0.05, -1))),
        (17, L(LUNGE, root_pos=(0, -0.15, -0.8), torso=(17, 28, 0), rarm=V(0.15, -0.95, -0.3), blade=V(-0.04, 0.04, -1))),
        (21, L(STANCE, root_pos=(0, 0, -0.35), torso=(10, 22, 0), rarm=V(0.3, -0.95, 0.1), blade=V(-0.08, 0.18, -1))),
    ],
    "Overhead": [
        (0, {}),
        (7, L(BACK, root_pos=(0, 0, 0.2), torso=(-10, 10, 0), rarm=V(0.45, 0.55, 0.6), blade=V(0, 0.85, -0.5))),
        (10, L(STANCE, torso=(0, 12, 0), rarm=V(0.45, 0.2, 0.75), blade=V(0, 0.4, -1))),
        (14, L(LUNGE, root_pos=(0, -0.15, -0.45), torso=(8, 16, 0), rarm=V(0.2, -0.9, 0.35), blade=V(0, -0.25, -1))),
        (17, L(LUNGE, root_pos=(0, -0.2, -0.5), torso=(10, 18, 0), rarm=V(0.2, -0.85, 0.45), blade=V(0, -0.4, -0.9))),
        (21, L(STANCE, root_pos=(0, -0.1, -0.25), torso=(10, 18, 0), rarm=V(0.3, -0.95, 0.2), blade=V(0, -0.1, -1))),
    ],
    "Right": [
        (0, {}),
        (7, L(BACK, root_pos=(0, 0, 0.15), torso=(4, -10, -3), rarm=pole_arm(75), blade=hz(75, 0.3))),
        (10, L(STANCE, torso=(7, 6, 0), rarm=pole_arm(40), blade=hz(40, 0.15))),
        (14, L(LUNGE, root_pos=(0, 0, -0.35), torso=(12, 28, 3), rarm=pole_arm(-5), blade=hz(-5, 0.05))),
        (17, L(LUNGE, root_pos=(0, 0, -0.4), torso=(13, 40, 4), rarm=pole_arm(-45), blade=hz(-45, -0.05))),
        (21, L(STANCE, root_pos=(0, 0, -0.2), torso=(10, 34, 2), rarm=pole_arm(-55), blade=hz(-55, -0.1))),
    ],
    "Left": [
        (0, {}),
        (7, L(BACK, root_pos=(0, 0, 0.15), torso=(4, 45, 4), rarm=pole_arm(-70), blade=hz(-70, 0.3))),
        (10, L(STANCE, torso=(7, 32, 1), rarm=pole_arm(-35), blade=hz(-35, 0.15))),
        (14, L(LUNGE, root_pos=(0, 0, -0.35), torso=(12, 10, -2), rarm=pole_arm(5), blade=hz(5, 0.05))),
        (17, L(LUNGE, root_pos=(0, 0, -0.4), torso=(13, -4, -3), rarm=pole_arm(45), blade=hz(45, -0.05))),
        (21, L(STANCE, root_pos=(0, 0, -0.2), torso=(10, 2, -2), rarm=pole_arm(55), blade=hz(55, -0.1))),
    ],
}

# ---------------------------------------------------------------- spear thrusts (user direction 2026-11-27)
# Spears and lances thrust in straight lines, never chop: "the weapon should be moving back ... like a thrust not a
# slash; both the upward and downward attack should just be forward thrusts". With a rigid grip and rigid R6 arms the
# only way to slide a spear along its own shaft is to keep the ARM'S WORLD DIRECTION fixed and move the shoulder: the
# torso winds back (right shoulder back) and then drives through (shoulder forward, leaning in), so the hand and the
# spear translate along the spear's axis. Thrust = underhand from the hip; Overhead = overhand from above the shoulder,
# point slightly down. Spear = two-handed spears (War Spear, Pike); SpearS = one-handed with a shield (Short Spear,
# Lance). Cutting polearms (Glaive, Bill) keep the Pole swings.
SPEAR_TORSO = [(3, (2, -14)), (7, (-3, -35)), (10, (3, -12)), (12, (9, 6)), (14, (14, 20)), (17, (11, 16)), (21, (6, 2))]


def spear_thrust(spear_world, arm_side, extra=None, larm_world=None):
    """spear_world: where the spear points (character space); arm_side: (0,-1,0) underhand (forearm down) or (0,1,0)
    overhand (forearm up). The forearm is set square to the spear so the rigid grip lines the spear up exactly."""
    B = Vector(spear_world).normalized()
    u = Vector(arm_side)
    D = (u - B * B.dot(u)).normalized()
    keys = [(0, {})]
    for f, (pitch, yaw) in SPEAR_TORSO:
        Ti = P.eul(pitch, yaw, 0).transposed()  # character space -> torso space
        k = dict(root_rot=(0, 0, 0), torso=(pitch, yaw, 0), rarm=tuple(Ti @ D), blade=tuple(Ti @ B))
        if larm_world is not None:
            k["larm"] = tuple(Ti @ V(*larm_world))
        if extra:
            k.update(extra)
        keys.append((f, k))
    return keys


SPEAR_UNDER = (-0.22, 0.1, -1)   # from the hip, in toward the opponent's chest
SPEAR_OVER = (-0.2, -0.12, -1)   # from above the shoulder, a little down
SPEAR_OVER_ARM = (0.45, 1, 0)     # the raised forearm leans out so the arm clears the head
AS2 = {
    "Thrust": spear_thrust(SPEAR_UNDER, (0, -1, 0)),
    # overhand: the left hand can't reach a shaft held up by the head, so it comes off and points the way
    "Overhead": spear_thrust(SPEAR_OVER, SPEAR_OVER_ARM, extra=dict(lgrip=None), larm_world=(0.15, -0.35, -1)),
}
AS1 = {
    "Thrust": spear_thrust(SPEAR_UNDER, (0, -1, 0)),
    "Overhead": spear_thrust(SPEAR_OVER, SPEAR_OVER_ARM),
}


def build_spears(rig):
    made = []
    for style, base, attacks in (("Spear", BP, AS2), ("SpearS", B1, AS1)):
        for d, keys in attacks.items():
            made.append(P.make_clip(rig, f"{style}_attack_{d}", keys, base, style, marks={"wind": 7, "impact": 14}).name)
    return made


BLP = {
    "Left": L(torso=(4, 30, 0), rarm=V(0.1, -0.5, -0.85), blade=V(-0.3, 1, -0.35)),
    "Right": L(torso=(4, 8, 0), rarm=V(0.65, -0.45, -0.6), blade=V(0.3, 1, -0.35)),
    "Overhead": L(torso=(0, 18, 0), rarm=V(0.55, 0.65, -0.5), blade=V(-1, 0.12, -0.15)),
    "Thrust": L(torso=(8, 20, 0), rarm=V(0.45, -0.5, -0.75), blade=V(-0.45, -0.85, -0.3)),
}

WALK = [  # legs and pelvis only; the runtime layers this under the upper-body clip
    (0, dict(lleg=V(0, -1, -0.5), rleg=V(0, -1, 0.5), root_pos=(0, 0.05, 0))),
    (6, dict(lleg=V(0, -1, 0), rleg=V(0, -1, 0), root_pos=(0, 0.15, 0))),
    (12, dict(lleg=V(0, -1, 0.5), rleg=V(0, -1, -0.5), root_pos=(0, 0.05, 0))),
    (18, dict(lleg=V(0, -1, 0), rleg=V(0, -1, 0), root_pos=(0, 0.15, 0))),
    (24, dict(lleg=V(0, -1, -0.5), rleg=V(0, -1, 0.5), root_pos=(0, 0.05, 0))),
]

# ---------------------------------------------------------------- ranged
ARM = P.HAND["RightArm"].length
LSH, RSH = P.SHOULDER["LeftArm"], P.SHOULDER["RightArm"]
UP = Vector((0, 1, 0))


def bow_draw(yaw=-75, height=1.05):
    """Bow arm straight at the target with the fist at `height` (the arrow at the chin), torso turned side-on.
    The R6 arm is rigid, so the draw hand sits where the arrow line passes arm's length from the right shoulder:
    the nearer crossing is the anchor under the chin, the farther one (behind the shoulder) is where the hand
    flies on the release. Returns larm, the right arm reaching to the string at the bow, anchor, follow-through."""
    t = hz(yaw)  # torso turned right by -yaw: the target sits off the torso's left
    lift = (height - LSH.y) / ARM
    flat = math.sqrt(max(0.0, 1 - lift * lift))
    larm = (t * flat + UP * lift).normalized()
    bow_hand = LSH + larm * ARM
    back = -t
    rel = bow_hand - RSH
    b = 2 * rel.dot(back)
    c = rel.length_squared - ARM * ARM
    disc = math.sqrt(max(0.0, b * b - 4 * c))
    near, far = (-b - disc) / 2, (-b + disc) / 2
    anchor = (bow_hand + back * near - RSH).normalized()
    follow = (bow_hand + back * far - RSH).normalized()
    reach = (bow_hand - RSH).normalized()
    return larm, reach, anchor, follow


# Side-on with the arrow at chest height: a rigid R6 arm drawing to the chin would go through the head
# (user direction 2026-11-27), so the draw hand anchors under it. Checked with an arm/head overlap test.
BOW_YAW, BOW_H = -78, 0.25
BOW_L, BOW_REACH, BOW_ANCHOR, BOW_FOLLOW = bow_draw(BOW_YAW, BOW_H)
BOW_UP = V(0.12, 1, 0)
BB = L(STANCE, torso=(4, -8, 0), larm=V(-0.3, -0.85, -0.45), bow=V(0, -0.2, -1),
       rarm=V(0.15, -1, 0.1), blade=V(0, 0, -1))
BOW_NOCK = (BOW_REACH + Vector((0, -0.35, -0.1))).normalized()  # reach for the bow under the chin
BOW_UP_POSE = L(torso=(2, BOW_YAW * 0.92, 0), larm=BOW_L, bow=BOW_UP, blade=V(0, 1, 0))
# 0 hand at the bow nocking an arrow -> 6 full draw (Wind) -> 8 loose, the hand flicks back -> 13 the arm drops to
# the side -> 20 back at the bow with the next arrow (user direction 2026-11-27). Frame 20 = frame 0, so shots chain.
AB = [
    (0, L(BOW_UP_POSE, rarm=BOW_NOCK)),
    (6, L(BOW_UP_POSE, torso=(0, BOW_YAW, 0), rarm=BOW_ANCHOR)),
    (8, L(BOW_UP_POSE, torso=(-2, BOW_YAW - 3, 0), rarm=(BOW_ANCHOR * 2 + BOW_FOLLOW + Vector((0.2, -0.3, 0))).normalized())),
    (13, L(BOW_UP_POSE, rarm=V(0.3, -1, 0.15), blade=V(0, 0, -1))),
    (20, L(BOW_UP_POSE, rarm=BOW_NOCK)),
]

XB_YAW = -35
XB_AIM = hz(XB_YAW)  # the stock points where the forearm points: straight at the target
XGRIP = dict(lgrip=(0.6, 1.8), lgrip_axis="forearm", lgrip_lift=0.3)
BX = L(STANCE, XGRIP, torso=(6, -10, 0), rarm=V(0.15, -0.9, -0.45), blade=V(0, 0.4, -1))
AX = [
    (0, {}),
    (7, L(torso=(0, XB_YAW, 0), head=(6, -XB_YAW * 0.85, 8), rarm=XB_AIM, blade=V(0, 1, 0))),
    (9, L(torso=(-5, XB_YAW - 3, 0), head=(4, -XB_YAW * 0.85, 8), rarm=(XB_AIM + Vector((0, 0.18, 0))).normalized(),
          blade=V(0, 1, 0))),
    (16, L(torso=(0, XB_YAW, 0), head=(6, -XB_YAW * 0.85, 8), rarm=XB_AIM, blade=V(0, 1, 0))),
]
# reload: nose down, the left hand lets go and hauls the string back twice, then the crossbow comes back up
X_DOWN = dict(rarm=V(0.2, -0.95, -0.25), blade=V(0, 0.2, -1), torso=(16, -12, 0), lgrip=None,
              larm=V(0.3, -0.85, -0.4))
RX = [
    (0, L(torso=(0, XB_YAW, 0), rarm=XB_AIM, blade=V(0, 1, 0))),
    (8, L(X_DOWN)),
    (16, L(X_DOWN, larm=V(0.45, -0.75, -0.5))),
    (26, L(X_DOWN, larm=V(0.35, -0.1, -0.3), torso=(10, -14, 0))),
    (34, L(X_DOWN, larm=V(0.45, -0.75, -0.5))),
    (44, L(X_DOWN, larm=V(0.35, -0.1, -0.3), torso=(10, -14, 0))),
    (52, L(X_DOWN, larm=V(0.45, -0.75, -0.5))),
    (60, {}),
]

BT = L(STANCE, torso=(6, -6, 0), rarm=V(0.4, -0.45, -0.8), blade=V(0, 1, 0), larm=V(0.25, -0.9, -0.35))
AT = [
    (0, {}),
    (3, L(torso=(4, -14, 0), rarm=V(0.6, 0.0, -0.1), blade=V(0, 0.6, -1), larm=V(0.0, -0.6, -0.8))),
    (9, L(torso=(-10, -35, -4), rarm=V(0.3, 0.9, 0.32), blade=V(0, 0.3, -1), larm=hz(-35, 0.15))),
    (12, L(torso=(8, 10, 2), rarm=V(0.2, 0.95, -0.25), blade=V(0, 0.2, -1), larm=V(-0.3, -0.7, -0.3))),
    (14, L(torso=(12, 16, 2), rarm=V(0.45, 0.15, -0.88), blade=V(0, 0.4, -1), larm=V(-0.35, -0.8, 0.0))),
    (17, L(torso=(14, 22, 2), rarm=V(0.1, -0.6, -0.8), blade=V(0, 0.3, -1), larm=V(-0.35, -0.85, 0.2))),
    (22, L(torso=(8, 6, 0), rarm=V(0.35, -0.5, -0.8), blade=V(0, 1, 0), larm=V(0.25, -0.9, -0.35))),
]

RANGED = {
    "Bow": (BB, AB, {"wind": 6, "impact": 8}),
    "Crossbow": (BX, AX, {"wind": 7, "impact": 9}),
    "Throw": (BT, AT, {"wind": 9, "impact": 12}),
}


# ---------------------------------------------------------------- mounted
# Couched lance: the sword arm hangs straight down and a little back, so the rigid grip lays the lance level and
# straight ahead with its butt tucked back past the hip; the shield arm holds the reins out front.
COUCH = L(torso=(6, -6, 0), rarm=V(0.1, -1, 0.04), blade=V(0, 0.05, -1),
          larm=V(0.35, -0.75, -0.55), shield=(0.1, 0.1, -1))


def build_mounted(rig):
    return [P.make_clip(rig, "1H_couch", [(0, {}), (6, COUCH)], B1, "1H").name]


def build_ranged(rig):
    made = []
    for style, (base, keys, marks) in RANGED.items():
        made.append(P.make_clip(rig, f"{style}_attack_Aim", keys, base, style, marks=marks).name)
        for name, rkeys in reactions(base["rarm"]).items():
            made.append(P.make_clip(rig, f"{style}_{name}", rkeys, base, style, loop=(name == "idle")).name)
    made.append(P.make_clip(rig, "Crossbow_reload", RX, BX, "Crossbow").name)
    return made


STYLES = {
    "1H": (B1, A1, BL1),
    "2H": (B2, A2, BL2),
    "Pole": (BP, AP, BLP),
}


def build_all(rig):
    made = []
    for style, (base, attacks, blocks) in STYLES.items():
        for d, keys in attacks.items():
            made.append(P.make_clip(rig, f"{style}_attack_{d}", keys, base, style, marks={"wind": 7, "impact": 14}).name)
        for d, pose in blocks.items():
            made.append(P.make_clip(rig, f"{style}_block_{d}", [(0, {}), (4, pose)], base, style).name)
        for name, keys in reactions(base["rarm"]).items():
            made.append(P.make_clip(rig, f"{style}_{name}", keys, base, style, loop=(name == "idle")).name)
    made.append(P.make_clip(rig, "1H_shieldblock", [(0, {}), (4, SHIELD_BLOCK)], B1, "1H").name)
    walk_base = L(B1, root_rot=(0, 0, 0))
    made.append(P.make_clip(rig, "walk", WALK, walk_base, "any", loop=True).name)
    made += build_ranged(rig)
    made += build_mounted(rig)
    made += build_spears(rig)
    return made
