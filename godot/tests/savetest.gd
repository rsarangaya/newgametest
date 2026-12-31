extends SceneTree
# Needs a window
# Windowed: save export and import (M4.5ua). Validation, the fuzz, old versions, the backups, and the menus driven with real clicks and keys
# (the system file dialog is swapped for Godot's own and answered by the test). Run: godot --path godot -s res://tests/savetest.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
var out := "user://test/save_out"
var fails := 0
var KEEP := [SaveGame.PATH, Settings.PATH]
var kept := {}

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("show_title", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	if not SaveGame.PATH.begins_with("user://test/") or SaveGame.backup_dir != "user://test":
		print("FAIL  not on the test save (%s, %s)" % [SaveGame.PATH, SaveGame.backup_dir])
		quit(1)
		return
	for f in KEEP:
		if FileAccess.file_exists(f):
			kept[f] = FileAccess.get_file_as_bytes(f)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	wipe_backups()
	change_scene_to_file("res://main.tscn")
	_run()

# the real save's time and size, without opening it
func real_stamp() -> String:
	if not FileAccess.file_exists("user://save.json"):
		return "none"
	var res: Array = []
	OS.execute("powershell", ["-NoProfile", "-Command", "(Get-Item -LiteralPath '%s').Length" % ProjectSettings.globalize_path("user://save.json")], res)
	return "%d/%s" % [FileAccess.get_modified_time("user://save.json"), str(res[0]).strip_edges()]

func main() -> Node:
	return current_scene

func menu() -> Node:
	return main().menu

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

# waits for the scene to be replaced and set up (an import reloads it)
func reloaded(old_id: int) -> void:
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != old_id and current_scene.get("menu") != null:
			break
	await frames(10)
	menu().native_dialogs = false

func find_button(text: String) -> Button:
	for b in menu().find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null

func click(text: String) -> void:
	var b := find_button(text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return
	var p := b.get_global_rect().get_center()
	var m := InputEventMouseMotion.new()
	m.position = p
	root.push_input(m, true)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		root.push_input(e, true)
		await process_frame
	await frames(3)

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	await frames(3)

func bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(SaveGame.PATH) if SaveGame.exists() else PackedByteArray()

func write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wipe_backups() -> void:
	for f in SaveGame.backups():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

# answers the open file dialog as the player would by choosing `path`
func choose(path: String) -> void:
	var d: FileDialog = menu().file_dialog
	check(d != null and d.visible, "a file dialog is open")
	d.file_selected.emit(path)
	d.hide()
	await frames(3)

# what has to survive a round trip
func snapshot(p) -> String:
	var s = p.stats
	var pt: Dictionary = p.partner_snapshot()
	var cl := {}
	for id in s.class_levels:
		cl[id] = [int(s.class_levels[id].lv), int(s.class_levels[id].xp)]
	var q := {}
	for id in p.quests.active:
		q[id] = p.quests.active[id].progress.map(func(v) -> int: return int(v))
	var done := {}
	for id in p.quests.done:
		done[id] = int(p.quests.done[id])
	return JSON.stringify({"lv": s.level, "xp": s.xp, "cls": s.cls, "cl": cl, "money": p.money, "bag": p.inv.to_dict(), "equip": p.eq.to_dict(),
		"cheat": p.cheat, "cheat_used": p.cheat_used, "nudges": JSON.stringify(p.guild.get("nudges", {})).replace(".0", ""),
		"active": q, "done": done, "rank": p.guild.get("rank", ""), "points": int(p.guild.get("points", 0)),
		"partner": [pt.get("kind", ""), int(pt.get("level", 0)), int(pt.get("xp", 0)), int(pt.get("seed", 0))]})

func _run() -> void:
	var real := real_stamp()
	await frames(30)
	while menu() == null:
		await process_frame
	await frames(30)
	menu().native_dialogs = false

	# ---- the title screen without a save ----
	check(menu().current == "title", "boots to the title")
	check(find_button("Export Save") != null and find_button("Export Save").disabled, "title: Export Save greyed without a save")
	check(find_button("Import Save") != null and not find_button("Import Save").disabled, "title: Import Save there")

	# ---- criterion 1: a full character, exported and imported into a fresh game ----
	var id0 := current_scene.get_instance_id()
	await click("Start Game")
	await tap(KEY_ESCAPE)                                  # skip the story (openingtest plays it)
	await tap(KEY_Y)
	await tap(KEY_SPACE)
	await frames(10)
	var p = main().player
	check(main().opening == null and p.cheat != "" and not paused, "the story skipped, with a cheat skill")
	p.cheat = "second_wind"
	p.cheat_used = true
	p.stats.level = 12
	p.stats.xp = 33
	p.stats.set_class("swordsman")
	p.stats.class_levels["swordsman"] = {"lv": 7, "xp": 5}
	p.stats.set_class("tamer")
	p.stats.class_levels["tamer"] = {"lv": 4, "xp": 9}
	p.equip_class()
	p.money = 4321
	p.inv.add("potion_hp", 4)
	p.inv.box_add("rusty_blade", 3)
	p.player_name = "Tester"
	p.guild = {"name": "Tester", "rank": "E", "points": 130, "grade": "B", "registered": "2026-01-01", "branch": "Aldwick", "titles": ["Tavern Brawler"], "apt_seed": 77, "nudges": {"mage": 1, "thief": -1}}
	Quests.accept(p, "herbs")
	p.quests.done["slime_farm"] = 1
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 12, "hp": 40.0, "seed": 5, "faint": -1.0}
	p.partner_sync()
	await frames(20)
	check(SaveGame.save(p), "saved")
	var want := snapshot(p)
	check(want.contains("second_wind") and want.contains("mage") and want.contains("herbs") and want.contains("wolf") and want.contains("potion_hp"), "the character has quests, a partner and a bag")
	var text := SaveGame.export_text()
	check(text.begins_with("{\n\t") and JSON.parse_string(text) == JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH)), "export text: the save on disk, tab-indented")
	var re := RegEx.create_from_string("^isekai-save-\\d{4}-\\d{2}-\\d{2}-\\d{4}\\.json$")
	check(re.search(SaveGame.export_name()) != null, "export name %s" % SaveGame.export_name())

	# export through the pause menu: saves first, then writes the file
	p.money = 4444
	want = snapshot(p)
	await tap(KEY_ESCAPE)
	check(menu().current == "pause", "Esc opens the pause menu")
	menu().native_dialogs = false
	check(find_button("Export Save") != null and not find_button("Export Save").disabled and find_button("Import Save") != null, "pause: Export and Import there")
	await click("Export Save")
	check(menu().file_dialog != null and menu().file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE and menu().file_dialog.access == FileDialog.ACCESS_FILESYSTEM and str(menu().file_dialog.filters[0]).begins_with("*.json"), "a save dialog for *.json")
	var file := ProjectSettings.globalize_path("user://test/exported.json")
	await choose(file)
	check(menu().toast.text == "Save exported", "toast: Save exported")
	var exported := FileAccess.get_file_as_string(file)
	check(exported == SaveGame.export_text() and int(JSON.parse_string(exported).money) == 4444, "the file holds the game as it was just saved")

	# a fresh game: no save, back on the title
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	id0 = current_scene.get_instance_id()
	await click("Quit to Title")
	await reloaded(id0)
	check(menu().current == "title" and not SaveGame.exists(), "a fresh game at the title, no save")
	await click("Import Save")
	check(menu().file_dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE, "an open dialog")
	await choose(file)
	await frames(30)
	check(menu().current == "" and not paused, "no save: no question, the import loads and plays")
	check(SaveGame.exists() and SaveGame.backups().is_empty(), "the save is written, nothing to back up")
	p = main().player
	check(snapshot(p) == want, "everything came back\n  want %s\n  got  %s" % [want, snapshot(p)])

	# ---- criterion 2: refused files change nothing ----
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	var before := bytes()
	var bad := {"empty": "", "not json": "not json", "an array": "[1,2]", "foo": "{\"foo\":1}", "deep nesting": "[".repeat(100000),
		"3 MB": JSON.stringify(good) + " ".repeat(3 * 1024 * 1024), "pos NaN": JSON.stringify(good).replace("\"pos\":[", "\"pos\":[NaN,"),
		"pos infinite": "{\"version\":8,\"level\":1,\"pos\":[1e999,0,0]}"}
	for c in [["version", SaveGame.VERSION + 1], ["version", "8"], ["version", 0], ["version", 2.5], ["class", "pirate"], ["level", -3], ["level", 1000],
			["money", "lots"], ["money", -1], ["money", 2e9], ["pos", [1, 2]], ["pos", [1, 2, "3"]], ["base", [1]], ["class_levels", {"tamer": 3}], ["quests", 5], ["cheat", 5], ["cheat_used", "yes"], ["guild", {"nudges": {"mage": "up"}}], ["guild", {"nudges": [1]}]]:
		var d: Dictionary = good.duplicate(true)
		d[c[0]] = c[1]
		bad["%s = %s" % [c[0], str(c[1])]] = JSON.stringify(d)
	var nolevel: Dictionary = good.duplicate(true)
	nolevel.erase("level")
	bad["no level"] = JSON.stringify(nolevel)
	for k in bad:
		var why: String = SaveGame.import_text(bad[k])
		check(why != "" and bytes() == before and SaveGame.backups().is_empty(), "refused: %s (%s)" % [k, why])
	var newer: Dictionary = good.duplicate(true)
	newer.version = SaveGame.VERSION + 1
	check(SaveGame.validate(JSON.stringify(newer)) == SaveGame.NEWER, "a newer version says so")
	check(SaveGame.validate("\ufeff" + JSON.stringify(good)) == "" and SaveGame.validate(SaveGame.export_text()) == "", "the export (and one with a byte order mark) passes")

	# fuzz: every key, and the keys one and two levels down, as a number, a string, an array, a dictionary, a bool and null
	var paths: Array = []
	for k in good:
		paths.append([k])
		if good[k] is Dictionary:
			for k2 in good[k]:
				paths.append([k, k2])
				if good[k][k2] is Dictionary:
					for k3 in good[k][k2]:
						paths.append([k, k2, k3])
	var taken := 0
	var refused := 0
	var broke: Array = []
	for path in paths:
		for v in [7, "x", [1], [null], {"a": [1]}, true, null]:
			var d: Dictionary = good.duplicate(true)
			var at = d
			for i in path.size() - 1:
				at = at[path[i]]
			at[path[-1]] = v
			if SaveGame.validate(JSON.stringify(d)) != "":
				refused += 1
				continue
			taken += 1
			write(SaveGame.PATH, JSON.stringify(d))
			if not SaveGame.load_into(p):
				broke.append("%s=%s" % [path, v])
	await frames(30)
	check(broke.is_empty() and taken > 0 and refused > 0, "fuzz: %d changed saves loaded, %d refused; failed: %s" % [taken, refused, broke])

	# ---- criterion 3: old versions ----
	var v3: Dictionary = good.duplicate(true)
	for k in ["equip", "bag", "quick", "partner", "fog", "quests", "spent", "respecs"]:
		v3.erase(k)
	v3.version = 3
	v3["class"] = "warrior"
	v3.class_levels = {"warrior": {"lv": 3, "xp": 0}}
	check(SaveGame.import_text(JSON.stringify(v3)) == "" and SaveGame.load_into(p), "a version 3 save passes and loads")
	check(p.stats.cls == "swordsman" and p.eq.get_id("main") == "iron_sword" and p.stats.class_level() == 3, "the Warrior is a Swordsman with the iron sword")
	var v7: Dictionary = good.duplicate(true)
	v7.erase("partner")
	v7.version = 7
	check(SaveGame.import_text(JSON.stringify(v7)) == "" and SaveGame.load_into(p), "a version 7 save passes and loads")
	await frames(20)
	check(p.stats.cls == "tamer" and p.money == 4444 and p.inv.count("potion_hp") == 4 and p.partner_data.is_empty(), "version 7: the character, no partner")
	v7.erase("cheat")
	v7.erase("cheat_used")
	v7.guild.erase("nudges")
	check(SaveGame.import_text(JSON.stringify(v7)) == "" and SaveGame.load_into(p), "a version 7 save without the new keys loads")
	check(p.cheat == "" and not p.cheat_used and not p.guild.has("nudges"), "no cheat skill, no nudges")
	var odd: Dictionary = good.duplicate(true)
	odd.cheat = "time_stop"
	check(SaveGame.import_text(JSON.stringify(odd)) == "" and SaveGame.load_into(p) and p.cheat == "", "an unknown skill loads as none")

	# ---- MX.1: a version 8 save: its 60 x 60 fog lands on the right cells of the bigger grid, its positions on the ground ----
	var fog8 := PackedByteArray()
	fog8.resize((60 * 60 + 7) / 8)
	for cell in [Vector2i(30, 30), Vector2i(42, 32), Vector2i(59, 59), Vector2i(0, 0)]:
		var k: int = cell.y * 60 + cell.x
		fog8[k >> 3] = fog8[k >> 3] | (1 << (k & 7))
	var v8: Dictionary = good.duplicate(true)
	v8.version = 8
	v8.fog = Marshalls.raw_to_base64(fog8)
	v8.pos = [3.0, 0.0, 14.0]
	check(SaveGame.validate(JSON.stringify(v8)) == "" and SaveGame.import_text(JSON.stringify(v8)) == "" and SaveGame.load_into(p), "a version 8 save passes and loads")
	var cells := 0
	for c in p.fog:
		cells += 1 if c == 255 else 0
	check(p.fog.size() == 128 * 128 and cells == 4 and MapDraw.seen(p.fog, 4, 4) and MapDraw.seen(p.fog, 100, 20) and MapDraw.seen(p.fog, 236, 236) and MapDraw.seen(p.fog, -236, -236),
		"version 8 fog: the four cells at the same places in the 128 x 128 grid (%d cells)" % cells)
	check(Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(3, 14)) < 0.1, "a position in town loads in place")
	for spot in [["the old south sea", Vector3(0, -2, 235), false], ["the old east ridge", Vector3(206, 24, 100), false], ["the old south ridge", Vector3(40, 18, 205), false],
			["the west sea", Vector3(-235, -3, 20), true], ["out of bounds", Vector3(900, 5, 0), true], ["beyond the south wall", Vector3(0, 0, 505), true]]:
		var at: Vector3 = spot[1]
		var got: Vector3 = SaveGame.settle(at, 8)
		if spot[2]:
			check(Vector2(got.x, got.z).distance_to(Vector2(World.GATE_S.x, World.GATE_S.y - 4.0)) < 0.1, "%s: to the South Gate" % spot[0])
		else:
			check(Vector2(got.x, got.z).distance_to(Vector2(at.x, at.z)) < 0.01 and absf(got.y - World.height(at.x, at.z)) < 0.01, "%s: on the ground there (%.1f)" % [spot[0], got.y])
		var moved: Dictionary = v8.duplicate(true)
		moved.pos = [at.x, at.y, at.z]
		check(SaveGame.import_text(JSON.stringify(moved)) == "" and SaveGame.load_into(p), "%s: the save loads" % spot[0])
		await frames(40)
		var pp: Vector3 = p.global_position
		check(World.playable(pp.x, pp.z) and absf(pp.y - World.height(pp.x, pp.z)) < 1.0, "%s: the player stands on the ground (%.1f, %.1f, %.1f)" % [spot[0], pp.x, pp.y, pp.z])
	var pier: Vector3 = SaveGame.settle(Vector3(-188, 0.65, 76.5), 8)
	check(pier.distance_to(Vector3(-188, 0.65, 76.5)) < 0.01, "a save on the pier stays on the pier")

	# ---- criterion 4: the backups ----
	wipe_backups()
	before = bytes()
	check(SaveGame.import_text(JSON.stringify(good)) == "", "import over a save")
	var b := SaveGame.backups()
	check(b.size() == 1 and FileAccess.get_file_as_bytes(b[0]) == before, "one backup, equal to the old save")
	var first: String = b[0]
	for i in 5:
		var d: Dictionary = good.duplicate(true)
		d.money = i
		before = bytes()
		SaveGame.import_text(JSON.stringify(d))
	b = SaveGame.backups()
	check(b.size() == 5 and not b.has(first), "six imports: 5 backups, the oldest gone (%d)" % b.size())
	check(FileAccess.get_file_as_bytes(b[-1]) == before, "the newest is the save just replaced")
	SaveGame.backup_dir = "user://test/no_such_folder"
	before = bytes()
	var why := SaveGame.import_text(JSON.stringify(good))
	check(why.contains("back up") and bytes() == before, "no backup, no import (%s)" % why)
	SaveGame.backup_dir = "user://test"
	wipe_backups()

	# ---- criterion 5: the question, from the pause menu and the title ----
	var other: Dictionary = good.duplicate(true)
	other.money = 999
	var ofile := ProjectSettings.globalize_path("user://test/other.json")
	write(ofile, JSON.stringify(other, "\t"))
	var junk := ProjectSettings.globalize_path("user://test/junk.json")
	write(junk, "{\"foo\":1}")
	SaveGame.save(p)
	await tap(KEY_ESCAPE)
	menu().native_dialogs = false
	before = bytes()
	await click("Import Save")
	await choose(junk)
	check(menu().current == "pause" and menu().toast.text == "This is not a save file" and bytes() == before, "a refused file: a toast, no question")
	await click("Import Save")
	await choose(ofile)
	check(menu().current == "confirm" and find_button("Yes") != null and find_button("No") != null, "the question")
	check(find_button("No").has_focus(), "No is the focused answer")
	await click("No")
	check(menu().current == "pause" and bytes() == before and paused, "No: back to the pause menu, save unchanged")
	await click("Import Save")
	await choose(ofile)
	await tap(KEY_ESCAPE)
	check(menu().current == "pause" and bytes() == before and paused, "Esc answers No and stays paused")
	check(SaveGame.backups().is_empty(), "no backup made by No")
	await click("Import Save")
	await choose(ofile)
	id0 = current_scene.get_instance_id()
	await click("Yes")
	await reloaded(id0)
	p = main().player
	check(menu().current == "" and not paused and p.money == 999, "Yes from the pause menu: replaced and loaded")
	check(SaveGame.backups().size() == 1 and FileAccess.get_file_as_bytes(SaveGame.backups()[0]) == before, "with a backup of the old one")

	await tap(KEY_ESCAPE)
	id0 = current_scene.get_instance_id()
	await click("Quit to Title")
	await reloaded(id0)
	check(not find_button("Export Save").disabled, "title: Export Save enabled with a save")
	await click("Export Save")
	await choose(file)
	check(FileAccess.get_file_as_string(file) == SaveGame.export_text(), "export from the title")
	good.money = 555
	write(ofile, JSON.stringify(good))
	before = bytes()
	await click("Import Save")
	await choose(ofile)
	await click("No")
	check(menu().current == "title" and bytes() == before, "title, No: unchanged")
	await click("Import Save")
	await choose(ofile)
	await tap(KEY_ESCAPE)
	check(menu().current == "title" and bytes() == before, "title, Esc: unchanged")
	await click("Import Save")
	await choose(ofile)
	await click("Yes")
	await frames(30)
	check(menu().current == "" and not paused and main().player.money == 555, "title, Yes: replaced and loaded")

	check(real_stamp() == real, "the real save is untouched (%s)" % real)
	print("save test: %d failed" % fails)
	_restore()
	quit()

func _restore() -> void:
	wipe_backups()
	for n in ["exported.json", "other.json", "junk.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test/" + n))
	for f in KEEP:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		if kept.has(f):
			var h := FileAccess.open(f, FileAccess.WRITE)
			h.store_buffer(kept[f])
			h.close()
