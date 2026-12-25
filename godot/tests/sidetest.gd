extends SceneTree
# Side quests (M4.7a) with real keys and clicks (Input.parse_input_event): "The Vanishing Flour" both ways, "A Letter for Tomas" (unread,
# read and told, read and kept quiet), the talk window's rules and layout, save and load, old saves, the board and the menu board.
# Run: godot --headless --path godot -s res://tests/sidetest.gd
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const Sides := preload("res://scripts/sidequests.gd")
const Screen := preload("res://scripts/screen.gd")
const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")

var fails := 0
var checks := 0
var main: Node
var p
var hud
var I
var side

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 1500) -> bool:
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
	await frames(4)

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
	await frames(3)

# a new game in the test save: a registered adventurer on the square
func boot(load_save := false) -> void:
	if main != null:
		main.queue_free()
		await frames(5)
		Engine.set_meta("boot", "load" if load_save else "title")
	if not load_save:
		for f in [SaveGame.PATH, Settings.PATH]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(20)
	root.size = Vector2i(1280, 720)                      # main sets its own: the layout checks are at 720p
	await frames(20)
	p = main.player
	hud = main.hud_node
	I = main.interior_node
	side = main.side_node
	hud.playing = true
	hud.hint_t = 0.0
	if not load_save:
		p.guild = {"name": "Tester", "rank": "F", "points": 0}
		p.money = 100
		p.quest_rev += 1
	await frames(5)

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z), z)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.15
	await frames(40)

func stall(x: float, z: float) -> Vector3:
	var v := Sides.stall_at(x, z)
	return ground(v.x, v.z)

func at_marta() -> void:
	await put(stall(0.0, 2.1), stall(0.0, 0.0))

func at_lina() -> void:
	await put(ground(Sides.LINA_AT.x + 0.3, Sides.LINA_AT.y + 1.8), ground(Sides.LINA_AT.x, Sides.LINA_AT.y))

func at_hideout() -> void:
	await put(ground(Sides.HIDEOUT.x, Sides.HIDEOUT.y + 1.8), ground(Sides.HIDEOUT.x, Sides.HIDEOUT.y))

func tv() -> Control:
	return hud.talkview

# the talk window is up, its opening guard over and its line typed out
func ready_talk() -> bool:
	var ok := await until(func() -> bool: return hud.talk_open and tv().age_open > 0.25, 600)
	if ok:
		tv().box.finish()
		await frames(8)
	return ok

# E next to whoever it is, then the window ready
func talk() -> bool:
	await frames(6)
	await tap(KEY_E)
	return await ready_talk()

func shut() -> void:
	while hud.talk_open:
		await tap(KEY_ESCAPE)
	await frames(8)

func held_ok(what: String) -> void:
	check(not hud.talk_open and not p.ui_lock and not hud.ui_open(), "%s: the window is closed and you are free" % what)

func options() -> Array:
	var out: Array = []
	for o in tv().page.get("options", []):
		out.append(str(o.text))
	return out

func head_point(node: Node3D, h: float) -> Vector2:
	return root.get_camera_3d().unproject_position(node.global_position + Vector3.UP * (h - 0.1))

# the box on screen of a mesh or a Label3D
func shown_rect(cam: Camera3D, v: VisualInstance3D) -> Rect2:
	var bb := v.get_aabb()
	var out := Rect2()
	for i in 8:
		var q: Vector3 = v.global_transform * bb.get_endpoint(i)
		if cam.is_position_behind(q):
			return Rect2()
		var at := cam.unproject_position(q)
		out = Rect2(at, Vector2.ZERO) if i == 0 else out.expand(at)
	return out

# the M4.6f rules for the talk window: who is talked to and you stand above the box, the head on screen, nothing of the HUD under it
func layout(node: Node3D, h: float, label: String) -> void:
	await frames(40)
	var cam := root.get_camera_3d()
	var vs := root.get_visible_rect().size
	var box: Rect2 = tv().box.get_global_rect()
	var panel: Rect2 = tv().panel.get_global_rect() if tv().panel.visible else Rect2()
	var them := Screen.body_rect(cam, node, h)
	var me := Screen.body_rect(cam, p)
	var head := head_point(node, h)
	check(them.has_area() and them.end.y <= box.position.y, "%s: the talker stands above the box (%.0f / %.0f)" % [label, them.end.y, box.position.y])
	check(me.end.y <= box.position.y, "%s: you stand above the box (%.0f / %.0f)" % [label, me.end.y, box.position.y])
	check(Rect2(Vector2.ZERO, vs).has_point(head), "%s: the talker's head is on screen (%s)" % [label, str(head.round())])
	var rects: Dictionary = hud.ui_rects()
	var covered := ""
	for n in rects:
		if (rects[n] as Rect2).has_point(head):
			covered += n + " "
	check(covered == "", "%s: no panel covers the talker's head (%s)" % [label, covered])
	check(not me.has_point(head), "%s: the talker is not hidden behind you (%s / %s)" % [label, str(head.round()), str(me)])
	var clash := ""
	for n in rects:
		if n == "window" or n == "talk_options":
			continue
		for w in [box, panel]:
			if w.has_area() and (rects[n] as Rect2).intersects(w):
				clash += n + " "
	check(clash == "", "%s: the window is clear of the HUD (%s)" % [label, clash])
	if panel.has_area():
		check(not panel.intersects(them), "%s: the options do not cover the talker (%s / %s)" % [label, str(panel), str(them)])
		check(not panel.intersects(me), "%s: the options do not cover you (%s / %s)" % [label, str(panel), str(me)])
		var inside := true
		for r in tv().rows:
			inside = inside and panel.encloses((r as Control).get_global_rect())
		check(inside, "%s: the options are inside their panel" % label)
	check(not hud.quest_box.visible, "%s: the tracker is hidden" % label)
	var blocked := ""
	var lens: float = cam.global_position.distance_to(node.global_position)
	for s in get_nodes_in_group("standee"):
		var other := s as Node3D
		if other == node or not other.is_visible_in_tree() or cam.global_position.distance_to(other.global_position) > lens:
			continue
		var r := Screen.body_rect(cam, other)
		if r.has_area() and (r.has_point(head) or r.get_area() > vs.x * vs.y * 0.2):
			blocked += str(other.get("title")) + " "
	check(blocked == "", "%s: nobody else is in front of the talker or filling the view (%s)" % [label, blocked])

func relation(id: String) -> int:
	return int(p.relations[id].aff) if p.relations.has(id) else -99

func rats() -> Array:
	return side.rats.filter(func(m): return is_instance_valid(m) and m.alive())

# kills the flour rats by attack input: each is put in front of you and hit (1 HP left, so one blow)
func kill_rats() -> void:
	p.stats.full()
	for i in 6:
		var left := rats()
		if left.is_empty():
			return
		var m: Node3D = left[0]
		p.stats.full()
		await put(stall(0.0, -3.2), stall(0.0, -5.0))
		for tries in 40:
			if not is_instance_valid(m) or not m.alive():
				break
			m.stats.hp = 1.0
			m.global_position = p.global_position + Basis(Vector3.UP, p.yaw) * Vector3.FORWARD * 1.0
			m.velocity = Vector3.ZERO
			p.stats.full()
			await tap(KEY_F)
			await frames(20)

func reload() -> void:
	check(SaveGame.save(p), "saved")
	await boot(true)
	await frames(40)

func _run() -> void:
	await board_rules()
	await flour_chase()
	await flour_feed()
	await letter_unread()
	await letter_read("tell")
	await letter_read("silent")
	await window_rules()
	await passer_by()
	await old_save()
	await menu_board()
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)

# ---------- the board never shows them ----------

func board_rules() -> void:
	await boot()
	var bad := ""
	for rank in ["F", "E", "D", "A"]:
		for id in Quests.board(p.quests, rank, 1000):
			if Quests.is_side(str(id)):
				bad += str(id) + " "
		for e in Quests.listing(p.quests, rank, 1000):
			if Quests.is_side(str(e.id)):
				bad += str(e.id) + " "
	check(bad == "" and Quests.DEFS.has("flour") and Quests.DEFS.has("letter"), "side quests are never on the board (%s)" % bad)
	check(Quests.can_accept(p.quests, "flour", "") == "", "a side quest needs no rank")

# ---------- flour ----------

func flour_start(label: String) -> void:
	await boot()
	await at_marta()
	check(await talk(), label + ": E next to Marta opens the talk window")
	check(options() == ["Accept", "Not now"], label + ": she offers the job (%s)" % str(options()))
	check(p.ui_lock and Input.MOUSE_MODE_VISIBLE == load("res://scripts/pointer.gd").mode(), label + ": you are held and the mouse is free")
	await layout(side.people.marta, 1.7, label + " offer")
	await tap(KEY_1)
	check(Quests.is_active(p.quests, "flour"), label + ": accepted by key 1")
	await shut()
	held_ok(label + " after accept")
	# the two clue spots
	for k in 2:
		var spot: Vector2 = Quests.objectives("flour")[0].spots[k]
		await put(ground(spot.x, spot.y), stall(0.0, 0.0))
		await frames(10)
		await tap(KEY_E)
	check(Quests.current(p.quests, "flour") == 1, label + ": both clue spots read")
	check(await until(func() -> bool: return rats().size() == 3, 300), label + ": three rats come out behind the stall")
	var clear := true
	for m in rats():
		clear = clear and not World.block_at(m.global_position.x, m.global_position.z)
	check(clear, label + ": the rats are on open ground")
	await kill_rats()
	check(Quests.current(p.quests, "flour") == 2, label + ": the three rats killed by attack input (%d)" % Quests.progress(p.quests, "flour", 1))
	check(not Quests.shown(p.quests, "flour").has(4), label + ": the tracker does not show the steps ahead")
	check(side.pip_at == "hideout" and side.people.pip.visible, label + ": Pip is at the hideout")
	await at_hideout()
	check(Quests.current(p.quests, "flour") == 3, label + ": reaching the hideout moves on")

func flour_chase() -> void:
	await flour_start("chase")
	check(await talk(), "chase: E next to Pip opens the window")
	check(options() == ["Chase it off", "Share your food"], "chase: the choice is offered (%s)" % str(options()))
	await layout(side.people.pip, 0.85, "chase choice")
	await tap(KEY_1)
	check(Quests.choice(p.quests, "flour.kobold") == "chase", "chase: picked by key, stored")
	check(tv().page.lines[0].contains("Pip goes") and side.pip_at == "hideout", "chase: he answers before he goes")
	await shut()
	held_ok("chase after choice")
	check(side.pip_at == "" and not side.people.pip.visible, "chase: Pip is gone")
	var q_choice := Quests.choice(p.quests, "flour.kobold")
	await reload()
	check(Quests.choice(p.quests, "flour.kobold") == q_choice and side.pip_at == "" and Quests.current(p.quests, "flour") == 4, "chase: after a load the choice and Pip's absence stay")
	check(Quests.shown(p.quests, "flour") == [0, 1, 2, 3, 4], "chase: the tracker shows the steps so far")
	var gold: int = p.money
	await at_marta()
	check(await talk(), "chase: tell Marta")
	check(p.money == gold + 90 and Quests.times_done(p.quests, "flour") == 1, "chase: 90 gold and the quest is done (%d)" % (p.money - gold))
	check(relation("marta") == 1 and str(p.relations.marta.note) == "chase" and not p.relations.has("pip"), "chase: Marta an acquaintance, no Pip in Relationships")
	await shut()
	check(await talk(), "chase: talk again")
	check(str(tv().page.lines[0]).contains("safer"), "chase: her lines changed (%s)" % str(tv().page.lines))
	await shut()
	await reload()
	check(Quests.choice(p.quests, "flour.kobold") == "chase" and side.pip_at == "" and relation("marta") == 1, "chase: done quests remember after a load")
	await at_marta()
	await talk()
	check(str(tv().page.lines[0]).contains("safer"), "chase: her line the same after a load")
	await shut()

func flour_feed() -> void:
	await flour_start("feed")
	p.inv.box = {}
	for i in p.inv.slots.size():
		p.inv.slots[i] = null
	await talk()
	var hp_before: int = p.inv.count_all("jerky")
	await tap(KEY_2)
	check(Quests.choice(p.quests, "flour.kobold") == "" and str(tv().page.lines[0]).contains("nothing to share") and str(tv().page.who) == "", "feed: with no food it is refused with a reason")
	check(options().size() == 2 and hud.talk_open, "feed: the options stay under the reason")
	await shut()
	p.inv.add("jerky", 2)
	await talk()
	await tap(KEY_DOWN)
	await tap(KEY_ENTER)
	check(Quests.choice(p.quests, "flour.kobold") == "feed", "feed: picked with arrows and Enter")
	check(p.inv.count_all("jerky") == 1, "feed: one piece of food is taken")
	await shut()
	check(side.pip_at == "hideout", "feed: Pip waits at the hideout until you have told Marta")
	await reload()
	check(Quests.choice(p.quests, "flour.kobold") == "feed" and side.pip_at == "hideout", "feed: choice and Pip's place after a load")
	var gold: int = p.money
	var meat: int = p.inv.count_all("jerky")
	await at_marta()
	check(await talk(), "feed: tell Marta")
	check(p.money == gold + 40 and p.inv.count_all("jerky") == meat + 3, "feed: 40 gold and 3 jerky")
	check(relation("marta") == 2 and str(p.relations.marta.note) == "feed" and relation("pip") == 2, "feed: Marta and Pip friends")
	await shut()
	check(side.pip_at == "stall" and side.people.pip.visible, "feed: Pip is at the stall")
	await put(stall(2.1, 2.2), stall(2.1, 0.6))
	check(await talk(), "feed: Pip can be talked to at the stall")
	check(str(tv().page.lines[0]).contains("carries"), "feed: his own lines there (%s)" % str(tv().page.lines))
	await layout(side.people.pip, 0.85, "pip at the stall")
	await shut()
	await at_marta()
	await talk()
	check(str(tv().page.lines[0]).contains("good helper"), "feed: Marta's lines changed")
	await layout(side.people.marta, 1.7, "marta after feed")
	await shut()
	await reload()
	check(side.pip_at == "stall" and Quests.choice(p.quests, "flour.kobold") == "feed" and relation("pip") == 2 and Relations.has("pip"), "feed: stall, choice and relationship after a load")
	await tap(KEY_K)
	check(hud.friends_open and hud.friendview.rows.size() == 2, "feed: Relationships lists both (%d)" % hud.friendview.rows.size())
	await tap(KEY_K)
	await tap(KEY_J)
	await frames(10)
	hud.questview.set_tab(1)
	await frames(10)
	var found := []
	for l in hud.questview.find_children("*", "Label", true, false):
		found.append((l as Label).text)
	check(found.any(func(t): return t.contains("SIDE QUEST")) and found.any(func(t): return t.contains("Share your food")), "feed: the quest log tags it SIDE and shows the choice")
	await tap(KEY_J)

# ---------- the letter ----------

func letter_start(label: String) -> void:
	await boot()
	await at_lina()
	check(await talk(), label + ": E next to Lina opens the window")
	check(options() == ["Accept", "Not now"], label + ": she offers the job (%s)" % str(options()))
	await layout(side.people.lina, 1.7, label + " offer")
	await tap(KEY_1)
	check(Quests.is_active(p.quests, "letter") and p.inv.count_all("love_letter") == 1, label + ": accepted, the letter is in the bag")
	await shut()

func read_letter(label: String) -> void:
	await tap(KEY_I)
	check(hud.bag_open, label + ": the bag opens")
	p.system("A message while the bag is open")
	await frames(10)
	var win: Rect2 = hud.window_rect()
	var over := ""
	for it in hud.feed_items:
		if is_instance_valid(it[0]) and (it[0] as Control).is_visible_in_tree() and (it[0] as Control).get_global_rect().intersects(win):
			over += "box "
	check(win.has_area() and over == "" and not hud.feed.visible and p.sys_queue.size() > 0, label + ": no message box covers the bag window, it waits")
	var at := Vector2.ZERO
	for h in hud.bagview.hits:
		if h.kind == "slot" and p.inv.slots[h.idx] != null and p.inv.slots[h.idx].id == "love_letter":
			at = (h.r as Rect2).get_center()
	await click_at(at)
	await click_at(hud.bagview.L.b_use.get_center())
	check(not hud.bag_open and hud.talk_open and str(tv().page.who) == "Lina's letter", label + ": Read closes the bag and shows the letter")
	await ready_talk()
	check(str(tv().page.lines[0]).contains("hamburg"), label + ": it names the hamburg")
	await frames(30)
	var me := Screen.body_rect(root.get_camera_3d(), p)
	check(me.end.y <= tv().box.get_global_rect().position.y, label + ": you stand above the letter box")
	await tap(KEY_E)
	await ready_talk()
	await tap(KEY_E)
	held_ok(label + " after the letter")
	check(Quests.choice(p.quests, "letter.read") == "yes", label + ": reading is remembered")

func enter_smithy() -> void:
	var b: Dictionary = I.buildings[3]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "smithy" and not I.busy, 900)
	await frames(10)

func tomas() -> Node3D:
	for s in I.rooms.smithy.people:
		if s.title == "Tomas":
			return s
	return null

func at_tomas() -> void:
	var t := tomas()
	var r: Dictionary = I.rooms.smithy
	await put(t.global_position + r.node.global_transform.basis * Vector3(1.6, 0, 0.1), t.global_position)

func leave_smithy() -> void:
	var r: Dictionary = I.rooms.smithy
	await put(r.node.to_global(r.exit), r.node.to_global(r.exit + Vector3(0, 0, -2)))
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(10)

func turn_in(label: String, expect_lina: int, expect_note: String) -> void:
	var gold: int = p.money
	await at_lina()
	check(await talk(), label + ": back to Lina")
	check(p.money == gold + 50 and Quests.times_done(p.quests, "letter") == 1, label + ": 50 gold, done (%d)" % (p.money - gold))
	check(relation("lina") == expect_lina and str(p.relations.lina.note) == expect_note, label + ": Lina %d / %s" % [relation("lina"), str(p.relations.lina.note)])
	await shut()
	check(p.inv.count_all("love_letter") == 0, label + ": the letter is gone")

func letter_unread() -> void:
	await letter_start("unread")
	await enter_smithy()
	await at_tomas()
	check(await talk(), "unread: E next to Tomas opens the window")
	check(Quests.current(p.quests, "letter") == 2 and p.inv.count_all("love_letter") == 0, "unread: delivered, no confession asked (%s)" % str(options()))
	check(options().is_empty(), "unread: no options")
	await layout(tomas(), 1.7, "unread tomas")
	await shut()
	await leave_smithy()
	check(Quests.shown(p.quests, "letter") == [0, 2], "unread: the tracker shows only the steps of this branch (%s)" % str(Quests.shown(p.quests, "letter")))
	await turn_in("unread", 2, "courier")
	check(relation("tomas") == 1, "unread: Tomas an acquaintance")
	await talk()
	check(str(tv().page.lines[0]).contains("eighth evening"), "unread: her lines changed (%s)" % str(tv().page.lines))
	await shut()

func letter_read(how: String) -> void:
	await letter_start(how)
	await read_letter(how)
	await reload()
	check(Quests.choice(p.quests, "letter.read") == "yes" and p.inv.count_all("love_letter") == 1, how + ": the read choice after a load")
	await enter_smithy()
	await at_tomas()
	check(await talk(), how + ": talk to Tomas")
	check(options() == ["Tell him you read it", "Say nothing"], how + ": the confess choice (%s)" % str(options()))
	tv().box.finish()
	await tap(KEY_E)
	await ready_talk()
	await layout(tomas(), 1.7, how + " choice")
	await tap(KEY_1 if how == "tell" else KEY_2)
	check(Quests.choice(p.quests, "letter.confess") == how, how + ": picked, stored")
	await shut()
	await leave_smithy()
	await reload()
	check(Quests.choice(p.quests, "letter.confess") == how and Quests.current(p.quests, "letter") == 2, how + ": the choice and the step after a load")
	if how == "tell":
		await turn_in(how, 1, "teased")
		check(relation("tomas") == 2 and str(p.relations.tomas.note) == "laughed", "tell: Tomas a friend")
		await talk()
		check(str(tv().page.lines[0]).contains("reader"), "tell: she teases you (%s)" % str(tv().page.lines))
	else:
		await turn_in(how, 2, "courier")
		check(relation("tomas") == 1, "silent: Tomas an acquaintance")
		await talk()
		check(str(tv().page.lines[0]).contains("eighth evening"), "silent: the unread lines")
	await shut()

# ---------- the window ----------

func window_rules() -> void:
	await boot()
	await at_marta()
	await tap(KEY_I)
	await tap(KEY_E)
	check(hud.bag_open and not hud.talk_open, "never over another window (the bag)")
	await tap(KEY_ESCAPE)
	await frames(10)
	check(await talk(), "it opens once the bag is closed")
	await tap(KEY_I)
	await tap(KEY_J)
	await tap(KEY_TAB)
	check(hud.talk_open and not hud.bag_open and not hud.quest_open and not hud.status_box.visible, "no other window opens over it")
	await tap(KEY_ESCAPE)
	check(hud.talk_open and options().is_empty(), "Esc puts the offer away first")
	await tap(KEY_ESCAPE)
	await frames(8)
	held_ok("Esc twice")
	check(not Quests.is_active(p.quests, "flour"), "nothing was accepted")
	await talk()
	await tap(KEY_2)
	await frames(8)
	held_ok("Not now by key")
	check(p.art_cd.is_empty(), "the number key did not cast an art")
	await talk()
	await click_at((tv().rows[0] as Control).get_global_rect().get_center())
	check(Quests.is_active(p.quests, "flour"), "Accept by click")
	await shut()
	Quests.abandon(p, "flour")
	await talk()
	var hp: float = p.stats.hp
	p.stats.hp = hp - 5.0
	await frames(8)
	held_ok("hurt")
	p.stats.full()
	await talk()
	p.stats.hp = 0.0
	p.dead_t = 0.0
	await frames(8)
	check(not hud.talk_open and not hud.ui_open(), "death closes it")
	await boot()
	# abandoning mid-way: the rats go, no stale choice, she offers again
	await at_marta()
	await talk()
	await tap(KEY_1)
	await shut()
	for k in 2:
		var spot: Vector2 = Quests.objectives("flour")[0].spots[k]
		await put(ground(spot.x, spot.y), stall(0.0, 0.0))
		await frames(10)
		await tap(KEY_E)
	await until(func() -> bool: return rats().size() == 3, 300)
	await tap(KEY_J)
	hud.questview.act_abandon()
	await frames(5)
	hud.questview.confirm_yes()
	await frames(10)
	await tap(KEY_J)
	check(not Quests.is_active(p.quests, "flour") and rats().is_empty(), "abandoned in the log: the rats are gone")
	check(Quests.choice(p.quests, "flour.kobold") == "" and side.pip_at == "", "no stale choice or Pip")
	await at_marta()
	check(await talk() and options() == ["Accept", "Not now"], "Marta offers it again")
	await shut()
	# the letter: abandoned it leaves the bag; a letter that is not thrown away or sold
	await at_lina()
	await talk()
	await tap(KEY_1)
	await shut()
	await tap(KEY_I)
	var slot := 0
	for i in p.inv.slots.size():
		if p.inv.slots[i] != null and p.inv.slots[i].id == "love_letter":
			slot = i
	hud.bagview.act_discard({"src": "bag", "idx": slot, "id": "love_letter", "n": 1})
	check(hud.bagview.confirm.is_empty() and p.inv.count_all("love_letter") == 1, "the letter cannot be thrown away")
	await tap(KEY_I)
	check(not load("res://scripts/shops.gd").can_sell("love_letter"), "nor sold")
	Quests.abandon(p, "letter")
	check(p.inv.count_all("love_letter") == 0, "abandoned: the letter leaves the bag")
	# a full bag: the Item Box takes it
	for i in p.inv.slots.size():
		p.inv.slots[i] = {"id": "slime_jelly", "n": 99}
	Quests.accept(p, "letter")
	check(p.inv.box_count("love_letter") == 1, "a full bag: the Item Box takes the letter")

# a passer-by standing where the lens would go: another view is taken
func passer_by() -> void:
	await boot()
	await at_marta()
	await talk()
	var cam := root.get_camera_3d()
	var lens: Vector3 = cam.global_position
	await shut()
	await at_marta()
	var folk := get_nodes_in_group("townsfolk")
	check(not folk.is_empty(), "the townsfolk are found")
	var n := folk[0] as Node3D
	n.set_physics_process(false)
	n.velocity = Vector3.ZERO
	n.global_position = ground(lens.x, lens.z)
	await talk()
	var at: Vector3 = root.get_camera_3d().global_position
	var gap := Vector2(at.x - n.global_position.x, at.z - n.global_position.z).length()
	check(gap > 1.6, "the talk view keeps a passer-by away from the lens (%.1f m)" % gap)
	await shut()

# ---------- old saves ----------

func old_save() -> void:
	await boot()
	var d := {"active": {"herbs": {"progress": [1], "track": true}}, "done": {}}
	var q := Quests.sanitize(d)
	check(q.choices == {} and Quests.is_active(q, "herbs"), "an old quest state loads with no choices")
	var bad := Quests.sanitize({"choices": {"flour.kobold": "feed", "nothing.here": "x", "letter.read": 5}})
	check(bad.choices == {"flour.kobold": "feed"}, "sanitize keeps strings of known quests only (%s)" % str(bad.choices))
	SaveGame.save(p)
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text())
	f.close()
	(j.quests as Dictionary).erase("choices")
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(j))
	f.close()
	await boot(true)
	await frames(30)
	check(p.quests.choices == {} and p.guild.get("name", "") == "Tester", "a save without choices loads")

# ---------- the inn's menu board ----------

func menu_board() -> void:
	await boot()
	var b: Dictionary = I.buildings[2]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "inn" and not I.busy, 900)
	await frames(10)
	var r: Dictionary = I.rooms.inn
	await put(r.node.to_global(r.menu), r.node.to_global(r.menu + Vector3(1, 0, 0)))
	var money: int = p.money
	await tap(KEY_E)
	await frames(10)
	check(hud.talk_open and str(tv().page.who) == "The innkeeper" and str(tv().page.lines[0]).contains("strange traveller") and p.money == money, "reading the board: the innkeeper's line, no charge")
	await ready_talk()
	var cam := root.get_camera_3d()
	var box: Rect2 = tv().box.get_global_rect()
	var head := head_point(r.innkeeper, 1.7)
	check(root.get_visible_rect().has_point(head) and not box.has_point(head), "the innkeeper is on screen above the box (%s)" % str(head.round()))
	var me := Screen.body_rect(cam, p)
	var panel := shown_rect(cam, r.menu_panel)
	var words := shown_rect(cam, r.menu_label)
	check(panel.has_area() and words.has_area() and panel.encloses(words), "the menu's words are inside its panel (%s / %s)" % [str(words), str(panel)])
	check(root.get_visible_rect().encloses(panel) and not panel.intersects(me), "you hide none of the board (%s / %s)" % [str(panel), str(me)])
	check(not me.has_point(head), "nor the innkeeper")
	var sign_box := shown_rect(cam, r.inn_sign)
	check(sign_box.has_area() and not panel.intersects(sign_box), "the board hides none of the inn's sign (%s / %s)" % [str(sign_box), str(panel)])
	check(Screen.body_rect(cam, p).end.y <= box.position.y, "and you stand above it")
	await shut()
	held_ok("after the menu board")
	var found := false
	for l in r.node.find_children("*", "Label3D", true, false):
		found = found or (l as Label3D).text.contains("Hamburg steak (new!)")
	check(found, "the board lists the hamburg steak")
