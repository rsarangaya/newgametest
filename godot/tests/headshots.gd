extends SceneTree
# Windowed: the player walking and running toward the camera (front view of the head), and a head-direction probe.
var main: Node
var out := "user://heads"
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()
func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	var sk: Skeleton3D = main.rig_node.skel
	var h := sk.find_bone("Head")
	var hips := sk.find_bone("Hips")
	var hb: Basis = (sk.global_transform * sk.get_bone_global_pose(h)).basis
	var bb: Basis = (sk.global_transform * sk.get_bone_global_pose(hips)).basis
	print("%-10s head z %s  hips z %s  head y %s" % [n, hb.z.normalized().snapped(Vector3.ONE * 0.01), bb.z.normalized().snapped(Vector3.ONE * 0.01), hb.y.normalized().snapped(Vector3.ONE * 0.01)])
func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	main.hud_node.playing = true
	main.hud_node.help_t = 0.0
	main.cam_node.close = 1.1
	p.global_position = Vector3(-6, 0.5, 40)
	p.yaw = 0.0
	await create_timer(1.0).timeout
	await shot("idle_back")
	key(KEY_S, true)
	await create_timer(0.5).timeout
	await shot("walk_front")
	key(KEY_SHIFT, true)
	await create_timer(0.7).timeout
	await shot("sprint_front")
	key(KEY_SHIFT, false)
	key(KEY_S, false)
	await create_timer(1.0).timeout
	await shot("idle_after")
	quit()
