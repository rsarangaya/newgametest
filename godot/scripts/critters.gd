extends RefCounted
# The class quests' primitive things (M4.8a): possessed crate / barrel / broom, the grimoire, the goblins' trophy rack and the standing
# stones. Each is one or two merged vertex-coloured meshes with the townsfolk's ink outline (like the kobold, sidefolk.gd), so a draw each.

const Toon := preload("res://scripts/toon.gd")
const FX := preload("res://scripts/fx.gd")

const WOOD := Color(0.55, 0.38, 0.22)
const WOOD_DARK := Color(0.36, 0.24, 0.14)
const IRON := Color(0.3, 0.3, 0.34)
const STRAW := Color(0.82, 0.68, 0.36)
const EYE := Color(0.82, 0.55, 1.0)

static func box(size: Vector3) -> Mesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func cyl(top: float, bottom: float, h: float, segs := 10) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m

static func part(st: SurfaceTool, m: Mesh, at: Vector3, basis: Basis, col: Color) -> void:
	var a := m.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nb := basis.inverse().transposed()
	for i in idx:
		st.set_color(col)
		st.set_normal((nb * norms[i]).normalized())
		st.add_vertex(basis * verts[i] + at)

static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

static func _finish(st: SurfaceTool, opts := {}) -> MeshInstance3D:
	var mesh := st.commit()
	var o := {"use_vcol": true, "width": 1.6, "rim": 0.4}
	o.merge(opts, true)
	mesh.surface_set_material(0, Toon.mat(Color.WHITE, false, o))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	return mi

# a soft glow that faces the camera (additive; no light, so the Compatibility renderer draws nothing twice)
static func glow(col: Color, size: float, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = FX.soft_mat(col, FX.soft_tex(), 1)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	return mi

static func _eyes(st: SurfaceTool, y: float, z: float, spread: float) -> void:
	for s in [-1.0, 1.0]:
		part(st, box(Vector3(0.09, 0.07, 0.03)), Vector3(s * spread, y, z), Basis(), EYE)

# silver hair (and brows) on a townsperson's own meshes (Corwin, the old swordsman)
static func grey_hair(s: Node) -> void:
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not (m.name.contains("Hair") or m.name.contains("Eyebrows")):
			continue
		for i in m.mesh.get_surface_count():
			var mat = m.get_surface_override_material(i)
			if mat is ShaderMaterial:
				var own: ShaderMaterial = mat.duplicate()
				own.set_shader_parameter("albedo", Color(0.72, 0.73, 0.77))
				own.set_shader_parameter("use_tex", false)
				m.set_surface_override_material(i, own)

# an empty leather scabbard with a brass band, on the left hip of a townsperson
static func scabbard(s: Node) -> void:
	var sk := s.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null or sk.find_bone("Hips") < 0:
		return
	var st := _begin()
	part(st, box(Vector3(0.07, 0.72, 0.035)), Vector3(0, -0.3, 0), Basis(), Color(0.34, 0.2, 0.14))
	part(st, box(Vector3(0.085, 0.06, 0.05)), Vector3(0, 0.02, 0), Basis(), Color(0.9, 0.74, 0.34))
	part(st, box(Vector3(0.085, 0.06, 0.05)), Vector3(0, -0.66, 0), Basis(), Color(0.9, 0.74, 0.34))
	var att := BoneAttachment3D.new()
	att.bone_name = "Hips"
	sk.add_child(att)
	var mi := _finish(st)
	att.add_child(mi)
	mi.position = Vector3(0.2, 0.02, 0.0)
	mi.rotation = Vector3(0.55, 0.0, 0.12)

# 0 crate, 1 barrel, 2 broom; stands on the origin, faces +Z, about 0.85 m
static func possessed(variant: int) -> Node3D:
	var st := _begin()
	match posmod(variant, 3):
		0:
			part(st, box(Vector3(0.62, 0.62, 0.62)), Vector3(0, 0.36, 0), Basis(), WOOD)
			for s in [-1.0, 1.0]:
				part(st, box(Vector3(0.68, 0.08, 0.66)), Vector3(0, 0.36 + s * 0.28, 0), Basis(), WOOD_DARK)
				part(st, box(Vector3(0.07, 0.62, 0.66)), Vector3(s * 0.3, 0.36, 0), Basis(), WOOD_DARK)
			part(st, box(Vector3(0.44, 0.06, 0.02)), Vector3(0, 0.22, 0.32), Basis(Vector3.BACK, 0.6), WOOD_DARK)
			_eyes(st, 0.45, 0.32, 0.12)
		1:
			part(st, cyl(0.27, 0.32, 0.4), Vector3(0, 0.22, 0), Basis(), WOOD)
			part(st, cyl(0.32, 0.27, 0.4), Vector3(0, 0.6, 0), Basis(), WOOD)
			for y in [0.1, 0.42, 0.74]:
				part(st, cyl(0.34, 0.34, 0.05), Vector3(0, y, 0), Basis(), IRON)
			part(st, cyl(0.24, 0.24, 0.05), Vector3(0, 0.82, 0), Basis(), WOOD_DARK)
			_eyes(st, 0.55, 0.3, 0.1)
		_:
			part(st, cyl(0.035, 0.035, 0.85, 8), Vector3(0, 0.62, 0), Basis(Vector3.BACK, 0.12), WOOD_DARK)
			part(st, cyl(0.07, 0.24, 0.34), Vector3(0.04, 0.18, 0), Basis(), STRAW)
			part(st, cyl(0.1, 0.1, 0.07), Vector3(0.035, 0.34, 0), Basis(), Color(0.55, 0.16, 0.2))
			for k in 5:
				part(st, box(Vector3(0.03, 0.14, 0.03)), Vector3(-0.14 + k * 0.08, 0.07, 0.1), Basis(Vector3.BACK, (k - 2) * 0.16), STRAW.darkened(0.15))
			_eyes(st, 0.72, 0.05, 0.07)
	var root := Node3D.new()
	root.add_child(_finish(st))
	root.add_child(glow(Color(0.55, 0.2, 0.9, 0.45), 1.3, Vector3(0, 0.4, -0.05)))
	return root

# an open book lying flat-ish, its spine along Z and the pages up, centred at y 0.35
static func book() -> Node3D:
	var st := _begin()
	for s in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, s * 0.35)
		part(st, box(Vector3(0.44, 0.05, 0.62)), Vector3(s * 0.21, 0.36, 0), b, Color(0.34, 0.12, 0.38))
		part(st, box(Vector3(0.39, 0.06, 0.56)), Vector3(s * 0.195, 0.41, 0), b, Color(0.95, 0.9, 0.76))
		for k in 4:
			part(st, box(Vector3(0.28, 0.008, 0.035)), Vector3(s * 0.19, 0.446 + 0.002 * k, -0.18 + 0.12 * k), b, Color(0.45, 0.2, 0.55))
		part(st, box(Vector3(0.07, 0.07, 0.07)), Vector3(s * 0.4, 0.45, 0.29), b, Color(0.96, 0.8, 0.35))
	part(st, cyl(0.04, 0.04, 0.64, 8), Vector3(0, 0.3, 0), Basis(Vector3.RIGHT, PI * 0.5), Color(0.24, 0.08, 0.28))
	_eyes(st, 0.37, 0.33, 0.12)
	var root := Node3D.new()
	root.add_child(_finish(st, {"rim": 0.9}))
	root.add_child(glow(Color(0.7, 0.35, 1.0, 0.5), 1.4, Vector3(0, 0.4, 0)))
	return root

# the trophy rack: two posts and a rail hung with the goblins' plunder, the notched blade in the middle; faces +Z
static func rack(with_blade: bool) -> Node3D:
	var st := _begin()
	for s in [-1.0, 1.0]:
		part(st, cyl(0.07, 0.09, 1.7, 8), Vector3(s * 0.85, 0.85, 0), Basis(), WOOD_DARK)
		part(st, cyl(0.0, 0.09, 0.2, 8), Vector3(s * 0.85, 1.8, 0), Basis(), WOOD_DARK.darkened(0.2))
	for y in [0.55, 1.55]:
		part(st, box(Vector3(1.8, 0.09, 0.09)), Vector3(0, y, 0), Basis(), WOOD)
	part(st, cyl(0.2, 0.2, 0.07, 12), Vector3(-0.55, 1.1, 0.07), Basis(Vector3.RIGHT, PI * 0.5), Color(0.5, 0.34, 0.2))
	part(st, cyl(0.07, 0.07, 0.09, 10), Vector3(-0.55, 1.1, 0.09), Basis(Vector3.RIGHT, PI * 0.5), IRON)
	part(st, box(Vector3(0.2, 0.2, 0.2)), Vector3(0.6, 1.72, 0), Basis(Vector3.UP, 0.4), Color(0.88, 0.84, 0.72))   # a skull
	part(st, box(Vector3(0.05, 0.75, 0.05)), Vector3(0.6, 1.05, 0.07), Basis(Vector3.BACK, 0.2), WOOD)
	part(st, box(Vector3(0.22, 0.14, 0.04)), Vector3(0.52, 1.38, 0.07), Basis(), IRON)
	if with_blade:
		part(st, box(Vector3(0.09, 0.82, 0.025)), Vector3(0, 0.95, 0.09), Basis(), Color(0.82, 0.88, 0.96))
		part(st, box(Vector3(0.04, 0.06, 0.04)), Vector3(0.035, 0.82, 0.1), Basis(), WOOD_DARK)     # the notch
		part(st, box(Vector3(0.3, 0.05, 0.06)), Vector3(0, 1.39, 0.09), Basis(), Color(0.96, 0.8, 0.35))
		part(st, box(Vector3(0.05, 0.22, 0.05)), Vector3(0, 1.5, 0.09), Basis(), Color(0.35, 0.16, 0.14))
	var root := Node3D.new()
	root.add_child(_finish(st))
	return root

# a ring of standing stones (radius r); ground(x, z) is the offset height at each
static func stones(r: float, ground: Callable) -> Array:
	var st := _begin()
	var spots: Array = []
	for k in 6:
		var a := TAU * float(k) / 6.0 + 0.3
		var h := 1.7 + 0.5 * float((k * 3) % 4) / 3.0
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		p.y = ground.call(p.x, p.z)
		var b := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, 0.06 * (k % 3 - 1))
		var grey := Color(0.55, 0.56, 0.6).darkened(0.06 * (k % 3))       # rough five-sided pillars, narrowing to a slanted crown
		part(st, cyl(0.3, 0.44, h, 5 + k % 2), p + Vector3(0, h * 0.5 - 0.15, 0), b, grey)
		part(st, cyl(0.04, 0.31, 0.3, 5 + k % 2), p + Vector3(0, h + 0.0, 0), b * Basis(Vector3.BACK, 0.12), grey.lightened(0.06))
		part(st, cyl(0.365, 0.38, 0.09, 5 + k % 2), p + Vector3(0, h * 0.55, 0), b, EYE.darkened(0.25))     # a faint rune band
		spots.append([p, h])
	return [_finish(st), spots]
