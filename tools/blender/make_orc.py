# The orc (MX.2): the townsfolk rig made huge (about 2.1 m in the game): a heavy grey-green body with a wide chest and long arms, big lower tusks, a
# topknot, hide and iron, and a great cleaver or a great axe. Two meshes differing in the weapon (the game keeps one).
# Run: blender --background --python tools/blender/make_orc.py -- godot/models/folk_labourer.glb godot/assets/monsters/orc.glb
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from humanoid_lib import *

def point(p):
    x, y, z = p
    if z > 1.3:
        k = 1.38
    elif z > 0.9:
        k = 1.25
    else:
        k = 1.45
    return Vector((x * k, y * 1.05, z))
load_rig(point)

SKIN = (0.40, 0.52, 0.34, 1.0)                      # grey-green
SKIN_D = (0.28, 0.38, 0.25, 1.0)
HIDE = (0.42, 0.28, 0.17, 0.0)
HIDE_D = (0.27, 0.18, 0.11, 0.0)
FUR = (0.58, 0.46, 0.33, 0.0)
IRON = (0.46, 0.47, 0.50, 0.0)
IRON_D = (0.28, 0.29, 0.32, 0.0)
RUST = (0.55, 0.32, 0.22, 0.0)
IVORY = (0.93, 0.88, 0.68, 0.0)
HAIR = (0.07, 0.06, 0.07, 0.0)
EYE = (0.90, 0.20, 0.10, 0.0)
MOUTH = (0.20, 0.04, 0.05, 0.0)
WOOD = (0.42, 0.28, 0.17, 0.0)

BODY = Builder("Orc")
HEADW = {"Head": 1.0}
TORSO = [(0.90, 0.190, 0.140, 0.035), (0.99, 0.200, 0.150, 0.010), (1.09, 0.195, 0.150, -0.020), (1.20, 0.225, 0.155, -0.020),
         (1.33, 0.315, 0.180, 0.000), (1.43, 0.345, 0.180, 0.015), (1.51, 0.260, 0.150, 0.035), (1.57, 0.120, 0.100, 0.040)]
torso(BODY, TORSO, SKIN, segs=16)
tube(BODY, [Vector((0, 0.040, 1.49)), Vector((0, 0.020, 1.56)), Vector((0, -0.010, 1.63))], [0.130, 0.105, 0.095], [0.130, 0.105, 0.095], SKIN_D,
     skin(["spine_03", "neck_01", "Head"], 2.5), segs=10, caps=("none", "none"))

ZC = 1.71
blob(BODY, (0, -0.022, ZC), (0.128, 0.132, 0.132), SKIN, HEADW, segs=14, rings=9)
blob(BODY, (0, -0.068, ZC - 0.075), (0.140, 0.108, 0.072), SKIN, HEADW, segs=12, rings=6)        # the jutting lower jaw
blob(BODY, (0, -0.116, ZC + 0.038), (0.112, 0.048, 0.032), SKIN_D, HEADW, segs=10, rings=5)
for s in (1, -1):
    blob(BODY, (s * 0.048, -0.138, ZC + 0.010), (0.017, 0.012, 0.012), EYE, HEADW, segs=8, rings=5)
    spike(BODY, Vector((s * 0.108, 0.0, ZC + 0.0)), Vector((s * 0.185, 0.03, ZC + 0.055)), 0.034, SKIN_D, HEADW, segs=6)      # short ears
tube(BODY, [Vector((0, -0.135, ZC + 0.020)), Vector((0, -0.152, ZC - 0.020))], [0.028, 0.034], [0.024, 0.030], SKIN_D, HEADW, segs=8, hint=(1, 0, 0))
tube(BODY, [Vector((-0.075, -0.158, ZC - 0.068)), Vector((0, -0.180, ZC - 0.072)), Vector((0.075, -0.158, ZC - 0.068))], 0.012, 0.012, MOUTH, HEADW,
     segs=6, hint=(0, 0, 1), caps=("point", "point"), apex=0.01)
for s in (1, -1):                                   # big tusks curving up from the jaw
    b = Vector((s * 0.063, -0.170, ZC - 0.092))
    tube(BODY, [b, b + Vector((s * 0.012, -0.030, 0.045)), b + Vector((s * 0.022, -0.026, 0.104))], [0.022, 0.018, 0.005], [0.022, 0.018, 0.005],
         IVORY, HEADW, segs=7, hint=(1, 0, 0), caps=("flat", "point"), apex=0.02)
# the topknot: a band and a tail of hair falling back
tube(BODY, [Vector((0, 0.010, ZC + 0.110)), Vector((0, 0.012, ZC + 0.165))], [0.050, 0.038], [0.050, 0.038], RUST, HEADW, segs=9)
tube(BODY, [Vector((0, 0.012, ZC + 0.160)), Vector((0, 0.038, ZC + 0.230)), Vector((0, 0.105, ZC + 0.225)), Vector((0, 0.155, ZC + 0.135)), Vector((0, 0.170, ZC + 0.030))],
     [0.030, 0.050, 0.055, 0.038, 0.012], [0.030, 0.046, 0.048, 0.034, 0.012], HAIR, skin(["Head", "neck_01"], 3.0), segs=8, hint=(1, 0, 0), caps=("flat", "point"), apex=0.03)

paths = arms(BODY, [0.135, 0.130, 0.100, 0.090, 0.082, 0.068], lambda p, c, i, th: SKIN, segs=9)
fist(BODY, "l", 1, 0.078, SKIN_D)
FIST = fist(BODY, "r", -1, 0.082, SKIN_D)
legs(BODY, [0.140, 0.130, 0.098, 0.100, 0.082, 0.064], SKIN, segs=9)
boots(BODY, 0.096, HIDE_D, HIDE)

# hide and iron: a kilt of hide, a broad belt with skull-like studs, a strap across the chest, a single iron pauldron and fur on the other shoulder, iron cuffs
shell(BODY, TORSO, [0.93, 1.04], 0.032, HIDE_D)
for i in range(9):
    a = math.radians(i * 40 + 5)
    rx, ry, cy = torso_at(TORSO, 0.93)
    out = Vector((math.cos(a), math.sin(a), 0))
    p0 = Vector(((rx + 0.03) * math.cos(a), cy + (ry + 0.03) * math.sin(a), 0.95))
    ln = 0.34 if i % 2 else 0.27
    tube(BODY, [p0, p0 + out * 0.025 + Vector((0, 0, -ln * 0.5)), p0 + out * 0.04 + Vector((0, 0, -ln))], [0.075, 0.085, 0.055], [0.012, 0.012, 0.010],
         HIDE if i % 2 else FUR, skin(["pelvis", "thigh_l", "thigh_r"], 3.0), segs=4, hint=(-math.sin(a), math.cos(a), 0), caps=("flat", "point"), apex=0.05)
for k in range(3):
    blob(BODY, (-0.10 + 0.10 * k, -0.195 + abs(k - 1) * 0.022, 0.99), (0.026, 0.018, 0.026), IRON, skin(TORSO_BONES, 2.0), segs=6, rings=4)
tube(BODY, [Vector((0.24, -0.10, 1.47)), Vector((0.07, -0.19, 1.34)), Vector((-0.12, -0.185, 1.18)), Vector((-0.21, -0.11, 1.05))], 0.035, 0.012,
     HIDE_D, skin(TORSO_BONES, 2.0), segs=6, hint=(0, 0, 1))
u = head_of("upperarm_r")
blob(BODY, u + Vector((-0.02, 0.0, 0.085)), (0.170, 0.150, 0.080), IRON, skin(["clavicle_r", "upperarm_r"], 3.0), segs=10, rings=6)
for off in (Vector((-0.03, -0.06, 0.13)), Vector((-0.09, 0.0, 0.13)), Vector((-0.03, 0.06, 0.13))):
    spike(BODY, u + off, u + off + Vector((-0.035, 0.0, 0.115)), 0.032, IVORY, skin(["clavicle_r", "upperarm_r"], 3.0))
ul = head_of("upperarm_l")
blob(BODY, ul + Vector((0.03, 0.0, 0.070)), (0.145, 0.135, 0.065), FUR, skin(["clavicle_l", "upperarm_l"], 3.0), segs=9, rings=5)
for sd in ("l", "r"):
    tube(BODY, paths[sd][-5:-1], 0.098, 0.090, IRON_D, skin(ARM_BONES(sd), 3.0), segs=9, hint=(0, 0, 1))

d = Vector((0.0, -math.cos(math.radians(30)), math.sin(math.radians(30))))
WR = {"hand_r": 1.0}
n1 = Vector((1, 0, 0))
n2 = d.cross(n1).normalized()
if n2.z > 0:
    n2 = -n2                                        # the edge side: down and forward
CLEAVER = Builder("Cleaver")
tube(CLEAVER, [FIST - d * 0.20, FIST + d * 0.10], 0.034, 0.034, HIDE_D, WR, segs=8, hint=(1, 0, 0))
blob(CLEAVER, FIST - d * 0.22, (0.045, 0.045, 0.045), IRON_D, WR, segs=8, rings=5)
# the blade: a heavy slab, broad towards the tip, a flat tube with its wide axis along n2
bl = [FIST + d * 0.10, FIST + d * 0.26, FIST + d * 0.50, FIST + d * 0.66, FIST + d * 0.72]
tube(CLEAVER, [p + n2 * o for p, o in zip(bl, [0.0, 0.030, 0.060, 0.070, 0.030])], [0.017] * 5, [0.050, 0.100, 0.150, 0.140, 0.060],
     lambda p, c, i, th: IRON_D if math.sin(th) < -0.3 else IRON, WR, segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
AXE = Builder("Axe")
tube(AXE, [FIST - d * 0.30, FIST + d * 0.55], 0.036, 0.036, WOOD, WR, segs=8, hint=(1, 0, 0))
head = FIST + d * 0.55
for s in (1, -1):
    blade = [head + n2 * s * 0.03, head + n2 * s * 0.17, head + n2 * s * 0.30]
    tube(AXE, blade, [0.030, 0.015, 0.004], [0.060, 0.130, 0.190], lambda p, c, i, th: IRON_D if i == 0 else IRON, WR, segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
spike(AXE, head, head + d * 0.20, 0.035, IRON_D, WR)
blob(AXE, FIST - d * 0.32, (0.048, 0.048, 0.048), IRON_D, WR, segs=8, rings=5)

export("orc", [combine("Orc_Cleaver", BODY, CLEAVER), combine("Orc_Axe", BODY, AXE)], "ORC")
