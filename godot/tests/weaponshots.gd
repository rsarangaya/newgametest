extends SceneTree
# Windowed: the player as each class with its weapons drawn (idle, mid-swing, blocking), seen from the side.
# Run: godot --path godot -s res://tests/weaponshots.gd -- <dir>
var out := "user://weapons"
var main: Node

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

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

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
	for id in ["wanderer", "guardian", "archer", "mage", "acolyte", "thief", "knight", "monk", "assassin"]:
		p.stats.set_class(id)
		p.equip_class()
		p.combat_t = 30.0
		await create_timer(0.6).timeout
		var at: Vector3 = main.rig_node.global_position
		cam.look_at_from_position(at + Vector3(2.4, 1.3, -1.2), at + Vector3(0, 1.0, 0))
		await create_timer(0.3).timeout
		await shot(id + "_1_idle")
		p._act("attack2")
		await create_timer(0.22).timeout
		await shot(id + "_2_swing")
		await create_timer(0.6).timeout
		p.blocking = true
		p.set_physics_process(false)                    # keep `blocking` as set
		await create_timer(0.6).timeout
		await shot(id + "_3_block")
		if id == "guardian":
			cam.look_at_from_position(main.rig_node.global_position + Vector3(0.3, 1.4, -3.0), main.rig_node.global_position + Vector3(0, 1.1, 0))
			await create_timer(0.1).timeout
			await shot(id + "_3_block_front")
		p.set_physics_process(true)
		await create_timer(0.3).timeout
	quit()
