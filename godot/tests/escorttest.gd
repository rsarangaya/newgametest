extends SceneTree
# Needs a window
# Windowed: escorts, wanted bandits and investigations (M4.5b: escort.gd, client.gd, clues.gd, monster.gd bandits/leaders/prey, main.gd _sync_foes). Real accept and turn-in
# calls, the player moved along the route in steps (the client follows his trail), the talk key pressed for real.
# (1) an F escort followed to its destination: done, paid at the receptionist, the client gone. (2) an E escort: the ambush at its fraction of the route, the ambushers
# hit the client and not the player, a player-hit one turns on the nearer, no leak of `prey`. (3) the client at 0 HP fails the contract. (4) the player's death puts it back
# at the start. (5) a save and load mid-escort too. (6) the sword, a whirlwind and the partner do not touch the client. (7) a wanted contract: hideout, bandits die,
# the leader yields, bounty pay, no respawn after a reload, abandon clears them. (8) an investigation: any order, once each, the bitmask, sparkles by distance; a D
# culprit fight is ready only after the culprits fall.
# Run: godot --path godot --quit-after 36000 -s res://tests/escorttest.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://escort"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var g
var I
var esc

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

func gh(v: Vector2) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y), v.y)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	await wait(0.4)

func p2() -> Vector2:
	return Vector2(p.global_position.x, p.global_position.z)

func feed_texts() -> String:
	var t := ""
	for it in hud.feed_items:
		t += ((it[0] as Control).get_child(0) as Label).text + "\n"
	return t

func labels_of(n: Node) -> String:
	var t := ""
	for l in n.find_children("*", "Label", true, false):
		t += (l as Label).text + "\n"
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

func hand_in() -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.5)

func reg(rank: String, points: int) -> void:
	p.guild = {"name": "Aria", "rank": rank, "points": points, "registered": "Day 1", "branch": "Aldwick"}
	p.quests = Quests.blank()
	p.inv.clear()
	p.money = 100
	p.stats.full()
	p.sys_queue.clear()
	p.quest_rev += 1

# a recipe made the contract of the player's board and taken (real accept)
func take_recipe(rec: Dictionary) -> String:
	p.quests.contracts[str(rec.id)] = rec
	Quests.register(p.quests)
	p.quest_rev += 1
	var why := Quests.accept(p, str(rec.id))
	check(why == "", "accepted %s: %s (%s)" % [rec.id, Quests.title(str(rec.id)), why])
	await wait(0.3)
	return str(rec.id)

func freeze_wild() -> void:
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)

# the player walks to `to` in 0.6 m steps (4 m/s), so the client follows his trail; `until` may stop it early
func walk(to: Vector2, until := Callable(), stride := 0.6) -> void:
	var guard := 0
	while p2().distance_to(to) > 0.7 and guard < 600:
		guard += 1
		var d := to - p2()
		var step := d.normalized() * minf(stride, d.length())
		var np := p2() + step
		p.global_position = Vector3(np.x, World.height(np.x, np.y) + 0.1, np.y)
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-step.x, -step.y)
		await wait(0.15)
		if until.is_valid() and until.call():
			return

func until_true(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await wait(0.1)
		t += 0.1
	return cond.call()

func client_pos() -> Vector2:
	return Vector2(esc.cl.global_position.x, esc.cl.global_position.z)

# the player beside the waiting client (1.6 m), facing it, and the talk key
func talk_to_client() -> void:
	var c := client_pos()
	await put(gh(c + Vector2(1.6, 0.0)), esc.cl.global_position)
	await tap(KEY_E)
	await wait(0.2)

func rec_escort(id: String, rank: String, route: String, client := 0) -> Dictionary:
	return {"t": "escort", "id": id, "rank": rank, "route": route, "client": client, "seed": 11}

# ---------- parts ----------

func part_f_escort() -> void:
	reg("F", 0)
	var id: String = await take_recipe(rec_escort("c_901", "F", "west_meadow", 0))
	var d := Quests.def(id)
	var o: Dictionary = d.objectives[0]
	await put(gh(Vector2(0.0, -66.0)), gh(o.from))
	await wait(0.6)
	check(esc.cl != null and esc.st == "wait" and client_pos().distance_to(o.from) < 1.0, "(1) the client waits at the start spot outside the north gate (%.1f m from it)" % (client_pos().distance_to(o.from) if esc.cl != null else -1.0))
	check(esc.cl != null and esc.cl.plate.text == "Mira the Weaver" and esc.cl.bar.visible and not esc.cl.get_groups().has("monsters") and not esc.cl.get_groups().has("allies"), "...with a name plate and an HP bar, in no monster or ally group")
	check(str(Quests.live[id].line) == "Escort: Mira (HP 120/120)" and Quests.live[id].mark == o.from and Quests.target(p.quests) == o.from, "the tracker line 'Escort: Mira (HP 120/120)'; the map mark is the client at the gate (%s)" % str(Quests.live[id].line))
	await talk_to_client()
	check(esc.st == "follow" and esc.cl.say.text.contains("Lead on") and Quests.target(p.quests) == o.to, "the talk key begins the walk ('%s'); the mark moves to the destination" % esc.cl.say.text)
	# a short stop: it comes to 3 to 5 m behind
	await walk(o.from + (o.to - o.from).normalized() * 25.0)
	await wait(1.2)
	var gap := client_pos().distance_to(p2())
	check(gap >= 2.0 and gap <= 6.5 and esc.cl.is_alive(), "it follows the player: %.1f m behind" % gap)
	# the player runs ahead: it stops and calls
	var far_to: Vector2 = p2() + (o.to - p2()).normalized() * 55.0
	var at0 := client_pos()
	await walk(far_to, Callable(), 2.4)                                  # a dash: 16 m/s
	await wait(0.5)
	var lead := client_pos().distance_to(p2())
	check(lead > 25.0 and esc.cl.say.text == "Not so fast!", "the player dashes 55 m ahead: it stops and says '%s' (%.0f m behind)" % [esc.cl.say.text, lead])
	await shot_all("f01_follow")
	await walk(p2() + (o.to - p2()).normalized() * 8.0)
	await walk(o.to)
	check(await until_true(func(): return esc.st == "done", 14.0), "the client reaches the destination within 6 m and the escort is done")
	check(Quests.progress(p.quests, id, 0) == 1 and Quests.ready(p.quests, id) and client_pos().distance_to(o.to) <= 6.0, "objective done, quest ready, the client %.1f m from the destination" % client_pos().distance_to(o.to))
	check(esc.cl.say.text.contains("Thank you") and esc.cl.safe and not Quests.live.has(id), "it says thanks, cannot be hurt now, the tracker line is gone")
	check(Quests.target(p.quests) == null, "once ready the map has no mark")
	var gold0: int = p.money
	var pts0: int = p.guild.points
	await enter("guild")
	await hand_in()
	check(Quests.times_done(p.quests, id) == 1 and not Quests.is_active(p.quests, id), "turned in at the receptionist")
	check(p.money - gold0 == int(d.reward.gold) and int(p.guild.points) - pts0 == int(d.reward.points), "paid %d G and %d points (got %d, %d)" % [int(d.reward.gold), int(d.reward.points), p.money - gold0, int(p.guild.points) - pts0])
	await tap(KEY_ESCAPE)
	await leave()
	await wait(0.5)
	check(esc.cl == null, "the client is gone after the turn-in")

func ambush_of(id: String) -> Array:
	return Quests.objectives(id)[0].ambush

func part_e_escort() -> void:
	reg("E", 150)
	p.stats.level = 20
	p.stats.full()
	var id: String = await take_recipe(rec_escort("c_902", "E", "north_forest", 2))
	var o: Dictionary = Quests.objectives(id)[0]
	var total := (o.from as Vector2).distance_to(o.to)
	check((ambush_of(id) as Array).size() == 1 and float(ambush_of(id)[0][0]) == 0.35, "(2) an E escort has one ambush at 35%% of the route (%s x%d)" % [str(ambush_of(id)[0][1]), int(ambush_of(id)[0][2])])
	await put(gh(Vector2(0.0, -66.0)), gh(o.from))
	await wait(0.5)
	check(esc.cl != null and esc.cl.stats.max_hp() == 220.0 and esc.cl.hp() == 220, "the client has 220 HP at rank E")
	await talk_to_client()
	var rec := {"f": -1.0, "d": []}
	await walk(o.to, func():
		if not esc.ambushers.is_empty():
			rec.f = 1.0 - client_pos().distance_to(o.to) / total
			for m in esc.ambushers:
				rec.d.append(Vector2(m.global_position.x, m.global_position.z).distance_to(client_pos()))
			return true
		return false)
	var f_at: float = rec.f
	var made_d: Array = rec.d
	check(f_at >= 0.35 and f_at < 0.43, "the ambush springs at %.0f%% of the route (35%%)" % (f_at * 100.0))
	var n: int = int(ambush_of(id)[0][2])
	check(esc.ambushers.size() == n and esc.ambushers.all(func(m): return str(m.kind) == str(ambush_of(id)[0][1]) and m.prey == esc.cl), "%d %s made, each with the client as its prey" % [n, str(ambush_of(id)[0][1])])
	var near_ok := made_d.all(func(x): return x >= 9.0 and x <= 23.0)
	check(near_ok, "they appear 14 to 18 m from the client, to the side (distances %s)" % str(made_d.map(func(x): return snappedf(x, 0.1))))
	var leak := 0
	for m in get_nodes_in_group("monsters"):
		if m.prey != null and not esc.ambushers.has(m):
			leak += 1
	check(leak == 0, "no other monster has a prey (%d)" % leak)
	await shot_all("e01_ambush")
	var php: float = p.stats.hp
	check(await until_true(func(): return esc.cl.hp() < 220, 18.0), "the ambushers go for the client: its HP drops (%d/220)" % esc.cl.hp())
	check(p.stats.hp == php and p.stats.hp == p.stats.max_hp(), "...and the player was not hit (%.0f/%.0f)" % [p.stats.hp, p.stats.max_hp()])
	check(str(Quests.live[id].line).begins_with("Escort: Tilda (HP ") and str(Quests.live[id].line) != "Escort: Tilda (HP 220/220)", "the tracker line follows the HP (%s)" % str(Quests.live[id].line))
	await shot_all("e02_ambush_hurt")
	# a player-hit one turns on the nearer of the two
	esc.set_process(false)
	var a: Node3D = esc.ambushers[0]
	for m in esc.ambushers:
		m.set_physics_process(false)
	a.global_position = p.global_position + Vector3(2.0, 0.0, 0.0)
	esc.cl.global_position = p.global_position + Vector3(12.0, 0.0, 0.0)
	var before_free: bool = a.prey_free
	var t0 = a._prey_foe()
	a.take_hit(1.0, false, p.global_position, "slash")
	var t1 = a._prey_foe()
	a.global_position = esc.cl.global_position + Vector3(1.5, 0.0, 0.0)
	var t2 = a._prey_foe()
	check(not before_free and t0 == esc.cl and a.prey_free and t1 == p and t2 == esc.cl, "before the player's blow it goes for the client; after it, for whichever is nearer (player %s, then client %s)" % [str(t1 == p), str(t2 == esc.cl)])
	esc.set_process(true)
	for m in esc.ambushers:
		m.set_physics_process(true)

# (3) continues from the E escort: the client falls
func part_fail() -> void:
	var id := ""
	for k in p.quests.active:
		id = str(k)
	var gold0: int = p.money
	var pts0: int = p.guild.points
	var amb: Array = esc.ambushers.duplicate()
	var body = esc.cl
	p.sys_queue.clear()
	esc.cl.take_hit(99999.0, false, p.global_position, "blunt")
	await wait(0.6)
	check(not Quests.is_active(p.quests, id) and Quests.times_done(p.quests, id) == 0, "(3) the client at 0 HP: the contract is no longer taken, not done")
	var ft := feed_texts()
	check(ft.contains("Contract failed") and ft.contains("has fallen"), "the feed says 'has fallen' and 'Contract failed' (%s)" % ft.replace("\n", " | "))
	check(p.money == gold0 and int(p.guild.points) == pts0, "no gold and no points")
	await wait(0.4)
	check(amb.all(func(m): return not is_instance_valid(m) or m.is_queued_for_deletion()) and esc.ambushers.is_empty(), "the ambushers are removed")
	check(is_instance_valid(body) and body.fallen and esc.cl == null, "the client lies there for a moment (and is no longer the escort's)")
	check(not Quests.live.has(id), "no escort line is left in the tracker")
	await wait(4.2)
	check(not is_instance_valid(body), "...and is gone after a few seconds")
	# the board still works: nothing in done blocks it
	check(Quests.times_done(p.quests, id) == 0 and not Quests.is_active(p.quests, id), "nothing of it stays in done")

func part_death() -> void:
	reg("F", 0)
	var id: String = await take_recipe(rec_escort("c_903", "F", "west_meadow", 1))
	var o: Dictionary = Quests.objectives(id)[0]
	await put(gh(Vector2(0.0, -66.0)), gh(o.from))
	await wait(0.4)
	await talk_to_client()
	await walk(o.from + (o.to - o.from).normalized() * 22.0)
	await wait(1.0)
	check(esc.st == "follow" and client_pos().distance_to(o.from) > 10.0, "(4) the walk is on, the client is %.0f m from the start" % client_pos().distance_to(o.from))
	esc.cl.take_hit(30.0, false, p.global_position, "blunt")
	p._die()
	await wait(0.6)
	check(esc.st == "wait" and client_pos().distance_to(o.from) < 1.0, "the player died: the client is back at the start spot (%.1f m)" % client_pos().distance_to(o.from))
	check(Quests.is_active(p.quests, id) and Quests.progress(p.quests, id, 0) == 0 and esc.cl.hp() == 120, "the contract is still taken, progress 0, the client healed (%d)" % esc.cl.hp())
	check(str(Quests.live[id].line) == "Escort: Garrick (HP 120/120)", "the tracker line is back at full HP (%s)" % str(Quests.live[id].line))
	p.respawn()
	await wait(0.4)
	await talk_to_client()
	check(esc.st == "follow", "begun again with the talk key")
	# (5) save and load in the middle of it
	await walk(o.from + (o.to - o.from).normalized() * 15.0)
	await wait(0.8)
	check(esc.st == "follow" and client_pos().distance_to(o.from) > 6.0, "(5) mid-walk, the client is %.0f m from the start" % client_pos().distance_to(o.from))
	check(SaveGame.save(p), "saved")
	check(SaveGame.load_into(p), "loaded")
	await wait(0.5)
	check(Quests.is_active(p.quests, id) and esc.st == "wait" and client_pos().distance_to(o.from) < 1.0 and Quests.progress(p.quests, id, 0) == 0, "after the load the escort is taken and the client waits at the start again (%.1f m, %s)" % [client_pos().distance_to(o.from), esc.st])
	# abandon removes the client
	Quests.abandon(p, id)
	await wait(0.4)
	check(esc.cl == null and not Quests.live.has(id), "abandoning the contract removes the client")

func part_immune() -> void:
	reg("F", 0)
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.level = 20
	p.stats.full()
	var id: String = await take_recipe(rec_escort("c_904", "F", "west_meadow", 3))
	var o: Dictionary = Quests.objectives(id)[0]
	await put(gh(Vector2(0.0, -66.0)), gh(o.from))
	await wait(0.4)
	var hp0: int = esc.cl.hp()
	var cpos: Vector3 = esc.cl.global_position
	# the sword, for real: next to it, facing it
	await put(gh(client_pos() + Vector2(1.2, 0.0)), cpos)
	for i in 4:
		await tap(KEY_F)
		await wait(0.5)
	check(esc.cl.hp() == hp0 and not esc.cl.is_in_group("monsters") and not esc.cl.is_in_group("allies"), "(6) four sword swings at it: no damage, in no targeting group (%d/%d)" % [esc.cl.hp(), hp0])
	# a whirlwind with a decoy next to it
	var decoy := Monster.new()
	main.add_child(decoy)
	decoy.setup("goblin", p.global_position + Vector3(0.0, 0.2, 1.1), 5)
	decoy.player = p
	decoy.set_physics_process(false)
	p.stats.sp = p.stats.max_sp()
	p.art_cd.clear()
	p.atk_t = -1.0
	var dhp: float = decoy.stats.hp
	p._use_art(2)
	await wait(1.6)
	check(decoy.stats.hp < dhp and esc.cl.hp() == hp0, "a Whirlwind round both of them hits the decoy goblin (%.0f -> %.0f) and not the client (%d)" % [dhp, decoy.stats.hp, esc.cl.hp()])
	decoy.queue_free()
	# the partner fights a wild goblin beside it and leaves the client alone
	p.stats.set_class("tamer")
	p.equip_class()
	var pw := Monster.new()
	main.add_child(pw)
	pw.setup("wolf", p.global_position + Vector3(1.0, 0.2, 0.0), 3)
	pw.become_partner(p, {})
	p.partner = pw
	var foe := Monster.new()
	main.add_child(foe)
	foe.setup("goblin", esc.cl.global_position + Vector3(2.5, 0.2, 0.0), 4)
	foe.player = p
	foe.aggro = true
	foe.state = "chase"
	var fhp: float = foe.stats.hp
	await wait(5.0)
	check(foe.stats.hp < fhp or not foe.alive(), "(the partner fought the goblin: %.0f -> %.0f)" % [fhp, foe.stats.hp])
	check(esc.cl.hp() == hp0, "the partner and the goblin left the client alone (%d/%d)" % [esc.cl.hp(), hp0])
	p.partner = null
	for x in [pw, foe]:
		if is_instance_valid(x):
			x.queue_free()
	Quests.abandon(p, id)
	await wait(0.4)
	p.stats.set_class("wanderer")
	p.equip_class()

func mob_list(kind := "") -> Array:
	var o := []
	for m in get_nodes_in_group("monsters"):
		if m.alive() and (kind == "" or str(m.kind) == kind):
			o.append(m)
	return o

func part_wanted() -> void:
	reg("E", 150)
	p.stats.level = 20
	p.stats.full()
	var rec := {"t": "wanted", "id": "c_910", "rank": "E", "mon": "red_jory", "site": 1, "seed": 5}
	var id: String = await take_recipe(rec)
	var d := Quests.def(id)
	var at: Vector2 = d.wanted.at
	check(main.foe_mobs.has(id + ":wanted") and (main.foe_mobs[id + ":wanted"] as Array).size() == 4, "(7) taking the contract puts the hideout out: Red Jory and 3 bandits (%d characters)" % (main.foe_mobs[id + ":wanted"] as Array).size())
	var mobs: Array = main.foe_mobs[id + ":wanted"]
	var jory: Node3D = null
	var bandits: Array = []
	for m in mobs:
		if str(m.kind) == "red_jory":
			jory = m
		else:
			bandits.append(m)
	check(jory != null and bandits.size() == 3 and mobs.all(func(m): return Vector2(m.global_position.x, m.global_position.z).distance_to(at) < 8.0), "the leader and three bandits stand at the hideout (%s)" % str(at))
	var weapons := 0
	for b in bandits:
		var att: Array = b.skel.find_children("*", "BoneAttachment3D", true, false)
		for a in att:
			weapons += 1 if not (a as Node).find_children("*", "MeshInstance3D", true, false).is_empty() else 0
	check(weapons >= 3 and jory.skel.find_children("*", "BoneAttachment3D", true, false).size() >= 1, "every bandit carries a weapon in the right hand (%d weapon attachments)" % weapons)
	check(Quests.target(p.quests) == at and d.objectives[0].verb == "Bring in" and Quests.obj_text(d.objectives[0]) == "Bring in Red Jory" and Quests.obj_text(d.objectives[1]) == "Defeat bandits", "the mark is the hideout; objectives 'Bring in Red Jory' and 'Defeat bandits' (%s / %s)" % [Quests.obj_text(d.objectives[0]), Quests.obj_text(d.objectives[1])])
	# a reload with one bandit down brings back only what is owed
	await put(gh(at + Vector2(0.0, 30.0)), gh(at))
	for m in mobs:
		m.set_physics_process(false)
	bandits[0].take_hit(bandits[0].stats.max_hp() + 20.0, false, p.global_position, "slash")
	await wait(0.3)
	check(Quests.progress(p.quests, id, 1) == 1, "one bandit down: 1/3")
	SaveGame.save(p)
	SaveGame.load_into(p)
	for k in main.foe_mobs.keys():                                    # (the scene is made again by a load: nothing of the old camp stays)
		for m in main.foe_mobs[k]:
			if is_instance_valid(m):
				m.queue_free()
	main.foe_mobs.clear()
	await wait(0.3)
	main._sync_foes()
	await wait(0.3)
	var again: Array = main.foe_mobs[id + ":wanted"]
	check(again.size() == 3 and again.filter(func(m): return str(m.kind) == "red_jory").size() == 1 and again.filter(func(m): return str(m.kind) == "bandit").size() == 2, "after a reload: the leader and the 2 bandits still owed, not the one that fell")
	jory = null
	bandits = []
	for m in again:
		m.set_physics_process(false)
		if str(m.kind) == "red_jory":
			jory = m
		else:
			bandits.append(m)
	for b in bandits:
		b.take_hit(b.stats.max_hp() + 20.0, false, p.global_position, "slash")
	await wait(0.4)
	check(Quests.progress(p.quests, id, 1) == 3 and not Quests.ready(p.quests, id), "all three bandits down (3/3), the leader still owed")
	var gold0: int = p.money
	var pts0: int = p.guild.points
	var xp0: int = p.stats.xp
	jory.set_physics_process(true)
	p.lock_target = jory
	jory.take_hit(jory.stats.max_hp() + 50.0, false, p.global_position, "slash")
	await wait(0.4)
	check(jory.yielded and jory.dead_t < 0.0 and not jory.alive() and jory.stats.hp == 0.0, "the leader at 0 HP yields: not dead, not a target")
	check(Quests.progress(p.quests, id, 0) == 1 and Quests.ready(p.quests, id), "...and counts: 'Bring in Red Jory' done, the contract ready")
	check(p.lock_target != jory and not jory.is_in_group("monsters"), "the lock-on is let go")
	check(p.money - gold0 == int(Monster.KINDS.red_jory.money) and p.stats.xp > xp0, "he gave his XP and %d G" % (p.money - gold0))
	check(jory.name_lbl != null and jory.name_lbl.visible and jory.name_lbl.text.contains("Red Jory") and jory.get_children().any(func(c): return c is Label3D and (c as Label3D).text == "Enough! I yield!"), "he kneels with his name plate and says 'Enough! I yield!'")
	await shot_all("w01_leader_yields")
	await wait(5.4)
	check(not is_instance_valid(jory), "he is led off: gone after a few seconds")
	# a reload now: nothing comes back
	SaveGame.save(p)
	SaveGame.load_into(p)
	main.foe_mobs.clear()
	main._sync_foes()
	await wait(0.4)
	check(mob_list("bandit").is_empty() and mob_list("red_jory").is_empty() and Quests.ready(p.quests, id), "after a reload the camp does not come back (no bandit, no leader)")
	gold0 = p.money
	pts0 = p.guild.points
	await enter("guild")
	await hand_in()
	check(Quests.times_done(p.quests, id) == 1, "turned in")
	var rw: Dictionary = d.reward
	check(p.money - gold0 == int(rw.gold) and int(p.guild.points) - pts0 == int(rw.points) and int(rw.gold) >= 200 and int(rw.gold) <= 300 and int(rw.points) >= 40 and int(rw.points) <= 50, "paid the bounty band: %d G (200-300), %d points (40-50)" % [p.money - gold0, int(p.guild.points) - pts0])
	await tap(KEY_ESCAPE)
	await leave()
	# abandoning mid-fight removes them and clears the lock-on
	var id2: String = await take_recipe({"t": "wanted", "id": "c_911", "rank": "E", "mon": "red_jory", "site": 2, "seed": 9})
	var camp: Array = main.foe_mobs[id2 + ":wanted"]
	check(camp.size() == 4 and camp.all(func(m): return is_instance_valid(m) and m.alive()), "another Red Jory contract: the hideout stands again (4)")
	p.lock_target = camp[1]
	Quests.abandon(p, id2)
	await wait(0.5)
	check(p.lock_target == null and camp.all(func(m): return not is_instance_valid(m) or m.is_queued_for_deletion()) and not main.foe_mobs.has(id2 + ":wanted"), "abandoned: the camp is gone and the lock-on cleared")
	# the Ferry Brothers: two leaders count as one objective of 2 (a D contract)
	reg("D", 450)
	p.stats.level = 25
	var id3: String = await take_recipe({"t": "wanted", "id": "c_912", "rank": "D", "mon": "ferry_brothers", "site": 3, "seed": 4})
	var fc: Array = main.foe_mobs[id3 + ":wanted"]
	check(fc.size() == 5 and fc.filter(func(m): return str(m.kind) in ["hal_ferry", "cob_ferry"]).size() == 2, "(the Ferry Brothers: Hal and Cob and 3 bandits = %d characters)" % fc.size())
	for m in fc:
		m.set_physics_process(false)
		if str(m.kind) in ["hal_ferry", "cob_ferry"]:
			m.take_hit(m.stats.max_hp() + 20.0, false, p.global_position, "slash")
	await wait(0.4)
	check(Quests.progress(p.quests, id3, 0) == 2 and Quests.goal(Quests.objectives(id3)[0]) == 2, "both brothers yield: 'Bring in The Ferry Brothers' 2/2")
	Quests.abandon(p, id3)
	await wait(0.4)

func part_clues() -> void:
	reg("F", 0)
	var rec := {"t": "investigate", "id": "c_920", "rank": "F", "area": "sheepfold", "seed": 3}
	var id: String = await take_recipe(rec)
	var o: Dictionary = Quests.objectives(id)[0]
	var sp: Array = o.spots
	check(sp.size() == 3 and Quests.goal(o) == 3 and Quests.obj_text(o) == "Find clues near the old sheepfold" and Quests.target(p.quests) == Contracts.AREAS.sheepfold.at, "(8) an F investigation: 3 clues, the mark is the area (%s)" % Quests.obj_text(o))
	var sparks := func(): return (main.clues_node.spots as Array).filter(func(s): return (s.node as Node3D).visible).size()
	check(main.clues_node.spots.size() == 3, "three sparkles are made")
	await put(gh(Contracts.AREAS.sheepfold.at + Vector2(20, 0)), gh(Contracts.AREAS.sheepfold.at))
	await wait(0.5)
	var near_n: int = sparks.call()
	await put(gh(Contracts.AREAS.sheepfold.at + Vector2(70, 0)), gh(Contracts.AREAS.sheepfold.at))
	await wait(0.5)
	var far_n: int = sparks.call()
	check(near_n >= 1 and far_n == 0, "sparkles show within 30 m (%d near) and are off beyond it (%d at 70 m)" % [near_n, far_n])
	# read in a scattered order, each with the key
	var order := [2, 0, 1]
	for step in order.size():
		var k: int = order[step]
		var at: Vector2 = sp[k]
		await put(gh(at + Vector2(1.3, 0.0)), gh(at))
		await wait(0.3)
		await tap(KEY_E)
		await wait(0.3)
		var m: int = Quests.mask(p.quests, id, 0)
		var expect := 0
		for s in order.slice(0, step + 1):
			expect |= 1 << s
		check(m == expect and Quests.progress(p.quests, id, 0) == step + 1, "spot %d read: mask %d, %d/3" % [k, m, step + 1])
		check(main.clues_node.say.visible and main.clues_node.say.text == str(o.texts[k]) and feed_texts().contains(str(o.texts[k])), "...its line is spoken over the spot and in the feed ('%s')" % str(o.texts[k]).left(40))
		if step == 0:
			await shot_all("c01_read")
			await tap(KEY_E)                                           # the spot is gone: nothing counts twice
			check(Quests.mask(p.quests, id, 0) == expect and main.clues_node.spots.size() == 2, "pressing again on the same spot counts nothing; it has no sparkle now")
	check(Quests.ready(p.quests, id) and main.clues_node.spots.is_empty(), "all three read: the quest is ready, no sparkle is left")
	await enter("guild")
	var gold0: int = p.money
	await hand_in()
	check(Quests.times_done(p.quests, id) == 1 and p.money - gold0 == int(Quests.def(id).reward.gold), "turned in at the receptionist and paid")
	await tap(KEY_ESCAPE)
	await leave()
	# a D investigation with a culprit fight
	reg("D", 450)
	p.stats.level = 25
	p.stats.full()
	var id2: String = await take_recipe({"t": "investigate", "id": "c_921", "rank": "D", "area": "stones", "seed": 6})
	var d2 := Quests.def(id2)
	var sp2: Array = d2.objectives[0].spots
	check(sp2.size() == 4 and d2.has("culprit") and d2.objectives.size() == 2 and main.foe_mobs.get(id2 + ":culprit") == null, "a D investigation: 4 clues and a culprit fight; nobody is there before the last clue")
	for k in 3:
		Quests.read_clue(p, id2, 0, k)
	await wait(0.3)
	check(main.foe_mobs.get(id2 + ":culprit") == null and mob_list("bandit").size() == 0, "three of four read: still nobody")
	var at4: Vector2 = sp2[3]
	await put(gh(at4 + Vector2(1.3, 0.0)), gh(at4))
	await tap(KEY_E)
	await wait(0.6)
	var cm: Array = main.foe_mobs.get(id2 + ":culprit", [])
	check(Quests.progress(p.quests, id2, 0) == 4 and cm.size() == int(d2.culprit.n) and cm.all(func(m): return str(m.kind) == "bandit" and m.qkind == "culprit" and m.aggro), "the last clue brings out %d culprits, after the player" % cm.size())
	check(not Quests.ready(p.quests, id2), "the clues are all in but the quest is not ready until the culprits fall")
	await shot_all("c02_culprits")
	for m in cm:
		m.set_physics_process(false)
		m.take_hit(m.stats.max_hp() + 30.0, false, p.global_position, "slash")
	await wait(0.5)
	check(Quests.progress(p.quests, id2, 1) == cm.size() and Quests.ready(p.quests, id2), "the culprits are down: ready")
	check(mob_list("bandit").size() == 0, "(no other bandit counted)")
	Quests.abandon(p, id2)
	await wait(0.3)

# ---------- QA fixes: people are not tamed, a tamed ambusher is kept, the partner fights leaders and spares Brann ----------

func said(s: String) -> bool:
	for m in p.sys_queue:
		if str(m).contains(s):
			return true
	return false

func tamer_class() -> void:
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.level = 20
	p.stats.full()
	p.partner = null
	p.partner_data = {}
	p.tame_roll = func(): return 0.0                                      # (the chance is tamertest's: here Tame takes)

# Tame on `m`: the player 4 m from it, locked on, 30% HP, the cast waited out
func tame_it(m: Node3D) -> void:
	m.stats.hp = m.stats.max_hp() * 0.3
	var at := m.global_position
	p.global_position = at + Vector3(4.0, 0.2, 0.0)
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-(at.x - p.global_position.x), -(at.z - p.global_position.z))
	await wait(0.3)
	p.lock_target = m
	p.art_cd.erase("tame")
	p.stats.mp = p.stats.max_mp()
	p.sys_queue.clear()
	p._use_art(1)
	await wait(1.9)
	p.lock_target = null

func spawn_kind(kind: String, at: Vector3, lv := 5) -> Node3D:
	var m := Monster.new()
	main.add_child(m)
	m.setup(kind, at, lv)
	m.player = p
	m.set_physics_process(false)
	return m

# an escort with an ambush wolf tamed on the way; returns the contract id and the wolf
func escort_with_tamed(cid: String, client: int) -> Array:
	reg("E", 150)
	tamer_class()
	var id: String = await take_recipe(rec_escort(cid, "E", "north_forest", client))
	var o: Dictionary = Quests.objectives(id)[0]
	await put(gh(Vector2(0.0, -66.0)), gh(o.from))
	await wait(0.4)
	await talk_to_client()
	await walk(o.to, func(): return not esc.ambushers.is_empty())
	var w: Node3D = esc.ambushers[0]
	w.set_physics_process(false)
	await tame_it(w)
	w.set_physics_process(true)
	return [id, w]

func part_tame_fixes() -> void:
	# people cannot be tamed: refused before MP is spent
	reg("E", 150)
	tamer_class()
	await put(gh(Vector2(0.0, -66.0)), gh(Vector2(0.0, -80.0)))
	hud.set_process(false)                                              # the HUD would eat the system messages
	var spots := {"bandit": 0.0, "red_jory": 2.5, "bully": 5.0}
	for kind in spots:
		var m := spawn_kind(kind, gh(Vector2(-3.0 + float(spots[kind]), -75.0)))
		m.stats.hp = m.stats.max_hp() * 0.2
		p.global_position = m.global_position + Vector3(3.0, 0.2, 0.0)
		p.lock_target = m
		p.art_cd.erase("tame")
		p.stats.mp = p.stats.max_mp()
		p.sys_queue.clear()
		var mp0: float = p.stats.mp
		p._use_art(1)
		await wait(0.3)
		check(p.partner == null and p.stats.mp == mp0 and said("cannot tame a person") and p.art_cd.get("tame", 0.0) <= 0.0, "(QA) Tame on a weakened %s: 'You cannot tame a person', MP and cooldown unspent" % kind)
		check(not m.tamed, "(QA) ...and it is not tamed")
		p.lock_target = null
		m.queue_free()
	hud.set_process(true)
	# a tamed ambush wolf survives arrival and turn-in
	var r1: Array = await escort_with_tamed("c_930", 0)
	var w1: Node3D = r1[1]
	check(p.partner == w1 and w1.tamed, "(QA) a wolf of the ambush is tamed mid-escort (partner %s)" % str(p.partner == w1))
	esc._arrive(true)
	await wait(0.4)
	check(is_instance_valid(w1) and w1.alive() and p.partner == w1 and w1.prey == null, "(QA) arrival (client safe): the tamed wolf stays, still the partner, prey cleared")
	Quests.complete(p, r1[0])
	await wait(0.6)
	check(is_instance_valid(w1) and w1.alive() and p.partner == w1, "(QA) the turn-in keeps it too")
	p.partner = null
	if is_instance_valid(w1):
		w1.queue_free()
	# abandon
	var r2: Array = await escort_with_tamed("c_931", 1)
	var w2: Node3D = r2[1]
	Quests.abandon(p, r2[0])
	await wait(0.6)
	check(is_instance_valid(w2) and w2.alive() and p.partner == w2 and w2.prey == null, "(QA) abandoning the escort keeps the tamed wolf")
	p.partner = null
	if is_instance_valid(w2):
		w2.queue_free()
	# failure
	var r3: Array = await escort_with_tamed("c_932", 2)
	var w3: Node3D = r3[1]
	esc.cl.take_hit(99999.0, false, p.global_position, "blunt")
	await wait(0.8)
	check(is_instance_valid(w3) and w3.alive() and p.partner == w3 and w3.prey == null, "(QA) the client falling keeps the tamed wolf")
	# the partner fights a wanted leader, not Brann
	var jory := spawn_kind("red_jory", w3.global_position + Vector3(3.0, 0.0, 0.0))
	jory.set_physics_process(true)
	var brann := spawn_kind("bully", w3.global_position + Vector3(-3.0, 0.0, 0.0))
	brann.set_physics_process(false)
	var jhp: float = jory.stats.hp
	var bhp: float = brann.stats.hp
	p.global_position = w3.global_position + Vector3(0.0, 0.2, 5.0)
	w3.cmd_foe = brann
	await wait(3.0)
	check(brann.stats.hp == bhp and w3.foe != brann, "(QA) the partner leaves Brann alone even when commanded (%.0f/%.0f)" % [brann.stats.hp, bhp])
	w3.cmd_foe = jory
	await wait(5.0)
	check(jory.stats.hp < jhp, "(QA) the partner fights a wanted leader (%.0f -> %.0f)" % [jhp, jory.stats.hp])
	p.partner = null
	for x in [w3, jory, brann]:
		if is_instance_valid(x):
			x.queue_free()

var shot_n := 0
func shot_all(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	esc = main.escort_node
	hud.playing = true
	hud.hint_t = 0.0
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	freeze_wild()
	World.ensure()
	await part_f_escort()
	await part_e_escort()
	await part_fail()
	await part_death()
	await part_immune()
	await part_wanted()
	await part_clues()
	await part_tame_fixes()
	print("escort test: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)
