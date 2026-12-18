extends SceneTree
# Windowed: the cave of M4.3a at 1280x720 and 1920x1080: the boarded mouth, the open mouth, the passage, the chamber with its rats and bats, a rat
# close up, the corners with the camera pulled back, and the goblin scouts' camp on the east road. Run: godot --path godot -s res://tests/caveshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
var out := "user://caveshots"
var fails := 0
var main: Node
var p
var hud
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

# the picture's mean brightness (0..1) and the share of near-black pixels, on a 16-pixel grid
func luma(img: Image) -> Array:
	var sum := 0.0
	var dark := 0
	var n := 0
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			var c: Color = img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			sum += l
			n += 1
			if l < 0.04:
				dark += 1
	return [sum / n, float(dark) / n]

func snap(n: String) -> void:
	await wait(0.3)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	made.append(n + ".png")
	var lm: Array = luma(img)
	print("      %s: brightness %.2f, near-black %.0f%%" % [n, lm[0], lm[1] * 100.0])
	if n.contains("chamber") or n.contains("passage") or n.contains("rat") or n.contains("corner"):
		check(lm[0] > 0.12 and lm[1] < 0.35, "%s is not a black scene (brightness %.2f, %.0f%% near-black)" % [n, lm[0], lm[1] * 100.0])

func put(pos: Vector3, look_at_: Vector3, pitch := -0.1) -> void:
	p.stats.full()
	for m in get_nodes_in_group("monsters"):               # the camp by the road and the scouts must not kill the camera man
		if m.kind == "skeleton" and m.is_physics_processing():
			m.set_physics_process(false)
			m.hide()
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await wait(1.0)

func shots(tag: String) -> void:
	var c := World.CAVE
	var y := World.CAVE_Y
	hud.hint_t = 0.0
	# closed
	p.quests = Quests.blank()
	p.quest_rev += 1
	await put(Vector3(c.x - 9.0, y, c.y), Vector3(c.x, y + 2.0, c.y), -0.12)
	check(not main.level_node.cave_open, "%s: closed before the job" % tag)
	await snap(tag + "_1_closed")
	# open
	p.guild = {"name": "Tester", "rank": "F", "points": 25}
	p.quests.done["herbs"] = 1
	p.quests.done["slime_farm"] = 1
	p.quests.done["delivery"] = 1
	Quests.accept(p, "cave_rats")
	await wait(0.5)
	check(main.level_node.cave_open, "%s: open after the job is taken" % tag)
	await put(Vector3(c.x - 9.0, y, c.y), Vector3(c.x, y + 2.0, c.y), -0.12)
	await snap(tag + "_2_open_outside")
	await put(Vector3(c.x - 22.0, y - 0.5, c.y + 4.0), Vector3(c.x, y + 3.0, c.y), -0.05)
	await snap(tag + "_3_open_far")
	await put(Vector3(c.x - 3.5, y, c.y), Vector3(c.x + 3.0, y + 1.5, c.y), -0.05)
	await snap(tag + "_4_mouth_close")
	await put(Vector3(c.x + 3.0, y, c.y), Vector3(c.x + 12.0, y + 1.5, c.y), -0.05)
	await snap(tag + "_5_passage")
	var r := World.CAVE_ROOM
	var ctr := Vector3(r.position.x + r.size.x * 0.5, y, r.position.y + r.size.y * 0.5)
	await put(Vector3(r.position.x + 1.5, y, ctr.z), ctr + Vector3(4, 1, 0), -0.1)
	await snap(tag + "_6_chamber_in")
	await put(Vector3(r.position.x + 1.5, y, ctr.z - 6.0), ctr + Vector3(6, 0.5, 4), -0.1)
	await snap(tag + "_7_chamber_diag")
	await put(Vector3(ctr.x + 7.0, y, ctr.z + 4.0), ctr + Vector3(-6, 1.0, -5), -0.05)
	await snap(tag + "_8_chamber_back")
	# the camera pulled back in a corner: it stays in the rock
	await put(Vector3(r.position.x + r.size.x - 0.9, y, r.position.y + 0.9), ctr, -0.05)
	await snap(tag + "_9_corner_pulled")
	# a rat close up
	var rat = null
	var best := 1e9
	for m in get_nodes_in_group("monsters"):
		if m.kind == "rat" and m.global_position.distance_to(ctr) < best:
			best = m.global_position.distance_to(ctr)
			rat = m
	check(rat != null, "%s: rats are in the cave" % tag)
	var bats := 0
	for m in get_nodes_in_group("monsters"):
		if m.kind == "bat" and m.global_position.distance_to(ctr) < 14.0:
			bats += 1
	check(bats >= 1, "%s: bats in the cave (%d)" % [tag, bats])
	if rat:
		rat.set_physics_process(false)
		var q: Vector3 = rat.global_position
		var cam := Camera3D.new()
		cam.fov = 50
		root.add_child(cam)
		cam.make_current()
		cam.look_at_from_position(q + Vector3(0.9, 0.5, 1.3), q + Vector3(0, 0.25, 0))
		await snap(tag + "_10_rat_close")
		cam.look_at_from_position(q + Vector3(0.0, 1.2, 4.5), q + Vector3(0, 0.3, 0))
		await snap(tag + "_11_rat_4m")
		cam.queue_free()
		main.cam_node.cam.make_current()
		rat.set_physics_process(true)
	# the scouts' camp
	var sc := Vector3(99, 0, 15)
	await put(Vector3(sc.x - 11.0, World.height(sc.x - 11.0, sc.z + 5.0), sc.z + 5.0), Vector3(sc.x, World.height(sc.x, sc.z) + 1.0, sc.z), -0.05)
	await snap(tag + "_12_scouts_road")
	var sm = null
	for m in get_nodes_in_group("monsters"):
		if m.kind == "goblin_scout":
			sm = m
	check(sm != null, "%s: goblin scouts exist" % tag)
	if sm:
		var q2: Vector3 = sm.global_position
		await put(q2 + Vector3(-5.0, 0.0, 3.0), q2 + Vector3(0, 1.0, 0), -0.05)
		await snap(tag + "_13_scout_near")

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	print("cave shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
