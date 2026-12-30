extends "res://tests/archbase.gd"
# Headless, real keys: the archer after M4.8s. Plain shots are no longer the strongest first attack (against a Swordsman's mashed
# combo), Charged Shot and Aimed Shot do different jobs, Pinning Shot still slows and Multishot still fans five arrows.
# Run: bash tools/test.sh archer
const Arts := preload("res://scripts/arts.gd")

# damage per second of game time on a dummy over about 20 s
func dps(mode: String, cls: String) -> float:
	await ready_up(cls)
	var m := dummy("goblin", ahead(2.0))
	await frames(5)
	p.lock_target = m
	await frames(30)
	seed(4321)
	m.got.clear()
	print("  %s patk %.1f weapon_atk %.0f crit %.3f off %s skill %.2f" % [cls, p.stats.patk(), p.stats.weapon_atk, p.stats.crit(), p.offhand_model, p.skill_mult("blade" if cls == "swordsman" else "arrow")])
	var t0 := clock
	var frames_n := 0
	while clock - t0 < 20.0:
		match mode:
			"combo":                                   # mashing: a press every 6 frames
				await tap(KEY_F, 3)
				await frames(2)
			"full":
				key(KEY_F, true)
				await until(func() -> bool: return p.atk_t >= 0.8 and p.atk_kind == "shot")
				key(KEY_F, false)
				await until(func() -> bool: return p.atk_t < 0.0)
			"tap":
				await tap(KEY_F, 2)
				await until(func() -> bool: return p.atk_t < 0.0)
		frames_n += 1
		if frames_n > 4000:
			break
	var secs := clock - t0
	await game_wait(1.0)                                 # the last arrow lands
	var out := total(m) / secs
	print("  %s %s: %.0f damage in %.1f s = %.1f dps (%d blows)" % [cls, mode, total(m), secs, out, m.got.size()])
	return out

# hold the Charged Shot key `secs` of charge, then release; the arrow it made
func charged(secs: float) -> Dictionary:
	p.art_cd = {}
	p.stats.full()
	arrows.clear()
	key(KEY_1, true)
	await until(func() -> bool: return p.atk_kind == "charge" and p.atk_t >= secs or (p.atk_kind == "charge" and p.atk_t >= 0.0 and p.atk_hit))
	key(KEY_1, false)
	await until(func() -> bool: return arrows.size() > 0)
	await until(func() -> bool: return p.atk_t < 0.0)
	return arrows[0] if arrows.size() > 0 else {}

func _run() -> void:
	await boot()
	# ---- (a) DPS against a Swordsman with the same stats and level ----
	var combo: float = await dps("combo", "swordsman")
	var full: float = await dps("full", "archer")
	var tapped: float = await dps("tap", "archer")
	var best := maxf(full, tapped)
	print("  archer best %.1f, sword combo %.1f: %.0f%%" % [best, combo, best / combo * 100.0])
	check(best / combo >= 0.55 and best / combo <= 0.85, "best plain-shot DPS is 55-85%% of the sword combo (%.0f%%)" % (best / combo * 100.0))
	# ---- (b) Charged Shot ----
	await ready_up("archer")
	var row: Array = []
	for z in [5.0, 7.0, 9.0]:
		row.append(dummy("slime", ahead(z)))
	await aim_at(row[1].global_position + Vector3.UP * 0.4)
	var a: Dictionary = await charged(0.3)
	check(not a.is_empty() and is_equal_approx(a.mult, 1.6), "a release under 1 s is stage 1, x1.6 (x%.2f)" % a.get("mult", 0.0))
	await game_wait(1.0)
	for m in row:
		m.got.clear()
		m.velocity = Vector3.ZERO
	await aim_at(row[1].global_position + Vector3.UP * 0.4)
	a = await charged(1.1)
	check(is_equal_approx(a.mult, 2.4), "1.1 s of charge is stage 2, x2.4 (x%.2f)" % a.get("mult", 0.0))
	await game_wait(1.0)
	var hit := 0
	var push := 0.0
	for m in row:
		if m.got.size() > 0:
			hit += 1
		push = maxf(push, Vector2(m.velocity.x, m.velocity.z).length())
	check(hit == 3 and a.pierce, "it pierces all 3 slimes in a line (%d)" % hit)
	check(push >= 6.0, "it knocks back at 6 m/s or more (%.1f m/s)" % push)
	check(a.crit_bonus == 0.0 and a.speed == 60.0, "no crit bonus, speed 60 (%.2f, %.0f)" % [a.crit_bonus, a.speed])
	for m in row:
		m.velocity = Vector3.ZERO
	await aim_at(row[1].global_position + Vector3.UP * 0.4)
	a = await charged(1.7)
	check(is_equal_approx(a.mult, 3.4), "1.7 s of charge is stage 3, x3.4 (x%.2f)" % a.get("mult", 0.0))
	# rooted while charging, loosed by itself at 3 s, and the key released early in a tap still gives stage 1
	await ready_up("archer")
	var at0: Vector3 = p.global_position
	key(KEY_1, true)
	await frames(3)
	key(KEY_W, true)
	await game_wait(1.0)
	key(KEY_W, false)
	check(p.atk_kind == "charge" and Vector2(p.global_position.x - at0.x, p.global_position.z - at0.z).length() < 0.3, "rooted while charging (moved %.2f m)" % p.global_position.distance_to(at0))
	arrows.clear()
	await until(func() -> bool: return arrows.size() > 0, 4.0)
	check(arrows.size() == 1 and is_equal_approx(arrows[0].mult, 3.4), "held past 3 s it looses itself")
	key(KEY_1, false)
	await until(func() -> bool: return p.atk_t < 0.0)
	p.art_cd = {}
	arrows.clear()
	await tap(KEY_1, 2)
	await until(func() -> bool: return arrows.size() > 0)
	check(arrows.size() == 1 and is_equal_approx(arrows[0].mult, 1.6), "a tap of the key gives stage 1")
	# a blow while charging drops it, the stamina stays spent
	await ready_up("archer")
	var sp0: float = p.stats.sp
	arrows.clear()
	key(KEY_1, true)
	await game_wait(0.3)
	var spent: float = sp0 - p.stats.sp
	p.poise_t = 0.0
	p.take_hit(5.0, false, p.global_position + Vector3(0, 0, -2))
	await game_wait(0.6)
	key(KEY_1, false)
	check(arrows.is_empty() and p.atk_t < 0.0 and spent > 5.0 and p.art_cd.charged_shot > 0.0, "a hit while charging drops it, the stamina is spent (%.0f)" % spent)
	# ---- (c) Aimed Shot ----
	await ready_up("archer")
	p.skill_nodes = ["aimed_shot", "pinning_shot"]
	var bar: Array = p.arts_bar()
	var aim_slot := 0
	var pin_slot := 0
	for i in bar.size():
		if bar[i][0] == "aimed_shot":
			aim_slot = i + 1
		if bar[i][0] == "pinning_shot":
			pin_slot = i + 1
	var far_d := {}
	for dist in [10.0, 25.0]:
		var m := dummy("goblin", ahead(dist))
		await aim_at(m.global_position + Vector3.UP * 0.8)
		var lat := []
		var tries := 10 if dist == 10.0 else 10
		m.got.clear()
		for i in tries:
			p.art_cd = {}
			p.stats.full()
			arrows.clear()
			var n0: int = m.got.size()
			key(KEY_1 + aim_slot - 1, true)
			var t0 := clock
			await frames(2)
			key(KEY_1 + aim_slot - 1, false)
			await until(func() -> bool: return arrows.size() > 0)
			if arrows.size() > 0:
				lat.append(float(arrows[0].t) - t0)
			await until(func() -> bool: return m.got.size() > n0 and p.atk_t < 0.0)
		var crits := 0
		for g in m.got:
			if g[1]:
				crits += 1
		far_d[dist] = total(m) / maxi(m.got.size(), 1)
		check(m.got.size() == tries and crits == tries, "Aimed Shot at %.0f m: %d of %d hit, all critical (%d)" % [dist, m.got.size(), tries, crits])
		if dist == 10.0:
			var mean := 0.0
			for l in lat:
				mean += float(l) / maxi(lat.size(), 1)
			check(mean >= 0.23 and mean <= 0.32, "it leaves 0.25 s after the press (%.3f s)" % mean)
			check(not arrows[0].pierce and arrows[0].speed == 85.0 and arrows[0].push == 1.5, "no pierce, speed 85, push 1.5")
		m.queue_free()
		await frames(5)
	var ratio: float = far_d[25.0] / far_d[10.0]
	check(ratio > 1.28 and ratio < 1.52, "+40%% on a target 20 m or more away (25 m / 10 m = %.2f)" % ratio)
	var two: Array = []
	for z in [6.0, 9.0]:
		two.append(dummy("slime", ahead(z)))
	await aim_at(two[0].global_position + Vector3.UP * 0.4)
	p.art_cd = {}
	await tap(KEY_1 + aim_slot - 1)
	await game_wait(1.0)
	check(two[0].got.size() == 1 and two[1].got.is_empty(), "Aimed Shot does not pierce (%d, %d)" % [two[0].got.size(), two[1].got.size()])
	# ---- (d) side by side ----
	var c: Dictionary = Arts.ARTS.charged_shot
	var s: Dictionary = Arts.ARTS.aimed_shot
	await ready_up("archer")
	arrows.clear()
	var tc0 := clock
	var ch: Dictionary = await charged(float(c.times[2]))
	var charge_time := float(ch.t) - tc0
	arrows.clear()
	p.skill_nodes = ["aimed_shot"]
	p.art_cd = {}
	p.stats.full()
	var ta0 := clock
	await tap(KEY_1 + aim_slot - 1)
	await until(func() -> bool: return arrows.size() > 0)
	var am: Dictionary = arrows[0]
	var aim_time := float(am.t) - ta0
	print("  charged: %.2f s, pierce %s, crit bonus %.2f, speed %.0f; aimed: %.2f s, pierce %s, crit bonus %.2f, speed %.0f" % [charge_time, ch.pierce, ch.crit_bonus, ch.speed, aim_time, am.pierce, am.crit_bonus, am.speed])
	check(charge_time > aim_time + 1.0 and ch.pierce and not am.pierce and ch.crit_bonus == 0.0 and am.crit_bonus >= 1.0 and am.speed > ch.speed,
		"Charged and Aimed differ: draw time, pierce, crit and speed")
	# ---- (e) Pinning and Multishot ----
	await ready_up("archer")
	p.skill_nodes = ["aimed_shot", "pinning_shot"]
	var sl := dummy("slime", ahead(7.0))
	await aim_at(sl.global_position + Vector3.UP * 0.4)
	arrows.clear()
	await tap(KEY_1 + pin_slot - 1)
	await until(func() -> bool: return sl.got.size() > 0)
	await frames(2)
	check(sl.slow_t > 2.0 and is_equal_approx(sl.slow_mult, 0.5) and arrows.size() == 1 and arrows[0].crit_bonus == 0.0 and is_equal_approx(arrows[0].mult, 1.0), "Pinning Shot: x1.0, slows by half, no crit bonus")
	await ready_up("archer")
	arrows.clear()
	await tap(KEY_2)
	await until(func() -> bool: return arrows.size() >= 5, 3.0)
	await game_wait(0.3)
	check(arrows.size() == 5, "Multishot still fans 5 arrows (%d)" % arrows.size())
	done()
