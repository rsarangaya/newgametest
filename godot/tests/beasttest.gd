extends "res://tests/archbase.gd"
# Headless, real keys (PLANS.md "MX.2" stage A): the new species. Each spawns with its model and clips, loot, Tamer entry and sounds; the hobgoblin's
# guard and lead, the orc's block-breaking blow and rage, the boar's charge, the giant's slam and boulder, the archer's arrows; then the tuning table
# (time to kill and blow sizes against a grown character's stats) and the ranged bots. Run: bash tools/test.sh beast
# The default run is core, tune and a short ranged sample (about 2 min); BEAST=core|tune|ranged runs one part, and with ranged BEAST_CASES="archer:orc mage:orc" picks cases, BEAST_FIGHTS="0-2" fights
const SAMPLE := "archer:boar mage:hobgoblin archer:goblin_archer"
const Monster := preload("res://scripts/monster.gd")
const Loot := preload("res://scripts/loot.gd")
const Items := preload("res://scripts/items.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Classes := preload("res://scripts/classes.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Debugview := preload("res://scripts/debugview.gd")
const Screen := preload("res://scripts/screen.gd")
const Stats := preload("res://scripts/stats.gd")

const KINDS := ["boar", "hobgoblin", "goblin_archer", "orc", "hill_giant"]
const LEVEL := {"boar": 5, "goblin_archer": 6, "hobgoblin": 9, "orc": 12, "hill_giant": 14}
const SOUNDS := ["boar_grunt", "boar_charge", "hob_bark", "hob_clang", "gob_yip", "bow_twang", "orc_roar", "orc_heave", "giant_roar", "giant_slam"]
const FIGHTS := 5
var table: Array = []

func flat(at: Vector3) -> Vector3:
	at.y = World.height(at.x, at.z) + 0.05
	return at

# a live monster (its AI runs) facing the player, at `at`
func live(kind: String, at: Vector3, seed := 5) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, flat(at), seed)
	m.player = p
	var d: Vector3 = p.global_position - m.global_position
	m.yaw = atan2(d.x, d.z)
	m.rotation.y = m.yaw
	return m

func still(kind: String, at: Vector3, seed := 5) -> Node3D:
	var m := live(kind, at, seed)
	m.set_physics_process(false)
	return m

func ready_fight(cls: String, lv: int) -> void:
	await ready_up(cls, lv)
	p.god = false
	p.iframe = 0.0
	p.poise_t = 0.0
	p.knock_t = 0.0
	p.hurt_stun = 0.0
	p.dead_t = -1.0
	p.stats.full()

func _run() -> void:
	await boot()
	var part := which()
	if part == "" or part == "core":
		await kinds()
		await guard()
		await lead()
		await orc_blows()
		await boar_charge()
		await giant()
		await giant_plate()
		await archer_ai()
		await partners()
	if part == "" or part == "tune":
		await tuning()
	if part == "ranged":
		await ranged(picked(), OS.get_environment("BEAST_FIGHTS"))
	elif part == "":
		await ranged(SAMPLE, "0-0")                   # one quick fight each; the full sets are beastfight, beastorc and beastgiant
	done()

# which part and which fights: the env vars here, fixed by the fight suites that extend this script
func which() -> String:
	return OS.get_environment("BEAST")

func picked() -> String:
	return OS.get_environment("BEAST_CASES")

# ---------- what each kind has ----------

func kinds() -> void:
	print("\n-- the kinds")
	var missing := []
	for s in SOUNDS:
		if not main.sfx_node.bank.has(s):
			missing.append(s)
	check(missing.is_empty(), "every new sound is built %s" % str(missing))
	await ready_up("swordsman", 10)
	for k in KINDS:
		var m := still(k, ahead(30.0))
		check(m.model != null and m.model.find_children("*", "MeshInstance3D", true, false).size() > 0, "%s spawns with its model" % k)
		var want := ["idle", "walk", "run"]
		if k != "boar":
			want.append_array(["attack", "hit", "death"])
		var bad := []
		for r in want:
			if not m.clips.has(r) or not m.ap.has_animation(m.clips[r]):
				bad.append(r)
		check(bad.is_empty(), "%s has its clips %s" % [k, str(bad)])
		for r in want:
			m._anim(r, 1.0, true)
			await frames(3)
		var h := 0.0
		for mi in m.model.find_children("*", "MeshInstance3D", true, false):
			h = maxf(h, (mi as MeshInstance3D).get_aabb().size.length())
		check(m.ap.is_playing() or k == "boar", "%s plays its clips" % k)
		check(Tamer.KIND_COL.has(k), "%s has a Tamer colour" % k)
		var no := Tamer.refusal(m)
		check((no != "") == (k == "hill_giant"), "%s: %s" % [k, "refused as too strong" if k == "hill_giant" else "may be tamed"])
		check(Debugview.kinds().has(k), "the debug spawn list offers %s" % k)
		var r := RandomNumberGenerator.new()
		r.seed = 3
		var got := {}
		var gear := 0
		for i in 300:
			for d in Loot.roll(k, LEVEL[k], r):
				got[d[0]] = true
			if Loot.gear_roll(k, LEVEL[k], r) != "":
				gear += 1
		var unknown := got.keys().filter(func(id): return not Items.has(id))
		check(got.size() >= 3 and unknown.is_empty() and gear > 0, "%s drops %d kinds of item and some gear (%d in 300)" % [k, got.size(), gear])
		# its sound plays through the game's sound node
		var at: int = main.sfx_node.next
		var near := live(k, p.global_position + Vector3(0, 0, -6.0))
		near.set_physics_process(false)
		near._voice(str(near.spec.roar))
		var v: AudioStreamPlayer = main.sfx_node.voices[at]
		check(main.sfx_node.next != at and v.stream == main.sfx_node.bank[near.spec.roar][0], "%s's cry plays" % k)
		var quiet_db := v.volume_db
		near.global_position = p.global_position + Vector3(0, 0, -40.0)
		var at2: int = main.sfx_node.next
		near._voice(str(near.spec.roar))
		check(main.sfx_node.voices[at2].volume_db < quiet_db - 8.0, "%s: quieter from 40 m (%.0f against %.0f dB)" % [k, main.sfx_node.voices[at2].volume_db, quiet_db])
		near.queue_free()
		m.queue_free()
		await frames(3)

# ---------- the hobgoblin's shield ----------

func guard() -> void:
	print("\n-- the hobgoblin's shield")
	await ready_fight("swordsman", 9)
	var m := dummy("hobgoblin", ahead(2.0))
	m.state = "chase"
	await frames(10)
	var lost := func(from: Vector3, breaks := false) -> float:
		m.state = "chase"
		m.stagger = 0.0
		m.open_t = 0.0 if not breaks else m.open_t
		var hp: float = m.stats.hp
		m.guard_break = breaks
		m.take_hit(100.0, false, from, "slash", 1.0)
		return hp - m.stats.hp
	var front: Vector3 = m.global_position + Vector3(0, 0, 3.0)
	var back: Vector3 = m.global_position + Vector3(0, 0, -3.0)
	var f: float = lost.call(front)
	check(is_equal_approx(f, 40.0), "a frontal blow does 40%% while it guards (%.0f of 100)" % f)
	var b: float = lost.call(back)
	check(is_equal_approx(b, 100.0), "a blow from behind does all of it (%.0f)" % b)
	check(m.open_t > 0.0, "and opens the guard")
	var f2: float = lost.call(front)
	check(is_equal_approx(f2, 40.0), "the guard closes again once it recovers (%.0f)" % f2)
	m.open_t = 0.0
	var a: float = lost.call(front, true)
	check(is_equal_approx(a, 100.0) and m.open_t > 0.0, "an art, spell or arrow goes through and opens it (%.0f)" % a)
	var hp: float = m.stats.hp
	m.stagger = 0.0
	m.state = "chase"
	m.take_hit(100.0, false, front, "slash", 1.0)
	check(is_equal_approx(hp - m.stats.hp, 100.0), "while open, frontal blows land fully (%.0f)" % (hp - m.stats.hp))
	m.open_t = 0.0
	m.atk_t = 0.1
	var sw: float = lost.call(front)
	check(is_equal_approx(sw, 100.0), "the shield is down while it swings (%.0f)" % sw)
	m.atk_t = -1.0
	# the real paths: a combo hit is guarded, a spell's is not
	m.open_t = 0.0
	m.stagger = 0.0
	m.state = "chase"
	m.got.clear()
	p.lock_target = m
	var before: float = m.stats.hp
	p._hit(m, 1.0, 0.0, 0.0, "slash")
	var combo: float = before - m.stats.hp
	m.open_t = 0.0
	m.stagger = 0.0
	before = m.stats.hp
	p._hit(m, 1.0, 0.0, 0.0, "fire", 0.0, "spell")
	check(m.open_t > 0.0, "a spell from the player opens the guard")
	check(combo < float(m.got[0][0]) * 0.6, "a plain blow from the player is guarded (lost %.0f of %.0f)" % [combo, m.got[0][0]])
	m.queue_free()
	await frames(3)

func lead() -> void:
	print("\n-- the hobgoblin leads")
	await ready_up("swordsman", 10)
	p.global_position = base + Vector3(0, 0, 60.0)
	p.god = true
	var h := live("hobgoblin", base + Vector3(0, 0, -20.0))
	var near := live("goblin", base + Vector3(6.0, 0, -20.0))
	var far := live("goblin", base + Vector3(20.0, 0, -20.0))
	var wolf := live("wolf", base + Vector3(-5.0, 0, -20.0))
	for m in [h, near, far, wolf]:
		m.target = m.global_position
		m.wait = 100.0
	await game_wait(1.0)
	check(near.buff_t > 0.0, "a goblin 6 m from a hobgoblin is spurred on")
	check(far.buff_t <= 0.0 and wolf.buff_t <= 0.0, "not one 20 m off, and not a wolf")
	near.atk_kind = ""
	check(is_equal_approx(near._power(), 1.1 * 1.15), "it hits 15%% harder (%.2f)" % near._power())
	h.take_hit(1.0e6, false, h.global_position + Vector3(0, 0, 3.0), "slash", 1.0)
	await game_wait(0.5)
	check(near.buff_t <= 0.0 and is_equal_approx(near._power(), 1.1), "the buff goes when the hobgoblin dies")
	p.god = false
	for m in [h, near, far, wolf]:
		m.queue_free()
	await frames(3)

# ---------- the orc ----------

# one orc blow of `how` at a player who is holding block (or not); returns {lost (share of max HP), sp}
func orc_blow(how: String, hold_block: bool, parry: bool) -> Dictionary:
	await level_of("swordsman", 12)                    # a grown character: the stamina a block costs matches his
	var m := live("orc", base + Vector3(0, 0, -2.6))
	m.stats.gear_crit = -1.0                           # no lucky blows: the shares are compared with each other
	p.lock_target = m
	m.state = "chase"
	m.atk_cd = 100.0
	if hold_block:
		Input.action_press("block")
		await frames(30)
	p.stats.sp = p.stats.max_sp()
	var hp: float = p.stats.hp
	m._start_attack(p, how)
	if parry:
		await until(func() -> bool: return m.atk_t >= m.atk_strike - 0.12)
		Input.action_press("block")
	await until(func() -> bool: return m.atk_hit)
	await frames(2)
	var out := {"lost": (hp - p.stats.hp) / p.stats.max_hp(), "sp": p.stats.sp, "stagger": m.stagger}
	Input.action_release("block")
	m.queue_free()
	await frames(5)
	return out

# the guard's ordinary branch, by its own sums: a blow of 20 costs 1.5 times that in stamina and lets a fifth through
func ordinary_guard() -> void:
	await level_of("swordsman", 12)
	var m := still("orc", base + Vector3(0, 0, -2.6))
	p.lock_target = m
	Input.action_press("block")
	await frames(30)
	p.stats.sp = p.stats.max_sp()
	var hp: float = p.stats.hp
	var sp: float = p.stats.sp
	p.take_hit(20.0, false, m.global_position, m)
	var cost: float = 20.0 * 1.5 * p.stats.block_cost() * p.block_mult()
	var through: float = maxf(1.0, roundf(p.blocked_damage(20.0) * Classes.guard("swordsman"))) if Classes.guard("swordsman") < 1.0 else p.blocked_damage(20.0)
	check(is_equal_approx(sp - p.stats.sp, cost) and is_equal_approx(hp - p.stats.hp, through) and p.knock_t <= 0.0,
		"a held guard pays %.0f stamina and lets %.0f through, not thrown (paid %.0f, lost %.0f)" % [cost, through, sp - p.stats.sp, hp - p.stats.hp])
	Input.action_release("block")
	m.queue_free()
	await frames(5)

func orc_blows() -> void:
	print("\n-- the orc's heavy blow and rage")
	var open: Dictionary = await orc_blow("heavy", false, false)
	var held: Dictionary = await orc_blow("heavy", true, false)
	var plain: Dictionary = await orc_blow("", true, false)
	var parried: Dictionary = await orc_blow("heavy", false, true)
	check(held.lost > 0.6 * open.lost and held.lost > 0.12, "a held block takes nothing off a heavy blow (%.0f%% against %.0f%% open)" % [held.lost * 100.0, open.lost * 100.0])
	check(held.sp <= 1.0, "and empties stamina (%.0f left)" % held.sp)
	check(plain.lost < open.lost * 0.35, "an ordinary blow is blocked as ever (%.0f%%)" % (plain.lost * 100.0))
	await ordinary_guard()
	check(parried.lost == 0.0 and parried.stagger > 0.0, "an exactly timed parry still turns a heavy blow")
	await ready_fight("swordsman", 12)
	var m := live("orc", base + Vector3(0, 0, -2.6))
	m.set_physics_process(false)
	m._start_attack(p, "heavy")
	var calm: float = m.atk_strike
	check(is_equal_approx(calm, 0.7), "the wind-up is 0.7 s (%.2f)" % calm)
	m.atk_t = -1.0
	m._end_attack()
	m.stats.hp = m.stats.max_hp() * 0.31
	m.take_hit(m.stats.max_hp() * 0.02, false, m.global_position + Vector3(0, 0, 3.0))
	check(m.raging, "below 30%% HP it rages")
	m._start_attack(p, "heavy")
	check(is_equal_approx(m.atk_strike, 0.7 / 1.25), "and swings 25%% faster (%.2f s wind-up)" % m.atk_strike)
	m.queue_free()
	await frames(3)

# ---------- the boar ----------

# one charge: the player stands still or steps 4 m aside once it starts to run; returns what happened
func charge_run(step_aside: bool, wall := false) -> Dictionary:
	await ready_fight("swordsman", 5)
	p.stats.hp = p.stats.max_hp()
	var m := live("boar", base + Vector3(0, 0, -10.0))
	m.anger()
	m.charge_cd = 0.0
	var body: StaticBody3D = null
	if wall:
		p.global_position = base + Vector3(0, 0, 1.0)
	var pawed := await until(func() -> bool: return m.charge == "paw", 3.0)
	if wall:
		body = StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(8, 3, 0.6)
		cs.shape = bx
		body.add_child(cs)
		main.add_child(body)
		body.global_position = flat(base + Vector3(0, 0, -5.0)) + Vector3.UP
	var paw_from: Vector3 = m.global_position
	var t0 := clock
	var ran := await until(func() -> bool: return m.charge == "run", 3.0)
	var paw_secs := clock - t0
	var moved_paw: float = m.global_position.distance_to(paw_from)
	var hp: float = p.stats.hp
	var from: Vector3 = m.global_position
	var dir: Vector3 = m.charge_dir
	if step_aside:
		p.global_position += Vector3(4.5, 0, 0)
	var off := 0.0
	var top := 0.0
	while m.charge == "run":
		var d: Vector3 = m.global_position - from
		d.y = 0.0
		off = maxf(off, (d - dir * d.dot(dir)).length())
		top = maxf(top, Vector2(m.velocity.x, m.velocity.z).length())
		await physics_frame
	var run_len := Vector2(m.global_position.x - from.x, m.global_position.z - from.z).length()
	var out := {"pawed": pawed, "ran": ran, "paw_secs": paw_secs, "moved_paw": moved_paw, "off": off, "len": run_len, "speed": top,
		"daze": m.daze_t, "lost": hp - p.stats.hp, "knock": p.knock_t}
	m.queue_free()
	if body != null:
		body.queue_free()
	await frames(5)
	return out

func boar_charge() -> void:
	print("\n-- the boar's charge")
	var miss: Dictionary = await charge_run(true)
	check(miss.pawed and miss.ran and absf(miss.paw_secs - 0.6) < 0.1 and miss.moved_paw < 0.3, "it stops and paws 0.6 s (%.2f s, moved %.2f m)" % [miss.paw_secs, miss.moved_paw])
	check(miss.off < 0.4 and miss.speed > 9.0, "then runs straight at %.1f m/s without steering (%.2f m off the line)" % [miss.speed, miss.off])
	check(miss.len <= 16.6 and miss.len > 8.0, "for up to 16 m (%.1f)" % miss.len)
	check(miss.daze > 0.9 and miss.lost == 0.0, "a miss leaves it dazed 1.2 s (%.2f) and hurts nobody" % miss.daze)
	var hit: Dictionary = await charge_run(false)
	check(hit.lost > 0.0 and hit.knock > 0.0 and hit.daze <= 0.0, "a hit hurts (%.0f HP), throws you, and no daze" % hit.lost)
	var w: Dictionary = await charge_run(false, true)
	check(w.len < 6.0 and w.daze > 0.9 and w.lost == 0.0, "into a wall: stops short (%.1f m) and is dazed" % w.len)

# ---------- the Hill Giant ----------

func giant() -> void:
	print("\n-- the Hill Giant")
	var lost := []
	for d in [5.0, 8.0]:
		await ready_fight("swordsman", 14)
		var m := still("hill_giant", base + Vector3(0, 0, -d))
		m.atk_kind = "slam"
		var hp: float = p.stats.hp
		m._slam()
		lost.append((hp - p.stats.hp) / p.stats.max_hp())
		m.queue_free()
		await frames(3)
	check(lost[0] > 0.0 and lost[1] == 0.0, "the slam hits at 5 m (%.0f%%) and not at 8 m" % (lost[0] * 100.0))
	await ready_fight("swordsman", 14)
	var g := live("hill_giant", base + Vector3(0, 0, -5.0))
	g.anger()
	g.slam_cd = 0.0
	var started := await until(func() -> bool: return g.atk_kind == "slam", 4.0)
	check(started and g.ring != null and is_instance_valid(g.ring), "it slams when you are in the ring, with a ring on the ground")
	var t0 := clock
	var hp0: float = p.stats.hp
	await until(func() -> bool: return g.atk_t >= 0.7, 2.0)
	var head := bone_y(g, "Head")
	var up := [bone_y(g, "LeftHand"), bone_y(g, "RightHand")]
	check(up[0] > head + 0.3 and up[1] > head + 0.3, "both arms go up over his head (hands %.1f and %.1f m, head %.1f)" % [up[0], up[1], head])
	await until(func() -> bool: return g.atk_hit, 3.0)
	await process_frame
	var down := [bone_y(g, "LeftHand"), bone_y(g, "RightHand")]
	check(down[0] < up[0] - 2.5 and down[1] < up[1] - 2.5, "and come down to the ground side (hands %.1f and %.1f m)" % [down[0], down[1]])
	check(minf(bone_y(g, "LeftFoot"), bone_y(g, "RightFoot")) < 0.6, "his feet stay on the ground")
	check(clock - t0 > 0.85 and clock - t0 < 1.15, "after a 1 s tell (%.2f s)" % (clock - t0))
	check(p.stats.hp < hp0 and p.knock_t > 0.5, "and knocks you down")
	await until(func() -> bool: return g.atk_t < 0.0, 3.0)
	await frames(3)
	check(g.ring == null, "the ring goes after it")
	# below half: boulders from range (the same giant: ready_up would free him)
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.knock_t = 0.0
	p.hurt_stun = 0.0
	p.dead_t = -1.0
	p.stats.full()
	g.global_position = flat(base + Vector3(0, 0, -16.0))
	g.home = g.global_position
	g.stats.hp = g.stats.max_hp() * 0.4
	g.boulder_cd = 0.0
	g.slam_cd = 100.0
	g.atk_cd = 0.0
	g.atk_t = -1.0
	var thrown := await until(func() -> bool: return g.atk_kind == "boulder", 3.0)
	await until(func() -> bool: return g.atk_hit, 3.0)
	var rocks := main.get_children().filter(func(n): return n.get_script() == Monster.Boulder)
	check(thrown and rocks.size() == 1, "below half health it throws a boulder")
	var hp1: float = p.stats.hp
	await game_wait(2.0)
	check(p.stats.hp < hp1, "which lands on a still target (%.0f HP)" % (hp1 - p.stats.hp))
	check(main.get_children().filter(func(n): return n.get_script() == Monster.Boulder).is_empty(), "and is gone afterwards")
	g.queue_free()
	await frames(5)
	# the leash: dragged 45 m from his spot he fights on; past it he goes home and heals
	await ready_fight("swordsman", 14)
	p.god = false
	var far := live("hill_giant", base + Vector3(0, 0, -5.0))
	far.anger()
	far.stats.hp = far.stats.max_hp() * 0.6
	far.home = far.global_position + Vector3(0, 0, -45.0)
	await frames(20)
	check(far.state == "chase" and far.stats.hp < far.stats.max_hp() * 0.7, "45 m from his spot he is still in the fight")
	far.home = far.global_position + Vector3(0, 0, -65.0)
	await frames(20)
	check(far.state != "chase", "65 m from it he turns back")
	far.queue_free()
	await frames(5)

func bone_y(m: Node3D, bone: String) -> float:
	var sk: Skeleton3D = m.skel
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin).y - m.global_position.y

# his bar and name plate keep off the HUD and off each other, wherever on screen they come to
func giant_plate() -> void:
	await ready_fight("swordsman", 14)
	p.god = false
	var g := still("hill_giant", base + Vector3(0, 0, -16.0))
	g.bar_t = 1.0e6
	var bad := []
	var seen := 0
	for yaw in [-0.9, -0.55, -0.3, 0.0, 0.3, 0.55, 0.9]:
		for pitch in [-0.35, -0.1, 0.15, 0.4]:
			p.yaw = yaw
			p.pitch = pitch
			for i in 20:                                     # it stands (no AI), but its bar and plate are placed as ever
				await physics_frame
				g._locomote(1.0 / 60.0, Vector3.ZERO, 0.0)
			var cam := root.get_camera_3d()
			var panels: Array = main.hud_node.ui_rects().values()
			var br: Rect2 = g.bar_rect(cam) if g.bar.visible else Rect2()
			var lr: Rect2 = Screen.label_rect(cam, g.name_lbl) if g.name_lbl.visible else Rect2()
			var on := Rect2(Vector2.ZERO, root.get_visible_rect().size)
			if lr.has_area() and lr.intersects(on):
				seen += 1
				if not Screen.clear(lr, panels):
					bad.append("plate on the HUD at %.2f %.2f" % [yaw, pitch])
			if br.has_area() and br.intersects(on) and not Screen.clear(br, panels):
				bad.append("bar on the HUD at %.2f %.2f" % [yaw, pitch])
			if br.has_area() and lr.has_area() and br.intersects(lr):
				bad.append("bar through the name at %.2f %.2f" % [yaw, pitch])
	check(seen > 4 and bad.is_empty(), "the giant's bar and plate keep off the HUD and each other (%d views) %s" % [seen, str(bad.slice(0, 4))])
	# close up with both arms and the club overhead: the bar must stay whole on the screen
	bad = []
	seen = 0
	g.global_position = flat(base + Vector3(0, 0, -8.0))
	g._start_attack(p, "slam")
	g.atk_t = 0.6 * g.atk_strike
	for yaw in [-0.3, 0.0, 0.3]:
		for pitch in [-0.35, -0.12, 0.1, 0.3]:
			p.yaw = yaw
			p.pitch = pitch
			for i in 20:
				await physics_frame
				g._locomote(1.0 / 60.0, Vector3.ZERO, 0.0)
			var cam := root.get_camera_3d()
			var on := Rect2(Vector2.ZERO, root.get_visible_rect().size)
			var panels: Array = main.hud_node.ui_rects().values()
			seen += 1
			if g.raise_w < 0.9 or not g.bar.visible:
				bad.append("no bar at %.2f %.2f (raise %.1f)" % [yaw, pitch, g.raise_w])
				continue
			var br: Rect2 = g.bar_rect(cam)
			if not on.encloses(br) or not Screen.clear(br, panels):
				bad.append("bar %s at %.2f %.2f" % [br, yaw, pitch])
			if g.name_lbl.visible:
				var lr: Rect2 = Screen.label_rect(cam, g.name_lbl)
				if not on.encloses(lr) or not Screen.clear(lr, panels) or lr.intersects(br):
					bad.append("plate %s at %.2f %.2f" % [lr, yaw, pitch])
	check(bad.is_empty(), "arms raised 8 m off: the bar and plate stay on screen and off the HUD (%d views) %s" % [seen, str(bad.slice(0, 4))])
	g.queue_free()
	await frames(5)

# ---------- the archer ----------

func archer_ai() -> void:
	print("\n-- the goblin archer")
	await ready_fight("swordsman", 6)
	var m := live("goblin_archer", base + Vector3(0, 0, -3.0))
	m.anger()
	var d0: float = m.global_position.distance_to(p.global_position)
	await game_wait(4.0)
	check(m.global_position.distance_to(p.global_position) > maxf(d0 + 2.0, 7.0), "it backs off from a close foe (%.1f m)" % m.global_position.distance_to(p.global_position))
	m.global_position = flat(base + Vector3(0, 0, -10.0))
	m.home = m.global_position
	m.atk_cd = 0.0
	var hp: float = p.stats.hp
	var shot := await until(func() -> bool: return m.atk_kind == "shot" and m.atk_hit, 5.0)
	var arrows_out := main.get_children().filter(func(n): return n.get("kind") == "arrow" and n.has_method("launch"))
	check(shot and arrows_out.size() >= 1, "it looses an arrow from 10 m")
	await game_wait(1.0)
	check(p.stats.hp < hp, "which hits (%.0f HP)" % (hp - p.stats.hp))
	m.queue_free()
	await frames(5)

# ---------- as partners ----------

func partners() -> void:
	print("\n-- as partners")
	for k in ["boar", "hobgoblin", "goblin_archer", "orc"]:
		await ready_up("tamer", 14)
		p.partner_data = {"kind": k, "level": int(LEVEL[k]), "seed": 3}
		p.partner = Tamer.spawn(p, p.partner_data)
		var m := dummy("goblin", ahead(3.0))
		p.lock_target = m
		p.last_hit = m
		p.last_hit_t = Time.get_ticks_msec() * 0.001
		await until(func() -> bool: return m.got.size() > 0, 6.0)
		check(Tamer.valid(p.partner) and m.got.size() > 0 and not p.partner.guarding(), "a %s partner fights beside you" % k)
		p.partner.queue_free()
		p.partner = null
		p.partner_data = {}
		m.queue_free()
		await frames(5)

# ---------- tuning ----------

# seconds for the Swordsman's combo to take all of `kind`'s real HP (real defence and resistances)
func ttk(kind: String, lv: int) -> float:
	await level_of("swordsman", lv)
	var ref := Monster.new()
	main.add_child(ref)
	ref.setup(kind, ahead(40.0), 5)
	var r: float = float(ref.radius)
	var m := dummy(kind, ahead(maxf(2.0, r + 1.1)))
	m.stats.base = ref.stats.base.duplicate()
	m.stats.resist = ref.stats.resist.duplicate()
	m.stats.hp = ref.stats.max_hp()
	ref.queue_free()
	m.state = "chase"                                    # facing the player, shield up
	await frames(20)
	p.lock_target = m
	p.stats.full()
	seed(4321)
	var t0 := clock
	while m.alive() and clock - t0 < 180.0:
		p.stats.hp = p.stats.max_hp()
		m.state = "chase"
		await tap(KEY_F, 3)
		await frames(2)
	var took := clock - t0
	m.queue_free()
	p.lock_target = null
	await frames(10)
	return took

# the share of a level-matched Swordsman's HP one blow takes (guard and defence included)
func blow_pct(kind: String, lv: int, mult: float, type := "blunt", cls := "swordsman") -> float:
	await level_of(cls, lv)
	var m := Monster.new()
	main.add_child(m)
	m.setup(kind, ahead(40.0), 5)
	seed(17)
	var sum := 0.0
	for i in 40:
		p.stats.full()
		p.iframe = 0.0
		p.poise_t = 99.0
		var roll: Array = Stats.roll(m.stats, p.stats, mult, type)
		var hp: float = p.stats.hp
		p.take_hit(float(roll[0]), false, p.global_position + Vector3(0, 0, -2))
		sum += (hp - p.stats.hp) / p.stats.max_hp()
	m.queue_free()
	await frames(3)
	return sum / 40.0

func band(name: String, v: float, lo: float, hi: float, unit := "") -> void:
	check(v >= lo and v <= hi, "%s is %.0f-%.0f%s (%.1f%s)" % [name, lo, hi, unit, v, unit])

func tuning() -> void:
	print("\n-- tuning")
	var bands := {"boar": [4.0, 7.0], "hobgoblin": [8.0, 13.0], "orc": [11.0, 17.0], "hill_giant": [45.0, 80.0]}
	var rows := []
	for k in ["boar", "hobgoblin", "orc", "hill_giant", "goblin_archer"]:
		var lv: int = LEVEL[k]
		var spec: Dictionary = Monster.KINDS[k]
		var t: float = await ttk(k, lv)
		var hit: float = await blow_pct(k, lv, float(spec.mult), "pierce" if k == "goblin_archer" else "blunt") * 100.0
		var st := Stats.new(lv, spec.st)
		var hp := st.max_hp() + float(spec.get("hp_extra", 0.0))
		var row := "  %-13s Lv%-2d HP %5.0f  TTK %6.1f s  blow %4.1f%%" % [k, lv, hp, t, hit]
		if bands.has(k):
			band("%s time to kill" % k, t, bands[k][0], bands[k][1], " s")
		band("%s ordinary blow" % k, hit, 8.0, 15.0, "%")
		if k == "orc":
			var h: float = await blow_pct(k, lv, float(spec.mult) * float(spec.heavy.mult)) * 100.0
			row += "  heavy %4.1f%%" % h
			band("orc heavy blow", h, 18.0, 25.0, "%")
		if k == "boar":
			var c: float = await blow_pct(k, lv, float(spec.mult) * float(spec.charge.mult)) * 100.0
			row += "  charge %4.1f%%" % c
		if k == "hill_giant":
			var s: float = await blow_pct(k, lv, float(spec.slam.mult)) * 100.0
			var b: float = await blow_pct(k, lv, float(spec.boulder.mult)) * 100.0
			row += "  slam %4.1f%%  boulder %4.1f%%" % [s, b]
			band("giant slam", s, 25.0, 35.0, "%")
		if k != "hill_giant":                              # stage B 8a: a grown Mage of the kind's level lives through two of its ordinary blows
			var mg: float = await blow_pct(k, lv, float(spec.mult), "pierce" if k == "goblin_archer" else "blunt", "mage") * 100.0
			row += "  mage %4.1f%%" % mg
			check(mg < 50.0, "a grown Mage survives 2 ordinary %s blows (%.1f%% each)" % [k, mg])
		rows.append(row)
	print("\nTUNING (Swordsman at the kind's level, grown stats; share of his HP)")
	for r in rows:
		print(r)

# ---------- ranged bots ----------

func level_of(cls: String, lv: int) -> void:
	await ready_fight(cls, lv)
	var main_stats: Array = Classes.info(cls).main
	var b := {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4}
	for i in lv - 1:
		for k in Classes.info(cls).growth:
			b[k] += int(Classes.info(cls).growth[k])
		b[main_stats[0]] += 2
		b[main_stats[1]] += 1
	p.stats.base = b
	p.stats.full()
	p.cheat = ""
	await frames(5)

func keys_up() -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_R, KEY_1, KEY_2, KEY_3, KEY_4]:
		key(k, false)

# run a wide circle round the start, so a slow foe trails behind instead of cornering him (keys are read against
# the locked-on facing: W is toward the foe, D to its right)
func kite(m: Node3D, run: bool) -> void:
	var out: Vector2 = Vector2(p.global_position.x - base.x, p.global_position.z - base.z)
	var to: Vector3 = base + Vector3(cos(out.angle() + 0.6), 0, sin(out.angle() + 0.6)) * 20.0 - p.global_position
	var v := Vector2(to.x, to.z).normalized()
	var f := Vector2(m.global_position.x - p.global_position.x, m.global_position.z - p.global_position.z).normalized()
	var r := Vector2(-f.y, f.x)
	key(KEY_W, run and v.dot(f) > 0.38)
	key(KEY_S, run and v.dot(f) < -0.38)
	key(KEY_D, run and v.dot(r) > 0.38)
	key(KEY_A, run and v.dot(r) < -0.38)

# roll out of a falling boulder's ring
func clear_of_rocks() -> void:
	for stone in main.get_children():
		if is_instance_valid(stone) and stone.get_script() == Monster.Boulder and stone.t > stone.SECS - 0.25 and Vector2(stone.to.x - p.global_position.x, stone.to.z - p.global_position.z).length() < stone.R + 0.4:
			await tap(KEY_R, 3)

func fight(cls: String, kind: String, sd: int, limit: float) -> Dictionary:
	await level_of(cls, int(LEVEL.get(kind, Monster.KINDS[kind].lv)))
	seed(sd)
	var m := live(kind, flat(ahead(11.0)), sd)
	m.anger()
	await frames(10)
	var t0 := clock
	var shooting := false
	var keep := 14.0 if kind == "hill_giant" else 8.0
	var hp_end := [1.0]                                     # his HP while the foe still lives: the kill's XP can level the bot up, which heals it
	var sample := func():
		if is_instance_valid(m) and m.alive():
			hp_end[0] = maxf(p.stats.hp, 0.0) / p.stats.max_hp()
	physics_frame.connect(sample)
	while clock - t0 < limit:
		await physics_frame
		if p.dead_t >= 0.0 or not m.alive():
			break
		for n in get_nodes_in_group("monsters"):      # the world's own beasts (a yeti lives close by) would join in
			if n != m and n.process_mode != Node.PROCESS_MODE_DISABLED:
				n.process_mode = Node.PROCESS_MODE_DISABLED
		p.lock_target = m
		var d: float = Vector2(m.global_position.x - p.global_position.x, m.global_position.z - p.global_position.z).length() - float(m.radius)
		var slam: bool = m.atk_kind == "slam" and m.atk_t >= 0.0 and m.atk_t < m.atk_strike
		var charging: bool = m.charge != ""
		var rock: bool = m.atk_kind == "boulder"
		match cls:
			"swordsman":
				key(KEY_W, d > 1.4 and not slam)
				key(KEY_S, slam and d < 5.0)                    # out of the ring
				key(KEY_A, (charging and m.charge == "run") or rock)
				# a player rolls through the giant's blows as they land (i-frames), and hits between them
				var dodge: bool = kind == "hill_giant" and m.atk_t >= m.atk_strike - 0.18 and m.atk_t < m.atk_strike and m.atk_kind != "boulder" and d < 5.0 and not m.atk_hit
				# and keeps stamina back for the next roll rather than swinging it all away
				# (and starts no new swing once a blow is on its way: a swing cannot be rolled out of before it lands)
				var spare: bool = kind != "hill_giant" or (p.stats.sp > 45.0 and not (m.atk_t >= 0.0 and m.atk_t < m.atk_strike))
				if dodge:
					key(KEY_W, false)
					key(KEY_S, true)
					await tap(KEY_R, 3)
				elif d < 3.0 and not slam and spare:
					await tap(KEY_F, 3)
				await frames(2)
			"archer":
				var room: bool = p.global_position.distance_to(base) < 30.0     # circle rather than drag it past its leash
				if kind != "hill_giant":
					key(KEY_S, (d < keep or slam) and room)
					key(KEY_A, d < keep or slam or rock or charging)
				var abar: Array = p.arts_bar()                   # a real archer uses his arts too
				for i in abar.size():
					if str(abar[i][0]) in ["multishot", "pinning_shot"] and not shooting and p.atk_t < 0.0 and float(p.art_cd.get(abar[i][0], 0.0)) <= 0.0 and p.stats.mp >= p.art_mp(abar[i][1]):
						await tap((KEY_1 + i) as Key, 2)
						break
				if kind == "hill_giant":                          # the same wide circle and roll out of the ring as the mage's
					kite(m, d < keep or slam)
					await clear_of_rocks()
					if m.atk_t >= m.atk_strike - 0.18 and m.atk_t < m.atk_strike and m.atk_kind != "boulder" and d < 6.0 and not m.atk_hit:
						key(KEY_F, false)                 # the draw is given up: roll through the blow, as the sword and the mage do
						shooting = false
						await tap(KEY_R, 3)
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
				if kind == "hill_giant":
					kite(m, d < keep)
					await clear_of_rocks()
				else:
					key(KEY_S, d < keep)
					key(KEY_A, d < keep or charging)
				var bar: Array = p.arts_bar()
				var cast_slot := -1
				for id in ["ice_lance", "fire_bolt"]:
					for i in bar.size():
						if cast_slot < 0 and bar[i][0] == id and float(p.art_cd.get(id, 0.0)) <= 0.0 and p.stats.mp >= p.art_mp(bar[i][1]):
							cast_slot = i
				if kind == "hill_giant" and m.atk_t >= m.atk_strike - 0.18 and m.atk_t < m.atk_strike and m.atk_kind != "boulder" and d < 6.0 and not m.atk_hit:
					await tap(KEY_R, 3)                       # roll through the blow, as the sword does
				# never rooted within his reach, nor while a rock is on the way
				var rocks: bool = kind == "hill_giant" and (m.atk_kind == "boulder" and m.atk_t >= 0.0 or main.get_children().any(func(n: Node) -> bool: return n.get_script() == Monster.Boulder))
				if cast_slot >= 0 and p.atk_t < 0.0 and p.cast.is_empty() and (kind != "hill_giant" or d > 9.0) and not rocks:
					await tap((KEY_1 + cast_slot) as Key, 2)
				elif cast_slot < 0 and p.atk_t < 0.0 and d < 2.0:
					await tap(KEY_F, 3)                       # out of MP: the staff
				await frames(2)
	keys_up()
	physics_frame.disconnect(sample)
	var win: bool = p.dead_t < 0.0 and not m.alive()
	var out := {"win": win, "secs": clock - t0, "hp": float(hp_end[0]) if p.dead_t < 0.0 else 0.0,
		"left": maxf(m.stats.hp, 0.0) / m.stats.max_hp()}
	m.queue_free()
	for n in main.get_children():
		if n.get_script() == Monster.Boulder:
			n.queue_free()
	p.dead_t = -1.0
	p.lock_target = null
	await frames(10)
	return out

func ranged(pick: String, fights: String) -> void:
	print("\n-- ranged bots (the kind's level, starter gear)")
	var cases := []
	for k in ["boar", "hobgoblin", "orc", "goblin_archer"]:
		for c in ["archer", "mage"]:
			cases.append([c, k, FIGHTS, 300.0])
	for c in ["swordsman", "archer", "mage"]:
		cases.append([c, "hill_giant", 2, 300.0])
	var rows := []
	var span := fights.split("-", false)
	for e in cases:
		if pick != "" and not pick.split(" ").has("%s:%s" % [e[0], e[1]]):
			continue
		var wins := 0
		var secs := 0.0
		var hp := 0.0
		var left := 0.0
		var first := 0
		var last: int = int(e[2]) - 1
		if span.size() == 2:
			first = mini(int(span[0]), last)
			last = mini(int(span[1]), last)
		var n := last - first + 1
		for i in range(first, last + 1):
			var r: Dictionary = await fight(str(e[0]), str(e[1]), 100 + i * 7, float(e[3]))
			wins += 1 if r.win else 0
			secs += float(r.secs) / n
			hp += float(r.hp) / n
			left += float(r.left) / n
		rows.append("  %-9s %-13s %d/%d wins  %5.1f s  %3.0f%% HP left  (foe %3.0f%%)" % [e[0], e[1], wins, n, secs, hp * 100.0, left * 100.0])
		print(rows.back())
		check(wins == n, "%s beats a %s at its level (%d of %d)" % [e[0], e[1], wins, n])
	print("\nRANGED (%d fights a case)" % FIGHTS)
	for r in rows:
		print(r)
