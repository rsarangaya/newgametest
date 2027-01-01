extends SceneTree
# Needs a window
# Windowed: the end of the opening chapter (M4.3a) played with real key presses and mouse clicks, from a save with the delivery done: the cave is
# boarded shut ("CLOSED", a collider: W into it goes nowhere), the board's Squeaks in the Cave job opens it (and it stays open after a save and a
# reload, and shuts again when the job is dropped), W through the mouth into the chamber, 4 rats and 3 bats with the attack key, hand in, the
# goblin scouts job, 3 scouts, hand in: the guild card reads 100 points and the receptionist shows the reveal line. Then the chamber's walls and
# roof against sprinting and jumping, and the camera staying inside the rock.
# Run: godot --path godot -s res://tests/chapter2test.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const World := preload("res://scripts/world.gd")
var out := "user://chapter2"
var fails := 0
var main: Node
var p
var hud
var g
var I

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
	await create_timer(t, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func key(k: Key, down := true, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, uni := 0) -> void:
	key(k, true, uni)
	await process_frame
	await process_frame
	key(k, false)
	await wait(0.15)

func click_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	Input.parse_input_event(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		Input.parse_input_event(e)
		await process_frame

func find_button(parent: Node, text: String) -> Button:
	for b in parent.find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
			return b
	return null

func click_in(parent: Node, text: String) -> void:
	await wait(0.15)
	var b := find_button(parent, text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return
	await click_at(b.get_global_rect().get_center())
	await wait(0.3)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	await wait(0.4)

func prog(id: String) -> Array:
	return p.quests.active[id].progress if p.quests.active.has(id) else []

# through a building's front door (E), and back out through its inner door (E)
func enter(id: String) -> void:
	var b: Dictionary = {}
	for x in I.buildings:
		if x.id == id:
			b = x
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await wait(1.0)
	check(I.inside == id, "entered %s" % id)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await wait(1.0)
	check(I.inside == "", "left the building")

func board_take(id: String) -> void:
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.3)
	check(hud.boardview.is_open and hud.boardview.ids().has(id), "the board offers %s" % id)
	hud.boardview.select(id)
	await wait(0.2)
	await click_in(hud.boardview, "Accept")
	check(Quests.is_active(p.quests, id), "%s taken at the board" % id)
	await tap(KEY_ESCAPE)
	await wait(0.2)
	check(not hud.shop_open and not p.ui_lock, "the board closed")

func hand_in(id: String, gold: int, pts: int) -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	var m0: int = p.money
	var p0: int = int(p.guild.get("points", 0))
	await tap(KEY_E)
	await wait(0.4)
	check(g.open and p.money == m0 + gold and int(p.guild.points) == p0 + pts and Quests.times_done(p.quests, id) >= 1 and not Quests.is_active(p.quests, id), "%s handed in: +%d G, +%d points (%d G, %d points)" % [id, gold, pts, p.money - m0, int(p.guild.points) - p0])
	await tap(KEY_ESCAPE)
	await wait(0.3)


# a key held down for `secs` (real input events), then released
func hold(keys: Array, secs: float) -> void:
	for k in keys:
		key(k, true)
	await wait(secs)
	for k in keys:
		key(k, false)
	await wait(0.2)

func face(to: Vector3) -> void:
	var d: Vector3 = to - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = 0.0

# kills `n` of a kind with the attack key, standing a step from the nearest one (like a player who found it); the quest's progress is read from `prog`
func kill_kind(kind: String, n: int, id: String, oi: int) -> void:
	var t0 := Time.get_ticks_msec()
	while int(prog(id)[oi]) < n and Time.get_ticks_msec() - t0 < 150000:
		var best = null
		var bd := 1e9
		for m in get_nodes_in_group("monsters"):
			if m.alive() and m.kind == kind:
				var d: float = m.global_position.distance_to(p.global_position)
				if d < bd:
					bd = d
					best = m
		if best == null:
			await wait(1.0)
			continue
		p.stats.full()
		var to: Vector3 = best.global_position - p.global_position
		to.y = 0
		var dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		p.global_position = best.global_position - dir * 1.1 + Vector3.UP * 0.2
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-dir.x, -dir.z)
		await tap(KEY_F)
		await wait(0.25)

func in_room(pos: Vector3, pad: float) -> bool:
	var r := World.CAVE_ROOM
	return pos.x > r.position.x - pad and pos.x < r.end.x + pad and pos.z > r.position.y - pad and pos.z < r.end.y + pad

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	hud.playing = true
	hud.hint_t = 0.0
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	var lv = main.level_node
	for m in get_nodes_in_group("monsters"):               # the skeletons of the camp by the road would fight the walker
		if m.kind == "skeleton":
			m.set_physics_process(false)
			m.hide()
	var c := World.CAVE
	var y := World.CAVE_Y
	# a save with the delivery done, a registered Swordsman with the chapter's 25 points
	p.guild = {"name": "Aria", "rank": "F", "points": 25}
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	p.stats.level = 6
	p.stats.full()
	p.money = 0
	await wait(0.5)
	# the ground over and round the cave: every ray from the sky lands on the surface the eye sees (no hole in the hill above the chamber, none at its
	# edge), except the mouth's two cells, which the portal's blocks cover
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var bad := 0
	var tested := 0
	var x := 184.0
	while x <= 222.0:
		var z := -44.0
		while z <= -8.0:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -20.0, z))
			var h: Dictionary = space.intersect_ray(q)
			var want := World.height(x, z)
			var portal: bool = x > 185.0 and x < 192.5 and absf(z - c.y) < 4.8
			var rock: bool = h.has("collider") and (h.position.y > want + 0.3)      # a boulder or the portal's blocks stand on it
			tested += 1
			if h.is_empty() or (absf(h.position.y - want) > 1.0 and not portal and not rock):
				bad += 1
				print("      ground mismatch at (%.1f, %.1f): ray %s, height %.2f" % [x, z, str(h.position.y) if not h.is_empty() else "none", want])
			z += 1.3
		x += 1.3
	check(bad == 0, "the ground over the cave: %d rays all land on the visible surface (%d off)" % [tested, bad])
	# 1. boarded shut: the sign, the collider, no rats inside, and W goes nowhere
	check(not lv.cave_open and lv.cave_gate.visible and not lv.cave_lights.visible, "the cave starts shut: boards and sign shown, lights off")
	check(not lv.cave_gate_shape.disabled, "...with its collider on")
	var rats0 := 0
	for m in get_nodes_in_group("monsters"):
		if m.kind == "rat":
			rats0 += 1
	check(rats0 == 0, "no rats are about while it is shut (%d)" % rats0)
	await put(Vector3(c.x - 8.0, y, c.y), Vector3(c.x, y, c.y))
	await shot("d01_shut")
	await hold([KEY_W], 3.0)
	check(p.global_position.x < c.x - 0.3 and p.global_position.x > c.x - 4.0, "W into the boarded mouth: stopped outside (x %.2f, the mouth is at %.1f)" % [p.global_position.x, c.x])
	# 2. take the job at the board
	await enter("guild")
	await board_take("cave_rats")
	await wait(0.5)
	check(lv.cave_open and not lv.cave_gate.visible and lv.cave_lights.visible, "the job taken: the cave is open (boards gone, lights on)")
	check(lv.cave_gate_shape.disabled, "...the collider is off")
	await leave()
	# rats and bats appeared on the cave floor
	var rats := 0
	var bats := 0
	var on_floor := true
	for m in get_nodes_in_group("monsters"):
		if (m.kind == "rat" or m.kind == "bat") and in_room(m.global_position, 0.5):
			if m.kind == "rat":
				rats += 1
				on_floor = on_floor and absf(m.global_position.y - y) < 0.6
			else:
				bats += 1
	check(rats == 4 and bats == 3 and on_floor, "the camps filled: %d rats on the cave floor, %d bats" % [rats, bats])
	# 3. walk in with W through the mouth
	await put(Vector3(c.x - 8.0, y, c.y), Vector3(c.x, y, c.y))
	await shot("d02_open")
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)                       # keep them still on the way in
	await hold([KEY_W], 4.5)
	check(p.global_position.x > World.CAVE_ROOM.position.x and in_room(p.global_position, 0.2) and absf(p.global_position.y - y) < 0.5, "W through the open mouth: in the chamber (%.1f, %.1f, %.1f)" % [p.global_position.x, p.global_position.y, p.global_position.z])
	await shot("d03_inside")
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(true)
	# the walls, the roof and the camera: run into each wall sprinting and jumping
	var r := World.CAVE_ROOM
	var ctr := Vector3(r.position.x + r.size.x * 0.5, y, r.position.y + r.size.y * 0.5)
	for m in get_nodes_in_group("monsters"):
		if m.kind == "rat" or m.kind == "bat":
			m.set_physics_process(false)
	var walls_ok := true
	var cam_ok := true
	for dir in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var off := Vector3(0, 0, 6.0) if dir == Vector3.LEFT else Vector3.ZERO      # the west wall: away from the passage
		await put(ctr + off - dir * 4.0, ctr + off + dir * 10.0)
		key(KEY_SHIFT, true)
		key(KEY_W, true)
		for i in 8:
			await tap(KEY_SPACE)
			await wait(0.25)
		key(KEY_W, false)
		key(KEY_SHIFT, false)
		await wait(0.3)
		var pos: Vector3 = p.global_position
		var cp: Vector3 = main.cam_node.cam.global_position
		walls_ok = walls_ok and in_room(pos, 0.1) and pos.y > y - 0.2 and pos.y < y + 3.5
		cam_ok = cam_ok and in_room(cp, 0.4) and cp.y > y - 0.3 and cp.y < y + 6.3
		print("      wall run %s: player %s, camera %s" % [str(dir), str(pos.snapped(Vector3(0.1, 0.1, 0.1))), str(cp.snapped(Vector3(0.1, 0.1, 0.1)))])
	check(walls_ok, "sprinting and jumping into all four walls: the player stays in the chamber, under the roof")
	check(cam_ok, "...and the camera stays inside the rock")
	await shot("d04_wall")
	for m in get_nodes_in_group("monsters"):
		if m.kind == "rat" or m.kind == "bat":
			m.set_physics_process(true)
	# 4. the hunt
	await kill_kind("rat", 4, "cave_rats", 0)
	check(prog("cave_rats")[0] == 4, "4 rats killed with the attack key (%s)" % str(prog("cave_rats")))
	await kill_kind("bat", 3, "cave_rats", 1)
	check(Quests.ready(p.quests, "cave_rats") and prog("cave_rats") == [4, 3], "3 bats killed: the job is ready (%s)" % str(prog("cave_rats")))
	await shot("d05_hunt_done")
	# the camp refills later but never in sight: the player is inside, a respawn is refused
	var alive0 := 0
	for m in get_nodes_in_group("monsters"):
		if (m.kind == "rat" or m.kind == "bat") and m.alive():
			alive0 += 1
	main._fill_camp(8, false)
	main._fill_camp(9, false)
	var alive1 := 0
	for m in get_nodes_in_group("monsters"):
		if (m.kind == "rat" or m.kind == "bat") and m.alive():
			alive1 += 1
	check(alive1 == alive0, "a respawn in sight of the player is refused (%d alive, %d after)" % [alive0, alive1])
	# 5. hand it in
	await put(Vector3(c.x - 8.0, y, c.y), Vector3(c.x, y, c.y))
	await enter("guild")
	var m0: int = p.money
	var pt0: int = int(p.guild.points)
	await hand_in("cave_rats", 80, 30)
	check(int(p.guild.points) == 55, "points after the cave: 55 (%d)" % int(p.guild.points))
	# 6. the scouts
	await board_take("goblin_scouts")
	check(not hud.boardview.ids().has("cave_rats"), "(the cave job is gone from the board)")
	await leave()
	var sc := Vector3(99, 0, 15)
	await put(Vector3(sc.x - 10.0, World.height(sc.x - 10.0, sc.z), sc.z), Vector3(sc.x, World.height(sc.x, sc.z), sc.z))
	await shot("d06_scouts")
	var scouts := 0
	var far := 0.0
	for m in get_nodes_in_group("monsters"):
		if m.kind == "goblin_scout":
			scouts += 1
			far = maxf(far, Vector2(m.global_position.x, m.global_position.z).distance_to(Vector2(sc.x, sc.z)))
	check(scouts == 3 and far < 8.0, "3 goblin scouts at their camp on the east road (%d, within %.1f m of it)" % [scouts, far])
	await kill_kind("goblin_scout", 3, "goblin_scouts", 0)
	check(Quests.ready(p.quests, "goblin_scouts") and prog("goblin_scouts") == [3], "3 scouts killed: ready (%s)" % str(prog("goblin_scouts")))
	# 7. hand in: 100 points, the reveal
	await put(Vector3(c.x - 8.0, y, c.y), Vector3(c.x, y, c.y))
	await enter("guild")
	await hand_in("goblin_scouts", 100, 45)
	check(int(p.guild.points) == 100, "the chapter ends on 100 guild points (%d)" % int(p.guild.points))
	var rtxt := ""
	for l in g.box.find_children("*", "Label", true, false):
		rtxt += (l as Label).text + "\n"
	check(rtxt.contains("crude map") and rtxt.contains("goblin den"), "the receptionist shows the reveal line")
	await shot("d07_reveal")
	await leave()
	# 8. save and reload: the cave stays open (the job is done), and follows the quests it is derived from
	check(SaveGame.save(p), "saved")
	p.quests = Quests.blank()
	p.guild = {}
	p.quest_rev += 1
	await wait(0.5)
	check(not lv.cave_open and lv.cave_gate.visible and not lv.cave_gate_shape.disabled, "a character without the job: shut again (derived from the quests, nothing saved)")
	check(SaveGame.load_into(p), "loaded")
	await wait(0.5)
	check(lv.cave_open and not lv.cave_gate.visible and lv.cave_gate_shape.disabled, "after the reload (cave_rats done): open, no planks, no collider")
	await put(Vector3(c.x - 8.0, y, c.y), Vector3(c.x, y, c.y))
	await hold([KEY_W], 3.0)
	check(p.global_position.x > c.x + 1.0, "...and W walks in again (x %.1f)" % p.global_position.x)
	# taken but not done: open; dropped: shut
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery"]:
		p.quests.done[id] = 1
	p.guild = {"name": "Aria", "rank": "F", "points": 25}
	Quests.accept(p, "cave_rats")
	await wait(0.5)
	check(lv.cave_open, "the job taken (not done): open")
	check(SaveGame.save(p), "saved with the job running")
	p.quests = Quests.blank()
	p.quest_rev += 1
	await wait(0.5)
	check(SaveGame.load_into(p), "loaded")
	await wait(0.5)
	check(Quests.is_active(p.quests, "cave_rats") and lv.cave_open, "after the reload (job running): open")
	# dropped from inside: the gate waits until the player walks out
	await put(Vector3(c.x + 4.0, y, c.y), Vector3(c.x, y, c.y))
	Quests.abandon(p, "cave_rats")
	await wait(1.0)
	check(lv.cave_open and lv.cave_gate_shape.disabled, "dropped while inside: the gate stays open")
	await hold([KEY_W], 7.0)
	check(p.global_position.x < c.x - 1.0, "...and W walks out (x %.1f)" % p.global_position.x)
	await wait(1.0)
	check(not lv.cave_open and lv.cave_gate.visible and not lv.cave_gate_shape.disabled, "once outside it shuts")
	print("chapter 2 test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
