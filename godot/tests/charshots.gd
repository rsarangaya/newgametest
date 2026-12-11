extends SceneTree
# Windowed: close-up screenshots of the player (idle, walk, sprint; front and side) and of NPCs, to check deformation and motion.
# Run: godot --path godot -s res://tests/charshots.gd -- <out_dir>
var main: Node
var out := "user://chars"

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

func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	main.cam_node.close = 1.1
	p.global_position = Vector3(-6, 0.5, 40)
	p.yaw = 0.0
	p.pitch = -0.05
	main.rig_node.started = true
	await create_timer(1.0).timeout
	for rot in [0.0, 90.0]:
		main.rig_node.face = p.yaw + PI + deg_to_rad(rot)
		await create_timer(1.2).timeout
		await shot("idle_%d" % rot)
	# walk and sprint seen from the side: the camera looks along +x while the player runs along -z... turn the camera 90°
	p.yaw = -PI * 0.5
	key(KEY_A, true)                    # strafe left = moves along -z relative to this camera: a side view of the stride
	for i in 4:
		await create_timer(0.17).timeout
		await shot("walk_side_%d" % i)
	key(KEY_SHIFT, true)
	await create_timer(0.8).timeout
	for i in 3:
		await create_timer(0.12).timeout
		await shot("sprint_side_%d" % i)
	key(KEY_SHIFT, false)
	key(KEY_A, false)
	await create_timer(0.6).timeout
	key(KEY_W, true)
	await create_timer(0.8).timeout
	await shot("run_back")
	key(KEY_SHIFT, true)
	await create_timer(0.7).timeout
	key(KEY_C, true)
	await create_timer(0.25).timeout
	await shot("slide")
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await create_timer(0.8).timeout
	key(KEY_F, true)
	await create_timer(0.2).timeout
	await shot("attack")
	key(KEY_F, false)
	# climb the tall block of the climbing wall (x = -24), seen from the side
	p.global_position = Vector3(-21.0, 0.5, 6.0)
	p.yaw = PI * 0.5
	await create_timer(0.8).timeout
	key(KEY_W, true)
	key(KEY_SPACE, true)
	await create_timer(0.6).timeout
	p.yaw = PI * 0.15
	await create_timer(0.25).timeout
	await shot("climb")
	key(KEY_SPACE, false)
	key(KEY_W, false)
	# NPCs
	for i in [0, 3, 5]:
		main.cam_node.watch = main.people_list[i]
		await create_timer(1.5).timeout
		await shot("npc_%d" % i)
	quit()
