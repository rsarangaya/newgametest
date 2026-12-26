extends "res://tests/classquesttest.gd"
# Windowed screenshots of M4.8a at 1280x720 and 1920x1080, with the M4.6f talk-window asserts and HUD overlap asserts at both sizes.
# Run: bash tools/test.sh --window classquestshots

var out := "user://test/classquestshots"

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
	await frames(45)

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

# the button's text as it is shaped at this size has room between the margins (a Button drops the glyphs that do not fit)
func fits(b: Button, res: int) -> void:
	var line := TextLine.new()
	line.add_string(b.text, b.get_theme_font("font"), b.get_theme_font_size("font_size"))
	var room: float = b.size.x - b.get_theme_stylebox("normal").get_minimum_size().x
	check(line.get_size().x <= room, "'%s' fits its button at %d (%.1f / %.1f)" % [b.text, res, line.get_size().x, room])

# the feed, the hint and the banners put away: the shot shows the thing itself
func clear_feed() -> void:
	for i in 200:
		if hud.feed_items.is_empty() and p.sys_queue.is_empty():
			break
		for it in hud.feed_items:
			it[1] = 0.0
		p.sys_queue.clear()
		await process_frame

# a monster stood in front of you, held still, its head checked on screen and clear of the HUD
func pose(m: Node3D, dist: float, label: String, h: float) -> void:
	m.blind_t = 60.0
	m.wait = 60.0
	m.velocity = Vector3.ZERO
	m.home = m.global_position
	m.target = m.global_position
	var f := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
	var at: Vector3 = p.global_position + f * dist + f.cross(Vector3.UP) * 2.2      # to your right, not behind you
	m.global_position = Vector3(at.x, World.height(at.x, at.z), at.z)
	m.home = m.global_position
	m.target = m.global_position
	var to: Vector3 = p.global_position - m.global_position
	m.yaw = atan2(to.x, to.z)
	m.rotation.y = m.yaw
	m.bar_t = 60.0
	await frames(40)
	var cam := root.get_camera_3d()
	var head := cam.unproject_position(m.global_position + Vector3.UP * h)
	var covered := ""
	for r in hud.ui_rects().values():
		if (r as Rect2).has_point(head):
			covered = "panel"
	check(root.get_visible_rect().has_point(head) and covered == "", "%s: its head is on screen and clear of the HUD (%s)" % [label, str(head.round())])
	check(not Screen.body_rect(cam, p).has_point(head), "%s: not hidden behind you" % label)

# the compass direction from `at` with the most free room for you and the camera behind you
func open_side(at: Vector2) -> Vector2:
	var best := Vector2(0.0, 1.0)
	var most := -1.0
	var from := Vector3(at.x, World.height(at.x, at.y) + 1.7, at.y)
	for i in 8:
		var d := Vector2.from_angle(PI * 0.5 + i * PI * 0.25)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(d.x, 0.0, d.y) * 9.0, 1, [p.get_rid()])
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
		var room := 9.0 if hit.is_empty() else from.distance_to(hit.position)
		if room > most + 0.5:
			most = room
			best = d
	return best

# you stand so `at` shows to your right, not hidden behind you
func view(at: Vector2, dist: float, pitch := -0.2) -> void:
	p.iframe = 9999.0
	var from := at + Vector2(0.0, dist)
	await put(at2(from), at2(at + Vector2(-dist * 0.45, 0.0)), pitch)

func _run() -> void:
	# ---- the Swordsman
	await boot()
	await become("swordsman", 5, "E")
	await go_to("corwin")
	await clear_feed()
	check(await talk(), "Corwin talks")
	await shot("01_corwin_offer", mentor("corwin"), 1.75)
	await shut()
	var near: Vector3 = (I.rooms.inn.node as Node3D).global_transform.basis * Vector3(0.9, 0, 0)    # walked right up to him
	await put(mentor("corwin").global_position + near, mentor("corwin").global_position)
	check(await talk(), "talk from close up")
	await shot("01b_corwin_close", mentor("corwin"), 1.75)
	await tap(KEY_1)
	await shot("02_corwin_accepted", mentor("corwin"), 1.75)
	await shut()
	await go_to("corwin")
	await clear_feed()
	check(await talk(), "spar page")
	await shot("03_corwin_spar_choice", mentor("corwin"), 1.75)
	await tap(KEY_1)
	check(await until(func() -> bool: return spar.state == "fight" and spar.foe != null, 900), "spar")
	await frames(60)
	spar.foe.blind_t = 30.0
	spar.foe.wait = 30.0
	await clear_feed()
	await frames(30)
	var cam := root.get_camera_3d()
	var head := cam.unproject_position(spar.foe.global_position + Vector3.UP * 1.75)
	check(root.get_visible_rect().has_point(head) and not Screen.body_rect(cam, p).has_point(head), "spar: Corwin seen, not behind you (%s)" % str(head.round()))
	await shot("04_spar")
	spar.foe.take_hit(spar.foe.stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
	await frames(30)
	await shot("05_spar_won")
	await until(func() -> bool: return spar.state == "", 900)
	await clear_feed()
	await go_to("corwin")
	await talk()
	await shot("06_corwin_story", mentor("corwin"), 1.75)
	await to_last()
	await shut()
	await go_to("corwin")
	await talk()
	await shut()
	await become("swordsman", 10, "E")
	await go_to("corwin")
	await talk()
	await tap(KEY_1)
	await shut()
	await leave()
	p.iframe = 9999.0
	await put(ground(121.0, -98.0), ground(121.0, -104.0), -0.1)
	await clear_feed()
	var w: Node3D = mobs("notched_trial", "goblin_warlord")[0]
	for m in mobs("notched_trial", "den_goblin"):
		m.blind_t = 60.0
		m.wait = 60.0
	await pose(w, 4.0, "warlord", 1.8)
	await shot("07_warlord")
	w.take_hit(w.stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
	await frames(20)
	for m in mobs("notched_trial"):
		m.queue_free()
	await frames(400)                                         # the warlord's body and the drops are gone from view
	p.loot.clear()
	await view(ClassQ.RACK, 3.4, -0.15)
	await clear_feed()
	await shot("08_trophy_rack")
	await read_spot(ClassQ.RACK_READ, ClassQ.RACK_READ + Vector2(0.0, 1.2))
	await shot("09_blade_taken")
	await go_to("corwin")
	await clear_feed()
	await talk()
	await to_last()
	await shot("10_blade_choice", mentor("corwin"), 1.75)
	await tap(KEY_1)
	await shut()
	await go_to("corwin")
	await talk()
	await shut()
	await clear_feed()
	await tap(KEY_TAB)
	await frames(30)
	check(hud.status_lines.text.contains("Perks: Notched Stance"), "the status window lists the perk")
	await shot("11_status_perk")
	await tap(KEY_TAB)
	await frames(20)
	# the guild's upgrade window with the chain's trial row
	await become("swordsman", 15, "D")
	await enter("guild")
	var g: Node = main.guild_node
	await put(g.desk_spot, g.receptionist.global_position)
	await clear_feed()
	await tap(KEY_E)
	await frames(30)
	await shot("12_guild_card")
	var up: Button = null
	for b in g.find_children("*", "Button", true, false):
		if (b as Button).text == "Class upgrade" and (b as Button).is_visible_in_tree():
			up = b
	check(up != null, "the card offers the class upgrade")
	if up != null:
		up.pressed.emit()
		await frames(30)
		var row: Label = g.box.find_child("req_trial", true, false)
		check(row != null and row.text.contains("The Notched Blade"), "the trial row names the chain (%s)" % (row.text if row != null else "none"))
		for s in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			await size_to(s)
			for b in g.box.find_children("*", "Button", true, false):
				fits(b as Button, s.y)
		await size_to(Vector2i(1280, 720))
		await shot("13_upgrade_trial_row")
		g.close()
	await frames(20)
	# ---- the Mage
	await boot()
	await become("mage", 5, "E")
	await go_to("orla")
	await clear_feed()
	check(await talk(), "Orla talks")
	await shot("20_orla_offer", mentor("orla"), 1.7)
	await tap(KEY_1)
	await shut()
	await leave()
	await frames(30)
	var things := mobs("overdue_1")
	for i in things.size():
		var m: Node3D = things[i]
		var at := Vector2(m.home.x, m.home.z)
		p.iframe = 9999.0
		m.blind_t = 60.0                                          # it stays where it spawned: look for a side with a clear view
		m.wait = 60.0
		m.bar_t = 60.0
		var side := open_side(at)
		await put(at2(at + side * 3.6), at2(at - side.orthogonal() * 1.6), -0.25)
		await clear_feed()
		await frames(40)
		var lens := root.get_camera_3d()
		var top := lens.unproject_position(m.global_position + Vector3.UP * 0.7)
		check(root.get_visible_rect().has_point(top) and not Screen.body_rect(lens, p).has_point(top), "possessed %d: in view, not behind you (%s)" % [i, str(top.round())])
		await shot("21_possessed_%d" % (i + 1))
		m.take_hit(m.stats.max_hp() + 100.0, false, p.global_position, "slash", 0.0)
		await frames(10)
	p.loot.clear()
	await view(ClassQ.POSSESSED[2], 2.6, -0.3)
	await frames(400)
	await clear_feed()
	await shot("22_torn_pages")
	await read_spot(ClassQ.POSSESSED[2], ClassQ.POSSESSED[2] + Vector2(0.0, 1.2))
	await go_to("orla")
	await talk()
	await shut()
	await become("mage", 10, "E")
	await go_to("orla")
	await talk()
	await tap(KEY_1)
	await shut()
	await leave()
	p.iframe = 9999.0
	await put(at2(ClassQ.GRIMOIRE + Vector2(0.0, 1.8)), at2(ClassQ.GRIMOIRE), -0.1)
	await until(func() -> bool: return mobs("overdue_trial").size() == 1, 400)
	var gr: Node3D = mobs("overdue_trial")[0]
	await clear_feed()
	await pose(gr, 4.0, "grimoire", 1.6)
	await shot("23_grimoire")
	gr.blind_t = 0.0
	gr.wait = 0.0
	gr.anger()
	gr.atk_cd = 0.0
	await frames(55)
	await save_png("24_grimoire_bolt_720")
	gr.take_hit(gr.stats.max_hp() * 0.55, false, p.global_position, "slash", 0.0)
	await frames(50)
	await shot("25_grimoire_summons")
	gr.take_hit(gr.stats.max_hp(), false, p.global_position, "slash", 0.0)
	p.stats.full()
	await until(func() -> bool: return folk.props.book.visible, 400)
	var book: Node3D = folk.props.book
	var b2 := Vector2(book.global_position.x, book.global_position.z)
	await view(b2, 2.0, -0.3)
	await clear_feed()
	await shot("26_grimoire_fallen")
	await put(ground(b2.x, b2.y + 1.6), book.global_position, -0.2)
	check(await talk(), "the book talks")
	await to_last()
	await shot("27_grimoire_choice", book, 0.8)
	await tap(KEY_1)
	await shut()
	await go_to("orla")
	await clear_feed()
	await talk()
	await shot("28_orla_sealed", mentor("orla"), 1.7)
	await shut()
	await clear_feed()
	await tap(KEY_TAB)
	await frames(30)
	check(hud.status_lines.text.contains("Perks: Sealbound"), "the status window lists Sealbound")
	await shot("29_status_sealbound")
	await tap(KEY_TAB)
	print("%d checks, %d failed: %s" % [checks, fails, "ALL PASS" if fails == 0 else "FAILED"])
	quit(1 if fails > 0 else 0)
