extends SceneTree
# Windowed: the goblin den and the E-rank exam of M4.3b at 1280x720 and 1920x1080: the den from the gate and from the side, inside with its goblins, the
# chief close up and with his (boss) frame, the examiner following, the full map and minimap with the Goblin Den, the board with the exam row, the card
# showing rank E. Run: godot --path godot -s res://tests/denshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
var out := "user://denshots"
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

func snap(n: String) -> void:
	await wait(0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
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
	for m in get_nodes_in_group("monsters"):
		if m.kind == "skeleton" and m.is_physics_processing():
			m.set_physics_process(false)
			m.hide()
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

func den_mobs(kind := "") -> Array:
	var o := []
	for m in get_nodes_in_group("monsters"):
		if (m.kind == "den_goblin" or m.kind == "goblin_chief") and (kind == "" or m.kind == kind):
			o.append(m)
	return o

func shots(tag: String) -> void:
	var den := World.DEN
	var gd := Vector2(cos(World.DEN_GATE), sin(World.DEN_GATE))
	var ex_node = main.examiner_node
	hud.hint_t = 0.0
	hud.shot = true
	p.guild = {"name": "Aria", "rank": "F", "points": 100}
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	await wait(1.0)
	for m in den_mobs():
		m.set_physics_process(false)
	# the den from the road, from the gate, from the side and from above its wall
	await put(gh(den + gd * 34.0), gh(den + gd * 14.0, 1.5), -0.08)
	await snap(tag + "_1_road")
	await put(gh(den + gd * 19.0), gh(den, 1.2), -0.05)
	await snap(tag + "_2_gate")
	var side := gd.rotated(PI * 0.5)
	await put(gh(den + side * 26.0 + gd * 4.0), gh(den + side * 12.0, 1.8), -0.06)
	await snap(tag + "_3_side")
	await put(gh(den - side * 26.0 - gd * 3.0), gh(den - side * 12.0, 1.8), -0.06)
	await snap(tag + "_3b_side")
	# inside: the fire, the tents, the goblins
	await put(gh(den + gd * 9.0), gh(den - gd * 4.0, 1.2), -0.08)
	await snap(tag + "_4_inside")
	await put(gh(den + gd * 3.0 + side * 3.0), gh(den - gd * 10.0, 1.0), -0.05)
	await snap(tag + "_5_inside_tents")
	await put(gh(den - gd * 4.0 - side * 5.0), gh(den + gd * 10.0 + side * 2.0, 1.5), -0.05)
	await snap(tag + "_6_inside_gate")
	# the chief, close up and with his frame
	var cm = den_mobs("goblin_chief")[0]
	var q: Vector3 = cm.global_position
	var cam := Camera3D.new()
	cam.fov = 50
	root.add_child(cam)
	cam.make_current()
	var face := Vector3(-gd.x, 0, -gd.y)
	cam.look_at_from_position(q + Vector3(1.8, 1.2, 2.4), q + Vector3(0, 1.0, 0))
	await snap(tag + "_7_chief_close")
	cam.queue_free()
	main.cam_node.cam.make_current()
	await put(q + Vector3(5.5, 0.0, 3.0), q + Vector3(0, 1.0, 0), -0.05)
	p.lock_target = cm
	await wait(0.8)
	await snap(tag + "_8_chief_boss")
	p.lock_target = null
	# a den goblin beside the chief for the size
	var dgm = den_mobs("den_goblin")[0]
	dgm.global_position = cm.global_position + Vector3(1.6, 0.1, 0.4)
	var cam2 := Camera3D.new()
	cam2.fov = 45
	root.add_child(cam2)
	cam2.make_current()
	cam2.look_at_from_position(q + Vector3(0.8, 1.1, 6.0), q + Vector3(0.8, 0.9, 0))
	await snap(tag + "_9_chief_and_goblin")
	cam2.queue_free()
	main.cam_node.cam.make_current()
	# the examiner at the gate and following
	p.guild.points = 100
	Quests.accept(p, "exam_e")
	await wait(1.0)
	await put(gh(den + gd * 21.0), ex_node.ex.global_position + Vector3.UP, -0.05)
	await snap(tag + "_10_examiner_gate")
	Quests.on_talk(p, "examiner")
	await put(gh(den + Vector2(1.0, 2.0)), gh(den + gd * 9.0, 1.2), -0.05)
	await wait(5.0)
	await snap(tag + "_11_examiner_follows")
	# the map
	await tap(KEY_M)
	await wait(0.5)
	await snap(tag + "_12_map")
	var mv = hud.mapview
	mv.zoom = 4.0
	mv.center = den
	mv._clamp()
	mv._sync()
	await wait(0.4)
	await snap(tag + "_13_map_den")
	await tap(KEY_M)
	await put(gh(den + gd * 40.0), gh(den), -0.05)
	await wait(1.0)
	await snap(tag + "_14_minimap")
	# the board with the exam row
	Quests.abandon(p, "exam_e")
	await enter("guild")
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.4)
	hud.boardview.select("exam_e")
	await wait(0.3)
	check(hud.boardview.ids().has("exam_e"), "%s: the board lists the exam" % tag)
	await snap(tag + "_15_board")
	await tap(KEY_ESCAPE)
	# the card showing rank E
	Quests.accept(p, "exam_e")
	Quests.on_talk(p, "examiner")
	for i in 5:
		p.quest_kill("den_goblin")
	p.quest_kill("goblin_chief")
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.5)
	check(p.guild.rank == "E", "%s: rank E after the hand-in" % tag)
	await snap(tag + "_16_card")
	await tap(KEY_ESCAPE)
	await leave()
	p.guild.rank = "F"
	p.quests.done.erase("exam_e")
	Quests.abandon(p, "exam_e")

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
	print("den shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
