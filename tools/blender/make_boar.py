# The wild boar (MX.2): the wolf's mesh reshaped on the wolf armature (bulky shoulders and back, short legs, a low head, a short tail), with a snout
# disc, tusks and a ridge of bristles added as one extra mesh ("Boar_Trim", vertex colours). Bones move with the mesh by the same warp, so the wolf's
# clips still play; the Trot and Gallop are made again for the short legs by make_wolf_gait.py (pass it 0.72).
#   blender --background --python tools/blender/make_boar.py -- godot/assets/monsters/wolf.glb godot/assets/monsters/boar.glb
#   blender --background --python tools/blender/make_wolf_gait.py -- godot/assets/monsters/boar.glb godot/assets/monsters/boar.glb 0.72
import bpy, sys, math
from mathutils import Vector

IN, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=IN)
arm = bpy.data.objects["WolfArmature"]
wolf = bpy.data.objects["Wolf"]
for o in list(bpy.data.objects):
    if o not in (arm, wolf):
        bpy.data.objects.remove(o, do_unlink=True)

CY = 0.309                      # the wolf's centre line (blender y)

def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

def ramp(v, a, b):
    return smooth((v - a) / (b - a))

# world position of the wolf -> world position of the boar (front +x, z up)
def warp(p):
    x, y, z = p
    torso = ramp(x, -3.4, -2.2) * (1.0 - ramp(x, 1.7, 3.2))
    up = ramp(z, 1.4, 2.6)                     # the body, not the legs
    nz = z * 0.72 if z < 2.6 else z - 0.728    # short legs
    nz += 0.62 * torso * ramp(z, 2.7, 3.9) * math.exp(-((x - 0.5) / 2.2) ** 2)      # a hump of shoulder
    nz -= 0.30 * torso * ramp(z, 1.8, 2.3) * (1.0 - ramp(z, 2.3, 3.2))              # a deeper belly
    head = ramp(x, 1.6, 3.0)
    nz -= 0.80 * head * ramp(z, 2.3, 3.4)      # the head carried low
    wf = 1.0 + 0.62 * torso * up + 0.30 * head * up + 0.14 * (1.0 - up)
    ny = CY + (y - CY) * wf
    nx = x
    if x > 3.6:                                # a short blunt snout
        nx = 3.6 + (x - 3.6) * 0.72
    if x < -3.0:                               # a short tail, hanging
        k = ramp(x, -3.0, -3.8)
        nx = -3.0 + (x + 3.0) * 0.40
        nz += 0.0
        ny = CY + (y - CY) * (1.0 - 0.3 * k)
    return Vector((nx, ny, nz))

mw = wolf.matrix_world.copy()
imw = mw.inverted()
for v in wolf.data.vertices:
    v.co = imw @ warp(mw @ v.co)
wolf.data.update()

aw = arm.matrix_world.copy()
iaw = aw.inverted()
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
for eb in arm.data.edit_bones:
    eb.use_connect = False
for eb in arm.data.edit_bones:
    h, t, roll = eb.head.copy(), eb.tail.copy(), eb.roll
    eb.head = iaw @ warp(aw @ h)
    eb.tail = iaw @ warp(aw @ t)
    eb.roll = roll
bpy.ops.object.mode_set(mode='OBJECT')

# the trim: snout disc, tusks, bristles, small hooves
P, F, C, W = [], [], [], []
def vert(p, col, bone):
    P.append(p)
    C.append(col)
    W.append(bone)
    return len(P) - 1

def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def tube(path, radii, col, bone, segs=7, cap_end=True):
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = t.orthogonal().normalized()
        b = t.cross(a)
        rings.append([vert(p + (a * math.cos(k / segs * math.tau) + b * math.sin(k / segs * math.tau)) * radii[i], col, bone) for k in range(segs)])
    for i in range(len(rings) - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            F.append((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    c0 = vert(pts[0], col, bone)
    c1 = vert(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * (0.6 if cap_end else 0.0), col, bone)
    for k in range(segs):
        F.append((c0, rings[0][(k + 1) % segs], rings[0][k]))
        F.append((c1, rings[-1][k], rings[-1][(k + 1) % segs]))

verts = [mw @ v.co for v in wolf.data.vertices]
tipx = max(v.x for v in verts)
snout = [v for v in verts if v.x > tipx - 0.20]
sz = (min(v.z for v in snout) + max(v.z for v in snout)) * 0.5
print("BOAR snout tip", round(tipx, 2), round(sz, 2), "ground", round(min(v.z for v in verts), 3), "top", round(max(v.z for v in verts), 3))

SNOUT = (0.30, 0.15, 0.11, 0.0)
DARK = (0.14, 0.08, 0.06, 0.0)
IVORY = (0.93, 0.88, 0.70, 0.0)
BRISTLE = (0.13, 0.08, 0.06, 0.0)
# the nose disc on the end of the muzzle, two nostrils
tube([(tipx - 0.28, CY, sz), (tipx + 0.08, CY, sz)], [0.31, 0.31], SNOUT, "Bone.003", segs=10, cap_end=False)
for s in (1, -1):
    tube([(tipx + 0.05, CY + s * 0.14, sz), (tipx + 0.13, CY + s * 0.14, sz)], [0.09, 0.08], DARK, "Bone.003", segs=6)
    # tusks curving out and up from the jaw
    base = Vector((tipx - 0.55, CY + s * 0.34, sz - 0.28))
    tube([base, base + Vector((0.30, s * 0.20, 0.02)), base + Vector((0.45, s * 0.25, 0.34)), base + Vector((0.42, s * 0.24, 0.62))],
         [0.13, 0.11, 0.075, 0.02], IVORY, "Bone.003", segs=7)

# bristles down the neck and back: tall at the shoulder, shorter to the rump
def top_at(x):
    near = [v.z for v in verts if abs(v.x - x) < 0.30 and abs(v.y - CY) < 0.55]
    return max(near) if near else None

x = 2.3
while x > -2.6:
    z = top_at(x)
    if z is not None:
        ln = 0.26 + 0.34 * math.exp(-((x - 0.6) / 1.2) ** 2)
        bone = "Bone.002" if x > 1.6 else ("Bone.001" if x > -1.2 else "Bone")
        tube([(x, CY, z - 0.16), (x - ln * 0.55, CY, z - 0.16 + ln)], [0.11, 0.012], BRISTLE, bone, segs=4)
    x -= 0.27

mat = bpy.data.materials.new("boar_trim")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
outn = nt.nodes.new("ShaderNodeOutputMaterial")
bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
attr = nt.nodes.new("ShaderNodeVertexColor")
attr.layer_name = "Color"
nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
nt.links.new(bsdf.outputs["BSDF"], outn.inputs["Surface"])

me = bpy.data.meshes.new("Boar_Trim")
me.from_pydata([tuple(imw @ p) for p in P], [], F)
me.update()
for poly in me.polygons:
    poly.use_smooth = True
ca = me.color_attributes.new("Color", 'FLOAT_COLOR', 'POINT')
flat = []
for c in C:
    flat += [lin(c[0]), lin(c[1]), lin(c[2]), c[3]]
ca.data.foreach_set("color", flat)
me.materials.append(mat)
trim = bpy.data.objects.new("Boar_Trim", me)
bpy.context.collection.objects.link(trim)
groups = {}
for i, b in enumerate(W):
    if b not in groups:
        groups[b] = trim.vertex_groups.new(name=b)
    groups[b].add([i], 1.0, 'REPLACE')
trim.parent = arm
trim.matrix_parent_inverse = wolf.matrix_parent_inverse.copy()
trim.matrix_basis = wolf.matrix_basis.copy()
md = trim.modifiers.new("Armature", 'ARMATURE')
md.object = arm
wolf.name = "Boar"

# the wolf's own gaits do not fit the short legs: make_wolf_gait.py makes them again
for a in list(bpy.data.actions):
    if a.name.endswith("Trot") or a.name.endswith("Gallop"):
        bpy.data.actions.remove(a)

# eye position for monster.gd (skeleton space: forward, up, half the distance between the eyes), from the wolf's (2.55, 3.1, 0.24)
s = arm.scale.x
loc = arm.location
wx, wz, wy = loc.x + s * 2.55, loc.z + s * 3.1, CY + s * 0.24
q = warp(Vector((wx, wy, wz)))
print("BOAR eye_at", round((q.x - loc.x) / s, 3), round((q.z - loc.z) / s, 3), round((q.y - CY) / s, 3))

bpy.ops.object.select_all(action='SELECT')
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True, export_animation_mode='ACTIONS', export_skins=True, export_yup=True, export_vertex_color='ACTIVE')
tris = sum(len(p.vertices) - 2 for p in wolf.data.polygons) + sum(len(p.vertices) - 2 for p in trim.data.polygons)
print("BOAR tris", tris)
