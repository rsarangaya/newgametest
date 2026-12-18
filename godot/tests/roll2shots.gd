extends SceneTree
# Contact sheet of a roll with W held in combat (sword), one picture per frame from the roll press to 0.4 s after the travel ends.
# Run: godot --path godot --fixed-fps 30 --quit-after 6000 -s res://tests/roll2shots.gd -- <dir>
var out := "user://roll2"
var main: Node
var p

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.global_position = Vector3(0, 1.0, 95)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.12
	p.stats.full()
	await wait(1.5)
	p.combat_t = 8.0
	key(KEY_W, true)
	await wait(0.9)
	var frames: Array = []
	var n_after := 0
	key(KEY_R, true)
	for i in 80:
		await RenderingServer.frame_post_draw
		frames.append(root.get_texture().get_image())
		key(KEY_R, false)
		if p.roll_t <= 0.0 and i > 2:
			n_after += 1
			if n_after > (12 if Engine.max_fps == 0 and false else 12):
				break
	key(KEY_W, false)
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "60":
		var keep: Array = []                       # 60 fps: every second frame, so the sheet is the same 33 ms per picture
		for i in range(0, frames.size(), 2):
			keep.append(frames[i])
		frames = keep
	var cw := 300
	var ch := 220
	var cols := 7
	var rows := ceili(frames.size() / float(cols))
	var sheet := Image.create(cw * cols, ch * rows, false, Image.FORMAT_RGB8)
	for i in frames.size():
		var im: Image = frames[i]
		var vs := im.get_size()
		var crop := im.get_region(Rect2i(int(vs.x * 0.3), int(vs.y * 0.2), int(vs.x * 0.4), int(vs.y * 0.6)))
		crop.convert(Image.FORMAT_RGB8)
		crop.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(0, 0, cw, ch), Vector2i((i % cols) * cw, (i / cols) * ch))
	sheet.save_png(out.path_join("sheet_%sfps_combat.png" % (OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "x")))
	print("frames %d saved" % frames.size())
	quit()
