extends SceneTree
# Windowed: frame time and draw calls in the town square, at the den's gate and inside the den, with the den empty (scouts not done) and filled (scouts done,
# 5 goblins and the chief), and with the examiner following. Works on a tree without the den (the same places, empty ground), so a base copy can be
# measured with the same script. Run: godot --path godot --quit-after 3000 -s res://tests/denperf.gd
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
	var Q = load("res://scripts/quests.gd")
	var W = load("res://scripts/world.gd")
	var den := Vector2(118, -104)
	var gd := Vector2(0.675, 0.738)
	for m in get_nodes_in_group("monsters"):
		if m.kind == "skeleton":
			m.set_physics_process(false)
	await put(Vector3(10, 0.5, 30), Vector3(10, 3, 0))
	await measure("town square")
	var y: float = W.height(den.x + gd.x * 20.0, den.y + gd.y * 20.0)
	await put(Vector3(den.x + gd.x * 20.0, y, den.y + gd.y * 20.0), Vector3(den.x, y + 1.5, den.y), -0.08)
	await measure("den gate, scouts not done")
	var yi: float = W.height(den.x + gd.x * 6.0, den.y + gd.y * 6.0)
	await put(Vector3(den.x + gd.x * 6.0, yi, den.y + gd.y * 6.0), Vector3(den.x - gd.x * 6.0, yi + 1.2, den.y - gd.y * 6.0), -0.08)
	await measure("inside the den, empty")
	if main.has_method("_sync_den"):
		p.guild = {"name": "T", "rank": "F", "points": 100}
		for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts"]:
			p.quests.done[id] = 1
		p.quest_rev += 1
		await create_timer(1.0).timeout
		await put(Vector3(den.x + gd.x * 6.0, yi, den.y + gd.y * 6.0), Vector3(den.x - gd.x * 6.0, yi + 1.2, den.y - gd.y * 6.0), -0.08)
		for m in get_nodes_in_group("monsters"):
			if m.kind == "den_goblin" or m.kind == "goblin_chief":
				m.set_physics_process(false)
		await measure("inside the den, goblins + chief")
		Q.accept(p, "exam_e")
		Q.on_talk(p, "examiner")
		await create_timer(4.0).timeout
		await measure("... and the examiner")
		await put(Vector3(den.x + gd.x * 20.0, y, den.y + gd.y * 20.0), Vector3(den.x, y + 1.5, den.y), -0.08)
		await measure("den gate, filled, examiner")
	quit()
