extends SceneTree
# Needs a window
# Windowed (MX.2 stage A): each new kind beside the player at the game camera, the boar's paw and charge, the orc's wind-up, the hobgoblin's shield, the
# archer's draw, the Hill Giant near and far, its slam ring and boulder. Run: bash tools/test.sh --window beastshots
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
var out := "user://beast"
var main: Node
var p
var base := Vector3.ZERO
var cam: Camera3D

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

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await frames(3)

func flat(at: Vector3) -> Vector3:
	return Vector3(at.x, World.height(at.x, at.z) + 0.05, at.z)

# a monster facing `face`, its body still (its pose overlays and clips run)
func mk(kind: String, at: Vector3, face: Vector3, seed := 3, ai := false) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, flat(at), seed)
	m.player = p
	var d := face - m.global_position
	m.yaw = atan2(d.x, d.z)
	m.rotation.y = m.yaw
	if not ai:
		m.set_physics_process(false)
	return m

# the game camera behind the player, looking north
func stand(at: Vector3, yaw := 0.0, pitch := -0.12) -> void:
	p.global_position = flat(at)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = pitch
	await frames(30)
	p.stats.full()
	p.iframe = 1.0e9                                   # posed, not fought (god mode needs the debug setting)

func view(from: Vector3, look: Vector3, fov := 45.0) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, look)
	cam.make_current()

func _run() -> void:
	await create_timer(3.0).timeout
	Settings.defaults()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.god = true
	base = flat(Vector3(World.BASE.x, 0.0, World.BASE.y))
	for n in main.get_children():                            # the herbs' light columns stand right where the shots are
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("farm.gd"):
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	cam = Camera3D.new()
	root.add_child(cam)
	var sizes := [["720", Vector2i(1280, 720)], ["1080", Vector2i(1920, 1080)]]
	var game_cam := root.get_camera_3d()
	for s in sizes:
		DisplayServer.window_set_size(s[1])
		await frames(5)
		# each kind beside the player, at the game camera
		for kind in ["boar", "hobgoblin", "goblin_archer", "orc", "hill_giant"]:
			await clear()
			await stand(base)
			game_cam.make_current()
			var far := 9.0 if kind == "hill_giant" else 2.6
			var at := base + Vector3(1.6 if kind != "hill_giant" else 2.5, 0, -far)
			var m := mk(kind, at, base)
			m.state = "chase"
			m.bar_t = 30.0
			await frames(30)
			await shot("%s_game_%s" % [kind, s[0]])
		# the lineup: scale side by side (their fronts to the camera)
		await clear()
		await stand(base + Vector3(0, 0, 14.0))
		var xs := [-4.0, -2.2, -0.4, 1.4, 3.4]
		var order := ["boar", "goblin", "goblin_archer", "hobgoblin", "orc"]
		for i in order.size():
			var m := mk(order[i], base + Vector3(xs[i], 0, 0), base + Vector3(xs[i], 0, 20))
			m.bar.visible = false
		p.global_position = flat(base + Vector3(5.2, 0, 0))
		p.yaw = 0.0
		await frames(10)
		view(base + Vector3(0.5, 2.2, 9.0), base + Vector3(0.5, 0.9, 0))
		await shot("lineup_%s" % s[0])
		view(base + Vector3(-4.0, 1.5, 3.2), base + Vector3(-1.6, 0.7, 0), 50)
		await shot("lineup_close_%s" % s[0])
		view(base + Vector3(3.4, 1.8, 3.8), base + Vector3(2.4, 1.0, 0), 50)
		await shot("orc_hob_close_%s" % s[0])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(5)
	# the hobgoblin's shield: up from the front, down while it swings, and from the side
	await clear()
	await stand(base + Vector3(0, 0, 3.0))
	var h := mk("hobgoblin", base, p.global_position)
	h.state = "chase"
	h.bar_t = 0.0
	await frames(30)
	view(base + Vector3(0.2, 1.4, 3.0), base + Vector3(0, 1.0, 0))
	await shot("hob_shield_front")
	view(base + Vector3(2.6, 1.4, 1.2), base + Vector3(0, 1.0, 0))
	await shot("hob_shield_side")
	h.atk_t = 0.0
	h.atk_kind = ""
	h._anim("attack", 1.0, true)
	await create_timer(0.42).timeout
	view(base + Vector3(0.6, 1.4, 3.0), base + Vector3(0, 1.0, 0))
	await shot("hob_swing")
	# the archer's draw
	await clear()
	var ar := mk("goblin_archer", base, base + Vector3(0, 0, 8.0))
	ar.atk_kind = "shot"
	ar.atk_t = 0.74                                             # the string drawn (its physics is off: the draw would not advance)
	await frames(30)
	view(base + Vector3(1.6, 1.0, 2.0), base + Vector3(0, 0.6, 0), 45)
	await shot("archer_draw_quarter")
	view(base + Vector3(2.3, 0.9, 0.1), base + Vector3(0, 0.65, 0), 40)
	await shot("archer_draw_side")
	# the orc: the heavy wind-up, then the blow
	await clear()
	await stand(base + Vector3(0, 0, 3.2))
	var o := mk("orc", base, p.global_position, 3, true)
	o.anger()
	await frames(5)
	o.atk_n = 2
	o._start_attack(p, "heavy")
	await frames(24)
	view(base + Vector3(6.0, 1.7, 1.6), base + Vector3(0, 1.3, 1.6), 45)        # side on: orc left, player right
	await shot("orc_windup")
	await frames(18)
	await shot("orc_strike")
	await frames(40)
	game_cam.make_current()
	await stand(base + Vector3(3.2, 0, 3.4), 0.75)                              # the player's own camera, standing off to one side of him
	o._start_attack(p, "heavy")
	await frames(24)
	await shot("orc_windup_game")
	# the boar: paw, then the charge
	await clear()
	await stand(base + Vector3(0, 0, 9.0))
	var b := mk("boar", base, p.global_position, 3, true)
	b.anger()
	for i in 90:
		if b.charge == "paw":
			break
		await physics_frame
	await frames(14)
	view(base + Vector3(3.0, 1.3, 2.0), base + Vector3(0, 0.5, 0.5), 45)
	await shot("boar_paw")
	for i in 90:
		if b.charge == "run":
			break
		await physics_frame
	await frames(10)
	view(b.global_position + Vector3(3.6, 1.2, 0.5), b.global_position + Vector3(0, 0.5, 0), 50)
	await shot("boar_run")
	b.set_physics_process(false)
	await clear()
	# a boar close up from front, side and back
	var bb := mk("boar", base, base + Vector3(0, 0, 8.0))
	await frames(20)
	view(base + Vector3(2.2, 0.9, 0.3), base + Vector3(0, 0.5, 0), 40)
	await shot("boar_side")
	view(base + Vector3(1.2, 0.9, 2.2), base + Vector3(0, 0.55, 0), 40)
	await shot("boar_front")
	# hob and orc from behind and side for feet and weapons
	await clear()
	var oo := mk("orc", base + Vector3(-1.4, 0, 0), base + Vector3(-1.4, 0, 8), 4)
	var hh := mk("hobgoblin", base + Vector3(1.4, 0, 0), base + Vector3(1.4, 0, 8), 4)
	await frames(20)
	view(base + Vector3(0.0, 0.5, 4.2), base + Vector3(0, 0.8, 0), 55)
	await shot("feet_front")
	view(base + Vector3(-4.6, 1.1, 0.2), base + Vector3(-1.4, 0.9, 0), 50)
	await shot("orc_side")
	view(base + Vector3(4.6, 1.1, 0.2), base + Vector3(1.4, 0.9, 0), 50)
	await shot("hob_side")
	# the Hill Giant: from 60 m, close, the slam ring and a boulder
	await clear()
	var gb := base + Vector3(0, 0, -20.0)
	var g := mk("hill_giant", gb, base + Vector3(0, 0, 50))
	await stand(gb + Vector3(0, 0, 60.0))
	game_cam.make_current()
	await frames(10)
	await shot("giant_60m")
	await stand(gb + Vector3(0, 0, 14.0), 0.0, 0.05)
	g.state = "chase"
	g.bar_t = 30.0
	game_cam.make_current()
	await frames(30)
	await shot("giant_near_game")
	g.queue_free()
	await frames(3)
	await clear()
	await stand(gb + Vector3(0, 0, 5.0))
	g = mk("hill_giant", gb, p.global_position, 3, true)
	g.anger()
	await frames(3)
	for how in [["slam", 44, "giant_slam_tell"], ["slam", 66, "giant_slam_hit"], ["", 24, "giant_stomp"]]:
		g.set_physics_process(true)
		g.atk_t = -1.0
		g._end_attack()
		await stand(gb + Vector3(0, 0, 5.0))
		g.global_position = flat(gb)
		g.atk_cd = 100.0
		g.slam_cd = 100.0
		await frames(40)
		g._start_attack(p, how[0])
		await frames(int(how[1]))
		view(gb + Vector3(19.0, 4.0, 2.5), gb + Vector3(0, 4.0, 2.5), 45)       # side on: giant left, player right
		await shot(how[2])
		await frames(60)
	# the game camera close in with the arms up: the bar and name are pressed down onto the screen
	g.atk_t = -1.0
	g._end_attack()
	await stand(gb + Vector3(0, 0, 8.0), 0.0, 0.1)
	g.global_position = flat(gb)
	g.atk_cd = 100.0
	g.slam_cd = 100.0
	g.bar_t = 30.0
	game_cam.make_current()
	await frames(40)
	g._start_attack(p, "slam")
	await frames(40)
	await shot("giant_slam_tell_game")
	await frames(60)
	g.atk_cd = 100.0
	await frames(60)
	await stand(gb + Vector3(0, 0, 16.0), 0.0, 0.05)
	g.global_position = flat(gb)
	g.stats.hp = g.stats.max_hp() * 0.4
	g.boulder_cd = 0.0
	g.atk_t = -1.0
	g._start_attack(p, "boulder")
	await frames(80)
	game_cam.make_current()
	await shot("giant_boulder_game")
	await frames(100)
	# feet on the ground, far and near
	await clear()
	await stand(gb + Vector3(0, 0, 45.0))
	g = mk("hill_giant", gb, gb + Vector3(0, 0, 10))
	await frames(20)
	view(gb + Vector3(0, 1.0, 17.0), gb + Vector3(0, 3.6, 0), 50)
	await shot("giant_front_low")
	view(gb + Vector3(17.0, 2.0, 0), gb + Vector3(0, 3.6, 0), 50)
	await shot("giant_side")
	quit()
