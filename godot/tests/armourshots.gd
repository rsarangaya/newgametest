extends SceneTree
# Windowed: contact sheets of the visible armour. Standing sheets: each set (Hide, Studded, Linen, Silk, and one mixed outfit) from the
# front, side, back and three-quarters. Motion sheets: each of Hide and Linen through idle, run, sprint, crouch, jump, roll, slide, climb,
# a sword combo, a bow draw, a cast, a block and a hit. 1600 px wide, cells of 400 px. The player stands on the ground at the normal
# spawn point. Run: godot --path godot -s res://tests/armourshots.gd -- <dir> [stand|motion|<set name>] [only]
const Gear := preload("res://scripts/gear.gd")
const Settings := preload("res://scripts/settings.gd")
var out := "user://armourshots"
var main: Node
var p
var rig
var cam: Camera3D
var frames: Array = []
var labels: Array = []
var base := Vector3(0, 0.2, 10)

const SETS := {
	"hide": ["hide_cap_light", "hide_jerkin_light", "hide_gloves_light", "hide_boots_light"],
	"studded": ["studded_cap_light", "studded_jerkin_light", "studded_gloves_light", "studded_boots_light"],
	"linen": ["linen_hood_cloth", "linen_robe_cloth", "linen_gloves_cloth", "linen_sandals_cloth"],
	"silk": ["silk_hood_cloth", "silk_robe_cloth", "silk_gloves_cloth", "silk_slippers_cloth"],
	"chain": ["chain_coif_medium", "chain_hauberk_medium", "chain_gloves_medium", "chain_boots_medium"],
	"scale": ["scale_helm_medium", "scale_cuirass_medium", "scale_gauntlets_medium", "scale_greaves_medium"],
	"iron": ["iron_helm_heavy", "iron_cuirass_heavy", "iron_gauntlets_heavy", "iron_greaves_heavy"],
	"steel": ["steel_greathelm_heavy", "steel_plate_heavy", "steel_gauntlets_heavy", "steel_sabatons_heavy"],
	"traveller": ["traveller_cloak"],
	"wayfarer": ["wayfarer_cloak"],
	"mantle": ["wind_mantle"],
	"cloak_hoodie": ["traveller_cloak"],
	"cloak_scale": ["scale_helm_medium", "scale_cuirass_medium", "scale_gauntlets_medium", "scale_greaves_medium", "wind_mantle"],
	"cloak_linen": ["linen_hood_cloth", "linen_robe_cloth", "linen_gloves_cloth", "linen_sandals_cloth", "wayfarer_cloak"],
	"cloak_plate": ["steel_greathelm_heavy", "steel_plate_heavy", "steel_gauntlets_heavy", "steel_sabatons_heavy", "wayfarer_cloak"],
	"cloak_chain": ["chain_coif_medium", "chain_hauberk_medium", "chain_gloves_medium", "chain_boots_medium", "traveller_cloak"],
	"mix": ["hide_cap_light", "linen_robe_cloth", "hide_gloves_light", "linen_sandals_cloth"],
	"none": [],
}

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

# the camera orbits the character: angle 0 = in front (the character faces -z), 90 = its left side, 180 = behind
func cam_to(angle: float, dist := 3.0, h := 1.15, aim := 1.0, fov := 36.0) -> void:
	var at: Vector3 = p.global_position
	var r := deg_to_rad(angle)
	cam.fov = fov
	cam.global_position = at + Vector3(sin(r) * dist, h, -cos(r) * dist)
	cam.look_at(at + Vector3(0, aim, 0), Vector3.UP)
	cam.make_current()

func grab(label := "") -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var r := Rect2i(img.get_width() / 2 - 280, 40, 560, img.get_height() - 80)
	img = img.get_region(r.intersection(Rect2i(0, 0, img.get_width(), img.get_height())))
	img.resize(400, int(400.0 * img.get_height() / img.get_width()))
	frames.append(img)
	labels.append(label)

func sheet(name: String, cols := 4) -> void:
	if frames.is_empty():
		return
	var w := 400
	var h: int = (frames[0] as Image).get_height()
	var rows := (frames.size() + cols - 1) / cols
	var sh := Image.create(w * cols, h * rows, false, Image.FORMAT_RGB8)
	for i in frames.size():
		sh.blit_rect(frames[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sh.save_png(out.path_join(name + ".png"))
	print("sheet ", name, " ", labels)
	frames.clear()
	labels.clear()

func stand_sheet(name: String, ids: Array) -> void:
	wear(ids)
	await wait(0.5)
	for a in [0.0, 90.0, 180.0, 45.0]:
		cam_to(a, 4.2, 1.0, 0.9, 38.0)
		await wait(0.12)
		await grab("%s %d" % [name, int(a)])
	# close-ups of the body and the head
	for a in [20.0, -50.0]:
		cam_to(a, 1.7, 1.45, 1.35, 30.0)
		await wait(0.12)
		await grab("%s close %d" % [name, int(a)])
	for a in [20.0, 160.0]:
		cam_to(a, 1.4, 1.62, 1.6, 26.0)
		await wait(0.12)
		await grab("%s head %d" % [name, int(a)])
	for a in [10.0, 90.0, 150.0, 40.0]:
		cam_to(a, 2.6, 0.7, 0.45, 34.0)
		await wait(0.12)
		await grab("%s legs %d" % [name, int(a)])
	await sheet("stand_" + name)

func reset_player(cls := "swordsman") -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R, KEY_F, KEY_G, KEY_C, KEY_SPACE]:
		key(k, false)
	p.lock_target = null
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.combat_t = 8.0
	p.art_cd.clear()
	await wait(0.7)

# the camera follows the player (angle: 0 = in front, 90 = its left)
func shot_at(label: String, angle := 55.0, dist := 3.6, h := 1.3, aim := 0.95, fov := 40.0) -> void:
	cam_to(angle, dist, h, aim, fov)
	await RenderingServer.frame_post_draw
	cam_to(angle, dist, h, aim, fov)
	await grab(label)

func hold(t: float, angle := 55.0) -> void:
	var n := int(t / 0.05)
	for i in n:
		cam_to(angle, 3.6, 1.3, 0.95, 40.0)
		await wait(0.05)

func motion_sheet(name: String, ids: Array) -> void:
	wear(ids)
	await reset_player()
	await shot_at("idle")
	key(KEY_W, true)
	await hold(1.3)
	await shot_at("run front")
	await hold(0.2, 95.0)
	await shot_at("run side", 95.0)
	key(KEY_SHIFT, true)
	await hold(1.0, 60.0)
	await shot_at("sprint front", 60.0)
	await hold(0.2, 100.0)
	await shot_at("sprint side", 100.0)
	# slide: sprinting, then crouch
	key(KEY_C, true)
	await hold(0.3, 80.0)
	await shot_at("slide", 80.0, 3.2, 1.0, 0.6)
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await reset_player()
	key(KEY_C, true)
	await hold(0.8, 70.0)
	await shot_at("crouch", 70.0, 3.2, 1.0, 0.7)
	key(KEY_C, false)
	await reset_player()
	key(KEY_SPACE, true)
	await hold(0.28, 60.0)
	await shot_at("jump", 60.0)
	key(KEY_SPACE, false)
	await reset_player()
	key(KEY_W, true)
	await hold(0.5)
	key(KEY_R, true)
	await hold(0.2, 60.0)
	await shot_at("roll", 60.0, 3.2, 1.0, 0.7)
	key(KEY_R, false)
	key(KEY_W, false)
	await reset_player()
	# the climbing wall
	p.global_position = Vector3(-21.0, 0.5, 6.0)
	p.yaw = PI * 0.5
	await wait(0.8)
	key(KEY_W, true)
	key(KEY_SPACE, true)
	await hold(0.7, 150.0)
	await shot_at("climb", 150.0, 3.6, 1.5, 1.2)
	key(KEY_W, false)
	key(KEY_SPACE, false)
	await reset_player()
	key(KEY_F, true)
	await hold(0.12, 50.0)
	key(KEY_F, false)
	await hold(0.05, 50.0)
	key(KEY_F, true)
	await hold(0.2, 50.0)
	await shot_at("sword combo", 50.0)
	key(KEY_F, false)
	await reset_player("archer")
	key(KEY_F, true)
	await hold(0.5, 70.0)
	await shot_at("bow draw", 70.0)
	key(KEY_F, false)
	await reset_player("mage")
	key(KEY_F, true)
	await hold(0.25, 50.0)
	await shot_at("cast", 50.0)
	key(KEY_F, false)
	await reset_player()
	key(KEY_G, true)
	await hold(0.5, 40.0)
	await shot_at("block", 40.0)
	key(KEY_G, false)
	await reset_player()
	p.take_hit(1.0, false, p.global_position + Vector3(0, 0, -2.0))
	await hold(0.12, 40.0)
	await shot_at("hit", 40.0)
	await sheet("motion_" + name)

# the same set in direct sun and in shade (a slab high above that only casts the sun's shadow): rows sun, shade for each set
func light_sheet(names: Array) -> void:
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(10.0, 0.2, 10.0)
	slab.mesh = bm
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	main.add_child(slab)
	for n in names:
		wear(SETS[n])
		for shade in [false, true]:
			slab.global_position = p.global_position + Vector3(0, 3.0 if shade else -50.0, 0)
			await wait(0.5)
			for v in [[0.0, 4.2, 1.0, 0.9, 38.0], [45.0, 4.2, 1.0, 0.9, 38.0], [20.0, 1.7, 1.45, 1.35, 30.0], [20.0, 1.4, 1.62, 1.6, 26.0]]:
				cam_to(v[0], v[1], v[2], v[3], v[4])
				await wait(0.12)
				await grab("%s %s" % [n, "shade" if shade else "sun"])
	slab.queue_free()
	await sheet("sun_shade")

func _run() -> void:
	await wait(4.0)
	Settings.defaults()
	Settings.apply_keys()
	main.hud_node.visible = false
	p = main.player
	rig = main.rig_node
	cam = Camera3D.new()
	main.add_child(cam)
	p.global_position = base
	p.yaw = 0.0
	for n in main.get_children():              # keep townsfolk (npc.gd: they have `others`) out of the pictures
		if n == p or n.get("others") == null:
			continue
		n.visible = false
		n.global_position = Vector3(0, -50, 0)
	await wait(1.5)
	var args := OS.get_cmdline_user_args()
	var what: String = args[1] if args.size() > 1 else "stand"
	if what == "stand":
		for n in ["none", "hide", "studded", "linen", "silk", "mix"]:
			await stand_sheet(n, SETS[n])
	elif what == "light":
		await light_sheet(["chain", "steel"])
	elif what == "motion":
		for n in ["none", "hide", "linen", "chain", "scale", "iron", "steel", "wayfarer", "mantle", "cloak_chain", "cloak_plate"]:
			await motion_sheet(n, SETS[n])
	elif what.begins_with("m_") and SETS.has(what.substr(2)):
		await motion_sheet(what.substr(2), SETS[what.substr(2)])
	elif SETS.has(what):
		await stand_sheet(what, SETS[what])
	print("done")
	quit()
