extends SceneTree
# The class quests (M4.8a) with real keys (Input.parse_input_event): Corwin and the Swordsman chain (spar lost and won, the warlord,
# the trophy rack, both endings), Orla and the Mage chain (the possessed things, the pages, the grimoire, both endings), refusals, the
# trial rules, save and load at each step, abandoning, dying in the den and old saves.
# Run: bash tools/test.sh classquesttest
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const Classes := preload("res://scripts/classes.gd")
const Relations := preload("res://scripts/relations.gd")
const Screen := preload("res://scripts/screen.gd")
const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Loot := preload("res://scripts/loot.gd")
const Shops := preload("res://scripts/shops.gd")

var fails := 0
var checks := 0
var main: Node
var p
var hud
var I
var folk
var spar

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 1500) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await frames(3)
	key(k, false)
	await frames(4)

# a new game in the test save (or the save loaded)
func boot(load_save := false) -> void:
	if main != null:
		main.queue_free()
		await frames(5)
		Engine.set_meta("boot", "load" if load_save else "title")
	if not load_save:
		for f in [SaveGame.PATH, Settings.PATH]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await frames(20)
	root.size = Vector2i(1280, 720)
	await frames(20)
	p = main.player
	hud = main.hud_node
	I = main.interior_node
	folk = main.class_node
	spar = main.spar_node
	hud.playing = true
	hud.hint_t = 0.0
	await frames(5)

func reload(label: String) -> void:
	check(SaveGame.save(p), label + ": saved")
	await boot(true)
	await frames(40)

# a registered adventurer of `cls` at class level `lv` and guild rank `rank`
func become(cls: String, lv: int, rank := "F") -> void:
	p.guild = {"name": "Tester", "rank": rank, "points": 0, "bully": "won"}      # (Brann keeps to himself)
	p.stats.set_class(cls)
	p.stats.class_levels[cls].lv = lv
	p.stats.level = maxi(p.stats.level, lv)
	p.money = 100
	if cls == "mage":
		p.eq.slots.main = "oak_staff"                  # the class arts need a class weapon
	p.refresh_gear()
	p.stats.full()
	p.quest_rev += 1
	await frames(5)

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z), z)

func at2(v: Vector2) -> Vector3:
	return ground(v.x, v.y)

func put(pos: Vector3, look_at_: Vector3, pitch := -0.15) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await frames(40)

func building(id: String) -> Dictionary:
	for b in I.buildings:
		if b.id == id:
			return b
	return {}

func enter(id: String) -> void:
	if I.inside == id:
		return
	if I.inside != "":
		await leave()
	var b := building(id)
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == id and not I.busy, 900)
	await frames(10)

func leave() -> void:
	if I.inside == "":
		return
	var r: Dictionary = I.rooms[I.inside]
	await put(r.node.to_global(r.exit), r.node.to_global(r.exit + Vector3(0, 0, -2)))
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(10)

func mentor(id: String) -> Node3D:
	return I.rooms["inn" if id == "corwin" else "guild"][id]

func go_to(id: String) -> void:
	await enter("inn" if id == "corwin" else "guild")
	var s := mentor(id)
	var r: Dictionary = I.rooms[I.inside]
	for o in r.people:                                            # the barmaid's round crosses the view at random: hold her still so the layout checks are repeatable
		if o.get("title") == "the barmaid":
			o.path = []
	var from: Vector3 = s.global_position + (r.node as Node3D).global_transform.basis * (Vector3(1.8, 0, 0) if id == "corwin" else Vector3(1.7, 0, 0.7))
	await put(from, s.global_position)

func tv() -> Control:
	return hud.talkview

func ready_talk() -> bool:
	var ok := await until(func() -> bool: return hud.talk_open and tv().age_open > 0.25, 600)
	if ok:
		tv().box.finish()
		await frames(8)
	return ok

func talk() -> bool:
	await frames(6)
	await tap(KEY_E)
	return await ready_talk()

func to_last() -> void:
	var guard := 0
	while hud.talk_open and tv().line_i < (tv().page.lines as Array).size() - 1 and guard < 12:
		await tap(KEY_E)
		tv().box.finish()
		await frames(6)
		guard += 1

func shut() -> void:
	var guard := 0
	while hud.talk_open and guard < 6:
		await tap(KEY_ESCAPE)
		guard += 1
	await frames(8)

# talk, read it all, note it, close
func hear(id: String) -> String:
	await go_to(id)
	if not await talk():
		return ""
	var said := ""
	for l in tv().page.lines:
		said += str(l) + " "
	await shut()
	return said

func options() -> Array:
	var out: Array = []
	for o in tv().page.get("options", []):
		out.append(str(o.text))
	return out

# the M4.6f rules for the talk window
func layout(node: Node3D, h: float, label: String) -> void:
	await frames(60)
	var cam := root.get_camera_3d()
	var vs := root.get_visible_rect().size
	var box: Rect2 = tv().box.get_global_rect()
	var panel: Rect2 = tv().panel.get_global_rect() if tv().panel.visible else Rect2()
	var them := Screen.body_rect(cam, node, h)
	var me := Screen.body_rect(cam, p)
	var head := cam.unproject_position(node.global_position + Vector3.UP * (h - 0.1))
	check(them.has_area() and them.end.y <= box.position.y, "%s: the talker stands above the box (%.0f / %.0f)" % [label, them.end.y, box.position.y])
	check(me.end.y <= box.position.y, "%s: you stand above the box (%.0f / %.0f)" % [label, me.end.y, box.position.y])
	check(Rect2(Vector2.ZERO, vs).has_point(head), "%s: the talker's head is on screen (%s)" % [label, str(head.round())])
	var rects: Dictionary = hud.ui_rects()
	var covered := ""
	for n in rects:
		if (rects[n] as Rect2).has_point(head):
			covered += n + " "
	check(covered == "", "%s: no panel covers the talker's head (%s)" % [label, covered])
	check(not me.has_point(head), "%s: the talker is not hidden behind you (%s / %s)" % [label, str(head.round()), str(me)])
	check(not me.intersects(them), "%s: you stand beside the talker, not over them (%s / %s)" % [label, str(them), str(me)])
	var clash := ""
	for n in rects:
		if n == "window" or n == "talk_options":
			continue
		for w in [box, panel]:
			if w.has_area() and (rects[n] as Rect2).intersects(w):
				clash += n + " "
	check(clash == "", "%s: the window is clear of the HUD (%s)" % [label, clash])
	if panel.has_area():
		check(not panel.intersects(them), "%s: the options do not cover the talker (%s / %s)" % [label, str(panel), str(them)])
		check(not panel.intersects(me), "%s: the options do not cover you (%s / %s)" % [label, str(panel), str(me)])
	var blocked := ""
	var lens: float = cam.global_position.distance_to(node.global_position)
	for s in get_nodes_in_group("standee"):
		var other := s as Node3D
		if other == node or not other.is_visible_in_tree() or cam.global_position.distance_to(other.global_position) > lens:
			continue
		var r := Screen.body_rect(cam, other)
		if r.has_area() and (r.has_point(head) or r.get_area() > vs.x * vs.y * 0.2):
			blocked += "%s@%s " % [str(other.get("title")), str(I.rooms[I.inside].node.to_local(other.global_position).snapped(Vector3.ONE * 0.1)) if I.inside != "" else str(other.global_position)]
	check(blocked == "", "%s: nobody else is in front of the talker or filling the view (%s)" % [label, blocked])

func relation(id: String) -> int:
	return int(p.relations[id].aff) if p.relations.has(id) else -99

func step(id: String) -> int:
	return Quests.current(p.quests, id)

func mobs(id: String, kind := "") -> Array:
	return (folk.mobs.get(id, []) as Array).filter(func(m): return is_instance_valid(m) and m.alive() and (kind == "" or m.kind == kind))

# one monster put right in front of you with 1 HP and struck with the attack key
func strike(m: Node3D) -> bool:
	for tries in 40:
		if not is_instance_valid(m) or not m.alive():
			return true
		m.stats.hp = 1.0
		m.global_position = p.global_position + Basis(Vector3.UP, p.yaw) * Vector3.FORWARD * 1.1
		m.velocity = Vector3.ZERO
		p.stats.full()
		if p._bow():                                  # an arrow flies only from a full draw
			p.poise_t = 2.0                           # (the foe at arm's length must not flinch the draw away)
			key(KEY_F, true)
			for i in 120:
				await physics_frame
				if p.atk_kind == "shot" and p.atk_t >= 0.85:
					break
			key(KEY_F, false)
		else:
			await tap(KEY_F)
		await frames(20)
	return not is_instance_valid(m) or not m.alive()

func read_spot(spot: Vector2, from: Vector2) -> void:
	await put(at2(from), at2(spot))
	await frames(10)
	p.loot.clear()
	await tap(KEY_E)
	await frames(10)

# ---------- the Swordsman ----------

func start_spar() -> bool:
	await go_to("corwin")
	if not await talk():
		return false
	check(options() == ["Spar", "Not yet"], "Corwin offers the spar (%s)" % str(options()))
	await tap(KEY_1)
	return await until(func() -> bool: return spar.state == "fight" and spar.foe != null and is_instance_valid(spar.foe), 900)

func spar_lose() -> void:
	p.stats.full()
	check(await start_spar(), "the spar starts outside after picking Spar")
	await frames(30)
	check(I.inside == "" and p.brawl and main.brawling(), "out in the street, the fight not lethal and the doors shut")
	check(spar.foe.kind == "corwin" and spar.foe.stats.level == 9, "Corwin lv 9 with a sword")
	check(spar.foe.global_position.distance_to(p.global_position) < 8.0, "he stands a few steps off")
	p.stats.hp = 6.0
	p.take_hit(9999.0, false, spar.foe.global_position, spar.foe)
	check(p.stats.hp >= 1.0 and p.dead_t < 0.0, "a blow that would kill floors at 1 HP (%.0f)" % p.stats.hp)
	check(await until(func() -> bool: return spar.state == "" , 900), "the spar ends and cleans up")
	check(step("notched_1") == 0 and not p.brawl and spar.foe == null, "lost: the step stays, nothing left behind")
	check(p.stats.hp >= p.stats.max_hp() * 0.49, "he helps you up (%.0f HP)" % p.stats.hp)

func spar_win() -> void:
	p.stats.full()
	check(await start_spar(), "talking again offers the spar again")
	await frames(30)
	var m: Node3D = spar.foe
	for tries in 60:
		if step("notched_1") != 0 or not is_instance_valid(m):
			break
		m.stats.hp = 1.0
		m.global_position = p.global_position + Basis(Vector3.UP, p.yaw) * Vector3.FORWARD * 1.2
		m.velocity = Vector3.ZERO
		p.stats.full()
		await tap(KEY_F)
		await frames(20)
	check(step("notched_1") == 1, "won with the attack key: on to talking with him (%d)" % step("notched_1"))
	check(is_instance_valid(m) and m.yielded or spar.state != "fight", "he yields and does not die")
	check(await until(func() -> bool: return spar.state == "", 900), "the spar is cleared away")

func corwin_part1() -> void:
	await boot()
	await become("swordsman", 4)
	await go_to("corwin")
	var s := mentor("corwin")
	check(await talk(), "E next to Corwin opens his talk window")
	check(options() == [] and str(tv().page.lines[0]) == "Come back at class level 5.", "class level 4: refused with the reason (%s)" % str(tv().page.lines))
	await shut()
	await become("swordsman", 5)
	await go_to("corwin")
	check(await talk(), "talk at class level 5")
	check(options() == ["Accept", "Not now"], "he offers the job (%s)" % str(options()))
	check(p.relations.has("corwin"), "he is in Relationships from the first words")
	await layout(s, 1.75, "corwin offer")
	await shut()
	var side: Vector3 = (I.rooms.inn.node as Node3D).global_transform.basis * Vector3(0.9, 0, 0)    # walked right up to him
	await put(s.global_position + side, s.global_position)
	check(await talk(), "talk from close up")
	await layout(s, 1.75, "corwin close up")
	var cam := root.get_camera_3d()
	var mine := cam.unproject_position(p.global_position + Vector3.UP * 1.65)
	check(root.get_visible_rect().has_point(mine), "close up: your own head is on screen (%s)" % str(mine.round()))
	await tap(KEY_1)
	check(Quests.is_active(p.quests, "notched_1") and step("notched_1") == 0, "accepted by key 1")
	await shut()
	await reload("taken")
	check(step("notched_1") == 0, "taken: step after a load")
	await spar_lose()
	await reload("after a lost spar")
	check(step("notched_1") == 0 and not p.brawl, "lost spar: nothing saved")
	await spar_win()
	await reload("spar won")
	check(step("notched_1") == 1, "spar won: step after a load")
	await go_to("corwin")
	check(await talk(), "talk to him after the win")
	check((tv().page.lines as Array).size() == 3 and str(tv().page.lines[1]).contains("north-east den"), "he tells the story of the blade")
	await shut()
	var gold: int = p.money
	await go_to("corwin")
	check(await talk() and Quests.times_done(p.quests, "notched_1") == 1, "turned in at him")
	await shut()
	check(p.money == gold + 60, "60 G paid (%d)" % (p.money - gold))
	check(relation("corwin") == 1, "he likes you a little (%d)" % relation("corwin"))

func corwin_part2_to_choice(saves: bool) -> void:
	# level and rank refusals
	await become("swordsman", 9, "E")
	var said := await hear("corwin")
	check(said.contains("Come back at class level 10."), "part 2 refused at class level 9 (%s)" % said)
	await become("swordsman", 10, "F")
	said = await hear("corwin")
	check(said.contains("rank E"), "part 2 refused at rank F (%s)" % said)
	await become("swordsman", 10, "E")
	await go_to("corwin")
	check(await talk() and options() == ["Accept", "Not now"], "at class level 10 and rank E he offers the trial (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	check(step("notched_trial") == 0, "trial taken")
	await leave()
	await frames(20)
	check(mobs("notched_trial", "goblin_warlord").size() == 1 and mobs("notched_trial", "den_goblin").size() == 3, "the warlord and three goblins stand in the den")
	var w: Node3D = mobs("notched_trial", "goblin_warlord")[0]
	check(w.stats.level == 13 and w.spec.big and World.den_blocked(Vector2(w.home.x, w.home.z), 0.2) == false, "a lv 13 warlord on open ground")
	check(not folk.props.rack.visible and main.clues_node.spots.size() == 0, "the rack shows only when its step is current")
	if saves:
		await reload("trial taken")
		check(mobs("notched_trial", "goblin_warlord").size() == 1 and mobs("notched_trial").size() == 4, "trial taken: the warlord stands after a load")
		w = mobs("notched_trial", "goblin_warlord")[0]
		# dying in the den: the step is kept and the warlord heals
		await put(ground(w.global_position.x, w.global_position.z + 1.5), w.global_position)
		w.stats.hp = w.stats.max_hp() * 0.4
		w.state = "chase"
		p.take_hit(99999.0, false, w.global_position, w)
		check(p.dead_t >= 0.0, "you can fall in the den")
		await until(func() -> bool: return p.dead_t < 0.0, 2000)
		check(await until(func() -> bool: return is_instance_valid(w) and w.stats.hp >= w.stats.max_hp() - 0.5, 3000) and step("notched_trial") == 0, "the warlord is whole again and the step stays")
	# abandoning despawns, gives back nothing, and can be taken again
	Quests.abandon(p, "notched_trial")
	await frames(20)
	check(mobs("notched_trial").is_empty() and not folk.props.rack.visible, "abandoned: the den empties")
	await go_to("corwin")
	check(await talk() and options() == ["Accept", "Not now"], "and he offers it again (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(20)
	await put(ground(121.0, -100.0), ground(121.0, -103.0))
	var wl: Node3D = mobs("notched_trial", "goblin_warlord")[0]
	check(await strike(wl), "the warlord falls to the attack key")
	check(step("notched_trial") == 1, "on to the rack")
	for m in mobs("notched_trial"):
		m.queue_free()
	await frames(20)
	check(folk.props.rack.visible and main.clues_node.spots.size() == 1, "the rack stands with a sparkle on it")
	if saves:
		await reload("warlord dead")
		check(step("notched_trial") == 1 and folk.props.rack.visible and mobs("notched_trial").is_empty(), "warlord dead: step and no warlord after a load")
	await read_spot(ClassQ.RACK_READ, ClassQ.RACK_READ + Vector2(0.0, 1.2))
	check(p.inv.count_all("notched_relic") == 1, "the blade is taken from the rack")
	check(step("notched_trial") == 2 and not folk.props.rack.visible, "and the rack goes, on to Corwin's question")
	check(not Shops.can_sell("notched_relic") and Items.kind("notched_relic") == "key", "it cannot be sold or thrown away before the choice")
	if saves:
		await reload("blade taken")
		check(step("notched_trial") == 2 and p.inv.count_all("notched_relic") == 1, "blade taken: kept after a load")
	await go_to("corwin")
	check(await talk(), "he sees the blade")
	await to_last()
	check(options() == ["Give it back", "Keep it"], "the choice (%s)" % str(options()))
	await layout(mentor("corwin"), 1.75, "blade choice")

func branch_return() -> void:
	await corwin_part1()
	await corwin_part2_to_choice(true)
	await tap(KEY_1)
	check(Quests.choice(p.quests, "notched_trial.blade") == "return" and step("notched_trial") == 3, "given back: on to handing it over")
	await shut()
	await reload("chosen")
	check(step("notched_trial") == 3 and Quests.choice(p.quests, "notched_trial.blade") == "return", "choice after a load")
	await go_to("corwin")
	check(await talk() and Quests.times_done(p.quests, "notched_trial") == 1, "handed over and done")
	await shut()
	check(p.inv.count_all("notched_relic") == 0 and p.inv.count_all("notched_blade") == 0, "the blade is his again")
	check(p.perks == ["notched_stance"], "Notched Stance (%s)" % str(p.perks))
	check(relation("corwin") == 2, "he is a friend (%d)" % relation("corwin"))
	check(p.blocked_damage(100.0) == 16.0, "blocking takes 20%% less (%.0f)" % p.blocked_damage(100.0))
	var rows := Classes.promotion_rows("swordsman", 30, "D", p.quests)
	check(rows.any(func(r): return r.key == "trial" and r.ok and str(r.text).contains("Notched Blade")), "the trial row is met (%s)" % str(rows.filter(func(r): return r.key == "trial")))
	check((await hear("corwin")).contains("My sword is home"), "his lines change")
	await reload("returned")
	check(p.perks == ["notched_stance"] and p.blocked_damage(100.0) == 16.0 and Quests.times_done(p.quests, "notched_trial") == 1, "perk and effect after a load")
	check(mobs("notched_trial").is_empty() and not folk.props.rack.visible, "nothing left in the den")

func branch_keep() -> void:
	await corwin_part1()
	await corwin_part2_to_choice(false)
	await tap(KEY_2)
	check(Quests.choice(p.quests, "notched_trial.blade") == "keep" and Quests.ready(p.quests, "notched_trial"), "kept")
	await shut()
	await go_to("corwin")
	check(await talk() and Quests.times_done(p.quests, "notched_trial") == 1, "and turned in")
	await shut()
	check(p.inv.count_all("notched_relic") == 0 and p.inv.count_all("notched_blade") == 1, "the sword is yours")
	check(p.perks.is_empty() and p.blocked_damage(100.0) == 20.0, "no perk, blocking as before")
	check(relation("corwin") == 0, "disappointed (%d)" % relation("corwin"))
	var res: Dictionary = p.eq.equip(p.inv, "notched_blade", "bag", -1, 10)
	p.refresh_gear()
	check(res.ok and p.stats.weapon_atk > float(Gear.info("knight_sword").stats.atk), "equippable and a little above the best lv 10 shop sword (%.0f)" % p.stats.weapon_atk)
	check(Classes.promotion_rows("swordsman", 30, "D", p.quests).any(func(r): return r.key == "trial" and r.ok), "the trial row is met")
	check(Shops.SHOPS.keys().all(func(s): return not Shops.stock(s).has("notched_blade") and not Shops.stock(s).has("talking_grimoire")) and not Gear.pool([], 10).has("notched_blade"), "never in shops or loot")
	await reload("kept")
	check(p.eq.count("notched_blade") == 1 and p.perks.is_empty(), "the sword after a load")
	check((await hear("corwin")).contains("It suits you"), "cold lines")

# ---------- the Mage ----------

func orla_part1() -> void:
	await boot()
	await become("mage", 5)
	await go_to("orla")
	var s := mentor("orla")
	check(await talk() and options() == ["Accept", "Not now"], "Magister Orla offers the job (%s)" % str(options()))
	await layout(s, 1.7, "orla offer")
	await tap(KEY_1)
	check(step("overdue_1") == 0, "accepted")
	await shut()
	await leave()
	await frames(20)
	var things := mobs("overdue_1")
	check(things.size() == 3, "three possessed things about town (%d)" % things.size())
	for m in things:
		var at := Vector2(m.home.x, m.home.z)
		check(not World.on_road(at.x, at.y) and not World.block_at(at.x, at.y), "on free ground off the road (%s)" % str(at))
		var ball := PhysicsShapeQueryParameters3D.new()           # and no wall within reach of it
		ball.shape = SphereShape3D.new()
		ball.shape.radius = 1.0
		ball.transform.origin = Vector3(at.x, World.height(at.x, at.y) + 1.3, at.y)
		ball.collision_mask = 1
		ball.exclude = [p.get_rid()]
		check(p.get_world_3d().direct_space_state.intersect_shape(ball, 1).is_empty(), "no wall beside it (%s)" % str(at))
	await reload("overdue taken")
	things = mobs("overdue_1")
	check(things.size() == 3, "after a load they are back")
	for i in things.size():
		var m: Node3D = things[i]
		var at := Vector2(m.home.x, m.home.z)
		await put(ground(at.x, at.y + 1.4), ground(at.x, at.y))
		check(await strike(m), "possessed thing %d falls to the attack key" % (i + 1))
	check(step("overdue_1") == 1, "on to the torn pages")
	check(folk.props.pages.visible and main.clues_node.spots.size() == 1, "the pages lie at the last spot")
	await reload("things quieted")
	check(step("overdue_1") == 1 and mobs("overdue_1").is_empty(), "no things after a load")
	await read_spot(ClassQ.POSSESSED[2], ClassQ.POSSESSED[2] + Vector2(0.0, 1.2))
	check(step("overdue_1") == 2 and not folk.props.pages.visible, "pages read")
	await go_to("orla")
	check(await talk() and Quests.times_done(p.quests, "overdue_1") == 1, "told Orla, done")
	await shut()
	check(relation("orla") == 1, "she likes you a little")

func orla_part2_to_choice(saves: bool) -> void:
	await become("mage", 10, "F")
	check((await hear("orla")).contains("rank E"), "refused at rank F")
	await become("mage", 10, "E")
	await go_to("orla")
	check(await talk() and options() == ["Accept", "Not now"], "the trial offered (%s)" % str(options()))
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(20)
	check(mobs("overdue_trial").is_empty() and step("overdue_trial") == 0, "no grimoire until you get there")
	await put(at2(ClassQ.GRIMOIRE + Vector2(0.0, 8.0)), at2(ClassQ.GRIMOIRE))
	await frames(10)
	check(step("overdue_trial") == 0, "not quite there")
	await put(at2(ClassQ.GRIMOIRE + Vector2(0.0, 4.5)), at2(ClassQ.GRIMOIRE))
	check(await until(func() -> bool: return step("overdue_trial") == 1, 300), "reaching the stones")
	await until(func() -> bool: return mobs("overdue_trial").size() == 1, 300)
	var g: Node3D = mobs("overdue_trial")[0]
	check(g.kind == "grimoire" and g.stats.level == 12, "the grimoire lv 12 floats there")
	if saves:
		await reload("at the stones")
		check(step("overdue_trial") == 1 and mobs("overdue_trial").size() == 1, "at the stones: it floats there after a load")
		g = mobs("overdue_trial")[0]
	p.stats.full()
	await put(at2(ClassQ.GRIMOIRE + Vector2(0.0, 8.0)), at2(ClassQ.GRIMOIRE))
	g.anger()
	var hp: float = p.stats.hp
	check(await until(func() -> bool: return p.stats.hp < hp, 1200), "its bolts hit (%.0f -> %.0f)" % [hp, p.stats.hp])
	p.stats.full()
	g.take_hit(g.stats.max_hp() * 0.55, false, p.global_position, "slash", 0.0)
	await frames(10)
	check(g.minions.size() == 2 and g.minions.all(func(m): return is_instance_valid(m) and m.kind == "possessed"), "at half health it calls two things (%d)" % g.minions.size())
	var minions: Array = g.minions.duplicate()
	await put(at2(ClassQ.GRIMOIRE + Vector2(0.0, 3.0)), at2(ClassQ.GRIMOIRE))
	for m in minions:
		m.queue_free()
	await frames(5)
	check(await strike(g), "the grimoire is beaten with the attack key")
	check(is_instance_valid(g) == false or g.yielded, "it yields")
	check(await until(func() -> bool: return step("overdue_trial") == 2 and folk.props.book.visible, 400), "and lies there as a book")
	check(p.quests.active.has("overdue_trial"), "counted without pay")
	if saves:
		await reload("beaten")
		check(step("overdue_trial") == 2 and folk.props.book.visible and mobs("overdue_trial").is_empty(), "beaten: the book after a load")
	var book: Node3D = folk.props.book
	await put(ground(book.global_position.x, book.global_position.z + 1.5), book.global_position)
	check(await talk() and str(tv().page.who) == "The grimoire", "E on the book (%s)" % str(tv().page.get("who", "")))
	await to_last()
	check(options() == ["Seal it", "Strike a bargain"], "the choice (%s)" % str(options()))
	await layout(book, 0.8, "grimoire choice")

func branch_seal() -> void:
	await orla_part1()
	await orla_part2_to_choice(true)
	await tap(KEY_1)
	check(Quests.choice(p.quests, "overdue_trial.grimoire") == "seal" and step("overdue_trial") == 3, "sealed")
	await shut()
	await frames(10)
	check(not folk.props.book.visible, "the book is gone")
	await reload("sealed")
	check(step("overdue_trial") == 3 and not folk.props.book.visible and mobs("overdue_trial").is_empty(), "choice after a load")
	await go_to("orla")
	check(await talk() and Quests.times_done(p.quests, "overdue_trial") == 1, "told Orla")
	await shut()
	check(p.perks == ["sealbound"] and relation("orla") == 2, "Sealbound and a friend (%s, %d)" % [str(p.perks), relation("orla")])
	await leave()
	p.stats.full()
	var slot := -1
	var bar: Array = p.arts_bar()
	for i in bar.size():
		if str(bar[i][0]) == "fire_bolt":
			slot = i
	check(slot >= 0 and p.art_tier("fire_bolt", bar[slot][1]) == 2, "Fire Bolt stands at tier 2")
	await put(ground(0.0, -40.0), ground(0.0, -50.0))
	await tap(KEY_1 + slot)
	check(int(p.cast.get("tier", 0)) == 2, "and is cast at tier 2 (%s)" % str(p.cast.get("tier", "no cast")))
	await frames(200)
	await reload("sealbound")
	check(p.perks == ["sealbound"] and p.art_tier("ice_lance", {"tier": 1}) == 2, "perk and effect after a load")
	p.tier_override = 4
	check(p.art_tier("fire_bolt", {"tier": 1}) == 4, "the debug tier still wins")
	p.tier_override = 0
	var rows := Classes.promotion_rows("mage", 30, "D", p.quests)
	check(rows.any(func(r): return r.key == "trial" and r.ok and str(r.text).contains("Overdue")), "trial row met (%s)" % str(rows.filter(func(r): return r.key == "trial")))

func branch_bargain() -> void:
	await orla_part1()
	await orla_part2_to_choice(false)
	await tap(KEY_2)
	check(Quests.choice(p.quests, "overdue_trial.grimoire") == "bargain", "a bargain")
	await shut()
	await go_to("orla")
	check(await talk() and Quests.times_done(p.quests, "overdue_trial") == 1, "told Orla")
	await shut()
	check(p.inv.count_all("talking_grimoire") == 1 and p.perks.is_empty(), "the grimoire is yours, no perk")
	check(relation("orla") == 0 and p.relations.has("grimoire"), "Orla uneasy, the grimoire in Relationships")
	var mp: float = p.stats.max_mp()
	var matk: float = p.stats.matk()
	var res: Dictionary = p.eq.equip(p.inv, "talking_grimoire", "bag", -1, 10)
	p.refresh_gear()
	check(res.ok and p.stats.gear_int == 2.0 and p.stats.gear_mp >= 10.0 and p.stats.max_mp() > mp + 20.0 and p.stats.matk() > matk, "INT +2, MP +10 while worn (%.0f -> %.0f)" % [mp, p.stats.max_mp()])
	await leave()
	folk.roll = func() -> float: return 0.0
	var before: int = folk.said
	await put(ground(0.0, -40.0), ground(0.0, -50.0))
	var m: CharacterBody3D = main.debug_spawn("slime", 1)
	await frames(10)
	check(await strike(m), "a slime killed")
	await frames(10)
	check(folk.said > before, "it remarks on the kill (%d)" % folk.said)
	var after: int = folk.said
	m = main.debug_spawn("slime", 1)
	await frames(10)
	await strike(m)
	await frames(10)
	check(folk.said <= after + 1, "not again so soon (only a level-up line may follow)")
	after = folk.said
	p.stats.hp = p.stats.max_hp() * 0.2
	await frames(20)
	check(folk.said == after + 1, "a remark when you are badly hurt")
	await frames(30)
	check(folk.said == after + 1, "once per fight")
	p.stats.full()
	await frames(5)
	after = folk.said
	p.add_xp(100000)
	await frames(10)
	check(folk.said == after + 1, "a remark on a new level")
	check(hud.feed_items.any(func(it): return ((it[0] as Control).get_child(0) as Label).text.contains("Grimoire: ")), "in the message feed")
	await reload("bargain")
	check(p.eq.count("talking_grimoire") == 1 and p.stats.gear_int == 2.0, "worn after a load")
	check((await hear("orla")).contains("I can hear it"), "her uneasy line")

# ---------- refusals and the trial rules ----------

func refusals() -> void:
	for cls in ["thief", "tamer"]:
		await boot()
		await become(cls, 20, "D")
		var said := await hear("corwin")
		check(said.contains("A good day") and not said.contains("That is for"), "%s: Corwin only passes the time (%s)" % [cls, said])
		said = await hear("orla")
		check(said.contains("Archive hours") and Quests.can_accept(p.quests, "overdue_1", "D", 0, Quests.player_ctx(p)) == "That is for a Mage.", "%s: Orla too, and the engine refuses (%s)" % [cls, said])
		check(Quests.can_accept(p.quests, "notched_1", "D", 0, Quests.player_ctx(p)) == "That is for a Swordsman.", "%s: not a swordsman's job" % cls)
		check(Quests.listing(p.quests, "D", 2000, Quests.player_ctx(p)).any(func(e): return e.id == "trial_adv"), "%s: the yeti trial is still on the board" % cls)
		check(Classes.trial_for(cls) == "trial_adv", "%s: trial_adv is its trial" % cls)
	await boot()
	await become("swordsman", 20, "D")
	check(not Quests.listing(p.quests, "D", 2000, Quests.player_ctx(p)).any(func(e): return e.id == "trial_adv"), "a swordsman does not see trial_adv on the board")
	check(Quests.can_accept(p.quests, "trial_adv", "D", 2000, Quests.player_ctx(p)) == "Your mentor sets your trial.", "and cannot take it")
	check(Classes.trial_for("knight") == "notched_trial" and Classes.trial_for("wizard") == "overdue_trial", "a promoted class follows its first class")
	var row := Classes.promotion_rows("swordsman", 30, "D", {"done": {}}).filter(func(r): return r.key == "trial")
	check(row.size() == 1 and str(row[0].text) == "Pass the class trial: The Notched Blade" and not row[0].ok, "the row names the chain trial (%s)" % str(row))
	for cls in ["swordsman", "mage"]:
		check(Classes.promotion_rows(cls, 30, "D", {"done": {"trial_adv": 1}}).any(func(r): return r.key == "trial" and r.ok), "%s: an old done trial_adv still counts" % cls)

func old_save() -> void:
	await boot()
	await become("swordsman", 10, "E")
	p.perks = ["notched_stance"]
	check(SaveGame.save(p), "saved")
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text())
	f.close()
	(j as Dictionary).erase("perks")
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(j))
	f.close()
	await boot(true)
	await frames(30)
	check(p.perks == [] and p.guild.get("name", "") == "Tester", "a save without perks loads with none")
	p.perks = ["sealbound", "nonsense", "sealbound"]
	check(SaveGame.save(p), "saved again")
	await boot(true)
	await frames(30)
	check(p.perks == ["sealbound"], "unknown and doubled perks are dropped (%s)" % str(p.perks))

func _run() -> void:
	await refusals()
	await branch_return()
	await branch_keep()
	await branch_seal()
	await branch_bargain()
	await old_save()
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)
