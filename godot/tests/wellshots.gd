extends SceneTree
# Windowed screenshots of M4.7b at 1280x720 and 1920x1080: the well with Old Hanne, the clue spots, the priest inside the church, Mira's
# talk and her choice, both ways, the hero's statue close up with its plaque, the church prices and his cold line, the quest log.
# Run: bash tools/test.sh --window wellshots
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Sides := preload("res://scripts/sidequests.gd")
const World := preload("res://scripts/world.gd")
const Screen := preload("res://scripts/screen.gd")
var out := "user://test/wellshots"
var main: Node
var p
var I
var hud
var side

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save")
		quit(1)
		return
	for f in [SaveGame.PATH, Settings.PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	print("shot %s %s" % [n, img.get_size()])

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
	await frames(60)

func clear_feed() -> void:
	for it in hud.feed_items:
		if is_instance_valid(it[0]):
			it[0].queue_free()
	hud.feed_items.clear()
	p.sys_queue.clear()

# the talk window over `node`, its last line unless `first`
func talk(id: String, node: Node3D, name_: String, first := false) -> void:
	hud.open_talk(id, node)
	await frames(30)
	if not first:
		while hud.talkview.line_i < (hud.talkview.page.lines as Array).size() - 1:
			hud.talkview.line_i += 1
			hud.talkview._say()
	hud.talkview.box.finish()
	await frames(60)
	clear_feed()
	await frames(5)
	await shot(name_)

func priest() -> Node3D:
	for s in I.rooms.church.people:
		if s.has_meta("church"):
			return s
	return null

func church(on: bool) -> void:
	if on:
		var b: Dictionary = {}
		for x in I.buildings:
			if x.id == "church":
				b = x
		await put(b.door_out + b.face_out * 1.0, b.door_out)
		I.enter("church")
		await frames(90)
		var pr := priest()
		var r: Dictionary = I.rooms.church
		await put(pr.global_position + r.node.global_transform.basis * Vector3(0.3, 0, -1.7), pr.global_position)
	else:
		I.leave()
		await frames(90)

# the quest state at one step (a finished choice or not)
func at_step(upto: int, fate := "") -> void:
	p.quests = Quests.blank()
	p.quests.active["well"] = {"progress": [], "track": true}
	var goals := []
	for i in Quests.objectives("well").size():
		var o: Dictionary = Quests.objectives("well")[i]
		goals.append(((1 << (o.spots as Array).size()) - 1 if str(o.type) == "clue" else 1) if i < upto else 0)
	p.quests.active.well.progress = goals
	if fate != "":
		p.quests.choices["well.fate"] = fate
	p.quest_rev += 1

func _run() -> void:
	await frames(60)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	I = main.interior_node
	side = main.side_node
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(30)
		p.quests = Quests.blank()
		p.relations = {}
		p.guild = {"name": "Tester", "rank": "F", "points": 0}
		p.money = 1000
		p.stats.level = 10
		p.respecs = 1
		p.quest_rev += 1
		# the well and Hanne, the sob
		await put(at2(Sides.WELL + Vector2(1.0, 6.0)), at2(Sides.WELL))
		side.cry_t = 0.0
		await frames(20)
		clear_feed()
		await shot("01_well" + s)
		await put(at2(Sides.HANNE_AT + Vector2(-0.3, 1.8)), at2(Sides.HANNE_AT))
		await talk("hanne", side.people.hanne, "02_offer_hanne" + s)
		hud.close_talk()
		await frames(10)
		# the notice board and the diary
		at_step(0)
		await put(at2(Sides.NOTICE + Vector2(-0.6, -1.6)), at2(Sides.NOTICE), -0.2)
		clear_feed()
		await shot("03_notice" + s)
		main.clues_node.read(0)
		await frames(30)
		await shot("04_notice_read" + s)
		await put(at2(Sides.DIARY + Vector2(0.0, 2.0)), at2(Sides.DIARY), -0.3)
		clear_feed()
		await shot("05_diary" + s)
		clear_feed()
		main.clues_node.read(0)
		await frames(30)
		await shot("05b_diary_read" + s)
		# the priest inside the church
		at_step(1)
		await church(true)
		clear_feed()
		await talk("priest", priest(), "06_priest_history" + s, true)
		hud.close_talk()
		await church(false)
		# Mira appears, tells, asks
		at_step(3)
		await put(at2(Sides.WELL + Vector2(0.5, 5.5)), at2(Sides.WELL))
		side.cry_t = 0.0
		await frames(20)
		clear_feed()
		await shot("07_mira_appears" + s)
		await put(at2(Sides.MIRA_AT + Vector2(0.2, 1.9)), at2(Sides.MIRA_AT))
		await talk("mira", side.people.mira, "08_mira_tells" + s, true)
		hud.close_talk()
		await frames(10)
		await talk("mira", side.people.mira, "09_choice" + s)
		hud.talkview.pick(0)
		await frames(30)
		hud.talkview.box.finish()
		await frames(30)
		await shot("10_choice_church" + s)
		hud.close_talk()
		await frames(10)
		at_step(3)
		await frames(30)
		await talk("mira", side.people.mira, "11_choice_again" + s)
		hud.talkview.pick(1)
		await frames(30)
		hud.talkview.box.finish()
		await frames(30)
		await shot("12_choice_business" + s)
		hud.close_talk()
		await frames(10)
		# the reeds
		at_step(6, "business")
		await put(at2(Sides.REEDS + Vector2(1.6, -2.2)), at2(Sides.REEDS + Vector2(-0.6, 0.0)), -0.3)
		clear_feed()
		await shot("13_reeds" + s)
		# she takes the locket
		at_step(7, "business")
		p.inv.add("lost_locket", 1)
		await put(at2(Sides.MIRA_AT + Vector2(0.2, 1.9)), at2(Sides.MIRA_AT))
		await talk("mira", side.people.mira, "14_locket_delivered" + s)
		hud.close_talk()
		await frames(10)
		# the quest log
		clear_feed()
		hud.toggle_quests()
		hud.questview.select("well")
		await frames(20)
		await shot("15_log" + s)
		hud.toggle_quests()
		await frames(10)
		# the priest's cold line and the two price tags
		p.quests = Quests.blank()
		p.quests.done["well"] = 1
		p.quests.choices["well.fate"] = "business"
		p.quest_rev += 1
		p.stats.hp = 5.0
		await church(true)
		clear_feed()
		I._talk(priest())
		await frames(40)
		await shot("16_cold_greeting" + s)
		hud.close_shop()
		await frames(10)
		p.quests.choices["well.fate"] = "church"
		I._talk(priest())
		await frames(40)
		await shot("17_discount_heal" + s)
		hud.churchview.set_tab(1)
		await frames(20)
		await shot("18_discount_respec" + s)
		hud.close_shop()
		await church(false)
		# the statue
		var front: Vector3 = side.plaque.global_position - at2(Sides.STATUE)
		front.y = 0.0
		front = front.normalized()
		await put(at2(Sides.STATUE) + front * 4.6, side.sneakers.global_position, 0.0)
		clear_feed()
		await shot("19_statue" + s)
		await put(at2(Sides.STATUE) + front * 2.3, side.plaque.global_position)
		clear_feed()
		await shot("20_statue_near" + s)
		hud.say_note("Plaque", Sides.PLAQUE, side.plaque.global_position, side.sneakers)
		await frames(40)
		hud.talkview.box.finish()
		await frames(40)
		await shot("21_plaque" + s)
		hud.close_talk()
		await frames(10)
		# Relationships
		hud.toggle_friends()
		await frames(20)
		await shot("22_friends" + s)
		hud.toggle_friends()
		await frames(10)
		p.inv.consume("lost_locket", p.inv.count_all("lost_locket"))
		p.inv.consume("miras_locket", p.inv.count_all("miras_locket"))
	print("done")
	quit(0)
