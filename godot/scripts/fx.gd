extends RefCounted
# Small effects: floating damage numbers and popups (billboarded text that rises and fades).

static func popup(parent: Node, at: Vector3, text: String, col: Color, size := 1.0) -> void:
	if parent == null:
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012 * size
	l.font_size = 44
	l.outline_size = 10
	l.modulate = col
	l.outline_modulate = Color(0.05, 0.03, 0.06)
	l.render_priority = 20
	l.outline_render_priority = 19
	parent.add_child(l)
	l.global_position = at + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", l.global_position + Vector3.UP * 0.9, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.tween_callback(l.queue_free)

# ---------- combat effects ----------

static func _glow_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	return m

# sparks flying off a hit
static func burst(parent: Node, at: Vector3, col: Color, n := 16, speed := 4.0) -> void:
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	sm.radial_segments = 4
	sm.rings = 2
	sm.material = _glow_mat(col)
	p.mesh = sm
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	parent.get_tree().create_timer(0.8).timeout.connect(p.queue_free)

# a sword arc: a crescent ribbon round `at`, centred on `dir`, tilted by `tilt` (radians), fading fast
static func slash(parent: Node, at: Vector3, dir: Vector3, col: Color, radius := 1.7, arc := 150.0, tilt := 0.0, life := 0.16) -> void:
	if parent == null:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var a0 := deg_to_rad(-arc * 0.5)
	var a1 := deg_to_rad(arc * 0.5)
	for i in segs:
		var u0 := float(i) / segs
		var u1 := float(i + 1) / segs
		var t0 := lerpf(a0, a1, u0)
		var t1 := lerpf(a0, a1, u1)
		var w0 := sin(u0 * PI) * 0.45 + 0.05                # thick in the middle, thin at the ends
		var w1 := sin(u1 * PI) * 0.45 + 0.05
		var o0 := Vector3(sin(t0), 0, -cos(t0)) * radius
		var o1 := Vector3(sin(t1), 0, -cos(t1)) * radius
		var i0 := Vector3(sin(t0), 0, -cos(t0)) * (radius - w0)
		var i1 := Vector3(sin(t1), 0, -cos(t1)) * (radius - w1)
		var c0 := Color(col.r, col.g, col.b, col.a * (0.25 + 0.75 * u0))   # brighter at the leading edge
		var c1 := Color(col.r, col.g, col.b, col.a * (0.25 + 0.75 * u1))
		for v in [[o0, c0], [i0, Color(c0, 0.0)], [o1, c1], [o1, c1], [i0, Color(c0, 0.0)], [i1, Color(c1, 0.0)]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _glow_mat(Color.WHITE)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.01 else Vector3.FORWARD
	mi.global_transform = Transform3D(Basis.looking_at(d, Vector3.UP) * Basis(Vector3.FORWARD, tilt), at)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.15, life)
	tw.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)

# a shockwave ring along the ground
static func ring(parent: Node, at: Vector3, col: Color, radius := 3.0, life := 0.35) -> void:
	if parent == null:
		return
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = _glow_mat(col)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * 0.1
	mi.scale = Vector3(0.3, 0.15, 0.3)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(radius, 0.4, radius), life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, life)
	tw.tween_callback(mi.queue_free)

# a jagged bolt from the sky down to `at` (Thunder), fading fast
static func lightning(parent: Node, at: Vector3, col := Color(1.0, 0.95, 0.6)) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	parent.add_child(root)
	var mat := _glow_mat(col)
	mat.vertex_color_use_as_albedo = false
	var pts := [at + Vector3.UP * 14.0]
	for i in range(1, 9):
		var f := 1.0 - i / 8.0
		pts.append(at + Vector3(randf_range(-0.7, 0.7) * f, 14.0 * f, randf_range(-0.7, 0.7) * f))
	pts[pts.size() - 1] = at
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.12, a.distance_to(b))
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		mi.global_position = (a + b) * 0.5
		mi.look_at(b, Vector3.RIGHT if absf((b - a).normalized().y) > 0.99 else Vector3.UP)
	var tw := root.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3).set_delay(0.08)
	tw.tween_callback(root.queue_free)

# a column of light standing on `at` (Holy Smite), swelling and fading
static func pillar(parent: Node, at: Vector3, col: Color, radius := 1.2, height := 6.0) -> void:
	if parent == null:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var mat := _glow_mat(col)
	mat.vertex_color_use_as_albedo = false
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * height * 0.5
	mi.scale = Vector3(0.2, 1.0, 0.2)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.15).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tw.tween_callback(mi.queue_free)
