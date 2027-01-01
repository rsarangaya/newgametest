# A goblin, built from nothing but the skeleton of the townsfolk models (godot/models/folk_*.glb, CC0 Quaternius rig, 65 bones):
# the bones keep their names and hierarchy (so every humanoid clip in godot/assets/anim still plays on it) but are moved to goblin
# proportions - a big head on a small wiry body, short legs, long thin arms. Every part of the body is generated here as a lofted
# tube or a blob, skinned to the nearest bones, and coloured per vertex (green skin, dirty brown rags, yellow eyes, ivory tusks),
# so the whole goblin is ONE surface with a single vertex-colour material (the game tints the skin per goblin, see toon.gdshaderinc:
# vertex alpha = "skin" mask). The file holds two complete goblins that differ only in the right-hand weapon (a crude club, a rusty
# knife), each ONE mesh with ONE surface; the game keeps one of them per goblin and frees the other.
# Run: blender --background --python tools/blender/make_goblin.py -- <godot/models/folk_labourer.glb> <godot/assets/monsters/goblin.glb>
import bpy, sys, os, math
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]

# ---------------------------------------------------------------- the rig, moved to goblin proportions
ZMAP = [(0, 0), (0.0865, 0.05), (0.542, 0.29), (0.949, 0.52), (0.971, 0.53), (1.072, 0.585), (1.178, 0.645), (1.311, 0.72),
        (1.456, 0.82), (1.495, 0.85), (1.521, 0.875), (1.6, 0.93), (1.683, 1.10), (2.0, 1.40)]
XMAP = [(0, 0), (0.031, 0.03), (0.192, 0.15), (0.443, 0.355), (0.683, 0.553), (0.728, 0.59), (0.907, 0.74), (1.3, 1.1)]

def pw(table, v):
    for (a0, b0), (a1, b1) in zip(table, table[1:]):
        if v <= a1:
            return b0 + (b1 - b0) * (v - a0) / (a1 - a0)
    return table[-1][1]

def goblin_point(p):
    x, y, z = p
    nz = pw(ZMAP, max(z, 0.0))
    nx = math.copysign(pw(XMAP, abs(x)), x) if z > 1.3 else x * 0.72      # arms and shoulders / legs and hips
    return Vector((nx, y * 0.9, nz))

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

clear()
bpy.ops.import_scene.gltf(filepath=SRC)
for o in list(bpy.data.objects):
    if o.type != 'ARMATURE':
        bpy.data.objects.remove(o, do_unlink=True)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
arm.name = "Rig"
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
for eb in arm.data.edit_bones:
    eb.use_connect = False
for eb in arm.data.edit_bones:
    h, t = goblin_point(eb.head), goblin_point(eb.tail)
    eb.head, eb.tail = h, t
bpy.ops.object.mode_set(mode='OBJECT')
SEG = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}

def head_of(n): return SEG[n][0]

# ---------------------------------------------------------------- palette (sRGB; the last number is the skin mask)
SKIN = (0.50, 0.68, 0.22, 1.0)
SKIN_D = (0.36, 0.52, 0.17, 1.0)            # ears, nose, brow, knuckles: darker
SKIN_L = (0.66, 0.76, 0.34, 1.0)            # belly
EAR_IN = (0.74, 0.55, 0.32, 1.0)
NOSE = (0.44, 0.50, 0.16, 1.0)
CLOTH = (0.52, 0.37, 0.20, 0.0)
CLOTH_D = (0.34, 0.23, 0.12, 0.0)
CLOTH_L = (0.64, 0.50, 0.29, 0.0)
LEATHER = (0.40, 0.27, 0.16, 0.0)
ROPE = (0.74, 0.62, 0.38, 0.0)
IVORY = (0.92, 0.86, 0.66, 0.0)
CLAW = (0.26, 0.22, 0.16, 0.0)
EYE = (0.98, 0.84, 0.10, 0.0)
PUPIL = (0.03, 0.02, 0.02, 0.0)
MOUTH = (0.26, 0.05, 0.07, 0.0)
HAIR = (0.13, 0.10, 0.07, 0.0)
WOOD = (0.60, 0.41, 0.23, 0.0)
WOOD_D = (0.40, 0.26, 0.14, 0.0)
IRON = (0.50, 0.49, 0.48, 0.0)
RUST = (0.68, 0.38, 0.22, 0.0)

def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))

def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

# ---------------------------------------------------------------- geometry builder
class Builder:
    def __init__(self, name):
        self.name = name
        self.P, self.F, self.C, self.W = [], [], [], []

    def vert(self, pos, col, wt):
        self.P.append((pos.x, pos.y, pos.z))
        self.C.append(col)
        self.W.append(wt)
        return len(self.P) - 1

def skin(names, power=3.0):
    def f(p):
        ws = {}
        for n in names:
            a, b = SEG[n]
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
            d = (p - (a + ab * t)).length
            ws[n] = 1.0 / (d + 0.02) ** power
        top = sorted(ws.items(), key=lambda kv: -kv[1])[:4]
        s = sum(w for _, w in top)
        return {n: w / s for n, w in top if w / s > 0.01}
    return f

def lerp_list(vals, n):
    # n values sampled along a list of control values
    out = []
    for i in range(n):
        t = i / max(n - 1, 1) * (len(vals) - 1)
        j = min(int(t), len(vals) - 2)
        out.append(vals[j] + (vals[j + 1] - vals[j]) * (t - j))
    return out

def subdivide(pts, per):
    out = []
    for a, b in zip(pts, pts[1:]):
        for i in range(per):
            out.append(a + (b - a) * (i / per))
    out.append(pts[-1])
    return out

def tube(B, path, rx, ry, col, wt, segs=8, hint=(1, 0, 0), caps=("flat", "flat"), apex=0.03, xf=None, post=None):
    P = [Vector(p) for p in path]
    n = len(P)
    if not isinstance(rx, (list, tuple)):
        rx = [rx] * n
    if not isinstance(ry, (list, tuple)):
        ry = [ry] * n
    T = []
    for i in range(n):
        t = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
        T.append(t)
    A = []
    cur = Vector(hint)
    for i in range(n):
        cur = cur - T[i] * cur.dot(T[i])
        if cur.length < 1e-6:
            cur = T[i].orthogonal()
        cur = cur.normalized()
        A.append(cur)
    def put(p, ctr, i, th):
        if xf:
            p, ctr = xf(p), xf(ctr)
        if post:
            p = post(p)
        c = col(p, ctr, i, th) if callable(col) else col
        w = wt(p) if callable(wt) else wt
        return B.vert(p, c, w)
    rings = []
    for i in range(n):
        b = T[i].cross(A[i])
        ring = []
        for k in range(segs):
            th = 2 * math.pi * k / segs
            p = P[i] + A[i] * (rx[i] * math.cos(th)) + b * (ry[i] * math.sin(th))
            ring.append(put(p, P[i], i, th))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            B.F.append((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    if caps[0] != "none":
        c = put(P[0] if caps[0] == "flat" else P[0] - T[0] * apex, P[0], 0, 0.0)
        for k in range(segs):
            B.F.append((c, rings[0][(k + 1) % segs], rings[0][k]))
    if caps[1] != "none":
        c = put(P[-1] if caps[1] == "flat" else P[-1] + T[-1] * apex, P[-1], n - 1, 0.0)
        for k in range(segs):
            B.F.append((c, rings[-1][k], rings[-1][(k + 1) % segs]))

def blob(B, center, r, col, wt, segs=10, rings=7, rot=None):
    # an ellipsoid with radii r = (x, y, z), its axes turned by the rotation matrix `rot`
    c = Vector(center)
    lat = [math.radians(-78 + 156 * i / (rings - 1)) for i in range(rings)]
    path = [Vector((0, 0, r[2] * math.sin(l))) for l in lat]
    rr = [math.cos(l) for l in lat]
    def xf(p):
        q = Vector((p.x * r[0], p.y * r[1], p.z))
        return c + (rot @ q if rot is not None else q)
    # the tube builder scales rx/ry itself: give it unit radii and let xf stretch x and y
    tube(B, path, rr, rr, col, wt, segs=segs, hint=(1, 0, 0), xf=xf)

def spike(B, base, tip, r, col, wt, segs=5):
    tube(B, [Vector(base), Vector(tip)], [r, r * 0.35], [r, r * 0.35], col, wt, segs=segs, hint=(0, 0, 1), caps=("flat", "point"), apex=r * 0.7)

# ---------------------------------------------------------------- the body
BODY = Builder("Goblin")
HEADW = {"Head": 1.0}
ZC = 1.12                                   # head centre height (eye level)

# torso: rings of (z, half width, half depth, centre y); front is -y
TORSO = [(0.505, 0.080, 0.062, 0.030), (0.55, 0.092, 0.072, 0.020), (0.60, 0.100, 0.085, 0.006), (0.66, 0.104, 0.092, -0.010),
         (0.72, 0.098, 0.084, -0.008), (0.78, 0.106, 0.074, 0.0), (0.83, 0.110, 0.068, 0.005), (0.865, 0.085, 0.055, 0.012),
         (0.89, 0.050, 0.045, 0.02)]
TORSO_BONES = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01"]

def torso_at(z):
    zs = [t[0] for t in TORSO]
    z = max(zs[0], min(zs[-1], z))
    for a, b in zip(TORSO, TORSO[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(1, 4))
    return TORSO[-1][1:]

def torso_col(p, ctr, i, th):
    c = SKIN
    front = p.y < ctr.y - 0.02
    if front and 0.55 < p.z < 0.72:
        c = mix(SKIN, SKIN_L, 0.9)            # a paler pot belly
    return c

tube(BODY, [Vector((0, t[3], t[0])) for t in TORSO], [t[1] for t in TORSO], [t[2] for t in TORSO], torso_col, skin(TORSO_BONES, 2.0), segs=14, hint=(1, 0, 0))
# neck
tube(BODY, [Vector((0, 0.03, 0.87)), Vector((0, 0.025, 0.93)), Vector((0, 0.01, 0.99))], [0.040, 0.036, 0.034], [0.040, 0.036, 0.034],
     SKIN, skin(["spine_03", "neck_01", "Head"], 2.5), segs=8, caps=("none", "none"))
# bony spine knobs down the hunched back
for z in (0.64, 0.70, 0.76, 0.82):
    r = torso_at(z)
    spike(BODY, Vector((0, r[2] + r[1] * 0.6 - 0.02 + 0.0, z)), Vector((0, r[2] + r[1] * 0.6 + 0.04, z + 0.035)), 0.016, SKIN_D, skin(TORSO_BONES, 2.0))

# ------------------------------------------------ the head
HP = [  # u (above head centre), half width, half depth, centre y
    (-0.190, 0.020, 0.030, -0.085), (-0.175, 0.050, 0.060, -0.078), (-0.150, 0.085, 0.082, -0.062), (-0.115, 0.118, 0.105, -0.040),
    (-0.070, 0.135, 0.118, -0.020), (-0.020, 0.145, 0.125, -0.008), (0.030, 0.148, 0.130, 0.0), (0.080, 0.145, 0.130, 0.005),
    (0.115, 0.130, 0.122, 0.008), (0.140, 0.095, 0.098, 0.010), (0.158, 0.050, 0.055, 0.012)]

def head_at(u):
    u = max(HP[0][0], min(HP[-1][0], u))
    for a, b in zip(HP, HP[1:]):
        if u <= b[0]:
            t = (u - a[0]) / (b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(1, 4))
    return HP[-1][1:]

def surf_y(x, u):
    rx, ry, cy = head_at(u)
    return cy - ry * math.sqrt(max(0.0, 1 - (x / rx) ** 2))

def bump(v, a, b, c):
    # 0 at a and c, 1 at b
    if v <= a or v >= c:
        return 0.0
    return (v - a) / (b - a) if v < b else (c - v) / (c - b)

def head_post(p):
    u = p.z - ZC
    x, y, z = p.x, p.y, p.z
    if y < -0.06:                                           # heavy brow ridge, cheek bones
        y -= 0.026 * bump(u, 0.030, 0.062, 0.100) * max(0.0, 1 - (x / 0.13) ** 2)
        y -= 0.010 * bump(u, -0.080, -0.045, -0.010) * bump(abs(x), 0.03, 0.085, 0.14)
    return Vector((x, y, z))

EYES = [(s * 0.066, -0.108, ZC + 0.018) for s in (1, -1)]

def head_col(p, ctr, i, th):
    u = p.z - ZC
    c = SKIN
    d = min((Vector(e) - p).length for e in EYES)           # shadowed sockets
    c = mix(c, SKIN_D, 1.0 - d / 0.075)
    if u > 0.03 and p.y < -0.05 and abs(p.x) < 0.12:        # the brow ridge is darker
        c = mix(c, SKIN_D, 0.6 * bump(u, 0.030, 0.062, 0.100))
    if u < -0.15:
        c = mix(c, SKIN_D, 0.3)
    return c

hz = [ZC + t[0] for t in HP]
tube(BODY, [Vector((0, t[3], ZC + t[0])) for t in HP], [t[1] for t in HP], [t[2] for t in HP], head_col, HEADW, segs=18,
     hint=(1, 0, 0), post=head_post)

# nose: a big hooked beak
NOSE_PTS = [((0, -0.128, ZC + 0.055), 0.022), ((0, -0.152, ZC + 0.025), 0.026), ((0, -0.188, ZC - 0.005), 0.030),
            ((0, -0.212, ZC - 0.040), 0.028), ((0, -0.208, ZC - 0.072), 0.020), ((0, -0.192, ZC - 0.090), 0.010)]
def nose_col(p, ctr, i, th):
    return mix(SKIN, NOSE, 0.25 + 0.75 * i / 5.0)
tube(BODY, [Vector(q[0]) for q in NOSE_PTS], [q[1] for q in NOSE_PTS], [q[1] * 0.92 for q in NOSE_PTS], nose_col, HEADW, segs=8,
     hint=(1, 0, 0), caps=("flat", "point"), apex=0.012)
for s in (1, -1):                                           # nostril wings
    blob(BODY, (s * 0.026, -0.178, ZC - 0.036), (0.016, 0.014, 0.014), NOSE, HEADW, segs=8, rings=5)

# eyes: big yellow, with a small slit pupil
def eye_col_for(ec):
    def f(p, ctr, i, th):
        d = (p - ec)
        d = d / max(d.length, 1e-6)
        if d.y < -0.70 and abs(d.x) < 0.30:
            return PUPIL
        return mix(EYE, (0.95, 0.60, 0.08, 0.0), max(0.0, -d.y) * -0.0 + (1 - abs(d.y)) * 0.55)
    return f
for e in EYES:
    ec = Vector(e)
    blob(BODY, e, (0.029, 0.028, 0.030), eye_col_for(ec), HEADW, segs=14, rings=9)

# brows: angry, low at the nose and rising to the temple
for s in (1, -1):
    pts = [Vector((s * 0.014, -0.140, ZC + 0.050)), Vector((s * 0.058, -0.143, ZC + 0.062)), Vector((s * 0.103, -0.122, ZC + 0.080)),
           Vector((s * 0.134, -0.080, ZC + 0.092))]
    tube(BODY, subdivide(pts, 2), lerp_list([0.018, 0.020, 0.018, 0.010], 7), lerp_list([0.015, 0.017, 0.015, 0.008], 7), SKIN_D, HEADW,
         segs=6, hint=(0, 0, 1), caps=("flat", "point"), apex=0.01)

# mouth: a wide grin with upturned corners, lips, tusks, small fangs and jagged teeth
UM = -0.108
def mouth_pt(x, dz=0.0, out=0.0):
    z = ZC + UM + 0.020 * (x / 0.09) ** 2 + dz
    return Vector((x, surf_y(x, z - ZC) - out, z))
xs = [i * 0.015 for i in range(-6, 7)]
tube(BODY, [mouth_pt(x, 0.0, 0.003) for x in xs], 0.008, 0.008, MOUTH, HEADW, segs=6, hint=(0, -1, 0), caps=("point", "point"), apex=0.008)
tube(BODY, [mouth_pt(x, 0.012, 0.001) for x in xs], 0.007, 0.007, SKIN_D, HEADW, segs=6, hint=(0, -1, 0), caps=("point", "point"), apex=0.008)
tube(BODY, [mouth_pt(x, -0.012, 0.001) for x in xs], 0.008, 0.008, SKIN_D, HEADW, segs=6, hint=(0, -1, 0), caps=("point", "point"), apex=0.008)
for s in (1, -1):
    b = mouth_pt(s * 0.050, -0.014, 0.0)                       # lower tusks, curving up past the lip
    t1 = b + Vector((s * 0.006, -0.012, 0.030))
    t2 = b + Vector((s * 0.010, -0.018, 0.062))
    tube(BODY, [b + Vector((0, 0.006, -0.006)), t1, t2], [0.011, 0.009, 0.0035], [0.011, 0.009, 0.0035], IVORY, HEADW, segs=6, hint=(1, 0, 0),
         caps=("flat", "point"), apex=0.012)
    b2 = mouth_pt(s * 0.027, 0.010, 0.0)                       # upper fangs
    spike(BODY, b2, b2 + Vector((0, -0.004, -0.026)), 0.006, IVORY, HEADW)
    for k in range(3):                                         # jagged little teeth along the lower lip
        x = s * (0.012 + 0.010 * k) if k < 2 else s * 0.074
        b3 = mouth_pt(x, -0.010, 0.0)
        spike(BODY, b3, b3 + Vector((0, -0.003, 0.014 if k < 2 else 0.018)), 0.0045, IVORY, HEADW, segs=4)

# long pointed ears sticking out sideways
for s in (1, -1):
    pts = [Vector((s * 0.125, 0.030, ZC - 0.015)), Vector((s * 0.190, 0.040, ZC + 0.000)), Vector((s * 0.270, 0.055, ZC + 0.035)),
           Vector((s * 0.345, 0.075, ZC + 0.085)), Vector((s * 0.405, 0.095, ZC + 0.140))]
    def ear_col(p, ctr, i, th):
        c = SKIN_D
        if p.y < ctr.y - 0.002 and i > 0:                         # the inner face turned forward
            c = mix(SKIN_D, EAR_IN, 0.6)
        return c
    tube(BODY, subdivide(pts, 2), lerp_list([0.050, 0.060, 0.052, 0.032, 0.008], 9), lerp_list([0.014, 0.012, 0.009, 0.006, 0.003], 9),
         ear_col, HEADW, segs=8, hint=(0, 0, 1), caps=("flat", "point"), apex=0.03)

# a scruffy tuft of hair
for (dx, dy, dz, ln) in [(0.0, 0.03, 0.05, 0.075), (0.03, 0.02, 0.05, 0.06), (-0.03, 0.02, 0.05, 0.065), (0.015, 0.05, 0.03, 0.06), (-0.02, 0.055, 0.025, 0.055)]:
    base = Vector((dx * 0.7, 0.01 + dy * 0.2, ZC + 0.150 - abs(dx) * 0.4))
    spike(BODY, base, base + Vector((dx, dy, dz)).normalized() * ln, 0.009, HAIR, HEADW, segs=4)

# ------------------------------------------------ arms and hands
def lim_prof(vals, n):
    return lerp_list(vals, n)

ARM_BONES = lambda s: ["clavicle_" + s, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, "spine_03"]
arm_paths = {}
for sd, s in (("l", 1), ("r", -1)):
    pts = [head_of("clavicle_" + sd), head_of("upperarm_" + sd), head_of("lowerarm_" + sd), head_of("hand_" + sd)]
    path = subdivide(pts, 3)
    arm_paths[sd] = path
    n = len(path)
    rad = lim_prof([0.040, 0.036, 0.030, 0.027, 0.024, 0.022], n)
    def arm_col(p, ctr, i, th, sd=sd):
        return SKIN_D if i > n - 3 else SKIN
    tube(BODY, path, rad, [r * 0.92 for r in rad], arm_col, skin(ARM_BONES(sd), 3.0), segs=8, hint=(0, 0, 1), caps=("flat", "none"))
    blob(BODY, head_of("lowerarm_" + sd) + Vector((0, 0.0, 0.0)), (0.030, 0.030, 0.030), SKIN_D, skin(ARM_BONES(sd), 3.0), segs=8, rings=5)   # bony elbow

def claw_hand(sd, s):
    h = head_of("hand_" + sd)
    hw = skin(["hand_" + sd])
    wt = {"hand_" + sd: 1.0}
    pc = h + Vector((s * 0.040, 0.0, 0.0))
    blob(BODY, pc, (0.034, 0.028, 0.017), SKIN_D, wt, segs=8, rings=5)
    for fy, ln, ang in ((-0.020, 0.075, -0.12), (0.0, 0.085, 0.0), (0.020, 0.072, 0.12)):
        a = pc + Vector((s * 0.026, fy, 0.0))
        m = a + Vector((s * ln * 0.55, fy * 0.4 + ang * 0.03, -0.004))
        e = a + Vector((s * ln, fy * 0.7 + ang * 0.1, -0.012))
        tube(BODY, [a, m, e], [0.0105, 0.0085, 0.0062], [0.0095, 0.0075, 0.0055], SKIN_D, wt, segs=5, hint=(0, 0, 1), caps=("flat", "flat"))
        spike(BODY, e, e + Vector((s * 0.022, ang * 0.02, -0.010)), 0.0058, CLAW, wt, segs=4)
    t0 = pc + Vector((s * 0.004, -0.020, -0.004))
    t1 = t0 + Vector((s * 0.022, -0.026, -0.004))
    t2 = t1 + Vector((s * 0.026, -0.018, -0.006))
    tube(BODY, [t0, t1, t2], [0.011, 0.0095, 0.0075], [0.010, 0.0085, 0.007], SKIN_D, wt, segs=5, hint=(0, 0, 1), caps=("flat", "flat"))
    spike(BODY, t2, t2 + Vector((s * 0.020, -0.012, -0.006)), 0.0058, CLAW, wt, segs=4)

def fist(sd, s):
    h = head_of("hand_" + sd)
    wt = {"hand_" + sd: 1.0}
    pc = h + Vector((s * 0.040, 0.0, 0.0))
    blob(BODY, pc, (0.040, 0.040, 0.036), SKIN_D, wt, segs=10, rings=7)
    for k in range(3):                                          # knuckles
        blob(BODY, pc + Vector((s * 0.014 * (k - 1) * 0.0, -0.034, 0.016 - 0.016 * k)), (0.014, 0.012, 0.012), SKIN_D, wt, segs=6, rings=4)
    return pc

if len(args) > 2 and args[2] == "bow":
    fist("l", 1)                                    # the archer's bow hand closes round the grip
else:
    claw_hand("l", 1)
FIST = fist("r", -1)

# ------------------------------------------------ legs and feet
LEG_BONES = lambda s: ["pelvis", "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s]
for sd, s in (("l", 1), ("r", -1)):
    pts = [head_of("thigh_" + sd), head_of("calf_" + sd), head_of("foot_" + sd)]
    path = subdivide(pts, 4)
    n = len(path)
    rad = lerp_list([0.056, 0.050, 0.040, 0.045, 0.034, 0.026], n)
    tube(BODY, path, rad, [r * 0.95 for r in rad], SKIN, skin(LEG_BONES(sd), 3.0), segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
    blob(BODY, head_of("calf_" + sd) + Vector((0, -0.02, 0)), (0.034, 0.030, 0.034), SKIN_D, skin(LEG_BONES(sd), 3.0), segs=8, rings=5)       # knobbly knee
    a, bl, tl = head_of("foot_" + sd), head_of("ball_" + sd), SEG["ball_" + sd][1]
    fw = skin(["calf_" + sd, "foot_" + sd, "ball_" + sd], 4.0)
    fpath = subdivide([a + Vector((0, 0.025, -0.012)), bl + Vector((0, 0.0, -0.002)), tl], 3)
    fn = len(fpath)
    tube(BODY, fpath, lerp_list([0.030, 0.034, 0.040, 0.034], fn), lerp_list([0.026, 0.022, 0.018, 0.014], fn), SKIN_D, fw, segs=7, hint=(1, 0, 0), caps=("flat", "flat"))
    for dx in (-0.024, 0.0, 0.024):                           # three toes with claws
        t0 = tl + Vector((dx * 0.8, 0.0, 0.0))
        t1 = tl + Vector((dx * 1.5, -0.040, -0.002))
        tube(BODY, [t0, t1], [0.012, 0.009], [0.011, 0.008], SKIN_D, fw, segs=5, hint=(0, 0, 1), caps=("flat", "flat"))
        spike(BODY, t1, t1 + Vector((dx * 0.3, -0.022, -0.002)), 0.0075, CLAW, fw, segs=4)

# ------------------------------------------------ rags and leather
TW = skin(TORSO_BONES, 2.0)
def shell(z_levels, off, col_fn, wt, segs=16, hem=None):
    # an open sleeve round the torso: z_levels bottom to top; `hem` gives each segment's bottom height
    rings = []
    for li, z in enumerate(z_levels):
        ring = []
        for k in range(segs):
            th = 2 * math.pi * k / segs
            zz = hem(k) if (li == 0 and hem) else z
            rx, ry, cy = torso_at(zz)
            o = off[li] if isinstance(off, list) else off
            ring.append(Vector(((rx + o) * math.cos(th), cy + (ry + o) * math.sin(th), zz)))
        rings.append(ring)
    return rings

def loft(B, rings, col, wt):
    segs = len(rings[0])
    ids = []
    for li, ring in enumerate(rings):
        row = []
        for k, p in enumerate(ring):
            c = col(p, li, k) if callable(col) else col
            w = wt(p) if callable(wt) else wt
            row.append(B.vert(p, c, w))
        ids.append(row)
    for li in range(len(rings) - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            B.F.append((ids[li][k], ids[li][k2], ids[li + 1][k2], ids[li + 1][k]))

HEMS = [0.455, 0.500, 0.430, 0.490, 0.440, 0.505, 0.425, 0.480, 0.465, 0.510, 0.435, 0.495, 0.450, 0.500, 0.420, 0.485]
tun = shell([0.50, 0.58, 0.67, 0.76, 0.845], [0.014, 0.014, 0.017, 0.016, 0.012], None, TW, segs=16, hem=lambda k: HEMS[k % 16])
loft(BODY, tun, lambda p, li, k: mix(CLOTH_D, CLOTH, li / 2.0) if li < 2 else (mix(CLOTH, CLOTH_L, 0.4) if (k % 5 == 1 and li == 3) else CLOTH), TW)
belt = shell([0.505, 0.545], [0.024, 0.024], None, TW, segs=16)
loft(BODY, belt, ROPE, TW)
LW = skin(["pelvis", "thigh_l", "thigh_r"], 3.0)
for ang, ln, wd in ((-90, 0.22, 0.034), (-58, 0.16, 0.030), (-122, 0.18, 0.030), (-26, 0.14, 0.030), (-154, 0.15, 0.030), (6, 0.17, 0.030),
                    (174, 0.16, 0.030), (58, 0.15, 0.030), (122, 0.19, 0.030), (90, 0.23, 0.034)):
    a = math.radians(ang)
    rx, ry, cy = torso_at(0.505)
    x0, y0 = (rx + 0.022) * math.cos(a), cy + (ry + 0.022) * math.sin(a)
    out = Vector((math.cos(a), math.sin(a), 0))
    tang = Vector((-math.sin(a), math.cos(a), 0))
    p0 = Vector((x0, y0, 0.50))
    p1 = p0 + out * 0.012 + Vector((0, 0, -ln * 0.5))
    p2 = p0 + out * 0.020 + Vector((0, 0, -ln))
    tube(BODY, [p0, p1, p2], [wd, wd * 1.1, wd * 0.8], [0.005, 0.006, 0.005], lambda p, c, i, th: mix(CLOTH, CLOTH_D, i / 2.0), LW, segs=4,
         hint=tuple(tang), caps=("flat", "point"), apex=0.035)
# leather scraps: a shoulder pad with a bone spike, wrist and ankle wraps
SP = skin(["clavicle_l", "upperarm_l", "spine_03"], 3.0)
blob(BODY, head_of("upperarm_l") + Vector((0.0, 0.0, 0.035)), (0.055, 0.045, 0.022), LEATHER, SP, segs=8, rings=5)
spike(BODY, head_of("upperarm_l") + Vector((0.0, 0.0, 0.05)), head_of("upperarm_l") + Vector((0.01, 0.01, 0.115)), 0.014, IVORY, SP, segs=5)
for sd in ("l", "r"):
    path = arm_paths[sd]
    sub = path[-5:-2]
    tube(BODY, sub, 0.031, 0.029, LEATHER, skin(ARM_BONES(sd), 3.0), segs=8, hint=(0, 0, 1), caps=("flat", "flat"))
    ft = head_of("calf_" + sd)
    low = [head_of("calf_" + sd) + (head_of("foot_" + sd) - head_of("calf_" + sd)) * t for t in (0.62, 0.78)]
    tube(BODY, low, 0.040, 0.040, LEATHER, skin(LEG_BONES(sd), 3.0), segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
# a strip of cloth over the right shoulder
rs = head_of("upperarm_r")
tube(BODY, [rs + Vector((0.01, 0.0, 0.03)), rs + Vector((0.04, 0.0, 0.0)), rs + Vector((0.05, -0.02, -0.07))], [0.03, 0.03, 0.025], [0.008, 0.008, 0.006],
     CLOTH_D, skin(["clavicle_r", "upperarm_r", "spine_03"], 3.0), segs=4, hint=(0, 1, 0), caps=("flat", "point"), apex=0.03)

# ---------------------------------------------------------------- weapons (rigid on the right hand)
d = Vector((0.0, -math.cos(math.radians(30)), math.sin(math.radians(30))))       # forward and up (a hanging arm keeps this)
WR = {"hand_r": 1.0}
CLUB = Builder("Goblin_Club")
cp = [FIST - d * 0.14, FIST - d * 0.04, FIST + d * 0.12, FIST + d * 0.26, FIST + d * 0.36, FIST + d * 0.44, FIST + d * 0.51, FIST + d * 0.55]
tube(CLUB, cp, [0.027, 0.020, 0.018, 0.024, 0.036, 0.050, 0.052, 0.040], [0.027, 0.020, 0.018, 0.024, 0.036, 0.050, 0.052, 0.040],
     lambda p, c, i, th: WOOD_D if i >= 4 else WOOD, WR, segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
n1 = Vector((1, 0, 0))
n2 = d.cross(n1).normalized()
for k, (ax, along) in enumerate(((n1, 0.44), (-n1, 0.48), (n2, 0.40), (-n2, 0.50), (n1 * 0.7 + n2 * 0.7, 0.52))):
    ctr = FIST + d * along
    spike(CLUB, ctr + ax * 0.040, ctr + ax * 0.082, 0.011, IRON, WR, segs=4)
KNIFE = Builder("Goblin_Knife")
kg = [FIST - d * 0.07, FIST + d * 0.0, FIST + d * 0.07]
tube(KNIFE, kg, [0.022, 0.017, 0.020], [0.022, 0.017, 0.020], LEATHER, WR, segs=7, hint=(1, 0, 0), caps=("flat", "flat"))
guard = FIST + d * 0.085
tube(KNIFE, [guard - n1 * 0.045, guard + n1 * 0.045], 0.011, 0.011, WOOD_D, WR, segs=5, hint=(0, 0, 1), caps=("flat", "flat"))
bl = [FIST + d * 0.095, FIST + d * 0.17, FIST + d * 0.25, FIST + d * 0.31, FIST + d * 0.355]
curve = [Vector((0, 0, 0)), Vector((0, 0, 0.006)), Vector((0, 0, 0.016)), Vector((0, 0, 0.030)), Vector((0, 0, 0.050))]
tube(KNIFE, [p + c for p, c in zip(bl, curve)], [0.0045, 0.0050, 0.0045, 0.0035, 0.002], [0.026, 0.028, 0.024, 0.016, 0.003],
     lambda p, c, i, th: mix(RUST, (0.62, 0.60, 0.58, 0.0), 0.15 + 0.2 * (i % 2)), WR, segs=6, hint=(1, 0, 0), caps=("flat", "point"), apex=0.02)

# ---------------------------------------------------------------- into Blender objects, exported as one GLB
mat = bpy.data.materials.new("goblin")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
outn = nt.nodes.new("ShaderNodeOutputMaterial")
bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
attr = nt.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
nt.links.new(bsdf.outputs["BSDF"], outn.inputs["Surface"])
bsdf.inputs["Roughness"].default_value = 0.9

def make_object(B):
    me = bpy.data.meshes.new(B.name)
    me.from_pydata(B.P, [], B.F)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
    flat = []
    for c in B.C:
        flat += [lin(c[0]), lin(c[1]), lin(c[2]), c[3]]
    ca.data.foreach_set("color", flat)
    me.materials.append(mat)
    ob = bpy.data.objects.new(B.name, me)
    bpy.context.collection.objects.link(ob)
    groups = {}
    for i, w in enumerate(B.W):
        for n, v in w.items():
            if n not in groups:
                groups[n] = ob.vertex_groups.new(name=n)
            groups[n].add([i], v, 'REPLACE')
    ob.parent = arm
    md = ob.modifiers.new("Armature", 'ARMATURE')
    md.object = arm
    return ob

def combine(name, a, b):
    # the body and a weapon as ONE mesh (one surface = one draw per goblin); the game keeps the one it picked
    c = Builder(name)
    c.P, c.C, c.W = a.P + b.P, a.C + b.C, a.W + b.W
    n = len(a.P)
    c.F = list(a.F) + [tuple(i + n for i in f) for f in b.F]
    return c

VARIANTS = [combine("Goblin_Club", BODY, CLUB), combine("Goblin_Knife", BODY, KNIFE)]
if len(args) > 2 and args[2] == "bow":        # the goblin archer (MX.2): one mesh, a short bow in the left hand and a quiver on the back
    BOW = Builder("Goblin_Bow")
    lh = head_of("hand_l") + Vector((0.035, 0.0, 0.0))
    HL = {"hand_l": 1.0}
    # the limbs curve away (+y, the back) from the grip; the bow lies along y so it hangs fore-and-aft in a lowered arm
    limbs = [lh + Vector((0, y, z)) for y, z in ((-0.33, 0.085), (-0.22, 0.035), (-0.09, 0.0), (0.0, -0.005), (0.09, 0.0), (0.22, 0.035), (0.33, 0.085))]
    tube(BOW, limbs, [0.007, 0.012, 0.016, 0.022, 0.016, 0.012, 0.007], [0.007, 0.012, 0.016, 0.022, 0.016, 0.012, 0.007],
         lambda p, c, i, th: LEATHER if i == 3 else WOOD, HL, segs=6, hint=(1, 0, 0), caps=("flat", "flat"))
    tube(BOW, [limbs[0], limbs[-1]], 0.0028, 0.0028, ROPE, HL, segs=4, hint=(1, 0, 0), caps=("flat", "flat"))
    q = skin(TORSO_BONES, 2.0)
    a, b = Vector((-0.07, 0.135, 0.60)), Vector((0.07, 0.150, 0.88))
    tube(BOW, [a, b], [0.035, 0.042], [0.030, 0.036], LEATHER, q, segs=8, hint=(1, 0, 0), caps=("flat", "flat"))
    for dx in (-0.022, 0.0, 0.022):
        s0 = b + Vector((dx, 0.0, 0.0))
        s1 = s0 + (b - a).normalized() * 0.13 + Vector((dx * 0.4, 0.0, 0.0))
        tube(BOW, [s0, s1], 0.0045, 0.0045, WOOD_D, q, segs=4, hint=(1, 0, 0), caps=("flat", "flat"))
        spike(BOW, s1 - (b - a).normalized() * 0.02, s1 + (b - a).normalized() * 0.045, 0.016, ROPE, q, segs=4)
    VARIANTS = [combine("Goblin_Bow", BODY, BOW)]
objs = [make_object(b) for b in VARIANTS]
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
for o in objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_animations=False, export_vertex_color='ACTIVE',)
for b in VARIANTS:
    print("GOBLIN", b.name, len(b.P), "verts", sum(len(f) - 2 for f in b.F), "tris")
print("GOBLIN size", os.path.getsize(OUT) // 1024, "KB")
