extends Node3D
# A spell in flight (Mage arts): a glowing core with a trail, flying at `speed`, turning gently toward `target`, hitting the first
# monster it touches (the caster's _hit does the damage, so the type meets the monster's resistances) and stopping at walls.
# `on_hit(monster)` adds the spell's own effect (burn, chill). kind: "fire" (orb), "ice" (lance), "ki" (the Monk's orb) or
# "arrow" (the arrow model, a little drop, `pierce` = flies on through every monster in its line). `dtype` is the damage type
# (defaults to the kind: fire, ice; arrows are pierce).


const FX := preload("res://scripts/fx.gd")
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

func launch(from: Vector3, dir: Vector3) -> void:
	global_position = from
	vel = dir.normalized() * speed
	var col: Color = COLORS.get(kind, Color.WHITE)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col.lightened(0.35)
	if kind == "arrow":                                    # the real arrow, tip first (the model's tip sits at its origin, shaft along +Z)
		add_child(ARROW.instantiate())
		_trail(col, 0.08, 14)
		look_at(global_position + vel, Vector3.UP)
		return
	var core := MeshInstance3D.new()
	if kind == "ice":                                      # a lance: long and thin, pointing where it flies
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.09
		cm.height = 0.9
		cm.radial_segments = 6
		core.mesh = cm
		core.rotation = Vector3(-PI * 0.5, 0, 0)
	else:
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.4
		sm.radial_segments = 10
		sm.rings = 6
		core.mesh = sm
	core.material_override = m
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var glow := MeshInstance3D.new()                          # a soft halo round the core
	var gq := QuadMesh.new()
	gq.size = Vector2(0.95, 0.95) if kind == "fire" else Vector2(0.75, 0.75)
	glow.mesh = gq
	glow.material_override = FX.soft_mat(col, FX.soft_tex(), 1)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow)
	_trail(col, 0.22, 24)
	look_at(global_position + vel, Vector3.UP)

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
	FX.burst(get_parent(), global_position, COLORS.get(kind, Color.WHITE), 18, 4.0)
	FX.ring(get_parent(), global_position - Vector3.UP * 0.6, COLORS.get(kind, Color.WHITE), 1.4, 0.25)
	queue_free()
