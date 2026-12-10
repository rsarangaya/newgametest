extends SceneTree
# Windowed: screenshots of the scenery from set viewpoints, with fps, draw calls and triangles for each.
# Run: godot --path godot -s res://tests/envshots.gd -- <out_dir>
var main: Node
var out := "user://env"
const VIEWS := [
	["town_south", Vector3(0, 0.5, 30), Vector3(0, 0, 0), -0.12],
	["town_square", Vector3(-8, 0.5, 8), Vector3(20, 0, -15), -0.05],
	["fields_east", Vector3(85, 0.5, 30), Vector3(140, 0, 60), -0.08],
	["toward_town", Vector3(-60, 0.5, 70), Vector3(0, 0, 0), -0.1],
	["spire_ruins", Vector3(15, 0.5, -10), Vector3(32, 0, -33), 0.05],
	["meadow", Vector3(-120, 0.5, -20), Vector3(-160, 0, -60), -0.1],
]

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

func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	main.hud_node.playing = true
	for v in VIEWS:
		p.global_position = v[1]
		p.velocity = Vector3.ZERO
		var d: Vector3 = v[2] - v[1]
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = v[3]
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
