extends "res://tests/archbase.gd"
# Headless, real keys: fighting off the ground (M4.8s). Jump and attack lands up to three air hits with the fall held, holding attack
# plunges from a plain jump, arts work in the air (the ground ones say no), the bow draws in the air, and nothing hangs or sticks.
# Run: bash tools/test.sh aerial

const SWING_CLIPS := ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C", "Sword_Attack", "Punch_Jab", "Punch_Cross", "Melee_Hook"]

func airborne() -> bool:
	return p.st == 1                       # player.gd AIR

# jump from a standstill and wait until clearly off the ground
func jump() -> void:
	await tap(KEY_SPACE, 2)
	await until(func() -> bool: return airborne() and p.global_position.y - base.y > 0.35, 2.0)

func landed(limit := 5.0) -> bool:
	return await until(func() -> bool: return p.st == 0 and p.recover_t <= 0.0, limit)

# walking works: W for half a second moves the body, feet on the floor
func walks() -> bool:
	await landed()
	var a: Vector3 = p.global_position
	key(KEY_S, true)                                    # backwards: the target stands in front
	await game_wait(0.6)
	key(KEY_S, false)
	await frames(5)
	var b: Vector3 = p.global_position
	if Vector2(a.x - b.x, a.z - b.z).length() <= 1.5:
		print("  walked %.2f st %d atk %.2f %s cast %s rec %.2f crouched %s block %s lock %s roll %.2f hurt %.2f y %.2f" % [Vector2(a.x - b.x, a.z - b.z).length(), p.st, p.atk_t, p.atk_kind, p.cast.is_empty(), p.recover_t, p.crouched, p.blocking, p.lock_target != null, p.roll_t, p.hurt_stun, b.y - World.height(b.x, b.z)])
	return Vector2(a.x - b.x, a.z - b.z).length() > 1.5 and b.y >= World.height(b.x, b.z) - 0.1

func air_hits(cls: String) -> void:
	await ready_up(cls)
	if cls == "monk":                                  # bare hands: a class change keeps whatever was held
		p.eq.slots.main = ""
		p.refresh_gear()
		check(p._unarmed(), "monk: fighting with the fists (%s)" % p.stats.weapon_kind)
	var m := dummy("slime", ahead(1.5, 0.9))           # at head height
	p.lock_target = m
	await frames(20)
	await jump()
	m.got.clear()
	var held: Array = []                               # air_held at each blow
	var vy: Array = []
	var seen := 0
	var swings := 0
	var clips: Array = []                              # the body's clip at each blow
	var lashes: Array = []                             # and, for the whip, which lash was in the air
	var aid: int = p.action_id
	var t0 := clock
	var max_held := 0.0
	var press := 0
	while airborne() and clock - t0 < 3.0 and press < 60:
		press += 1
		if press % 6 == 1:
			key(KEY_F, true)
		elif press % 6 == 3:
			key(KEY_F, false)
		await physics_frame
		max_held = maxf(max_held, p.air_held)
		if p.air_hits_n > swings:
			swings = p.air_hits_n
		if m.got.size() > seen:
			seen = m.got.size()
			held.append(p.air_held)
			vy.append(p.velocity.y)
			clips.append(str(p.rig.ap.current_animation) if p.atk_kind == "air" and p.rig.ap.active and not p.rig.was_proc else "none")
			lashes.append(p.whip_k if p.atk_kind == "air" else -1)
		if swings >= 3 and p.atk_t < 0.0:
			break
	key(KEY_F, false)
	check(swings == 3 and seen == 3, "%s: jump + LMB lands 3 air hits (%d swings, %d hits)" % [cls, swings, seen])
	var rising: bool = held.size() == 3 and held[0] > 0.05 and held[1] > held[0] and held[2] > held[1]
	check(rising, "%s: each hit comes while the fall is held (%s s, vy %s)" % [cls, str(held), str(vy)])
	check(max_held <= 0.8 + 0.02, "%s: the fall is held for %.2f s at most (0.8)" % [cls, max_held])
	var real: bool = clips.size() == 3 and clips.all(func(c): return c in SWING_CLIPS)
	check(real, "%s: each air swing plays an attack clip %s" % [cls, str(clips)])
	if cls == "monk":
		check(clips.all(func(c): return c in ["Punch_Jab", "Punch_Cross", "Melee_Hook"]), "monk: the air swings are punches")
	if cls == "tamer":
		check(lashes.size() == 3 and lashes.all(func(k): return int(k) >= 0), "tamer: each air swing is a whip lash (whip_k %s)" % str(lashes))
	# a 4th press adds no air swing
	if airborne():
		p.stats.sp = p.stats.max_sp()
		var n: int = p.air_hits_n
		await tap(KEY_F, 2)
		check(p.air_hits_n <= n and not (p.atk_kind == "air" and p.atk_t >= 0.0 and p.atk_t < 0.1), "%s: a 4th press adds no air swing (%d used)" % [cls, n])
	check(await landed(3.0), "%s: lands again" % cls)
	check(p.air_hits_n == 0 and p.air_held == 0.0, "%s: no air state left on the ground" % cls)
	check(await walks(), "%s: walking works after it" % cls)

func plunge(cls: String) -> void:
	await ready_up(cls)
	var m := dummy("slime", ahead(1.6))
	p.lock_target = m
	await frames(20)
	await jump()
	m.got.clear()
	key(KEY_F, true)
	var saw := await until(func() -> bool: return p.plunging, 1.0)
	check(saw, "%s: holding LMB in the air plunges from a flat jump (height %.2f)" % [cls, p._height()])
	await until(func() -> bool: return not p.plunging, 2.0)
	key(KEY_F, false)
	check(m.got.size() >= 1 and m.got[m.got.size() - 1][2] == 7.0, "%s: the landing shockwave damages" % cls)
	check(p.recover_t > 0.0 and p.recover_t <= 0.3, "%s: 0.3 s recovery (%.2f)" % [cls, p.recover_t])
	var a: Vector3 = p.global_position
	key(KEY_S, true)
	await frames(8)
	check(Vector2(p.global_position.x - a.x, p.global_position.z - a.z).length() < 0.25, "%s: no walking during it" % cls)
	key(KEY_S, false)
	check(await walks(), "%s: and walks again" % cls)

func refused(cls: String, slot: int, art: String, learn: Array) -> void:
	await ready_up(cls)
	p.skill_nodes = learn
	await jump()
	var sp0: float = p.stats.sp
	await tap(KEY_1 + slot - 1)
	await frames(4)
	var popup := false
	for l in get_nodes_in_group("popup"):
		if str(l.text) == "On the ground only":
			popup = true
	check(popup and p.stats.sp >= sp0 - 0.1 and float(p.art_cd.get(art, 0.0)) == 0.0 and p.atk_t < 0.0, "%s is refused in the air, popup, nothing spent" % art)
	check(await landed(3.0), "and it lands")

func slot_of(id: String) -> int:
	var bar: Array = p.arts_bar()
	for i in bar.size():
		if bar[i][0] == id:
			return i + 1
	return 0

func _run() -> void:
	await boot()
	for cls in ["swordsman", "mage", "monk", "tamer"]:
		await air_hits(cls)
		await plunge(cls)
	# ---- arts in the air ----
	await ready_up("swordsman")
	p.skill_nodes = ["rising_cut"]
	var m := dummy("slime", ahead(1.5, 0.6))
	p.lock_target = m
	await frames(20)
	await jump()
	await tap(KEY_1 + slot_of("rising_cut") - 1)
	var seen := {"held": 0.0}
	var hit := await until(func() -> bool:
		seen.held = maxf(seen.held, p.air_held)
		return m.got.size() > 0, 1.5)
	check(hit and seen.held > 0.1 and seen.held <= 0.35, "Rising Cut works in the air and holds the fall %.2f s" % seen.held)
	await landed(3.0)
	await ready_up("archer")
	p.skill_nodes = ["aimed_shot"]
	var s := dummy("slime", ahead(8.0))
	await aim_at(s.global_position + Vector3.UP * 0.4)
	await jump()
	arrows.clear()
	await tap(KEY_1 + slot_of("aimed_shot") - 1)
	check(await until(func() -> bool: return arrows.size() == 1, 1.5), "Aimed Shot works in the air")
	check(p.air_held == 0.0, "a bow art holds no fall")
	await landed(3.0)
	await ready_up("mage")
	m = dummy("slime", ahead(5.0))
	await aim_at(m.global_position + Vector3.UP * 0.4)
	await jump()
	p.stats.mp = p.stats.max_mp()
	var mp0: float = p.stats.mp
	var fired := {"n": 0}
	var watch := func(n: Node):
		if n.get("kind") == "fire":
			fired.n += 1
	main.child_entered_tree.connect(watch)
	await tap(KEY_1)
	check(await until(func() -> bool: return fired.n == 1, 3.0) and p.stats.mp < mp0, "Fire Bolt works in the air")
	main.child_entered_tree.disconnect(watch)
	await landed(3.0)
	# ---- ground only ----
	await refused("archer", 3, "trap", [])
	await refused("thief", 1, "backstab", [])
	for a in [["swordsman", 2, "whirlwind"], ["monk", 4, "rush_combo"], ["monk", 6, "counter_stance"], ["thief", 3, "steal"]]:
		await refused(a[0], a[1], a[2], [])
	await ready_up("thief")
	p.skill_nodes = ["shadow_step"]
	var ss := slot_of("shadow_step")
	await refused("thief", ss, "shadow_step", ["shadow_step"])
	# ---- the bow in the air ----
	await ready_up("archer")
	await jump()
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.2)
	check(p.atk_kind == "shot" and p.air_held == 0.0, "a draw starts in the air and holds no fall")
	await landed(3.0)
	check(p.atk_t >= 0.0 and p.atk_kind == "shot" and arrows.is_empty(), "landing mid-draw keeps the draw")
	await until(func() -> bool: return p.atk_t >= 0.85, 2.0)        # an arrow flies only from a full draw
	key(KEY_F, false)
	check(await until(func() -> bool: return arrows.size() == 1, 1.0), "and the release looses it")
	# drawn on the ground, released in the air
	await ready_up("archer")
	arrows.clear()
	key(KEY_F, true)
	await game_wait(0.7)
	await jump()
	await until(func() -> bool: return p.atk_t >= 0.85, 1.0)
	key(KEY_F, false)
	check(await until(func() -> bool: return arrows.size() == 1, 1.0), "a draw from the ground looses in the air")
	await landed(3.0)
	# ---- mashing: nothing hangs ----
	for cls in ["swordsman", "monk", "tamer", "mage", "archer"]:
		await ready_up(cls)
		p.unstuck_n = 0
		var t0 := clock
		await tap(KEY_SPACE, 2)
		var max_held := 0.0
		var i := 0
		var up := false
		while clock - t0 < 5.0:
			if i % 4 == 0:
				key(KEY_F, true)
			elif i % 4 == 2:
				key(KEY_F, false)
			if i % 9 == 0:
				key(KEY_1 + (i / 9) % 3, true)
			elif i % 9 == 2:
				for k in 3:
					key(KEY_1 + k, false)
			i += 1
			await physics_frame
			max_held = maxf(max_held, p.air_held)
			if airborne():
				up = true
			elif up:
				break
		var air_time := clock - t0
		key(KEY_F, false)
		for k in 3:
			key(KEY_1 + k, false)
		check(up and air_time <= 3.0, "%s: mashing from a jump lands within 3 s (%.2f s)" % [cls, air_time])
		check(max_held <= 0.82, "%s: total hang %.2f s (0.8 at most)" % [cls, max_held])
		check(p.unstuck_n == 0, "%s: the stuck safety net never fired" % cls)
		await game_wait(0.6)                             # a press kept in the buffer may still fire
		await until(func() -> bool: return p.atk_t < 0.0 and p.cast.is_empty() and p.art_buf_t <= 0.0, 4.0)
		check(await walks(), "%s: walking works afterwards" % cls)
	# ---- landing in the middle of a swing ----
	await ready_up("swordsman")
	await jump()
	await until(func() -> bool: return p.velocity.y < 0.0 and p._height() < 0.55, 2.0)
	key(KEY_F, true)
	await frames(2)
	key(KEY_F, false)
	var was_air_swing: bool = p.atk_kind == "air"
	await until(func() -> bool: return p.st == 0, 2.0)
	var tl := clock
	check(was_air_swing and p.atk_t < 0.0, "landing mid-swing ends the swing")
	await until(func() -> bool: return p.recover_t <= 0.0, 1.0)
	check(clock - tl <= 0.2, "control is back within 0.2 s (%.2f)" % (clock - tl))
	check(await walks(), "and walking works")
	# ---- a plunge needs 10 SP ----
	await ready_up("swordsman")
	await jump()
	p.stats.sp = 4.0
	key(KEY_F, true)
	var plunged := false
	for i in 30:
		p.stats.sp = 4.0
		await physics_frame
		plunged = plunged or p.plunging
	check(not plunged, "no plunge without 10 stamina")
	key(KEY_F, false)
	await landed(3.0)
	done()
