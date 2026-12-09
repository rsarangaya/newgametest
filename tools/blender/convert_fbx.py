# Converts animated FBX monsters (Quaternius, CC0) to .glb for Godot and prints their clip names.
#   blender --background --python tools/blender/convert_fbx.py -- <out_dir> <in.fbx> [<in.fbx> ...]
import bpy, sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
out = argv[0]
os.makedirs(out, exist_ok=True)
for path in argv[1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=True)
    name = os.path.splitext(os.path.basename(path))[0].lower()
    clips = sorted(a.name for a in bpy.data.actions)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    zs = [(o.matrix_world @ v.co).z for o in bpy.data.objects if o.type == 'MESH' for v in o.data.vertices]
    print('MODEL', name, 'tris', tris, 'height %.2f' % (max(zs) - min(zs) if zs else 0), 'clips', clips)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + '.glb'), export_format='GLB', export_animations=True,
                              export_animation_mode='ACTIONS', export_skins=True, export_yup=True)
