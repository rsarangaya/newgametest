# The Hill Giant (MX.2): the townsfolk rig made into a hulk (the game scales it to about 7 m): a huge belly and shoulders, long thick arms, short thick
# legs, big bare feet, a small bald head with one eye pushed forward, a loincloth, a rope belt, a crude hide over one shoulder, a bone necklace and a
# tree-trunk club in the right hand. Earthy skin. One mesh.
# Run: blender --background --python tools/blender/make_giant.py -- godot/models/folk_labourer.glb godot/assets/monsters/giant.glb
import os, sys, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from humanoid_lib import *

def point(p):
    x, y, z = p
    k = 1.5 if z > 0.9 else 1.6                     # broad shoulders, long arms, a wide stance
    if z <= 0.9:
        nz = z * 0.88                               # short legs...
    else:
        nz = 0.792 + (z - 0.9) * 1.12               # ...under a great trunk
    return Vector((x * k, y * 1.15, nz))
load_rig(point)

SKIN = (0.80, 0.63, 0.45, 1.0)
SKIN_D = (0.68, 0.51, 0.36, 1.0)
SKIN_L = (0.88, 0.73, 0.54, 1.0)
HIDE = (0.62, 0.52, 0.30, 0.0)
HIDE_D = (0.44, 0.36, 0.22, 0.0)
FUR = (0.68, 0.54, 0.37, 0.0)
ROPE = (0.72, 0.60, 0.38, 0.0)
BONE = (0.90, 0.85, 0.70, 0.0)
BARK = (0.56, 0.41, 0.27, 0.0)
BARK_D = (0.42, 0.30, 0.19, 0.0)
CUT = (0.74, 0.58, 0.36, 0.0)
EYE = (0.96, 0.92, 0.80, 0.0)
IRIS = (0.85, 0.45, 0.08, 0.0)
PUPIL = (0.04, 0.03, 0.02, 0.0)
MOUTH = (0.28, 0.08, 0.07, 0.0)

BODY = Builder("Giant")
HEADW = {"Head": 1.0}
TORSO = [(0.78, 0.270, 0.210, 0.030), (0.88, 0.335, 0.285, -0.035), (1.00, 0.370, 0.340, -0.080), (1.12, 0.345, 0.300, -0.060),
         (1.24, 0.385, 0.245, -0.010), (1.36, 0.455, 0.245, 0.030), (1.46, 0.420, 0.230, 0.055), (1.55, 0.260, 0.180, 0.060), (1.61, 0.130, 0.120, 0.035)]
torso(BODY, TORSO, lambda p, c, i, th: SKIN_L if (p.y < -0.12 and 0.85 < p.z < 1.16) else SKIN, segs=18)
blob(BODY, (0, -0.415, 0.985), (0.028, 0.014, 0.028), SKIN_D, skin(TORSO_BONES, 2.0), segs=7, rings=4)          # the navel
for s in (1, -1):                                   # a heavy chest
    blob(BODY, (s * 0.165, -0.165, 1.33), (0.165, 0.085, 0.100), SKIN, skin(TORSO_BONES, 2.0), segs=10, rings=6)
    blob(BODY, (s * 0.250, 0.035, 1.47), (0.190, 0.165, 0.110), SKIN, skin(["spine_03", "clavicle_l" if s > 0 else "clavicle_r"], 2.0), segs=10, rings=6)   # the hump
tube(BODY, [Vector((0, 0.040, 1.53)), Vector((0, -0.010, 1.60)), Vector((0, -0.055, 1.66))], [0.150, 0.110, 0.092], [0.150, 0.110, 0.092], SKIN_D,
     skin(["spine_03", "neck_01", "Head"], 2.5), segs=10, caps=("none", "none"))

# the small head, pushed forward: one great eye under a heavy brow, a wide mouth with two tusks
ZC = 1.73
YC = -0.075
blob(BODY, (0, YC, ZC), (0.118, 0.122, 0.118), SKIN, HEADW, segs=14, rings=9)
blob(BODY, (0, YC - 0.040, ZC - 0.068), (0.125, 0.095, 0.060), SKIN, HEADW, segs=12, rings=6)                    # jaw
blob(BODY, (0, YC - 0.095, ZC + 0.055), (0.105, 0.045, 0.030), SKIN_D, HEADW, segs=10, rings=5)                  # brow
blob(BODY, (0, YC - 0.103, ZC + 0.008), (0.047, 0.026, 0.038), EYE, HEADW, segs=12, rings=7)
blob(BODY, (0, YC - 0.127, ZC + 0.006), (0.022, 0.009, 0.022), IRIS, HEADW, segs=9, rings=5)
blob(BODY, (0, YC - 0.136, ZC + 0.006), (0.010, 0.004, 0.012), PUPIL, HEADW, segs=7, rings=4)
blob(BODY, (0, YC - 0.118, ZC - 0.036), (0.034, 0.026, 0.022), SKIN_D, HEADW, segs=8, rings=5)                   # a flat nose
tube(BODY, [Vector((-0.072, YC - 0.108, ZC - 0.066)), Vector((0, YC - 0.134, ZC - 0.072)), Vector((0.072, YC - 0.108, ZC - 0.066))], 0.012, 0.012, MOUTH,
     HEADW, segs=6, hint=(0, 0, 1), caps=("point", "point"), apex=0.01)
for s in (1, -1):
    b = Vector((s * 0.048, YC - 0.128, ZC - 0.078))
    spike(BODY, b, b + Vector((s * 0.008, -0.010, 0.050)), 0.014, BONE, HEADW)
    spike(BODY, Vector((s * 0.108, YC + 0.01, ZC)), Vector((s * 0.172, YC + 0.035, ZC + 0.040)), 0.034, SKIN_D, HEADW, segs=6)      # ears
for x, y, z, r in ((0.030, 0.000, 0.108, 0.030), (-0.045, 0.025, 0.100, 0.024), (0.000, 0.065, 0.085, 0.022)):          # lumps on the bald crown
    blob(BODY, (x, YC + y, ZC + z), (r, r, r * 0.8), SKIN_D, HEADW, segs=7, rings=4)

paths = arms(BODY, [0.175, 0.170, 0.128, 0.135, 0.128, 0.098], lambda p, c, i, th: SKIN, segs=10)
for sd, s in (("l", 1), ("r", -1)):
    u = head_of("upperarm_" + sd)
    blob(BODY, u + Vector((s * 0.02, 0.0, 0.02)), (0.200, 0.175, 0.150), SKIN, skin(["clavicle_" + sd, "upperarm_" + sd], 3.0), segs=11, rings=7)
FIST_L = fist(BODY, "l", 1, 0.105, SKIN_D)
FIST = fist(BODY, "r", -1, 0.110, SKIN_D)
legs(BODY, [0.205, 0.195, 0.140, 0.150, 0.122, 0.092], SKIN, segs=10)
boots(BODY, 0.125, SKIN_D, SKIN)                    # big bare feet, their soles on the ground
for sd, s in (("l", 1), ("r", -1)):
    tl = SEG["ball_" + sd][1]
    for k in (-1, 0, 1):
        blob(BODY, (tl.x + k * 0.072, tl.y - 0.035, 0.040), (0.040, 0.050, 0.038), SKIN_D, {"ball_" + sd: 1.0}, segs=7, rings=4)

# the loincloth and hide: a wrap round the hips, long flaps front and back, a rope belt, a hide slung over the left shoulder, a bone necklace, wrist wraps
shell(BODY, TORSO, [0.79, 0.88, 0.93], 0.026, HIDE_D, segs=18)
tube(BODY, [Vector((0, -0.285, 0.91)), Vector((0, -0.340, 0.68)), Vector((0, -0.335, 0.46))], [0.165, 0.150, 0.095], [0.016, 0.016, 0.012], HIDE,
     skin(["pelvis", "thigh_l", "thigh_r"], 2.0), segs=8, hint=(1, 0, 0), caps=("flat", "point"), apex=0.06)
tube(BODY, [Vector((0, 0.255, 0.91)), Vector((0, 0.290, 0.68)), Vector((0, 0.270, 0.50))], [0.190, 0.170, 0.110], [0.016, 0.016, 0.012], HIDE_D,
     skin(["pelvis", "thigh_l", "thigh_r"], 2.0), segs=8, hint=(1, 0, 0), caps=("flat", "point"), apex=0.06)
shell(BODY, TORSO, [0.895, 0.935], 0.045, ROPE, segs=18)
blob(BODY, (0.11, -0.400, 0.90), (0.045, 0.035, 0.045), ROPE, skin(TORSO_BONES, 2.0), segs=8, rings=5)
# the hide: a broad strap from the left shoulder to the right hip, front and back, and fur heaped on the shoulder
for side in (-1, 1):
    pts = []
    for x, z in ((0.30, 1.50), (0.15, 1.37), (-0.02, 1.22), (-0.18, 1.08), (-0.30, 0.95)):
        rx, ry, cy = torso_at(TORSO, z)
        c = math.sqrt(max(0.0, 1.0 - (x / rx) ** 2))
        pts.append(Vector((x, cy + side * (ry * c + 0.030), z)))
    tube(BODY, pts, 0.075, 0.020, HIDE, skin(TORSO_BONES, 2.0), segs=6, hint=(0, 0, 1))
ul = head_of("upperarm_l")
blob(BODY, ul + Vector((-0.02, 0.01, 0.135)), (0.215, 0.190, 0.085), FUR, skin(["clavicle_l", "upperarm_l"], 3.0), segs=10, rings=6)
for i in range(7):
    a = math.radians(-150 + i * 20)
    z = 1.50 - 0.075 * math.cos(math.radians((i - 3) * 30))
    rx, ry, cy = torso_at(TORSO, z)
    p = Vector(((rx * 0.55) * math.cos(a), cy + (ry + 0.045) * math.sin(a), z))
    spike(BODY, p + Vector((0, 0, 0.028)), p + Vector((0, -0.020, -0.060)), 0.022, BONE, skin(TORSO_BONES, 2.0))
for sd in ("l", "r"):
    tube(BODY, paths[sd][-4:-1], 0.142, 0.130, HIDE_D, skin(ARM_BONES(sd), 3.0), segs=10, hint=(0, 0, 1))

# the club: a young tree trunk, thick end out, with knots and broken branches. It leans along the arm so it hangs forward and down when the arm does
d = Vector((-0.50, -0.85, 0.12)).normalized()
WR = {"hand_r": 1.0}
pts = [FIST - d * 0.24, FIST + d * 0.05, FIST + d * 0.45, FIST + d * 0.85, FIST + d * 1.10]
tube(BODY, pts, [0.052, 0.060, 0.085, 0.140, 0.125], [0.052, 0.060, 0.085, 0.140, 0.125],
     lambda p, c, i, th: CUT if i == 0 else (BARK_D if int((th + i * 0.9) / (math.pi / 3)) % 2 else BARK), WR, segs=10, hint=(0, 0, 1))
n1 = d.orthogonal().normalized()
n2 = d.cross(n1).normalized()
for t, a, ln in ((0.55, 0.5, 0.13), (0.78, 2.6, 0.17), (0.92, 4.4, 0.15), (0.98, 1.3, 0.14), (0.68, 3.6, 0.12)):
    o = n1 * math.cos(a) + n2 * math.sin(a)
    base = FIST + d * t + o * 0.07
    tube(BODY, [base, base + o * ln + d * 0.04], [0.042, 0.026], [0.042, 0.026], lambda p, c, i, th: CUT if i == 1 else BARK_D, WR, segs=6, hint=(d.x, d.y, d.z))
blob(BODY, FIST + d * 1.09, (0.100, 0.100, 0.100), BARK, WR, segs=10, rings=6)

export("giant", [BODY], "GIANT")
