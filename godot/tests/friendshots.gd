extends SceneTree
# Windowed screenshots of M4.6c at 1280x720 and 1920x1080: the livelier hall, the desk marker and banner, Garrick walking over and
# talking, the pocket money line, the Relationships window (entries, a long one, empty) and the controls list.
# Run: godot --path godot -s res://tests/friendshots.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
var out := "user://test/friendshots"
var main: Node
var p
var g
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

func put(pos: Vector3, look_at_: Vector3, pitch := -0.2) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await frames(60)

func at(x: float, z: float) -> Vector3:
	return I.rooms.guild.node.to_global(Vector3(x, 0, z))

func clear_feed() -> void:
	for it in hud.feed_items:
		if is_instance_valid(it[0]):
			it[0].queue_free()
	hud.feed_items.clear()
	p.sys_queue.clear()

func _run() -> void:
	await frames(60)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	g = main.guild_node
	I = main.interior_node
	p.cheat = "lucky"
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(30)
		p.quests = Quests.blank()
		p.quests.done["tut_status"] = 1
		p.guild = {}
		p.relations = {}
		p.money = 0
		p.quest_rev += 1
		hud.hint_t = 0.0
		Quests.accept(p, "tut_guild")
		# the town side: the banner and the mark
		await put(Vector3(0, 1, -6), Vector3(0, 0, -16))
		await frames(30)
		clear_feed()
		await shot("01_banner_town" + s)
		hud.toggle_map()
		await frames(40)
		await shot("02_map_mark" + s)
		hud.toggle_map()
		I.enter("guild")
		await frames(90)
		clear_feed()
		# the hall wide, from the door
		await put(at(0, -5.0), at(0, 4.0), -0.28)
		await frames(120)
		await shot("03_hall_wide" + s)
		await put(at(-1.0, -0.5), at(-5.0, 1.5), -0.22)
		await frames(200)
		await shot("04_hall_left" + s)
		await put(at(1.0, -0.2), at(5.5, 2.6), -0.22)
		await frames(120)
		await shot("05_hall_right" + s)
		# the desk marker and banner
		await put(at(0, -0.2), at(0, 5.0), -0.1)
		await shot("06_desk_marker" + s)
		# the scene: registered, the card closed
		p.guild = {"rank": "F", "name": "Aria", "points": 0, "registered": "2026-12-24", "branch": "Aldwick", "grade": "A", "awakened": "magic"}
		Relations.meet(p, "elise", "registered", 1)
		Quests.flag(p, "register")
		await put(at(-1.0, 1.2), at(0, 4.0), -0.15)
		var t0 := Time.get_ticks_msec()
		while g.veteran.state != "walk" and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		await frames(40)
		await shot("07_walking" + s)
		while g.veteran.state != "talk" and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		g.veteran.box.finish()
		await frames(40)
		await shot("08_dialogue" + s)
		g.veteran.line = 1
		g.veteran._say()
		g.veteran.box.finish()
		await frames(10)
		await shot("08b_dialogue_advice" + s)
		g.veteran.line = 3
		g.veteran._say()
		g.veteran.box.finish()
		await frames(10)
		await shot("09_dialogue_last" + s)
		g.veteran.advance()
		await frames(50)
		await shot("10_money_feed" + s)
		while g.veteran.state != "gone" and Time.get_ticks_msec() - t0 < 30000:
			await process_frame
		# the window
		Relations.meet(p, "brann", "callout", -1)
		hud.toggle_friends()
		await frames(20)
		await shot("11_relations" + s)
		hud.friendview.select("brann")
		await frames(10)
		await shot("12_relations_brann" + s)
		var keep: Dictionary = p.relations
		p.relations = {}
		hud.toggle_friends()
		hud.toggle_friends()
		await frames(20)
		await shot("13_relations_empty" + s)
		hud.toggle_friends()
		p.relations = keep
		await frames(30)
		await shot("14_hud_buttons" + s)
		I.leave()
		await frames(90)
		# the controls list
		main.pause()
		await frames(5)
		main.menu._open_page("controls", "pause")
		await frames(20)
		await shot("15_controls" + s)
		main.resume()
		await frames(10)
	quit()
