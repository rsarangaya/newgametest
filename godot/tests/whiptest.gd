extends SceneTree
# Windowed: the whip (player.gd _whip_strike, lash.gd, character.gd) and the bridge road (outskirts.gd _bridge). The chain of three, reach
# near and far, the moment of the hit, the arc and the line, the pull and the stagger, damage against the dagger, the partner's target,
# sheathing, swapping weapons, an old save with tamer_whip, the lash (never longer than its length, never under the ground, never NaN),
# the new whips and where they drop; and the bridge: the deck at least 3 cm over the ground all along it, walked over both ways.
# Run: godot --path godot --quit-after 12000 -s res://tests/whiptest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const Gear := preload("res://scripts/gear.gd")
const Lash := preload("res://scripts/lash.gd")
const Loot := preload("res://scripts/loot.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const P := preload("res://scripts/player.gd")
var fails := 0
var main: Node
var p
var base := Vector3(0.0, World.height(0.0, 64.0) + 0.3, 64.0)           # the road outside the south gate: open and flat

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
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

func frames(n: int) -> void:
	for i in n:
		await process_frame

func spawn(kind: String, at: Vector3, still := true, vit := 400) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 5 + kind.length())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	if still:
		m.set_physics_process(false)
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	for m in get_nodes_in_group("allies"):
		m.queue_free()
	p.partner = null
	p.partner_data = {}
	await wait(0.3)

func home() -> void:
	p.global_position = base
	p.prev_pos = base
	p.cur_pos = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.1
	p.atk_t = -1.0
	p.combo_t = 0.0
	p.lock_target = null
	p.stats.full()

# the aim is straight ahead (-Z): a monster `d` m away at `deg` degrees to the left, hit by lash k (a direct _whip_strike)
func lashed(kind: String, d: float, deg: float, k: int, lat := 0.0) -> bool:
	var a := deg_to_rad(deg)
	var at: Vector3 = p.global_position + Vector3(-sin(a) * d - lat, 0.0, -cos(a) * d)
	at.y = World.height(at.x, at.z)
	var m := spawn(kind, at)
	await frames(2)
	var hp0: float = m.stats.hp
	p.atk_target = null
	p.aim_hold = 0.0
	p.yaw = 0.0
	p.whip_k = k
	p.atk_kind = "finisher" if k == 2 else "light"
	p.atk_mult = 1.0
	p.atk_push = 0.0 if k == 2 else 1.0
	p.atk_lift = 0.0
	p._whip_strike()
	var hit: bool = m.stats.hp < hp0
	m.queue_free()
	await frames(2)
	return hit

# the attack key tapped every 0.12 s (mashing: a held key charges the spin instead)
var tap_t := 0.0
func tap(dt: float) -> void:
	tap_t += dt
	if tap_t > 0.12:
		tap_t = 0.0
		Input.action_press("attack")
	elif tap_t > 0.04:
		Input.action_release("attack")

# the tip of the lash (without the cracker) against the aim point in the 3 frames from the first hit: how near it comes (99 when nothing was hit)
func tip_err(kind: String, k: int, d: float, up := 0.0) -> float:
	home()
	p.combat_t = 30.0
	var at: Vector3 = base + Vector3(0, 0, -d)
	at.y = World.height(at.x, at.z) + up
	var m := spawn(kind, at)
	await frames(3)
	p.combo = k - 1
	p.combo_t = 1.0
	var hp0: float = m.stats.hp
	p._start_attack(false, false)
	var best := 99.0
	var after := -1
	for i in 150:
		await process_frame
		if m.stats.hp < hp0 and after < 0:
			after = 0
		if after >= 0:
			best = minf(best, p.rig.lash.tip().distance_to(p.whip_pt))
			after += 1
			if after > 3:
				break
	m.queue_free()
	await wait(0.7)
	return best

func equip(id: String) -> void:
	p.combat_t = 0.0
	p.atk_t = -1.0
	await wait(0.5)
	if p.inv.count(id) < 1 and p.eq.count(id) < 1:
		p.inv.add(id, 1)
	p.equip_item(id, "bag")
	await frames(3)

# the lash's numbers this frame: [finite, length, lowest point above the field]
func lash_now() -> Array:
	var l = p.rig.lash
	if l == null:
		return [true, 0.0, 9.0, 0]
	var pts: PackedVector3Array = l.points()
	var fin := true
	var lowest := 9.0
	for q in pts:
		if not is_finite(q.x + q.y + q.z):
			fin = false
		lowest = minf(lowest, q.y - World.height(q.x, q.z))
	return [fin, l.length(), lowest, pts.size()]

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.level = 12
	p.stats.full()
	home()
	await clear()
	await wait(0.5)

	# ---- what is in hand ----
	check(p.stats.weapon_kind == "whip" and p.eq.get_id("main") == "tamer_whip", "the Tamer starts with the whip")
	check(Gear.info("tamer_whip").model == "whip" and ResourceLoader.exists("res://assets/weapons/whip.glb"), "the whip has its own model, not the dagger's")
	p.combat_t = 30.0
	await wait(0.6)
	check(p.rig.weapon_now == "whip" and p.rig.lash != null and not p.rig.lash.hidden, "weapon out: the handle is in the hand and the lash is drawn")
	check(p._wtype() == "slash", "the whip's damage type is slash")

	# ---- the chain of three, with the real attack key held ----
	home()
	p.combat_t = 30.0
	var g := spawn("goblin", base + Vector3(0, 0, -2.4))
	await frames(3)
	var seq: Array = []
	var kinds: Array = []
	var last_id := -1
	var t_end := Time.get_ticks_msec() + 3500
	while Time.get_ticks_msec() < t_end:
		await process_frame
		p.stats.sp = p.stats.max_sp()
		g.stats.full()
		tap(0.0167)
		g.global_position = base + Vector3(0, 0.0, -2.4)
		if p.action_id != last_id and p.atk_t >= 0.0 and p.atk_t < 0.1:
			last_id = p.action_id
			seq.append(p.whip_k)
			kinds.append(p.atk_kind)
	Input.action_release("attack")
	print("  chain: ", seq, " ", kinds)
	check(seq.size() >= 6 and seq.slice(0, 6) == [0, 1, 2, 0, 1, 2], "held attack: lash 1, 2, 3, then round again")
	check(kinds.size() >= 3 and kinds.slice(0, 3) == ["light", "light", "finisher"], "the third is the finisher")
	await clear()

	# ---- reach: near and far ----
	home()
	check(await lashed("goblin", 3.4, 0.0, 0), "lash 1 hits at 3.4 m")
	check(not await lashed("goblin", 4.4, 0.0, 0), "lash 1 does not reach 4.4 m")
	check(await lashed("goblin", 4.2, 0.0, 2), "lash 3 hits at 4.2 m")
	check(not await lashed("goblin", 4.9, 0.0, 2), "lash 3 does not reach 4.9 m")
	check(not await lashed("goblin", 4.2, 0.0, 1), "lash 2 (3.6 m) does not reach 4.2 m")
	check(await lashed("goblin", 0.6, 0.0, 0), "a monster at your feet is hit")
	# ---- the arc (lashes 1 and 2) and the line (lash 3) ----
	check(await lashed("goblin", 3.0, 30.0, 0), "lash 1 hits 30 degrees off the aim")
	check(await lashed("goblin", 3.0, -30.0, 1), "lash 2 hits 30 degrees to the other side")
	check(not await lashed("goblin", 3.0, 65.0, 0), "lash 1 misses 65 degrees off the aim (the arc is about 90 degrees)")
	check(not await lashed("goblin", 3.0, -65.0, 1), "lash 2 misses 65 degrees the other way")
	check(not await lashed("goblin", 3.0, 150.0, 0), "nothing behind you is hit")
	check(await lashed("goblin", 3.0, 0.0, 2, 0.3), "lash 3 hits a monster 0.3 m off the line")
	check(not await lashed("goblin", 3.0, 0.0, 2, 1.4), "lash 3 misses one 1.4 m off the line (a narrow line)")
	check(not await lashed("goblin", 3.0, 30.0, 2), "lash 3 misses 30 degrees off (1.5 m off the line)")

	# ---- the moment of the hit: damage lands when the lash is out (atk_hit_at), not before ----
	for k in 3:
		home()
		p.combat_t = 30.0
		var m := spawn("goblin", base + Vector3(0, 0, -2.5))
		await frames(3)
		p.combo = k - 1
		p.combo_t = 1.0
		p.last_hit = null
		var hp0: float = m.stats.hp
		p._start_attack(false, false)
		var hit_at: float = p.atk_hit_at
		var t_hit := -1.0
		var early := false
		for i in 120:
			await process_frame
			if m.stats.hp < hp0 and t_hit < 0.0:
				t_hit = p.atk_t if p.atk_t >= 0.0 else p.atk_dur
				break
			if p.atk_t >= 0.0 and p.atk_t < hit_at - 0.05 and m.stats.hp < hp0:
				early = true
		print("  lash %d: hit_at %.2f, hp dropped at atk_t %.3f" % [k + 1, hit_at, t_hit])
		check(t_hit >= hit_at - 0.02 and t_hit <= hit_at + 0.1 and not early, "lash %d hits at the moment it is out (%.2f s)" % [k + 1, hit_at])
		check(p.last_hit == m, "lash %d marks the target for the partner (last_hit)" % [k + 1])
		check(p.whip_k == k and p.atk_dur == P.WHIP_DUR[k], "lash %d: the chain's own numbers" % [k + 1])
		await wait(0.9)
		await clear()

	# ---- the tip is on the aim point when the lash is out: all three lashes, at several distances, on a slime, a goblin and a bat in the air ----
	var worst := 0.0
	var worst_at := ""
	for k in 3:
		for d in ([2.0, 3.0, 3.4] if k < 2 else [2.0, 3.0, 4.0]):
			for kd in ["goblin", "slime", "bat"]:
				var e := await tip_err(kd, k, d, 2.2 if kd == "bat" else 0.0)
				if e > worst:
					worst = e
					worst_at = "lash %d, %s at %.1f m" % [k + 1, kd, d]
				if e > 0.25:
					print("  tip %.2f m off: lash %d, %s at %.1f m" % [e, k + 1, kd, d])
	print("  worst tip distance to the aim point at the hit: %.2f m (%s)" % [worst, worst_at])
	check(worst <= 0.25, "at the hit the tip is within 0.25 m of the aim point: all three lashes, 2/3/4 m, slime, goblin, bat (worst %.2f m)" % worst)
	# the streak: none at rest, there while thrown, gone a moment after
	home()
	p.combat_t = 30.0
	await wait(0.8)
	check(not p.rig.lash.streak.visible, "no motion streak at rest")
	var sv := false
	var sg := spawn("goblin", base + Vector3(0, 0, -3.0))
	await frames(3)
	p.combo = 0
	p.combo_t = 1.0
	p._start_attack(false, false)
	for i in 40:
		await process_frame
		sv = sv or p.rig.lash.streak.visible
	check(sv, "a motion streak shows while the lash is thrown")
	await wait(0.8)
	check(not p.rig.lash.streak.visible, "the streak is gone after")
	sg.queue_free()
	await clear()

	# ---- the pull and the stagger of the third hit ----
	home()
	var pm := spawn("goblin", base + Vector3(0, 0, -3.6), false, 30)
	await frames(3)
	var d0: float = pm.global_position.distance_to(p.global_position)
	await lashed_keep(pm, 2)
	await wait(0.85)
	var d1: float = pm.global_position.distance_to(p.global_position)
	print("  pull: %.2f m -> %.2f m (moved %.2f)" % [d0, d1, d0 - d1])
	check(absf((d0 - d1) - 1.5) < 0.4, "lash 3 pulls a light monster about 1.5 m toward you")
	check(pm.stagger > -0.2, "lash 3 staggered it")
	await clear()
	home()
	pm = spawn("goblin", base + Vector3(0, 0, -1.5), false, 30)
	await frames(3)
	await lashed_keep(pm, 2)
	await wait(0.9)
	var dn: float = pm.global_position.distance_to(p.global_position)
	check(dn >= P.RADIUS + pm.radius + 0.1, "a close monster is pulled up to you, not through you (%.2f m left)" % dn)
	await clear()
	home()
	var yeti := spawn("yeti", base + Vector3(0, 0, -4.0), false, 30)
	await frames(3)
	var y0: float = yeti.global_position.distance_to(p.global_position)
	await lashed_keep(yeti, 2)
	var yv: float = Vector2(yeti.velocity.x, yeti.velocity.z).length()
	check(yv < 1.5, "a big monster (the yeti) is not pulled (%.2f m/s right after, a goblin gets about 4)" % yv)
	check(yeti.stagger < 0.5, "a big monster is not staggered by the third hit")
	await clear()
	home()
	var s1 := spawn("goblin", base + Vector3(0, 0, -2.5), false, 30)
	await frames(3)
	await lashed_keep(s1, 0)
	check(s1.stagger < 0.7, "lash 1 staggers briefly only (%.2f s)" % s1.stagger)
	await clear()

	# ---- damage per second against the dagger (the same level, class, stats; a still goblin, no crits) ----
	home()
	p.combat_t = 99.0
	p.stats.gear_crit = -1.0
	var dps := {}
	for w in ["tamer_whip", "iron_dagger"]:
		await equip(w)
		home()
		p.combat_t = 99.0
		var dummy := spawn("goblin", base + Vector3(0, 0, -2.0), true, 6)
		await frames(3)
		# The damage roll (0.9 to 1.1 a hit) and the crit roll come from the global random numbers, which sounds and wander also draw from:
		# a hit sometimes crit (94 for 47) and the dagger's total moved 10% between runs. So the generator is reset every frame to a seed
		# whose first draw is a roll of 1.00 and whose second is no crit: every hit then deals the plain damage, for both weapons.
		var steady := 1
		var probe := RandomNumberGenerator.new()
		while steady < 100000:
			probe.seed = steady
			var r1 := probe.randf_range(0.9, 1.1)
			var r2 := probe.randf()
			if absf(r1 - 1.0) < 0.005 and r2 > 0.97:
				break
			steady += 1
		var chain: int = 3 if w == "tamer_whip" else 4     # hits in one full chain
		var chains: int = 8 if w == "tamer_whip" else 6    # 24 hits each, which averages the roll out
		var t_a := -1.0
		var d_a := 0.0
		var t_b := -1.0
		var d_b := 0.0
		var total := 0.0
		var swings := 0
		var drops: Array = []
		var lid := -1
		var t0 := Time.get_ticks_msec()
		var tn := 0.0
		var last := Time.get_ticks_msec()
		# measured over whole chains only: from the start of the first swing to the start of the swing after the last chain (a fixed 12 s held
		# one swing more or less: 86 to 92% in five runs). The cap only ends a chain that never comes.
		while tn < 40.0 and t_b < 0.0:                     # game seconds (the hit stops are not counted)
			await process_frame
			seed(steady)
			var now := Time.get_ticks_msec()
			var fdt := minf((now - last) / 1000.0, 0.05) * Engine.time_scale
			tn += fdt
			last = now
			tap(fdt)                                           # the real frame time, so the button is pressed at the same game moments at any frame rate
			p.stats.sp = p.stats.max_sp()
			var lost: float = dummy.stats.max_hp() - dummy.stats.hp
			if lost > 0.0:
				drops.append(int(lost))
				total += lost
				dummy.stats.full()
			if p.action_id != lid and p.atk_t >= 0.0:
				lid = p.action_id
				swings += 1
				if swings == 1:
					t_a = tn
					d_a = total
				elif swings == 1 + chains * chain:
					t_b = tn
					d_b = total
		Input.action_release("attack")
		if t_b < 0.0:                                      # the chains did not finish: say so (the check below will most likely fail as well)
			print("  WARNING: ", chains, " chains did not finish in ", tn, " s; ", swings, " swings")
			t_a = 0.0
			d_a = 0.0
			t_b = tn
			d_b = total
		dps[w] = (d_b - d_a) / (t_b - t_a)
		print("  hits: ", drops, " weapon ", p.stats.weapon_kind, " ", p.eq.get_id("main"), " whip? ", p._whip())
		print("  %s: %.1f damage in %.2f s (%d chains of %d) = %.1f /s, %d swings" % [w, d_b - d_a, t_b - t_a, chains, chain, dps[w], swings])
		await clear()
	var ratio: float = dps["tamer_whip"] / maxf(dps["iron_dagger"], 0.01)
	print("  measured whip / dagger = %.3f" % ratio)
	check(ratio > 0.82 and ratio < 0.92, "whip damage per second is about 85-90%% of the dagger's (%.0f%%)" % (ratio * 100.0))
	# by the numbers (a chain mashed: the light hits chain at 60% of their length, the finisher plays out)
	var tw := 0.6 * (P.WHIP_DUR[0] + P.WHIP_DUR[1]) + P.WHIP_DUR[2]
	var mw: float = P.WHIP_MULT[0] + P.WHIP_MULT[1] + P.WHIP_MULT[2]
	var td := 0.6 * (P.COMBO_DUR[0] + P.COMBO_DUR[1] + P.COMBO_DUR[2]) + P.COMBO_DUR[3]
	var md: float = P.COMBO_MULT[0] + P.COMBO_MULT[1] + P.COMBO_MULT[2] + P.COMBO_MULT[3]
	print("  by the constants: whip %.2f x per %.2f s = %.2f /s; dagger %.2f x per %.2f s = %.2f /s; ratio %.3f" % [mw, tw, mw / tw, md, td, md / td, (mw / tw) / (md / td)])
	check((mw / tw) / (md / td) > 0.85 and (mw / tw) / (md / td) < 0.95, "by the constants (a clean chain): under 95%% of a dagger (%.1f%%)" % (100.0 * (mw / tw) / (md / td)))
	p.stats.gear_crit = 0.0
	await equip("tamer_whip")

	# ---- the lash itself: never NaN, never longer than its length, never under the ground, steady at rest ----
	home()
	p.combat_t = 99.0
	var g2 := spawn("goblin", base + Vector3(0, 0, -3.0))
	await frames(4)
	var bad_fin := 0
	var max_len := 0.0
	var low := 9.0
	var rest_min := 9.0
	var rest_max := 0.0
	var script: Array = [["fwd", 1.2], ["", 0.8], ["sprint+fwd", 1.2], ["", 0.4], ["dodge", 0.3], ["jump", 0.5], ["", 1.0]]
	var phase := 0
	var pt0 := Time.get_ticks_msec()
	for step in script:
		for a in String(step[0]).split("+", false):
			Input.action_press(a)
		var te := Time.get_ticks_msec() + int(float(step[1]) * 1000.0)
		while Time.get_ticks_msec() < te:
			await process_frame
			p.stats.sp = p.stats.max_sp()
			g2.stats.full()
			tap(0.0167)
			if p.global_position.z < base.z - 6.0 or p.global_position.z > base.z + 6.0:
				p.global_position.z = base.z
			var ln := lash_now()
			if not ln[0]:
				bad_fin += 1
			max_len = maxf(max_len, ln[1])
			low = minf(low, ln[2])
		for a in String(step[0]).split("+", false):
			Input.action_release(a)
		if phase == 3:
			Input.action_release("attack")
		phase += 1
	Input.action_release("attack")
	print("  lash: longest %.2f m (limit %.2f), lowest point %.3f m over the field, non-finite frames %d" % [max_len, Lash.MAX_LEN, low, bad_fin])
	check(bad_fin == 0, "the lash never has a NaN or an infinite point")
	check(max_len <= Lash.MAX_LEN + 0.01, "the lash is never longer than its length (%.2f m)" % Lash.MAX_LEN)
	check(low >= -0.001, "the lash never goes under the ground (%.3f m)" % low)
	# at rest and walking: the length does not change (no stretch), the lash hangs from the handle
	await wait(1.5)
	Input.action_press("fwd")
	for i in 90:
		await process_frame
		var ln2 := lash_now()
		rest_min = minf(rest_min, ln2[1])
		rest_max = maxf(rest_max, ln2[1])
		p.global_position.z = clampf(p.global_position.z, base.z - 6.0, base.z + 6.0)
	Input.action_release("fwd")
	print("  walking, lash length %.3f .. %.3f" % [rest_min, rest_max])
	check(rest_max - rest_min < 0.06 and rest_max < Lash.REST_LEN + Lash.CRACKER + 0.05, "at rest and walking the lash keeps its length (no stretch)")
	check(p.rig.lash.points().size() == Lash.N, "the lash has %d points" % Lash.N)
	await clear()

	# ---- running: the lash trails behind and below the hand (the tip no more than 0.15 m above it for all but 5% of the frames) ----
	for mode in ["run", "sprint", "roll", "jump", "turn"]:
		home()
		p.combat_t = 99.0
		p.global_position = base + Vector3(0, 0, 8.0)
		await wait(0.8)
		var hi := 0
		var tot := 0
		var maxup := -9.0
		var te := Time.get_ticks_msec() + 3000
		if mode == "roll":
			Input.action_press("fwd")
			Input.action_press("dodge")
			await wait(0.1)
			Input.action_release("dodge")
			await wait(1.2)                                   # the roll has ended
			te = Time.get_ticks_msec() + 3000
		if mode == "run" or mode == "sprint" or mode == "jump" or mode == "turn":
			Input.action_press("fwd")
		if mode == "sprint":
			Input.action_press("sprint")
		var tj := 0.0
		while Time.get_ticks_msec() < te:
			await process_frame
			tj += 0.0167
			if mode == "jump" and tj > 0.7:
				tj = 0.0
				Input.action_press("jump")
				await process_frame
				Input.action_release("jump")
			if mode == "turn":
				p.yaw += 0.05
			if p.global_position.z < base.z - 14.0 or p.global_position.z > base.z + 14.0:
				p.global_position.z = base.z + 8.0
			var pts: PackedVector3Array = p.rig.lash.points()
			var up: float = pts[Lash.N - 1].y - pts[0].y
			maxup = maxf(maxup, up)
			tot += 1
			if up > 0.15:
				hi += 1
		Input.action_release("fwd")
		Input.action_release("sprint")
		var share := float(hi) / maxf(tot, 1.0)
		print("  lash while %s: tip more than 0.15 m above the hand in %.1f%% of %d frames (highest %.2f m)" % [mode, share * 100.0, tot, maxup])
		check(share <= 0.05, "the lash trails below the hand while %s (%.1f%% of frames with the tip above hand + 0.15 m)" % [mode, share * 100.0])
		await wait(1.0)

	# ---- the lash on a deck, and the body: the points stay outside the body ----
	home()
	p.combat_t = 99.0
	await wait(1.0)
	var inside := 0
	for i in 30:
		await process_frame
		for q in p.rig.lash.points().slice(2):
			var dx: float = q.x - p.global_position.x
			var dz: float = q.z - p.global_position.z
			if sqrt(dx * dx + dz * dz) < Lash.BODY_R - 0.02 and q.y > p.global_position.y and q.y < p.global_position.y + 1.8:
				inside += 1
	check(inside == 0, "the hanging lash does not go through the body")

	# ---- sheathing, first person, swapping weapons ----
	home()
	p.combat_t = 0.0
	await wait(0.6)
	check(p.rig.lash.hidden and not p.rig.lash.mi.visible, "sheathed: no lash drawn")
	check(p.rig.coil != null and p.rig.coil.visible, "sheathed: a coil of whip sits on the hip")
	p.combat_t = 30.0
	await wait(0.4)
	check(not p.rig.lash.hidden and p.rig.lash.mi.is_visible_in_tree() and not p.rig.coil.visible, "drawn again: the lash is out and the coil is gone")
	main.cam_node.first = true
	await wait(0.4)
	check(not p.rig.lash.mi.is_visible_in_tree() and not p.rig.coil.is_visible_in_tree(), "first person: neither lash nor coil is drawn (nothing covers the screen)")
	main.cam_node.first = false
	await wait(0.3)
	await equip("iron_dagger")
	await wait(0.3)
	check(p.rig.weapon_now == "dagger" and p.rig.lash.hidden, "swap to a dagger: the lash goes, the dagger is in hand")
	check(not p._whip(), "swap to a dagger: no whip swings")
	p.combo_t = 0.0
	p._start_attack(false, false)
	check(p.whip_k == -1 and p.atk_dur == P.COMBO_DUR[0], "the dagger keeps its own swing (whip_k -1)")
	await wait(0.8)
	await equip("tamer_whip")
	p.combat_t = 30.0
	await wait(0.5)
	check(p.rig.weapon_now == "whip" and not p.rig.lash.hidden, "swap back: the whip and its lash are there again")
	# Tame and Command with the whip in hand: the lash hangs
	var wolf := spawn("wolf", base + Vector3(0, 0, -4.5), false, 5)
	wolf.stats.hp = 4.0
	p.lock_target = wolf
	p.art_cd.clear()
	p.stats.mp = p.stats.max_mp()
	p._use_art(1)
	var wmax := 0.0
	for i in 40:
		await process_frame
		wmax = maxf(wmax, p.rig.lash.w)
	check(wmax < 0.01, "casting Tame: the lash stays quiet (no lash pose, %.2f)" % wmax)
	await wait(1.6)
	p.lock_target = null
	await clear()

	# ---- the pieces: old saves, the new whips, where they drop ----
	check(Gear.has("tamer_whip") and Gear.has("thorn_whip") and Gear.has("stormlash"), "tamer_whip, thorn_whip and stormlash exist")
	check(Gear.lv("thorn_whip") == 6 and Gear.lv("stormlash") == 11, "the new whips are for about level 6 and 11")
	for id in ["thorn_whip", "stormlash"]:
		var gi: Dictionary = Gear.info(id)
		check(gi.has("lash") and gi.has("handle") and gi.wk == "whip" and gi.model == "whip", "%s has its lash and handle colours" % id)
	check(Gear.pool(["whip"], 6).has("thorn_whip") and Gear.pool(["whip"], 12).has("stormlash"), "the new whips are in the drop pool for their levels")
	check("whip" in Loot.GEAR["wolf"][1] and "weapon" in Loot.GEAR["goblin"][1], "wolves and goblins can drop them (loot.gd)")
	var found := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 4000:
		var gid := Loot.gear_roll("wolf" if i % 2 == 0 else "goblin", 6 + (i % 8), rng)
		if gid != "":
			found[gid] = true
	check(found.has("thorn_whip") or found.has("stormlash"), "a whip comes out of the drop rolls (%s)" % str(found.has("thorn_whip")))
	# an old save: the whip worn as tamer_whip comes back with its model
	p.eq.slots.main = "tamer_whip"
	p.refresh_gear()
	check(SaveGame.save(p), "saved (test files only)")
	p.eq.clear()
	p.equip_class()
	p.eq.slots.main = "iron_dagger"
	p.refresh_gear()
	SaveGame.load_into(p)
	await wait(0.5)
	check(p.eq.get_id("main") == "tamer_whip" and p.weapon_model == "whip" and p.stats.weapon_kind == "whip", "a save with tamer_whip loads: the whip, with the whip's model")
	check(p.rig.weapon_now == "whip", "... and the hand shows it")
	await equip("thorn_whip")
	check(p.weapon_look.has("lash") and p.rig.look_now == "thorn_whip", "wearing the thorn whip gives its colours to the hand")
	await equip("tamer_whip")

	# ---- the bridge ----
	await bridge()
	print("DONE fails=", fails)
	quit(1 if fails > 0 else 0)

# a direct third lash (or any) on `m` as in the pull tests: the player stands still
func lashed_keep(m: Node3D, k: int) -> void:
	p.atk_target = null
	p.aim_hold = 0.0
	p.yaw = 0.0
	p.whip_k = k
	p.atk_kind = "finisher" if k == 2 else "light"
	p.atk_mult = 1.0
	p.atk_push = 0.0 if k == 2 else 1.0
	p.atk_lift = 0.0
	p._whip_strike()
	await frames(1)

# ---- the bridge: the deck 3 cm or more over the ground along its whole length, and walked over both ways without a stop ----
func deck_top(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 6.0, z), Vector3(x, -1.0, z), 1)
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
	return -99.0 if hit.is_empty() else (hit.position as Vector3).y

func bridge() -> void:
	var b := World.BRIDGE
	var worst := 9.0
	var worst_at := ""
	var n := 0
	var z := b.y - 15.0
	while z <= b.y + 15.0:
		for x in [-2.8, -1.5, 0.0, 1.5, 2.8]:
			var top := deck_top(x, z)
			var gh := World.height(x, z)
			if top > gh - 0.001 and (absf(z - b.y) <= 13.0):        # on the deck itself (the ramps cross the ground on purpose)
				if top - gh < worst:
					worst = top - gh
					worst_at = "%.1f,%.1f" % [x, z]
			n += 1
		z += 0.5
	print("  bridge: lowest gap deck - ground over the deck %.3f m at %s (%d samples)" % [worst, worst_at, n])
	check(worst >= 0.03, "the deck is at least 3 cm over the ground all along it (%.1f cm)" % (worst * 100.0))
	# the ramps and ends: the walkable top never steps by more than 2 cm between samples 10 cm apart along the middle
	var step_max := 0.0
	var prev := deck_top(b.x, b.y - 20.0)
	z = b.y - 19.9
	while z <= b.y + 20.0:
		var t := deck_top(b.x, z)
		if t > -90.0 and prev > -90.0:
			step_max = maxf(step_max, absf(t - prev))
		prev = t
		z += 0.1
	print("  bridge: biggest change of the walkable height per 10 cm: %.3f m" % step_max)
	check(step_max < 0.06, "no step on the way: the walkable height changes smoothly along the bridge (%.1f cm per 10 cm)" % (step_max * 100.0))
	# walking over it, both ways: the speed never drops once running
	for dirn in [1.0, -1.0]:
		var z0: float = b.y - dirn * 24.0
		p.global_position = Vector3(b.x, World.height(b.x, z0) + 0.3, z0)
		p.prev_pos = p.global_position
		p.cur_pos = p.global_position
		p.velocity = Vector3.ZERO
		p.yaw = PI if dirn > 0.0 else 0.0
		p.combat_t = 0.0
		await wait(0.6)
		Input.action_press("fwd")
		var slow := 0
		var moved_t := 0.0
		var vmin := 99.0
		var t_end := Time.get_ticks_msec() + 9000
		var started := false
		while Time.get_ticks_msec() < t_end:
			await physics_frame
			var hs: float = p.hspeed()
			if hs > 5.0:
				started = true
			var zz: float = p.global_position.z
			if started and (zz - b.y) * dirn < 20.0:
				vmin = minf(vmin, hs)
				if hs < 4.0:
					slow += 1
			if (zz - b.y) * dirn > 24.0:
				break
		Input.action_release("fwd")
		print("  walk %s: slowest running speed %.2f m/s, slow frames %d, end z %.1f" % ["south" if dirn > 0.0 else "north", vmin, slow, p.global_position.z])
		check(slow == 0 and (p.global_position.z - b.y) * dirn > 22.0, "walking over the bridge %s without a stop or a bump (slowest %.1f m/s)" % ["to the south" if dirn > 0.0 else "to the north", vmin])
	home()
