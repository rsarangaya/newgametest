extends SceneTree
var out := "user://weapons"
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1600, 500))
	var names := ["sword","sword_2","claymore","axe_small","axe_double","spear","hammer_small","shield_heater","shield_round","bow_wooden","bow_wooden2","dagger","dagger_2","staff","wand","spellbook"]
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.85, 0.85, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	root.add_child(env)
	var i := 0
	for n in names:
		var m: Node3D = (load("res://assets/weapons/" + n + ".glb") as PackedScene).instantiate()
		root.add_child(m)
		m.position = Vector3(i * 0.7, 0, 0)
		var mk := MeshInstance3D.new()      # a marker at the origin (grip)
		mk.mesh = SphereMesh.new()
		(mk.mesh as SphereMesh).radius = 0.025
		(mk.mesh as SphereMesh).height = 0.05
		m.add_child(mk)
		i += 1
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.6
	root.add_child(cam)
	cam.position = Vector3(i * 0.35 - 0.35, 0.3, 3)
	cam.size = 16 * 0.7 * 500.0 / 1600.0 * 1.0 + 0.0
	cam.make_current()
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("sheet.png"))
	quit()
