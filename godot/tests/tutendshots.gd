extends SceneTree
# Windowed screenshots of M4.6d at 1280x720 and 1920x1080: the guided smithy and Aldwick Goods lists (and the short-money one), the board
# with the TUTORIAL row, the slime ambush with the attack hint, the potion hint, and the closing message.
# Run: godot --path godot -s res://tests/tutendshots.gd -- <dir>
const SaveGame := preload("res://scripts/savegame.gd")
const Quests := preload("res://scripts/quests.gd")
const Farm := preload("res://scripts/farm.gd")
var out := "user://test/tutendshots"
var main: Node
var p
var g
var I
var hud
var farm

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

func enter(id: int) -> void:
	if I.inside != "":
		I._close_room()
		I._show_world()
	var b: Dictionary = I.buildings[id]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	I.enter(b.id)
	for i in 900:
		if I.inside == b.id and not I.busy:
			break
		await process_frame
	await frames(20)

func clear_feed() -> void:
	for it in hud.feed_items:
		if is_instance_valid(it[0]):
			it[0].queue_free()
	hud.feed_items.clear()
	p.sys_queue.clear()

func shop(room: String, id: String) -> void:
	var r: Dictionary = I.rooms[room]
	var keeper: Node3D = r.people.filter(func(s): return s.has_meta("shop"))[0]
	await put(keeper.global_position - r.node.global_transform.basis.z * 1.4, keeper.global_position)
	hud.open_shop(id)
	await frames(30)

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
	farm = main.get_children().filter(func(c): return c.get_script() == Farm)[0]
	p.cheat = "lucky"
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(30)
		main.ambusher = null
		p.quests = Quests.blank()
		p.quests.done["tut_status"] = 1
		p.quests.done["tut_guild"] = 1
		p.guild = {"rank": "F", "name": "Tester", "points": 0}
		p.inv.remove("hunting_knife", p.inv.count("hunting_knife"))
		p.inv.remove("potion_hp", p.inv.count("potion_hp"))
		p.eq.slots["main"] = "wanderer_sword"
		p.refresh_gear()
		p.money = 70
		p.quick = ""
		p.stats.full()
		Quests.accept(p, "tut_shop")
		await enter(3)
		await shop("smithy", "ironhand_smithy")
		clear_feed()
		await frames(10)
		await shot("smithy_guided" + s)
		hud.close_shop()
		p.money = 5
		await shop("smithy", "ironhand_smithy")
		await shot("smithy_short" + s)
		hud.close_shop()
		p.money = 50
		p.inv.add("hunting_knife", 1)
		Quests.advance(p)
		p.eq.slots["main"] = "hunting_knife"
		Quests.advance(p)
		await enter(1)
		await shop("shop", "aldwick_goods")
		clear_feed()
		await frames(10)
		await shot("goods_guided" + s)
		hud.close_shop()
		p.inv.add("potion_hp", 1)
		p.quick = "potion_hp"
		Quests.advance(p)
		await enter(0)
		await put(g.board_spot, g.qb_pos, -0.15)
		clear_feed()
		await shot("hall_board_readers" + s)
		hud.open_board()
		await frames(30)
		clear_feed()
		await frames(5)
		await shot("board_tutorial" + s)
		Quests.accept(p, "herbs")
		hud.close_shop()
		I._close_room()
		I._show_world()
		p.stats.full()
		farm.left[0] = 0.0
		farm.left[1] = 0.0
		var at: Vector3 = farm.spot_pos(0)
		await put(at + Vector3(0.9, 0.0, 0.0), at)
		farm.pick(0)
		at = farm.spot_pos(1)
		await put(at + Vector3(0.9, 0.0, 0.0), at)
		farm.pick(1)
		# face the slime so it is in the picture
		var m: Node3D = main.ambusher
		var to: Vector3 = m.global_position - p.global_position
		p.yaw = atan2(-to.x, -to.z)
		p.pitch = -0.3
		await frames(40)
		await shot("ambush_attack" + s)
		m.stats.hp -= 1.0
		await frames(30)
		await shot("ambush_dodge" + s)
		p.stats.hp = p.stats.max_hp() * 0.4
		m.take_hit(9999.0, false, p.global_position)
		for i in 600:
			if Quests.tutorial_step(p.quests) == "potion":
				break
			await process_frame
		p.stats.hp = p.stats.max_hp() * 0.4
		await frames(20)
		await shot("potion_hint" + s)
		p.use_quick()
		await frames(90)
		await shot("end_message" + s)
		hud.end_t = 0.0
		p.stats.full()
		p.inv.remove(Farm.HERB, p.inv.count(Farm.HERB))
	quit(0)
