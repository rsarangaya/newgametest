extends SceneTree
# Windowed: the opening chapter (M4.2) played from the start with real key presses and mouse clicks: register at the guild, take the herb job at
# the board, pick 5 herbs (E), hand them in, take the slime job, kill 5 slimes (the attack key), hand them in, take the delivery job, buy 3 potions
# at Aldwick Goods, talk to the farmer (the one without potions first), hand in the delivery. Each job pays exactly what it says, once. Then the herbs'
# regrowth, the herb/loot prompt (the nearer wins) and a save and reload in the middle of a job.
# Run: godot --path godot -s res://tests/chaptertest.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const SaveGame := preload("res://scripts/savegame.gd")
var out := "user://chapter"
var fails := 0
var main: Node
var p
var hud
var g
var I
var farm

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

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true).timeout

func key(k: Key, down := true, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, uni := 0) -> void:
	key(k, true, uni)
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

func prog(id: String) -> Array:
	return p.quests.active[id].progress if p.quests.active.has(id) else []

# through a building's front door (E), and back out through its inner door (E)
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

func board_take(id: String) -> void:
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.is_open and hud.boardview.ids().has(id), "the board offers %s" % id)
	hud.boardview.select(id)
	await wait(0.2)
	await click_in(hud.boardview, "Accept")
	check(Quests.is_active(p.quests, id), "%s taken at the board" % id)
	await tap(KEY_ESCAPE)
	await wait(0.2)
	check(not hud.shop_open and not p.ui_lock, "the board closed")

func hand_in(id: String, gold: int, pts: int) -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	var m0: int = p.money
	var p0: int = int(p.guild.get("points", 0))
	await tap(KEY_E)
	await wait(0.4)
	check(g.open and p.money == m0 + gold and int(p.guild.points) == p0 + pts and Quests.times_done(p.quests, id) >= 1 and not Quests.is_active(p.quests, id), "%s handed in: +%d G, +%d points (%d G, %d points)" % [id, gold, pts, p.money - m0, int(p.guild.points) - p0])
	await tap(KEY_ESCAPE)
	await wait(0.3)

func register() -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.4)
	await click_in(g.panel, "Register")
	g.name_edit.grab_focus()
	await tap(KEY_A, KEY_A)
	for c in "ria":
		await tap(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))
	await click_in(g.panel, "Continue")
	await click_in(g.panel, "Touch the crystal")
	await wait(6.5)
	await click_in(g.panel, "Receive guild card")
	check(g.registered() and p.stats.cls == "wanderer", "registered, still an Adventurer")
	await click_in(g.panel, "Close")
	var dbg: Control = hud.debugview                    # the level and the skill the guild asks, without the grind
	dbg.act_level(5)
	dbg.act_skill("sword", 3)
	await tap(KEY_E)
	await wait(0.4)
	await click_in(g.panel, "Apply for a class")
	await click_in(g.panel, "apply_swordsman")
	await click_in(g.panel, "Yes, become a Swordsman")
	check(p.stats.cls == "swordsman", "applied: a Swordsman")
	await click_in(g.panel, "Close")

func pick_herbs(n: int) -> void:
	for i in n:
		var sp: Vector3 = farm.spot_pos(i)
		await put(sp + Vector3(1.0, 0, 0), sp)
		check(hud.prompt.contains("Pick the healing herb"), "herb %d: the prompt reads '%s'" % [i + 1, hud.prompt])
		await tap(KEY_E)
		await wait(0.2)
		check(p.inv.count("healing_herb") == i + 1 and not farm.standing(i), "herb %d picked (bag %d), the plant is gone" % [i + 1, p.inv.count("healing_herb")])

func kill_slimes(n: int) -> void:
	var t0 := Time.get_ticks_msec()
	while int(prog("slime_farm")[0]) < n and Time.get_ticks_msec() - t0 < 120000:
		var best = null
		var bd := 1e9
		for m in get_nodes_in_group("monsters"):
			if m.alive() and m.kind == "slime":
				var d: float = m.global_position.distance_to(p.global_position)
				if d < bd:
					bd = d
					best = m
		if best == null:
			await wait(1.0)
			continue
		p.stats.full()
		var to: Vector3 = best.global_position - p.global_position
		to.y = 0
		var dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		p.global_position = best.global_position - dir * 1.2 + Vector3.UP * 0.2
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-dir.x, -dir.z)
		await tap(KEY_F)
		await wait(0.25)

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	farm = null
	for c in main.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("farm.gd"):
			farm = c
	check(farm != null and farm.SPOTS.size() >= 8, "the farm node exists with %d herb spots" % (farm.SPOTS.size() if farm else 0))
	hud.playing = true
	hud.hint_t = 0.0
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	p.play.hits = 220
	p.play.kills = 45
	p.play.blocks = 60
	await enter("guild")
	await shot("c01_hall")
	# before registering: the board refuses, the quest is not taken
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.is_open and hud.boardview.ids().is_empty() and hud.boardview.rows().is_empty(), "unregistered: the board lists nothing")
	await tap(KEY_ESCAPE)
	await wait(0.2)
	await register()
	var money_start: int = p.money
	# 1. herbs
	await board_take("herbs")
	await leave()
	await put(farm.spot_pos(0) + Vector3(3, 0, 0), farm.spot_pos(0))
	await shot("c02_herbs")
	await pick_herbs(5)
	check(Quests.ready(p.quests, "herbs") and prog("herbs") == [5], "5 herbs: the job is ready")
	check(hud.feed_items.size() <= hud.FEED_MAX, "the feed holds at most %d boxes (%d)" % [hud.FEED_MAX, hud.feed_items.size()])
	await enter("guild")
	await hand_in("herbs", 40, 5)
	check(p.inv.count("healing_herb") == 0 and p.money == money_start + 40, "the herbs were taken, 40 G paid (%d)" % p.money)
	# 2. slimes
	await board_take("slime_farm")
	check(not hud.boardview.ids().has("delivery"), "(the delivery waits)")
	await leave()
	await put(Vector3(56, 0.5, 140), Vector3(56, 0, 153))
	await shot("c03_slimes")
	await kill_slimes(5)
	check(prog("slime_farm") == [5] and Quests.ready(p.quests, "slime_farm"), "5 slimes killed with the attack key: ready (%s)" % str(prog("slime_farm")))
	await shot("c04_slimes_done")
	await enter("guild")
	var pot0: int = p.inv.count("potion_hp")
	await hand_in("slime_farm", 60, 10)
	check(p.inv.count("potion_hp") == pot0 + 2, "slime job: 2 potions in the bag (%d)" % p.inv.count("potion_hp"))
	# 3. the delivery
	await board_take("delivery")
	await leave()
	# the farmer without potions: he says what is missing
	p.inv.remove("potion_hp", p.inv.count("potion_hp"))
	var fp: Vector3 = farm.farmer.global_position
	await put(fp + Vector3(0, 0, -1.6), fp)
	check(hud.prompt.contains("Talk to the farmer"), "near the farmer: '%s'" % hud.prompt)
	await tap(KEY_E)
	await wait(0.3)
	check(prog("delivery") == [0] and farm.farmer.say.text.contains("3 Healing potions"), "no potions: he says what is missing (\"%s\")" % farm.farmer.say.text)
	# buy the potions at Aldwick Goods
	await enter("shop")
	var keeper = null
	for s in I.rooms.shop.people:
		if s.title == "the shopkeeper":
			keeper = s
	await put(keeper.global_position + Vector3(0, 0, -1.4), keeper.global_position)
	await tap(KEY_E)
	await wait(0.4)
	check(hud.shop_open and hud.service == hud.shopview, "the shop window opened")
	var sv = hud.shopview
	sv.select_id("potion_hp")
	sv.set_amount(3)
	var m0: int = p.money
	sv.act_main()
	check(p.inv.count("potion_hp") == 3 and p.money < m0, "3 potions bought for %d G" % (m0 - p.money))
	check(p.money + 75 >= m0 - 10 and 120 > (m0 - p.money), "the delivery's 120 G is more than the potions cost")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	await leave()
	await put(fp + Vector3(0, 0, -1.6), fp)
	await tap(KEY_E)
	await wait(0.3)
	check(prog("delivery") == [1] and p.inv.count("potion_hp") == 0 and Quests.ready(p.quests, "delivery"), "the farmer takes the 3 potions: delivery ready")
	check(farm.farmer.say.text.contains("Just what we needed"), "...and thanks you (\"%s\")" % farm.farmer.say.text)
	await shot("c05_farmer")
	await enter("guild")
	await hand_in("delivery", 120, 10)
	check(int(p.guild.points) == 25, "guild points after the chapter: 25 (%d)" % int(p.guild.points))
	await shot("c06_card")
	# the herbs are repeatable and the cave job (M4.3a) follows the delivery; the first three are gone from the board
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.ids().filter(func(i): return not str(i).begins_with("c_")) == ["herbs", "cave_rats"], "the board offers the herb job again and the cave job: %s" % str(hud.boardview.ids()))
	await tap(KEY_ESCAPE)
	await wait(0.2)
	await leave()
	# herbs grow back after REGROW seconds
	check(not farm.standing(0) and farm.left[0] > 0.0, "a picked plant is still gone")
	farm.left[0] = 0.2
	await wait(0.6)
	check(farm.standing(0) and farm.mm.get_instance_transform(0).basis.get_scale().x > 0.5, "...and grows back")
	# the nearer of a herb and a pickup takes the prompt and the key
	var sp: Vector3 = farm.spot_pos(1)
	farm.left[1] = 0.0
	farm.mm.set_instance_transform(1, farm._xf(1))
	var pick1: Dictionary = p.loot.spawn("jerky", 1, sp + Vector3(2.0, 0, 0))
	pick1.age = 1.0
	await put(sp + Vector3(0.8, 0, 0), sp)
	await wait(0.3)
	check(hud.prompt.contains("Pick the healing herb"), "herb 0.8 m, pickup 1.2 m (it is 2.0 m from the herb): the herb's prompt (%s)" % hud.prompt)
	var herbs0: int = p.inv.count("healing_herb")
	var jer0: int = p.inv.count("jerky")
	await tap(KEY_E)
	await wait(0.2)
	check(p.inv.count("healing_herb") == herbs0 + 1 and p.inv.count("jerky") == jer0, "...E takes the herb, not the pickup")
	var pick2: Dictionary = p.loot.spawn("jerky", 1, sp + Vector3(3.5, 0, 0))
	pick2.age = 1.0
	await put(sp + Vector3(2.0, 0, 0), sp)
	await wait(0.3)
	check(hud.prompt.contains("Pick up"), "pickup 1.5 m, herb 2.0 m: the pickup's prompt (%s)" % hud.prompt)
	herbs0 = p.inv.count("healing_herb")
	await tap(KEY_E)
	await wait(0.2)
	check(p.inv.count("jerky") == jer0 + 1 and p.inv.count("healing_herb") == herbs0, "...E takes the pickup, not the herb")
	# a save and reload in the middle of a job: the job and the points stay, the herbs are all back
	p.global_position = Vector3(-30, 0.5, 110)
	Quests.accept(p, "herbs")
	var before := JSON.stringify(p.quests)
	check(SaveGame.save(p), "saved")
	p.quests = Quests.blank()
	p.guild = {}
	check(SaveGame.load_into(p), "loaded")
	check(JSON.stringify(p.quests) == before and int(p.guild.get("points", 0)) == 25, "the job, the finished jobs and the points are back after loading")
	print("chapter test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
