extends SceneTree
# Windowed: the player as each class with its weapons drawn (idle from two sides, mid-swing, blocking), plus montages
# (montage_idle.png, montage_front.png, montage_swing.png, montage_block.png) to review all classes at once.
# Run: godot --path godot -s res://tests/weaponshots.gd -- <dir>
var out := "user://weapons"
var main: Node
const IDS := ["wanderer", "swordsman", "mage", "archer", "acolyte", "thief", "tamer",
	"knight", "guardian", "wizard", "sage", "hunter", "bard", "priest", "monk", "assassin", "rogue", "beast_lord", "summoner",
	"grand_knight", "paladin", "archmage", "grandmaster", "shadow"]
const KINDS := ["1_idle", "4_front", "2_swing", "3_block"]
var cells := {}                  # kind -> Array of [label, Image]

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 640))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	for k in KINDS:
		cells[k] = []
	_run()

func shot(n: String, kind: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	var c := Image.create(560, 560, false, img.get_format())
	c.blit_rect(img, Rect2i(200, 40, 560, 560), Vector2i.ZERO)
	c.resize(280, 280, Image.INTERPOLATE_BILINEAR)
	cells[kind].append(c)

func _montage(kind: String) -> void:
	var cols := 6
	var list: Array = cells[kind]
	var rows := int(ceil(list.size() / float(cols)))
	var m := Image.create(cols * 280, rows * 280, false, Image.FORMAT_RGBA8)
	for i in list.size():
		var im: Image = list[i]
		im.convert(Image.FORMAT_RGBA8)
		m.blit_rect(im, Rect2i(0, 0, 280, 280), Vector2i((i % cols) * 280, (i / cols) * 280))
	m.save_png(out.path_join("montage_" + kind + ".png"))

func _run() -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var p = main.player
	var base := Vector3(0, 0.3, 95)
	p.global_position = base
	p.yaw = 0.0
	var cam := Camera3D.new()
	cam.fov = 42
	root.add_child(cam)
	cam.make_current()
	for id in IDS:
		p.stats.set_class(id)
		p.equip_class()
		p.combat_t = 30.0
		await create_timer(0.6).timeout
		var at: Vector3 = main.rig_node.global_position
		cam.look_at_from_position(at + Vector3(2.0, 1.2, -1.0), at + Vector3(0, 1.0, 0))
		await create_timer(0.3).timeout
		await shot(id + "_1_idle", "1_idle")
		cam.look_at_from_position(at + Vector3(0.2, 1.4, -2.6), at + Vector3(0, 1.0, 0))
		await create_timer(0.1).timeout
		await shot(id + "_4_front", "4_front")
		cam.look_at_from_position(at + Vector3(2.0, 1.2, -1.0), at + Vector3(0, 1.0, 0))
		p._act("attack2")
		await create_timer(0.22).timeout
		await shot(id + "_2_swing", "2_swing")
		await create_timer(0.6).timeout
		p.blocking = true
		p.set_physics_process(false)                    # keep `blocking` as set
		await create_timer(0.6).timeout
		await shot(id + "_3_block", "3_block")
		if id == "guardian":
			cam.look_at_from_position(main.rig_node.global_position + Vector3(0.3, 1.4, -3.0), main.rig_node.global_position + Vector3(0, 1.1, 0))
			await create_timer(0.1).timeout
			await shot(id + "_3_block_front", "3_block")
			cells["3_block"].pop_back()                  # extra view, not part of the grid
		p.set_physics_process(true)
		await create_timer(0.3).timeout
	for k in KINDS:
		_montage(k)
	# close-ups of the right hand (idle and mid-swing) for the one-handed blades
	for id in ["wanderer", "swordsman", "thief", "assassin"]:
		p.stats.set_class(id)
		p.equip_class()
		p.combat_t = 30.0
		await create_timer(0.6).timeout
		var at2: Vector3 = main.rig_node.global_position
		cam.look_at_from_position(at2 + Vector3(1.5, 1.0, -0.9), at2 + Vector3(0.25, 0.85, 0))
		await create_timer(0.3).timeout
		await shot(id + "_5_hand_idle", "1_idle")
		cells["1_idle"].pop_back()
		p._act("attack2")
		await create_timer(0.22).timeout
		await shot(id + "_6_hand_swing", "2_swing")
		cells["2_swing"].pop_back()
		await create_timer(0.8).timeout
	print("PASS weaponshots: ", IDS.size(), " classes shot")
	quit()
