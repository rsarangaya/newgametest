extends SceneTree
# Needs a window
# Windowed: the bag, the Item Box and loot. Part 1 is pure logic (inventory.gd: stacking, a full bag, split, sort, move, the Item Box with
# thousands of items and hundreds of entries, saving). Part 2 is the drop tables with a seeded rng. Part 3 plays it: monsters die and
# leave pickups at terrain height, walking over one collects it, a full bag leaves it (with a message), pickups expire and are capped;
# potions and food work and are not wasted at full HP/MP; the quick-use key; I opens and closes the window, Esc closes it without the
# pause menu, no attacks while it is open; clicking, dragging, double-click, Store all, search, discard with a question; saves
# (old saves load with an empty bag, unknown ids are ignored); the key settings and their migration. Screenshots go to <dir>.
# Run: godot --path godot -s res://tests/bagtest.gd -- <dir>
const Items := preload("res://scripts/items.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://bag"
var fails := 0
var main: Node
var p
var hud
var bv                                     # hud.bagview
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

func mouse_move(pos: Vector2, held := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(m)
	await wait(0.08)

func mouse_btn(pos: Vector2, down: bool, button := MOUSE_BUTTON_LEFT, dbl := false, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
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

func kill(m: Node3D) -> void:
	m.stats.hp = 0.0
	m._die()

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

func box_center(id: String) -> Vector2:
	for h in bv.hits:
		if h.kind == "box" and h.id == id:
			return (h.r as Rect2).get_center()
	return Vector2(-1, -1)

func btn_center(id: String) -> Vector2:
	return (bv.L[id] as Rect2).get_center()

# ---------- part 1: the logic ----------

func logic() -> void:
	var inv := Inventory.new()
	check(inv.slots.size() == 20 and inv.used() == 0 and not inv.is_full(), "a bag has 20 empty slots")
	check(inv.add("slime_jelly", 5) == 0 and inv.slots[0].n == 5, "add puts 5 jelly in slot 0")
	check(inv.add("slime_jelly", 120) == 0 and inv.slots[0].n == 99 and inv.slots[1].n == 26 and inv.count("slime_jelly") == 125, "stacks of 99: 125 jelly = 99 + 26")
	check(inv.add("potion_hp", 25) == 0 and inv.slots[2].n == 20 and inv.slots[3].n == 5, "a potion stack holds 20")
	check(inv.room_for("slime_jelly") == 73 + 16 * 99 and inv.room_for("potion_hp") == 15 + 16 * 20, "room_for counts the rest of its stacks and the empty slots")
	check(inv.remove("slime_jelly", 30) == 30 and inv.count("slime_jelly") == 95 and inv.slots[1] == null, "remove takes from the last stack first (and frees it)")
	check(inv.remove("slime_jelly", 500) == 95 and inv.count("slime_jelly") == 0, "remove gives back only what there is")
	# a full bag
	var fl := Inventory.new()
	check(fl.add("wolf_pelt", 20 * 99) == 0 and fl.is_full() and fl.used() == 20, "20 stacks of pelts fill the bag")
	check(fl.add("wolf_pelt", 1) == 1 and fl.add("bat_wing", 3) == 3, "a full bag returns what did not fit")
	fl.remove("wolf_pelt", 99)
	check(fl.add("wolf_pelt", 150) == 51 and fl.count("wolf_pelt") == 20 * 99, "a partly full bag takes what fits (%d left over)" % 51)
	# split, move
	var sp := Inventory.new()
	sp.add("jerky", 10)
	var e: int = sp.split(0)
	check(e == 1 and sp.slots[0].n == 5 and sp.slots[1].n == 5, "split halves a stack into the next free slot")
	check(sp.split(0, 5) == -1 and sp.split(0, 0) == -1 and sp.split(7) == -1, "split refuses the whole stack, nothing, and an empty slot")
	check(sp.move(1, 4) and sp.slots[4].n == 5 and sp.slots[1] == null, "move to an empty slot")
	check(sp.move(4, 0) and sp.slots[0].n == 10 and sp.slots[4] == null, "move onto the same item merges")
	sp.add("potion_mp", 3)
	check(sp.move(0, 1) and sp.slots[1].id == "jerky" and sp.slots[0].id == "potion_mp", "move onto another item swaps")
	var sp2 := Inventory.new()
	sp2.add("jerky", 20)
	sp2.split(0, 12)                                                   # 8 and 12
	check(sp2.move(1, 0) and sp2.slots[0].n == 20 and sp2.slots[1] == null, "a merge that fits the stack moves all of it (20)")
	sp2.add("jerky", 5)                                                # 20 + 5
	check(not sp2.move(1, 0) and sp2.slots[0].n == 20 and sp2.slots[1].n == 5, "a merge into a full stack does nothing")
	sp2.slots[0] = {"id": "jerky", "n": 12}
	sp2.slots[1] = {"id": "jerky", "n": 16}
	check(sp2.move(1, 0) and sp2.slots[0].n == 20 and sp2.slots[1].n == 8, "a merge that does not all fit moves what fits (stacks of 20: 12 + 16 -> 20 + 8)")
	check(not sp2.move(3, 3) and not sp2.move(9, 1) and not sp2.move(-1, 2), "bad moves do nothing")
	# sort
	var so := Inventory.new()
	so.add("wolf_pelt", 4)
	so.add("potion_hp", 2)
	so.add("slime_jelly", 7)
	so.split(0, 2)
	so.add("potion_hp", 1)
	so.sort()
	check(so.slots[0].id == "potion_hp" and so.slots[0].n == 3 and so.count("wolf_pelt") == 4 and so.count("slime_jelly") == 7, "sort merges stacks and puts potions first (%s)" % str(so.slots[0]))
	var used := 0
	var gap := false
	for s in so.slots:
		if s == null:
			gap = true
		elif gap:
			used = -99
	check(used == 0 and so.used() == 3, "sort leaves the empty slots last")
	# the Item Box
	var bx := Inventory.new()
	for i in 300:
		bx.box_add("zz_item_%03d" % i, 1 + i * 7)
	bx.box_add("slime_jelly", 1000000)
	check(bx.box.size() == 301 and bx.box_count("zz_item_299") == 2094 and bx.box_count("slime_jelly") == 1000000, "the Item Box holds 301 entries and a million of one")
	var total := 0
	for i in 300:
		total += 1 + i * 7
	check(bx.box_total() == total + 1000000, "its total is right (%d)" % bx.box_total())
	bx.box_add("potion_hp", 5000)
	check(bx.take("potion_hp", 5000) == 20 * 20 and bx.box_count("potion_hp") == 4600 and bx.count("potion_hp") == 400, "take fills the bag as far as it goes (20 stacks of 20)")
	check(bx.take("wolf_pelt", 10) == 0 and bx.take("potion_mp", 3) == 0, "take gives nothing when the bag is full or the entry is missing")
	var ids: Array = bx.box_ids()
	check(ids.size() == 302 and ids[0] == "potion_hp" and ids[1] == "slime_jelly", "the box lists real items first, in the item order (%s, %s)" % [ids[0], ids[1]])
	var st := Inventory.new()
	st.add("wolf_pelt", 150)
	st.add("potion_hp", 7)
	check(st.store(1) == 51 and st.box_count("wolf_pelt") == 51 and st.slots[1] == null, "store puts a stack in the box")
	check(st.store_all() == 99 + 7 and st.used() == 0 and st.box_count("wolf_pelt") == 150, "store all empties the bag into the box")
	check(st.consume("wolf_pelt", 20) and st.box_count("wolf_pelt") == 130 and not st.consume("wolf_pelt", 1000), "consume uses the box when the bag has none, and refuses too much")
	st.add("potion_hp", 2)
	check(st.consume("potion_hp", 5) and st.count("potion_hp") == 0 and st.box_count("potion_hp") == 4, "consume takes from the bag first, then the box")
	# saving: through real JSON
	var sv := Inventory.new()
	sv.add("slime_jelly", 150)
	sv.add("potion_hp", 3)
	sv.slots[7] = {"id": "jerky", "n": 4}
	sv.box_add("wolf_fang", 12)
	sv.box_add("yeti_fur", 3000)
	sv.box_seen = true
	var back := Inventory.new()
	back.from_dict(JSON.parse_string(JSON.stringify(sv.to_dict())))
	check(back.count("slime_jelly") == 150 and back.slots[7].id == "jerky" and back.box_count("yeti_fur") == 3000 and back.box_seen and back.slots[2].id == "potion_hp", "the bag and Item Box survive a JSON round trip, slots where they were")
	var bad := Inventory.new()
	bad.from_dict({"slots": [["zorp_gem", 5], ["potion_hp", 999], ["jerky", -3], 0, "junk", ["wolf_pelt"], null, ["wolf_pelt", 2.0]], "box": {"zorp_gem": 10, "wolf_fang": 4, "jerky": 0, "bat_wing": "x"}, "seen": true})
	check(bad.slots[0] == null and bad.slots[1].n == 20 and bad.slots[2] == null and bad.slots[7].n == 2, "unknown ids, bad counts and junk are dropped; counts are clamped to the stack")
	check(bad.box.size() == 1 and bad.box_count("wolf_fang") == 4, "unknown ids and empty counts in the box are dropped")
	bad.from_dict("not a dictionary")
	check(bad.used() == 0 and bad.box.is_empty(), "a save with no bag at all gives an empty one")

# ---------- part 2: the drop tables ----------

func tables() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	var a1: Array = Loot.roll("goblin", 4, r)
	r.seed = 4242
	check(Loot.roll("goblin", 4, r) == a1, "the same seed rolls the same drop")
	for kind in Loot.TABLES:
		var ok := true
		var allowed := []
		for e in Loot.TABLES[kind]:
			allowed.append(Items.stone_for(1) if e[0] == "stone" else e[0])
			allowed.append(Items.stone_for(5) if e[0] == "stone" else e[0])
			allowed.append(Items.stone_for(10) if e[0] == "stone" else e[0])
			ok = ok and Items.has(Items.stone_for(1) if e[0] == "stone" else e[0])
		check(ok, "%s's table only names real items" % kind)
	check(Loot.TABLES.keys().size() == Monster.KINDS.size() and Loot.TABLES.keys().all(func(k): return Monster.KINDS.has(k)), "every monster kind has a table (%d of %d kinds; rat and goblin scout added in M4.3a)" % [Loot.TABLES.size(), Monster.KINDS.size()])
	var seen := {}
	var n := 4000
	var cnt := {}
	r.seed = 99
	for i in n:
		var d: Array = Loot.roll("slime", 1, r)
		for e in d:
			seen[e[0]] = true
			cnt[e[0]] = int(cnt.get(e[0], 0)) + 1
	var f := float(cnt.get("slime_jelly", 0)) / n
	check(absf(f - 0.85) < 0.03, "slimes leave jelly %.0f%% of the time (table 85%%)" % (f * 100.0))
	check(seen.keys().all(func(i): return i in ["slime_jelly", "slime_core", "stone_small", "potion_hp"]), "a slime only drops jelly, a core, a small stone or a potion (%s)" % str(seen.keys()))
	check(float(cnt.get("slime_core", 0)) / n < 0.1 and cnt.has("slime_core"), "the slime core is rare (%.1f%%)" % (float(cnt.get("slime_core", 0)) / n * 100.0))
	cnt.clear()
	for i in n:
		for e in Loot.roll("wolf", 3, r):
			cnt[e[0]] = int(cnt.get(e[0], 0)) + 1
	check(float(cnt.get("wolf_pelt", 0)) / n > 0.7 and cnt.has("wolf_fang") and cnt.has("jerky") and cnt.has("stone_small") and not cnt.has("bat_wing"), "wolves drop pelts, fangs, dried meat and small stones")
	cnt.clear()
	for i in n:
		for e in Loot.roll("skeleton", 5, r):
			cnt[e[0]] = int(cnt.get(e[0], 0)) + 1
	check(cnt.has("old_bone") and cnt.has("skull_shard") and cnt.has("stone_medium") and not cnt.has("stone_small"), "skeletons (level 5) drop bones, skull shards and MEDIUM stones")
	check(Items.stone_for(1) == "stone_small" and Items.stone_for(4) == "stone_small" and Items.stone_for(5) == "stone_medium" and Items.stone_for(8) == "stone_medium" and Items.stone_for(9) == "stone_large", "stone size follows the monster's level")
	var yeti: Array = Loot.roll("yeti", 10, r)
	var ids := []
	for e in yeti:
		ids.append(e[0])
	check("yeti_fur" in ids and "stone_large" in ids, "a yeti always leaves fur and a large stone (%s)" % str(ids))
	check(Loot.roll("dragon", 20, r).is_empty(), "a kind with no table drops nothing")
	for kind in ["bat", "goblin"]:
		cnt.clear()
		for i in n:
			for e in Loot.roll(kind, 4, r):
				cnt[e[0]] = int(cnt.get(e[0], 0)) + 1
		check(cnt.has("bat_wing" if kind == "bat" else "goblin_ear") and (kind == "bat" or (cnt.has("club_scrap") and cnt.has("rusty_blade"))), "%s drops its own materials" % kind)

# ---------- part 3: the game ----------

func game() -> void:
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	p.inv.clear()
	p.quick = ""
	check(p.loot != null and p.loot == loot and p.inv != null, "the game has a loot node and the player an inventory")
	check(bv != null and not bv.visible and not hud.bag_open, "the bag window starts closed")
	# --- a kill leaves pickups on the ground ---
	clear_monsters()
	at(0.0, 20.0)
	await wait(0.5)
	var base: Vector3 = p.global_position
	loot.clear()
	var ms: Array = []
	for i in 12:
		ms.append(spawn("slime", base + Vector3(6.0 + (i % 4) * 1.4, 0.0, -5.0 + (i / 4) * 1.4)))
	await wait(0.3)
	check(loot.pickups.size() == 0, "nothing is on the ground before a kill")
	for m in ms:
		kill(m)
	await wait(0.4)
	var n_drop: int = loot.pickups.size()
	check(n_drop >= 6, "twelve slimes leave pickups on the ground (%d)" % n_drop)
	var ok := true
	var allowed: Array = ["slime_jelly", "slime_core", "stone_small", "potion_hp"]
	var low := 0.0
	for pk in loot.pickups:
		ok = ok and (pk.id in allowed or Items.is_gear(str(pk.id)))
		var node: Node3D = pk.node
		var gy := World.height(node.global_position.x, node.global_position.z)
		low = maxf(low, absf(node.global_position.y - gy))
		ok = ok and node.scale.x > 0.0
	check(ok, "every pickup is from the slime table")
	check(low < 0.01, "pickups rest at terrain height (off by %.3f m)" % low)
	await shot("pickups_raw")
	# they share a few meshes and materials
	var meshes := {}
	var mats := {}
	for pk in loot.pickups:
		for c in (pk.node as Node3D).get_children():
			if c is MeshInstance3D:
				meshes[(c as MeshInstance3D).mesh] = true
				mats[(c as MeshInstance3D).material_override] = true
	check(meshes.size() <= 3 and mats.size() <= 6, "pickups share meshes (%d) and materials (%d)" % [meshes.size(), mats.size()])
	var lights := 0
	for pk in loot.pickups:
		lights += (pk.node as Node).find_children("*", "Light3D", true, false).size()
	check(lights == 0, "pickups use no lights")
	# --- walking over one collects it ---
	loot.clear()
	p.inv.clear()
	var spot := base + Vector3(-9.0, 0.0, -14.0)
	var target: Dictionary = loot.spawn("wolf_fang", 2, spot)
	await wait(0.7)
	at(spot.x + 3.0, spot.z)
	await wait(0.7)
	check(loot.pickups.has(target) and p.inv.count("wolf_fang") == 0, "a pickup three metres away is not collected")
	at(spot.x, spot.z)
	await wait(0.6)
	check(p.inv.count("wolf_fang") == 2 and not loot.pickups.has(target), "walking over a pickup puts it in the bag (2 x wolf_fang)")
	# --- the interact key reaches a bit further ---
	var t2: Dictionary = loot.spawn("goblin_ear", 3, spot + Vector3(0, 0, 8.0))
	at(spot.x + 2.1, spot.z + 8.0)
	await wait(0.8)
	check(loot.pickups.has(t2), "two metres away it is still on the ground")
	await tap(Settings.keys["interact"])
	await wait(0.3)
	check(not loot.pickups.has(t2) and p.inv.count("goblin_ear") == 3, "the interact key collects a pickup within reach")
	# --- a full bag leaves it where it is ---
	loot.clear()
	p.inv.clear()
	p.inv.add("wolf_pelt", 20 * 99)
	p.sys_queue.clear()
	at(0.0, 30.0)
	await wait(0.4)
	var gp: Vector3 = p.global_position
	var full_pk: Dictionary = loot.spawn("bat_wing", 2, gp + Vector3(0.4, 0, 0))
	await wait(0.9)
	check(loot.pickups.has(full_pk) and full_pk.n == 2 and p.inv.count("bat_wing") == 0, "a full bag leaves the pickup on the ground")
	var said := false
	for t in p.sys_queue:
		said = said or str(t).contains("bag is full")
	for it in hud.feed_items:
		said = said or ((it[0] as Control).find_children("*", "Label", true, false).any(func(l): return (l as Label).text.contains("bag is full")))
	check(said, "and a message says the bag is full")
	p.inv.remove("wolf_pelt", 99)
	await wait(0.5)
	at(gp.x + 4.0, gp.z)
	await wait(0.3)
	at(gp.x + 0.4, gp.z)
	await wait(0.8)
	check(not loot.pickups.has(full_pk) and p.inv.count("bat_wing") == 2, "with room again, walking over it collects it")
	# a partly fitting stack
	p.inv.clear()
	p.inv.add("wolf_pelt", 19 * 99)
	p.inv.add("bat_wing", 98)
	var part: Dictionary = loot.spawn("bat_wing", 5, gp + Vector3(0.4, 0, 0.3))
	at(gp.x + 3.0, gp.z)
	await wait(0.2)
	at(gp.x + 0.4, gp.z + 0.3)
	await wait(0.8)
	check(p.inv.count("bat_wing") == 99 and loot.pickups.has(part) and part.n == 4, "when only part fits, the rest stays on the ground (%d left)" % int(part.n))
	loot.clear()
	# --- expiry and the cap ---
	p.inv.clear()
	at(0.0, 40.0)
	var e1: Dictionary = loot.spawn("goblin_ear", 1, p.global_position + Vector3(20, 0, 0))
	var e2: Dictionary = loot.spawn("goblin_ear", 1, p.global_position + Vector3(22, 0, 0))
	e1.age = Loot.LIFE - 0.5
	await wait(1.0)
	check(not loot.pickups.has(e1) and loot.pickups.has(e2), "a pickup disappears after %d s on the ground" % int(Loot.LIFE))
	for i in 70:
		loot.spawn("old_bone", 1, p.global_position + Vector3(20 + (i % 10) * 0.3, 0, (i / 10) * 0.3))
	check(loot.pickups.size() <= Loot.MAX_PICKUPS, "at most %d pickups at once (%d)" % [Loot.MAX_PICKUPS, loot.pickups.size()])
	loot.clear()
	await wait(0.3)
	# --- potions and food ---
	p.inv.clear()
	p.stats.full()
	p.inv.add("potion_hp", 3)
	p.inv.add("potion_mp", 2)
	p.inv.add("jerky", 2)
	var why: String = p.use_item("potion_hp")
	check(why != "" and p.inv.count("potion_hp") == 3, "a healing potion at full HP is refused and not used up (%s)" % why)
	why = p.use_item("potion_mp")
	check(why != "" and p.inv.count("potion_mp") == 2, "a mana potion at full MP is refused (%s)" % why)
	why = p.use_item("jerky")
	check(why != "" and p.inv.count("jerky") == 2, "food at full HP and stamina is refused (%s)" % why)
	p.stats.hp = 30.0
	var mx: float = p.stats.max_hp()
	why = p.use_item("potion_hp")
	check(why == "" and absf(p.stats.hp - (30.0 + round(mx * 0.4))) < 1.0 and p.inv.count("potion_hp") == 2, "a healing potion restores 40%% of max HP (30 -> %d of %d)" % [int(p.stats.hp), int(mx)])
	p.stats.hp = mx - 10.0
	p.use_item("potion_hp")
	check(p.stats.hp == mx and p.inv.count("potion_hp") == 1, "healing never goes over max HP")
	p.stats.mp = 1.0
	why = p.use_item("potion_mp")
	check(why == "" and absf(p.stats.mp - (1.0 + round(p.stats.max_mp() * 0.4))) < 1.0, "a mana potion restores 40%% of max MP (%d of %d)" % [int(p.stats.mp), int(p.stats.max_mp())])
	p.stats.hp = mx * 0.5
	p.stats.sp = 10.0
	why = p.use_item("jerky")
	check(why == "" and p.stats.hp > mx * 0.5 + 10.0 and p.stats.sp == 50.0, "dried meat restores some HP and 40 stamina (sp %d)" % int(p.stats.sp))
	p.stats.hp = mx
	p.stats.sp = 10.0
	why = p.use_item("jerky")
	check(why == "" and p.inv.count("jerky") == 0 and p.stats.hp == mx, "food is used when only stamina is low")
	check(p.use_item("jerky") != "", "using something you have none of is refused")
	# from the Item Box
	p.inv.box_add("potion_hp", 4)
	p.stats.hp = 10.0
	p.use_item("potion_hp", true)
	check(p.inv.box_count("potion_hp") == 3, "an item can be used straight from the Item Box")
	# --- the quick-use key ---
	p.inv.clear()
	p.inv.add("potion_hp", 2)
	p.quick = "potion_hp"
	p.stats.hp = 20.0
	await tap(Settings.keys["quick"])
	check(p.stats.hp > 20.0 and p.inv.count("potion_hp") == 1, "the quick-use key drinks the potion")
	p.stats.hp = mx
	await tap(Settings.keys["quick"])
	check(p.inv.count("potion_hp") == 1, "and does nothing at full HP")
	p.stats.hp = 5.0
	await tap(Settings.keys["quick"])
	check(p.inv.count_all("potion_hp") == 0 and p.quick == "", "using the last one empties the quick slot")
	p.stats.hp = mx
	# the first potion picked up is set on the quick key
	p.quick = ""
	var qp: Dictionary = loot.spawn("potion_mp", 1, p.global_position + Vector3(0.3, 0, 0))
	await wait(0.9)
	check(p.quick == "potion_mp", "the first usable item picked up goes on the quick-use key")
	# --- the window ---
	await _window()

func _window() -> void:
	p.inv.clear()
	p.quick = "potion_hp"
	p.stats.hp = p.stats.max_hp()
	for e in [["slime_jelly", 14], ["wolf_pelt", 3], ["wolf_fang", 2], ["goblin_ear", 11], ["potion_hp", 5], ["potion_mp", 2], ["stone_small", 6], ["stone_large", 1], ["jerky", 4], ["bat_wing", 9]]:
		p.inv.add(e[0], e[1])
	p.inv.slots[13] = {"id": "yeti_fur", "n": 2}
	p.inv.box_add("old_bone", 340)
	p.inv.box_add("skull_shard", 12)
	p.inv.box_add("slime_core", 3)
	p.inv.box_add("frost_core", 1)
	p.inv.box_add("stone_medium", 25)
	p.inv.box_add("slime_jelly", 120000)
	p.inv.box_add("club_scrap", 31)
	p.inv.box_add("rusty_blade", 8)
	p.inv.box_add("potion_hp", 40)
	await wait(0.3)
	# I opens
	check(not p.ui_lock, "the player is free before the window opens")
	var held_before := await _attack_started()
	check(held_before, "(control) the attack key starts an attack with the window closed")
	await wait(0.8)
	await tap(Settings.keys["bag"])
	await wait(0.3)
	check(hud.bag_open and bv.visible and p.ui_lock and hud.ui_open(), "I opens the window, freezes the player and counts as an open window")
	check(Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "the mouse is free while it is open")
	check(p.inv.box_seen, "the Item Box is marked as seen")
	var said := false
	for it in hud.feed_items:
		said = said or ((it[0] as Control).find_children("*", "Label", true, false).any(func(l): return (l as Label).text.contains("Item Box")))
	for t in p.sys_queue:
		said = said or str(t).contains("Item Box")
	check(said, "the system voice announces the Item Box the first time")
	var started := await _attack_started()
	check(not started, "no attack while the window is open")
	await click(Vector2(5, 5))
	check(p.atk_t < 0.0, "a click outside does not attack either")
	await shot("bag_partfull")
	# select, tooltip
	await mouse_move(slot_center(3))
	await wait(0.2)
	await shot("bag_tooltip")
	check(bv.hover.get("kind", "") == "slot" and int(bv.hover.idx) == 3, "hovering a slot finds it (%s)" % str(bv.hover.get("idx", "-")))
	await click(slot_center(4))
	var s: Dictionary = bv.selected()
	check(s.id == "potion_hp" and s.n == 5 and s.src == "bag", "clicking a slot selects it (%s)" % s.id)
	await wait(0.1)
	await shot("bag_selected")
	# use with the button
	p.stats.hp = 20.0
	await click(btn_center("b_use"))
	check(p.inv.count("potion_hp") == 4 and p.stats.hp > 20.0, "the Use button drinks the selected potion")
	p.stats.hp = p.stats.max_hp()
	await click(btn_center("b_use"))
	check(p.inv.count("potion_hp") == 4 and bv.msg.contains("full"), "and refuses at full HP (%s)" % bv.msg)
	# quick slot button
	await click(slot_center(5))
	await click(btn_center("b_quick"))
	check(p.quick == "potion_mp", "the Quick slot button puts the selected potion on the quick-use key")
	await click(btn_center("b_quick"))
	check(p.quick == "", "and pressing it again takes it off")
	p.quick = "potion_hp"
	# right-click uses
	p.stats.mp = 1.0
	await click(slot_center(5), MOUSE_BUTTON_RIGHT)
	check(p.inv.count("potion_mp") == 1 and p.stats.mp > 1.0, "right-click uses a potion")
	# sort
	await click(btn_center("sort"))
	check(p.inv.slots[0].id == "jerky" and p.inv.used() == 11 and p.inv.slots[11] == null, "the Sort button sorts the bag (%s first)" % p.inv.slots[0].id)
	# drag within the bag
	var from_id: String = p.inv.slots[0].id
	await drag_to(slot_center(0), slot_center(15))
	check(p.inv.slots[15] != null and p.inv.slots[15].id == from_id and p.inv.slots[0] == null, "dragging a stack onto a slot moves it there")
	# split
	await click(slot_center(15))
	var cnt: int = bv.selected().n
	await click(btn_center("b_split"))
	check(p.inv.count(from_id) == cnt and bv.selected().n == cnt - cnt / 2, "the Split button splits half off (%d -> %d)" % [cnt, bv.selected().n])
	p.inv.sort()
	# drag bag -> Item Box
	var jelly_slot := -1
	for i in 20:
		if p.inv.slots[i] != null and p.inv.slots[i].id == "slime_jelly":
			jelly_slot = i
	var box_before: int = p.inv.box_count("slime_jelly")
	var in_bag: int = p.inv.count("slime_jelly")
	await drag_to(slot_center(jelly_slot), (bv.L.grid as Rect2).get_center())
	check(p.inv.count("slime_jelly") == 0 and p.inv.box_count("slime_jelly") == box_before + in_bag, "dragging a stack onto the Item Box stores it (%d jelly)" % in_bag)
	await wait(0.1)
	# box -> bag by drag
	await mouse_move((bv.L.grid as Rect2).get_center())
	await wait(0.2)
	var fur_pos := box_center("skull_shard")
	check(fur_pos.x > 0, "the Item Box lists skull shards")
	var free_slot: int = p.inv.first_empty()
	await drag_to(fur_pos, slot_center(free_slot))
	check(p.inv.count("skull_shard") == 12 and p.inv.box_count("skull_shard") == 0, "dragging an Item Box entry onto an empty slot takes it there")
	# double-click and shift-click
	await click(slot_center(free_slot), MOUSE_BUTTON_LEFT, true)
	check(p.inv.count("skull_shard") == 0 and p.inv.box_count("skull_shard") == 12, "double-click sends a stack to the Item Box")
	var cb := box_center("slime_core")
	await click(cb, MOUSE_BUTTON_LEFT, false, true)
	check(p.inv.count("slime_core") == 3 and p.inv.box_count("slime_core") == 0, "shift-click takes an Item Box entry into the bag")
	# take a big entry: one stack at a time
	var jb := box_center("slime_jelly")
	await click(jb, MOUSE_BUTTON_LEFT, true)
	check(p.inv.count("slime_jelly") == 99 and p.inv.box_count("slime_jelly") == box_before + in_bag - 99, "taking a huge entry brings one stack (99)")
	# search and filter, scrolling
	check(bv.list.size() >= 8, "the Item Box lists %d kinds" % bv.list.size())
	bv.search.text = "bone"
	bv.search.text_changed.emit("bone")
	await wait(0.2)
	check(bv.list == ["old_bone"], "searching 'bone' leaves one entry (%s)" % str(bv.list))
	await shot("itembox_search")
	bv.search.text = ""
	bv.search.text_changed.emit("")
	await click(btn_center("chip2"))
	await wait(0.2)
	check(bv.filter == 2 and bv.list.all(func(i): return Items.kind(i) == "consumable") and bv.list.size() >= 1, "the Usable filter shows potions and food only (%s)" % str(bv.list))
	await click(btn_center("chip0"))
	# many entries: scroll
	await wait(0.2)
	check(bv.max_scroll() == 0.0, "with a short list there is nothing to scroll")
	# Store all
	var in_bag_all: int = 0
	for sl in p.inv.slots:
		if sl != null:
			in_bag_all += int(sl.n)
	await click(btn_center("storeall"))
	check(p.inv.used() == 0 and in_bag_all > 0, "Store all empties the bag into the Item Box (%d items)" % in_bag_all)
	await wait(0.2)
	await shot("itembox_full")
	# discard asks first
	await click(box_center("rusty_blade"))
	await click(btn_center("b_discard"))
	check(not bv.confirm.is_empty() and bv.confirm.id == "rusty_blade", "Discard asks before throwing a stack away")
	await wait(0.2)
	await shot("bag_discard")
	await tap(KEY_ESCAPE)
	check(bv.confirm.is_empty() and hud.bag_open and p.inv.box_count("rusty_blade") == 8, "Esc answers 'no': the item stays and the window stays open")
	await click(btn_center("b_discard"))
	var yes := (bv.L.c_yes as Rect2).get_center()
	await click(yes)
	check(p.inv.box_count("rusty_blade") == 0 and bv.confirm.is_empty(), "'Discard' throws it away")
	# dragging out of the window asks too
	p.inv.add("goblin_ear", 4)
	await drag_to(slot_center(0), Vector2(8, 8))
	check(not bv.confirm.is_empty() and p.inv.count("goblin_ear") == 4, "dragging a stack out of the window asks before discarding")
	await click((bv.L.c_no as Rect2).get_center())
	check(p.inv.count("goblin_ear") == 4 and bv.confirm.is_empty(), "'Keep it' keeps it")
	# the window closes: Esc, then I
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(not hud.bag_open and not bv.visible and not p.ui_lock, "Esc closes the window")
	check(main.menu.current == "", "and does not open the pause menu (%s)" % main.menu.current)
	await tap(Settings.keys["bag"])
	check(hud.bag_open, "I opens it again")
	await tap(Settings.keys["bag"])
	check(not hud.bag_open and not p.ui_lock, "and I closes it")
	# the HUD button
	var bag_btn := Vector2.ZERO
	for h in hud.hits:
		if h.kind == "menu" and h.id == "bag":
			bag_btn = h.c
	await click(bag_btn)
	await wait(0.2)
	check(hud.bag_open, "the Bag button on the HUD opens the window")
	await click((bv.L.close as Rect2).get_center())
	await wait(0.2)
	check(not hud.bag_open, "the close button closes it")
	# the map and the bag do not open together
	await tap(Settings.keys["map"])
	await tap(Settings.keys["bag"])
	check(hud.map_open and not hud.bag_open, "I does nothing while the map is open")
	await tap(Settings.keys["map"])
	await tap(Settings.keys["bag"])
	await tap(Settings.keys["map"])
	check(hud.bag_open and not hud.map_open, "and M does nothing while the bag is open")
	await tap(Settings.keys["bag"])
	# typing "i" in the search box does not close the window
	await tap(Settings.keys["bag"])
	await click((bv.L.search as Rect2).get_center())
	check(bv.typing(), "clicking the search box focuses it")
	await tap(Settings.keys["bag"])
	check(hud.bag_open, "typing the bag key into the search box does not close the window")
	await tap(KEY_ESCAPE)
	check(not hud.bag_open, "Esc closes it even while typing")
	# HUD with the quick slot
	p.inv.clear()
	p.inv.add("potion_hp", 7)
	p.inv.box_add("potion_hp", 5)
	p.quick = "potion_hp"
	p.stats.hp = p.stats.max_hp() * 0.6
	await wait(0.4)
	var qh := {}
	for h in hud.hits:
		if h.kind == "quick":
			qh = h
	check(not qh.is_empty() and qh.n == 12, "the HUD shows the quick slot with bag and Item Box counted together (%s)" % str(qh.get("n", "-")))
	await shot("hud_quick")

func _attack_started() -> bool:
	key(Settings.keys["attack"], true)
	await wait(0.12)
	var started: bool = p.atk_t >= 0.0
	key(Settings.keys["attack"], false)
	await wait(0.3)
	return started

# ---------- part 4: saves and settings ----------

func saves() -> void:
	p.inv.clear()
	p.inv.add("potion_hp", 8)
	p.inv.add("wolf_pelt", 130)
	p.inv.box_add("yeti_fur", 777)
	p.inv.box_seen = true
	p.quick = "potion_hp"
	check(SaveGame.VERSION == 8, "the save version is 8")
	check(SaveGame.save(p), "saving works")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	check(int(d.version) == 8 and d.has("bag") and d.quick == "potion_hp", "the file has the bag and the quick slot")
	p.inv.clear()
	p.quick = ""
	check(SaveGame.load_into(p), "loading works")
	check(p.inv.count("potion_hp") == 8 and p.inv.count("wolf_pelt") == 130 and p.inv.box_count("yeti_fur") == 777 and p.quick == "potion_hp" and p.inv.box_seen, "the bag, the Item Box and the quick slot come back")
	# old saves
	for ver in [4, 5]:
		var old := d.duplicate()
		old.erase("bag")
		old.erase("quick")
		old.version = ver
		var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify(old))
		f.close()
		p.inv.add("jerky", 3)
		p.quick = "jerky"
		check(SaveGame.load_into(p) and p.inv.used() == 0 and p.inv.box.is_empty() and p.quick == "", "a version %d save loads with an empty bag" % ver)
	# unknown ids
	var odd := d.duplicate()
	odd.bag = {"slots": [["potion_hp", 2], ["no_such_item", 4]], "box": {"no_such_item": 9, "wolf_fang": 3}, "seen": false}
	odd.quick = "no_such_item"
	var f2 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(odd))
	f2.close()
	check(SaveGame.load_into(p) and p.inv.count("potion_hp") == 2 and p.inv.used() == 1 and p.inv.box.size() == 1 and p.quick == "", "unknown item ids in a save are ignored")
	# dying keeps everything
	p.inv.clear()
	p.inv.add("potion_hp", 3)
	p.inv.box_add("wolf_fang", 5)
	p._die()
	await wait(4.0)
	check(p.inv.count("potion_hp") == 3 and p.inv.box_count("wolf_fang") == 5 and p.dead_t < 0.0, "dying and waking up in town keeps every item")
	# a clean save for later tests: remove the test file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))

func settings_checks() -> void:
	Settings.defaults()
	check(Settings.keys["bag"] == KEY_I and Settings.keys["quick"] == KEY_H, "the defaults: I is the bag, H the quick-use item")
	var clash_n := 0
	var seen := {}
	for a in Settings.keys:
		if seen.has(Settings.keys[a]):
			clash_n += 1
		seen[Settings.keys[a]] = a
	check(clash_n == 0, "no two actions share a default key")
	var labels := []
	for a in Settings.ACTIONS:
		labels.append(a[0])
	check("bag" in labels and "quick" in labels, "both are in the rebindable actions")
	# an old settings file: no entries for them, and other actions sit on I and H
	var cf := ConfigFile.new()
	for a in Settings.ACTIONS:
		if a[0] != "bag" and a[0] != "quick":
			cf.set_value("keys", a[0], a[2])
	cf.set_value("keys", "dodge", KEY_I)
	cf.set_value("keys", "lockon", KEY_H)
	cf.save("user://test/old_settings.cfg")
	var real_path := Settings.PATH
	Settings.PATH = "user://test/old_settings.cfg"
	Settings.load_file()
	Settings.PATH = real_path
	check(Settings.keys["dodge"] == KEY_I and Settings.keys["lockon"] == KEY_H, "the player's own bindings on I and H are kept")
	check(Settings.keys["bag"] != KEY_I and Settings.keys["quick"] != KEY_H and Settings.clash("bag", Settings.keys["bag"]) == "" and Settings.clash("quick", Settings.keys["quick"]) == "",
		"an old settings file with I and H taken moves the new actions to free keys (%s, %s)" % [OS.get_keycode_string(Settings.keys["bag"]), OS.get_keycode_string(Settings.keys["quick"])])
	# an old file with I and H free: they take them
	var cf2 := ConfigFile.new()
	for a in Settings.ACTIONS:
		if a[0] != "bag" and a[0] != "quick":
			cf2.set_value("keys", a[0], a[2])
	cf2.save("user://test/old_settings.cfg")
	Settings.PATH = "user://test/old_settings.cfg"
	Settings.load_file()
	Settings.PATH = real_path
	check(Settings.keys["bag"] == KEY_I and Settings.keys["quick"] == KEY_H, "an old settings file with I and H free: the new actions take them")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test/old_settings.cfg"))
	Settings.defaults()
	Settings.apply_keys()
	# the key is a real input action
	check(InputMap.has_action("bag") and InputMap.has_action("quick"), "bag and quick are input actions")

# ---------- screenshots and performance ----------

func fight_shots() -> void:
	clear_monsters()
	loot.clear()
	hud.hint_t = 0.0
	at(56.0, 132.0, PI)                                       # the slime meadow, facing south into it
	await wait(1.0)
	var base: Vector3 = p.global_position
	var fwd := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var side := Vector3(cos(p.yaw), 0, -sin(p.yaw))
	var kinds := ["slime", "wolf", "goblin", "skeleton", "bat", "slime", "goblin", "wolf", "slime", "goblin", "skeleton", "wolf"]
	for i in kinds.size():
		var a := TAU * float(i) / kinds.size() + 0.3
		var m := spawn(kinds[i], base + Vector3(cos(a), 0, sin(a)) * (3.2 + (i % 3) * 0.9))
		await wait(0.05)
		kill(m)
	var yeti := spawn("yeti", base + fwd * 6.0 + side * 1.5)
	kill(yeti)
	await wait(1.5)
	p.cur_pos = p.global_position
	await shot("pickups_grass")
	print("pickups on the ground: %d" % loot.pickups.size())

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	loot = main.get_node_or_null("Loot")
	for c in main.get_children():
		if c.get_script() == Loot:
			loot = c
	bv = hud.bagview
	logic()
	tables()
	await game()
	await saves()
	settings_checks()
	# the window at 800x600
	DisplayServer.window_set_size(Vector2i(800, 600))
	await wait(1.0)
	p.inv.clear()
	for e in [["slime_jelly", 14], ["wolf_pelt", 3], ["wolf_fang", 2], ["goblin_ear", 11], ["potion_hp", 5], ["potion_mp", 2], ["stone_small", 6], ["stone_large", 1], ["jerky", 4], ["bat_wing", 9], ["yeti_fur", 2], ["old_bone", 30]]:
		p.inv.add(e[0], e[1])
	for id in Items.DB:
		p.inv.box_add(id, 3 + (id.hash() % 300))
	p.inv.box_add("slime_jelly", 54321)
	p.quick = "potion_hp"
	await tap(Settings.keys["bag"])
	await click(slot_center(4))
	await mouse_move(box_center("wolf_fang"))
	await wait(0.3)
	await shot("window_800")
	var vsz := root.get_visible_rect().size
	check(bv.win.position.x >= 0.0 and bv.win.position.y >= 0.0 and bv.win.end.x <= vsz.x and bv.win.end.y <= vsz.y, "the window fits an 800x600 screen (%s in %s)" % [str(bv.win), str(vsz)])
	var cut := false
	for h in bv.hits:
		cut = cut or not Rect2(Vector2.ZERO, vsz).encloses(h.r)
	check(not cut, "every button and slot is on screen at 800x600")
	await tap(Settings.keys["bag"])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(1.0)
	# the window with the bag empty and the Item Box full
	p.inv.add("potion_hp", 3)
	p.inv.add("wolf_pelt", 12)
	await tap(Settings.keys["bag"])
	await wait(0.3)
	await shot("window_1280_full")
	await tap(Settings.keys["bag"])
	await fight_shots()
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
