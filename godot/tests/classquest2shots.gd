# Windowed screenshots of M4.8b at 1280x720 and 1920x1080, with the M4.6f talk-window asserts and HUD overlap asserts at both sizes.
# Run: bash tools/test.sh --window classquest2shots
extends "res://tests/classquest2test.gd"

var out := "user://test/classquest2shots"

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	super._initialize()

func boot(load_save := false) -> void:
	await super.boot(load_save)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	await frames(10)

func size_to(s: Vector2i) -> void:
	DisplayServer.window_set_size(s)
	root.size = s
	await frames(24)                                    # (test.sh quits after 36000 frames: keep the waits short)

func save_png(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	print("shot %s %s" % [n, img.get_size()])

# the same view at both sizes; `talker` adds the talk-window asserts
func shot(n: String, talker: Node3D = null, h := 1.7) -> void:
	for s in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await size_to(s)
		if talker != null:
			await layout(talker, h, "%s at %d" % [n, s.y])
		await frames(10)
		await save_png("%s_%d" % [n, s.y])
	await size_to(Vector2i(1280, 720))

# the button's text has room between the margins
func fits(b: Button, res: int) -> void:
	var line := TextLine.new()
	line.add_string(b.text, b.get_theme_font("font"), b.get_theme_font_size("font_size"))
	var room: float = b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
	check(line.get_size().x <= room, "'%s' fits its button at %d (%.1f / %.1f)" % [b.text, res, line.get_size().x, room])

# the feed and the banners put away: the shot shows the thing itself
func clear_feed() -> void:
	for i in 200:
		if hud.feed_items.is_empty() and p.sys_queue.is_empty():
			break
		for it in hud.feed_items:
			it[1] = 0.0
		p.sys_queue.clear()
		await process_frame

# a point of the world on screen and clear of the HUD at the current size
func seen(at: Vector3, label: String) -> void:
	var cam := root.get_camera_3d()
	var s := cam.unproject_position(at)
	var covered := ""
	for k in hud.ui_rects():
		if (hud.ui_rects()[k] as Rect2).has_point(s):
			covered = str(k)
	check(not cam.is_position_behind(at) and root.get_visible_rect().has_point(s) and covered == "", "%s: on screen and clear of the HUD (%s %s)" % [label, str(s.round()), covered])
	check(not Screen.body_rect(cam, p).has_point(s), "%s: not hidden behind you" % label)

# the camera is not in a tree, and no tree stands between it and `at`
func open_air(at: Vector3, label: String) -> void:
	var c := root.get_camera_3d().global_position
	var a := Vector2(c.x, c.z)
	var b := Vector2(at.x, at.z)
	var bad: Array = []
	for t in main.level_node.map_trees:
		var q: Vector2 = t[0]
		if q.distance_to(a) < 5.5 * float(t[1]) or q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < 2.0 * float(t[1]):
			bad.append(q.round())
	check(bad.is_empty(), "%s: no tree over the camera or in front (%s)" % [label, str(bad)])

# you stand at `from` with the camera on `at`
func view_from(from: Vector2, at: Vector2, pitch := -0.2) -> void:
	p.iframe = 9999.0
	await put(at2(from), at2(at), pitch)
	await frames(20)

func hold(list: Array) -> void:
	for m in list:
		m.blind_t = 90.0
		m.wait = 90.0
		m.velocity = Vector3.ZERO
		m.bar_t = 60.0

func upgrade_window(n: String, chain: String) -> void:
	await enter("guild")
	var g: Node = main.guild_node
	await put(g.desk_spot, g.receptionist.global_position)
	await clear_feed()
	await tap(KEY_E)
	await frames(30)
	var up: Button = null
	for b in g.find_children("*", "Button", true, false):
		if (b as Button).text == "Class upgrade" and (b as Button).is_visible_in_tree():
			up = b
	check(up != null, "the card offers the class upgrade")
	if up != null:
		up.pressed.emit()
		await frames(30)
		var row: Label = g.box.find_child("req_trial", true, false)
		check(row != null and row.text.contains(chain), "the trial row names the chain (%s)" % (row.text if row != null else "none"))
		for s in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			await size_to(s)
			for b in g.box.find_children("*", "Button", true, false):
				fits(b as Button, s.y)
		await size_to(Vector2i(1280, 720))
		await shot(n)
		g.close()
	await frames(20)
	await leave()

func status_window(n: String, perk: String) -> void:
	await clear_feed()
	await tap(KEY_TAB)
	await frames(30)
	check(hud.status_lines.text.contains("Perks: " + perk), "the status window lists %s" % perk)
	await shot(n)
	await tap(KEY_TAB)
	await frames(20)

func archer_shots() -> void:
	await boot()
	await become("archer", 5, "E")
	await go_to("wren")
	await clear_feed()
	check(await talk(), "Wren talks")
	await shot("01_wren_offer", mentor("wren"), 1.7)
	await tap(KEY_1)
	await shot("02_wren_accepted", mentor("wren"), 1.7)
	await shut()
	# the round: from the firing line, looking down the range
	await go_to("wren")
	await clear_feed()
	check(await talk(), "round page")
	await shot("03_wren_round_choice", mentor("wren"), 1.7)
	await tap(KEY_1)
	check(await until(func() -> bool: return rng_node.state == "round", 600), "round on")
	rng_node.still = true
	await view_from(ClassQ.FIRE_AT + Vector2(1.6, 0.8), Vector2(-33.0, -74.0), -0.12)
	await clear_feed()
	for i in 5:
		seen((rng_node.targets[i] as Node3D).global_position + Vector3.UP * 1.2, "target %d" % (i + 1))
	await shot("04_range_round")
	await shoot((rng_node.targets[2] as Node3D).global_position + Vector3.UP * 1.2)
	await view_from(ClassQ.FIRE_AT + Vector2(1.6, 0.8), Vector2(-33.0, -74.0), -0.12)
	await clear_feed()
	await shot("05_range_one_down")
	rng_node.t_left = 0.05
	await frames(30)
	await view_from(Vector2(-11.0, -72.0), Vector2(-17.0, -67.5), -0.15)
	await shot("06_wren_again")
	# the rest of part 1, then the trial
	check(await start_round(), "a round again")
	await to_fire_line(0)
	await shoot_all()
	await wait_for_step("one_arrow_1", 1)
	await until(func() -> bool: return rng_node.state == "", 600)
	for k in 2:
		await go_to("wren")
		await talk()
		if k == 0:
			await clear_feed()
			await shot("07_wren_story", mentor("wren"), 1.7)
		await shut()
	await become("archer", 10, "E")
	await go_to("wren")
	await talk()
	await tap(KEY_1)
	await shut()
	for i in 3:
		var s: Vector2 = ClassQ.TRAIL[i]
		await view_from(s + Vector2(-1.5, 4.5), s + Vector2(-1.5, 0.0), -0.3)
		await clear_feed()
		seen(at2(s), "blood %d" % (i + 1))
		await shot("08_blood_%d" % (i + 1))
		await read_spot(s, s + Vector2(0.0, 1.2))
		await frames(10)
	await frames(20)
	hold(mobs("one_arrow_trial"))
	await view_from(ClassQ.CAMP + Vector2(-1.0, 12.0), ClassQ.CAMP + Vector2(-1.0, -2.0), -0.16)
	hold(mobs("one_arrow_trial"))
	await clear_feed()
	for m in mobs("one_arrow_trial"):
		seen(m.global_position + Vector3.UP * 1.7, "a poacher's head")
	for m in mobs("one_arrow_trial"):
		open_air(m.global_position, "the camp")
	await shot("09_poachers_camp")
	for m in mobs("one_arrow_trial"):
		m.take_hit(m.stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
		await frames(10)
	check(await wait_for_step("one_arrow_trial", 4), "Hask's turn")
	await until(func() -> bool: return mobs("hask").size() == 1, 300)
	hold(mobs("hask"))
	await frames(400)                                        # the fallen and their drops go
	p.loot.clear()
	hold(mobs("hask"))
	var hp: Vector3 = mobs("hask")[0].global_position                    # where he has walked to
	var hask_at := Vector2(hp.x, hp.z)
	await view_from(hask_at + Vector2(1.0, 7.0), hask_at + Vector2(-2.2, 0.0), -0.14)
	hold(mobs("hask"))
	await clear_feed()
	seen(mobs("hask")[0].global_position + Vector3.UP * 1.85, "Hask's head")
	open_air(mobs("hask")[0].global_position, "the fight with Hask")
	await shot("10_hask")
	mobs("hask")[0].take_hit(mobs("hask")[0].stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
	await wait_for_step("one_arrow_trial", 5)
	await frames(30)
	await clear_feed()
	var h: Node3D = folk.folk.hask
	await put(h.global_position + Vector3(0.3, 0, 1.8), h.global_position)
	check(await talk(), "Hask talks")
	open_air(h.global_position, "talking to Hask")
	await shot("11_hask_beaten", h, 1.8)
	await to_last()
	open_air(h.global_position, "Hask's choice")
	await shot("12_hask_choice", h, 1.8)
	await tap(KEY_1)
	await shot("13_hask_reported", h, 1.8)
	await shut()
	await go_to("wren")
	await clear_feed()
	await talk()
	await shot("14_wren_passed", mentor("wren"), 1.7)
	await shut()
	await status_window("15_status_hunters_eye", "Hunter's Eye")
	await become("archer", 15, "D")
	await upgrade_window("16_upgrade_archer", "One Arrow")

func acolyte_shots() -> void:
	await boot()
	await become("acolyte", 5, "E")
	await go_to("maren")
	await clear_feed()
	check(await talk(), "Maren talks")
	await shot("20_maren_offer", mentor("maren"), 1.7)
	await tap(KEY_1)
	await shot("21_maren_accepted", mentor("maren"), 1.7)
	await shut()
	await clear_feed()
	await put((I.rooms.church.node as Node3D).to_global(Vector3(0.0, 0.0, -3.0)), (I.rooms.church.node as Node3D).to_global(Vector3(0.0, 0.0, 5.0)), -0.1)
	await frames(30)
	await shot("22_church_nave")
	await leave()
	await frames(20)
	hold(mobs("pilgrim_1"))
	await view_from(ClassQ.SHRINE + Vector2(1.0, 11.0), ClassQ.SHRINE + Vector2(0.0, 0.0), -0.18)
	hold(mobs("pilgrim_1"))
	await clear_feed()
	seen(at2(ClassQ.SHRINE) + Vector3.UP * 1.8, "the bell")
	await shot("23_restless_dead")
	for m in mobs("pilgrim_1"):
		m.take_hit(m.stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
		await frames(10)
	await wait_for_step("pilgrim_1", 1)
	await frames(400)
	p.loot.clear()
	await view_from(ClassQ.SHRINE_RING + Vector2(0.9, 3.0), ClassQ.SHRINE + Vector2(-0.8, 0.0), -0.1)
	await clear_feed()
	await shot("24_shrine")
	await read_spot(ClassQ.SHRINE_RING, ClassQ.SHRINE_RING + Vector2(0.0, 1.0))
	await frames(12)
	await save_png("25_bell_rung_720")
	await go_to("maren")
	await talk()
	await shut()
	await become("acolyte", 10, "E")
	await go_to("maren")
	await clear_feed()
	await talk()
	await shot("26_maren_trial", mentor("maren"), 1.7)
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(30)
	var esc: Node = main.escort_node
	await view_from(ClassQ.PILGRIM_FROM + Vector2(-6.0, -0.5), ClassQ.PILGRIM_FROM + Vector2(0.0, -2.0), -0.15)
	await clear_feed()
	seen(esc.cl.global_position + Vector3.UP * 1.7, "Ysolde waiting")
	await shot("27_ysolde_waits")
	check(await start_escort(), "the walk")
	var rid := func() -> void:
		for m in esc.ambushers:
			if is_instance_valid(m):
				m.queue_free()
		if esc.cl != null:
			esc.cl.stats.full()
	await walk(WALK.slice(0, 3), rid)
	await frames(60)
	var me := Vector2(p.global_position.x, p.global_position.z)
	var her: Vector2 = esc.pos2()
	await view_from(me, me + (her - me).rotated(0.5) * 3.0, -0.15)              # turned round to her
	await clear_feed()
	seen(esc.cl.global_position + Vector3.UP * 1.7, "Ysolde on the road")
	await shot("28_escort")
	await walk(WALK.slice(3), rid)
	await until(func() -> bool: return step("pilgrim_trial") == 1, 2400)
	await frames(30)
	await clear_feed()
	var y: Node3D = folk.folk.ysolde
	await put(y.global_position + Vector3(1.7, 0, 0.8), y.global_position)
	check(await talk(), "Ysolde talks")
	await shot("29_ysolde_charmed", y, 1.65)
	await to_last()
	await shot("30_ysolde_choice", y, 1.65)
	var save := save_copy()
	await tap(KEY_2)
	await shot("31_ysolde_follow", y, 1.65)
	await shut()
	await put(at2(ClassQ.CAIRN + Vector2(4.0, 0.0)), at2(ClassQ.CAIRN))
	await wait_for_step("pilgrim_trial", 3)
	await view_from(ClassQ.CAIRN + Vector2(2.0, 4.6), ClassQ.CAIRN + Vector2(-2.0, 0.6), -0.22)
	await clear_feed()
	seen(at2(ClassQ.CAIRN) + Vector3.UP * 0.8, "the cairn")
	await shot("32_cairn")
	await read_spot(ClassQ.CAIRN_READ, ClassQ.CAIRN_READ + Vector2(1.0, 0.0))
	await frames(10)
	await shot("33_letter_taken")
	await clear_feed()
	hud.read_letter("black_letter")
	await ready_talk()
	await shot("34_letter")
	await to_last()
	await shot("35_letter_end")
	await shut()
	# the other ending: break, the church and the perk
	await restore(save)
	await question_ysolde()
	await tap(KEY_1)
	await shot("36_ysolde_break", folk.folk.ysolde, 1.65)
	await shut()
	await go_to("maren")
	await clear_feed()
	await talk()
	await shot("37_maren_passed", mentor("maren"), 1.7)
	await shut()
	await clear_feed()
	var room: Node3D = I.rooms.church.node
	await put(room.to_global(Vector3(0.0, 0.0, -2.2)), room.to_global(Vector3(0.0, 0.0, 5.0)), -0.1)
	await frames(30)
	seen((I.rooms.church.ysolde as Node3D).global_position + Vector3.UP * 1.65, "Ysolde in the church")
	await shot("38_church_after_break")
	var yc: Node3D = I.rooms.church.ysolde
	await put(yc.global_position + room.global_transform.basis * Vector3(1.6, 0, -0.7), yc.global_position)
	await clear_feed()
	check(await talk(), "Ysolde in the church talks")
	await shot("39_ysolde_church_talk", yc, 1.65)
	await shut()
	await leave()
	await status_window("40_status_pilgrims_grace", "Pilgrim's Grace")
	await become("acolyte", 15, "D")
	await upgrade_window("41_upgrade_acolyte", "Pilgrim's Bell")

func _run() -> void:
	await archer_shots()
	await acolyte_shots()
	print("frames used: %d of 36000" % Engine.get_process_frames())
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)
