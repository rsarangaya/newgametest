extends SceneTree
# Windowed: escorts, wanted bandits and investigations (M4.5b) at 1280x720 and 1920x1080: the client waiting at the north gate (plate, bar, prompt), following on the
# road, an ambush on the client; a bandit with his weapon and a leader surrendering with his plate; a clue sparkle with its prompt, the read line; the board with an escort,
# a wanted and an investigation page; the tracker with the escort HP line and the clue count.
# Run: godot --path godot -s res://tests/escortshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://escortshots"
var fails := 0
var main: Node
var p
var hud
var g
var I
var esc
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

func gh(v: Vector2) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y), v.y)

func p2() -> Vector2:
	return Vector2(p.global_position.x, p.global_position.z)

# the player at `pos`, looking at `look_at_` (pitch a little down)
func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.12
	await wait(0.5)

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

func freeze_wild() -> void:
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)

func take_recipe(rec: Dictionary) -> String:
	p.quests.contracts[str(rec.id)] = rec
	Quests.register(p.quests)
	p.quest_rev += 1
	var why := Quests.accept(p, str(rec.id))
	check(why == "", "accepted %s (%s)" % [rec.id, Quests.title(str(rec.id))])
	await wait(0.3)
	return str(rec.id)

func walk(to: Vector2, until := Callable()) -> void:
	var guard := 0
	while p2().distance_to(to) > 0.7 and guard < 600:
		guard += 1
		var d := to - p2()
		var step := d.normalized() * minf(0.6, d.length())
		var np := p2() + step
		p.global_position = Vector3(np.x, World.height(np.x, np.y) + 0.1, np.y)
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-step.x, -step.y)
		await wait(0.15)
		if until.is_valid() and until.call():
			return

func clear_feed() -> void:
	for it in hud.feed_items:
		it[1] = 0.05
	await wait(1.0)

func fresh_player() -> void:
	hud.hint_t = 0.0
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.level = 20
	p.stats.full()
	p.guild = {"name": "Aria", "rank": "E", "points": 150, "registered": "Day 1", "branch": "Aldwick"}
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts", "exam_e"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	p.sys_queue.clear()
	freeze_wild()

func shots(tag: String) -> void:
	fresh_player()
	var id: String = await take_recipe({"t": "escort", "id": "c_950", "rank": "E", "route": "north_forest", "client": 0, "seed": 11})
	var o: Dictionary = Quests.objectives(id)[0]
	# 1: the client waiting at the north gate, the prompt
	var c0: Vector2 = o.from
	await put(gh(c0 + Vector2(2.0, 1.4)), gh(c0) + Vector3(0, 1.3, 0))
	await wait(0.5)
	check(esc.cl != null and esc.st == "wait", "%s: the client waits" % tag)
	await snap(tag + "_1_waiting")
	# 2: following on the road
	await tap(KEY_E)
	await wait(0.3)
	check(esc.st == "follow", "%s: the talk key begins the walk" % tag)
	await walk(o.from + (o.to - o.from).normalized() * 18.0)
	await wait(2.0)
	var back: Vector3 = esc.cl.global_position           # seen from the side: the player to its left, the client in view beside him
	var fwd := Vector3(o.to.x - o.from.x, 0.0, o.to.y - o.from.y).normalized()
	var sid := Vector3(-fwd.z, 0.0, fwd.x)
	p.global_position = back + sid * 4.0 + fwd * 1.0 + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	var look2: Vector3 = back - p.global_position
	p.yaw = atan2(-look2.x, -look2.z) + 0.35
	p.pitch = -0.1
	await wait(1.0)
	await snap(tag + "_2_following")
	# 3: the ambush, seen from beside the client
	var seen := {"st": esc.st}
	await walk(o.to, func():
		if esc.st != seen.st:
			seen.st = esc.st
			print("INFO  st -> %s, player hp %.0f, at %.0f m from dest, feed: %s" % [esc.st, p.stats.hp, p2().distance_to(o.to), str(p.sys_queue)])
		return not esc.ambushers.is_empty())
	print("INFO  after the walk: st=%s client %.0f m from dest, player %.0f m, ambushers %d" % [esc.st, (Vector2(esc.cl.global_position.x, esc.cl.global_position.z)).distance_to(o.to), p2().distance_to(o.to), esc.ambushers.size()])
	await wait(0.9)
	var m0: Node3D = esc.ambushers[0] if not esc.ambushers.is_empty() else null
	check(m0 != null, "%s: the ambushers are out" % tag)
	if m0 != null:
		var mid: Vector3 = (esc.cl.global_position + m0.global_position) * 0.5
		var cp: Vector3 = esc.cl.global_position
		var side := Vector3(-(m0.global_position - cp).z, 0.0, (m0.global_position - cp).x).normalized()
		p.global_position = cp - (m0.global_position - cp).normalized() * 4.0 + side * 5.0 + Vector3.UP * 0.2
		p.velocity = Vector3.ZERO
		var to: Vector3 = mid - p.global_position
		p.yaw = atan2(-to.x, -to.z) + 0.3
		p.pitch = -0.1
		await wait(0.25)
		await snap(tag + "_3_ambush")
		await wait(1.2)
		await snap(tag + "_4_ambush_hurt")
	# 5: the tracker with the escort HP line (hurt), and a clue count
	var id2: String = await take_recipe({"t": "investigate", "id": "c_951", "rank": "E", "area": "wagon", "seed": 2})
	var sp: Array = Quests.objectives(id2)[0].spots
	Quests.read_clue(p, id2, 0, 1)
	await wait(0.5)
	await snap(tag + "_5_tracker")
	Quests.fail(p, id)
	await wait(0.3)
	# 6: a clue sparkle with its prompt, and the line after reading
	var at: Vector2 = sp[0]
	await put(gh(at + Vector2(4.5, 1.0)), gh(at) + Vector3(0, 0.6, 0))
	await clear_feed()
	await snap(tag + "_6_clue_sparkle")
	await put(gh(at + Vector2(1.4, 0.4)), gh(at) + Vector3(0, 0.4, 0))
	await wait(0.4)
	await snap(tag + "_7_clue_prompt")
	await tap(KEY_E)
	await wait(0.4)
	await snap(tag + "_8_clue_read")
	Quests.abandon(p, id2)
	await wait(0.3)
	# 9: a wanted camp: a bandit with his weapon, Red Jory surrendering
	var id3: String = await take_recipe({"t": "wanted", "id": "c_952", "rank": "E", "mon": "red_jory", "site": 1, "seed": 8})
	var camp: Array = main.foe_mobs[id3 + ":wanted"]
	var hide: Vector2 = Quests.def(id3).wanted.at
	for m in camp:
		m.set_physics_process(false)
	var bandits: Array = camp.filter(func(m): return str(m.kind) == "bandit")
	var jory: Node3D = camp.filter(func(m): return str(m.kind) == "red_jory")[0]
	await put(gh(hide + Vector2(0.0, 12.0)), gh(hide) + Vector3(0, 1.0, 0))
	await clear_feed()
	await snap(tag + "_9_camp")
	var b: Node3D = bandits[0]
	var ahead := Vector2(-sin(p.yaw), -cos(p.yaw))
	var right := Vector2(cos(p.yaw), -sin(p.yaw))
	b.global_position = gh(p2() + ahead * 3.2 + right * 1.3) + Vector3(0, 0.2, 0)
	b.rotation.y = p.yaw + PI * 0.5                                       # side on, the weapon hand to the camera
	await wait(0.5)
	await snap(tag + "_10_bandit_weapon")
	jory.global_position = gh(p2() + ahead * 3.4 - right * 0.9) + Vector3(0, 0.2, 0)
	jory.rotation.y = p.yaw + PI
	b.global_position += Vector3(8.0, 0, 8.0)
	jory.set_physics_process(true)
	p.lock_target = jory
	jory.take_hit(jory.stats.max_hp() + 50.0, false, p.global_position, "slash")
	await wait(0.6)
	await clear_feed()
	await snap(tag + "_11_leader_yields")
	p.lock_target = null
	Quests.abandon(p, id3)
	await wait(0.5)
	# 12-14: the board with an escort, a wanted and an investigation page
	var recs := [{"t": "escort", "id": "c_960", "rank": "E", "route": "ruins_road", "client": 1, "seed": 4},
		{"t": "wanted", "id": "c_961", "rank": "E", "mon": "red_jory", "site": 2, "seed": 3},
		{"t": "investigate", "id": "c_962", "rank": "E", "area": "milestone", "seed": 9}]
	for r in recs:
		p.quests.contracts[str(r.id)] = r
	Quests.register(p.quests)
	p.quest_rev += 1
	await enter("guild")
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.5)
	var bv = hud.boardview
	check(bv.is_open, "%s: the board is open" % tag)
	await snap(tag + "_12_board_top")
	bv.select("c_960")
	await snap(tag + "_13_board_escort")
	bv.select("c_961")
	await snap(tag + "_14_board_wanted")
	bv.select("c_962")
	await snap(tag + "_15_board_investigate")
	await tap(KEY_ESCAPE)
	await leave()

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	esc = main.escort_node
	hud.playing = true
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	World.ensure()
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	print("escort shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
