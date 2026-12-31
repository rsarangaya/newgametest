extends SceneTree
# Windowed: measures frame time at a fixed busy view, then switches parts off one at a time to see what costs the most.
const World := preload("res://scripts/world.gd")
var main: Node
var p
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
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
	p.global_position = Vector3(10, 3, 30)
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
