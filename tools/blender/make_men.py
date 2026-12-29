"""Builds the foot soldiers of the 3D view with a skeleton and their
animations, and writes art/models/men.glb, which ManModels reads.

    blender -b --factory-startup -P tools/blender/make_men.py

Units: metres at life size, x to his left, y up, z forward, feet on y = 0 (the
game draws men 6 times bigger).

  man_<kind>, man_<kind>_far  meshes in the rest pose, a kind as UnitModels.Man
  Men                         the one skeleton all of them share
  animations                  <name>, those that repeat end in "_loop"

A new kind of soldier: an entry in KINDS and what it carries in gear() and
weapon(). A new movement: an entry in clips(), made of poses. A pose says
where hips, feet and weapon are and how the trunk leans; arms and legs follow
(solve), hands stay on the weapon or tool unless `rh` / `lh` take them off.

Face corners carry colour (paint times baked ambient occlusion) and UV.x (1
takes the side's colour, -1 its camouflage, 0 keeps the paint);
shaders/man_model.gdshader reads them.
"""
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
import bpy
from mathutils import Matrix, Vector
from make_scenery import ROOT
from make_units import (BLACK, BODY, BOOT, CAMO, CANVAS, CANVAS_D, CANVAS_L, DEEP, GLOVE, GUN, LENS, LIGHT, OLIVE, SHADE, SIDE,
                        SKIN, STEEL, STEEL_D, STEEL_L, VEST, WEBBING, WOOD, Unit, oval)

OUT = ROOT / "art" / "models" / "men.glb"
FPS = 30
KINDS = ["rifle"]

# --- Skeleton ------------------------------------------------------------------

UP_ARM, FORE_ARM, PALM = 0.29, 0.26, 0.08
THIGH, SHIN = 0.43, 0.42
SPINE_UP, CHEST_UP, NECK_UP = 0.13, 0.17, 0.26
# Bigger than life, or a man 35 pixels high could not be told apart: heads,
# weapons, thickness of limbs, width and depth of trunks.
HEAD, ARMS, LIMB, TRUNK = 1.28, 1.22, 1.14, (1.09, 1.0, 1.12)
SHOULDER = Vector((0.225, 0.19, 0.0))     # from the chest
HIP_JOINT = Vector((0.108, -0.03, 0.0))    # from the hips
# Where hands hold the weapon and the shovel, in their own space.
GRIPS = {"gun": {"R": Vector((0, -0.07, -0.02)) * ARMS, "L": Vector((0, -0.05, 0.27)) * ARMS},
         "tool": {"R": Vector((0, 0, -0.42)), "L": Vector((0, 0, 0.08))}}
MAG_AT = Vector((0, -0.05, 0.11)) * ARMS

PARENT = {"hips": None, "spine": "hips", "chest": "spine", "head": "chest", "weapon": "chest", "mag": "weapon", "tool": "chest"}
for _s in "LR":
    PARENT.update({"arm." + _s: "chest", "fore." + _s: "arm." + _s, "hand." + _s: "fore." + _s,
                   "thigh." + _s: "hips", "shin." + _s: "thigh." + _s, "foot." + _s: "shin." + _s})
BONES = ["hips", "spine", "chest", "head", "weapon", "mag", "tool"] + [b + s for s in (".L", ".R") for b in ("arm", "fore", "hand", "thigh", "shin", "foot")]
SIGN = {"L": 1.0, "R": -1.0}


def turn(a):
    """(yaw to his left, pitch forward / muzzle down, roll) in degrees."""
    return (Matrix.Rotation(math.radians(a[0]), 4, "Y") @ Matrix.Rotation(math.radians(a[1]), 4, "X")
            @ Matrix.Rotation(math.radians(a[2]), 4, "Z"))


def put(at, a=(0, 0, 0)):
    return Matrix.Translation(Vector(at)) @ turn(a)


def along(at, d, pole):
    """Frame at `at`, its y along `d` and its z towards `pole`."""
    y = d.normalized()
    z = pole - y * pole.dot(y)
    if z.length < 1e-4:
        z = Vector((0, 0, 1)) - y * y.z
    z.normalize()
    x = y.cross(z)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = at
    return m


def reach(a, t, l1, l2, pole):
    """Middle joint and end of a limb from `a` towards `t`."""
    to = t - a
    d = min(max(to.length, abs(l1 - l2) + 0.01), l1 + l2 - 0.002)
    n = to.normalized()
    side = pole - n * pole.dot(n)
    side = side.normalized() if side.length > 1e-4 else Vector((0, 0, 1))
    x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    return a + n * x + side * math.sqrt(max(0.0, l1 * l1 - x * x)), a + n * d


# What a pose may set; places are in the soldier's space, turns as turn().
REST = dict(
    hips=(0, 0.95, 0), hips_r=(0, 0, 0), spine_r=(0, 0, 0), chest_r=(0, 0, 0), head_r=(0, 0, 0),
    gun=(0.9, 1.0, 0), gun_r=(0, 0, 0), mag=(0, 0, 0), mag_s=(1,), tool=(-0.9, 1.0, 0), tool_r=(0, 0, 0), tool_s=(1,),
    # Hands: how far off the weapon (0..1) and where to; on the tool instead (0..1).
    lh=(1, 0.70, 0.83, 0.0), rh=(1, -0.70, 0.83, 0.0), on_tool=(0,),
    lf=(0.10, 0.08, 0), lf_r=(0, 0, 0), rf=(-0.10, 0.08, 0), rf_r=(0, 0, 0),
    lk=(0, 0, 1), rk=(0, 0, 1), le=(0, 0, -1), re=(0, 0, -1))


def solve(p):
    """Bone matrices (soldier's space) of pose `p`."""
    out = {}
    hips = put(p["hips"], p["hips_r"])
    out["hips"] = hips
    at = hips @ Vector((0, SPINE_UP, 0))
    out["spine"] = put(at, p["spine_r"])
    at = out["spine"] @ Vector((0, CHEST_UP, 0))
    out["chest"] = put(at, p["chest_r"])
    out["head"] = put(out["chest"] @ Vector((0, NECK_UP, 0)), p["head_r"])
    out["weapon"] = put(p["gun"], p["gun_r"])
    out["mag"] = out["weapon"] @ Matrix.Translation(MAG_AT + Vector(p["mag"])) @ Matrix.Scale(max(p["mag_s"][0], 0.001), 4)
    out["tool"] = put(p["tool"], p["tool_r"]) @ Matrix.Scale(max(p["tool_s"][0], 0.001), 4)
    tool = put(p["tool"], p["tool_r"])
    for s in "LR":
        k = SIGN[s]
        a = out["chest"] @ Vector((SHOULDER.x * k, SHOULDER.y, SHOULDER.z))
        off = p["lh" if s == "L" else "rh"]
        hold = (out["weapon"] @ GRIPS["gun"][s]).lerp(tool @ GRIPS["tool"][s], p["on_tool"][0])
        palm = hold.lerp(Vector(off[1:]), off[0])
        pole = Vector(p["le" if s == "L" else "re"])
        elbow, end = reach(a, palm, UP_ARM, FORE_ARM + PALM, pole)
        out["arm." + s] = along(a, elbow - a, pole)
        out["fore." + s] = along(elbow, end - elbow, pole)
        out["hand." + s] = along(elbow + (end - elbow).normalized() * FORE_ARM, end - elbow, pole)
        h = hips @ Vector((HIP_JOINT.x * k, HIP_JOINT.y, HIP_JOINT.z))
        pole = Vector(p["lk" if s == "L" else "rk"])
        knee, ankle = reach(h, Vector(p["lf" if s == "L" else "rf"]), THIGH, SHIN, pole)
        out["thigh." + s] = along(h, knee - h, pole)
        out["shin." + s] = along(knee, ankle - knee, pole)
        out["foot." + s] = put(ankle, p["lf_r" if s == "L" else "rf_r"])
    return out


# --- Movements -----------------------------------------------------------------

def but(p, **kw):
    """Pose `p` with some of it changed."""
    return {**p, **kw}


def lower(p, by):
    """The upper body of `p` moved (x, y, z)."""
    out = dict(p)
    for k in ("hips", "gun"):
        out[k] = tuple(a + b for a, b in zip(p[k], by))
    for k in ("lh", "rh"):
        out[k] = (p[k][0],) + tuple(a + b for a, b in zip(p[k][1:], by))
    return out


def add(p, **kw):
    out = dict(p)
    for k, v in kw.items():
        out[k] = tuple(a + b for a, b in zip(p[k], v))
    return out


def mix(a, b, t):
    return {k: tuple(x + (y - x) * t for x, y in zip(a[k], b[k])) for k in a}


def keyed(*keys):
    """(seconds, pose)... eased from one to the next."""
    def f(t):
        for (t0, a), (t1, b) in zip(keys, keys[1:]):
            if t <= t1:
                u = min(max((t - t0) / (t1 - t0), 0.0), 1.0)
                return mix(a, b, u * u * (3 - 2 * u))
        return keys[-1][1]
    return keys[-1][0], f


def looped(length, f):
    return length, lambda t: f(t / length * math.tau)


BASE = but(REST, tool=(0, 1.2, -0.2), tool_s=(0,), lh=(0, 0.1, 1.1, 0.2), rh=(0, -0.1, 1.1, 0.2))
# At ease, the weapon across him with its muzzle down.
READY = but(BASE, hips=(0, 0.92, 0), spine_r=(-4, 3, 0), chest_r=(-10, 5, 0), head_r=(0, 4, 0),
            gun=(-0.15, 1.17, 0.22), gun_r=(56, 24, 0), lf=(0.14, 0.08, 0.09), lf_r=(18, 0, 0), rf=(-0.14, 0.08, -0.09), rf_r=(-28, 0, 0),
            le=(0.9, -0.6, 0.0), re=(-0.7, -0.5, -0.6), lk=(0.2, 0, 1), rk=(-0.35, 0, 1))
AIM = but(READY, hips=(0, 0.89, -0.02), spine_r=(-14, 8, 0), chest_r=(-22, 13, 0), head_r=(-4, 9, -10),
          gun=(-0.115, 1.45, 0.37), gun_r=(0, 0, 0), lf=(0.16, 0.08, 0.20), rf=(-0.16, 0.08, -0.20), rf_r=(-38, 0, 0),
          le=(0.45, -1, -0.1), re=(-0.9, -0.7, -0.1))
KNEEL = dict(lf=(0.15, 0.08, 0.31), lf_r=(8, 0, 0), rf=(-0.15, 0.12, -0.42), rf_r=(-6, 62, 0), lk=(0.2, 0.6, 1), rk=(-0.15, -1, 0.5))
DOWN = (0, -0.45, -0.02)
CROUCH_READY = but(lower(READY, DOWN), **KNEEL)
CROUCH_AIM = but(lower(AIM, DOWN), **KNEEL)
PRONE = but(BASE, hips=(0, 0.15, -0.38), hips_r=(0, 86, 0), spine_r=(0, 76, 0), chest_r=(-4, 58, 0), head_r=(0, 4, -8),
            gun=(-0.11, 0.37, 0.52), gun_r=(0, -1, 0), lf=(0.26, 0.07, -1.18), lf_r=(24, 78, 0), rf=(-0.28, 0.07, -1.16), rf_r=(-24, 78, 0),
            lk=(1, -0.3, 0.1), rk=(-1, -0.3, 0.1), le=(0.7, -1, 0.2), re=(-0.9, -1, 0.1))
PRONE_LOW = add(PRONE, chest_r=(0, 14, 0), head_r=(0, 10, 0), gun=(0, -0.06, 0.02))


def breathing(p, by=1.0):
    def f(a):
        s = math.sin(a) * by
        return add(p, chest_r=(0, -0.9 * s, 0), gun=(0, 0.006 * s, 0), gun_r=(0, 0.7 * s, 0), head_r=(4.0 * math.sin(a) * by, 0, 0))
    return f


def firing(p, k=1.0):
    """A burst of three."""
    back = add(p, gun=(0, 0.008 * k, -0.045 * k), gun_r=(0, -3.5 * k, 0), chest_r=(-1.5 * k, -3.0 * k, 0), head_r=(0, -1.5 * k, 0))
    half = mix(p, back, 0.3)
    return keyed((0, p), (0.034, back), (0.1, half), (0.134, back), (0.2, half), (0.234, back), (0.42, p))


def reloading(p, prone=False):
    x, y, z = p["gun"]
    g = (x + 0.02, y - (0.03 if prone else 0.13), z - (0.02 if prone else 0.05))
    held = but(p, gun=g, gun_r=(12, -24, -22), head_r=(8, 24, 0))
    pouch = (0.16, y - (0.2 if prone else 0.38), z - 0.17)
    if prone:
        pouch = (0.22, 0.12, z - 0.12)
    grab = (g[0], g[1] - 0.15, g[2] + 0.10)
    out = tuple(a + b for a, b in zip(grab, (0.08, -0.12, -0.02)))
    return keyed((0, p), (0.22, but(held, lh=(1,) + grab)), (0.40, but(held, lh=(1,) + out, mag=(0.05, -0.16, 0))),
                 (0.42, but(held, lh=(1,) + out, mag=(0.05, -0.16, 0), mag_s=(0,))), (0.66, but(held, lh=(1,) + pouch, mag=(0.05, -0.16, 0), mag_s=(0,))),
                 (0.68, but(held, lh=(1,) + pouch, mag=(0.05, -0.16, 0), mag_s=(0.01,))),
                 (0.90, but(held, lh=(1,) + out, mag=(0.05, -0.14, 0))), (1.04, but(held, lh=(1,) + grab)),
                 (1.10, but(add(held, gun=(0, 0.02, 0)), lh=(1,) + grab)), (1.35, p))


def flinching(p, k=1.0, steps=False):
    """Thrown back and round by the hit; on his feet he staggers a step."""
    hurt = add(p, chest_r=(30 * k, -22 * k, 12 * k), spine_r=(16 * k, -12 * k, 0), head_r=(20 * k, -20 * k, 14 * k),
               gun=(0.05, -0.12 * k, -0.12 * k), gun_r=(28 * k, 22 * k, 0), hips=(0, -0.07 * k, -0.10 * k))
    low = add(p, chest_r=(12 * k, 16 * k, 4 * k), spine_r=(6 * k, 8 * k, 0), head_r=(4 * k, 14 * k, 0), gun=(0.0, -0.13 * k, -0.04 * k), gun_r=(10 * k, 20 * k, 0),
              hips=(0, -0.08 * k, -0.06 * k))
    if steps:
        x, y, z = p["rf"]
        hurt = but(hurt, rf=(x, y + 0.10, z - 0.12))
        low = but(low, rf=(x - 0.02, y, z - 0.24))
    return keyed((0, p), (0.09, hurt), (0.26, low), (0.38, mix(p, low, 0.8)), (0.62, p))


def stride(p, a, length, lift, back_pitch, wide):
    """Feet of a running man at `a`; the ground half of a step goes back evenly."""
    out = dict(p)
    for s, ph in (("lf", a), ("rf", a + math.pi)):
        u = (ph % math.tau) / math.tau
        if u < 0.45:                       # on the ground
            z, y, pitch = length * (0.5 - u / 0.45), 0.0, -8 + 30 * max(0.0, u / 0.45 - 0.5) * 2
        else:
            w = (u - 0.45) / 0.55
            z = length * (-0.5 + (w * w * (3 - 2 * w)))
            y = lift * math.sin(math.pi * w) ** 0.8 * (1.25 - 0.6 * w)
            pitch = back_pitch * math.sin(math.pi * min(1.0, w * 1.15)) * (1 - w) * 1.6 - 8 * w + 30 * (1 - w)
        k = 1 if s == "lf" else -1
        out[s] = (k * wide, 0.08 + y, z + p["hips"][2] + 0.02)
        out[s + "_r"] = (k * 5, pitch, 0)
    return out


def running(p, length, lift, bob, twist):
    def f(a):
        q = stride(p, a, length, lift, 75, 0.085)
        up = bob * math.cos(2 * a - 0.9)
        w = math.sin(a + 0.6)
        q = add(q, hips=(0, up, 0), hips_r=(-twist * w, 0, 3 * math.cos(a)), chest_r=(twist * w, 0, 0), spine_r=(0, 0, 0),
                gun=(0.03 * w, up * 1.3, 0.02 * abs(w)), gun_r=(5 * w, 3 * math.cos(2 * a), 0))
        return q
    return f


def advancing(p, length, lift, fires):
    """Walks with the weapon at his shoulder; `fires`: a burst each step."""
    _, burst = firing(p, 0.9)

    def f(a):
        q = burst((a % math.tau) / math.tau * 0.7) if fires else p
        q = stride(q, a, length, lift, 40, 0.10)
        return add(q, hips=(0, 0.018 * math.cos(2 * a - 0.9), 0), hips_r=(-7 * math.sin(a + 0.6), 0, 2 * math.cos(a)))
    return f


RUN = but(READY, hips=(0, 0.87, 0), hips_r=(0, 10, 0), spine_r=(0, 16, 0), chest_r=(0, 20, 0), head_r=(0, 4, 0),
          gun=(-0.15, 1.17, 0.31), gun_r=(60, -14, 0), lk=(0.05, 0, 1), rk=(-0.05, 0, 1))
CROUCH_RUN = but(RUN, hips=(0, 0.68, -0.06), hips_r=(0, 24, 0), spine_r=(0, 36, 0), chest_r=(0, 42, 0), head_r=(0, 8, 0), gun=(-0.14, 0.90, 0.38), gun_r=(48, 6, 0))


# Aiming on bent legs, to walk under fire.
STOOP = but(lower(AIM, (0, -0.19, -0.03)), lk=(0.1, 0, 1), rk=(-0.1, 0, 1))


def crawling(a):
    s, c = math.sin(a), math.cos(a)
    p = add(PRONE_LOW, chest_r=(10 * s, 0, 5 * c), hips_r=(-8 * s, 0, 5 * c), gun=(0.02, 0.0, 0.07 * s), gun_r=(28, 0, 0), hips=(0, 0.015, 0))
    pull = lambda q: max(0.0, math.sin(q))
    return but(p, lf=(0.26 + 0.12 * pull(a), 0.07, -1.18 + 0.32 * pull(a)), rf=(-0.28 - 0.12 * pull(a + math.pi), 0.07, -1.16 + 0.32 * pull(a + math.pi)))


# Lying where he fell; the weapon beside him.
LIE_BACK = but(BASE, hips=(0, 0.13, 0.10), hips_r=(6, -88, 0), spine_r=(4, -88, 4), chest_r=(0, -86, 8), head_r=(30, -84, 0),
               gun=(-0.55, 0.05, 0.0), gun_r=(35, 0, 88), lh=(1, 0.62, 0.06, -0.12), rh=(1, -0.62, 0.06, -0.55),
               lf=(0.24, 0.09, 0.90), lf_r=(30, -65, 0), rf=(-0.18, 0.09, 0.78), rf_r=(-40, -65, 0), lk=(0.4, 1, 0), rk=(-0.8, 0.8, 0),
               le=(0.3, 0.0, -1), re=(-0.3, 0.0, 1))
LIE_FRONT = but(BASE, hips=(0, 0.14, -0.10), hips_r=(-8, 90, 0), spine_r=(-8, 88, 0), chest_r=(-12, 90, 6), head_r=(-60, 84, 0),
                gun=(-0.62, 0.05, 0.45), gun_r=(-20, 0, 88), lh=(1, 0.46, 0.06, 0.88), rh=(1, -0.50, 0.06, 0.02),
                lf=(0.28, 0.07, -0.92), lf_r=(35, 80, 0), rf=(-0.16, 0.07, -0.86), rf_r=(-30, 80, 0), lk=(1, 0, 0.3), rk=(-1, 0, 0.3),
                le=(1, 0.1, 0.0), re=(-1, 0.1, 0.0))
HURT = but(LIE_BACK, head_r=(12, -62, 0), chest_r=(0, -74, 6), lh=(1, 0.03, 0.31, -0.04), rh=(1, 0.0, 0.29, 0.07), rf=(-0.18, 0.09, 0.52), rf_r=(-10, 0, 0),
           rk=(-0.2, 1, 0.3), le=(1, -0.1, 0), re=(-1, -0.1, 0))


def suffering(a):
    s = math.sin(a)
    return add(HURT, head_r=(14 * math.sin(a), 0, 0), chest_r=(3 * s, 3 * math.sin(2 * a), 0), rf=(0, 0, 0.05 * s), lf=(0.03 * s, 0, 0))


def digging(a):
    """One stroke: into the ground, lift, throw to the side."""
    u = (a % math.tau) / math.tau
    on = but(READY, on_tool=(1,), tool_s=(1,), gun=(0.06, 1.14, -0.40), gun_r=(0, -78, 20), hips=(0, 0.84, -0.04), hips_r=(0, 12, 0), lf=(0.17, 0.08, 0.20), rf=(-0.17, 0.08, -0.18),
             le=(1, -0.2, -0.4), re=(-1, 0.1, -0.5))
    up = but(on, spine_r=(-6, 22, 0), chest_r=(-14, 30, 0), head_r=(0, 32, 0), tool=(0.02, 0.92, 0.46), tool_r=(8, 48, 0))
    stab = but(on, hips=(0, 0.78, -0.08), spine_r=(-4, 36, 0), chest_r=(-8, 50, 0), head_r=(0, 42, 0), tool=(0.02, 0.62, 0.52), tool_r=(4, 56, 0))
    lift = but(on, hips=(0, 0.82, -0.06), spine_r=(0, 28, 0), chest_r=(0, 36, 0), head_r=(6, 34, 0), tool=(0.04, 0.78, 0.50), tool_r=(10, 16, 0))
    throw = but(on, spine_r=(18, 18, 0), chest_r=(34, 24, 0), head_r=(24, 22, 0), tool=(0.24, 1.0, 0.42), tool_r=(52, 2, 28))
    return keyed((0, up), (0.22, stab), (0.32, stab), (0.55, lift), (0.75, throw), (1.0, up))[1](u)


def clips():
    out = {
        "stand_ready_loop": looped(3.0, breathing(READY)),
        "stand_aim_loop": looped(2.4, breathing(AIM, 0.4)),
        "crouch_ready_loop": looped(3.0, breathing(CROUCH_READY)),
        "crouch_aim_loop": looped(2.4, breathing(CROUCH_AIM, 0.4)),
        "prone_ready_loop": looped(3.0, breathing(PRONE_LOW, 0.5)),
        "prone_aim_loop": looped(2.4, breathing(PRONE, 0.3)),
        "stand_run_loop": looped(0.7, running(RUN, 0.95, 0.30, 0.035, 9)),
        "crouch_run_loop": looped(0.7, running(CROUCH_RUN, 0.75, 0.18, 0.02, 7)),
        "stand_advance_loop": looped(0.8, advancing(but(AIM, lk=(0.1, 0, 1), rk=(-0.1, 0, 1)), 0.62, 0.13, False)),
        "stand_advance_fire_loop": looped(0.8, advancing(but(AIM, lk=(0.1, 0, 1), rk=(-0.1, 0, 1)), 0.62, 0.13, True)),
        "crouch_advance_loop": looped(0.8, advancing(STOOP, 0.55, 0.11, False)),
        "crouch_advance_fire_loop": looped(0.8, advancing(STOOP, 0.55, 0.11, True)),
        "prone_run_loop": looped(1.2, crawling),
        "dig_loop": looped(1.4, digging),
        "wounded_loop": looped(2.8, suffering),
        # Down on his belly; backwards it gets him up again.
        "go_prone": keyed((0, READY), (0.28, CROUCH_READY), (0.48, but(mix(CROUCH_READY, PRONE_LOW, 0.55), lh=(0.8, 0.2, 0.05, 0.62))), (0.7, PRONE_LOW)),
    }
    for name, p, k in (("stand", AIM, 1.0), ("crouch", CROUCH_AIM, 0.9), ("prone", PRONE, 0.55)):
        out[name + "_fire"] = firing(p, k)
        out[name + "_reload"] = reloading(p, name == "prone")
        out[name + "_hit"] = flinching(p, k * (0.7 if name == "prone" else 1.1), name == "stand")
    reel = add(AIM, hips=(0, -0.10, -0.12), spine_r=(10, -30, 0), chest_r=(20, -42, 8), head_r=(10, -30, 0))
    reel = but(reel, gun=(-0.32, 1.25, 0.25), gun_r=(-30, -40, 30), lh=(1, 0.5, 1.45, 0.15))
    seat = mix(reel, LIE_BACK, 0.62)
    out["die_back"] = keyed((0, AIM), (0.14, reel), (0.42, but(seat, hips=(0, 0.30, -0.02))), (0.62, LIE_BACK), (0.70, add(LIE_BACK, hips=(0, 0.02, 0))), (0.8, LIE_BACK))
    fold = but(AIM, hips=(0, 0.52, 0.0), hips_r=(0, 20, 0), spine_r=(0, 34, 0), chest_r=(8, 46, 0), head_r=(0, 60, 0), gun=(-0.25, 0.70, 0.5), gun_r=(-15, 40, 30),
               lh=(1, 0.05, 0.75, 0.25), rh=(0.4, -0.2, 0.7, 0.3), lf=(0.13, 0.10, -0.32), lf_r=(8, 60, 0), rf=(-0.15, 0.10, -0.36), rf_r=(-8, 60, 0), lk=(0.2, -0.6, 1), rk=(-0.2, -0.6, 1))
    out["die_front"] = keyed((0, AIM), (0.30, fold), (0.42, fold), (0.68, LIE_FRONT), (0.9, LIE_FRONT))
    return out


# --- Bodies --------------------------------------------------------------------

def blend(axis_at, axis_dir, joints):
    """Binding of a limb: `joints` are (distance along the axis, bone from
    there on, half-width of the bend)."""
    def f(p):
        t = (Vector(p) - axis_at).dot(axis_dir)
        name = joints[0][1]
        for d, bone, soft in joints[1:]:
            w = min(max((t - d + soft) / (2 * soft), 0.0), 1.0)
            if w >= 1.0:
                name = bone
                continue
            return {name: 1.0 - w, bone: w} if w > 0.0 else {name: 1.0}
        return {name: 1.0}
    return f


class Man(Unit):
    """A Unit whose corners are bound to bones: `bind` is a bone's name or a
    function of the point."""

    def __init__(self, kind, far):
        super().__init__("man_" + kind, far, reach=0.45)
        self.bind, self.skin = "hips", []
        self.base = Matrix.Identity(4)

    def face(self, pts, col, part=0.0, sway=0.0, jit=0.05):
        n = len(self.v)
        super().face(pts, col, part, 0.0, 0.0)
        for v in self.v[n:]:
            p = Vector((v.x, v.z, -v.y))
            self.skin.append({self.bind: 1.0} if isinstance(self.bind, str) else self.bind(p))

    def on(self, bind, frame=None):
        """Next parts go with `bind`; `frame` puts them in that space."""
        self.bind = bind
        self.m = frame.copy() if frame else self.base.copy()
        return self

    def solid(self, rings, bevel=0.0):
        # Edges finer than this are never seen, and cost five times the faces.
        return super().solid(rings, bevel if bevel >= 0.0125 else 0.0)

    def loft(self, a, d, stations, n, squash=1.0):
        """Round limb from `a` along `d`: (distance, radius[, forward])."""
        if self.far:
            n = 5 if n > 5 else n
            stations = [s for i, s in enumerate(stations) if len(s) < 4]
        z = Vector((0, 0, 1))
        z = (z - d * z.dot(d)).normalized()
        x = d.cross(z)
        rings = []
        for s in stations:
            c = a + d * s[0] + z * (s[2] if len(s) > 2 else 0.0)
            rings.append([c + (x * math.cos(math.tau * (i + 0.5) / n) + z * math.sin(math.tau * (i + 0.5) / n) * squash) * s[1] * LIMB for i in range(n)])
        return self.solid(rings)

    def make(self):
        """The object, its corners joined and rounded off where they are not
        sharp, with a vertex group a bone."""
        ob = super().make()
        me = ob.data
        for b in BONES:
            ob.vertex_groups.new(name=b)
        for i, w in enumerate(self.skin):
            for bone, k in w.items():
                ob.vertex_groups[bone].add([i], k, "REPLACE")
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle() < math.radians(50)
        bm.to_mesh(me)
        bm.free()
        return ob


def legs(m, rest):
    for s in "LR":
        k = SIGN[s]
        hip, knee = rest["thigh." + s].translation, rest["shin." + s].translation
        d = (rest["foot." + s].translation - hip).normalized()
        m.on(blend(hip, d, [(0, "hips", 0), (0.0, "thigh." + s, 0.05), (THIGH, "shin." + s, 0.05)]))
        m.paint(SHADE, CAMO).loft(hip, d, [(-0.05, 0.085, -0.01), (0.04, 0.108, 0.0), (0.20, 0.104, 0.005), (0.33, 0.088, 0.005, 0), (0.41, 0.080, 0.008), (0.46, 0.078, 0.004, 0),
                                           (0.55, 0.086, -0.012), (0.66, 0.080, -0.010, 0), (0.71, 0.066, -0.004)], 8)
        m.on("shin." + s)
        m.paint(BOOT).loft(hip, d, [(0.68, 0.062, -0.004), (0.80, 0.056, 0.0)], 8)
        if not m.far:
            m.paint(VEST).tap((knee.x, knee.y - 0.075, 0.072), (0.10, 0.045), (0.115, 0.05), 0.13, 0.008, 0.015)  # knee pad
            m.paint(WEBBING).loft(hip, d, [(0.47, 0.084, 0.0), (0.495, 0.085, -0.004)], 8)
        m.on("foot." + s)
        x = rest["foot." + s].translation.x
        m.paint(BOOT).prof([(-0.075, 0.018), (-0.080, 0.10), (0.045, 0.11), (0.10, 0.075), (0.185, 0.062), (0.205, 0.018)], x - 0.058, x + 0.058, 0.016)
        if not m.far:
            m.paint(BLACK).prof([(-0.082, 0.0), (-0.082, 0.024), (0.206, 0.024), (0.198, 0.0)], x - 0.059, x + 0.059, 0.0)
        if not m.far:
            m.paint(STEEL_D).blk((x, 0.105, 0.052), (0.062, 0.012, 0.075), 0.0)              # laces
            m.on("thigh." + s)                                                               # cargo pocket
            m.paint(LIGHT, CAMO).tap((hip.x + k * 0.104, 0.60, -0.012), (0.034, 0.125), (0.030, 0.12), 0.15, 0.0, 0.013)
            m.paint(DEEP, CAMO).blk((hip.x + k * 0.106, 0.745, -0.012), (0.040, 0.030, 0.130), 0.0)
        if k < 0 and not m.far:  # holster
            m.on("thigh." + s)
            m.paint(CANVAS_D).blk((hip.x - 0.118, 0.76, 0.0), (0.04, 0.17, 0.09), 0.012)
            m.paint(GUN).blk((hip.x - 0.125, 0.865, -0.012), (0.03, 0.05, 0.05), 0.008)


def trunk(m, rest):
    m.base = Matrix.Diagonal((*TRUNK, 1.0))
    y0 = 0.95
    up = Vector((0, 1, 0))
    m.on(blend(Vector((0, y0, 0)), up, [(0, "hips", 0), (SPINE_UP, "spine", 0.07), (SPINE_UP + CHEST_UP, "chest", 0.06)]))
    m.paint(SHADE, CAMO).solid([oval(0.84, 0.24, 0.17), oval(0.90, 0.335, 0.225), oval(1.00, 0.325, 0.22)])
    m.paint(BODY, CAMO).solid([oval(0.94, 0.355, 0.245), oval(1.06, 0.325, 0.225), oval(1.18, 0.35, 0.235), oval(1.33, 0.415, 0.25), oval(1.44, 0.40, 0.22), oval(1.50, 0.25, 0.17), oval(1.525, 0.15, 0.13)])
    # Plate carrier.
    m.paint(VEST).solid([oval(1.10, 0.365, 0.275), oval(1.20, 0.385, 0.30, 0.004), oval(1.36, 0.36, 0.30, 0.004), oval(1.445, 0.27, 0.255, 0.0)], 0.012)
    m.paint(WEBBING).solid([oval(0.985, 0.365, 0.258), oval(1.03, 0.36, 0.255)])
    if m.far:
        m.paint(CANVAS).blk((0, 1.17, 0.165), (0.27, 0.13, 0.05), 0)
        return
    # Collar, folds of the jacket under the vest, and cloth between the pouches.
    m.paint(SHADE, CAMO).solid([oval(1.485, 0.215, 0.19, 0.0), oval(1.535, 0.185, 0.165, 0.004)])
    m.on("spine").paint(DEEP, CAMO).solid([oval(1.055, 0.340, 0.245), oval(1.075, 0.345, 0.250)])
    m.on("chest")
    for y in (1.27, 1.30):
        m.paint(WEBBING).solid([oval(y, 0.383, 0.311, 0.004), oval(y + 0.010, 0.382, 0.310, 0.004)])
    for x in (-0.085, 0.0, 0.085):                                   # magazines
        m.paint(CANVAS).tap((x, 1.095, 0.166), (0.074, 0.05), (0.072, 0.046), 0.125, 0.0, 0.010)
        m.paint(CANVAS_D).blk((x, 1.212, 0.172), (0.070, 0.028, 0.052), 0.006)
    m.paint(CANVAS_L).blk((-0.06, 1.315, 0.158), (0.12, 0.07, 0.022), 0.006)  # admin pouch
    m.paint(STEEL_D).blk((0.115, 1.31, 0.150), (0.055, 0.12, 0.045), 0.008)    # radio
    m.tube((0.13, 1.36, 0.15), (0.145, 1.50, 0.11), 0.007, 4)
    for s in (-1, 1):
        m.paint(WEBBING).blk((s * 0.115, 1.462, 0.0), (0.065, 0.040, 0.225), 0.012)  # shoulder straps
        m.on("spine").paint(CANVAS_D).blk((s * 0.192, 1.145, 0.0), (0.045, 0.12, 0.13), 0.012)
        m.on("hips").paint(CANVAS).blk((s * 0.185, 0.955, 0.03), (0.055, 0.11, 0.095), 0.012)
        m.on("chest")
    m.on("hips").paint(OLIVE).tube((0.13, 0.955, -0.135), (0.13, 1.045, -0.135), 0.043, 8)   # canteen
    m.paint(CANVAS_D).blk((-0.05, 0.96, -0.135), (0.14, 0.10, 0.06), 0.012)


def head(m, rest):
    at = rest["head"].translation
    m.base = Matrix.Identity(4)
    m.on(blend(Vector((0, at.y - 0.05, 0)), Vector((0, 1, 0)), [(0, "chest", 0), (0.05, "head", 0.03)]))
    m.paint(SKIN).solid([oval(at.y - 0.06, 0.115, 0.115), oval(at.y + 0.03, 0.105, 0.11, 0.004)])
    m.paint(VEST).solid([oval(at.y - 0.055, 0.16, 0.15), oval(at.y - 0.005, 0.135, 0.14, 0.005)])  # scarf
    m.on("head", Matrix.Translation(at) @ Matrix.Scale(HEAD, 4) @ Matrix.Translation(-at))
    y = at.y
    m.paint(SKIN).solid([oval(y + 0.012, 0.085, 0.09, 0.035), oval(y + 0.045, 0.125, 0.165, 0.018), oval(y + 0.10, 0.148, 0.185, 0.012), oval(y + 0.17, 0.152, 0.185, 0.008)])
    # Helmet: higher over the ears than at the brow and neck.
    c = Vector((0, y + 0.135, 0.004))
    n = 7 if m.far else 12
    rows = 2 if m.far else 3
    rings = []
    for r in range(rows + 2):
        t = 0.0 if r == 0 else min((r - 1) / rows, 0.94) * math.pi / 2
        ring = []
        for i in range(n):
            a = math.tau * i / n
            ear = abs(math.cos(a)) ** 3
            h = 0.128 * math.sin(t)
            if r <= 1:
                h = (-0.032 if r == 0 else -0.012) + 0.030 * ear - (0.012 if math.sin(a) < -0.3 else 0.0)
            w = 1.06 if r <= 1 else 1.0
            ring.append((c.x + 0.120 * math.cos(t) * math.cos(a) * w, c.y + h, c.z + 0.142 * math.cos(t) * math.sin(a) * w))
        rings.append(ring)
    m.paint(LIGHT, SIDE).solid(rings)
    if m.far:
        return
    # What sits on it throws no baked shade: it would dent the smooth shell.
    m.casts = False
    band = []
    for h, g in ((0.010, 1.035), (0.032, 1.020)):
        t = math.asin(h / 0.128)
        band.append([(c.x + 0.120 * math.cos(t) * math.cos(math.tau * i / 12) * g, c.y + h, c.z + 0.142 * math.cos(t) * math.sin(math.tau * i / 12) * g) for i in range(12)])
    m.paint(DEEP, SIDE).solid(band)                                                          # cover band
    m.paint(STEEL_D).blk((0, y + 0.185, 0.136), (0.045, 0.045, 0.026), 0.006)          # night sight mount
    for s in (-1, 1):
        m.paint(GUN).blk((s * 0.119, y + 0.165, 0.008), (0.018, 0.028, 0.10), 0.005)   # rails
        m.paint(STEEL_D).blk((s * 0.098, y + 0.085, -0.004), (0.034, 0.07, 0.055), 0.012)  # ear pieces
        m.paint(WEBBING).tube((s * 0.082, y + 0.10, 0.03), (s * 0.03, y + 0.015, 0.075), 0.007, 4)
    m.paint(BLACK).solid([oval(y + 0.066, 0.150, 0.075, 0.085), oval(y + 0.110, 0.160, 0.08, 0.085)])       # goggles
    m.paint(LENS).solid([oval(y + 0.073, 0.124, 0.065, 0.096), oval(y + 0.103, 0.130, 0.068, 0.097)])
    m.paint(SKIN).tap((0, y + 0.038, 0.108), (0.030, 0.026), (0.018, 0.014), 0.034, -0.006, 0.0)             # nose
    m.paint(BLACK).blk((0, y + 0.022, 0.092), (0.044, 0.006, 0.012), 0.0)                                    # mouth
    m.paint(CANVAS_D).blk((0, y + 0.13, -0.146), (0.07, 0.05, 0.022), 0.006)            # counterweight
    m.casts = True


def arms(m, rest):
    for s in "LR":
        k = SIGN[s]
        a = rest["arm." + s].translation
        d = (rest["hand." + s].translation - a).normalized()     # to the wrist: the sleeve has to meet the glove
        b = blend(a, d, [(-1, "chest", 0), (0.0, "arm." + s, 0.045), (UP_ARM, "fore." + s, 0.04)])
        m.on(b)
        m.paint(BODY, CAMO).loft(a, d, [(0.10, 0.063), (0.20, 0.060, 0.0, 0), (0.27, 0.055), (0.31, 0.055, 0.0, 0), (0.37, 0.054), (0.47, 0.046, 0.0, 0), (0.53, 0.040)], 8)
        m.paint(LIGHT, SIDE).loft(a, d, [(-0.055, 0.040), (-0.02, 0.070, 0.0, 0), (0.05, 0.078), (0.14, 0.070)], 8)   # shoulder
        if not m.far:
            m.paint(WEBBING).loft(a, d, [(0.135, 0.072), (0.155, 0.070)], 8)
            m.paint(SHADE, CAMO).loft(a, d, [(0.505, 0.047), (0.540, 0.049)], 8)                  # cuff
            m.on("fore." + s, rest["fore." + s])
            m.paint(VEST).blk((0, 0.045, 0.050), (0.078, 0.095, 0.026), 0.0125)          # elbow pad (its pole side)
        m.on("hand." + s, rest["hand." + s])
        m.paint(GLOVE).tap((0, -0.015, 0), (0.068, 0.076), (0.060, 0.096), 0.095, 0.0, 0.014)
        if not m.far:
            m.tap((0, 0.072, -0.012 * k), (0.046, 0.078), (0.052, 0.062), 0.050, 0.0, 0.014)
            m.blk((-0.032 * k, 0.045, 0.030), (0.026, 0.060, 0.026), 0.008)
            m.paint(WEBBING).blk((0, -0.012, 0), (0.066, 0.022, 0.074), 0.006)


def gear(m, kind, rest):
    """On his back."""
    m.base = Matrix.Diagonal((*TRUNK, 1.0))
    m.on("chest")
    z = -0.225
    m.paint(CANVAS).tap((0, 1.115, z), (0.30, 0.17), (0.265, 0.13), 0.33, 0.012, 0.028)
    m.paint(CANVAS_L).tube((-0.155, 1.475, z + 0.012), (0.155, 1.475, z + 0.012), 0.055, 8)
    m.paint(LIGHT, SIDE).blk((0, 1.475, z + 0.012), (0.095, 0.117, 0.117), 0.010)          # the side's band round the roll
    if m.far:
        return
    m.paint(CANVAS_D).tap((0, 1.14, z - 0.098), (0.20, 0.055), (0.18, 0.045), 0.165, 0.004, 0.014)
    for s in (-1, 1):
        m.paint(WEBBING).blk((s * 0.105, 1.475, z + 0.012), (0.024, 0.120, 0.120), 0.004)
        m.paint(CANVAS_D).tap((s * 0.168, 1.14, z + 0.01), (0.055, 0.115), (0.045, 0.10), 0.17, 0.0, 0.014)
        m.paint(WEBBING).blk((s * 0.07, 1.33, z - 0.072), (0.020, 0.21, 0.020), 0.0)


def weapon(m, kind, rest):
    """In its own space: the grip's top at the origin, muzzle along z."""
    m.on("weapon", rest["weapon"] @ Matrix.Scale(ARMS, 4))
    m.paint(GUN).tap((0, -0.028, 0.045), (0.048, 0.27), (0.040, 0.25), 0.082, 0.0, 0.008)     # receiver
    m.paint(GUN).solid([[(x, -0.115, z) for x, z in ((-.018, -.065), (.018, -.065), (.018, -.02), (-.018, -.02))],
                        [(x, -0.02, z) for x, z in ((-.021, -.045), (.021, -.045), (.021, .005), (-.021, .005))]], 0.005)   # grip
    m.paint(STEEL_D).prof([(-0.34, -0.085), (-0.34, 0.040), (-0.20, 0.034), (-0.09, 0.030), (-0.09, -0.004), (-0.20, -0.020), (-0.30, -0.085)], -0.019, 0.019, 0.006)  # stock
    m.paint(OLIVE).tap((0, -0.022, 0.295), (0.050, 0.24), (0.046, 0.24), 0.066, 0.0, 0.010)    # handguard
    m.paint(STEEL).tube((0, 0.012, 0.40), (0, 0.012, 0.60), 0.0125, 6)
    if m.far:
        m.on("mag", rest["mag"] @ Matrix.Scale(ARMS, 4)).paint(STEEL_D).tap((0, -0.165, 0.025), (0.028, 0.055), (0.028, 0.06), 0.17, -0.02, 0)
        return
    m.paint(STEEL_L).tube((0, 0.012, 0.585), (0, 0.012, 0.645), 0.0195, 6)                       # muzzle brake
    m.paint(STEEL_D).blk((0, 0.060, 0.155), (0.022, 0.014, 0.48), 0.0)                           # rail
    m.paint(BLACK).tube((0, 0.099, 0.01), (0, 0.099, 0.125), 0.027, 8)                           # sight
    m.paint(LENS).tube((0, 0.099, 0.122), (0, 0.099, 0.128), 0.022, 8)
    m.paint(GUN).blk((0, 0.072, 0.065), (0.026, 0.026, 0.06), 0.004)
    for z in (0.215, 0.265, 0.315, 0.365):                                                       # cooling slots
        m.paint(BLACK).blk((0, 0.016, z), (0.053, 0.016, 0.026), 0.0)
    m.paint(STEEL).blk((-0.022, 0.030, 0.06), (0.010, 0.026, 0.075), 0.0)                        # ejection port
    m.paint(STEEL_D).blk((0, 0.080, 0.385), (0.014, 0.040, 0.016), 0.0)                          # front sight
    m.paint(BLACK).blk((0, -0.020, -0.345), (0.042, 0.125, 0.016), 0.0)                          # butt pad
    m.paint(CANVAS_D).tube((0.022, -0.02, -0.28), (0.030, -0.045, 0.24), 0.008, 4)               # sling
    m.paint(STEEL_D).blk((0.031, 0.016, 0.33), (0.018, 0.026, 0.075), 0.004)                     # lamp
    m.paint(GUN).tap((0, -0.105, 0.325), (0.026, 0.030), (0.030, 0.034), 0.085, 0.0, 0.006)     # front grip
    m.on("mag", rest["mag"] @ Matrix.Scale(ARMS, 4))
    m.paint(STEEL_D).tap((0, -0.165, 0.030), (0.027, 0.055), (0.027, 0.06), 0.17, -0.025, 0.006)
    m.paint(CANVAS_D).blk((0, -0.160, 0.030), (0.033, 0.022, 0.066), 0.004)


def shovel(m, rest):
    m.on("tool", rest["tool"])
    m.paint(WOOD).tube((0, 0, -0.50), (0, 0, 0.36), 0.021, 6)
    m.paint(STEEL_L).solid([[(x, y, 0.34) for x, y in ((-0.045, -0.018), (0.045, -0.018), (0.045, 0.012), (-0.045, 0.012))],
                            [(x, y, 0.42) for x, y in ((-0.115, 0.018), (0.115, 0.018), (0.115, 0.034), (-0.115, 0.034))],
                            [(x, y, 0.60) for x, y in ((-0.095, 0.010), (0.095, 0.010), (0.095, 0.022), (-0.095, 0.022))],
                            [(x, y, 0.68) for x, y in ((-0.020, 0.0), (0.020, 0.0), (0.020, 0.008), (-0.020, 0.008))]])
    if not m.far:
        m.paint(WOOD).tube((-0.07, 0, -0.51), (0.07, 0, -0.51), 0.019, 6)


def man(kind, far, rest):
    m = Man(kind, far)
    legs(m, rest)
    trunk(m, rest)
    head(m, rest)
    arms(m, rest)
    gear(m, kind, rest)
    weapon(m, kind, rest)
    shovel(m, rest)
    m.on("hips")
    return m


# --- Output --------------------------------------------------------------------

# Soldier's space to Blender's.
TO_B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def make_rig(rest):
    arm = bpy.data.armatures.new("Men")
    rig = bpy.data.objects.new("Men", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for b in BONES:
        eb = arm.edit_bones.new(b)
        eb.head, eb.tail = (0, 0, 0), (0, 0.12, 0)
        eb.matrix = TO_B @ rest[b]
        eb.length = 0.12
    for b, p in PARENT.items():
        if p:
            arm.edit_bones[b].parent = arm.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return rig


def make_action(rig, name, length, f):
    """Keys every bone in every frame, straight into the curves."""
    n = round(length * FPS)
    rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    local = {b: (rest[PARENT[b]].inverted() @ rest[b] if PARENT[b] else rest[b]).inverted() for b in BONES}
    keys = {(b, ch): [] for b in BONES for ch in ("location", "rotation_quaternion", "scale")}
    last = {}
    for i in range(n + 1):
        ms = {b: TO_B @ m for b, m in solve(f(i / FPS)).items()}
        for b in BONES:
            p = PARENT[b]
            basis = local[b] @ (ms[p].inverted() @ ms[b] if p else ms[b])
            loc, rot, scale = basis.decompose()
            if b in last and last[b].dot(rot) < 0:
                rot.negate()
            last[b] = rot
            keys[b, "location"].append(loc)
            keys[b, "rotation_quaternion"].append(rot)
            keys[b, "scale"].append(scale)
    act = bpy.data.actions.new(name)
    slot = act.slots.new("OBJECT", rig.name)
    curves = act.layers.new("Base").strips.new(type="KEYFRAME").channelbag(slot, ensure=True).fcurves
    for (b, ch), vals in keys.items():
        for c in range(len(vals[0])):
            fc = curves.new('pose.bones["%s"].%s' % (b, ch), index=c)
            fc.keyframe_points.add(n + 1)
            fc.keyframe_points.foreach_set("co", [q for i, v in enumerate(vals) for q in (float(i), v[c])])
            for k in fc.keyframe_points:
                k.interpolation = "LINEAR"
            fc.update()
    rig.animation_data_create()
    tr = rig.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, 0, act).action_slot = slot
    tr.mute = True


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    bpy.context.scene.render.fps = FPS
    rest = solve(REST)
    obs = [man(k, far, rest).make() for k in KINDS for far in (False, True)]
    rig = make_rig(rest)
    for o in obs:
        o.parent = rig
        o.modifiers.new("Men", "ARMATURE").object = rig
    for name, (length, f) in clips().items():
        make_action(rig, name, length, f)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_yup=True, export_animations=True, export_animation_mode="ACTIONS",
                              export_force_sampling=False, export_optimize_animation_size=False, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_normals=True, export_apply=False, export_skins=True, export_def_bones=False)
    for o in obs:
        print("MODEL %-22s %5d tris" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)))
    print("wrote", OUT, OUT.stat().st_size)


if __name__ == "__main__":
    main()
