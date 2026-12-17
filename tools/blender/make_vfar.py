# Very-far copies of the trees (`_vfar`): the simple `_far` models cut down again, for beyond about 150 m where a tree is a few dozen pixels.
# Reads godot/assets/nature/<tree>_far.glb, writes <tree>_vfar.glb next to it (same material names, no images).
#   blender --background --python tools/blender/make_vfar.py -- <nature dir> [ratio]
import bpy, sys, os

argv = sys.argv[sys.argv.index('--') + 1:]
DIR = argv[0]
RATIO = float(argv[1]) if len(argv) > 1 else 0.3
for name in ['commontree_1', 'commontree_3', 'commontree_5', 'pine_1', 'pine_2']:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(DIR, name + '_far.glb'))
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    before = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    md = ob.modifiers.new('dec', 'DECIMATE')
    md.ratio = RATIO
    md.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='dec')
    after = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(DIR, name + '_vfar.glb'), export_format='GLB', use_selection=True, export_yup=True, export_image_format='NONE')
    print('VFAR', name, before, '->', after, [m.name for m in ob.data.materials])
