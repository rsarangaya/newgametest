extends RefCounted
# How spells look (visuals only): cast build-up motes, jagged lightning, impacts, ground decals, ice shards, light shafts, a soft
# screen tint. Built on fx.gd. Everything is cheap on purpose (the web build): shared meshes and materials, short lifetimes, no
# lights, no shadows, and at most MAX_DECALS ground marks alive. No colour ramps on particles (they render black on GL):
# a scale curve and the material's colour do the work.

const FX := preload("res://scripts/fx.gd")
const BEAM := preload("res://shaders/beam.gdshader")
const MAX_DECALS := 8

static var _mats := {}
static var _meshes := {}
static var _decals: Array = []
static var _tint: ColorRect
static var _tint_ms := 0
static var _curves := {}

# ---------- shared pieces ----------

static func quad(size: float) -> QuadMesh:
	var k := "q%.3f" % size
	if not _meshes.has(k):
		var q := QuadMesh.new()
		q.size = Vector2(size, size)
		_meshes[k] = q
	return _meshes[k]

# a shared additive soft material (never changed after: tween copies instead)
static func add_mat(col: Color, billboard := 1, ring := false) -> StandardMaterial3D:
	var k := "a%s%d%s" % [col.to_html(true), billboard, ring]
	if not _mats.has(k):
		_mats[k] = FX.soft_mat(col, FX.ring_tex() if ring else FX.soft_tex(), billboard)
	return _mats[k]

# a shared normal-blend (not additive) soft material: smoke, mist
static func mix_mat(col: Color, billboard := 2) -> StandardMaterial3D:
	var k := "m%s%d" % [col.to_html(true), billboard]
	if not _mats.has(k):
		_mats[k] = _mix(col, billboard)
	return _mats[k]

static func _mix(col: Color, billboard: int) -> StandardMaterial3D:
	var m := FX.soft_mat(col, FX.soft_tex(), billboard)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = false
	return m

# plain unshaded additive colour (spheres)
static func solid_add(col: Color) -> StandardMaterial3D:
	var k := "s%s" % col.to_html(true)
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = col
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[k] = m
	return _mats[k]

# plain unshaded colour with normal blending (so it stays coloured on bright ground, unlike additive)
static func solid_mix(col: Color) -> StandardMaterial3D:
	var k := "x%s" % col.to_html(true)
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = col
		_mats[k] = m
	return _mats[k]

# vertex-coloured, unshaded, see-through (ice shards, light streaks); `add` makes it additive
static func vcol_mat(add: bool) -> StandardMaterial3D:
	var k := "v%s" % add
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.vertex_color_use_as_albedo = true
		_mats[k] = m
	return _mats[k]

static func _curve(name: String) -> Curve:
	if not _curves.has(name):
		var c := Curve.new()
		match name:
			"shrink":
				c.add_point(Vector2(0, 1))
				c.add_point(Vector2(1, 0))
			"puff":                                        # smoke: swells then thins away
				c.add_point(Vector2(0, 0.35))
				c.add_point(Vector2(0.3, 1.0))
				c.add_point(Vector2(1, 0))
		_curves[name] = c
	return _curves[name]

# a one-shot or looping CPUParticles3D of soft quads
static func particles(parent: Node, at: Vector3, n: int, life: float, mat: Material, size: float, v0: float, v1: float, grav: Vector3,
		curve := "shrink", dir := Vector3.UP, spread := 180.0, one_shot := true, damp := 0.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = one_shot
	p.amount = n
	p.lifetime = life
	p.explosiveness = 1.0 if one_shot else 0.0
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = v0
	p.initial_velocity_max = v1
	p.gravity = grav
	p.damping_min = damp
	p.damping_max = damp
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _curve(curve)
	p.mesh = quad(size)
	p.material_override = mat
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	if one_shot:
		p.emitting = true
		p.restart()                                        # without this a one-shot added and fired the same frame never shows
		parent.get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)
	return p

static func embers(parent: Node, at: Vector3, col: Color, n := 14, speed := 6.0) -> void:
	particles(parent, at, n, 0.7, add_mat(col, 2), 0.07, speed * 0.4, speed, Vector3(0, -9.0, 0), "shrink", Vector3.UP, 70.0, true, 1.0)

static func smoke(parent: Node, at: Vector3, n := 6, size := 0.7) -> void:
	particles(parent, at, n, 0.9, mix_mat(Color(0.16, 0.13, 0.12, 0.5)), size, 0.4, 1.4, Vector3(0, 0.6, 0), "puff", Vector3.UP, 60.0, true, 1.0)

static func mist(parent: Node, at: Vector3, col: Color, n := 8, size := 0.8) -> void:
	particles(parent, at, n, 0.8, mix_mat(Color(col.r, col.g, col.b, 0.4)), size, 0.5, 2.0, Vector3(0, -0.3, 0), "puff", Vector3.UP, 90.0, true, 1.5)

# the ground under `p` (or a bit below when there is none)
static func ground(host: Node, p: Vector3) -> Vector3:
	var n3 := host as Node3D
	if n3 == null or n3.get_world_3d() == null:
		return p
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 8.0, 1)
	var h := n3.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position if not h.is_empty() else Vector3(p.x, p.y - 0.6, p.z)

# ---------- ground marks ----------

# a soft flat disc on the ground that holds, then fades over `life` s; at most MAX_DECALS alive (the oldest go first)
static func decal(host: Node, at: Vector3, col: Color, radius: float, life := 4.0, ring := false) -> void:
	if host == null:
		return
	_decals = _decals.filter(func(d): return is_instance_valid(d))
	while _decals.size() >= MAX_DECALS:
		var old = _decals.pop_front()
		old.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = quad(radius * 2.0)
	var m := _mix(col, 0)
	if ring:
		m.albedo_texture = FX.ring_tex()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5).scaled(Vector3.ONE * 0.6), at + Vector3.UP * 0.05)
	_decals.append(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_interval(life * 0.3)
	tw.tween_property(m, "albedo_color:a", 0.0, life * 0.7)
	tw.tween_callback(mi.queue_free)

# ---------- feel ----------

# shake the caster's camera and flash the screen a faint colour (both capped: shake is a max, the tint skips if one just ran)
static func feel(caster: Node, col: Color, shake_amt: float, tint_a := 0.1) -> void:
	if caster == null or not is_instance_valid(caster):
		return
	caster.set("shake", maxf(float(caster.get("shake")), shake_amt))
	tint(caster.get_tree(), col, tint_a)

static func tint(tree: SceneTree, col: Color, a := 0.1) -> void:
	if tree == null:
		return
	var now := Time.get_ticks_msec()
	if now - _tint_ms < 350:
		return
	_tint_ms = now
	if _tint == null or not is_instance_valid(_tint):
		var cl := CanvasLayer.new()
		cl.layer = 0
		tree.root.add_child(cl)
		_tint = ColorRect.new()
		_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
		_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(_tint)
	a = minf(a, 0.12)
	_tint.color = Color(col.r, col.g, col.b, a)
	var tw := _tint.create_tween()
	tw.tween_property(_tint, "color:a", 0.0, 0.15)

# ---------- cast build-up ----------

# glowing motes spiralling in to `pos` (the casting hand) over `dur` s
static func gather(host: Node, pos: Vector3, col: Color, dur := 0.22, n := 10) -> void:
	if host == null:
		return
	var root := Node3D.new()
	host.add_child(root)
	root.global_position = pos
	var motes: Array = []
	var a0: Array = []
	var r0: Array = []
	var h0: Array = []
	var mat := add_mat(col.lightened(0.2), 1)
	for i in n:
		var mi := MeshInstance3D.new()
		mi.mesh = quad(0.13)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		motes.append(mi)
		a0.append(randf() * TAU)
		r0.append(randf_range(0.7, 1.3))
		h0.append(randf_range(-0.6, 0.7))
	var step := func(t: float):
		for i in motes.size():
			var ang: float = a0[i] + t * 4.0
			var r: float = r0[i] * pow(1.0 - t, 1.3)
			var mi: MeshInstance3D = motes[i]
			mi.position = Vector3(cos(ang) * r, h0[i] * (1.0 - t), sin(ang) * r)
			mi.scale = Vector3.ONE * (0.5 + 0.9 * t)
	var tw := root.create_tween()
	tw.tween_method(step, 0.0, 1.0, dur)
	tw.tween_callback(root.queue_free)
	step.call(0.0)

# gentle sparkles drifting up round `at` (Heal, Barrier)
static func rise(host: Node, at: Vector3, col: Color, n := 16, radius := 0.9) -> void:
	var p := particles(host, at + Vector3.UP * 0.1, n, 1.1, add_mat(col.lightened(0.3), 2), 0.08, 0.6, 1.4, Vector3(0, 0.3, 0), "shrink", Vector3.UP, 12.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.explosiveness = 0.35

# ---------- shards, streaks, ripples ----------

# a faceted crystal shard along -Z: tip at z=-1, widest at z=-0.7, flat tail at the origin
static func shard() -> ArrayMesh:
	if _meshes.has("shard"):
		return _meshes["shard"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip := Vector3(0, 0, -1.0)
	var tail := Vector3(0, 0, 0.0)
	var ring: Array = []
	for i in 6:
		var a := i * TAU / 6.0
		var r := 0.13 if i % 2 == 0 else 0.075
		ring.append(Vector3(cos(a) * r, sin(a) * r, -0.7))
	var bright := Color(0.85, 0.97, 1.0, 0.85)
	var dim := Color(0.4, 0.7, 1.0, 0.6)
	for i in 6:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 6]
		var c := bright if i % 2 == 0 else dim
		for v in [[tip, Color(1, 1, 1, 0.95)], [a, c], [b, c]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
		var c2 := Color(c.r * 0.7, c.g * 0.8, c.b, 0.5)
		for v in [[a, c2], [tail, Color(0.5, 0.8, 1.0, 0.1)], [b, c2]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	_meshes["shard"] = st.commit()
	return _meshes["shard"]

# a light streak behind something flying -Z: bright at the origin, gone at +len (two crossed soft ribbons)
static func streak(len: float, width: float, col: Color) -> ArrayMesh:
	var k := "streak%.2f_%.2f_%s" % [len, width, col.to_html(true)]
	if _meshes.has(k):
		return _meshes[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c1 := col
	var c0 := Color(col.r, col.g, col.b, 0.0)
	for axis in [Vector3.UP, Vector3.RIGHT]:
		var s: Vector3 = axis * width
		for side in [-1.0, 1.0]:
			var e: Vector3 = s * side
			for v in [[Vector3.ZERO, c1], [e, c0], [Vector3(0, 0, len) + e * 0.3, c0], [Vector3.ZERO, c1], [Vector3(0, 0, len) + e * 0.3, c0], [Vector3(0, 0, len), c0]]:
				st.set_color(v[1])
				st.add_vertex(v[0])
	_meshes[k] = st.commit()
	return _meshes[k]

# an expanding ring that faces the camera (ki ripples)
static func ripple(host: Node, at: Vector3, col: Color, from := 0.3, to := 1.3, life := 0.35) -> void:
	if host == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = quad(1.0)
	var m := FX.soft_mat(col, FX.ring_tex(), 1)
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX              # stays violet on bright grass
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * from
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * to, life).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)

# ---------- impacts ----------

static func fire_impact(host: Node, p: Vector3, caster: Node) -> void:
	var g := ground(host, p)
	FX.flash(host, p, Color(1.0, 0.95, 0.65), 2.6, 0.18)
	FX.flash(host, p, Color(1.0, 0.45, 0.1), 1.6, 0.3)
	FX.ring(host, g, Color(1.0, 0.5, 0.15), 2.4, 0.4)
	embers(host, p, Color(1.0, 0.6, 0.2), 16, 6.0)
	smoke(host, p, 6, 0.7)
	decal(host, g, Color(0.04, 0.02, 0.02, 0.6), 1.0, 4.0)
	feel(caster, Color(1.0, 0.5, 0.15), 0.3, 0.1)

static func ice_impact(host: Node, p: Vector3, caster: Node) -> void:
	var g := ground(host, p)
	FX.flash(host, p, Color(0.8, 0.95, 1.0), 1.6, 0.16)
	FX.ring(host, g, Color(0.6, 0.88, 1.0), 1.8, 0.3)
	var root := Node3D.new()
	host.add_child(root)
	root.global_position = p
	var mat := vcol_mat(false)
	for i in 8:
		var a := randf() * TAU
		var d := Vector3(cos(a) * randf_range(0.5, 1.0), randf_range(0.0, 1.0), sin(a) * randf_range(0.5, 1.0)).normalized()
		var mi := MeshInstance3D.new()
		mi.mesh = shard()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mi.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT)
		var len := randf_range(0.7, 1.4)
		mi.scale = Vector3.ZERO
		var tw := mi.create_tween()
		tw.tween_property(mi, "scale", Vector3(0.9, 0.9, len), 0.07).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.12)
		tw.tween_property(mi, "scale", Vector3.ZERO, 0.3).set_ease(Tween.EASE_IN)
	root.get_tree().create_timer(0.7).timeout.connect(root.queue_free)
	mist(host, p, Color(0.8, 0.95, 1.0), 8, 0.9)
	particles(host, p, 10, 0.6, add_mat(Color(0.8, 0.97, 1.0), 2), 0.06, 1.0, 4.0, Vector3(0, -3.0, 0))
	decal(host, g, Color(0.85, 0.97, 1.0, 0.75), 1.2, 3.5)
	feel(caster, Color(0.6, 0.85, 1.0), 0.18, 0.06)

static func ki_impact(host: Node, p: Vector3) -> void:
	var col := Color(0.75, 0.55, 1.0)
	FX.flash(host, p, col, 1.5, 0.16)
	for i in 3:
		host.get_tree().create_timer(i * 0.07).timeout.connect(func():
			if is_instance_valid(host):
				ripple(host, p, col, 0.3, 1.8 + i * 0.4, 0.35))
	FX.burst(host, p, col, 14, 4.0)

# ---------- lightning ----------

static func _bolt_pts(a: Vector3, b: Vector3, segs: int, jitter: float) -> Array:
	var pts := [a]
	for i in range(1, segs):
		var f := float(i) / segs
		var amp := jitter * clampf(minf(f, 1.0 - f) * 5.0, 0.0, 1.0)
		pts.append(a.lerp(b, f) + Vector3(randf_range(-amp, amp), randf_range(-amp, amp) * 0.4, randf_range(-amp, amp)))
	pts.append(b)
	return pts

# add a soft ribbon (two crossed) along a-b to `st`: bright in the middle, clear at the edges
static func _ribbon(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var d := (b - a).normalized()
	var p1 := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * w
	var p2 := d.cross(p1).normalized() * w
	var edge := Color(col.r, col.g, col.b, 0.0)
	for p in [p1, p2]:
		for side in [-1.0, 1.0]:
			var e: Vector3 = p * side
			for v in [[a, col], [a + e, edge], [b + e, edge], [a, col], [b + e, edge], [b, col]]:
				st.set_color(v[1])
				st.add_vertex(v[0])

static func _add_path(st: SurfaceTool, pts: Array, w: float, col: Color) -> void:
	for i in pts.size() - 1:
		_ribbon(st, pts[i], pts[i + 1], w, col)

# one jagged bolt: a halo layer and a white core, with optional side branches
static func _bolt_mesh(a: Vector3, b: Vector3, col: Color, segs: int, jitter: float, branches: int, w: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var halo := Color(col.r, col.g, col.b, 0.55)
	var pts := _bolt_pts(a, b, segs, jitter)
	_add_path(st, pts, w * 4.0, halo)
	_add_path(st, pts, w, Color(1, 1, 1, 1))
	for k in branches:
		var i := randi_range(2, maxi(segs - 5, 3))
		var s: Vector3 = pts[i]
		var e := s + Vector3(randf_range(-4.0, 4.0), -randf_range(3.0, 6.0), randf_range(-4.0, 4.0))
		e.y = maxf(e.y, b.y)
		var bp := _bolt_pts(s, e, 5, jitter * 0.5)
		_add_path(st, bp, w * 3.0, halo)
		_add_path(st, bp, w * 0.8, Color(1, 1, 1, 0.95))
	return st.commit()

static func _show_flicker(host: Node, meshes: Array, life: float) -> void:
	var root := Node3D.new()
	host.add_child(root)
	var mi := MeshInstance3D.new()
	var m := vcol_mat(true).duplicate() as StandardMaterial3D
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.mesh = meshes[0]
	var tw := root.create_tween()
	for i in range(1, meshes.size()):
		tw.tween_interval(0.045)
		tw.tween_callback(func(): mi.mesh = meshes[i])
	tw.tween_property(m, "albedo_color:a", 0.0, life)
	tw.tween_callback(root.queue_free)

# Thunder: a branching bolt from the sky (redrawn three times so it flickers), ground flash, sparks, a burnt spot
static func strike(host: Node, at: Vector3, caster: Node = null, col := Color(1.0, 0.95, 0.6)) -> void:
	if host == null:
		return
	var top := at + Vector3(randf_range(-1.5, 1.5), 12.0, randf_range(-1.5, 1.5))
	var meshes: Array = []
	for f in 3:
		meshes.append(_bolt_mesh(top, at, col, 14, 1.4, 3, 0.05))
	_show_flicker(host, meshes, 0.3)
	FX.flash(host, at + Vector3.UP * 0.4, col, 3.6, 0.25)
	FX.ring(host, at, Color(1.0, 0.95, 0.5), 2.2, 0.28)
	embers(host, at + Vector3.UP * 0.3, Color(1.0, 0.95, 0.5), 14, 7.0)
	decal(host, ground(host, at), Color(0.05, 0.04, 0.03, 0.55), 0.8, 3.0)
	feel(caster, col, 0.45, 0.1)

# an arc of lightning between two points (Thunder leaping on to the next monster)
static func arc(host: Node, a: Vector3, b: Vector3, col := Color(1.0, 0.95, 0.6)) -> void:
	if host == null:
		return
	var meshes: Array = []
	for f in 3:
		meshes.append(_bolt_mesh(a, b, col, 8, 0.45, 0, 0.03))
	_show_flicker(host, meshes, 0.22)

# ---------- Holy Smite ----------

# shafts of light rain onto `at`, a column and shockwave land, the seal glows on the ground and fades
static func smite(host: Node, at: Vector3, caster: Node = null) -> void:
	if host == null:
		return
	var col := Color(1.0, 0.88, 0.45)
	FX.circle(host, FX.flat(at + Vector3.UP * 0.06), 2.2, FX.ELEMENT.light, 1.1, 1.2)
	var root := Node3D.new()
	host.add_child(root)
	var m := ShaderMaterial.new()
	m.shader = BEAM
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("fade", 1.0)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.07
	cm.height = 10.0
	cm.radial_segments = 8
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	for i in 10:
		var a := randf() * TAU
		var r := sqrt(randf()) * 1.9
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var s := randf_range(0.6, 1.6)
		mi.scale = Vector3(s, 1.0, s)
		var x := at + Vector3(cos(a) * r, 0, sin(a) * r)
		mi.global_position = x + Vector3.UP * 17.0
		var tw := mi.create_tween()
		tw.tween_interval(0.03 * i)
		tw.tween_property(mi, "global_position", x + Vector3.UP * 5.0, 0.16).set_ease(Tween.EASE_IN)
	var tw2 := root.create_tween()
	tw2.tween_interval(0.7)
	tw2.tween_method(func(v: float): m.set_shader_parameter("fade", v), 1.0, 0.0, 0.3)
	tw2.tween_callback(root.queue_free)
	host.get_tree().create_timer(0.22).timeout.connect(func():
		if not is_instance_valid(host):
			return
		FX.pillar(host, at, col, 1.3, 7.0)
		FX.ring(host, at, Color(1.0, 0.85, 0.4), 2.6, 0.3)
		rise(host, at, col, 14, 1.4)
		decal(host, ground(host, at), Color(1.0, 0.85, 0.45, 0.35), 1.8, 2.0)
		feel(caster, col, 0.3, 0.1))
