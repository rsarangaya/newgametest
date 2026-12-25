extends SceneTree
# The Weeping Well (M4.7b) with real keys and clicks (Input.parse_input_event): both ways, save and load at each step, the priest inside the
# church and his prices, abandoning, the hero's statue plaque, the crying, old saves and the locket kept out of loot and shops.
# Run: godot --headless --path godot -s res://tests/welltest.gd
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const Sides := preload("res://scripts/sidequests.gd")
const Screen := preload("res://scripts/screen.gd")
const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Loot := preload("res://scripts/loot.gd")
const Shops := preload("res://scripts/shops.gd")
const Church := preload("res://scripts/church.gd")
const Pointer := preload("res://scripts/pointer.gd")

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

# a new game in the test save (or the save loaded): a registered adventurer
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
	root.size = Vector2i(1280, 720)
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

func reload(label: String) -> void:
	check(SaveGame.save(p), label + ": saved")
	await boot(true)
	await frames(40)

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z), z)

func at2(v: Vector2) -> Vector3:
	return ground(v.x, v.y)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.15
	await frames(40)

func tv() -> Control:
	return hud.talkview

func ready_talk() -> bool:
	var ok := await until(func() -> bool: return hud.talk_open and tv().age_open > 0.25, 600)
	if ok:
		tv().box.finish()
		await frames(8)
	return ok

func talk() -> bool:
	await frames(6)
	await tap(KEY_E)
	return await ready_talk()

# through the lines to the last one (where the options are)
func to_last() -> void:
	var guard := 0
	while hud.talk_open and tv().line_i < (tv().page.lines as Array).size() - 1 and guard < 12:
		await tap(KEY_E)
		tv().box.finish()
		await frames(6)
		guard += 1

func shut() -> void:
	var guard := 0
	while hud.talk_open and guard < 6:
		await tap(KEY_ESCAPE)
		guard += 1
	await frames(8)

func options() -> Array:
	var out: Array = []
	for o in tv().page.get("options", []):
		out.append(str(o.text))
	return out

func head_point(node: Node3D, h: float) -> Vector2:
	return root.get_camera_3d().unproject_position(node.global_position + Vector3.UP * (h - 0.1))

# the M4.6f rules for the talk window: who is talked to and you stand above the box, the head on screen, nothing of the HUD under it
func layout(node: Node3D, h: float, label: String) -> void:
	await frames(60)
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

func step() -> int:
	return Quests.current(p.quests, "well")

# ---------- places ----------

func at_hanne() -> void:
	await put(at2(Sides.HANNE_AT + Vector2(-0.3, 1.8)), at2(Sides.HANNE_AT))

func at_mira() -> void:
	await put(at2(Sides.MIRA_AT + Vector2(0.2, 1.9)), at2(Sides.MIRA_AT))

# `from`: the side it is read from (the notice board faces -z, the reeds are read from the dry north bank)
func read_spot(spot: Vector2, from := Vector2(0.0, 1.0)) -> void:
	await put(at2(spot + from), at2(spot))
	await frames(10)
	await tap(KEY_E)
	await frames(10)

func building(id: String) -> Dictionary:
	for b in I.buildings:
		if b.id == id:
			return b
	return {}

func enter_church() -> void:
	var b := building("church")
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "church" and not I.busy, 900)
	await frames(10)

func priest() -> Node3D:
	for s in I.rooms.church.people:
		if s.has_meta("church"):
			return s
	return null

func at_priest() -> void:
	var pr := priest()
	var r: Dictionary = I.rooms.church
	await put(pr.global_position + r.node.global_transform.basis * Vector3(0.3, 0, -1.7), pr.global_position)

func leave_church() -> void:
	var r: Dictionary = I.rooms.church
	await put(r.node.to_global(r.exit), r.node.to_global(r.exit + Vector3(0, 0, -2)))
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(10)

# ---------- the steps ----------

# from a new character to the question Mira asks (steps 1 to 3 and the talk to her), with a save and load after each
func to_choice(label: String, saves: bool) -> void:
	await boot()
	await at_hanne()
	check(not side.mira_on, label + ": no ghost before the quest")
	check(await talk(), label + ": E next to Hanne opens the talk window")
	check(options() == ["Accept", "Not now"], label + ": she offers the job (%s)" % str(options()))
	check(p.relations.has("hanne"), label + ": she is in Relationships from the first words")
	await layout(side.people.hanne, 1.7, label + " offer")
	await tap(KEY_1)
	check(Quests.is_active(p.quests, "well") and step() == 0, label + ": accepted by key 1")
	await shut()
	if saves:
		await reload(label + " taken")
		check(step() == 0 and not side.mira_on, label + " taken: step after a load")
	check(main.clues_node.spots.size() == 2, label + ": only this step's two spots sparkle, not the reeds yet (%d)" % main.clues_node.spots.size())
	await read_spot(Sides.NOTICE, Vector2(0.0, -1.2))
	check(Quests.progress(p.quests, "well", 0) == 1, label + ": the notice read")
	if saves:
		await reload(label + " one clue")
		check(Quests.progress(p.quests, "well", 0) == 1, label + " one clue: kept")
	await read_spot(Sides.DIARY)
	check(step() == 1, label + ": the diary read, on to the priest")
	await frames(20)
	var feed: Rect2 = hud.feed.get_global_rect()
	check(hud.feed.visible and feed.size.x > 0.0 and not feed.intersects(hud.map.get_global_rect()) and not feed.intersects(hud.quest_box.get_global_rect()), label + ": the clue banner is clear of the minimap and the tracker (%s)" % str(feed))
	if saves:
		await reload(label + " clues")
		check(step() == 1, label + " clues: step after a load")
	await enter_church()
	await at_priest()
	check(await talk(), label + ": E next to the priest opens the talk window")
	check(str(tv().page.who) == "Father Anselm" and (tv().page.lines as Array).size() == 3, label + ": his account of the well (%s)" % str(tv().page.who))
	await layout(priest(), 1.7, label + " priest history")
	await to_last()
	await tap(KEY_E)
	await frames(8)
	check(step() == 2 and p.relations.has("priest"), label + ": told, on to the well")
	await leave_church()
	if saves:
		await reload(label + " told")
		check(step() == 2 and not side.mira_on, label + " told: step after a load, no ghost yet")
	await put(at2(Sides.WELL + Vector2(0.0, 3.0)), at2(Sides.WELL))
	check(await until(func() -> bool: return step() == 3, 300), label + ": reaching the well moves on")
	check(side.mira_on and side.people.mira.visible, label + ": Mira appears")
	if saves:
		await reload(label + " at the well")
		check(step() == 3 and side.mira_on and side.people.mira.visible, label + " at the well: the ghost after a load")
	var before: int = side.cries
	await put(at2(Sides.WELL + Vector2(0.0, 3.0)), at2(Sides.WELL))
	check(await until(func() -> bool: return side.cries > before, 900), label + ": the crying is heard near the well (%d)" % side.cries)
	await at_mira()
	check(await talk(), label + ": E next to Mira opens the talk window")
	await layout(side.people.mira, 1.3, label + " mira tells")
	await to_last()
	check(options() == ["Let the church lay her to rest", "Finish her business"], label + ": the choice (%s)" % str(options()))
	await layout(side.people.mira, 1.3, label + " choice")

func church_branch() -> void:
	await to_choice("church", true)
	await tap(KEY_1)
	check(Quests.choice(p.quests, "well.fate") == "church" and step() == 4, "church: picked by key, on to the priest")
	await shut()
	await reload("church chosen")
	check(Quests.choice(p.quests, "well.fate") == "church" and step() == 4 and side.mira_on, "church chosen: choice, step and ghost after a load")
	check(Quests.shown(p.quests, "well") == [0, 1, 2, 3, 4], "church: the tracker shows only this branch (%s)" % str(Quests.shown(p.quests, "well")))
	await enter_church()
	await at_priest()
	check(await talk(), "church: the priest again")
	await to_last()
	await tap(KEY_E)
	await frames(8)
	check(p.inv.count_all("holy_water") == 1 and step() == 5, "church: holy water given")
	check(not Shops.can_sell("holy_water"), "church: the holy water cannot be sold")
	await leave_church()
	await reload("church water")
	check(p.inv.count_all("holy_water") == 1 and step() == 5 and side.mira_on, "church water: item, step and ghost after a load")
	await at_mira()
	check(await talk(), "church: E next to Mira")
	check(step() == 8 and p.inv.count_all("holy_water") == 0 and str(tv().page.lines[0]).contains("warm"), "church: the water is used, she speaks (%s)" % str(tv().page.lines))
	check(side.people.mira.visible, "church: she stays while she speaks")
	await shut()
	check(await until(func() -> bool: return not side.mira_on and not side.people.mira.visible, 300), "church: then she fades away")
	await reload("church faded")
	check(step() == 8 and not side.mira_on, "church faded: step and no ghost after a load")
	var gold: int = p.money
	var xp_before: float = p.stats.xp
	var lv_before: int = p.stats.level
	await at_hanne()
	check(await talk(), "church: tell Hanne")
	check(p.money == gold + 150 and Quests.times_done(p.quests, "well") == 1, "church: 150 gold, done (%d)" % (p.money - gold))
	check(p.stats.level > lv_before or p.stats.xp > xp_before, "church: XP given")
	check(relation("priest") == 2 and str(p.relations.priest.note) == "grateful" and relation("hanne") == 2 and not p.relations.has("mira"), "church: priest Friend, Hanne Friend, no Mira (%d %d)" % [relation("priest"), relation("hanne")])
	await shut()
	check(await talk(), "church: talk again")
	check(str(tv().page.lines[0]).contains("quiet"), "church: Hanne's lines changed (%s)" % str(tv().page.lines))
	await shut()
	var cries_now: int = side.cries
	await put(at2(Sides.WELL + Vector2(0.0, 3.0)), at2(Sides.WELL))
	await frames(500)
	check(side.cries == cries_now and not side.cry.visible, "church: the crying has stopped")
	await reload("church done")
	check(Quests.choice(p.quests, "well.fate") == "church" and Quests.times_done(p.quests, "well") == 1 and relation("priest") == 2 and not side.mira_on, "church done: remembered after a load")
	await church_prices("church", 0.8)
	await reload("church prices")
	await church_prices("church after a load", 0.8)

func church_prices(label: String, factor: float) -> void:
	p.stats.level = 10
	p.respecs = 1
	p.money = 1000
	check(Church.heal_cost(10) == 20 and Church.respec_cost(10, 1) == 500, label + ": the church's own numbers are unchanged")
	check(Church.heal_price(p) == roundi(20 * factor) and Church.respec_price(p) == roundi(500 * factor), label + ": prices %d / %d" % [Church.heal_price(p), Church.respec_price(p)])
	await enter_church()
	await at_priest()
	await tap(KEY_E)
	await frames(30)
	check(hud.shop_open and hud.service == hud.churchview and not hud.talk_open, label + ": the church window as before")
	check(hud.churchview.heal_cost() == roundi(20 * factor), label + ": the window shows %d" % hud.churchview.heal_cost())
	var kept: String = str(hud.churchview.say_line)
	if factor < 1.0:
		check(kept.contains("quiet"), label + ": his greeting remembers (%s)" % kept)
	else:
		check(kept.contains("bargains"), label + ": the cold line (%s)" % kept)
	p.stats.hp = 5.0
	var money: int = p.money
	await click_at(hud.churchview.L.act.get_center())
	check(money - p.money == roundi(20 * factor), label + ": healing took %d" % (money - p.money))
	await tap(KEY_ESCAPE)
	await frames(10)
	await leave_church()

func business_branch() -> void:
	await to_choice("business", false)
	await tap(KEY_2)
	check(Quests.choice(p.quests, "well.fate") == "business" and step() == 6, "business: picked by key, on to the reeds")
	await shut()
	await reload("business chosen")
	check(Quests.choice(p.quests, "well.fate") == "business" and step() == 6 and side.mira_on, "business chosen: choice, step and ghost after a load")
	check(Quests.shown(p.quests, "well") == [0, 1, 2, 3, 6], "business: the tracker shows only this branch (%s)" % str(Quests.shown(p.quests, "well")))
	await read_spot(Sides.REEDS, Vector2(0.0, -1.2))
	check(step() == 7 and p.inv.count_all("lost_locket") == 1, "business: the locket found in the reeds")
	check(p.global_position.y > -0.3, "business: the bank is dry (%.2f)" % p.global_position.y)
	await reload("business locket")
	check(step() == 7 and p.inv.count_all("lost_locket") == 1 and side.mira_on, "business locket: item, step and ghost after a load")
	await at_mira()
	check(await talk(), "business: E next to Mira")
	check(step() == 8 and p.inv.count_all("lost_locket") == 0 and str(tv().page.lines[0]).contains("locket"), "business: she takes the locket and passes (%s)" % str(tv().page.lines))
	await shut()
	check(await until(func() -> bool: return not side.mira_on and not side.people.mira.visible, 300), "business: she fades away")
	await reload("business passed")
	check(step() == 8 and not side.mira_on, "business passed: kept after a load")
	var gold: int = p.money
	await at_hanne()
	check(await talk(), "business: tell Hanne")
	check(p.money == gold and p.inv.count_all("miras_locket") == 1 and Quests.times_done(p.quests, "well") == 1, "business: Mira's locket, no gold")
	check(relation("priest") == -1 and Relations.affinity_word(relation("priest")) == "Rival" and relation("mira") == 1 and str(p.relations.mira.note) == "peace", "business: priest Rival, Mira At peace (%d %d)" % [relation("priest"), relation("mira")])
	check(Relations.note_text(p, "mira") == "At peace.", "business: her note")
	await shut()
	await tap(KEY_K)
	check(hud.friends_open and hud.friendview.rows.size() == 3, "business: Relationships lists Hanne, the priest and Mira (%d)" % hud.friendview.rows.size())
	await tap(KEY_K)
	await tap(KEY_J)
	await frames(10)
	hud.questview.set_tab(1)
	await frames(10)
	var found := []
	for l in hud.questview.find_children("*", "Label", true, false):
		found.append((l as Label).text)
	check(found.any(func(t): return t.contains("Finish her business")), "business: the quest log shows the choice")
	await tap(KEY_J)
	await reload("business done")
	check(Quests.choice(p.quests, "well.fate") == "business" and relation("mira") == 1 and relation("priest") == -1, "business done: remembered after a load")
	# equip the locket from the bag
	await tap(KEY_I)
	var at := Vector2.ZERO
	for h in hud.bagview.hits:
		if h.kind == "slot" and p.inv.slots[h.idx] != null and p.inv.slots[h.idx].id == "miras_locket":
			at = (h.r as Rect2).get_center()
	await click_at(at)
	await click_at(hud.bagview.L.b_use.get_center())
	await frames(5)
	check(p.eq.get_id("acc1") == "miras_locket" or p.eq.get_id("acc2") == "miras_locket", "business: the locket equips into an accessory slot")
	await tap(KEY_I)
	await reload("business equipped")
	check(p.eq.get_id("acc1") == "miras_locket" or p.eq.get_id("acc2") == "miras_locket", "business: still worn after a load")
	await church_prices("business", 1.0)

# ---------- abandoning ----------

func abandon_midway() -> void:
	await to_choice("abandon", false)
	await tap(KEY_1)
	await shut()
	await enter_church()
	await at_priest()
	await talk()
	await to_last()
	await tap(KEY_E)
	await frames(8)
	check(p.inv.count_all("holy_water") == 1, "abandon: holding holy water")
	await leave_church()
	await tap(KEY_J)
	hud.questview.act_abandon()
	await frames(5)
	hud.questview.confirm_yes()
	await frames(10)
	await tap(KEY_J)
	check(not Quests.is_active(p.quests, "well") and p.inv.count_all("holy_water") == 0, "abandoned: the holy water is taken back")
	check(Quests.choice(p.quests, "well.fate") == "" and not side.mira_on and not p.relations.has("mira"), "abandoned: no choice, no ghost, no Mira listed")
	var before: int = side.cries
	await put(at2(Sides.WELL + Vector2(0.0, 3.0)), at2(Sides.WELL))
	check(await until(func() -> bool: return side.cries > before, 900), "abandoned: the crying goes on")
	await at_hanne()
	check(await talk() and options() == ["Accept", "Not now"], "abandoned: Hanne offers it again")
	await tap(KEY_1)
	check(Quests.current(p.quests, "well") == 0 and Quests.progress(p.quests, "well", 0) == 0, "taken again from the start")
	await shut()

# ---------- the priest outside the chain ----------

func priest_outside() -> void:
	await boot()
	await enter_church()
	await at_priest()
	await tap(KEY_E)
	await frames(30)
	check(hud.shop_open and hud.service == hud.churchview and not hud.talk_open, "no chain: the church window")
	await tap(KEY_ESCAPE)
	await frames(10)
	await leave_church()
	# with the chain at the clue step, healing is still the church window
	Quests.accept(p, "well")
	await enter_church()
	await at_priest()
	await tap(KEY_E)
	await frames(30)
	check(hud.shop_open and hud.service == hud.churchview and not hud.talk_open, "before his step: the church window")
	await tap(KEY_ESCAPE)
	await frames(10)
	await leave_church()

# ---------- the statue ----------

func statue() -> void:
	await boot()
	var front := (side.plaque as Node3D).global_position - at2(Sides.STATUE)
	front.y = 0.0
	front = front.normalized()
	await put(at2(Sides.STATUE) + front * 2.3, side.plaque.global_position)
	await frames(10)
	check(not World.block_at(p.global_position.x, p.global_position.z), "statue: you can stand before it")
	check(World.block_at(Sides.STATUE.x, Sides.STATUE.y), "statue: townsfolk walk round it")
	await tap(KEY_E)
	check(await ready_talk(), "statue: E reads the plaque")
	check(str(tv().page.who) == "Plaque" and str(tv().page.lines[0]).contains("asked for nothing but rice"), "statue: the words (%s)" % str(tv().page.lines))
	await frames(30)
	var cam := root.get_camera_3d()
	var box: Rect2 = tv().box.get_global_rect()
	var shoes: Vector2 = cam.unproject_position(side.sneakers.global_position)
	check(root.get_visible_rect().has_point(shoes) and not box.has_point(shoes), "statue: the sneakers are on screen above the box (%s)" % str(shoes.round()))
	var me := Screen.body_rect(cam, p)
	check(not me.has_point(shoes), "statue: you do not hide them (%s / %s)" % [str(shoes.round()), str(me)])
	await shut()
	check(not p.ui_lock and not hud.ui_open(), "statue: closed, free")
	check(World.block_at(Sides.WELL.x, Sides.WELL.y), "well: townsfolk walk round it")
	for pt in [Sides.HANNE_AT + Vector2(0, 1.8), Sides.MIRA_AT + Vector2(0, 1.9), Sides.NOTICE + Vector2(0, -1.2), Sides.DIARY + Vector2(0, 1.0)]:
		check(not World.block_at(pt.x, pt.y), "you can stand at %s" % str(pt))

# ---------- old saves and loot ----------

func old_and_loot() -> void:
	await boot()
	SaveGame.save(p)
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text())
	f.close()
	(j.quests as Dictionary).erase("choices")
	j.erase("relations")
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(j))
	f.close()
	await boot(true)
	await frames(30)
	check(p.quests.choices == {} and p.guild.get("name", "") == "Tester" and Church.discount(p) == 1.0, "a save without the new keys loads at full price")
	var dropped := false
	for kind in Loot.GEAR:
		for lv in 31:
			dropped = dropped or Gear.pool(Loot.GEAR[kind][1], lv).has("miras_locket")
	dropped = dropped or Gear.pool([], 1).has("miras_locket")
	check(not dropped, "Mira's locket is in no loot pool")
	var sold := false
	for sid in Shops.SHOPS:
		sold = sold or Shops.stock(str(sid)).has("miras_locket")
	check(not sold, "Mira's locket is in no shop")
	check(Gear.fits("miras_locket", "acc1") and Gear.fits("miras_locket", "acc2"), "it is an accessory")

func _run() -> void:
	await priest_outside()
	await statue()
	await church_branch()
	await business_branch()
	await abandon_midway()
	await old_and_loot()
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)
