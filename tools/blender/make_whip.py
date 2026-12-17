# The whip's handle: a braided leather grip with a brass pommel and ferrule and a wrist loop, made from scratch (no downloads).
# The lash is not in the model: character.gd draws it each frame (lash.gd) from the ferrule's tip, the top of this model.
# Same convention as make_weapons.py: the grip at the origin, the handle along +Z in Blender (+Y in Godot), about 0.37 m long.
# Material names matter: character.gd's _fill colours "leather", "wrap" and "strap" from the gear piece's handle colour and leaves "metal".
# Run: blender --background --python tools/blender/make_whip.py -- <out dir>
import bpy, bmesh, sys, os, math

OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, col):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes.clear()
    out = m.node_tree.nodes.new("ShaderNodeOutputMaterial")
    b = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    b.inputs["Base Color"].default_value = (col[0], col[1], col[2], 1.0)
    b.inputs["Roughness"].default_value = 0.6
    m.node_tree.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m

LEATHER = mat("leather", (0.42, 0.27, 0.15))
WRAP = mat("wrap", (0.22, 0.14, 0.09))
METAL = mat("metal", (0.72, 0.6, 0.32))
STRAP = mat("strap", (0.3, 0.19, 0.1))

def finish(o, m, smooth=True):
    o.data.materials.append(m)
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True

def braided(z0, z1, rings=20, sides=12, r0=0.0165):
    # a rope of three strands: the radius swells in three lobes that turn along the grip
    me = bpy.data.meshes.new("grip")
    bm = bmesh.new()
    rs = []
    for i in range(rings):
        z = z0 + (z1 - z0) * i / (rings - 1)
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            r = r0 * (1.0 + 0.17 * math.cos(3 * a + 26.0 * z))
            ring.append(bm.verts.new((r * math.cos(a), r * math.sin(a), z)))
        rs.append(ring)
    for i in range(rings - 1):
        for k in range(sides):
            bm.faces.new((rs[i][k], rs[i][(k + 1) % sides], rs[i + 1][(k + 1) % sides], rs[i + 1][k]))
    bm.faces.new(rs[0][::-1])
    bm.faces.new(rs[-1])
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("grip", me)
    bpy.context.collection.objects.link(o)
    finish(o, LEATHER)
    return o

def cyl(name, r, z0, z1, m, sides=14, r1=None):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=r if r1 is None else r1, depth=z1 - z0, location=(0, 0, (z0 + z1) / 2))
    o = bpy.context.active_object
    o.name = name
    finish(o, m)
    return o

braided(-0.115, 0.125)
cyl("band_lo", 0.0188, -0.13, -0.108, WRAP)
cyl("band_hi", 0.0188, 0.112, 0.136, WRAP)
bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=7, radius=0.028, location=(0, 0, -0.158))
o = bpy.context.active_object
finish(o, METAL)
cyl("neck", 0.014, -0.14, -0.125, METAL, 10)
cyl("ferrule", 0.021, 0.136, 0.17, METAL, 14, 0.012)
bpy.ops.mesh.primitive_torus_add(major_radius=0.012, minor_radius=0.004, major_segments=10, minor_segments=5, location=(0, 0, 0.18))
o = bpy.context.active_object
o.rotation_euler = (math.pi / 2, 0, 0)
finish(o, METAL)
# the wrist loop hangs from the pommel
bpy.ops.mesh.primitive_torus_add(major_radius=0.05, minor_radius=0.0065, major_segments=16, minor_segments=5, location=(0, 0, -0.245))
o = bpy.context.active_object
o.rotation_euler = (math.pi / 2, 0, 0)
finish(o, STRAP)

bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "whip.glb"), export_format='GLB', use_selection=True, export_animations=False)
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
print("WEAPON whip tris", tris)
