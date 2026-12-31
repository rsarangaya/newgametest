extends SceneTree
# Needs a window
# Windowed: equipment slots. Part 1 is pure logic (gear.gd data, equipment.gd rules: slots, two hands, dual daggers, the level limit, a full
# bag, class changes round and round with the items counted). Part 2 plays it with real key and mouse events: the Equipment tab of the bag
# window, equipping and unequipping by drag, double-click and right-click, stats that move by exactly the item's numbers, a bow taking
# both hands, an off-class weapon (power and arts), heavy armour slowing, changing gear in the middle of a swing, a draw or a cast,
# the Gear filter, drops, the guild's gift, saves (versions 4 to 7) and dying. Screenshots go to <dir>.
# Run: godot --path godot -s res://tests/equiptest.gd -- <dir>
const Gear := preload("res://scripts/gear.gd")
const Equipment := preload("res://scripts/equipment.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Items := preload("res://scripts/items.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Classes := preload("res://scripts/classes.gd")
const Stats := preload("res://scripts/stats.gd")
var out := "user://equip"
var fails := 0
var main: Node
var p
var hud
var bv
var loot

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> Image:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(n + ".png"))
	return im

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.08)
	key(k, false)
	await wait(0.15)

# parsed events are in window pixels; the game's layout is in viewport pixels (they differ when the window is not 16:9, stretch aspect expand)
func wpos(pos: Vector2) -> Vector2:
	return pos * (Vector2(DisplayServer.window_get_size()) / root.get_visible_rect().size)

func mouse_move(pos: Vector2, held := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = wpos(pos)
	m.global_position = wpos(pos)
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(m)
	await wait(0.08)

func mouse_btn(pos: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, dbl := false, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = wpos(pos)
	e.global_position = wpos(pos)
	e.button_index = button
	e.pressed = down
	e.double_click = dbl
	e.shift_pressed = shift
	Input.parse_input_event(e)
	await wait(0.08)

func click(pos: Vector2, button := MOUSE_BUTTON_LEFT, dbl := false, shift := false) -> void:
	await mouse_move(pos)
	await mouse_btn(pos, true, button, dbl, shift)
	await mouse_btn(pos, false, button, false, shift)

func drag_to(a: Vector2, b: Vector2) -> void:
	await mouse_move(a)
	await mouse_btn(a, true)
	await mouse_move((a + b) * 0.5, true)
	await mouse_move(b, true)
	await mouse_btn(b, false)

func spawn(kind: String, at: Vector3) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 7)
	m.player = p
	m.state = "idle"
	return m

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func at(x: float, z: float, yaw := 0.0) -> void:
	p.global_position = Vector3(x, World.height(x, z) + 0.3, z)
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.yaw = yaw

func slot_center(i: int) -> Vector2:
	return bv.bag_slot_rect(i).get_center()

func eq_center(slot: String) -> Vector2:
	return (bv.L["eq_" + slot] as Rect2).get_center()

func box_center(id: String) -> Vector2:
	for h in bv.hits:
		if h.kind == "box" and h.id == id:
			return (h.r as Rect2).get_center()
	return Vector2(-1, -1)

func bag_idx(id: String) -> int:
	for i in p.inv.BAG_SLOTS:
		if p.inv.slots[i] != null and p.inv.slots[i].id == id:
			return i
	return -1

# every gear id in the bag, the Item Box and on the body, counted
func census(inv, eq) -> Dictionary:
	var c := {}
	for s in inv.slots:
		if s != null and Gear.has(str(s.id)):
			c[s.id] = int(c.get(s.id, 0)) + int(s.n)
	for id in inv.box:
		if Gear.has(str(id)):
			c[id] = int(c.get(id, 0)) + int(inv.box[id])
	for id in eq.worn():
		c[id] = int(c.get(id, 0)) + 1
	return c

func total(c: Dictionary) -> int:
	var t := 0
	for k in c:
		t += int(c[k])
	return t

# ---------- part 1: the data and the rules ----------

func logic() -> void:
	var ids := Gear.all_ids()
	check(ids.size() >= 35, "the gear list has %d pieces" % ids.size())
	var bad := []
	var seen_names := {}
	for id in ids:
		var d: Dictionary = Gear.info(id)
		var ok: bool = d.slot in ["main", "off", "head", "body", "hands", "feet", "cloak", "acc"] and int(d.lv) >= 1 and int(d.lv) <= 15 and int(d.rar) >= 0 and int(d.rar) <= 3 and Items.stack(id) == 1 and Items.kind(id) == "gear" and Items.has(id)
		for k in d.stats:
			ok = ok and Gear.STATS.has(k) and float(d.stats[k]) > 0.0
		if d.slot == "main" or d.slot == "off":
			ok = ok and Gear.KIND_NAMES.has(d.wk) and (d.model == "" or ResourceLoader.exists("res://assets/weapons/%s.glb" % d.model))
		elif d.slot != "acc" and d.slot != "cloak":
			ok = ok and Classes.ARMOUR.has(d.wt)
		ok = ok and not seen_names.has(d.name)
		seen_names[d.name] = true
		if not ok:
			bad.append(id)
	check(bad.is_empty(), "every piece is well formed, has a model that exists and a unique name (%s)" % str(bad))
	var by_slot := {}
	for id in ids:
		by_slot[Gear.slot_of(id)] = int(by_slot.get(Gear.slot_of(id), 0)) + 1
	print("INFO  pieces per slot: ", by_slot)
	var weights := {}
	for id in ids:
		if Gear.weight(id) != "":
			weights["%s:%d" % [Gear.weight(id), Gear.lv(id)]] = int(weights.get("%s:%d" % [Gear.weight(id), Gear.lv(id)], 0)) + 1
	check(weights.size() == 8 and weights.values().all(func(n): return n == 4), "cloth, light, medium and heavy each have two tiers of four pieces (%s)" % str(weights))
	var kinds := {}
	for id in ids:
		if Gear.wkind(id) != "":
			kinds[Gear.wkind(id)] = int(kinds.get(Gear.wkind(id), 0)) + 1
	check(kinds.size() >= 12 and kinds.get("sword", 0) >= 4 and kinds.get("staff", 0) >= 2 and kinds.get("bow", 0) >= 2 and kinds.get("dagger", 0) >= 2 and kinds.get("tome", 0) >= 2 and kinds.get("shield", 0) >= 3 and kinds.get("mace", 0) >= 2 and kinds.get("gauntlets", 0) >= 2 and kinds.get("wand", 0) >= 2, "every weapon kind a built class uses has 2-5 tiers (%s)" % str(kinds))
	check(not kinds.has("crossbow") and not kinds.has("spear") and not Gear.has("scythe") and not Gear.has("evil_bow"), "no crossbow, spear, scythe or evil bow yet")
	check(Gear.is_two("wooden_bow") and Gear.is_two("claymore") and not Gear.is_two("iron_sword") and Gear.info("wooden_bow").hand == "L", "bows and the greatsword take both hands, a bow is held in the left")
	# every class has a starter weapon that is one of its own kinds, with no stats
	var cls_ok := true
	var all_cls: Array = []
	for id in Classes.BASE:
		all_cls.append(id)
	for id in Classes.MASTERS:
		all_cls.append(id)
	for id in all_cls:
		var st: Array = Gear.starter(id)
		cls_ok = cls_ok and Gear.has(str(st[0])) and Gear.is_start(str(st[0])) and Gear.stats(str(st[0])).is_empty()
		if id != "wanderer":
			var e := Equipment.new()
			e.apply(str(st[0]), "main")
			if str(st[1]) != "":
				e.apply(str(st[1]), "off")
			cls_ok = cls_ok and (Classes.info(id).weapons as Array).has(e.weapon_kind())
			if not cls_ok:
				print("      starter problem: ", id, " ", st, " ", e.weapon_kind())
	check(cls_ok, "every class (%d with the masters) has starter weapons: real pieces of its own kinds, with no stat bonus" % all_cls.size())
	# the rules
	var inv := Inventory.new()
	var eq := Equipment.new()
	inv.add("knight_sword", 1)
	var r: Dictionary = eq.equip(inv, "knight_sword", "bag", 0, 5)
	check(not r.ok and eq.get_id("main") == "" and inv.count("knight_sword") == 1 and str(r.msg).contains("level 9"), "level 9 gear is refused at level 5, nothing moves (%s)" % str(r.msg))
	r = eq.equip(inv, "knight_sword", "bag", 0, 9)
	check(r.ok and eq.get_id("main") == "knight_sword" and inv.used() == 0, "and goes on at level 9, out of the bag")
	inv.add("steel_sword", 1)
	var idx := 0
	r = eq.equip(inv, "steel_sword", "bag", idx, 9)
	check(r.ok and eq.get_id("main") == "steel_sword" and inv.slots[idx] != null and inv.slots[idx].id == "knight_sword", "a swap puts the old piece into the freed bag slot")
	r = eq.unequip(inv, "main")
	check(r.ok and eq.get_id("main") == "" and eq.weapon_kind() == "fists" and inv.count("steel_sword") == 1, "taking the weapon off leaves fists")
	# two hands
	eq.clear()
	inv.clear()
	inv.add("wooden_buckler", 1)
	inv.add("wooden_bow", 1)
	eq.equip(inv, "wooden_buckler", "bag", bag_idx_of(inv, "wooden_buckler"), 1)
	check(eq.get_id("off") == "wooden_buckler", "a shield goes in the off hand")
	r = eq.equip(inv, "wooden_bow", "bag", bag_idx_of(inv, "wooden_bow"), 1)
	check(r.ok and eq.get_id("main") == "wooden_bow" and eq.get_id("off") == "" and inv.count("wooden_buckler") == 1 and eq.models() == ["", "bow_wooden"], "a bow takes both hands: the shield goes to the bag, the bow is held in the left")
	r = eq.equip(inv, "wooden_buckler", "bag", bag_idx_of(inv, "wooden_buckler"), 1)
	check(not r.ok and eq.get_id("off") == "" and inv.count("wooden_buckler") == 1 and str(r.msg).contains("both hands"), "a shield is refused while the bow is on (%s)" % str(r.msg))
	check(eq.weapon_kind() == "bow", "the weapon kind is bow")
	# two daggers
	eq.clear()
	inv.clear()
	inv.add("iron_dagger", 2)
	inv.add("stiletto", 1)
	eq.equip(inv, "iron_dagger", "bag", bag_idx_of(inv, "iron_dagger"), 1)
	check(eq.slot_for("iron_dagger") == "off", "a second dagger goes to the off hand")
	r = eq.equip(inv, "iron_dagger", "bag", bag_idx_of(inv, "iron_dagger"), 1)
	check(r.ok and eq.get_id("off") == "iron_dagger" and eq.weapon_kind() == "dual_daggers" and eq.models() == ["dagger", "dagger"], "two daggers: main and off hand, and they count as dual daggers")
	r = eq.equip(inv, "stiletto", "bag", bag_idx_of(inv, "stiletto"), 5, "off")
	check(r.ok and eq.get_id("off") == "stiletto", "a dagger can be dragged onto the off hand slot")
	r = eq.equip(inv, "iron_sword", "bag", 0, 1, "off")
	check(not r.ok, "a sword does not go in the off hand")
	# accessories
	eq.clear()
	inv.clear()
	inv.add("might_ring", 1)
	inv.add("moon_ring", 1)
	inv.add("bone_charm", 1)
	eq.equip(inv, "might_ring", "bag", bag_idx_of(inv, "might_ring"), 9)
	eq.equip(inv, "moon_ring", "bag", bag_idx_of(inv, "moon_ring"), 9)
	check(eq.get_id("acc1") == "might_ring" and eq.get_id("acc2") == "moon_ring", "two accessories fill both accessory slots")
	eq.equip(inv, "bone_charm", "bag", bag_idx_of(inv, "bone_charm"), 9)
	check(eq.get_id("acc1") == "bone_charm" and inv.count("might_ring") == 1, "a third replaces the first and the old one goes to the bag")
	var tot := eq.totals()
	check(is_equal_approx(float(tot.matk), 3.0) and is_equal_approx(float(tot.mp), 8.0) and is_equal_approx(float(tot.crit), 0.02) and float(tot.atk) == 0.0, "totals add up what is worn (%s)" % str(tot))
	# a full bag
	eq.clear()
	inv.clear()
	for k in 20:
		inv.slots[k] = {"id": "slime_jelly", "n": 1}
	inv.box_add("steel_sword", 1)
	eq.apply("iron_sword", "main")
	var before := census(inv, eq)
	r = eq.equip(inv, "steel_sword", "box", -1, 5)
	check(r.ok and eq.get_id("main") == "steel_sword" and inv.box_count("iron_sword") == 1 and inv.box_count("steel_sword") == 0 and str(r.msg).contains("Item Box"), "with a full bag the old gear goes to the Item Box (%s)" % str(r.msg))
	check(total(census(inv, eq)) == total(before), "and nothing was lost or copied")
	r = eq.unequip(inv, "main")
	check(r.ok and inv.box_count("steel_sword") == 1 and str(r.msg).contains("Item Box"), "taking a piece off into a full bag sends it to the Item Box")
	# class changes: round and round, the items counted
	eq.clear()
	inv.clear()
	var order := ["wanderer", "swordsman", "mage", "archer", "acolyte", "thief", "tamer", "knight", "guardian", "wizard", "sage", "hunter", "bard", "priest", "monk", "assassin", "rogue", "beast_lord", "summoner", "grand_knight", "paladin", "archmage", "grandmaster", "shadow"]
	var counts: Array = []
	var allok := true
	var weapon_names := []
	for lap in 3:
		for cid in order:
			eq.class_change(inv, cid)
			if cid != "wanderer":
				var good: bool = (Classes.info(cid).weapons as Array).has(eq.weapon_kind()) or (eq.weapon_kind() == "fists" and (Classes.info(cid).weapons as Array).has("fists"))
				if not good:
					allok = false
					print("      class ", cid, " holds ", eq.weapon_kind(), " (", eq.get_id("main"), ")")
			elif eq.get_id("main") == "":
				allok = false
			if lap == 0:
				weapon_names.append("%s:%s" % [cid, eq.get_id("main")])
		counts.append(census(inv, eq))
	check(allok, "after every class change the main hand holds one of the class's weapon kinds")
	check(total(counts[1]) == total(counts[0]) and total(counts[2]) == total(counts[0]), "going round all %d classes three times makes no copies: %d, %d, %d pieces" % [order.size(), total(counts[0]), total(counts[1]), total(counts[2])])
	check(counts[1] == counts[0] and counts[2] == counts[0], "and the very same pieces: %s" % str(counts[0]))
	print("INFO  lap 1 weapons: ", weapon_names)
	# a full bag during a class change
	eq.clear()
	inv.clear()
	eq.class_change(inv, "swordsman")
	for k in 20:
		inv.slots[k] = {"id": "slime_jelly", "n": 1}
	eq.class_change(inv, "mage")
	check(eq.get_id("main") == "oak_staff" and inv.box_count("iron_sword") == 1, "a class change with a full bag sends the old weapon to the Item Box")
	eq.class_change(inv, "swordsman")
	check(eq.get_id("main") == "iron_sword" and inv.box_count("iron_sword") == 0 and inv.box_count("oak_staff") == 1, "and changing back brings the same sword out of it")
	# the Wanderer's blade makes way for the class's own
	eq.clear()
	inv.clear()
	eq.class_change(inv, "wanderer")
	check(eq.get_id("main") == "wanderer_sword" and Gear.info("wanderer_sword").model == "sword_2", "a Wanderer wears the Traveller's sword")
	eq.class_change(inv, "swordsman")
	check(eq.get_id("main") == "iron_sword" and inv.count("wanderer_sword") == 1, "the first class puts its own sword on and the old one is kept in the bag")
	# a better sword of the class's kind stays on
	inv.add("steel_sword", 1)
	eq.equip(inv, "steel_sword", "bag", bag_idx_of(inv, "steel_sword"), 5)
	eq.class_change(inv, "guardian")
	check(eq.get_id("main") == "steel_sword" and eq.get_id("off") == "heater_shield", "a Guardian keeps a better sword and gets the starter shield on the empty off hand")
	eq.class_change(inv, "mage")
	check(eq.get_id("main") == "oak_staff" and eq.get_id("off") == "" and inv.count("heater_shield") == 1 and inv.count("steel_sword") == 1, "a Mage puts the staff on and the sword and the shield away")
	# saving
	var dd := {"main": "steel_sword", "off": "no_such", "head": "iron_sword", "body": "plate_x", "acc2": "bone_charm", "feet": "steel_sabatons_heavy"}
	eq.from_dict(dd)
	check(eq.get_id("main") == "steel_sword" and eq.get_id("off") == "" and eq.get_id("head") == "" and eq.get_id("acc2") == "bone_charm" and eq.get_id("feet") == "steel_sabatons_heavy", "loading gear ignores unknown ids and pieces in the wrong slot")
	dd = {"main": "wooden_bow", "off": "wooden_buckler"}
	eq.from_dict(dd)
	check(eq.get_id("main") == "wooden_bow" and eq.get_id("off") == "", "an off hand under a two-hander in a save is dropped")
	eq.from_dict("junk")
	check(eq.worn().is_empty(), "a save with the wrong shape loads as nothing worn")

func bag_idx_of(inv, id: String) -> int:
	for i in inv.BAG_SLOTS:
		if inv.slots[i] != null and inv.slots[i].id == id:
			return i
	return -1

# ---------- part 2: in the game ----------

func reset(cls: String, level := 1) -> void:
	p.stats.level = level
	p.stats.set_class(cls)
	p.eq.clear()
	p.inv.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.full()

func snap() -> Dictionary:
	var st = p.stats
	st.hp = st.max_hp()
	return {"patk": st.patk(), "matk": st.matk(), "pdef": st.pdef(), "mdef": st.mdef(), "hp": st.max_hp(), "mp": st.max_mp(), "crit": st.crit(), "kind": st.weapon_kind, "prof": st.proficiency()}

func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001

func game() -> void:
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	clear_monsters()
	at(0.0, 20.0)
	await wait(0.5)
	# --- starter gear: the class weapon is a real piece with the same numbers as before ---
	reset("swordsman")
	check(p.eq.get_id("main") == "iron_sword" and p.stats.weapon_kind == "sword" and p.weapon_model == "sword" and p.offhand_model == "" and p.stats.weapon_atk == 0.0 and p.stats.proficiency() == 1.0, "a Swordsman starts with an iron sword: sword, full power, no bonus")
	reset("archer")
	check(p.eq.get_id("main") == "wooden_bow" and p.weapon_model == "" and p.offhand_model == "bow_wooden" and p._bow(), "an Archer starts with a bow held in the left hand")
	reset("guardian")
	check(p.eq.get_id("off") == "heater_shield" and p.offhand_model == "shield_heater", "a Guardian carries a shield")
	reset("monk")
	check(p.eq.get_id("main") == "cloth_wraps" and p.stats.weapon_kind == "gauntlets" and p._unarmed() and p.weapon_model == "", "a Monk wears cloth wraps: they count as fists")
	p.eq.slots.main = ""
	p.refresh_gear()
	check(p.stats.weapon_kind == "fists" and p._unarmed() and p.stats.proficiency() == 1.0, "with empty hands a Monk fights with fists at full power")
	reset("swordsman")
	p.eq.slots.main = ""
	p.refresh_gear()
	check(p.stats.weapon_kind == "fists" and near(p.stats.proficiency(), Classes.OFF_CLASS), "a Swordsman with empty hands fights with fists at off-class power")
	# --- the window ---
	reset("swordsman", 12)
	p.inv.add("steel_sword", 1)
	p.inv.add("scale_cuirass_medium", 1)
	p.inv.add("iron_cuirass_heavy", 1)
	p.inv.add("might_ring", 1)
	p.inv.add("moon_ring", 1)
	p.inv.add("wooden_bow", 1)
	p.inv.add("reinforced_shield", 1)
	p.inv.add("slime_jelly", 7)
	p.inv.add("potion_hp", 2)
	await wait(0.3)
	await tap(Settings.keys["bag"])
	await wait(0.3)
	check(bv.visible and hud.bag_open and bv.tab == 0, "I opens the window on the Item Box tab")
	await click((bv.L.tab1 as Rect2).get_center())
	await wait(0.2)
	check(bv.tab == 1 and not bv.search.visible and not bv.gridc.visible, "clicking Equipment shows the equipment tab (the search box and grid are hidden)")
	await shot("1_equipment_start_1280")
	# tooltip with a comparison
	var si := bag_idx("steel_sword")
	await mouse_move(slot_center(si))
	await wait(0.25)
	await shot("2_tooltip_compare_1280")
	# drag onto the main hand slot
	var b0 := snap()
	await drag_to(slot_center(si), eq_center("main"))
	await wait(0.2)
	var b1 := snap()
	check(p.eq.get_id("main") == "steel_sword" and bag_idx("iron_sword") >= 0 and bag_idx("steel_sword") < 0, "dragging the steel sword onto the main hand equips it, the iron sword goes to the bag")
	check(near(b1.patk - b0.patk, 12.0) and near(b1.pdef, b0.pdef) and near(b1.hp, b0.hp), "attack rises by exactly 12 (%.2f), nothing else moves" % (b1.patk - b0.patk))
	check(p.weapon_model == "sword_2" and p.stats.weapon_atk == 12.0, "the steel sword is in the hand (sword_2)")
	# double-click: the cuirass; right-click: a ring
	var ci := bag_idx("scale_cuirass_medium")
	await click(slot_center(ci), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	var b2 := snap()
	check(p.eq.get_id("body") == "scale_cuirass_medium" and near(b2.pdef - b1.pdef, 3.5) and near(b2.mdef - b1.mdef, 2.0) and near(b2.hp - b1.hp, 5.0), "a double-click on the scale cuirass puts it on: defence +3.5, magic defence +2, HP +5 exactly")
	check(p.stats.armor_weight == "medium" and not p.stats.over_armoured(), "medium armour is fine for a Swordsman")
	var ri := bag_idx("might_ring")
	await click(slot_center(ri), MOUSE_BUTTON_RIGHT)
	await wait(0.2)
	var b3 := snap()
	check(p.eq.get_id("acc1") == "might_ring" and near(b3.patk - b2.patk, 2.0), "a right-click on the ring puts it on: attack +2")
	var mi := bag_idx("moon_ring")
	await click(slot_center(mi), MOUSE_BUTTON_RIGHT)
	await wait(0.2)
	var b4 := snap()
	check(p.eq.get_id("acc2") == "moon_ring" and near(b4.matk - b3.matk, 3.0) and near(b4.mp - b3.mp, 8.0), "the second ring goes in the second accessory slot: magic +3, MP +8")
	await shot("3_equipment_part_1280")
	# the panel's numbers
	check(bv.selected().src == "eq" and bv.selected().id == "moon_ring", "the worn piece is selected")
	# select a worn piece and see its tooltip (no comparison with itself)
	await mouse_move(eq_center("body"))
	await wait(0.25)
	await shot("4_tooltip_worn_1280")
	# unequip: drag to a bag slot, double-click, right-click
	var ej := 12
	await drag_to(eq_center("acc2"), slot_center(ej))
	await wait(0.2)
	check(p.eq.get_id("acc2") == "" and p.inv.slots[ej] != null and p.inv.slots[ej].id == "moon_ring", "dragging a worn piece onto a free bag slot takes it off into that slot")
	var b5 := snap()
	check(near(b5.matk, b3.matk) and near(b5.mp, b3.mp), "the stats go back exactly")
	await click(eq_center("acc1"), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("acc1") == "" and bag_idx("might_ring") >= 0, "a double-click on a worn piece takes it off")
	await click(eq_center("body"), MOUSE_BUTTON_RIGHT)
	await wait(0.2)
	check(p.eq.get_id("body") == "" and bag_idx("scale_cuirass_medium") >= 0 and near(snap().pdef, b1.pdef), "a right-click on a worn piece takes it off; defence is back to %.1f" % snap().pdef)
	# a drag from the bag onto the wrong slot is refused
	await drag_to(slot_center(bag_idx("might_ring")), eq_center("head"))
	await wait(0.2)
	check(p.eq.get_id("head") == "" and bag_idx("might_ring") >= 0 and bv.msg.contains("does not go"), "a ring dropped on the head slot is refused (%s)" % bv.msg)
	# the Equip button
	await click(slot_center(bag_idx("might_ring")))
	check(bv.selected().id == "might_ring", "clicking selects")
	await click((bv.L.b_use as Rect2).get_center())
	await wait(0.2)
	check(p.eq.get_id("acc1") == "might_ring", "the Equip button puts the selected piece on")
	# --- the level limit, in red and as a hard rule ---
	p.stats.level = 3
	p.inv.add("knight_sword", 1)
	var ki := bag_idx("knight_sword")
	await click(slot_center(ki), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("main") == "steel_sword" and bv.msg.contains("level 9"), "a level 9 sword is refused at level 3 (%s)" % bv.msg)
	await mouse_move(slot_center(ki))
	await wait(0.3)
	await shot("5_tooltip_level_1280")
	p.stats.level = 12
	# --- two-handed: the bow ---
	var bi := bag_idx("wooden_bow")
	var sh := bag_idx("reinforced_shield")
	await click(slot_center(sh), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("off") == "reinforced_shield", "a shield goes on the off hand")
	var base_def: float = snap().pdef
	await click(slot_center(bag_idx("wooden_bow")), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("main") == "wooden_bow" and p.eq.get_id("off") == "" and bag_idx("reinforced_shield") >= 0, "a bow takes both hands: the shield comes off")
	check(p.weapon_model == "" and p.offhand_model == "bow_wooden" and p._bow(), "the bow is shown in the left hand")
	check(bv.msg.contains("70%") and bv.msg.contains("Swordsman"), "the message says the bow is not a Swordsman's weapon, in plain words (%s)" % bv.msg)
	check(near(p.stats.proficiency(), Classes.OFF_CLASS), "off-class power: 70%")
	await shot("6_two_handed_1280")
	await drag_to(slot_center(bag_idx("reinforced_shield")), eq_center("off"))
	await wait(0.2)
	check(p.eq.get_id("off") == "" and bv.msg.contains("both hands"), "a shield dragged onto the taken off hand slot is refused (%s)" % bv.msg)
	# arts need a class weapon
	await tap(Settings.keys["bag"])
	await wait(0.2)
	p.stats.sp = p.stats.max_sp()
	p.sys_queue.clear()
	p.art_cd.clear()
	var mp0: float = p.stats.mp
	p._use_art(1)
	check(float(p.art_cd.get("power_slash", 0.0)) == 0.0 and p.atk_t < 0.0 and p.stats.sp == p.stats.max_sp() and p.sys_queue.any(func(t): return str(t).contains("class weapon")), "Power Slash is refused with a bow in hand, with a message (%s)" % str(p.sys_queue))
	# back to the sword: the art works
	var r: Dictionary = p.equip_item("steel_sword", "bag", bag_idx("steel_sword"))
	check(r.ok and p.stats.proficiency() == 1.0, "the sword goes back on")
	p.stats.sp = p.stats.max_sp()
	p.art_cd.clear()
	p.atk_t = -1.0
	p._use_art(1)
	check(float(p.art_cd.get("power_slash", 0.0)) > 0.0 and p.atk_t >= 0.0, "and Power Slash works again")
	await wait(1.2)
	# --- armour weight slows ---
	reset("mage", 12)
	p.inv.add("steel_plate_heavy", 1)
	p.inv.add("silk_robe_cloth", 1)
	at(0.0, 20.0, 0.0)
	var cloth_speed := await run_speed()
	var rr: Dictionary = p.equip_item("steel_plate_heavy", "bag", bag_idx("steel_plate_heavy"))
	check(rr.ok and p.stats.over_armoured() and p.stats.armor_weight == "heavy" and str(rr.msg).contains("heavy"), "heavy plate on a Mage: allowed, and the message warns (%s)" % str(rr.msg))
	check(near(p.stats.move_mult(), 0.9), "the move multiplier is 0.9")
	at(0.0, 20.0, 0.0)
	var heavy_speed := await run_speed()
	check(heavy_speed < cloth_speed * 0.95 and heavy_speed > cloth_speed * 0.85, "a Mage in heavy plate runs 10%% slower: %.2f m/s against %.2f" % [heavy_speed, cloth_speed])
	check(Gear.note("steel_plate_heavy", "mage")[1] == "warn" and str(Gear.note("steel_plate_heavy", "mage")[0]).contains("Too heavy"), "the panel says so before you put it on")
	p.unequip_slot("body")
	check(not p.stats.over_armoured(), "off again, no more penalty")
	# --- a Mage with a sword: a class weapon is needed for arts ---
	reset("mage", 12)
	p.inv.add("iron_sword", 1)
	p.equip_item("iron_sword", "bag", bag_idx("iron_sword"))
	check(near(p.stats.proficiency(), Classes.OFF_CLASS) and str(Gear.note("iron_sword", "mage")[0]).contains("will not work"), "a Mage with a sword hits at 70% and the note says arts will not work")
	p.sys_queue.clear()
	p.stats.mp = p.stats.max_mp()
	p._use_art(1)
	check(p.cast.is_empty() and p.stats.mp == p.stats.max_mp() and p.sys_queue.size() > 0, "Fire Bolt is refused with a sword in hand")
	# --- changing gear in the middle of a draw, a swing, a cast ---
	reset("archer", 12)
	p.inv.add("yew_longbow", 1)
	p.inv.add("iron_sword", 1)
	clear_monsters()
	at(0.0, 20.0, 0.0)
	await wait(0.3)
	var arrows0: int = p.bow_loosed
	key(Settings.keys["attack"], true)
	await wait(0.1)
	check(p.atk_t >= 0.0 and p.atk_kind == "shot", "an arrow is being drawn")
	var rd: Dictionary = p.equip_item("iron_sword", "bag", bag_idx("iron_sword"))
	check(not rd.ok and p.eq.get_id("main") == "wooden_bow" and p._bow(), "changing weapons in the middle of a draw is refused (%s)" % str(rd.msg))
	var ru: Dictionary = p.unequip_slot("main")
	check(not ru.ok and p.eq.get_id("main") == "wooden_bow", "so is taking the bow off")
	for i in 300:                                              # an arrow flies only from a full draw
		if p.atk_t >= 0.85:
			break
		await physics_frame
	key(Settings.keys["attack"], false)
	await wait(0.8)
	check(p.bow_loosed == arrows0 + 1 and p.atk_t < 0.0, "the draw ended with exactly one arrow (%d)" % (p.bow_loosed - arrows0))
	var rl: Dictionary = p.equip_item("yew_longbow", "bag", bag_idx("yew_longbow"))
	check(rl.ok and p.eq.get_id("main") == "yew_longbow" and p.weapon_model == "" and p.offhand_model == "bow_wooden2", "after the shot the longbow goes on")
	# a swing
	reset("swordsman", 12)
	p.inv.add("steel_sword", 1)
	await wait(0.2)
	key(Settings.keys["attack"], true)
	await wait(0.1)
	var sw: bool = p.atk_t >= 0.0
	key(Settings.keys["attack"], false)
	var rs: Dictionary = p.equip_item("steel_sword", "bag", bag_idx("steel_sword"))
	check(sw and not rs.ok and p.eq.get_id("main") == "iron_sword", "changing weapons in the middle of a sword swing is refused (%s)" % str(rs.msg))
	await wait(1.0)
	rs = p.equip_item("steel_sword", "bag", bag_idx("steel_sword"))
	check(rs.ok, "and allowed once the swing is over")
	# a cast
	reset("mage", 12)
	p.inv.add("sorcerer_staff", 1)
	p.stats.mp = p.stats.max_mp()
	p.art_cd.clear()
	p._use_art(1)
	var cast_on: bool = not p.cast.is_empty()
	var mp1: float = p.stats.mp
	var rc: Dictionary = p.equip_item("sorcerer_staff", "bag", bag_idx("sorcerer_staff"))
	check(cast_on and not rc.ok and not p.cast.is_empty() and p.eq.get_id("main") == "oak_staff", "changing weapons in the middle of a cast is refused, the cast goes on (%s)" % str(rc.msg))
	await wait(2.5)
	check(p.cast.is_empty() and p.stats.mp >= mp1 - 0.01 and p.atk_t < 0.0, "the cast finished by itself")
	# a forced change (class change or load) cancels cleanly
	p.stats.mp = p.stats.max_mp()
	p.art_cd.clear()
	p._use_art(1)
	check(not p.cast.is_empty(), "a cast is under way")
	p.stats.set_class("swordsman")
	p.equip_class()
	check(p.cast.is_empty() and p.atk_t < 0.0 and p.charge_t < 0.0 and not p.bow_live, "a class change in the middle of a cast cancels it cleanly")
	# --- the Gear filter and equipping from the Item Box ---
	reset("swordsman", 12)
	p.inv.box_add("knight_sword", 1)
	p.inv.box_add("hide_jerkin_light", 1)
	p.inv.box_add("jade_amulet", 1)
	p.inv.box_add("slime_jelly", 50)
	p.inv.box_add("potion_hp", 5)
	await tap(Settings.keys["bag"])
	await wait(0.3)
	await click((bv.L.tab0 as Rect2).get_center())
	await wait(0.2)
	await click((bv.L.chip3 as Rect2).get_center())
	await wait(0.2)
	check(bv.filter == 3 and bv.list.size() == 3 and bv.list.all(func(i): return Items.is_gear(i)), "the Gear chip lists the gear in the Item Box only (%s)" % str(bv.list))
	await shot("7_gear_filter_1280")
	await click(box_center("knight_sword"), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("main") == "knight_sword" and p.inv.box_count("knight_sword") == 0 and p.inv.count("iron_sword") == 1, "a double-click on gear in the Item Box equips it straight from there")
	await click(box_center("jade_amulet"), MOUSE_BUTTON_RIGHT)
	await wait(0.2)
	check(p.eq.get_id("acc1") == "jade_amulet" and p.inv.box_count("jade_amulet") == 0, "and so does a right-click")
	await click((bv.L.chip0 as Rect2).get_center())
	await wait(0.1)
	# drag a bag item onto the Equipment tab equips it
	p.inv.add("traveller_cloak", 1)
	await wait(0.2)
	await drag_to(slot_center(bag_idx("traveller_cloak")), (bv.L.tab1 as Rect2).get_center())
	await wait(0.2)
	check(p.eq.get_id("cloak") == "traveller_cloak", "dropping gear on the Equipment tab equips it")
	# non-gear still moves across as before
	await click(slot_center(bag_idx("iron_sword")), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	check(p.eq.get_id("main") == "iron_sword" and p.inv.count("knight_sword") == 1, "a double-click on a bag piece equips it and the old one goes to the bag")
	await tap(Settings.keys["bag"])
	await wait(0.2)
	# --- the status window (Tab) shows the gear's attack and defence ---
	reset("swordsman", 12)
	p.inv.add("steel_sword", 1)
	p.equip_item("steel_sword", "bag", bag_idx("steel_sword"))
	p.give_starter_set()
	await tap(Settings.keys["status"])
	await wait(0.3)
	var txt: String = hud.status_lines.text
	check(txt.contains("Gear: +12 attack") and txt.contains("defence"), "the status window shows what the gear adds (%s)" % txt.split("\n")[-2])
	await shot("8_status_1280")
	await tap(Settings.keys["status"])
	await wait(0.2)
	# --- the guild's gift ---
	reset("mage", 1)
	p.give_starter_set()
	check(p.eq.get_id("head") == "linen_hood_cloth" and p.eq.get_id("body") == "linen_robe_cloth" and p.eq.get_id("hands") == "linen_gloves_cloth" and p.eq.get_id("feet") == "linen_sandals_cloth", "a Mage is given the full Linen (cloth) set")
	reset("archer", 1)
	p.give_starter_set()
	check(p.eq.get_id("body") == "hide_jerkin_light" and p.stats.armor_weight == "light" and not p.stats.over_armoured(), "an Archer is given the full Hide (light) set")
	for cid in Classes.base_ids():
		reset(cid, 1)
		p.give_starter_set()
		check(p.stats.armor_weight in ["cloth", "light"] and p.eq.get_id("head") != "" and p.eq.get_id("feet") != "" and not p.stats.over_armoured(), "the %s gets a full set that suits it (%s)" % [cid, p.stats.armor_weight])
	# --- drops ---
	await drops()
	# --- saves ---
	await saves()
	# --- the window at 800x600 ---
	await shots_800()
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

# how fast the player runs after 1.4 s holding forward
func run_speed() -> float:
	p.sprint = false
	key(Settings.keys["fwd"], true)
	await wait(1.4)
	var v: float = p.hspeed()
	key(Settings.keys["fwd"], false)
	await wait(0.4)
	return v

# did the system voice say this (it is moved from the player's queue to the HUD's feed within a frame)?
func said(t: String) -> bool:
	for x in p.sys_queue:
		if str(x).contains(t):
			return true
	for it in hud.feed_items:
		if (it[0] as Control).find_children("*", "Label", true, false).any(func(l): return (l as Label).text.contains(t)):
			return true
	return false

func drops() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var n := 6000
	var got := {}
	for kind in Loot.GEAR:
		var c := 0
		for i in n:
			var g: String = Loot.gear_roll(kind, int(Monster.KINDS[kind].lv), r)
			if g != "":
				c += 1
				got[g] = true
				var lvl: int = int(Monster.KINDS[kind].lv)
				if Gear.lv(g) > lvl + 2 or Gear.lv(g) < lvl - 7 or Gear.is_start(g):
					check(false, "%s dropped %s out of its level window or a starter piece" % [kind, g])
		var f := float(c) / n
		var want: float = float(Loot.GEAR[kind][0])
		check(absf(f - want) < 0.02, "%s (level %d) leaves gear %.1f%% of the time (table %.0f%%)" % [kind, Monster.KINDS[kind].lv, f * 100.0, want * 100.0])
	check(Loot.GEAR.goblin[0] > Loot.GEAR.wolf[0] and Loot.GEAR.yeti[0] > 0.5 and Loot.GEAR.wolf[0] >= 0.03 and Loot.GEAR.wolf[0] <= 0.06, "ordinary monsters 3-6%, goblins more, the yeti most")
	# a goblin's gear is a weapon; a yeti's matches its level
	var weapons := true
	for i in 3000:
		var g: String = Loot.gear_roll("goblin", 4, r)
		if g != "" and Gear.slot_of(g) != "main" and Gear.slot_of(g) != "off":
			weapons = false
	check(weapons, "a goblin only carries weapons and shields")
	var rar := {}
	for i in 3000:
		var g: String = Loot.gear_roll("yeti", 10, r)
		if g != "":
			rar[Gear.info(g).rar] = int(rar.get(Gear.info(g).rar, 0)) + 1
	check(rar.has(1) and rar.has(2), "the yeti leaves uncommon and rare gear (%s)" % str(rar))
	# the real drop: a pickup in the rarity colour, picked up with a message that names it
	clear_monsters()
	reset("swordsman", 12)
	at(0.0, 20.0)
	await wait(0.4)
	loot.clear()
	var pk: Dictionary = loot.spawn("knight_sword", 1, p.global_position + Vector3(4.0, 0, 0))
	var mat: StandardMaterial3D = (pk.gem as MeshInstance3D).material_override
	var rc: Color = Items.rarity_col("knight_sword")
	check(absf(mat.emission.r - rc.r) < 0.01 and absf(mat.emission.b - rc.b) < 0.01, "a rare piece lies on the ground as a gem in the rare colour")
	p.sys_queue.clear()
	p.global_position += Vector3(3.9, 0, 0)
	await wait(1.0)
	check(p.inv.count("knight_sword") == 1 and said("Knight's sword (rare sword)"), "walking over it picks it up and the system voice names it")
	# a monster killed with a rigged roll leaves gear
	loot.clear()
	at(0.0, 20.0)
	var found := 0
	for i in 40:
		var m := spawn("goblin", p.global_position + Vector3(8.0, 0, 0))
		m.rng.seed = 100 + i
		m.stats.hp = 0.0
		m._die()
		await wait(0.02)
		for pk2 in loot.pickups:
			if Gear.has(str(pk2.id)):
				found += 1
		loot.clear()
		m.queue_free()
	check(found >= 1 and found <= 14, "goblins killed in the world leave gear now and then (%d of 40)" % found)
	clear_monsters()

func saves() -> void:
	reset("archer", 12)
	p.inv.add("yew_longbow", 1)
	p.inv.add("scale_helm_medium", 1)
	p.inv.add("vigor_ring", 1)
	p.equip_item("yew_longbow", "bag", bag_idx("yew_longbow"))
	p.equip_item("scale_helm_medium", "bag", bag_idx("scale_helm_medium"))
	p.equip_item("vigor_ring", "bag", bag_idx("vigor_ring"))
	p.stats.full()
	var hp_full: float = p.stats.hp
	var worn: Dictionary = p.eq.to_dict()
	var cnt := census(p.inv, p.eq)
	check(SaveGame.VERSION == 9, "the save version is 9")
	check(SaveGame.save(p), "saving works")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	check(int(d.version) == 9 and d.has("equip") and d.equip.main == "yew_longbow", "the file has the gear worn")
	p.eq.clear()
	p.inv.clear()
	p.refresh_gear()
	check(SaveGame.load_into(p), "loading works")
	check(p.eq.to_dict() == worn and census(p.inv, p.eq) == cnt, "the same gear is worn after loading, with nothing extra")
	check(p.weapon_model == "" and p.offhand_model == "bow_wooden2" and p.stats.weapon_kind == "bow" and p.stats.armor > 0.0 and p.stats.gear_hp == 28.0, "the bow shows in the hand and the stats are right at once after loading")
	check(is_equal_approx(p.stats.hp, hp_full), "and HP is not cut down by the loaded gear's missing bonus (%.0f of %.0f)" % [p.stats.hp, hp_full])
	# old saves: the class's starter weapon, everything else as it was
	for ver in [4, 5, 6]:
		var old := d.duplicate(true)
		old.erase("equip")
		old.version = ver
		if ver < 6:
			old.erase("bag")
			old.erase("quick")
		var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify(old))
		f.close()
		p.eq.slots.body = "iron_cuirass_heavy"
		var ok := SaveGame.load_into(p)
		check(ok and p.stats.cls == "archer" and p.eq.get_id("main") == "wooden_bow" and p.eq.get_id("body") == "" and p.eq.worn().size() == 1 and p.weapon_model == "" and p.offhand_model == "bow_wooden", "a version %d save loads with the Archer's starter bow on and nothing else worn" % ver)
	# a v4 save of an old class id
	var v4 := d.duplicate(true)
	v4.erase("equip")
	v4.erase("bag")
	v4.version = 3
	v4["class"] = "warrior"
	v4.class_levels = {"warrior": {"lv": 3, "xp": 0}}
	var f4 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f4.store_string(JSON.stringify(v4))
	f4.close()
	check(SaveGame.load_into(p) and p.stats.cls == "swordsman" and p.eq.get_id("main") == "iron_sword" and p.stats.weapon_kind == "sword", "a version 3 Warrior becomes a Swordsman with the iron sword")
	# unknown ids and bad slots
	var odd := d.duplicate(true)
	odd.equip = {"main": "no_such_sword", "off": "iron_sword", "head": "steel_greathelm_heavy", "acc1": "might_ring", "junk": "x"}
	var f2 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(odd))
	f2.close()
	check(SaveGame.load_into(p) and p.eq.get_id("main") == "" and p.eq.get_id("off") == "" and p.eq.get_id("head") == "steel_greathelm_heavy" and p.eq.get_id("acc1") == "might_ring" and p.stats.weapon_kind == "fists", "unknown ids and pieces in the wrong slot are ignored")
	var f3 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	d.equip = "garbage"
	f3.store_string(JSON.stringify(d))
	f3.close()
	check(SaveGame.load_into(p) and p.eq.get_id("main") == "wooden_bow", "a broken equip entry falls back to the class's starter weapon")
	# dying keeps everything
	p.eq.slots.head = "scale_helm_medium"
	p.refresh_gear()
	var before := census(p.inv, p.eq)
	var worn2: Dictionary = p.eq.to_dict()
	p._die()
	await wait(4.5)
	check(p.dead_t < 0.0 and p.eq.to_dict() == worn2 and census(p.inv, p.eq) == before, "dying and waking up in town keeps every piece of gear, worn and carried")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))

func shots_800() -> void:
	reset("swordsman", 12)
	for id in ["steel_sword", "scale_cuirass_medium", "might_ring", "reinforced_shield", "wooden_bow", "gilded_sword", "hide_cap_light", "wayfarer_cloak"]:
		p.inv.add(id, 1)
	p.inv.add("potion_hp", 3)
	p.inv.add("slime_jelly", 12)
	for id in Gear.all_ids():
		if int(Gear.info(id).lv) <= 14:
			p.inv.box_add(id, 1)
	p.inv.box_add("slime_jelly", 500)
	p.inv.box_add("yeti_fur", 7)
	p.stats.level = 6
	DisplayServer.window_set_size(Vector2i(800, 600))
	await wait(1.0)
	await tap(Settings.keys["bag"])
	await wait(0.3)
	await click((bv.L.tab1 as Rect2).get_center())
	await wait(0.2)
	print("INFO  800x600: tab=%d tab1=%s viewport=%s window=%s open=%s" % [bv.tab, str(bv.L.tab1), str(root.get_visible_rect().size), str(DisplayServer.window_get_size()), str(bv.is_open)])
	await shot("1_equipment_empty_800")
	var vsz := root.get_visible_rect().size
	var cut := false
	for h in bv.hits:
		cut = cut or not Rect2(Vector2.ZERO, vsz).encloses(h.r)
	check(bv.win.position.x >= 0.0 and bv.win.end.x <= vsz.x and bv.win.end.y <= vsz.y and not cut, "the window and every slot fit an 800x600 screen")
	await click(slot_center(bag_idx("steel_sword")), MOUSE_BUTTON_LEFT, true)
	await click(slot_center(bag_idx("scale_cuirass_medium")), MOUSE_BUTTON_LEFT, true)
	await click(slot_center(bag_idx("might_ring")), MOUSE_BUTTON_LEFT, true)
	await click(slot_center(bag_idx("hide_cap_light")), MOUSE_BUTTON_LEFT, true)
	await click(slot_center(bag_idx("wayfarer_cloak")), MOUSE_BUTTON_LEFT, true)
	await wait(0.2)
	await click(slot_center(bag_idx("reinforced_shield")))
	await mouse_move(slot_center(bag_idx("reinforced_shield")))
	await wait(0.3)
	await shot("2_equipment_part_800")
	await mouse_move(slot_center(bag_idx("gilded_sword")))
	await wait(0.3)
	await shot("3_tooltip_compare_800")
	await mouse_move(eq_center("off"))
	await wait(0.3)
	await shot("3b_tooltip_empty_800")
	await click(slot_center(bag_idx("wooden_bow")), MOUSE_BUTTON_LEFT, true)
	await wait(0.3)
	await shot("4_equipment_bow_800")
	await click((bv.L.tab0 as Rect2).get_center())
	await click((bv.L.chip3 as Rect2).get_center())
	await wait(0.2)
	await mouse_move(box_center("steel_sabatons_heavy") if box_center("steel_sabatons_heavy").x > 0 else Vector2(10, 10))
	await wait(0.3)
	await shot("5_gear_filter_800")
	var cut2 := false
	for h in bv.hits:
		cut2 = cut2 or not Rect2(Vector2.ZERO, vsz).encloses(h.r)
	check(not cut2, "every chip, slot and button is on screen with the Gear filter at 800x600")
	await tap(Settings.keys["bag"])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(0.8)
	reset("swordsman", 12)
	for id in ["steel_sword", "scale_cuirass_medium", "might_ring", "reinforced_shield", "hide_cap_light", "wayfarer_cloak", "gilded_sword", "scale_helm_medium"]:
		p.inv.add(id, 1)
	p.inv.add("potion_hp", 3)
	for id in ["steel_sword", "scale_cuirass_medium", "might_ring", "reinforced_shield", "scale_helm_medium", "wayfarer_cloak"]:
		p.equip_item(id, "bag", bag_idx(id))
	await tap(Settings.keys["bag"])
	await wait(0.3)
	await click((bv.L.tab1 as Rect2).get_center())
	await mouse_move(slot_center(bag_idx("gilded_sword")))
	await wait(0.3)
	await shot("6_equipment_full_1280")
	await tap(Settings.keys["bag"])
	await wait(0.2)

func _run() -> void:
	logic()
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	loot = main.get_node_or_null("Loot")
	for c in main.get_children():
		if c.get_script() == Loot:
			loot = c
	bv = hud.bagview
	await game()
