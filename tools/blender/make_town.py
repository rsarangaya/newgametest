# Aldwick's extra buildings from Quaternius' Medieval Village MegaKit (CC0, modular glTF on a 2 m grid), each exported as one .glb
# (pieces joined, one surface per material, no images: Godot shares the kit textures by material name, see props.gd). Same helpers
# as make_village.py: wall pieces span local x -1..1 with the outside facing -y; one storey is 3 m; the front (door) is -y -> +z in Godot.
#   blender --background --python tools/blender/make_town.py -- <kit glTF dir> <out dir>
import bpy, sys, os, math, random
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
KIT, OUT = argv[0], argv[1]
os.makedirs(OUT, exist_ok=True)
STOREY = 3.0
lib = {}

def piece(name):
    if name in lib:
        return lib[name]
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, name + '.gltf'))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH']
    for o in meshes:
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = Matrix()
    for o in new:
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
    for o in meshes:
        o.hide_set(True)
        o.hide_render = True
    lib[name] = meshes
    return meshes

def put(parts, name, at, rot_deg=0.0, scale=1.0):
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.radians(rot_deg), 4, 'Z') @ Matrix.Scale(scale, 4)
    for src in piece(name):
        o = src.copy()
        o.data = src.data.copy()
        o.data.transform(m)
        o.hide_render = False
        bpy.context.scene.collection.objects.link(o)
        o.hide_set(False)
        parts.append(o)

def walls(parts, w, l, z, kind, door_side=None, rng=None, skip=(), upper_door=False):
    sides = [((0, -l / 2), 0, w), ((0, l / 2), 180, w), ((-w / 2, 0), -90, l), ((w / 2, 0), 90, l)]
    for si, ((cx, cy), rot, length) in enumerate(sides):
        if si in skip:
            continue
        n = int(length // 2)
        for i in range(n):
            off = -length / 2 + 1 + i * 2
            x, y = (cx + off, cy) if rot in (0, 180) else (cx, cy + off)
            if door_side == si and i == n // 2:
                nm = kind['door']
            elif upper_door and si == 0 and i == n // 2:
                nm = 'Wall_Plaster_Door_Flat'
            elif (i + si) % 2 == 1 or n == 1:
                nm = rng.choice(kind['windows'])
            else:
                nm = kind['plain']
            put(parts, nm, (x, y, z), rot)
    for sx in (-1, 1):
        for sy in (-1, 1):
            if (sy == 1 and 1 in skip) or (sy == -1 and 0 in skip):
                continue
            put(parts, kind['corner'], (sx * w / 2, sy * l / 2, z))

PLASTER = {'plain': 'Wall_Plaster_Straight', 'windows': ['Wall_Plaster_Window_Wide_Round', 'Wall_Plaster_Window_Thin_Round'],
           'door': 'Wall_Plaster_Door_Round', 'corner': 'Corner_Exterior_Wood'}
TIMBER = {'plain': 'Wall_Plaster_WoodGrid', 'windows': ['Wall_Plaster_Window_Wide_Flat', 'Wall_Plaster_Window_Wide_Round'],
          'door': 'Wall_Plaster_Door_Flat', 'corner': 'Corner_Exterior_Wood'}
BRICK = {'plain': 'Wall_UnevenBrick_Straight', 'windows': ['Wall_UnevenBrick_Window_Wide_Round', 'Wall_UnevenBrick_Window_Thin_Round'],
         'door': 'Wall_UnevenBrick_Door_Round', 'corner': 'Corner_Exterior_Wood'}
BARN = {'plain': 'Wall_Plaster_WoodGrid', 'windows': ['Wall_Plaster_WoodGrid'], 'door': 'Wall_Plaster_Door_Flat', 'corner': 'Corner_Exterior_Wood'}

def storeys(parts, w, l, floors, rng, door_side=0, skip=(), upper_door=False):
    for f, kind in enumerate(floors):
        walls(parts, w, l, f * STOREY, kind, door_side=door_side if f == 0 else None, rng=rng, skip=skip, upper_door=upper_door and f > 0)
        if f > 0:
            for (cx, cy), rot, length in [((0, -l / 2), 0, w), ((0, l / 2), 180, w), ((-w / 2, 0), -90, l), ((w / 2, 0), 90, l)]:
                for i in range(int(length // 2)):
                    off = -length / 2 + 1 + i * 2
                    put(parts, 'Wall_BottomCover', (cx + off, cy, f * STOREY) if rot in (0, 180) else (cx, cy + off, f * STOREY), rot)
    return len(floors) * STOREY

def roof(parts, w, l, top):
    put(parts, 'Roof_RoundTiles_%dx%d' % (w, l), (0, 0, top))
    put(parts, 'Roof_Front_Brick%d' % w, (0, -l / 2, top), 0)
    put(parts, 'Roof_Front_Brick%d' % w, (0, l / 2, top), 180)

def vine(parts, name, x, y, z, rot=0.0):
    put(parts, name, (x, y, z), rot)

def export(name, parts, decimate=None):
    for o in parts:
        for i, m in enumerate(o.data.materials):
            if m and '.' in m.name:
                base = bpy.data.materials.get(m.name.split('.')[0])
                if base:
                    o.data.materials[i] = base
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    me = ob.data
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.001)
    bpy.ops.object.mode_set(mode='OBJECT')
    if decimate:                                              # a tower roof is seen from far: a third of the triangles will do
        md = ob.modifiers.new('dec', 'DECIMATE')
        md.ratio = decimate
        md.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier='dec')
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', use_selection=True,
                              export_yup=True, export_image_format='NONE')
    print('TOWN', name, 'tris', tris, 'materials', [m.name for m in me.materials])
    bpy.data.objects.remove(ob)

def balcony(parts, w, l, z):
    # a deck 2 m deep across the front with railings, on the first-floor level
    for x in range(-w // 2 + 1, w // 2, 2):
        put(parts, 'Floor_WoodDark', (x, -l / 2 - 1.0, z - 0.1))
        put(parts, 'Balcony_Simple_Straight', (x, -l / 2, z))

def house_balcony():
    rng = random.Random(11)
    parts = []
    top = storeys(parts, 6, 8, [PLASTER, TIMBER], rng, upper_door=True)
    balcony(parts, 6, 8, STOREY)
    roof(parts, 6, 8, top)
    put(parts, 'Prop_Chimney', (1.8, 1.5, top + 0.6))
    vine(parts, 'Prop_Vine6', 1.0, -4.0 - 0.12, 2.6)
    vine(parts, 'Prop_Vine1', -2.3, -4.0 - 0.12, 2.8)
    export('house_balcony', parts)

def house_manor():
    rng = random.Random(12)
    parts = []
    top = storeys(parts, 8, 10, [BRICK, PLASTER], rng)
    roof(parts, 8, 10, top)
    put(parts, 'Prop_Chimney', (3.0, 2.0, top + 0.6))
    put(parts, 'Prop_Chimney2', (-3.0, -2.0, top + 0.6))
    vine(parts, 'Prop_Vine9', 3.0, -5.0 - 0.12, 2.9)
    vine(parts, 'Prop_Vine5', -3.2, -5.0 - 0.12, 2.9)
    export('house_manor', parts)

def house_cottage2():
    rng = random.Random(13)
    parts = []
    top = storeys(parts, 4, 6, [TIMBER], rng)
    roof(parts, 4, 6, top)
    put(parts, 'Prop_Chimney', (1.0, 1.2, top + 0.4))
    vine(parts, 'Prop_Vine6', 0.0, 3.0 + 0.12, 2.9, 180)
    export('house_cottage2', parts)

def church():
    rng = random.Random(14)
    parts = []
    top = storeys(parts, 6, 12, [BRICK, BRICK], rng, door_side=-1)
    roof(parts, 6, 12, top)
    ty = -6.0 - 2.0                                         # the bell tower in front of the nave, 4 x 4, three storeys
    tparts = []
    for f in range(3):
        sub = []
        walls(sub, 4, 4, f * STOREY, BRICK, door_side=0 if f == 0 else None, rng=rng, skip=(1,))
        for o in sub:
            o.data.transform(Matrix.Translation(Vector((0, ty, 0))))
        parts.extend(sub)
    put(parts, 'Roof_Tower_RoundTiles', (0, ty, 3 * STOREY), 0, 0.82)
    export('church', parts)

def barn():
    rng = random.Random(15)
    parts = []
    top = storeys(parts, 8, 12, [BARN], rng)
    roof(parts, 8, 12, top)
    export('barn', parts)

def single(name, src, decimate=None):
    parts = []
    put(parts, src, (0, 0, 0), 0)
    export(name, parts, decimate)

bpy.ops.wm.read_factory_settings(use_empty=True)
for nm in ['Wall_Plaster_Straight', 'Wall_Plaster_Window_Wide_Round', 'Wall_Plaster_Window_Thin_Round', 'Wall_Plaster_Door_Round',
           'Wall_Plaster_WoodGrid', 'Wall_Plaster_Window_Wide_Flat', 'Wall_Plaster_Door_Flat', 'Wall_UnevenBrick_Straight',
           'Wall_UnevenBrick_Window_Wide_Round', 'Wall_UnevenBrick_Window_Thin_Round', 'Wall_UnevenBrick_Door_Round',
           'Corner_Exterior_Wood', 'Wall_BottomCover', 'Prop_Chimney', 'Prop_Chimney2', 'Floor_WoodDark', 'Balcony_Simple_Straight',
           'Prop_Vine1', 'Prop_Vine5', 'Prop_Vine6', 'Prop_Vine9', 'Roof_Tower_RoundTiles']:
    piece(nm)
for w, l in [(6, 8), (8, 10), (4, 6), (6, 12), (8, 12)]:
    piece('Roof_RoundTiles_%dx%d' % (w, l))
for w in (4, 6, 8):
    piece('Roof_Front_Brick%d' % w)
for im in bpy.data.images:                                   # the metal texture is 2k: 512 is plenty for fences
    if im.size[0] > 1024:
        im.scale(1024, 1024)

house_balcony()
house_manor()
house_cottage2()
church()
barn()
single('tower_roof', 'Roof_Tower_RoundTiles', 0.3)
single('fence_wood', 'Prop_WoodenFence_Single')
