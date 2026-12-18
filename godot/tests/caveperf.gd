extends SceneTree
# Windowed: frame time and draw calls in the town and at the cave mouth (cave shut; open, with its monsters). Works on older trees too (the cave
# calls are guarded), so a base copy can be measured with the same script. Run: godot --path godot --quit-after 3000 -s res://tests/caveperf.gd
var main: Node
var p

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func measure(label: String) -> void:
	await create_timer(1.5).timeout
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var draws := 0.0
	var prims := 0.0
	while Time.get_ticks_usec() - t0 < 3000000:
		await process_frame
		frames += 1
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	print("%-34s %5.2f ms/frame  draws %5.0f  primitives %7.0f" % [label, ms, draws / frames, prims / frames])

func put(pos: Vector3, look: Vector3, pitch := -0.1) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await create_timer(1.0).timeout

func _run() -> void:
	await create_timer(5.0).timeout
	p = main.player
	main.hud_node.playing = true
	var c := Vector2(187, -26)
	var y := 5.0
	for m in get_nodes_in_group("monsters"):
		if m.kind == "skeleton":
			m.set_physics_process(false)
	await put(Vector3(10, 0.5, 30), Vector3(10, 3, 0))
	await measure("town square")
	await put(Vector3(c.x - 9.0, y, c.y), Vector3(c.x, y + 2.0, c.y), -0.12)
	await measure("cave mouth, shut")
	if main.level_node.has_method("set_cave_open"):
		p.guild = {"name": "T", "rank": "F", "points": 25}
		for id in ["herbs", "slime_farm", "delivery"]:
			p.quests.done[id] = 1
		load("res://scripts/quests.gd").accept(p, "cave_rats")
		await create_timer(1.0).timeout
		await put(Vector3(c.x - 9.0, y, c.y), Vector3(c.x, y + 2.0, c.y), -0.12)
		await measure("cave mouth, open")
		await put(Vector3(c.x + 9.0, y, c.y), Vector3(c.x + 20.0, y + 1.0, c.y), -0.05)
		await measure("inside the chamber (rats, bats)")
	quit()
