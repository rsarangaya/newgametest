extends SceneTree
# Needs a window
# Windowed: the guild, first friends and Relationships (M4.6c) with real keys and clicks (Input.parse_input_event): quest 2 "The
# Adventurer's Guild" from the end of the story through the desk to Garrick's scene, its edge cases, the Relationships window (K),
# the save (and old saves), and the livelier hall.
# Run: godot --path godot -s res://tests/friendtest.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const Shops := preload("res://scripts/shops.gd")
const Gear := preload("res://scripts/gear.gd")
const Hall := preload("res://scripts/hall.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://test/friend_out"
var fails := 0
var checks := 0
var main: Node
var p
var g
var I
var hud

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	wipe()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wipe() -> void:
	for f in [SaveGame.PATH, Settings.PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))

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

func key(k: Key, down: bool, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, uni := 0) -> void:
	key(k, true, uni)
	await frames(3)
	key(k, false)
	await frames(3)

func click_at(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(2)

func button(node: Node, text: String) -> Button:
	for b in node.find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
			return b
	return null

func click(text: String, node: Node = null) -> bool:
	await frames(6)
	var b := button(node if node else g, text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return false
	await click_at(b.get_global_rect().get_center())
	await frames(6)
	return true

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	await frames(30)

func enter(id: int) -> void:
	var b: Dictionary = I.buildings[id]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == b.id and not I.busy, 900)
	await frames(10)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(10)

func step() -> String:
	return Quests.tutorial_step(p.quests)

func text_of(node: Node) -> String:
	var s := ""
	for l in node.find_children("*", "Label", true, false):
		s += (l as Label).text + "\n"
	return s

func feed_has(part: String) -> bool:
	for t in p.sys_queue:
		if str(t).contains(part):
			return true
	for it in hud.feed_items:
		if is_instance_valid(it[0]) and ((it[0] as Control).get_child(0) as Label).text.contains(part):
			return true
	return false

func man() -> Node3D:
	return g.onlookers[0]

func man_dist() -> float:
	var d: Vector3 = man().global_position - p.global_position
	return Vector2(d.x, d.z).length()

# 1 = Garrick's body (not just his yaw) is turned straight at the player
func facing_dot() -> float:
	var to: Vector3 = p.global_position - man().global_position
	to.y = 0.0
	var fwd: Vector3 = -man().body.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized().dot(to.normalized())

# Garrick's money covers the cheapest dagger and light piece at the smith and a potion, at today's shop prices
func _pocket_buys() -> void:
	var dagger := 1000000
	var light := 1000000
	for id in Shops.stock("ironhand_smithy"):
		if Gear.wkind(str(id)) == "dagger" and Gear.lv(str(id)) <= 1:
			dagger = mini(dagger, Shops.buy_price(str(id)))
		elif Gear.weight(str(id)) == "light":
			light = mini(light, Shops.buy_price(str(id)))
	var need := dagger + light + Shops.buy_price("potion_hp")
	check(dagger < 1000000 and light < 1000000 and Relations.POCKET >= need and Relations.POCKET < need + 10, "pocket money %d covers dagger %d + light %d + potion %d" % [Relations.POCKET, dagger, light, Shops.buy_price("potion_hp")])

func vet() -> Node:
	return g.veteran

# the tutorial again for a registered player (register is done at once: the card is there); Garrick forgotten
func again() -> void:
	p.quests.active.erase("tut_shop")
	p.quests.done.erase("tut_guild")
	p.relations.erase("garrick")
	man().title = ""
	Quests.accept(p, "tut_guild")

func _run() -> void:
	await frames(60)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	p = main.player
	g = main.guild_node
	I = main.interior_node
	p.cheat = "lucky"
	await quest_path()
	await edge_cases()
	await relationships()
	await saves()
	await the_hall()
	keys_check()
	print("\n%d checks, %d failed" % [checks, fails])
	wipe()
	quit(1 if fails > 0 else 0)

# ---------- criterion 1 ----------

func quest_path() -> void:
	# a new game: the story skipped (Esc through the arrival), then quest 1 by the status window
	main.start_arrival()
	await frames(10)
	await tap(KEY_ESCAPE)
	await until(func() -> bool: return main.arrival == null, 600)
	await frames(10)
	check(Quests.is_active(p.quests, "tut_status"), "new game: A New Life active")
	await tap(KEY_TAB)
	await frames(3)
	await click_at((hud.skill_btns[p.cheat] as Control).get_global_rect().get_center())
	await frames(3)
	await tap(KEY_TAB)
	await frames(10)
	check(Quests.times_done(p.quests, "tut_status") == 1 and Quests.is_active(p.quests, "tut_guild"), "tut_status done, tut_guild given")
	check(step() == "guild_enter" and bool(p.quests.active.tut_guild.track), "step 1, tracked")
	check(hud.tut_text == "Go to the Adventurer's Guild (marked on your map [M])" and hud.banner_rect.has_area(), "banner '%s'" % hud.tut_text)
	var door: Vector3 = I.buildings[0].door_out
	check(hud.quest_target != null and (hud.quest_target as Vector2).distance_to(Vector2(door.x, door.z)) < 1.0, "the map marks the guild door (%s, door %s)" % [hud.quest_target, door])
	check(g.veteran.state == "" and not g.marker.is_visible_in_tree(), "no marker, no scene yet")
	await enter(0)
	check(I.inside == "guild" and step() == "register", "entering by key: step 1 done")
	check(hud.quest_target == null, "the door mark is gone")
	check(g.marker.is_visible_in_tree() and g.marker.position.distance_to(g.receptionist.position + Vector3.UP * 2.55) < 1.0, "the desk marker hangs over the receptionist")
	var y0: float = g.marker.position.y
	check(await until(func() -> bool: return absf(g.marker.position.y - y0) > 0.05, 600), "and bobs")
	check(hud.tut_text == "Talk to the receptionist at the desk", "banner '%s'" % hud.tut_text)
	# register by keys
	var gear0: Dictionary = p.eq.slots.duplicate(true)
	var bag0: String = JSON.stringify(p.inv.to_dict())
	var money0: int = p.money
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await until(func() -> bool: return g.open, 300)
	check(text_of(g.box).contains("I'm Elise."), "she introduces herself")
	await click("Register")
	g.name_edit.grab_focus()
	g.name_edit.select_all()
	await tap(KEY_A, KEY_A)
	await tap(KEY_ENTER)
	check(not text_of(g.box).contains("I'm Elise."), "...only once")
	await click("Touch the crystal")
	await until(func() -> bool: return g.open and g.box.find_child("grade_magic", true, false) != null, 2000)
	await click("Receive guild card")
	check(p.guild.get("rank", "") == "F" and p.stats.cls == "wanderer", "registered: no class")
	check(p.eq.slots == gear0 and JSON.stringify(p.inv.to_dict()) == bag0, "no gear given at the desk")
	check(step() == "veteran" and Relations.known(p, "elise") and int(p.relations.elise.aff) == 1, "step 2 done, Elise an acquaintance")
	check(not g.marker.visible, "the marker is gone")
	await frames(60)
	check(g.open and vet().state == "", "he waits while the card is open")
	var start := man_dist()
	await tap(KEY_ESCAPE)
	check(not g.open, "Esc closes the card")
	check(await until(func() -> bool: return vet().state == "walk", 900), "then Garrick gets up and walks over")
	check(p.ui_lock and vet().scene_on(), "the player is held")
	check(hud.tut_text == "Someone wants a word with you", "banner '%s'" % hud.tut_text)
	var d0 := man_dist()
	main.pause()
	await tap(KEY_ESCAPE if false else KEY_TAB)
	await tap(KEY_M)
	await tap(KEY_I)
	await tap(KEY_J)
	await tap(KEY_K)
	check(main.menu.current == "" and not paused and not hud.ui_open(), "no pause, no window while he walks")
	check(await until(func() -> bool: return vet().state == "talk", 2000), "he arrives")
	check(man_dist() < 2.0 and man_dist() < d0 - 0.5, "close to you (%.1f m, from %.1f)" % [man_dist(), start])
	check(await until(func() -> bool: return facing_dot() > 0.9, 900), "and turns to face you (%.2f)" % facing_dot())
	check(vet().box.visible and vet().box.name_lbl.text == "Garrick" and vet().box.text_lbl.text == Relations.GARRICK_LINES[0], "his first line, name plate")
	check(vet().box.typing(), "typed out")
	main.pause()
	check(main.menu.current == "" and not paused, "no pause menu while he talks")
	await tap(KEY_SPACE)
	check(not vet().box.typing() and vet().line == 0, "Space completes the line")
	await tap(KEY_SPACE)
	check(vet().line == 1, "Space advances")
	await tap(KEY_E)
	await tap(KEY_E)
	check(vet().line == 2, "E completes and advances")
	await tap(KEY_ENTER)
	await click_at(Vector2(640, 300))
	check(vet().line == 3 and p.money == money0, "Enter and a click: the last line, no money yet")
	await tap(KEY_ENTER)
	var xp0: int = p.stats.xp
	await tap(KEY_SPACE)
	await frames(10)
	_pocket_buys()
	check(p.money == money0 + Relations.POCKET, "pocket money %d once (%d -> %d)" % [Relations.POCKET, money0, p.money])
	check(step() == "buy_dagger" and Quests.times_done(p.quests, "tut_guild") == 1 and not Quests.is_active(p.quests, "tut_guild"), "step 3 done, the quest completes and the shopping begins (%s)" % step())
	check(p.stats.xp == xp0 + 10 or p.stats.level > 1, "10 XP (%d -> %d)" % [xp0, p.stats.xp])
	check(feed_has("Received %d gold from Garrick" % Relations.POCKET), "the feed says so")
	check(Relations.known(p, "garrick") and int(p.relations.garrick.aff) == 1, "Garrick an acquaintance")
	check(not p.ui_lock and not vet().scene_on() and not vet().box.visible, "the player is free")
	check(p.st == p.GROUND and hud.tut_text.begins_with("Buy a dagger"), "no jump from the last Space, next banner '%s'" % hud.tut_text)
	check(vet().state == "leaving" or vet().state == "gone", "he heads for the door")
	check(await until(func() -> bool: return vet().state == "gone", 3000) and not man().visible, "and is gone")
	# the desk has its turn-in flow again, he is back at his spot on the next visit
	await leave()
	check(vet().state == "" and man().visible and man().global_position.distance_to(vet().home) < 0.05, "the next visit finds him at his spot")
	check(absf(angle_difference(man().body.face, vet().home_yaw)) < 0.1, "turned as before")
	await enter(0)
	await put(vet().home + Vector3(-1.4, 0, 0), vet().home)
	await frames(5)
	check(man().title == "Garrick" and hud.prompt.contains("Talk to Garrick"), "he can be talked to now ('%s')" % hud.prompt)
	await tap(KEY_E)
	check(man().say.visible and man().say.text == Relations.GARRICK_AFTER.F[0], "with new lines ('%s')" % man().say.text)
	await frames(60)
	check(vet().state == "" and p.money == money0 + Relations.POCKET, "never twice")

# ---------- criterion 2 ----------

func edge_cases() -> void:
	# Esc in the middle of the dialogue
	again()
	await frames(10)
	check(step() == "veteran", "registered: the desk step is done at once, the hall already entered (%s)" % step())
	var money: int = p.money
	check(await until(func() -> bool: return vet().state == "talk", 2000), "the scene runs again")
	await tap(KEY_SPACE)
	await tap(KEY_SPACE)
	await tap(KEY_ESCAPE)
	await frames(10)
	check(p.money == money + Relations.POCKET and Quests.times_done(p.quests, "tut_guild") == 1, "Esc: money once, step done")
	p.quests.active.erase("tut_shop")
	check(not p.ui_lock and vet().state == "gone" and not man().visible and main.menu.current == "" and not paused, "released, he is gone, no pause menu")
	await frames(30)
	check(p.money == money + Relations.POCKET, "still once")
	# Esc during the walk-over
	await leave()
	await enter(0)
	again()
	money = p.money
	check(await until(func() -> bool: return vet().state == "walk", 900), "again: walking")
	await tap(KEY_ESCAPE)
	await frames(10)
	check(p.money == money + Relations.POCKET and not p.ui_lock and not paused and main.menu.current == "", "Esc while he walks: money once, released")
	# leaving (teleport) during the walk-over resets it; it plays again on the next visit
	await leave()
	await enter(0)
	again()
	money = p.money
	check(await until(func() -> bool: return vet().state == "walk", 900), "walking")
	I.leave()
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(10)
	check(vet().state == "" and not p.ui_lock and man().global_position.distance_to(vet().home) < 0.05 and p.money == money and step() == "veteran", "leaving: reset, no money, step open, free")
	check(hud.tut_text == "Someone at the Adventurer's Guild wants a word with you", "outside banner '%s'" % hud.tut_text)
	await enter(0)
	check(await until(func() -> bool: return vet().state == "talk", 2000), "it replays on re-entry")
	p.global_position = Vector3(0, 1, 20)                     # teleported away mid-dialogue
	await until(func() -> bool: return I.inside == "", 600)
	await frames(10)
	check(vet().state == "" and not p.ui_lock and not vet().box.visible and p.money == money and step() == "veteran", "teleport: reset, released, no money")
	# a window open when the step is waiting: he waits for it to close
	await enter(0)
	hud.toggle_bag()
	await frames(90)
	check(vet().state == "", "with the bag open he waits")
	hud.toggle_bag()
	check(await until(func() -> bool: return vet().state == "talk", 2000), "and comes when it is shut")
	for i in Relations.GARRICK_LINES.size():
		await tap(KEY_SPACE)
		await tap(KEY_SPACE)
	await frames(10)
	check(p.money == money + Relations.POCKET and not p.ui_lock, "money once")
	# standing at the desk and at the board: he stops at a free spot nearby
	for spot in [g.desk_spot, g.board_spot]:
		await leave()
		await enter(0)
		await put(spot, g.receptionist.global_position)
		again()
		check(await until(func() -> bool: return vet().state == "talk", 2000), "he reaches you at %s" % [spot.round()])
		var lp: Vector3 = g.get_parent().to_local(man().global_position)
		check(man_dist() < 2.2 and vet()._free(lp), "free spot %.1f m away (%s)" % [man_dist(), lp.snapped(Vector3.ONE * 0.1)])
		await tap(KEY_ESCAPE)
		await frames(10)
	# the quest not active: registering gives no scene and no money (tut_guild done)
	money = p.money
	await leave()
	await enter(0)
	await frames(120)
	check(vet().state == "" and p.money == money and step() == "buy_dagger", "no active step: no scene")

# ---------- criterion 3 ----------

func relationships() -> void:
	await put(g.desk_spot + Vector3(0, 0, 0), g.receptionist.global_position)
	await put(I.rooms.guild.node.to_global(Vector3(0, 0, -2.0)), g.receptionist.global_position)
	await tap(KEY_K)
	check(hud.friends_open and p.ui_lock and Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "K opens: held, mouse free")
	var rows: Array = hud.friendview.rows
	check(rows.size() == 2 and rows[0].name == "rel_elise" and rows[1].name == "rel_garrick", "Elise then Garrick, in meeting order")
	var t := text_of(hud.friendview)
	check(t.contains("Elise") and t.contains("Acquaintance") and t.contains("Registered you at the Adventurer's Guild.") and t.contains("apply for a class"), "her entry and note")
	await click("rel_garrick", hud.friendview)
	t = text_of(hud.friendview)
	check(hud.friendview.sel == "garrick" and t.contains("Congratulated you on registering and gave you pocket money.") and t.contains("Rank C veteran"), "Garrick by mouse")
	await tap(KEY_UP)
	check(hud.friendview.sel == "elise", "Up moves the pick")
	await tap(KEY_TAB)
	await tap(KEY_J)
	await tap(KEY_I)
	await tap(KEY_M)
	check(hud.friends_open and not hud.status_box.visible and not hud.quest_open and not hud.bag_open and not hud.map_open, "no other window over it")
	await tap(KEY_ESCAPE)
	check(not hud.friends_open and not p.ui_lock and main.menu.current == "", "Esc closes, no pause menu")
	await tap(KEY_K)
	await tap(KEY_K)
	check(not hud.friends_open, "K closes")
	await tap(KEY_TAB)
	await tap(KEY_K)
	check(hud.status_box.visible and not hud.friends_open, "K does not open over the status window")
	await tap(KEY_TAB)
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await until(func() -> bool: return g.open, 300)
	await tap(KEY_K)
	check(g.open and not hud.friends_open, "K does not open over the desk window")
	await tap(KEY_ESCAPE)
	await put(I.rooms.guild.node.to_global(Vector3(0, 0, -2.0)), g.receptionist.global_position)
	# the menu button
	await frames(10)
	var b: Array = hud.hits_ui.filter(func(h): return h.kind == "menu" and h.id == "friends")
	check(b.size() == 1, "a fifth round button")
	if b.size() == 1:
		await click_at(b[0].c)
		check(hud.friends_open, "it opens the window")
		await frames(5)
		var b2: Array = hud.hits_ui.filter(func(h): return h.kind == "menu" and h.id == "friends")
		await click_at(b2[0].c)
		check(not hud.friends_open and not p.ui_lock, "and closes it")
	# Brann: a rival after his call-out, a friend after the win
	await leave()
	await enter(2)
	check(await until(func() -> bool: return Relations.known(p, "brann"), 2400), "Brann calls you out: met")
	check(int(p.relations.brann.aff) == -1, "Rival")
	await leave()
	await tap(KEY_K)
	await click("rel_brann", hud.friendview)
	var tb := text_of(hud.friendview)
	check(tb.contains("Rival") and tb.contains("Called you out in The Sleeping Slime."), "Brann listed as Rival")
	await tap(KEY_ESCAPE)
	p.guild["bully"] = "won"
	await tap(KEY_K)
	tb = text_of(hud.friendview)
	check(int(p.relations.brann.aff) == 2 and tb.contains("Friend") and tb.contains("Yielded in the brawl"), "Friend after the win, the note changes")
	await tap(KEY_ESCAPE)
	# the empty state
	var keep: Dictionary = p.relations
	var won: String = p.guild.bully
	p.relations = {}
	p.guild.erase("bully")
	await tap(KEY_K)
	check(hud.friendview.rows.is_empty() and text_of(hud.friendview).contains("You don't know anyone here yet."), "the empty state")
	await tap(KEY_ESCAPE)
	p.relations = keep
	p.guild["bully"] = won

# ---------- criterion 4 ----------

func save_dict() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))

func write_save(d: Dictionary) -> void:
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()

func saves() -> void:
	var rel: Dictionary = p.relations.duplicate(true)
	# a tutorial step in progress travels too
	p.quests.active.erase("tut_shop")
	p.quests.done.erase("tut_guild")
	Quests.accept(p, "tut_guild")
	Quests.flag(p, "guild_enter")
	check(step() == "veteran", "a step open")
	check(SaveGame.save(p), "saved")
	p.relations = {}
	p.quests = Quests.blank()
	check(SaveGame.load_into(p) and Relations.list(p) == ["elise", "garrick", "brann"] and int(p.relations.brann.aff) == 2 and step() == "veteran", "save and load: relations and step")
	check(p.relations.garrick.note == rel.garrick.note and int(p.relations.garrick.n) == int(rel.garrick.n), "the fields survive")
	var text := SaveGame.export_text()
	p.relations = {}
	p.quests = Quests.blank()
	check(SaveGame.import_text(text) == "" and SaveGame.load_into(p) and Relations.list(p).size() == 3 and step() == "veteran", "export and import")
	var good := save_dict()
	for bad in [5, "x", [1], {"elise": 3}, {"elise": {"aff": 4}}, {"elise": {"aff": 0.5}}, {"elise": {"aff": 1, "met": 3}}, {"elise": {"aff": 1, "note": []}}, {"elise": {"aff": 1, "n": "a"}}]:
		var d: Dictionary = good.duplicate(true)
		d.relations = bad
		check(SaveGame.validate(JSON.stringify(d)) == SaveGame.DAMAGED % "relations", "refused: relations %s" % [bad])
	var odd: Dictionary = good.duplicate(true)
	odd.relations["nobody"] = {"aff": 1, "met": "x", "note": "y", "n": 9}
	check(SaveGame.validate(JSON.stringify(odd)) == "", "an unknown id passes")
	write_save(odd)
	SaveGame.load_into(p)
	check(not p.relations.has("nobody") and p.relations.size() == 3, "...and is dropped on load")
	# old saves
	var old: Dictionary = good.duplicate(true)
	old.erase("relations")
	old.guild["bully"] = "won"
	write_save(old)
	check(SaveGame.load_into(p) and Relations.list(p) == ["elise", "brann"] and int(p.relations.brann.aff) == 2, "no relations: Elise and Brann derived")
	var fresh: Dictionary = good.duplicate(true)
	fresh.erase("relations")
	fresh.guild = {}
	fresh.quests = {"done": {"tut_status": 1}, "active": {}}
	fresh["class"] = "wanderer"
	write_save(fresh)
	check(SaveGame.load_into(p) and Quests.is_active(p.quests, "tut_guild") and step() == "guild_enter" and p.relations.is_empty(), "unregistered, tut_status done: tut_guild given")
	var reg: Dictionary = fresh.duplicate(true)
	reg.guild = {"rank": "F", "name": "A", "points": 0}
	write_save(reg)
	check(SaveGame.load_into(p) and not Quests.is_active(p.quests, "tut_guild") and Quests.times_done(p.quests, "tut_guild") == 0, "a registered save does not")
	var classed: Dictionary = fresh.duplicate(true)
	classed["class"] = "mage"
	write_save(classed)
	check(SaveGame.load_into(p) and not Quests.is_active(p.quests, "tut_guild"), "a classed one does not either")
	var no_tut: Dictionary = fresh.duplicate(true)
	no_tut.quests = {}
	write_save(no_tut)
	check(SaveGame.load_into(p) and not Quests.is_active(p.quests, "tut_guild"), "nor one that never did tut_status")
	var done: Dictionary = fresh.duplicate(true)
	done.quests = {"done": {"tut_status": 1, "tut_guild": 1}}
	write_save(done)
	check(SaveGame.load_into(p) and not Quests.is_active(p.quests, "tut_guild"), "nor one that finished it")

# ---------- criterion 5 ----------

func the_hall() -> void:
	var r: Dictionary = I.rooms.guild
	var new: Array = []
	for d in Hall.PEOPLE:
		var found: Array = r.people.filter(func(s): return s.title == d.title)
		if found.size() == 1:
			new.append([d, found[0]])
	check(new.size() == 5, "5 new people")
	var races: Array = []
	var clips: Array = []
	for n in new:
		var s: Node3D = n[1]
		if s.race != "":
			races.append(s.race)
			check(s.body.skel.get_children().any(func(c): return c is BoneAttachment3D), "%s (%s) dressed" % [s.title, s.race])
		clips.append(s.loop_clip)
		check(s.lines is Dictionary and s.lines.has("default") and s.lines.has("F") and s.lines.has("E"), "%s: rank lines" % s.title)
	check(races.has("elf") and (races.has("dwarf") or races.has("cat") or races.has("wolf")), "an elf and a dwarf or beastfolk %s" % [races])
	check(clips.count("Idle_Talking") == 2 and clips.has("Consume") and clips.count("Idle") == 2, "the clips %s" % [clips])
	var seated: int = r.people.filter(func(s): return s.loop_clip == "Sitting_Talking").size()
	var total: int = r.people.filter(func(s): return not g.onlookers.has(s)).size() + 1 + g.onlookers.size()
	check(total <= 11 and seated == 3, "%d characters in the hall (%d seated)" % [total, seated])
	# nobody on the door, desk, board spot or crystal
	var keep_out := {"door": r.node.to_global(r.exit), "entry": r.node.to_global(r.entry), "desk": g.desk_spot, "board": g.board_spot, "crystal": g.crystal.global_position}
	var close: Array = []
	for n in new:
		for k in keep_out:
			var at: Vector3 = keep_out[k]
			var dist := Vector2(n[1].global_position.x - at.x, n[1].global_position.z - at.z).length()
			if dist < 0.9:
				close.append("%s on %s %.2f" % [n[1].title, k, dist])
	check(close.is_empty(), "no one on the door, desk, board spot or crystal %s" % [close])
	var talkers: Array = r.chatter.talkers
	check(talkers[0] != null and talkers[1] != null and talkers[0].global_position.distance_to(talkers[1].global_position) < 1.6, "the arguers stand together")
	await enter(0)
	await put(r.node.to_global(Vector3(-2.0, 0, -0.5)), r.node.to_global(Vector3(-5.0, 0, 0.3)))
	var heard := [{}, {}]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 40000 and (heard[0].size() == 0 or heard[1].size() == 0):
		for i in 2:
			if talkers[i].say_t > 0.0:
				heard[i][talkers[i].say.text] = true
		await process_frame
	check(heard[0].size() > 0 and heard[1].size() > 0, "they trade lines while you are near (%s)" % [heard])
	# far away they are quiet
	await put(r.node.to_global(Vector3(6.0, 0, -5.0)), r.node.to_global(Vector3(0, 0, 0)))
	await frames(10)
	for i in 2:
		talkers[i].say_t = 0.0
	r.chatter.argue_t = 0.0
	p.global_position = r.node.to_global(Vector3(30, 0.1, 0))
	Hall.tick(r, p, 0.1)
	check(talkers[0].say_t <= 0.0 and talkers[1].say_t <= 0.0, "not while you are more than 12 m off")
	await put(r.node.to_global(Vector3(0, 0, -3)), r.node.to_global(Vector3(0, 0, 3)))
	# talk to one of the new ones
	var dwarf: Node3D = r.people.filter(func(s): return s.title == "the dwarf by the barrel")[0]
	await put(r.node.to_global(Vector3(5.4, 0, -0.1)), dwarf.global_position)
	await frames(5)
	check(hud.prompt.contains("Talk to the dwarf"), "prompt '%s'" % hud.prompt)
	await tap(KEY_E)
	check(dwarf.say_t > 0.0, "he answers")
	# the board key still opens the board, not a chat with the reader beside it
	await put(g.board_spot, g.qb_pos)
	await frames(5)
	check(hud.prompt.contains("Quest board"), "board prompt '%s'" % hud.prompt)
	await tap(KEY_E)
	await frames(5)
	var readers: Array = r.people.filter(func(s): return g.beside.has(s))
	check(readers.size() == 2 and hud.shop_open and readers.all(func(s): return s.say_t <= 0.0), "two read the board; E there opens it, neither butts in")
	await tap(KEY_ESCAPE)
	await leave()

# the friends key is K and moves aside when something else already had K
func keys_check() -> void:
	check(Settings.keys.friends == KEY_K, "K by default")
	var cf := ConfigFile.new()
	cf.set_value("keys", "bag", KEY_K)
	cf.save(Settings.PATH)
	Settings.load_file()
	check(Settings.keys.bag == KEY_K and Settings.keys.friends != KEY_K and Settings.clash("friends", Settings.keys.friends) == "", "K taken by hand: it moves to %s" % OS.get_keycode_string(Settings.keys.friends))
	Settings.defaults()
