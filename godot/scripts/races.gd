extends RefCounted
# Non-human townsfolk (M4.6b): a townsperson's body with primitives on its bones. Pure builders: the meshes are made once per
# look and shared; at most two extra MeshInstance3D per NPC. Offsets are metres in skeleton space (+Y up, +Z forward), from the
# bone's rest origin (the retargeted folk rigs have unit bone bases, so a part placed this way turns with the bone).
# Looks: "elf" | "wolf" | "cat" (beastfolk) | "dwarf".

const Toon := preload("res://scripts/toon.gd")

const SKIN := Color(0.66, 0.45, 0.34)
const WOLF_FUR := Color(0.36, 0.33, 0.33)
const CAT_FUR := Color(0.62, 0.4, 0.23)
const BEARD := Color(0.42, 0.2, 0.09)
const PINK := Color(0.93, 0.62, 0.66)
const FAR := 70.0                                   # the same range as the body's meshes (npc.gd)

static var cache := {}

static func beast(race: String) -> bool:
	return race == "wolf" or race == "cat"

# width, height, depth of the body model relative to the usual townsperson
static func scale_of(race: String) -> Vector3:
	if race == "dwarf":
		return Vector3(1.15, 0.78, 1.15)
	if race == "elf":
		return Vector3(0.93, 1.0, 0.93)
	return Vector3.ONE

# puts the look on a character.gd body; returns the meshes (tests read them)
static func dress(body: Node3D, race: String) -> Array:
	var out: Array = []
	for p in parts(race):
		var bone: int = body.skel.find_bone(p.bone)
		if bone < 0:
			continue
		var att := BoneAttachment3D.new()
		att.bone_name = p.bone
		body.skel.add_child(att)
		var mi := MeshInstance3D.new()
		mi.name = "Race_%s_%s" % [race, p.bone]
		mi.mesh = p.mesh
		mi.material_override = p.mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = FAR
		mi.visibility_range_end_margin = 5.0
		att.add_child(mi)
		out.append(mi)
	return out

# [{"bone", "mesh", "mat"}] of a look
static func parts(race: String) -> Array:
	if not cache.has(race):
		var out: Array = []
		match race:
			"elf":
				out.append(_part("Head", _elf_ears(), SKIN))
			"wolf":
				out.append(_part("Head", _ears(0.062, 0.16, 0.095), WOLF_FUR))
				out.append(_part("Hips", _wolf_tail(), WOLF_FUR))
			"cat":
				out.append(_part("Head", _ears(0.07, 0.14, 0.11), CAT_FUR))
				out.append(_part("Hips", _cat_tail(), CAT_FUR))
			"dwarf":
				out.append(_part("Head", _beard(), BEARD))
		cache[race] = out
	return cache[race]

static func _part(bone: String, mesh: Mesh, col: Color) -> Dictionary:
	return {"bone": bone, "mesh": mesh, "mat": Toon.mat(col, false, {"width": 1.3, "rim": 0.0 if col == SKIN else 0.2})}

# a tapered limb from a to b (radius r0 at a, r1 at b) added to the mesh being built
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides := 8) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = a.distance_to(b)
	m.radial_segments = sides
	m.rings = 1
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT).normalized()
	st.append_from(m, 0, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))

static func _blob(st: SurfaceTool, at: Vector3, size: Vector3, segs := 12) -> void:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = segs
	m.rings = 6
	st.append_from(m, 0, Transform3D(Basis.IDENTITY.scaled(size), at))

# long pointed ears, out past the hair, up and back
static func _elf_ears() -> ArrayMesh:
	var st := SurfaceTool.new()
	for s in [-1.0, 1.0]:
		var root := Vector3(s * 0.082, 0.095, -0.005)
		var mid := Vector3(s * 0.155, 0.135, -0.03)
		_limb(st, root, mid, 0.03, 0.024)
		_limb(st, mid, Vector3(s * 0.21, 0.195, -0.055), 0.024, 0.001)
	return st.commit()

# pointed animal ears on top of the head: `half` apart from the middle, `high` tall, `wide` at the base
static func _ears(half: float, high: float, wide: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	for s in [-1.0, 1.0]:
		var root := Vector3(s * half, 0.2, -0.01)
		_limb(st, root, root + Vector3(s * 0.04, high, 0.0), wide * 0.5, 0.002, 5)
	return st.commit()

# a bushy tail that hangs behind, fat in the middle
static func _wolf_tail() -> ArrayMesh:
	var st := SurfaceTool.new()
	var pts := [Vector3(0, 0.0, -0.11), Vector3(0, -0.04, -0.27), Vector3(0, -0.2, -0.39), Vector3(0, -0.42, -0.44)]
	var r := [0.035, 0.085, 0.09, 0.005]
	for i in 3:
		_limb(st, pts[i], pts[i + 1], r[i], r[i + 1])
	_blob(st, pts[1], Vector3.ONE * 0.17, 8)
	_blob(st, pts[2], Vector3.ONE * 0.18, 8)
	return st.commit()

# a thin tail that curls up
static func _cat_tail() -> ArrayMesh:
	var st := SurfaceTool.new()
	var pts := [Vector3(0, 0.0, -0.11), Vector3(0, -0.1, -0.25), Vector3(0, -0.12, -0.4), Vector3(0, 0.0, -0.5),
		Vector3(0, 0.17, -0.5), Vector3(0, 0.27, -0.43)]
	for i in pts.size() - 1:
		_limb(st, pts[i], pts[i + 1], 0.034, 0.032)
		_blob(st, pts[i + 1], Vector3.ONE * 0.066, 8)
	return st.commit()

# a great beard down to the chest, a moustache and heavy brows
static func _beard() -> ArrayMesh:
	var st := SurfaceTool.new()
	_blob(st, Vector3(0, -0.002, 0.085), Vector3(0.19, 0.11, 0.11))                     # bushy: overlapping tufts, narrowing downwards
	_blob(st, Vector3(0, -0.055, 0.115), Vector3(0.2, 0.14, 0.1))
	_blob(st, Vector3(0, -0.12, 0.135), Vector3(0.15, 0.13, 0.085))
	_blob(st, Vector3(0, -0.18, 0.145), Vector3(0.085, 0.11, 0.065))
	for s in [-1.0, 1.0]:
		_blob(st, Vector3(s * 0.075, -0.035, 0.085), Vector3(0.08, 0.13, 0.08), 8)
	for s in [-1.0, 1.0]:
		_blob(st, Vector3(s * 0.04, 0.06, 0.125), Vector3(0.085, 0.032, 0.04), 8)          # moustache
		_blob(st, Vector3(s * 0.038, 0.128, 0.086), Vector3(0.062, 0.018, 0.022), 8)       # brow
	return st.commit()
