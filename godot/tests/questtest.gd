extends SceneTree
# Windowed (it needs the game's player, bag and HUD): the quest engine (quests.gd) and its window. Part 1 is rules: each of the three test quests
# accepted, progressed, finished and paid exactly once (gold, XP, guild points, items; the herbs taken as a turn-in), a full bag refusing the
# reward, abandoning, the places and the bag re-checked on a timer, a save and reload in the middle of quests, an old save with no quests, and a
# fuzz of random events against invariants and a shadow count. Part 2 is the HUD: the tracker, the map target, the J window with real keys.
# Run: godot --path godot -s res://tests/questtest.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Items := preload("res://scripts/items.gd")
const SaveGame := preload("res://scripts/savegame.gd")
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
	for id in ["slime_farm", "herbs", "first_steps"]:
		check(Quests.has(id) and Quests.title(id) != "" and Quests.objectives(id).size() > 0, "%s is defined with objectives" % id)
	check(Quests.goal(Quests.objectives("slime_farm")[0]) == 5, "slime_farm: 5 kills")
	check(Quests.goal(Quests.objectives("herbs")[0]) == 5 and Items.has("healing_herb") and Items.usable("healing_herb"), "herbs: 5 herbs, and the healing herb is a usable item")
	check(Quests.objectives("first_steps")[0].at.distance_to(Vector2(4.6, 63.5)) < 0.01, "first_steps: the signpost")
	check(Quests.obj_text(Quests.objectives("slime_farm")[0]) == "Defeat 5 Slimes", "objective text: %s" % Quests.obj_text(Quests.objectives("slime_farm")[0]))
	check(Quests.can_accept(Quests.blank(), "nope") != "", "an unknown quest cannot be taken")

func part_slimes() -> void:
	fresh()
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
	Quests.accept(p, "first_steps")
	await wait(0.4)
	check(prog("first_steps") == [0], "first_steps: not reached at the start (%s)" % str(p.global_position))
	check(Quests.target(p.quests) == Vector2(4.6, 63.5), "the quest target is the signpost")
	p.global_position = Vector3(4.6, 0.5, 80.0)
	await wait(0.6)
	check(prog("first_steps") == [0], "20 m away is not reached")
	p.global_position = Vector3(5.0, 0.5, 62.0)
	p.velocity = Vector3.ZERO
	await wait(0.7)
	check(prog("first_steps") == [1] and Quests.ready(p.quests, "first_steps"), "near the signpost: reached")
	check(Quests.target(p.quests) == null, "...no target left")
	p.global_position = Vector3(4.6, 0.5, 120.0)
	await wait(0.6)
	check(prog("first_steps") == [1], "leaving does not undo it")
	Quests.complete(p, "first_steps")
	check(p.money == 10 and pts() == 1 and Quests.times_done(p.quests, "first_steps") == 1, "paid 10 G and 1 point")

func part_full_bag() -> void:
	fresh()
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
	Quests.accept(p, "slime_farm")
	kills("slime", 2)
	check(Quests.abandon(p, "slime_farm") and not Quests.is_active(p.quests, "slime_farm"), "abandoned")
	check(p.money == 0 and pts() == 0 and Quests.times_done(p.quests, "slime_farm") == 0, "...nothing paid, not done")
	check(not Quests.abandon(p, "slime_farm"), "...a quest that is not taken cannot be abandoned")
	Quests.accept(p, "slime_farm")
	check(prog("slime_farm") == [0], "taken again it starts from 0")
	Quests.accept(p, "first_steps")
	Quests.set_track(p, "first_steps", false)
	check(Quests.tracked(p.quests) == ["slime_farm"], "an untracked quest leaves the tracker list")

func part_track_limit() -> void:
	fresh()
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
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "herbs")
	Quests.accept(p, "first_steps")
	Quests.set_track(p, "first_steps", false)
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
	check(not bool(p.quests.active["first_steps"].track), "...the track flag kept")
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
	d["quests"] = {"active": {"slime_farm": {"progress": [99, 4]}, "ghost": {"progress": [1]}, "herbs": {"progress": "x"}}, "done": {"first_steps": 1, "ghost": 3, "herbs": -2}}
	f2 = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	SaveGame.load_into(p)
	check(prog("slime_farm") == [5] and prog("herbs") == [0] and not p.quests.active.has("ghost") and p.quests.done == {"first_steps": 1}, "a damaged record is made to fit: %s" % JSON.stringify(p.quests))

# a long run of random events against invariants and a shadow count of a slime hunt
func part_fuzz() -> void:
	fresh()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217
	var ids := ["slime_farm", "herbs", "first_steps"]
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
	Quests.accept(p, "slime_farm")
	var n := 0
	for i in 200:
		if rng.randi() % 2 == 0:
			p.quest_kill("slime")
			n += 1
		else:
			p.quest_kill("wolf")
	check(prog("slime_farm") == [mini(n, 5)], "slime hunt shadow: %d kills -> %s" % [n, str(prog("slime_farm"))])

# ---------- part 2: the HUD ----------

func part_ui() -> void:
	fresh()
	p.global_position = Vector3(4.6, 0.5, 130.0)
	p.velocity = Vector3.ZERO
	hud.playing = true
	await wait(0.4)
	check(hud.quest_box.get_child_count() == 0 and not hud.quest_box.visible and hud.quest_target == null, "no quests: the quest box is hidden and there is no target")
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "first_steps")
	kills("slime", 2)
	await wait(0.4)
	check(hud.quest_box.visible, "the quest box shows with tracked quests")
	var txt := ""
	for c in hud.quest_box.get_children():
		if c is Label:
			txt += c.text + "\n"
	check(txt.contains("Slimes in the Fields") and txt.contains("2/5") and txt.contains("First Steps"), "...titles and counts: %s" % txt.replace("\n", " | "))
	check(hud.quest_target == Vector2(4.6, 63.5), "hud.quest_target is the signpost")
	Quests.set_track(p, "first_steps", false)
	await wait(0.3)
	check(hud.quest_target == null, "untracked: no target")
	kills("slime", 3)
	await wait(0.3)
	var gold := false
	for c in hud.quest_box.get_children():
		if c is Label and c.text.contains("(ready)"):
			gold = true
	check(gold, "a finished quest says so in the tracker")
	# the window
	check(not hud.quest_open, "the window is closed")
	await tap(KEY_J)
	check(hud.quest_open and hud.questview.is_open and p.ui_lock and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "J opens the quest log: the player is frozen, the mouse is free")
	check(hud.questview.sel == "slime_farm" and hud.questview.tab == 0, "...the first quest is picked on the Active tab")
	await tap(KEY_TAB)
	check(not hud.status_box.visible, "the Status window does not open over it")
	await tap(KEY_I)
	check(not hud.bag_open, "the bag does not open over it")
	await tap(KEY_M)
	check(not hud.map_open, "the map does not open over it")
	hud.questview.select("first_steps")
	hud.questview.act_track()
	check(bool(p.quests.active["first_steps"].track) and hud.questview.sel == "first_steps", "Track toggles it back on")
	hud.questview.act_abandon()
	check(hud.questview.confirming() and Quests.is_active(p.quests, "first_steps"), "Abandon asks first")
	await tap(KEY_ESCAPE)
	check(hud.quest_open and not hud.questview.confirming() and Quests.is_active(p.quests, "first_steps"), "Esc answers the question (no): the window stays")
	hud.questview.act_abandon()
	hud.questview.confirm_yes()
	check(not Quests.is_active(p.quests, "first_steps"), "Yes abandons it")
	Quests.complete(p, "slime_farm")
	hud.questview.set_tab(1)
	check(hud.questview.ids() == ["slime_farm"] and hud.questview.sel == "slime_farm", "the Done tab lists the finished quest")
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
	part_data()
	part_slimes()
	await part_herbs()
	await part_steps()
	part_full_bag()
	part_abandon()
	part_track_limit()
	if _slime != null:
		_slime.player = p
		fresh()
		Quests.accept(p, "slime_farm")
		_slime._die()
		check(prog("slime_farm") == [1], "a real slime dying counts as a kill")
	else:
		print("INFO  no slime in the world: the kill hook is not exercised by a real monster")
	part_save()
	await part_fuzz()
	await part_ui()
	print("quest test: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)

var _slime = null

func part_monster_prep() -> void:
	for x in get_nodes_in_group("monsters"):
		if str(x.kind) == "slime":
			_slime = x
			break
