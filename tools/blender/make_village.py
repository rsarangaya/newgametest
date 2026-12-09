# Builds whole fantasy houses from Quaternius' Medieval Village MegaKit (CC0, modular glTF pieces on a 2 m grid) and exports
# each as one .glb (pieces joined, one surface per material) so a house is a handful of draw calls in Godot.
#   blender --background --python tools/blender/make_village.py -- <kit glTF dir> <out dir> [tex_size]
# Wall pieces span local x -1..1 with their outside facing -y; roofs RoundTiles_WxL span width on x, ridge along y;
# Roof_Front_BrickW is the gable end for a house W wide. One storey is 3 m.
import bpy, sys, os, math, random
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
KIT, OUT = argv[0], argv[1]
TEX = int(argv[2]) if len(argv) > 2 else 1024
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
    for o in meshes:                                  # bake parent transforms, keep only meshes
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

def put(parts, name, at, rot_deg=0.0):
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.radians(rot_deg), 4, 'Z')
    for src in piece(name):
        o = src.copy()
        o.data = src.data.copy()
        o.data.transform(m)
        o.hide_render = False
        bpy.context.scene.collection.objects.link(o)
        o.hide_set(False)
        parts.append(o)

def walls(parts, w, l, z, kind, door_side=None, rng=None):
    # ring of 2 m wall pieces round a w x l footprint (centred), outside facing out; corners get posts
    sides = [((0, -l / 2), 0, w), ((0, l / 2), 180, w), ((-w / 2, 0), -90, l), ((w / 2, 0), 90, l)]
    for si, ((cx, cy), rot, length) in enumerate(sides):
        n = int(length // 2)
        for i in range(n):
            off = -length / 2 + 1 + i * 2
            x, y = (cx + off, cy) if rot in (0, 180) else (cx, cy + off)
            if door_side == si and i == n // 2:
                nm = kind['door']
            elif (i + si) % 2 == 1 or n == 1:
                nm = rng.choice(kind['windows'])
            else:
                nm = kind['plain']
            put(parts, nm, (x, y, z), rot)
    for sx in (-1, 1):
        for sy in (-1, 1):
            put(parts, kind['corner'], (sx * w / 2, sy * l / 2, z))

PLASTER = {'plain': 'Wall_Plaster_Straight', 'windows': ['Wall_Plaster_Window_Wide_Round', 'Wall_Plaster_Window_Thin_Round'],
           'door': 'Wall_Plaster_Door_Round', 'corner': 'Corner_Exterior_Wood'}
TIMBER = {'plain': 'Wall_Plaster_WoodGrid', 'windows': ['Wall_Plaster_Window_Wide_Flat', 'Wall_Plaster_Window_Wide_Round'],
          'door': 'Wall_Plaster_Door_Flat', 'corner': 'Corner_Exterior_Wood'}
BRICK = {'plain': 'Wall_UnevenBrick_Straight', 'windows': ['Wall_UnevenBrick_Window_Wide_Round', 'Wall_UnevenBrick_Window_Thin_Round'],
         'door': 'Wall_UnevenBrick_Door_Round', 'corner': 'Corner_Exterior_Wood'}

def house(name, w, l, floors, chimney=False, seed=1):
    rng = random.Random(seed)
    parts = []
    for f, kind in enumerate(floors):
        walls(parts, w, l, f * STOREY, kind, door_side=0 if f == 0 else None, rng=rng)
        if f > 0:
            for (cx, cy), rot, length in [((0, -l / 2), 0, w), ((0, l / 2), 180, w), ((-w / 2, 0), -90, l), ((w / 2, 0), 90, l)]:
                for i in range(int(length // 2)):
                    off = -length / 2 + 1 + i * 2
                    put(parts, 'Wall_BottomCover', (cx + off, cy, f * STOREY) if rot in (0, 180) else (cx, cy + off, f * STOREY), rot)
    top = len(floors) * STOREY
    put(parts, 'Roof_RoundTiles_%dx%d' % (w, l), (0, 0, top))
    put(parts, 'Roof_Front_Brick%d' % w, (0, -l / 2, top), 0)
    put(parts, 'Roof_Front_Brick%d' % w, (0, l / 2, top), 180)
    if chimney:
        put(parts, 'Prop_Chimney', (w / 2 - 1.0, l / 4, top + 0.6))
    export(name, parts)

def prop(name, src):
    parts = []
    put(parts, src, (0, 0, 0))
    export(name, parts)

def export(name, parts):
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    # one material per kind (the importer made MI_Plaster.001, .002 ...)
    for s in ob.material_slots:
        if s.material and '.' in s.material.name:
            base = bpy.data.materials.get(s.material.name.split('.')[0])
            if base:
                s.material = base
    bpy.ops.object.material_slot_remove_unused()
    me = ob.data
    # merge slots that point at the same material
    seen = {}
    remap = {}
    for i, s in enumerate(ob.material_slots):
        key = s.material.name if s.material else ''
        remap[i] = seen.setdefault(key, len(seen))
    for p in me.polygons:
        p.material_index = remap[p.material_index]
    mats = [None] * len(seen)
    for i, s in enumerate(ob.material_slots):
        mats[remap[i]] = s.material
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.001)
    bpy.ops.object.mode_set(mode='OBJECT')
    # glTF is y-up and -z forward: the house front (-y in Blender) becomes +z in Godot
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + '.glb'), export_format='GLB', use_selection=True,
                              export_yup=True, export_image_format='NONE')
    print('HOUSE', name, 'tris', tris, 'materials', [m.name for m in me.materials])
    bpy.data.objects.remove(ob)

bpy.ops.wm.read_factory_settings(use_empty=True)
done_imgs = set()
def shrink_images():
    for im in bpy.data.images:
        if im.name in done_imgs or im.size[0] <= TEX:
            continue
        im.scale(TEX, int(TEX * im.size[1] / im.size[0]))
        done_imgs.add(im.name)

# load every piece first so the images can be shrunk once
for nm in ['Wall_Plaster_Straight', 'Wall_Plaster_Window_Wide_Round', 'Wall_Plaster_Window_Thin_Round', 'Wall_Plaster_Door_Round',
           'Wall_Plaster_WoodGrid', 'Wall_Plaster_Window_Wide_Flat', 'Wall_Plaster_Door_Flat', 'Wall_UnevenBrick_Straight',
           'Wall_UnevenBrick_Window_Wide_Round', 'Wall_UnevenBrick_Window_Thin_Round', 'Wall_UnevenBrick_Door_Round',
           'Corner_Exterior_Wood', 'Wall_BottomCover', 'Prop_Chimney', 'Prop_Wagon', 'Prop_Crate', 'Prop_WoodenFence_Single',
           'Prop_WoodenFence_Extension1']:
    piece(nm)
for w, l in [(4, 4), (4, 6), (6, 6), (6, 8), (6, 10), (8, 10), (8, 12)]:
    piece('Roof_RoundTiles_%dx%d' % (w, l))
for w in (4, 6, 8):
    piece('Roof_Front_Brick%d' % w)
shrink_images()

house('house_cottage', 4, 6, [PLASTER], seed=1)
house('house_small', 4, 4, [BRICK], seed=2)
house('house_timber', 6, 8, [BRICK, TIMBER], chimney=True, seed=3)
house('house_plaster2', 6, 6, [PLASTER, PLASTER], chimney=True, seed=4)
house('house_long', 6, 10, [BRICK, TIMBER], seed=5)
house('house_hall', 8, 12, [BRICK, TIMBER, TIMBER], chimney=True, seed=6)     # guild hall / inn size
house('house_shop', 8, 10, [BRICK, PLASTER], seed=7)
prop('prop_wagon', 'Prop_Wagon')
prop('prop_crate', 'Prop_Crate')
prop('prop_fence', 'Prop_WoodenFence_Extension1')
