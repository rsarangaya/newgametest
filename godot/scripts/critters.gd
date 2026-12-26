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

# ---------- the Archer's and Acolyte's things (M4.8b) ----------

const STONE := Color(0.6, 0.6, 0.64)
const BRONZE := Color(0.82, 0.6, 0.28)
const LEATHER := Color(0.4, 0.25, 0.15)
const STAG := Color(0.55, 0.36, 0.22)

# the low fence the range is shot from behind, running along Z; posts follow the ground (ground(z) is the height there)
static func fence(length: float, ground: Callable) -> MeshInstance3D:
	var st := _begin()
	var n := int(length / 1.5) + 1
	var step := length / float(n - 1)
	for k in n:
		var z := -length * 0.5 + step * k
		var y: float = ground.call(z)
		part(st, box(Vector3(0.14, 0.85, 0.14)), Vector3(0, y + 0.42, z), Basis(), WOOD_DARK)
		if k < n - 1:
			var z2 := z + step
			var y2: float = ground.call(z2)
			for h in [0.38, 0.68]:
				part(st, box(Vector3(0.07, 0.09, step)), Vector3(0, (y + y2) * 0.5 + h, (z + z2) * 0.5), Basis(Vector3.RIGHT, -atan2(y2 - y, step)), WOOD)
	return _finish(st)

# a straw target on a post, its face to +X; the disc's middle is 1.2 m up
static func target() -> Node3D:
	var st := _begin()
	part(st, cyl(0.05, 0.06, 0.85, 8), Vector3(0, 0.42, 0), Basis(), WOOD_DARK)
	var face := Basis(Vector3.BACK, PI * 0.5)
	part(st, cyl(0.46, 0.46, 0.14, 16), Vector3(0, 1.2, 0), face, STRAW)
	var root := Node3D.new()
	root.add_child(_finish(st))
	# the painted rings are unshaded: you have to see them 20 m off, whichever way the sun stands
	var rings := _begin()
	part(rings, cyl(0.35, 0.35, 0.02, 16), Vector3(0.08, 1.2, 0), face, Color(0.85, 0.16, 0.14))
	part(rings, cyl(0.23, 0.23, 0.02, 16), Vector3(0.09, 1.2, 0), face, Color(0.97, 0.93, 0.83))
	part(rings, cyl(0.11, 0.11, 0.02, 12), Vector3(0.1, 1.2, 0), face, Color(0.85, 0.16, 0.14))
	var painted := _finish(rings, {"width": 0.0})
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.vertex_color_use_as_albedo = true
	painted.material_override = flat
	root.add_child(painted)
	return root

# the pilgrims' shrine: a stone step, two posts and a little roof with a bronze bell under it; faces +Z
static func shrine() -> Node3D:
	var st := _begin()
	part(st, box(Vector3(2.0, 0.3, 1.3)), Vector3(0, 0.1, 0), Basis(), STONE.darkened(0.1))
	part(st, box(Vector3(1.5, 0.5, 0.7)), Vector3(0, 0.45, -0.2), Basis(), STONE)
	for s in [-1.0, 1.0]:
		part(st, box(Vector3(0.16, 2.3, 0.16)), Vector3(s * 0.8, 1.25, 0), Basis(), WOOD_DARK)
		part(st, box(Vector3(1.25, 0.09, 1.0)), Vector3(s * 0.54, 2.58, 0), Basis(Vector3.BACK, -s * 0.42), Color(0.55, 0.24, 0.2))
	part(st, box(Vector3(1.75, 0.14, 0.14)), Vector3(0, 2.3, 0), Basis(), WOOD)
	part(st, cyl(0.03, 0.03, 0.2, 6), Vector3(0, 2.14, 0), Basis(), IRON)
	part(st, cyl(0.14, 0.23, 0.36, 12), Vector3(0, 1.86, 0), Basis(), BRONZE)
	part(st, cyl(0.26, 0.26, 0.05, 12), Vector3(0, 1.66, 0), Basis(), BRONZE.darkened(0.15))
	part(st, cyl(0.05, 0.05, 0.1, 8), Vector3(0, 1.6, 0), Basis(), IRON)
	part(st, box(Vector3(0.035, 0.75, 0.035)), Vector3(0.4, 1.62, 0.12), Basis(Vector3.BACK, -0.1), Color(0.75, 0.66, 0.45))   # the bell rope
	part(st, box(Vector3(0.1, 0.4, 0.06)), Vector3(0, 0.9, -0.15), Basis(), Color(0.95, 0.9, 0.75))                            # a sign of the Dawn
	part(st, box(Vector3(0.28, 0.08, 0.06)), Vector3(0, 0.98, -0.15), Basis(), Color(0.95, 0.9, 0.75))
	var root := Node3D.new()
	root.add_child(_finish(st))
	return root

# a heap of flat stones, a little higher than your knee
static func cairn() -> Node3D:
	var st := _begin()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	for r in [[0.0, 0.14, 0.0, 1.3, 0.34], [-0.42, 0.1, 0.3, 0.55, 0.28], [0.46, 0.1, -0.26, 0.6, 0.3], [0.02, 0.4, 0.02, 0.92, 0.3], [-0.03, 0.62, -0.01, 0.66, 0.24], [0.04, 0.8, 0.02, 0.44, 0.18], [0.0, 0.94, 0.0, 0.24, 0.14]]:
		part(st, ball, Vector3(r[0], r[1], r[2]), Basis.from_euler(Vector3(0, r[0] * 4.0 + r[1] * 7.0, 0)).scaled(Vector3(r[3], r[4], r[3] * 0.85)), STONE.darkened(0.1 + 0.08 * r[1]))
	var root := Node3D.new()
	root.add_child(_finish(st))
	return root

# drops and a smear of blood on the grass
static func blood() -> MeshInstance3D:
	var st := _begin()
	for r in [[0.0, 0.0, 0.34], [0.42, 0.24, 0.16], [-0.38, -0.12, 0.12], [0.16, -0.46, 0.1], [0.72, 0.55, 0.09], [-0.2, 0.5, 0.07], [1.05, 0.82, 0.06]]:
		part(st, cyl(r[2], r[2], 0.02, 9), Vector3(r[0], 0.03, r[1]), Basis().scaled(Vector3(1.0, 1.0, 0.7)), Color(0.55, 0.04, 0.05))
	var mi := _finish(st, {"width": 0.6})
	mi.visibility_range_end = 45.0
	return mi

# the poachers' camp: a lean-to with a bedroll, a fire ring and a stag they took; faces +Z
static func camp() -> Node3D:
	var st := _begin()
	for s in [-1.0, 1.0]:                                           # the lean-to, at the back
		part(st, cyl(0.06, 0.07, 1.7, 8), Vector3(s * 1.2, 0.85, -2.0), Basis(), WOOD_DARK)
	part(st, box(Vector3(2.65, 0.09, 0.09)), Vector3(0, 1.66, -2.0), Basis(), WOOD)
	part(st, box(Vector3(2.6, 0.07, 2.1)), Vector3(0, 1.1, -2.95), Basis(Vector3.RIGHT, -0.62), Color(0.78, 0.66, 0.44))
	part(st, box(Vector3(0.7, 0.1, 1.4)), Vector3(-0.6, 0.08, -2.7), Basis(), Color(0.45, 0.2, 0.18))
	part(st, cyl(0.13, 0.13, 0.7, 10), Vector3(-0.6, 0.18, -3.3), Basis(Vector3.BACK, PI * 0.5), Color(0.6, 0.55, 0.4))
	for k in 8:                                                     # the fire ring
		var a := TAU * k / 8.0
		part(st, box(Vector3(0.22, 0.14, 0.18)), Vector3(1.5 + cos(a) * 0.42, 0.07, 0.6 + sin(a) * 0.42), Basis(Vector3.UP, -a), STONE.darkened(0.2))
	for k in 3:
		part(st, cyl(0.05, 0.05, 0.6, 7), Vector3(1.5, 0.12, 0.6), Basis(Vector3.UP, k * 1.05) * Basis(Vector3.BACK, PI * 0.5), Color(0.14, 0.1, 0.08))
	part(st, box(Vector3(1.4, 0.45, 0.55)), Vector3(-2.1, 0.26, -0.3), Basis(), STAG)          # the stag, lying on its side
	part(st, box(Vector3(0.5, 0.3, 0.35)), Vector3(-1.22, 0.3, -0.3), Basis(Vector3.BACK, 0.35), STAG)
	part(st, box(Vector3(0.38, 0.24, 0.24)), Vector3(-0.9, 0.3, -0.3), Basis(), STAG.lightened(0.1))
	for k in 4:
		part(st, box(Vector3(0.09, 0.09, 0.6)), Vector3(-2.55 + 0.33 * k, 0.11, 0.18), Basis(Vector3.RIGHT, -0.05), STAG.darkened(0.2))
	for s in [-1.0, 1.0]:                                                                    # antlers
		part(st, cyl(0.02, 0.035, 0.55, 6), Vector3(-0.84, 0.52, -0.3 + s * 0.14), Basis(Vector3.RIGHT, s * 0.55), Color(0.9, 0.84, 0.68))
		part(st, cyl(0.012, 0.022, 0.28, 6), Vector3(-0.72, 0.62, -0.3 + s * 0.28), Basis(Vector3.BACK, -0.8), Color(0.9, 0.84, 0.68))
	part(st, cyl(0.018, 0.018, 0.75, 6), Vector3(-2.15, 0.72, -0.3), Basis(Vector3.BACK, -0.45), Color(0.66, 0.5, 0.3))    # the wrong fletching
	part(st, box(Vector3(0.08, 0.13, 0.02)), Vector3(-2.3, 1.02, -0.3), Basis(Vector3.BACK, -0.45), Color(0.85, 0.2, 0.15))
	var root := Node3D.new()
	root.add_child(_finish(st))
	return root

# a mesh on a bone of a townsperson (bone space: +y up, +z the way they face); null when there is no such bone
static func _on_bone(s: Node, bones: Array, mi: Node3D) -> Node3D:
	var found := s.find_children("*", "Skeleton3D", true, false)          # (by type: an imported one is "GeneralSkeleton")
	if found.is_empty():
		return null
	var sk: Skeleton3D = found[0]
	for b in bones:
		if sk.find_bone(b) >= 0:
			var att := BoneAttachment3D.new()
			att.bone_name = b
			sk.add_child(att)
			att.add_child(mi)
			return att
	return null

# Wren: a bow and a quiver of arrows on her back
static func wren_kit(s: Node) -> void:
	var st := _begin()
	part(st, cyl(0.075, 0.06, 0.55, 10), Vector3(0.1, 0.02, -0.19), Basis(Vector3.BACK, -0.35), LEATHER)
	for k in 4:
		part(st, box(Vector3(0.015, 0.16, 0.015)), Vector3(0.19 + 0.025 * k, 0.33, -0.19 + 0.012 * (k % 2)), Basis(Vector3.BACK, -0.35), STRAW)
		part(st, box(Vector3(0.04, 0.07, 0.012)), Vector3(0.215 + 0.027 * k, 0.41, -0.19 + 0.012 * (k % 2)), Basis(Vector3.BACK, -0.35), Color(0.85, 0.24, 0.18))
	var limb := Color(0.45, 0.28, 0.14)
	part(st, box(Vector3(0.035, 0.5, 0.035)), Vector3(-0.1, 0.2, -0.2), Basis(Vector3.BACK, 0.7), limb)        # the bow, slung across
	part(st, box(Vector3(0.035, 0.5, 0.035)), Vector3(-0.34, 0.54, -0.2), Basis(Vector3.BACK, 0.35), limb)
	part(st, box(Vector3(0.035, 0.5, 0.035)), Vector3(0.18, -0.13, -0.2), Basis(Vector3.BACK, 1.0), limb)
	part(st, box(Vector3(0.008, 1.02, 0.008)), Vector3(-0.08, 0.21, -0.23), Basis(Vector3.BACK, 0.72), Color(0.92, 0.9, 0.82))
	_on_bone(s, ["UpperChest", "Chest", "Spine2", "Spine1", "Spine"], _finish(st))

# the poachers' hoods; Hask's is red, with a fur-edged cloak (so none of them reads as Wren)
static func outlaw(s: Node, hask: bool) -> void:
	var cloth := Color(0.62, 0.1, 0.09) if hask else Color(0.2, 0.17, 0.16)
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 12
	ball.rings = 6
	var st := _begin()
	part(st, ball, Vector3(0, 0.15, -0.035), Basis().scaled(Vector3(0.285, 0.29, 0.26)), cloth)
	part(st, box(Vector3(0.22, 0.26, 0.07)), Vector3(0, -0.01, -0.125), Basis(Vector3.RIGHT, 0.25), cloth)
	_on_bone(s, ["Head"], _finish(st, {"width": 1.2}))
	if not hask:
		return
	var cloak := _begin()
	part(cloak, box(Vector3(0.36, 0.95, 0.05)), Vector3(0, -0.34, -0.21), Basis(Vector3.RIGHT, 0.1), cloth)
	for sx in [-1.0, 1.0]:                                             # wrapped round, so from the side it is not a plank
		part(cloak, box(Vector3(0.2, 0.93, 0.045)), Vector3(0.24 * sx, -0.34, -0.14), Basis(Vector3.UP, -0.75 * sx) * Basis(Vector3.RIGHT, 0.1), cloth)
	for sx in [-1.0, 0.0, 1.0]:                                        # the fur on his shoulders
		part(cloak, ball, Vector3(0.17 * sx, 0.13 - 0.03 * absf(sx), -0.1 + 0.02 * absf(sx)), Basis().scaled(Vector3(0.24, 0.12, 0.22)), Color(0.33, 0.25, 0.18))
	_on_bone(s, ["UpperChest", "Chest", "Spine2", "Spine1", "Spine"], _finish(cloak, {"width": 1.2}))

# Sister Maren: a white wimple and a blue veil, a sun on a cord
static func veil(s: Node) -> void:
	var st := _begin()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 12
	ball.rings = 6
	var blue := Color(0.22, 0.3, 0.6)
	part(st, ball, Vector3(0, 0.145, -0.045), Basis().scaled(Vector3(0.245, 0.25, 0.22)), blue)             # over the back of the head, the face free
	part(st, box(Vector3(0.21, 0.3, 0.05)), Vector3(0, -0.01, -0.125), Basis(Vector3.RIGHT, 0.22), blue)
	part(st, box(Vector3(0.15, 0.022, 0.025)), Vector3(0, 0.235, 0.045), Basis(Vector3.RIGHT, -0.55), Color(0.96, 0.95, 0.9))
	_on_bone(s, ["Head"], _finish(st, {"width": 1.2}))

# Ysolde: a traveller's hood and a satchel
static func pilgrim(s: Node) -> void:
	var st := _begin()
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 12
	ball.rings = 6
	var cloth := Color(0.62, 0.45, 0.25)
	part(st, ball, Vector3(0, 0.15, -0.04), Basis().scaled(Vector3(0.28, 0.28, 0.25)), cloth)
	part(st, box(Vector3(0.24, 0.24, 0.06)), Vector3(0, -0.01, -0.12), Basis(Vector3.RIGHT, 0.25), cloth)
	_on_bone(s, ["Head"], _finish(st, {"width": 1.2}))
	var bag := _begin()
	part(bag, box(Vector3(0.12, 0.24, 0.26)), Vector3(0.24, -0.02, 0.0), Basis(), LEATHER)
	part(bag, box(Vector3(0.13, 0.08, 0.27)), Vector3(0.245, 0.08, 0.0), Basis(), LEATHER.darkened(0.25))
	_on_bone(s, ["Hips"], _finish(bag, {"width": 1.2}))

# the necromancer's charm: two violet eyes and a glow at the throat (returns the nodes, so they can go when it breaks)
static func charm(s: Node) -> Array:
	var st := _begin()
	for x in [-1.0, 1.0]:
		part(st, box(Vector3(0.026, 0.02, 0.012)), Vector3(x * 0.034, 0.108, 0.106), Basis(), EYE)
	var eyes := _finish(st, {"width": 0.0})
	eyes.material_override = StandardMaterial3D.new()
	eyes.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eyes.material_override.albedo_color = Color(0.9, 0.55, 1.0)
	var halo := glow(Color(0.65, 0.25, 1.0, 0.45), 0.55, Vector3(0, 0.0, 0.14))
	var root := Node3D.new()
	root.add_child(eyes)
	root.add_child(halo)
	var made := _on_bone(s, ["Head"], root)
	return [] if made == null else [made]
