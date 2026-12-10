# Weapons for the hands: Quaternius Medieval Weapons Pack (Sept 2018, CC0, .blend sources) and KayKit Adventurers' staff, wand
# and spellbook (CC0, glTF). Each is scaled to a real size and exported as godot/assets/weapons/<name>.glb with the grip at the
# origin and the blade (or shaft) along +Y in Godot (+Z in Blender), the same convention as the old placeholder sword, so
# character.gd puts any of them in the hand the same way.
# Run: blender --background --python tools/blender/make_weapons.py -- <downloads dir> <out dir>
import bpy, sys, os

args = sys.argv[sys.argv.index("--") + 1:]
DL, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
QW = os.path.join(DL, "weapons", "Medieval Weapons Pack - Sept 2018", "Blends")
KK = os.path.join(DL, "kaykit")
Q_SCALE = 0.175           # the pack's swords are ~5.4 units long: about 0.95 m
SHIELD_SCALE = 0.22       # its shields are 2 units wide: about 0.45 m

def principled():
    # the pack's materials are Diffuse BSDF nodes, which the glTF exporter ignores (everything came out white): rebuild them
    # as principled materials with the same colour
    for m in bpy.data.materials:
        col = tuple(m.diffuse_color)
        if m.use_nodes:
            src = next((n for n in m.node_tree.nodes if n.type in ('BSDF_DIFFUSE', 'BSDF_PRINCIPLED')), None)
            if src:
                col = tuple(src.inputs[0].default_value)
            m.node_tree.nodes.clear()
        else:
            m.use_nodes = True
            m.node_tree.nodes.clear()
        out = m.node_tree.nodes.new("ShaderNodeOutputMaterial")
        b = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
        b.inputs["Base Color"].default_value = col
        b.inputs["Roughness"].default_value = 0.6
        m.node_tree.links.new(b.outputs["BSDF"], out.inputs["Surface"])

def export(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format='GLB', use_selection=True, export_animations=False)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print("WEAPON", name, "tris", tris)

def scaled(s):
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.parent is None:
            o.scale = (o.scale[0] * s, o.scale[1] * s, o.scale[2] * s)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

for f in sorted(os.listdir(QW)):
    if not f.endswith(".blend"):
        continue
    bpy.ops.wm.open_mainfile(filepath=os.path.join(QW, f))
    for o in list(bpy.data.objects):          # cameras and lights from the source scenes
        if o.type != 'MESH':
            bpy.data.objects.remove(o, do_unlink=True)
    name = f[:-6].lower()
    principled()
    scaled(SHIELD_SCALE if name.startswith("shield") else Q_SCALE)
    export(name)

for f, s in [("staff", 0.5), ("wand", 0.4), ("spellbook_open", 0.4)]:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(KK, f + ".gltf"))
    scaled(s)
    export(f.replace("_open", ""))
