# Armour pieces for the player, built on the player's own body and skeleton (godot/models/player.glb), one .glb per set:
# godot/models/armour_<set>.glb, each holding the set's pieces as skinned meshes (hide_body, hide_head, hide_hands, hide_feet). Every face has a
# palette slot in its vertex colour (see armour_lib.py); the game recolours a tier and drops the detail slots.
#   blender --background --python tools/blender/make_armour.py -- <set|all> [preview <png dir>] [export <glb dir>]   (export one set at a time: the file is named after the argument)
# Add a set: write a build function per piece (see build_hide_body), list the pieces in SETS with their palettes, and add the
# set to godot/scripts/armour.gd.
import bpy, sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, armour_lib
importlib.reload(armour_lib)
from armour_lib import *

argv = sys.argv[sys.argv.index('--') + 1:]
WHICH = argv[0]
PREVIEW = argv[argv.index('preview') + 1] if 'preview' in argv else None
EXPORT = argv[argv.index('export') + 1] if 'export' in argv else None

# the body's torso (z, centre y, half width, front depth, back depth), a slim anime build a little under the hoodie's size
TORSO = [
    (0.80, 0.016, 0.146, 0.116, 0.116), (0.92, 0.012, 0.142, 0.114, 0.110), (1.04, 0.007, 0.128, 0.110, 0.100),
    (1.12, 0.003, 0.110, 0.092, 0.090), (1.20, 0.000, 0.108, 0.082, 0.088), (1.30, 0.000, 0.118, 0.086, 0.090),
    (1.38, 0.002, 0.124, 0.088, 0.090), (1.44, 0.006, 0.104, 0.080, 0.080), (1.48, 0.008, 0.074, 0.068, 0.068),
    (1.56, 0.008, 0.060, 0.060, 0.060),
]

# arm centre line in the T-pose (shoulder, elbow, wrist), mirrored for the right arm with x -> -x
ARM = [Vector((0.075, -0.002, 1.404)), Vector((0.128, -0.004, 1.404)), Vector((0.348, -0.005, 1.394)), Vector((0.614, -0.026, 1.393))]

def arm_path(side, xs):
    """points along the left arm line at the given x values (a polyline through ARM), mirrored for side -1"""
    pts = []
    for x in xs:
        x = min(max(x, ARM[0].x), ARM[-1].x)
        for a, b in zip(ARM[:-1], ARM[1:]):
            if a.x <= x <= b.x:
                t = (x - a.x) / (b.x - a.x)
                p = a.lerp(b, t)
                break
        else:
            p = ARM[-1].copy()
        pts.append(Vector((p.x * side, p.y, p.z)))
    return pts

def body_slots(pal):
    return {i: hexc(h) for i, h in enumerate(pal)}

# ------------------------------------------------------------------ Hide
# slots: 0 leather, 1 linen (undershirt), 2 dark leather (trim, belt, shoulder pieces), 3 metal, 4 thread, 8 studs (tier 2)
HIDE_PAL = {1: ['a07040', 'f1e4c2', '5a3d26', 'a9adb5', 'd9c48a', '000000', '241d27', '000000', 'c9ccd6'],
            2: ['86613c', 'dfe2e8', '46301f', 'c2c6ce', 'e6c46a', '000000', '241d27', '000000', 'e0e3ea']}

def hoodie_drop(c, uv):
    """leave out the hoodie's hood and drawstrings (by where their UV islands are)"""
    u = sum(p[0] for p in uv) / len(uv)
    vt = 1.0 - sum(p[1] for p in uv) / len(uv)
    # the hood's UV island also holds the underside of the sleeves (low and out at the sides): leaving that out cut a slit along each sleeve
    # that opened into a ragged edge at the armpit, so only what is above the arm or near the middle counts as hood
    if 0.22 < u < 0.78 and vt < 0.34 and (c.z > 1.40 or abs(c.x) < 0.12):
        return True
    # the drawstrings hang at the front of the chest: the same UV band also holds the underside of the sleeves, which must stay (cutting
    # them left a slit and ragged edges along each sleeve and at the armpit)
    if (0.315 < u < 0.365 or 0.635 < u < 0.685) and 0.40 < vt < 0.66 and abs(c.x) < 0.12:
        return True
    return False

def torso_fit(p, grow):
    """pull a point on the hoodie's torso inside the torso table's cross-section grown by `grow`"""
    cy, a, bf, bb = (catmull(TORSO, p.z, k) for k in (1, 2, 3, 4))
    a += grow
    dy = p.y - cy
    b = (bf if dy < 0 else bb) + grow
    n = 2.6
    r = ((abs(p.x) / a) ** n + (abs(dy) / b) ** n) ** (1 / n)
    if r > 1.0:
        return Vector((p.x / r, cy + dy / r, p.z))
    return p

SLEEVE_R = [(0.0, 0.066), (0.10, 0.066), (0.20, 0.061), (0.30, 0.054), (0.40, 0.050), (0.50, 0.045), (0.62, 0.041)]

def sleeve_fit(p, grow, bell=0.0):
    """pull a point on the hoodie's sleeve toward the arm's axis to the sleeve radius (grown by `grow`); bell widens it toward the wrist"""
    ax = abs(p.x)
    side = 1.0 if p.x >= 0 else -1.0
    c = arm_path(side, [min(max(ax, 0.075), 0.614)])[0]
    d = Vector((0, p.y - c.y, p.z - c.z))
    r = catmull([(x, r_) for x, r_ in SLEEVE_R], ax, 1) + grow + bell * smoothstep(0.25, 0.6, ax)
    if d.length > r:
        d *= r / d.length
    return Vector((p.x, c.y + d.y, c.z + d.z))

def shirt_from_hoodie(mb, body, zmin, zmax, grow, slot, bell=0.0, cuff=None, torso_grow=None, drop_hood=True, xmax=None, xdrop=None, cdrop=None):
    """the hoodie's surface (continuous, its own skin weights and UVs), reshaped: torso pulled in to the table, sleeves to the arm radius.
    slot is a palette slot, or fn(centre, normal) -> slot; xmax leaves out the sleeve beyond that distance from the body's axis (short sleeves)"""
    tg = grow if torso_grow is None else torso_grow
    def shape(q, n):
        ax = abs(q.x)
        arm = smoothstep(0.125, 0.20, ax) if abs(q.z - 1.40) < 0.16 else 0.0
        t = torso_fit(q, tg(q.z) if callable(tg) else tg)
        s = sleeve_fit(q, grow, bell)
        return t.lerp(s, arm)
    def dropf(c, uv):
        if drop_hood and hoodie_drop(c, uv):
            return True
        if xdrop is not None and abs(c.x) < xdrop and c.z < 1.40:
            return True
        if cdrop is not None and cdrop(c):
            return True
        return xmax is not None and abs(c.x) > xmax
    sl = slot if callable(slot) else (lambda c, n: slot)
    return add_surface(mb, body, (1,), zmin, zmax, 0.0, sl, tag='tops', reshape=shape, drop=dropf, uvs=True, smooth=3)

def build_hide_body(body, tier=1):
    mb = MB('hide_body')
    mb.tag = 'tops'
    # ---- the undershirt: the hoodie's own surface (torso and sleeves as one skinned piece, with its painted folds), without the hood and
    # the drawstrings, pulled in to fit under the jerkin and down to the wrists
    shirt_from_hoodie(mb, body, 0.93, 1.53, 0.007, slot=1, torso_grow=-0.034)

    # ---- the jerkin: leather, armholes, a laced V neck, a belt, hem tabs
    W = 0.80                                          # half width of the armhole, radians of the torso's cross-section
    OFF = 0.022
    NJ = 28
    def top_of(phi):
        v = max(0.0, 1 - ang_dist(phi, 0) / 0.55)
        return 1.488 - 0.30 * v ** 1.2
    def column(i, phi):
        side = min(ang_dist(phi, math.pi / 2), ang_dist(phi, -math.pi / 2))
        mid = 1.385
        h = 0.075 * math.sqrt(max(0.0, 1 - (side / W) ** 2)) if side < W else 0.0
        top = top_of(phi)
        hem = 0.905 + (0.034 if i % 4 == 0 else 0.0)
        hb = min(mid - h, top)
        ht = min(mid + h, top)
        zs = [lerp(hem, hb, t) for t in (0, 0.05, 0.25, 0.40, 0.55, 0.70, 0.85, 1.0)]
        zs += [lerp(ht, top, t) for t in (0, 0.5, 1.0)]
        return zs
    def off(z, phi, j):
        flare = 0.014 * (1 - smoothstep(0.905, 1.1, z))
        raised = 0.004 if j in (0, 1, 10, 9) else 0.0
        return OFF + flare + raised
    def slot(i, j, phi, zs):
        side = min(ang_dist(phi, math.pi / 2), ang_dist(phi, -math.pi / 2))
        hole = side < W - 0.12
        vee = top_of(phi) < 1.38
        if j == 0:
            return 2
        if j == 6 and (hole or vee):
            return 2
        if j == 8 and hole:
            return 2
        if j == 9:
            return 2
        return 0
    cyl(mb, TORSO, NJ, column, off, slot, skip=lambda i, j: j == 7, tag='hem')
    # the V's lacing: cords across the opening
    for z in (1.22, 1.285, 1.35):
        vf = ((1.488 - z) / 0.30) ** (1 / 1.2)
        pe = 0.55 * (1 - vf) - 0.02
        phis = [pe * k / 4 for k in range(-4, 5)]
        band(mb, TORSO, [(z - 0.005, z + 0.005)] * len(phis), phis, 0.021, 4, tag='tops')
    # seams: the back and the yoke across the shoulders
    vstrip(mb, TORSO, math.pi, 0.92, 1.44, 0.07, OFF + 0.006, 2, nz=5, tag='hem')
    band(mb, TORSO, [(1.325, 1.355)] * 9, [math.pi + (k - 4) * 0.2 for k in range(9)], OFF + 0.005, 2, tag='tops')
    for sgn in (1, -1):
        vstrip(mb, TORSO, sgn * 0.62, 0.93, 1.1, 0.045, OFF + 0.006, 2, nz=2, tag='hem')

    # ---- belt, buckle, a pouch
    bz = [0.985, 0.993, 1.037, 1.045]
    bo = [0.026, 0.036, 0.036, 0.026]
    cyl(mb, TORSO, 24, lambda i, phi: bz, lambda z, phi, j: bo[j], lambda i, j, phi, zs: 2, tag='tops')
    front = surf_pt(TORSO, 1.015, 0.0, 0.04)
    mb.box(front + Vector((0, -0.004, 0)), (0.046, 0.010, 0.046), 3, tag='tops')
    mb.box(front + Vector((0, -0.010, 0)), (0.026, 0.008, 0.026), 2, tag='tops')
    mb.box(front + Vector((-0.045, -0.002, -0.035)), (0.020, 0.008, 0.075), 2, tag='tops')
    for sgn in (1,):
        p0 = surf_pt(TORSO, 0.955, sgn * 1.45, 0.05)
        mb.box(p0, (0.05, 0.075, 0.085), 0, tag='hem', basis=Matrix.Rotation(sgn * -0.2, 3, 'Z'))
        mb.box(p0 + Vector((sgn * 0.004, -0.006, 0.036)), (0.054, 0.08, 0.034), 2, tag='hem', basis=Matrix.Rotation(sgn * -0.2, 3, 'Z'))

    if tier >= 2:                                     # studs along the belt and on the shoulder plates
        for k in range(12):
            phi = 2 * math.pi * (k + 0.5) / 12
            if ang_dist(phi, 0) < 0.3:
                continue
            x, y = sup(phi, catmull(TORSO, 1.015, 2) + 0.037, catmull(TORSO, 1.015, 3) + 0.037, catmull(TORSO, 1.015, 4) + 0.037)
            n = Vector((x, y - catmull(TORSO, 1.015, 1), 0)).normalized()
            pyramid(mb, Vector((x, catmull(TORSO, 1.015, 1) + y, 1.015)), n, 0.014, 0.008, DETAIL, tag='tops')
    # ---- shoulder pieces: two overlapping leather plates over each shoulder
    for side in (1, -1):
        tg = 'padL' if side > 0 else 'padR'
        first_plate = len(mb.f)
        def plate(xs_, rs, ru, slot_main, rim):
            pts = arm_path(side, xs_)
            pts = [p + Vector((0, 0, 0.004)) for p in pts]
            radii = [(r + 0.007, u + 0.007) for r, u in zip(rs, ru)]          # clear of the shirt's sleeve under it (it poked through as ragged edges)
            ths = [2 * math.pi * i / 12 for i in range(12)]
            skip = lambda i, j: math.sin(ths[i] + math.pi / 12) < -0.45
            tube(mb, pts, radii, 12, lambda i, j: rim if (j == len(xs_) - 2 or j == 0) else slot_main, tag=tg, skip=skip)
        plate([0.085, 0.115, 0.15, 0.19], [0.071, 0.080, 0.082, 0.074], [0.075, 0.087, 0.090, 0.080], 0, 2)
        plate([0.165, 0.195, 0.23, 0.26], [0.066, 0.071, 0.070, 0.063], [0.071, 0.077, 0.075, 0.066], 2, 0)
        lining(mb, first_plate, 0.004)
    return mb


def head_liner(mb, c, zr, rx=0.112, ry=0.126, rz=0.108, drop=0.03):
    """a dark inner cap under a hat or hood, in the hair's colour: where the crown of the hair is left out, the scalp does not show"""
    dome(mb, c, rx, ry, rz, lambda phi: zr(phi) - drop, 16, 4, lambda i, k: 6, tag='head')

def build_hide_head(body, tier=1):
    mb = MB('hide_head')
    mb.tag = 'head'
    c = Vector((0.0, 0.002, 1.655))
    zr = lambda phi: 1.713 - 0.040 * math.sin(phi) ** 2 * 0.0 - 0.035 * abs(math.sin(phi)) - 0.030 * max(0.0, -math.cos(phi))
    N, R = 16, 6
    def slot(i, k):
        return 2 if k >= R - 1 else 0
    def off(phi, k):
        return 0.004 if k >= R - 1 else 0.0
    dome(mb, c, 0.119, 0.136, 0.118, zr, N, R, slot, tag='head', off_fn=off)
    head_liner(mb, c, zr, drop=0.008)
    # a short peak over the brow
    P = []
    for k in range(-4, 5):
        phi = k * 0.17
        x0 = 0.119 * math.sin(phi)
        y0 = c.y - 0.140 * math.cos(phi)
        z0 = zr(phi) + 0.002
        out = Vector((math.sin(phi) * 0.5, -math.cos(phi), 0)).normalized()
        w = 1 - (abs(k) / 4.5) ** 2
        P.append([Vector((x0, y0, z0)), Vector((x0, y0, z0)) + out * (0.045 * w) + Vector((0, 0, -0.004 * w + 0.010 * w))])
    mb.grid(P, lambda i, j: 2, axis=lambda p: c, tag='head')
    if tier >= 1:
        for k in range(10):
            phi = 2 * math.pi * (k + 0.5) / 10
            if abs(math.sin(phi)) > 0.95 and math.cos(phi) > 0.2:
                continue
            p0 = Vector((0.119 * math.sin(phi), c.y - 0.140 * math.cos(phi), zr(phi) + 0.011))
            n = Vector((math.sin(phi), -math.cos(phi), 0.15)).normalized()
            pyramid(mb, p0 + n * 0.006, n, 0.011, 0.007, DETAIL, tag='head')
    return mb

def build_hide_hands(body, tier=1):
    mb = MB('hide_hands')
    for side in (1, -1):
        tg = 'armL' if side > 0 else 'armR'
        # bracer over the sleeve's wrist: leather with two straps
        xs = [0.452, 0.47, 0.52, 0.565, 0.60, 0.614]
        rad = [catmull(SLEEVE_R, x, 1) + 0.020 for x in xs]
        rad[0] += 0.004
        rad[-1] += 0.003
        def bs(i, j):
            return 2 if j in (0, 4) else (2 if j == 2 else 0)
        tube(mb, arm_path(side, xs), rad, 10, bs, tag=tg)
        # a buckle plate on the outer side and studs (tier 2)
        p = arm_path(side, [0.54])[0] + Vector((0, 0, catmull(SLEEVE_R, 0.54, 1) + 0.021))
        mb.box(p, (0.022, 0.018, 0.006), 3, tag=tg)
        for x in (0.485, 0.5, 0.58):
            pp = arm_path(side, [x])[0]
            for k in range(3):
                th = math.radians(60 + 60 * k)
                n = Vector((0, math.cos(th), math.sin(th)))
                pyramid(mb, pp + n * (catmull(SLEEVE_R, x, 1) + 0.020), n, 0.008, 0.006, DETAIL, tag=tg)
        # fingerless glove: wrist to knuckles, flat
        gx = [0.596, 0.618, 0.65, 0.68, 0.700]
        ctr = [Vector((side * x, -0.030, 1.393)) for x in gx]
        gr = [(0.041, 0.028), (0.044, 0.025), (0.046, 0.021), (0.046, 0.018), (0.043, 0.017)]
        tube(mb, ctr, gr, 10, lambda i, j: 2 if j == len(gx) - 2 else 0, tag=tg, up=Vector((0, 0, 1)))
    return mb

def leg_ring(body, side, z, n, off):
    """a ring round the player's lower leg at height z: the trousers' own outline there (farthest point in each direction), plus off"""
    me, W = body.body.data, body.body.matrix_world
    if not hasattr(body, 'leg_pts'):
        ids = {i for p in me.polygons if p.material_index == 2 for i in p.vertices}
        pts = [W @ me.vertices[i].co for i in ids]
        body.leg_pts = pts
    near = [p for p in body.leg_pts if p.x * side > 0 and abs(p.z - z) < 0.05]
    c = sum(near, Vector()) / len(near)
    out = []
    for k in range(n):
        d = Vector((math.cos(2 * math.pi * k / n), math.sin(2 * math.pi * k / n), 0))
        out.append(Vector((c.x, c.y, z)) + d * (max((p - c).dot(d) for p in near) + off))
    return out, Vector((c.x, c.y, z))

def shoe(mb, body, off, upper, sole, outline=True):
    """the player's own shoe pushed out, and a second skin just under it without an outline, so its seams do not show as black cuts"""
    cut = lambda c, n: sole if (n.z < -0.55 or c.z < 0.014) else upper
    first0 = len(mb.f)
    # the shoe's sole and upper are separate shells that nearly touch: pushed out along their own normals they pull apart into thin slits
    # (the ink outline showed through as dark lines), so the push is kept small (the player's own shoe is hidden under this one)
    add_surface(mb, body, (3,), -1.0, 1.0, off, cut, tag='legs', dissolve=0.1)
    first = len(mb.f)
    add_surface(mb, body, (3,), -1.0, 1.0, off - 0.003, cut, tag='legs', dissolve=0.1)
    mb.lin.update(range(first, len(mb.f)) if outline else range(first0, len(mb.f)))        # outline=False: no ink line on the shoe at all (its seams show as slits)

def build_hide_feet(body, tier=1):
    """tall boots: a shaft fitted round the lower leg, a folded cuff, a strap, and the player's own shoe as the foot"""
    mb = MB('hide_feet')
    n = 12
    rows = [(0.065, 0.004), (0.11, 0.008), (0.20, 0.009), (0.285, 0.010), (0.287, 0.016), (0.315, 0.016), (0.317, 0.010), (0.40, 0.012), (0.402, 0.024), (0.462, 0.027), (0.464, 0.006)]
    slots = {4: 2, 5: 2, 3: 2, 7: 2, 8: 2, 9: 2}
    for side in (1, -1):
        rings = [leg_ring(body, side, z, n, off) for z, off in rows]
        P = [[rings[j][0][i] for j in range(len(rows))] for i in range(n)]
        axis = polyline_axis([r[1] for r in rings])
        ids = mb.grid(P, lambda i, j: slots.get(j, 0), wrap_i=True, axis=axis, tag='legs')
        s = 'L' if side > 0 else 'R'
        for col in ids:
            for v in col:
                f = 1 - smoothstep(0.06, 0.14, mb.v[v].z)             # the ankle bends with the foot, the rest is the shin's
                mb.override[v] = {'J_Bip_%s_LowerLeg' % s: 1 - 0.6 * f, 'J_Bip_%s_Foot' % s: 0.6 * f}
    shoe(mb, body, 0.004, 0, 2)
    return mb

# ------------------------------------------------------------------ sets

# ------------------------------------------------------------------ Linen
# slots: 0 robe cloth, 1 inner cloth, 2 trim, 3 sash, 4 clasp, 5 skin (bare feet), 8 embroidery (tier 2, Silk)
LINEN_PAL = {1: ['f1e0b4', 'f3ead2', '7f9bb8', '8a4452', 'd6b96a', 'b69a6e', '241d27', '5d4b38', 'e8d48c'],
             2: ['d4cce8', 'ece8f4', '7f6db0', 'b0903f', 'e8d48a', 'b69a6e', '241d27', '5d4b38', 'f3e3a0']}

SKIRT = [(0.34, 0.030, 0.205, 0.175, 0.185), (0.50, 0.030, 0.200, 0.172, 0.182), (0.65, 0.030, 0.185, 0.160, 0.170), (0.80, 0.030, 0.165, 0.142, 0.150),
         (0.92, 0.025, 0.148, 0.128, 0.130), (1.02, 0.020, 0.136, 0.118, 0.118)]

PLEATS = 11

def robe_skirt(mb, body, tier):
    """columns run from one side of the front split round the back to the other side; every second column sits further out (a pleat).
    The weights are worked out once and shared with the lining, so the inside never crosses the outside when the legs move."""
    n = PLEATS * 2
    edge = 0.055                                                  # the trimmed edge beside the split, radians
    zs = [0.31, 0.365, 0.52, 0.68, 0.84, 1.02]
    def angle(i, z):
        gap = 0.07 * smoothstep(0.80, 0.31, z) if z < 0.80 else 0.0
        if i == 0:
            return gap
        if i == n + 2:
            return 2 * math.pi - gap
        return lerp(gap + edge, 2 * math.pi - gap - edge, (i - 1) / n)
    def point(i, z, extra=0.0):
        phi = angle(i, z)
        out = 0.0 if i in (0, n + 2) else (1.0 if i % 2 else 0.0)
        o = 0.018 + 0.030 * out * smoothstep(1.0, 0.6, z) + extra
        cy, a, bf, bb = (catmull(SKIRT, z, k) for k in (1, 2, 3, 4))
        x, y = sup(phi, a + o, bf + o, bb + o, 2.2)
        return Vector((x, cy + y, z))
    def weigh(ids):
        for col in ids:
            for v in col:
                mb.override[v] = body.weights('legs', mb.v[v], 14)
    axis = lambda p: Vector((0, catmull(SKIRT, p.z, 1), p.z))
    first = len(mb.f)
    P = [[point(i, z) for z in zs] for i in range(n + 3)]
    weigh(mb.grid(P, lambda i, j: 2 if j == 0 or (i in (0, n + 1) and j < 4) else 0, axis=axis, tag='legs'))
    lining(mb, first, 0.006)
    if tier >= 2:
        D = [[point(i, z, 0.004) for z in (0.375, 0.40)] for i in range(1, n + 2)]
        weigh(mb.grid(D, lambda i, j: DETAIL, axis=axis, tag='legs'))

def build_linen_body(body, tier=1):
    mb = MB('linen_body')
    mb.tag = 'tops'
    # ---- the robe: the hoodie's own surface (one skinned piece with its folds), without hood and strings, fuller than the body,
    # the sleeves opening into bells toward the wrists
    TG = 0.012
    BELL = 0.030
    first = len(mb.f)
    shirt_from_hoodie(mb, body, 0.96, 1.53, 0.018, slot=0, bell=BELL, torso_grow=TG)
    lining(mb, first, 0.004, keep=lambda c: abs(c.x) > 0.26)             # the bells show cloth inside
    # trim: the stand collar, the wrapped panel's edge down the front, the cuffs
    OFFC = TG + 0.014
    cyl(mb, TORSO, 20, lambda i, phi: [1.425, 1.46, 1.50, 1.525, 1.545], lambda z, phi, j: [0.034, 0.036, 0.026, 0.024, 0.026][j], lambda i, j, phi, zs: 2 if j in (0, 3) else 0, tag='tops')
    vstrip(mb, TORSO, 0.16, 1.00, 1.47, 0.075, OFFC + 0.004, 2, nz=6, tag='tops')            # the edge of the front panel
    vstrip(mb, TORSO, -0.20, 1.00, 1.46, 0.40, OFFC - 0.001, 0, nz=6, tag='tops')            # the wrapped panel over the chest, plain cloth
    vstrip(mb, TORSO, -0.43, 1.00, 1.46, 0.04, OFFC + 0.002, 2, nz=6, tag='tops')
    for side in (1, -1):
        tg = 'armL' if side > 0 else 'armR'
        ix = [0.30, 0.40, 0.50, 0.60]                                   # the arm's own thin sleeve inside the bell: looking into it shows cloth
        tube(mb, arm_path(side, ix), [0.050, 0.046, 0.043, 0.041], 8, lambda i, j: 1, tag=tg)
        xs = [0.535, 0.56, 0.588]
        tube(mb, arm_path(side, xs), [catmull(SLEEVE_R, x, 1) + 0.018 + BELL * smoothstep(0.25, 0.6, x) + 0.004 for x in xs], 12,
             lambda i, j: 2, tag=tg)
        if tier >= 2:
            tube(mb, arm_path(side, [0.47, 0.50]), [catmull(SLEEVE_R, x, 1) + 0.018 + BELL * smoothstep(0.25, 0.6, x) + 0.002 for x in (0.47, 0.50)], 12,
                 lambda i, j: DETAIL if i % 2 == 0 else None, tag=tg)
    # ---- the sash and its knot with two tails
    bz = [0.985, 0.995, 1.065, 1.075]
    bo = [0.036, 0.046, 0.046, 0.036]
    cyl(mb, TORSO, 24, lambda i, phi: bz, lambda z, phi, j: bo[j] + 0.012, lambda i, j, phi, zs: 3, tag='tops')
    kn = surf_pt(TORSO, 1.03, 0.9, 0.072)
    mb.box(kn, (0.045, 0.04, 0.05), 3, tag='hem')
    for sgn, ln in ((-1, 0.26), (1, 0.20)):
        mb.box(kn + Vector((0.01 * sgn, -0.01, -0.03 - ln / 2)), (0.026, 0.012, ln), 3, tag='hem', basis=Matrix.Rotation(sgn * 0.10, 3, 'Y'))
    # ---- the skirt: one skirt from under the sash to the calf, pleated, split up the front; the split's edge and the hem are trimmed.
    # It is skinned like the legs (the nearest trouser surface), and has a lining so no opening shows black.
    robe_skirt(mb, body, tier)
    return mb

def build_linen_head(body, tier=1):
    """a real hood: a deep dome, the front rim above the brow (the fringe and face show), the sides down over the ears, the back falling
    to the shoulders and under the collar, a soft peak at the back of the crown"""
    mb = MB('linen_head')
    c = Vector((0.0, 0.006, 1.652))
    def zr(phi):
        f = max(0.0, math.cos(phi))
        b = max(0.0, -math.cos(phi))
        return 1.62 + 0.13 * f ** 1.3 - 0.16 * b ** 0.8 - 0.012 * abs(math.sin(phi)) * 0
    N, R = 20, 7
    ids, _ = dome(mb, c, 0.142, 0.158, 0.138, zr, N, R, lambda i, k: 2 if k >= R - 1 else 0, tag='head', off_fn=lambda phi, k: 0.007 if k >= R - 1 else 0.0)
    head_liner(mb, c, zr, 0.120, 0.134, 0.116, 0.06)
    # the peak: the cloth drawn out softly toward the back of the crown, and drawn in at the nape
    tip = Vector((0.0, 0.75, 0.66)).normalized()
    for v in {v for col in ids for v in col}:
        d = mb.v[v] - c
        mb.v[v] += tip * 0.060 * smoothstep(0.55, 1.0, d.normalized().dot(tip)) ** 1.5
        if d.y > 0 and d.z < 0:
            mb.v[v].x *= 1 - 0.22 * smoothstep(0.0, -0.16, d.z)
    if tier >= 2:
        for k in range(14):
            phi = 2 * math.pi * (k + 0.5) / 14
            if math.cos(phi) > 0.35:
                continue
            p0 = Vector((0.142 * math.sin(phi), c.y - 0.158 * math.cos(phi), zr(phi) + 0.012))
            n = Vector((math.sin(phi), -math.cos(phi), 0.2)).normalized()
            pyramid(mb, p0, n, 0.014, 0.006, DETAIL, tag='head')
    return mb

def build_linen_hands(body, tier=1):
    """thin gloves: tan cloth over the hands, a trim cuff"""
    mb = MB('linen_hands')
    for side in (1, -1):
        tg = 'armL' if side > 0 else 'armR'
        gx = [0.585, 0.605, 0.640, 0.675, 0.705]
        ctr = [Vector((side * x, -0.030, 1.393)) for x in gx]
        gr = [(0.038, 0.036), (0.042, 0.030), (0.044, 0.024), (0.044, 0.021), (0.040, 0.020)]
        tube(mb, ctr, gr, 10, lambda i, j: 2 if j == 0 else 5, tag=tg, up=Vector((0, 0, 1)))
        if tier >= 2:
            tube(mb, ctr[:2], [(a + 0.003, b + 0.003) for a, b in gr[:2]], 10, lambda i, j: DETAIL if i % 2 == 0 else None, tag=tg, up=Vector((0, 0, 1)))
    return mb

def build_linen_feet(body, tier=1):
    """simple cloth shoes cut from the player's own shoe surface: tan uppers, dark soles, one ankle wrap"""
    mb = MB('linen_feet')
    shoe(mb, body, 0.003, 5, 7)
    add_surface(mb, body, (3,), 0.074, 0.098, 0.013, lambda c, n: 2, tag='legs')                 # the ankle wrap, from the shoe's own surface
    return mb

# >>> chain
# ------------------------------------------------------------------ Chain and Scale
# slots: 0 mail, 1 mail (the darker rings), 2 leather, 3 padded cloth, 4 tabard, 5 steel, 6 hair-coloured liner, 7 dark trim, 8 scales (tier 2)
CHAIN_PAL = {1: ['948f87', '87827b', '6b4a30', 'cdbd94', '5b5f6a', 'aea99f', '241d27', '4b4f5a', 'b2aea4', '97938b'],
             2: ['9a948b', '8d877f', '5a3d26', 'bfb391', '74403f', 'beb8ac', '241d27', '8f7230', 'b8b3a8', '9a968d']}

# the body's outline from the shoulders down to the thighs (the torso table above the hip, the robe skirt's table below)
BODYX = [r for r in SKIRT if r[0] < 0.92] + [r for r in TORSO if r[0] >= 0.92]
MAILTAG = 'tops'

def chain_skirt(mb, body, zs, off_fn, g0, g1, slot_fn, nc=9):
    """two side panels of a thigh-length skirt (open at the front and back), skinned like the legs, with a lining"""
    def weigh(ids):
        for col in ids:
            for v in col:
                mb.override[v] = body.weights('legs', mb.v[v], 14)
    first = len(mb.f)
    for sgn in (1, -1):
        P = []
        for i in range(nc + 1):
            col = []
            for z in zs:
                g = lerp(g0, g1, smoothstep(zs[0], zs[-1], z))
                phi = sgn * lerp(g, math.pi - g, i / nc)
                cy, a, bf, bb = (catmull(SKIRT, z, k) for k in (1, 2, 3, 4))
                o = off_fn(z)
                x, y = sup(phi, a + o, bf + o, bb + o, 2.4)
                col.append(Vector((x, cy + y, z)))
            P.append(col)
        weigh(mb.grid(P, lambda i, j: slot_fn(i, j), axis=lambda p: Vector((0, catmull(SKIRT, p.z, 1), p.z)), tag='legs'))
    lining(mb, first, 0.006)

def scale_patch(mb, table, z0, z1, phis, off, rows, slot, tag='tops', skip=None):
    """rows of overlapping scales on the torso: each a small shield, pointed at the bottom, every second row shifted half a step"""
    n = len(phis) - 1
    for r in range(rows):
        zt = lerp(z0, z1, r / rows)
        zb = zt + (z1 - z0) / rows * 1.45
        for i in range(n):
            ph = lerp(phis[0], phis[-1], (i + (0.5 if r % 2 else 0.0)) / n)
            hw = (phis[-1] - phis[0]) / n * 0.5
            if skip and skip(ph, zt):
                continue
            if r % 2 and i == n - 1:
                continue
            a = surf_pt(table, zt, ph - hw, off + 0.004)
            b = surf_pt(table, zt, ph + hw, off + 0.004)
            m = surf_pt(table, lerp(zt, zb, 0.55), ph + hw, off + 0.006)
            m2 = surf_pt(table, lerp(zt, zb, 0.55), ph - hw, off + 0.006)
            tip = surf_pt(table, zb, ph, off + 0.007)
            ax = lambda p: Vector((0, catmull(table, p.z, 1), p.z))
            va, vb, vm, vt, vm2 = (mb.vert(q, tag) for q in (a, b, m, tip, m2))
            for tri in ((va, vb, vm), (va, vm, vm2), (vm2, vm, vt)):
                mb.face(tri, slot + (r + i) % 2 if slot >= DETAIL else slot, axis=ax)

def build_chain_body(body, tier=1):
    mb = MB('chain_body')
    mb.tag = 'tops'
    OFF = 0.024
    # ---- the padded shirt under the mail: the hoodie's own surface (it bends with the shoulders), down to the wrists
    shirt_from_hoodie(mb, body, 0.97, 1.53, 0.006, slot=3, torso_grow=-0.030, xdrop=0.10)
    # ---- the hauberk's torso: mail rings (alternating tones), armholes, a round neck
    W = 0.80
    NJ = 28
    top = 1.500
    def column(i, phi):
        side = min(ang_dist(phi, math.pi / 2), ang_dist(phi, -math.pi / 2))
        mid = 1.385
        h = 0.075 * math.sqrt(max(0.0, 1 - (side / W) ** 2)) if side < W else 0.0
        hem = 0.93
        zs = [lerp(hem, mid - h, t / 6.0) for t in range(7)]
        zs += [lerp(mid + h, top, t / 3.0) for t in range(4)]
        return zs
    def off(z, phi, j):
        return OFF + 0.012 * (1 - smoothstep(0.93, 1.05, z)) + (0.006 if j in (9, 10) else 0.0)
    def slot(i, j, phi, zs):
        if j in (0, 10):
            return 7
        return 0
    cyl(mb, TORSO, NJ, column, off, slot, skip=lambda i, j: j == 6, tag='tops')
    # ---- the short mail sleeves: tubes over the upper arm (they follow the arm and the shoulder, like the hide's plates)
    for side in (1, -1):
        tg = 'padL' if side > 0 else 'padR'
        xs = [0.085, 0.115, 0.15, 0.19, 0.23, 0.27, 0.30, 0.312]
        rr = [0.071, 0.080, 0.083, 0.078, 0.073, 0.069, 0.067, 0.067]
        ths = [2 * math.pi * i / 10 for i in range(10)]
        first = len(mb.f)
        tube(mb, [p + Vector((0, 0, 0.004)) for p in arm_path(side, xs)], [r + 0.015 for r in rr], 10,
             lambda i, j: 7 if j in (0, len(xs) - 2) else 0, tag=tg, skip=lambda i, j: math.sin(ths[i] + math.pi / 10) < -0.45)
        lining(mb, first, 0.004)
    # a padded collar above the mail
    cyl(mb, TORSO, 20, lambda i, phi: [1.488, 1.515, 1.545], lambda z, phi, j: [0.027, 0.029, 0.022][j], lambda i, j, phi, zs: 3, tag='tops')
    # ---- the skirt: thigh length, split front and back, mail
    chain_skirt(mb, body, [1.0, 0.93, 0.86, 0.79, 0.72, 0.665, 0.64], lambda z: lerp(0.014, 0.026, smoothstep(0.64, 1.0, z)), 0.16, 0.26,
                lambda i, j: 7 if j >= 5 else 0)
    # ---- the tabard: plain cloth hanging down the front, over the belt
    def tab_off(z):
        return 0.034 + 0.014 * (1 - smoothstep(0.93, 1.12, z)) if z >= 0.93 else lerp(0.034, 0.048, smoothstep(0.64, 0.93, z))
    zt = [1.36, 1.30, 1.22, 1.14, 1.06, 0.98, 0.90, 0.82, 0.74, 0.66, 0.60, 0.575]
    hw = 0.084
    def tab_pt(z, x):
        a = catmull(BODYX, z, 2) + tab_off(z)
        return surf_pt(BODYX, z, math.asin(max(-0.97, min(0.97, x / a))), tab_off(z))
    P = [[tab_pt(z, k / 5.0 * hw) for z in zt] for k in range(-5, 6)]
    ids = mb.grid(P, lambda i, j: 7 if (j == len(zt) - 2 or j == 0) else 4, axis=lambda p: Vector((0, catmull(BODYX, p.z, 1), p.z)), tag='legs')
    leg = {'J_Bip_C_Hips': 0.5, 'J_Bip_L_UpperLeg': 0.25, 'J_Bip_R_UpperLeg': 0.25}       # hips plus an equal share of both thighs: it stays centred
    for col in ids:
        for v in col:
            wt = body.weights('tops', mb.v[v], 6)
            t = smoothstep(1.10, 0.84, mb.v[v].z)
            w = {b: x * (1 - t) for b, x in wt.items()}
            for b, x in leg.items():
                w[b] = w.get(b, 0.0) + x * t
            mb.override[v] = w
    # ---- belt and buckle, over the tabard
    def belt_off(z, phi, j):
        tabf = 1.0 - smoothstep(0.30, 0.46, ang_dist(phi, 0))
        return [0.030, 0.040, 0.040, 0.030][j] + 0.014 * tabf
    cyl(mb, TORSO, 28, lambda i, phi: [0.985, 0.993, 1.037, 1.045], belt_off, lambda i, j, phi, zs: 2, tag='tops')
    front = surf_pt(TORSO, 1.015, 0.0, 0.058)
    mb.box(front + Vector((0, -0.004, 0)), (0.048, 0.010, 0.046), 5, tag='tops')
    mb.box(front + Vector((0, -0.010, 0)), (0.026, 0.008, 0.026), 7, tag='tops')
    if tier >= 2:
        # scales over the chest, the back and the sides above the belt; a row of scales over each shoulder
        # tier 2: rows of steel scales over the shoulders (a torso patch of scales read as blotches, so it is left out)
        for side in (1, -1):
            tg = 'padL' if side > 0 else 'padR'
            for xs_, sl_ in (([0.15, 0.185], DETAIL), ([0.21, 0.245], DETAIL + 1)):
                tube(mb, arm_path(side, xs_), [catmull(SLEEVE_R, x, 1) + OFF + 0.014 for x in xs_], 10, lambda i, j: sl_,
                     tag=tg, skip=lambda i, j: math.sin(2 * math.pi * (i + 0.5) / 10) < -0.2)
    return mb

def build_chain_head(body, tier=1):
    """a mail coif that frames the face (the rim above the brow, down past the ears and round the neck) and a plain steel cap over it"""
    mb = MB('chain_head')
    c = Vector((0.0, 0.006, 1.652))
    def zr(phi):
        f = max(0.0, math.cos(phi))
        b = max(0.0, -math.cos(phi))
        return 1.620 + 0.115 * f ** 1.4 - 0.075 * b ** 0.8
    N, R = 20, 7
    ids, _ = dome(mb, c, 0.141, 0.157, 0.138, zr, N, R, lambda i, k: 7 if k >= R - 1 else 0, tag='head', off_fn=lambda phi, k: 0.005 if k >= R - 1 else 0.0)
    head_liner(mb, c, zr, 0.120, 0.134, 0.116, 0.06)
    # the aventail: a closed ring round the neck, from the cheeks to under the chin, lying over the collar
    first = len(mb.f)
    def ztop(ph):
        f = max(0.0, math.cos(ph))                       # 1 at the front: under the chin
        return 1.583 - 0.040 * f ** 1.5
    G = []
    for i in range(21):
        ph = 2 * math.pi * i / 21
        col = []
        for t, o in ((0.0, 0.032), (0.4, 0.046), (0.75, 0.056), (1.0, 0.060)):
            z = lerp(ztop(ph), 1.488, t)
            col.append(surf_pt(TORSO, z, ph, o + 0.004 * max(0.0, -math.cos(ph))))
        G.append(col)
    mb.grid(G, lambda i, j: 7 if j == 2 else 0, wrap_i=True, axis=lambda p: Vector((0, catmull(TORSO, p.z, 1), p.z)), tag='head')
    lining(mb, first, 0.005)
    # the steel cap: sits on the crown, a dark band round its rim
    def zc(phi):
        return 1.715 - 0.030 * max(0.0, -math.cos(phi)) - 0.012 * abs(math.sin(phi))
    dome(mb, c, 0.150, 0.168, 0.143, zc, 16, 5, lambda i, k: 7 if k >= 4 else 5, tag='head', off_fn=lambda phi, k: 0.006 if k >= 4 else 0.0)
    if tier >= 2:
        for k in range(10):
            phi = 2 * math.pi * (k + 0.5) / 10
            if math.cos(phi) > 0.25:
                continue
            p0 = Vector((0.150 * math.sin(phi), c.y - 0.168 * math.cos(phi), zc(phi) + 0.010))
            n = Vector((math.sin(phi), -math.cos(phi), 0.15)).normalized()
            pyramid(mb, p0 + n * 0.004, n, 0.011, 0.007, DETAIL, tag='head')
    return mb

def build_chain_hands(body, tier=1):
    """leather gloves with a steel plate on the back of the hand, over a mail cuff"""
    mb = MB('chain_hands')
    for side in (1, -1):
        tg = 'armL' if side > 0 else 'armR'
        xs = [0.455, 0.47, 0.50, 0.54, 0.575, 0.60, 0.614]
        rad = [catmull(SLEEVE_R, x, 1) + 0.014 for x in xs]
        rad[0] += 0.003
        tube(mb, arm_path(side, xs), rad, 12, lambda i, j: 7 if j in (0, 5) else 0, tag=tg)
        gx = [0.596, 0.618, 0.65, 0.68, 0.700]
        ctr = [Vector((side * x, -0.030, 1.393)) for x in gx]
        gr = [(0.041, 0.028), (0.044, 0.025), (0.046, 0.021), (0.046, 0.018), (0.043, 0.017)]
        tube(mb, ctr, gr, 10, lambda i, j: 7 if j == 0 else 2, tag=tg, up=Vector((0, 0, 1)))
        # the plate on the back of the hand
        pr = [(a + 0.004, b + 0.004) for a, b in gr]
        tube(mb, ctr[1:], pr[1:], 10, lambda i, j: 5, tag=tg, up=Vector((0, 0, 1)), skip=lambda i, j: math.sin(2 * math.pi * (i + 0.5) / 10) < 0.35)
        if tier >= 2:
            for x in (0.64, 0.665):
                pp = Vector((side * x, -0.030, 1.393 + 0.025))
                pyramid(mb, pp, Vector((0, 0, 1)), 0.010, 0.006, DETAIL, tag=tg)
    return mb

def build_chain_feet(body, tier=1):
    """leather boots (the hide boot's shape) with a steel plate down the front of each shin"""
    mb = MB('chain_feet')
    n = 12
    rows = [(0.065, 0.004), (0.11, 0.008), (0.20, 0.009), (0.285, 0.010), (0.287, 0.016), (0.315, 0.016), (0.317, 0.010), (0.40, 0.012), (0.402, 0.020), (0.455, 0.022), (0.457, 0.006)]
    slots = {8: 7, 9: 7}
    zs_pl = [0.135, 0.2, 0.3, 0.41]
    for side in (1, -1):
        rings = [leg_ring(body, side, z, n, off) for z, off in rows]
        P = [[rings[j][0][i] for j in range(len(rows))] for i in range(n)]
        axis = polyline_axis([r[1] for r in rings])
        ids = mb.grid(P, lambda i, j: slots.get(j, 2), wrap_i=True, axis=axis, tag='legs')
        s = 'L' if side > 0 else 'R'
        def wt(v):
            f = 1 - smoothstep(0.06, 0.14, mb.v[v].z)
            mb.override[v] = {'J_Bip_%s_LowerLeg' % s: 1 - 0.6 * f, 'J_Bip_%s_Foot' % s: 0.6 * f}
        for col in ids:
            for v in col:
                wt(v)
        # the shin plate
        pr = [leg_ring(body, side, z, n, 0.026) for z in zs_pl]
        arc = list(range(7, 12))
        PP = [[pr[j][0][k] for j in range(len(zs_pl))] for k in arc]
        pa = polyline_axis([r[1] for r in pr])
        pid = mb.grid(PP, lambda i, j: 5, axis=pa, tag='legs')
        for col in pid:
            for v in col:
                wt(v)
        if tier >= 2:
            for z in (0.19, 0.30):
                p0, ctr = leg_ring(body, side, z, n, 0.026)
                q = p0[9]
                pyramid(mb, q, (q - ctr).normalized(), 0.012, 0.006, DETAIL, tag='legs')
    shoe(mb, body, 0.009, 2, 7, outline=False)
    return mb

# <<< chain

# >>> plate
# ------------------------------------------------------------------ Iron and Steel
# slots: 0 plate, 1 darker plate (lames, undersides), 2 padding, 3 trim (dark iron / gold), 4 leather, 5 buckle and rivets, 6 hair liner,
# 7 shadow steel, 8 crest and ridges (tier 2), 9 bright detail (tier 2)
PLATE_PAL = {1: ['9d958a', '827a71', '3a3446', '655e56', '5a3d26', 'b1aa9d', '241d27', '5d5851', '9d958a', '6c655d'],
             2: ['b0aa9f', '968f88', '2d3a5c', 'c2a048', '4a3424', 'd0b25c', '241d27', '807b78', 'c2a048', 'cbc5ba']}

def plate_grid(mb, table, z0, z1, phi0, phi1, nz, nphi, off_fn, slot_fn, tag='tops', ridge=0.0, ridge_w=0.16):
    """a curved plate on the torso between two angles and two heights; off_fn(z, phi) -> offset; ridge raises the middle (a keel)"""
    P = []
    tz, tp = 0.013, 0.06                           # the trimmed edge is thin
    for i in range(nphi + 1):
        ph = lerp(phi0, phi1, i / nphi)
        ph = phi0 + tp if i == 1 else (phi1 - tp if i == nphi - 1 else ph)
        col = []
        for j in range(nz + 1):
            z = lerp(z0, z1, j / nz)
            z = z0 + tz if j == 1 else (z1 - tz if j == nz - 1 else z)
            mid = 0.5 * (phi0 + phi1)
            r = ridge * math.exp(-(((ph - mid) / ridge_w) ** 2)) * math.sin(math.pi * min(1.0, max(0.0, (z - z0) / (z1 - z0))) * 0.9 + 0.15)
            col.append(surf_pt(table, z, ph, off_fn(z, ph) + r))
        P.append(col)
    return mb.grid(P, slot_fn, axis=lambda p: Vector((0, catmull(table, p.z, 1), p.z)), tag=tag)

def build_plate_body(body, tier=1):
    mb = MB('plate_body')
    mb.tag = 'tops'
    # ---- the padding: the hoodie's own surface, dark, down to the wrists; left out where the breast and back plates cover it
    shirt_from_hoodie(mb, body, 0.93, 1.53, 0.006, slot=2, torso_grow=lambda z: -0.030 * smoothstep(1.06, 1.16, z))
    # ---- the breast plate: broad at the chest, drawn in at the waist, a keel down the middle; the back plate; a steel collar
    def chest(z, ph):
        return 0.020 + 0.018 * math.exp(-((z - 1.33) / 0.10) ** 2) * (1 - 0.35 * smoothstep(0.5, 1.1, abs(ph)))
    def sl(i, j, ni=14, nj=7):
        return 3 if (i in (0, ni - 1) or j in (0, nj - 1)) else (1 if j == 2 else 0)
    plate_grid(mb, TORSO, 1.10, 1.47, -1.05, 1.05, 7, 14, chest, lambda i, j: sl(i, j), ridge=0.016)
    plate_grid(mb, TORSO, 1.14, 1.47, math.pi - 0.95, math.pi + 0.95, 6, 12, lambda z, ph: 0.020 + 0.008 * math.exp(-((z - 1.33) / 0.1) ** 2),
               lambda i, j: sl(i, j, 12, 6), ridge=0.010)
    cyl(mb, TORSO, 20, lambda i, phi: [1.480, 1.505, 1.530], lambda z, phi, j: [0.027, 0.030, 0.023][j], lambda i, j, phi, zs: 3 if j == 1 else 1, tag='tops')
    # ---- the pauldrons: three overlapping lames over each shoulder, the top one a rounded cap
    for side in (1, -1):
        tg = 'padL' if side > 0 else 'padR'
        first = len(mb.f)
        lames = [([0.07, 0.10, 0.135, 0.17], [0.078, 0.092, 0.094, 0.085], 0.020),
                 ([0.125, 0.155, 0.185, 0.215], [0.084, 0.092, 0.090, 0.081], 0.016),
                 ([0.18, 0.21, 0.24, 0.27], [0.079, 0.085, 0.083, 0.074], 0.012)]
        for k, (xs_, rr, up) in enumerate(lames):
            pts = [p + Vector((0, 0, up * 0.3)) for p in arm_path(side, xs_)]
            ths = [2 * math.pi * i / 14 for i in range(14)]
            tube(mb, pts, [r + 0.010 for r in rr], 14, lambda i, j, k=k: 3 if j == 2 else (0 if k == 0 else 1), tag=tg,
                 skip=lambda i, j: math.sin(ths[i] + math.pi / 14) < -0.55)
        lining(mb, first, 0.005)
    # ---- the belt, a buckle; tassets over the hips on dark padding
    def belt_off(z, phi, j):
        return [0.030, 0.040, 0.040, 0.030][j]
    cyl(mb, TORSO, 28, lambda i, phi: [0.985, 0.993, 1.037, 1.045], belt_off, lambda i, j, phi, zs: 4, tag='tops')
    front = surf_pt(TORSO, 1.015, 0.0, 0.050)
    mb.box(front + Vector((0, -0.004, 0)), (0.050, 0.010, 0.050), 5, tag='tops')
    mb.box(front + Vector((0, -0.010, 0)), (0.026, 0.008, 0.028), 3, tag='tops')
    def weigh(ids):
        for col in ids:
            for v in col:
                mb.override[v] = body.weights('legs', mb.v[v], 14)
    skirt_pt = lambda z, ph, o: surf_pt(SKIRT, z, ph, o, 2.4)
    ax = lambda p: Vector((0, catmull(SKIRT, p.z, 1), p.z))
    # padding skirt under the plates (a closed ring of dark cloth)
    zr = [1.0, 0.92, 0.84, 0.77, 0.74]
    P = [[skirt_pt(z, 2 * math.pi * i / 24, 0.016 + 0.006 * (1 - smoothstep(0.74, 1.0, z))) for z in zr] for i in range(25)]
    weigh(mb.grid(P, lambda i, j: 2, axis=ax, tag='legs'))
    # the tassets: eight plates round the hips, two lames each, the front one the longest
    nt = 8
    for k in range(nt):
        ph = 2 * math.pi * (k + 0.5) / nt - math.pi / nt * 0.0
        ph = 2 * math.pi * k / nt + math.pi / nt
        hw = math.pi / nt * 0.93
        front_k = ang_dist(ph, 0) < 0.9
        zb = 0.66 if ang_dist(ph, 0) < 0.5 else (0.72 if front_k else 0.78)
        for lame, (zt_, zb_, o0, o1) in enumerate(((1.0, lerp(1.0, zb, 0.55), 0.028, 0.034), (lerp(1.0, zb, 0.4), zb, 0.036, 0.046))):
            zs_ = [zt_, zb_] if lame == 0 else [zt_, zb_ + 0.02, zb_]
            Q = []
            for a in (-1, 0, 1):
                Q.append([skirt_pt(z, ph + a * hw, lerp(o0, o1, (zt_ - z) / (zt_ - zb_))) for z in zs_])
            weigh(mb.grid(Q, lambda i, j, lame=lame: 3 if (j == 1 and lame == 1) else (0 if lame == 0 else 1), axis=ax, tag='legs'))
    if tier >= 2:
        # a gold line down the keel, rivets along the plate edges and on the pauldrons
        for z in (1.17, 1.24, 1.31, 1.38, 1.45):
            for ph in (-0.8, 0.8):
                p0 = surf_pt(TORSO, z, ph, chest(z, ph) + 0.002)
                pyramid(mb, p0, (p0 - Vector((0, catmull(TORSO, z, 1), z))).normalized(), 0.014, 0.008, 9, tag='tops')
        for side in (1, -1):
            tg = 'padL' if side > 0 else 'padR'
            for xs_, rr, up in ((([0.07, 0.10, 0.135, 0.17]), [0.078, 0.092, 0.094, 0.085], 0.020), ([0.125, 0.155, 0.185, 0.215], [0.084, 0.092, 0.090, 0.081], 0.016)):
                pp = arm_path(side, [xs_[2]])[0]
                p0 = pp + Vector((0, 0, up * 0.3 + rr[2] + 0.010 + 0.001))
                pyramid(mb, p0, Vector((0, 0, 1)), 0.014, 0.008, 8, tag=tg)
    return mb

def build_plate_head(body, tier=1):
    """an open-faced helm: one shell that runs down over the ears as cheek plates and over the nape, a ridge, a brow band. The face and the
    fringe stay free. Tier 2 raises a visor over the brow and adds a crest."""
    mb = MB('plate_head')
    c = Vector((0.0, 0.004, 1.655))
    def zr(phi):
        s_, k_ = abs(math.sin(phi)), math.cos(phi)
        return 1.712 - 0.040 * s_ - 0.165 * max(0.0, -k_) ** 1.1 - 0.080 * math.exp(-((s_ - 1.0) / 0.20) ** 2) * (1 - max(0.0, -k_))
    N, R = 20, 6
    rx, ry, rz = 0.131, 0.150, 0.128
    ridge = lambda phi, k: 0.012 * math.exp(-(math.sin(phi) / 0.14) ** 2) * math.sin(math.pi * min(1.0, k / R) * 0.85 + 0.1)
    def off(phi, k):
        return (0.007 if k >= R - 1 else 0.0) + ridge(phi, k)
    def slot(i, k):
        mid = 2 * math.pi * (i + 0.5) / N
        if k >= R - 1:
            return 3
        if abs(math.sin(mid)) < 0.16:
            return 1
        return 0
    first = len(mb.f)
    dome(mb, c, rx, ry, rz, zr, N, R, slot, tag='head', off_fn=off)
    lining(mb, first, 0.005)
    head_liner(mb, c, zr, 0.120, 0.134, 0.116, 0.03)
    if tier >= 2:
        # a visor: a raised plate lying on the dome above the brow, following its curve (same grid as the dome, slanted edges, no open sheet)
        def vamp(phi, k):
            d = ang_dist(phi, 0)
            prof = {R - 3: 0.55, R - 2: 1.0}.get(k, 0.0)
            return off(phi, k) + 0.003 + 0.010 * smoothstep(1.0, 0.45, d) * prof
        def vslot(i, k):
            if k in (R - 3, R - 2) and ang_dist(2 * math.pi * (i + 0.5) / N, 0) < 1.0:
                return 9
            return None
        vf = len(mb.f)
        dome(mb, c, rx, ry, rz, zr, N, R, vslot, tag='head', off_fn=vamp)
        # a crest: a low fin from the brow over the crown to the nape
        P = []
        for k in range(9):
            a = math.radians(-8 + k * 22.5)
            y = c.y - (ry + 0.012) * math.cos(a)
            z = c.z + (rz + 0.012) * math.sin(a) * 0.95 + 0.012
            nrm = Vector((0, -math.cos(a), math.sin(a))).normalized()
            h = 0.030 * math.sin(math.pi * k / 8.0) + 0.006
            P.append([Vector((-0.004, y, z)), Vector((-0.004, y, z)) + nrm * h, Vector((0.004, y, z)) + nrm * h, Vector((0.004, y, z))])
        mb.grid(P, lambda i, j: 8, axis=lambda p: c, tag='head')
    return mb

def build_plate_hands(body, tier=1):
    """gauntlets: a cuff that flares toward the elbow, lames over the back of the hand and a knuckle ridge"""
    mb = MB('plate_hands')
    for side in (1, -1):
        tg = 'armL' if side > 0 else 'armR'
        xs = [0.47, 0.485, 0.51, 0.54, 0.57, 0.600, 0.614]
        ex = [0.026, 0.020, 0.017, 0.016, 0.015, 0.015, 0.014]
        rad = [catmull(SLEEVE_R, x, 1) + e for x, e in zip(xs, ex)]
        tube(mb, arm_path(side, xs), rad, 12, lambda i, j: 3 if j in (0, 4) else (0 if j % 2 else 1), tag=tg)
        gx = [0.596, 0.618, 0.65, 0.68, 0.700]
        ctr = [Vector((side * x, -0.030, 1.393)) for x in gx]
        gr = [(0.045, 0.032), (0.048, 0.029), (0.050, 0.025), (0.050, 0.022), (0.047, 0.021)]
        tube(mb, ctr, gr, 10, lambda i, j: 3 if j == 0 else (1 if j == 2 else 0), tag=tg, up=Vector((0, 0, 1)))
        if tier >= 2:
            for x in (0.64, 0.665):
                pp = Vector((side * x, -0.030, 1.393 + 0.029))
                pyramid(mb, pp, Vector((0, 0, 1)), 0.012, 0.008, 9, tag=tg)
    return mb

def build_plate_feet(body, tier=1):
    """greaves in lames, a knee cop, and armoured shoes"""
    mb = MB('plate_feet')
    n = 12
    rows = [(0.07, 0.008), (0.115, 0.016), (0.125, 0.021), (0.235, 0.022), (0.245, 0.017), (0.275, 0.022), (0.40, 0.022), (0.41, 0.014), (0.435, 0.014)]
    sl = [1, 0, 1, 0, 1, 0, 3, 2]
    kz = [0.43, 0.48, 0.53, 0.575]
    for side in (1, -1):
        s = 'L' if side > 0 else 'R'
        rings = [leg_ring(body, side, z, n, off) for z, off in rows]
        P = [[rings[j][0][i] for j in range(len(rows))] for i in range(n)]
        axis = polyline_axis([r[1] for r in rings])
        ids = mb.grid(P, lambda i, j: sl[j], wrap_i=True, axis=axis, tag='legs')
        for col in ids:
            for v in col:
                f = 1 - smoothstep(0.06, 0.14, mb.v[v].z)
                mb.override[v] = {'J_Bip_%s_LowerLeg' % s: 1 - 0.6 * f, 'J_Bip_%s_Foot' % s: 0.6 * f}
        # the knee cop: a shallow dome on the front of the knee, bigger in front than behind
        kr = []
        for t, z in enumerate(kz):
            dome_f = math.sin(math.pi * t / (len(kz) - 1))
            ring, cen = leg_ring(body, side, z, n, 0.014)
            ring2 = []
            for k, p in enumerate(ring):
                ang = 2 * math.pi * k / n
                front = max(0.0, -math.sin(ang))
                d = (p - cen)
                d.z = 0
                ring2.append(p + d.normalized() * (0.020 * dome_f + 0.014 * dome_f * front))
            kr.append((ring2, cen))
        K = [[kr[j][0][i] for j in range(len(kz))] for i in range(n)]
        kaxis = polyline_axis([r[1] for r in kr])
        kids = mb.grid(K, lambda i, j: 3 if j in (0, len(kz) - 2) else 0, wrap_i=True, axis=kaxis, tag='legs')
        for col in kids:
            for v in col:
                t = smoothstep(0.43, 0.575, mb.v[v].z)
                mb.override[v] = {'J_Bip_%s_LowerLeg' % s: 1 - t * 0.55, 'J_Bip_%s_UpperLeg' % s: t * 0.55}
        if tier >= 2:
            ring, cen = leg_ring(body, side, 0.50, n, 0.044)
            q = ring[9]
            pyramid(mb, q, (q - cen).normalized(), 0.018, 0.010, 9, tag='legs')
    shoe(mb, body, 0.010, 0, 1, outline=False)
    return mb

# <<< plate

# >>> cloak
# ------------------------------------------------------------------ Cloaks
# slots: 0 cloth, 1 lining and shade, 2 hem trim, 3 clasp, 4 strap, 5 hood's inside, 8 fur (light), 9 fur (dark)
CLOAK_PAL = {1: ['66805e', '586f52', '3b4b38', 'c9a24a', '5a3d26', '4a5f45', '000000', '000000', 'a8977f', '7b6a58'],
             2: ['7b5a3c', '6b4b33', '3f2c1e', 'b8913f', '4a3424', '5a3f2a', '000000', '000000', 'a8977f', '7b6a58']}
MANTLE_PAL = {1: ['b9c4d0', 'aeb9c7', 'dfe5ea', 'd9dfe6', '8f9fb0', 'a3b0be', '000000', '000000', 'a8977f', '7b6a58']}

# the cloak's outline behind the body, clear of every body piece and set: z, centre y, half width, front depth, back depth, half span (radians round the back)
CLK = [(0.40, 0.012, 0.292, 0.22, 0.278, 0.92), (0.60, 0.012, 0.276, 0.21, 0.264, 0.95), (0.80, 0.012, 0.254, 0.20, 0.236, 1.00),
       (1.00, 0.012, 0.232, 0.19, 0.205, 1.05), (1.20, 0.012, 0.210, 0.17, 0.172, 1.10), (1.30, 0.012, 0.222, 0.165, 0.190, 1.14),
       (1.38, 0.012, 0.254, 0.160, 0.192, 1.25), (1.42, 0.012, 0.250, 0.150, 0.184, 1.60), (1.47, 0.012, 0.226, 0.135, 0.158, 2.05),
       (1.50, 0.012, 0.185, 0.120, 0.135, 2.40), (1.53, 0.012, 0.115, 0.100, 0.120, 2.60)]

def cloak_weights(body, p):
    """a cloak hangs from the shoulders: the chest bones above, the spine below, the hips at the bottom, a little thigh at the hem"""
    z = p.z
    nodes = [(1.38, 'J_Bip_C_UpperChest'), (1.27, 'J_Bip_C_Chest'), (1.18, 'J_Bip_C_Spine'), (1.04, 'J_Bip_C_Hips')]
    w = {}
    if z >= nodes[0][0]:
        w[nodes[0][1]] = 1.0
    elif z <= nodes[-1][0]:
        w[nodes[-1][1]] = 1.0
    else:
        for (z0, b0), (z1, b1) in zip(nodes[:-1], nodes[1:]):
            if z1 <= z <= z0:
                t = (z0 - z) / (z0 - z1)
                w[b0] = 1 - t
                w[b1] = t
    th = 0.30 * smoothstep(1.0, 0.5, z)
    if th > 0.001:
        s = 'L' if p.x >= 0 else 'R'
        mid = smoothstep(0.0, 0.08, abs(p.x))
        w = {b: v * (1 - th * mid) for b, v in w.items()}
        w['J_Bip_%s_UpperLeg' % s] = th * mid
    return w

TAG_WEIGHTS['cloak'] = cloak_weights

def cloak_pt(z, u, extra=0.0, wrap=1.0):
    """a point on the cloak's surface: u -1..1 across the back, z the height"""
    cy, a, bf, bb, span = (catmull(CLK, z, k) for k in (1, 2, 3, 4, 5))
    phi = math.pi + u * span * wrap
    x, y = sup(phi, a + extra, bf + extra, bb + extra, 2.2)
    return Vector((x, cy + y, z))

def build_cloak_any(name, tier, hem, hood, mantle):
    """a cloak that sits on the shoulders (over the shoulder line and forward to the collarbones, where a clasp holds it), hangs wide enough to
    cover the back of the upper arm, and flares to a gently wavy hem. Folds run from the shoulders to the hem as real in-and-out geometry, the
    troughs in the darker slot. One surface, no lining: the cloak shader draws both sides."""
    mb = MB(name)
    mb.tag = 'cloak'
    NC = 24
    nf = 5 if mantle else 6
    ph0 = 0.6 if mantle else 0.0
    amp = 0.020 if mantle else 0.017
    zs = [1.53, 1.50, 1.47, 1.42, 1.38, 1.30, 1.12, 0.90, 0.66, 0.46, 0.405]
    zs = [z for z in zs if z > hem + 0.04] + [hem + 0.05, hem]
    nz = len(zs)
    def cosf(u):
        return math.cos(2 * math.pi * nf * (u + 1) / 2 + ph0)
    P = []
    for i in range(NC + 1):
        u = -1 + 2.0 * i / NC
        col = []
        for j, z in enumerate(zs):
            taper = smoothstep(1.50, 1.20, z) * (0.7 + 0.5 * smoothstep(1.1, 0.5, z))
            fold = amp * cosf(u) * taper * (1 - 0.5 * u * u)
            zz = z - (0.024 * (0.5 + 0.5 * cosf(u)) if j == nz - 1 else 0.0)          # the hem dips at the fold crests
            col.append(cloak_pt(zz, u, fold))
        P.append(col)
    def slot(i, j):
        if j == nz - 2:
            return 2
        if i in (0, NC - 1):
            return 2
        um = -1 + 2.0 * (i + 0.5) / NC
        zm = (zs[j] + zs[j + 1]) / 2
        return 1 if (cosf(um) < -(0.30 + 0.45 * smoothstep(1.15, 1.42, zm)) and zm < 1.42) else 0           # the strips narrow toward the shoulders
    ids = mb.grid(P, slot, axis=lambda p: Vector((0, catmull(CLK, p.z, 1), p.z)), tag='cloak')
    # the clasp at the collarbones, and a short strap from each front edge of the yoke to it
    ya = cloak_pt(1.53, 1.0)
    clasp = Vector((0.0, -0.140, 1.405))        # on the upper chest, just outside the hoodie, robe, hauberk and gorget
    mb.box(clasp, (0.044, 0.014, 0.040), 3, tag='cloak')
    mb.box(clasp + Vector((0, -0.007, 0)), (0.024, 0.008, 0.022), 4, tag='cloak')
    for sgn in (1, -1):
        e = cloak_pt(1.53, -sgn, 0.002)
        e2 = cloak_pt(1.47, sgn * 0.995, 0.002)
        tube(mb, [e, Vector((sgn * 0.046, -0.112, 1.470)), Vector((sgn * 0.028, -0.140, 1.425)), clasp + Vector((sgn * 0.016, 0, 0))], [0.009] * 4, 5, lambda i, j: 4, tag='cloak')
    if hood:
        # the hood, down: a soft pile of cloth on the shoulders behind the neck
        hz = [1.56, 1.52, 1.48, 1.44, 1.40]
        ha = [0.070, 0.105, 0.140, 0.155, 0.140]
        hb = [0.085, 0.130, 0.170, 0.185, 0.180]
        H = []
        for k in range(13):
            u = -1 + 2.0 * k / 12
            ph = math.pi + u * 1.9
            col = []
            for z, a, b in zip(hz, ha, hb):
                x, y = sup(ph, a, a * 0.9, b, 2.2)
                col.append(Vector((x, 0.022 + y, z)))
            H.append(col)
        mb.grid(H, lambda i, j: 2 if (i in (0, 11)) else 0, axis=lambda p: Vector((0, 0.02, p.z)), tag='cloak')
    if tier >= 2 and hood:
        # a low ruff of fur lying on the shoulders and the nape: a band, and three overlapping rows of short soft tufts that hang down and out
        axis = lambda p: Vector((0, catmull(CLK, p.z, 1), p.z))
        # Fur reads as light tips over a dark base: the band and the root of every tuft are the dark slot, the pointed ends the light one. The tufts
        # differ in width, height and lean, and some split into two points, so the edge is uneven and not a row of identical teeth.
        B = [[cloak_pt(z, -1 + 2.0 * i / 20, 0.007) for z in (1.536, 1.506, 1.472)] for i in range(21)]
        mb.grid(B, lambda i, j: DETAIL + 1, axis=axis, tag='cloak')
        def hsh(a, b):
            return (math.sin(a * 127.1 + b * 311.7) * 43758.5453) % 1.0
        for r, (z0, n) in enumerate(((1.508, 21), (1.470, 18), (1.432, 15))):
            du = 2.0 / n
            for k in range(n):
                h1, h2, h3 = hsh(r, k), hsh(r + 7, k), hsh(r + 3, k + 5)
                u = -1 + du * (k + (0.5 if r % 2 else 0.0)) + du * 0.5 + (h1 - 0.5) * du * 0.5
                if abs(u) > 0.97 or (hood and abs(u) < 0.14 and r < 2):
                    continue
                zt = z0 + (h2 - 0.5) * 0.014
                ex = 0.010 + 0.004 * r + h3 * 0.004
                w = du * (0.50 + 0.30 * h2)
                zm = zt - 0.024
                bl, br = cloak_pt(zt, u - w, ex), cloak_pt(zt, u + w, ex)
                ml, mr = cloak_pt(zm, u - w * 0.85, ex + 0.004), cloak_pt(zm, u + w * 0.85, ex + 0.004)
                lean = (h3 - 0.5) * w * 0.8
                ids_ = [mb.vert(p, 'cloak') for p in (bl, br, mr, ml)]
                mb.face((ids_[0], ids_[1], ids_[2], ids_[3]), DETAIL + 1, axis)
                ln = 0.030 + 0.050 * h1
                if h3 < 0.45:                       # one point
                    tip = mb.vert(cloak_pt(zm - ln, u + lean, ex + 0.010), 'cloak')
                    mb.face((ids_[3], ids_[2], tip), DETAIL, axis)
                else:                               # two points with a notch between them
                    mc = mb.vert(cloak_pt(zm + 0.006, u, ex + 0.005), 'cloak')
                    t1 = mb.vert(cloak_pt(zm - ln, u - w * 0.5 + lean, ex + 0.010), 'cloak')
                    t2 = mb.vert(cloak_pt(zm - ln * (0.55 + 0.4 * h2), u + w * 0.5 + lean, ex + 0.010), 'cloak')
                    mb.face((ids_[3], mc, t1), DETAIL, axis)
                    mb.face((mc, ids_[2], t2), DETAIL, axis)
    return mb

def build_cloak_body(body, tier=1):
    return build_cloak_any('cloak_cloak', tier, 0.405, True, False)

def build_mantle_body(body, tier=1):
    return build_cloak_any('mantle_cloak', tier, 0.76, False, True)

# <<< cloak

def mail_uv2(tag, p):
    """the rest-pose map for mail: u metres round the part, v metres along it (the shader draws the rings from it)"""
    if tag in ('armL', 'armR', 'padL', 'padR'):
        side = 1 if tag.endswith('L') else -1
        c = arm_path(side, [abs(p.x)])[0]
        return math.atan2(p.z - c.z, p.y - c.y) * 0.055, abs(p.x), 2 * math.pi * 0.055
    if tag == 'head':
        return math.atan2(p.x, -(p.y - 0.006)) * 0.10, p.z, 2 * math.pi * 0.10
    return math.atan2(p.x, -p.y) * 0.15, p.z, 2 * math.pi * 0.15

SETS = {
    'linen': {'pieces': {'linen_body': build_linen_body, 'linen_head': build_linen_head, 'linen_hands': build_linen_hands, 'linen_feet': build_linen_feet}, 'pal': LINEN_PAL},
    'chain': {'pieces': {'chain_body': build_chain_body, 'chain_head': build_chain_head, 'chain_hands': build_chain_hands, 'chain_feet': build_chain_feet}, 'pal': CHAIN_PAL, 'mail': True},
    'plate': {'pieces': {'plate_body': build_plate_body, 'plate_head': build_plate_head, 'plate_hands': build_plate_hands, 'plate_feet': build_plate_feet}, 'pal': PLATE_PAL},
    'cloak': {'pieces': {'cloak_cloak': build_cloak_body}, 'pal': CLOAK_PAL},
    'mantle': {'pieces': {'mantle_cloak': build_mantle_body}, 'pal': MANTLE_PAL},
    'hide': {'pieces': {'hide_body': build_hide_body, 'hide_head': build_hide_head, 'hide_hands': build_hide_hands, 'hide_feet': build_hide_feet}, 'pal': HIDE_PAL},
}

def run():
    body = Body()
    objs = []
    for sname, spec in SETS.items():
        if WHICH not in ('all', sname):
            continue
        for pname, fn in spec['pieces'].items():
            armour_lib.UV2_FN = mail_uv2 if spec.get('mail') else None
            mb = fn(body, 2)                       # with the tier-2 detail faces: the game drops them for tier 1
            ob = merge_and_make(mb, body, body_slots(spec['pal'][1]))
            tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            print('PIECE', pname, 'verts', len(ob.data.vertices), 'tris', tris)
            objs.append(ob)
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        hide_hoodie(body, hide_shoes=True)
        cam = render_setup()
        for down in (False, True):
            posed_preview(body, down)
            bpy.context.view_layer.update()
            tag = 'down' if down else 'tpose'
            for v, loc, tg, lens in (('front', (0, -4.2, 0.95), (0, 0, 0.95), 60), ('side', (4.2, 0, 0.95), (0, 0, 0.95), 60), ('back', (0, 4.2, 0.95), (0, 0, 0.95), 60),
                                     ('34', (3.0, -3.0, 1.2), (0, 0, 0.95), 60), ('cfront', (0, -3.0, 1.25), (0, 0, 1.2), 110), ('c34', (2.2, -2.2, 1.35), (0, 0, 1.2), 110),
                                     ('cback', (0, 3.0, 1.25), (0, 0, 1.2), 110), ('cside', (3.0, 0, 1.25), (0, 0, 1.2), 110)):
                if not down and v in ('cfront', 'cback', 'cside', 'c34'):
                    continue
                shoot(cam, loc, tg, os.path.join(PREVIEW, '%s_%s_%s.png' % (WHICH, tag, v)), lens)
        posed_preview(body, False)
    if EXPORT:
        export_glb(body, objs, os.path.join(EXPORT, 'armour_%s.glb' % WHICH))

run()
