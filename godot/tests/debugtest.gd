extends SceneTree
# Windowed: debug mode (M4.5ub). The setting (off by default, settings.cfg, old files, an F7 clash), nothing at all while it is off, the F7 panel
# with real keys (it never opens over another window, nor another over it), every action of the panel, god mode against take_hit, a fall and an
# art, and the save (nothing about debug in it).
# Run: godot --path godot -s res://tests/debugtest.gd -- <dir>
const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Shops := preload("res://scripts/shops.gd")
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Pointer := preload("res://scripts/pointer.gd")
var fails := 0
var checks := 0
var main: Node
var p
var hud
var dv

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DirAccess.remove_absolute(Settings.PATH)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func steps(n: int) -> void:
	for i in n:
		await physics_frame

# waits for `cond` (at most `limit` frames)
func until(cond: Callable, limit := 600) -> bool:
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

func monsters() -> Array:
	return get_nodes_in_group("monsters")

func clear_monsters() -> void:
	for m in monsters():
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func _run() -> void:
	await frames(20)
	p = main.player
	hud = main.hud_node
	dv = hud.debugview
	hud.playing = true
	clear_monsters()
	await settings_part()
	await off_part()
	await window_part()
	await actions_part()
	await teleport_part()
	await god_part()
	await quest_part()
	await save_part()
	print("\n%d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)

func _read() -> void:
	Settings.load_file()
	Settings.apply_keys()

func settings_part() -> void:
	DirAccess.remove_absolute(Settings.PATH)
	_read()
	check(not Settings.debug and Settings.keys.debug == KEY_F7, "no settings file: debug off, its key F7")
	Settings.debug = true
	Settings.save_file()
	Settings.debug = false
	_read()
	check(Settings.debug, "the switch on survives save and load")
	Settings.debug = false
	Settings.save_file()
	Settings.debug = true
	_read()
	check(not Settings.debug, "the switch off survives save and load")
	var cf := ConfigFile.new()                            # a settings file from before: no debug entries at all
	cf.set_value("keys", "map", KEY_M)
	cf.save(Settings.PATH)
	Settings.debug = true
	_read()
	check(not Settings.debug and Settings.keys.debug == KEY_F7 and Settings.clash("debug", KEY_F7) == "", "an old file: debug off, key F7, no clash")
	cf = ConfigFile.new()                                 # an old file with another action on F7: the panel takes a free key
	cf.set_value("keys", "art1", KEY_F7)
	cf.save(Settings.PATH)
	_read()
	check(Settings.keys.art1 == KEY_F7 and Settings.keys.debug != KEY_F7 and Settings.clash("debug", Settings.keys.debug) == "", "F7 already used: the debug key moves aside")
	DirAccess.remove_absolute(Settings.PATH)
	_read()

func off_part() -> void:
	Settings.debug = false
	await frames(3)
	await tap(KEY_F7)
	check(not hud.debug_open and not p.ui_lock, "off: F7 opens nothing")
	hud.toggle_debug()
	check(not hud.debug_open and not dv.visible, "off: the open path is refused")
	check(not hud.debug_mark.visible and not hud.debug_box.visible, "off: no mark, no overlay")
	p.god = true
	var hp: float = p.stats.max_hp()
	p.stats.hp = hp
	p.iframe = 0.0
	p.take_hit(10.0, false, p.global_position + Vector3(1, 0, 0))
	check(p.stats.hp < hp, "off: god mode does nothing")
	p.god = false
	p.stats.hp = p.stats.max_hp()
	# the Options switch: on, then off again clears the cheats
	check(main.menu.debug_check != null and not main.menu.debug_check.button_pressed, "Options has the switch, unticked")
	main.menu.debug_check.button_pressed = true
	check(Settings.debug, "ticking it turns debug mode on")
	p.god = true
	p.tier_override = 3
	hud.debug_overlay = true
	await frames(3)
	check(hud.debug_box.visible, "overlay shown")
	main.menu.debug_check.button_pressed = false
	check(not Settings.debug and not p.god and p.tier_override == 0 and not hud.debug_overlay, "switching off clears god mode, the tier and the overlay")
	await frames(3)
	check(not hud.debug_mark.visible and not hud.debug_box.visible, "and the mark goes")
	Settings.debug = true
	Settings.debug = false
	_read()

func window_part() -> void:
	main.menu.debug_check.button_pressed = true
	await frames(5)
	check(hud.debug_mark.visible, "on: the mark shows")
	var r := Rect2(hud.debug_mark.position, hud.debug_mark.size)
	print("      mark %s  map %s %s" % [r, hud.map.position, hud.map.size])
	check(not r.intersects(Rect2(hud.map.position, hud.map.size)), "the mark is beside the minimap, not on it")
	await tap(KEY_F7)
	check(hud.debug_open and dv.visible, "F7 opens the panel")
	check(p.ui_lock and Pointer.mode() == Input.MOUSE_MODE_VISIBLE and hud.ui_open(), "player frozen, mouse free, counts as a window")
	await tap(KEY_ESCAPE)
	check(not hud.debug_open and not p.ui_lock and main.menu.current == "", "Esc closes it (and opens no menu)")
	await tap(KEY_F7)
	await tap(KEY_F7)
	check(not hud.debug_open, "F7 closes it too")
	# nothing opens over it
	await tap(KEY_F7)
	for a in ["status", "bag", "map", "quests"]:
		await tap(Settings.keys[a])
	check(hud.debug_open and not hud.status_box.visible and not hud.bag_open and not hud.map_open and not hud.quest_open, "no status, bag, map or quest log over it")
	hud.open_shop(str(Shops.SHOPS.keys()[0]))
	hud.open_church()
	hud.open_board()
	check(not hud.shop_open, "no shop, church or board over it")
	await tap(KEY_ESCAPE)
	# and it opens over nothing
	for a in [["status", "status window"], ["bag", "bag"], ["map", "map"], ["quests", "quest log"]]:
		await tap(Settings.keys[a[0]])
		await tap(KEY_F7)
		check(not hud.debug_open and hud.ui_open(), "not over the " + str(a[1]))
		if a[0] == "status":
			await tap(Settings.keys[a[0]])
		else:
			await tap(KEY_ESCAPE)
		check(not hud.ui_open(), "closed the " + str(a[1]))
	for o in ["shop", "church", "board"]:
		if o == "shop":
			hud.open_shop(str(Shops.SHOPS.keys()[0]))
		elif o == "church":
			hud.open_church()
		else:
			hud.open_board()
		await frames(3)
		await tap(KEY_F7)
		check(hud.shop_open and not hud.debug_open, "not over the " + o)
		await tap(KEY_ESCAPE)
		check(not hud.shop_open, "closed the " + o)

func actions_part() -> void:
	await tap(KEY_F7)
	check(hud.debug_open, "panel open for the actions")
	var hp0: float = p.stats.max_hp()
	var pts: int = p.stats.points
	dv.act_level(20)
	check(p.stats.level == 20 and p.stats.max_hp() > hp0 and p.stats.hp == p.stats.max_hp() and p.stats.points > pts, "level 20: more HP, full, points")
	dv.level_box.value = 12                               # through the button's path as well
	await frames(3)                                       # (a SpinBox writes its text when drawn)
	for c in dv.level_box.get_parent().get_children():
		if c is Button:
			c.pressed.emit()
	check(p.stats.level == 12, "the Set button sets the level")
	dv.act_gold(4321)
	check(p.money == 4321, "gold 4321")
	dv.act_class("mage")
	check(p.stats.cls == "mage" and p.stats.weapon_kind in ["staff", "wand", "tome"], "class mage with its weapon")
	dv.act_class_level(17)
	check(p.stats.class_level() == 17, "class level 17")
	dv.act_class("nobody")
	check(p.stats.cls == "mage", "an unknown class changes nothing")
	p.guild.clear()
	dv.act_rank("C")
	check(str(p.guild.rank) == "C" and str(p.guild.name) == p.player_name and p.guild.has("registered"), "rank C: the card is registered first")
	dv.act_points(777)
	check(int(p.guild.points) == 777, "777 guild points")
	var had: int = p.inv.count("potion_hp")
	dv.act_give("potion_hp", 3)
	check(p.inv.count("potion_hp") == had + 3, "3 potions in the bag")
	var all: int = p.inv.count("potion_hp")
	var msg: String = dv.act_give("no_such_thing", 2)
	check(msg.contains("No such item") and p.inv.count("potion_hp") == all, "an unknown item gives a message and nothing")
	p.stats.hp = 1.0
	p.stats.mp = 0.0
	p.stats.sp = 0.0
	dv.act_heal()
	check(p.stats.hp == p.stats.max_hp() and p.stats.mp == p.stats.max_mp() and p.stats.sp == p.stats.max_sp(), "full heal: HP, MP, stamina")
	var pet: Node3D = Tamer.spawn(p, {"kind": "wolf", "level": 4, "xp": 0, "hp": 1.0, "seed": 1, "faint": 30.0})
	p.partner = pet
	check(pet.fainted, "(a fainted partner)")
	dv.act_heal()
	check(not pet.fainted and pet.stats.hp == pet.stats.max_hp(), "full heal stands the partner up")
	p.partner = null
	p.partner_data = {}
	pet.remove_from_group("allies")
	pet.queue_free()
	dv.act_tier(4)
	check(p.tier_override == 4, "spell tier 4")
	dv.act_tier(0)
	dv.act_overlay(true)
	check(hud.debug_overlay and not hud.debug_box.visible, "overlay on (hidden under the panel)")
	await tap(KEY_ESCAPE)
	await frames(3)
	check(hud.debug_box.visible and str(hud.debug_lbl.text).contains("FPS") and str(hud.debug_lbl.text).contains("on floor"), "overlay shows fps and state")
	var n := 0
	var last := str(hud.debug_lbl.text)
	for i in 10:
		await process_frame
		if str(hud.debug_lbl.text) != last:
			n += 1
			last = hud.debug_lbl.text
	check(n <= 3, "the overlay text is not rewritten every frame (%d of 10)" % n)
	dv.act_overlay(false)
	await frames(3)
	check(not hud.debug_box.visible, "overlay off")
	# the board and monsters
	await tap(KEY_F7)
	var serial: int = int(p.quests.get("serial", 0))
	dv.act_refresh()
	check(int(p.quests.serial) > serial, "the board refreshed (serial moved on)")
	for k in dv.kinds():
		var before := monsters().size()
		var fwd := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
		var from: Vector3 = p.global_position
		dv.act_spawn(k, 9)
		var made: Array = monsters().slice(before)
		var ok: bool = made.size() == 1 and str(made[0].kind) == k and int(made[0].stats.level) == 9
		if ok:
			var d: Vector3 = made[0].global_position - from
			ok = absf(Vector2(d.x, d.z).length() - 4.0) < 0.8 and Vector2(d.x, d.z).normalized().dot(Vector2(fwd.x, fwd.z)) > 0.9 and absf(d.y) < 2.0
		check(ok, "spawn %s Lv 9 about 4 m ahead" % k)
		for m in made:
			m.remove_from_group("monsters")
			m.queue_free()
		if not hud.debug_open:
			hud.toggle_debug()
	check(dv.kinds().size() >= 15, "%d kinds can be spawned" % dv.kinds().size())
	hud.debug_off()
	Settings.debug = true

func on_floor_at(at: Vector3) -> bool:
	var g: Vector3 = p.global_position
	var fy: float = main.floor_y(g.x, g.z, at.y)
	return p.is_on_floor() and absf(g.y - fy) < 1.0 and Vector2(g.x - at.x, g.z - at.z).length() < 4.5

func teleport_part() -> void:
	p.god = true
	var l: Array = dv.places()
	var names: Array = l.map(func(e): return str(e.name))
	check(names.has("Town square") and names.has("South gate") and names.has("North gate") and names.has("Guild hall door") and names.has("Inn door")
		and names.has("Cave mouth") and names.has("Goblin den gate") and names.size() == 7 + Contracts.HIDEOUTS.size(), "places: town, gates, doors, cave, den, %d bandit camps" % Contracts.HIDEOUTS.size())
	for i in l.size():
		if not hud.debug_open:
			hud.toggle_debug()
		dv.act_teleport(i)
		var ok: bool = await until(func(): return p.is_on_floor(), 120)
		await steps(20)
		check(ok and on_floor_at(l[i].at), "teleport %s: on the floor within 1 m (%.1f, %.1f, %.1f)" % [l[i].name, p.global_position.x, p.global_position.y, p.global_position.z])
		check(main._room_at(p.global_position), "teleport %s: not inside a wall or prop" % l[i].name)
	# from inside a building
	main.interior_node.enter("inn")
	await until(func(): return main.interior_node.inside == "inn" and not main.interior_node.busy, 600)
	hud.toggle_debug()
	dv.act_teleport(0)
	await until(func(): return p.is_on_floor(), 120)
	check(main.interior_node.inside == "" and p.outside_spot == null and on_floor_at(l[0].at) and main.level_node.visible, "from inside the inn: out, world shown")
	p.god = false

func land_from(h: float) -> float:
	dv.main.debug_teleport(dv.places()[0].at)
	await until(func(): return p.is_on_floor(), 120)
	p.stats.hp = p.stats.max_hp()
	p.global_position.y += h
	p.velocity = Vector3.ZERO
	p.st = p.AIR
	await steps(3)
	await until(func(): return p.is_on_floor(), 600)
	await steps(3)
	return p.stats.max_hp() - p.stats.hp

func god_part() -> void:
	Settings.debug = true
	p.god = false
	var lost: float = await land_from(15.0)
	check(lost > 1.0, "without god mode a long fall hurts (%.0f)" % lost)
	p.god = true
	lost = await land_from(15.0)
	check(lost <= 0.0, "god mode: no fall damage")
	for on in [false, true]:
		p.god = on
		p.stats.full()
		p.iframe = 0.0
		p.counter_stance_t = 0.0
		var hp: float = p.stats.hp
		p.take_hit(20.0, false, p.global_position + Vector3(0, 0, 2))
		check((p.stats.hp == hp) == on, "god %s: take_hit %s" % [on, "does nothing" if on else "hurts"])
	p.tier_override = 0
	dv.act_class("mage")
	for on in [false, true]:
		p.god = on
		p.stats.full()
		p._halt_actions()
		p.art_cd.clear()
		var mp: float = p.stats.mp
		var sp: float = p.stats.sp
		p._use_art(1)
		var spent: bool = p.stats.mp < mp or p.stats.sp < sp
		check(spent != on and p.art_cd.size() == 1, "god %s: an art %s" % [on, "costs nothing" if on else "costs MP or stamina"])
		p._halt_actions()
	p.god = true
	p.stats.mp = 0.0
	p.stats.sp = 0.0
	p.art_cd.clear()
	p._use_art(1)
	check(p.art_cd.size() == 1 and p.stats.mp <= 0.001, "god mode: an art works on empty bars")
	p._halt_actions()
	p.god = false
	p.stats.full()

func add_quest(id: String) -> void:
	var prog: Array = []
	for o in Quests.objectives(id):
		prog.append(0)
	p.quests.active[id] = {"progress": prog, "track": true}
	p.quest_rev += 1

func quest_part() -> void:
	dv.act_rank("S")
	p.quests.active.clear()
	Quests.refresh(p, 5)
	var seen := {}
	var ids: Array = Quests.DEFS.keys() + Quests.GEN.keys()
	for id in ids:
		var d: Dictionary = Quests.def(str(id))
		var t: Array = Quests.objectives(str(id)).map(func(o): return str(o.type))
		var sig := str(t)
		if bool(d.get("world", false)) or seen.has(sig):
			continue
		seen[sig] = true
		add_quest(str(id))
		var done: int = Quests.times_done(p.quests, str(id))
		var gold: int = p.money
		var msg: String = dv.act_finish(str(id))
		check(not Quests.is_active(p.quests, str(id)) and Quests.times_done(p.quests, str(id)) == done + 1 and p.money >= gold, "finish %s %s (%s)" % [id, sig, msg])
		p.inv.clear()
	check(seen.size() >= 3, "%d kinds of objective finished" % seen.size())
	var two: Array = []
	for id in Quests.DEFS.keys():
		if two.size() < 2 and not Quests.is_active(p.quests, str(id)):
			two.append(str(id))
			add_quest(str(id))
	await tap(KEY_F7)
	check(p.quests.active.size() >= 2 and dv.quest_ob.item_count == p.quests.active.size(), "the panel lists the active quests (%d of %d)" % [dv.quest_ob.item_count, p.quests.active.size()])       # finishing tut_status above accepts its follow-up
	var done0: int = Quests.times_done(p.quests, two[1])
	dv.act_fail(two[1])
	check(not Quests.is_active(p.quests, two[1]) and Quests.times_done(p.quests, two[1]) == done0 and Quests.is_active(p.quests, two[0]), "one fails, the other stays")
	dv.act_finish(two[0])
	check(not Quests.is_active(p.quests, two[0]), "the other completes")
	await tap(KEY_ESCAPE)

func save_part() -> void:
	p.god = true
	p.tier_override = 5
	check(SaveGame.save(p), "saved")
	var txt := FileAccess.get_file_as_string(SaveGame.PATH)
	check(not txt.contains("\"god\"") and not txt.contains("debug") and not txt.contains("tier_override"), "nothing about debug is in the save")
	check(SaveGame.PATH.contains("user://test/") and Settings.PATH.contains("user://test/"), "tests use user://test/")
	DirAccess.remove_absolute(Settings.PATH)
	Settings.defaults()
