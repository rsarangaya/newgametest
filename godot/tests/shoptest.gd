extends SceneTree
# Needs a window
# Windowed: the shops. Part 1 is data (shops.gd: what each shop sells, who is served, the price rules, a table of gold per kill against the
# prices). Part 2 plays it with real key and mouse events: E next to the shopkeeper and the blacksmith opens the window with the greeting,
# the player cannot move or fight, buying one and many, too little gold, a full bag (the rest goes to the Item Box), selling from the bag
# and the Item Box, the question for good pieces, "Sell all materials", buying back, every way of closing, a rebound talk key, the class
# filter, the comparison with what is worn, pieces above your level, saves, windows of 800x600 to 1920x1080, and a few hundred random
# deals with gold and items counted after each one. Screenshots go to <dir>.
# Run: godot --path godot -s res://tests/shoptest.gd -- <dir>
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Shops := preload("res://scripts/shops.gd")
const Classes := preload("res://scripts/classes.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://shop"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var sv
var I
var stub                                   # stands in for the sound player: logs the names
var real_sfx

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
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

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
	await wait(0.08)

func mouse_btn(pos: Vector2, down: bool, dbl := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.double_click = dbl
	Input.parse_input_event(e)
	await wait(0.08)

func click(pos: Vector2, dbl := false) -> void:
	await mouse_move(pos)
	await mouse_btn(pos, true, dbl)
	await mouse_btn(pos, false)

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

# ---------- helpers ----------

# every item in the bag and the Item Box (and worn), as id -> count
func census() -> Dictionary:
	var c := {}
	for s in p.inv.slots:
		if s != null:
			c[s.id] = int(c.get(s.id, 0)) + int(s.n)
	for id in p.inv.box:
		c[id] = int(c.get(id, 0)) + int(p.inv.box[id])
	for id in p.eq.worn():
		c[id] = int(c.get(id, 0)) + 1
	return c

func same(a: Dictionary, b: Dictionary) -> bool:
	for id in a:
		if int(a[id]) != int(b.get(id, 0)):
			return false
	for id in b:
		if int(a.get(id, 0)) != int(b[id]):
			return false
	return true

func feed_text() -> String:
	var t := ""
	for it in hud.feed_items:
		for l in (it[0] as Control).find_children("*", "Label", true, false):
			t += (l as Label).text + " | "
	for q in p.sys_queue:
		t += str(q) + " | "
	return t

func reset(cls: String, level := 1, gold := 0) -> void:
	p.stats.level = level
	p.stats.set_class(cls)
	p.eq.clear()
	p.inv.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.full()
	p.money = gold
	p.quick = ""

func install_stub() -> void:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar log: Array = []\nfunc play(n: String, db := 0.0, pitch := 1.0) -> void:\n\tlog.append(n)\n"
	g.reload()
	stub = Node.new()
	stub.set_script(g)
	root.add_child(stub)
	real_sfx = p.sfx
	p.sfx = stub

func heard(n: String) -> bool:
	return stub.log.has(n)

# into the building by its front door, then up to the person who sells and E: the window opens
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
	await stand_by_keeper()
	await tap(Settings.keys["interact"])
	await wait(0.5)

func keeper():
	for s in I.rooms[I.inside].people:
		if s.has_meta("shop"):
			return s
	return null

func stand_by_keeper() -> void:
	var who = keeper()
	var to: Vector3 = who.global_position - p.global_position
	to.y = 0
	p.global_position = who.global_position - to.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to.x, -to.z)
	p.velocity = Vector3.ZERO
	# a walker (the old lady) can pass closer than the keeper, and the talk key goes to whoever is nearest: send her off and hold her
	for s in I.rooms[I.inside].people:
		if s != who and not s.path.is_empty() and s.global_position.distance_to(p.global_position) < 3.5:
			var away: Vector3 = s.global_position - p.global_position
			away.y = 0
			s.global_position += away.normalized() * 4.0
			s.wait = 3.0
	await wait(0.5)

func reopen() -> void:
	await stand_by_keeper()
	await tap(Settings.keys["interact"])
	await wait(0.4)

func leave_room() -> void:
	if hud.shop_open:
		await tap(KEY_ESCAPE)
	if I.inside == "":
		return
	var r: Dictionary = I.rooms[I.inside]
	p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
	p.yaw = 0.0
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.0)

func row_pos(id: String, src := "") -> Vector2:
	var c: Vector2 = sv.row_center(id, src)
	if c.x < 0.0:
		sv.select_id(id, src)
		await wait(0.2)
		c = sv.row_center(id, src)
	return c

func pick(id: String, src := "") -> void:
	var c := await row_pos(id, src)
	await click(c)

func btn(id: String) -> Vector2:
	return (sv.L[id] as Rect2).get_center()

func go_tab(t: int) -> void:
	await click((sv.L["tab%d" % t] as Rect2).get_center())
	await wait(0.15)

# ---------- part 1: the data ----------

func data() -> void:
	print("---- data ----")
	var goods: Array = Shops.stock("aldwick_goods")
	var smith: Array = Shops.stock("ironhand_smithy")
	print("Aldwick Goods sells %d things, Ironhand Smithy %d" % [goods.size(), smith.size()])
	check(goods.slice(0, 3) == ["potion_hp", "potion_mp", "jerky"] and goods.size() > 3, "Aldwick Goods: healing potion, mana potion, dried meat first, then gear")
	var every := 0
	var in_both := 0
	var in_none: Array = []
	for id in Gear.all_ids():
		var d: Dictionary = Gear.info(id)
		var eligible: bool = not d.get("start", false) and int(d.lv) <= 8 and int(d.rar) <= 1
		var n := int(goods.has(id)) + int(smith.has(id))
		if eligible:
			every += 1
			if n == 0:
				in_none.append(id)
			if n == 2:
				in_both += 1
		elif n != 0:
			check(false, "%s (level %d, rarity %d, starter %s) must not be sold" % [id, int(d.lv), int(d.rar), str(d.get("start", false))])
	check(in_none.is_empty(), "every piece of level 1 to 8, common or uncommon, is sold somewhere (missing: %s)" % str(in_none))
	check(in_both == 0, "no piece is sold in both shops")
	print("%d pieces are sold in Aldwick" % every)
	var wrong_goods: Array = []
	for id in goods:
		if Items.is_gear(id):
			var d: Dictionary = Gear.info(id)
			var tags: Array = d.tags
			if not (tags.has("cloth") or tags.has("cloak") or tags.has("accessory") or d.wk in ["staff", "wand", "tome"]):
				wrong_goods.append(id)
	check(wrong_goods.is_empty(), "Aldwick Goods sells only cloth, cloaks, accessories, staves, wands and tomes (%s)" % str(wrong_goods))
	var wrong_smith: Array = []
	var has_shield := false
	for id in smith:
		var d: Dictionary = Gear.info(id)
		has_shield = has_shield or d.get("wk", "") == "shield"
		if (d.tags as Array).has("cloth") or (d.tags as Array).has("cloak") or (d.tags as Array).has("accessory") or d.get("wk", "") in ["staff", "wand", "tome"]:
			wrong_smith.append(id)
	check(smith.has("hunting_bow") and smith.has("training_sword") and Shops.buy_price("hunting_bow") <= 22 and Shops.buy_price("training_sword") <= 22, "and a cheap bow and sword anyone can hold (%d, %d G)" % [Shops.buy_price("hunting_bow"), Shops.buy_price("training_sword")])
	check(wrong_smith.is_empty() and has_shield, "Ironhand Smithy sells weapons, shields and light, medium and heavy armour, nothing magic or cloth (%s)" % str(wrong_smith))
	var kinds := {}
	for id in smith:
		if Shops.is_weapon(id):
			kinds[Gear.wkind(id)] = true
	print("smithy weapon kinds: %s" % str(kinds.keys()))
	var heavy_bad := 0
	for id in goods + smith:
		if Items.is_gear(id) and (Gear.lv(id) > 8 or Items.rarity(id) > 1 or Gear.is_start(id)):
			heavy_bad += 1
	check(heavy_bad == 0, "nothing above level 8, above uncommon or a starter piece is on a shelf")
	# who is served
	var unserved: Array = Shops.unserved(["aldwick_goods", "ironhand_smithy"])
	check(unserved.is_empty(), "every class finds a weapon and armour it can use in town (unserved: %s)" % str(unserved))
	var lines: Array = []
	for cls in ["wanderer", "swordsman", "mage", "archer", "acolyte", "thief", "tamer"]:
		var w := 0
		var a := 0
		var wl := 99
		for id in goods + smith:
			if Items.is_gear(id) and Shops.suits(id, cls):
				if Shops.is_weapon(id):
					w += 1
					wl = mini(wl, Gear.lv(id))
				else:
					a += 1
		lines.append("%s: %d weapons (first at level %s), %d armour pieces" % [cls, w, str(wl) if wl < 99 else "-", a])
	for l in lines:
		print("  " + l)
	var every_class := true
	for cls in Classes.BASE.keys() + Classes.MASTERS.keys():
		if cls != "wanderer":
			var w := false
			var a := false
			for id in goods + smith:
				if Items.is_gear(id) and Shops.suits(id, cls):
					w = w or Shops.is_weapon(id)
					a = a or Shops.is_armour(id)
			every_class = every_class and w and a
	check(every_class, "checked again by hand: all %d classes have a weapon and an armour piece (%d classes)" % [Classes.BASE.size() - 1 + Classes.MASTERS.size(), Classes.BASE.size() + Classes.MASTERS.size()])
	# prices
	var bad_price: Array = []
	var loop_bad: Array = []
	for id in goods + smith:
		var b := Shops.buy_price(id)
		var s := Shops.sell_price(id)
		if b < 1 or s < 1:
			bad_price.append(id)
		if b <= s:
			loop_bad.append(id)
	check(bad_price.is_empty(), "every price of every thing on a shelf is a whole number of 1 or more")
	check(loop_bad.is_empty(), "buying always costs more than selling the same thing back: no money loop (%d things checked)" % (goods.size() + smith.size()))
	var all_ok := true
	var n_items := 0
	for id in Items.DB.keys() + Gear.all_ids():
		if Items.has(id) and Items.kind(id) == "key":          # quest keepsakes (M4.7a) are never bought or sold
			continue
		n_items += 1
		var s := Shops.sell_price(id)
		var b := Shops.buy_price(id)
		all_ok = all_ok and s >= 1 and b >= 1 and typeof(s) == TYPE_INT and typeof(b) == TYPE_INT
	check(all_ok, "all %d items and pieces have a sell price and a buy price of 1 or more" % n_items)
	var rules := true
	for id in Items.DB:
		var v: int = Items.value(id)
		if Items.kind(id) == "consumable":
			rules = rules and Shops.buy_price(id) == v and Shops.sell_price(id) == maxi(int(round(v * 0.4)), 1)
		elif Items.kind(id) == "material":
			rules = rules and Shops.sell_price(id) == v
	for id in Gear.all_ids():
		var v: int = Items.value(id)
		rules = rules and Shops.buy_price(id) == v * 3 and Shops.sell_price(id) == (1 if Gear.is_start(id) else v)
	check(rules, "usables: buy = value, sell = 40% (at least 1); gear: buy = 3 x value, sell = value; materials: full value; starters: 1 G")
	check(Shops.sell_price("jerky") == 2 and Shops.sell_price("potion_hp") == 10 and Shops.buy_price("potion_hp") == 25 and Shops.sell_price("iron_sword") == 1 and Shops.sell_price("slime_core") == 40, "sample prices: dried meat sells for 2, a healing potion costs 25 and sells for 10, a starter sword 1, a slime core 40")
	var bag_bad: Array = []
	for id in Items.DB.keys() + Gear.all_ids():
		var t: String = Shops.sell_text(id)
		var want: String = ("Sells for %d G" % Shops.sell_price(id)) if Shops.can_sell(id) else "Cannot be sold"
		if t != want:
			bag_bad.append(id)
	check(bag_bad.is_empty() and Shops.sell_text("potion_hp") == "Sells for 10 G" and Shops.sell_text("iron_sword") == "Sells for 1 G", "the bag's figure is what the shop pays, for all items (a healing potion 10 G, a starter sword 1 G)")
	var bsrc := FileAccess.get_file_as_string("res://scripts/bagview.gd")
	check(bsrc.find("Items.value") < 0 and bsrc.find("Shops.sell_text") > 0, "the bag shows no raw item value")
	check(Shops.shop_for_class("mage", "ironhand_smithy") == "Aldwick Goods" and Shops.shop_for_class("swordsman", "aldwick_goods") == "Ironhand Smithy", "the empty class list names the shop that has something (Mage at the smithy: Aldwick Goods)")
	check(not str(Shops.SHOPS.ironhand_smithy.lines).contains("sword of yours"), "the smith's lines fit any weapon")
	check(not Shops.can_sell_kind("key") and Shops.can_sell_kind("material") and Shops.can_sell_kind("gear") and Shops.can_sell_kind("consumable"), "key items cannot be sold (no key item exists yet: tested on the rule)")
	check(Shops.sell_price("nonsense") == 0 and not Shops.can_sell("nonsense"), "an unknown id fetches nothing")
	for id in goods + smith:
		if Gear.has(id) and Gear.is_start(id):
			check(false, "%s is a starter piece on a shelf" % id)
	check(Shops.SHOPS.aldwick_goods.lines.size() >= 2 and not str(Shops.SHOPS.aldwick_goods.lines).contains("for show"), "the shopkeeper no longer says it is all for show")
	price_table()

# gold per kill: the money a monster pays plus what its drops fetch in the shop (what you would get for them), at the monster's own level
func loot_value(kind: String, level: int) -> float:
	var t := 0.0
	for e in Loot.TABLES.get(kind, []):
		var id: String = Items.stone_for(level) if e[0] == "stone" else str(e[0])
		t += float(e[1]) * float(int(e[2]) + int(e[3])) * 0.5 * float(Shops.sell_price(id))
	if Loot.GEAR.has(kind):
		var pool: Array = Gear.pool(Loot.GEAR[kind][1], level)
		if not pool.is_empty():
			var w: Array = Loot.GEAR_WEIGHT_BIG if kind == "yeti" else Loot.GEAR_WEIGHT
			var tot := 0.0
			var val := 0.0
			for id in pool:
				var wt: float = w[int(Gear.info(id).rar)]
				tot += wt
				val += wt * float(Shops.sell_price(id))
			t += float(Loot.GEAR[kind][0]) * val / tot
	return t

func price_table() -> void:
	print("---- gold per kill against the prices ----")
	var lines: Array = []
	var per := {}
	for kind in ["slime", "bat", "wolf", "goblin", "skeleton", "yeti"]:
		var spec: Dictionary = Monster.KINDS[kind]
		var lv := int(spec.lv)
		var money := float(spec.money)
		var loot := loot_value(kind, lv)
		per[kind] = money + loot
		lines.append("%-9s level %2d: money %5.1f + drops %6.1f = %6.1f G per kill   (a healing potion = %.1f kills)" % [kind, lv, money, loot, money + loot, 25.0 / (money + loot)])
	for l in lines:
		print("  " + l)
	print("  level of the player -> kinds met (within 2 levels, else the nearest) -> average G per kill -> kills for a healing potion (25 G) / the best weapon of that level or lower (the cheapest one of the highest level)")
	var cheapest: Array = []
	for id in Shops.stock("ironhand_smithy") + Shops.stock("aldwick_goods"):
		if Items.is_gear(id) and Shops.is_weapon(id) and Gear.slot_of(id) == "main":
			cheapest.append(id)
	cheapest.sort_custom(func(a, b): return Shops.buy_price(a) < Shops.buy_price(b))
	var hit_pot := 0
	var hit_weapon := 0
	var weapon_rows := 0
	for L in range(1, 9):
		var kinds: Array = []
		var best := ""
		var bd := 99
		for kind in ["slime", "bat", "wolf", "goblin", "skeleton"]:
			var d := absi(int(Monster.KINDS[kind].lv) - L)
			if d <= 2:
				kinds.append(kind)
			if d < bd:
				bd = d
				best = kind
		if kinds.is_empty():
			kinds.append(best)
		var g := 0.0
		for kind in kinds:
			g += float(per[kind])
		g /= kinds.size()
		var wid := ""
		var wlv := 0
		for id in cheapest:                                        # the best weapon you can wield at this level (the highest level, the cheapest of those)
			if Gear.lv(id) <= L and Gear.lv(id) > wlv:
				wid = id
				wlv = Gear.lv(id)
		var wtxt := "none yet (the cheapest weapon, %s, needs level %d)" % [Items.item_name(cheapest[0]), Gear.lv(cheapest[0])]
		if wid != "":
			var kills: float = float(Shops.buy_price(wid)) / g
			wtxt = "%s %d G = %.1f kills" % [Items.item_name(wid), Shops.buy_price(wid), kills]
			weapon_rows += 1
			if kills >= 6.0 and kills <= 15.0:
				hit_weapon += 1
		var pk := 25.0 / g
		if pk >= 1.0 and pk <= 3.0:
			hit_pot += 1
		print("  level %d: %-30s %6.1f G   potion %.1f kills   weapon: %s" % [L, "+".join(kinds), g, pk, wtxt])
	print("  target: potion 1 to 3 kills (met at %d of 8 levels), a level-fitting weapon 6 to 15 kills (met at %d of %d levels with one)" % [hit_pot, hit_weapon, weapon_rows])

# ---------- part 2: in the game ----------

func game() -> void:
	print("---- in the game ----")
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	clear_monsters()
	install_stub()
	reset("swordsman", 1, 500)
	check(not hud.shop_open and not sv.visible and not sv.is_processing(), "closed: the window is hidden and does not run (no cost)")
	await visit("shop")
	check(hud.shop_open and sv.visible and sv.is_open, "E next to the shopkeeper opens the shop window")
	check(p.ui_lock and hud.ui_open() and Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "the player is locked, it counts as an open window and the mouse is free")
	var keep = keeper()
	check(sv.shop_id == "aldwick_goods" and sv.shop.title == "Aldwick Goods" and Shops.SHOPS.aldwick_goods.lines.has(sv.say_line) and keep.say.text == sv.say_line, "it is Aldwick Goods with the keeper's greeting (\"%s\")" % sv.say_line)
	var ids: Array = []
	for e in sv.list:
		ids.append(e.id)
	check(ids == Shops.stock("aldwick_goods"), "the Buy list is the shop's stock (%d things)" % ids.size())
	await shot("goods_open")
	# the system feed stays behind the window and shows after it closes: nothing is lost
	check(not hud.feed.visible, "the system messages are hidden while the shop is open (the title stays clear)")
	p.system("Test message")
	await wait(0.6)
	check(not hud.feed.visible and p.sys_queue.size() + hud.feed_items.size() >= 1, "a new message waits (still queued, not lost)")
	# the controls are the window's
	var pos0: Vector3 = p.global_position
	var started := await attack_started()
	check(not started, "no attack while the window is open")
	key(Settings.keys["fwd"], true)
	await wait(0.5)
	key(Settings.keys["fwd"], false)
	key(Settings.keys["jump"], true)
	await wait(0.2)
	key(Settings.keys["jump"], false)
	check(p.global_position.distance_to(pos0) < 0.05, "W and Space do not move the player (%.3f m)" % p.global_position.distance_to(pos0))
	p.stats.hp = 50.0
	p.inv.add("potion_hp", 1)
	p.quick = "potion_hp"
	await tap(Settings.keys["quick"])
	check(p.inv.count("potion_hp") == 1 and p.stats.hp < 60.0, "the quick-use key does nothing")
	p.inv.clear()
	p.quick = ""
	p.stats.full()
	await tap(Settings.keys["bag"])
	await tap(Settings.keys["status"])
	await tap(Settings.keys["map"])
	check(not hud.bag_open and not hud.map_open and not hud.status_box.visible and hud.shop_open, "the bag, status and map keys do not open over the shop")
	await click(Vector2(4, 4))
	check(p.atk_t < 0.0 and hud.shop_open, "a click outside the window does not attack and does not close it")
	var d0: int = sv.draws
	await wait(1.0)
	check(sv.draws - d0 <= 6, "idle: the window drew %d times in a second (only on change, with a safety net)" % (sv.draws - d0))
	# ---- buying ----
	var c0 := census()
	await pick("potion_hp")
	check(sv.sel_key == "shop|potion_hp" and sv.btn_state("act") == "ok" and sv.act_label() == "Buy for 25 G", "clicking the healing potion selects it (button: %s)" % sv.act_label())
	await click(btn("act"))
	check(p.money == 475 and p.inv.count("potion_hp") == 1 and heard("buy"), "buy one: 25 G paid, one potion in the bag, the buy sound (money %d)" % p.money)
	check(sv.msg.contains("Bought") and sv.say_line != "" and not Shops.SHOPS.aldwick_goods.lines.has(sv.say_line), "it says what was bought and the keeper answers (\"%s\")" % sv.say_line)
	var cj := await row_pos("jerky")
	await click(cj)
	await click(cj, true)
	check(p.money == 469 and p.inv.count("jerky") == 1, "double-click buys one dried meat (6 G)")
	await pick("potion_mp")
	await tap(KEY_ENTER)
	check(p.money == 439 and p.inv.count("potion_mp") == 1, "Enter buys one mana potion (30 G)")
	await pick("potion_hp")
	for i in 3:
		await click(btn("amt_plus"))
	check(sv.amount == 4 and sv.act_label() == "Buy for 100 G", "the + button counts up to 4 (%s)" % sv.act_label())
	await click(btn("amt_minus"))
	await click(btn("amt_plus"))
	await click(btn("act"))
	check(p.money == 339 and p.inv.count("potion_hp") == 5, "buy 4: 100 G paid, 5 potions now")
	p.money = 130
	await click(btn("amt_max"))
	check(sv.amount == 5, "Max with 130 G is 5 potions (%d)" % sv.amount)
	await click(btn("act"))
	check(p.money == 5 and p.inv.count("potion_hp") == 10, "buy 5: 125 G paid, 5 G left")
	check(sv.amount == 1 and sv.btn_state("act") == "poor", "with 5 G the amount falls to 1 and the button is dim")
	# ---- too poor ----
	c0 = census()
	stub.log.clear()
	check(sv.act_label() == "Need 20 more G", "too poor: the button says how much is missing (%s)" % sv.act_label())
	await click(btn("act"))
	check(p.money == 5 and same(census(), c0) and heard("refused") and sv.msg.contains("20 more"), "clicking it buys nothing, plays the refusal and says so (\"%s\")" % sv.msg)
	await tap(KEY_ENTER)
	check(p.money == 5 and same(census(), c0), "Enter does not buy it either")
	await shot("goods_poor")
	# ---- a full bag ----
	p.inv.clear()
	p.inv.add("slime_jelly", 1980)
	p.money = 1000
	check(p.inv.is_full(), "(the bag is full: 20 stacks of jelly)")
	c0 = census()
	await pick("potion_hp")
	for i in 2:
		await click(btn("amt_plus"))
	await click(btn("act"))
	var c1 := census()
	check(p.money == 925 and p.inv.count("potion_hp") == 0 and p.inv.box_count("potion_hp") == 3 and int(c1.get("potion_hp", 0)) == 3 and int(c1.slime_jelly) == 1980, "a full bag: 3 potions go to the Item Box, 75 G paid, nothing else touched")
	check(feed_text().contains("Item Box"), "and the system message says so (%s)" % feed_text().substr(0, 80))
	p.inv.box_remove("potion_hp", 3)
	p.inv.clear()
	p.inv.add("potion_hp", 18)                                 # one stack with room for 2
	for i in 19:
		p.inv.add("slime_jelly", 99)
	check(p.inv.is_full() and p.inv.room_for("potion_hp") == 2, "(the bag is full but one stack has room for 2)")
	p.money = 500
	await pick("potion_hp")
	sv.set_amount(1)
	for i in 4:
		await click(btn("amt_plus"))
	await click(btn("act"))
	check(p.money == 375 and p.inv.count("potion_hp") == 20 and p.inv.box_count("potion_hp") == 3, "buying 5 into that bag: 2 in the stack, 3 in the Item Box, 125 G paid")
	p.inv.box_remove("potion_hp", 3)
	p.inv.clear()
	# many: more than a stack
	p.money = 5000
	await pick("potion_hp")
	sv.set_amount(45)
	await wait(0.1)
	await click(btn("act"))
	check(p.money == 5000 - 45 * 25 and p.inv.count("potion_hp") == 45 and p.inv.used() == 3, "buying 45 potions fills 3 slots (20+20+5), 1125 G paid")
	p.inv.clear()
	# ---- gear above the player's level can be bought ----
	reset("swordsman", 1, 1000)
	check(Gear.lv("sorcerer_staff") == 6 and sv.list.any(func(e): return e.id == "sorcerer_staff"), "(a level-6 staff is on the shelf for a level-1 player)")
	await pick("sorcerer_staff")
	var rows: Array = sv.detail_rows()
	var red_row := false
	for r in rows:
		red_row = red_row or (str(r.t) == "Needs level 6" and (r.col as Color).r > 0.9 and (r.col as Color).g < 0.5)
	check(red_row, "its details show \"Needs level 6\" in red")
	await click(btn("act"))
	check(p.money == 1000 - Shops.buy_price("sorcerer_staff") and p.inv.count("sorcerer_staff") == 1 and p.eq.get_id("main") == "iron_sword", "it can be bought anyway (%d G) and goes to the bag, not onto the character" % Shops.buy_price("sorcerer_staff"))
	await shot("goods_gear_level")
	# ---- selling ----
	reset("swordsman", 3, 100)
	p.inv.add("wolf_pelt", 12)
	p.inv.box_add("wolf_pelt", 4)
	p.inv.add("goblin_ear", 7)
	p.inv.add("slime_jelly", 125)
	p.inv.add("iron_sword", 1)
	p.inv.add("potion_hp", 3)
	p.inv.add("slime_core", 2)
	p.inv.add("steel_sword", 1)
	p.inv.box_add("slime_core", 1)
	p.inv.add("hide_cap_light", 1)
	p.eq.slots.head = "hide_cap_light"                      # a second one worn: the one in the bag can be sold, the worn one cannot
	p.refresh_gear()
	await go_tab(1)
	var pelts: Array = []
	for e in sv.list:
		if e.id == "wolf_pelt":
			pelts.append(e.src)
	check(pelts.size() == 2 and pelts.has("bag") and pelts.has("box"), "Sell lists the bag and the Item Box separately, marked (wolf pelt: %s)" % str(pelts))
	var worn_listed := false
	var cap_n := 0
	for e in sv.list:
		cap_n += int(e.n) if e.id == "hide_cap_light" else 0
	check(cap_n == 1, "only the cap in the bag is for sale (worn gear is not listed: %d)" % cap_n)
	await shot("sell_list")
	c0 = census()
	await pick("wolf_pelt", "bag")
	for i in 4:
		await click(btn("amt_plus"))
	check(sv.act_label() == "Sell 5 for 40 G", "5 wolf pelts: \"%s\"" % sv.act_label())
	stub.log.clear()
	await click(btn("act"))
	check(p.money == 140 and p.inv.count("wolf_pelt") == 7 and p.inv.box_count("wolf_pelt") == 4 and heard("sell"), "sell 5 from the bag: +40 G, 7 left, the Item Box untouched, the sell sound")
	await pick("wolf_pelt", "box")
	await click(btn("amt_max"))
	check(sv.amount == 4, "Max is what you hold (4)")
	await click(btn("act"))
	check(p.money == 172 and p.inv.box_count("wolf_pelt") == 0 and p.inv.count("wolf_pelt") == 7, "sell all 4 from the Item Box: +32 G, none left there")
	await pick("slime_jelly", "bag")
	sv.set_amount(100)
	await click(btn("act"))
	check(p.money == 172 + 300 and p.inv.count("slime_jelly") == 25, "100 of 125 jelly (two stacks) sell for 300 G, 25 left")
	await pick("iron_sword", "bag")
	check(sv.selected().price == 1, "a starter sword is offered for 1 G")
	await click(btn("act"))
	check(p.money == 473 and p.inv.count("iron_sword") == 0 and p.eq.get_id("main") == "iron_sword", "the starter sword in the bag sold for 1 G (the worn one stays)")
	var worn_before: Array = p.eq.worn().duplicate()
	var r1: Dictionary = sv.sell("bag", "cap_nonexistent", 1)
	check(not r1.ok and p.eq.worn() == worn_before, "selling something you do not hold is refused")
	# worn only (none in the bag any more): the cap in the bag sells, the worn one stays
	await pick("hide_cap_light", "bag")
	await click(btn("act"))
	check(p.eq.get_id("head") == "hide_cap_light" and p.inv.count("hide_cap_light") == 0 and p.money == 473 + Shops.sell_price("hide_cap_light"), "the cap in the bag sold, the worn one is still on")
	var listed := false
	for e in sv.list:
		listed = listed or e.id == "hide_cap_light"
	check(not listed and sv.sell("bag", "hide_cap_light", 1).ok == false and p.eq.get_id("head") == "hide_cap_light", "worn gear cannot be sold (not listed, and the sale is refused)")
	# a good piece asks first
	var money_b: int = p.money
	await pick("slime_core", "bag")
	await click(btn("act"))
	check(sv.confirming() and p.money == money_b and p.inv.count("slime_core") == 2, "selling a rare slime core asks first and takes nothing yet")
	await shot("sell_ask")
	await click((sv.L.c_no as Rect2).get_center())
	check(not sv.confirming() and p.money == money_b and p.inv.count("slime_core") == 2 and hud.shop_open, "\"Keep it\" cancels")
	await click(btn("act"))
	await tap(KEY_ESCAPE)
	check(not sv.confirming() and hud.shop_open and p.money == money_b, "Esc answers the question (the window stays open)")
	await click(btn("act"))
	await click((sv.L.c_yes as Rect2).get_center())
	check(not sv.confirming() and p.money == money_b + 40 and p.inv.count("slime_core") == 1, "\"Sell\" sells one slime core for 40 G")
	await click(btn("act"))
	await tap(KEY_ENTER)
	check(p.money == money_b + 80 and p.inv.count("slime_core") == 0, "Enter answers yes")
	# ---- sell all materials ----
	reset("swordsman", 3, 50)
	for e in [["wolf_pelt", 12], ["goblin_ear", 7], ["slime_jelly", 125], ["stone_small", 4], ["potion_hp", 3], ["jerky", 2], ["steel_sword", 1], ["hide_cap_light", 1], ["yeti_fur", 2]]:
		p.inv.add(e[0], e[1])
	p.inv.box_add("wolf_pelt", 20)
	p.inv.box_add("old_bone", 30)
	p.inv.box_add("slime_core", 2)
	p.inv.box_add("potion_mp", 2)
	await wait(0.2)
	var expect := 0
	var items := 0
	for id in ["wolf_pelt", "goblin_ear", "slime_jelly", "stone_small", "yeti_fur", "old_bone", "slime_core"]:
		var n: int = p.inv.count_all(id)
		expect += n * Items.value(id)
		items += n
	check(sv.materials_gold() == expect, "the button's total is exact: %d G for %d materials" % [expect, items])
	var c_other := {"potion_hp": 3, "jerky": 2, "steel_sword": 1, "hide_cap_light": 1, "potion_mp": 2}
	await click(btn("sellall"))
	check(sv.confirming() and sv.confirm.kind == "all" and int(sv.confirm.gold) == expect and int(sv.confirm.items) == items and p.money == 50, "Sell all materials asks first, with the total (%d kinds, %d items, %d G)" % [int(sv.confirm.kinds), int(sv.confirm.items), int(sv.confirm.gold)])
	await shot("sell_all_ask")
	await tap(KEY_ESCAPE)
	check(not sv.confirming() and p.money == 50 and p.inv.count("wolf_pelt") == 12, "Esc cancels it: nothing sold")
	await click(btn("sellall"))
	await click((sv.L.c_no as Rect2).get_center())
	check(p.money == 50 and p.inv.count("wolf_pelt") == 12, "\"Keep it\" cancels it too")
	await click(btn("sellall"))
	await click((sv.L.c_yes as Rect2).get_center())
	var left_over := 0
	for id in ["wolf_pelt", "goblin_ear", "slime_jelly", "stone_small", "yeti_fur", "old_bone", "slime_core"]:
		left_over += p.inv.count_all(id)
	var others_ok := true
	for id in c_other:
		others_ok = others_ok and int(census().get(id, 0)) == int(c_other[id])
	check(left_over == 0 and p.money == 50 + expect and others_ok, "yes: every material in the bag and the Item Box is sold for exactly %d G, potions and gear are untouched" % expect)
	check(sv.btn_state("sellall") == "off" and sv.act_label() != "", "with no materials left the button is off")
	await click(btn("sellall"))
	check(not sv.confirming(), "and pressing it asks nothing")
	# ---- buying back ----
	print("-- buy back --")
	await go_tab(2)
	check(sv.buyback.size() == 9, "the buy-back list has the 9 kinds sold in this visit (%d entries, at most %d)" % [sv.buyback.size(), Shops.BUYBACK_MAX])
	check(sv.list.size() == sv.buyback.size() and sv.list[0].id == sv.buyback[0].id, "newest first")
	await shot("buyback")
	reset("swordsman", 3, 1000)
	sv.buyback.clear()
	var order := ["wolf_pelt", "goblin_ear", "slime_jelly", "stone_small", "yeti_fur", "old_bone", "slime_core", "bat_wing", "wolf_fang", "club_scrap", "rusty_blade", "skull_shard"]
	for id in order:
		p.inv.add(id, 3)
		sv.sell("bag", id, 3)
	check(sv.buyback.size() == 10 and sv.buyback[0].id == "skull_shard" and not sv.buyback.any(func(b): return b.id == "wolf_pelt" or b.id == "goblin_ear"), "only the last 10 sold stay (the first two were dropped)")
	var money_a: int = p.money
	sv.set_tab(2)
	await wait(0.2)
	await pick("skull_shard", "back")
	check(sv.act_label() == "Buy back for 16 G", "buy back the skull shard: \"%s\"" % sv.act_label())
	c0 = census()
	await click(btn("act"))
	check(p.money == money_a - 16 and p.inv.count("skull_shard") == 1 and sv.buyback.size() == 10, "the price it fetched, 16 G, is paid; it is back in the bag (it was 3, one bought back: %d left in the list)" % int(sv.buyback[0].n if sv.buyback[0].id == "skull_shard" else 0))
	await pick("rusty_blade", "back")
	await click(btn("amt_max"))
	await click(btn("act"))
	check(p.inv.count("rusty_blade") == 3 and not sv.buyback.any(func(b): return b.id == "rusty_blade"), "buying back all 3 rusty blades removes the entry")
	p.money = 3
	stub.log.clear()
	await pick("stone_small", "back")
	check(sv.btn_state("act") == "poor" and sv.act_label().begins_with("Need"), "too poor for a buy back: dim, \"%s\"" % sv.act_label())
	var c2 := census()
	await click(btn("act"))
	check(p.money == 3 and same(census(), c2) and heard("refused"), "and it buys nothing")
	p.money = 1000
	p.inv.clear()
	p.inv.add("slime_jelly", 1980)
	await pick("stone_small", "back")
	await click(btn("act"))
	check(p.inv.box_count("stone_small") >= 1, "a buy back into a full bag goes to the Item Box")
	await tap(KEY_ESCAPE)
	await reopen()
	check(sv.buyback.is_empty(), "buy back is for this visit: it is empty after closing and talking again")
	# ---- closing ----
	print("-- closing --")
	reset("swordsman", 1, 100)
	await tap(KEY_ESCAPE)
	check(not hud.shop_open and not sv.visible and not p.ui_lock and not hud.ui_open() and main.menu.current == "" and not sv.is_processing(), "Esc closes it (and opens no pause menu)")
	await wait(0.3)
	check(hud.feed.visible and hud.feed_items.size() >= 1, "after it closes the waiting message shows")
	await reopen()
	check(hud.shop_open, "(open again)")
	await wait(0.3)
	await tap(Settings.keys["interact"])
	check(not hud.shop_open and not p.ui_lock, "the talk key closes it")
	await reopen()
	await click(btn("close"))
	check(not hud.shop_open and not p.ui_lock and not hud.ui_open(), "the X closes it")
	await reopen()
	var away: Vector3 = p.global_position
	p.global_position = away + Vector3(40.0, 0, 0)
	await wait(0.4)
	check(not hud.shop_open and not p.ui_lock and not hud.ui_open(), "moving the player out of the room (a teleport) closes it")
	p.global_position = away
	await wait(0.3)
	await reopen()
	check(hud.shop_open, "(open again, then a teleport out of the building)")
	p.global_position = Vector3(0, 5, 60)
	await wait(0.6)
	check(not hud.shop_open and not p.ui_lock and I.inside == "", "a teleport out of the building closes it and gives the world back")
	await visit("shop")
	# ---- the talk key follows the bindings ----
	print("-- bindings --")
	await tap(KEY_ESCAPE)
	Settings.keys["interact"] = KEY_T
	Settings.apply_keys()
	await reopen()
	check(hud.shop_open, "with the talk key moved to T, T opens the shop")
	await wait(0.3)
	await tap(KEY_E)
	check(hud.shop_open, "E no longer closes it")
	check(sv.hint_text().contains("Esc or T:"), "the hint names the key in use (%s)" % sv.hint_text())
	await tap(KEY_T)
	check(not hud.shop_open, "T closes it")
	Settings.defaults()
	Settings.apply_keys()
	# ---- another person still talks ----
	var lady = null
	for s in I.rooms["shop"].people:
		if s.title == "the old lady":
			lady = s
	var to_l: Vector3 = lady.global_position - p.global_position
	to_l.y = 0
	lady.path.clear()
	p.global_position = lady.global_position - to_l.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to_l.x, -to_l.z)
	await wait(0.4)
	await tap(Settings.keys["interact"])
	await wait(0.3)
	check(not hud.shop_open and lady.say_t > 0.0, "the old lady talks as before and opens no window")
	await leave_room()
	# ---- the smithy ----
	print("-- the smithy --")
	reset("swordsman", 1, 600)
	await visit("smithy")
	check(hud.shop_open and sv.shop_id == "ironhand_smithy" and Shops.SHOPS.ironhand_smithy.lines.has(sv.say_line) and sv.shop.keeper == "the blacksmith", "E next to the blacksmith opens Ironhand Smithy with his greeting (\"%s\")" % sv.say_line)
	ids = []
	for e in sv.list:
		ids.append(e.id)
	check(ids == Shops.stock("ironhand_smithy") and not ids.has("potion_hp"), "the Buy list is the smithy's stock (%d pieces)" % ids.size())
	check(sv._chips().map(func(c): return c[0]) == ["All", "Weapons", "Armour", "For my class"], "the smithy's chips: All, Weapons, Armour, For my class")
	await click((sv.L.chip1 as Rect2).get_center())
	var all_w: bool = sv.list.size() > 0
	for e in sv.list:
		all_w = all_w and Shops.is_weapon(e.id)
	check(all_w, "Weapons lists only weapons and shields (%d)" % sv.list.size())
	await click((sv.L.chip2 as Rect2).get_center())
	var all_a: bool = sv.list.size() > 0
	for e in sv.list:
		all_a = all_a and Shops.is_armour(e.id)
	check(all_a, "Armour lists only armour (%d)" % sv.list.size())
	await click((sv.L.chip3 as Rect2).get_center())
	var all_c: bool = sv.list.size() > 0
	for e in sv.list:
		all_c = all_c and Shops.suits(e.id, "swordsman")
	check(all_c, "For my class lists only what a Swordsman is proficient with (%d)" % sv.list.size())
	await shot("smithy_class")
	await click((sv.L.chip0 as Rect2).get_center())
	await pick("woodsman_axe")
	rows = sv.detail_rows()
	var plus_row := ""
	for r in rows:
		if str(r.get("r", "")).begins_with("(+"):
			plus_row = str(r.t) + " " + str(r.r)
	check(plus_row.contains("Attack") and rows[1].t.contains("Axe"), "the details carry the bag's comparison: %s" % plus_row)
	await click(btn("act"))
	check(p.money == 600 - 438 and p.inv.count("woodsman_axe") == 1 and p.eq.get_id("main") == "iron_sword", "a level-8 axe bought at level 1 for 438 G, in the bag, not worn")
	var steel_rows: Array = hud.bagview.gear_rows("woodsman_axe", false, true, 340.0)
	var agree := true
	for i in rows.size():
		agree = agree and rows[i].t == steel_rows[i].t and rows[i].get("r", "") == steel_rows[i].get("r", "")
	check(agree, "the shop's rows are the bag tooltip's rows (same function, %d rows)" % rows.size())
	# a mage at the smithy
	reset("mage", 3, 600)
	await wait(0.3)
	await click((sv.L.chip3 as Rect2).get_center())
	check(sv.list.is_empty(), "a Mage finds nothing for his class at the smithy (the cloth and the staves are at Aldwick Goods)")
	await shot("smithy_mage_class")
	var other = null
	for s in I.rooms["smithy"].people:
		if s.title == "the apprentice":
			other = s
	await tap(KEY_ESCAPE)
	var to_o: Vector3 = other.global_position - p.global_position
	to_o.y = 0
	p.global_position = other.global_position - to_o.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to_o.x, -to_o.z)
	await wait(0.4)
	await tap(Settings.keys["interact"])
	await wait(0.3)
	check(not hud.shop_open and other.say_t > 0.0, "the apprentice talks as before and opens no window")
	await stand_by_keeper()
	await tap(Settings.keys["interact"])
	await wait(0.4)
	check(hud.shop_open, "(the smith's window again)")
	# ---- sizes ----
	print("-- window sizes --")
	for sz in [Vector2i(800, 600), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await wait(1.0)
		sv.set_tab(0)
		await wait(0.3)
		var vp := root.get_visible_rect()
		var cut: Array = []
		for h in sv.hits:
			if not vp.encloses(h.r):
				cut.append(str(h.kind))
		check(vp.encloses(sv.win) and cut.is_empty() and vp.encloses(sv.L.act) and vp.encloses(sv.L.close), "at %dx%d the window (%s) and every button are on screen" % [sz.x, sz.y, str(sv.win)])
		await shot("size_%dx%d" % [sz.x, sz.y])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(1.0)
	await tap(KEY_ESCAPE)
	await leave_room()

# a few hundred deals at random, through the window's own functions, with gold and every item counted after each one
func fuzz() -> void:
	print("---- random deals ----")
	reset("swordsman", 4, 600)
	await visit("shop")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217
	var shops_ids := ["aldwick_goods", "ironhand_smithy"]
	var bad := 0
	var ops := 0
	var buys := 0
	var sells := 0
	var backs := 0
	var stock_all: Array = Shops.stock("aldwick_goods")
	stock_all.append_array(Shops.stock("ironhand_smithy"))
	var sellable: Array = []
	for id in Items.DB.keys() + Gear.all_ids():
		if Shops.can_sell(id):
			sellable.append(id)
	p.inv.clear()
	p.money = 300
	for n in 400:
		var kind := rng.randi_range(0, 3)
		var detail := ""
		if rng.randf() < 0.1:
			p.inv.add("slime_jelly", rng.randi_range(100, 900))        # sometimes crowd the bag
		if rng.randf() < 0.1:
			p.money += rng.randi_range(0, 400)
		var before := census()
		var gold: int = p.money
		if kind == 0 or kind == 1:
			var id: String = stock_all[rng.randi() % stock_all.size()]
			var cnt := rng.randi_range(1, 12) if Items.stack(id) > 1 else 1
			var price := Shops.buy_price(id)
			var r: Dictionary = sv.buy(id, cnt, price)
			if r.ok:
				buys += 1
				var exp := before.duplicate()
				exp[id] = int(exp.get(id, 0)) + cnt
				if not (p.money == gold - price * cnt and same(census(), exp)):
					bad += 1
					detail = "buy %d %s" % [cnt, id]
			elif not (p.money == gold and same(census(), before) and gold < price * cnt):
				bad += 1
				detail = "refused buy %d %s with %d G" % [cnt, id, gold]
		elif kind == 2:
			var held: Array = []
			for id in before:
				if Shops.can_sell(id) and not (Gear.has(id) and int(before[id]) <= p.eq.count(id)):
					held.append(id)
			if held.is_empty():
				continue
			var id: String = held[rng.randi() % held.size()]
			var in_bag: int = p.inv.count(id)
			var in_box: int = p.inv.box_count(id)
			var src := "bag" if in_bag > 0 else "box"
			var have := in_bag if in_bag > 0 else in_box
			var cnt := rng.randi_range(1, have)
			var r: Dictionary = sv.sell(src, id, cnt)
			if r.ok:
				sells += 1
				var exp := before.duplicate()
				exp[id] = int(exp.get(id, 0)) - cnt
				if not (p.money == gold + Shops.sell_price(id) * cnt and same(census(), exp)):
					bad += 1
					detail = "sell %d %s" % [cnt, id]
			else:
				bad += 1
				detail = "sale refused %d %s" % [cnt, id]
		else:
			if sv.buyback.is_empty():
				continue
			var b: Dictionary = sv.buyback[rng.randi() % sv.buyback.size()]
			var cnt := rng.randi_range(1, int(b.n))
			var r: Dictionary = sv.take_back(str(b.id), cnt, int(b.price))
			if r.ok:
				backs += 1
				var exp := before.duplicate()
				exp[b.id] = int(exp.get(b.id, 0)) + cnt
				if not (p.money == gold - int(b.price) * cnt and same(census(), exp)):
					bad += 1
					detail = "buy back %d %s" % [cnt, b.id]
			elif not (p.money == gold and same(census(), before)):
				bad += 1
				detail = "refused buy back changed something"
		ops += 1
		var neg: bool = p.money < 0 or sv.buyback.size() > Shops.BUYBACK_MAX
		for id in census():
			neg = neg or int(census()[id]) < 0
		if neg:
			bad += 1
			detail += " (negative)"
		if detail != "":
			print("  FUZZ " + detail)
	check(bad == 0 and ops > 300, "%d random deals (%d buys, %d sales, %d buy backs): gold and items exact after every one, nothing negative, nothing lost or copied (%d wrong)" % [ops, buys, sells, backs, bad])
	check(sv.buyback.size() <= Shops.BUYBACK_MAX, "the buy-back list never holds more than %d" % Shops.BUYBACK_MAX)
	# every thing on a shelf can be bought once by a rich player
	p.inv.clear()
	p.money = 1000000
	var all_ok := true
	for id in stock_all:
		var c0 := census()
		var m0: int = p.money
		var r: Dictionary = sv.buy(id, 1, Shops.buy_price(id))
		var exp := c0.duplicate()
		exp[id] = int(exp.get(id, 0)) + 1
		all_ok = all_ok and r.ok and p.money == m0 - Shops.buy_price(id) and same(census(), exp)
	check(all_ok, "all %d things on the shelves can be bought, each for exactly its price" % stock_all.size())
	# the save has no new fields, and nothing of the shop is kept
	sv.buyback.clear()
	sv.sell("bag", stock_all[3], 1)
	check(sv.buyback.size() == 1, "(one thing sold, waiting to be bought back)")
	p.money = 1234
	check(SaveGame.save(p), "saves")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	var keys: Array = d.keys()
	keys.sort()
	check(int(d.version) == 9 and str(JSON.stringify(d)).find("buyback") < 0 and str(JSON.stringify(d)).find("shop") < 0 and keys == ["bag", "base", "cheat", "cheat_used", "class", "class_levels", "equip", "fog", "guild", "hp", "level", "money", "mp", "name", "partner", "perks", "play", "points", "pos", "quests", "quick", "relations", "respecs", "skill_nodes", "skill_pts", "skills", "sp", "spent", "time", "version", "xp", "yaw"], "the save keeps its format: version %d, %d keys (the 24 of before and the church's two, spent and respecs, the quest log, the cheat skill's two, the skills' three, the relationships and the class perks), nothing of the shop or buy back in it" % [int(d.version), keys.size()])
	var money_s: int = p.money
	var cen := census()
	p.money = 0
	p.inv.clear()
	check(SaveGame.load_into(p) and p.money == money_s and same(census(), cen), "and it loads back with the same gold and items")
	await leave_room()

func attack_started() -> bool:
	key(Settings.keys["attack"], true)
	await wait(0.12)
	var started: bool = p.atk_t >= 0.0
	key(Settings.keys["attack"], false)
	await wait(0.3)
	return started

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	I = main.interior_node
	sv = hud.shopview
	data()
	await game()
	await fuzz()
	print("---- %s: %d checks, %d failed ----" % ["ALL PASS" if fails == 0 else "FAILURES", checks, fails])
	quit(fails)
