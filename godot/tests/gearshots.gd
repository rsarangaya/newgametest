extends SceneTree
# Windowed: every weapon, shield and bow model the gear uses, held by the player (idle from the side and the front), as a montage, to see
# that none is upside down, tip-down or through the body. Sets the driver's model names directly (no gear rules involved).
# Run: godot --path godot -s res://tests/gearshots.gd -- <dir>
var out := "user://gearshots"
var main: Node
const RIGHT := ["sword", "sword_2", "sword_big", "sword_golden", "claymore", "axe", "axe_small", "axe_double", "hammer_small", "hammer_double", "dagger", "dagger_2", "staff", "wand", "spellbook"]
const LEFT := ["shield_round", "shield_round_2", "shield_heater", "shield_heater_2", "shield_celtic_golden", "bow_wooden", "bow_wooden2", "bow_golden"]

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 640))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func cell() -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var c := Image.create(560, 560, false, img.get_format())
	c.blit_rect(img, Rect2i(200, 40, 560, 560), Vector2i.ZERO)
	c.resize(280, 280, Image.INTERPOLATE_BILINEAR)
	c.convert(Image.FORMAT_RGBA8)
	return c

func _run() -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var p = main.player
	p.yaw = 0.0
	p.combat_t = 30.0
	var cam := Camera3D.new()
	cam.fov = 42
	root.add_child(cam)
	cam.make_current()
	var cells: Array = []
	var names: Array = []
	for pair in [["R", RIGHT], ["L", LEFT]]:
		for m in pair[1]:
			if pair[0] == "R":
				p.weapon_model = m
				p.offhand_model = ""
			else:
				p.weapon_model = ""
				p.offhand_model = m
			await create_timer(0.5).timeout
			var at: Vector3 = main.rig_node.global_position
			cam.look_at_from_position(at + Vector3(2.0, 1.2, -1.0), at + Vector3(0, 1.0, 0))
			await create_timer(0.15).timeout
			cells.append(await cell())
			cam.look_at_from_position(at + Vector3(0.2, 1.4, -2.6), at + Vector3(0, 1.0, 0))
			await create_timer(0.15).timeout
			cells.append(await cell())
			names.append(m)
	var cols := 6
	var rows := int(ceil(cells.size() / float(cols)))
	var mont := Image.create(cols * 280, rows * 280, false, Image.FORMAT_RGBA8)
	for i in cells.size():
		mont.blit_rect(cells[i], Rect2i(0, 0, 280, 280), Vector2i((i % cols) * 280, (i / cols) * 280))
	mont.save_png(out.path_join("montage_models.png"))
	print("models in order (side, front pairs): ", names)
	print("PASS gearshots: %d models shot" % names.size())
	quit()
