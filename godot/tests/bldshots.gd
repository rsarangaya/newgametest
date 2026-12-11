extends SceneTree
# Windowed: the town's buildings seen from the street (same cameras before and after changes), with fps and draw calls.
# Run: godot --path godot -s res://tests/bldshots.gd -- <out_dir>
var main: Node
var out := "user://bld"
const VIEWS := [
	["guild", Vector3(7, 0.5, -9), Vector3(13.75, 0, -23.8), 0.02],
	["smithy", Vector3(10, 0.5, 4), Vector3(23.8, 0, 13.75), 0.02],
	["plaster", Vector3(-6, 0.5, 9), Vector3(-13.75, 0, 23.8), 0.02],
	["shop_inn", Vector3(-4, 0.5, -3), Vector3(-23.8, 0, -13.75), 0.02],
	["timber_close", Vector3(14, 0.5, 6), Vector3(23.8, 0, 13.75), 0.05],
	["road_house", Vector3(-55, 0.5, 2), Vector3(-62, 0, -12), 0.05],
	["cottage", Vector3(18, 0.5, 52), Vector3(9, 0, 52), 0.05],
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
	main.hud_node.visible = false
	for v in VIEWS:
		p.global_position = v[1]
		p.velocity = Vector3.ZERO
		var d: Vector3 = v[2] - v[1]
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = v[3]
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(v[0] + ".png"))
		print("%-12s draws %d  tris %dk" % [v[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()
