extends SceneTree
# Scratch: try 6 shaft directions for the right-hand model (+Y of the model mapped to each hand axis).
var out := "user://weapons"
var main: Node
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	out = a[0]
	var cls: String = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 640))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run(cls)
func _run(cls: String) -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var p = main.player
	p.global_position = Vector3(0, 0.3, 95)
	p.yaw = 0.0
	var cam := Camera3D.new()
	cam.fov = 42
	root.add_child(cam)
	cam.make_current()
	p.stats.set_class(cls)
	p.equip_class()
	p.combat_t = 30.0
	await create_timer(0.8).timeout
	var at: Vector3 = main.rig_node.global_position
	var rig = main.rig_node
	var dirs := {"+X": Basis(Vector3.BACK, -PI / 2), "-X": Basis(Vector3.BACK, PI / 2), "+Y": Basis.IDENTITY, "-Y": Basis(Vector3.RIGHT, PI), "+Z": Basis(Vector3.RIGHT, PI / 2), "-Z": Basis(Vector3.RIGHT, -PI / 2)}
	var mdl: String = OS.get_cmdline_user_args()[2]
	p.weapon_model = mdl
	await create_timer(0.3).timeout
	var cells := []
	for k in dirs:
		rig.sword.basis = dirs[k]
		for view in 2:
			if view == 0:
				cam.look_at_from_position(at + Vector3(2.0, 1.2, -1.0), at + Vector3(0, 1.0, 0))
			else:
				cam.look_at_from_position(at + Vector3(0.2, 1.4, -2.6), at + Vector3(0, 1.0, 0))
			await create_timer(0.15).timeout
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var c := Image.create(560, 560, false, img.get_format())
			c.blit_rect(img, Rect2i(200, 40, 560, 560), Vector2i.ZERO)
			c.resize(280, 280)
			c.convert(Image.FORMAT_RGBA8)
			cells.append(c)
	var m := Image.create(6 * 280, 2 * 280, false, Image.FORMAT_RGBA8)
	for i in 6:
		m.blit_rect(cells[i * 2], Rect2i(0, 0, 280, 280), Vector2i(i * 280, 0))
		m.blit_rect(cells[i * 2 + 1], Rect2i(0, 0, 280, 280), Vector2i(i * 280, 280))
	m.save_png(out.path_join("lab_" + cls + "_" + mdl + ".png"))
	quit()
