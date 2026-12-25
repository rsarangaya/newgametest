extends SceneTree
# Windowed screenshots of M4.7a at 1280x720 and 1920x1080: the talk window offering the quest, a choice, Pip at the hideout and at
# the stall, the letter, the menu board, Tomas in the smithy, the quest log and Relationships.
# Run: bash tools/test.sh --window sideshots
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Sides := preload("res://scripts/sidequests.gd")
const World := preload("res://scripts/world.gd")
var out := "user://test/sideshots"
var main: Node
var p
var I
var hud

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

func stall(x: float, z: float) -> Vector3:
	var v := Sides.stall_at(x, z)
	return ground(v.x, v.z)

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

func talk(id: String, node: Node3D, name_: String) -> void:
	hud.open_talk(id, node)
	await frames(30)
	hud.talkview.box.finish()
	await frames(30)
	await shot(name_)

func _run() -> void:
	await frames(60)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	I = main.interior_node
	var side = main.side_node
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(30)
		p.quests = Quests.blank()
		p.relations = {}
		p.guild = {"name": "Tester", "rank": "F", "points": 0}
		p.money = 100
		p.quest_rev += 1
		# Marta at her stall
		await put(stall(0.0, 2.1), stall(0.0, 0.0))
		clear_feed()
		await shot("01_stall" + s)
		await talk("marta", side.people.marta, "02_offer_marta" + s)
		hud.close_talk()
		await frames(10)
		Quests.accept(p, "flour")
		await put(stall(1.6, -3.6), stall(-0.2, -1.6), -0.35)
		clear_feed()
		await shot("03_clues" + s)
		# the hideout
		p.quests.active.flour.progress = [3, 3, 1, 0, 0]
		p.quest_rev += 1
		await put(ground(Sides.HIDEOUT.x + 0.4, Sides.HIDEOUT.y + 3.2), ground(Sides.HIDEOUT.x, Sides.HIDEOUT.y))
		clear_feed()
		await shot("04_hideout" + s)
		await put(ground(Sides.HIDEOUT.x, Sides.HIDEOUT.y + 1.8), ground(Sides.HIDEOUT.x, Sides.HIDEOUT.y))
		await talk("pip", side.people.pip, "05_choice_pip" + s)
		hud.talkview.pick(1)
		await frames(20)
		hud.talkview.box.finish()
		await frames(20)
		await shot("06_refused_no_food" + s)
		hud.close_talk()
		p.inv.add("jerky", 1)
		Quests.choose(p, "flour", "feed")
		Quests.on_talk(p, "marta")
		Quests.complete(p, "flour")
		await frames(10)
		await put(stall(2.6, 2.4), stall(2.0, 0.4))
		clear_feed()
		await shot("07_pip_at_stall" + s)
		await talk("pip", side.people.pip, "08_talk_pip_stall" + s)
		hud.close_talk()
		await frames(10)
		# Lina and the letter
		await put(ground(Sides.LINA_AT.x + 0.3, Sides.LINA_AT.y + 1.8), ground(Sides.LINA_AT.x, Sides.LINA_AT.y))
		clear_feed()
		await talk("lina", side.people.lina, "09_offer_lina" + s)
		hud.close_talk()
		await frames(10)
		Quests.accept(p, "letter")
		clear_feed()
		hud.toggle_bag()
		await frames(10)
		for i in p.inv.slots.size():
			if p.inv.slots[i] != null and p.inv.slots[i].id == "love_letter":
				hud.bagview.select_bag(i)
		await frames(20)
		await shot("10_bag_letter" + s)
		hud.read_letter("love_letter")
		await frames(30)
		hud.talkview.box.finish()
		await frames(30)
		await shot("11_letter" + s)
		hud.close_talk()
		await frames(10)
		# the quest log
		hud.toggle_quests()
		hud.questview.select("letter")
		await frames(20)
		await shot("12_log_side" + s)
		hud.questview.set_tab(1)
		await frames(20)
		await shot("13_log_done" + s)
		hud.toggle_quests()
		await frames(10)
		# the smithy
		var b: Dictionary = I.buildings[3]
		await put(b.door_out + b.face_out * 1.0, b.door_out)
		I.enter("smithy")
		await frames(90)
		var r: Dictionary = I.rooms.smithy
		var t: Node3D = null
		for x in r.people:
			if x.title == "Tomas":
				t = x
		await put(t.global_position + r.node.global_transform.basis * Vector3(1.6, 0, 0.1), t.global_position)
		clear_feed()
		await talk("tomas", t, "14_tomas_choice_offer" + s)
		hud.close_talk()
		await frames(5)
		Quests.on_talk(p, "tomas")
		await talk("tomas", t, "15_tomas_confess" + s)
		hud.close_talk()
		await frames(10)
		I.leave()
		await frames(90)
		# the inn's menu board
		var bi: Dictionary = I.buildings[2]
		await put(bi.door_out + bi.face_out * 1.0, bi.door_out)
		I.enter("inn")
		await frames(90)
		var ri: Dictionary = I.rooms.inn
		await put(ri.node.to_global(ri.menu), ri.node.to_global(ri.menu + Vector3(1, 0, 0)), 0.0)
		p.yaw -= 0.9                                   # the board beside you, not behind your head
		await frames(40)
		clear_feed()
		await shot("16_menu_board" + s)
		hud.say_note("The innkeeper", I.MENU_LINE, ri.menu_panel.global_position, ri.innkeeper)
		await frames(30)
		hud.talkview.box.finish()
		await frames(30)
		await shot("17_menu_line" + s)
		hud.close_talk()
		I.leave()
		await frames(90)
		# Relationships with everyone
		for id in ["elise", "garrick", "brann", "tomas", "lina"]:
			load("res://scripts/relations.gd").meet(p, id, load("res://scripts/relations.gd").first_met(id), 1)
		hud.toggle_friends()
		await frames(20)
		await shot("18_friends" + s)
		hud.toggle_friends()
		await frames(10)
		p.inv.consume("love_letter", p.inv.count_all("love_letter"))
	print("done")
	quit(0)
