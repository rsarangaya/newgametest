extends "res://tests/classquesttest.gd"
const Arts := preload("res://scripts/arts.gd")
# The Archer's and Acolyte's class quests (M4.8b) with real keys: Wren's range and the poachers (both endings), Sister Maren's bell, the
# pilgrim's walk and the charm (both endings, the cairn and the letter), refusals, save and load at each step, abandoning, a fallen pilgrim.
# Run: bash tools/test.sh classquest2test

var rng_node: Node
var base_heal := 0.0

func boot(load_save := false) -> void:
	await super.boot(load_save)
	rng_node = main.range_node

func mentor(id: String) -> Node3D:
	if id == "maren":
		return I.rooms.church.maren
	return folk.folk[id]

func go_to(id: String) -> void:
	if id == "maren":
		await enter("church")
		var s := mentor(id)
		var r: Dictionary = I.rooms.church
		var from: Vector3 = s.global_position + (r.node as Node3D).global_transform.basis * Vector3(-1.7, 0, -0.6)
		await put(from, s.global_position)
		return
	await leave()
	var at: Vector3 = mentor("wren").global_position
	await put(at + Vector3(1.9, 0, 0.3), at)

func become(cls: String, lv: int, rank := "F") -> void:
	await super.become(cls, lv, rank)
	if cls == "archer":
		p.eq.slots.main = "wooden_bow"
		p.eq.slots.off = ""
	p.refresh_gear()
	p.stats.full()
	p.quest_rev += 1
	await frames(5)

func save_copy() -> PackedByteArray:
	check(SaveGame.save(p), "saved for the other ending")
	return FileAccess.get_file_as_bytes(SaveGame.PATH)

func restore(data: PackedByteArray) -> void:
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	await boot(true)
	await frames(40)

func wait_for_step(id: String, i: int) -> bool:
	return await until(func() -> bool: return step(id) == i, 900)

func feed_has(text: String) -> bool:
	return hud.feed_items.any(func(it): return ((it[0] as Control).get_child(0) as Label).text.contains(text)) \
			or p.sys_queue.any(func(s): return str(s).contains(text))

func press(action_key: Key) -> void:
	await tap(action_key)
	await frames(10)

# ---------- Wren's range ----------

# the camera put on `at` (the crosshair is the screen's middle)
func aim_at(at: Vector3) -> void:
	for k in 5:
		var cam := root.get_camera_3d()
		var d := at - cam.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await frames(8)

func to_fire_line(i := 0) -> void:
	var spot: Vector3 = ClassQ.TARGETS[i]
	await put(at2(ClassQ.FIRE_AT + Vector2(0.9, 0.0)), at2(Vector2(spot.x, spot.y)))

func shoot(at: Vector3) -> void:
	await aim_at(at)
	p.stats.full()
	key(KEY_F, true)                                        # the range is 12-20 m off: a full draw (a tap falls short)
	await until(func() -> bool: return p.atk_kind == "shot" and p.atk_t >= 0.85, 600)
	key(KEY_F, false)
	await frames(75)

func start_round() -> bool:
	await go_to("wren")
	if not await talk():
		return false
	check(options() == ["Start a round", "Not yet"], "Wren offers a round (%s)" % str(options()))
	await tap(KEY_1)
	var ok := await until(func() -> bool: return rng_node.state == "round", 600)
	rng_node.still = true
	return ok

func shoot_all(n := 5) -> void:
	for i in n:
		var tg: Node3D = rng_node.targets[i]
		for tries in 3:
			if not tg.is_in_group("arrow_targets"):
				break
			await shoot(tg.global_position + Vector3.UP * 1.2)

func wren_part1() -> void:
	await boot()
	await become("archer", 4)
	check((await hear("wren")).contains("Come back at class level 5."), "class level 4: refused with the reason")
	await become("archer", 5)
	await go_to("wren")
	check(await talk() and options() == ["Accept", "Not now"], "Wren offers the job (%s)" % str(options()))
	check(p.relations.has("wren"), "she is in Relationships from the first words")
	await layout(mentor("wren"), 1.7, "wren offer")
	await tap(KEY_1)
	check(Quests.is_active(p.quests, "one_arrow_1") and step("one_arrow_1") == 0, "accepted")
	await shut()
	check(get_nodes_in_group("arrow_targets").is_empty(), "no targets before a round")
	check(await start_round() and rng_node.targets.size() == 5, "five targets stand once the round starts")
	await frames(30)
	check(str(Quests.live.get("one_arrow_1", {}).get("line", "")).contains("0:"), "the tracker shows hits and time (%s)" % str(Quests.live.get("one_arrow_1", {}).get("line", "")))
	await to_fire_line(0)
	var tg: Node3D = rng_node.targets[0]
	# a blow with the bow and a spell do not count
	await put(tg.global_position + Vector3(1.1, 0, 0), tg.global_position)
	await tap(KEY_V)
	await frames(60)
	check(rng_node.hits == 0, "a blow with the bow does not count (%d)" % rng_node.hits)
	await to_fire_line(0)
	await aim_at(tg.global_position + Vector3.UP * 1.2)
	p._bolt("arcane", 1.0, Callable())
	await frames(90)
	check(rng_node.hits == 0, "a spell does not count")
	await shoot(tg.global_position + Vector3.UP * 1.2)
	check(rng_node.hits == 1 and not tg.is_in_group("arrow_targets"), "an arrow counts, the target falls (%d)" % rng_node.hits)
	rng_node.t_left = 0.05
	await frames(30)
	check(rng_node.state == "" and rng_node.targets.is_empty() and get_nodes_in_group("arrow_targets").is_empty(), "time out: the round ends")
	check(step("one_arrow_1") == 0 and feed_has("Not bad. Again?"), "the step stays, 'Not bad. Again?'")
	check(await start_round() and rng_node.hits == 0 and rng_node.targets.size() == 5, "talking again: a fresh round (hits %d)" % rng_node.hits)
	await tap(KEY_TAB)
	await frames(10)
	check(rng_node.state == "" , "opening a window ends the round")
	await tap(KEY_TAB)
	await frames(10)
	check(await start_round(), "a round again")
	await put(at2(ClassQ.FIRE_AT + Vector2(33.0, 0.0)), at2(ClassQ.FIRE_AT))
	await frames(10)
	check(rng_node.state == "", "walking off ends the round")
	check(await start_round(), "a round again")
	await enter("inn")
	await frames(10)
	check(rng_node.state == "" and get_nodes_in_group("arrow_targets").is_empty(), "going indoors ends the round")
	await leave()
	check(await start_round(), "a round again")
	p.take_hit(99999.0, false, p.global_position, null)
	await frames(10)
	check(p.dead_t < 0.0 or rng_node.state == "", "dying ends the round")
	await until(func() -> bool: return p.dead_t < 0.0, 2000)
	check(await start_round(), "a round again")
	await reload("mid round")
	check(step("one_arrow_1") == 0 and rng_node.state == "" and get_nodes_in_group("arrow_targets").is_empty(), "a reload mid-round: the step, no round")
	check(await start_round(), "and it can be started")
	await to_fire_line(0)
	await shoot_all()
	check(rng_node.hits == 5 or step("one_arrow_1") == 1, "five arrows, five hits (%d)" % rng_node.hits)
	check(await wait_for_step("one_arrow_1", 1), "the range step is done")
	await until(func() -> bool: return rng_node.state == "", 600)
	check(rng_node.targets.is_empty() and get_nodes_in_group("arrow_targets").is_empty(), "the targets are gone")
	await reload("range done")
	check(step("one_arrow_1") == 1, "range done: step after a load")
	await go_to("wren")
	check(await talk() and str(tv().page.lines[1]).contains("arrow in its flank"), "she tells of the stag")
	await shut()
	var gold: int = p.money
	await go_to("wren")
	check(await talk() and Quests.times_done(p.quests, "one_arrow_1") == 1, "turned in at her")
	await shut()
	check(p.money == gold + 60 and relation("wren") == 1, "60 G and she likes you a little (%d, %d)" % [p.money - gold, relation("wren")])

func wren_part2_to_choice() -> PackedByteArray:
	await become("archer", 9, "E")
	check((await hear("wren")).contains("Come back at class level 10."), "part 2 refused at class level 9")
	await become("archer", 10, "F")
	check((await hear("wren")).contains("rank E"), "part 2 refused at rank F")
	await become("archer", 10, "E")
	await go_to("wren")
	check(await talk() and options() == ["Accept", "Not now"], "the trial at class level 10 and rank E (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	check(step("one_arrow_trial") == 0, "trial taken")
	await frames(10)
	check(folk.camp_root.visible and (folk.blood[0] as Node3D).visible and not (folk.blood[1] as Node3D).visible, "the first blood shows, the camp stands")
	check(mobs("one_arrow_trial").is_empty() and mobs("hask").is_empty(), "nobody at the camp yet")
	var spots: Array = ClassQ.TRAIL + ClassQ.POACHERS + [ClassQ.CAMP, ClassQ.HASK_AT]
	check(spots.all(func(s: Vector2): return s.y > -131.0 and World.slope(s.x, s.y) < 0.45 and World.height(s.x, s.y) > 0.35), "trail and camp on dry, level ground south of the sealed wall")
	check((folk.camp_root as Node3D).global_position.z - 4.0 > -133.0, "the lean-to too")
	await reload("trial taken")
	check(step("one_arrow_trial") == 0 and folk.camp_root.visible, "trial after a load")
	# abandoned: the trail and the camp go, and she offers it again
	Quests.abandon(p, "one_arrow_trial")
	await frames(10)
	check(not folk.camp_root.visible and not (folk.blood[0] as Node3D).visible, "abandoned: camp and blood gone")
	await go_to("wren")
	check(await talk() and options() == ["Accept", "Not now"], "offered again")
	await tap(KEY_1)
	await shut()
	for i in 3:
		check(step("one_arrow_trial") == i, "trail spot %d is next" % (i + 1))
		check(main.clues_node.spots.size() == 1, "one sparkle on the trail")
		await read_spot(ClassQ.TRAIL[i], ClassQ.TRAIL[i] + Vector2(0.0, 1.2))
		await frames(10)
		if i == 0:
			await reload("first blood read")
			check(step("one_arrow_trial") == 1, "trail step after a load")
	check(step("one_arrow_trial") == 3 and (folk.blood[2] as Node3D).visible, "on to the poachers")
	await frames(20)
	check(mobs("one_arrow_trial", "poacher").size() == 2 and mobs("hask").is_empty(), "two poachers, Hask not yet out")
	check(mobs("one_arrow_trial", "poacher").all(func(m): return m.stats.level == 10), "lv 10")
	await put(at2(ClassQ.CAMP + Vector2(0.0, 6.0)), at2(ClassQ.CAMP))
	var first: Node3D = mobs("one_arrow_trial", "poacher")[0]
	check(await strike(first), "a poacher falls to the attack key")
	await frames(20)
	await reload("one poacher down")
	check(mobs("one_arrow_trial", "poacher").size() == 1 and step("one_arrow_trial") == 3, "one poacher down: one stands after a load")
	await put(at2(ClassQ.CAMP + Vector2(0.0, 6.0)), at2(ClassQ.CAMP))
	check(await strike(mobs("one_arrow_trial", "poacher")[0]), "the second poacher falls")
	check(await wait_for_step("one_arrow_trial", 4), "on to Hask")
	await until(func() -> bool: return mobs("hask").size() == 1, 300)
	var h: Node3D = mobs("hask")[0]
	check(h.kind == "hask" and h.stats.level == 12, "Hask lv 12 comes out")
	await reload("poachers beaten")
	check(step("one_arrow_trial") == 4 and mobs("hask").size() == 1 and mobs("one_arrow_trial").is_empty(), "after a load only Hask")
	await put(at2(ClassQ.CAMP + Vector2(0.0, 5.0)), at2(ClassQ.CAMP))
	h = mobs("hask")[0]
	p.dead_t = -1.0
	check(await strike(h), "Hask is beaten by the attack key")
	check(await wait_for_step("one_arrow_trial", 5), "he yields: on to the question")
	await frames(20)
	check(folk.folk.has("hask") and mobs("hask").is_empty(), "he stands there beaten")
	await reload("Hask yielded")
	check(step("one_arrow_trial") == 5 and folk.folk.has("hask"), "beaten: he stands after a load")
	var save := save_copy()
	await question_hask()
	return save

func question_hask() -> void:
	var h: Node3D = folk.folk.hask
	await put(h.global_position + Vector3(0.3, 0, 1.8), h.global_position)
	check(await talk() and str(tv().page.who) == "Hask", "E on Hask")
	await to_last()
	check(options() == ["Report them to the guild", "Take the bribe"], "the choice (%s)" % str(options()))
	await layout(h, 1.8, "hask choice")

func arrow_mult() -> float:
	var before := main.get_child_count()
	p._arrow(Vector3(0, 0, -1), 1.0, null)
	var m := 0.0
	for c in main.get_children().slice(before):
		if c.get("kind") == "arrow":
			m = c.mult
			c.queue_free()
	return m

func branch_report_bribe() -> void:
	await wren_part1()
	var save := await wren_part2_to_choice()
	var gold: int = p.money
	await tap(KEY_1)
	check(Quests.choice(p.quests, "one_arrow_trial.poachers") == "report", "reported")
	await shut()
	await frames(10)
	check(not folk.folk.has("hask"), "Hask is taken away")
	var base := arrow_mult()
	check(absf(base - 1.0) < 0.001, "without the perk an arrow is as before (%.2f)" % base)
	await go_to("wren")
	var pts := int(p.guild.points)
	check(await talk() and Quests.times_done(p.quests, "one_arrow_trial") == 1, "told Wren")
	await shut()
	check(p.money == gold + 200, "200 G (%d)" % (p.money - gold))
	check(p.perks == ["hunters_eye"] and int(p.guild.points) == pts + 40, "Hunter's Eye and +40 points (%s, %d)" % [str(p.perks), int(p.guild.points) - pts])
	check(relation("wren") == 2 and relation("hask") == -1, "Wren friend, Hask rival (%d, %d)" % [relation("wren"), relation("hask")])
	check(p.inv.count_all("barbed_quiver") == 0, "no quiver")
	check(absf(arrow_mult() - 1.1) < 0.001, "arrows do 10%% more (%.2f)" % arrow_mult())
	var dummy: CharacterBody3D = main.debug_spawn("goblin", 4)
	await frames(10)
	var lost: Array = []
	for mult in [1.0, 1.1]:
		dummy.stats.hp = 1.0e6
		dummy.stats.gear_hp = 1.0e6
		seed(11)
		var before: float = dummy.stats.hp
		p._hit(dummy, mult * 3.0, 0.0, 0.0, "pierce", 0.0, "arrow")
		lost.append(before - dummy.stats.hp)
	check(lost[1] > lost[0] * 1.06 and lost[1] < lost[0] * 1.14, "about a tenth more damage (%s)" % str(lost))
	dummy.queue_free()
	var rows := Classes.promotion_rows("archer", 30, "D", p.quests)
	check(rows.any(func(r): return r.key == "trial" and r.ok and str(r.text).contains("One Arrow")), "trial row met (%s)" % str(rows.filter(func(r): return r.key == "trial")))
	await reload("reported")
	check(p.perks == ["hunters_eye"] and absf(arrow_mult() - 1.1) < 0.001, "perk and effect after a load")
	check(mobs("hask").is_empty() and not folk.folk.has("hask") and not folk.camp_root.visible, "the camp is gone")
	# the other ending
	await restore(save)
	check(step("one_arrow_trial") == 5, "back before the choice")
	await question_hask()
	gold = p.money
	await tap(KEY_2)
	await shut()
	await go_to("wren")
	check(await talk() and Quests.times_done(p.quests, "one_arrow_trial") == 1, "told Wren")
	await shut()
	check(p.money == gold + 350, "200 G and 150 G more (%d)" % (p.money - gold))
	check(p.inv.count_all("barbed_quiver") == 1 and p.perks.is_empty(), "the quiver, no perk")
	check(relation("wren") == 0 and relation("hask") == 0, "Wren suspicious, Hask paid (%d, %d)" % [relation("wren"), relation("hask")])
	var crit: float = p.stats.crit()
	var res: Dictionary = p.eq.equip(p.inv, "barbed_quiver", "bag", -1, 10)
	p.refresh_gear()
	check(res.ok and p.stats.gear_dex == 2.0 and absf(p.stats.crit() - crit - 0.038) < 0.001, "quiver: DEX +2 and crit +3%% (%.3f)" % (p.stats.crit() - crit))
	check(Classes.promotion_rows("archer", 30, "D", p.quests).any(func(r): return r.key == "trial" and r.ok), "trial row met")
	check(Shops.SHOPS.keys().all(func(s): return not Shops.stock(s).has("barbed_quiver") and not Shops.stock(s).has("pilgrims_bell")) and not Gear.pool([], 10).has("barbed_quiver"), "never in shops or loot")
	await reload("bribed")
	check(p.eq.count("barbed_quiver") == 1 and p.stats.gear_dex == 2.0, "quiver after a load")

# ---------- Sister Maren ----------

func maren_part1() -> void:
	await boot()
	await become("acolyte", 4)
	check((await hear("maren")).contains("Come back at class level 5."), "class level 4: refused with the reason")
	await become("acolyte", 5)
	await go_to("maren")
	check(await talk() and options() == ["Accept", "Not now"], "Sister Maren offers the job (%s)" % str(options()))
	check(p.relations.has("maren"), "she is in Relationships")
	await layout(mentor("maren"), 1.7, "maren offer")
	await tap(KEY_1)
	await shut()
	check(step("pilgrim_1") == 0, "accepted")
	await leave()
	await frames(20)
	check(mobs("pilgrim_1", "skeleton").size() == 4, "four restless dead by the shrine")
	await reload("pilgrim taken")
	check(mobs("pilgrim_1").size() == 4, "they stand after a load")
	await put(at2(ClassQ.SHRINE + Vector2(0.0, 7.0)), at2(ClassQ.SHRINE))
	var other: CharacterBody3D = main.debug_spawn("skeleton", 4)
	await frames(10)
	check(await strike(other), "an ordinary skeleton falls")
	await frames(10)
	check(Quests.progress(p.quests, "pilgrim_1", 0) == 0, "and does not count")
	var first: Node3D = mobs("pilgrim_1")[0]
	check(await strike(first), "a restless dead falls to the attack key")
	check(Quests.progress(p.quests, "pilgrim_1", 0) == 1, "counted")
	await reload("one down")
	check(mobs("pilgrim_1").size() == 3, "three left after a load")
	await put(at2(ClassQ.SHRINE + Vector2(0.0, 7.0)), at2(ClassQ.SHRINE))
	for m in mobs("pilgrim_1"):
		check(await strike(m), "another falls")
	check(await wait_for_step("pilgrim_1", 1), "on to the bell")
	await frames(20)
	check(main.clues_node.spots.size() == 1, "a sparkle at the shrine")
	await reload("dead quiet")
	check(step("pilgrim_1") == 1 and mobs("pilgrim_1").is_empty(), "after a load: step 1, no dead")
	await read_spot(ClassQ.SHRINE_RING, ClassQ.SHRINE_RING + Vector2(0.0, 1.0))
	await frames(10)
	check(step("pilgrim_1") == 2 and folk.ring_step == 2, "the bell is rung")
	await reload("bell rung")
	check(step("pilgrim_1") == 2, "bell rung after a load")
	await go_to("maren")
	check(await talk() and Quests.times_done(p.quests, "pilgrim_1") == 1, "told Maren, done")
	await shut()
	check(relation("maren") == 1, "she likes you a little")

# walk the player along points in small steps so the client can follow
func walk(points: Array, on_step := Callable()) -> void:
	for target in points:
		for i in 400:
			var me := Vector2(p.global_position.x, p.global_position.z)
			var to: Vector2 = target - me
			if to.length() < 0.6:
				break
			var next := me + to.normalized() * minf(0.14, to.length())
			p.global_position = at2(next) + Vector3.UP * 0.05
			p.velocity = Vector3.ZERO
			p.prev_pos = p.global_position
			p.cur_pos = p.global_position
			p.yaw = atan2(-to.x, -to.y)
			p.stats.full()
			await frames(1)
			if on_step.is_valid():
				on_step.call()
			var cl: Node3D = main.escort_node.cl                      # it stops if you run too far ahead: wait for it
			for k in 3000:
				if cl == null or main.escort_node.st != "follow" or cl.global_position.distance_to(p.global_position) < 5.0:
					break
				p.stats.full()
				await frames(1)
				if on_step.is_valid():
					on_step.call()

const WALK := [Vector2(-18, 62), Vector2(-30, 61), Vector2(-45, 60), Vector2(-62, 61), Vector2(-80, 62), Vector2(-96, 65), Vector2(-106, 64), Vector2(-110, 61.5)]

func start_escort() -> bool:
	var esc: Node = main.escort_node
	await put(at2(ClassQ.PILGRIM_FROM + Vector2(0.0, -1.8)), at2(ClassQ.PILGRIM_FROM))
	if not await until(func() -> bool: return esc.cl != null, 300):
		return false
	await frames(20)
	await tap(KEY_E)
	await frames(10)
	return esc.st == "follow"

func escort_to_shrine() -> void:
	var esc: Node = main.escort_node
	var spawned := {"n": 0, "seen": []}
	var rid := func() -> void:
		for m in esc.ambushers:
			if is_instance_valid(m) and not spawned.seen.has(m):
				spawned.seen.append(m)
				spawned.n += 1
				check(m.kind == "skeleton" and m.qkind == "-", "an ambush skeleton that counts for nobody")
				m.queue_free()
		if esc.cl != null:
			esc.cl.stats.full()
	await walk(WALK, rid)
	await until(func() -> bool: return step("pilgrim_trial") == 1, 2400)
	check(spawned.n == 4, "two ambushes of two skeletons (%d)" % spawned.n)
	check(step("pilgrim_trial") == 1, "Ysolde is at the shrine")

func maren_part2_to_choice() -> PackedByteArray:
	await become("acolyte", 9, "E")
	check((await hear("maren")).contains("Come back at class level 10."), "part 2 refused at class level 9")
	await become("acolyte", 10, "F")
	check((await hear("maren")).contains("rank E"), "part 2 refused at rank F")
	await become("acolyte", 10, "E")
	await go_to("maren")
	check(await talk() and options() == ["Accept", "Not now"], "the trial offered (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(20)
	var esc: Node = main.escort_node
	check(step("pilgrim_trial") == 0 and esc.qid == "pilgrim_trial" and esc.cl != null, "Ysolde waits outside the south gate")
	# a contract escort taken too: the class quest walks first
	Quests.DEFS["tst_escort"] = {"title": "Test walk", "rank": "F", "objectives": [{"type": "escort", "from": ClassQ.PILGRIM_FROM, "to": Vector2(50, 110), "r": 4.0, "name": "Tom", "who": "merchant", "model": "folk_farmer", "hp": 100}]}
	p.quests.active = {"tst_escort": {"progress": [0], "track": false}, "pilgrim_trial": p.quests.active.pilgrim_trial}
	p.quest_rev += 1
	await frames(10)
	check(esc.qid == "pilgrim_trial", "one escort at a time: the class quest first (%s)" % esc.qid)
	p.quests.active.erase("tst_escort")
	Quests.DEFS.erase("tst_escort")
	p.quest_rev += 1
	await frames(10)
	# abandoned mid-way, and fallen: offered again
	Quests.abandon(p, "pilgrim_trial")
	await frames(10)
	check(esc.cl == null and esc.ambushers.is_empty(), "abandoned: Ysolde goes")
	await go_to("maren")
	check(await talk() and options() == ["Accept", "Not now"], "offered again")
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(20)
	check(await start_escort(), "E starts the walk")
	await walk([Vector2(-18, 62), Vector2(-30, 61)])
	await reload("mid walk")
	esc = main.escort_node
	check(step("pilgrim_trial") == 0 and esc.st == "wait" and Vector2(esc.cl.global_position.x, esc.cl.global_position.z).distance_to(ClassQ.PILGRIM_FROM) < 2.0, "a reload mid-walk: back at the gate, the step stays")
	check(await start_escort(), "the walk begun again")
	esc.cl.take_hit(99999.0, false, esc.cl.global_position)
	await frames(30)
	check(not Quests.is_active(p.quests, "pilgrim_trial") and Quests.times_done(p.quests, "pilgrim_trial") == 0 and feed_has("Quest failed"), "she fell: the quest fails")
	await frames(400)
	await go_to("maren")
	check(await talk() and options() == ["Accept", "Not now"], "Maren offers it again (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(20)
	check(await start_escort(), "E starts the walk")
	await escort_to_shrine()
	await frames(20)
	check(folk.folk.has("ysolde") and folk.charm_nodes.size() == 1 and main.escort_node.cl == null, "Ysolde stands there, charmed (%s %d %s)" % [folk.folk.has("ysolde"), folk.charm_nodes.size(), str(main.escort_node.cl)])
	var y: Node3D = folk.folk.ysolde
	check(y.global_position.distance_to(at2(ClassQ.YSOLDE_AT)) < 6.0, "by the shrine")
	await reload("at the shrine")
	check(step("pilgrim_trial") == 1 and folk.folk.has("ysolde") and main.escort_node.cl == null, "at the shrine after a load")
	var save := save_copy()
	base_heal = heal_amount()
	await question_ysolde()
	return save

func question_ysolde() -> void:
	var y: Node3D = folk.folk.ysolde
	await put(y.global_position + Vector3(1.7, 0, 0.8), y.global_position)
	check(await talk() and str(tv().page.who) == "Ysolde", "E on Ysolde")
	check(folk.tolled, "the bell tolls by itself")
	await to_last()
	check(options() == ["Break the charm", "Follow it"], "the choice (%s)" % str(options()))
	await layout(y, 1.65, "ysolde choice")

func heal_amount() -> float:
	p.stats.hp = 1.0
	p._heal_self(0.35)
	return p.stats.hp - 1.0

func branch_break_follow() -> void:
	await maren_part1()
	var save := await maren_part2_to_choice()
	var base := base_heal
	await tap(KEY_1)
	check(Quests.choice(p.quests, "pilgrim_trial.charm") == "break" and step("pilgrim_trial") == 4, "broken: to Maren (%d)" % step("pilgrim_trial"))
	await shut()
	await frames(20)
	check(not folk.folk.has("ysolde"), "Ysolde goes to the church")
	await go_to("maren")
	check(await talk() and Quests.times_done(p.quests, "pilgrim_trial") == 1, "told Maren")
	await shut()
	check(p.perks == ["pilgrims_grace"] and relation("maren") == 2 and relation("ysolde") == 2, "Pilgrim's Grace, both friends (%s, %d, %d)" % [str(p.perks), relation("maren"), relation("ysolde")])
	check(p.inv.count_all("pilgrims_bell") == 0 and p.inv.count_all("black_letter") == 0, "no bell, no letter")
	var more := heal_amount()
	check(absf(more - base * 1.2) <= 1.5, "heals restore 20%% more (%.0f -> %.0f)" % [base, more])
	var mh: float = float(Arts.ARTS.minor_heal.heal)
	p.stats.hp = 1.0
	p._heal_self(mh)
	check(absf((p.stats.hp - 1.0) - round(p.stats.max_hp() * mh * p.stats.heal_mult() * p.faith_mult() * 1.2)) <= 1.0, "Minor Heal too")
	await frames(10)
	var church: Dictionary = I.rooms.church
	check(church.ysolde.visible and church.ysolde.title == "Ysolde" and not (church.ysolde.get_meta("shape") as CollisionShape3D).disabled, "Ysolde stands in the nave")
	var yc: Node3D = church.ysolde
	await enter("church")
	await put(yc.global_position + (church.node as Node3D).global_transform.basis * Vector3(1.6, 0, -0.7), yc.global_position)
	check(await talk() and str(tv().page.who) == "Ysolde" and str(tv().page.lines[0]).contains("hear the bell"), "E on Ysolde in the nave: her lines")
	await layout(yc, 1.65, "ysolde in the church")
	await shut()
	await go_to("maren")
	check(await talk(), "Maren after")
	await layout(mentor("maren"), 1.7, "maren after, Ysolde and Anselm in the room")
	await shut()
	await reload("broken")
	check(p.perks == ["pilgrims_grace"] and absf(heal_amount() - more) <= 1.5, "perk and effect after a load")
	await enter("church")
	check(I.rooms.church.ysolde.visible, "Ysolde in the church after a load")
	check(Classes.promotion_rows("acolyte", 30, "D", p.quests).any(func(r): return r.key == "trial" and r.ok and str(r.text).contains("Pilgrim's Bell")), "trial row met")
	# the other ending
	await restore(save)
	check(step("pilgrim_trial") == 1 and folk.folk.has("ysolde"), "back before the choice")
	await question_ysolde()
	await tap(KEY_2)
	check(Quests.choice(p.quests, "pilgrim_trial.charm") == "follow" and step("pilgrim_trial") == 2, "followed: to the cairn (%d)" % step("pilgrim_trial"))
	await shut()
	await frames(20)
	check(not folk.folk.has("ysolde"), "she walks off")
	await reload("followed")
	check(step("pilgrim_trial") == 2, "followed after a load")
	await put(at2(ClassQ.CAIRN + Vector2(14.0, 0.0)), at2(ClassQ.CAIRN))
	await frames(10)
	check(step("pilgrim_trial") == 2, "not there yet")
	await put(at2(ClassQ.CAIRN + Vector2(4.0, 0.0)), at2(ClassQ.CAIRN))
	check(await wait_for_step("pilgrim_trial", 3), "the cairn is reached")
	await read_spot(ClassQ.CAIRN_READ, ClassQ.CAIRN_READ + Vector2(1.0, 0.0))
	await frames(10)
	check(p.inv.count_all("black_letter") == 1 and step("pilgrim_trial") == 5, "the letter is taken (%d)" % step("pilgrim_trial"))
	check(not Shops.can_sell("black_letter") and Items.readable("black_letter"), "a key item you can read")
	await reload("letter taken")
	check(p.inv.count_all("black_letter") == 1 and step("pilgrim_trial") == 5, "letter after a load")
	hud.read_letter("black_letter")
	await ready_talk()
	check(hud.talk_open and str(tv().page.who) == "A black-sealed letter", "reading it (%s)" % str(tv().page.get("who", "")))
	await shut()
	Quests.abandon(p, "pilgrim_trial")
	check(p.inv.count_all("black_letter") == 0, "dropped: the letter is gone")
	await restore(save)
	await question_ysolde()
	await tap(KEY_2)
	await shut()
	await put(at2(ClassQ.CAIRN + Vector2(4.0, 0.0)), at2(ClassQ.CAIRN))
	await wait_for_step("pilgrim_trial", 3)
	await read_spot(ClassQ.CAIRN_READ, ClassQ.CAIRN_READ + Vector2(1.0, 0.0))
	await go_to("maren")
	check(await talk() and Quests.times_done(p.quests, "pilgrim_trial") == 1, "told Maren")
	await shut()
	check(p.inv.count_all("black_letter") == 1 and p.inv.count_all("pilgrims_bell") == 1 and p.perks.is_empty(), "letter kept, the bell, no perk")
	check(relation("maren") == 0 and relation("ysolde") == 0, "worried and lost (%d, %d)" % [relation("maren"), relation("ysolde")])
	var hp: float = p.stats.max_hp()
	var res: Dictionary = p.eq.equip(p.inv, "pilgrims_bell", "bag", -1, 10)
	p.refresh_gear()
	check(res.ok and p.stats.gear_mnd == 2.0 and p.stats.max_hp() >= hp + 15.0, "bell: MND +2, HP +15")
	check(heal_amount() > 0.0 and Classes.promotion_rows("acolyte", 30, "D", p.quests).any(func(r): return r.key == "trial" and r.ok), "trial row met")
	await reload("followed done")
	await enter("church")
	check(not I.rooms.church.ysolde.visible and I.rooms.church.ysolde.title == "", "no Ysolde in the church")

# ---------- refusals and the trial rules ----------

func refusals2() -> void:
	for cls in ["swordsman", "mage", "thief", "tamer"]:
		await boot()
		await become(cls, 20, "D")
		var said := await hear("wren")
		check(said.contains("Quiet, please") and not said.contains("That is for"), "%s: Wren only passes the time (%s)" % [cls, said])
		said = await hear("maren")
		check(said.contains("Peace be with you"), "%s: Maren too (%s)" % [cls, said])
		check(Quests.can_accept(p.quests, "one_arrow_1", "D", 0, Quests.player_ctx(p)) == "That is for a Archer." \
				or Quests.can_accept(p.quests, "one_arrow_1", "D", 0, Quests.player_ctx(p)).contains("Archer"), "%s: the engine refuses the range" % cls)
		check(Quests.can_accept(p.quests, "pilgrim_1", "D", 0, Quests.player_ctx(p)).contains("Acolyte"), "%s: and the pilgrim's bell" % cls)
		if cls in ["thief", "tamer"]:
			check(Quests.listing(p.quests, "D", 2000, Quests.player_ctx(p)).any(func(e): return e.id == "trial_adv"), "%s keeps trial_adv on the board" % cls)
			check(Classes.trial_for(cls) == "trial_adv", "%s: trial_adv" % cls)
	for cls in ["archer", "acolyte"]:
		await boot()
		await become(cls, 20, "D")
		check(not Quests.listing(p.quests, "D", 2000, Quests.player_ctx(p)).any(func(e): return e.id == "trial_adv"), "%s does not see trial_adv" % cls)
		check(Classes.promotion_rows(cls, 30, "D", {"done": {"trial_adv": 1}}).any(func(r): return r.key == "trial" and r.ok), "%s: an old done trial_adv counts" % cls)
	check(Classes.trial_for("ranger") != "" and Classes.trial_for("archer") == "one_arrow_trial" and Classes.trial_for("acolyte") == "pilgrim_trial", "each has its trial")

func _run() -> void:
	await refusals2()
	await branch_report_bribe()
	await branch_break_follow()
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)
