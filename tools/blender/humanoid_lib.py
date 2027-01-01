# Shared by make_hobgoblin.py and make_orc.py (the method of make_goblin.py): the townsfolk's humanoid rig (godot/models/folk_*.glb, CC0 Quaternius,
# same bone names, so every humanoid clip plays on it) moved to the creature's proportions, then the whole body generated as lofted tubes and blobs,
# skinned to the nearest bones and coloured per vertex (vertex alpha = "skin" mask, the game tints it). A weapon variant is one mesh = one draw.
import bpy, sys, os, math
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = args[0], args[1]

SEG = {}
arm = None

def load_rig(point):
    # import the rig and move every bone to the new proportions; `point` maps a rest position of the townsfolk rig
    global arm
    bpy.ops.wm.read_factory_settings(use_empty=True)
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
        h, t = point(eb.head), point(eb.tail)
        eb.head, eb.tail = h, t
    bpy.ops.object.mode_set(mode='OBJECT')
    SEG.clear()
    for b in arm.data.bones:
        SEG[b.name] = (b.head_local.copy(), b.tail_local.copy())

def head_of(n):
    return SEG[n][0]

def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))

def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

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

def tube(B, path, rx, ry, col, wt, segs=8, hint=(1, 0, 0), caps=("flat", "flat"), apex=0.03, xf=None):
    P = [Vector(p) for p in path]
    n = len(P)
    if not isinstance(rx, (list, tuple)):
        rx = [rx] * n
    if not isinstance(ry, (list, tuple)):
        ry = [ry] * n
    T = [(P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized() for i in range(n)]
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
    c = Vector(center)
    lat = [math.radians(-78 + 156 * i / (rings - 1)) for i in range(rings)]
    path = [Vector((0, 0, r[2] * math.sin(l))) for l in lat]
    rr = [math.cos(l) for l in lat]
    def xf(p):
        q = Vector((p.x * r[0], p.y * r[1], p.z))
        return c + (rot @ q if rot is not None else q)
    tube(B, path, rr, rr, col, wt, segs=segs, hint=(1, 0, 0), xf=xf)

def spike(B, base, tip, r, col, wt, segs=5):
    tube(B, [Vector(base), Vector(tip)], [r, r * 0.35], [r, r * 0.35], col, wt, segs=segs, hint=(0, 0, 1), caps=("flat", "point"), apex=r * 0.7)

# ---------------------------------------------------------------- a disc (shields, bosses): axis = its face's normal
def disc(B, center, axis, radius, thick, col, wt, segs=14, rim=None):
    c = Vector(center)
    n = Vector(axis).normalized()
    path = [c - n * thick * 0.5, c + n * thick * 0.5]
    tube(B, path, radius, radius, col, wt, segs=segs, hint=(1, 0, 0) if abs(n.x) < 0.9 else (0, 0, 1), caps=("flat", "flat"))

# ---------------------------------------------------------------- the humanoid body
TORSO_BONES = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01"]
ARM_BONES = lambda s: ["clavicle_" + s, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, "spine_03"]
LEG_BONES = lambda s: ["pelvis", "thigh_" + s, "calf_" + s, "foot_" + s, "ball_" + s]

def torso(B, table, col, segs=16):
    # table: (z, half width, half depth, centre y) from the hips up; front is -y
    tube(B, [Vector((0, t[3], t[0])) for t in table], [t[1] for t in table], [t[2] for t in table], col, skin(TORSO_BONES, 2.0), segs=segs, hint=(1, 0, 0))

def torso_at(table, z):
    z = max(table[0][0], min(table[-1][0], z))
    for a, b in zip(table, table[1:]):
        if z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * t for i in range(1, 4))
    return table[-1][1:]

def shell(B, table, zs, off, col, segs=16):
    # a sleeve round the torso (belt, breastplate, hide): an open loft at the torso's own radius plus `off`
    wt = skin(TORSO_BONES, 2.0)
    ids = []
    for li, z in enumerate(zs):
        rx, ry, cy = torso_at(table, z)
        o = off[li] if isinstance(off, list) else off
        row = []
        for k in range(segs):
            th = 2 * math.pi * k / segs
            p = Vector(((rx + o) * math.cos(th), cy + (ry + o) * math.sin(th), z))
            c = col(p, li, k) if callable(col) else col
            row.append(B.vert(p, c, wt(p)))
        ids.append(row)
    for li in range(len(zs) - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            B.F.append((ids[li][k], ids[li][k2], ids[li + 1][k2], ids[li + 1][k]))

def arms(B, radii, col, segs=8):
    paths = {}
    for sd, s in (("l", 1), ("r", -1)):
        pts = [head_of("clavicle_" + sd), head_of("upperarm_" + sd), head_of("lowerarm_" + sd), head_of("hand_" + sd)]
        path = subdivide(pts, 3)
        paths[sd] = path
        rad = lerp_list(radii, len(path))
        tube(B, path, rad, [r * 0.92 for r in rad], col, skin(ARM_BONES(sd), 3.0), segs=segs, hint=(0, 0, 1), caps=("flat", "none"))
    return paths

def fist(B, sd, s, r, col):
    h = head_of("hand_" + sd)
    wt = {"hand_" + sd: 1.0}
    pc = h + Vector((s * r, 0.0, 0.0))
    blob(B, pc, (r, r, r * 0.9), col, wt, segs=9, rings=6)
    for k in range(3):
        blob(B, pc + Vector((s * r * 0.15, -r * 0.85, r * 0.4 - r * 0.4 * k)), (r * 0.34, r * 0.3, r * 0.3), col, wt, segs=5, rings=4)
    return pc

def legs(B, radii, col, segs=8):
    for sd, s in (("l", 1), ("r", -1)):
        pts = [head_of("thigh_" + sd), head_of("calf_" + sd), head_of("foot_" + sd)]
        path = subdivide(pts, 4)
        rad = lerp_list(radii, len(path))
        tube(B, path, rad, [r * 0.95 for r in rad], col, skin(LEG_BONES(sd), 3.0), segs=segs, hint=(1, 0, 0), caps=("flat", "flat"))

def boots(B, r, col, shin_col):
    # a boot: a cuff up the lower shin and a foot lying on the ground (its sole at z 0)
    for sd, s in (("l", 1), ("r", -1)):
        a, b = head_of("calf_" + sd), head_of("foot_" + sd)
        low = [a + (b - a) * 0.55, a + (b - a) * 0.85, b]
        tube(B, low, [r * 1.05, r * 0.95, r * 0.95], [r * 1.05, r * 0.95, r * 0.95], shin_col, skin(LEG_BONES(sd), 3.0), segs=9, hint=(1, 0, 0), caps=("flat", "flat"))
        bl, tl = head_of("ball_" + sd), SEG["ball_" + sd][1]
        fw = skin(["calf_" + sd, "foot_" + sd, "ball_" + sd], 4.0)
        path = [Vector((b.x, b.y + r * 0.4, r * 0.75)), Vector((b.x, bl.y, r * 0.62)), Vector((b.x, tl.y - r * 0.2, r * 0.5))]
        tube(B, path, [r * 0.9, r * 1.0, r * 0.8], [r * 0.8, r * 0.62, r * 0.5], col, fw, segs=8, hint=(1, 0, 0), caps=("flat", "flat"))

# ---------------------------------------------------------------- into Blender objects and one GLB
def export(name, variants, tri_name):
    mat = bpy.data.materials.new(name)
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
    objs = []
    for B in variants:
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
        objs.append(ob)
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_animations=False, export_vertex_color='ACTIVE')
    for B in variants:
        print(tri_name, B.name, len(B.P), "verts", sum(len(f) - 2 for f in B.F), "tris")
    print(tri_name, "size", os.path.getsize(OUT) // 1024, "KB")

def combine(name, *parts):
    c = Builder(name)
    off = 0
    for a in parts:
        c.P += a.P
        c.C += a.C
        c.W += a.W
        c.F += [tuple(i + off for i in f) for f in a.F]
        off += len(a.P)
    return c
