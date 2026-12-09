extends SceneTree
# Windowed play test: a scripted player sends real key and mouse events (Input.parse_input_event, the same path as a person),
# visits every monster camp, fights, blocks, dodges, dies, opens the status window, then measures frame rate in the plaza.
# Screenshots go to the folder given after `--`; a log of fps/draw calls per phase is printed.
# Run: godot --path godot -s res://tests/playtest.gd -- <out_dir>   (not headless; never grabs the real mouse)
var main: Node
var p
var out := "user://shots"
var phase := "load"
var fps_log := {}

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

func _process(_dt: float) -> bool:
	if phase != "load":
		if not fps_log.has(phase):
			fps_log[phase] = []
		fps_log[phase].append([Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	return false

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await create_timer(0.08).timeout
	key(k, false)

func hold(k: Key, t: float) -> void:
	key(k, true)
	await create_timer(t).timeout
	key(k, false)

func mouse(btn: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = btn
	e.pressed = down
	e.position = Vector2(640, 360)
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if (down and btn == MOUSE_BUTTON_LEFT) else 0
	Input.parse_input_event(e)

func click() -> void:
	mouse(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.07).timeout
	mouse(MOUSE_BUTTON_LEFT, false)

func drag(dx: float) -> void:                     # left-drag look, like a person without pointer lock
	mouse(MOUSE_BUTTON_LEFT, true)
	for i in 10:
		var m := InputEventMouseMotion.new()
		m.relative = Vector2(dx / 10.0, 0)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)
		await process_frame
	await create_timer(0.35).timeout          # long press: not a click
	mouse(MOUSE_BUTTON_LEFT, false)

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name, "  hp %d/%d  lv %d  money %d  lock %s" % [p.stats.hp, p.stats.max_hp(), p.stats.level, p.money,
			p.lock_target.kind if p.lock_target and is_instance_valid(p.lock_target) else "-"])

func go(at: Vector3, face: Vector3) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	var d := face - at
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = -0.15
	p.lock_target = null
	await create_timer(1.2).timeout

func wait(t: float) -> void:
	await create_timer(t).timeout

# lock on and fight whatever is locked for `t` seconds: walk in, click attacks in range
func fight(t: float, shots := []) -> void:
	var end := Time.get_ticks_msec() + int(t * 1000)
	var n := 0
	while Time.get_ticks_msec() < end:
		if p.lock_target == null or not is_instance_valid(p.lock_target):
			await tap(KEY_Q)
		var lt = p.lock_target
		if lt and is_instance_valid(lt) and lt.global_position.distance_to(p.global_position) > 1.9:
			key(KEY_W, true)
			await wait(0.15)
		else:
			key(KEY_W, false)
			await click()
			n += 1
			if shots.size() > 0 and n == shots[0][0]:
				await wait(shots[0][2])
				await shot(shots[0][1])
				shots.pop_front()
			await wait(0.25)
	key(KEY_W, false)

func _run() -> void:
	await wait(4.0)
	p = main.player
	# 1. slimes: walk, look around with a drag, lock on, combo
	phase = "slimes"
	await go(Vector3(70, 2, -56), Vector3(70, 0, -70))
	await click()                                  # the first click starts play (not an attack)
	await shot("01_start")
	key(KEY_W, true)
	await wait(0.8)
	await shot("02_walk")
	key(KEY_SHIFT, true)
	await wait(0.9)
	await shot("03_sprint")
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await drag(220.0)
	await shot("04_drag_look")
	await drag(-220.0)
	await fight(9.0, [[1, "05_swing1", 0.12], [3, "06_swing3", 0.2], [6, "07_hit_numbers", 0.3]])
	await shot("08_after_slimes")
	# 2. wolves: let them come, block, dodge, fight
	phase = "wolves"
	await go(Vector3(-110, 3, -82), Vector3(-110, 0, -95))
	await tap(KEY_Q)
	await wait(1.5)
	await shot("09_wolves")
	mouse(MOUSE_BUTTON_RIGHT, true)
	await wait(1.2)
	await shot("10_block")
	mouse(MOUSE_BUTTON_RIGHT, false)
	key(KEY_A, true)
	await tap(KEY_R)
	await wait(0.2)
	await shot("11_roll")
	key(KEY_A, false)
	await fight(8.0, [[2, "12_wolf_fight", 0.2]])
	# 3. the other kinds, for facing and scale
	phase = "goblins"
	await go(Vector3(110, 3, 72), Vector3(110, 0, 60))
	await wait(1.5)
	await shot("13_goblins")
	await fight(5.0)
	phase = "skeletons"
	await go(Vector3(-30, 3, -128), Vector3(-30, 0, -140))
	await wait(1.5)
	await shot("14_skeletons")
	await fight(5.0)
	phase = "bats"
	await go(Vector3(85, 3, -14), Vector3(85, 0, -25))
	await wait(1.5)
	await shot("15_bats")
	await fight(5.0)
	phase = "yeti"
	await go(Vector3(0, 3, 136), Vector3(0, 0, 150))
	await wait(2.0)
	await shot("16_yeti")
	p.stats.hp = 3.0
	var tries := 0
	while p.is_alive() and tries < 60:
		await wait(0.2)
		tries += 1
		if tries % 5 == 0:
			key(KEY_W, true)
	key(KEY_W, false)
	await wait(1.0)
	await shot("17_dead")
	await wait(3.0)
	await shot("18_respawned")
	# 4. status window
	phase = "status"
	await tap(KEY_TAB)
	await wait(0.3)
	await shot("19_status")
	await tap(KEY_TAB)
	# 5. performance: the plaza with the NPCs, then a wide view
	phase = "perf_plaza"
	await go(Vector3(0, 3, 22), Vector3(0, 0, 0))
	await wait(4.0)
	await shot("20_plaza")
	phase = "perf_wide"
	await go(Vector3(40, 30, 60), Vector3(0, 0, -40))
	await wait(4.0)
	await shot("21_wide")
	phase = "done"
	for ph in fps_log:
		var l: Array = fps_log[ph]
		var lo := 1e9
		var sum := 0.0
		var dc := 0.0
		var pr := 0.0
		for r in l:
			lo = minf(lo, r[0])
			sum += r[0]
			dc = maxf(dc, r[1])
			pr = maxf(pr, r[2])
		print("%-11s fps avg %.0f min %.0f   draw calls max %d   triangles max %dk" % [ph, sum / l.size(), lo, dc, pr / 1000.0])
	quit()
