# Converts animated FBX monsters (Quaternius, CC0) to .glb for Godot and prints their clip names.
#   blender --background --python tools/blender/convert_fbx.py -- <out_dir> <in.fbx> [<in.fbx> ...]
import bpy, sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
out = argv[0]
os.makedirs(out, exist_ok=True)
for path in argv[1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path, automatic_bone_orientation=True)
    base = os.path.splitext(os.path.basename(path))[0]
    name = base.lower()
    # the FBX files don't carry their texture: link <pack>/Textures/<Model>_Texture.png into image-less materials
    tex = os.path.join(os.path.dirname(os.path.dirname(path)), 'Textures', base + '_Texture.png')
    if os.path.exists(tex):
        img = bpy.data.images.load(tex)
        img.pack()
        for m in bpy.data.materials:
            if not m.use_nodes or any(n.type == 'TEX_IMAGE' for n in m.node_tree.nodes):
                continue
            bsdf = next((n for n in m.node_tree.nodes if n.type in ('BSDF_PRINCIPLED', 'BSDF_DIFFUSE')), None)
            if bsdf:
                tn = m.node_tree.nodes.new('ShaderNodeTexImage')
                tn.image = img
                m.node_tree.links.new(tn.outputs['Color'], bsdf.inputs['Base Color' if bsdf.type == 'BSDF_PRINCIPLED' else 'Color'])
        print('TEXTURE', name, tex)
    clips = sorted(a.name for a in bpy.data.actions)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    zs = [(o.matrix_world @ v.co).z for o in bpy.data.objects if o.type == 'MESH' for v in o.data.vertices]
    print('MODEL', name, 'tris', tris, 'height %.2f' % (max(zs) - min(zs) if zs else 0), 'clips', clips)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + '.glb'), export_format='GLB', export_animations=True,
                              export_animation_mode='ACTIONS', export_skins=True, export_yup=True)
