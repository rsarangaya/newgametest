extends SceneTree
# Windowed: pictures of the church: the nave from the door and from the altar, the priest, and the priest's window on each tab (healing with
# a hurt player and a fainted partner, whole, free; return your blessings with points spent, the question, nothing to return, too poor) at
# 1280x720, 1920x1080 and 800x600. Real keys at the priest and clicks in the window. Also prints the room's draw calls next to the smithy's.
# Run: godot --path godot -s res://tests/churchshots.gd -- <dir>
const Settings := preload("res://scripts/settings.gd")
const Church := preload("res://scripts/church.gd")
const Tamer := preload("res://scripts/tamer.gd")
var out := "user://churchshots"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var cv
var I
var stub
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
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.08)
	key(k, false)
	await wait(0.2)

func wpos(pos: Vector2) -> Vector2:
	return pos * float(DisplayServer.window_get_size().y) / root.get_visible_rect().size.y

func mouse_move(pos_v: Vector2) -> void:
	var pos := wpos(pos_v)
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await wait(0.08)

func mouse_btn(pos_v: Vector2, down: bool) -> void:
	var pos := wpos(pos_v)
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	Input.parse_input_event(e)
	await wait(0.08)

func click(pos: Vector2) -> void:
	await mouse_move(pos)
	await mouse_btn(pos, true)
	await mouse_btn(pos, false)

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	made.append(n + ".png")

func install_stub() -> void:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar log: Array = []\nfunc play(n: String, db := 0.0, pitch := 1.0) -> void:\n\tlog.append(n)\n"
	g.reload()
	stub = Node.new()
	stub.set_script(g)
	root.add_child(stub)
	p.sfx = stub

# a swordsman of level 12 with points spent here and there, hurt, 900 G
func setup_player() -> void:
	p.stats.level = 12
	p.stats.set_class("swordsman")
	p.eq.clear()
	p.inv.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.points = 14
	for e in [["STR", 6], ["VIT", 4], ["DEX", 3], ["LUK", 1]]:
		for i in e[1]:
			p.stats.spend(e[0])
	p.stats.hp = p.stats.max_hp() * 0.4
	p.stats.mp = 0.0
	p.money = 900
	p.respecs = 0
	p.sys_queue.clear()

func door_of(id: String) -> Dictionary:
	for x in I.buildings:
		if x.id == id:
			return x
	return {}

func enter(id: String) -> void:
	var b := door_of(id)
	var f: Vector3 = b.face_out
	p.global_position = b.door_out + f * 1.0 + Vector3.UP * 0.2
	p.yaw = atan2(f.x, f.z)
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.2)

func priest():
	for s in I.rooms[I.inside].people:
		if s.has_meta("church"):
			return s
	return null

func stand_by_priest() -> void:
	var who = priest()
	var to: Vector3 = who.global_position - p.global_position
	to.y = 0
	p.global_position = who.global_position - to.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to.x, -to.z)
	p.velocity = Vector3.ZERO
	await wait(0.5)

func open_window() -> void:
	if hud.shop_open:
		return
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.5)

func close_window() -> void:
	if hud.shop_open:
		await tap(KEY_ESCAPE)

func go_tab(t: int) -> void:
	await click((cv.L["tab%d" % t] as Rect2).get_center())
	await wait(0.2)

func set_size(w: int, h: int) -> void:
	DisplayServer.window_set_size(Vector2i(w, h))
	await wait(1.5)
	cv._layout()
	await wait(0.6)

func room_view(r: Dictionary, at: Vector3, yaw: float, name: String) -> void:
	p.global_position = r.node.to_global(at)
	p.yaw = yaw
	p.velocity = Vector3.ZERO
	await wait(0.9)
	await snap(name)

func draw_calls() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

# the average number of draw calls over 30 frames, and what is in the room: [draw calls, lights, mesh instances, triangles in the picture]
func measure(r: Dictionary) -> Array:
	var t := 0
	var tri := 0
	for i in 30:
		await process_frame
		t += draw_calls()
		tri += int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var meshes := 0
	for n in r.node.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
	return [float(t) / 30.0, r.lights.size(), meshes, float(tri) / 30.0]

func leave_room() -> void:
	var r: Dictionary = I.rooms[I.inside]
	p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
	p.yaw = 0.0
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.2)

func windows(tag: String) -> void:
	await open_window()
	check(hud.shop_open and hud.service == cv and cv.is_open, "%s: the priest's window opens" % tag)
	await go_tab(0)
	await snap("%s_heal_hurt" % tag)
	await go_tab(1)
	await snap("%s_respec" % tag)
	await click((cv.L["act"] as Rect2).get_center())
	await wait(0.3)
	check(cv.confirming(), "%s: the question is on the screen" % tag)
	await snap("%s_respec_ask" % tag)

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	I = main.interior_node
	cv = hud.churchview
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	clear_monsters()
	install_stub()
	setup_player()
	await enter("church")
	check(I.inside == "church", "inside the church")
	var r: Dictionary = I.rooms["church"]
	await snap("church_0_door")
	await room_view(r, Vector3(0, 0.1, 3.2), 0.0, "church_1_altar_looking_back")
	await room_view(r, Vector3(0, 0.1, 1.9), PI, "church_2_priest")
	await room_view(r, Vector3(-4.8, 0.1, -3.0), PI * 0.5 + 0.35, "church_3_side")
	await room_view(r, Vector3(0, 0.1, -1.0), PI, "church_4_nave")
	await room_view(r, r.entry, PI, "church_5_entry")
	var mc: Array = await measure(r)
	await leave_room()
	await enter("smithy")
	var ms: Array = await measure(I.rooms["smithy"])
	await snap("smithy_entry")
	await leave_room()
	print("INFO  from the entry, draw calls / lights / mesh instances / triangles: church %.0f / %d / %d / %.0f, smithy %.0f / %d / %d / %.0f" % [mc[0], mc[1], mc[2], mc[3], ms[0], ms[1], ms[2], ms[3]])
	check(mc[0] <= ms[0] and mc[1] <= ms[1], "the church costs no more than the smithy: draw calls %.0f vs %.0f, lights %d vs %d" % [mc[0], ms[0], mc[1], ms[1]])
	await enter("church")
	# the partner as the HUD would show it: a wolf that has fainted
	p.stats.set_class("tamer")
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": 0.0, "seed": 3, "faint": 10.0}
	await windows("w1280")
	await close_window()
	await set_size(1920, 1080)
	await windows("w1920")
	await close_window()
	await set_size(800, 600)
	await windows("w800")
	await cv_extras("w800")
	await close_window()
	await set_size(1280, 720)
	await cv_extras("w1280")
	await close_window()
	print("INFO  pictures: %s" % ", ".join(made))
	print("church shots: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)

# the other states of the window: whole, free at a low level, nothing to return, the second return (charged), too poor
func cv_extras(tag: String) -> void:
	await open_window()
	cv.confirm_no()
	await go_tab(0)
	p.stats.full()
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": Tamer.max_hp_of("wolf", 6), "seed": 3, "faint": -1.0}
	await wait(0.4)
	await snap("%s_heal_whole" % tag)
	p.stats.level = 4
	p.stats.hp = p.stats.max_hp() * 0.6
	await wait(0.4)
	await snap("%s_heal_free_level4" % tag)
	p.stats.level = 12
	p.stats.full()
	await go_tab(1)
	p.respecs = 1
	p.money = 900
	await wait(0.4)
	await snap("%s_respec_charged" % tag)
	p.money = 120
	await wait(0.4)
	await snap("%s_respec_poor" % tag)
	var back: Dictionary = p.stats.respec()
	p.money = 900
	await wait(0.4)
	await snap("%s_respec_nothing" % tag)
	# put the points back for the next round
	setup_player()
	p.stats.set_class("tamer")
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": 0.0, "seed": 3, "faint": 10.0}
	await wait(0.3)
