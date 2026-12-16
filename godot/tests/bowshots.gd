extends SceneTree
# Contact sheets of the archer's draw (about 50 ms between frames): a standing shot, a walking shot, Charged Shot and Multishot,
# each from the side and from behind, plus the first-person view. Windowed. Run: godot --path godot -s res://tests/bowshots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://bowshots"
var main: Node
var p
var side: Camera3D
var game_cam: Camera3D
var base := Vector3.ZERO
var frames: Array = []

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

func spawn(kind: String, at: Vector3, vit := 400) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "idle"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func cam_at(off: Vector3, at: Vector3, fov := 45.0) -> void:
	side.fov = fov
	side.global_position = p.global_position + Vector3(off.x, off.y, -off.z)
	side.look_at(p.global_position + Vector3(at.x, at.y, -at.z), Vector3.UP)
	side.make_current()

func grab(crop: bool) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if crop:
		var cam := root.get_viewport().get_camera_3d()
		var sp := cam.unproject_position(p.global_position + Vector3.UP * 1.3)
		var r := Rect2i(int(sp.x) - 210, int(sp.y) - 210, 420, 420) if cam.fov > 30.0 else Rect2i(int(sp.x) - 330, int(sp.y) - 300, 660, 600).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
		img = img.get_region(r)
		img.resize(400, 400)
	frames.append(img)

func sheet(name: String) -> void:
	var cols := 4
	var rows := (frames.size() + cols - 1) / cols
	var w: int = (frames[0] as Image).get_width()
	var h: int = (frames[0] as Image).get_height()
	var sh := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for i in frames.size():
		sh.blit_rect(frames[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sh.save_png(out.path_join(name + ".png"))
	frames.clear()

func ready_up(cls: String) -> void:
	await clear()
	game_cam.make_current()
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.art_cd.clear()
	p.combat_t = 8.0
	p.yaw = 0.0
	await wait(0.6)

func run_sheet(name: String, off: Vector3, at: Vector3, kk: Key, walk: bool, nframes := 12, fov := 45.0) -> void:
	await ready_up("archer")
	var sl := spawn("slime", base + Vector3(0, 0, -9.0))
	sl.set_physics_process(false)
	p.lock_target = sl
	p.art_cd.clear()
	cam_at(off, at, fov)
	await wait(0.3)
	if walk:
		key(KEY_W, true)
		for i in 14:
			cam_at(off, at, fov)
			await wait(0.05)
	key(kk, true)
	for i in nframes:
		cam_at(off, at, fov)
		await grab(true)
		await wait(0.05)
		if i == 0:
			key(kk, false)
	key(KEY_W, false)
	await wait(0.3)
	sheet(name)

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	game_cam = root.get_viewport().get_camera_3d()
	side = Camera3D.new()
	main.add_child(side)
	var which := OS.get_cmdline_user_args()
	var only: String = which[1] if which.size() > 1 else ""
	var views := {"side": [Vector3(3.2, 1.5, 0.3), Vector3(0, 1.3, 0.3)], "back": [Vector3(0.9, 1.9, -3.2), Vector3(0, 1.3, 0.0)],
		"front": [Vector3(-2.2, 1.7, 2.8), Vector3(0, 1.3, 0.0)], "close": [Vector3(3.4, 1.6, 0.2), Vector3(0, 1.55, 0.25), 13.0],
		"iso": [Vector3(1.9, 2.4, -1.4), Vector3(0, 1.4, 0.3), 38.0], "closeback": [Vector3(1.4, 1.85, -2.2), Vector3(0, 1.5, 0.3), 24.0]}
	for vn in views:
		for a in [["stand", KEY_F, false], ["walk", KEY_F, true], ["charged", KEY_1, false], ["multi", KEY_2, false]]:
			var nm: String = a[0] + "_" + vn
			if only != "" and not nm.begins_with(only):
				continue
			await run_sheet(nm, views[vn][0], views[vn][1], a[1], a[2], 12, views[vn][2] if views[vn].size() > 2 else 45.0)
	if only == "" or only == "fp":
		await ready_up("archer")
		var sl := spawn("slime", base + Vector3(0, 0, -9.0))
		sl.set_physics_process(false)
		p.art_cd.clear()
		main.cam_node.first = true
		await wait(0.5)
		key(KEY_F, true)
		for i in 8:
			await grab(false)
			await wait(0.05)
			if i == 0:
				key(KEY_F, false)
		var sh := Image.create(1280 * 2, 720 * 2, false, Image.FORMAT_RGB8)
		for i in 4:
			sh.blit_rect(frames[i * 2], Rect2i(0, 0, 1280, 720), Vector2i((i % 2) * 1280, (i / 2) * 720))
		sh.resize(1600, 900)
		sh.save_png(out.path_join("firstperson.png"))
		frames.clear()
		main.cam_node.first = false
	print("done")
	quit()
