extends SceneTree
# Needs a window
# Windowed, real keys: the Warrior's and the Knight's arts (1, 2, 3) against spawned enemies on the south road.
# Warrior: Power Slash (big hit, cooldown), Whirlwind (hits all round), War Cry (attack buff, enemies turn); a second press
# during the cooldown does nothing. Knight: Shield Bash (stuns), Parry Counter (a bite is answered, no damage), Rally (defence
# buff, healing). Run: godot --path godot -s res://tests/artstest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://arts"
var fails := 0
var main: Node
var p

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

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await wait(0.06)
	var u := InputEventKey.new()
	u.keycode = k
	u.physical_keycode = k
	u.pressed = false
	Input.parse_input_event(u)

func spawn(kind: String, at: Vector3, vit := 30) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func face(at: Vector3) -> void:
	var d: Vector3 = at - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = -0.2

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	# ---- Swordsman ----
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.full()
	await clear()
	p.global_position = base
	var g1 := spawn("goblin", base + Vector3(0, 0, -2.2))
	face(g1.global_position)
	await wait(0.6)
	var hp1: float = g1.stats.hp
	var sp0: float = p.stats.sp
	await tap(KEY_1)
	await wait(0.4)
	await shot("01_power_slash")
	await wait(0.5)
	print("power slash: goblin %d -> %d, sp %d -> %d" % [hp1, g1.stats.hp, sp0, p.stats.sp])
	check(g1.stats.hp < hp1 - 15.0 and p.stats.sp < sp0 and p.art_cd.get("power_slash", 0.0) > 2.0, "Power Slash hits hard, costs stamina (it regenerates meanwhile), goes on cooldown")
	var hp1b: float = g1.stats.hp
	await tap(KEY_1)
	await wait(0.6)
	check(g1.stats.hp >= hp1b - 0.5 or not is_instance_valid(g1), "pressing it again during the cooldown does nothing")
	await shot("02_hotbar_cooldown")
	await clear()
	p.stats.full()
	p.global_position = base
	var ring := []
	for k in 4:
		ring.append(spawn("goblin", base + Basis(Vector3.UP, k * PI * 0.5) * Vector3(0, 0, -1.9)))
	face(ring[0].global_position)
	await wait(0.6)
	var hps := []
	for m in ring:
		hps.append(m.stats.hp)
	await tap(KEY_2)
	await wait(0.55)
	await shot("03_whirlwind")
	await wait(0.8)
	var n_hit := 0
	for i in ring.size():
		if not is_instance_valid(ring[i]) or ring[i].stats.hp < hps[i]:
			n_hit += 1
	check(n_hit >= 3, "Whirlwind hits all round (%d of 4)" % n_hit)
	p.stats.full()
	await wait(0.4)
	await tap(KEY_3)
	await wait(0.25)
	await shot("04_war_cry")
	var chasing := 0
	for m in ring:
		if is_instance_valid(m) and m.state == "chase":
			chasing += 1
	check(is_equal_approx(p.stats.atk_buff, 1.3) and chasing >= 2, "War Cry: +30%% attack, enemies turn on you (%d)" % chasing)
	# ---- Guardian (Swordsman upgrade: its arts on 4-6) ----
	await clear()
	p.stats.set_class("guardian")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	var g2 := spawn("goblin", base + Vector3(0, 0, -1.7))
	face(g2.global_position)
	await wait(0.6)
	await tap(KEY_4)
	await wait(0.35)
	await shot("05_shield_bash")
	check(g2.stagger > 0.4, "Shield Bash stuns (stagger %.2f)" % g2.stagger)
	await clear()
	p.stats.full()
	p.global_position = base
	var w := spawn("wolf", base + Vector3(0, 0, -1.6), 25)
	w.state = "chase"
	w.aggro = true
	face(w.global_position)
	var countered := false
	for tries in 3:
		var t0 := Time.get_ticks_msec()
		while w.atk_t < 0.0 and Time.get_ticks_msec() - t0 < 5000:
			await process_frame
		await tap(KEY_5)
		var hpb: float = p.stats.hp
		var hw: float = w.stats.hp
		await wait(0.9)
		if w.stats.hp < hw and p.stats.hp >= hpb - 0.5:
			countered = true
			await shot("06_parry_counter")
			break
		await wait(6.2)
	check(countered, "Parry Counter turns the bite and strikes back")
	await clear()                                         # no wolf biting during the healing check
	p.stats.hp = p.stats.max_hp() * 0.5
	await wait(0.6)
	await tap(KEY_6)
	await wait(0.3)
	await shot("07_rally")
	var h0: float = p.stats.hp
	await wait(1.5)
	check(is_equal_approx(p.stats.def_buff, 1.4) and p.stats.hp > h0, "Rally: +40% defence and healing")
	# ---- Mage ----
	await clear()
	p.stats.set_class("mage")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	var t1 := spawn("goblin", base + Vector3(0, 0, -6.0))
	var t2 := spawn("goblin", base + Vector3(2.0, 0, -7.0))
	var t3 := spawn("goblin", base + Vector3(-2.0, 0, -7.0))
	face(t1.global_position)
	await wait(0.6)
	var h1: float = t1.stats.hp
	await tap(KEY_1)
	await wait(0.18)
	await shot("08_fire_bolt")
	await wait(0.5)
	check(t1.stats.hp < h1 and t1.burn_t > 0.0, "Fire Bolt flies, hits and sets the goblin burning")
	p.stats.hp = p.stats.max_hp()                         # three goblins can kill the mage here, and every check after it would fail
	await wait(1.4)
	p.stats.hp = p.stats.max_hp()
	var h1b: float = t1.stats.hp
	await tap(KEY_2)
	await wait(0.6)
	check(t1.slow_t > 0.0 or t2.slow_t > 0.0 or t3.slow_t > 0.0, "Ice Lance hits and chills (slowed): the first goblin in its path")
	await shot("09_ice_lance")
	var hs := [t1.stats.hp, t2.stats.hp, t3.stats.hp]
	await tap(KEY_3)
	await wait(0.12)
	await shot("10_thunder")
	await wait(0.4)
	var zapped := 0
	for i in 3:
		if [t1, t2, t3][i].stats.hp < hs[i]:
			zapped += 1
	check(zapped >= 2, "Thunder strikes and leaps (%d of 3)" % zapped)
	# ---- Acolyte ----
	await clear()
	p.stats.set_class("acolyte")
	p.equip_class()
	p.stats.full()
	p.stats.hp = p.stats.max_hp() * 0.4
	p.global_position = base
	await wait(0.5)
	var hh: float = p.stats.hp
	await tap(KEY_1)
	await wait(0.3)
	await shot("11_heal")
	check(p.stats.hp > hh + p.stats.max_hp() * 0.3, "Heal restores over 30%% (%d -> %d)" % [hh, p.stats.hp])
	await tap(KEY_2)
	await wait(0.6)                                    # Barrier is a tier-2 cast now (0.35 s)
	var w2 := spawn("wolf", base + Vector3(0, 0, -1.6), 25)
	w2.state = "chase"
	w2.aggro = true
	var hb: float = p.stats.hp
	var bar0: float = p.barrier_hp
	var t9 := Time.get_ticks_msec()
	while p.barrier_hp >= bar0 and Time.get_ticks_msec() - t9 < 6000:
		await process_frame
	await shot("12_barrier")
	check(bar0 > 0.0 and p.barrier_hp < bar0 and p.stats.hp >= hb - 0.5, "Barrier soaks the bite (hp kept)")
	await clear()
	var s1 := spawn("goblin", base + Vector3(0, 0, -5.0))
	var s2 := spawn("goblin", base + Vector3(1.0, 0, -5.6))
	face(s1.global_position)
	await wait(0.5)
	var sh := [s1.stats.hp, s2.stats.hp]
	await tap(KEY_3)
	await wait(0.15)
	await shot("13_holy_smite")
	await wait(0.3)
	check(s1.stats.hp < sh[0] and s2.stats.hp < sh[1], "Holy Smite hits both goblins around the target")
	# ---- Archer ----
	await clear()
	p.stats.set_class("archer")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	var r1 := spawn("goblin", base + Vector3(0, 0, -5.0))
	var r2 := spawn("goblin", base + Vector3(0, 0, -8.0))
	r1.stagger = 3.0                                      # they stand still, in line
	r2.stagger = 3.0
	face(r1.global_position)
	await wait(0.6)
	var rh := [r1.stats.hp, r2.stats.hp]
	await tap(KEY_1)
	await wait(0.62)
	await shot("14_charged_shot")
	await wait(0.5)
	check(r1.stats.hp < rh[0] and r2.stats.hp < rh[1], "Charged Shot pierces both goblins in its line")
	await clear()
	p.stats.full()
	p.global_position = base
	var fan := []
	for k in 3:
		fan.append(spawn("goblin", base + Basis(Vector3.UP, (k - 1) * deg_to_rad(18.0)) * Vector3(0, 0, -5.0)))
	face(fan[1].global_position)
	await wait(0.6)
	var fh := []
	for m in fan:
		fh.append(m.stats.hp)
	await tap(KEY_2)
	await wait(0.3)
	await shot("15_multishot")
	await wait(0.4)
	var fanned := 0
	for i in 3:
		if fan[i].stats.hp < fh[i]:
			fanned += 1
	check(fanned >= 2, "Multishot fans out (%d of 3 hit)" % fanned)
	await clear()
	p.stats.full()
	p.global_position = base
	face(base + Vector3(0, 0, -5))
	await wait(0.4)
	await tap(KEY_3)
	await wait(0.5)
	var tw := spawn("wolf", base + Vector3(0, 0, -6.0), 25)
	tw.state = "chase"
	tw.aggro = true
	var th: float = tw.stats.hp
	var t5 := Time.get_ticks_msec()
	while p.traps.size() > 0 and Time.get_ticks_msec() - t5 < 5000:
		await process_frame
	await wait(0.1)
	await shot("16_trap")
	check(tw.stats.hp < th and tw.stagger > 1.5, "Trap catches the wolf (held %.1f s)" % tw.stagger)
	# ---- Thief ----
	await clear()
	p.stats.set_class("thief")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	var b1 := spawn("goblin", base + Vector3(0, 0, -5.0))
	b1.yaw = PI                                            # facing the player (towards +z... away from -z)
	face(b1.global_position)
	await wait(0.5)
	var bh: float = b1.stats.hp
	await tap(KEY_1)
	await wait(0.25)
	await shot("17_backstab")
	await wait(0.4)
	var behind: Vector3 = p.global_position - b1.global_position
	var bf := Vector3(sin(b1.yaw), 0, cos(b1.yaw))
	print("backstab: %d -> %d, player at %s rel" % [bh, b1.stats.hp, behind])
	check(b1.stats.hp < bh - 10.0 and p.global_position.distance_to(base) > 3.0, "Backstab steps through the shadows and stabs hard")
	await clear()
	p.stats.full()
	p.global_position = base
	var sw := spawn("wolf", base + Vector3(0, 0, -2.5), 25)
	sw.state = "chase"
	sw.aggro = true
	await wait(0.3)
	await tap(KEY_2)
	await wait(0.8)
	await shot("18_smoke_bomb")
	var hs0: float = p.stats.hp
	await wait(2.5)
	check(sw.blind_t > 0.0 and sw.state != "chase" and p.stats.hp >= hs0 - 0.5, "Smoke Bomb: the wolf loses you and does not bite")
	await clear()
	var gs := spawn("goblin", base + Vector3(0, 0, -1.8))
	face(gs.global_position)
	p.stats.base.LUK = 30                                  # sure to succeed for the test
	var m0: int = p.money
	await wait(0.4)
	await tap(KEY_3)
	await wait(0.3)
	await shot("19_steal")
	check(p.money > m0 and gs.has_meta("stolen"), "Steal lifts gold (%d -> %d)" % [m0, p.money])
	# ---- Monk (Acolyte upgrade: its arts on 4-6) ----
	await clear()
	p.stats.set_class("monk")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	var k1 := spawn("goblin", base + Vector3(0, 0, -1.8), 60)
	face(k1.global_position)
	await wait(0.5)
	var kh: float = k1.stats.hp
	var hits0: int = p.play.hits
	await tap(KEY_4)
	await wait(0.5)
	await shot("20_rush_combo")
	await wait(0.9)
	print("rush: %d hits, goblin %d -> %d" % [p.play.hits - hits0, kh, k1.stats.hp])
	check(p.play.hits - hits0 >= 5 and k1.stats.hp < kh, "Rush Combo lands a flurry (%d hits)" % (p.play.hits - hits0))
	await clear()
	p.stats.full()
	p.global_position = base
	var k2 := spawn("goblin", base + Vector3(0, 0, -6.0))
	face(k2.global_position)
	await wait(0.5)
	var k2h: float = k2.stats.hp
	await tap(KEY_5)
	await wait(0.3)
	await shot("21_ki_blast")
	await wait(0.4)
	check(k2.stats.hp < k2h, "Ki Blast flies and hits")
	await clear()
	p.stats.full()
	p.global_position = base
	var w3 := spawn("wolf", base + Vector3(0, 0, -1.6), 25)
	w3.state = "chase"
	w3.aggro = true
	face(w3.global_position)
	var mc := false
	for tries in 3:
		var t0 := Time.get_ticks_msec()
		while w3.atk_t < 0.0 and Time.get_ticks_msec() - t0 < 5000:
			await process_frame
		await tap(KEY_6)
		var hpb: float = p.stats.hp
		var hw: float = w3.stats.hp
		await wait(0.9)
		if w3.stats.hp < hw and p.stats.hp >= hpb - 0.5:
			mc = true
			await shot("22_counter_stance")
			break
		await wait(7.2)
	check(mc, "Counter Stance turns the bite and answers with a hook")
	await clear()
	p.stats.full()
	var k3 := spawn("goblin", base + Vector3(0, 0, -1.8), 60)
	face(k3.global_position)
	await wait(0.4)
	var k3h: float = k3.stats.hp
	await tap(KEY_F)
	await wait(0.12)
	await shot("23_punch")
	await wait(0.4)
	check(k3.stats.hp < k3h, "Monk basic attack punches")
	var bar: Array = p.arts_bar()
	check(bar.size() == 6 and bar[0][0] == "heal" and bar[3][0] == "rush_combo", "a Monk's hotbar: the Acolyte's arts on 1-3, its own on 4-6")
	await shot("24_monk_hotbar")
	print("arts test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
