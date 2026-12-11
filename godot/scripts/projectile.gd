extends Node3D
# A spell in flight (Mage arts): a glowing core with a trail, flying at `speed`, turning gently toward `target`, hitting the first
# monster it touches (the caster's _hit does the damage, so the type meets the monster's resistances) and stopping at walls.
# `on_hit(monster)` adds the spell's own effect (burn, chill). kind: "fire" (orb), "ice" (lance), "ki" (the Monk's orb) or
# "arrow" (the arrow model, a little drop, `pierce` = flies on through every monster in its line). `dtype` is the damage type
# (defaults to the kind: fire, ice; arrows are pierce).


const FX := preload("res://scripts/fx.gd")
const SFX := preload("res://scripts/spellfx.gd")
const COLORS := {"fire": Color(1.0, 0.45, 0.12), "ice": Color(0.55, 0.85, 1.0), "ki": Color(0.75, 0.55, 1.0), "arrow": Color(1.0, 0.95, 0.85)}
const ARROW := preload("res://assets/weapons/arrow.glb")

var caster: Node3D
var target: Node3D
var kind := "fire"
var vel := Vector3.ZERO
var speed := 22.0
var mult := 2.0
var push := 2.0
var on_hit: Callable
var life := 1.6
var dtype := ""
var pierce := false
var gravity := 0.0
var struck: Array = []
var crit_bonus := 0.0
var _spin: Node3D                                       # turns about the flight line (flames, the ice shard)
var _pulse: Array = []                                  # [node, base scale, amount, speed]: things that throb
var _age := 0.0
var _ripple_t := 0.0

func launch(from: Vector3, dir: Vector3) -> void:
	global_position = from
	vel = dir.normalized() * speed
	var col: Color = COLORS.get(kind, Color.WHITE)
	if kind == "arrow":                                    # the real arrow, tip first (the model's tip sits at its origin, shaft along +Z)
		add_child(ARROW.instantiate())
		var charged := pierce and speed >= 50.0            # Charged Shot: a brighter, longer streak
		var sk := MeshInstance3D.new()
		sk.mesh = SFX.streak(3.6 if charged else 1.5, 0.11 if charged else 0.04,
			Color(1.0, 0.9, 0.55, 0.95) if charged else Color(1.0, 0.97, 0.88, 0.6))
		sk.material_override = SFX.vcol_mat(true)
		sk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sk)
		_trail(col, 0.08, 14)
		look_at(global_position + vel, Vector3.UP)
		return
	match kind:
		"fire":
			_fire_visual()
		"ice":
			_ice_visual()
		_:
			_ki_visual(col)
	look_at(global_position + vel, Vector3.UP)

func _add_quad(parent: Node3D, size: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = SFX.quad(size)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _add_ball(parent: Node3D, r: float, mat: Material) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# a flickering, swirling core: a hot centre, an orange rim and flames turning round the flight line; embers and smoke behind
func _fire_visual() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	_add_quad(self, 1.2, SFX.add_mat(Color(1.0, 0.4, 0.1, 0.22)))
	_pulse.append([_add_ball(self, 0.23, SFX.solid_mix(Color(1.0, 0.4, 0.08, 0.92))), 1.0, 0.2, 23.0])
	for i in 3:
		var a := i * TAU / 3.0
		var f := _add_quad(_spin, 0.5, SFX.mix_mat(Color(1.0, 0.55, 0.12, 0.9), 1))
		f.position = Vector3(cos(a), sin(a), 0) * 0.15
		_pulse.append([f, 1.0, 0.3, 27.0 + i * 5.0])
	_pulse.append([_add_ball(self, 0.11, SFX.solid_mix(Color(1.0, 0.95, 0.6, 1.0))), 1.0, 0.25, 37.0])
	_add_quad(self, 0.3, SFX.add_mat(Color(1.0, 0.95, 0.7, 0.6)))
	var e := SFX.particles(self, global_position, 20, 0.45, SFX.add_mat(Color(1.0, 0.6, 0.2), 2), 0.08, 0.3, 1.2, Vector3(0, 1.5, 0), "shrink", Vector3(0, 0, 1), 25.0, false)
	e.local_coords = false
	var sm := SFX.particles(self, global_position, 8, 0.7, SFX.mix_mat(Color(0.1, 0.08, 0.08, 0.5)), 0.32, 0.2, 0.6, Vector3(0, 0.8, 0), "puff", Vector3(0, 0, 1), 30.0, false)
	sm.local_coords = false

# a spinning crystal shard, frost mist and glitter falling off it
func _ice_visual() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	var sh := MeshInstance3D.new()
	sh.mesh = SFX.shard()
	sh.material_override = SFX.vcol_mat(false)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sh.scale = Vector3(1.0, 1.0, 1.1)
	sh.position = Vector3(0, 0, 0.5)
	_spin.add_child(sh)
	_add_quad(self, 0.7, SFX.add_mat(Color(0.5, 0.85, 1.0, 0.7)))
	var m := SFX.particles(self, global_position, 8, 0.55, SFX.mix_mat(Color(0.85, 0.96, 1.0, 0.35)), 0.3, 0.1, 0.4, Vector3(0, -0.4, 0), "puff", Vector3(0, 0, 1), 40.0, false)
	m.local_coords = false
	var g := SFX.particles(self, global_position, 14, 0.5, SFX.add_mat(Color(0.85, 0.98, 1.0), 2), 0.05, 0.3, 1.2, Vector3(0, -4.0, 0), "shrink", Vector3(0, 0, 1), 60.0, false)
	g.local_coords = false

# a pulsing violet orb that sends out a ripple every 0.15 s
func _ki_visual(col: Color) -> void:
	_add_quad(self, 1.0, SFX.add_mat(Color(col.r, col.g, col.b, 0.35)))
	_pulse.append([_add_ball(self, 0.26, SFX.solid_mix(Color(0.55, 0.3, 1.0, 0.85))), 1.0, 0.2, 30.0])
	_pulse.append([_add_ball(self, 0.15, SFX.solid_mix(Color(0.92, 0.82, 1.0, 1.0))), 1.0, 0.22, 34.0])
	_trail(col, 0.2, 18)

# sparks left behind in world space
func _trail(col: Color, size: float, n: int) -> void:
	var trail := CPUParticles3D.new()                       # sparks left behind in world space
	trail.amount = n
	trail.lifetime = 0.35
	trail.local_coords = false
	trail.spread = 25.0
	trail.direction = Vector3(0, 0, 1)
	trail.initial_velocity_min = 0.5
	trail.initial_velocity_max = 1.5
	trail.gravity = Vector3(0, 1.0 if kind == "fire" else -1.0, 0)
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 1.3
	var tm := QuadMesh.new()
	tm.size = Vector2(size, size)
	tm.material = FX.soft_mat(col, FX.soft_tex(), 2)
	trail.mesh = tm
	add_child(trail)

func _process(dt: float) -> void:
	_age += dt
	if _spin:
		_spin.rotation.z += dt * (16.0 if kind == "fire" else 10.0)
	for e in _pulse:
		(e[0] as Node3D).scale = Vector3.ONE * e[1] * (1.0 + e[2] * sin(_age * e[3]))
	if kind == "ki":
		_ripple_t -= dt
		if _ripple_t <= 0.0:
			_ripple_t = 0.15
			SFX.ripple(get_parent(), global_position, COLORS.ki, 0.3, 1.1, 0.3)

func _physics_process(dt: float) -> void:
	life -= dt
	if life <= 0.0:
		queue_free()
		return
	if target and is_instance_valid(target) and target.alive():
		var want: Vector3 = (target.global_position + Vector3.UP * float(target.spec.h) * 0.5 - global_position).normalized() * speed
		vel = vel.lerp(want, 1.0 - exp(-dt * 6.0))           # home in a little
	vel.y -= gravity * dt
	var next := global_position + vel * dt
	if _touch(next):                                     # monsters first: up close the bolt flies down at them, near the ground
		return
	var q := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_burst()
		return
	global_position = next
	if vel.length() > 0.1:
		look_at(global_position + vel, Vector3.UP)

# hit the first monster within reach of the step from here to `next` (fast arrows cover most of a metre a frame)
func _touch(next: Vector3) -> bool:
	for m in get_tree().get_nodes_in_group("monsters"):
		if not m.alive() or struck.has(m):
			continue
		var c: Vector3 = m.global_position + Vector3.UP * float(m.spec.h) * 0.5
		var p := Geometry3D.get_closest_point_to_segment(c, global_position, next)
		if c.distance_to(p) < float(m.radius) + maxf(0.35, float(m.spec.h) * 0.45):
			struck.append(m)
			if caster:
				caster._hit(m, mult, push, 0.6, dtype if dtype != "" else ("pierce" if kind == "arrow" else kind), crit_bonus)
			if on_hit.is_valid():
				on_hit.call(m)
			if pierce:                                    # on through to the next one
				target = null                             # and straight on, not back round to the first
				FX.burst(get_parent(), p, COLORS.get(kind, Color.WHITE), 8, 3.0)
				continue
			global_position = p
			_burst()
			return true
	return false

func _burst() -> void:
	var host := get_parent()
	match kind:
		"fire":
			SFX.fire_impact(host, global_position, caster)
		"ice":
			SFX.ice_impact(host, global_position, caster)
		"ki":
			SFX.ki_impact(host, global_position)
		_:
			FX.burst(host, global_position, COLORS.get(kind, Color.WHITE), 18, 4.0)
			FX.ring(host, global_position - Vector3.UP * 0.6, COLORS.get(kind, Color.WHITE), 1.4, 0.25)
	queue_free()
