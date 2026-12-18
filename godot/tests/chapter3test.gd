extends SceneTree
# Windowed: the E-rank exam (M4.3b) played with real key presses and mouse clicks, from a save with the scouts done: before they are done the den has no
# monsters and the map no place; with 95 points the board does not list the exam (and a direct accept is refused), with 100 it does; the examiner stands at
# the den's gate only while the exam is taken, the talk key starts her watch, she follows inside and round the den (6 to 9 m away, never in a post, tent or
# the fire, through the gate, stopping at the den area's edge), comments once each, 5 den goblins and the chief are killed with the attack key, the receptionist
# promotes to rank E (card, feed), and the rank stays after a save and a reload.
# Run: godot --path godot -s res://tests/chapter3test.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const World := preload("res://scripts/world.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
var out := "user://chapter3"
var fails := 0
var main: Node
var p
var hud
var g
var I
var ex_node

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

func gh(v: Vector2) -> Vector3:
	return Vector3(v.x, World.height(v.x, v.y), v.y)

func prog(id: String) -> Array:
	return p.quests.active[id].progress if p.quests.active.has(id) else []

func labels_of(n: Node) -> String:
	var t := ""
	for l in n.find_children("*", "Label", true, false):
		t += (l as Label).text + "\n"
	return t

func feed_texts() -> String:
	var t := ""
	for it in hud.feed_items:
		t += ((it[0] as Control).get_child(0) as Label).text + "\n"
	return t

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

func open_board() -> void:
	await put(g.board_spot, g.qb_pos)
	await tap(KEY_E)
	await wait(0.3)

func hold(keys: Array, secs: float) -> void:
	for k in keys:
		key(k, true)
	await wait(secs)
	for k in keys:
		key(k, false)
	await wait(0.2)

# the den's monsters, by kind
func den_mobs(kind := "") -> Array:
	var o := []
	for m in get_nodes_in_group("monsters"):
		if (m.kind == "den_goblin" or m.kind == "goblin_chief") and (kind == "" or m.kind == kind):
			o.append(m)
	return o

func freeze_den(on: bool) -> void:
	for m in den_mobs():
		m.set_physics_process(not on)

func ex_pos() -> Vector2:
	return Vector2(ex_node.ex.global_position.x, ex_node.ex.global_position.z)

func pl_pos() -> Vector2:
	return Vector2(p.global_position.x, p.global_position.z)

# samples the examiner while `secs` pass: how often she stood where nobody should (post, tent, crate, fire), and how high above or below the ground
var bad_spots := 0
var bad_y := 0.0
func sample(secs: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		await wait(0.1)
		if ex_node.ex == null:
			continue
		var e := ex_pos()
		if World.den_blocked(e, 0.0):
			bad_spots += 1
			print("      examiner at a blocked spot (%.1f, %.1f), %.1f m from the den centre" % [e.x, e.y, e.distance_to(World.DEN)])
		bad_y = maxf(bad_y, absf(ex_node.ex.global_position.y - World.height(e.x, e.y)))

# walks with W (the player turned to it every 0.2 s) until within `tol` metres of a point
func walk_to(pt: Vector2, tol: float) -> void:
	var tries := 0
	while pl_pos().distance_to(pt) > tol and tries < 80:
		tries += 1
		var to := pt - pl_pos()
		p.yaw = atan2(-to.x, -to.y)
		await hold([KEY_W], 0.2)

# kills `n` of a kind with the attack key, standing a step from the nearest one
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
		best.set_physics_process(true)
		p.stats.full()
		var to: Vector3 = best.global_position - p.global_position
		to.y = 0
		var dir := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		p.global_position = best.global_position - dir * 1.1 + Vector3.UP * 0.2
		p.velocity = Vector3.ZERO
		p.yaw = atan2(-dir.x, -dir.z)
		await tap(KEY_F)
		await wait(0.25)

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	g = main.guild_node
	I = main.interior_node
	ex_node = main.examiner_node
	hud.playing = true
	hud.hint_t = 0.0
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	for m in get_nodes_in_group("monsters"):
		if m.kind == "skeleton":
			m.set_physics_process(false)
			m.hide()
	var den := World.DEN
	var gd := Vector2(cos(World.DEN_GATE), sin(World.DEN_GATE))
	# 0. before the scouts are done: no den monsters, no place on the map, no examiner
	p.guild = {"name": "Aria", "rank": "F", "points": 55}
	p.quests = Quests.blank()
	for id in ["herbs", "slime_farm", "delivery", "cave_rats"]:
		p.quests.done[id] = 1
	p.quest_rev += 1
	p.stats.level = 9
	p.stats.full()
	await wait(1.0)
	check(den_mobs().is_empty(), "the scouts not done: no den goblins, no chief (%d)" % den_mobs().size())
	check(MapDraw.places(MapDraw.den_known(p)).filter(func(q): return q.id == "den").is_empty() and hud.map_places.filter(func(q): return q.id == "den").is_empty(), "...and no Goblin Den on the map's places")
	check(not MapDraw.labels(MapDraw.den_known(p)).any(func(l): return l[0] == "Goblin Den"), "...nor its label")
	check(ex_node.ex == null, "...and no examiner")
	# 1. the scouts done: the den fills, the map shows it
	p.quests.done["goblin_scouts"] = 1
	p.guild.points = 95
	p.quest_rev += 1
	await put(gh(den + gd * 40.0), gh(den))
	await wait(1.0)
	var near := 0
	var chief := 0
	var far := 0.0
	for m in den_mobs():
		far = maxf(far, Vector2(m.global_position.x, m.global_position.z).distance_to(den))
		near += 1 if m.kind == "den_goblin" else 0
		chief += 1 if m.kind == "goblin_chief" else 0
	check(near == 5 and chief == 1 and far < 9.0, "the scouts done: 5 den goblins and the chief at the den (%d, %d, within %.1f m)" % [near, chief, far])
	check(hud.map_places.any(func(q): return q.id == "den") and MapDraw.places(MapDraw.den_known(p)).any(func(q): return q.id == "den"), "...and the Goblin Den is on the map's places")
	var cm = den_mobs("goblin_chief")[0]
	check(cm.spec.get("big", false) and cm.stats.max_hp() > 3.5 * den_mobs("den_goblin")[0].stats.max_hp(), "the chief is a boss with about 4x a goblin's HP (%d vs %d)" % [int(cm.stats.max_hp()), int(den_mobs("den_goblin")[0].stats.max_hp())])
	var cd := Vector2(cm.home.x, cm.home.z).distance_to(World.DEN_CHIEF)
	check(cd < 1.0, "the chief is placed before the big tent (%.1f m from its spot)" % cd)
	await map_check()
	freeze_den(true)
	# 2. the board: 95 points, not listed; accept refused; 100 points, listed
	await enter("guild")
	await open_board()
	check(hud.boardview.is_open and not hud.boardview.ids().has("exam_e"), "95 points: the board does not list the exam")
	check(Quests.accept(p, "exam_e") == "You need 100 guild points for the exam.", "...and taking it is refused (%s)" % Quests.accept(p, "exam_e"))
	await tap(KEY_ESCAPE)
	p.guild.points = 100
	await open_board()
	check(hud.boardview.ids().has("exam_e"), "100 points: the board lists the exam")
	hud.boardview.select("exam_e")
	await wait(0.2)
	check(labels_of(hud.boardview).contains("Rank-up exam"), "...as a rank-up exam")
	await shot("e01_board")
	await click_in(hud.boardview, "Accept")
	check(Quests.is_active(p.quests, "exam_e"), "the exam taken at the board")
	await tap(KEY_ESCAPE)
	await leave()
	await wait(0.5)
	# 3. the examiner waits at the gate
	check(ex_node.ex != null, "the examiner stands there while the exam is taken")
	var gate_pt := den + gd * World.DEN_R
	check(ex_pos().distance_to(gate_pt) < 8.0 and ex_pos().distance_to(gate_pt) > 1.5, "...at the den's gate (%.1f m from the opening)" % ex_pos().distance_to(gate_pt))
	check(ex_node.ex.get_groups().is_empty() and ex_node.ex.find_children("*", "CollisionObject3D", true, false).is_empty(), "...she has no body and is no monster: nothing can hit or target her")
	# before the talk she does not follow
	await put(gh(den + gd * 14.0 - gd.rotated(1.2) * 0.0), gh(den))
	await wait(2.0)
	check(ex_pos().distance_to(gate_pt) < 8.0, "she waits at the gate until spoken to (%.1f m from it)" % ex_pos().distance_to(gate_pt))
	# 4. walk up to her and talk (E)
	var ep := ex_pos()
	var from := ep + (ep - den).normalized() * 6.0
	await put(gh(from), gh(ep))
	await shot("e02_gate")
	var tries := 0
	while pl_pos().distance_to(ex_pos()) > 2.4 and tries < 40:
		tries += 1
		var to := ex_pos() - pl_pos()
		p.yaw = atan2(-to.x, -to.y)
		await hold([KEY_W], 0.2)
	check(pl_pos().distance_to(ex_pos()) <= 2.8, "W walked up to the examiner (%.1f m)" % pl_pos().distance_to(ex_pos()))
	await wait(0.3)
	await tap(KEY_E)
	await wait(0.4)
	check(prog("exam_e")[0] == 1, "the talk key: 'Talk to the examiner' is done (%s)" % str(prog("exam_e")))
	check(ex_node.ex.say.visible and ex_node.ex.say.text.contains("Show me what you can do"), "...she says the watch has begun (%s)" % ex_node.ex.say.text)
	await shot("e03_talk")
	# 5. she follows: through the gate, in the den, round the tents, out to the edge of the area, back in
	bad_spots = 0
	bad_y = 0.0
	await walk_to(den + gd * (World.DEN_R - 1.0), 1.5)          # in through the gate's opening
	var to_c: Vector3 = gh(den) - p.global_position
	p.yaw = atan2(-to_c.x, -to_c.z)
	key(KEY_W, true)
	await sample(2.5)
	key(KEY_W, false)
	await wait(0.3)
	var dist := pl_pos().distance_to(den)
	check(dist < World.DEN_R - 3.0, "W through the gate: inside the palisade (%.1f m from the centre)" % dist)
	await sample(3.0)
	var d1 := pl_pos().distance_to(ex_pos())
	check(d1 >= 4.5 and d1 <= 10.5, "she followed him in: %.1f m away" % d1)
	check(ex_pos().distance_to(den) < World.DEN_R - 0.5, "...and stands inside the palisade (%.1f m from the centre)" % ex_pos().distance_to(den))
	await shot("e04_inside")
	for spot in [Vector2(-5.0, -5.0), Vector2(-7.0, 4.5), Vector2(3.0, 8.0), Vector2(8.0, -1.5)]:      # round the fire and the tents
		await put(gh(den + spot), gh(den))
		await sample(3.5)
		var dd := pl_pos().distance_to(ex_pos())
		check(dd >= 4.0 and dd <= 10.5 and ex_pos().distance_to(den) < World.DEN_R, "he stands at (%.0f, %.0f): she stays %.1f m away, inside" % [spot.x, spot.y, dd])
	# out through the gate and away: she stops at the edge of the area
	await put(gh(den + gd * 20.0), gh(den + gd * 60.0))
	await sample(3.0)
	var dd2 := pl_pos().distance_to(ex_pos())
	check(dd2 >= 4.0 and dd2 <= 10.5 and ex_pos().distance_to(den) > World.DEN_R, "he stands outside the gate: she follows out, %.1f m away" % dd2)
	await put(gh(den + gd * 60.0), gh(den + gd * 90.0))
	await sample(6.0)
	var ed := ex_pos().distance_to(den)
	check(ed > 24.0 and ed <= World.DEN_R + 17.5, "he went 60 m from the den: she waits at the area's edge (%.1f m from its centre)" % ed)
	await put(gh(den + Vector2(-2.0, 3.0)), gh(den + Vector2(8.0, -4.0)))                # straight back inside: she has to find the gate
	await sample(9.0)
	var dd3 := pl_pos().distance_to(ex_pos())
	check(ex_pos().distance_to(den) < World.DEN_R and dd3 >= 4.0 and dd3 <= 10.5, "back inside: she came through the gate (%.1f m away, %.1f m from the centre)" % [dd3, ex_pos().distance_to(den)])
	check(bad_spots == 0, "she never stood in a post, tent, crate or the fire (%d samples)" % bad_spots)
	check(bad_y < 0.5, "...and stayed on the ground (at most %.2f m off)" % bad_y)
	# 6. the kills: first one, her comment
	for m in den_mobs("den_goblin"):                                # the goblins fight, the chief stays still until he is met
		m.set_physics_process(true)
	await kill_kind("den_goblin", 1, "exam_e", 1)
	await wait(0.8)
	check(ex_node.said.has("kill"), "the first den kill: she comments (%s)" % ex_node.ex.say.text)
	await kill_kind("den_goblin", 5, "exam_e", 1)
	check(prog("exam_e")[1] == 5, "5 den goblins killed with the attack key (%s)" % str(prog("exam_e")))
	# the chief engaged, the player hurt, the chief down
	var chief_m = den_mobs("goblin_chief")[0]
	chief_m.set_physics_process(true)
	await put(gh(Vector2(chief_m.global_position.x, chief_m.global_position.z) + Vector2(5.0, 0.0)), chief_m.global_position)
	chief_m.aggro = true
	chief_m.state = "chase"
	await wait(1.2)
	check(ex_node.said.has("chief") and ex_node.ex.say.text.contains("chief"), "the chief engaged: she comments (%s)" % ex_node.ex.say.text)
	chief_m.set_physics_process(false)
	p.stats.hp = p.stats.max_hp() * 0.2
	await wait(0.8)
	check(ex_node.said.has("hurt"), "the player under 30%% HP: she comments (%s)" % ex_node.ex.say.text)
	await shot("e05_chief")
	chief_m.stats.hp = chief_m.stats.max_hp() * 0.12
	chief_m.set_physics_process(true)
	await kill_kind("goblin_chief", 1, "exam_e", 2)
	await wait(1.0)
	check(Quests.ready(p.quests, "exam_e"), "the chief defeated: the exam is ready (%s)" % str(prog("exam_e")))
	check(ex_node.said.has("down") and ex_node.ex.say.text.contains("That's the exam"), "...she says so (%s)" % ex_node.ex.say.text)
	check(feed_texts().contains("That's the exam"), "...and the feed too")
	# comments are made once each
	var said_n: int = ex_node.said.size()
	await wait(1.0)
	check(ex_node.said.size() == said_n and said_n == 4, "four comments, each once (%d)" % said_n)
	# 7. hand it in: rank E
	await put(gh(den + gd * 20.0), gh(den))
	await enter("guild")
	await put(g.desk_spot, g.receptionist.global_position)
	var pts0: int = int(p.guild.points)
	await tap(KEY_E)
	await wait(0.4)
	var txt := labels_of(g.box)
	check(p.guild.rank == "E" and not Quests.is_active(p.quests, "exam_e") and Quests.times_done(p.quests, "exam_e") == 1, "handed in: rank E (%s)" % str(p.guild.rank))
	check(int(p.guild.points) == pts0 + 20, "+20 guild points (%d)" % int(p.guild.points))
	check(txt.contains("rank E") and txt.contains("Congratulations"), "the receptionist congratulates on rank E")
	check(txt.contains("Rank:  E  Apprentice"), "the card shows 'Rank: E Apprentice'")
	check(feed_texts().contains("Rank up: E"), "the feed says 'Rank up: E'")
	await shot("e06_card")
	await tap(KEY_ESCAPE)
	await leave()
	await wait(1.0)
	check(ex_node.ex == null, "the exam done: the examiner is gone")
	# 8. save and reload: rank E stays
	check(SaveGame.save(p), "saved")
	p.guild = {}
	p.quests = Quests.blank()
	p.quest_rev += 1
	await wait(0.5)
	check(SaveGame.load_into(p), "loaded")
	await wait(0.5)
	check(p.guild.get("rank", "") == "E" and Quests.times_done(p.quests, "exam_e") == 1, "after the reload: rank E (%s)" % str(p.guild.get("rank", "")))
	# an older save (rank F, the scouts done, no exam): the board offers it with 100 points; with rank E it is not offered again
	p.quests.done.erase("exam_e")
	p.guild.rank = "F"
	check(Quests.board(p.quests, "F", 100).has("exam_e"), "an old save (rank F, scouts done, 100 points): the exam is offered")
	# dropped mid-way: the examiner leaves, the den keeps its goblins
	p.guild.points = 100
	Quests.accept(p, "exam_e")
	await wait(0.5)
	check(ex_node.ex != null, "taken again: the examiner is back at the gate")
	Quests.abandon(p, "exam_e")
	await wait(0.5)
	check(ex_node.ex == null, "dropped: she leaves")
	print("chapter 3 test: %d failed" % fails)
	quit(1 if fails > 0 else 0)

# the full map lists the den once it is known (M key), with its label
func map_check() -> void:
	await tap(KEY_M)
	await wait(0.5)
	check(hud.map_open and hud.mapview.places.any(func(q): return q.id == "den"), "the full map (M) shows the Goblin Den place")
	await shot("e00_map")
	await tap(KEY_M)
	await wait(0.3)
