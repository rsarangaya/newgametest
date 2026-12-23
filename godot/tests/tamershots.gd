extends SceneTree
# Windowed pictures of the Tamer's partner: taming (cast, the moment, after), each kind as a partner beside the player (slime, wolf, goblin,
# skeleton, bat), following on the run, fighting, Command's marker, fainted, the old partner walking off, and the HUD frame at 1280x720 and
# 1920x1080. Run: godot --path godot --quit-after 20000 -s res://tests/tamershots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const Tamer := preload("res://scripts/tamer.gd")
var out := "user://tamershots"
var main: Node
var p
var side: Camera3D
var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n)

func spawn(kind: String, at: Vector3, vit := 30) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 11 + kind.length())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	for m in get_nodes_in_group("allies"):
		m.queue_free()
	p.partner = null
	p.partner_data = {}
	await wait(0.3)

func home() -> void:
	p.global_position = base
	p.prev_pos = base
	p.cur_pos = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.1

func game_view() -> void:
	var c: Camera3D = root.get_viewport().get_camera_3d()
	if c != side:
		return
	for cc in main.cam_node.find_children("*", "Camera3D", true, false):
		(cc as Camera3D).make_current()

func tame(kind: String, dist := 4.0) -> Node3D:
	var m := spawn(kind, base + Vector3(0, 0, -dist))
	m.stats.hp = m.stats.max_hp() * 0.3
	p.stats.level = maxi(int(p.stats.level), int(m.stats.level))
	p.lock_target = m
	p.art_cd.clear()
	p.stats.mp = p.stats.max_mp()
	p._use_art(1)
	await wait(1.9)
	p.lock_target = null
	return p.partner

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.tame_roll = func(): return 0.0                                      # every Tame below takes
	side = Camera3D.new()
	main.add_child(side)
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.level = 6
	p.stats.full()
	home()
	await clear()
	await wait(0.4)

	# ---- taming a wolf: the cast, the moment, a little after ----
	var wolf := spawn("wolf", base + Vector3(0, 0, -4.5))
	wolf.stats.hp = wolf.stats.max_hp() * 0.28
	p.lock_target = wolf
	p._use_art(1)
	await wait(0.5)
	await shot("01_tame_cast")
	await wait(0.72)
	await shot("02_tame_moment")
	await wait(0.35)
	await shot("03_tame_after")
	await wait(1.2)
	p.lock_target = null
	await shot("04_wolf_partner_game_view")
	await clear()

	# ---- every kind beside the player (side camera, the player in the shot) ----
	for kind in ["slime", "wolf", "goblin", "skeleton", "bat"]:
		home()
		var pm := await tame(kind)
		pm.calm_t = -1000.0
		await wait(2.2)                                                    # it walks to its place by itself: the game camera
		await shot("05g_game_%s" % kind)
		pm.global_position = base + Vector3(2.0, 0.2, 1.0)
		pm.yaw = PI * 0.75
		await wait(0.8)
		var c := Vector3(base.x + 1.0, base.y + 1.0, base.z + 0.6)
		side.fov = 50.0
		side.global_position = c + Vector3(-1.6, 0.9, 4.6)
		side.look_at(c + Vector3(0, -0.1, 0), Vector3.UP)
		side.make_current()
		await wait(0.4)
		await shot("05_partner_%s" % kind)
		game_view()
		await wait(0.2)
		await clear()
	game_view()

	# ---- following on the run ----
	home()
	var pw := await tame("wolf")
	pw.calm_t = -1000.0
	await wait(0.6)
	p.yaw = 0.0
	Input.action_press("fwd")
	await wait(3.0)
	await shot("06_run_a")
	await wait(0.7)
	await shot("06_run_b")
	Input.action_press("sprint")
	await wait(1.8)
	await shot("06_sprint")
	Input.action_release("fwd")
	Input.action_release("sprint")
	await wait(2.5)
	await shot("07_standing_beside")
	for k in 8:                                                            # the camera turns on the spot
		p.yaw = 0.2 * (k + 1)
		await wait(0.12)
	await shot("07b_turning_a")
	await wait(0.8)
	await shot("07c_turned")
	for k in 8:
		p.yaw = 1.6 - 0.45 * (k + 1)
		await wait(0.12)
	await shot("07d_turning_back")
	await wait(2.2)
	await shot("07e_settled_after_turn")
	p.yaw = 0.0
	# a slime, much slower than you, catching up
	await clear()
	home()
	var sl := await tame("slime")
	sl.calm_t = -1000.0
	await wait(0.6)
	Input.action_press("fwd")
	await wait(3.5)
	await shot("08_slime_run")
	Input.action_press("sprint")
	await wait(2.5)
	await shot("08b_slime_sprint")
	Input.action_release("fwd")
	Input.action_release("sprint")
	await wait(1.0)
	await shot("09_slime_catching_up")
	await clear()

	# ---- fighting, Command's marker (a raised camera close to the fight) ----
	home()
	pw = await tame("goblin")
	pw.calm_t = -1000.0
	await wait(1.5)
	var wild := spawn("wolf", base + Vector3(3, 0, -3.5), 6)
	p.lock_target = wild
	p.stats.sp = p.stats.max_sp()
	p._use_art(2)
	await wait(0.8)
	await shot("10_command_marker")
	var fc := Vector3(base.x + 2.0, base.y + 0.5, base.z - 3.0)
	for k in 4:
		wild.stats.full()
		pw.stats.full()
		side.fov = 50.0
		side.global_position = fc + Vector3(-1.5, 2.6, 4.2)
		side.look_at(wild.global_position + Vector3(0, 0.5, 0), Vector3.UP)
		side.make_current()
		await wait(0.55)
		await shot("11_partner_fights_%d" % k)
	game_view()
	p.lock_target = null
	await clear()

	# ---- fainted, each of a few kinds ----
	for kind in ["wolf", "slime", "goblin"]:
		home()
		var fm := await tame(kind)
		fm.calm_t = -1000.0
		fm.global_position = base + Vector3(2.0, 0.2, 1.0)
		await wait(0.5)
		fm.take_hit(fm.stats.max_hp() * 5.0, false, base + Vector3(4, 0, 0), "blunt", 2.0)
		await wait(1.8)
		var c2 := Vector3(base.x + 1.0, base.y + 0.8, base.z + 0.6)
		side.fov = 50.0
		side.global_position = c2 + Vector3(-1.6, 1.2, 4.6)
		side.look_at(c2 + Vector3(0, -0.2, 0), Vector3.UP)
		side.make_current()
		await wait(0.4)
		await shot("12_fainted_%s" % kind)
		game_view()
		await wait(0.2)
		await clear()
	game_view()

	# ---- the old partner walks off: three frames (setting off, walking, shrinking into the puff) ----
	home()
	pw = await tame("wolf")
	pw.calm_t = -1000.0
	var nb := spawn("bat", base + Vector3(0, 0, -4))
	nb.stats.hp = nb.stats.max_hp() * 0.2
	p.lock_target = nb
	p.art_cd.clear()
	p._use_art(1)
	await wait(0.2)
	p._use_art(1)
	while not pw.leaving:
		await wait(0.05)
	var oc := pw.global_position
	side.fov = 50.0
	side.global_position = oc + Vector3(-1.0, 1.6, 5.2)
	side.look_at(oc + Vector3(0, 0.3, -1.0), Vector3.UP)
	side.make_current()
	await wait(0.5)
	await shot("13a_walk_off_start")
	while pw.leave_t < 1.8:
		await wait(0.05)
	await shot("13b_walking")
	while pw.leave_t < 2.62 and is_instance_valid(pw):
		await wait(0.02)
	await shot("13c_shrinking")
	game_view()
	p.lock_target = null
	await clear()

	# ---- the HUD frame, 1280x720 and 1920x1080 ----
	home()
	pw = await tame("wolf")
	pw.calm_t = -1000.0
	pw.stats.hp = pw.stats.max_hp() * 0.62
	await wait(1.0)
	await shot("15_hud_1280_wolf")
	pw.take_hit(pw.stats.max_hp() * 5.0, false, base + Vector3(4, 0, 0), "blunt", 2.0)
	pw.faint_t = 17.6
	await wait(1.2)
	await shot("16_hud_1280_fainted")
	pw.get_up(0.8)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shot("17_hud_1920_wolf")
	pw.take_hit(pw.stats.max_hp() * 5.0, false, base + Vector3(4, 0, 0), "blunt", 2.0)
	pw.faint_t = 17.6
	await wait(1.2)
	await shot("18_hud_1920_fainted")
	print("tamershots done")
	quit(0)
