extends SceneTree
# Windowed: screenshots of the scenery from set viewpoints, with fps, draw calls and triangles for each.
# Views: [name, position, look-at, pitch] stand the player on the ground there (y is the ground height); a "cam" view floats a camera instead
# (position y is the height above sea level).
# Run: godot --path godot -s res://tests/envshots.gd -- <out_dir>
const World := preload("res://scripts/world.gd")
var main: Node
var out := "user://env"
var a_names: Array = []                                           # view names to run (all when empty), after the out dir
const VIEWS := [
	["overview", Vector3(0, 230, 190), Vector3(0, 0, 10), "cam"],
	["town_top", Vector3(0, 100, 75), Vector3(0, 0, 5), "cam"],
	["gate", Vector3(0, 0, 68), Vector3(0, 4, 55), 0.0],
	["out_gate", Vector3(0, 0, 42), Vector3(0, 3, 70), -0.05],
	["square", Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	["main_street", Vector3(-2, 0, 50), Vector3(0, 1, 18), -0.04],
	["church", Vector3(16, 0, -14), Vector3(32, 5, -42), 0.05],
	["farms", Vector3(8, 0, 96), Vector3(34, 1, 140), -0.05],
	["bridge", Vector3(0, 0, 100), Vector3(0, 0, 70), -0.1],
	["ruins", Vector3(150, 0, -26), Vector3(158, 12, -60), 0.05],
	["ruins_top", Vector3(158, 0, -52), Vector3(158, 20, -90), 0.05],
	["forest_edge", Vector3(0, 0, -108), Vector3(0, 4, -134), -0.02],
	["cave", Vector3(168, 0, -26), Vector3(187, 3, -26), 0.0],
	["coast", Vector3(-148, 0, 71), Vector3(-190, 0, 76), -0.05],
	["meadow", Vector3(-70, 0, 20), Vector3(-110, 0, -20), -0.08],
]

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	for i in range(1, a.size()):
		a_names.append(a[i])
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	main.hud_node.playing = true
	var cam := Camera3D.new()
	cam.far = 4000.0
	root.add_child(cam)
	var only: Array = a_names
	for v in VIEWS:
		if not only.is_empty() and not (v[0] in only):
			continue
		p.stats.full()                                           # the camps' monsters are about: stay alive for the picture
		var pos: Vector3 = v[1]
		if str(v[3]) == "cam":
			cam.global_position = pos
			cam.look_at(v[2])
			cam.make_current()
			p.global_position = Vector3(0, 0.2, 12)                  # the player waits at the spawn, out of the picture
		else:
			var d: Vector3 = v[2] - pos
			p.global_position = Vector3(pos.x, World.height(pos.x, pos.z) + 0.3, pos.z)
			p.velocity = Vector3.ZERO
			p.yaw = atan2(-d.x, -d.z)
			p.pitch = v[3]
			for c in main.cam_node.find_children("*", "Camera3D", true, false):
				(c as Camera3D).make_current()
		await create_timer(2.0).timeout
		var t0 := Time.get_ticks_usec()
		var frames := 0
		while Time.get_ticks_usec() - t0 < 1000000:
			await process_frame
			frames += 1
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(v[0] + ".png"))
		print("%-12s fps %3d  draws %d  tris %dk" % [v[0], frames, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()
