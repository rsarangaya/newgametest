extends "res://tests/archbase.gd"
# Headless, real keys, real monsters with their AI (PLANS.md "MX.1b", requirement 4): a level 3 start with the starter gear. The Swordsman
# walks in and mashes the combo, the Archer backs off and looses full draws, the Mage backs off and casts. 5 fights a case; the ranged two
# must win every 1v1 and lose no more pairs than the Swordsman does.
# Run: bash tools/test.sh rangedstart
const Monster := preload("res://scripts/monster.gd")
const Classes := preload("res://scripts/classes.gd")

const FIGHTS := 5
const CASES := [["slime", 1], ["wolf", 1], ["goblin", 1], ["wolf", 2], ["goblin", 2]]
const LIMIT := 90.0

func level3(cls: String) -> void:
	await ready_up(cls, 3)
	var main_stats: Array = Classes.info(cls).main
	var b := {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4}
	for i in 2:
		for k in Classes.info(cls).growth:
			b[k] += int(Classes.info(cls).growth[k])
		b[main_stats[0]] += 2
		b[main_stats[1]] += 1
	p.stats.base = b
	p.stats.full()
	p.cheat = ""
	await frames(5)

func keys_up() -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_F, KEY_1, KEY_2]:
		key(k, false)

func nearest(foes: Array) -> Node3D:
	var best: Node3D = null
	var bd := 1e9
	for m in foes:
		if is_instance_valid(m) and m.alive():
			var d: float = m.global_position.distance_to(p.global_position) - float(m.radius)
			if d < bd:
				bd = d
				best = m
	return best

# one fight: {"win": bool, "secs": float, "hp": HP fraction left}
func fight(cls: String, kind: String, n: int, sd: int) -> Dictionary:
	await level3(cls)
	seed(sd)
	var foes: Array = []
	for i in n:
		var m: Node3D = Monster.new()
		main.add_child(m)
		var at := ahead(9.0) + Vector3((i - (n - 1) * 0.5) * 3.0, 0.0, -1.0 * i)
		at.y = World.height(at.x, at.z) + 0.1
		m.setup(kind, at, sd + i)
		m.player = p
		m.anger()
		foes.append(m)
	await frames(10)
	var t0 := clock
	var shooting := false
	while clock - t0 < LIMIT:
		await physics_frame                      # every turn yields, so --quit-after and the game-time limit always apply
		if p.dead_t >= 0.0:
			break
		var t := nearest(foes)
		if t == null:
			break
		p.lock_target = t
		var d: float = Vector2(t.global_position.x - p.global_position.x, t.global_position.z - p.global_position.z).length() - float(t.radius)
		match cls:
			"swordsman":
				key(KEY_W, d > 1.4)
				if d < 3.0:
					await tap(KEY_F, 3)
				await frames(2)
			"archer":
				key(KEY_S, d < 8.0)
				key(KEY_A, d < 8.0)
				if not shooting and p.atk_t < 0.0:
					key(KEY_F, true)
					shooting = true
				elif shooting and p.atk_kind == "shot" and p.atk_t >= 0.8:
					key(KEY_F, false)
					shooting = false
				elif shooting and (p.atk_t < 0.0 or p.atk_kind != "shot"):
					key(KEY_F, false)
					shooting = false
				await frames(2)
			"mage":
				key(KEY_S, d < 8.0)
				key(KEY_A, d < 8.0)
				var bar: Array = p.arts_bar()
				var cast_slot := -1
				for id in ["ice_lance", "fire_bolt"]:
					for i in bar.size():
						if cast_slot < 0 and bar[i][0] == id and float(p.art_cd.get(id, 0.0)) <= 0.0 and p.stats.mp >= p.art_mp(bar[i][1]):
							cast_slot = i
				if cast_slot >= 0 and p.atk_t < 0.0 and p.cast.is_empty():
					await tap((KEY_1 + cast_slot) as Key, 2)
				elif cast_slot < 0 and p.atk_t < 0.0 and d < 2.0:
					await tap(KEY_F, 3)                       # out of MP: the staff
				await frames(2)
	keys_up()
	var win: bool = p.dead_t < 0.0 and nearest(foes) == null
	var out := {"win": win, "secs": clock - t0, "hp": maxf(p.stats.hp, 0.0) / p.stats.max_hp() if p.dead_t < 0.0 else 0.0}
	for m in foes:
		if is_instance_valid(m):
			m.queue_free()
	p.dead_t = -1.0
	p.lock_target = null
	await frames(5)
	return out

func _run() -> void:
	await boot()
	var lost := {}                                # [cls, case] -> fights lost
	print("RANGED START (level 3, starter gear, %d fights a case: wins, mean seconds, mean HP left)" % FIGHTS)
	for c in CASES:
		var name := "%d x %s" % [c[1], c[0]]
		for cls in ["swordsman", "archer", "mage"]:
			var wins := 0
			var secs := 0.0
			var hp := 0.0
			for i in FIGHTS:
				var r: Dictionary = await fight(cls, str(c[0]), int(c[1]), 100 + i * 7)
				wins += 1 if r.win else 0
				secs += float(r.secs) / FIGHTS
				hp += float(r.hp) / FIGHTS
			lost[[cls, name]] = FIGHTS - wins
			print("  %-9s %-10s %d/%d wins  %5.1f s  %3.0f%% HP left" % [cls, name, wins, FIGHTS, secs, hp * 100.0])
		for cls in ["archer", "mage"]:
			if int(c[1]) == 1:
				check(lost[[cls, name]] == 0, "%s wins every fight against %s (lost %d)" % [cls, name, lost[[cls, name]]])
			else:
				check(lost[[cls, name]] <= lost[["swordsman", name]], "%s loses no more against %s than the Swordsman (%d against %d)" % [cls, name, lost[[cls, name]], lost[["swordsman", name]]])
	done()
