extends SceneTree
# Windowed: each spell shot at a dummy target from a side camera: cast build-up, mid-flight, impact, ~1.5 s after; the crosshair over
# grass and sky; fps with several effects alive. Run: godot --path godot -s res://tests/spellshots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://spells"
var main: Node
var p
var cam: Camera3D
var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
var side: Camera3D
var game_cam: Camera3D

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func spawn(kind: String, at: Vector3) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = 300
	m.stats.full()
	m.state = "idle"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func ready_up(cls: String) -> void:
	await clear()
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = 0.0
	p.art_cd.clear()
	await wait(0.4)

# camera pitch/yaw so the screen centre is on `pt`
func look(pt: Vector3) -> void:
	for i in 4:
		var c := root.get_viewport().get_camera_3d()
		var d: Vector3 = pt - c.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await wait(0.1)

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.05)

# one spell: [name, class, key, times to shoot]
func spell(nm: String, cls: String, key: Key, times: Array, cam_off := Vector3(7.0, 2.0, -5.0), look_off := Vector3(0, 1.2, -5.0), fov := 70.0, dist := 10.0) -> void:
	await ready_up(cls)
	var tgt := spawn("goblin", base + Vector3(0, 0, -dist))
	tgt.set_physics_process(false)                          # stands still, does not fight back
	p.lock_target = tgt                                     # the shot goes to the dummy whatever the camera does
	p.combat_t = 6.0
	p.barrier_hp = 0.0
	side.fov = fov
	side.global_position = base + cam_off                   # a side camera looking along the line of fire
	side.look_at(base + look_off, Vector3.UP)
	side.make_current()
	await wait(0.3)
	await tap(key)
	var t0 := 0.05
	for i in times.size():
		await wait(times[i] - t0)
		t0 = times[i]
		await shot("%s_%d" % [nm, i + 1])
	print("shot ", nm)

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	game_cam = root.get_viewport().get_camera_3d()
	side = Camera3D.new()
	side.fov = 60.0
	main.add_child(side)
	# build-up, mid-flight, impact, 1.5 s after
	await spell("fire", "mage", KEY_1, [0.12, 0.38, 0.62, 2.0])
	await spell("ice", "mage", KEY_2, [0.12, 0.38, 0.62, 2.0])
	await spell("thunder", "mage", KEY_3, [0.15, 0.3, 0.4, 1.9], Vector3(15.0, 4.0, -5.0), Vector3(0, 5.5, -5.0), 60.0, 5.0)
	await spell("holy", "acolyte", KEY_3, [0.12, 0.35, 0.5, 2.0])
	await spell("ki", "monk", KEY_5, [0.1, 0.35, 0.6, 1.8])
	await spell("charged", "archer", KEY_1, [0.35, 0.6, 0.78, 2.2], Vector3(7.0, 2.0, -6.0), Vector3(0, 1.2, -6.0), 75.0, 12.0)
	# close-ups of the bolts in flight: launched slowly past a close camera
	await ready_up("mage")
	for kind in ["fire", "ice", "ki", "arrow", "charged"]:
		var pr: Node3D = load("res://scripts/projectile.gd").new()
		main.add_child(pr)
		pr.caster = p
		pr.kind = "arrow" if kind == "charged" else kind
		pr.pierce = kind == "charged"
		pr.speed = 55.0 if kind == "charged" else 22.0
		pr.life = 5.0
		pr.launch(base + Vector3(0, 1.4, -3.0), Vector3.FORWARD)
		pr.vel = Vector3.FORWARD * 3.0
		await wait(0.5)
		side.fov = 55.0
		side.global_position = pr.global_position + Vector3(2.2, 0.25, 0.5)
		side.look_at(pr.global_position + Vector3(0, 0, 0.25 if kind != "charged" else 1.2), Vector3.UP)
		side.make_current()
		await wait(0.25)
		await shot("flight_" + kind)
		if kind == "fire":                                  # the fireball from three sides, and at gameplay distance
			var o: Vector3 = pr.global_position
			for v in [["side", Vector3(4.2, 0.3, 1.8), Vector3(0, 0, 1.6)], ["back34", Vector3(2.6, 1.1, 5.0), Vector3(0, 0, 0.5)],
					["front", Vector3(1.9, 0.5, -4.0), Vector3(0, 0, 0.6)], ["far", Vector3(1.5, 1.7, 8.5), Vector3(0, 0, -1.0)]]:
				side.fov = 55.0 if v[0] != "far" else 60.0
				side.global_position = o + v[1]
				side.look_at(o + v[2], Vector3.UP)
				await wait(0.12)
				await shot("fireball_" + v[0])
		if kind == "arrow":                                 # a close-up of the arrow: the head must lead
			side.fov = 40.0
			side.global_position = pr.global_position + Vector3(1.1, 0.15, 0.4)
			side.look_at(pr.global_position + Vector3(0, 0, 0.25), Vector3.UP)
			await wait(0.1)
			await shot("arrow_close")
		pr.queue_free()
	# close-ups of the impacts: 0.1 s, 0.4 s and 1.2 s after
	var SFX = load("res://scripts/spellfx.gd")
	for kind in ["fire", "ice", "thunder", "smite", "ki"]:
		var at := base + Vector3(0, 1.0, -4.0)
		side.fov = 60.0
		side.global_position = at + Vector3(3.2, 0.6, 1.5)
		side.look_at(at, Vector3.UP)
		side.make_current()
		await wait(0.2)
		match kind:
			"ice":
				SFX.ice_impact(main, at, p)
			"fire":
				SFX.fire_impact(main, at, p)
			"thunder":
				SFX.strike(main, at + Vector3.DOWN * 0.7, p)
			"smite":
				SFX.smite(main, at + Vector3.DOWN * 0.7, p)
			"ki":
				SFX.ki_impact(main, at)
		await wait(0.1)
		await shot("impact_%s_1" % kind)
		await wait(0.3)
		await shot("impact_%s_2" % kind)
		await wait(0.8)
		await shot("impact_%s_3" % kind)
		await wait(1.0)
	# crosshair over grass and sky
	game_cam.make_current()
	await ready_up("mage")
	p.combat_t = 8.0
	await look(base + Vector3(0, 0, -12))
	await wait(0.3)
	await shot("cross_grass")
	p.pitch = 0.45
	await wait(0.3)
	p.combat_t = 8.0
	await shot("cross_sky")
	# fps with 3 Fire Bolts and a Thunder alive
	await ready_up("mage")
	var g := spawn("goblin", base + Vector3(0, 0, -8.0))
	await look(g.global_position + Vector3.UP * 0.7)
	var idle: int = await _fps(1.0)
	for i in 3:
		p.art_cd.clear()
		p.stats.full()
		await tap(KEY_1)
		await wait(0.12)
	p.art_cd.clear()
	await tap(KEY_3)
	await wait(0.25)
	var mid: int = await _fps(0.5)
	print("fps idle %d, mid-effect %d, draws %d" % [idle, mid, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	quit()

func _fps(sec: float) -> int:
	var t0 := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - t0 < int(sec * 1000000.0):
		await process_frame
		frames += 1
	return int(frames / sec)
