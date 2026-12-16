extends RefCounted
# Kit models (Quaternius Medieval Village and Stylized Nature MegaKits, CC0): loads a .glb, takes its mesh and gives every
# surface a shared cel-shaded material chosen by the kit's material name, with the kit's colour texture. Leaves, flowers and
# grass are alpha cut-outs without ink outlines. Models come from tools/blender/make_village.py and make_nature.py.

const Toon := preload("res://scripts/toon.gd")
const CUTOUT_SHADER := preload("res://shaders/toon_cutout.gdshader")
const V := "res://assets/village/tex/"
const N := "res://assets/nature/tex/"
const T := "res://assets/town/tex/"
const TEX := {
	"MI_WoodTrim": V + "T_WoodTrim_BaseColor.png", "MI_WoodTrim_Wear": V + "T_WoodTrim_BaseColor.png",
	"MI_RockTrim": V + "T_RockTrim_BaseColor.png", "MI_Brick": V + "T_Brick_BaseColor.png", "MI_RedBrick": V + "T_RedBrick_BaseColor.png",
	"MI_UnevenBrick": V + "T_UnevenBrick_BaseColor.png", "MI_Plaster": V + "T_Plaster_BaseColor.png", "MI_RoundTiles": V + "T_RoundTiles_BaseColor.png",
	"Bark_NormalTree": N + "Bark_NormalTree.png", "Bark_TwistedTree": N + "Bark_TwistedTree.png", "Leaves_NormalTree": N + "Leaves_NormalTree_C.png",
	"Leaves_TwistedTree": N + "Leaves_TwistedTree_C.png", "Leaves_Pine": N + "Leaf_Pine_C.png", "Leaves": N + "Leaves.png", "Flowers": N + "Flowers.png",
	"Grass": N + "Grass.png", "MI_Vine": T + "T_VineLeaf.png", "MI_MetalOrnaments": T + "T_MetalOrnaments_BaseColor.png", "Mushrooms": N + "Mushrooms.png", "PathRocks": N + "PathRocks_Diffuse.png", "Rocks": N + "Rocks_Diffuse.png",
}
const CUTOUT := ["MI_Vine", "Leaves_NormalTree", "Leaves_TwistedTree", "Leaves_Pine", "Leaves", "Flowers", "Grass", "Blossom", "BushGreen"]
const GRAY := {"Blossom": [N + "Leaves_NormalTree_C.png", Color(1.0, 0.66, 0.8)], "BushGreen": [N + "Leaves_TwistedTree_C.png", Color(0.42, 0.72, 0.3)]}      # cherry blossom: leaf shapes, pink colour
# warm the kit's colours a touch toward the anime palette (plaster creamier, roof tiles redder)
const TINT := {"MI_Plaster": Color(1.06, 1.0, 0.9), "MI_RoundTiles": Color(1.12, 0.92, 0.88), "Grass": Color(0.62, 0.95, 0.5),
	"Leaves_NormalTree": Color(0.95, 1.05, 0.85), "Rocks": Color(1.0, 0.97, 1.05)}

static var mats := {}
static var meshes := {}
static var stash := {}                                # material -> its outline pass, kept here while the outlines are switched off

# the ink outline of every kit material on or off (Low turns it off: it doubles the triangles the card draws)
static func set_outlines(on: bool) -> void:
	for n in mats:
		var m = mats[n]
		if on and stash.has(m):
			m.next_pass = stash[m]
			stash.erase(m)
		elif not on and m.next_pass != null:
			stash[m] = m.next_pass
			m.next_pass = null

static func material(name: String) -> Material:
	if mats.has(name):
		return mats[name]
	var tex: Texture2D = load(TEX[name]) if TEX.has(name) else null
	var col: Color = TINT.get(name, Color.WHITE)
	var m: ShaderMaterial
	if name in CUTOUT:
		m = ShaderMaterial.new()
		m.shader = CUTOUT_SHADER
		m.set_shader_parameter("albedo", col)
		m.set_shader_parameter("rim", 0.15)
	else:
		m = Toon.mat(col, false, {"width": 1.4, "rim": 0.3}).duplicate()
		m.next_pass = m.next_pass.duplicate() if m.next_pass else null
	if GRAY.has(name):
		tex = load(GRAY[name][0])
		m.set_shader_parameter("albedo", GRAY[name][1])
		m.set_shader_parameter("tex_gray", 1.0)
	if tex:
		m.set_shader_parameter("use_tex", true)
		m.set_shader_parameter("albedo_tex", tex)
	mats[name] = m
	return m

# the model's mesh with the shared materials on its surfaces (cached per file); `swap` renames materials ({"Leaves_NormalTree": "Blossom"})
static func mesh(file: String, swap := {}) -> ArrayMesh:
	var key := file + str(swap)
	if meshes.has(key):
		return meshes[key]
	var scene: Node = (load(file) as PackedScene).instantiate()
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var src: Mesh = mi.mesh
	var am := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var sm: Material = src.surface_get_material(s)
		var mn: String = sm.resource_name if sm else ""
		am.surface_set_material(s, material(swap.get(mn, mn)))
	scene.free()
	meshes[key] = am
	return am
