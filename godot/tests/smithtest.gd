extends SceneTree
# Needs a window
# Windowed: the smith's upgrades (+1 to +5). Part 1 is data: how a raised piece is named and read ("steel_sword+2"), what is valid, that
# raising never changes anything but name, stats and value, that every level shows, the gold and the materials, and that buying, raising
# and selling never makes money (every piece, every level). Part 2 plays it with real clicks and keys at the blacksmith: the Upgrade tab,
# not enough and enough, the bag before the Item Box, a worn piece (stays worn, stats at once, HP not refilled), starter pieces, +5, the
# box, double-click, Enter, "Sell all materials" with a worn piece that could still use them, Aldwick Goods (no tab), saves with raised
# pieces worn, in the bag and in the Item Box (and damaged ids), and a few hundred random upgrades, sales, buy backs and buys counted to
# the last coin and the last item.
# Run: godot --path godot -s res://tests/smithtest.gd -- <dir>
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Shops := preload("res://scripts/shops.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Loot := preload("res://scripts/loot.gd")
const Equipment := preload("res://scripts/equipment.gd")
const Inventory := preload("res://scripts/inventory.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
var out := "user://smith"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var sv
var I
var stub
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

# every item in the bag, the Item Box and worn, as id -> count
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

func diff(a: Dictionary, b: Dictionary) -> String:
	var t := ""
	for id in a:
		if int(a[id]) != int(b.get(id, 0)):
			t += " %s:%d/%d" % [id, int(a[id]), int(b.get(id, 0))]
	for id in b:
		if not a.has(id) and int(b[id]) != 0:
			t += " %s:0/%d" % [id, int(b[id])]
	return t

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
	p.sys_queue.clear()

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

func btn(id: String) -> Vector2:
	return (sv.L[id] as Rect2).get_center()

func go_tab(t: int) -> void:
	await click((sv.L["tab%d" % t] as Rect2).get_center())
	await wait(0.15)

# the middle of the Upgrade list's row with this key (scrolled into view first); then a real click on it
func row_by_key(key_: String) -> Vector2:
	sv.select_key(key_)
	sv._show_sel()
	sv._layout()
	await wait(0.15)
	for h in sv.hits:
		if h.kind == "row" and sv.list[int(h.idx)].key == key_:
			return (h.r as Rect2).get_center()
	return Vector2(-1, -1)

func pick_key(key_: String) -> bool:
	var c := await row_by_key(key_)
	if c.x < 0.0:
		return false
	await click(c)
	return sv.sel_key == key_

func entry(key_: String) -> Dictionary:
	for e in sv.list:
		if e.key == key_:
			return e
	return {}

# gold and the materials of the next level of `id`: some in the bag, some in the Item Box (so both are used)
func grant(id: String, extra_gold := 0) -> Dictionary:
	var c := Shops.upgrade_cost(id)
	p.money += int(c.gold) + extra_gold
	for m in c.mats:
		var n: int = int(c.mats[m])
		var in_bag: int = n / 2
		if in_bag > 0:
			p.inv.add(str(m), in_bag)
		p.inv.box_add(str(m), n - in_bag)
	return c

# ---------- part 1: the data ----------

func data() -> void:
	print("---- data ----")
	# ids
	check(Gear.base_id("steel_sword+2") == "steel_sword" and Gear.plus("steel_sword+2") == 2 and Gear.with_plus("steel_sword", 3) == "steel_sword+3" and Gear.with_plus("steel_sword+2", 4) == "steel_sword+4" and Gear.with_plus("steel_sword+2", 0) == "steel_sword", "base_id, plus and with_plus: steel_sword+2 is steel_sword at +2; with_plus replaces the level; 0 is the plain id")
	check(Gear.plus("steel_sword") == 0 and Gear.base_id("steel_sword") == "steel_sword" and Gear.plus("potion_hp") == 0 and Gear.base_id("potion_hp") == "potion_hp", "a plain id and a usable are +0 and their own base")
	var valid := true
	for n in range(1, 6):
		valid = valid and Gear.has("steel_sword+%d" % n) and Items.has("steel_sword+%d" % n) and Items.is_gear("steel_sword+%d" % n)
	check(valid, "steel_sword+1 to +5 are known pieces of gear")
	var bad_ids := ["steel_sword+0", "steel_sword+6", "steel_sword+02", "steel_sword+x", "steel_sword+", "steel_sword++1", "steel_sword+-1", "steel_sword+1+1", "steel_sword +1", "+1", "nonsense+1", "potion_hp+1", "iron_sword+1", "claymore+3", "wanderer_sword+1", "steel_sword+10", "Steel_sword+1", "steel_sword+1 "]
	var accepted: Array = []
	for id in bad_ids:
		if Gear.has(id) or Items.has(id) or not Gear.info(id).is_empty():
			accepted.append(id)
	check(accepted.is_empty(), "invalid forms are not pieces: +0, +6, +02, +x, a missing number, a starter piece, a usable, an unknown base (accepted: %s)" % str(accepted))
	var plain := true
	for id in Gear.all_ids():
		plain = plain and not str(id).contains("+")
	check(plain and Gear.pool([], 8).all(func(x): return not str(x).contains("+")), "all_ids() and pool() give base pieces only (%d pieces)" % Gear.all_ids().size())
	var shelf := true
	for sid in Shops.ids():
		for id in Shops.stock(sid):
			shelf = shelf and not str(id).contains("+")
	check(shelf and Gear.set_ids("light", 1).all(func(x): return not str(x).contains("+")), "shop stock and armour sets give base pieces only")
	var drops := true
	for kind in Loot.GEAR:
		for lv in [1, 4, 8, 12]:
			drops = drops and Gear.pool(Loot.GEAR[kind][1], lv).all(func(x): return Gear.plus(str(x)) == 0)
	check(drops, "a monster never drops a raised piece")
	# info
	var same_fields := true
	var ids: Array = []
	for id in Gear.all_ids():
		if Gear.can_raise(str(id)):
			ids.append(id)
	for id in ids:
		var b: Dictionary = Gear.info(str(id))
		for n in range(1, 6):
			var r: Dictionary = Gear.info(Gear.with_plus(str(id), n))
			for k in b:
				if k in ["name", "stats", "value"]:
					continue
				same_fields = same_fields and r.has(k) and typeof(r[k]) == typeof(b[k]) and r[k] == b[k]
			same_fields = same_fields and str(r.name) == "%s +%d" % [b.name, n] and int(r.plus) == n
	check(same_fields, "a raised piece is its base with only name, stats and value changed: model, look, slot, level, rarity, tags, set, colours (%d pieces x 5 levels)" % ids.size())
	check(Gear.info("steel_sword+2").name == "Steel sword +2" and Items.item_name("steel_sword+2") == "Steel sword +2" and Items.stack("steel_sword+2") == 1 and Items.kind("steel_sword+2") == "gear" and Gear.slot_of("steel_sword+2") == "main", "Steel sword +2: its name, a stack of 1, gear, the main hand")
	check(Gear.info("steel_sword+2") == Gear.info("steel_sword+2") and Gear.info("steel_sword+2").stats != Gear.info("steel_sword").stats, "info is built once and cached")
	check(ids.size() > 60, "%d pieces can be raised (every piece but the starters)" % ids.size())
	var starters_blocked := true
	for id in Gear.all_ids():
		if Gear.is_start(str(id)):
			starters_blocked = starters_blocked and not Gear.can_raise(str(id)) and Shops.upgrade_block(str(id)) == "start" and Shops.upgrade_cost(str(id)).is_empty() and not Gear.has(str(id) + "+1")
	check(starters_blocked, "starter pieces cannot be raised")
	check(Shops.upgrade_block("steel_sword+5") == "max" and Shops.upgrade_cost("steel_sword+5").is_empty() and Shops.upgrade_block("steel_sword+4") == "" and int(Shops.upgrade_cost("steel_sword+4").to) == 5, "+5 is finished work: no next level")
	# stats
	var visible_ok := true
	var never_falls := true
	var rise_ok := true
	var main_gain := true
	var step_ok := true
	var worst_rise := 0.0
	var worst_id := ""
	for id in ids:
		var prev: Dictionary = Gear.stats(str(id))
		var main_k: String = Upgrades.main_stat(prev, Gear.slot_of(str(id)))
		var m0: float = float(prev.get(main_k, 0.0))
		for n in range(1, 6):
			var st: Dictionary = Gear.stats(Gear.with_plus(str(id), n))
			var shown_now := shown(st)
			if shown_now == shown(prev):
				visible_ok = false
				print("  no visible change: %s +%d" % [id, n])
			for k in prev:
				never_falls = never_falls and float(st.get(k, -1.0)) >= float(prev[k]) - 0.00001
			for k in st:
				var step: float = Upgrades.step(str(k), float(Gear.stats(str(id))[k]))
				step_ok = step_ok and absf(float(st[k]) / step - round(float(st[k]) / step)) < 0.001
			if n % 2 == 0:
				var two: Dictionary = Gear.stats(Gear.with_plus(str(id), n - 2))
				main_gain = main_gain and float(st[main_k]) >= float(two[main_k]) + Upgrades.step(main_k, float(Gear.stats(str(id))[main_k])) - 0.00001
			prev = st
		var rise: float = float(prev[main_k]) / m0
		if rise > worst_rise:
			worst_rise = rise
			worst_id = str(id)
		rise_ok = rise_ok and rise <= 1.7
	check(visible_ok, "every level of every piece changes a stat the player can see")
	check(never_falls and step_ok, "no stat ever falls, and every stat is a whole number of its step (a tenth, or a point for the big ones)")
	check(main_gain, "the main stat gains at least one step on every second level (+2, +4)")
	check(rise_ok, "no piece's main stat grows more than x1.7 by +5 (the most: %s, x%.2f)" % [worst_id, worst_rise])
	var sw12: Dictionary = Gear.stats("steel_sword")
	var near := true
	for n in range(1, 6):
		var v: float = float(Gear.stats("war_claymore+%d" % n).atk)
		near = near and absf(v - float(Gear.stats("war_claymore").atk) * (1.0 + 0.06 * n)) <= 1.0
	check(float(sw12.atk) == 12.0 and absf(float(Gear.stats("steel_sword+5").atk) - 15.6) < 0.001 and absf(float(Gear.stats("steel_sword+1").atk) - 12.7) < 0.001 and near, "6 percent a level of the piece's own stats: steel sword 12 -> 12.7 at +1 -> 15.6 at +5, a war claymore (30) within a point of 6 percent a level")
	# gold
	var gold_ok := true
	for id in ids:
		var buy := Shops.buy_price(str(id))
		var last := 0
		for n in range(1, 6):
			var g := Upgrades.gold(buy, n)
			gold_ok = gold_ok and g % 5 == 0 and float(g) >= float(n) * 0.25 * float(buy) - 0.0001 and float(g) < float(n) * 0.25 * float(buy) + 5.0 and g > last and Shops.upgrade_cost(Gear.with_plus(str(id), n - 1)).gold == g
			last = g
	check(gold_ok, "the gold for level n is n x 25%% of the base's buy price, up to the next 5 G, rising (steel sword: %s)" % str([Upgrades.gold(153, 1), Upgrades.gold(153, 2), Upgrades.gold(153, 3), Upgrades.gold(153, 4), Upgrades.gold(153, 5)]))
	# value and the money loop
	var loop_ok := true
	var worst_margin := 99999999
	var worst_loop := ""
	for id in ids:
		var spent := 0
		for n in range(0, 6):
			var rid := Gear.with_plus(str(id), n)
			if n > 0:
				spent += int(Shops.upgrade_cost(Gear.with_plus(str(id), n - 1)).gold)
			var got := Shops.sell_price(rid)
			var cost := Shops.buy_price(str(id)) + spent
			var expect: int = Items.value(str(id)) + (int(round(float(spent) * 0.25)) if n > 0 else 0)
			loop_ok = loop_ok and got < cost and got == expect and got == Items.value(rid) and Shops.sell_text(rid) == "Sells for %d G" % got
			if cost - got < worst_margin:
				worst_margin = cost - got
				worst_loop = rid
	check(loop_ok, "a raised piece sells for its base value + 25%% of the gold spent; buying, raising and selling never makes money (%d pieces x 6 levels; the thinnest margin is %d G, %s)" % [ids.size(), worst_margin, worst_loop])
	# materials
	var mats_ok := true
	var core_only_5 := true
	var stone_ok := true
	var kinds_ok := true
	var known := true
	var counts_ok := true
	for id in ids:
		var grp := Upgrades.group_of(Gear.info(str(id)).tags)
		mats_ok = mats_ok and Upgrades.RECIPES.has(grp)
		for n in range(1, 6):
			var m: Dictionary = Shops.upgrade_cost(Gear.with_plus(str(id), n - 1)).mats
			var kinds := 0
			for mid in m:
				known = known and Items.DB.has(str(mid)) and Items.kind(str(mid)) == "material"
				counts_ok = counts_ok and int(m[mid]) >= 1
				if str(mid) != "slime_core" and not str(mid).begins_with("stone_"):
					kinds += 1
			kinds_ok = kinds_ok and kinds <= 2
			var has_stone := false
			for mid in m:
				if str(mid).begins_with("stone_"):
					has_stone = true
					stone_ok = stone_ok and str(mid) == Items.stone_for(Gear.lv(str(id)))
			if grp != "caster":
				stone_ok = stone_ok and (has_stone == (n >= 4))
			else:
				stone_ok = stone_ok and (has_stone == (n >= 3))
			core_only_5 = core_only_5 and (m.has("slime_core") == (n == 5))
	check(mats_ok and known and counts_ok, "every piece has a material group; every material exists, is a material and is needed at least once")
	check(kinds_ok and core_only_5, "at most 2 kinds of monster material a level; a slime core only at +5")
	check(stone_ok, "the magic stone of the piece's level (Items.stone_for) from +4 (from +3 for casters, whose second material is the stone), never another size")
	var groups_ok := Upgrades.group_of(Gear.info("steel_sword").tags) == "blade" and Upgrades.group_of(Gear.info("hand_axe").tags) == "blade" and Upgrades.group_of(Gear.info("stiletto").tags) == "blade" \
		and Upgrades.group_of(Gear.info("iron_mace").tags) == "blunt" and Upgrades.group_of(Gear.info("round_shield").tags) == "blunt" and Upgrades.group_of(Gear.info("steel_plate_heavy").tags) == "blunt" and Upgrades.group_of(Gear.info("chain_hauberk_medium").tags) == "blunt" \
		and Upgrades.group_of(Gear.info("yew_longbow").tags) == "hunter" and Upgrades.group_of(Gear.info("thorn_whip").tags) == "hunter" and Upgrades.group_of(Gear.info("leather_wraps").tags) == "hunter" and Upgrades.group_of(Gear.info("hide_cap_light").tags) == "hunter" and Upgrades.group_of(Gear.info("traveller_cloak").tags) == "hunter" \
		and Upgrades.group_of(Gear.info("sorcerer_staff").tags) == "caster" and Upgrades.group_of(Gear.info("birch_wand").tags) == "caster" and Upgrades.group_of(Gear.info("grimoire").tags) == "caster" and Upgrades.group_of(Gear.info("linen_robe_cloth").tags) == "caster" and Upgrades.group_of(Gear.info("moon_ring").tags) == "caster"
	check(groups_ok, "material groups: blades, axes, daggers / maces, shields, medium and heavy armour / bows, whips, wraps, light armour, cloaks / staves, wands, tomes, cloth, accessories")
	print("  steel sword at +1: %s; at +5: %s" % [str(Shops.upgrade_cost("steel_sword")), str(Shops.upgrade_cost("steel_sword+4"))])
	# worn lists
	var eq := Equipment.new()
	eq.from_dict({"main": "steel_sword+3", "off": "round_shield+1", "head": "hide_cap_light+5", "body": "iron_sword+2", "acc1": "might_ring+1", "acc2": "steel_sword+9", "feet": "silk_slippers_cloth+0", "cloak": "traveller_cloak+2", "hands": "scale_helm_medium+2"})
	check(eq.get_id("main") == "steel_sword+3" and eq.get_id("off") == "round_shield+1" and eq.get_id("head") == "hide_cap_light+5" and eq.get_id("acc1") == "might_ring+1" and eq.get_id("cloak") == "traveller_cloak+2", "worn raised pieces load back")
	check(eq.get_id("body") == "" and eq.get_id("acc2") == "" and eq.get_id("feet") == "" and eq.get_id("hands") == "", "a starter piece with a +, a wrong level, +0 and a piece in the wrong slot are dropped without complaint")
	var tt: Dictionary = eq.totals()
	var by_hand := 0.0
	for id in eq.worn():
		by_hand += Gear.stat(str(id), "def")
	check(absf(float(tt.def) - by_hand) < 0.0001 and float(tt.atk) == Gear.stat("steel_sword+3", "atk") + Gear.stat("might_ring+1", "atk"), "the totals add the raised stats (def %.1f)" % float(tt.def))
	check(eq.weapon_kind() == "sword" and eq.models()[0] == "sword_2" and eq.models()[1] == "shield_round_2" and Gear.info("hide_cap_light+5").look == Gear.info("hide_cap_light").look, "a raised piece uses its base's model and look (sword_2, round shield 2)")
	var inv := Inventory.new()
	inv.from_dict({"slots": [["steel_sword+2", 1], ["steel_sword+9", 1], ["iron_sword+1", 1], ["rusty_blade", 3], ["steel_sword+0", 1], ["steel_sword+3", 5]], "box": {"stiletto+4": 2, "stiletto+7": 1, "x": 2}})
	check(inv.count("steel_sword+2") == 1 and inv.count("rusty_blade") == 3 and inv.box_count("stiletto+4") == 2 and inv.count("steel_sword+3") == 1, "the bag and the Item Box keep raised pieces; a count above the stack size is cut to 1")
	check(inv.count("steel_sword+9") == 0 and inv.count("iron_sword+1") == 0 and inv.count("steel_sword+0") == 0 and inv.box_count("stiletto+7") == 0 and inv.box_count("x") == 0, "damaged ids (+9, a starter +1, +0, unknown) are dropped from the bag and the box")
	var inv2 := Inventory.new()
	inv2.add("steel_sword+2", 1)
	inv2.add("steel_sword+2", 1)
	inv2.add("steel_sword", 1)
	check(inv2.used() == 3 and inv2.count("steel_sword+2") == 2, "pieces do not stack with each other or with other levels")
	inv2.sort()
	check(inv2.count_all("steel_sword") == 1 and inv2.count_all("steel_sword+2") == 2, "sorting keeps them apart")
	check(Items.less("steel_sword", "steel_sword+1") != Items.less("steel_sword+1", "steel_sword"), "sorting has a fixed order between a piece and its raised self")
	print("  worst main stat rise %s x%.2f" % [worst_id, worst_rise])

func shown(st: Dictionary) -> String:
	var parts: Array = []
	for k in Gear.STATS:
		if st.has(k):
			parts.append("%s=%s" % [k, Gear.num(float(st[k]) * (100.0 if k == "crit" else 1.0))])
	return " ".join(parts)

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
	# ---- Aldwick Goods has no Upgrade tab ----
	reset("swordsman", 8, 500)
	await visit("shop")
	check(hud.shop_open and sv.tabs_n() == 3 and not sv.shop.get("upgrade", false), "Aldwick Goods has three tabs and no Upgrade")
	sv.set_tab(3)
	check(sv.tab < 3, "asking for the fourth tab there lands on %d, not on Upgrade" % sv.tab)
	sv.set_tab(0)
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	await tap(KEY_RIGHT)
	check(sv.tab == 0, "the arrow keys cycle through its three tabs (back to Buy)")
	await tap(KEY_ESCAPE)
	await leave_room()
	# ---- the smithy ----
	print("-- the smithy --")
	reset("swordsman", 8, 100)
	p.eq.slots.main = "steel_sword"                       # worn: a sword that can be raised and a starter shield
	p.eq.slots.off = "heater_shield"
	p.refresh_gear()
	p.inv.add("hand_axe", 1)
	p.inv.add("stiletto", 1)
	p.inv.box_add("round_shield", 1)
	p.inv.box_add("scale_cuirass_medium", 1)
	await visit("smithy")
	check(hud.shop_open and sv.shop_id == "ironhand_smithy" and sv.tabs_n() == 4 and sv.shop.get("upgrade", false), "the smithy window has four tabs: Buy, Sell, Buy back and Upgrade")
	var tab_names: Array = []
	for i in 4:
		tab_names.append(sv.TABS[i])
	check(tab_names == ["BUY", "SELL", "BUY BACK", "UPGRADE"], "the tabs read %s" % str(tab_names))
	await go_tab(3)
	check(sv.tab == 3, "a click on the fourth tab opens Upgrade")
	var keys: Array = []
	for e in sv.list:
		keys.append(e.key)
	var first_bag := -1
	var first_box := -1
	var last_worn := -1
	for i in keys.size():
		if str(keys[i]).begins_with("w|"):
			last_worn = i
		elif str(keys[i]).begins_with("b|") and first_bag < 0:
			first_bag = i
		elif str(keys[i]).begins_with("x|") and first_box < 0:
			first_box = i
	check(last_worn >= 1 and first_bag > last_worn and first_box > first_bag, "the list: worn pieces first, then the bag, then the Item Box (%s)" % str(keys))
	var starters_dim := true
	for e in sv.list:
		starters_dim = starters_dim and (Shops.upgrade_block(str(e.id)) == "start") == (Gear.is_start(str(e.id)))
	check(starters_dim and keys.has("w|main") and keys.has("w|off"), "starter pieces are the ones the list marks as not worth the steel (and only they)")
	check(sv.sel_key == "w|main" or sv.sel_key.begins_with("w|"), "the first worn piece is selected (%s)" % sv.sel_key)
	await shot("up_open")
	# not enough
	var c0 := census()
	var gold0: int = p.money
	check(await pick_key("w|main"), "a click on the worn steel sword selects it")
	var cost: Dictionary = Shops.upgrade_cost("steel_sword")
	check(int(cost.to) == 1 and int(cost.gold) == 40 and cost.mats == {"rusty_blade": 2}, "its first level costs 40 G and 2 rusty blades (%s)" % str(cost))
	check(sv.act_label() == "Upgrade to +1" and sv.btn_state("act") == "poor" and sv.upgrade_short("steel_sword") == ["2 more rusty blade"], "with 100 G and no blades the button reads 'Upgrade to +1', dim; short: %s" % str(sv.upgrade_short("steel_sword")))
	await shot("up_short")
	await click(btn("act"))
	check(p.money == gold0 and same(census(), c0) and p.eq.get_id("main") == "steel_sword" and sv.msg.contains("2 more rusty blade"), "a click without enough changes nothing and says what is missing (\"%s\")" % sv.msg)
	check(heard("refused"), "and the refusing sound")
	p.money = 10
	check(sv.upgrade_short("steel_sword").size() == 2 and str(sv.upgrade_short("steel_sword")[0]).begins_with("30 more gold"), "with 10 G it names the gold too (%s)" % str(sv.upgrade_short("steel_sword")))
	await click(btn("act"))
	check(p.money == 10 and same(census(), c0), "still nothing taken")
	# enough: 1 blade in the bag, 1 in the Item Box
	p.money = 100
	p.inv.add("rusty_blade", 1)
	p.inv.box_add("rusty_blade", 1)
	p.inv.add("slime_jelly", 3)
	p.stats.hp = 40.0
	p.stats.mp = 7.0
	var hp0: float = p.stats.hp
	var mp0: float = p.stats.mp
	var atk0: float = p.stats.weapon_atk
	c0 = census()
	stub.log.clear()
	check(sv.btn_state("act") == "ok", "with 100 G and 2 blades (one in the bag, one in the Item Box) the button is live")
	await shot("up_enough")
	await click(btn("act"))
	await wait(0.1)
	var c1 := census()
	var exp := c0.duplicate()
	exp["steel_sword"] = 0
	exp["steel_sword+1"] = 1
	exp["rusty_blade"] = 0
	check(p.money == 60 and same(c1, exp), "the click pays 40 G and takes both blades; the sword becomes steel_sword+1; nothing else changes%s" % diff(c1, exp))
	check(p.eq.get_id("main") == "steel_sword+1" and p.inv.count("rusty_blade") == 0 and p.inv.box_count("rusty_blade") == 0, "it is still worn, in the main hand")
	check(p.stats.weapon_atk == Gear.stat("steel_sword+1", "atk") and p.stats.weapon_atk > atk0, "your Attack followed at once (%.1f -> %.1f)" % [atk0, p.stats.weapon_atk])
	check(absf(p.stats.hp - hp0) < 3.0 and absf(p.stats.mp - mp0) < 3.0, "HP and MP are not refilled (%d HP, %d MP)" % [int(p.stats.hp), int(p.stats.mp)])
	check(heard("buy"), "the buy sound played")
	var sparks: CPUParticles3D = I.rooms.smithy.sparks
	check(sparks.emitting, "the forge sparks")
	check(sv.msg.contains("Steel sword +1") and Shops.SHOPS.ironhand_smithy.replies.upgrade.has(sv.say_line), "a line in the window and the smith's reply (\"%s\")" % sv.say_line)
	check(p.sys_queue.has("Upgraded: Steel sword +1"), "a system message is queued: %s" % str(p.sys_queue))
	check(sv.sel_key == "w|main" and sv.selected().id == "steel_sword+1" and sv.act_label() == "Upgrade to +2", "the same row stays selected, now '%s' (button: %s)" % [sv.selected().id, sv.act_label()])
	await shot("up_done")
	# the bag is used before the Item Box
	cost = grant("steel_sword+1")
	var bag_b: int = p.inv.count("rusty_blade")
	var box_b: int = p.inv.box_count("rusty_blade")
	check(bag_b == 1 and box_b == 2 and int(cost.mats.rusty_blade) == 3, "(for +2: 3 blades, 1 in the bag and 2 in the Item Box)")
	p.inv.add("rusty_blade", 4)                       # now 5 in the bag, 2 in the box: needs 3, so the bag pays all of it
	c0 = census()
	gold0 = p.money
	await tap(KEY_ENTER)
	await wait(0.1)
	check(p.inv.count("rusty_blade") == 2 and p.inv.box_count("rusty_blade") == 2 and p.money == gold0 - int(cost.gold) and p.eq.get_id("main") == "steel_sword+2", "Enter upgrades too; the bag paid all 3 blades before the Item Box (bag 5 -> 2, box 2 -> 2)")
	check(float(p.stats.weapon_atk) == Gear.stat("steel_sword+2", "atk"), "the sword is +2, Attack %.1f" % p.stats.weapon_atk)
	# +3: all the blades come from the bag and the Item Box together, the fangs from the bag first
	cost = Shops.upgrade_cost("steel_sword+2")
	for mid in ["rusty_blade", "wolf_fang"]:
		p.inv.remove(mid, p.inv.count(mid))
		p.inv.box_remove(mid, p.inv.box_count(mid))
	p.inv.add("rusty_blade", 2)
	p.inv.box_add("rusty_blade", 2)
	p.inv.add("wolf_fang", 1)
	p.inv.box_add("wolf_fang", 1)
	p.money = int(cost.gold)
	check(int(cost.mats.rusty_blade) == 4 and int(cost.mats.wolf_fang) == 3 and sv.upgrade_short("steel_sword+2") == ["1 more wolf fang"], "(+3 needs 4 blades and 3 fangs: 1 fang short, the blades are 2 in the bag and 2 in the Item Box)")
	await click(btn("act"))
	check(p.eq.get_id("main") == "steel_sword+2" and p.money == int(cost.gold), "one fang short: refused, nothing taken")
	p.inv.add("wolf_fang", 4)                         # bag 5, box 1
	await shot("up_short_fang")
	await click(btn("act"))
	check(p.eq.get_id("main") == "steel_sword+3" and p.money == 0 and p.inv.count("rusty_blade") == 0 and p.inv.box_count("rusty_blade") == 0 and p.inv.count("wolf_fang") == 2 and p.inv.box_count("wolf_fang") == 1, "+3: gold 0, 4 blades gone (2 bag, 2 box), 3 fangs from the bag first (bag 5 -> 2, box 1 -> 1)")
	# +4 and +5 with stones and a core
	for lvl in [3, 4]:
		var id := "steel_sword+%d" % lvl
		cost = grant(id, 7)
		c0 = census()
		gold0 = p.money
		var need: Dictionary = cost.mats
		check(need.has("stone_small") and (lvl == 4) == need.has("slime_core"), "+%d needs a small magic stone (a level 4 piece)%s" % [lvl + 1, " and a slime core" if lvl == 4 else ""])
		await click(btn("act"))
		var e2 := c0.duplicate()
		e2[id] = 0
		e2["steel_sword+%d" % (lvl + 1)] = 1
		for m in need:
			e2[m] = int(e2.get(m, 0)) - int(need[m])
		check(p.eq.get_id("main") == "steel_sword+%d" % (lvl + 1) and p.money == gold0 - int(cost.gold) and same(census(), e2), "to +%d: exactly %d G and %s taken%s" % [lvl + 1, int(cost.gold), str(need), diff(census(), e2)])
	check(p.stats.weapon_atk == Gear.stat("steel_sword+5", "atk") and Gear.info(p.eq.get_id("main")).name == "Steel sword +5", "a Steel sword +5: Attack %.1f" % p.stats.weapon_atk)
	check(sv.act_label() == "Finished work" and sv.btn_state("act") == "off" and Shops.upgrade_block(p.eq.get_id("main")) == "max", "at +5 the button reads 'Finished work' and is off")
	await shot("up_finished")
	c0 = census()
	gold0 = p.money
	p.money += 5000
	gold0 = p.money
	await click(btn("act"))
	await tap(KEY_ENTER)
	check(p.money == gold0 and same(census(), c0) and p.eq.get_id("main") == "steel_sword+5", "clicking or Enter on +5 does nothing and takes nothing")
	# a starter piece
	check(await pick_key("w|off"), "the worn heater shield (a starter) can be selected")
	check(sv.act_label() == "Not worth the steel" and sv.btn_state("act") == "off", "it reads 'Not worth the steel' and the button is off")
	await shot("up_starter")
	c0 = census()
	gold0 = p.money
	await click(btn("act"))
	await tap(KEY_ENTER)
	check(p.money == gold0 and same(census(), c0), "nothing happens on a starter piece")
	# a piece in the bag
	var bag_key := ""
	var bag_idx := -1
	for i in p.inv.slots.size():
		if p.inv.slots[i] != null and p.inv.slots[i].id == "hand_axe":
			bag_idx = i
			bag_key = "b|%d" % i
	check(await pick_key(bag_key), "the hand axe in the bag is selected (slot %d)" % bag_idx)
	cost = grant("hand_axe")
	c0 = census()
	gold0 = p.money
	await click(btn("act"))
	var e3 := c0.duplicate()
	e3["hand_axe"] = 0
	e3["hand_axe+1"] = 1
	for m in cost.mats:
		e3[m] = int(e3.get(m, 0)) - int(cost.mats[m])
	check(p.inv.slots[bag_idx] != null and p.inv.slots[bag_idx].id == "hand_axe+1" and p.money == gold0 - int(cost.gold) and same(census(), e3), "the bag's axe became hand_axe+1 in the same slot: %d G and %s taken" % [int(cost.gold), str(cost.mats)])
	check(p.eq.get_id("main") == "steel_sword+5" and sv.sel_key == bag_key, "the worn sword is untouched; the axe row stays selected")
	# double-click does not upgrade
	cost = grant("hand_axe+1")
	c0 = census()
	gold0 = p.money
	var rc := await row_by_key(bag_key)
	await click(rc, true)
	check(p.money == gold0 and same(census(), c0), "a double-click on a row does not upgrade (it spends too much at once)")
	# a piece in the Item Box
	check(await pick_key("x|round_shield"), "the round shield in the Item Box is selected")
	cost = grant("round_shield")
	c0 = census()
	gold0 = p.money
	await click(btn("act"))
	var e4 := c0.duplicate()
	e4["round_shield"] = 0
	e4["round_shield+1"] = 1
	for m in cost.mats:
		e4[m] = int(e4.get(m, 0)) - int(cost.mats[m])
	check(p.inv.box_count("round_shield+1") == 1 and p.inv.box_count("round_shield") == 0 and p.money == gold0 - int(cost.gold) and same(census(), e4), "the Item Box's shield became round_shield+1: %d G, %s" % [int(cost.gold), str(cost.mats)])
	check(sv.sel_key == "x|round_shield+1" and sv.selected().id == "round_shield+1", "its row stayed selected under the new name")
	# a piece of armour, worn
	p.eq.slots.body = "scale_cuirass_medium"
	p.refresh_gear()
	await wait(0.4)
	check(await pick_key("w|body"), "worn body armour is selected")
	cost = grant("scale_cuirass_medium")
	var def0: float = p.stats.armor
	c0 = census()
	await click(btn("act"))
	check(p.eq.get_id("body") == "scale_cuirass_medium+1" and p.stats.armor > def0 and p.stats.armor == p.eq.totals().def, "worn armour +1: Defence %.1f -> %.1f at once" % [def0, p.stats.armor])
	await shot("up_armour")
	# redraw only on change
	var d0: int = sv.draws
	await wait(1.0)
	check(sv.draws - d0 <= 6, "idle on the Upgrade tab the window drew %d times in a second" % (sv.draws - d0))
	# tabs keep working
	await go_tab(1)
	check(sv.tab == 1 and sv.list.all(func(e): return Shops.can_sell(str(e.id))), "the Sell tab still works beside it")
	var raised_sells := false
	for e in sv.list:
		raised_sells = raised_sells or (Gear.plus(str(e.id)) > 0 and int(e.price) == Shops.sell_price(str(e.id)) and Shops.sell_price(str(e.id)) > Items.value(Gear.base_id(str(e.id))))
	check(raised_sells, "raised pieces appear on Sell at their raised value")
	# ---- sell all materials: the warning ----
	print("-- sell all materials --")
	p.inv.clear()
	p.inv.box.clear()
	p.eq.clear()
	p.eq.slots.main = "steel_sword+1"
	p.refresh_gear()
	p.inv.add("rusty_blade", 5)
	p.inv.box_add("slime_jelly", 4)
	await go_tab(1)
	await click(btn("sellall"))
	check(sv.confirming() and sv.confirm.kind == "all" and sv.confirm.warn == ["Steel sword +1"], "'Sell all materials' with a worn Steel sword +1 that still needs blades: the question carries a warning for it (%s)" % str(sv.confirm.get("warn")))
	await shot("up_sellall_warn")
	check((sv.L.confirm as Rect2).size.y > 160.0 * sv.k, "the warning is one more line in the same question (not a second question)")
	await tap(KEY_ESCAPE)
	check(not sv.confirming() and hud.shop_open, "Esc answers 'no' and the window stays")
	p.inv.remove("rusty_blade", 5)
	p.inv.add("club_scrap", 3)
	await click(btn("sellall"))
	check(sv.confirming() and (sv.confirm.warn as Array).is_empty(), "with materials the worn pieces cannot use, no warning")
	await tap(KEY_ESCAPE)
	p.inv.add("rusty_blade", 2)
	p.eq.slots.main = "steel_sword+5"
	p.refresh_gear()
	await click(btn("sellall"))
	check(sv.confirming() and (sv.confirm.warn as Array).is_empty(), "a worn +5 piece needs nothing: no warning")
	await tap(KEY_ESCAPE)
	p.eq.slots.main = "iron_sword"
	p.eq.slots.off = "heater_shield"
	p.refresh_gear()
	await click(btn("sellall"))
	check(sv.confirming() and (sv.confirm.warn as Array).is_empty(), "worn starter pieces need nothing: no warning")
	await tap(KEY_ENTER)
	check(not sv.confirming() and p.inv.count("rusty_blade") == 0 and p.inv.count("club_scrap") == 0, "and Enter still sells them all")
	# ---- saves ----
	print("-- saves --")
	await leave_room()
	reset("swordsman", 12, 777)
	p.eq.slots.main = "steel_sword+3"
	p.eq.slots.off = "round_shield+5"
	p.eq.slots.head = "hide_cap_light+1"
	p.eq.slots.acc1 = "vanguard_signet+2"
	p.refresh_gear()
	p.inv.add("stiletto+4", 1)
	p.inv.add("grimoire+2", 1)
	p.inv.add("rusty_blade", 7)
	p.inv.box_add("woodsman_axe+5", 1)
	p.inv.box_add("moon_ring+1", 2)
	p.inv.box_add("steel_sword", 1)
	var cen := census()
	var atk_s: float = p.stats.weapon_atk
	check(SaveGame.save(p), "saves with raised pieces worn, in the bag and in the Item Box")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	var txt := JSON.stringify(d)
	check(int(d.version) == 8 and txt.contains("steel_sword+3") and txt.contains("stiletto+4") and txt.contains("woodsman_axe+5") and txt.contains("moon_ring+1"), "the save has the +N ids and the same version (%d)" % int(d.version))
	p.eq.clear()
	p.inv.clear()
	p.money = 0
	p.refresh_gear()
	check(SaveGame.load_into(p), "loads")
	check(same(census(), cen) and p.money == 777 and p.eq.get_id("main") == "steel_sword+3" and p.eq.get_id("off") == "round_shield+5" and p.eq.get_id("acc1") == "vanguard_signet+2" and p.inv.box_count("moon_ring+1") == 2 and p.inv.count("stiletto+4") == 1 and p.stats.weapon_atk == atk_s, "everything came back: worn, bag and Item Box, gold, and your Attack %.1f%s" % [p.stats.weapon_atk, diff(census(), cen)])
	# damaged ids
	var raw: String = FileAccess.get_file_as_string(SaveGame.PATH)
	var d2: Dictionary = JSON.parse_string(raw)
	d2.equip.head = "hide_cap_light+9"
	d2.equip.acc1 = "iron_sword+3"
	d2.bag.slots[0] = ["stiletto+0", 1]
	d2.bag.slots[1] = ["grimoire+x", 1]
	d2.bag.box["woodsman_axe+6"] = 1
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d2))
	f.close()
	p.eq.clear()
	p.inv.clear()
	check(SaveGame.load_into(p) and p.eq.get_id("head") == "" and p.eq.get_id("acc1") == "" and p.inv.count("stiletto+0") == 0 and p.inv.count("grimoire+x") == 0 and p.inv.box_count("woodsman_axe+6") == 0 and p.eq.get_id("main") == "steel_sword+3" and p.inv.box_count("moon_ring+1") == 2, "damaged ids are dropped without complaint and the rest loads")
	# an old save (version 7, no raised piece) is the same as before
	var d3: Dictionary = JSON.parse_string(raw)
	d3.version = 7
	d3.equip = {"main": "steel_sword", "off": "heater_shield"}
	d3.bag = {"slots": [["potion_hp", 3]], "box": {"rusty_blade": 2}}
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d3))
	f.close()
	check(SaveGame.load_into(p) and p.eq.get_id("main") == "steel_sword" and p.inv.count("potion_hp") == 3 and p.inv.box_count("rusty_blade") == 2, "an older save loads unchanged")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))

# ---------- random upgrades, sales, buy backs and buys, all counted ----------

func fuzz() -> void:
	print("---- random deals ----")
	reset("swordsman", 8, 5000)
	p.eq.slots.main = "steel_sword"
	p.eq.slots.off = "round_shield"
	p.eq.slots.body = "scale_cuirass_medium"
	p.eq.slots.head = "hide_cap_light"
	p.refresh_gear()
	for id in ["hand_axe", "stiletto", "sorcerer_staff", "iron_mace", "yew_longbow", "heater_shield", "wooden_buckler"]:
		p.inv.add(id, 1)
	for id in ["knight_sword", "moon_ring", "grimoire"]:
		p.inv.box_add(id, 1)
	await visit("smithy")
	await go_tab(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217
	var mat_ids: Array = []
	for g in Upgrades.RECIPES:
		for lvl in Upgrades.RECIPES[g]:
			for e in lvl:
				var mid: String = str(e[0])
				if mid != "stone" and not mat_ids.has(mid):
					mat_ids.append(mid)
	mat_ids.append_array(["stone_small", "stone_medium", "stone_large"])
	var bad := 0
	var ups := 0
	var sells := 0
	var backs := 0
	var buys := 0
	var refused := 0
	var finished := 0
	var smithy_stock: Array = Shops.stock("ironhand_smithy")
	for n in 600:
		var kind := rng.randi_range(0, 9)
		var detail := ""
		if rng.randf() < 0.25:
			var mid: String = mat_ids[rng.randi() % mat_ids.size()]
			if rng.randf() < 0.5:
				p.inv.add(mid, rng.randi_range(1, 8))
			else:
				p.inv.box_add(mid, rng.randi_range(1, 8))
		if rng.randf() < 0.15:
			p.money += rng.randi_range(0, 400)
		var before := census()
		var gold: int = p.money
		if kind <= 4:                                                      # an upgrade of a random piece in the list
			sv.set_tab(3)
			if sv.list.is_empty():
				continue
			var e: Dictionary = (sv.list[rng.randi() % sv.list.size()] as Dictionary).duplicate()
			var id: String = e.id
			if rng.randf() < 0.55 and not Shops.upgrade_cost(id).is_empty():          # often have what it takes (sometimes a little less)
				var c2: Dictionary = Shops.upgrade_cost(id)
				p.money += int(c2.gold) - (rng.randi_range(0, 30) if rng.randf() < 0.2 else 0)
				for m in c2.mats:
					var cnt2: int = int(c2.mats[m]) - (1 if rng.randf() < 0.15 else 0)
					var half: int = rng.randi_range(0, maxi(cnt2, 0))
					p.inv.add(str(m), half)
					p.inv.box_add(str(m), cnt2 - half)
			before = census()
			gold = p.money
			var c: Dictionary = Shops.upgrade_cost(id)
			var r: Dictionary = sv.upgrade(e)
			if c.is_empty():
				finished += 1
				if r.ok or p.money != gold or not same(census(), before):
					bad += 1
					detail = "blocked piece %s changed something" % id
			elif r.ok:
				ups += 1
				var exp := before.duplicate()
				exp[id] = int(exp.get(id, 0)) - 1
				var nid := Gear.with_plus(id, int(c.to))
				exp[nid] = int(exp.get(nid, 0)) + 1
				for m in c.mats:
					exp[m] = int(exp.get(m, 0)) - int(c.mats[m])
				if not (p.money == gold - int(c.gold) and same(census(), exp)):
					bad += 1
					detail = "upgrade %s%s" % [id, diff(census(), exp)]
			else:
				refused += 1
				var ok_short: bool = gold < int(c.gold)
				for m in c.mats:
					ok_short = ok_short or (int(before.get(m, 0)) < int(c.mats[m]))
				if not (p.money == gold and same(census(), before) and ok_short):
					bad += 1
					detail = "refused upgrade of %s changed something or was refused with enough" % id
		elif kind <= 6:                                                    # sell something that is not worn
			var held: Array = []
			for id in before:
				var worn_n: int = p.eq.count(str(id))
				if Shops.can_sell(str(id)) and int(before[id]) > worn_n:
					held.append(id)
			if held.is_empty():
				continue
			var id: String = held[rng.randi() % held.size()]
			var in_bag: int = p.inv.count(id)
			var src := "bag" if in_bag > 0 else "box"
			var have: int = in_bag if in_bag > 0 else p.inv.box_count(id)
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
		elif kind <= 8:                                                    # buy back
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
		else:                                                              # buy from the shelf
			var id: String = smithy_stock[rng.randi() % smithy_stock.size()]
			var price := Shops.buy_price(id)
			var r: Dictionary = sv.buy(id, 1, price)
			if r.ok:
				buys += 1
				var exp := before.duplicate()
				exp[id] = int(exp.get(id, 0)) + 1
				if not (p.money == gold - price and same(census(), exp)):
					bad += 1
					detail = "buy %s" % id
			elif not (p.money == gold and same(census(), before) and gold < price):
				bad += 1
				detail = "refused buy changed something"
		var neg: bool = p.money < 0 or sv.buyback.size() > Shops.BUYBACK_MAX
		var cn := census()
		for id in cn:
			neg = neg or int(cn[id]) < 0
		for id in cn:
			if str(id).contains("+") and not Gear.has(str(id)):
				neg = true
		if neg:
			bad += 1
			detail += " (negative or damaged id)"
		if detail != "":
			print("  FUZZ " + detail)
	check(bad == 0 and ups > 60 and sells > 20 and backs > 5, "600 random steps (%d upgrades, %d refused, %d on finished or starter pieces, %d sales, %d buy backs, %d buys): gold and every item exact after each, nothing negative, nothing lost or copied (%d wrong)" % [ups, refused, finished, sells, backs, buys, bad])
	# the worn pieces are still worn and their stats are the sum of what is worn
	var t: Dictionary = p.eq.totals()
	check(p.stats.weapon_atk == float(t.atk) and p.stats.armor == float(t.def), "your stats match what you wear after all that (Attack %.1f, Defence %.1f)" % [p.stats.weapon_atk, p.stats.armor])
	var any_up := false
	for s_ in p.eq.worn():
		any_up = any_up or Gear.plus(str(s_)) > 0
	check(any_up, "at least one worn piece was raised along the way")
	await shot("fuzz_end")
	await tap(KEY_ESCAPE)
	await leave_room()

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
