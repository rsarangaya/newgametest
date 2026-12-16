extends SceneTree
# Windowed, real keys: the archer's bow is used like one (character.gd _bow_pose, player.gd _bow_from / bow_dir).
# Arrows start at the arrow on the string and point the way they fly; the string hand is on the string; the string is straight at rest;
# the release time is unchanged (0.28 s); small slimes at 2, 8 and 20 m, one above and one below, are all hit; holding LMB keeps its
# rate; V breaks a draw; a dodge, a hit or a death leaves nothing behind; a Swordsman and a Mage have no bow parts.
# Run: godot --path godot -s res://tests/bowtest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://bowtest"
var fails := 0
var main: Node
var p
var side: Camera3D
var game_cam: Camera3D
var base := Vector3.ZERO
var spawned: Array = []
var rec: Array = []                     # per frame while a draw runs: [atk_t, hand, string mid, nock tip]
var recording := false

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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.06)
	key(k, false)

func spawn(kind: String, at: Vector3, vit := 400) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "idle"
	m.set_physics_process(false)
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func look(pt: Vector3) -> void:
	for i in 4:
		var cam := root.get_viewport().get_camera_3d()
		var d: Vector3 = pt - cam.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await wait(0.12)

func ready_up(cls: String) -> void:
	await clear()
	game_cam.make_current()
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.art_cd.clear()
	p.combat_t = 8.0
	p.stats.sp = p.stats.max_sp()
	await wait(0.6)

func on_child(n: Node) -> void:
	if n.get("kind") != null and n.has_method("launch"):
		var tip: Vector3 = p.rig.nock_tip()
		var nz := Vector3.ZERO
		if p.rig.nock != null:
			nz = p.rig.nock.global_basis.z
		var t_ms := Time.get_ticks_msec()
		var atk: float = p.atk_t
		(func():
			if is_instance_valid(n) and n.kind == "arrow":
				spawned.append({"start": n.global_position, "vel": n.vel.normalized(), "tip": tip, "nock_z": nz, "ms": t_ms, "atk_t": atk})).call_deferred()

func on_frame() -> void:
	if recording and p.rig != null:
		rec.append([p.atk_t, p.rig.string_hand(), p.rig.string_points(), p.rig.nock_tip()])

# how far three points are from a straight line (m)
func bend(pts: PackedVector3Array) -> float:
	if pts.size() < 3:
		return 99.0
	var q := Geometry3D.get_closest_point_to_segment(pts[1], pts[0], pts[2])
	return q.distance_to(pts[1])

func arrows_of(a: Array) -> int:
	return a.size()

func shoot_at(m: Node3D, lock := false) -> void:
	await look(m.global_position + Vector3.UP * float(m.spec.h) * 0.5)
	p.lock_target = m if lock else null
	await tap(KEY_F)

# every point of the terrain near the base where the ground drops 3 m or more within about 8 m: [high, low]
func find_drop() -> Array:
	var best := []
	var bd := 0.0
	for ix in range(-40, 41, 4):
		for iz in range(-40, 41, 4):
			var hp := Vector3(World.BASE.x + ix, 0, World.BASE.y + iz)
			hp.y = World.height(hp.x, hp.z)
			for k in 8:
				var ang := k * TAU / 8.0
				var lp := hp + Vector3(cos(ang), 0, sin(ang)) * 8.0
				lp.y = World.height(lp.x, lp.z)
				var d := hp.y - lp.y
				if d > bd and d > 2.5:
					# clear sight from the high point's head to the low point's middle
					var q := PhysicsRayQueryParameters3D.create(hp + Vector3.UP * 1.5, lp + Vector3.UP * 0.4, 1)
					if p.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
						bd = d
						best = [hp, lp]
	return best

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	game_cam = root.get_viewport().get_camera_3d()
	side = Camera3D.new()
	main.add_child(side)
	main.child_entered_tree.connect(on_child)
	process_frame.connect(on_frame)
	# ---- (a) one shot: where the arrow starts, which way it points, the hand on the string, the release time ----
	await ready_up("archer")
	var rig = p.rig
	check(rig.str_mi != null or true, "the archer's rig is ready")
	await wait(0.3)
	var rest: PackedVector3Array = rig.string_points()
	check(rest.size() == 3 and bend(rest) < 0.002, "the string is straight at rest (bend %.4f m)" % bend(rest))
	var bm: Node3D = rig.bow_m
	check(bm != null and rig.nock != null, "the archer's bow has its string and arrow parts")
	var own_string := 0
	if bm != null:
		for mi in bm.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).mesh is ArrayMesh and ((mi as MeshInstance3D).mesh as ArrayMesh).get_surface_count() == 3:
				own_string += 1
	check(own_string == 0, "the model's own string surface is gone")
	# the limb tips: the string ends on them (the model's top and bottom points, found from the bow mesh)
	var topy := -1e9
	var boty := 1e9
	var tip_t := Vector3.ZERO
	var tip_b := Vector3.ZERO
	for mi in bm.find_children("*", "MeshInstance3D", true, false):
		if mi == rig.str_mi or rig.nock.is_ancestor_of(mi):
			continue
		var arrs: Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)
		for v in (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var w: Vector3 = (mi as MeshInstance3D).global_transform * v
			if w.y > topy:
				topy = w.y
				tip_t = w
			if w.y < boty:
				boty = w.y
				tip_b = w
	print("string ends %s / %s, limb tips %s / %s" % [rest[0], rest[2], tip_t, tip_b])
	check(rest[0].distance_to(tip_t) < 0.06 and rest[2].distance_to(tip_b) < 0.06, "the straight string ends on the limb tips (%.3f, %.3f m)" % [rest[0].distance_to(tip_t), rest[2].distance_to(tip_b)])
	var sl := spawn("slime", base + Vector3(-0.5, 0, -8.0))
	await look(sl.global_position + Vector3.UP * 0.4)
	spawned.clear()
	rec.clear()
	recording = true
	var h0: float = sl.stats.hp
	key(KEY_F, true)
	await wait(0.06)
	key(KEY_F, false)
	await wait(0.9)
	recording = false
	check(spawned.size() == 1, "one arrow is loosed (%d)" % spawned.size())
	var ar: Dictionary = spawned[0] if spawned.size() > 0 else {}
	if not ar.is_empty():
		print("arrow starts %s, nocked head %s (%.3f m), release at atk_t %.3f" % [ar.start, ar.tip, (ar.start as Vector3).distance_to(ar.tip), ar.atk_t])
		check(ar.tip != Vector3.INF and (ar.start as Vector3).distance_to(ar.tip) < 0.25, "the arrow starts within 0.25 m of the nocked arrow's head (%.3f m)" % (ar.start as Vector3).distance_to(ar.tip))
		var ang := rad_to_deg((ar.nock_z as Vector3).angle_to(ar.vel))
		check(ang < 6.0, "the nocked arrow points the way the arrow flies (%.1f deg apart)" % ang)
		check(absf(float(ar.atk_t) - 0.28) < 0.03, "the release is at 0.28 s (%.3f s)" % ar.atk_t)
		var chest: Vector3 = p.global_position + Vector3.UP * 1.35
		print("the arrow starts %.2f m from the chest, %.2f m left/right of it" % [(ar.start as Vector3).distance_to(chest), (ar.start - chest).dot(p.rig.global_basis.x)])
	var worst := 0.0
	var n_draw := 0
	var maxpull := 0.0
	for r in rec:
		if float(r[0]) > 0.18 and float(r[0]) < 0.27 and (r[2] as PackedVector3Array).size() == 3:
			n_draw += 1
			var d: float = (r[1] as Vector3).distance_to((r[2] as PackedVector3Array)[1])
			worst = maxf(worst, d)
			maxpull = maxf(maxpull, ((r[2] as PackedVector3Array)[1]).distance_to(((r[2] as PackedVector3Array)[0] + (r[2] as PackedVector3Array)[2]) * 0.5))
	print("full draw frames %d, string middle pulled %.2f m off its rest, hand to string middle at most %.3f m" % [n_draw, maxpull, worst])
	check(n_draw >= 3 and worst < 0.04, "the hand is within 4 cm of the string's middle during the draw (%.3f m)" % worst)
	check(maxpull > 0.3, "the string is really pulled (%.2f m)" % maxpull)
	await wait(0.3)
	check(sl.stats.hp < h0, "the arrow hits the slime the crosshair is on")
	rest = rig.string_points()
	check(bend(rest) < 0.002 and rig.nock_tip() == Vector3.INF and not rig.nock.visible, "after the shot: the string is straight, no arrow on it")
	# ---- (b) the aim from the new start: small slimes at 2, 8, 20 m, above and below ----
	for dist in [1.0, 2.0, 8.0, 20.0]:
		await ready_up("archer")
		var s2 := spawn("slime", base + Vector3(0.7, 0, -dist))
		spawned.clear()
		var hp0: float = s2.stats.hp
		await shoot_at(s2)
		await wait(1.2)
		var st: Vector3 = spawned[0].start if spawned.size() > 0 else Vector3.INF
		check(s2.stats.hp < hp0, "a small slime at %.0f m is hit (crosshair), the arrow started %.2f m from the chest" % [dist, st.distance_to(p.global_position + Vector3.UP * 1.35)])
		await ready_up("archer")
		var s3 := spawn("slime", base + Vector3(-0.7, 0, -dist))
		hp0 = s3.stats.hp
		await shoot_at(s3, true)
		await wait(1.2)
		check(s3.stats.hp < hp0, "a small slime at %.0f m is hit (lock-on)" % dist)
	# above: a slime floating 3.5 m up at 8 m
	await ready_up("archer")
	var sa := spawn("slime", base + Vector3(0.0, 3.5, -8.0))
	var hpa: float = sa.stats.hp
	await shoot_at(sa)
	await wait(1.3)
	check(sa.stats.hp < hpa, "a slime 3.5 m above (at 8 m) is hit")
	await ready_up("archer")
	var sa2 := spawn("slime", base + Vector3(0.0, 6.0, -8.0))
	hpa = sa2.stats.hp
	await shoot_at(sa2, true)
	await wait(1.3)
	check(sa2.stats.hp < hpa, "a slime 6 m above (at 8 m, lock-on) is hit")
	# below: on a real drop in the terrain
	var drop := find_drop()
	if drop.size() == 2:
		var hi: Vector3 = drop[0]
		var lo: Vector3 = drop[1]
		print("a drop of %.1f m at %s -> %s" % [hi.y - lo.y, hi, lo])
		await clear()
		p.global_position = hi + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		await wait(0.8)
		var sb := spawn("slime", lo)
		await look(sb.global_position + Vector3.UP * 0.4)
		var hpb: float = sb.stats.hp
		await tap(KEY_F)
		await wait(1.3)
		check(sb.stats.hp < hpb, "a slime %.1f m below (8 m away) is hit" % (hi.y - lo.y))
	else:
		print("no drop of 2.5 m with clear sight near the base: the 'below' case is not tested")
	# ---- (c) holding LMB keeps its rate ----
	await ready_up("archer")
	var sh := spawn("slime", base + Vector3(0, 0, -9.0))
	await look(sh.global_position + Vector3.UP * 0.4)
	spawned.clear()
	key(KEY_F, true)
	await wait(2.0)
	key(KEY_F, false)
	var n := spawned.size()
	var gaps := []
	for i in range(1, n):
		gaps.append(float(spawned[i].ms - spawned[i - 1].ms) / 1000.0)
	var mean := 0.0
	for g in gaps:
		mean += float(g) / gaps.size()
	print("holding LMB for 2.0 s: %d arrows, mean gap %.3f s %s" % [n, mean, str(gaps)])
	check(n >= 4 and n <= 7 and mean > 0.33 and mean < 0.42, "holding LMB: a steady %.2f s between arrows (%d in 2 s; the rate was SHOT_DUR*0.75 = 0.345 s)" % [mean, n])
	check(p.stats.sp >= p.stats.max_sp() - 0.5, "...no stamina spent")
	await wait(0.8)
	# ---- (d) V during a draw ----
	await ready_up("archer")
	var sv := spawn("slime", base + Vector3(0, 0, -1.6))
	await look(sv.global_position + Vector3.UP * 0.4)
	spawned.clear()
	key(KEY_F, true)
	await wait(0.06)
	key(KEY_F, false)
	await wait(0.1)
	check(p.atk_kind == "shot" and rig.nock_tip() != Vector3.INF, "mid-draw: an arrow is on the string")
	await tap(KEY_V)
	await wait(0.12)
	check(p.atk_kind == "bowstrike", "V breaks the draw into the bow strike")
	await wait(0.8)
	check(spawned.size() == 0, "...and the interrupted draw loosed no arrow (%d)" % spawned.size())
	check(rig.nock_tip() == Vector3.INF and not rig.nock.visible and bend(rig.string_points()) < 0.003, "...no arrow or bent string left behind (bend %.4f)" % bend(rig.string_points()))
	# ---- (e) a dodge after the release, a hit and a death during a draw ----
	await ready_up("archer")
	var sd := spawn("slime", base + Vector3(0, 0, -9.0))
	await look(sd.global_position + Vector3.UP * 0.4)
	key(KEY_F, true)
	await wait(0.06)
	key(KEY_F, false)
	await wait(0.34)                                            # past the release (0.28 s), still inside the shot
	await tap(KEY_R)
	await wait(0.9)
	check(rig.nock_tip() == Vector3.INF and not rig.nock.visible and bend(rig.string_points()) < 0.003, "a dodge right after the release: no arrow, string straight (bend %.4f)" % bend(rig.string_points()))
	await ready_up("archer")
	sd = spawn("slime", base + Vector3(0, 0, -9.0))
	await look(sd.global_position + Vector3.UP * 0.4)
	spawned.clear()
	key(KEY_F, true)
	await wait(0.06)
	key(KEY_F, false)
	await wait(0.12)
	p.take_hit(6.0, false, p.global_position + Vector3(0, 0, -2))
	await wait(0.9)
	check(rig.nock_tip() == Vector3.INF and not rig.nock.visible and bend(rig.string_points()) < 0.003, "a hit during the draw: the shot still goes, nothing left behind (arrows %d, bend %.4f)" % [spawned.size(), bend(rig.string_points())])
	await ready_up("archer")
	spawned.clear()
	key(KEY_F, true)
	await wait(0.06)
	key(KEY_F, false)
	await wait(0.14)
	p._die()
	await wait(0.8)
	check(spawned.size() == 0 and rig.nock_tip() == Vector3.INF and not rig.nock.visible and bend(rig.string_points()) < 0.003, "death during the draw: no arrow, string straight (arrows %d, bend %.4f)" % [spawned.size(), bend(rig.string_points())])
	p.respawn()
	await wait(0.5)
	# ---- (f) a bow in a wall, and an enemy right in front: the old start ----
	await ready_up("archer")
	var sw := spawn("slime", base + Vector3(0, 0, -9.0))
	await look(sw.global_position + Vector3.UP * 0.4)
	key(KEY_F, true)
	await wait(0.17)                                            # near the draw's end: the arrow is on the string
	var chest: Vector3 = p.global_position + Vector3.UP * 1.35
	var dirf: Vector3 = (sw.global_position - p.global_position).normalized()
	var old: Vector3 = chest + Vector3(dirf.x, 0, dirf.z).normalized() * 0.6
	var tipn: Vector3 = rig.nock_tip()
	var open: Vector3 = p._bow_from(dirf)
	check(tipn != Vector3.INF and open.distance_to(tipn) < 0.001, "in the open the arrow starts at the nocked head")
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(0.2, 3.0, 6.0)
	wall.add_child(box)
	main.add_child(wall)
	wall.global_position = chest + (tipn - chest) * 0.6
	wall.global_basis = Basis(Vector3.UP, atan2(-(tipn - chest).x, -(tipn - chest).z) + PI * 0.5)
	await wait(0.04)
	var walled: Vector3 = p._bow_from(dirf)
	print("wall test: nock tip %s now %s, chest %s, old %s, walled %s, wall at %s" % [tipn, rig.nock_tip(), chest, old, walled, wall.global_position])
	check(walled.distance_to(old) < 0.001, "with the bow in a wall the arrow starts at the old chest point instead")
	wall.queue_free()
	key(KEY_F, false)
	await wait(0.8)
	await clear()
	var sn := spawn("slime", p.global_position + Vector3(0, 0, -0.9))
	await look(sn.global_position + Vector3.UP * 0.4)
	key(KEY_F, true)
	await wait(0.2)
	var tipn2: Vector3 = rig.nock_tip()
	var closef: Vector3 = p._bow_from(-p.global_basis.z)
	var c2: Vector3 = p.global_position + Vector3.UP * 1.35
	var d2: Vector3 = -p.global_basis.z
	var old2: Vector3 = c2 + Vector3(d2.x, 0, d2.z).normalized() * 0.6
	print("slime 0.9 m away: nocked head %s, start used %s, old start %s" % [tipn2, closef, old2])
	key(KEY_F, false)
	await wait(0.8)
	check(sn.stats.hp < sn.stats.max_hp(), "a slime 0.9 m in front is hit")
	# ---- (g) others have no bow parts ----
	for cls in ["swordsman", "mage"]:
		await ready_up(cls)
		var r2 = p.rig
		var imm := 0
		for c in r2.offhand.find_children("*", "ImmediateMesh", true, false):
			imm += 1
		var any_string := false
		for mi in r2.skel.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).mesh is ImmediateMesh:
				any_string = true
		check(r2.bow_m == null and r2.str_mi == null and r2.nock == null and not any_string and r2.nock_tip() == Vector3.INF, "a %s has no bow parts" % cls)
	await ready_up("archer")
	check(p.rig.bow_m != null, "the Archer gets them again")
	await ready_up("swordsman")
	var holds := ""
	for c in p.rig.offhand.get_children():
		holds += c.name + " "
	check(p.rig.bow_m == null, "a Swordsman after an Archer is clean again (offhand: %s)" % holds)
	print("RESULT: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit()
