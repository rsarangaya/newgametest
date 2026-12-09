# Converts pieces of Quaternius' Stylized Nature MegaKit (CC0, glTF) to small .glb files for Godot, without images (Godot
# assigns the shared textures by material name), with simplified versions: trees get a far-away copy (`_far`), grass and
# flowers are thinned for scattering by the thousand.
#   blender --background --python tools/blender/make_nature.py -- <kit glTF dir> <out dir>
import bpy, sys, os
from mathutils import Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
KIT, OUT = argv[0], argv[1]
os.makedirs(OUT, exist_ok=True)

# name: [decimate ratio for the main copy, ratio for a far copy or None]
PIECES = {
    'CommonTree_1': [0.55, 0.06], 'CommonTree_2': [0.55, 0.06], 'CommonTree_3': [0.7, 0.08], 'CommonTree_4': [0.6, 0.06],
    'CommonTree_5': [0.6, 0.06], 'Pine_1': [0.6, 0.07], 'Pine_2': [0.6, 0.07], 'Pine_3': [0.6, 0.07],
    'TwistedTree_1': [0.4, 0.05],
    'Bush_Common': [0.45, None], 'Bush_Common_Flowers': [0.4, None],
    'Grass_Common_Short': [0.35, None], 'Grass_Wispy_Short': [0.3, None], 'Grass_Common_Tall': [0.4, None],
    'Flower_3_Group': [0.35, None], 'Flower_4_Group': [0.25, None], 'Fern_1': [0.6, None], 'Plant_1': [1.0, None], 'Clover_1': [0.5, None],
    'Rock_Medium_1': [1.0, None], 'Rock_Medium_2': [1.0, None], 'Rock_Medium_3': [1.0, None],
    'Pebble_Round_1': [0.5, None], 'Pebble_Round_3': [0.5, None], 'RockPath_Round_Wide': [0.12, None], 'RockPath_Round_Small_1': [0.25, None],
    'Mushroom_Common': [0.5, None],
}

def load(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KIT, name + '.gltf'))
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    for o in meshes:
        o.data = o.data.copy()
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = Matrix()
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    return bpy.context.view_layer.objects.active

def save(ob, ratio, path):
    if ratio < 0.999:
        md = ob.modifiers.new('dec', 'DECIMATE')
        md.ratio = ratio
        md.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier='dec')
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_yup=True, export_image_format='NONE')
    return tris

for name, (r, far) in PIECES.items():
    ob = load(name)
    t = save(ob, r, os.path.join(OUT, name.lower() + '.glb'))
    msg = 'NATURE %s tris %d' % (name, t)
    if far:
        ob = load(name)
        msg += '  far %d' % save(ob, far, os.path.join(OUT, name.lower() + '_far.glb'))
    print(msg, [m.name for m in ob.data.materials])
