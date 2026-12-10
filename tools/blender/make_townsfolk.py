# Fantasy townspeople from Quaternius' Modular Character Outfits - Fantasy + Universal Base Characters (both CC0, free tiers):
# each one = an outfit (peasant or ranger, male or female, one of two colourways) + the head, eyes and eyebrows cut from the
# matching base body + hair (and a beard), all skinned to the outfit's armature (the kits share one 65-bone rig, head bones at
# the same place), decimated towards ~12k triangles, base-colour textures only (shrunk for the web), exported as one .glb.
# Run: blender --background --python tools/blender/make_townsfolk.py -- <downloads dir> <out dir>
# where <downloads dir> holds outfits/ and bases/ unzipped (see STATUS.md) and <out dir> is godot/models.
import bpy, sys, os

args = sys.argv[sys.argv.index("--") + 1:]
DL, OUT = args[0], args[1]
OUTFITS = os.path.join(DL, "outfits", "Modular Character Outfits - Fantasy[Standard]")
BASES = os.path.join(DL, "bases", "Universal Base Characters[Standard]")
O_GLTF = os.path.join(OUTFITS, "Exports", "glTF (Godot-Unreal)", "Outfits")
O_TEX = os.path.join(OUTFITS, "Textures")
B_GLTF = os.path.join(BASES, "Base Characters", "Godot - UE")
H_GLTF = os.path.join(BASES, "Hairstyles", "Rigged to Head Bone", "glTF (Godot -Unreal)")
H_TEX = os.path.join(BASES, "Hairstyles", "Textures")
B_TEX = os.path.join(BASES, "Base Characters", "Textures")       # both skin tones live here

TARGET_TRIS = 12000
# name, sex, outfit, colourway (0 = first, 1 = alt), skin (dark/light), hair pieces, hair colour (the kit's hair texture is grey: tinted here), hood
BLACK, BROWN, AUBURN, BLONDE, GREY = (0.16, 0.12, 0.1), (0.42, 0.26, 0.15), (0.7, 0.32, 0.16), (1.0, 0.82, 0.5), (0.95, 0.95, 0.95)
FOLK = [
    ("folk_farmer", "Male", "Peasant", 0, "dark", ["Hair_SimpleParted", "Hair_Beard"], BROWN, False),
    ("folk_labourer", "Male", "Peasant", 1, "light", ["Hair_Buzzed"], BLACK, False),
    ("folk_baker", "Female", "Peasant", 0, "light", ["Hair_Buns"], AUBURN, False),
    ("folk_weaver", "Female", "Peasant", 1, "dark", ["Hair_Long"], BLACK, False),
    ("folk_hunter", "Male", "Ranger", 0, "light", ["Hair_Beard"], BLONDE, True),
    ("folk_scout", "Female", "Ranger", 1, "dark", [], BLACK, True),
    ("folk_elder", "Male", "Peasant", 0, "light", ["Hair_Buzzed", "Hair_Beard"], GREY, False),
    ("folk_ranger", "Female", "Ranger", 0, "light", ["Hair_Long"], BLONDE, False),
]

def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def imp(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in list(new):
        if o.type == 'MESH' and o.name.startswith("Icosphere"):
            new.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)
    return new

def rehome(meshes, arm):
    # skin these meshes to `arm` instead of their own armature (same bone names, same rest pose)
    for m in meshes:
        m.parent = arm
        m.matrix_parent_inverse.identity()
        for mod in m.modifiers:
            if mod.type == 'ARMATURE':
                mod.object = arm

def img(path, size):
    im = bpy.data.images.load(path, check_existing=True)
    if max(im.size) > size:
        im.scale(size, size)
    return im

def tint(src, col):
    # a coloured copy of the grey hair texture: multiply, with a lift so dark colours keep some shine
    import numpy as np
    im = src.copy()
    px = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    for c in range(3):
        px[:, c] = np.clip(px[:, c] * col[c] * 1.35, 0.0, 1.0)
    im.pixels.foreach_set(px.ravel())
    im.update()
    return im

def base_colour_only(mat, image):
    # rebuild as a plain principled material with only the base colour texture (smaller files; the game's toon shader uses only albedo)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = 0.9

def keep_head(body):
    # delete every vertex not mostly weighted to the head and neck
    gi = {g.name: g.index for g in body.vertex_groups}
    keep = {gi.get("Head"), gi.get("neck_01")}
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    for v in body.data.vertices:
        w = sum(g.weight for g in v.groups if g.group in keep)
        v.select = w < 0.5
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.delete(type='VERT')
    bpy.ops.object.mode_set(mode='OBJECT')

def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)

def build(name, sex, outfit, colour, skin, hair, hair_col, hood):
    clear()
    parts = imp(os.path.join(O_GLTF, f"{sex}_{outfit}.gltf"))
    arm = next(o for o in parts if o.type == 'ARMATURE')
    arm.name = "Rig"
    meshes = [o for o in parts if o.type == 'MESH']
    if not hood:
        for o in list(meshes):
            if "Hood" in o.name:
                meshes.remove(o)
                bpy.data.objects.remove(o, do_unlink=True)
    # head, eyes and eyebrows from the base body
    base = imp(os.path.join(B_GLTF, f"Superhero_{sex}_FullBody.gltf"))
    barm = next(o for o in base if o.type == 'ARMATURE')
    bmeshes = [o for o in base if o.type == 'MESH']
    body = next(o for o in bmeshes if o.name.startswith("SuperHero") or o.name.startswith("Superhero"))
    keep_head(body)
    rehome(bmeshes, arm)
    bpy.data.objects.remove(barm, do_unlink=True)
    meshes += bmeshes
    # hair (not under a hood, except a beard)
    for h in hair:
        if hood and h != "Hair_Beard":
            continue
        hp = imp(os.path.join(H_GLTF, h + ".gltf"))
        harm = [o for o in hp if o.type == 'ARMATURE']
        hm = [o for o in hp if o.type == 'MESH']
        rehome(hm, arm)
        for a in harm:
            bpy.data.objects.remove(a, do_unlink=True)
        meshes += hm
    # materials: base colour only, chosen colourway and skin, shrunk
    ofile = {"Peasant": ["T_Peasant_BaseColor.png", "T_Peasant_2_BaseColor.png"], "Ranger": ["T_Ranger_BaseColor.png", "T_Ranger_3_BaseColor.png"]}[outfit][colour]
    sk = {"Male": {"dark": "T_Superhero_Male_Dark.png", "light": "T_Superhero_Male_Ligh.png"},
          "Female": {"dark": "T_Superhero_Female_Dark_BaseColor.png", "light": "T_Superhero_Female_Light_BaseColor.png"}}[sex][skin]
    skin_img = img(os.path.join(B_TEX, sk), 1024)
    hand_img = skin_img if skin == "light" else img(os.path.join(O_TEX, "Base", f"T_Regular_{sex}_Dark_BaseColor.png"), 1024)
    outfit_img = img(os.path.join(O_TEX, outfit, ofile), 1024)
    hair_img = tint(img(os.path.join(H_TEX, "T_Hair_1_BaseColor.png"), 512), hair_col)
    eye_img = img(os.path.join(B_GLTF, "T_Eye_Brown.png"), 256)
    done = set()
    for o in meshes:
        for slot in o.material_slots:
            m = slot.material
            if m is None or m.name in done:
                continue
            done.add(m.name)
            n = m.name
            if "Hair" in n:
                base_colour_only(m, hair_img)
            elif "Eye" in n:
                base_colour_only(m, eye_img)
            elif "Superhero" in n:
                base_colour_only(m, skin_img)
            elif "Regular" in n:
                base_colour_only(m, hand_img)
            else:
                base_colour_only(m, outfit_img)
    # decimate the clothes towards the budget (the face keeps its detail)
    total = sum(tris(o) for o in meshes)
    face = sum(tris(o) for o in bmeshes)
    if total > TARGET_TRIS:
        ratio = max(0.25, (TARGET_TRIS - face) / max(total - face, 1))
        for o in meshes:
            if o in bmeshes or tris(o) < 600:
                continue
            d = o.modifiers.new("dec", 'DECIMATE')
            d.ratio = ratio
            bpy.context.view_layer.objects.active = o
            # the decimate has to come before the armature modifier to be applied
            while o.modifiers.find("dec") > 0:
                bpy.ops.object.modifier_move_up(modifier="dec")
            bpy.ops.object.modifier_apply(modifier="dec")
    after = sum(tris(o) for o in meshes)
    for o in meshes:
        o.name = name + "_" + o.name
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    for o in meshes:
        o.select_set(True)
    out = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False,
        export_image_format='JPEG', export_jpeg_quality=85)
    print(f"BUILT {name}: {total} -> {after} tris, {os.path.getsize(out) // 1024} KB")

for f in FOLK:
    build(*f)
