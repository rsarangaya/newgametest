extends SceneTree
# Needs a window
# Windowed: drives the title screen, options, pause menu, save, quit to title and load with real mouse clicks and key presses
# (Input.parse_input_event), checks each result and takes screenshots. Run: godot --path godot -s res://tests/menutest.gd -- <dir>
var out := "user://menu"
var fails := 0
var KEEP := [preload("res://scripts/savegame.gd").PATH, preload("res://scripts/settings.gd").PATH]   # test copies (user://test/)
var kept := {}

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("show_title", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	for f in KEEP:                                    # the player's own save and settings are put back at the end
		if FileAccess.file_exists(f):
			kept[f] = FileAccess.get_file_as_bytes(f)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	change_scene_to_file("res://main.tscn")
	_run()

func main() -> Node:
	return current_scene

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true).timeout          # runs while the game is paused too

func find_button(text: String) -> Button:
	for b in main().menu.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null

func click_at(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	Input.parse_input_event(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		Input.parse_input_event(e)
		await process_frame

func click(text: String) -> bool:
	var b := find_button(text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return false
	await click_at(b.get_global_rect().get_center())
	await wait(0.25)
	return true

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await process_frame
	key(k, false)
	await wait(0.2)

func _run() -> void:
	await wait(4.0)
	check(paused and main().menu.current == "title", "boots to the title screen, game paused")
	check(find_button("Load Game") != null and find_button("Load Game").disabled, "Load Game disabled without a save")
	await shot("01_title")
	# options: rebind Move forward to K, change volume, quality
	await click("Options")
	check(main().menu.current == "options", "Options opens")
	await shot("02_controls")
	var fwd: Button = main().menu.key_btns["fwd"]
	await click_at(fwd.get_global_rect().get_center())
	await wait(0.1)
	check(fwd.text == "Press a key...", "key button waits for a key")
	await tap(KEY_K)
	check(load("res://scripts/settings.gd").keys["fwd"] == KEY_K and fwd.text == "K", "Move forward rebound to K")
	await click("Sound")
	await shot("03_sound")
	await click("Graphics")
	await shot("04_graphics")
	await click("Back")
	check(main().menu.current == "title", "Back returns to the title")
	# start, walk with the new key
	await click("Start Game")
	check(main().opening != null and paused and main().menu.current == "", "Start Game begins the story")
	await tap(KEY_ESCAPE)                                  # skip it (openingtest plays it through)
	await tap(KEY_Y)
	await click_at(main().opening.card_btn.get_global_rect().get_center())
	await wait(0.6)
	check(not paused and main().menu.current == "" and main().opening == null, "Start Game unpauses")
	var p = main().player
	var z0: float = p.global_position.z
	key(KEY_K, true)
	await wait(1.0)
	key(KEY_K, false)
	check(p.global_position.z < z0 - 2.0, "the rebound key walks forward (z %.1f -> %.1f)" % [z0, p.global_position.z])
	await shot("05_playing")
	# pause, save
	await tap(KEY_ESCAPE)
	check(paused and main().menu.current == "pause", "Esc opens the pause menu")
	await shot("06_pause")
	var saved_pos: Vector3 = p.global_position
	await click("Save Game")
	check(FileAccess.file_exists(preload("res://scripts/savegame.gd").PATH), "Save Game writes the save")
	await tap(KEY_ESCAPE)
	check(not paused and main().menu.current == "", "Esc again resumes")
	key(KEY_K, true)
	await wait(0.8)
	key(KEY_K, false)
	await tap(KEY_ESCAPE)
	await click("Quit to Title")
	await wait(4.0)
	check(main().menu.current == "title", "Quit to Title reloads to the title")
	check(not find_button("Load Game").disabled, "Load Game enabled with a save")
	await click("Load Game")
	await wait(4.0)
	var p2 = main().player
	check(not paused and p2.global_position.distance_to(saved_pos) < 1.5, "Load Game restores the saved spot (%s vs %s)" % [p2.global_position.snapped(Vector3.ONE * 0.1), saved_pos.snapped(Vector3.ONE * 0.1)])
	await shot("07_loaded")
	print("menu test: %d failed" % fails)
	_restore()
	quit()

func _restore() -> void:
	for f in KEEP:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		if kept.has(f):
			var h := FileAccess.open(f, FileAccess.WRITE)
			h.store_buffer(kept[f])
			h.close()
