extends SceneTree
# Windowed: the tavern bully of M4.4b at 1280x720 and 1920x1080: Brann's call-out bubble in the inn, his taunt, the brawl outside (his name plate, the target
# frame, both fighters, the spectators), a mid-fight punch, his yield, the guild card with the title and the status window.
# Run: godot --path godot -s res://tests/bullyshots.gd -- <dir>
const World := preload("res://scripts/world.gd")
var out := "user://bullyshots"
var fails := 0
var main: Node
var p
var hud
var g
var I
var B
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
	await wait(0.25)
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

func building(id: String) -> Dictionary:
	for x in I.buildings:
		if x.id == id:
			return x
	return {}

func at_door(id: String) -> void:
	var b := building(id)
	p.global_position = b.door_out + b.face_out * 1.0 + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	var to: Vector3 = b.door_out - p.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.1
	await wait(0.8)
	await tap(KEY_E)
	await wait(1.0)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	p.global_position = ex + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.yaw = atan2(r.node.global_transform.basis.z.x, r.node.global_transform.basis.z.z)
	await wait(0.6)
	await tap(KEY_E)
	await wait(1.2)

func stand_by_brann() -> void:
	var r: Dictionary = I.rooms["inn"]
	var s: Node3D = r.bully
	var at: Vector3 = r.node.to_global(Vector3(2.6, 0.05, -1.2))
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-(s.global_position.x - at.x), -(s.global_position.z - at.z)) - 0.55
	p.pitch = -0.08
	await wait(0.5)

func shots(tag: String) -> void:
	hud.hint_t = 0.0
	p.stats.set_class("swordsman")
	p.stats.level = 6
	p.equip_class()
	p.stats.full()
	p.guild = {"name": "Aria", "rank": "F", "points": 10, "registered": "Day 1", "branch": "Aldwick", "grade": "B"}
	B.lost = false
	var town: Vector3 = p.global_position
	await at_door("inn")
	check(I.inside == "inn", "%s: inside the inn" % tag)
	await wait(1.2)
	var s: Node3D = I.rooms["inn"].bully
	check(B.calls >= 1 and str(s.say.text).begins_with("Oi, Novice"), "%s: Brann called out" % tag)
	await stand_by_brann()
	s.speak(B.CALL, 6.0)
	await snap(tag + "_1_callout")
	var rr: Dictionary = I.rooms["inn"]
	p.global_position = rr.node.to_global(Vector3(2.9, 0.05, -3.5))        # within talking reach
	p.yaw = atan2(-(s.global_position.x - p.global_position.x), -(s.global_position.z - p.global_position.z))
	await wait(0.4)
	await tap(KEY_E)
	await wait(0.4)
	await snap(tag + "_2_taunt")
	await tap(KEY_E)
	await wait(1.6)
	check(B.fighting() and I.inside == "", "%s: the brawl began outside" % tag)
	var br = B.brann
	await snap(tag + "_3_brawl_start")
	p.lock_target = br
	await wait(1.3)
	await snap(tag + "_4_brawl_target")
	var t := 0.0
	while t < 6.0 and p.stats.hp >= p.stats.max_hp() - 0.5:
		await wait(0.1)
		t += 0.1
	await snap(tag + "_5_punch_landed")
	br.take_hit(br.stats.max_hp() + 5.0, false, p.global_position, "slash")
	await wait(0.5)
	check(br.yielded, "%s: Brann yielded" % tag)
	await snap(tag + "_6_yield")
	await wait(4.5)
	check(B.state == "" and p.guild.get("bully", "") == "won", "%s: the brawl is over and won" % tag)
	await wait(1.0)
	await snap(tag + "_7_after")
	# the card with the title, the status window
	await at_door("guild")
	var gd: Node3D = g
	p.global_position = g.desk_spot + Vector3.UP * 0.1
	var to: Vector3 = g.receptionist.global_position - p.global_position
	p.yaw = atan2(-to.x, -to.z)
	await wait(0.6)
	await tap(KEY_E)
	await wait(0.6)
	await snap(tag + "_8_card_title")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	await leave()
	await tap(KEY_TAB)
	await wait(0.4)
	await snap(tag + "_9_status_title")
	check(hud.status_lines.text.contains("Title: Tavern Brawler"), "%s: the status window shows the title" % tag)
	await tap(KEY_TAB)
	# reset for the second size
	p.guild.erase("titles")
	p.guild.erase("bully")
	p.global_position = town

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	B = main.bully_node
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	for m in get_nodes_in_group("monsters"):
		if m.kind != "bully":
			m.set_physics_process(false)
			m.hide()
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	print("bully shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
