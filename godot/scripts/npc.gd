extends CharacterBody3D
# A town NPC (a solid capsule: it collides with the world, the player and other characters): walks between points on the plaza and the four paths, stops to idle, keeps clear of the fountain, other people and the
# player. It drives a character.gd with the same fields the player offers. The jogger runs laps round the plaza instead.

const Character := preload("res://scripts/character.gd")
const World := preload("res://scripts/world.gd")

var st := 0                         # always GROUND
var crouch_amt := 0.0
var inp := Vector2.ZERO
var yaw := 0.0
var m_from := Vector3.ZERO
var m_to := Vector3.ZERO
var wall_n := Vector3.ZERO
var land_clock := 9.0
var land_speed := 0.0

var role := ""
var gait := "normal"
var walk_speed := 1.3
var target := Vector3.ZERO
var wait := 0.0
var others: Array = []
var player: Node3D
var body: Node3D
var rng := RandomNumberGenerator.new()
var lap_a := 0.0

func setup(model: PackedScene, role_name: String, height: float, g: String, speed: float, seed: int) -> void:
	role = role_name
	gait = g
	walk_speed = speed
	rng.seed = seed
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7 * height
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.3
	body = Character.new()
	add_child(body)
	body.setup(model, height)
	body.driver = self
	body.gait = g
	body.speed_ref = 8.8
	for mi in body.find_children("*", "MeshInstance3D", true, false):       # townsfolk far away are not drawn: each costs a dozen draw calls
		(mi as GeometryInstance3D).visibility_range_end = 70.0
		(mi as GeometryInstance3D).visibility_range_end_margin = 5.0
	position = _random_point()
	lap_a = rng.randf() * TAU
	target = _random_point()
	wait = rng.randf_range(0.0, 3.0)

func vis_pos() -> Vector3:
	return global_position

func _random_point() -> Vector3:
	var spots: Array = World.npc_spots()              # the market square and the cobbled streets inside the wall (world.gd)
	var p: Vector3 = spots[rng.randi() % spots.size()]
	return p + Vector3(rng.randf_range(-0.8, 0.8), 0, rng.randf_range(-0.8, 0.8))

const FAR := 75.0                                   # the townsfolk's meshes hide at 70 m (setup): beyond it nobody sees them, so the town stands still

const HALF := 30.0                                  # beyond this a walker steps every other physics tick (a few centimetres a step, a pixel or two on screen)
var half_dt := 0.0
var half_n := 0
var half_step := false

var stuck := 0.0                                    # seconds spent pushing against something

# One step on the height field, not a capsule sweep over the ground collider (that cost 0.37 ms a townsperson on the web, now about 0.02). Blocked by the grid of
# static colliders (World.block: houses, stalls, trees, the wall) and by the player and the other townsfolk, sliding along what stops it. The body stays in the
# physics world (layer 4), so the player's and the monsters' own collisions with the townsfolk are as before.
func _walk(dt: float) -> void:
	var from := global_position
	var step := Vector3(velocity.x, 0.0, velocity.z) * dt
	var lx := from.x + step.x
	var lz := from.z + step.z
	var here_blocked := World.block_at(from.x, from.z)             # standing in a blocked cell (a spawn point): let it walk out
	if not here_blocked and World.block_at(lx, lz):
		if not World.block_at(lx, from.z):                         # slide along the obstacle
			lz = from.z
			velocity.z = 0.0
		elif not World.block_at(from.x, lz):
			lx = from.x
			velocity.x = 0.0
		else:
			lx = from.x
			lz = from.z
			velocity.x = 0.0
			velocity.z = 0.0
	if player != null and (lx != from.x or lz != from.z):          # never step into the player
		var pp: Vector3 = player.global_position
		var dn := Vector2(lx - pp.x, lz - pp.z).length()
		if dn < 0.75 and dn < Vector2(from.x - pp.x, from.z - pp.z).length():
			lx = from.x
			lz = from.z
			velocity.x = 0.0
			velocity.z = 0.0
	if lx != from.x or lz != from.z:                                # nor into another townsperson (their capsules are 0.3 m wide)
		for o in others:
			if o == self:
				continue
			var op: Vector3 = (o as Node3D).global_position
			var dn2 := Vector2(lx - op.x, lz - op.z).length()
			if dn2 < 0.6 and dn2 < Vector2(from.x - op.x, from.z - op.z).length():
				lx = from.x
				lz = from.z
				velocity.x = 0.0
				velocity.z = 0.0
				break
	if lx == from.x and lz == from.z and step.length() > 0.0005:
		stuck += dt
		if stuck > 1.5 and gait != "jog":                          # boxed in: go somewhere else
			stuck = 0.0
			target = _random_point()
	else:
		stuck = 0.0
	global_position = Vector3(lx, World.height(lx, lz), lz)

func _physics_process(dt: float) -> void:
	half_step = false
	if player != null:
		var d2 := global_position.distance_squared_to(player.global_position)
		if d2 > FAR * FAR:
			return                                  # each step of an NPC is a capsule sweep over the ground collider: about 0.2 ms
		if d2 > HALF * HALF and gait != "jog":
			half_dt += dt
			half_n += 1
			if half_n % 2 != 0:
				return
			dt = half_dt
			half_dt = 0.0
			half_step = true
		else:
			half_dt = 0.0
	var pos := global_position
	var want := Vector3.ZERO
	if gait == "jog":                               # laps of the plaza
		lap_a += dt * walk_speed / 12.5
		target = Vector3(cos(lap_a) * 12.5, 0, sin(lap_a) * 12.5)
		want = (target - pos)
		want.y = 0
		want = want.normalized() * walk_speed if want.length() > 0.05 else Vector3.ZERO
	elif wait > 0.0:
		wait -= dt
	else:
		var to := target - pos
		to.y = 0
		if to.length() < 0.6:
			wait = rng.randf_range(2.0, 7.0)
			target = _random_point()
		else:
			want = to.normalized() * walk_speed
	# keep clear of the fountain, other people and the player
	var push := Vector3.ZERO
	var fd := Vector2(pos.x, pos.z).length()
	if fd < 4.4:
		push += Vector3(pos.x, 0, pos.z).normalized() * (4.4 - fd) * 3.0
		if want.length() > 0.01:                    # walk round it, not into it
			var tang := Vector3(-pos.z, 0, pos.x).normalized()
			if tang.dot(want) < 0.0:
				tang = -tang
			want = want.lerp(tang * want.length(), 0.7)
	for o in others:
		if o == self:
			continue
		var d: Vector3 = pos - (o as Node3D).global_position
		d.y = 0
		var l := d.length()
		if l < 0.9 and l > 0.001:
			push += d / l * (0.9 - l) * 4.0
	if player:
		var dp: Vector3 = pos - player.global_position
		dp.y = 0
		var lp := dp.length()
		if lp < 1.1 and lp > 0.001:
			push += dp / lp * (1.1 - lp) * 6.0
	var v := want + push * 0.5                     # soft steering away; the capsules do the rest
	var h := Vector3(velocity.x, 0, velocity.z).lerp(v, 1.0 - exp(-dt * 6.0))
	velocity.x = h.x
	velocity.z = h.z
	velocity.y = 0.0
	_walk(dt)
	if global_position.y < -5.0:
		global_position = _random_point() + Vector3.UP
	if Vector2(velocity.x, velocity.z).length() > 0.2:
		yaw = atan2(-velocity.x, -velocity.z)
	land_clock += dt
