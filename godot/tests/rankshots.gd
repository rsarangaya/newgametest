extends SceneTree
# Windowed: the rank UI of M4.4a at 1280x720 and 1920x1080: the player frame badge at rank F and E (with and without the stat points badge, and with the
# Tamer's partner frame, each also as a zoomed crop), the status window, the class upgrade window blocked and ready, the board with the trial row, a
# rank-F bubble from the inn drinker. Run: godot --path godot -s res://tests/rankshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
const Tamer := preload("res://scripts/tamer.gd")
var out := "user://rankshots"
var fails := 0
var main: Node
var p
var hud
var g
var I
var made: Array = []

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func snap(n: String, crop := false) -> void:
	await wait(0.3)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	if crop:                                                     # the player frame, enlarged
		var h := img.get_height()
		var c := img.get_region(Rect2i(0, h - int(h * 0.30), int(img.get_width() * 0.30), int(h * 0.30)))
		c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
		c.save_png(out.path_join(n + "_crop.png"))
	made.append(n + ".png")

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
	await wait(0.2)

func gh(v: Vector2, up := 0.0) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y) + up, v.y)

func put(pos: Vector3, look_at_: Vector3, pitch := -0.1) -> void:
	p.stats.full()
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await wait(1.0)

func enter(id: String) -> void:
	var b: Dictionary = {}
	for x in I.buildings:
		if x.id == id:
			b = x
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await wait(1.0)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await wait(1.0)

func set_class(cls: String) -> void:
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	await wait(0.4)

func shots(tag: String) -> void:
	hud.hint_t = 0.0
	var town: Vector3 = p.global_position
	# ---- the frame: F and E, with and without the stat points badge, and with the partner frame ----
	await set_class("swordsman")
	p.guild = {"name": "Aria", "rank": "F", "points": 120}
	p.quests = Quests.blank()
	p.stats.points = 0
	await snap(tag + "_1_frame_F", true)
	p.stats.points = 5
	await snap(tag + "_2_frame_F_points", true)
	p.guild.rank = "E"
	await snap(tag + "_3_frame_E_points", true)
	p.stats.points = 0
	await snap(tag + "_4_frame_E", true)
	for rk in ["D", "C", "B", "A", "S"]:
		p.guild.rank = rk
		await wait(0.2)
		check(hud.rank_badge_rect.size.x > 0.0, "%s: the %s badge is drawn" % [tag, rk])
		await snap(tag + "_4%s_frame" % rk.to_lower(), true)
	p.guild.rank = "E"
	await set_class("beast_lord")
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": Tamer.max_hp_of("wolf", 6), "seed": 3, "faint": -1.0}
	p.stats.points = 4
	await wait(1.2)
	check(hud.partner_shown, "%s: the partner frame is up" % tag)
	await snap(tag + "_5_frame_partner", true)
	p.stats.points = 0
	p.partner_data = {}
	await set_class("swordsman")
	await wait(0.5)
	# ---- the status window ----
	await tap(KEY_TAB)
	await wait(0.4)
	await snap(tag + "_6_status")
	check(hud.status_lines.text.contains("Rank E Apprentice    Guild points 120 / 400 to D"), "%s: the status line reads right" % tag)
	await tap(KEY_TAB)
	# ---- the guild: upgrade window blocked and ready, the board with the trial ----
	p.stats.class_levels.swordsman.lv = 20
	await enter("guild")
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.5)
	check("an upgrade needs rank D." in g.box.find_children("*", "Label", true, false).map(func(l): return l.text).reduce(func(a, b): return a + b, ""), "%s: the receptionist says an upgrade needs rank D" % tag)
	await snap(tag + "_7_card_blocked")
	for b in g.find_children("*", "Button", true, false):
		if b.text == "Class upgrade":
			b.pressed.emit()
	await wait(0.4)
	await snap(tag + "_8_upgrade_blocked")
	await tap(KEY_ESCAPE)
	p.guild.rank = "D"
	p.quests.done["trial_adv"] = 1
	await tap(KEY_E)
	await wait(0.5)
	for b in g.find_children("*", "Button", true, false):
		if b.text == "Class upgrade":
			b.pressed.emit()
	await wait(0.4)
	await snap(tag + "_9_upgrade_ready")
	await tap(KEY_ESCAPE)
	p.quests.done.erase("trial_adv")
	p.guild.rank = "D"
	p.quest_rev += 1
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.4)
	hud.boardview.select("trial_adv")
	await wait(0.3)
	check(hud.boardview.ids().has("trial_adv"), "%s: the board lists the trial at rank D, class level 20" % tag)
	await snap(tag + "_10_board_trial")
	await tap(KEY_ESCAPE)
	p.guild.rank = "E"
	check(not hud.boardview.ids().has("trial_adv"), "%s: ...and not at rank E" % tag)
	await leave()
	# ---- an NPC bubble at rank F (the inn drinker) ----
	p.guild.rank = "F"
	await enter("inn")
	var who = null
	for s in I.rooms.inn.people:
		if s.title == "the drinker":
			who = s
	if who:
		for s in I.rooms.inn.people:                               # the walkers stand still and aside so nobody stands between us
			if not s.path.is_empty():
				s.path = []
				s.global_position += Vector3(0, 0, 30)
		var inward: Vector3 = (I.rooms.inn.node.global_position - who.global_position) * Vector3(1, 0, 1)
		inward = inward.normalized()
		p.global_position = who.global_position + inward * 1.5 + Vector3.UP * 0.1
		p.yaw = atan2(inward.x, inward.z)
		p.pitch = -0.05
		await wait(0.5)
		I._talk(who)
		await wait(0.6)
		check(who.say.text in who.lines.F, "%s: the drinker speaks the F set (%s)" % [tag, who.say.text])
		await snap(tag + "_11_npc_F")
	await leave()
	p.guild.rank = "F"
	p.global_position = town

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	print("rank shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
