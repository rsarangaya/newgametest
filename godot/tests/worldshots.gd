extends SceneTree
# Windowed: screenshots of the bigger world (MX.1 stage A): hill tops looking out, the old ring of hills' line, the barrier and the cliff ridge,
# the passes, the west coast and the full map. Run: bash tools/test.sh --window worldshots
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
var out := ""
var main: Node
var cam: Camera3D

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	Settings.defaults()
	Settings.quality = 1
	Settings.quality_chosen = true
	Settings.save_file()
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func shot(name: String, wait := 0.6) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

# a free camera `up` metres over the ground at `at`, looking at `to` (its own height over the ground `tu`)
func view(name: String, at: Vector2, up: float, to: Vector2, tu := 1.0) -> void:
	cam.make_current()
	cam.global_position = Vector3(at.x, maxf(World.height(at.x, at.y), 0.0) + up, at.y)
	cam.look_at(Vector3(to.x, maxf(World.height(to.x, to.y), 0.0) + tu, to.y))
	await shot(name, 1.2)

func _run() -> void:
	await create_timer(3.0).timeout
	for m in get_nodes_in_group("monsters"):
		m.visible = false
	main.hud_node.visible = false
	var game_cam := root.get_camera_3d()
	cam = Camera3D.new()
	cam.far = 1600.0
	cam.fov = 70.0
	root.add_child(cam)
	# hill tops, each direction (the far detail distance: 170 m and beyond)
	var tops := {"ruins": Vector2(158, -60), "downs": Vector2(430, 40)}
	for k in tops:
		var t: Vector2 = tops[k]
		var dirs := {"n": Vector2(0, -1), "e": Vector2(1, 0), "s": Vector2(0, 1), "w": Vector2(-1, 0)}
		for d in dirs:
			await view("top_%s_%s" % [k, d], t, 22.0, t + (dirs[d] as Vector2) * 260.0)
	# the old ring of hills' line, now land
	await view("oldrim_east", Vector2(175, 100), 3.0, Vector2(230, 110))
	await view("oldrim_south", Vector2(0, 175), 3.0, Vector2(0, 235))
	await view("oldrim_south_up", Vector2(0, 150), 30.0, Vector2(0, 230))
	await view("oldrim_northeast", Vector2(150, -130), 4.0, Vector2(225, -175))
	# the sealed forest and the cliff ridge
	await view("barrier", Vector2(0, -108), 3.0, Vector2(0, -150), 5.0)
	await view("barrier_high", Vector2(60, -80), 40.0, Vector2(20, -220))
	await view("cliff_ridge", Vector2(300, -250), 6.0, Vector2(232, -260), 8.0)
	await view("cliff_corner", Vector2(300, -90), 25.0, Vector2(232, -160))
	# the passes
	await view("pass_ne", Vector2(520, -430), 4.0, Vector2(520, -500))
	await view("pass_east", Vector2(650, 40), 4.0, Vector2(720, 40))
	await view("pass_south", Vector2(60, 430), 4.0, Vector2(60, 500))
	await view("rim_southeast", Vector2(640, 420), 20.0, Vector2(720, 500))
	# the west coast, north and south
	await view("beach_south", Vector2(-180, 200), 6.0, Vector2(-200, 360))
	await view("beach_north", Vector2(-180, -20), 8.0, Vector2(-205, -140))
	await view("castle", Vector2(-190, 30), 6.0, Vector2(-620, -170), 40.0)
	await view("from_above", Vector2(224, 380), 260.0, Vector2(224, 0))
	# the game camera on the new land
	var p = main.player
	# [name, where the player stands, what they face]
	for s in [["game_downs", Vector2(450, 60), Vector2(450, -40)], ["game_downs_road", Vector2(250, 37), Vector2(340, 45)], ["game_south", Vector2(61, 232), Vector2(58, 290)],
			["game_farmhouse", Vector2(59, 330), Vector2(36, 350)], ["game_crags", Vector2(420, -300), Vector2(420, -400)], ["game_crags_road", Vector2(262, -128), Vector2(300, -172)],
			["game_lake", Vector2(128, 319), Vector2(170, 320)], ["game_lake_south", Vector2(170, 372), Vector2(170, 320)], ["game_coast", Vector2(-165, 300), Vector2(-165, 360)],
			["game_coast_north", Vector2(-161, -20), Vector2(-165, -100)], ["game_whisperwood", Vector2(-160, -108), Vector2(-175, -160)],
			["barricade_east", Vector2(683, 40), Vector2(700, 40)], ["barricade_northeast", Vector2(515, -458), Vector2(521, -470)], ["barricade_south", Vector2(60, 456), Vector2(60, 470)]]:
		var at: Vector2 = s[1]
		var to: Vector2 = (s[2] as Vector2) - at
		p.global_position = Vector3(at.x, World.height(at.x, at.y) + 0.3, at.y)
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-to.x, -to.y)
		main.hud_node.visible = true
		game_cam.make_current()
		await shot(s[0], 2.0)
	# the full map, explored, at both sizes
	p.global_position = Vector3(0, 0.3, 13)
	p.quests.done["goblin_scouts"] = 1
	p.fog.fill(255)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await create_timer(1.0).timeout
		var h: int = sz.y
		await tap(Settings.keys["map"])
		var mv = main.hud_node.mapview
		await shot("map_all_%d" % h, 1.0)
		mv.zoom = 1.4
		mv.center = Vector2(0, 0)
		await shot("map_town_%d" % h)
		mv.zoom = 4.2
		mv.center = Vector2(0, -30)
		await shot("map_aldwick_%d" % h)
		mv.zoom = 1.6
		mv.center = Vector2(150, -100)
		await shot("map_north_%d" % h)
		await tap(Settings.keys["map"])
		await shot("hud_%d" % h, 1.0)
	Settings.defaults()
	Settings.save_file()
	quit()

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await create_timer(0.1).timeout
