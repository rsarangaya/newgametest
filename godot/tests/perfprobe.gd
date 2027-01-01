extends SceneTree
# Windowed: measures frame time at a fixed busy view, then switches parts off one at a time to see what costs the most.
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const CampSpot := preload("res://tests/campspot.gd")
var main: Node
var p
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.defaults()
	Settings.quality = 0 if OS.get_cmdline_user_args().has("low") else 1        # "low" as a user arg for the Low pass
	Settings.quality_chosen = true
	Settings.save_file()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func measure(label: String) -> void:
	await create_timer(1.0).timeout
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var proc := 0.0
	var phys := 0.0
	while Time.get_ticks_usec() - t0 < 2000000:
		await process_frame
		frames += 1
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	print("%-26s %5.1f ms/frame (%4.1f fps)   process %5.1f ms  physics %5.1f ms  draws %d" % [label, ms, 1000.0 / ms,
			proc / frames * 1000.0, phys / frames * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

# what the monsters cost here, a part at a time (MX.2 stage B)
func breakdown(label: String) -> void:
	await create_timer(1.0).timeout                       # the camera turns a frame later
	var ms := get_nodes_in_group("monsters")
	var cam := root.get_camera_3d()
	var awake := ms.filter(func(m): return m.global_position.distance_to(p.global_position) <= m.sleep_far)
	print("%s: %d monsters alive, %d awake, %d in view" % [label, ms.size(), awake.size(), CampSpot.in_view(main).size()])
	await measure(label)
	for m in ms:
		m.set_physics_process(false)
	await measure("  - monster physics")
	for m in ms:
		m.set_physics_process(true)
	var aps: Array = []
	for m in ms:
		m.set_process(false)
		if m.ap:
			aps.append([m.ap, m.ap.process_mode])
			m.ap.process_mode = Node.PROCESS_MODE_DISABLED
	await measure("  - monster animation")
	for m in ms:
		m.set_process(m.ap != null)
	for a in aps:
		a[0].process_mode = a[1]
	for m in ms:
		m.visible = false
	await measure("  - monsters drawn")
	for m in ms:
		m.visible = true
	await process_frame
	var t := Time.get_ticks_usec()
	var shown := 0
	for m in ms:
		if m.bar.visible or (m.name_lbl != null and m.name_lbl.visible):
			shown += 1
		m._keep_off_player(cam)
	print("  plates and bars: %d shown, %.2f ms a physics step" % [shown, (Time.get_ticks_usec() - t) / 1000.0])

func _set_vis(nodes: Array, v: bool) -> void:
	for n in nodes:
		n.visible = v

func _run() -> void:
	await create_timer(3.0).timeout
	p = main.player
	p.global_position = Vector3(10, 3, 30)
	p.yaw = 0.0
	p.pitch = -0.1
	await measure("everything")
	for s in [["south", Vector2(120, 340)], ["east", Vector2(450, 60)], ["northeast", Vector2(430, -300)]]:          # the new land (MX.1)
		var at: Vector2 = s[1]
		p.global_position = Vector3(at.x, World.height(at.x, at.y) + 0.3, at.y)
		await measure(s[0])
	p.global_position = Vector3(0.0, World.height(0.0, 13.0) + 0.3, 13.0)      # town, real camps and the stress spot, measured in one run
	p.yaw = 0.0
	p.pitch = -0.1
	await create_timer(2.0).timeout
	await breakdown("town, same run")
	CampSpot.stand(main, CampSpot.REAL_AT, CampSpot.REAL_YAW)                        # the new camps as they are: nothing added
	await create_timer(4.0).timeout
	CampSpot.stand(main, CampSpot.REAL_AT, CampSpot.REAL_YAW)
	await breakdown("real camps")
	CampSpot.stand(main)                                              # 30 and more monsters in view, the giant among them
	await create_timer(3.0).timeout
	var extra := CampSpot.top_up(main)
	await create_timer(2.0).timeout
	CampSpot.stand(main)
	await breakdown("stress")
	for m in extra:
		m.queue_free()
	p.global_position = Vector3(10, 3, 30)
	p.yaw = 0.0
	p.pitch = -0.1
	await create_timer(3.0).timeout                                 # the zone camps behind are dropped by now
	var ms0 := get_nodes_in_group("monsters")
	for n in ms0:
		if n.ap:
			n.ap.active = false
	await measure("monster anims off")
	for n in ms0:
		if n.ap:
			n.ap.active = true
		n.set_physics_process(false)
	await measure("monster physics off")
	for n in ms0:
		n.set_physics_process(true)
	Engine.max_physics_steps_per_frame = 1
	await measure("1 physics step/frame")
	Engine.max_physics_steps_per_frame = 8
	if OS.get_cmdline_user_args().has("quick"):
		quit()
		return
	var water := []
	var outl := []
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is PlaneMesh:
			water.append(mi)
		elif mi.cast_shadow == 0 and mi.get_parent() == main.get_child(0):
			outl.append(mi)
	_set_vis(water, false)
	await measure("- water")
	var lights := main.find_children("*", "DirectionalLight3D", true, false)
	for l in lights:
		l.shadow_enabled = false
	await measure("- water - shadows")
	var post := []
	for c in main.find_children("*", "ColorRect", true, false):
		if c.material is ShaderMaterial:
			post.append(c)
	_set_vis(post, false)
	await measure("- post pass (%d)" % post.size())
	var npcs := []
	var mons := get_nodes_in_group("monsters")
	for n in main.find_children("*", "CharacterBody3D", true, false):
		if n.get_script() and str(n.get_script().resource_path).contains("npc"):
			npcs.append(n)
	_set_vis(npcs, false)
	for n in npcs:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await measure("- npcs (%d)" % npcs.size())
	for n in mons:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await measure("monsters frozen")
	for k in ["slime", "wolf", "goblin", "skeleton", "bat", "yeti"]:
		for n in mons:
			if n.kind == k:
				n.visible = false
		await measure("- %s" % k)
	_set_vis(mons, false)
	await measure("- monsters (%d)" % mons.size())
	_set_vis(outl, false)
	await measure("- level outlines (%d)" % outl.size())
	quit()
