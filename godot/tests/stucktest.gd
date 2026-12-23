extends SceneTree
# Headless, real keys: nothing may strand the player. Backstab (the key) on the Cave slopes, against live, moving, dying and freed targets, a pack,
# no target, a wall, a bat and inside the cave; Backstab, a loot pickup and herb gathering cut short by a hit, a roll, moving and the bag.
# After each: feet on or above the floor, on the ground, holding forward walks, and the clip is a standing or walking one.
# Then the safety net (player.gd _unstick): it frees a wedged player and never fires on a jump, a fall or a climb.
# Run: godot --headless --path godot --fixed-fps 60 --quit-after 36000 -s res://tests/stucktest.gd
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const CALM := ["Idle", "Sword_Idle", "Walk", "Jog_Fwd", "Sprint"]
# where the old Backstab wedged the player (slopes round the Cave signpost)
const SPOTS := [Vector2(171.9, -33.0), Vector2(164.8, -31.9), Vector2(184.4, -46.4), Vector2(171.2, -31.1), Vector2(175.1, -19.9), Vector2(171.8, -34.1), Vector2(173.7, -42.0)]
var fails := 0
var trials := 0
var main: Node
var p
var mobs: Array = []
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func steps(n: int) -> void:
	for i in n:
		await physics_frame
		p.stats.hp = p.stats.max_hp()

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await steps(3)
	key(k, false)

func mk(kind: String, at: Vector3, yaw := 0.0) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, rng.randi())
	m.player = p
	m.yaw = yaw
	m.stats.base.VIT = 40
	m.stats.full()
	m.state = "wander"
	mobs.append(m)
	return m

func on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z), z)

func uphill(at: Vector2) -> Vector2:
	var g := Vector2(World.height(at.x + 1.0, at.y) - World.height(at.x - 1.0, at.y), World.height(at.x, at.y + 1.0) - World.height(at.x, at.y - 1.0))
	return g.normalized() if g.length() > 0.01 else Vector2(1, 0)

func face(at: Vector3) -> void:
	var d: Vector3 = at - p.global_position
	p.yaw = atan2(-d.x, -d.z)

func clear() -> void:
	p.lock_target = null
	p.atk_target = null
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	mobs.clear()

# fresh player at `at`, standing
func place(at: Vector3) -> void:
	clear()
	p.respawn()
	p.global_position = at + Vector3.UP * 0.1
	p.prev_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.art_cd.clear()
	p.hurt_stun = 0.0
	p.poise_t = 0.0
	await steps(20)

func floor_under() -> bool:
	var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP, p.global_position + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and p.global_position.y > hit.position.y - 0.15

# the four checks; the longest walk of four headings (some are walled in)
func verify(what: String) -> void:
	trials += 1
	await steps(75)
	clear()
	await steps(5)
	var under: bool = not floor_under()
	var state: int = p.st
	var best := 0.0
	var clip := ""
	for d in 4:
		p.yaw = float(d) * PI * 0.5
		var a: Vector3 = p.global_position
		key(KEY_W, true)
		await steps(30)
		var got := Vector2(p.global_position.x - a.x, p.global_position.z - a.z).length()
		if got > best:
			best = got
			clip = str(main.rig_node.ap.current_animation)
		key(KEY_W, false)
		await steps(8)
		if best > 1.0:
			break
	await steps(40)
	under = under or not floor_under()
	var rest := str(main.rig_node.ap.current_animation)
	var ok: bool = not under and state == p.GROUND and p.st == p.GROUND and best > 0.6 and CALM.has(clip) and CALM.has(rest)
	if not ok:
		print("      under %s st %d/%d walked %.2f clips %s/%s at %s (%.2f over the height field)" % [under, state, p.st, best, clip, rest, p.global_position, p.global_position.y - World.height(p.global_position.x, p.global_position.z)])
	check(ok, what)

# Backstab by its key against a goblin uphill that faces downhill (so "behind it" is further up the slope)
func stab(at: Vector2, mode: String, dist: float) -> void:
	await place(on_ground(at.x, at.y))
	var u := uphill(at)
	var c := at + u * dist
	var t: Node3D = null
	if mode != "none":
		t = mk("bat" if mode == "bat" else "goblin_scout", on_ground(c.x, c.y) + Vector3.UP * (1.5 if mode == "bat" else 0.1), atan2(-u.x, -u.y))
		if mode == "pack":
			for k in 3:
				var q := c + Vector2.from_angle(float(k) * TAU / 3.0 + 0.4) * 1.2
				mk("goblin_scout", on_ground(q.x, q.y) + Vector3.UP * 0.1)
		face(t.global_position)
		p.lock_target = t
	else:
		p.yaw = atan2(-u.x, -u.y)
	await steps(2)
	if mode == "moving":
		t.velocity = Vector3(u.y, 0, -u.x) * 4.0
		t.aggro = true
		t.state = "chase"
	await tap(KEY_1)
	check(float(p.art_cd.get("backstab", 0.0)) > 0.0, "the key casts Backstab (%s at %s)" % [mode, at])
	match mode:
		"die": t.take_hit(99999.0, false, p.global_position)
		"freed": t.queue_free()
		"hit": p.take_hit(5.0, false, p.global_position + Vector3(1, 0, 0))
		"roll":
			await steps(10)
			await tap(KEY_R)
		"bag":
			await tap(KEY_I)
			await steps(30)
			check(main.hud_node.bag_open, "the bag opens mid-Backstab")
			await tap(KEY_I)
	await verify("backstab %s at %s, %.0f m" % [mode, at, dist])

# a pickup or a herb taken with the interact key, then cut short
func interact(herb: bool, how: String) -> void:
	var s: Vector2 = load("res://scripts/farm.gd").SPOTS[0]
	var at := Vector2(171.9, -33.0)
	if herb:
		at = s + Vector2(0.9, 0.0)
	await place(on_ground(at.x, at.y))
	var farm: Node = p.loot.farm
	var had: int = p.inv.count_all("healing_herb")
	if herb:
		farm.left[0] = 0.0
		had = p.inv.count_all("healing_herb")
	else:
		p.inv = p.Inventory.new()
		p.loot.clear()
		p.loot.spawn("healing_herb", 1, on_ground(at.x + 2.0, at.y))
		had = 0
	await steps(5)
	await tap(KEY_E)
	match how:
		"move":
			key(KEY_W, true)
			await steps(20)
			key(KEY_W, false)
		"roll": await tap(KEY_R)
		"hit": p.take_hit(5.0, false, p.global_position + Vector3(1, 0, 0))
		"bag":
			await tap(KEY_I)
			await steps(30)
			await tap(KEY_I)
	check(p.inv.count_all("healing_herb") > had, "%s taken by the key (%s)" % ["herb" if herb else "loot", how])
	await verify("%s then %s" % ["herb" if herb else "loot", how])

func box(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	b.add_child(cs)
	main.add_child(b)
	b.global_position = at
	return b

func _run() -> void:
	await physics_frame
	p = main.player
	await steps(30)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	rng.seed = 11
	p.stats.set_class("thief")
	p.equip_class()

	# every failing spot, target alive near and far, then the other cases round them
	for s in SPOTS:
		await stab(s, "alive", 3.0)
		await stab(s, "alive", 7.0)
	var modes := ["moving", "die", "freed", "pack", "none", "bat", "hit", "roll", "bag"]
	for i in modes.size() * 3:
		var s: Vector2 = SPOTS[(i * 3) % SPOTS.size()] + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		await stab(s, modes[i % modes.size()], rng.randf_range(2.0, 6.0))

	# a wall in the way, with a target behind it and with none
	for i in 3:
		var s: Vector2 = SPOTS[i]
		var u := uphill(s)
		var w := s + u * 2.5
		var wall := box(on_ground(w.x, w.y) + Vector3.UP, Vector3(4.0, 4.0, 0.4))
		wall.rotation.y = atan2(u.x, u.y)
		await stab(s, "alive" if i < 2 else "none", 4.0)
		wall.queue_free()

	# in the cave
	main.level_node.set_cave_open(true)
	for c in [["alive", 200.0, -26.0, 3.0], ["none", 196.0, -26.0, 3.0], ["bat", 205.0, -24.0, 4.0], ["pack", 212.0, -30.0, 3.0], ["none", 213.0, -20.0, 3.0]]:
		await place(Vector3(c[1], World.CAVE_Y, c[2]))
		var t: Node3D = null
		if c[0] != "none":
			var at := Vector3(c[1] + c[3], World.CAVE_Y + (1.5 if c[0] == "bat" else 0.1), c[2])
			t = mk("bat" if c[0] == "bat" else "goblin_scout", at, -PI * 0.5)
			if c[0] == "pack":
				for k in 3:
					mk("goblin_scout", at + Vector3(0.0, 0.0, float(k) - 1.0))
			face(at)
			p.lock_target = t
		else:
			p.yaw = -PI * 0.5
		await steps(2)
		await tap(KEY_1)
		check(float(p.art_cd.get("backstab", 0.0)) > 0.0, "the key casts Backstab in the cave (%s)" % c[0])
		await verify("backstab in the cave, %s at %.0f, %.0f" % [c[0], c[1], c[2]])

	for how in ["move", "roll", "hit", "bag"]:
		await interact(false, how)
		await interact(true, how)

	# the net: wedged 0.6 m under a slope by hand
	var n0: int = p.unstuck_n
	check(n0 == 0, "the safety net never fired in the trials above (%d)" % n0)
	for s in [SPOTS[0], SPOTS[4], SPOTS[6]]:
		await place(on_ground(s.x, s.y))
		p.global_position = on_ground(s.x, s.y) - Vector3.UP * 0.6
		p.prev_pos = p.global_position
		p.st = p.AIR
		await steps(130)
		check(p.st == p.GROUND and floor_under(), "wedged under the slope at %s: free within about 2 s" % s)
		await verify("walks after being freed at %s" % s)

	# and it stays out of the way of jumps, falls and climbs
	n0 = p.unstuck_n
	var flat := Vector2(World.BASE.x, World.BASE.y)
	await place(on_ground(flat.x, flat.y))
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await steps(40)
	key(KEY_SPACE, true)
	await steps(90)
	key(KEY_SPACE, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await place(on_ground(flat.x, flat.y))
	await tap(KEY_SPACE)                                   # straight up: the apex is the slowest the air gets
	await steps(70)
	await place(on_ground(flat.x, flat.y))
	p.global_position.y += 9.0
	await steps(150)
	check(p.st == p.GROUND, "landed from 9 m")
	await place(on_ground(flat.x, flat.y))
	var wall := box(on_ground(flat.x, flat.y - 3.0) + Vector3.UP * 4.0, Vector3(8.0, 10.0, 1.0))
	p.yaw = 0.0
	var climbed := false
	key(KEY_W, true)
	await steps(10)
	key(KEY_SPACE, true)
	for i in 150:
		await steps(1)
		climbed = climbed or p.st == p.CLIMB
	key(KEY_SPACE, false)
	key(KEY_W, false)
	wall.queue_free()
	await steps(90)
	check(climbed, "climbed the wall")
	check(p.unstuck_n == n0, "no rescue in a long jump, a standing jump, a high fall or a climb (%d)" % (p.unstuck_n - n0))

	print("trials %d, failures: %d" % [trials, fails])
	quit()
