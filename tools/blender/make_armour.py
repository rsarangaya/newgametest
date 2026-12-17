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
    if 0.22 < u < 0.78 and vt < 0.34:
        return True
    if (0.315 < u < 0.365 or 0.635 < u < 0.685) and 0.40 < vt < 0.66:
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

def shirt_from_hoodie(mb, body, zmin, zmax, grow, slot, bell=0.0, cuff=None, torso_grow=None, drop_hood=True):
    """the hoodie's surface (continuous, its own skin weights and UVs), reshaped: torso pulled in to the table, sleeves to the arm radius"""
    tg = grow if torso_grow is None else torso_grow
    def shape(q, n):
        ax = abs(q.x)
        arm = smoothstep(0.125, 0.20, ax) if abs(q.z - 1.40) < 0.16 else 0.0
        t = torso_fit(q, tg)
        s = sleeve_fit(q, grow, bell)
        return t.lerp(s, arm)
    return add_surface(mb, body, (1,), zmin, zmax, 0.0, lambda c, n: slot, tag='tops', reshape=shape, drop=hoodie_drop if drop_hood else None, uvs=True, smooth=3)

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
            radii = [(r, u) for r, u in zip(rs, ru)]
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

def shoe(mb, body, off, upper, sole):
    """the player's own shoe pushed out, and a second skin just under it without an outline, so its seams do not show as black cuts"""
    cut = lambda c, n: sole if (n.z < -0.55 or c.z < 0.014) else upper
    add_surface(mb, body, (3,), -1.0, 1.0, off, cut, tag='legs', dissolve=0.1)
    first = len(mb.f)
    add_surface(mb, body, (3,), -1.0, 1.0, off - 0.003, cut, tag='legs', dissolve=0.1)
    mb.lin.update(range(first, len(mb.f)))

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
    shoe(mb, body, 0.009, 0, 2)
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
    shoe(mb, body, 0.007, 5, 7)
    add_surface(mb, body, (3,), 0.074, 0.098, 0.013, lambda c, n: 2, tag='legs')                 # the ankle wrap, from the shoe's own surface
    return mb

SETS = {
    'linen': {'pieces': {'linen_body': build_linen_body, 'linen_head': build_linen_head, 'linen_hands': build_linen_hands, 'linen_feet': build_linen_feet}, 'pal': LINEN_PAL},
    'hide': {'pieces': {'hide_body': build_hide_body, 'hide_head': build_hide_head, 'hide_hands': build_hide_hands, 'hide_feet': build_hide_feet}, 'pal': HIDE_PAL},
}

def run():
    body = Body()
    objs = []
    for sname, spec in SETS.items():
        if WHICH not in ('all', sname):
            continue
        for pname, fn in spec['pieces'].items():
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
