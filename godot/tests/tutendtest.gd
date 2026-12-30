extends SceneTree
# Needs a window
# Windowed: the end of the tutorial (M4.6d) with real keys and clicks (Input.parse_input_event): "Gearing Up" (the guided dagger at the
# smithy, equipping it from the bag, the guided potion at Aldwick Goods), "Your First Job" (the board, the herbs, the slime ambush, the
# potion, the closing message), the edge cases, the banners, save and load, and old saves.
# Run: godot --path godot -s res://tests/tutendtest.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const Shops := preload("res://scripts/shops.gd")
const Farm := preload("res://scripts/farm.gd")
const Gear := preload("res://scripts/gear.gd")

var out := "user://test/tutend_out"
var fails := 0
var checks := 0
var main: Node
var p
var g
var I
var hud
var farm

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

# game time, not frames: for the timers of the game itself
func wait(t: float) -> void:
	await create_timer(t).timeout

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

func click_at(at: Vector2, dbl := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.double_click = dbl and down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(2)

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

# stands in front of a shopkeeper and talks to him
func talk_shop(room: String) -> void:
	var r: Dictionary = I.rooms[room]
	var keeper: Node3D = r.people.filter(func(s): return s.has_meta("shop"))[0]
	var at: Vector3 = keeper.global_position - r.node.global_transform.basis.z * 1.4
	await put(at, keeper.global_position)
	await tap(KEY_E)
	await until(func() -> bool: return hud.shop_open, 600)
	await frames(20)

func step() -> String:
	return Quests.tutorial_step(p.quests)

func ids() -> Array:
	return hud.shopview.list.map(func(e): return str(e.id))

func banner_up() -> bool:
	return hud.tut_text != "" and hud.banner_rect.has_area()

# the player on screen, from the head to the feet (and a little to each side): UI must stay off it
func body_rect() -> Rect2:
	var cam := root.get_viewport().get_camera_3d()
	var head := cam.unproject_position(p.global_position + Vector3.UP * p.STAND_H)
	var foot := cam.unproject_position(p.global_position)
	var half := absf(foot.y - head.y) * 0.15
	return Rect2(minf(head.x, foot.x) - half, head.y, absf(foot.x - head.x) + half * 2.0, foot.y - head.y)

func banner_clear(state: String) -> void:
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		DisplayServer.window_set_size(size)
		await frames(20)
		var body := body_rect()
		check(banner_up() and body.has_area() and not hud.banner_rect.intersects(body), "%s at %d: the banner %s is off the player %s" % [state, size.y, hud.banner_rect, body])
		check(not hud.banner_rect.intersects(hud.prompt_rect), "%s at %d: and off the prompt" % [state, size.y])

func end_clear() -> void:
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		DisplayServer.window_set_size(size)
		await frames(20)
		var body := body_rect()
		check(hud.end_rect.has_area() and not hud.end_rect.intersects(body), "at %d: the closing message %s is off the player %s" % [size.y, hud.end_rect, body])
		var boxes: Array = hud.feed_items.filter(func(it): return hud.feed.visible and hud.end_rect.intersects((it[0] as Control).get_global_rect()))
		check(boxes.is_empty() and not hud.end_rect.intersects(hud.prompt_rect), "at %d: and off the message boxes and the prompt" % size.y)

func feed_has(part: String) -> bool:
	for t in p.sys_queue:
		if str(t).contains(part):
			return true
	for it in hud.feed_items:
		if is_instance_valid(it[0]) and ((it[0] as Control).get_child(0) as Label).text.contains(part):
			return true
	return false

func map_at() -> Vector2:
	return hud.quest_target if hud.quest_target != null else Vector2(1e9, 1e9)

func door(i: int) -> Vector2:
	var d: Vector3 = I.buildings[i].door_out
	return Vector2(d.x, d.z)

func herb_pick(i: int) -> void:
	var at: Vector3 = farm.spot_pos(i)
	await put(at + Vector3(0.9, 0.0, 0.0), at)
	await until(func() -> bool: return farm.standing(i), 3000)
	await tap(KEY_E)
	await frames(5)

# every plant back and the bag without herbs
func herbs_reset() -> void:
	for i in farm.left.size():
		farm.left[i] = 0.0
		farm.mm.set_instance_transform(i, farm._xf(i))
	p.inv.remove(Farm.HERB, p.inv.count(Farm.HERB))

func face(m: Node3D) -> void:
	var to: Vector3 = m.global_position - p.global_position
	p.yaw = atan2(-to.x, -to.z)

# attack keys at the slime until it is beaten (it stays in reach: the player turns to it)
func kill_slime() -> bool:
	for i in 120:
		if not is_instance_valid(main.ambusher):
			return true
		face(main.ambusher)
		if main.ambusher.global_position.distance_to(p.global_position) < 2.2:
			await tap(KEY_F)
		await frames(20)
	return not is_instance_valid(main.ambusher)

func slime_count() -> int:
	return get_nodes_in_group("monsters").filter(func(m): return m.get("cheap") != null and m.contract_foe and str(m.kind) == "slime" and m.alive()).size()

func _run() -> void:
	await frames(60)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	g = main.guild_node
	I = main.interior_node
	farm = main.get_children().filter(func(c): return c.get_script() == Farm)[0]
	p.cheat = "lucky"
	await shopping()
	await bow_path()
	await the_job()
	await edges()
	await banners()
	await saves()
	print("\n%d checks, %d failed" % [checks, fails])
	wipe()
	quit(1 if fails > 0 else 0)

# a registered Adventurer with the guild step open: the veteran scene then runs on its own
func new_card() -> void:
	p.quests = Quests.blank()
	p.quests.done["tut_status"] = 1
	p.guild = {"rank": "F", "name": "Tester", "points": 0}
	p.relations = {}
	p.money = 0
	p.quick = ""
	Quests.accept(p, "tut_guild")

# M4.8r: a bow does the first two steps too, and Garrick's money covers it with a hide piece and a potion
func bow_path() -> void:
	var light := 1000000
	for id in Shops.stock("ironhand_smithy"):
		if Gear.weight(str(id)) == "light":
			light = mini(light, Shops.buy_price(str(id)))
	var cost := Shops.buy_price("hunting_bow") + light + Shops.buy_price("potion_hp")
	check(cost <= Relations.POCKET, "pocket %d covers bow %d + light %d + potion %d" % [Relations.POCKET, Shops.buy_price("hunting_bow"), light, Shops.buy_price("potion_hp")])
	check(Shops.stock("ironhand_smithy").has("hunting_bow") and Shops.stock("ironhand_smithy").has("training_sword"), "the smithy sells the hunting bow and the training sword")
	if I.inside != "":
		await leave()
	var keep: Dictionary = p.quests
	var eq0: Dictionary = p.eq.slots.duplicate(true)
	var pots: int = p.inv.count("potion_hp")      # (one from the shopping would finish the quest behind the step we look at)
	p.inv.remove("potion_hp", pots)
	p.quests = Quests.blank()
	p.quests.done["tut_guild"] = 1
	for id in ["hunting_knife", "hunting_bow", "training_sword"]:
		p.inv.remove(id, p.inv.count(id))
	p.eq.slots["main"] = "wanderer_sword"
	p.eq.slots["off"] = ""
	p.refresh_gear()
	Quests.accept(p, "tut_shop")
	check(step() == "buy_dagger", "the starting sword does not count (%s)" % step())
	p.money = Relations.POCKET
	await enter(3)
	await talk_shop("smithy")
	var sv = hud.shopview
	await click_at((sv.row_rect(1) as Rect2).get_center())
	await tap(KEY_ENTER)
	await frames(10)
	check(p.inv.count("hunting_bow") == 1 and step() == "equip_dagger", "bought the bow: next step (%s)" % step())
	await tap(KEY_ESCAPE)
	await leave()
	await tap(KEY_I)
	var bv = hud.bagview
	var idx := -1
	for i in p.inv.slots.size():
		if p.inv.slots[i] != null and str(p.inv.slots[i].id) == "hunting_bow":
			idx = i
	await click_at(bv.bag_slot_rect(idx).get_center())
	await click_at(bv.bag_slot_rect(idx).get_center(), true)
	await frames(10)
	check(p.eq.get_id("main") == "hunting_bow" or p.eq.get_id("off") == "hunting_bow", "the bow is worn (%s %s)" % [p.eq.get_id("main"), p.eq.get_id("off")])
	await tap(KEY_I)
	check(step() == "buy_potion", "the equip step is done with a bow (%s)" % step())
	p.inv.remove("hunting_bow", p.inv.count("hunting_bow"))
	p.inv.add("potion_hp", pots)
	p.eq.slots = eq0
	p.refresh_gear()
	p.quests = keep

# ---------- criterion 1: shopping ----------

func shopping() -> void:
	new_card()
	await enter(0)
	check(await until(func() -> bool: return g.veteran.state == "talk", 3000), "the veteran scene runs")
	await tap(KEY_ESCAPE)
	await frames(20)
	check(p.money == Relations.POCKET and Quests.times_done(p.quests, "tut_guild") == 1, "tut_guild done, money = pocket %d" % p.money)
	check(Quests.is_active(p.quests, "tut_shop") and step() == "buy_dagger", "tut_shop active, first step (%s)" % step())
	await leave()
	check(banner_up() and hud.tut_text == "Buy a weapon at Ironhand Smithy (marked on your map [M])", "banner '%s'" % hud.tut_text)
	check(map_at().distance_to(door(3)) < 1.0, "the map marks the smithy door (%s, door %s)" % [map_at(), door(3)])
	await enter(3)
	await talk_shop("smithy")
	var sv = hud.shopview
	check(hud.shop_open and sv.guide() == "weapon", "the smithy is guided")
	check(ids() == ["hunting_knife", "hunting_bow", "training_sword"], "the first weapons, the dagger first: %s" % [ids()])
	check(not banner_up(), "no banner over the window")
	check(sv.guide_note() == "Garrick said a dagger; a bow or sword suits some skills." and sv._chips().is_empty(), "the gold note, no chips")
	await tap(KEY_RIGHT)
	check(sv.tab == 0, "arrow keys: the other tabs are shut")
	for i in [1, 2, 3]:
		await click_at((sv.L["tab%d" % i] as Rect2).get_center())
		check(sv.tab == 0, "a click on tab %d: shut" % i)
	# closing before buying keeps the step, and it is guided again
	await tap(KEY_ESCAPE)
	check(not hud.shop_open and step() == "buy_dagger" and not p.ui_lock, "closed: step kept, free")
	await talk_shop("smithy")
	check(ids() == ["hunting_knife", "hunting_bow", "training_sword"], "guided again")
	await tap(KEY_ENTER)
	await frames(10)
	check(p.inv.count("hunting_knife") == 1 and p.money == Relations.POCKET - 21, "bought the knife (money %d)" % p.money)
	check(step() == "equip_dagger" and sv.say_line == "Put it on: open your bag [I].", "next step; the smith: '%s'" % sv.say_line)
	check(sv.guide() == "" and ids().size() > 1 and not sv._chips().is_empty(), "the smithy is as usual again (%d things)" % ids().size())
	await tap(KEY_RIGHT)
	check(sv.tab == 1, "and Sell opens")
	await tap(KEY_ESCAPE)
	check(banner_up() and hud.tut_text == "Open your bag [I] and equip the weapon (double-click it)", "banner '%s'" % hud.tut_text)
	await leave()
	await tap(KEY_I)
	check(hud.bag_open and not banner_up(), "bag open, no banner")
	var bv = hud.bagview
	var idx := -1
	for i in p.inv.slots.size():
		if p.inv.slots[i] != null and str(p.inv.slots[i].id) == "hunting_knife":
			idx = i
	await click_at(bv.bag_slot_rect(idx).get_center())
	await click_at(bv.bag_slot_rect(idx).get_center(), true)
	await frames(10)
	check(p.eq.get_id("main") == "hunting_knife", "double-click: the knife is in the main hand (%s)" % p.eq.get_id("main"))
	await tap(KEY_I)
	check(step() == "buy_potion" and not hud.bag_open and not p.ui_lock, "step done (%s)" % step())
	check(banner_up() and hud.tut_text == "Buy a healing potion at Aldwick Goods (marked on your map [M])", "banner '%s'" % hud.tut_text)
	check(map_at().distance_to(door(1)) < 1.0, "the map marks Aldwick Goods (%s, door %s)" % [map_at(), door(1)])
	await enter(1)
	await talk_shop("shop")
	check(sv.guide() == "potion" and ids() == ["potion_hp"], "Aldwick Goods lists only the potion: %s" % [ids()])
	await tap(KEY_ENTER)
	await frames(10)
	check(p.inv.count("potion_hp") == 1 and p.quick == "potion_hp", "bought; it goes on the quick-use key")
	check(Quests.times_done(p.quests, "tut_shop") == 1 and Quests.is_active(p.quests, "tut_job") and step() == "board_open", "tut_shop complete, tut_job active")
	check(p.money >= Shops.buy_price("hide_body_light") or p.money >= 21, "coin left for a hide piece: %d" % p.money)
	await tap(KEY_ESCAPE)
	await leave()
	check(banner_up() and hud.tut_text == "Check the quest board in the guild hall (marked on your map [M])", "banner '%s'" % hud.tut_text)
	check(map_at().distance_to(door(0)) < 1.0, "the map marks the guild")

# ---------- criterion 1: the board, the herbs, the slime ----------

func the_job() -> void:
	p.stats.xp = 0                                 # as a real new game: the level comes with the shopping, not with the slime
	await enter(0)
	check(hud.tut_text == "Check the quest board in the guild hall", "in the hall: '%s'" % hud.tut_text)
	await put(g.board_spot, g.qb_pos)
	await frames(5)
	await tap(KEY_E)
	await frames(10)
	var bv = hud.boardview
	check(hud.shop_open and bv.is_open and step() == "take_herbs", "the board opens by key: board_open done")
	var rows: Array = bv.rows()
	var takeable := rows.filter(func(e): return str(e.state) in ["available", "above"])
	check(takeable.size() == 1 and str(takeable[0].id) == "herbs" and takeable[0].has("tutorial"), "Healing Herbs is the only takeable row (%s)" % [takeable.map(func(e): return e.id)])
	var others := rows.filter(func(e): return str(e.id) != "herbs")
	check(others.size() > 0 and others.all(func(e): return e.state == "locked" and e.why == Quests.FORCED_WHY), "every other row locked (%d)" % others.size())
	check(bv.sel == "herbs", "it is selected")
	check(bv.win.find_children("*", "Label", true, false).any(func(l): return l.text == "TUTORIAL"), "the gold TUTORIAL tag")
	check(Quests.can_accept(p.quests, "slime_farm", "F") != "", "nothing else can be taken")
	var accept: Button = null
	for b in bv.find_children("*", "Button", true, false):
		if (b as Button).text == "Accept":
			accept = b
	check(accept != null, "an Accept button")
	if accept:
		await click_at(accept.get_global_rect().get_center())
		await frames(10)
	check(Quests.is_active(p.quests, "herbs") and step() == "ambush", "taken: step done (%s)" % step())
	check(bv.rows().filter(func(e): return e.state == "locked" and e.why == Quests.FORCED_WHY).is_empty(), "the board is normal again")
	await tap(KEY_ESCAPE)
	await leave()
	check(banner_up() and hud.tut_text == "Gather healing herbs west of the fields (marked on your map [M])", "banner '%s'" % hud.tut_text)
	check(map_at().distance_to(Vector2(-52, 111)) < 1.0, "the herbs are marked (%s)" % map_at())
	check(Quests.line_text("tut_job", 2) == "Gather healing herbs west of the fields", "the tracker line waits")
	await herb_pick(0)
	check(p.inv.count(Farm.HERB) == 1 and main.ambusher == null, "first herb: no slime")
	var hp_full: float = p.stats.max_hp()
	p.stats.hp = hp_full
	await herb_pick(1)
	check(is_instance_valid(main.ambusher) and slime_count() == 1, "second herb: a slime")
	check(feed_has("Ambush!"), "the feed says Ambush!")
	var s: Node3D = main.ambusher
	var fwd := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
	var rel: Vector3 = s.global_position - p.global_position
	rel.y = 0.0
	check(rel.normalized().dot(fwd) < -0.3 and rel.length() > 2.0 and rel.length() < 4.5, "behind the player, %.1f m" % rel.length())
	check(Quests.line_text("tut_job", 2) == "Deal with the slime", "the tracker line shows now")
	check(await until(func() -> bool: return p.stats.hp < hp_full - 0.5, 3000), "it lands its blow")
	var frac: float = p.stats.hp / p.stats.max_hp()
	check(frac > 0.37 and frac < 0.43, "the cheap shot leaves about 40%% HP (%.2f)" % frac)
	check(banner_up() and hud.tut_text == "Left click or [F] to attack", "banner '%s'" % hud.tut_text)
	face(main.ambusher)
	p.pitch = -0.3
	await frames(30)
	await banner_clear("ambush")
	check(await until(func() -> bool: return is_instance_valid(main.ambusher) and main.ambusher.global_position.distance_to(p.global_position) < 2.0, 1500), "it stays by you")
	for i in 30:                                   # swing until one blow lands
		if not is_instance_valid(main.ambusher) or main.ambusher.stats.hp < main.ambusher.stats.max_hp():
			break
		face(main.ambusher)
		await tap(KEY_F)
		await wait(0.5)
	await wait(0.4)
	if is_instance_valid(main.ambusher):
		check(hud.tut_text == "[R] to roll away from its jumps, right click or [G] to block", "after the first blow: '%s'" % hud.tut_text)
	check(await kill_slime(), "killed by attack input")
	await frames(20)
	check(step() == "potion", "the ambush step is done (%s)" % step())
	check(banner_up() and hud.tut_text == "Your HP is low: press [H] or use the potion from your bag [I]", "banner '%s'" % hud.tut_text)
	await banner_clear("potion")
	var hp0: float = p.stats.hp
	await tap(KEY_H)
	await frames(20)
	check(p.stats.hp > hp0 and p.inv.count("potion_hp") == 0, "H drinks it")
	check(Quests.times_done(p.quests, "tut_job") == 1 and not Quests.is_active(p.quests, "tut_job") and step() == "", "tut_job complete")
	check(Quests.is_active(p.quests, "herbs"), "Healing Herbs stays a job")
	check(hud.end_t > 0.0 and hud.end_rect.has_area() and not banner_up(), "the closing message, no banner")
	check(Quests.line_text("tut_job", 2, true) == "Deal with the slime", "a done step shows its own words")
	await end_clear()
	await wait(0.2)
	await tap(KEY_M)
	await frames(3)
	check(hud.end_t == 0.0, "a key puts it away")
	await tap(KEY_M)
	await frames(10)
	check(not hud.map_open and not p.ui_lock, "nothing stuck")

# ---------- criterion 2 ----------

# the job again from the herb step (tut_job open at "ambush", herbs taken, no herbs in the bag)
func job_at_herbs() -> void:
	main.ambusher = null
	p.quests = Quests.blank()
	p.quests.done["tut_status"] = 1
	p.quests.done["tut_guild"] = 1
	p.quests.done["tut_shop"] = 1
	Quests.accept(p, "tut_job")
	Quests.flag(p, "board_open")
	Quests.accept(p, "herbs")
	herbs_reset()
	p.stats.full()
	p.inv.remove("potion_hp", p.inv.count("potion_hp"))

func edges() -> void:
	# the money spent elsewhere: the guided price is what you have
	p.quests = Quests.blank()
	p.quests.done["tut_guild"] = 1
	p.inv.remove("hunting_knife", p.inv.count("hunting_knife"))
	p.eq.slots["main"] = "wanderer_sword"
	p.refresh_gear()
	Quests.accept(p, "tut_shop")
	p.money = 5
	if I.inside != "":
		await leave()
	await enter(3)
	await talk_shop("smithy")
	var sv = hud.shopview
	check(sv.short() and int(sv.list[0].price) == 5 and sv.guide_note() == "Short? Pay what you can, newcomer.", "short: the knife costs 5 ('%s')" % sv.guide_note())
	await tap(KEY_ENTER)
	await frames(10)
	check(p.money == 0 and p.inv.count("hunting_knife") == 1 and step() == "equip_dagger", "bought for 5")
	await tap(KEY_ESCAPE)
	await leave()
	# a dagger already owned and a potion already owned: those steps are done as the quest opens
	p.quests = Quests.blank()
	p.quests.done["tut_guild"] = 1
	p.inv.add("potion_hp", 1)
	Quests.accept(p, "tut_shop")
	check(step() == "equip_dagger", "a dagger owned: buy step done at once")
	p.eq.equip(p.inv, "hunting_knife", "bag", -1, p.stats.level)
	p.eq.slots["main"] = "hunting_knife"
	Quests.advance(p)
	check(Quests.times_done(p.quests, "tut_shop") == 1 and Quests.is_active(p.quests, "tut_job"), "worn and a potion owned: the quest completes by itself")
	# dying in the ambush puts the slime away; the next herb brings it back
	job_at_herbs()
	p.inv.add("potion_hp", 1)
	await herb_pick(0)
	await herb_pick(1)
	check(is_instance_valid(main.ambusher), "slime out")
	p.stats.hp = 1.0
	p.take_hit(500.0, false, p.global_position + Vector3(0, 0, 2), null)
	check(p.dead_t >= 0.0, "the player dies")
	await wait(0.6)
	check(main.ambusher == null and slime_count() == 0, "the slime is gone")
	check(await until(func() -> bool: return p.dead_t < 0.0, 3000), "back in town")
	check(step() == "ambush" and hud.tut_text.begins_with("Gather healing herbs"), "the step still open ('%s')" % hud.tut_text)
	await herb_pick(2)
	check(is_instance_valid(main.ambusher), "the next herb brings it back")
	# going far off puts it away too
	await put(Vector3(10.0, 0.0, 100.0), Vector3(20.0, 0.0, 100.0))
	await wait(0.6)
	check(main.ambusher == null and step() == "ambush", "far away: gone, the step open")
	# drinking during the fight counts
	await herb_pick(3)
	check(is_instance_valid(main.ambusher), "slime out again")
	var hp0: float = p.stats.max_hp()
	await until(func() -> bool: return p.stats.hp < hp0 - 0.5, 3000)
	check(p.quick == "potion_hp", "the potion is on the quick key again, not the herb (%s)" % p.quick)
	await tap(KEY_H)
	await frames(10)
	check(p.inv.count("potion_hp") == 0 and step() == "ambush", "drunk during the fight")
	check(await kill_slime(), "killed")
	await frames(20)
	check(Quests.times_done(p.quests, "tut_job") == 1 and step() == "", "the potion step was done at once: tut_job complete")
	check(not p.ui_lock and not hud.ui_open(), "nothing held or stuck")
	hud.end_t = 0.0
	# full HP at the potion step: it finishes by itself after a few seconds
	job_at_herbs()
	Quests.flag(p, "ambush")
	p.stats.full()
	await frames(30)
	check(step() == "potion" and hud.tut_text == "Keep that potion for a bad moment", "full HP: '%s'" % hud.tut_text)
	await wait(2.0)
	check(step() == "potion", "not yet at 2 s")
	await wait(3.0)
	check(step() == "" and Quests.times_done(p.quests, "tut_job") == 1, "done after about 4 s")
	check(hud.end_t > 0.0, "and the closing message")
	await wait(5.5)
	check(hud.end_t == 0.0 and not hud.end_rect.has_area(), "it goes by itself after about 5 s")
	# the slime brought down by something else still counts
	job_at_herbs()
	await herb_pick(0)
	await herb_pick(1)
	main.ambusher.take_hit(9999.0, false, p.global_position)
	await wait(0.6)
	check(step() == "potion", "the ambusher beaten by any blow counts")
	# a window holds the closing message back
	p.quests = Quests.blank()
	p.tut_end = true
	await frames(3)
	await tap(KEY_I)
	var left: float = hud.end_t
	await wait(1.0)
	check(hud.end_t > left - 0.2 and not hud.end_rect.has_area(), "it waits while a window is open")
	await tap(KEY_I)
	await frames(5)
	check(hud.end_rect.has_area() and not p.ui_lock, "and shows after it")
	hud.end_t = 0.0

# ---------- criterion 3 ----------

func banners() -> void:
	Settings.keys["map"] = KEY_N
	Settings.keys["bag"] = KEY_B
	Settings.keys["attack"] = KEY_X
	Settings.keys["dodge"] = KEY_V
	Settings.keys["block"] = KEY_C
	Settings.keys["quick"] = KEY_Z
	Settings.apply_keys()
	p.quests = Quests.blank()
	p.quests.done["tut_guild"] = 1
	p.inv.remove("hunting_knife", p.inv.count("hunting_knife"))
	p.inv.remove("potion_hp", p.inv.count("potion_hp"))
	p.eq.slots["main"] = "wanderer_sword"
	p.refresh_gear()
	Quests.accept(p, "tut_shop")
	await frames(10)
	check(hud.tut_text.ends_with("[N])"), "map key: '%s'" % hud.tut_text)
	p.inv.add("hunting_knife", 1)
	Quests.advance(p)
	await frames(10)
	check(hud.tut_text.contains("[B]"), "bag key: '%s'" % hud.tut_text)
	job_at_herbs()
	p.inv.add("potion_hp", 1)
	await herb_pick(0)
	await herb_pick(1)
	await frames(10)
	check(hud.tut_text == "Left click or [X] to attack", "attack key: '%s'" % hud.tut_text)
	main.ambusher.stats.hp -= 1.0
	await wait(0.5)
	check(hud.tut_text == "[V] to roll away from its jumps, right click or [C] to block", "dodge and block: '%s'" % hud.tut_text)
	main.ambusher.take_hit(9999.0, false, p.global_position)
	p.stats.hp = p.stats.max_hp() * 0.5
	await wait(0.6)
	check(hud.tut_text == "Your HP is low: press [Z] or use the potion from your bag [B]", "quick and bag: '%s'" % hud.tut_text)
	p.quick = "jerky"
	await frames(10)
	check(hud.tut_text == "Your HP is low: use the potion from your bag [B]", "quick key holds something else: '%s'" % hud.tut_text)
	p.inv.remove("potion_hp", p.inv.count("potion_hp"))
	await frames(10)
	check(hud.tut_text == "Buy a healing potion at Aldwick Goods (marked on your map [N])", "no potion: '%s'" % hud.tut_text)
	if I.inside != "":
		await leave()
	await enter(1)
	p.stats.hp = p.stats.max_hp() * 0.5
	p.money = 50
	await talk_shop("shop")
	check(hud.shopview.guide() == "potion" and ids() == ["potion_hp"] and not banner_up(), "no potion at the last step: the guided potion again")
	await tap(KEY_ESCAPE)
	await leave()
	Settings.defaults()
	Settings.apply_keys()

# ---------- criterion 4 ----------

func save_dict() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))

func write_save(d: Dictionary) -> void:
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()

func load_save() -> bool:
	p.quests = Quests.blank()
	Quests.live.clear()
	return SaveGame.load_into(p)

func saves() -> void:
	# after the dagger
	p.quests = Quests.blank()
	p.quests.done["tut_guild"] = 1
	p.inv.remove("hunting_knife", p.inv.count("hunting_knife"))
	p.inv.remove("potion_hp", p.inv.count("potion_hp"))
	p.eq.slots["main"] = "wanderer_sword"
	p.refresh_gear()
	Quests.accept(p, "tut_shop")
	p.inv.add("hunting_knife", 1)
	Quests.advance(p)
	check(step() == "equip_dagger" and SaveGame.save(p), "saved after the dagger")
	check(load_save() and step() == "equip_dagger" and Quests.is_active(p.quests, "tut_shop"), "load: the same step")
	await frames(10)
	check(hud.tut_text.begins_with("Open your bag"), "and banner '%s'" % hud.tut_text)
	# during the herbs
	job_at_herbs()
	await herb_pick(0)
	check(SaveGame.save(p), "saved during the herbs")
	herbs_reset()
	check(load_save() and step() == "ambush" and p.inv.count(Farm.HERB) == 1 and Quests.is_active(p.quests, "herbs"), "load: the herb step, one herb")
	await frames(10)
	check(hud.tut_text.begins_with("Gather healing herbs") and main.ambusher == null, "banner '%s'" % hud.tut_text)
	await herb_pick(1)
	check(is_instance_valid(main.ambusher), "the next herb brings the slime")
	main.ambusher.queue_free()
	main.ambusher = null
	var good := save_dict()
	check(SaveGame.validate(JSON.stringify(good)) == "", "the save validates")
	# old saves
	var old: Dictionary = good.duplicate(true)
	old["class"] = "wanderer"
	old.guild = {"rank": "F", "name": "A", "points": 0}
	old.quests = {"done": {"tut_status": 1, "tut_guild": 1}, "active": {}}
	old.money = 260
	old.inventory = {"slots": []}
	write_save(old)
	check(load_save() and Quests.is_active(p.quests, "tut_shop") and p.money == 260, "tut_guild done: Gearing Up given, the old 260 gold kept")
	old.quests = {"done": {"tut_status": 1, "tut_guild": 1, "tut_shop": 1}, "active": {}}
	write_save(old)
	check(load_save() and Quests.is_active(p.quests, "tut_job") and step() == "board_open", "tut_shop done: Your First Job given")
	old.quests = {"done": {"tut_status": 1, "tut_guild": 1, "tut_shop": 1, "tut_job": 1}, "active": {}}
	write_save(old)
	check(load_save() and step() == "", "all done: nothing more")
	var classed: Dictionary = old.duplicate(true)
	classed["class"] = "mage"
	classed.quests = {"done": {"tut_status": 1, "tut_guild": 1}, "active": {}}
	write_save(classed)
	check(load_save() and not Quests.is_active(p.quests, "tut_shop") and step() == "", "a classed save gets nothing")
	var none: Dictionary = old.duplicate(true)
	none.quests = {}
	write_save(none)
	check(load_save() and step() == "" and p.quests.active.is_empty(), "registered without the chain: nothing")
