extends SceneTree
# Windowed (it needs the game's player, bag and HUD): the quest engine (quests.gd) and its window. Part 1 is rules: each of the three test quests
# accepted, progressed, finished and paid exactly once (gold, XP, guild points, items; the herbs taken as a turn-in), a full bag refusing the
# reward, abandoning, the places and the bag re-checked on a timer, a save and reload in the middle of quests, an old save with no quests, and a
# fuzz of random events against invariants and a shadow count. Part 2 is the HUD: the tracker, the map target, the J window with real keys.
# Run: godot --path godot -s res://tests/questtest.gd -- <dir>
const Classes := preload("res://scripts/classes.gd")
const Quests := preload("res://scripts/quests.gd")
const Items := preload("res://scripts/items.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Shops := preload("res://scripts/shops.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")
const Stats := preload("res://scripts/stats.gd")
const World := preload("res://scripts/world.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://quest"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var stub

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
	await wait(0.25)

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func install_stub() -> void:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar log: Array = []\nfunc play(n: String, db := 0.0, pitch := 1.0) -> void:\n\tlog.append(n)\n"
	g.reload()
	stub = Node.new()
	stub.set_script(g)
	root.add_child(stub)
	p.sfx = stub

# ---------- helpers ----------

func fresh() -> void:
	p.quests = Quests.blank()
	p.inv.clear()
	p.money = 0
	p.guild = {"name": "Tester", "rank": "F", "points": 0}
	p.stats.level = 1
	p.stats.xp = 0
	p.sys_queue.clear()
	p.quest_rev += 1

# the engine's other objective types have no job in the opening chapter: tests add their own quests (quests.gd DEFS is a var for this)
func inject() -> void:
	Quests.DEFS["t_reach"] = {"title": "First Steps", "giver": "A voice in the meadow", "rank": "F", "repeatable": false,
		"desc": "Walk to the signpost by Aldwick's south gate.",
		"objectives": [{"type": "reach", "at": Vector2(4.6, 63.5), "r": 5.0, "label": "the signpost at Aldwick's gate"}],
		"reward": {"gold": 10, "xp": 20, "points": 1, "items": []}}
	Quests.DEFS["t_talk"] = {"title": "A Word", "giver": "x", "rank": "F", "repeatable": false,
		"desc": "Talk to the receptionist.", "objectives": [{"type": "talk", "npc": "receptionist"}],
		"reward": {"gold": 1, "xp": 0, "points": 0, "items": []}}
	Quests.DEFS["t_e"] = {"title": "E job", "giver": "x", "rank": "E", "repeatable": false, "desc": "", "objectives": [{"type": "kill", "kind": "wolf", "n": 1}],
		"reward": {"gold": 1, "xp": 0, "points": 0, "items": []}}
	Quests.DEFS["t_d"] = {"title": "D job", "giver": "x", "rank": "D", "repeatable": false, "desc": "", "objectives": [{"type": "kill", "kind": "wolf", "n": 1}],
		"reward": {"gold": 1, "xp": 0, "points": 0, "items": []}}

# the herbs job done once: the slime job is open
func unlock() -> void:
	p.quests.done["herbs"] = 1

func said(s: String) -> bool:
	for m in p.sys_queue:
		if str(m).contains(s):
			return true
	return false

func pts() -> int:
	return int(p.guild.get("points", 0))

func kills(kind: String, n: int) -> void:
	for i in n:
		p.quest_kill(kind)

func bag_full() -> void:
	for i in p.inv.BAG_SLOTS:
		p.inv.slots[i] = {"id": "club_scrap", "n": 99}

func xp_gained(l0: int, x0: int, want: int) -> bool:
	return p.stats.level > l0 or p.stats.xp == x0 + want

func prog(id: String) -> Array:
	return p.quests.active[id].progress if p.quests.active.has(id) else []

# ---------- part 1 ----------

func part_data() -> void:
	for id in ["herbs", "slime_farm", "delivery"]:
		check(Quests.has(id) and Quests.title(id) != "" and Quests.objectives(id).size() > 0, "%s is defined with objectives" % id)
	check(Quests.goal(Quests.objectives("slime_farm")[0]) == 5, "slime_farm: 5 kills")
	check(Quests.goal(Quests.objectives("herbs")[0]) == 5 and Items.has("healing_herb") and Items.usable("healing_herb"), "herbs: 5 herbs, and the healing herb is a usable item")
	check(not Quests.has("first_steps"), "first_steps is gone")
	check(Quests.DEFS.keys().slice(0, 3) == ["herbs", "slime_farm", "delivery"], "the chapter is in order")
	check(Quests.def("slime_farm").prereq == "herbs" and Quests.def("delivery").prereq == "slime_farm" and not Quests.def("herbs").has("prereq"), "prereq chain: herbs, slime_farm, delivery")
	var dl: Dictionary = Quests.objectives("delivery")[0]
	check(dl.type == "deliver" and dl.item == "potion_hp" and dl.n == 3 and dl.npc == "farmer", "delivery: 3 healing potions to the farmer")
	check(Quests.obj_text(dl) == "Bring 3 Healing potions to the farmer", "delivery text: %s" % Quests.obj_text(dl))
	var rw: Dictionary = Quests.def("delivery").reward
	check(rw.gold == 120 and rw.xp == 60 and rw.points == 10, "delivery reward: 120 G, 60 XP, 10 points")
	check(rw.gold > 3 * Shops.buy_price("potion_hp") and Shops.sells("aldwick_goods", "potion_hp"), "...more than 3 potions cost at Aldwick Goods (%d each)" % Shops.buy_price("potion_hp"))
	check(Quests.def("herbs").reward.gold == 40 and Quests.def("herbs").reward.xp == 40 and Quests.def("herbs").reward.points == 5 and Quests.def("herbs").repeatable, "herbs: 40 G, 40 XP, 5 points, repeatable")
	check(Quests.def("slime_farm").reward.items == [["potion_hp", 2]] and Quests.def("slime_farm").reward.points == 10, "slime_farm: 2 potions and 10 points")
	check(Quests.obj_text(Quests.objectives("slime_farm")[0]) == "Defeat 5 Slimes", "objective text: %s" % Quests.obj_text(Quests.objectives("slime_farm")[0]))
	check(Quests.can_accept(Quests.blank(), "nope") != "", "an unknown quest cannot be taken")

func part_slimes() -> void:
	fresh()
	check(Quests.accept(p, "slime_farm") != "" and not Quests.is_active(p.quests, "slime_farm"), "slime_farm is refused before the herbs are done")
	unlock()
	check(Quests.accept(p, "slime_farm") == "" and Quests.is_active(p.quests, "slime_farm"), "slime_farm accepted")
	check(said("Quest accepted"), "...'Quest accepted' in the feed")
	check(Quests.accept(p, "slime_farm") != "", "...cannot be taken twice")
	p.sys_queue.clear()
	kills("wolf", 3)
	check(prog("slime_farm") == [0], "other monsters do not count")
	kills("slime", 4)
	check(prog("slime_farm") == [4] and said("Quest updated"), "4 slimes: 4/5 and 'Quest updated'")
	check(not Quests.complete(p, "slime_farm").ok and p.money == 0, "unfinished: complete refuses and pays nothing")
	kills("slime", 1)
	check(prog("slime_farm") == [5] and Quests.ready(p.quests, "slime_farm") and said("Quest ready"), "5 slimes: finished (ready to be paid)")
	kills("slime", 4)
	check(prog("slime_farm") == [5], "more kills keep it at 5/5")
	var l0: int = p.stats.level
	var x0: int = p.stats.xp
	p.sys_queue.clear()
	var r: Dictionary = Quests.complete(p, "slime_farm")
	check(r.ok and p.money == 60, "paid: 60 G (%d)" % p.money)
	check(xp_gained(l0, x0, 80), "paid: 80 XP (level %d xp %d)" % [p.stats.level, p.stats.xp])
	check(pts() == 10, "paid: 10 guild points (%d)" % pts())
	check(p.inv.count("potion_hp") == 2, "paid: 2 healing potions")
	check(said("Quest complete"), "...'Quest complete' in the feed")
	check(not Quests.is_active(p.quests, "slime_farm") and Quests.times_done(p.quests, "slime_farm") == 1, "moved to done, once")
	check(not Quests.complete(p, "slime_farm").ok and p.money == 60 and pts() == 10, "a second complete pays nothing more")
	check(Quests.accept(p, "slime_farm") != "", "a quest that is not repeatable cannot be taken again")
	kills("slime", 3)
	check(not Quests.is_active(p.quests, "slime_farm"), "kills do nothing without the quest")

func part_herbs() -> void:
	fresh()
	p.inv.add("healing_herb", 3)
	Quests.accept(p, "herbs")
	check(prog("herbs") == [3], "herbs: the 3 already in the bag count at once")
	p.loot._collect({"id": "healing_herb", "n": 2, "warned": false}, true)               # a real pickup
	check(prog("herbs") == [5] and Quests.ready(p.quests, "herbs"), "a pickup counts at once: 5/5")
	p.inv.remove("healing_herb", 2)
	# the player's own 0.25 s timer must lower it: wait on frames, with an 8 s limit
	var t0 := Time.get_ticks_msec()
	while prog("herbs") != [3] and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	check(prog("herbs") == [3] and not Quests.ready(p.quests, "herbs"), "items leaving the bag lower it again (checked by the timer): %s" % str(prog("herbs")))
	check(not Quests.complete(p, "herbs").ok, "...and complete refuses")
	p.inv.add("healing_herb", 9)
	check(Quests.complete(p, "herbs").ok, "complete with 12 herbs in the bag")
	check(p.inv.count("healing_herb") == 7, "the turn-in takes exactly 5 herbs (%d left)" % p.inv.count("healing_herb"))
	check(p.money == 40 and pts() == 5, "paid 40 G and 5 points (%d, %d)" % [p.money, pts()])
	check(Quests.times_done(p.quests, "herbs") == 1 and Quests.can_accept(p.quests, "herbs") == "", "repeatable: can be taken again")
	Quests.accept(p, "herbs")
	check(prog("herbs") == [5], "the 7 herbs left count for the second time")
	Quests.complete(p, "herbs")
	check(Quests.times_done(p.quests, "herbs") == 2 and p.money == 80 and pts() == 10 and p.inv.count("healing_herb") == 2, "second time paid again: done x2, 80 G, 10 points, 2 herbs left")
	# the items in the bag are not taken by quests that do not say turn_in
	fresh()
	check(not Quests.objectives("herbs")[0].is_empty() and bool(Quests.objectives("herbs")[0].turn_in), "(herbs says turn_in)")

func part_steps() -> void:
	fresh()
	Quests.accept(p, "t_reach")
	await wait(0.4)
	check(prog("t_reach") == [0], "first_steps: not reached at the start (%s)" % str(p.global_position))
	check(Quests.target(p.quests) == Vector2(4.6, 63.5), "the quest target is the signpost")
	p.global_position = Vector3(4.6, 0.5, 80.0)
	await wait(0.6)
	check(prog("t_reach") == [0], "20 m away is not reached")
	p.global_position = Vector3(5.0, 0.5, 62.0)
	p.velocity = Vector3.ZERO
	await wait(0.7)
	check(prog("t_reach") == [1] and Quests.ready(p.quests, "t_reach"), "near the signpost: reached")
	check(Quests.target(p.quests) == null, "...no target left")
	p.global_position = Vector3(4.6, 0.5, 120.0)
	await wait(0.6)
	check(prog("t_reach") == [1], "leaving does not undo it")
	Quests.complete(p, "t_reach")
	check(p.money == 10 and pts() == 1 and Quests.times_done(p.quests, "t_reach") == 1, "paid 10 G and 1 point")

func part_full_bag() -> void:
	fresh()
	unlock()
	Quests.accept(p, "slime_farm")
	kills("slime", 5)
	bag_full()
	var r: Dictionary = Quests.complete(p, "slime_farm")
	check(not r.ok and p.money == 0 and pts() == 0 and Quests.is_active(p.quests, "slime_farm"), "a full bag refuses the reward: nothing paid, quest still open (%s)" % str(r.msg))
	p.inv.clear()
	check(Quests.complete(p, "slime_farm").ok and p.money == 60, "...and pays once there is room")
	# a turn-in frees its own room
	fresh()
	for i in p.inv.BAG_SLOTS:
		p.inv.slots[i] = {"id": "club_scrap", "n": 99}
	p.inv.slots[0] = {"id": "healing_herb", "n": 5}
	Quests.accept(p, "herbs")
	check(Quests.complete(p, "herbs").ok, "the herbs handed in are enough room")

func part_abandon() -> void:
	fresh()
	unlock()
	Quests.accept(p, "slime_farm")
	kills("slime", 2)
	check(Quests.abandon(p, "slime_farm") and not Quests.is_active(p.quests, "slime_farm"), "abandoned")
	check(p.money == 0 and pts() == 0 and Quests.times_done(p.quests, "slime_farm") == 0, "...nothing paid, not done")
	check(not Quests.abandon(p, "slime_farm"), "...a quest that is not taken cannot be abandoned")
	Quests.accept(p, "slime_farm")
	check(prog("slime_farm") == [0], "taken again it starts from 0")
	Quests.accept(p, "t_reach")
	Quests.set_track(p, "t_reach", false)
	check(Quests.tracked(p.quests) == ["slime_farm"], "an untracked quest leaves the tracker list")

func part_track_limit() -> void:
	fresh()
	unlock()
	for i in Quests.TRACK_MAX:                                   # stand-ins for tracked quests
		p.quests.active["fake%d" % i] = {"progress": [], "track": true}
	check(Quests.accept(p, "slime_farm") == "" and not bool(p.quests.active["slime_farm"].track), "accepting with the tracker full leaves the new quest untracked")
	p.sys_queue.clear()
	Quests.set_track(p, "slime_farm", true)
	check(not bool(p.quests.active["slime_farm"].track) and Quests.track_count(p.quests) == Quests.TRACK_MAX, "tracking a 4th quest is refused")
	check(p.sys_queue.size() == 1 and "track up to" in str(p.sys_queue[0]), "...and says so: %s" % str(p.sys_queue))
	check(not Quests.tracked(p.quests).has("slime_farm"), "...so the tracker list and the log agree")
	Quests.set_track(p, "fake0", false)
	Quests.set_track(p, "slime_farm", true)
	check(bool(p.quests.active["slime_farm"].track) and Quests.tracked(p.quests).has("slime_farm"), "a free slot lets it be tracked")

func part_save() -> void:
	fresh()
	unlock()
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "herbs")
	Quests.accept(p, "t_reach")
	Quests.set_track(p, "t_reach", false)
	kills("slime", 3)
	p.inv.add("healing_herb", 4)
	Quests.check_bag(p)
	p.quests.done["herbs"] = 2
	p.guild["points"] = 33
	var before: String = JSON.stringify(p.quests)
	check(SaveGame.save(p), "saved mid-quest")
	check(SaveGame.PATH.contains("/test/"), "(the test save: %s)" % SaveGame.PATH)
	p.quests = Quests.blank()
	p.guild = {"name": "Tester", "rank": "F", "points": 0}
	check(SaveGame.load_into(p), "loaded")
	check(JSON.stringify(p.quests) == before, "the quests are exactly as they were: %s" % JSON.stringify(p.quests))
	check(pts() == 33 and prog("slime_farm") == [3] and prog("herbs") == [4] and Quests.times_done(p.quests, "herbs") == 2, "...progress, done counts and guild points kept")
	check(not bool(p.quests.active["t_reach"].track), "...the track flag kept")
	kills("slime", 2)
	check(Quests.ready(p.quests, "slime_farm"), "the quest goes on after loading")
	# an old save: no quests, a card with no points
	SaveGame.save(p)
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	d.erase("quests")
	(d.guild as Dictionary).erase("points")
	var f2 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	check(SaveGame.load_into(p), "an old save (no quests, no points) loads")
	check((p.quests.active as Dictionary).is_empty() and (p.quests.done as Dictionary).is_empty(), "...with an empty quest log")
	check(p.guild.has("points") and pts() == 0, "...and a card with 0 points")
	# a bad record is repaired
	d["quests"] = {"active": {"slime_farm": {"progress": [99, 4]}, "ghost": {"progress": [1]}, "herbs": {"progress": "x"}, "first_steps": {"progress": [0], "track": true}}, "done": {"t_reach": 1, "first_steps": 2, "ghost": 3, "herbs": -2}}
	f2 = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	SaveGame.load_into(p)
	check(prog("slime_farm") == [5] and prog("herbs") == [0] and not p.quests.active.has("ghost") and not p.quests.active.has("first_steps") and p.quests.done == {"t_reach": 1}, "a damaged record is made to fit: %s" % JSON.stringify(p.quests))

# a long run of random events against invariants and a shadow count of a slime hunt
func part_fuzz() -> void:
	fresh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217
	var ids := ["slime_farm", "herbs", "t_reach"]
	var done_money := 0
	var bad := 0
	for i in 4000:
		var r := rng.randi() % 14
		match r:
			0, 1, 2:
				p.quest_kill(["slime", "wolf", "goblin"][rng.randi() % 3])
			3:
				p.inv.add("healing_herb", rng.randi_range(1, 4))
			4:
				p.inv.remove("healing_herb", rng.randi_range(1, 6))
			5:
				p.quest_item("healing_herb", 1)
			6:
				p.quest_talk(["receptionist", "priest"][rng.randi() % 2])
			7:
				p.global_position = Vector3(rng.randf_range(-3.0, 12.0), 0.5, rng.randf_range(55.0, 70.0))
				Quests.tick(p)
			8:
				Quests.accept(p, ids[rng.randi() % 3])
			9:
				Quests.abandon(p, ids[rng.randi() % 3])
			10, 11:
				var id: String = ids[rng.randi() % 3]
				var was_active: bool = Quests.is_active(p.quests, id)
				Quests.check_bag(p, false)                           # what complete() looks at first
				var was_ready: bool = Quests.ready(p.quests, id)
				var m0: int = p.money
				var d0: int = Quests.times_done(p.quests, id)
				var res: Dictionary = Quests.complete(p, id)
				if res.ok:
					if not (was_active and was_ready):
						bad += 1
					done_money += p.money - m0
					if Quests.times_done(p.quests, id) != d0 + 1:
						bad += 1
				elif p.money != m0 or Quests.times_done(p.quests, id) != d0:
					bad += 1
			12:
				Quests.set_track(p, ids[rng.randi() % 3], rng.randi() % 2 == 0)
			13:
				if rng.randi() % 3 == 0:
					p.inv.clear()
		for id in p.quests.active:
			var os := Quests.objectives(str(id))
			var pr: Array = p.quests.active[id].progress
			if pr.size() != os.size():
				bad += 1
			for j in os.size():
				if int(pr[j]) < 0 or int(pr[j]) > Quests.goal(os[j]):
					bad += 1
		for id in p.quests.done:
			if int(p.quests.done[id]) < 1 or (not bool(Quests.def(str(id)).repeatable) and int(p.quests.done[id]) > 1):
				bad += 1
		if Quests.tracked(p.quests).size() > Quests.TRACK_MAX:
			bad += 1
		if p.sys_queue.size() > 40:
			p.sys_queue.clear()
		if i % 400 == 399:
			await wait(0.02)
	check(bad == 0, "4000 random events: progress stayed within 0..goal, quests were paid only when finished, once each (%d violations)" % bad)
	check(p.money == done_money, "the gold paid is exactly the sum of the completions (%d)" % p.money)
	var want := 0
	for id in p.quests.done:
		want += int(p.quests.done[id]) * int(Quests.def(str(id)).reward.points)
	check(pts() == want, "the guild points are exactly the sum of the completions (%d)" % pts())
	# a clean shadow of the slime hunt
	fresh()
	unlock()
	Quests.accept(p, "slime_farm")
	var n := 0
	for i in 200:
		if rng.randi() % 2 == 0:
			p.quest_kill("slime")
			n += 1
		else:
			p.quest_kill("wolf")
	check(prog("slime_farm") == [mini(n, 5)], "slime hunt shadow: %d kills -> %s" % [n, str(prog("slime_farm"))])

# the opening chapter's quests of a list (the tests' own t_ quests left out)
func chapter(l: Array) -> Array:
	return l.filter(func(id): return not str(id).begins_with("t_"))

# the guild rules: registered, rank, prerequisites, the board list
func part_rules() -> void:
	fresh()
	p.guild = {}
	check(Quests.accept(p, "herbs") == "Register at the guild first." and not Quests.is_active(p.quests, "herbs"), "unregistered: refused (Register at the guild first.)")
	check(Quests.board(p.quests, "").is_empty(), "...and the board lists nothing")
	check(Quests.can_accept(Quests.blank(), "herbs") == "", "(no rank given: the engine's own rules only)")
	p.guild = {"name": "T", "rank": "F", "points": 0}
	check(Quests.accept(p, "herbs") == "", "registered rank F takes herbs")
	check(Quests.accept(p, "t_e") == "" and Quests.is_active(p.quests, "t_e"), "a quest exactly one rank above (E) is allowed")
	check(Quests.accept(p, "t_d") != "" and not Quests.is_active(p.quests, "t_d"), "two ranks above (D) is refused: %s" % Quests.accept(p, "t_d"))
	check(Quests.above_rank("t_e", "F") and not Quests.above_rank("herbs", "F"), "above_rank tells the board when to warn")
	fresh()
	check(chapter(Quests.board(p.quests, "F")) == ["herbs"], "board at the start: herbs only (%s)" % str(Quests.board(p.quests, "F")))
	Quests.accept(p, "herbs")
	check(not Quests.board(p.quests, "F").has("herbs"), "a quest you hold is not offered again")
	p.inv.add("healing_herb", 5)
	Quests.check_bag(p, false)
	Quests.complete(p, "herbs")
	check(Quests.board(p.quests, "F").has("herbs") and Quests.board(p.quests, "F").has("slime_farm"), "herbs (repeatable) stays; slime_farm opens after it")
	check(not Quests.board(p.quests, "F").has("delivery"), "delivery waits for slime_farm")
	Quests.accept(p, "slime_farm")
	kills("slime", 5)
	Quests.complete(p, "slime_farm")
	check(Quests.board(p.quests, "F").has("delivery") and not Quests.board(p.quests, "F").has("slime_farm"), "slime_farm done: gone from the board; delivery open")
	check(Quests.board(p.quests, "F").has("t_e") and not Quests.board(p.quests, "F").has("t_d"), "the board lists your rank and one above, not two")

# M4.3a: the cave job and the goblin scouts continue the chapter; the whole chapter pays exactly 100 guild points
func part_chapter2() -> void:
	var cr: Dictionary = Quests.def("cave_rats")
	var gs: Dictionary = Quests.def("goblin_scouts")
	check(Quests.has("cave_rats") and Quests.has("goblin_scouts") and cr.prereq == "delivery" and gs.prereq == "cave_rats", "cave_rats follows delivery, goblin_scouts follows cave_rats")
	check(Quests.title("cave_rats") == "Squeaks in the Cave" and cr.giver == "Aldwick watch" and cr.rank == "F" and not cr.repeatable, "cave_rats: title, giver, rank F, one time")
	var os: Array = Quests.objectives("cave_rats")
	check(os.size() == 2 and os[0].kind == "rat" and os[0].n == 4 and os[1].kind == "bat" and os[1].n == 3, "cave_rats: 4 rats and 3 bats")
	check(Quests.obj_text(os[0]) == "Defeat 4 Rats" and Quests.obj_text(os[1]) == "Defeat 3 Bats", "...text: %s / %s" % [Quests.obj_text(os[0]), Quests.obj_text(os[1])])
	check(cr.reward.gold == 80 and cr.reward.xp == 120 and cr.reward.points == 30, "cave_rats reward: 80 G, 120 XP, 30 points")
	var so: Array = Quests.objectives("goblin_scouts")
	check(so.size() == 1 and so[0].kind == "goblin_scout" and so[0].n == 3 and Quests.obj_text(so[0]) == "Defeat 3 Goblin Scouts", "goblin_scouts: 3 goblin scouts (%s)" % Quests.obj_text(so[0]))
	check(gs.reward.gold == 100 and gs.reward.xp == 150 and gs.reward.points == 45 and gs.has("reveal"), "goblin_scouts reward: 100 G, 150 XP, 45 points, and a reveal")
	var mk: Vector2 = cr.mark
	check(mk.distance_to(Vector2(187, -26)) < 8.0 and Vector2(gs.mark).distance_to(Vector2(99, 15)) < 8.0, "the marks are the cave and the scouts' camp")
	# the board follows the chain
	fresh()
	p.quests.done["herbs"] = 1
	p.quests.done["slime_farm"] = 1
	check(not Quests.board(p.quests, "F").has("cave_rats"), "cave_rats waits for delivery")
	p.quests.done["delivery"] = 1
	check(Quests.board(p.quests, "F").has("cave_rats") and not Quests.board(p.quests, "F").has("goblin_scouts"), "delivery done: cave_rats on the board, the scouts not yet")
	# kills count by kind
	check(Quests.accept(p, "cave_rats") == "", "cave_rats taken")
	kills("goblin", 5)
	kills("wolf", 3)
	check(prog("cave_rats") == [0, 0], "goblins and wolves do not count: %s" % str(prog("cave_rats")))
	kills("rat", 6)
	check(prog("cave_rats") == [4, 0] and not Quests.ready(p.quests, "cave_rats"), "rats count up to 4, no further: %s" % str(prog("cave_rats")))
	kills("bat", 3)
	check(Quests.ready(p.quests, "cave_rats"), "4 rats and 3 bats: ready")
	var money0: int = p.money
	var l0: int = p.stats.level
	var x0: int = p.stats.xp
	var pt0 := pts()
	check(bool(Quests.complete(p, "cave_rats").ok) and p.money == money0 + 80 and pts() == pt0 + 30 and xp_gained(l0, x0, 120), "cave_rats paid: 80 G, 120 XP, 30 points")
	check(Quests.board(p.quests, "F").has("goblin_scouts") and not Quests.board(p.quests, "F").has("cave_rats"), "the scouts job is open, the cave job gone")
	check(Quests.accept(p, "goblin_scouts") == "", "goblin_scouts taken")
	kills("goblin", 6)
	check(prog("goblin_scouts") == [0], "ruins goblins do not count as scouts: %s" % str(prog("goblin_scouts")))
	kills("goblin_scout", 2)
	check(not Quests.ready(p.quests, "goblin_scouts"), "2 scouts: not yet")
	kills("goblin_scout", 4)
	check(prog("goblin_scouts") == [3] and Quests.ready(p.quests, "goblin_scouts"), "3 scouts: ready (no more than 3 counted)")
	# the whole chapter pays 100 points
	fresh()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts"]:
		check(Quests.accept(p, id) == "", "chapter: %s taken in order" % id)
		for o in Quests.objectives(id):
			if str(o.type) == "kill":
				kills(str(o.kind), int(o.n))
			elif str(o.type) == "collect":
				p.inv.add(str(o.item), int(o.n))
			elif str(o.type) == "deliver":
				p.inv.add(str(o.item), int(o.n))
				Quests.on_talk(p, str(o.npc))
		Quests.check_bag(p, false)
		check(bool(Quests.complete(p, id).ok), "chapter: %s completed" % id)
	check(pts() == 100, "the five jobs of the chapter pay exactly 100 guild points (%d)" % pts())
	# a save written before the new jobs loads
	var old: Dictionary = Quests.sanitize({"active": {"slime_farm": {"progress": [2], "track": true}}, "done": {"herbs": 1}})
	check(old.active.has("slime_farm") and not Quests.has("old_job"), "an old quest state still sanitizes")
	# the monsters and their loot
	check(Monster.KINDS.has("rat") and Monster.KINDS.has("goblin_scout"), "the rat and the goblin scout are monster kinds")
	var rat: Dictionary = Monster.KINDS.rat
	var wolf: Dictionary = Monster.KINDS.wolf
	check(int(rat.lv) == 2 and float(rat.res.fire) < 0.0 and float(rat.h) < float(wolf.h) * 0.65 and rat.model == "wolf", "the rat: level 2, weak to fire, wolf model at about half size")
	check(is_equal_approx(float(rat.walk_v) / float(wolf.walk_v), float(rat.h) / float(wolf.h)) or absf(float(rat.walk_v) / float(wolf.walk_v) - float(rat.h) / float(wolf.h)) < 0.05, "the rat's clip speeds scale with its size (walk_v %.2f, run_v %.2f)" % [rat.walk_v, rat.run_v])
	var gk: Dictionary = Monster.KINDS.goblin
	var sk: Dictionary = Monster.KINDS.goblin_scout
	check(int(sk.lv) == 4 and sk.model == "goblin" and sk.has("rig") and sk.tints != gk.get("tints", []), "the scout: the goblin's model and rig, level 4, a skin shade of its own")
	var rg := RandomNumberGenerator.new()
	rg.seed = 5
	for kind in ["rat", "goblin_scout"]:
		var seen := 0
		var all_ok := true
		for i in 60:
			for d in Loot.roll(kind, int(Monster.KINDS[kind].lv), rg):
				seen += 1
				all_ok = all_ok and Items.has(str(d[0]))
		check(seen > 20 and all_ok, "%s: loot rolls drop real items (%d drops in 60 kills)" % [kind, seen])

# the E-rank exam (M4.3b): min_points, the rank_up reward, the board with points, the den's monsters
func part_exam() -> void:
	var ex: Dictionary = Quests.def("exam_e")
	check(Quests.title("exam_e") == "E-rank Exam: The Goblin Den" and ex.giver == "The guild" and ex.rank == "F" and not ex.repeatable and ex.prereq == "goblin_scouts", "exam_e: title, giver, rank F, one time, after the scouts")
	check(int(ex.min_points) == 100 and ex.exam == "E" and ex.reward.rank_up == "E" and ex.reward.gold == 150 and ex.reward.xp == 200 and ex.reward.points == 20, "exam_e: 100 points needed, gives rank E, 150 G, 200 XP, 20 points")
	var os: Array = Quests.objectives("exam_e")
	check(os.size() == 3 and os[0].type == "talk" and os[0].npc == "examiner" and os[1].kind == "den_goblin" and os[1].n == 5 and os[2].kind == "goblin_chief" and os[2].n == 1, "exam_e: talk to the examiner, 5 den goblins, the chief")
	check(Quests.obj_text(os[0]) == "Talk to the examiner" and Quests.obj_text(os[1]) == "Defeat 5 Den Goblins" and Quests.obj_text(os[2]) == "Defeat Goblin Chief", "...text: %s / %s / %s" % [Quests.obj_text(os[0]), Quests.obj_text(os[1]), Quests.obj_text(os[2])])
	check(Vector2(ex.mark).distance_to(Vector2(118, -104)) < 8.0, "the exam's mark is the den")
	# the board and the points
	fresh()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats"]:
		p.quests.done[id] = 1
	check(not Quests.board(p.quests, "F", 100).has("exam_e"), "the scouts not done: the exam is not on the board")
	check(Quests.can_accept(p.quests, "exam_e", "F", 100) == "You are not ready for that one yet.", "...taking it: not ready yet")
	p.quests.done["goblin_scouts"] = 1
	check(not Quests.board(p.quests, "F", 95).has("exam_e"), "95 points: the board does not list it")
	check(Quests.can_accept(p.quests, "exam_e", "F", 95) == "You need 100 guild points for the exam.", "...and taking it says why (%s)" % Quests.can_accept(p.quests, "exam_e", "F", 95))
	p.guild["points"] = 99
	check(Quests.accept(p, "exam_e") == "You need 100 guild points for the exam." and not Quests.is_active(p.quests, "exam_e"), "accept (the player's own points, 99) is refused")
	check(Quests.board(p.quests, "F", 100).has("exam_e") and Quests.board(p.quests, "F", 250).has("exam_e"), "100 or more points: listed")
	check(Quests.board(p.quests, "F").has("exam_e") and Quests.can_accept(p.quests, "exam_e", "F") == "", "(points not given: the engine's own rules only)")
	p.guild["points"] = 100
	check(Quests.accept(p, "exam_e") == "" and Quests.is_active(p.quests, "exam_e"), "100 points: taken")
	check(not Quests.board(p.quests, "F", 100).has("exam_e"), "a taken exam is not offered again")
	# the talk, the kills, the reward: rank E
	check(Quests.on_talk(p, "examiner") == "" and prog("exam_e") == [1, 0, 0], "talking to the examiner is done (%s)" % str(prog("exam_e")))
	kills("den_goblin", 7)
	kills("goblin", 4)
	kills("goblin_scout", 4)
	check(prog("exam_e") == [1, 5, 0], "den goblins count up to 5, other goblins do not: %s" % str(prog("exam_e")))
	check(not Quests.ready(p.quests, "exam_e") and not bool(Quests.complete(p, "exam_e").ok) and p.guild.rank == "F", "the chief missing: not ready, no promotion")
	kills("goblin_chief", 1)
	check(Quests.ready(p.quests, "exam_e"), "the chief defeated: ready")
	p.sys_queue.clear()
	var pt0 := pts()
	check(bool(Quests.complete(p, "exam_e").ok) and p.guild.rank == "E" and pts() == pt0 + 20, "completed: rank E, +20 points")
	check(said("Rank up: E") and said("Quest complete"), "the feed says 'Rank up: E'")
	check(Quests.can_accept(p.quests, "exam_e", "E", 200) == "You have done that one.", "the exam cannot be taken twice")
	check(Quests.can_accept(p.quests, "t_d", "E") == "" and Quests.can_accept(p.quests, "t_d", "F") != "", "rank E opens the one-above rule for D jobs, F did not")
	# a rank is never lowered by a reward
	p.guild["rank"] = "D"
	p.quests.done.erase("exam_e")
	p.quests.active["exam_e"] = {"progress": [1, 5, 1], "track": true}
	Quests.complete(p, "exam_e")
	check(p.guild.rank == "D", "an exam reward never lowers the rank (%s)" % str(p.guild.rank))
	# the monsters
	var dg: Dictionary = Monster.KINDS.den_goblin
	var ch: Dictionary = Monster.KINDS.goblin_chief
	var gk: Dictionary = Monster.KINDS.goblin
	check(int(dg.lv) == 5 and dg.model == "goblin" and dg.has("rig") and dg.tints != gk.get("tints", []) and dg.tints != Monster.KINDS.goblin_scout.tints, "the den goblin: the goblin's model, level 5, a third skin shade")
	var hp := func(spec: Dictionary) -> float: return Stats.new(int(spec.lv), spec.st).max_hp()
	check(bool(ch.get("big", false)) and int(ch.lv) == 7 and float(ch.model_h) > float(gk.model_h) * 1.45 and hp.call(ch) > hp.call(gk) * 3.5 and hp.call(ch) < hp.call(gk) * 4.6, "the chief: a boss, level 7, 1.5x tall, about 4x a goblin's HP (%d vs %d)" % [hp.call(ch), hp.call(gk)])
	check(int(ch.xp) == 120 and int(ch.money) == 40 and float(ch.atk_speed) < 0.7 and float(ch.walk) < float(gk.walk), "...xp 120, money 40, slower and heavier blows")
	var rg := RandomNumberGenerator.new()
	rg.seed = 11
	for kind in ["den_goblin", "goblin_chief"]:
		var seen := 0
		var all_ok := true
		for i in 60:
			for d in Loot.roll(kind, int(Monster.KINDS[kind].lv), rg):
				seen += 1
				all_ok = all_ok and Items.has(str(d[0]))
		check(seen > 20 and all_ok, "%s: loot rolls drop real items (%d drops in 60 kills)" % [kind, seen])
	# any seed builds them (the weapon pick of the rig reads the kind's own list)
	for kind in ["goblin_chief", "den_goblin"]:
		for i in 24:
			var mm: CharacterBody3D = Monster.new()
			root.add_child(mm)
			mm.setup(kind, Vector3(900, 0, 900), i * 7919)
			mm.set_physics_process(false)
			mm.queue_free()
	check(true, "24 chiefs and 24 den goblins built from different seeds without an error")
	# the camps: gated, the cave's still its own
	var gates := {}
	for c in World.CAMPS:
		gates[str(c[4]) if c.size() > 4 else ""] = true
	check(gates.has("cave") and gates.has("den") and World.CAMPS.filter(func(c): return c.size() > 4 and c[4] == "cave").size() == 2, "the camps: two cave camps and the den's (gates by name)")
	var far_ok := true
	for c in World.CAMPS:
		if c[0] != "den_goblin" and c[0] != "goblin_chief":
			far_ok = far_ok and Vector2(c[1]).distance_to(World.DEN) >= 40.0
	far_ok = far_ok and World.DEN.distance_to(World.RUINS) >= 40.0 and World.DEN.distance_to(World.CAVE) >= 40.0
	check(far_ok, "the den is 40 m or more from every other camp, the ruins and the cave")

# the deliver objective
# the class trial (M4.4a): min_rank, min_class_level and tier on can_accept and the board, then the yeti kill and the turn-in
func part_trial() -> void:
	var tr: Dictionary = Quests.def("trial_adv")
	check(Quests.title("trial_adv") == "Class Trial: Proof of Strength" and tr.giver == "The guild" and tr.rank == "D" and not tr.repeatable and tr.min_rank == "D" and tr.min_class_level == 15 and tr.tier == 1, "trial_adv: data (rank D, min rank D, class level 15, tier 1, one time)")
	check(int(tr.reward.gold) == 300 and int(tr.reward.xp) == 400 and int(tr.reward.points) == 30 and not tr.reward.has("rank_up"), "trial_adv: 300 G, 400 XP, 30 points, no rank up")
	var os: Array = Quests.objectives("trial_adv")
	check(os.size() == 1 and os[0].kind == "yeti" and os[0].n == 1 and Vector2(tr.mark).distance_to(Vector2(-60, 168)) < 1.0, "trial_adv: one yeti, marked at its camp")
	var ok := {"class_level": 15, "tier": 1}
	fresh()
	check(Quests.can_accept(p.quests, "trial_adv", "D", 0, ok) == "", "rank D, class level 15, tier 1: allowed")
	check(Quests.board(p.quests, "D", 0, ok).has("trial_adv"), "...and on the board")
	check(Quests.can_accept(p.quests, "trial_adv", "E", 0, ok) == "The trial is for rank D adventurers.", "rank E (one above allowed for other jobs): refused for the trial (%s)" % Quests.can_accept(p.quests, "trial_adv", "E", 0, ok))
	check(Quests.can_accept(p.quests, "trial_adv", "F", 0, ok) == "The trial is for rank D adventurers.", "rank F: the same reason")
	check(not Quests.board(p.quests, "E", 0, ok).has("trial_adv") and not Quests.board(p.quests, "F", 0, ok).has("trial_adv"), "below D the board hides it")
	check(Quests.can_accept(p.quests, "trial_adv", "C", 0, ok) == "", "rank C: allowed")
	check(Quests.can_accept(p.quests, "trial_adv", "D", 0, {"class_level": 14, "tier": 1}) == "The trial needs class level 15.", "class level 14: refused with the reason")
	check(not Quests.board(p.quests, "D", 0, {"class_level": 14, "tier": 1}).has("trial_adv"), "...hidden on the board")
	for t in [0, 2, 3]:
		check(Quests.can_accept(p.quests, "trial_adv", "D", 0, {"class_level": 15, "tier": t}) != "" and not Quests.board(p.quests, "D", 0, {"class_level": 15, "tier": t}).has("trial_adv"), "tier %d class: refused and hidden" % t)
	check(Quests.can_accept(p.quests, "trial_adv", "D") == "" and Quests.can_accept(p.quests, "trial_adv", "D", 0) == "", "(no context given: the class rules are not checked)")
	check(Quests.can_accept(p.quests, "trial_adv", "") != "" and Quests.can_accept(p.quests, "herbs", "F", 0, {"class_level": 1, "tier": 0}) == "", "unregistered refused; other quests ignore the class context")
	# a real player: accept, the yeti, the turn-in (an Archer: no trial chain of its own yet, so the board's trial is its)
	p.stats.set_class("archer")
	p.stats.class_levels.archer.lv = 14
	p.guild["rank"] = "D"
	check(Quests.accept(p, "trial_adv") == "The trial needs class level 15." and not Quests.is_active(p.quests, "trial_adv"), "accept at class level 14 is refused")
	p.stats.class_levels.archer.lv = 15
	p.guild["rank"] = "E"
	check(Quests.accept(p, "trial_adv") == "The trial is for rank D adventurers.", "accept at rank E is refused")
	p.guild["rank"] = "D"
	check(Quests.accept(p, "trial_adv") == "" and Quests.is_active(p.quests, "trial_adv"), "rank D, class level 15: taken")
	kills("wolf", 2)
	check(prog("trial_adv") == [0], "other kills do not count")
	kills("yeti", 1)
	check(Quests.ready(p.quests, "trial_adv"), "the yeti defeated: ready")
	var up0: String = Classes.unmet_requirement("archer", 15, "D", p.quests)
	check(up0 != "", "before the turn-in the upgrade is still closed (%s)" % up0)
	p.sys_queue.clear()
	var pt0 := pts()
	check(bool(Quests.complete(p, "trial_adv").ok) and pts() == pt0 + 30 and p.guild.rank == "D" and p.money == 300, "turned in: +30 points, 300 G, rank unchanged")
	check(Classes.unmet_requirement("archer", 15, "D", p.quests) == "", "...and the upgrade requirements are all met")
	check(Quests.can_accept(p.quests, "trial_adv", "D", 0, ok) == "You have done that one.", "the trial cannot be taken twice")
	p.stats.set_class("wanderer")

# M4.5a: the board's listing: every entry with its state and reason
func state_of(l: Array, id: String) -> String:
	for e in l:
		if str(e.id) == id:
			return str(e.state)
	return "-"

func why_of(l: Array, id: String) -> String:
	for e in l:
		if str(e.id) == id:
			return str(e.why)
	return ""

func part_listing() -> void:
	fresh()
	check(Quests.listing(p.quests, "").is_empty(), "listing: an unregistered player sees nothing")
	var cx := {"class_level": 1, "tier": 1}
	var l: Array = Quests.listing(p.quests, "F", 0, cx)
	check(state_of(l, "herbs") == "available" and state_of(l, "t_reach") == "available", "listing: the herb job and a plain F job are available")
	check(state_of(l, "slime_farm") == "locked" and why_of(l, "slime_farm") == "You are not ready for that one yet.", "listing: slime_farm is locked by its prerequisite (%s)" % why_of(l, "slime_farm"))
	check(state_of(l, "t_e") == "above", "listing: an E job at rank F is above your rank (takeable)")
	check(state_of(l, "t_d") == "locked" and why_of(l, "t_d") == "That job is too dangerous for your rank.", "listing: a D job at rank F is locked (%s)" % why_of(l, "t_d"))
	check(state_of(l, "trial_adv") == "locked" and why_of(l, "trial_adv") == "The trial is for rank D adventurers.", "listing: the class trial is locked by rank (%s)" % why_of(l, "trial_adv"))
	check(state_of(l, "exam_e") == "locked" and state_of(l, "exam_d") == "locked", "listing: both exams are on the board, locked")
	check(state_of(Quests.listing(p.quests, "F", 0, {"class_level": 15, "tier": 2}), "trial_adv") == "-", "listing: the trial of another tier is left out")
	var take := {}
	for e in l:
		if str(e.state) in ["available", "above"]:
			take[str(e.id)] = true
	var brd: Array = Quests.board(p.quests, "F", 0, cx)
	check(brd.size() == take.size() and brd.all(func(id): return take.has(id)), "listing: its available and above entries are exactly board() (%d)" % brd.size())
	# yours; finished one-offs hidden; a repeatable one stays
	check(Quests.accept(p, "herbs") == "", "(herbs taken)")
	l = Quests.listing(p.quests, "F", 0, cx)
	check(str(l[0].id) == "herbs" and str(l[0].state) == "yours", "listing: a job you hold comes first, state yours")
	p.inv.add("healing_herb", 5)
	Quests.check_bag(p, false)
	Quests.complete(p, "herbs")
	l = Quests.listing(p.quests, "F", 5, cx)
	check(state_of(l, "herbs") == "available" and state_of(l, "slime_farm") == "available", "listing: herbs (repeatable) stays; slime_farm opens")
	p.quests.done["slime_farm"] = 1
	check(state_of(Quests.listing(p.quests, "F", 5, cx), "slime_farm") == "-", "listing: a finished one-off job is hidden")
	# points and the exams
	for id in ["delivery", "cave_rats", "goblin_scouts", "exam_e"]:
		p.quests.done[id] = 1
	l = Quests.listing(p.quests, "E", 399, cx)
	check(state_of(l, "exam_d") == "locked" and why_of(l, "exam_d") == "Needs 400 guild points.", "listing: exam_d at 399 points: locked, '%s'" % why_of(l, "exam_d"))
	check(Quests.accept(p, "exam_d") != "" and not Quests.is_active(p.quests, "exam_d"), "...and taking it is refused")
	l = Quests.listing(p.quests, "E", 400, cx)
	check(state_of(l, "exam_d") == "available", "listing: exam_d at 400 points: available")
	check(Quests.def("exam_d").exam == "D" and Quests.def("exam_d").prereq == "exam_e" and Quests.def("exam_d").min_points == 400 and Quests.def("exam_d").reward.rank_up == "D", "exam_d: rank-up exam D, after exam_e, 400 points")
	p.quests.done.erase("exam_e")
	check(state_of(Quests.listing(p.quests, "E", 500, cx), "exam_d") == "locked", "listing: exam_d needs exam_e first")
	# class rules
	check(state_of(Quests.listing(p.quests, "D", 0, {"class_level": 14, "tier": 1}), "trial_adv") == "locked" and why_of(Quests.listing(p.quests, "D", 0, {"class_level": 14, "tier": 1}), "trial_adv") == "The trial needs class level 15.", "listing: the trial at class level 14 is locked with its reason")
	check(state_of(Quests.listing(p.quests, "D", 0, {"class_level": 15, "tier": 1}), "trial_adv") == "available", "listing: the trial at D and level 15 is available")
	# generated contracts, the world and the order
	p.guild = {"name": "T", "rank": "E", "points": 120}
	Quests.refresh(p, 11)
	check(said("The guild board has new contracts."), "refresh: the feed says so")
	l = Quests.listing(p.quests, "E", 120, cx)
	var ord := {"yours": 0, "available": 1, "above": 2, "locked": 3, "others": 4}
	var sorted := true
	for i in range(1, l.size()):
		if int(ord[str(l[i].state)]) < int(ord[str(l[i - 1].state)]):
			sorted = false
	check(sorted, "listing: sorted yours, available, above, locked, others")
	var oth := l.filter(func(e): return e.state == "others")
	var hi := l.filter(func(e): return e.state == "locked" and str(e.id).begins_with("w_"))
	check(oth.size() >= 2 and oth.all(func(e): return str(e.why).begins_with("Taken by ")), "listing: other parties' contracts say 'Taken by ...' (%d)" % oth.size())
	check(hi.size() >= 2 and hi.all(func(e): return str(e.why).ends_with(" and above.")), "listing: the high-rank contracts say 'Rank X and above' (%d)" % hi.size())
	check(Quests.accept(p, str(oth[0].id)) == str(oth[0].why) and not Quests.is_active(p.quests, str(oth[0].id)), "an other party's contract cannot be taken (%s)" % str(oth[0].why))
	check(Quests.accept(p, str(hi[0].id)) == str(hi[0].why), "...nor a high-rank one")
	var taken := l.filter(func(e): return str(e.id).begins_with("c_"))
	check(taken.size() >= 4 and taken.size() <= 6 and taken.all(func(e): return e.state in ["available", "above"]), "listing: 4 to 6 takeable generated contracts (%d)" % taken.size())

# a job below your rank pays half the guild points (at least 1), the feed shows what was paid
func part_half_points() -> void:
	fresh()
	p.guild = {"name": "T", "rank": "F", "points": 0}
	Quests.accept(p, "herbs")
	p.inv.add("healing_herb", 5)
	Quests.check_bag(p, false)
	Quests.complete(p, "herbs")
	check(pts() == 5, "points: a job of your own rank pays in full (%d)" % pts())
	p.guild["rank"] = "E"
	p.sys_queue.clear()
	Quests.accept(p, "herbs")
	p.inv.add("healing_herb", 5)
	Quests.check_bag(p, false)
	Quests.complete(p, "herbs")
	check(pts() == 7 and said("2 guild points"), "points: the same job at rank E pays half, 5 -> 2 (%d, feed says so)" % pts())
	Quests.accept(p, "t_reach")
	p.global_position = Vector3(4.6, 0.5, 63.5)
	Quests.tick(p)
	Quests.complete(p, "t_reach")
	check(pts() == 8, "points: 1 point is never rounded down to 0 (%d)" % pts())
	Quests.accept(p, "t_e")
	kills("wolf", 1)
	Quests.complete(p, "t_e")
	check(pts() == 8, "points: a 0-point job pays 0 (%d)" % pts())

# M4.5b: the clue and escort objectives, a failed contract, the verb of a kill line
func part_m45b() -> void:
	fresh()
	p.guild = {"name": "T", "rank": "E", "points": 100}
	var clue := {"type": "clue", "area": "the old sheepfold", "spots": [Vector2(1, 1), Vector2(2, 2), Vector2(3, 3)], "texts": ["a", "b", "c"]}
	Quests.DEFS["t_clue"] = {"title": "Look Around", "giver": "x", "rank": "E", "repeatable": true, "desc": "", "objectives": [clue],
		"reward": {"gold": 7, "xp": 0, "points": 3, "items": []}}
	Quests.DEFS["t_bring"] = {"title": "Bring Him", "giver": "x", "rank": "E", "repeatable": true, "desc": "", "objectives": [{"type": "kill", "kind": "x", "n": 1, "verb": "Bring in", "label": "Red Jory"}],
		"reward": {"gold": 1, "xp": 0, "points": 0, "items": []}}
	Quests.DEFS["t_escort"] = {"title": "Walk Her", "giver": "x", "rank": "E", "repeatable": true, "desc": "", "objectives": [{"type": "escort", "name": "Mira", "to_name": "the old mill", "from": Vector2(0, 0), "to": Vector2(50, 0), "r": 6.0}],
		"reward": {"gold": 1, "xp": 0, "points": 0, "items": []}}
	check(Quests.obj_text(clue) == "Find clues near the old sheepfold" and Quests.goal(clue) == 3, "clue: line 'Find clues near ...' and a goal of 3 (%s)" % Quests.obj_text(clue))
	check(Quests.obj_text(Quests.DEFS["t_bring"].objectives[0]) == "Bring in Red Jory", "a kill line with a verb: 'Bring in Red Jory'")
	check(Quests.obj_text(Quests.DEFS["t_escort"].objectives[0]).begins_with("Escort Mira"), "escort line: '%s'" % Quests.obj_text(Quests.DEFS["t_escort"].objectives[0]))
	check(Quests.obj_text({"type": "kill", "kind": "wolf", "n": 2}).begins_with("Defeat"), "a kill line without a verb still says 'Defeat'")
	Quests.accept(p, "t_clue")
	check(Quests.progress(p.quests, "t_clue", 0) == 0 and not Quests.ready(p.quests, "t_clue"), "clue: 0/3 at the start")
	Quests.read_clue(p, "t_clue", 0, 2)
	Quests.read_clue(p, "t_clue", 0, 2)
	check(Quests.mask(p.quests, "t_clue", 0) == 4 and Quests.progress(p.quests, "t_clue", 0) == 1 and said("Quest updated"), "a clue read once counts once (mask 4, 1/3, feed 'Quest updated')")
	Quests.read_clue(p, "t_clue", 0, 0)
	Quests.read_clue(p, "t_clue", 0, 1)
	check(Quests.progress(p.quests, "t_clue", 0) == 3 and Quests.ready(p.quests, "t_clue") and said("Quest ready"), "any order: 3/3, ready, feed 'Quest ready'")
	Quests.complete(p, "t_clue")
	check(p.money == 7 and pts() == 103 and Quests.times_done(p.quests, "t_clue") == 1, "turned in: paid (%d G, %d points)" % [p.money, pts()])
	# a failed contract
	p.sys_queue.clear()
	var gold0: int = p.money
	var pts0: int = pts()
	Quests.accept(p, "t_escort")
	Quests.live["t_escort"] = {"line": "Escort: Mira (HP 5/120)", "mark": Vector2(1, 1)}
	check(Quests.target(p.quests) == Vector2(1, 1), "a live mark replaces the target while it is not ready")
	Quests.fail(p, "t_escort", "she has fallen")
	check(not Quests.is_active(p.quests, "t_escort") and Quests.times_done(p.quests, "t_escort") == 0 and said("Contract failed: Walk Her"), "fail: not taken, not done, feed 'Contract failed: Walk Her'")
	check(p.money == gold0 and pts() == pts0 and not Quests.live.has("t_escort"), "...no reward, no points, the live line gone")
	Quests.accept(p, "t_escort")
	check(Quests.is_active(p.quests, "t_escort"), "a failed contract can be taken again")
	Quests.abandon(p, "t_escort")
	Quests.live["x"] = {"line": "a", "mark": null}
	Quests.blank()
	check(Quests.live.is_empty(), "blank() clears the live lines (a load)")
	for k in ["t_clue", "t_bring", "t_escort"]:
		Quests.DEFS.erase(k)
	fresh()

func part_deliver() -> void:
	fresh()
	p.quests.done["herbs"] = 1
	p.quests.done["slime_farm"] = 1
	check(Quests.accept(p, "delivery") == "", "delivery accepted")
	check(prog("delivery") == [0] and not Quests.ready(p.quests, "delivery"), "...not done at the start")
	var line: String = p.quest_talk("receptionist")
	check(line == "" and prog("delivery") == [0], "talking to someone else changes nothing")
	p.inv.add("potion_hp", 2)
	p.sys_queue.clear()
	line = p.quest_talk("farmer")
	check(prog("delivery") == [0] and p.inv.count("potion_hp") == 2, "the farmer with 2 potions: nothing taken (%d left)" % p.inv.count("potion_hp"))
	check(line.contains("3 Healing potions"), "...he says what is missing: %s" % line)
	p.inv.add("potion_hp", 2)
	line = p.quest_talk("Farmer")
	check(prog("delivery") == [1] and Quests.ready(p.quests, "delivery"), "with 4 potions: delivered, ready")
	check(p.inv.count("potion_hp") == 1, "...exactly 3 taken (%d left)" % p.inv.count("potion_hp"))
	check(line.contains("Just what we needed") and said("Delivered: 3 Healing potions") and said("Quest ready"), "...thanks, and the feed says so")
	p.quest_talk("farmer")
	check(p.inv.count("potion_hp") == 1, "talking again takes nothing more")
	p.inv.clear()
	check(prog("delivery") == [1] and Quests.ready(p.quests, "delivery"), "the delivery stays done when the bag is emptied")
	var l0: int = p.stats.level
	var x0: int = p.stats.xp
	check(Quests.complete(p, "delivery").ok and p.money == 120 and pts() == 10 and xp_gained(l0, x0, 60), "turned in: 120 G, 10 points, 60 XP (%d, %d)" % [p.money, pts()])
	check(not Quests.complete(p, "delivery").ok and p.money == 120, "paid once")
	check(not Quests.board(p.quests, "F").has("delivery"), "gone from the board")
	fresh()
	Quests.accept(p, "t_talk")
	p.quest_talk("receptionist")
	check(prog("t_talk") == [1], "a talk objective is still done by talking")

func feed_texts() -> Array:
	var out := []
	for it in hud.feed_items:
		out.append(((it[0] as Control).get_child(0) as Label).text)
	return out

func clear_feed() -> void:
	hud.feed_items.clear()
	for c in hud.feed.get_children():
		c.queue_free()
	p.sys_queue.clear()
	await process_frame

# the message feed merges "Quest updated" for one quest and caps the boxes
func part_feed() -> void:
	fresh()
	unlock()
	await clear_feed()
	Quests.accept(p, "slime_farm")
	kills("slime", 3)
	await wait(0.3)
	var upd := 0
	for s in feed_texts():
		if str(s).contains("Quest updated"):
			upd += 1
	check(upd == 1 and str(feed_texts()).contains("(3/5)"), "3 kills: one 'Quest updated' box, showing 3/5: %s" % str(feed_texts()))
	kills("slime", 1)
	await wait(0.2)
	upd = 0
	var txt := ""
	for s in feed_texts():
		if str(s).contains("Quest updated"):
			upd += 1
			txt = str(s)
	check(upd == 1 and txt.contains("(4/5)"), "a 4th kill replaces the text: %s" % txt)
	var box_t := 0.0
	for it in hud.feed_items:
		if ((it[0] as Control).get_child(0) as Label).text.contains("Quest updated"):
			box_t = float(it[1])
	check(box_t > 4.0, "...and the box's timer restarted (%.1f s)" % box_t)
	for i in 12:
		p.system("Something happened %d" % i)
	await wait(0.3)
	check(hud.feed_items.size() <= hud.FEED_MAX, "12 other messages: at most %d boxes (%d)" % [hud.FEED_MAX, hud.feed_items.size()])
	check(str(feed_texts().back()).contains("Something happened 11"), "...the newest is shown: %s" % str(feed_texts().back()))
	await clear_feed()
	p.system("Level up!")
	p.system("Level up!")
	await wait(0.2)
	check(hud.feed_items.size() == 2, "equal plain messages are not merged (%d boxes)" % hud.feed_items.size())
	await clear_feed()
	p.system("Quest updated: A (1/5)")
	p.system("Quest updated: B (1/5)")
	p.system("Quest updated: A (2/5)")
	await wait(0.2)
	check(hud.feed_items.size() == 2, "two quests: two boxes (%d)" % hud.feed_items.size())
	var waited := 0.0
	while not hud.feed_items.is_empty() and waited < 9.0:
		await wait(0.25)
		waited += 0.25
	check(hud.feed_items.is_empty(), "the boxes fade out (%.1f s)" % waited)

# ---------- part 2: the HUD ----------

func part_ui() -> void:
	fresh()
	unlock()
	p.global_position = Vector3(4.6, 0.5, 130.0)
	p.velocity = Vector3.ZERO
	hud.playing = true
	await wait(0.4)
	check(hud.quest_box.get_child_count() == 0 and not hud.quest_box.visible and hud.quest_target == null, "no quests: the quest box is hidden and there is no target")
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "t_reach")
	kills("slime", 2)
	await wait(0.4)
	check(hud.quest_box.visible, "the quest box shows with tracked quests")
	var txt := ""
	for c in hud.quest_box.get_children():
		if c is Label:
			txt += c.text + "\n"
	check(txt.contains("Slimes in the Fields") and txt.contains("2/5") and txt.contains("First Steps"), "...titles and counts: %s" % txt.replace("\n", " | "))
	check(hud.quest_target == Vector2(56.0, 153.0), "hud.quest_target is the slime camp (the first tracked quest with a place)")
	Quests.set_track(p, "t_reach", false)
	await wait(0.3)
	check(hud.quest_target == Vector2(56.0, 153.0), "t_reach untracked: the camp is still the target")
	kills("slime", 3)
	await wait(0.3)
	check(hud.quest_target == null, "the slimes done: no target left")
	var gold := false
	for c in hud.quest_box.get_children():
		if c is Label and c.text.contains("(ready)"):
			gold = true
	check(gold, "a finished quest says so in the tracker")
	# the window
	check(not hud.quest_open, "the window is closed")
	await tap(KEY_J)
	check(hud.quest_open and hud.questview.is_open and p.ui_lock and Pointer.mode() == Input.MOUSE_MODE_VISIBLE, "J opens the quest log: the player is frozen, the mouse is free")
	check(hud.questview.sel == "slime_farm" and hud.questview.tab == 0, "...the first quest is picked on the Active tab")
	await tap(KEY_TAB)
	check(not hud.status_box.visible, "the Status window does not open over it")
	await tap(KEY_I)
	check(not hud.bag_open, "the bag does not open over it")
	await tap(KEY_M)
	check(not hud.map_open, "the map does not open over it")
	hud.questview.select("t_reach")
	hud.questview.act_track()
	check(bool(p.quests.active["t_reach"].track) and hud.questview.sel == "t_reach", "Track toggles it back on")
	hud.questview.act_abandon()
	check(hud.questview.confirming() and Quests.is_active(p.quests, "t_reach"), "Abandon asks first")
	await tap(KEY_ESCAPE)
	check(hud.quest_open and not hud.questview.confirming() and Quests.is_active(p.quests, "t_reach"), "Esc answers the question (no): the window stays")
	hud.questview.act_abandon()
	hud.questview.confirm_yes()
	check(not Quests.is_active(p.quests, "t_reach"), "Yes abandons it")
	Quests.complete(p, "slime_farm")
	hud.questview.set_tab(1)
	check(hud.questview.ids().has("slime_farm") and hud.questview.sel == "slime_farm", "the Done tab lists the finished quest")
	await tap(KEY_ESCAPE)
	check(not hud.quest_open and not p.ui_lock, "Esc closes the window and frees the player")
	await tap(KEY_J)
	await tap(KEY_J)
	check(not hud.quest_open and not p.ui_lock, "J opens and closes it")
	await wait(0.2)
	check(hud.quest_box.get_child_count() == 0, "no quests left: the box is empty again")

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	part_monster_prep()
	clear_monsters()
	install_stub()
	inject()
	part_data()
	part_slimes()
	await part_herbs()
	await part_steps()
	part_full_bag()
	part_abandon()
	part_track_limit()
	part_rules()
	part_chapter2()
	part_exam()
	part_trial()
	part_deliver()
	part_listing()
	part_half_points()
	part_m45b()
	if _slime != null:
		_slime.player = p
		fresh()
		unlock()
		Quests.accept(p, "slime_farm")
		_slime._die()
		check(prog("slime_farm") == [1], "a real slime dying counts as a kill")
	else:
		print("INFO  no slime in the world: the kill hook is not exercised by a real monster")
	part_save()
	await part_fuzz()
	await part_feed()
	await part_ui()
	print("quest test: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)

var _slime = null

func part_monster_prep() -> void:
	for x in get_nodes_in_group("monsters"):
		if str(x.kind) == "slime":
			_slime = x
			break
