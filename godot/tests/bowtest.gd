extends "res://tests/archbase.gd"
# Needs a window
# Real keys: the archer's bow is used like one (player.gd _tick_draw / _loose, character.gd _bow_pose). Hold to draw, release to loose:
# holding looses nothing, the release looses on that frame, a tap is weaker and falls short, a full draw is fast and reaches far; the
# string stays pulled with the hand on it; V, a dodge, a hit and death mid-draw loose nothing and leave nothing on the string; the
# 2/8/20 m, above and below shots hit; a Swordsman and a Mage have no bow parts.
# Run: bash tools/test.sh bow
var rec: Array = []                     # per frame while a draw runs: [atk_t, hand, string mid, string]
var recording := false
var release_frame := -1                 # the physics frame the attack key was first seen up
var spawn_frames: Array = []

# how far three points are from a straight line (m)
func bend(pts: PackedVector3Array) -> float:
	if pts.size() < 3:
		return 99.0
	var q := Geometry3D.get_closest_point_to_segment(pts[1], pts[0], pts[2])
	return q.distance_to(pts[1])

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

# a point `d` m away with clear sight from the chest and no ground in the way of the line
func open_spot(d: float) -> Vector3:
	var chest := base + Vector3.UP * 1.35
	for k in 32:
		var at := base + Vector3(sin(k * TAU / 32.0), 0, -cos(k * TAU / 32.0)) * d
		at.y = World.height(at.x, at.z)
		if absf(at.y - base.y) > 1.0:
			continue
		var clear: bool = p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(chest, at + Vector3.UP * 0.4, 1)).is_empty()
		for i in range(2, 20):
			var q := chest.lerp(at + Vector3.UP * 0.4, i / 20.0)
			clear = clear and World.height(q.x, q.z) < q.y - 0.3
		if clear:
			return at
	print("no open spot at %.0f m" % d)
	return ahead(d)

# hold the attack key, wait for `secs` of draw, release; the arrow it loosed ({} if none)
func shot(secs := 0.85) -> Dictionary:
	arrows.clear()
	key(KEY_F, true)
	await until(func() -> bool: return p.atk_kind == "shot" and p.atk_t >= secs, 3.0)
	key(KEY_F, false)
	await until(func() -> bool: return arrows.size() > 0, 1.0)
	await until(func() -> bool: return p.atk_t < 0.0, 2.0)
	return arrows[0] if arrows.size() > 0 else {}

# a short press
func flick() -> Dictionary:
	arrows.clear()
	await tap(KEY_F, 2)
	await until(func() -> bool: return arrows.size() > 0, 1.0)
	await until(func() -> bool: return p.atk_t < 0.0, 2.0)
	return arrows[0] if arrows.size() > 0 else {}

func arche(cls: String) -> void:
	await ready_up(cls)
	await game_wait(0.5)

func slime(at: Vector3, hp := 1.0e6) -> Node3D:
	var m := dummy("slime", at, hp)
	return m

# straight at rest and nothing on it
func clean(rig) -> bool:
	return rig.nock_tip() == Vector3.INF and not rig.nock.visible and bend(rig.string_points()) < 0.003

func _run() -> void:
	await boot()
	physics_frame.connect(func():
		if release_frame < 0 and not Input.is_action_pressed("attack") and recording:
			release_frame = Engine.get_physics_frames()
		if recording and p.rig != null:
			rec.append([p.atk_t, p.rig.string_hand(), p.rig.string_points(), p.atk_kind]))
	main.child_entered_tree.connect(func(n: Node):
		if n.get("kind") != null and n.has_method("launch"):
			spawn_frames.append(Engine.get_physics_frames()))
	# ---- (a) the draw: nothing leaves while held, the release looses one, the string and hand stay together ----
	await arche("archer")
	var rig = p.rig
	var rest: PackedVector3Array = rig.string_points()
	check(rest.size() == 3 and bend(rest) < 0.002, "the string is straight at rest (bend %.4f m)" % bend(rest))
	var bm: Node3D = rig.bow_m
	check(bm != null and rig.nock != null, "the archer's bow has its string and arrow parts")
	var sl := slime(ahead(8.0))
	await aim_at(sl.global_position + Vector3.UP * 0.4)
	arrows.clear()
	rec.clear()
	spawn_frames.clear()
	release_frame = -1
	recording = false
	key(KEY_F, true)
	await frames(3)
	var t0 := clock
	recording = true
	release_frame = -1
	await game_wait(2.0)
	check(arrows.is_empty() and p.atk_kind == "shot" and p.atk_t >= 1.9, "holding LMB for 2 s looses no arrow (%d, drawn %.2f s)" % [arrows.size(), p.atk_t])
	var worst := 0.0
	var minpull := 99.0
	var n_draw := 0
	for r in rec:
		if float(r[0]) > 0.3 and str(r[3]) == "shot" and (r[2] as PackedVector3Array).size() == 3:
			n_draw += 1
			var pts: PackedVector3Array = r[2]
			worst = maxf(worst, (r[1] as Vector3).distance_to(pts[1]))
			minpull = minf(minpull, pts[1].distance_to((pts[0] + pts[2]) * 0.5))
	check(n_draw > 60 and worst < 0.04, "the hand is on the string for the whole hold (%.3f m, %d frames)" % [worst, n_draw])
	check(minpull > 0.15, "the string stays pulled for the whole hold (%.2f m at least)" % minpull)
	var tip: Vector3 = rig.nock_tip()
	var nz: Vector3 = rig.nock.global_basis.z
	check(tip != Vector3.INF, "an arrow is on the string")
	key(KEY_F, false)
	await until(func() -> bool: return arrows.size() > 0, 1.0)
	recording = false
	check(arrows.size() == 1, "the release looses exactly one arrow (%d)" % arrows.size())
	check(spawn_frames.size() == 1 and release_frame >= 0 and spawn_frames[0] - release_frame <= 1, "the arrow leaves on the release frame (frame %d, release %d)" % [spawn_frames[0] if spawn_frames.size() > 0 else -1, release_frame])
	var an: Node3D = arrows[0].node if arrows.size() > 0 else null
	if an != null and is_instance_valid(an):
		var ang := rad_to_deg(nz.angle_to(an.vel.normalized()))
		check(ang < 6.0, "the nocked arrow points the way the arrow flies (%.1f deg apart)" % ang)
		check(an._from.distance_to(tip) < 0.25, "the arrow starts at the nocked arrow's head (%.3f m)" % an._from.distance_to(tip))
	await game_wait(1.0)
	check(bend(rig.string_points()) < 0.002 and clean(rig), "after the shot: the string is straight, no arrow on it")
	check(sl.got.size() == 1, "the arrow hits the slime the crosshair is on")
	check(p.stats.sp >= p.stats.max_sp() - 0.5, "drawing costs no stamina")
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.9)
	key(KEY_F, false)
	await game_wait(0.8)
	check(arrows.size() == 1 and p.atk_t < 0.0, "one press, one arrow: no auto-repeat (%d)" % arrows.size())
	# ---- tap against full draw ----
	await arche("archer")
	var near := slime(ahead(6.0))
	await aim_at(near.global_position + Vector3.UP * 0.4)
	var tap_d := []
	var full_d := []
	var tap_a := {}
	var full_a := {}
	for i in 14:
		p.stats.full()
		near.got.clear()
		var full := i % 2 == 0
		var a: Dictionary
		if full:
			a = await shot()
		else:
			a = await flick()
		await until(func() -> bool: return near.got.size() > 0, 1.0)
		if near.got.size() > 0 and not near.got[0][1]:
			(full_d if full else tap_d).append(float(near.got[0][0]))
		if full:
			full_a = a
		else:
			tap_a = a
	var mean := func(a: Array) -> float:
		var s := 0.0
		for v in a:
			s += v
		return s / maxi(a.size(), 1)
	var ratio: float = mean.call(tap_d) / maxf(mean.call(full_d), 1.0)
	check(tap_d.size() >= 3 and full_d.size() >= 3 and ratio >= 0.2 and ratio <= 0.35, "a tap does %.2f of a full draw's damage (0.2-0.35; %d / %d blows)" % [ratio, tap_d.size(), full_d.size()])
	check(full_a.speed > tap_a.speed and tap_a.speed < 30.0 and full_a.speed >= 50.0, "a full draw's arrow is faster (%.0f vs %.0f m/s)" % [full_a.speed, tap_a.speed])
	check(full_a.crit_bonus > 0.0 and tap_a.crit_bonus == 0.0, "a full draw crits a little more")
	await arche("archer")
	var far := slime(open_spot(30.0))
	await aim_at(far.global_position + Vector3.UP * 0.4)
	far.got.clear()
	await flick()
	await game_wait(1.5)
	check(far.got.is_empty(), "a tap falls short of a slime at 30 m")
	await shot()
	await until(func() -> bool: return far.got.size() > 0, 2.0)
	check(far.got.size() == 1, "a full draw reaches it")
	# ---- (b) aim: small slimes at 2, 8 and 20 m with full draws ----
	for dist in [1.0, 2.0, 8.0, 20.0]:
		for lock in [false, true]:
			await arche("archer")
			var s2 := slime(ahead(dist) + Vector3(0.7 if not lock else -0.7, 0, 0))
			await aim_at(s2.global_position + Vector3.UP * 0.4)
			p.lock_target = s2 if lock else null
			await shot()
			await until(func() -> bool: return s2.got.size() > 0, 2.0)
			check(s2.got.size() == 1, "a small slime at %.0f m is hit (%s)" % [dist, "lock-on" if lock else "crosshair"])
	for up in [[3.5, false], [6.0, true]]:
		await arche("archer")
		var sa := slime(base + Vector3(0, up[0], -8.0))
		await aim_at(sa.global_position + Vector3.UP * 0.4)
		p.lock_target = sa if up[1] else null
		await shot()
		await until(func() -> bool: return sa.got.size() > 0, 2.0)
		check(sa.got.size() == 1, "a slime %.1f m above (at 8 m) is hit" % up[0])
	var drop := find_drop()
	if drop.size() == 2:
		var hi: Vector3 = drop[0]
		var lo: Vector3 = drop[1]
		await arche("archer")
		p.global_position = hi + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		await game_wait(0.8)
		var sb := slime(lo)
		await aim_at(sb.global_position + Vector3.UP * 0.4)
		await shot()
		await until(func() -> bool: return sb.got.size() > 0, 2.0)
		check(sb.got.size() == 1, "a slime %.1f m below (8 m away) is hit" % (hi.y - lo.y))
	else:
		print("no drop of 2.5 m with clear sight near the base: the 'below' case is not tested")
	# ---- (c) a draw is dropped: V, a dodge, a hit, death ----
	await arche("archer")
	var sv := slime(ahead(1.6))
	await aim_at(sv.global_position + Vector3.UP * 0.4)
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.3)
	check(p.atk_kind == "shot" and rig.nock_tip() != Vector3.INF, "mid-draw: an arrow is on the string")
	await tap(KEY_V)
	await frames(8)
	check(p.atk_kind == "bowstrike", "V breaks the draw into the bow strike")
	key(KEY_F, false)
	await game_wait(0.8)
	check(arrows.is_empty() and clean(rig), "...and the interrupted draw loosed no arrow, the string straight (%d, bend %.4f)" % [arrows.size(), bend(rig.string_points())])
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.4)
	var sp0: float = p.stats.sp
	await tap(KEY_R)
	await frames(3)
	check(p.roll_t > 0.0 and p.stats.sp < sp0 - 10.0, "a dodge goes through mid-draw")
	key(KEY_F, false)
	await game_wait(1.0)
	check(arrows.is_empty() and clean(rig), "a dodge mid-draw: no arrow, string straight (bend %.4f)" % bend(rig.string_points()))
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.4)
	p.poise_t = 0.0
	p.take_hit(6.0, false, p.global_position + Vector3(0, 0, -2))
	await frames(2)
	key(KEY_F, false)
	await game_wait(0.8)
	check(arrows.is_empty() and clean(rig), "a hit mid-draw: no arrow, string straight (%d, bend %.4f)" % [arrows.size(), bend(rig.string_points())])
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.4)
	p._die()
	await game_wait(0.4)
	key(KEY_F, false)
	await game_wait(0.6)
	check(arrows.is_empty() and clean(rig), "death mid-draw: no arrow, string straight (%d, bend %.4f)" % [arrows.size(), bend(rig.string_points())])
	p.respawn()
	await game_wait(0.5)
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.4)
	p.ui_lock = true
	await game_wait(0.3)
	key(KEY_F, false)
	await game_wait(0.3)
	p.ui_lock = false
	check(arrows.is_empty() and p.atk_t < 0.0 and clean(rig), "a window opening mid-draw drops it")
	await arche("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.4)
	p.stats.set_class("swordsman")
	p.equip_class()
	await game_wait(0.4)
	key(KEY_F, false)
	await game_wait(0.4)
	check(arrows.is_empty(), "a class change mid-draw drops it")
	await arche("archer")
	arrows.clear()
	load("res://scripts/pointer.gd").set_mode(Input.MOUSE_MODE_CAPTURED)
	await frames(10)
	key(KEY_F, true)
	await game_wait(0.3)
	check(p.atk_kind == "shot", "drawing with the mouse captured")
	load("res://scripts/pointer.gd").set_mode(Input.MOUSE_MODE_VISIBLE)     # the browser took the pointer: the pause menu opens
	await frames(10)
	check(paused and p.atk_t < 0.0 and arrows.is_empty(), "losing pointer lock drops it (the game pauses)")
	key(KEY_F, false)
	await frames(10)
	main._set_menu("")
	await game_wait(0.4)
	check(not paused and arrows.is_empty() and p.atk_t < 0.0, "...and nothing looses when the game goes on")
	# ---- (d) a bow in a wall, and an enemy right in front: the old start ----
	await arche("archer")
	var sw := slime(ahead(9.0))
	await aim_at(sw.global_position + Vector3.UP * 0.4)
	key(KEY_F, true)
	await game_wait(0.8)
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
	await frames(3)
	var walled: Vector3 = p._bow_from(dirf)
	chest = p.global_position + Vector3.UP * 1.35                # (the wall may nudge the body)
	old = chest + Vector3(dirf.x, 0, dirf.z).normalized() * 0.6
	check(walled.distance_to(old) < 0.001, "with the bow in a wall the arrow starts at the old chest point instead")
	wall.queue_free()
	key(KEY_F, false)
	await game_wait(0.8)
	await arche("archer")
	var sn := slime(p.global_position + Vector3(0, 0, -0.9))
	await aim_at(sn.global_position + Vector3.UP * 0.4)
	await shot()
	await game_wait(0.5)
	check(sn.got.size() >= 1, "a slime 0.9 m in front is hit (%d)" % sn.got.size())
	# ---- (g) others have no bow parts ----
	for cls in ["swordsman", "mage"]:
		await arche(cls)
		var r2 = p.rig
		var imm := 0
		for c in r2.offhand.find_children("*", "ImmediateMesh", true, false):
			imm += 1
		var any_string := false
		for mi in r2.skel.find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).mesh is ImmediateMesh:
				any_string = true
		check(not is_instance_valid(r2.bow_m) and not is_instance_valid(r2.str_mi) and not is_instance_valid(r2.nock) and not any_string and r2.nock_tip() == Vector3.INF, "a %s has no bow parts" % cls)
	await arche("archer")
	check(p.rig.bow_m != null, "the Archer gets them again")
	await arche("swordsman")
	var holds := ""
	for c in p.rig.offhand.get_children():
		holds += c.name + " "
	check(not is_instance_valid(p.rig.bow_m), "a Swordsman after an Archer is clean again (offhand: %s)" % holds)
	done()
