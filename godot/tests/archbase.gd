extends SceneTree
# Shared by archertest and aerialtest (headless, real keys): the game, frozen dummy monsters, a game-time clock (hit-stop
# slows time, so nothing here waits on real seconds) and every arrow loosed.
const Dummy := preload("res://tests/dummymon.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
var fails := 0
var main: Node
var p
var base := Vector3.ZERO
var clock := 0.0                        # game seconds (the physics deltas added up)
var arrows: Array = []                  # per arrow: {node, t, mult, speed, pierce, crit_bonus, push}

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	physics_frame.connect(func(): clock += root.get_physics_process_delta_time())
	_run()

func _run() -> void:
	pass

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func done() -> void:
	print("RESULT: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

# wait until f() holds, at most `limit` game seconds
func until(f: Callable, limit := 8.0) -> bool:
	var t0 := clock
	while not f.call():
		if clock - t0 > limit:
			return false
		await physics_frame
	return true

func game_wait(t: float) -> void:
	var t0 := clock
	while clock - t0 < t:
		await physics_frame

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, hold := 3) -> void:
	key(k, true)
	await frames(hold)
	key(k, false)
	await frames(1)

func boot() -> void:
	await frames(40)
	Settings.defaults()
	Settings.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.05, World.BASE.y)
	main.child_entered_tree.connect(func(n: Node):
		if n.get("kind") != null and n.has_method("launch"):
			var t := clock
			(func():
				if is_instance_valid(n) and n.kind == "arrow":
					arrows.append({"node": n, "t": t, "mult": n.mult, "speed": n.speed, "pierce": n.pierce, "crit_bonus": n.crit_bonus, "push": n.push, "far": n.far_bonus})).call_deferred())

# a fresh character of `cls` standing at the base, facing north (-Z)
func ready_up(cls: String, lv := 10) -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	for n in ["left", "right", "fwd", "back", "jump", "attack"]:
		Input.action_release(n)
	p.stats.level = lv
	p.stats.base = {"STR": 12, "VIT": 10, "AGI": 10, "DEX": 12, "INT": 10, "MND": 8, "LUK": 6}
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.atk_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.1
	p.st = 0
	p.art_cd = {}
	p.atk_t = -1.0
	p.recover_t = 0.0
	p.combo_t = 0.0
	p.stop_left = 0.0
	p.slow_left = 0.0
	arrows.clear()
	await frames(30)

# a monster that stands still with a great pool of HP, no resistances and no defence (no AI, no physics)
func dummy(kind: String, at: Vector3, hp := 1.0e7) -> Node3D:
	var m: Node3D = Dummy.new()
	main.add_child(m)
	m.setup(kind, at, 11)
	m.player = p
	m.stats.base.VIT = 0
	m.stats.base.MND = 0
	m.stats.resist = {}
	m.stats.hp = hp
	m.state = "idle"
	m.set_physics_process(false)
	return m

func ahead(dist: float, up := 0.0) -> Vector3:
	var at := base + Vector3(0, 0, -dist)
	at.y = World.height(at.x, at.z) + up
	return at

# the crosshair and the body on a point
func aim_at(at: Vector3) -> void:
	for k in 4:
		var cam := root.get_viewport().get_camera_3d()
		var d: Vector3 = at - cam.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await frames(8)

func total(m: Node3D) -> float:
	var s := 0.0
	for g in m.got:
		s += float(g[0])
	return s
