extends SceneTree
# Windowed: plays the combat moves with real key presses against freshly spawned (tough) enemies on the open south road:
# mash F (4-hit combo, the finisher launches), hold F (charged spin), plunge from a height, slide kick, parry (G as the
# blow lands) and perfect dodge (R as it lands). Checks each worked and saves screenshots mid-action.
# Run: godot --path godot -s res://tests/combatfx.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://combatfx"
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
	await create_timer(t, true, false, true).timeout       # real seconds, whatever the time scale

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, hold := 0.05) -> void:
	key(k, true)
	await wait(hold)
	key(k, false)

func spawn(kind: String, at: Vector3, tough := true) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	if tough:
		m.stats.base.VIT = 80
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
	p.stats.base.STR = 30                                   # hit hard enough to see the knockback numbers
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	await clear()
	# 1. mash: a 4-hit combo, the finisher launches
	p.global_position = base
	var g := spawn("goblin", base + Vector3(0, 0, -2.6))
	face(g.global_position)
	await wait(0.6)
	var y0: float = g.global_position.y
	var top := y0
	for i in 5:
		await tap(KEY_F)
		await wait(0.16)
		print("  tap ", i, " combo ", p.combo, " kind ", p.atk_kind, " chain ", p.chain_n, " dist ", snappedf(p.global_position.distance_to(g.global_position), 0.01), " sp ", int(p.stats.sp))
		top = maxf(top, g.global_position.y)
		if i == 3:
			await shot("01_combo")
	for i in 20:
		await wait(0.04)
		top = maxf(top, g.global_position.y)
	print("combo: chain ", p.chain_n, "  launch height ", snappedf(top - y0, 0.01))
	check(p.chain_n >= 4, "mashing lands a 4-hit combo (%d hits)" % p.chain_n)
	check(top - y0 > 0.4, "the finisher launches (%.2f m)" % (top - y0))
	await wait(1.0)
	# 2. hold: charged spin hits all round
	await clear()
	p.global_position = base
	var ring := []
	for k in 4:
		ring.append(spawn("goblin", base + Basis(Vector3.UP, k * PI * 0.5) * Vector3(0, 0, -2.0)))
	face(ring[0].global_position)
	await wait(0.6)
	var hp0 := []
	for m in ring:
		hp0.append(m.stats.hp)
	key(KEY_F, true)
	var saw_charge := false
	for i in 40:
		await wait(0.04)
		saw_charge = saw_charge or p.charge_t > 0.0
	await shot("02_charging")
	key(KEY_F, false)
	await wait(0.12)
	await shot("03_spin")
	await wait(0.3)
	var hit_n := 0
	for i in ring.size():
		if not is_instance_valid(ring[i]) or ring[i].stats.hp < hp0[i]:
			hit_n += 1
	check(saw_charge and hit_n >= 3, "holding attack charges a spin that hits all round (%d of 4)" % hit_n)
	await wait(1.0)
	# 3. plunge from a height
	await clear()
	var g2 := spawn("goblin", base + Vector3(0, 0, -1.5))
	var g3 := spawn("goblin", base + Vector3(1.5, 0, -0.5))
	p.global_position = base + Vector3(0, 7.0, 0)
	p.velocity = Vector3.ZERO
	face(g2.global_position)
	await wait(0.15)
	p.stats.full()
	g2.set_physics_process(false)                             # the test is the shockwave and the fall, not their bites
	g3.set_physics_process(false)
	var hpa: float = g2.stats.hp + g3.stats.hp
	key(KEY_F, true)                                        # held in the air: it plunges
	await wait(0.4)
	key(KEY_F, false)
	check(p.plunging or p.global_position.y < base.y + 1.0, "holding attack in the air from a height plunges")
	var landed := false
	for i in 40:
		await wait(0.02)
		if not p.plunging:
			landed = true
			break
	await shot("04_plunge")
	print("plunge: landed ", landed, " hp ", hpa, " -> ", g2.stats.hp + g3.stats.hp, "  player ", p.stats.hp, "/", p.stats.max_hp())
	check(landed and g2.stats.hp + g3.stats.hp < hpa and p.stats.hp >= p.stats.max_hp() - 1.0, "the plunge's shockwave hits both, no fall damage")
	await wait(1.0)
	# 4. slide kick launches
	await clear()
	p.global_position = base + Vector3(0, 0, 14.0)
	var g4 := spawn("goblin", base + Vector3(0, 0, -1.5))
	face(g4.global_position)
	await wait(0.3)
	var y4: float = g4.global_position.y
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	var t6 := Time.get_ticks_msec()
	while p.global_position.distance_to(g4.global_position) > 6.5 and Time.get_ticks_msec() - t6 < 4000:
		await process_frame
	key(KEY_C, true)
	var t5 := Time.get_ticks_msec()
	while p.global_position.distance_to(g4.global_position) > 2.8 and Time.get_ticks_msec() - t5 < 2000:
		await process_frame
	print("slide: state ", p.state_name(), " dist ", snappedf(p.global_position.distance_to(g4.global_position), 0.01))
	await tap(KEY_F)
	var top4 := y4
	for i in 25:
		await wait(0.03)
		top4 = maxf(top4, g4.global_position.y)
		if i == 6:
			await shot("05_slide_kick")
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	check(top4 - y4 > 0.5, "the slide kick launches (%.2f m)" % (top4 - y4))
	await wait(0.8)
	# 5. parry: block just as the blow lands
	await clear()
	p.global_position = base
	var w := spawn("wolf", base + Vector3(0, 0, -1.6))
	w.state = "chase"
	w.aggro = true
	face(w.global_position)
	var parried := false
	for tries in 3:
		var t0 := Time.get_ticks_msec()
		while w.atk_t < 0.0 and Time.get_ticks_msec() - t0 < 4000:
			await process_frame
		while w.atk_t >= 0.0 and w.atk_t < 0.9 * 0.45 - 0.12:
			await process_frame
		var hp_before: float = p.stats.hp
		key(KEY_G, true)
		await wait(0.3)
		await shot("06_parry")
		key(KEY_G, false)
		if w.stagger > 0.5 and p.stats.hp >= hp_before:
			parried = true
			break
		await wait(1.0)
	check(parried, "blocking as the blow lands parries it (the wolf staggers, no damage)")
	await wait(0.8)
	# 6. perfect dodge
	var perfect := false
	for tries in 3:
		var t0 := Time.get_ticks_msec()
		while w.atk_t < 0.0 and Time.get_ticks_msec() - t0 < 4000:
			await process_frame
		while w.atk_t >= 0.0 and w.atk_t < 0.9 * 0.45 - 0.06:
			await process_frame
		await tap(KEY_R)
		await wait(0.15)
		if p.slow_left > 0.0:
			perfect = true
			await shot("07_perfect_dodge")
			break
		await wait(1.0)
	check(perfect, "dodging as the blow lands is a perfect dodge (slow motion)")
	await wait(1.0)
	check(is_equal_approx(Engine.time_scale, 1.0), "time runs normally again afterwards")
	print("combat fx test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
