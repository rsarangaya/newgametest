extends SceneTree
# Windowed: the live board of M4.5a at 1280x720 and 1920x1080: the board with its five states (top of the list and the bottom, scrolled), a locked page with its
# reason, an other party's page, a bounty page, the four named bounty monsters with their name plates in the field, the Ashen Alpha at its lair with the boss
# frame, and the guild card at rank D.
# Run: godot --path godot -s res://tests/boardshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://boardshots"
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

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.08
	await wait(0.5)

func gh(v: Vector2) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y), v.y)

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

func pick(f: Callable) -> String:
	for e in Quests.listing(p.quests, str(p.guild.rank), int(p.guild.points), Quests.player_ctx(p)):
		if str(e.state) in ["available", "above"] and str(e.id).begins_with("c_") and f.call(Quests.def(str(e.id))):
			return str(e.id)
	return ""

func states() -> Dictionary:
	var s := {}
	for e in Quests.listing(p.quests, str(p.guild.rank), int(p.guild.points), Quests.player_ctx(p)):
		s[str(e.state)] = true
	return s

func freeze_all() -> void:
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)

func spawn_mob(kind: String, at: Vector2) -> Node:
	var m: CharacterBody3D = Monster.new()
	main.add_child(m)
	m.setup(kind, gh(at) + Vector3(0, 0.2, 0), 7)
	m.player = p
	m.set_physics_process(false)
	return m

func shots(tag: String) -> void:
	hud.hint_t = 0.0
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.level = 14
	p.stats.full()
	p.guild = {"name": "Aria", "rank": "E", "points": 120}
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats", "goblin_scouts", "exam_e"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	freeze_all()
	# a board with every state, and a bounty on it
	var held := ""
	for sd in 80:
		Quests.refresh(p, 700 + sd)
		var s := states()
		if s.has("available") and s.has("above") and s.has("locked") and s.has("others") and pick(func(d): return bool(d.get("bounty", false))) != "" and pick(func(d): return str(d.objectives[0].type) == "kill" and not bool(d.get("bounty", false))) != "":
			break
	held = pick(func(d): return str(d.objectives[0].type) == "kill" and not bool(d.get("bounty", false)))
	Quests.accept(p, held)
	var s2 := states()
	check(s2.has("yours") and s2.has("available") and s2.has("above") and s2.has("locked") and s2.has("others"), "%s: all five states are on the board (%s)" % [tag, str(s2.keys())])
	await enter("guild")
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.5)
	var bv = hud.boardview
	check(bv.is_open, "%s: the board is open" % tag)
	await snap(tag + "_1_board_top")
	for sc in bv.find_children("*", "ScrollContainer", true, false):
		(sc as ScrollContainer).scroll_vertical = 100000
		break
	await snap(tag + "_2_board_bottom")
	for sc in bv.find_children("*", "ScrollContainer", true, false):
		(sc as ScrollContainer).scroll_vertical = 0
		break
	bv.select("exam_d")
	await snap(tag + "_3_locked_page")
	var oth := ""
	for e in bv.rows():
		if str(e.state) == "others":
			oth = str(e.id)
			break
	bv.select(oth)
	await snap(tag + "_4_others_page")
	var hi := ""
	for e in bv.rows():
		if str(e.state) == "locked" and str(e.id).begins_with("w_"):
			hi = str(e.id)
			break
	bv.select(hi)
	await snap(tag + "_5_highrank_page")
	var bty := pick(func(d): return bool(d.get("bounty", false)))
	bv.select(bty)
	await snap(tag + "_6_bounty_page")
	bv.select(held)
	await snap(tag + "_7_yours_page")
	var ab := pick(func(d): return Quests.rank_n(str(d.rank)) > 1)
	if ab != "":
		bv.select(ab)
		await snap(tag + "_8_above_page")
	await tap(KEY_ESCAPE)
	await leave()
	# the named monsters, one after another on the meadow, with their plates
	var at := Vector2(-64, 118)
	for k in ["greyfang", "king_wobble", "skrag", "old_rattlebones"]:
		var m: Node = spawn_mob(k, at)
		await put(gh(at + Vector2(1.0, 5.5)), gh(at + Vector2(-2.2, 0)))      # the monster stands right of the player, close
		await snap("%s_mon_%s" % [tag, k])
		m.queue_free()
		await wait(0.2)
	# a bounty taken: its monster in the field at its site, locked on (the boss frame)
	Quests.accept(p, bty)
	var d: Dictionary = Quests.def(bty)
	await put(gh(d.spawn.at + Vector2(1.0, 7.0)), gh(d.spawn.at + Vector2(-2.6, 0)))
	var bm = main.bounty_mobs.get(bty)
	check(bm != null and is_instance_valid(bm), "%s: the bounty's monster is at its site" % tag)
	if bm != null:
		bm.set_physics_process(false)
		await snap(tag + "_9_bounty_site_plate")
		p.lock_target = bm
		await snap(tag + "_10_bounty_site_frame")
		p.lock_target = null
	Quests.abandon(p, bty)
	await wait(0.4)
	# the exam
	p.guild.points = 400
	p.quest_rev += 1
	Quests.accept(p, "exam_d")
	await put(gh(Contracts.LAIR + Vector2(1.0, 9.0)), gh(Contracts.LAIR + Vector2(-3.4, 0)))
	var al = main.bounty_mobs.get("exam_d")
	check(al != null and is_instance_valid(al), "%s: the Ashen Alpha is at its lair" % tag)
	if al != null:
		al.set_physics_process(false)
		await snap(tag + "_11_alpha_plate")
		p.lock_target = al
		await snap(tag + "_12_alpha_frame")
		p.lock_target = null
		al.take_hit(al.stats.max_hp() + 50.0, false, p.global_position, "slash")
		await wait(0.4)
	# the card at D
	await enter("guild")
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await wait(0.6)
	await snap(tag + "_13_card_d")
	await tap(KEY_ESCAPE)
	await leave()

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	hud.playing = true
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	print("board shots: %d pictures, %d failed" % [made.size(), fails])
	quit(1 if fails > 0 else 0)
