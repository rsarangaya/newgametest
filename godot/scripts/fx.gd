extends RefCounted
const Screen := preload("res://scripts/screen.gd")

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
	var p := at + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
	var cam := l.get_viewport().get_camera_3d()
	if cam != null:                                          # off the player, speech bubbles and message boxes (spawn time only)
		p = Screen.nudge(cam, p, Screen.label_size(cam, l), 0.9, Screen.obstacles(l.get_tree()))
	l.global_position = p
	l.add_to_group("popup")                                  # later popups keep off it (hud.world_obstacles)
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

# ---------- magic circles (shaders/magic_circle.gdshader) ----------

const CIRCLE := preload("res://shaders/magic_circle.gdshader")
const ELEMENT := {"fire": Color(1.0, 0.45, 0.15), "ice": Color(0.45, 0.8, 1.0), "lightning": Color(1.0, 0.9, 0.35),
	"light": Color(1.0, 0.85, 0.45), "heal": Color(0.45, 1.0, 0.6), "barrier": Color(0.45, 0.7, 1.0), "arcane": Color(0.7, 0.55, 1.0)}

# a magic circle of `radius` m at `xf` (its face along the transform's +Z), drawn on, held for `hold` s, faded out. With
# `follow`, it is attached to that node (xf is then local), so it moves with the caster. `opts` (magic tiers, magic.gd): delay (s before
# it starts drawing on), grow (s to draw on), flare (after the hold it flares bright and swells before fading: the release),
# detail (0..2: more rune rings in the shader).
static func circle(parent: Node, xf: Transform3D, radius: float, col: Color, hold := 0.5, spin := 1.0, follow: Node3D = null, opts := {}) -> MeshInstance3D:
	var host: Node = follow if follow else parent
	if host == null:
		return null
	var qm := QuadMesh.new()
	qm.size = Vector2(radius * 2.0, radius * 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	var m := ShaderMaterial.new()
	m.shader = CIRCLE
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("grow", 0.0)
	m.set_shader_parameter("fade", 1.0)
	m.set_shader_parameter("spin", spin)
	m.set_shader_parameter("seed", randf() * 100.0)
	m.set_shader_parameter("detail", float(opts.get("detail", 0)))
	m.set_shader_parameter("shade", float(opts.get("shade", 0.0)))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	if follow:
		mi.transform = xf
	else:
		mi.global_transform = xf
	mi.scale = Vector3.ONE * 0.85
	var tw := mi.create_tween()
	var delay: float = opts.get("delay", 0.0)
	var gt: float = opts.get("grow", 0.22)
	if delay > 0.0:                                          # a stacked cast: this one starts later
		mi.visible = false
		tw.tween_interval(delay)
		tw.tween_callback(func(): mi.visible = true)
	tw.tween_method(func(v: float): m.set_shader_parameter("grow", v), 0.0, 1.0, gt).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE, gt).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_method(func(v: float): m.set_shader_parameter("col", Color(col.r * v, col.g * v, col.b * v, col.a)), 1.8, 1.0, maxf(gt, 0.3))   # flares up as it draws on
	tw.tween_interval(hold)
	if opts.get("flare", false):                             # the release: a bright swell, then it fades slowly
		tw.tween_method(func(v: float): m.set_shader_parameter("col", Color(col.r * v, col.g * v, col.b * v, col.a)), 1.0, 3.0, 0.12)
		tw.parallel().tween_property(mi, "scale", Vector3.ONE * 1.18, 0.12)
		tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 1.0, 0.0, 0.5)
		tw.parallel().tween_property(mi, "scale", Vector3.ONE * 1.4, 0.5)
	else:
		tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 1.0, 0.0, 0.3)
	tw.tween_callback(mi.queue_free)
	return mi

# lying flat on the ground (or at any height) at `at`
static func flat(at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at)

# standing upright at `at`, its face toward `dir`
static func upright(at: Vector3, dir: Vector3) -> Transform3D:
	var d := Vector3(dir.x, 0, dir.z).normalized() if Vector2(dir.x, dir.z).length() > 0.01 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(d, Vector3.UP), at)

# ---------- soft light (textures made once, shared) ----------

static var _soft: Texture2D
static var _ringtex: Texture2D
const BEAM := preload("res://shaders/beam.gdshader")

# a soft round glow: white in the middle, fading to nothing at the edge
static func soft_tex() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.75))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_soft = gt
	return _soft

# a thin soft ring (shockwaves)
static func ring_tex() -> Texture2D:
	if _ringtex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.72, Color(1, 1, 1, 0))
		g.add_point(0.88, Color(1, 1, 1, 1))
		g.add_point(0.95, Color(1, 1, 1, 0.35))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_ringtex = gt
	return _ringtex

# an additive unshaded material with a soft texture; billboard: 0 none, 1 faces the camera, 2 particles
static func soft_mat(col: Color, tex: Texture2D, billboard := 1) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_texture = tex
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = [BaseMaterial3D.BILLBOARD_DISABLED, BaseMaterial3D.BILLBOARD_ENABLED, BaseMaterial3D.BILLBOARD_PARTICLES][billboard]
	return m

# a flash of light at `at` (the impact of a blow), growing and fading in a blink
static func flash(parent: Node, at: Vector3, col: Color, size := 1.0, life := 0.14) -> void:
	if parent == null:
		return
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := soft_mat(col, soft_tex(), 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * 0.3
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, life).set_delay(life * 0.3)
	tw.tween_callback(mi.queue_free)

# sparks flying off a hit: soft glowing embers that shrink as they fly, and a flash where it landed
static func burst(parent: Node, at: Vector3, col: Color, n := 16, speed := 4.0) -> void:
	if parent == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = n
	p.lifetime = 0.4
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var curve := Curve.new()                                # embers shrink away
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	q.material = soft_mat(col.lightened(0.25), soft_tex(), 2)
	p.mesh = q
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.restart()
	parent.get_tree().create_timer(0.8).timeout.connect(p.queue_free)
	flash(parent, at, col, 0.7 + n * 0.02, 0.12)

# a shockwave along the ground: a soft ring that races outwards and fades
static func ring(parent: Node, at: Vector3, col: Color, radius := 3.0, life := 0.35) -> void:
	if parent == null:
		return
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := soft_mat(col, ring_tex(), 0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), at + Vector3.UP * 0.08)
	mi.scale = Vector3.ONE * 0.2
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * radius, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, life).set_delay(life * 0.25)
	tw.tween_callback(mi.queue_free)

# a jagged bolt from the sky down to `at` (Thunder): a thin white-hot core inside a wide soft glow, a flash where it lands
static func lightning(parent: Node, at: Vector3, col := Color(1.0, 0.95, 0.6)) -> void:
	if parent == null:
		return
	var root := Node3D.new()
	parent.add_child(root)
	var core := _glow_mat(Color(1, 1, 1, 1))
	core.vertex_color_use_as_albedo = false
	var halo := _glow_mat(Color(col.r, col.g, col.b, 0.35))
	halo.vertex_color_use_as_albedo = false
	var pts := [at + Vector3.UP * 14.0]
	for i in range(1, 11):
		var f := 1.0 - i / 10.0
		pts.append(at + Vector3(randf_range(-0.8, 0.8) * f, 14.0 * f, randf_range(-0.8, 0.8) * f))
	pts[pts.size() - 1] = at
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		for layer in [[core, 0.035], [halo, 0.22]]:
			var bm := BoxMesh.new()
			bm.size = Vector3(layer[1], layer[1], a.distance_to(b) + layer[1])
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.material_override = layer[0]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			mi.global_position = (a + b) * 0.5
			mi.look_at(b, Vector3.RIGHT if absf((b - a).normalized().y) > 0.99 else Vector3.UP)
	flash(parent, at + Vector3.UP * 0.4, col, 3.0, 0.25)
	var tw := root.create_tween()
	tw.tween_property(core, "albedo_color:a", 0.0, 0.3).set_delay(0.08)
	tw.parallel().tween_property(halo, "albedo_color:a", 0.0, 0.3).set_delay(0.08)
	tw.tween_callback(root.queue_free)

# a column of light standing on `at` (Heal, Holy Smite): soft-edged, streaked, fading upwards, swelling then fading out
static func pillar(parent: Node, at: Vector3, col: Color, radius := 1.2, height := 6.0) -> void:
	if parent == null:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 24
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var m := ShaderMaterial.new()
	m.shader = BEAM
	m.set_shader_parameter("col", col)
	m.set_shader_parameter("fade", 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at + Vector3.UP * height * 0.5
	mi.scale = Vector3(0.2, 1.0, 0.2)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.18).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.15)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 1.0, 0.0, 0.45)
	tw.tween_callback(mi.queue_free)
	flash(parent, at + Vector3.UP * 0.3, col, radius * 3.0, 0.3)
