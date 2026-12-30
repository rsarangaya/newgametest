extends SceneTree
# Needs a window
# Windowed: plays the guild registration with real key presses and mouse clicks (Input.parse_input_event): walk up to the desk,
# E to talk, Register, type a name, touch the crystal (eight skill grades, one awakened), take the card, then (level and skill set
# by the debug actions) apply as a Swordsman, read the guild card and the system messages, talk again, Esc out, and a save/load round trip
# (the real save file is backed up and put back). Screenshots go to <dir>.
# Run: godot --path godot -s res://tests/guildtest.gd -- <dir>
const Classes := preload("res://scripts/classes.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Skills := preload("res://scripts/skills.gd")
const Quests := preload("res://scripts/quests.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://guild"
var fails := 0
var main: Node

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

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true).timeout

func find_button(text: String) -> Button:
	for b in main.guild_node.find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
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
	await wait(0.15)
	var b := find_button(text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return false
	await click_at(b.get_global_rect().get_center())
	await wait(0.3)
	return true

func key(k: Key, down := true, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, uni := 0) -> void:
	key(k, true, uni)
	await process_frame
	key(k, false)
	await wait(0.1)

func board_button(text: String) -> Button:
	for b in main.hud_node.boardview.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null

func guild_text(g: Node) -> String:
	var s := ""
	for l in g.box.find_children("*", "Label", true, false):
		s += (l as Label).text + "\n"
	return s

func board_text() -> String:
	var s := ""
	for l in main.hud_node.boardview.find_children("*", "Label", true, false):
		s += (l as Label).text + "\n"
	return s

func go_to_board(p: Node3D, g: Node) -> void:
	p.global_position = g.board_spot + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to: Vector3 = g.qb_pos - p.global_position
	p.yaw = atan2(-to.x, -to.z)
	await wait(0.5)

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	var S = load("res://scripts/settings.gd")       # default keys, whatever this machine's settings say (not saved)
	S.defaults()
	S.apply_keys()
	var g = main.guild_node
	var p = main.player
	p.play.hits = 220                                  # a seasoned fighter: the crystal should flare
	p.play.kills = 45
	p.play.blocks = 60
	check(p.stats.cls == "wanderer" and not g.registered(), "starts as an unregistered Wanderer")
	# in through the guild hall's front door, then walk up to the desk
	var I = main.interior_node
	var hall: Dictionary = I.buildings[0]
	# M4.8r: one door on the front (the kit's own doorway a metre to the side is walled up), and a notice board for a quest board
	var walls: Array = I.find_children("doorway_wall*", "MeshInstance3D", true, false)
	var walled: bool = walls.any(func(w):
		var d: Vector3 = w.global_position - hall.door_out
		var across := Vector3(hall.face_out.z, 0, -hall.face_out.x)
		return d.length() < 4.0 and absf(absf(d.dot(across)) - 0.35) < 0.1)
	check(walls.size() == 2 and walled and I.buildings[0].kit == "house_hall", "the guild and shop kit doorways are walled up (%d)" % walls.size())
	var boards: Array = main.find_children("quest_board*", "MeshInstance3D", true, false)
	check(boards.size() == 1 and boards[0].mesh.get_surface_count() == 1, "the quest board is one notice-board mesh")
	p.global_position = hall.door_out + hall.face_out * 1.0 + Vector3.UP * 0.2
	p.yaw = atan2(hall.face_out.x, hall.face_out.z)
	await wait(0.5)
	await tap(KEY_E)
	await wait(1.0)
	check(I.inside == "guild", "entered the guild hall")
	var start: Vector3 = p.global_position
	var to: Vector3 = g.desk_spot - start
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.25
	await wait(0.5)
	await shot("01_guild_hall")
	key(KEY_W, true)
	var t0 := Time.get_ticks_msec()
	while not g._near() and Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	key(KEY_W, false)
	# E typed while the bag is open (its search box) must not talk to the receptionist
	await wait(0.4)
	await tap(KEY_I)
	await wait(0.2)
	check(main.hud_node.bag_open, "the bag opens at the desk")
	await tap(KEY_E)
	await wait(0.2)
	check(not g.open, "E with the bag open does not start the registration")
	await tap(KEY_I)
	await wait(0.4)
	await wait(0.6)
	check(g._near(), "walked up to the desk")
	check(main.hud_node.prompt.contains("Talk to the receptionist"), "prompt shown: '%s'" % main.hud_node.prompt)
	await shot("02_prompt")
	# the quest board before registering: the window sends you to the receptionist, nothing can be taken
	var hud = main.hud_node
	await go_to_board(p, g)
	check(g._at_board() and hud.prompt.contains("Quest board"), "at the board the prompt reads Quest board: '%s'" % hud.prompt)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.shop_open and hud.service == hud.boardview and hud.boardview.is_open and p.ui_lock and Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "E at the board opens the board window: frozen, mouse free")
	check(board_text().contains("Register with the receptionist first") and board_button("Accept") == null, "unregistered: it says to register and lists nothing")
	check(Quests.accept(p, "herbs") != "" and not Quests.is_active(p.quests, "herbs"), "...and a quest cannot be taken")
	await shot("02b_board_unregistered")
	await tap(KEY_E)
	await wait(0.3)
	check(not hud.shop_open and not p.ui_lock, "E again closes the board window")
	await tap(KEY_E)
	await wait(0.3)
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(not hud.shop_open and not p.ui_lock, "Esc closes it too")
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	await wait(0.4)
	await tap(KEY_E)
	await wait(0.3)
	check(g.open and p.ui_lock and Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "E opens the receptionist's window, controls locked, mouse free")
	await shot("03_welcome")
	key(KEY_W, true)                                   # can't walk away while talking
	var before: Vector3 = p.global_position
	await wait(0.5)
	key(KEY_W, false)
	check(p.global_position.distance_to(before) < 0.05, "no walking while the window is open")
	await click("Register")
	check(g.name_edit != null, "asks for a name")
	g.name_edit.grab_focus()
	await tap(KEY_A, KEY_A)                            # select-all is on focus, so typing replaces "Traveller"
	for c in "ria":
		await tap(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))
	await shot("04_name")
	check(g.name_edit.text == "Aria", "typed the name (got '%s')" % g.name_edit.text)
	await click("Continue")
	check(p.player_name == "Aria", "name kept")
	await click("Touch the crystal")
	check(g.reading >= 0.0 and not g.panel.visible, "the crystal starts reading")
	await wait(1.6)
	await shot("05_reading")
	await wait(1.7)
	await shot("06_flare")
	print("aptitude: ", g.apt, "  best ", g._best())
	check(g.flared, "the crystal flared with the best grade (%s)" % g._best())
	var said := 0
	for o in g.onlookers:
		if o.say_t > 0.0:
			said += 1
	await wait(1.2)
	for o in g.onlookers:
		if o.say_t > 0.0:
			said += 1
	check(said >= 2, "onlookers react")
	await shot("07_onlookers")
	await wait(1.0)
	check(g.open and g.box.find_child("grade_sword", true, false) != null and g.box.find_child("awakened", true, false) != null, "the appraisal lists the skill grades and the awakened one")
	await shot("08_appraisal")
	var body0: String = p.eq.get_id("body")
	await click("Receive guild card")
	check(p.stats.cls == "wanderer" and p.guild.get("rank", "") == "F" and p.guild.get("name", "") == "Aria", "registered: still an Adventurer, rank F, card in Aria's name")
	check(p.eq.get_id("body") == body0 and p.eq.get_id("main") == "wanderer_sword", "no class gear is given")
	await shot("09_card")
	await click("Close")
	var dbg: Control = main.hud_node.debugview
	dbg.act_level(5)
	dbg.act_skill("sword", 3)
	await tap(KEY_E)
	await wait(0.3)
	await click("Apply for a class")
	await click("apply_swordsman")
	await click("Yes, become a Swordsman")
	check(p.stats.cls == "swordsman" and p.eq.get_id("main") == "iron_sword" and p.eq.get_id("body") == body0 and p.inv.count("wanderer_sword") == 1, "applied: Swordsman, his own sword on (the Wanderer sword is kept), no armour set")
	await wait(0.2)
	check(main.hud_node.feed_items.size() >= 2, "system messages in the feed (%d)" % main.hud_node.feed_items.size())
	await shot("10_card")
	await click("Close")
	check(not g.open and not p.ui_lock, "Close gives the controls back")
	await wait(0.3)
	check(main.hud_node.prompt.contains("Guild card"), "the prompt now offers the guild card")
	await tap(KEY_E)
	await wait(0.3)
	check(g.open, "E again shows the card")
	await shot("11_card_again")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(not g.open and not paused, "Esc closes the window without pausing the game")
	# the quest board when registered: take the herbs job with the mouse, hand it in at the desk
	await go_to_board(p, g)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.is_open and hud.boardview.ids().filter(func(i): return not str(i).begins_with("c_")) == ["herbs"] and hud.boardview.sel == "herbs", "registered: the board lists the herbs job, picked")
	check(board_text().contains("HEALING HERBS") and board_text().contains("40 G") and board_button("Accept") != null, "...with its text, reward and an Accept button")
	await shot("10b_board")
	var ab := board_button("Accept")
	await click_at(ab.get_global_rect().get_center())
	await wait(0.3)
	check(Quests.is_active(p.quests, "herbs") and board_button("Taken") != null and board_text().contains("Quest accepted"), "Accept takes it: the button says Taken")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(not hud.shop_open and not p.ui_lock, "Esc closes the board")
	p.inv.add("healing_herb", 5)
	await wait(0.6)
	check(Quests.ready(p.quests, "herbs"), "5 herbs in the bag: the job is ready")
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	await wait(0.4)
	var money0: int = p.money
	await tap(KEY_E)
	await wait(0.3)
	check(g.open and p.money == money0 + 40 and int(p.guild.points) == 5 and p.inv.count("healing_herb") == 0, "the receptionist pays the job at once: +40 G, 5 points, herbs taken (%d G)" % (p.money - money0))
	check(Quests.times_done(p.quests, "herbs") == 1 and not Quests.is_active(p.quests, "herbs"), "...done once")
	var card_txt := ""
	for l in g.box.find_children("*", "Label", true, false):
		card_txt += (l as Label).text + "\n"
	check(card_txt.contains("Guild points:  5") and card_txt.contains("job done"), "the card shows 5 guild points and her line")
	await shot("10c_turn_in")
	check(not card_txt.contains("Titles:"), "no title earned: the card has no Titles line")
	p.guild["titles"] = ["Tavern Brawler"]                                     # M4.4b: a title earned in play (bully.gd)
	g._card("Here is your card.")
	card_txt = ""
	for l in g.box.find_children("*", "Label", true, false):
		card_txt += (l as Label).text + "\n"
	check(card_txt.contains("Titles:  Tavern Brawler"), "a title earned: the card shows 'Titles:  Tavern Brawler'")
	p.guild.erase("titles")
	g._card("Here is your card.")
	card_txt = ""
	for l in g.box.find_children("*", "Label", true, false):
		card_txt += (l as Label).text + "\n"
	check(not card_txt.contains("Titles:"), "...and the line is gone when the list is empty or missing")
	p.guild["titles"] = []
	g._card("Here is your card.")
	card_txt = ""
	for l in g.box.find_children("*", "Label", true, false):
		card_txt += (l as Label).text + "\n"
	check(not card_txt.contains("Titles:"), "...an empty list shows no line either")
	p.guild.erase("titles")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	money0 = p.money
	await tap(KEY_E)
	await wait(0.3)
	check(p.money == money0 and int(p.guild.points) == 5 and g.open, "talking again pays nothing more")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	await go_to_board(p, g)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.ids().filter(func(i): return not str(i).begins_with("c_")) == ["herbs", "slime_farm"], "the board now offers herbs again and the slime job: %s" % str(hud.boardview.ids()))
	await tap(KEY_ESCAPE)
	await wait(0.3)
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	await wait(0.3)
	await tap(KEY_TAB)
	await wait(0.3)
	await shot("12_status")
	check(main.hud_node.status_lines.text.contains("Rank F Novice") and main.hud_node.status_lines.text.contains("/ 100 to E"), "status window shows the guild rank and the points to the next")
	await tap(KEY_TAB)
	# M4.3a: handing in the goblin scouts adds the reveal line and the feed names the new place; the other jobs have none
	for id in ["slime_farm", "delivery", "cave_rats"]:
		p.quests.done[id] = 1
	check(Quests.accept(p, "goblin_scouts") == "", "the scouts job is taken (the chain is done up to the cave)")
	p.quest_kill("goblin")
	p.quest_kill("goblin_scout")
	p.quest_kill("goblin_scout")
	check(not Quests.ready(p.quests, "goblin_scouts"), "2 scouts and a plain goblin: not ready")
	p.quest_kill("goblin_scout")
	check(Quests.ready(p.quests, "goblin_scouts"), "3 scouts: ready")
	p.sys_queue.clear()
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	await wait(0.4)
	var m1: int = p.money
	var pt1: int = int(p.guild.points)
	await tap(KEY_E)
	await wait(0.3)
	var rtxt := ""
	for l in g.box.find_children("*", "Label", true, false):
		rtxt += (l as Label).text + "\n"
	check(p.money == m1 + 100 and int(p.guild.points) == pt1 + 45, "the scouts job pays 100 G and 45 points (%d G, %d points)" % [p.money - m1, int(p.guild.points) - pt1])
	check(rtxt.contains("crude map") and rtxt.contains("goblin den") and rtxt.contains("exam"), "the receptionist adds the reveal line")
	var said_den := false
	for it in hud.feed_items:                              # the HUD takes the queue at once
		if ((it[0] as Control).get_child(0) as Label).text.contains("New place: Goblin Den"):
			said_den = true
	check(said_den, "the feed says New place: Goblin Den")
	await shot("12b_reveal")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	# M4.3b: the E-rank exam handed in: rank E, her congratulation, the feed, the card and the status window
	p.guild["points"] = 100
	check(Quests.accept(p, "exam_e") == "", "the exam is taken (100 points, scouts done)")
	Quests.on_talk(p, "examiner")
	for i in 5:
		p.quest_kill("den_goblin")
	p.quest_kill("goblin_chief")
	check(Quests.ready(p.quests, "exam_e") and p.guild.rank == "F", "the exam ready, still rank F")
	p.sys_queue.clear()
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	await wait(0.4)
	var m2: int = p.money
	await tap(KEY_E)
	await wait(0.3)
	var etxt := ""
	for l in g.box.find_children("*", "Label", true, false):
		etxt += (l as Label).text + "\n"
	check(p.guild.rank == "E" and p.money == m2 + 150 and int(p.guild.points) == 120, "the exam: rank E, +150 G, 120 points (%s, %d G)" % [str(p.guild.rank), p.money - m2])
	check(etxt.contains("Congratulations") and etxt.contains("rank E") and etxt.contains("Apprentice"), "her line congratulates on rank E")
	check(etxt.contains("Rank:  E  Apprentice"), "the card shows 'Rank: E Apprentice'")
	var said_up := false
	for it in hud.feed_items:
		if ((it[0] as Control).get_child(0) as Label).text.contains("Rank up: E"):
			said_up = true
	check(said_up, "the feed says Rank up: E")
	var cover := false
	if hud.feed.visible:
		for it in hud.feed_items:
			if (it[0] as Control).get_global_rect().intersects(g.panel.get_global_rect()):
				cover = true
	check(not cover and hud.feed_items.size() >= 2, "the feed boxes (%d) never cover the open guild panel" % hud.feed_items.size())
	await shot("12c_rank_e")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(hud.feed.visible and hud.feed_items.size() >= 2 and float(hud.feed_items[0][1]) > 1.0, "the window closed: the held messages show, with their time left")
	await tap(KEY_TAB)
	await wait(0.3)
	check(main.hud_node.status_lines.text.contains("Rank E Apprentice") and main.hud_node.status_lines.text.contains("/ 400 to D"), "the status window shows the guild rank E and the points to D")
	await tap(KEY_TAB)
	await wait(0.2)
	# class upgrade at the guild: too low a level shows the paths; at class level 15 "Become Knight"
	p.stats.class_levels.swordsman.lv = 14
	g.talk()
	await wait(0.3)
	await click("Class upgrade")
	await wait(0.2)
	check(g.open and find_button("Become Knight") == null and g.box.find_child("up_knight", true, false) != null, "at class Lv 14: the upgrades are shown but locked")
	check("class level 15" in guild_text(g), "...and the receptionist or the panel says 15")
	# M4.4a: class level 15 alone is not enough: rank D and the class trial are needed too (rank is E here)
	p.stats.class_levels.swordsman.lv = 15
	g.talk()
	await wait(0.3)
	check("an upgrade needs rank D." in guild_text(g), "level met, rank E: the receptionist says the upgrade needs rank D")
	await click("Class upgrade")
	await wait(0.2)
	var rl: Label = g.box.find_child("req_level", true, false)
	var rr: Label = g.box.find_child("req_rank", true, false)
	var rt: Label = g.box.find_child("req_trial", true, false)
	check(rl != null and rr != null and rt != null and rl.text.begins_with("[x]") and rr.text.begins_with("[ ]") and rt.text.begins_with("[ ]"), "the upgrade window lists level (ticked), rank and trial (crossed)")
	check(find_button("Become Knight") == null, "rank E: no Become button")
	await shot("13a_upgrade_blocked")
	p.guild["rank"] = "D"
	g.talk()
	await wait(0.3)
	check("first pass your class trial: Corwin" in guild_text(g), "level and rank met, trial not done: the receptionist names the trial's mentor")
	await click("Class upgrade")
	check(find_button("Become Knight") == null and (g.box.find_child("req_rank", true, false) as Label).text.begins_with("[x]") and (g.box.find_child("req_trial", true, false) as Label).text.begins_with("[ ]"), "rank D, no trial: still no Become button, rank ticked")
	p.quests.done["trial_adv"] = 1
	g.talk()
	await wait(0.3)
	check("high enough for an upgrade. Shall we" in guild_text(g), "all met: the receptionist offers the upgrade")
	await click("Class upgrade")
	await wait(0.2)
	check((g.box.find_child("req_trial", true, false) as Label).text.begins_with("[x]"), "all three rows ticked")
	await shot("13_upgrade")
	await click("Become Knight")
	await wait(0.3)
	check(p.stats.cls == "knight" and p.stats.has_passive("battle_spirit") and (p.stats.weapon_kind == "greatsword" or p.stats.weapon_kind == "sword"), "promoted: Knight, keeps Battle Spirit, the sword is kept or the greatsword is taken")
	check(p.arts_bar().size() == 6 + p.skill_nodes.size() and p.skill_nodes.size() == 1 and p.arts_bar()[0][0] == "power_slash", "the Knight keeps the Swordsman's arts (hotbar of 6, the awakened art after them)")
	await shot("14_knight")
	await click("Close")
	await wait(0.6)
	await shot("15_knight_hotbar")
	# save and load: back up the real save first
	var path := ProjectSettings.globalize_path(SaveGame.PATH)
	var had := FileAccess.file_exists(SaveGame.PATH)
	var backup := FileAccess.get_file_as_bytes(SaveGame.PATH) if had else PackedByteArray()
	var apt0: Dictionary = p.guild.get("skill_apt", {}).duplicate()
	var seed0: int = int(p.guild.get("apt_seed", -1))
	check(seed0 >= 0 and apt0.size() == 8 and apt0 == Skills.aptitude(seed0, p.guild.get("nudges", {})), "the card holds the crystal seed and its grades (no stats or play counters in them)")
	SaveGame.save(p)
	p.stats.cls = "wanderer"
	p.guild = {}
	p.player_name = ""
	SaveGame.load_into(p)
	check(p.stats.cls == "knight" and p.guild.get("rank", "") == "D" and p.player_name == "Aria" and int(p.quests.done.get("trial_adv", 0)) == 1, "save and load keep the class, name, card and the rank (D after the upgrade test) and the trial done")
	check(p.guild.get("skill_apt", {}) == apt0 and int(p.guild.get("apt_seed", -2)) == seed0, "save and load keep the grades and the seed")
	g.apt = {}
	g._touch()                                          # a second touch of the crystal (after the reload) reads the same grades
	check(g.apt == apt0 and int(p.guild.apt_seed) == seed0, "a second crystal touch does not reroll")
	# an old save (version 3, the Knight was a first class) comes back as a Swordsman with its level
	var f3 := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var d3: Dictionary = JSON.parse_string(f3.get_as_text())
	f3.close()
	d3.version = 3
	d3["class"] = "knight"
	d3.class_levels = {"knight": {"lv": 7, "xp": 0}, "warrior": {"lv": 3, "xp": 0}}
	f3 = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f3.store_string(JSON.stringify(d3))
	f3.close()
	SaveGame.load_into(p)
	check(p.stats.cls == "swordsman" and p.stats.class_level() == 7, "an old Knight save loads as a Swordsman, class Lv 7")
	if had:
		var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(path)
	print("guild test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
