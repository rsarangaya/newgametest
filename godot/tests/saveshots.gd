extends SceneTree
# Windowed screenshots of the save export/import screens at 1280x720 and 1920x1080, with a check that the menu panels fit and no
# buttons overlap. Run: godot --path godot -s res://tests/saveshots.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
var out := "user://test/save_shots"
var fails := 0
var kept := PackedByteArray()
var had := false

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("show_title", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	had = SaveGame.exists()                          # the test copy (user://test/)
	if had:
		kept = FileAccess.get_file_as_bytes(SaveGame.PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	change_scene_to_file("res://main.tscn")
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true).timeout

func fits(menu, name: String) -> void:
	var scr: Control = menu.screens[menu.current]
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var r := scr.get_global_rect()
	check(view.encloses(r), "%s: the panel is on screen (%s in %s)" % [name, r, view.size])
	var bs: Array = scr.find_children("*", "Button", true, false)
	for i in bs.size():
		var a: Rect2 = bs[i].get_global_rect()
		check(r.encloses(a), "%s: '%s' inside the panel" % [name, bs[i].text])
		for j in range(i + 1, bs.size()):
			if a.intersects(bs[j].get_global_rect()):
				check(false, "%s: '%s' overlaps '%s'" % [name, bs[i].text, bs[j].text])

func shot(menu, name: String) -> void:
	await wait(0.5)
	fits(menu, name)
	if menu.toast.visible:
		var t: Rect2 = menu.toast.get_global_rect()
		check(not t.intersects(menu.screens[menu.current].get_global_rect()) and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(t), "%s: the toast is clear of the panel (%s)" % [name, t])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _run() -> void:
	await wait(4.0)
	var main = current_scene
	var menu = main.menu
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(size)
		var tag := "_%d" % size.y
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
		main._set_menu("title")
		await shot(menu, "1_title_nosave" + tag)
		SaveGame.save(main.player)
		menu.open("title")
		await shot(menu, "2_title_save" + tag)
		menu.open("pause")
		menu.show_toast("Save exported")
		await shot(menu, "3_pause" + tag)
		menu.toast_t = 0.0
		menu.import_file_text(SaveGame.export_text())
		await shot(menu, "4_question" + tag)
		menu._cancel_import()
		menu.import_file_text("{\"version\": 99}")
		await shot(menu, "5_refused" + tag)
		menu.toast_t = 0.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	if had:
		var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
		f.store_buffer(kept)
		f.close()
	print("save shots: %d failed" % fails)
	quit()
