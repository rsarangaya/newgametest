extends SceneTree
# Windowed screenshots of the opening (M4.6a) at 1280x720 and 1920x1080. Run: godot --path godot -s res://tests/openingshots.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
var out := "user://test/openingshots"

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("opening", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	change_scene_to_file("res://main.tscn")
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 4000) -> void:
	for i in limit:
		if cond.call():
			return
		await process_frame
	print("FAIL  timed out")

func op() -> Node:
	return current_scene.opening if current_scene != null else null

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	print("shot %s %s" % [n, img.get_size()])

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)

func through(beats: Array) -> void:
	for i in 80:
		if op() == null or beats.has(op().beat):
			return
		await tap(KEY_SPACE)

func full() -> void:
	if op().typing():
		op().advance()
	await frames(20)

func _run() -> void:
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		var old := current_scene.get_instance_id() if current_scene != null else 0
		if old != 0:
			reload_current_scene()
		await until(func(): return current_scene != null and current_scene.get_instance_id() != old and op() != null)
		await until(func(): return op().t > 2.6)
		await shot("01_bedroom" + s)
		await until(func(): return op().beat == "line")
		await full()
		await frames(30)
		await shot("02_huh" + s)
		await until(func(): return op().beat == "burst" and op().bt > 0.22)
		await shot("03_truck" + s)
		await until(func(): return op().beat == "burst" and op().bt > 0.42 or op().beat == "white")
		await shot("04_truck_close" + s)
		await until(func(): return op().beat == "talk")
		await frames(90)
		await full()
		await shot("05_goddess" + s)
		await through(["menu"])
		await frames(30)
		await tap(KEY_2)
		await full()
		await shot("06_excuse" + s)
		await tap(KEY_ESCAPE)
		await frames(5)
		await shot("07_skip" + s)
		await tap(KEY_ESCAPE)
		await tap(KEY_6)
		await through(["card"])
		op().cheat = "haggler"                      # the longest effect and flaw texts
		op()._show_card()
		await full()
		await frames(30)
		await shot("08_card" + s)
		await tap(KEY_SPACE)
		await through(["question"])
		await full()
		await frames(30)
		await shot("09_question" + s)
		for i in 3:
			if op().typing():
				await tap(KEY_SPACE)
			await tap(KEY_1)
		await full()
		await shot("10_farewell" + s)
		await tap(KEY_SPACE)
		await until(func(): return current_scene.opening == null)
		await frames(20)
		await shot("11_landing_fade" + s)
		await create_timer(1.5).timeout
		await shot("12_landing" + s)
		var m := current_scene
		m.hud_node.toggle_status()
		await frames(10)
		await shot("13_status" + s)
		m.hud_node.toggle_status()
		m.player.cheat = "appraisal"
		var mon = m.debug_spawn("goblin", 4)
		mon.set_physics_process(false)
		m.player.lock_target = mon
		await frames(40)
		await shot("14_appraisal" + s)
		load("res://scripts/settings.gd").debug = true
		m.hud_node.toggle_debug()
		await frames(10)
		await shot("15_debug" + s)
		m.hud_node.toggle_debug()
		load("res://scripts/settings.gd").debug = false
	quit()
