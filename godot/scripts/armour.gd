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
	"chain": {
		"file": "res://models/armour_chain.glb",
		"mail": true,
		"shade": Vector3(0.60, 0.58, 0.68),
		"hide": {"body": ["Tops", "Bottoms>0.97"], "feet": ["Shoes"]},
		"hair": {"head": "hood"},
		"pal": {
			1: ["948f87", "87827b", "6b4a30", "cdbd94", "5b5f6a", "aea99f", "241d27", "4b4f5a", "b2aea4", "97938b"],
			2: ["9a948b", "8d877f", "5a3d26", "bfb391", "74403f", "beb8ac", "241d27", "8f7230", "b8b3a8", "9a968d"],
		},
		"detail_from": 2,
	},
	"plate": {
		"file": "res://models/armour_plate.glb",
		"hide": {"body": ["Tops", "Bottoms>0.97"], "feet": ["Shoes"]},
		"hair": {"head": "cap"},
		"spec": 0.55,
		"shade": Vector3(0.60, 0.58, 0.68),
		"pal": {
			1: ["9d958a", "827a71", "3a3446", "655e56", "5a3d26", "b1aa9d", "241d27", "5d5851", "9d958a", "6c655d"],
			2: ["b0aa9f", "968f88", "2d3a5c", "c2a048", "4a3424", "d0b25c", "241d27", "807b78", "c2a048", "cbc5ba"],
		},
		"detail_from": 2,
	},
	"cloak": {
		"file": "res://models/armour_cloak.glb",
		"shade": Vector3(0.62, 0.60, 0.66),
		"hide": {},
		"hair": {},
		"pal": {
			1: ["66805e", "586f52", "3b4b38", "c9a24a", "5a3d26", "4a5f45", "000000", "000000", "a8977f", "7b6a58"],
			2: ["7b5a3c", "6b4b33", "3f2c1e", "b8913f", "4a3424", "5a3f2a", "000000", "000000", "a8977f", "7b6a58"],
		},
		"detail_from": 2,
	},
	"mantle": {
		"file": "res://models/armour_mantle.glb",
		"shade": Vector3(0.62, 0.60, 0.66),
		"hide": {},
		"hair": {},
		"pal": {
			1: ["b9c4d0", "aeb9c7", "dfe5ea", "d9dfe6", "8f9fb0", "a3b0be", "000000", "000000", "a8977f", "7b6a58"],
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

# how glossy the set's metal is (the toon shader's spec uniform); 0 for cloth and leather
static func spec(look: Array) -> float:
	return float(SETS[str(look[0])].get("spec", 0.0))

# chain mail: the colour of the mail's palette slot, which the shader draws rows of rings on (Vector3.ZERO: none)
static func mail_col(look: Array) -> Vector3:
	if not SETS[str(look[0])].get("mail", false):
		return Vector3.ZERO
	var pal: Array = SETS[str(look[0])]["pal"].get(int(look[1]), SETS[str(look[0])]["pal"][1])
	var c := _lin(str(pal[0]))
	return Vector3(c.r, c.g, c.b)

# the colour of the shade on the set (metal is less violet than the scene's default); Vector3.ZERO: the default
# ring (or scale) size in metres for the mail shader, and whether it draws scales: Chain has rings, Scale (tier 2) overlapping scales
static func mail_size(look: Array) -> float:
	return 0.024 if int(look[1]) >= 2 else 0.0095

static func shade(look: Array) -> Vector3:
	return SETS[str(look[0])].get("shade", Vector3.ZERO)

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
