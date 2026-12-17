extends SceneTree
# Windowed: close pictures of the armour's small flaws, one png per view (before and after a fix, same views).
# Run: godot --path godot -s res://tests/armourflaws.gd -- <dir> <suffix> [only substring] ; "game" as the suffix takes full sets from the game camera
const Gear := preload("res://scripts/gear.gd")
const Settings := preload("res://scripts/settings.gd")
const World := preload("res://scripts/world.gd")
var out := "user://armourflaws"
var suffix := "before"
var only := ""
var main: Node
var p
var cam: Camera3D
var low := 0.0                      # a sword swing crouches the body: the camera aims this much lower
var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)

const WAYFARER := ["wayfarer_cloak"]
const LINEN := ["linen_hood_cloth", "linen_robe_cloth", "linen_gloves_cloth", "linen_sandals_cloth"]
const CHAIN := ["chain_coif_medium", "chain_hauberk_medium", "chain_gloves_medium", "chain_boots_medium"]
const SCALE := ["scale_helm_medium", "scale_cuirass_medium", "scale_gauntlets_medium", "scale_greaves_medium"]
const HIDE := ["hide_cap_light", "hide_jerkin_light", "hide_gloves_light", "hide_boots_light"]
const STUD := ["studded_cap_light", "studded_jerkin_light", "studded_gloves_light", "studded_boots_light"]
const STEEL := ["steel_greathelm_heavy", "steel_plate_heavy", "steel_gauntlets_heavy", "steel_sabatons_heavy"]

# name, gear ids, pose (stand run swing lunge), camera [angle, dist, h, aim, fov]
func shots() -> Array:
	var s: Array = []
	var close := [20.0, 1.7, 1.45, 1.35, 30.0]
	for a in [20.0, 110.0, 200.0]:
		s.append(["01_fur_collar_%d" % int(a), WAYFARER, "stand", [a, 0.95, 1.6, 1.52, 30.0]])
	s.append(["01_fur_collar_hide", HIDE + WAYFARER, "stand", [60.0, 1.0, 1.6, 1.5, 30.0]])
	for pose in ["stand", "run", "swing"]:
		for a in [90.0, 150.0, 40.0]:
			s.append(["02_robe_cloak_%s_%d" % [pose, int(a)], LINEN + ["traveller_cloak"], pose, [a, 2.6, 1.1, 0.95, 36.0]])
	s.append(["02_robe_wayfarer_stand_90", LINEN + WAYFARER, "stand", [90.0, 2.6, 1.1, 0.95, 36.0]])
	for a in [15.0, 60.0]:
		s.append(["03_mail_close_%d" % int(a), CHAIN, "stand", [a, 1.2, 1.4, 1.3, 30.0]])
	s.append(["03_scale_close_20", SCALE, "stand", [20.0, 1.2, 1.4, 1.3, 30.0]])
	s.append(["03_mail_run_60", CHAIN, "run", [60.0, 2.0, 1.3, 1.2, 34.0]])
	for pose in ["stand", "run", "swing"]:
		s.append(["04_mail_shoulder_%s" % pose, CHAIN, pose, [55.0, 1.5, 1.6, 1.4, 30.0]])
		s.append(["04_hide_shoulder_%s" % pose, HIDE, pose, [55.0, 1.5, 1.6, 1.4, 30.0]])
		s.append(["04_studded_shoulder_%s" % pose, STUD, pose, [100.0, 1.5, 1.6, 1.4, 30.0]])
	for pose in ["stand", "run", "swing"]:
		for a in [90.0, 130.0]:
			s.append(["05_cloak_arm_%s_%d" % [pose, int(a)], CHAIN + ["traveller_cloak"], pose, [a, 1.8, 1.4, 1.2, 32.0]])
	s.append(["05_cloak_arm_wayfarer_stand", HIDE + WAYFARER, "stand", [100.0, 1.8, 1.4, 1.2, 32.0]])
	for a in [30.0, 130.0]:
		s.append(["06_robe_armpit_swing_%d" % int(a), LINEN, "swing", [a, 1.5, 1.5, 1.35, 30.0]])
		s.append(["06_robe_armpit_stand_%d" % int(a), LINEN, "stand", [a, 1.5, 1.5, 1.35, 30.0]])
	for a in [10.0, 35.0, 330.0]:
		s.append(["06_shoes_%d" % int(a), LINEN, "stand", [a, 1.5, 0.55, 0.12, 24.0]])
	s.append(["06_boots_30", HIDE, "stand", [30.0, 1.5, 0.55, 0.3, 24.0]])
	for a in [90.0, 30.0]:
		s.append(["07_robe_lunge_%d" % int(a), LINEN, "lunge", [a, 2.6, 0.9, 0.7, 36.0]])
	return s

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		suffix = a[1]
	if a.size() > 2:
		only = a[2]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func wear(ids: Array) -> void:
	for s in Gear.ARMOUR_SLOTS + ["cloak"]:
		p.eq.slots[s] = ""
	for id in ids:
		p.eq.slots[Gear.slot_of(str(id))] = id
	p.refresh_gear()

func cam_to(c: Array) -> void:
	var at: Vector3 = p.global_position
	var r := deg_to_rad(c[0])
	cam.fov = c[4]
	cam.global_position = at + Vector3(sin(r) * c[1], c[2] - low, -cos(r) * c[1])
	cam.look_at(at + Vector3(0, c[3] - low, 0), Vector3.UP)
	cam.make_current()

func reset_player() -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R, KEY_F, KEY_G, KEY_C, KEY_SPACE]:
		key(k, false)
	p.lock_target = null
	for m in get_nodes_in_group("monsters"):       # nothing to lunge at or to hit the player
		m.queue_free()
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.full()
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.combat_t = 8.0
	p.art_cd.clear()
	await wait(0.7)

func hold(t: float, c: Array) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < t * 1000.0:        # the camera follows every frame (a lunge moves the player fast)
		cam_to(c)
		await process_frame

func save(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_width()
	var h := img.get_height()
	img = img.get_region(Rect2i(w / 2 - h / 2, 0, h, h))
	img.save_png(out.path_join("%s_%s.png" % [name, suffix]))

func take(sh: Array) -> void:
	wear(sh[1])
	await reset_player()
	var c: Array = sh[3]
	low = 0.3 if sh[2] in ["swing", "lunge"] else 0.0
	match sh[2]:
		"run":
			key(KEY_W, true)
			await hold(1.4, c)
		"swing":
			key(KEY_F, true)
			await hold(0.12, c)
			key(KEY_F, false)
			await hold(0.05, c)
			key(KEY_F, true)
			await hold(0.2, c)
		"lunge":
			key(KEY_F, true)
			await hold(0.12, c)
			key(KEY_F, false)
			await hold(0.05, c)
			key(KEY_F, true)
			await hold(0.1, c)
		_:
			await hold(0.4, c)
	cam_to(c)
	await save(sh[0])
	for k in [KEY_W, KEY_F]:
		key(k, false)

# each full set from the game's own camera (what the player sees), standing and running: one png each, whole window
func game_shots() -> void:
	var sets := {"hide": HIDE, "linen_cloak": LINEN + ["traveller_cloak"], "chain_cloak": CHAIN + ["traveller_cloak"], "scale": SCALE,
		"steel_wayfarer": STEEL + WAYFARER}
	var n := 9
	for k in sets:
		wear(sets[k])
		await reset_player()
		await wait(0.8)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%02d_game_%s_stand_%s.png" % [n, k, suffix]))
		key(KEY_W, true)
		await wait(1.4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%02d_game_%s_run_%s.png" % [n, k, suffix]))
		key(KEY_W, false)
		n += 1

func _run() -> void:
	await wait(4.0)
	Settings.defaults()
	Settings.apply_keys()
	main.hud_node.visible = false
	p = main.player
	cam = Camera3D.new()
	main.add_child(cam)
	p.global_position = base
	for n in main.get_children():
		if n == p or n.get("others") == null:
			continue
		n.visible = false
		n.global_position = Vector3(0, -50, 0)
	await wait(1.5)
	if only == "game":
		cam.queue_free()                         # the game's own camera
		await game_shots()
		print("done")
		quit()
		return
	for sh in shots():
		if only != "" and not (only in str(sh[0])):
			continue
		await take(sh)
	print("done")
	quit()
