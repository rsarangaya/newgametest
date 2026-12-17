extends SceneTree
# Windowed: pictures of the shop windows, found by talking to the shopkeeper and the blacksmith: both shops, every tab, as a Swordsman
# and as a Mage, at 1280x720 and 1920x1080, plus a long name, a poor player, the class filter, a question, a full bag and a crowded list.
# Run: godot --path godot -s res://tests/shopshots.gd -- <dir>
const Settings := preload("res://scripts/settings.gd")
const Shops := preload("res://scripts/shops.gd")
var out := "user://shopshots"
var fails := 0
var main: Node
var p
var hud
var sv
var I
var made: Array = []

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

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(n + ".png"))
	made.append(n + ".png")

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
	await wait(0.2)

func mouse_move(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await wait(0.1)

func click(pos: Vector2) -> void:
	await mouse_move(pos)
	for d in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = d
		Input.parse_input_event(e)
		await wait(0.08)

# into the building by its front door, then up to the person who sells and E
func visit(id: String) -> void:
	var b: Dictionary = {}
	for x in I.buildings:
		if x.id == id:
			b = x
	var f: Vector3 = b.face_out
	p.global_position = b.door_out + f * 1.0 + Vector3.UP * 0.2
	p.yaw = atan2(f.x, f.z)
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.0)
	var who = null
	for s in I.rooms[id].people:
		if s.has_meta("shop"):
			who = s
	for tries in 3:                                                 # a walker may be the nearest person: stand closer and try again
		for s in I.rooms[id].people:
			if s != who and "path" in s:
				s.path.clear()
		var to: Vector3 = who.global_position - p.global_position
		to.y = 0
		p.global_position = who.global_position - to.normalized() * (0.9 - 0.2 * tries) + Vector3.UP * 0.1
		p.yaw = atan2(-to.x, -to.z)
		await wait(0.5)
		await tap(Settings.keys["interact"])
		await wait(0.5)
		if hud.shop_open:
			break
		if hud.ui_open():
			await tap(KEY_ESCAPE)
	await wait(0.6)                                                 # the arrival messages are still queued behind the window: nothing to clear

func leave_shop() -> void:
	if hud.shop_open:
		await tap(KEY_ESCAPE)
	var r: Dictionary = I.rooms[I.inside]
	p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
	p.yaw = 0.0
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.0)

func setup_player(cls: String, level: int, gold: int) -> void:
	p.stats.level = level
	p.stats.set_class(cls)
	p.eq.clear()
	p.inv.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.give_starter_set()
	p.stats.full()
	p.money = gold
	for e in [["wolf_pelt", 12], ["slime_jelly", 30], ["goblin_ear", 7], ["stone_small", 4], ["potion_hp", 3], ["jerky", 2], ["steel_sword", 1], ["hide_cap_light", 1], ["silk_robe_cloth", 1], ["traveller_cloak", 1], ["wolf_fang", 3], ["bat_wing", 5]]:
		p.inv.add(e[0], e[1])
	p.inv.add("iron_sword" if cls != "mage" else "oak_staff", 1)
	p.inv.box_add("slime_core", 2)
	p.inv.box_add("wolf_pelt", 20)
	p.inv.box_add("old_bone", 30)
	p.inv.box_add("moon_ring", 1)

func tabs_of(shop: String, tag: String) -> void:
	await visit(shop)
	check(hud.shop_open, "%s: the window opens" % tag)
	for t in 3:
		if t == 2:
			sv.buyback.clear()
			for e in [["wolf_pelt", 3], ["goblin_ear", 2], ["potion_hp", 1], ["woodsman_axe", 1]]:       # real sales, at the real prices (a spare axe in the bag: a worn piece cannot be sold)
				if e[0] == "woodsman_axe":
					p.inv.add("woodsman_axe", 1)
				sv.sell("bag", e[0], e[1])
		sv.set_tab(t)
		await wait(0.4)
		var c: Vector2 = sv.row_center(str(sv.list[1].id)) if sv.list.size() > 1 else Vector2(640, 360)
		await mouse_move(c)
		await wait(0.3)
		await shot("%s_%s" % [tag, ["buy", "sell", "buyback"][t]])
	await leave_shop()

func _run() -> void:
	await wait(5.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	p = main.player
	I = main.interior_node
	sv = hud.shopview
	hud.playing = true
	hud.hint_t = 0.0
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await wait(1.0)
		for cls in ["swordsman", "mage"]:
			setup_player(cls, 3, 340)
			for shop in ["shop", "smithy"]:
				await tabs_of(shop, "%dx%d_%s_%s" % [sz.x, sz.y, cls, shop])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(1.0)
	# a poor player, the class filter, a long name, a question, a full bag
	setup_player("swordsman", 2, 7)
	await visit("smithy")
	sv.select_id("steel_sword")
	await wait(0.4)
	await shot("poor_smithy_buy")
	sv.set_filter(3)
	await wait(0.4)
	await shot("class_filter_swordsman_smithy")
	await leave_shop()
	setup_player("mage", 3, 340)
	await visit("smithy")
	sv.set_filter(3)
	await wait(0.4)
	await shot("class_filter_mage_smithy")
	sv.set_filter(0)
	sv.shop.title = "Ironhand's Fine Smithy and Armoury of Aldwick Town"
	sv.shop.keeper = "the very long-named blacksmith of the northern road"
	sv.say_line = "Ironhand's the name, and the steel is the best this side of Ironcrest, as my father and his father used to say whenever anyone asked."
	sv.invalidate()
	sv.select_id("scale_cuirass_medium")
	await wait(0.4)
	await shot("long_names_smithy")
	await leave_shop()
	setup_player("swordsman", 5, 900)
	for i in 14:
		p.inv.add("slime_jelly", 99)
	p.inv.add("slime_core", 1)
	await visit("shop")
	sv.set_tab(1)
	sv.select_id("slime_core")
	await wait(0.3)
	await click(sv.L.act.get_center())
	await wait(0.4)
	check(sv.confirming(), "selling a rare item asks first")
	await shot("question_sell_rare")
	await tap(KEY_ESCAPE)
	sv.act_sell_all()
	await wait(0.4)
	await shot("question_sell_all")
	await tap(KEY_ESCAPE)
	sv.set_tab(0)
	sv.select_id("potion_hp")
	for i in 5:
		sv.set_amount(sv.amount + 1)
	await wait(0.4)
	await shot("buy_amount_full_bag")
	await leave_shop()
	print("pictures: %d" % made.size())
	for n in made:
		print("  " + out.path_join(n))
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
