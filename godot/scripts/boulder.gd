extends Node3D
# The Hill Giant's thrown rock (MX.2): lobbed in an arc to where its foe stood, with a ring on the ground where it will land. Whatever is inside the
# ring when it lands is hurt (the player can block, parry or roll as against any blow). Also draws the draped ground rings (the giant's slam too).

const World := preload("res://scripts/world.gd")
const FX := preload("res://scripts/fx.gd")
const Stats := preload("res://scripts/stats.gd")
const R := 2.2                      # the landing ring
const SECS := 1.6                   # time of flight
const ARC := 6.0                    # how high over the straight line

var caster: Node3D
var player: Node3D
var mult := 1.0
var from := Vector3.ZERO
var to := Vector3.ZERO
var t := 0.0
var rock: MeshInstance3D
var mark: Node3D
static var _rock_mesh: Mesh

# a flat ring of radius `r` draped over the ground round `at` (a thin outer band and a faint filled inside), for a tell
static func ground_ring(at: Vector3, r: float) -> Node3D:
	var n := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_at := func(p: Vector3) -> float:
		var h := World.height(p.x, p.z)
		return (h if absf(h - at.y) < 3.0 else at.y) + 0.12
	var pts := func(rr: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in n:
			var a := TAU * i / n
			var p := Vector3(at.x + cos(a) * rr, 0.0, at.z + sin(a) * rr)
			p.y = y_at.call(p)
			out.append(p - at)
		return out
	var bands := [[r - 0.45, r, Color(1.0, 0.35, 0.1, 0.9)], [r * 0.5, r - 0.45, Color(0.9, 0.55, 0.2, 0.28)], [0.05, r * 0.5, Color(0.9, 0.55, 0.2, 0.18)]]
	for b in bands:
		var a: PackedVector3Array = pts.call(b[0])
		var c: PackedVector3Array = pts.call(b[1])
		for i in n:
			var j := (i + 1) % n
			for v in [a[i], c[i], c[j], a[i], c[j], a[j]]:
				st.set_color(b[2])
				st.add_vertex(v)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = 2
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	return m

# a lumpy grey rock, built once
static func rock_mesh() -> Mesh:
	if _rock_mesh == null:
		var s := SphereMesh.new()
		s.radius = 0.9
		s.height = 1.7
		s.radial_segments = 9
		s.rings = 6
		var arr := s.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var jit := {}
		for i in vs.size():
			var k := vs[i].snapped(Vector3.ONE * 0.01)
			if not jit.has(k):
				jit[k] = rng.randf_range(0.78, 1.18)
			vs[i] *= float(jit[k])
		arr[Mesh.ARRAY_VERTEX] = vs
		arr[Mesh.ARRAY_NORMAL] = null
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		st.deindex()
		st.generate_normals()
		var am := st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.42, 0.38)
		mat.roughness = 1.0
		am.surface_set_material(0, mat)
		_rock_mesh = am
	return _rock_mesh

func launch(a: Vector3, b: Vector3) -> void:
	from = a
	b.y = World.height(b.x, b.z) if absf(World.height(b.x, b.z) - b.y) < 3.0 else b.y
	to = b
	rock = MeshInstance3D.new()
	rock.mesh = rock_mesh()
	add_child(rock)
	rock.global_position = a
	mark = ground_ring(to, R)
	add_child(mark)
	mark.global_position = to

func _physics_process(dt: float) -> void:
	t += dt
	var k := minf(t / SECS, 1.0)
	rock.global_position = from.lerp(to, k) + Vector3.UP * (ARC * 4.0 * k * (1.0 - k))
	rock.rotation += Vector3(3.1, 1.7, 0.4) * dt
	if k >= 1.0:
		_land()

func _land() -> void:
	FX.burst(get_parent(), to + Vector3.UP * 0.4, Color(0.62, 0.55, 0.45), 30, 6.0)
	FX.ring(get_parent(), to, Color(0.75, 0.65, 0.5), R * 2.2, 0.35)
	if player != null and is_instance_valid(player):
		if player.has_method("_snd") and player.global_position.distance_to(to) < 40.0:
			player._snd("slam", -6.0 - player.global_position.distance_to(to) * 0.2, 1.2)
		var list: Array = [player]
		var pt = player.get("partner")
		if pt != null and is_instance_valid(pt):
			list.append(pt)
		for n in list:
			if not n.is_alive() or not is_instance_valid(caster):
				continue
			var d: Vector3 = n.global_position - to
			if Vector2(d.x, d.z).length() > R or absf(d.y) > 3.0:
				continue
			var roll: Array = Stats.roll(caster.stats, n.stats, mult, "blunt")
			if n == player:
				player.take_hit(roll[0], roll[1], to + Vector3.UP, caster)
			else:
				n.take_hit(roll[0], roll[1], to, "blunt", 4.0)
				n.on_attacked(caster)
	queue_free()
