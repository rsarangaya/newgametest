# Helpers for make_armour.py: build garments as flat-coloured meshes fitted to the player's own body and skeleton.
#
# The player (godot/models/player.glb) is imported as the base. Each garment is built from lofted rings (a body-shaped
# cylinder grid, tubes along the limbs), every face carries a palette SLOT (not a colour): the slot is stored in the vertex
# colour's red channel (slot / 10) so the game can recolour a set (tier 2) and drop detail faces (slot DETAIL and up) when
# they are not wanted. Skin weights are copied from the nearest body surface (the hoodie for the torso and arms, the trousers
# for the legs, the hand skin for the hands), or computed (skirts).
import bpy, bmesh, os, math
from mathutils import Vector, Matrix, Quaternion
from mathutils.kdtree import KDTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PLAYER = os.path.join(ROOT, 'godot', 'models', 'player.glb')
PLAIN_UV = (0.5, 0.36)         # a plain light patch of the hoodie texture (Blender's v up): flat parts sample it, so they shade like the rest
DETAIL = 8                     # slots >= this are tier-2 detail geometry (studs, embroidery): the game drops them for tier 1

def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def hexc(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

# ---------------------------------------------------------------- the body

class Body:
    def __init__(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=PLAYER)
        for o in list(bpy.data.objects):
            if o.name.startswith('Icosphere'):
                bpy.data.objects.remove(o, do_unlink=True)
        self.arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
        self.body = bpy.data.objects['Body']
        # the imported armature (and the body with it) is turned round in Blender's world: garments are designed in world
        # coordinates (the character faces -y, its left is +x) and stored in the body's own local space
        self.w2l = self.body.matrix_world.inverted()
        self.names = [g.name for g in self.body.vertex_groups]
        bones = self.arm.data.bones
        self.bone_pos = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in bones}
        # secondary (J_Sec_*) and hair bones have nothing driving them in the game: their weight goes to the nearest main bone
        self.remap = {}
        for b in bones:
            n = b.name
            while not n.startswith('J_Bip_') and bones[n].parent is not None:
                n = bones[n].parent.name
            self.remap[b.name] = n if n.startswith('J_Bip_') else 'J_Bip_C_Hips'
        me = self.body.data
        self.vgroups = []
        for v in me.vertices:
            d = {}
            for g in v.groups:
                b = self.remap.get(self.names[g.group], 'J_Bip_C_Hips')
                d[b] = d.get(b, 0.0) + g.weight
            self.vgroups.append(d)
        self.trees = {}
        sets = {'tops': lambda p, m: m == 1, 'legs': lambda p, m: m in (2, 3),
                'hands': lambda p, m: m == 0 and abs(p.x) > 0.55, 'skin': lambda p, m: m == 0}
        mat_of = {}
        for p in me.polygons:
            for i in p.vertices:
                mat_of[i] = p.material_index
        for k, fn in sets.items():
            idx = [i for i, v in enumerate(me.vertices) if fn(v.co, mat_of.get(i, -1))]
            t = KDTree(len(idx))
            for n, i in enumerate(idx):
                t.insert(me.vertices[i].co, i)
            t.balance()
            self.trees[k] = t

    def weights(self, tag, p, k=6):
        t = self.trees[tag]
        p = self.w2l @ p
        acc = {}
        tot = 0.0
        for co, i, d in t.find_n(p, k):
            w = 1.0 / (d + 0.006) ** 2
            tot += w
            for b, bw in self.vgroups[i].items():
                acc[b] = acc.get(b, 0.0) + w * bw
        top = sorted(acc.items(), key=lambda kv: -kv[1])[:4]
        s = sum(w for _, w in top) or 1.0
        return {b: w / s for b, w in top}

# ---------------------------------------------------------------- the mesh builder

class MB:
    """vertices with a skin tag, faces with a palette slot; grids and tubes are added by the helpers below"""
    def __init__(self, name):
        self.name = name
        self.v, self.vt, self.f, self.fs = [], [], [], []
        self.override = {}            # vertex -> {bone: weight}
        self.lin = set()              # indexes of the lining faces: a second surface, drawn without the outline pass
        self.uv = {}                  # face index -> one (u, v) per corner, for faces cut from the hoodie; the others get PLAIN_UV
        self.tag = 'tops'

    def vert(self, p, tag=None):
        self.v.append(Vector(p))
        self.vt.append(tag or self.tag)
        return len(self.v) - 1

    def face(self, idx, slot, axis=None, flip=False):
        if axis is not None:                      # make the face point away from the axis
            pts = [self.v[i] for i in idx]
            c = sum(pts, Vector()) / len(pts)
            n = (pts[1] - pts[0]).cross(pts[-1] - pts[0])
            if n.dot(c - axis(c)) < 0:
                idx = list(reversed(idx))
        elif flip:
            idx = list(reversed(idx))
        self.f.append(tuple(idx))
        self.fs.append(slot)

    def grid(self, P, slot_fn, wrap_i=False, skip=None, axis=None, tag=None, flip=False):
        """P[i][j]: points; quad (i,j) spans columns i, i+1 and rows j, j+1; slot_fn(i, j) -> slot or None (leave out)"""
        ni, nj = len(P), len(P[0])
        ids = [[self.vert(P[i][j], tag) for j in range(nj)] for i in range(ni)]
        for i in range(ni if wrap_i else ni - 1):
            i2 = (i + 1) % ni
            for j in range(nj - 1):
                if skip and skip(i, j):
                    continue
                s = slot_fn(i, j)
                if s is None:
                    continue
                q = (ids[i][j], ids[i2][j], ids[i2][j + 1], ids[i][j + 1])
                pts = [self.v[a] for a in q]
                area = (pts[1] - pts[0]).cross(pts[3] - pts[0]).length + (pts[1] - pts[2]).cross(pts[3] - pts[2]).length
                if area < 1e-8:
                    continue
                self.face(q, s, axis, flip)
        return ids

    def fan(self, ring_ids, centre, slot, axis=None, flip=False, tag=None):
        c = self.vert(centre, tag)
        n = len(ring_ids)
        for i in range(n):
            self.face((ring_ids[i], ring_ids[(i + 1) % n], c), slot, axis, flip)

    def box(self, centre, size, slot, tag=None, basis=None, bevel=0.0):
        """a cuboid (size = full x, y, z), optional rotation basis"""
        b = basis or Matrix.Identity(3)
        h = Vector(size) / 2
        pts = []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    pts.append(Vector(centre) + b @ Vector((sx * h.x, sy * h.y, sz * h.z)))
        ids = [self.vert(p, tag) for p in pts]
        def at(sx, sy, sz):
            return ids[((sx + 1) // 2) * 4 + ((sy + 1) // 2) * 2 + ((sz + 1) // 2)]
        cen = Vector(centre)
        for quad in (((-1, -1, -1), (-1, 1, -1), (-1, 1, 1), (-1, -1, 1)), ((1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)),
                     ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)), ((-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1)),
                     ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1)), ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))):
            self.face([at(*q) for q in quad], slot, axis=lambda p, c=cen: c)

    def sphere(self, centre, radii, slot, nu=8, nv=5, tag=None, upper_only=False):
        c = Vector(centre)
        rows = []
        v0 = nv // 2 if upper_only else 0
        for j in range(v0, nv + 1):
            th = math.pi * j / nv          # 0 = top
            ring = []
            for i in range(nu):
                ph = 2 * math.pi * i / nu
                p = c + Vector((radii[0] * math.sin(th) * math.cos(ph), radii[1] * math.sin(th) * math.sin(ph), radii[2] * math.cos(th)))
                ring.append(p)
            rows.append(ring)
        P = [[rows[j][i] for j in range(len(rows))] for i in range(nu)]
        return self.grid(P, lambda i, j: slot, wrap_i=True, axis=lambda p: c, tag=tag)


UV2_FN = None          # fn(tag, point) -> (u, v, period of u in metres); set for sets with mail

def merge_and_make(mb, body, slot_colours, shade_smooth=True):
    """build the Blender object: merged vertices, smooth shading, slot + preview colour attributes, skin weights"""
    # merge doubles ourselves so vertex tags and face slots survive
    key = {}
    remap = []
    nv, nt = [], []
    ovr = {}
    for oi, (p, t) in enumerate(zip(mb.v, mb.vt)):
        k = (round(p.x * 1e5), round(p.y * 1e5), round(p.z * 1e5), t)
        if k not in key:
            key[k] = len(nv)
            nv.append(p)
            nt.append(t)
        if oi in mb.override:
            ovr[key[k]] = mb.override[oi]
        remap.append(key[k])
    faces, slots, srcs, lins = [], [], [], []
    for fi, (f, s) in enumerate(zip(mb.f, mb.fs)):
        g = []
        for i in f:
            r = remap[i]
            if not g or g[-1] != r:
                g.append(r)
        if len(g) > 1 and g[0] == g[-1]:
            g.pop()
        if len(g) < 3 or len(set(g)) < 3:
            continue
        faces.append(tuple(g))
        slots.append(s)
        srcs.append((fi, len(g) == len(f)))
        lins.append(1 if fi in mb.lin else 0)
    me = bpy.data.meshes.new(mb.name)
    me.from_pydata([tuple(body.w2l @ v) for v in nv], [], faces)
    me.update()
    for p in me.polygons:
        p.use_smooth = shade_smooth
    for poly, l in zip(me.polygons, lins):
        poly.material_index = l
    uvl = me.uv_layers.new(name='UVMap')
    for poly, (fi, whole) in zip(me.polygons, srcs):
        cu = mb.uv.get(fi)
        for k, li in enumerate(poly.loop_indices):
            uvl.data[li].uv = cu[k] if (cu is not None and whole and len(cu) == len(poly.loop_indices)) else PLAIN_UV
    if UV2_FN is not None:
        # a second UV map at rest, in metres (round the part, along it): mail's rings are drawn from it, so they ride on the cloth
        # instead of swimming over it as the body bends
        uv2 = me.uv_layers.new(name='UV2')
        for poly in me.polygons:
            pts = [(nt[vi], nv[vi]) for vi in poly.vertices]
            cs = [UV2_FN(t, p_) for t, p_ in pts]
            per = cs[0][2]
            u0 = cs[0][0]
            for li, (u, v, _) in zip(poly.loop_indices, cs):
                while u - u0 > per / 2:
                    u -= per
                while u - u0 < -per / 2:
                    u += per
                uv2.data[li].uv = (u, v)
        me.uv_layers.active = me.uv_layers['UVMap']
    ob = bpy.data.objects.new(mb.name, me)
    bpy.context.collection.objects.link(ob)
    # colours per face corner: 'Slots' (exported: red = slot / 10) and 'Preview' (the palette's real colours)
    ca = me.color_attributes.new('Slots', 'FLOAT_COLOR', 'CORNER')
    cb = me.color_attributes.new('Preview', 'FLOAT_COLOR', 'CORNER')
    for poly, s in zip(me.polygons, slots):
        sc = slot_colours.get(s, (1, 0, 1))
        for li in poly.loop_indices:
            ca.data[li].color = (s / 10.0, 0.0, 0.0, 0.0)
            cb.data[li].color = (srgb_to_lin(sc[0]), srgb_to_lin(sc[1]), srgb_to_lin(sc[2]), 1.0)
    me.attributes.active_color = cb
    # weights
    groups = {}
    for i, (p, t) in enumerate(zip(nv, nt)):
        w = ovr.get(i)
        if w is None:
            fn = TAG_WEIGHTS.get(t)
            w = fn(body, p) if fn else body.weights(t, p)
        for b, bw in w.items():
            if bw < 0.01:
                continue
            g = groups.get(b) or ob.vertex_groups.new(name=b)
            groups[b] = g
            g.add([i], bw, 'REPLACE')
    ob.parent = body.arm
    ob.matrix_parent_inverse = body.body.matrix_parent_inverse.copy()
    ob.matrix_basis = body.body.matrix_basis.copy()
    mod = ob.modifiers.new('Armature', 'ARMATURE')
    mod.object = body.arm
    mat = bpy.data.materials.new('armour')
    mat.use_nodes = True
    mat.use_backface_culling = True
    me.materials.append(mat)
    if any(lins):
        mat2 = bpy.data.materials.new('armour_lining')
        mat2.use_nodes = True
        mat2.use_backface_culling = True
        me.materials.append(mat2)
    return ob

TAG_WEIGHTS = {}      # a vertex tag that is not a body tree: tag -> fn(body, point) -> {bone: weight}

# ---------------------------------------------------------------- shapes

def catmull(tab, z, col):
    """smooth interpolation of column `col` of a table of (z, ...) rows"""
    if z <= tab[0][0]:
        return tab[0][col]
    if z >= tab[-1][0]:
        return tab[-1][col]
    for k in range(len(tab) - 1):
        if tab[k][0] <= z <= tab[k + 1][0]:
            t = (z - tab[k][0]) / (tab[k + 1][0] - tab[k][0])
            p0 = tab[max(k - 1, 0)][col]
            p1, p2 = tab[k][col], tab[k + 1][col]
            p3 = tab[min(k + 2, len(tab) - 1)][col]
            return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)
    return tab[-1][col]

def sup(phi, a, bf, bb, n=2.6):
    """a point on the torso's cross-section (superellipse): phi 0 = front (-y), growing toward +x"""
    s, c = math.sin(phi), math.cos(phi)
    e = 2.0 / n
    x = a * math.copysign(abs(s) ** e, s)
    y = -bf * abs(c) ** e if c >= 0 else bb * abs(c) ** e
    return x, y

def cyl(mb, table, N, zfn, offfn, slot_fn, skip=None, tag=None, n_exp=2.6, extra_rows=0):
    """a garment around the torso/hips: table rows (z, cy, a, bf, bb); zfn(i, phi) -> the z of every row of column i (same count
    each column); offfn(z, phi, j) -> outward offset; slot_fn(i, j, phi, zs) -> slot or None"""
    P = []
    zcols = []
    for i in range(N):
        phi = 2 * math.pi * i / N
        zs = zfn(i, phi)
        zcols.append(zs)
        col = []
        for j, z in enumerate(zs):
            cy, a, bf, bb = (catmull(table, z, k) for k in (1, 2, 3, 4))
            o = offfn(z, phi, j)
            x, y = sup(phi, a + o, bf + o, bb + o, n_exp)
            col.append(Vector((x, cy + y, z)))
        P.append(col)
    def axis(p):
        return Vector((0, catmull(table, p.z, 1), p.z))
    ph = lambda i: 2 * math.pi * (i + 0.5) / N
    return mb.grid(P, lambda i, j: slot_fn(i, j, ph(i), zcols[i]), wrap_i=True, skip=skip, axis=axis, tag=tag), P

def polyline_axis(pts):
    def f(p):
        best, bd = pts[0], 1e9
        for a, b in zip(pts[:-1], pts[1:]):
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
            q = a + ab * t
            d = (p - q).length
            if d < bd:
                bd, best = d, q
        return best
    return f

def tube(mb, pts, radii, N, slot_fn, aspect=1.0, up=Vector((0, 0, 1)), tag=None, phase=0.0, skip=None, ovals=None):
    """rings along a path of centres; radii: one per ring (a number, or an (rx, ry) pair: across and along `up`);
    slot_fn(i, j) -> slot for the quad between rings j, j+1 at column i. Returns (ids, rings)"""
    nr = len(pts)
    P = [[None] * nr for _ in range(N)]
    for j in range(nr):
        if j == 0:
            t = pts[1] - pts[0]
        elif j == nr - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[j + 1] - pts[j - 1]
        t.normalize()
        u = up - t * up.dot(t)
        if u.length < 0.12:
            u = Vector((0, 1, 0)) - t * t.y
        u.normalize()
        s = t.cross(u)
        r = radii[j]
        rs, ru = (r, r) if not isinstance(r, tuple) else r
        for i in range(N):
            th = phase + 2 * math.pi * i / N
            P[i][j] = pts[j] + s * (math.cos(th) * rs * aspect) + u * (math.sin(th) * ru)
    ax = polyline_axis(pts)
    ids = mb.grid(P, slot_fn, wrap_i=True, skip=skip, axis=ax, tag=tag)
    return ids, P

def ring_ids(ids, j):
    return [ids[i][j] for i in range(len(ids))]

def lerp(a, b, t):
    return a + (b - a) * t

def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def ang_dist(a, b):
    d = (a - b + math.pi) % (2 * math.pi) - math.pi
    return abs(d)

# ---------------------------------------------------------------- output

def posed_preview(body, down=True):
    """arms down like the game's reference pose (the T-pose rotated about the forward axis)"""
    for side, s in (('L', 1), ('R', -1)):
        pb = body.arm.pose.bones.get('J_Bip_%s_UpperArm' % side)
        if pb:
            rest = pb.bone.matrix_local.to_3x3().inverted()
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = Quaternion(rest @ Vector((0, 1, 0)), s * math.radians(-77)) if down else Quaternion()

def hide_hoodie(body, hide_shoes=False, keep_tops=False):
    me = body.body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    kill = [] if keep_tops else [f for f in bm.faces if f.material_index == 1]
    if hide_shoes:
        kill += [f for f in bm.faces if f.material_index == 3]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(me)
    bm.free()

def render_setup(w=900, h=1100):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'VERTEX'
    sc.display.shading.show_cavity = False
    sc.display.shading.show_backface_culling = True
    sc.display.shading.show_object_outline = True
    sc.display.shading.object_outline_color = (0.05, 0.03, 0.06)
    sc.render.resolution_x = w
    sc.render.resolution_y = h
    sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new('w')
    sc.world.color = (0.55, 0.65, 0.82)
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    bpy.context.collection.objects.link(cam)
    sc.camera = cam
    return cam

def shoot(cam, loc, tgt, path, lens=60):
    cam.location = loc
    cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)

def export_glb(body, objs, path):
    for o in list(bpy.data.objects):
        o.select_set(False)
    for o in list(bpy.data.objects):
        if o.type == 'MESH' and o not in objs:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in objs:
        o.data.attributes.active_color = o.data.color_attributes['Slots']
        o.data.color_attributes.active_color = o.data.color_attributes['Slots']
        o.data.color_attributes.render_color_index = list(o.data.color_attributes.keys()).index('Slots')
    for pb in body.arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    body.arm.select_set(True)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body.arm
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_skins=True, export_animations=False,
                              export_yup=True, export_vertex_color='ACTIVE', export_normals=True)

# ---------------------------------------------------------------- analytic skin weights

def seg_blend(v, joints, widths, bones):
    """bones along a line (v grows along it); `joints` are the positions where one bone hands over to the next, blended over
    +-widths around each. Returns {bone: weight}."""
    w = {}
    n = len(bones)
    for i, b in enumerate(bones):
        lo = 1.0 if i == 0 else smoothstep(joints[i - 1] - widths[i - 1], joints[i - 1] + widths[i - 1], v)
        hi = 1.0 if i == n - 1 else 1.0 - smoothstep(joints[i] - widths[i], joints[i] + widths[i], v)
        if lo * hi > 0.001:
            w[b] = lo * hi
    return w

def arm_weights(side, follow=0.0):
    """a sleeve or bracer along the arm. Near the shoulder the weights are copied from the hoodie's own sleeve (its shoulder is
    tuned to the animation); further out they are computed along the arm: upper arm -> lower arm -> hand, blended over the joints
    (T-pose x runs along the arm). follow > 0 moves part of the upper arm's weight to the shoulder and chest (shoulder pieces)."""
    s = 'L' if side > 0 else 'R'
    def fn(body, p):
        x = abs(p.x)
        near = body.weights('tops', p)
        ana = seg_blend(x, [0.10, 0.355, 0.60], [0.075, 0.055, 0.035],
                        ['chest', 'J_Bip_%s_UpperArm' % s, 'J_Bip_%s_LowerArm' % s, 'J_Bip_%s_Hand' % s])
        c = ana.pop('chest', 0.0)
        if c > 0:
            ana['J_Bip_C_UpperChest'] = c
        t = smoothstep(0.10, 0.20, x)
        w = {}
        for b, v in near.items():
            w[b] = w.get(b, 0.0) + v * (1 - t)
        for b, v in ana.items():
            w[b] = w.get(b, 0.0) + v * t
        if follow > 0:
            ua = 'J_Bip_%s_UpperArm' % s
            moved = w.get(ua, 0.0) * follow
            if moved > 0:
                w[ua] -= moved
                w['J_Bip_C_UpperChest'] = w.get('J_Bip_C_UpperChest', 0.0) + moved * 0.5
                w['J_Bip_%s_Shoulder' % s] = w.get('J_Bip_%s_Shoulder' % s, 0.0) + moved * 0.5
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(v for _, v in top) or 1.0
        return {b: v / tot for b, v in top}
    return fn

TAG_WEIGHTS['armL'] = arm_weights(1)
TAG_WEIGHTS['armR'] = arm_weights(-1)
TAG_WEIGHTS['padL'] = arm_weights(1, 0.55)
TAG_WEIGHTS['padR'] = arm_weights(-1, 0.55)

def hem_weights(zt, zb, share=0.5, side_share=0.35):
    """torso garment hem: below zt the vertices lean toward the thigh on their side (front and back more than the sides), so a hem
    that hangs over the legs moves with them. Mixed into the nearest-surface weights."""
    def fn(body, p):
        w = body.weights('tops', p)
        m = share * smoothstep(zt, zb, p.z)
        if m <= 0.001:
            return w
        c = abs(math.cos(math.atan2(p.x, -(p.y - 0.01))))       # 1 at the front and back, 0 at the sides
        m *= side_share + (1 - side_share) * c
        th = 'J_Bip_%s_UpperLeg' % ('L' if p.x >= 0 else 'R')
        # the thigh follows the nearer leg, fading to the hips across the middle
        mid = smoothstep(0.0, 0.05, abs(p.x))
        out = {b: v * (1 - m * mid) for b, v in w.items()}
        out[th] = out.get(th, 0.0) + m * mid
        return out
    return fn

TAG_WEIGHTS['hem'] = hem_weights(1.0, 0.86)

# ---------------------------------------------------------------- small parts

def surf_pt(table, z, phi, off, n_exp=2.6):
    cy, a, bf, bb = (catmull(table, z, k) for k in (1, 2, 3, 4))
    x, y = sup(phi, a + off, bf + off, bb + off, n_exp)
    return Vector((x, cy + y, z))

def band(mb, table, zs, phis, off, slot, tag=None, thick=0.0, n_exp=2.6):
    """a strip lying on the torso: along phis (list of angles), between heights zs[k] (a pair per angle, or one z and a height)"""
    P = []
    for ph, (z0, z1) in zip(phis, zs):
        P.append([surf_pt(table, z0, ph, off, n_exp), surf_pt(table, z1, ph, off + thick, n_exp)])
    axis = lambda p: Vector((0, catmull(table, p.z, 1), p.z))
    return mb.grid(P, lambda i, j: slot, axis=axis, tag=tag)

def vstrip(mb, table, phi, z0, z1, width, off, slot, nz=3, tag=None, n_exp=2.6):
    """a narrow vertical strip on the torso at angle phi (width in radians)"""
    P = []
    for k in range(nz + 1):
        z = lerp(z0, z1, k / nz)
        P.append([surf_pt(table, z, phi - width / 2, off, n_exp), surf_pt(table, z, phi + width / 2, off, n_exp)])
    axis = lambda p: Vector((0, catmull(table, p.z, 1), p.z))
    return mb.grid(P, lambda i, j: slot, axis=axis, tag=tag)

def pyramid(mb, centre, direction, base, height, slot, tag=None):
    """a stud: four triangles up from a square base (no base face) pointing along `direction`"""
    d = Vector(direction).normalized()
    u = d.cross(Vector((0, 0, 1)))
    if u.length < 1e-3:
        u = Vector((1, 0, 0))
    u.normalize()
    v = d.cross(u)
    c = Vector(centre)
    h = base / 2
    corners = [c + u * h + v * h, c - u * h + v * h, c - u * h - v * h, c + u * h - v * h]
    ids = [mb.vert(p, tag) for p in corners]
    tip = mb.vert(c + d * height, tag)
    for k in range(4):
        mb.face((ids[k], ids[(k + 1) % 4], tip), slot, axis=lambda p, cc=c: cc)

def dome(mb, c, rx, ry, rz, zrim, N, rows, slot_fn, tag=None, off_fn=None):
    """a dome over the head: ellipsoid centred at c; zrim(phi) is the height of the rim at each angle (phi 0 = front);
    slot_fn(i, k) for the quad between rows k and k+1 (row 0 = the apex). Returns (ids, P)."""
    P = []
    for i in range(N):
        phi = 2 * math.pi * i / N
        th = math.asin(max(-1.0, min(1.0, (zrim(phi) - c.z) / rz)))
        col = []
        for k in range(rows + 1):
            e = lerp(math.pi / 2, th, k / rows)
            o = off_fn(phi, k) if off_fn else 0.0
            col.append(Vector((c.x + (rx + o) * math.cos(e) * math.sin(phi), c.y - (ry + o) * math.cos(e) * math.cos(phi), c.z + (rz + o) * math.sin(e))))
        P.append(col)
    return mb.grid(P, slot_fn, wrap_i=True, axis=lambda p: c, tag=tag), P

TAG_WEIGHTS['head'] = lambda body, p: {'J_Bip_C_Head': 1.0}


def add_surface(mb, body, mats, zmin, zmax, inflate, slot_fn, tag='surf', vert_off=None, dissolve=0.0, reshape=None, drop=None, uvs=False, smooth=0):
    """garment faces taken from the player's own body surface (material indexes `mats`, between zmin and zmax, cut cleanly at both),
    pushed out along the vertex normals by `inflate` (a number, or fn(point, normal) -> distance), with the body's own skin weights:
    it deforms exactly like the body underneath. slot_fn(centre, normal) -> slot for each face (None leaves it out).
    reshape(p, n) -> the new position (after the inflate); drop(centre, uv) -> True leaves a face out; uvs=True keeps the body's UVs
    (the hoodie's painted folds). Returns the number of faces."""
    me = body.body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    dl = bm.verts.layers.deform.active
    uvl = bm.loops.layers.uv.active
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in mats], context='FACES')
    # the glTF import splits vertices along UV seams: weld them, or pushing the surface out tears the seams open
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.00005)
    W = body.body.matrix_world
    for plane_z, keep_above in ((zmin, True), (zmax, False)):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, 0, plane_z), plane_no=(0, 0, 1), clear_inner=keep_above, clear_outer=not keep_above)
    if dissolve > 0:
        bmesh.ops.dissolve_limit(bm, angle_limit=dissolve, verts=bm.verts[:], edges=bm.edges[:], use_dissolve_boundaries=False)
    bm.normal_update()
    bm.verts.index_update()                 # the cuts and welds above leave stale numbers, and the tables below go by number
    idx = {}
    pos = {}
    for v in bm.verts:
        if not v.link_faces:
            continue
        p = W @ v.co
        n = (W.to_3x3() @ v.normal).normalized()
        d = inflate(p, n) if callable(inflate) else inflate
        q = p + n * d
        pos[v.index] = (q, reshape(q, n) - q if reshape else Vector())
    for it in range(smooth):                  # the reshape moves neighbours by different amounts: smooth the moves so the surface stays whole
        nd = {}
        for v in bm.verts:
            if v.index not in pos:
                continue
            ns = [pos[e.other_vert(v).index][1] for e in v.link_edges if e.other_vert(v).index in pos]
            mean = sum(ns, Vector()) / len(ns) if ns else pos[v.index][1]
            nd[v.index] = pos[v.index][1] * 0.4 + mean * 0.6
        pos = {k: (pos[k][0], nd[k]) for k in pos}
    for v in bm.verts:
        if not v.link_faces:
            continue
        q = pos[v.index][0] + pos[v.index][1]
        i = mb.vert(q, tag)
        idx[v.index] = i
        w = {}
        for gi, gw in v[dl].items():
            b = body.remap.get(body.names[gi], 'J_Bip_C_Hips')
            w[b] = w.get(b, 0.0) + gw
        top = sorted(w.items(), key=lambda kv: -kv[1])[:4]
        tot = sum(x for _, x in top) or 1.0
        mb.override[i] = {b: x / tot for b, x in top}
    n = 0
    for f in bm.faces:
        c = W @ f.calc_center_median()
        nrm = (W.to_3x3() @ f.normal).normalized()
        uv = [tuple(l[uvl].uv) for l in f.loops] if uvl else None
        if drop and drop(c, uv):
            continue
        s = slot_fn(c, nrm)
        if s is None:
            continue
        if uvs and uv:
            mb.uv[len(mb.f)] = uv
        mb.f.append(tuple(idx[v.index] for v in f.verts))
        mb.fs.append(s)
        n += 1
    bm.free()
    return n

def lining(mb, first, d=0.004, keep=None):
    """a thin inside layer for the faces from `first` on: copies reversed and pushed d inward, with the same skin weights, so an
    opening shows cloth and not the black outline shell behind it"""
    cache = {}
    def inner(i, n):
        k = (i, round(n.x, 2), round(n.y, 2), round(n.z, 2))
        if k not in cache:
            j = mb.vert(mb.v[i] - n * d, mb.vt[i])
            if i in mb.override:
                mb.override[j] = mb.override[i]
            cache[k] = j
        return cache[k]
    # quads become triangles first, so the inside folds along the same diagonal as the outside (else it pokes out mid-face)
    for fi in range(first, len(mb.f)):
        f = mb.f[fi]
        if len(f) == 4:
            mb.f[fi] = (f[0], f[1], f[2])
            mb.f.append((f[0], f[2], f[3]))
            mb.fs.append(mb.fs[fi])
            if fi in mb.uv:
                u = mb.uv[fi]
                mb.uv[fi] = [u[0], u[1], u[2]]
                mb.uv[len(mb.f) - 1] = [u[0], u[2], u[3]]
    for fi in range(first, len(mb.f)):
        f = mb.f[fi]
        if len(f) < 3:
            continue
        pts = [mb.v[i] for i in f]
        n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        if n.length < 1e-9:
            continue
        if keep and not keep(sum(pts, Vector()) / len(pts)):
            continue
        n.normalize()
        mb.lin.add(len(mb.f))
        mb.f.append(tuple(inner(i, n) for i in reversed(f)))
        mb.fs.append(mb.fs[fi] if mb.fs[fi] < DETAIL else 1)
