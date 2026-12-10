extends SceneTree
# Windowed: the player sprints and slides; the slide is held (speed kept up) and photographed from the side, the front
# three-quarter and behind with a test camera. Run: godot --path godot -s res://tests/slideshots.gd -- <dir>
var main: Node
var out := "user://slide"
var cam: Camera3D
var hold := false
var view := Vector3(1, 0, 0)

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 640))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func _process(_dt: float) -> bool:
	if main == null or main.player == null:
		return false
	var p = main.player
	if hold:                                   # keep the slide going so the pose can be seen
		var d := Vector3(0, 0, -1)
		p.velocity.x = d.x * 9.0
		p.velocity.z = d.z * 9.0
		p.st = p.SLIDE
	if cam:
		var at: Vector3 = main.rig_node.global_position + Vector3(0, 0.55, 0)
		cam.look_at_from_position(at + view, at)
	return false

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func _run() -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var p = main.player
	p.global_position = Vector3(0, 0.5, 95)          # the long open south road
	p.yaw = 0.0
	await create_timer(0.8).timeout
	cam = Camera3D.new()
	cam.fov = 45
	root.add_child(cam)
	cam.make_current()
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await create_timer(1.2).timeout
	key(KEY_C, true)
	hold = true
	await create_timer(0.4).timeout
	print("state ", p.state_name())
	var sk := main.rig_node.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var ground: float = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightFoot")).origin).y
	for b in ["LeftHand", "LeftLowerLeg", "Hips"]:   # height above the lead foot (on the ground), behind the hips (+z) and to the side
		var w: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin
		print(b, " up %.2f back %.2f side %.2f" % [w.y - ground, w.z - p.global_position.z, w.x - p.global_position.x])
	for v in [["side", Vector3(3.2, 0.25, 0)], ["front34", Vector3(2.2, 0.5, -2.6)], ["back", Vector3(0.6, 0.9, 3.4)], ["side_other", Vector3(-3.2, 0.25, 0)]]:
		view = v[1]
		await create_timer(0.5).timeout
		await shot("slide_" + v[0])
	hold = false
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	quit()
