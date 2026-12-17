extends RefCounted
# Armour that shows on the character. Each set is one .glb (tools/blender/make_armour.py) holding its pieces as meshes skinned to the
# player's own skeleton, named <set>_<slot> (hide_body, hide_head, hide_hands, hide_feet). The faces carry a palette slot in the red
# vertex colour (slot / 10), so a tier is a palette and detail faces (slot >= DETAIL: studs, embroidery) are kept only for the tiers
# that have them. The glb is loaded only when a piece of it is worn. character.gd attaches the piece to its skeleton.
#
# To add a set: make its glb, add an entry here (file, palettes, what each piece hides), and list the gear sets that use it in
# gear.gd LOOKS ("Chain": ["chain", 1]).

const DETAIL := 8

# hide: body surfaces a piece replaces (material name keywords of the Body mesh); the player's trousers always stay.
# hair: how a head piece treats the hair: "cap" (crown squashed, fringe kept), "hood" (the hair under the hood is pulled in), "" (none)
# pal: tier -> palette (slot -> colour, sRGB)
const SETS := {
	"linen": {
		"file": "res://models/armour_linen.glb",
		"hide": {"body": ["Tops", "Bottoms>0.97"], "feet": ["Shoes"]},
		"hair": {"head": "hood"},
		"pal": {
			1: ["f1e0b4", "f3ead2", "7f9bb8", "8a4452", "d6b96a", "b69a6e", "241d27", "5d4b38", "e8d48c"],
			2: ["d4cce8", "ece8f4", "7f6db0", "b0903f", "e8d48a", "b69a6e", "241d27", "5d4b38", "f3e3a0"],
		},
		"detail_from": 2,
	},
	"hide": {
		"file": "res://models/armour_hide.glb",
		"hide": {"body": ["Tops", "Bottoms>0.97"], "feet": ["Shoes"]},
		"hair": {"head": "cap"},
		"pal": {
			1: ["a07040", "f1e4c2", "5a3d26", "a9adb5", "d9c48a", "000000", "241d27", "000000", "c9ccd6"],
			2: ["86613c", "dfe2e8", "46301f", "c2c6ce", "e6c46a", "000000", "241d27", "000000", "e0e3ea"],
		},
		"detail_from": 2,
	},
}

static var _src := {}          # look set -> {piece name -> [mesh, skin]}
static var _built := {}        # "set/slot/tier" -> [mesh, skin]

static func has_look(look: Array) -> bool:
	return look.size() == 2 and SETS.has(str(look[0]))

static func hides(look: Array, slot: String) -> Array:
	return SETS[str(look[0])]["hide"].get(slot, [])

static func hair_mode(look: Array, slot: String) -> String:
	return str(SETS[str(look[0])]["hair"].get(slot, ""))

# the piece for a slot as [mesh, skin], recoloured for the tier; [] when the set has no such piece
static func piece(look: Array, slot: String) -> Array:
	var key := "%s/%s/%d" % [look[0], slot, int(look[1])]
	if _built.has(key):
		return _built[key]
	var set_name := str(look[0])
	if not _src.has(set_name):
		_src[set_name] = _load(str(SETS[set_name]["file"]))
	var found: Array = _src[set_name].get("%s_%s" % [set_name, slot], [])
	var out: Array = []
	if found.size() == 2:
		out = [_recolour(found[0], SETS[set_name], int(look[1])), found[1]]
	_built[key] = out
	return out

static func _load(path: String) -> Dictionary:
	var d := {}
	if not ResourceLoader.exists(path):
		return d
	var root: Node = (load(path) as PackedScene).instantiate()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		d[str(mi.name)] = [(mi as MeshInstance3D).mesh, (mi as MeshInstance3D).skin]
	root.free()
	return d

static func _lin(h: String) -> Color:
	var c := Color.html(h)
	return Color(c.r, c.g, c.b, 1.0)             # vertex colours are read as sRGB by this renderer (checked against an albedo swatch)

static func _recolour(src: Mesh, def: Dictionary, tier: int) -> ArrayMesh:
	var pal: Array = def["pal"].get(tier, def["pal"][1])
	var cols: Array = []
	for h in pal:
		cols.append(_lin(str(h)))
	var keep_detail: bool = tier >= int(def.get("detail_from", 99))
	var m := ArrayMesh.new()
	for si in src.get_surface_count():                  # surface 0: the garment; surface 1 (if any): its lining, drawn without an outline
		var arrs := src.surface_get_arrays(si)
		var old: PackedColorArray = arrs[Mesh.ARRAY_COLOR]
		var nc := PackedColorArray()
		nc.resize(old.size())
		var slot := PackedInt32Array()
		slot.resize(old.size())
		for i in old.size():
			var s := clampi(roundi(old[i].r * 10.0), 0, cols.size() - 1)
			slot[i] = s
			nc[i] = cols[s]
		arrs[Mesh.ARRAY_COLOR] = nc
		if not keep_detail:
			var idx: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
			var ni := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				if slot[idx[t]] < DETAIL and slot[idx[t + 1]] < DETAIL and slot[idx[t + 2]] < DETAIL:
					ni.append(idx[t])
					ni.append(idx[t + 1])
					ni.append(idx[t + 2])
			arrs[Mesh.ARRAY_INDEX] = ni
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
	return m
