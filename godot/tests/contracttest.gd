extends SceneTree
# Needs a window
# Windowed: the live guild board (M4.5a). Part 1 is data: contracts.gd generate is deterministic per seed, ids are unique, 200 seeds x 4 ranks give no invalid def
# (objective kinds, items, NPC keys, ranks, rewards inside their bands, sites clear of the wall, camps, den and cave and on open, walkable ground), the named
# monsters' stats, a recipe survives JSON. Part 2 is the game: refresh keeps taken contracts and replaces the rest; the inn's rest, 20 minutes of play and a first
# look at the board each refresh it; half points below your rank; save and load rebuild identical contracts with their progress; an old save gets a board;
# a bounty's monster stands at its site while the contract is taken (and only then, once); and the whole way up: rank E with 120 points takes and finishes
# generated contracts (a hunt, a gathering, a delivery, a bounty) until 400 points, the D exam's Ashen Alpha, rank D, the class trial's yeti and the class upgrade.
# Run: godot --path godot -s res://tests/contracttest.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Items := preload("res://scripts/items.gd")
const Monster := preload("res://scripts/monster.gd")
const Stats := preload("res://scripts/stats.gd")
const World := preload("res://scripts/world.gd")
const Shops := preload("res://scripts/shops.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Classes := preload("res://scripts/classes.gd")
var out := "user://contract"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var g
var I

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
	await create_timer(t, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await process_frame
	await process_frame
	key(k, false)
	await wait(0.15)

func click_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	Input.parse_input_event(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		Input.parse_input_event(e)
		await process_frame

func find_button(parent: Node, text: String) -> Button:
	for b in parent.find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
			return b
	return null

func click_in(parent: Node, text: String) -> void:
	await wait(0.15)
	var b := find_button(parent, text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return
	await click_at(b.get_global_rect().get_center())
	await wait(0.3)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	await wait(0.4)

func gh(v: Vector2) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y), v.y)

func labels_of(n: Node) -> String:
	var t := ""
	for l in n.find_children("*", "Label", true, false):
		t += (l as Label).text + "\n"
	return t

func feed_texts() -> String:
	var t := ""
	for it in hud.feed_items:
		t += ((it[0] as Control).get_child(0) as Label).text + "\n"
	return t

func enter(id: String) -> void:
	var b: Dictionary = {}
	for x in I.buildings:
		if x.id == id:
			b = x
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await wait(1.0)
	check(I.inside == id, "entered %s" % id)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await wait(1.0)
	check(I.inside == "", "left the building")

# ---------- part 1: the data ----------

var bad := 0
func bad_if(cond: bool, what: String) -> void:
	if cond:
		bad += 1
		if bad <= 6:
			print("      invalid: " + what)

func wall_gap(pt: Vector2) -> float:
	var best := 1e9
	var w: Array = World.WALL
	for i in w.size():
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(pt, w[i], w[(i + 1) % w.size()])
		best = minf(best, c.distance_to(pt))
	return best

# a site is open ground, clear of the town wall, the camps, the den and the cave, steady and dry
func site_problem(pt: Vector2) -> String:
	if World.in_town(pt.x, pt.y) or wall_gap(pt) < Contracts.CAMP_GAP:
		return "within %d m of the wall" % int(Contracts.CAMP_GAP)
	for c in World.CAMPS:
		if pt.distance_to(c[1]) < Contracts.CAMP_GAP:
			return "near the %s camp" % str(c[0])
	if pt.distance_to(World.DEN) < Contracts.CAMP_GAP or pt.distance_to(World.CAVE) < Contracts.CAMP_GAP:
		return "near the den or the cave"
	if World.height(pt.x, pt.y) < 1.0:
		return "low ground, water (%.1f)" % World.height(pt.x, pt.y)
	var i := int((pt.x - World.X0) / World.CELL)
	var j := int((pt.y - World.Z0) / World.CELL)
	if World.shore[j * World.N + i] > 0.2:
		return "on the shore"
	for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		if absf(World.height(pt.x + d.x, pt.y + d.y) - World.height(pt.x, pt.y)) > 1.5:
			return "steep"
	return ""

# the cells walkable from the south gate (dry ground, no step over 1.8 m between neighbours)
func walkable() -> PackedByteArray:
	var n: int = World.N
	var seen := PackedByteArray()
	seen.resize(n * n)
	var start: int = int((60.0 - World.Z0) / World.CELL) * n + int((0.0 - World.X0) / World.CELL)
	var stack: Array = [start]
	seen[start] = 1
	while not stack.is_empty():
		var c: int = stack.pop_back()
		var ci := c % n
		var cj := c / n
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var ni: int = ci + d[0]
			var nj: int = cj + d[1]
			if ni < 0 or nj < 0 or ni >= n or nj >= n:
				continue
			var nc: int = nj * n + ni
			if seen[nc] == 1 or World.grid[nc] < World.SEA_Y + 0.1 or absf(World.grid[nc] - World.grid[c]) > 1.8:
				continue
			seen[nc] = 1
			stack.append(nc)
	return seen

func reachable(seen: PackedByteArray, pt: Vector2) -> bool:
	return seen[int((pt.y - World.Z0) / World.CELL) * World.N + int((pt.x - World.X0) / World.CELL)] == 1

func without_recipe(d: Dictionary) -> Dictionary:
	var c := d.duplicate(true)
	c.erase("recipe")
	return c

func part_data() -> void:
	World.ensure()
	var ctx := {"serial": 10, "cave_open": true, "busy": []}
	var a1: Array = Contracts.generate(42, "E", ctx)
	var a2: Array = Contracts.generate(42, "E", ctx)
	check(str(a1) == str(a2) and a1.size() >= 8, "generate: the same seed and context give the same set (%d entries)" % a1.size())
	check(str(Contracts.generate(43, "E", ctx)) != str(a1), "...another seed gives another set")
	check(str(a1[0].recipe.id) == "c_10", "ids start at the serial (c_10)")
	# the named monsters
	var named := {"greyfang": "wolf", "king_wobble": "slime", "skrag": "goblin", "old_rattlebones": "skeleton"}
	for k in named:
		var s: Dictionary = Monster.KINDS[k]
		var b: Dictionary = Monster.KINDS[named[k]]
		var hs := Stats.new(int(s.lv), s.st)
		hs.gear_hp = float(s.get("hp_extra", 0.0))
		hs.full()
		var hb := Stats.new(int(b.lv), b.st)
		var ratio: float = hs.max_hp() / hb.max_hp()
		var size: float = float(s.h) / float(b.h)
		check(int(s.lv) - int(b.lv) >= 4 and int(s.lv) - int(b.lv) <= 6 and ratio >= 3.0 and ratio <= 4.0 and size >= 1.3 and size <= 1.6 and bool(s.get("big", false)) and str(s.name) != "" and int(s.xp) > int(b.xp) and int(s.money) > int(b.money),
			"%s: lv %d (+%d), %.1fx the HP, %.2fx the size, big, named, more XP and money" % [s.name, int(s.lv), int(s.lv) - int(b.lv), ratio, size])
	var al: Dictionary = Monster.KINDS.ashen_alpha
	var wb: Dictionary = Monster.KINDS.wolf
	check(int(al.lv) == 14 and float(al.h) / float(wb.h) >= 1.9 and bool(al.big) and str(al.name) == "The Ashen Alpha" and str(al.rank) == "D", "The Ashen Alpha: lv 14, 2x a wolf, big, named, rank D")
	# 200 seeds at four ranks, with the cave shut and open
	var seen := walkable()
	var sites_ok := 0
	for i in Contracts.SITES.size():
		var pr := site_problem(Contracts.SITES[i].at)
		check(pr == "" and reachable(seen, Contracts.SITES[i].at), "site %d '%s': open ground, 35 m clear, reachable on foot (%s)" % [i, Contracts.SITES[i].name, pr if pr != "" else "ok"])
		sites_ok += 1 if pr == "" else 0
	var lp := site_problem(Contracts.LAIR)
	check(lp == "" and reachable(seen, Contracts.LAIR) and Contracts.LAIR.distance_to(World.DEN) > 35.0, "the exam lair: open ground, clear, reachable (%s)" % (lp if lp != "" else "ok"))
	var rank_pts := {}
	var sets := 0
	var kinds_seen := {}
	var rat_when_shut := 0
	var rat_when_open := 0
	var dup := 0
	var serial := 0
	var all_ids := {}
	bad = 0
	for rank in ["F", "E", "D", "C"]:
		var base := mini(Contracts.rank_n(rank), Contracts.TOP)
		for sd in 200:
			for cave in [false, true]:
				var c := {"serial": serial, "cave_open": cave, "busy": []}
				var gset: Array = Contracts.generate(sd * 7 + 1, rank, c)
				sets += 1
				serial += gset.size()
				var take: Array = gset.filter(func(d): return not bool(d.get("world", false)))
				var world: Array = gset.filter(func(d): return bool(d.get("world", false)))
				bad_if(take.size() < Contracts.TAKE_MIN or take.size() > Contracts.TAKE_MAX, "takeable count %d" % take.size())
				bad_if(world.size() < Contracts.WORLD_MIN or world.size() > Contracts.WORLD_MAX, "world count %d" % world.size())
				var keys := {}
				var types := {}
				for d in gset:
					var rid := str(d.recipe.id)
					bad_if(all_ids.has(rid), "duplicate id " + rid)
					all_ids[rid] = true
					bad_if(str(d.title) == "" or str(d.desc) == "" or str(d.giver) == "" or Contracts.rank_n(str(d.rank)) < 0 or (d.objectives as Array).is_empty(), "empty fields in " + rid)
					# a recipe through JSON gives the same def
					var rt = JSON.parse_string(JSON.stringify(d.recipe))
					bad_if(str(without_recipe(Contracts.build(rt))) != str(without_recipe(d)), "recipe round trip " + rid)
					if bool(d.get("world", false)):
						bad_if(not str(rid).begins_with("w_") or str(d.state) not in ["others", "locked"] or str(d.why) == "", "world entry " + rid)
						bad_if(str(d.state) == "others" and not str(d.why).begins_with("Taken by "), "party text " + rid)
						bad_if(str(d.state) == "locked" and Contracts.rank_n(str(d.rank)) < 3, "high rank " + rid)
						bad_if(str(d.state) == "others" and Contracts.rank_n(str(d.rank)) > 2, "others' rank " + rid)
						continue
					bad_if(not rid.begins_with("c_"), "takeable id " + rid)
					var rn := Contracts.rank_n(str(d.rank))
					bad_if(rn < maxi(base - 1, 0) or rn > mini(base + 1, Contracts.TOP), "rank %s for a rank %s player" % [d.rank, rank])
					var k := Contracts.key_of(d.recipe)
					bad_if(keys.has(k), "same job twice " + k)
					keys[k] = true
					types[str(d.recipe.t)] = true
					var band: Dictionary = Contracts.BANDS[("bounty_" + str(d.rank)) if bool(d.get("bounty", false)) or d.has("wanted") else str(d.rank)]
					var rw: Dictionary = d.reward
					bad_if(int(rw.gold) < band.gold[0] or int(rw.gold) > band.gold[1] or int(rw.xp) < band.xp[0] or int(rw.xp) > band.xp[1] or int(rw.points) < band.points[0] or int(rw.points) > band.points[1], "reward outside its band " + rid)
					bad_if(not (d.mark is Vector2) or (d.mark as Vector2) == Vector2.ZERO, "no mark " + rid)
					for o in d.objectives:
						match str(o.type):
							"clue", "escort":
								pass                                       # (part_m45b_data checks these)
							"kill":
								if d.has("wanted") or d.has("culprit"):
									continue
								bad_if(not Monster.KINDS.has(str(o.kind)) or str(o.kind) in ["den_goblin", "goblin_chief", "goblin_scout", "bully"], "kill kind " + str(o.kind))
								bad_if(not World.CAMPS.any(func(cm): return str(cm[0]) == str(o.kind) or (cm.size() > 6 and (cm[6].mix as Array).has(str(o.kind)))) and not bool(d.get("bounty", false)), "no camp for " + str(o.kind))
								kinds_seen[str(o.kind)] = true
								if str(o.kind) == "rat":
									rat_when_open += 1 if cave else 0
									rat_when_shut += 0 if cave else 1
							"collect":
								bad_if(not Items.has(str(o.item)) or int(o.n) < 1, "collect item " + str(o.item))
								kinds_seen[str(o.item)] = true
								if str(o.item) == "rat_tail":
									rat_when_shut += 0 if cave else 1
							"deliver":
								bad_if(not Items.has(str(o.item)) or not Shops.sells("aldwick_goods", str(o.item)) or str(o.npc) != "farmer", "delivery " + str(o.item))
								bad_if(int(rw.gold) <= int(o.n) * Items.value(str(o.item)), "a delivery that costs more than it pays " + rid)
							_:
								bad_if(true, "objective type " + str(o.type))
					if bool(d.get("bounty", false)):
						var sp: Dictionary = d.spawn
						bad_if(not Monster.KINDS.has(str(sp.kind)) or str(Monster.KINDS[sp.kind].rank) != str(d.rank) or site_problem(sp.at) != "" or (sp.at as Vector2) != (d.mark as Vector2), "bounty site " + rid)
					if rank == "E":
						var pts := int(rw.points)
						if rn < 1:
							pts = maxi(pts / 2, 1)
						rank_pts["sum"] = int(rank_pts.get("sum", 0)) + pts
						rank_pts["n"] = int(rank_pts.get("n", 0)) + 1
				bad_if(take.size() >= 5 and types.size() < 3, "too few kinds in a set (%d)" % types.size())
				dup += 0
	check(bad == 0, "%d sets (200 seeds x 4 ranks x cave shut and open): no invalid def (%d problems)" % [sets, bad])
	check(rat_when_shut == 0 and rat_when_open > 0, "rats only while the cave is open (shut: %d, open: %d)" % [rat_when_shut, rat_when_open])
	for k in ["slime", "wolf", "goblin", "skeleton", "bat", "yeti", "greyfang", "king_wobble", "skrag", "old_rattlebones", "healing_herb", "slime_jelly", "wolf_pelt", "goblin_ear", "bat_wing", "old_bone", "rat_tail",
			"boar", "goblin_archer", "hobgoblin", "orc", "hill_giant", "boar_hide", "orc_tusk"]:
		check(kinds_seen.has(k), "the generator uses %s" % k)
	new_land_jobs()
	var avg := float(rank_pts.sum) / float(rank_pts.n)
	var need := 280.0 / avg
	check(need >= 9.0 and need <= 15.0, "pace: from rank E with 120 points, 400 takes about %.1f contracts (%.1f points each, half below rank)" % [need, avg])
	# a taken bounty is not drawn again; the serial chains
	var busy_ctx := {"serial": 0, "cave_open": true, "busy": ["bounty:greyfang", "bounty:king_wobble", "bounty:skrag", "bounty:old_rattlebones"]}
	var repeats := 0
	for sd in 100:
		for d in Contracts.generate(sd, "E", busy_ctx):
			if bool(d.get("bounty", false)):
				repeats += 1
	check(repeats == 0, "bounties already taken are not offered again (all four busy: %d)" % repeats)
	# invalid recipes build to nothing
	check(Contracts.build(null).is_empty() and Contracts.build({"t": "hunt", "id": "c_1", "rank": "F", "kind": "dragon", "n": 3}).is_empty() and Contracts.build({"t": "bounty", "id": "c_2", "rank": "E", "mon": "greyfang", "site": 99}).is_empty() and Contracts.build({"t": "nope", "id": "c_3", "rank": "E"}).is_empty() and Contracts.build({"t": "hunt", "id": "c_4", "rank": "X"}).is_empty(), "build: unknown or damaged recipes give nothing")
	# the exam
	var ex: Dictionary = Quests.def("exam_d")
	check(ex.title == "D-rank Exam: The Ashen Alpha" and ex.giver == "The guild" and ex.rank == "E" and ex.exam == "D" and ex.min_points == 400 and ex.prereq == "exam_e" and not ex.repeatable and ex.reward.rank_up == "D"
		and int(ex.reward.gold) == 300 and int(ex.reward.xp) == 400 and int(ex.reward.points) == 40, "exam_d: data (E, after exam_e, 400 points, 300 G, 400 XP, 40 points, rank D)")

# MX.2 stage B: the jobs for the new species, marked at the zone camps that hold them
func new_land_jobs() -> void:
	for e in [["hunt", "boar", "E", "boar", 3], ["hunt", "goblin_archer", "E", "goblin_archer", 2], ["hunt", "hobgoblin", "D", "hobgoblin", 2],
			["hunt", "orc", "D", "orc", 2], ["hunt", "hill_giant", "D", "hill_giant", 1], ["gather", "boar_hide", "E", "boar", 3], ["gather", "orc_tusk", "D", "orc", 2]]:
		var rec := {"t": e[0], "id": "c_900", "rank": e[2], "n": e[4], "seed": 1}
		rec["kind" if e[0] == "hunt" else "item"] = e[1]
		var bad_mark := 0
		var n := 0
		for sd in 30:
			rec.seed = sd
			var d: Dictionary = Contracts.build(rec)
			if d.is_empty():
				bad_mark += 1
				continue
			n = int(d.objectives[0].n)
			if not World.CAMPS.any(func(cm): return cm.size() > 6 and cm[1] == d.mark and (cm[6].mix as Array).has(e[3])):
				bad_mark += 1
		check(bad_mark == 0 and n >= 1 and (e[1] != "hill_giant" or n == 1), "%s %s (rank %s): builds, and its map mark is a zone camp with the %s (%d bad)" % [e[0], e[1], e[2], e[3], bad_mark])

# ---------- M4.5b: escorts, wanted bandits, investigations ----------

func tree_gap(pt: Vector2) -> float:
	var m := 999.0
	for t in main.level_node.map_trees:
		m = minf(m, pt.distance_to(t[0]) - float(t[1]) * 0.5)
	return m

# a clue spot: dry, steady, not under a tree, 10 m clear of the wall (its area's centre is held to the full site rule)
func spot_problem(pt: Vector2) -> String:
	if World.in_town(pt.x, pt.y) or wall_gap(pt) < 10.0:
		return "near the town"
	if World.height(pt.x, pt.y) < 1.0:
		return "low ground"
	var i := int((pt.x - World.X0) / World.CELL)
	var j := int((pt.y - World.Z0) / World.CELL)
	if World.shore[j * World.N + i] > 0.2:
		return "on the shore"
	for d in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
		if absf(World.height(pt.x + d.x, pt.y + d.y) - World.height(pt.x, pt.y)) > 1.2:
			return "steep"
	if tree_gap(pt) < 2.5:
		return "under a tree"
	return ""

func part_m45b_data() -> void:
	var seen := walkable()
	# the routes: a start 6 to 10 m outside a gate, on the road; a destination on open ground 80 to 170 m away
	for r in Contracts.ROUTES:
		var gate: Vector2 = World.GATE_S if (r.from as Vector2).y > 0.0 else World.GATE_N
		var dg := (r.from as Vector2).distance_to(gate)
		var pr := site_problem(r.to)
		var dd := (r.from as Vector2).distance_to(r.to)
		check(dg >= 6.0 and dg <= 10.0 and World.on_road(r.from.x, r.from.y) and not World.in_town(r.from.x, r.from.y), "route %s: the start is %.1f m outside the gate, on the road" % [r.id, dg])
		check(pr == "" and reachable(seen, r.to) and dd >= 80.0 and dd <= 170.0 and tree_gap(r.to) > 1.0, "route %s: the destination is open, reachable, %.0f m away (%s)" % [r.id, dd, pr if pr != "" else "ok"])
	for h in Contracts.HIDEOUTS:
		var pr := site_problem(h.at)
		var near := false
		for s in Contracts.SITES:
			near = near or (h.at as Vector2).distance_to(s.at) < 30.0
		check(pr == "" and reachable(seen, h.at) and not near and (h.at as Vector2).distance_to(Contracts.LAIR) > 35.0 and tree_gap(h.at) > 3.0, "hideout '%s': open ground, 35 m clear, reachable, apart from the bounty sites (%s)" % [h.name, pr if pr != "" else "ok"])
	for k in Contracts.AREAS:
		var a: Dictionary = Contracts.AREAS[k]
		var pr := site_problem(a.at)
		var spot_bad := 0
		var apart := true
		for i in a.spots.size():
			spot_bad += 1 if spot_problem(a.spots[i]) != "" or not reachable(seen, a.spots[i]) or (a.spots[i] as Vector2).distance_to(a.at) > 14.0 else 0
			for j in range(i + 1, a.spots.size()):
				apart = apart and (a.spots[i] as Vector2).distance_to(a.spots[j]) >= 4.0
		check(pr == "" and a.spots.size() >= 5 and a.spots.size() <= 6 and a.texts.size() == a.spots.size() and spot_bad == 0 and apart, "area '%s': centre clear (%s), %d spots on dry open ground, clear of trees, 4 m apart (%d bad)" % [a.name, pr if pr != "" else "ok", a.spots.size(), spot_bad])
	check(Contracts.AREAS.size() >= 3 and Contracts.AREAS.size() <= 5, "3 to 5 clue areas (%d)" % Contracts.AREAS.size())
	# the models and weapons
	var files_ok := true
	for c in Contracts.CLIENTS:
		files_ok = files_ok and ResourceLoader.exists("res://models/%s.glb" % c.model)
	for k in ["bandit", "red_jory", "hal_ferry", "cob_ferry"]:
		var s: Dictionary = Monster.KINDS[k]
		for f in s.get("folks", [s.folk]):
			files_ok = files_ok and ResourceLoader.exists("res://models/%s.glb" % f)
		for w in s.hand:
			files_ok = files_ok and ResourceLoader.exists("res://assets/weapons/%s.glb" % w)
		files_ok = files_ok and float(s.hunch) == 0.0 and s.has("rig")
	check(files_ok, "bandit, leaders and clients: their folk models and weapon files exist, upright, on the humanoid rig")
	var bs := Stats.new(int(Monster.KINDS.bandit.lv), Monster.KINDS.bandit.st)
	var lead_ok := true
	for k in ["red_jory", "hal_ferry", "cob_ferry"]:
		var s: Dictionary = Monster.KINDS[k]
		var ls := Stats.new(int(s.lv), s.st)
		ls.gear_hp = float(s.get("hp_extra", 0.0))
		ls.full()
		var ratio: float = ls.max_hp() / bs.max_hp()
		lead_ok = lead_ok and ratio >= 2.8 and ratio <= 3.5 and bool(s.get("yield_pays", false)) and bool(s.get("yield", false)) and str(s.name) != "" and int(s.lv) > int(Monster.KINDS.bandit.lv)
	check(lead_ok and int(Monster.KINDS.red_jory.lv) == 9 and int(Monster.KINDS.hal_ferry.lv) == 11 and int(Monster.KINDS.cob_ferry.lv) == 11 and int(Monster.KINDS.bandit.lv) == 6, "leaders: Red Jory lv 9, the Ferry brothers lv 11, about 3x a lv 6 bandit's HP, named, they yield and pay")
	for w in Contracts.WANTED:
		var wd: Dictionary = Contracts.WANTED[w]
		for lk in wd.leaders:
			lead_ok = lead_ok and Monster.KINDS.has(lk)
		lead_ok = lead_ok and (wd.leaders as Array).size() + int(wd.bandits) <= 5
	check(lead_ok, "wanted: every leader kind exists, a camp is at most 5 characters")
	# 200 seeds at ranks F, E, D: every new def is valid
	bad = 0
	var made := {"escort": 0, "wanted": 0, "investigate": 0}
	var serial := 5000
	for rank in ["F", "E", "D"]:
		for sd in 200:
			var gset: Array = Contracts.generate(sd * 11 + 3, rank, {"serial": serial, "cave_open": true, "busy": []})
			serial += gset.size()
			var escorts := 0
			for d in gset:
				if bool(d.get("world", false)):
					continue
				var t := str(d.recipe.t)
				if not made.has(t):
					continue
				made[t] += 1
				var rn := str(d.rank)
				match t:
					"escort":
						escorts += 1
						var o: Dictionary = d.objectives[0]
						var dist := (o.from as Vector2).distance_to(o.to)
						bad_if(d.objectives.size() != 1 or str(o.type) != "escort" or dist < 80.0 or dist > 170.0 or float(o.r) != 6.0, "escort route " + str(d.recipe.id))
						bad_if(int(o.hp) != {"F": 120, "E": 220, "D": 320}[rn] or (o.ambush as Array).size() != {"F": 0, "E": 1, "D": 2}[rn], "escort hp or ambushes " + str(d.recipe.id))
						for am in o.ambush:
							bad_if(not Monster.KINDS.has(str(am[1])) or float(am[0]) < 0.3 or float(am[0]) > 0.75 or (rn == "E" and str(am[1]) not in ["wolf", "goblin"]) or (rn == "D" and str(am[1]) != "bandit") or int(am[2]) < 2 or int(am[2]) > 3, "ambush data " + str(d.recipe.id))
						bad_if(not ResourceLoader.exists("res://models/%s.glb" % o.model) or str(o.name) == "" or d.mark != o.from, "escort client or mark " + str(d.recipe.id))
					"wanted":
						var w: Dictionary = d.wanted
						bad_if(not (rn in ["E", "D"]) or d.objectives.size() != 2 or site_problem(w.at) != "" or d.mark != w.at, "wanted hideout " + str(d.recipe.id))
						for lk in w.leaders:
							bad_if(not Monster.KINDS.has(str(lk)) or str(Monster.KINDS[lk].rank) != rn, "leader kind " + str(lk))
						bad_if(str(d.objectives[0].verb) != "Bring in" or int(d.objectives[0].n) != (w.leaders as Array).size() or int(d.objectives[1].n) != int(w.bandits) or str(d.objectives[1].kind) != "bandit", "wanted objectives " + str(d.recipe.id))
					"investigate":
						var o: Dictionary = d.objectives[0]
						var n: int = 4 if rn == "D" else 3
						bad_if(str(o.type) != "clue" or (o.spots as Array).size() != n or (o.texts as Array).size() != n or d.mark != Contracts.AREAS[d.recipe.area].at, "clue objective " + str(d.recipe.id))
						var uniq := {}
						for sp in o.spots:
							uniq[sp] = true
							bad_if(not (Contracts.AREAS[d.recipe.area].spots as Array).has(sp), "clue spot not of its area")
						bad_if(uniq.size() != n, "clue spots repeat")
						bad_if(d.has("culprit") != (d.objectives.size() == 2) or (d.has("culprit") and (str(d.objectives[1].type) != "kill" or int(d.objectives[1].n) != int(d.culprit.n) or int(d.culprit.n) < 2 or int(d.culprit.n) > 3 or rn != "D")), "culprit fight " + str(d.recipe.id))
			bad_if(escorts > 1, "two escorts in a set")
	check(bad == 0, "600 sets: every escort, wanted and investigation def valid (%d problems; %d escorts, %d wanted, %d investigations)" % [bad, made.escort, made.wanted, made.investigate])
	# every kind is takeable within 50 seeds at its ranks
	var spec := {"escort": ["F", "E", "D"], "wanted": ["E", "D"], "investigate": ["F", "E", "D"]}
	for t in spec:
		for rank in spec[t]:
			var hit := -1
			for sd in 50:
				var gset: Array = Contracts.generate(sd, rank, {"serial": 0, "cave_open": true, "busy": []})
				if gset.any(func(d): return not bool(d.get("world", false)) and str(d.recipe.t) == t and str(d.rank) == rank):
					hit = sd
					break
			check(hit >= 0, "a %s contract of rank %s is drawn within 50 seeds (seed %d)" % [t, rank, hit])
	# a culprit investigation exists at D, and one escort at a time
	var culprit_seen := false
	var two := 0
	for sd in 100:
		var gset: Array = Contracts.generate(sd, "D", {"serial": 0, "cave_open": true, "busy": []})
		for d in gset:
			culprit_seen = culprit_seen or d.has("culprit")
		var busy: Array = []
		for d in gset:
			if not bool(d.get("world", false)) and str(d.recipe.t) == "escort":
				busy.append(Contracts.key_of(d.recipe))
		if not busy.is_empty():
			for d in Contracts.generate(sd + 1000, "D", {"serial": 0, "cave_open": true, "busy": busy}):
				two += 1 if not bool(d.get("world", false)) and str(d.recipe.t) == "escort" else 0
	check(culprit_seen and two == 0, "a D investigation with a culprit fight exists; no second escort is offered while one is held (%d)" % two)
	# the keys
	var kr := {"t": "escort", "route": "lakeside", "rank": "E", "client": 0, "seed": 1}
	check(Contracts.key_of(kr) == "escort:lakeside" and Contracts.key_of({"t": "wanted", "mon": "red_jory"}) == "wanted:red_jory" and Contracts.key_of({"t": "investigate", "area": "stones"}) == "investigate:stones", "key_of: escort:<route>, wanted:<leader>, investigate:<area>")
	# build is deterministic, bad recipes give nothing
	var rc := {"t": "escort", "id": "c_1", "rank": "E", "route": "lakeside", "client": 2, "seed": 77}
	check(str(Contracts.build(rc)) == str(Contracts.build(rc)) and not Contracts.build(rc).is_empty(), "build: an escort recipe makes the same def every time")
	check(Contracts.build({"t": "escort", "id": "c_2", "rank": "F", "route": "lakeside", "client": 0, "seed": 1}).is_empty() and Contracts.build({"t": "escort", "id": "c_3", "rank": "E", "route": "nowhere", "client": 0, "seed": 1}).is_empty()
		and Contracts.build({"t": "wanted", "id": "c_4", "rank": "D", "mon": "red_jory", "site": 1, "seed": 1}).is_empty() and Contracts.build({"t": "wanted", "id": "c_5", "rank": "E", "mon": "red_jory", "site": 3, "seed": 1}).is_empty()
		and Contracts.build({"t": "investigate", "id": "c_6", "rank": "F", "area": "stones", "seed": 1}).is_empty(), "build: an escort on a rank its route lacks, an unknown route, a leader at the wrong rank or hideout, an area at a rank it lacks: nothing")
	# the world entries do not repeat a takeable title
	var dup_titles := 0
	for sd in 200:
		var titles := {}
		for d in Contracts.generate(sd, "E", {"serial": 0, "cave_open": true, "busy": []}):
			dup_titles += 1 if titles.has(str(d.title)) else 0
			titles[str(d.title)] = true
	check(dup_titles == 0, "no title twice in one set (the others' Red Jory and Ferry Brothers entries step aside): %d" % dup_titles)

# a taken investigation with spots read in a scattered order: the bits survive the real save and load, and JSON
func part_m45b_save() -> void:
	setup_player("D", 450)
	var id := ""
	for sd in 60:
		Quests.refresh(p, 7000 + sd)
		id = pick(func(d): return str(d.recipe.t) == "investigate" and str(d.rank) == "D")
		if id != "":
			break
	check(id != "", "a D investigation is on the board")
	if id == "":
		return
	take(id)
	var n: int = (Quests.objectives(id)[0].spots as Array).size()
	check(Quests.read_clue(p, id, 0, 2) and Quests.read_clue(p, id, 0, 0), "two spots read out of order")
	check(not Quests.read_clue(p, id, 0, 2), "a spot counts once")
	check(Quests.progress(p.quests, id, 0) == 2 and Quests.mask(p.quests, id, 0) == 5 and not Quests.ready(p.quests, id), "progress counts 2, the mask is 0b101 (%d), not ready" % Quests.mask(p.quests, id, 0))
	var defs0 := str(without_recipe(Quests.def(id)))
	check(SaveGame.save(p), "saved")
	p.quests = Quests.blank()
	check(SaveGame.load_into(p), "loaded")
	check(Quests.is_active(p.quests, id) and Quests.mask(p.quests, id, 0) == 5 and Quests.progress(p.quests, id, 0) == 2 and str(without_recipe(Quests.def(id))) == defs0, "after load: the same def, mask 5, progress 2 of %d" % n)
	p.quests = Quests.sanitize(JSON.parse_string(JSON.stringify(p.quests)))
	check(Quests.mask(p.quests, id, 0) == 5, "after a JSON round trip the mask is still 5")
	check(Quests.read_clue(p, id, 0, 1) and Quests.read_clue(p, id, 0, 3) and Quests.progress(p.quests, id, 0) == n, "the rest read: %d of %d" % [Quests.progress(p.quests, id, 0), n])
	check(Quests.ready(p.quests, id) == (Quests.objectives(id).size() == 1), "ready when the clues are all in and there is no culprit fight (%s)" % str(Quests.ready(p.quests, id)))
	var broken: Dictionary = JSON.parse_string(JSON.stringify(p.quests))
	broken.active[id].progress[0] = 99999
	check(Quests.mask(Quests.sanitize(broken), id, 0) == (1 << n) - 1, "a damaged mask is clamped to the spots (%d)" % Quests.mask(Quests.sanitize(broken), id, 0))

# ---------- helpers for part 2 ----------

func setup_player(rank: String, points: int) -> void:
	p.guild = {"name": "Aria", "rank": rank, "points": points}
	p.quests = Quests.blank()
	p.inv.clear()
	p.money = 1000
	p.sys_queue.clear()
	p.quest_rev += 1

func gen_ids(q: Dictionary) -> Array:
	return (q.contracts as Dictionary).keys()

func take(id: String) -> void:
	var why := Quests.accept(p, id)
	check(why == "", "accepted %s (%s)" % [id, why])

# the first listed generated contract (available or above) matching a test
func pick(f: Callable) -> String:
	for e in Quests.listing(p.quests, str(p.guild.rank), int(p.guild.points), Quests.player_ctx(p)):
		if str(e.state) in ["available", "above"] and str(e.id).begins_with("c_") and f.call(Quests.def(str(e.id))):
			return str(e.id)
	return ""

func is_hunt(d: Dictionary) -> bool:
	return str(d.recipe.t) == "hunt"

func is_gather(d: Dictionary) -> bool:
	return str(d.recipe.t) == "gather"

func is_delivery(d: Dictionary) -> bool:
	return str(d.recipe.t) == "delivery"

func is_bounty(d: Dictionary) -> bool:
	return str(d.recipe.t) == "bounty"

func mobs(kind: String) -> Array:
	var o := []
	for m in get_nodes_in_group("monsters"):
		if str(m.kind) == kind and m.alive():
			o.append(m)
	return o

func spawn_mob(kind: String) -> Node:
	var m: CharacterBody3D = Monster.new()
	main.add_child(m)
	m.setup(kind, gh(World.BASE) + Vector3(randf_range(-3.0, 3.0), 0.2, randf_range(-3.0, 3.0)), randi())
	m.player = p
	m.set_physics_process(false)
	return m

func kill_n(kind: String, n: int) -> void:
	for i in n:
		var ms := mobs(kind)
		var m: Node = ms[0] if not ms.is_empty() else spawn_mob(kind)
		m.set_physics_process(false)
		m.take_hit(m.stats.max_hp() + 50.0, false, p.global_position, "slash")
	await wait(0.2)

func freeze_all() -> void:
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)

# does what a contract asks (kills, bag), without turning it in
func do_job(id: String) -> void:
	var d := Quests.def(id)
	var o: Dictionary = d.objectives[0]
	match str(o.type):
		"kill":
			if is_bounty(d):
				var m = main.bounty_mobs.get(id)
				check(m != null and is_instance_valid(m), "%s: its monster stands in the field" % id)
				if m != null and is_instance_valid(m):
					m.set_physics_process(false)
					m.take_hit(m.stats.max_hp() + 50.0, false, p.global_position, "slash")
					await wait(0.3)
			else:
				await kill_n(str(o.kind), int(o.n))
		"collect":
			p.inv.add(str(o.item), int(o.n))
			p.quest_item(str(o.item), int(o.n))
		"deliver":
			p.inv.add(str(o.item), int(o.n))
			var line: String = p.quest_talk("farmer")
			check(line.contains("expect"), "the farmer takes the delivery (%s)" % line)
	check(Quests.ready(p.quests, id), "%s: ready (%s)" % [id, Quests.title(id)])

func expected_points(id: String) -> int:
	var pts := int(Quests.def(id).reward.points)
	if Quests.rank_n(str(Quests.def(id).rank)) < Quests.rank_n(str(p.guild.rank)):
		pts = maxi(pts / 2, 1)
	return pts

func hand_in() -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.5)

# ---------- part 2 ----------

func part_refresh() -> void:
	setup_player("E", 120)
	Quests.refresh(p, 101)
	var ids0 := gen_ids(p.quests)
	var world0: Array = (p.quests.world as Dictionary).keys()
	check(ids0.size() >= 4 and ids0.size() <= 6 and world0.size() >= 4 and world0.size() <= 6, "refresh: %d contracts and %d world entries" % [ids0.size(), world0.size()])
	check(Quests.has(str(ids0[0])) and Quests.has(str(world0[0])) and Quests.def(str(ids0[0])).title == Contracts.build(p.quests.contracts[ids0[0]]).title, "refresh: the registry finds them (has/def)")
	var keep := pick(func(d): return true)
	take(keep)
	var ser0: int = p.quests.serial
	Quests.refresh(p, 102)
	var ids1 := gen_ids(p.quests)
	check(ids1.has(keep) and Quests.is_active(p.quests, keep) and Quests.has(keep), "refresh: the contract you hold stays")
	var replaced := true
	for id in ids0:
		if id != keep and (ids1.has(id) or Quests.has(str(id))):
			replaced = false
	for id in world0:
		if (p.quests.world as Dictionary).has(id) or Quests.has(str(id)):
			replaced = false
	check(replaced and p.quests.serial > ser0, "refresh: the others are replaced (new ids; serial %d -> %d)" % [ser0, p.quests.serial])
	check(ids1.size() >= 5 and ids1.size() <= 7, "...a new set of 4 to 6 beside the one held (%d)" % ids1.size())
	# a finished one: gone from done at the next refresh
	var g2 := pick(func(d): return is_gather(d))
	if g2 == "":
		Quests.refresh(p, 103)
		g2 = pick(func(d): return is_gather(d))
	take(g2)
	await do_job(g2)
	check(bool(Quests.complete(p, g2).ok) and Quests.times_done(p.quests, g2) == 1, "a gathering contract handed in: done once")
	check(Quests.listing(p.quests, "E", 150, {"class_level": 1, "tier": 1}).all(func(e): return str(e.id) != g2), "...hidden from the board")
	Quests.refresh(p, 104)
	check(not Quests.has(g2) and not p.quests.done.has(g2) and not (p.quests.contracts as Dictionary).has(g2), "refresh: a finished contract leaves the registry and `done`")
	check(Quests.is_active(p.quests, keep) and Quests.has(keep), "...the held one is still there")
	# 20 minutes
	var before := gen_ids(p.quests)
	p.quests.refresh_t = Contracts.DAY_SECS - 0.1
	Quests.clock(p, 0.25)
	check(gen_ids(p.quests) != before and float(p.quests.refresh_t) == 0.0, "20 minutes of play: the board refreshes and the timer restarts")
	var before2 := gen_ids(p.quests)
	p.quests.refresh_t = Contracts.DAY_SECS - 0.3
	await wait(1.2)
	check(gen_ids(p.quests) != before2, "...by the player's own timer too (no per-frame work: it ticks four times a second)")
	check(feed_texts().contains("The guild board has new contracts."), "the feed: 'The guild board has new contracts.'")
	# unregistered: nothing
	var held: Dictionary = p.quests.contracts.duplicate()
	p.guild = {}
	Quests.refresh(p, 5)
	Quests.clock(p, Contracts.DAY_SECS + 1.0)
	check(p.quests.contracts == held, "unregistered: no refresh")
	p.guild = {"name": "Aria", "rank": "E", "points": 120}

func part_inn() -> void:
	setup_player("E", 120)
	Quests.refresh(p, 201)
	var before := gen_ids(p.quests)
	await enter("inn")
	var s = null
	for x in I.rooms.inn.people:
		if x.has_meta("rest"):
			s = x
	check(s != null, "the innkeeper is there")
	p.money = 100
	I._rest(s)
	await wait(2.6)
	check(gen_ids(p.quests) != before, "a rest at the inn refreshes the board")
	check(feed_texts().contains("The guild board has new contracts."), "...and says so")
	await leave()

func part_first_board() -> void:
	# an old save: quests with none of the new keys; the first look at the board makes the first set
	p.guild = {"name": "Aria", "rank": "F", "points": 0}
	p.quests = Quests.sanitize({"active": {"herbs": {"progress": [2], "track": true}}, "done": {}})
	check(p.quests.contracts.is_empty() and p.quests.world.is_empty() and Quests.is_active(p.quests, "herbs") and Quests.progress(p.quests, "herbs", 0) == 2, "an old save loads: no contracts, the herb job kept")
	p.quest_rev += 1
	await enter("guild")
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.4)
	check(hud.boardview.is_open and not p.quests.contracts.is_empty() and not p.quests.world.is_empty(), "the first board open makes the contracts (%d, %d)" % [p.quests.contracts.size(), p.quests.world.size()])
	var states := {}
	for e in hud.boardview.rows():
		states[str(e.state)] = true
	check(states.has("yours") and states.has("available") and states.has("locked") and states.has("others"), "...the board lists yours, available, locked and others' (%s)" % str(states.keys()))
	await tap(KEY_ESCAPE)
	await leave()

func part_save() -> void:
	setup_player("E", 150)
	Quests.refresh(p, 301)
	var hunt := pick(func(d): return is_hunt(d))
	var bty := pick(func(d): return is_bounty(d))
	if bty == "":
		Quests.refresh(p, 302)
		hunt = pick(func(d): return is_hunt(d))
		bty = pick(func(d): return is_bounty(d))
	var gth := pick(func(d): return is_gather(d))
	for id in [hunt, bty, gth]:
		if id != "":
			take(id)
	p.global_position = gh(Vector2(0, 40))
	if hunt != "":
		kills_on(hunt, 1)
	var q0: Dictionary = p.quests.duplicate(true)
	var defs0 := {}
	for id in Quests.GEN.keys():
		defs0[id] = without_recipe(Quests.GEN[id])
	check(SaveGame.save(p), "saved (the test's own file)")
	p.quests = Quests.blank()
	check(Quests.GEN.is_empty() and not Quests.has(hunt), "(the state wiped: the registry is empty)")
	check(SaveGame.load_into(p), "loaded")
	var same := true
	for id in defs0:
		if not Quests.GEN.has(id) or str(without_recipe(Quests.GEN[id])) != str(defs0[id]):
			same = false
	check(same and Quests.GEN.size() == defs0.size(), "load: the registry has the same %d contracts, identical (def by def)" % defs0.size())
	check(p.quests.active.keys().size() == q0.active.size() and q0.active.keys().all(func(i): return p.quests.active.has(i)) and (hunt == "" or Quests.progress(p.quests, hunt, 0) == 1), "load: the taken ones are taken, the hunt keeps its progress (%s, %s vs %s)" % [str(Quests.progress(p.quests, hunt, 0)), str(p.quests.active.keys()), str(q0.active.keys())])
	check(gen_ids(p.quests) == gen_ids(q0) and p.quests.serial == q0.serial and (p.quests.world as Dictionary).keys() == (q0.world as Dictionary).keys(), "load: contracts, world entries and the serial the same")
	# a damaged recipe is dropped, the rest stays
	var broken: Dictionary = q0.duplicate(true)
	var one: String = str(gen_ids(broken)[0])
	broken.contracts[one]["rank"] = "Z"
	var fixed := Quests.sanitize(broken)
	check(not (fixed.contracts as Dictionary).has(one) and (fixed.contracts as Dictionary).size() == (q0.contracts as Dictionary).size() - 1 and not Quests.has(one), "a damaged recipe is dropped on load")
	p.quests = Quests.sanitize(JSON.parse_string(JSON.stringify(q0)))        # through real JSON text: ints come back as floats
	check(gen_ids(p.quests) == gen_ids(q0) and Quests.GEN.size() == defs0.size() and (hunt == "" or Quests.progress(p.quests, hunt, 0) == 1), "JSON text round trip: the same contracts and progress")

func kills_on(id: String, n: int) -> void:
	for i in n:
		p.quest_kill(str(Quests.objectives(id)[0].kind))

func part_bounty_monster() -> void:
	setup_player("E", 150)
	var kind_of := {}
	for k in Contracts.BOUNTIES:
		kind_of[k] = true
	# a bounty: take it, its monster stands at its site
	var bty := ""
	for sd in 40:
		Quests.refresh(p, 400 + sd)
		bty = pick(func(d): return is_bounty(d))
		if bty != "":
			break
	check(bty != "", "a bounty on the board")
	var d: Dictionary = Quests.def(bty)
	var kind := str(d.spawn.kind)
	var site: Vector2 = d.spawn.at
	check(mobs(kind).is_empty() and not main.bounty_mobs.has(bty), "before it is taken: no %s in the world" % kind)
	await put(gh(site + Vector2(30, 0)), gh(site))
	take(bty)
	await wait(0.6)
	var m = main.bounty_mobs.get(bty)
	check(m != null and is_instance_valid(m) and mobs(kind).size() == 1, "taken: exactly one %s appears" % kind)
	if m == null:
		return
	freeze_all()
	var at := Vector2(m.global_position.x, m.global_position.z)
	check(at.distance_to(site) < 1.5, "...at its site (%.1f m from it)" % at.distance_to(site))
	check(m.name_lbl != null and m.name_lbl.text.contains(str(m.spec.name)) and m.name_lbl.text.contains("(Rank %s)" % str(m.spec.rank)), "...with its name plate (%s)" % (m.name_lbl.text if m.name_lbl != null else "none"))
	check(m.spec.get("big", false) and Quests.obj_text(Quests.objectives(bty)[0]) == "Defeat %s" % str(m.spec.name), "...a boss frame, and the objective names it (%s)" % Quests.obj_text(Quests.objectives(bty)[0]))
	await shot("b01_bounty_monster")
	# a reload while it is taken: still exactly one
	SaveGame.save(p)
	SaveGame.load_into(p)
	await wait(0.6)
	check(mobs(kind).size() == 1 and Quests.is_active(p.quests, bty), "a save and a reload: still exactly one %s" % kind)
	m = main.bounty_mobs.get(bty)
	# abandoned while locked on: it goes, the lock goes
	p.lock_target = m
	Quests.abandon(p, bty)
	await wait(0.3)
	check(main.bounty_mobs.is_empty() and p.lock_target == null, "abandoned: the monster is removed from the field list and the lock-on is cleared")
	await wait(0.3)
	check(mobs(kind).is_empty(), "...and no %s is left alive" % kind)
	check(not (m != null and is_instance_valid(m) and m.alive()), "...the node is freed")
	# taken again, killed (by `_die`, as when the partner does it): counts, never comes back
	take(bty)
	await wait(0.5)
	m = main.bounty_mobs.get(bty)
	check(m != null and mobs(kind).size() == 1, "taken again: it is there again")
	if m != null:
		m.set_physics_process(false)
		m._die()
		await wait(0.5)
		check(Quests.ready(p.quests, bty), "its death counts for the contract (also when the partner lands the blow)")
		p.quest_rev += 1
		await wait(0.5)
		check(mobs(kind).is_empty(), "...it does not come back after its kill")
	# handed in: the entry goes; a bounty taken while inside a building waits for the street
	Quests.complete(p, bty)
	await wait(0.3)
	check(main.bounty_mobs.is_empty(), "handed in: nothing is left in the list")
	var b2 := pick(func(dd): return is_bounty(dd) and str(dd.spawn.kind) != kind)
	if b2 == "":
		for sd in 40:
			Quests.refresh(p, 600 + sd)
			b2 = pick(func(dd): return is_bounty(dd))
			if b2 != "":
				break
	await enter("guild")
	take(b2)
	await wait(0.6)
	check(main.bounty_mobs.is_empty() and main.bounty_wait and mobs(str(Quests.def(b2).spawn.kind)).is_empty(), "taken inside the guild hall: nothing appears while a building is shown")
	await leave()
	await wait(0.6)
	check(main.bounty_mobs.has(b2) and mobs(str(Quests.def(b2).spawn.kind)).size() == 1, "...it appears when you step out")
	Quests.abandon(p, b2)
	await wait(0.4)

# ---------- the whole way up ----------

func e2e() -> void:
	setup_player("E", 120)
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.level = 14
	p.stats.full()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts", "exam_e"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	freeze_all()
	await wait(0.6)
	var rounds := 0
	var ui_round_done := false
	var money0: int = p.money
	while int(p.guild.points) < 400 and rounds < 14:
		rounds += 1
		var found := false
		for sd in 40:
			Quests.refresh(p, 1000 + rounds * 50 + sd)
			if pick(func(d): return is_hunt(d)) != "" and pick(func(d): return is_gather(d)) != "" and pick(func(d): return is_bounty(d)) != "":
				found = true
				break
		check(found, "round %d: the board has a hunt, a gathering and a bounty" % rounds)
		var ids: Array = [pick(func(d): return is_hunt(d)), pick(func(d): return is_gather(d)), pick(func(d): return is_bounty(d))]
		var dl := pick(func(d): return is_delivery(d))
		if dl != "":
			ids.append(dl)
		var pts0: int = p.guild.points
		var gold_want := 0
		var pts_want := 0
		for id in ids:
			gold_want += int(Quests.def(id).reward.gold)
			pts_want += expected_points(id)
		if not ui_round_done:
			ui_round_done = true
			await enter("guild")
			await put(g.board_spot, g.qb_pos)
			await tap(KEY_E)
			await wait(0.4)
			check(hud.boardview.is_open, "round 1: the board opens with the talk key")
			for id in ids:
				hud.boardview.select(id)
				await wait(0.25)
				check(labels_of(hud.boardview).contains(Quests.title(id).to_upper()), "the page of '%s'" % Quests.title(id))
				await click_in(hud.boardview, "Accept")
				check(Quests.is_active(p.quests, id), "accepted with a click: %s" % id)
			await shot("e01_board_taken")
			await tap(KEY_ESCAPE)
			await leave()
			await wait(0.6)
		else:
			for id in ids:
				take(id)
			await wait(0.4)
		for id in ids:
			var dd := Quests.def(id)
			if is_bounty(dd):
				await put(gh(dd.spawn.at + Vector2(20, 0)), gh(dd.spawn.at))
			await do_job(id)
		await enter("guild")
		await hand_in()
		var txt := labels_of(g.box)
		check(txt.contains("job done"), "round %d: handed in at the desk" % rounds)
		for id in ids:
			check(Quests.times_done(p.quests, id) == 1 and not Quests.is_active(p.quests, id), "...%s is done" % id)
		check(int(p.guild.points) == pts0 + pts_want, "round %d: +%d guild points (%d -> %d)" % [rounds, pts_want, pts0, int(p.guild.points)])
		check(p.money >= money0 + gold_want, "...and at least +%d G (%d)" % [gold_want, p.money - money0])
		money0 = p.money
		await tap(KEY_ESCAPE)
		await leave()
	check(int(p.guild.points) >= 400, "400 guild points reached in %d rounds (%d)" % [rounds, int(p.guild.points)])
	# the exam
	await enter("guild")
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.4)
	var rows: Array = hud.boardview.rows()
	var ex_row: Array = rows.filter(func(e): return str(e.id) == "exam_d")
	check(not ex_row.is_empty() and str(ex_row[0].state) == "available", "exam_d is available on the board")
	hud.boardview.select("exam_d")
	await wait(0.3)
	check(labels_of(hud.boardview).contains("Rank-up exam"), "...as a rank-up exam")
	await shot("e02_exam_page")
	await click_in(hud.boardview, "Accept")
	check(Quests.is_active(p.quests, "exam_d"), "the exam taken at the board")
	await tap(KEY_ESCAPE)
	check(mobs("ashen_alpha").is_empty(), "inside the hall the Ashen Alpha is not out there yet")
	await leave()
	await wait(0.6)
	await put(gh(Contracts.LAIR + Vector2(25, 0)), gh(Contracts.LAIR))
	var al = main.bounty_mobs.get("exam_d")
	check(al != null and is_instance_valid(al) and mobs("ashen_alpha").size() == 1, "outside, the Ashen Alpha stands in the lair")
	if al != null:
		var d2 := Vector2(al.global_position.x, al.global_position.z).distance_to(Contracts.LAIR)
		check(d2 < 1.5 and al.spec.get("big", false) and al.name_lbl.text.contains("The Ashen Alpha") and al.name_lbl.text.contains("(Rank D)"), "...at the lair (%.1f m), big, named, rank D" % d2)
		await put(gh(Contracts.LAIR + Vector2(9, 3)), gh(Contracts.LAIR))
		p.lock_target = al
		await wait(0.3)
		await shot("e03_ashen_alpha")
		al.set_physics_process(false)
		al.take_hit(al.stats.max_hp() + 50.0, false, p.global_position, "slash")
		await wait(0.5)
	check(Quests.ready(p.quests, "exam_d"), "the Ashen Alpha is down: the exam is ready")
	await enter("guild")
	await hand_in()
	var txt2 := labels_of(g.box)
	check(p.guild.rank == "D" and Quests.times_done(p.quests, "exam_d") == 1, "turned in: rank D (%s)" % str(p.guild.rank))
	check(txt2.contains("rank D") and txt2.contains("Congratulations") and txt2.contains("class trial"), "the receptionist congratulates on rank D and mentions the class trial")
	check(txt2.contains("Rank:  D  Journeyman"), "the card shows 'Rank: D Journeyman'")
	check(feed_texts().contains("Rank up: D"), "the feed says 'Rank up: D'")
	await shot("e04_card_d")
	await tap(KEY_ESCAPE)
	# the class trial
	p.stats.class_levels["swordsman"].lv = 15
	p.quest_rev += 1
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.4)
	var blocked: String = Classes.unmet_requirement("swordsman", 15, "D", p.quests)
	check(blocked == "First pass your class trial: Corwin at The Sleeping Slime.", "rank D, class level 15: the upgrade still needs the trial (%s)" % blocked)
	await tap(KEY_ESCAPE)
	p.stats.set_class("thief")                                   # the board's trial is for classes without a mentor's chain
	p.stats.class_levels["thief"].lv = 15
	p.quest_rev += 1
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.4)
	var tr: Array = hud.boardview.rows().filter(func(e): return str(e.id) == "trial_adv")
	check(not tr.is_empty() and str(tr[0].state) == "available", "trial_adv is available on the board")
	hud.boardview.select("trial_adv")
	await wait(0.3)
	await click_in(hud.boardview, "Accept")
	check(Quests.is_active(p.quests, "trial_adv"), "the trial taken")
	await tap(KEY_ESCAPE)
	await leave()
	await wait(0.5)
	var yeti: Array = mobs("yeti")
	check(not yeti.is_empty(), "the yeti is in its meadow")
	await kill_n("yeti", 1)
	check(Quests.ready(p.quests, "trial_adv"), "the yeti is down: the trial is ready")
	await enter("guild")
	await hand_in()
	check(Quests.times_done(p.quests, "trial_adv") == 1, "the trial handed in")
	await tap(KEY_ESCAPE)
	await tap(KEY_E)
	await wait(0.4)
	var up: Button = find_button(g, "Class upgrade")
	check(up != null, "the card offers the class upgrade")
	if up != null:
		up.pressed.emit()
		await wait(0.4)
		var become: Button = null
		for b in g.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with("Become ") and (b as Button).is_visible_in_tree():
				become = b
				break
		check(become != null, "the upgrade window offers '%s'" % (become.text if become != null else "Become ..."))
		await shot("e05_upgrade")
		if become != null:
			become.pressed.emit()
			await wait(0.4)
			check(int(p.stats.info().get("tier", 0)) == 2, "the promotion succeeds: now a %s (tier %d)" % [str(p.stats.info().get("name", "")), int(p.stats.info().get("tier", 0))])
	await tap(KEY_ESCAPE)
	await leave()
	# a contract below your rank pays half now
	Quests.refresh(p, 9100)
	var low := ""
	for sd in 30:
		low = pick(func(d): return Quests.rank_n(str(d.rank)) < 2 and (is_hunt(d) or is_gather(d) or is_delivery(d)))
		if low != "":
			break
		Quests.refresh(p, 9200 + sd)
	if low != "":
		take(low)
		await do_job(low)
		var pb: int = p.guild.points
		var full := int(Quests.def(low).reward.points)
		Quests.complete(p, low)
		check(int(p.guild.points) - pb == maxi(full / 2, 1), "at rank D a rank-%s contract pays half its %d points (%d)" % [str(Quests.def(low).rank), full, int(p.guild.points) - pb])

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	hud.playing = true
	hud.hint_t = 0.0
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)
	part_data()
	part_m45b_data()
	await part_refresh()
	await part_inn()
	await part_first_board()
	part_save()
	part_m45b_save()
	await part_bounty_monster()
	await e2e()
	print("contract test: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)
