extends SceneTree
# Needs a window
# Windowed: the arrival (M4.6b) with real clicks and keys (Input.parse_input_event): Start Game, the opening, the pan over town, the
# reaction, quest 1 "A New Life" through the status window, the skip paths, save and load, and the 13 townsfolk with their races.
# Run: godot --path godot -s res://tests/arrivaltest.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Quests := preload("res://scripts/quests.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://test/arrival_out"
var fails := 0
var checks := 0

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("show_title", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	change_scene_to_file("res://main.tscn")
	_run()

func main() -> Node:
	return current_scene

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 6000) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await frames(3)
	key(k, false)
	await frames(3)

func click_at(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await frames(2)

func click(b: Control) -> void:
	await click_at(b.get_global_rect().get_center())

func button(root_node: Node, text: String) -> Button:
	for b in root_node.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null

func reloaded(old: int) -> void:
	await until(func(): return current_scene != null and current_scene.get_instance_id() != old and current_scene.get("menu") != null)
	await frames(15)

func to_title() -> void:
	var old := current_scene.get_instance_id()
	main().quit_to_title()
	await reloaded(old)

# Start Game and go through the opening to its landing, without skipping
func play_opening() -> bool:
	await click(button(main().menu, "Start Game"))
	for i in 200:
		var o = main().opening
		if o == null or o.done:
			break
		if o.beat == "menu" or o.beat == "excuse":
			if not o.typing() and o.menu_box.visible:
				await click(o.menu_btns[o.menu_btns.size() - 1])
				continue
		if o.beat == "card" and o.card.visible and not o.typing():
			await click(o.card_btn)
			continue
		if o.beat == "question" and not o.typing():
			await tap(KEY_1)
			continue
		if o.beat == "earth" or o.beat == "burst" or o.beat == "white":
			await frames(10)
			continue
		await tap(KEY_SPACE)
	return await until(func(): return main().opening == null and (main().arrival != null or main().started))

func cam() -> Camera3D:
	return root.get_viewport().get_camera_3d()

func step() -> String:
	return Quests.tutorial_step(main().player.quests)

# the state after the story, however it ended
func check_control(label: String) -> void:
	var m := main()
	var p = m.player
	check(m.arrival == null and m.opening == null and not paused and m.started and m.menu.current == "", "%s: the game runs, no menu" % label)
	check(m.hud_node.visible and m.hud_node.playing and m.hud_node.process_mode != Node.PROCESS_MODE_DISABLED and not m.hud_node.ui_open(), "%s: HUD back, no window" % label)
	check(not p.ui_lock and cam() == m.cam_node.cam, "%s: the player is free and the game camera current" % label)
	check(Cheats.has(p.cheat) and Quests.is_active(p.quests, "tut_status") and bool(p.quests.active.tut_status.track) and step() == "status_open", "%s: cheat %s, A New Life active and tracked" % [label, p.cheat])
	await frames(5)
	check(m.hud_node.tut_text == "Press [Tab] to open your Status" and m.hud_node.banner_rect.has_area(), "%s: banner '%s'" % [label, m.hud_node.tut_text])

func _run() -> void:
	await frames(20)
	check(main().menu.current == "title", "boots to the title")
	await full_path()
	await races()
	await tutorial()
	await skips()
	print("\n%d checks, %d failed" % [checks, fails])
	for f in [SaveGame.PATH, Settings.PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit(1 if fails > 0 else 0)

# criterion 1, the story part
func full_path() -> void:
	check(await play_opening(), "Start Game plays the opening to its end")
	var m := main()
	check(m.arrival != null and m.arrival.stage == "pan", "then the pan starts")
	var a = m.arrival
	check(not paused and not m.started and not m.hud_node.visible and m.player.ui_lock and cam() == a.cam, "pan: world running, HUD hidden, player held, its own camera")
	var c0: Vector3 = a.cam.position
	var p0: Vector3 = m.player.global_position
	var npc0: Vector3 = m.people_list[0].global_position
	await until(func(): return a.t > 2.0)
	check(a.cam != null and a.cam.position.distance_to(c0) > 5.0, "the camera flies (%.1f m in the first 2 s)" % (a.cam.position.distance_to(c0) if a.cam != null else 0.0))
	key(KEY_W, true)
	for k in [KEY_TAB, KEY_M, KEY_I, KEY_J, KEY_B, KEY_F5]:
		await tap(k)
	await frames(30)
	key(KEY_W, false)
	m.pause()
	check(m.menu.current == "" and not paused and m.player.global_position.distance_to(p0) < 0.3, "no window key, no movement, pause() refused")
	var hn = m.hud_node
	check(not hn.map_open and not hn.bag_open and not hn.quest_open and (hn.status_box == null or not hn.status_box.visible), "no window opened")
	check(not FileAccess.file_exists(SaveGame.PATH), "nothing saved")
	check(await until(func(): return m.arrival.stage == "talk"), "the pan ends")
	check(a.cam == null and cam() == m.cam_node.cam, "the game camera is current again")
	check(a.dialog.visible and a.name_lbl.text == "You" and a.text_lbl.text == Cheats.LINES.arrival[0], "the reaction: You, line 1")
	check(a.typing(), "it types out")
	await click_at(Vector2(300, 300))
	check(not a.typing() and a.line == 0, "a click completes the line")
	await click_at(Vector2(300, 300))
	check(a.line == 1 and a.text_lbl.text == Cheats.LINES.arrival[1], "a second click advances")
	await tap(KEY_E)
	await tap(KEY_ENTER)
	check(a.line == 2 and a.text_lbl.text == Cheats.LINES.arrival[2], "E completes, Enter advances to line 3")
	await tap(KEY_SPACE)
	check(not a.typing() and m.player.ui_lock, "still held on the last line")
	Engine.remove_meta("no_capture")
	await tap(KEY_SPACE)
	check(await until(func(): return m.arrival == null), "Space ends it")
	await frames(5)
	var captured: int = Pointer.mode()
	Engine.set_meta("no_capture", true)
	m.was_captured = false
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	check(captured == Input.MOUSE_MODE_CAPTURED, "the mouse is captured")
	await check_control("landing")
	var y0: float = m.player.global_position.y
	await frames(30)
	check(absf(m.player.global_position.y - y0) < 0.5 and m.player.st == m.player.GROUND, "no jump from the last Space")
	check(m.people_list[0].global_position != npc0, "townsfolk walked during it")

# criterion 5
func races() -> void:
	var m := main()
	var folk: Array = m.people_list
	check(folk.size() == 13, "13 townsfolk (%d)" % folk.size())
	var n := {}
	var meshes := {}
	for f in folk:
		var r := "beast" if f.race == "wolf" or f.race == "cat" else str(f.race)
		n[r] = int(n.get(r, 0)) + 1
		if f.race != "":
			check(f.race_meshes.size() >= 1 and f.race_meshes.size() <= 2, "%s (%s): %d extra meshes" % [f.role, f.race, f.race_meshes.size()])
			for mi in f.race_meshes:
				check(mi.visibility_range_end == 70.0 and mi.get_parent() is BoneAttachment3D and mi.mesh.get_surface_count() == 1, "%s: on a bone, 70 m range" % mi.name)
				var k: String = "%s_%s" % [f.race, (mi.get_parent() as BoneAttachment3D).bone_name]
				if meshes.has(k):
					check(meshes[k] == mi.mesh, "%s: mesh shared" % k)
				meshes[k] = mi.mesh
	check(int(n.get("elf", 0)) >= 2 and int(n.get("beast", 0)) >= 2 and int(n.get("dwarf", 0)) >= 2, "2+ elves, beastfolk, dwarves: %s" % n)
	# they walk, and the parts stay on the head and hips
	var start: Array = folk.map(func(f): return f.global_position)
	for f in folk:
		f.wait = 0.0
	var worst := 0.0
	var moved := func() -> int: return range(folk.size()).filter(func(i): return folk[i].global_position.distance_to(start[i]) > 0.3).size()
	var t0 := Time.get_ticks_msec()
	for i in 4000:                                   # until they have walked (at least 1.5 s of parts to watch)
		if Time.get_ticks_msec() - t0 > 1500 and moved.call() >= 11:
			break
		await process_frame
		for f in folk:
			for mi in f.race_meshes:
				var att: BoneAttachment3D = mi.get_parent()
				var sk: Skeleton3D = f.body.skel
				var want: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(att.bone_name)).origin
				worst = maxf(worst, att.global_position.distance_to(want))
	var walked: int = moved.call()
	check(worst < 0.05, "the parts follow their bones while walking (worst %.3f m)" % worst)
	check(walked >= 11, "%d of 13 walked" % walked)
	for f in folk:
		if f.race == "dwarf":
			var s: Vector3 = (f.body.get_child(0) as Node3D).scale
			check(absf(s.y / s.x - 0.78 / 1.15) < 0.01, "%s: short and broad %s" % [f.role, s])

# criteria 1 (the window part) and 3
func tutorial() -> void:
	var m := main()
	var hn = m.hud_node
	var p = m.player
	check(not Quests.board(p.quests, "F").has("tut_status") and Quests.listing(p.quests, "F").all(func(e): return e.id != "tut_status") and Quests.listing(p.quests, "S").all(func(e): return e.id != "tut_status"), "never on the board")
	check(not Quests.abandon(p, "tut_status") and Quests.is_active(p.quests, "tut_status"), "abandon refused")
	await tap(KEY_J)
	check(hn.quest_open, "J opens the log")
	check(button(hn.questview, "Abandon") == null and (button(hn.questview, "Tracked") != null or button(hn.questview, "Track") != null), "the log has no Abandon for it")
	await tap(KEY_ESCAPE)
	check(hn.hint_t > 0.0 and not hn.hint_rect.has_area(), "the controls hint waits")
	await frames(30)
	check(hn.hint_t == hn.HINT_SECONDS, "...and does not run out")
	await tap(KEY_TAB)
	check(hn.status_box.visible and step() == "cheat_page", "Tab opens the status window: step 1")
	await frames(3)
	check(hn.tut_text == "Click your cheat skill to inspect it" and not hn.banner_rect.intersects(hn.status_box.get_global_rect()), "banner '%s', clear of the window" % hn.tut_text)
	await tap(KEY_TAB)
	check(not hn.status_box.visible and step() == "cheat_page", "closing first does not count: step 2 stays")
	await frames(3)
	check(hn.tut_text == "Press [Tab], then click your cheat skill to inspect it", "banner '%s'" % hn.tut_text)
	# a save mid-quest keeps the step; loading never plays the arrival
	check(SaveGame.save(p), "saved mid-quest")
	await to_title()
	await click(button(main().menu, "Load Game"))
	await frames(20)
	m = main()
	hn = m.hud_node
	p = m.player
	check(m.opening == null and m.arrival == null and m.started, "Load Game: no story, no arrival")
	check(Quests.is_active(p.quests, "tut_status") and step() == "cheat_page", "the same step after loading")
	check(hn.tut_text.begins_with("Press [Tab]") and hn.banner_rect.has_area(), "and its banner")
	await tap(KEY_TAB)
	await frames(3)
	await click(hn.skill_btns["item_box"])
	check(hn.skill_page == "item_box" and step() == "cheat_page", "another skill's page does not count")
	await tap(KEY_ESCAPE)
	await frames(3)
	var xp0: int = p.stats.xp
	await click(hn.skill_btns[p.cheat])
	check(hn.skill_page == p.cheat and step() == "status_closed", "the cheat skill's page: step 2")
	await frames(3)
	check(hn.tut_text == "Press [Tab] or Esc to close the Status window", "banner '%s'" % hn.tut_text)
	await tap(KEY_ESCAPE)
	check(hn.status_box.visible and hn.skill_page == "" and step() == "status_closed", "Esc goes back to the list, the window stays")
	await tap(KEY_TAB)
	check(not hn.status_box.visible and Quests.times_done(p.quests, "tut_status") == 1 and not Quests.is_active(p.quests, "tut_status"), "Tab closes: step 3, the quest completes")
	check(p.stats.xp == xp0 + 10, "10 XP (%d -> %d)" % [xp0, p.stats.xp])
	await frames(5)
	check(Quests.is_active(p.quests, "tut_guild") and step() == "guild_enter" and hn.tut_text.begins_with("Go to the Adventurer's Guild") and hn.banner_rect.has_area(), "the guild quest follows, with its banner '%s'" % hn.tut_text)
	var feed := ""
	for it in hn.feed_items:
		if is_instance_valid(it[0]):
			feed += ((it[0] as Control).get_child(0) as Label).text
	check(feed.contains("Quest complete: A New Life"), "the feed says Quest complete")
	await tap(KEY_TAB)
	await tap(KEY_TAB)
	check(Quests.times_done(p.quests, "tut_status") == 1 and not Quests.is_active(p.quests, "tut_status"), "nothing more afterwards")
	# without a cheat, any skill page does the second step
	Quests.accept(p, "tut_status")
	check(not Quests.is_active(p.quests, "tut_status"), "a done quest is not given again")
	p.quests.done.erase("tut_status")
	p.quests.active.erase("tut_guild")           # the guild step the first run handed over
	var keep: String = p.cheat
	p.cheat = ""
	check(Quests.accept(p, "tut_status") == "", "given without a cheat")
	await tap(KEY_TAB)
	await frames(3)
	await click(hn.skill_btns["item_box"])
	check(step() == "status_closed", "no cheat: any skill page does step 2")
	await tap(KEY_TAB)
	p.cheat = keep

# criterion 2
func skips() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	# Esc during the pan
	await to_title()
	await play_opening()
	check(main().arrival != null and main().arrival.stage == "pan", "again: the pan")
	await tap(KEY_ESCAPE)
	check(await until(func(): return main().arrival == null), "Esc during the pan ends it")
	await frames(5)
	await check_control("Esc in the pan")
	check(main().menu.current == "" and not paused, "no pause menu")
	# Esc during the reaction
	await to_title()
	await play_opening()
	check(await until(func(): return main().arrival.stage == "talk"), "the reaction")
	await tap(KEY_ESCAPE)
	check(await until(func(): return main().arrival == null), "Esc during the reaction ends it")
	await frames(5)
	await check_control("Esc in the reaction")
	# the opening's skip: straight to control
	await to_title()
	await click(button(main().menu, "Start Game"))
	await tap(KEY_ESCAPE)
	await tap(KEY_Y)
	var o = main().opening
	await click(o.card_btn)
	var seen := false
	for i in 120:
		await process_frame
		if main().arrival != null:
			seen = true
	check(not seen, "a skipped opening has no pan")
	await check_control("skip the opening")
