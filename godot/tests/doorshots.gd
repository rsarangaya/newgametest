extends SceneTree
# Windowed: each enterable room seen from inside, looking at the exit door.
# Run: godot --path godot -s res://tests/doorshots.gd -- <dir>
var out := "user://doors"
var main: Node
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
	var I = main.interior_node
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	for id in ["guild", "shop", "inn", "smithy"]:
		I.enter(id)
		await create_timer(1.2).timeout
		main.hud_node.visible = false
		var r: Dictionary = I.rooms[id]
		var hd: float = r.b.room.z * 0.5
		cam.make_current()
		cam.look_at_from_position(r.node.to_global(Vector3(1.8, 1.6, -hd + 4.2)), r.node.to_global(Vector3(0, 1.2, -hd)))
		await create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(id + "_door.png"))
		I.leave()
		await create_timer(1.2).timeout
	quit()
