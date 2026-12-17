extends SceneTree
# Windowed pictures of the whip: standing, running, sheathed, each lash in about 5 frames from the side and from the game camera, a
# taming with it, the new whips, first person, and the skeleton near and at 10 m (and the bridge from both ends at 5, 20 and 60 m with
# "bridge" after the directory). Run: godot --path godot --quit-after 20000 -s res://tests/whipshots.gd -- <dir> [part ...]
#   parts: stand lash tame gear skel bridge (all but bridge when none is named)
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://whipshots"
var parts: Array = []
var main: Node
var p
var side: Camera3D
var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)   # the open meadow, no walls near

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	for i in range(1, a.size()):
		parts.append(a[i])
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n)

func want(part: String) -> bool:
	return part in parts or (parts.is_empty() and part != "bridge")

func spawn(kind: String, at: Vector3, still := true) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 11 + kind.length())
	m.player = p
	m.stats.base.VIT = 400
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
	p.combat_t = 60.0

func game_view() -> void:
	for cc in main.cam_node.find_children("*", "Camera3D", true, false):
		(cc as Camera3D).make_current()

# the side camera looks at `c` from the player's right
func side_view(c: Vector3, dist := 6.0, fov := 50.0, up := 0.4) -> void:
	side.fov = fov
	side.global_position = c + Vector3(dist, up, 0.0)
	side.look_at(c, Vector3.UP)
	side.make_current()

func equip(id: String) -> void:
	p.inv.add(id, 1)
	var r: Dictionary = p.equip_item(id, "bag")
	print("equip ", id, " ", r.get("ok"), " ", r.get("msg"))

# one lash (k 0..2) from the player at base toward a still goblin `dist` m ahead, in frames at the given times into the swing
func lash_shots(k: int, times: Array, tag: String, dist := 3.0, cam := "side") -> void:
	await clear()
	home()
	var g := spawn("goblin", base + Vector3(0, 0, -dist))
	await wait(0.5)
	p.stats.full()
	p.combo = k - 1
	p.combo_t = 1.0
	p.sprint = false
	p.slow_left = 100.0
	p._start_attack(false, false)
	var n := 0
	for t in times:
		while p.atk_t >= 0.0 and p.atk_t < float(t):
			await process_frame
		if cam == "side":
			side_view(base + Vector3(0, 1.1, -dist * 0.5), 5.5 if dist < 3.6 else 6.5)
		else:
			game_view()
		n += 1
		await shot("%s_%d_t%03d" % [tag, n, int(float(t) * 100)])
	p.slow_left = 0.0
	await wait(0.4)
	await clear()

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	side = Camera3D.new()
	main.add_child(side)
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.level = 12
	p.stats.full()
	home()
	await clear()
	await wait(0.4)

	if want("stand"):
		# standing, weapon out: side and game camera, then a few seconds later (the lash settles), then running, then sheathed
		home()
		await wait(1.5)
		side_view(base + Vector3(0, 0.9, 0), 3.2, 45.0, 0.2)
		await wait(0.2)
		await shot("01_stand_side")
		side.global_position = base + Vector3(-3.2, 1.0, 0.0)
		side.look_at(base + Vector3(0, 0.9, 0), Vector3.UP)
		await wait(0.2)
		await shot("01b_stand_other_side")
		game_view()
		await wait(0.2)
		await shot("01c_stand_game")
		p.yaw = 0.0
		Input.action_press("fwd")
		await wait(1.6)
		side_view(p.global_position + Vector3(0, 0.9, 0), 3.4, 45.0, 0.2)
		await wait(0.1)
		await shot("02_run_side")
		game_view()
		await wait(0.1)
		await shot("02b_run_game")
		Input.action_press("sprint")
		await wait(1.0)
		await shot("02c_sprint_game")
		Input.action_release("fwd")
		Input.action_release("sprint")
		await wait(1.2)
		home()
		p.combat_t = 0.0
		await wait(1.0)
		side_view(base + Vector3(0, 0.9, 0), 3.2, 45.0, 0.2)
		await wait(0.2)
		await shot("03_sheathed_side")
		side_view(base + Vector3(0, 0.9, 0), 1.7, 45.0, 0.2)
		await wait(0.2)
		await shot("03d_sheathed_close")
		side.global_position = base + Vector3(-3.2, 1.0, 0.0)
		side.look_at(base + Vector3(0, 0.9, 0), Vector3.UP)
		await wait(0.2)
		await shot("03b_sheathed_other_side")
		game_view()
		p.yaw = 3.0
		await wait(0.4)
		await shot("03c_sheathed_back")
		p.yaw = 0.0
		home()
		# first person: nothing of the whip may cover the screen
		main.cam_node.first = true
		await wait(0.6)
		await shot("04_first_person")
		main.cam_node.first = false

	if want("run"):
		# 8 pictures evenly through one stride, running and sprinting, from the side (the camera rides along beside the player)
		for mode in ["run", "sprint"]:
			home()
			p.combat_t = 60.0
			await wait(0.5)
			Input.action_press("fwd")
			if mode == "sprint":
				Input.action_press("sprint")
			await wait(1.5)
			var step := 0.5 / 8.0 if mode == "run" else 0.4 / 8.0
			for i in 8:
				p.global_position.z = clampf(p.global_position.z, base.z - 10.0, base.z + 10.0)
				side_view(p.global_position + Vector3(0, 0.9, 0), 3.4, 45.0, 0.2)
				await shot("05_%s_stride_%d" % [mode, i + 1])
				await wait(step)
			Input.action_release("fwd")
			Input.action_release("sprint")
			await wait(1.0)

	if want("lash"):
		await lash_shots(0, [0.03, 0.08, 0.14, 0.19, 0.26, 0.34], "10_lash1_side")
		await lash_shots(0, [0.03, 0.08, 0.14, 0.19, 0.26, 0.34], "11_lash1_game", 3.0, "game")
		await lash_shots(1, [0.03, 0.08, 0.14, 0.19, 0.26, 0.34], "12_lash2_side")
		await lash_shots(1, [0.03, 0.08, 0.14, 0.19, 0.26, 0.34], "13_lash2_game", 3.0, "game")
		await lash_shots(2, [0.04, 0.12, 0.22, 0.32, 0.42, 0.56], "14_lash3_side", 3.8)
		await lash_shots(2, [0.04, 0.12, 0.22, 0.32, 0.42, 0.56], "15_lash3_game", 3.8, "game")

	if want("gear"):
		home()
		for id in ["thorn_whip", "stormlash"]:
			equip(id)
			await wait(0.6)
			side_view(base + Vector3(0, 0.9, 0), 3.2, 45.0, 0.2)
			await wait(0.3)
			await shot("20_%s_side" % id)
			side.global_position = base + Vector3(-3.2, 1.0, 0.0)
			side.look_at(base + Vector3(0, 0.9, 0), Vector3.UP)
			await wait(0.2)
			await shot("20b_%s_other" % id)
			await lash_shots(2, [0.12, 0.32, 0.5], "21_%s_lash3" % id, 3.8)
		p.equip_class()

	if want("tame"):
		await clear()
		home()
		var wolf := spawn("wolf", base + Vector3(0, 0, -4.5), false)
		wolf.stats.hp = wolf.stats.max_hp() * 0.28
		wolf.stats.base.VIT = 5
		wolf.stats.hp = 5.0
		p.lock_target = wolf
		p.art_cd.clear()
		p.stats.mp = p.stats.max_mp()
		p._use_art(1)
		await wait(0.3)
		side_view(base + Vector3(0, 1.0, -1.5), 6.0)
		await shot("30_tame_cast_side")
		game_view()
		await wait(0.35)
		await shot("30b_tame_cast_game")
		await wait(1.5)
		p.lock_target = null
		await shot("31_tame_after")
		await clear()
		# Command and Beast Heal with the whip in hand
		home()
		p.lock_target = null
		await wait(0.5)

	if want("skel"):
		await clear()
		home()
		# 3 m from the front, three-quarter and the side, in the sun and in shade (the sun turned down to a third, as under a cloud or a tree),
		# then the game camera at 4 and 10 m. Skeleton is 1.8 m tall: the camera sees all of it.
		var sun: DirectionalLight3D = main.sun
		var e0: float = sun.light_energy
		for lit in ["sun", "shade"]:
			sun.light_energy = e0 if lit == "sun" else e0 * 0.3
			var at: Vector3 = base + Vector3(0, 0, -6.0)
			at.y = World.height(at.x, at.z) + 0.1
			var sk := spawn("skeleton", at)
			await wait(0.8)
			side.fov = 45.0
			var views := [["front", Vector3(0, 0, 3.0)], ["three_quarter", Vector3(2.1, 0, 2.1)], ["side", Vector3(3.0, 0, 0)]]
			for v in views:
				side.global_position = sk.global_position + (v[1] as Vector3) + Vector3(0, 1.3, 0)
				side.look_at(sk.global_position + Vector3(0, 1.0, 0), Vector3.UP)
				side.make_current()
				await wait(0.4)
				await shot("40_skeleton_%s_%s_3m" % [lit, v[0]])
			sk.queue_free()
			await wait(0.3)
		sun.light_energy = e0
		home()
		for d in [4.0, 10.0]:
			var sk := spawn("skeleton", base + Vector3(0, 0, -d))
			await wait(0.8)
			game_view()
			p.yaw = 0.0
			await wait(0.4)
			await shot("41_skeleton_%dm_game" % int(d))
			sk.queue_free()
			await wait(0.3)
		game_view()

	if "bridge" in parts:
		await bridge_shots()
	print("DONE")
	quit()

# the bridge from both ends at 5, 20 and 60 m (the camera at eye height looking at the middle of the deck)
func bridge_shots() -> void:
	var b := World.BRIDGE
	var Set = load("res://scripts/settings.gd")
	for q in [2, 1]:                                          # High, then Medium
		Set.quality = q
		Set.apply_graphics(main)
		await wait(1.0)
		for end in [[-1.0, "north"], [1.0, "south"]]:
			for d in [5.0, 20.0, 60.0]:
				var z: float = b.y + float(end[0]) * (13.0 + d)
				var cx: float = b.x + (0.0 if d < 6.0 else 9.0)          # farther back: a little to the side and higher, so a house or the gate is not in the way
				var y: float = World.height(cx, z) + (1.7 if d < 6.0 else 4.0)
				side.fov = 70.0
				side.global_position = Vector3(cx, y, z)
				side.look_at(Vector3(b.x, 0.9, b.y), Vector3.UP)
				side.make_current()
				p.global_position = Vector3(b.x + 12.0, World.height(b.x + 12.0, b.y) + 0.3, b.y)
				p.prev_pos = p.global_position
				p.cur_pos = p.global_position
				await wait(1.2)
				await shot("50_bridge_%s_%s_%dm" % ["high" if q == 2 else "med", end[1], int(d)])
	game_view()
