extends SceneTree
# Windowed: a Fire Bolt cast at tiers 1-6 (the debug tier override), from a 3/4 side camera, at the moment the last circle forms and
# just after the release; a chant on screen from the game camera; fps and draw calls through a tier-6 cast.
# Run: godot --path godot -s res://tests/tiershots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://tiershots"
var main: Node
var p
var side: Camera3D
var game_cam: Camera3D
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

func spawn(kind: String, at: Vector3) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = 400
	m.stats.full()
	m.state = "idle"
	m.set_physics_process(false)
	return m

func ready_up(cls: String) -> void:
	for it in main.hud_node.feed_items:                    # the last cast's chant lines
		(it[0] as Control).queue_free()
	main.hud_node.feed_items.clear()
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = 0.0
	p.art_cd.clear()
	p.cast = {}
	p.atk_t = -1.0
	await wait(0.5)

func _fps(sec: float) -> Array:
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var draws := 0
	var worst := 1000.0
	var last := t0
	while Time.get_ticks_usec() - t0 < int(sec * 1000000.0):
		await process_frame
		var now := Time.get_ticks_usec()
		worst = minf(worst, 1000000.0 / maxf(float(now - last), 1.0))
		last = now
		frames += 1
		draws = maxi(draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	return [int(frames / sec), int(worst), draws]

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	game_cam = root.get_viewport().get_camera_3d()
	side = Camera3D.new()
	side.fov = 55.0
	main.add_child(side)
	var Magic = load("res://scripts/magic.gd")
	var cams := [Vector3(-5, 2.2, 1.5), Vector3(-6, 3.5, 2.5), Vector3(-9, 7, 3), Vector3(-11, 9, 4), Vector3(-14, 5, 9), Vector3(-17, 6, 12)]
	var looks := [Vector3(0, 1.4, -2.0), Vector3(0, 1.2, -2.5), Vector3(0, 2.0, -4.0), Vector3(0, 2.0, -4.5), Vector3(0, 6.0, -6.0), Vector3(0, 6.0, -6.0)]
	var fovs := [55.0, 55.0, 60.0, 60.0, 70.0, 75.0]
	main.hud_node.feed.visible = false                      # the chant lines would cover the circles (they have their own shots)
	for tier in range(1, 7):
		await ready_up("mage")
		var tgt := spawn("goblin", base + Vector3(0, 0, -7.0))
		p.lock_target = tgt
		p.combat_t = 8.0
		p.tier_override = tier
		side.fov = fovs[tier - 1]
		side.global_position = base + cams[tier - 1]
		side.look_at(base + looks[tier - 1], Vector3.UP)
		side.make_current()
		await wait(0.2)
		p._use_art(1)
		var ct: float = Magic.cast_time(tier)
		while not p.cast.is_empty() and float(p.cast.t) < ct - 0.04:
			await process_frame
		await shot("tier%d_formed" % tier)
		while not p.cast.is_empty():
			await process_frame
		await wait(0.1)
		await shot("tier%d_release" % tier)
		if tier >= 5:
			await wait(0.5)
			await shot("tier%d_after" % tier)
		await wait(1.5)
	# the chant, from the game's own camera, tier 5 and tier 3 (the lines stack at the top)
	main.hud_node.feed.visible = true
	for tier in [3, 5]:
		await ready_up("mage")
		var tgt2 := spawn("goblin", base + Vector3(0, 0, -7.0))
		p.lock_target = tgt2
		p.combat_t = 8.0
		p.tier_override = tier
		game_cam.make_current()
		p.pitch = 0.1
		await wait(0.3)
		p._use_art(1)
		await wait(float(Magic.cast_time(tier)) * 0.85)
		await shot("chant_tier%d" % tier)
		await wait(2.5)
	# the framerate through a tier-6 cast, from the game camera (the draw count mostly follows the view: the camera turns to the aim)
	await ready_up("mage")
	var tgt3 := spawn("goblin", base + Vector3(0, 0, -7.0))
	p.lock_target = tgt3
	p.combat_t = 8.0
	p.tier_override = 6
	p.pitch = 0.15
	game_cam.make_current()
	var idle: Array = await _fps(1.0)
	p._use_art(1)
	var cast_fps: Array = await _fps(2.6)
	await shot("tier6_gamecam")
	var after: Array = await _fps(1.0)
	print("fps idle %d (min %d, draws %d); tier-6 cast %d (min %d, draws %d); after %d" % [idle[0], idle[1], idle[2], cast_fps[0], cast_fps[1], cast_fps[2], after[0]])
	quit()
