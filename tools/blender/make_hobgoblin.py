# The hobgoblin (MX.2): the goblin's kin on the townsfolk rig, upright and broad (about 1.7 m in the game), darker orange-green skin, an iron helmet and
# plates, a round wooden shield in the left hand and a sword or a mace in the right. Two complete meshes differing in the weapon (the game keeps one).
# Run: blender --background --python tools/blender/make_hobgoblin.py -- godot/models/folk_labourer.glb godot/assets/monsters/hobgoblin.glb
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from humanoid_lib import *

def point(p):
    x, y, z = p
    k = 1.0
    if z > 1.3:                                     # broad shoulders and long arms
        k = 1.18
    elif z > 0.9:
        k = 1.08
    else:
        k = 1.22
    return Vector((x * k, y, z))
load_rig(point)

SKIN = (0.66, 0.73, 0.30, 1.0)                      # orange-green, light enough to read in shade
SKIN_D = (0.54, 0.59, 0.22, 1.0)
CLOTH = (0.58, 0.42, 0.28, 0.0)
LEATHER = (0.70, 0.50, 0.31, 0.0)
LEATHER_D = (0.55, 0.38, 0.23, 0.0)
IRON = (0.76, 0.77, 0.80, 0.0)
IRON_D = (0.56, 0.58, 0.62, 0.0)
RIVET = (0.72, 0.66, 0.46, 0.0)
WOOD = (0.55, 0.37, 0.20, 0.0)
WOOD_D = (0.38, 0.24, 0.13, 0.0)
IVORY = (0.90, 0.84, 0.66, 0.0)
EYE = (0.98, 0.70, 0.12, 0.0)
PUPIL = (0.03, 0.02, 0.02, 0.0)
MOUTH = (0.22, 0.05, 0.06, 0.0)
RED = (0.50, 0.10, 0.08, 0.0)

BODY = Builder("Hob")
HEADW = {"Head": 1.0}
TORSO = [(0.90, 0.150, 0.115, 0.030), (0.99, 0.158, 0.120, 0.010), (1.08, 0.150, 0.110, -0.004), (1.20, 0.175, 0.120, -0.010),
         (1.33, 0.230, 0.140, 0.000), (1.43, 0.245, 0.135, 0.010), (1.50, 0.170, 0.105, 0.025), (1.55, 0.085, 0.080, 0.030)]
torso(BODY, TORSO, SKIN)
tube(BODY, [Vector((0, 0.03, 1.50)), Vector((0, 0.022, 1.57)), Vector((0, 0.012, 1.64))], [0.082, 0.070, 0.066], [0.082, 0.070, 0.066], SKIN_D,
     skin(["spine_03", "neck_01", "Head"], 2.5), segs=9, caps=("none", "none"))

# head: a heavy jaw, a brow, a hooked nose, small yellow eyes, two lower tusks and ears that stick out under the helmet
ZC = 1.71
blob(BODY, (0, -0.008, ZC), (0.118, 0.122, 0.135), SKIN, HEADW, segs=14, rings=9)
blob(BODY, (0, -0.040, ZC - 0.075), (0.105, 0.092, 0.058), SKIN, HEADW, segs=12, rings=6)       # jaw
blob(BODY, (0, -0.095, ZC + 0.035), (0.092, 0.042, 0.026), SKIN_D, HEADW, segs=10, rings=5)      # brow
for s in (1, -1):
    blob(BODY, (s * 0.043, -0.112, ZC + 0.006), (0.020, 0.014, 0.014), EYE, HEADW, segs=8, rings=5)
    blob(BODY, (s * 0.043, -0.125, ZC + 0.006), (0.006, 0.006, 0.010), PUPIL, HEADW, segs=6, rings=4)
tube(BODY, [Vector((0, -0.115, ZC + 0.020)), Vector((0, -0.142, ZC - 0.020)), Vector((0, -0.140, ZC - 0.045))], [0.016, 0.024, 0.014],
     [0.016, 0.024, 0.014], SKIN_D, HEADW, segs=7, hint=(1, 0, 0), caps=("flat", "point"), apex=0.01)
tube(BODY, [Vector((-0.055, -0.118, ZC - 0.064)), Vector((0, -0.132, ZC - 0.072)), Vector((0.055, -0.118, ZC - 0.064))], 0.008, 0.008, MOUTH, HEADW,
     segs=6, hint=(0, 0, 1), caps=("point", "point"), apex=0.008)
for s in (1, -1):
    b = Vector((s * 0.040, -0.122, ZC - 0.078))
    spike(BODY, b, b + Vector((s * 0.006, -0.012, 0.042)), 0.011, IVORY, HEADW)
    ear = [Vector((s * 0.112, 0.012, ZC - 0.02)), Vector((s * 0.175, 0.026, ZC + 0.01)), Vector((s * 0.235, 0.045, ZC + 0.055))]
    tube(BODY, subdivide(ear, 2), lerp_list([0.038, 0.032, 0.006], 5), lerp_list([0.012, 0.009, 0.003], 5), SKIN_D, HEADW, segs=7, hint=(0, 0, 1),
         caps=("flat", "point"), apex=0.02)
# the helmet: a dome with a brim, a nose bar and a red crest
tube(BODY, [Vector((0, -0.002, ZC + 0.042)), Vector((0, 0.0, ZC + 0.085)), Vector((0, 0.002, ZC + 0.130)), Vector((0, 0.004, ZC + 0.165))],
     [0.134, 0.124, 0.090, 0.030], [0.140, 0.130, 0.098, 0.034], IRON, HEADW, segs=14, hint=(1, 0, 0), caps=("flat", "point"), apex=0.02)
tube(BODY, [Vector((0, -0.002, ZC + 0.032)), Vector((0, -0.002, ZC + 0.058))], [0.142, 0.142], [0.148, 0.148], IRON_D, HEADW, segs=14, hint=(1, 0, 0), caps=("flat", "flat"))
tube(BODY, [Vector((0, -0.140, ZC + 0.055)), Vector((0, -0.150, ZC - 0.022))], 0.013, 0.008, IRON_D, HEADW, segs=6, hint=(1, 0, 0), caps=("flat", "flat"))
tube(BODY, [Vector((0, -0.090, ZC + 0.155)), Vector((0, 0.000, ZC + 0.212)), Vector((0, 0.095, ZC + 0.150))], [0.014, 0.020, 0.012], [0.028, 0.040, 0.024],
     RED, HEADW, segs=6, hint=(1, 0, 0), caps=("point", "point"), apex=0.02)

# arms, fists, legs, boots
paths = arms(BODY, [0.088, 0.082, 0.066, 0.058, 0.052, 0.045], lambda p, c, i, th: SKIN)
fist(BODY, "l", 1, 0.052, SKIN_D)
FIST = fist(BODY, "r", -1, 0.056, SKIN_D)
legs(BODY, [0.098, 0.090, 0.072, 0.070, 0.058, 0.048], CLOTH)
boots(BODY, 0.070, LEATHER_D, LEATHER)

# plates: a breastplate (front and back), a belt with a buckle, a kilt of leather strips, a pauldron on each shoulder and vambraces
shell(BODY, TORSO, [1.12, 1.22, 1.32, 1.43, 1.49], [0.016, 0.020, 0.022, 0.020, 0.014], lambda p, li, k: IRON if li < 4 else IRON_D)
shell(BODY, TORSO, [0.955, 1.02], 0.026, LEATHER_D)
blob(BODY, (0, -0.152, 0.988), (0.040, 0.016, 0.035), RIVET, skin(TORSO_BONES, 2.0), segs=8, rings=5)
for s in (1, -1):
    blob(BODY, (s * 0.06, -0.160, 1.30), (0.016, 0.010, 0.016), RIVET, skin(TORSO_BONES, 2.0), segs=6, rings=4)
for i in range(10):
    a = math.radians(i * 36 + 18)
    rx, ry, cy = torso_at(TORSO, 0.955)
    out = Vector((math.cos(a), math.sin(a), 0))
    p0 = Vector(((rx + 0.02) * math.cos(a), cy + (ry + 0.02) * math.sin(a), 0.965))
    tube(BODY, [p0, p0 + out * 0.016 + Vector((0, 0, -0.14)), p0 + out * 0.028 + Vector((0, 0, -0.27))], [0.048, 0.052, 0.038], [0.008, 0.008, 0.007],
         LEATHER if i % 2 else LEATHER_D, skin(["pelvis", "thigh_l", "thigh_r"], 3.0), segs=4, hint=(-math.sin(a), math.cos(a), 0), caps=("flat", "point"), apex=0.03)
for sd, s in (("l", 1), ("r", -1)):
    u = head_of("upperarm_" + sd)
    blob(BODY, u + Vector((s * 0.02, 0.0, 0.045)), (0.110, 0.098, 0.052), IRON, skin(["clavicle_" + sd, "upperarm_" + sd], 3.0), segs=10, rings=6)
    spike(BODY, u + Vector((s * 0.03, 0.0, 0.08)), u + Vector((s * 0.07, 0.0, 0.17)), 0.020, IRON_D, skin(["clavicle_" + sd, "upperarm_" + sd], 3.0))
    sub = paths[sd][-5:-1]
    tube(BODY, sub, 0.062, 0.058, IRON_D if sd == "l" else LEATHER, skin(ARM_BONES(sd), 3.0), segs=9, hint=(0, 0, 1), caps=("flat", "flat"))

# the round shield on the left hand, authored facing front (-y): the game sets the hand so it faces the foe while guarding
SH = Builder("Shield")
HL = {"hand_l": 1.0}
sc = head_of("hand_l") + Vector((0.02, -0.075, 0.0))
disc(SH, sc, (0, -1, 0), 0.315, 0.034, lambda p, c, i, th: WOOD if int(th / (math.pi / 4)) % 2 == 0 else WOOD_D, HL, segs=16)
disc(SH, sc + Vector((0, -0.016, 0)), (0, -1, 0), 0.338, 0.016, IRON_D, HL, segs=16)          # a rim a touch wider behind the face
disc(SH, sc + Vector((0, -0.028, 0)), (0, -1, 0), 0.29, 0.008, lambda p, c, i, th: WOOD if int(th / (math.pi / 4)) % 2 == 0 else WOOD_D, HL, segs=16)
blob(SH, sc + Vector((0, -0.045, 0)), (0.074, 0.044, 0.074), IRON, HL, segs=10, rings=6)
for k in range(8):
    a = k * math.pi / 4
    blob(SH, sc + Vector((math.cos(a) * 0.245, -0.034, math.sin(a) * 0.245)), (0.016, 0.012, 0.016), RIVET, HL, segs=6, rings=4)

# weapons, rigid on the right hand
d = Vector((0.0, -math.cos(math.radians(30)), math.sin(math.radians(30))))
WR = {"hand_r": 1.0}
SWORD = Builder("Sword")
tube(SWORD, [FIST - d * 0.12, FIST + d * 0.06], 0.022, 0.022, LEATHER_D, WR, segs=7, hint=(1, 0, 0))
blob(SWORD, FIST - d * 0.14, (0.030, 0.030, 0.030), IRON_D, WR, segs=8, rings=5)
n1 = Vector((1, 0, 0))
tube(SWORD, [FIST + d * 0.085 - n1 * 0.085, FIST + d * 0.085 + n1 * 0.085], 0.018, 0.018, IRON_D, WR, segs=6, hint=(0, 0, 1))
tube(SWORD, [FIST + d * 0.10, FIST + d * 0.34, FIST + d * 0.56, FIST + d * 0.66], [0.010, 0.010, 0.009, 0.003], [0.044, 0.048, 0.038, 0.004],
     IRON, WR, segs=6, hint=(1, 0, 0), caps=("flat", "point"), apex=0.03)
MACE = Builder("Mace")
tube(MACE, [FIST - d * 0.12, FIST + d * 0.44], 0.026, 0.026, WOOD_D, WR, segs=7, hint=(1, 0, 0))
head = FIST + d * 0.52
blob(MACE, head, (0.085, 0.085, 0.085), IRON_D, WR, segs=10, rings=7)
n2 = d.cross(n1).normalized()
for ax in (n1, -n1, n2, -n2, d, n1 * 0.7 + n2 * 0.7, -n1 * 0.7 - n2 * 0.7):
    spike(MACE, head + ax.normalized() * 0.075, head + ax.normalized() * 0.14, 0.022, IRON, WR)

export("hobgoblin", [combine("Hob_Sword", BODY, SH, SWORD), combine("Hob_Mace", BODY, SH, MACE)], "HOB")
