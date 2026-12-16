extends SceneTree
# Windowed: frame rate and draw calls in the town square (the spawn point, facing the plaza). Runs on the game before the bag existed too (it
# only uses the loot node and the bag window when they are there): window closed; 10 pickups on screen; the window open.
# Run: godot --path godot -s res://tests/bagperf.gd -- <dir>
var main: Node
var p
var hud

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)       # so the frame rate is the real cost, not the monitor's 60
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func measure(label: String) -> void:
	await wait(1.5)
	var n := 0
	var fsum := 0.0
	var dsum := 0.0
	var t_end := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < t_end:
		await process_frame
		fsum += Engine.get_frames_per_second()
		dsum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		n += 1
	print("PERF %s: %.1f fps, %.0f draw calls (average of %d frames)" % [label, fsum / n, dsum / n, n])

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	hud.playing = true
	hud.hint_t = 0.0
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")
	p.global_position = p.spawn + Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	await measure("square, window closed")
	var loot = null
	for c in main.get_children():
		if c.has_method("drop") and c.has_method("spawn"):
			loot = c
	if loot != null:
		var ids := ["slime_jelly", "wolf_pelt", "goblin_ear", "stone_small", "potion_hp", "bat_wing", "old_bone", "stone_large", "jerky", "yeti_fur"]
		for i in 10:
			var at: Vector3 = p.global_position + Vector3(-3.0 + (i % 5) * 1.5, 0, -4.0 - (i / 5) * 2.0)
			loot.spawn(ids[i], 1, at)
		await wait(0.5)
		var vis := 0
		var cam: Camera3D = root.get_viewport().get_camera_3d()
		for pk in loot.pickups:
			if not cam.is_position_behind(pk.node.global_position):
				vis += 1
		print("pickups on screen: %d" % vis)
		await measure("square, 10 pickups")
		loot.clear()
		hud.toggle_bag()
		await measure("square, bag window open")
		hud.toggle_bag()
	quit()
