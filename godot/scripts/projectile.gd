extends Node3D
# A spell in flight (Mage arts): a glowing core with a trail, flying at `speed`, turning gently toward `target`, hitting the first
# monster it touches (the caster's _hit does the damage, so the type meets the monster's resistances) and stopping at walls.
# `on_hit(monster)` adds the spell's own effect (burn, chill). kind: "fire" (orb), "ice" (lance), "ki" (the Monk's orb) or
# "arrow" (the arrow model, a little drop, `pierce` = flies on through every monster in its line). `dtype` is the damage type
# (defaults to the kind: fire, ice; arrows are pierce).


const FX := preload("res://scripts/fx.gd")
const SFX := preload("res://scripts/spellfx.gd")
const Stats := preload("res://scripts/stats.gd")
const COLORS := {"holy": Color(1.0, 0.86, 0.45), "fire": Color(1.0, 0.45, 0.12), "ice": Color(0.55, 0.85, 1.0), "ki": Color(0.75, 0.55, 1.0), "arcane": Color(0.65, 0.6, 1.0), "arrow": Color(1.0, 0.95, 0.85)}
const ARROW := preload("res://assets/weapons/arrow.glb")
const ARROW_LEN := 1.5                                 # the arrow model is stretched this much along its shaft: it spans a drawn bow

var caster: Node3D
var foe: Node3D                                         # a monster's bolt: it hits only this (the player or the partner)
var target: Node3D
var kind := "fire"
var vel := Vector3.ZERO
var speed := 22.0
var mult := 2.0
var push := 2.0
var on_hit: Callable
var life := 1.6
var dtype := ""
var src := ""                                           # the skill source (skills.gd DAMAGE) when not the kind's own
var drain := 0.0                                        # Sacred Spark: this share of the damage comes back to the caster
var pierce := false
var gravity := 0.0
var struck: Array = []
var crit_bonus := 0.0
var far_bonus := 0.0                                    # Aimed Shot: this much more damage on a target `far_dist` or farther from the bow
var far_dist := 20.0
var tint := Color(0, 0, 0, 0)                           # an arrow art's own colour (Pinning Shot); clear: the usual
var _spin: Node3D                                       # turns about the flight line (flames, the ice shard)
var _pulse: Array = []                                  # [node, base scale, amount, speed]: things that throb
var _age := 0.0
var _streak: MeshInstance3D                             # an arrow's light streak; it grows with the flight, so it never reaches back past the bow
var _streak_len := 1.0
var _from := Vector3.ZERO
var _ripple_t := 0.0

func launch(from: Vector3, dir: Vector3) -> void:
	global_position = from
	vel = dir.normalized() * speed
	var col: Color = COLORS.get(kind, Color.WHITE)
	if tint.a > 0.0:
		col = tint
	if kind == "arrow":                                    # the real arrow, head first (turned round and moved so the tip sits at the origin, shaft trailing along +Z)
		var ar: Node3D = ARROW.instantiate()
		ar.rotation.y = PI                                     # the glb has the head at +Z (0.48 m out) and the fletching at the origin: turn it round so the head leads
		ar.scale.z = ARROW_LEN                                 # as long as the one on the string (character.gd)
		ar.position.z = 0.48 * ARROW_LEN
		add_child(ar)
		var charged := pierce and speed >= 50.0            # Charged Shot: a brighter, longer streak
		var sk := MeshInstance3D.new()
		_streak_len = 3.6 if charged else 1.5
		var sc := Color(1.0, 0.9, 0.55, 0.95) if charged else Color(1.0, 0.97, 0.88, 0.6)
		if tint.a > 0.0:
			sc = Color(tint.r, tint.g, tint.b, 0.85)
		sk.mesh = SFX.streak(_streak_len, 0.11 if charged else (0.07 if tint.a > 0.0 else 0.04), sc)
		sk.material_override = SFX.vcol_mat(true)
		sk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sk)
		_streak = sk
		_from = from
		sk.scale.z = 0.02
		_trail(col, 0.08, 14)
		look_at(global_position + vel, Vector3.UP)
		return
	match kind:
		"fire":
			_fire_visual()
		"ice":
			_ice_visual()
		"holy":
			_holy_visual(col)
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

# a ball of fire with a tail: one round, boiling head (shaders/fireball.gdshader) and one continuous ribbon that starts inside it
# and thins to a wisp behind (shaders/fireball_trail.gdshader), a few embers and a thread of smoke peeling off. Few draws, no lights.
func _fire_visual() -> void:
	var head := _add_quad(self, 1.7, SFX.fireball_mat(1.05, 1.6, 0.9))
	_pulse.append([head, 1.0, 0.06, 19.0])
	var tail := MeshInstance3D.new()
	tail.mesh = SFX.quad_wh(1.5, 3.8)
	tail.material_override = SFX.fire_trail_mat()
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.position = Vector3(0, 0, 1.9)                      # runs from the ball (z 0) back along the flight
	add_child(tail)
	var e := SFX.particles(self, global_position, 6, 0.55, SFX.tex_mat("spark_06", Color(1.0, 0.6, 0.2, 0.8), 1.0, 0.0, 1.0), 0.14, 0.2, 0.8, Vector3(0, 1.0, 0), "shrink", Vector3(0, 0, 1), 25.0, false)
	e.local_coords = false
	var sm := SFX.particles(self, global_position, 3, 0.9, SFX.cloud_mat(Color(0.2, 0.17, 0.15), 0.3, 0.0, 0.8, "smoke_02"), 0.5, 0.2, 0.5, Vector3(0, 0.8, 0), "puff", Vector3(0, 0, 1), 25.0, false)
	sm.local_coords = false

# a spinning crystal cluster (ice shader: rim light, glints, cracks), cold vapour and glitter streaming off it
func _ice_visual() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	var mat := SFX.ice_mat()
	for k in [[Vector3(0, 0, 0.55), Vector3(1.0, 1.0, 1.25), 0.0], [Vector3(0.09, 0.05, 0.75), Vector3(0.55, 0.55, 0.6), 0.5], [Vector3(-0.08, -0.05, 0.8), Vector3(0.5, 0.5, 0.55), -0.45]]:
		var sh := MeshInstance3D.new()
		sh.mesh = SFX.shard()
		sh.material_override = mat
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sh.scale = k[1]
		sh.position = k[0]
		sh.rotation.x = k[2]
		_spin.add_child(sh)
	_add_quad(self, 1.1, SFX.add_mat(Color(0.5, 0.85, 1.0, 0.35)))
	_add_quad(self, 1.5, SFX.tex_mat("star_06", Color(0.7, 0.92, 1.0, 0.8), 1.0, 1.0, 0.0))     # a cold glint at the tip
	var m := SFX.particles(self, global_position, 7, 0.7, SFX.cloud_mat(Color(0.85, 0.96, 1.0), 0.55, 0.3, 0.8, "smoke_09"), 0.55, 0.1, 0.5, Vector3(0, -0.3, 0), "puff", Vector3(0, 0, 1), 40.0, false)
	m.local_coords = false
	var g := SFX.sparkles(self, global_position, Color(0.85, 0.98, 1.0), 10, 0.6, 0.3, 0.3, 1.2, Vector3(0, -3.0, 0), 60.0, Vector3(0, 0, 1), false)
	g.local_coords = false

# a swirling violet-and-white orb with an aura of energy wisps; it sends out a ripple every 0.15 s
func _ki_visual(col: Color) -> void:
	var m := ShaderMaterial.new()
	m.shader = SFX.KI
	m.set_shader_parameter("seed", randf() * 10.0)
	_pulse.append([_add_quad(self, 1.9, m), 1.0, 0.08, 26.0])
	_add_quad(self, 2.3, SFX.tex_mat("twirl_01", Color(0.6, 0.35, 1.0, 0.7), 1.0, 7.0, 0.0))     # drawn swirls turning round the orb
	_add_quad(self, 1.8, SFX.tex_mat("twirl_03", Color(0.75, 0.55, 1.0, 0.6), 1.0, -10.0, 0.0))
	var w := SFX.sparkles(self, global_position, Color(0.75, 0.5, 1.0), 10, 0.5, 0.22, 0.3, 1.2, Vector3.ZERO, 60.0, Vector3(0, 0, 1), false)
	w.local_coords = false
	var c := SFX.particles(self, global_position, 5, 0.6, SFX.cloud_mat(Color(0.55, 0.3, 1.0), 0.5, 0.3), 0.6, 0.2, 0.8, Vector3(0, 0.5, 0), "puff", Vector3(0, 0, 1), 40.0, false)
	c.local_coords = false

# a small gold spark of light with a soft halo and glitter trailing it
func _holy_visual(col: Color) -> void:
	_pulse.append([_add_quad(self, 0.9, SFX.add_mat(Color(1.0, 0.95, 0.75, 0.9))), 1.0, 0.12, 24.0])
	_add_quad(self, 1.7, SFX.add_mat(Color(col.r, col.g, col.b, 0.35)))
	_add_quad(self, 1.6, SFX.tex_mat("star_06", Color(1.0, 0.9, 0.55, 0.9), 1.0, 2.0, 0.0))
	var g := SFX.sparkles(self, global_position, col, 10, 0.5, 0.25, 0.3, 1.2, Vector3.ZERO, 60.0, Vector3(0, 0, 1), false)
	g.local_coords = false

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
	if _streak:
		_streak.scale.z = clampf(global_position.distance_to(_from) / _streak_len, 0.02, 1.0)
	if _spin:
		_spin.rotation.z += dt * 10.0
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
	if foe != null:
		return _touch_foe(next)
	if kind == "arrow":                                    # the range's straw men: only arrows count
		for t in get_tree().get_nodes_in_group("arrow_targets"):
			var at: Vector3 = (t as Node3D).global_position + Vector3.UP * 1.2
			if at.distance_to(Geometry3D.get_closest_point_to_segment(at, global_position, next)) < 0.5:
				t.get_meta("hit").call()
				if not pierce:
					_burst()
					return true
	for m in get_tree().get_nodes_in_group("monsters"):
		if not m.alive() or struck.has(m):
			continue
		var c: Vector3 = m.global_position + Vector3.UP * float(m.spec.h) * 0.5
		var p := Geometry3D.get_closest_point_to_segment(c, global_position, next)
		if c.distance_to(p) < float(m.radius) + maxf(0.35, float(m.spec.h) * 0.45):
			struck.append(m)
			if caster:
				var k := mult * (1.0 + far_bonus) if far_bonus > 0.0 and m.global_position.distance_to(_from) >= far_dist else mult
				var dealt: float = caster._hit(m, k, push, 0.6, dtype if dtype != "" else ("pierce" if kind == "arrow" else kind), crit_bonus, src if src != "" else ("arrow" if kind == "arrow" else "spell"))
				if drain > 0.0:
					caster.drain_heal(dealt * drain)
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

# the thrower's roll against the one it was thrown at; block, parry and dodge are the player's own (take_hit)
func _touch_foe(next: Vector3) -> bool:
	if not is_instance_valid(foe) or not foe.is_alive() or not is_instance_valid(caster):
		return false
	var c: Vector3 = foe.global_position + Vector3.UP * 0.9
	var p := Geometry3D.get_closest_point_to_segment(c, global_position, next)
	if c.distance_to(p) > 0.7:
		return false
	var t := dtype if dtype != "" else "arcane"            # an archer's arrow is steel, not magic
	var r: Array = Stats.roll(caster.stats, foe.stats, mult, t)
	if foe.has_method("on_attacked"):                    # the partner
		foe.take_hit(r[0], r[1], global_position, t, push)
		foe.on_attacked(caster)
	else:
		foe.take_hit(r[0], r[1], global_position, caster)
	global_position = p
	_burst()
	return true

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
