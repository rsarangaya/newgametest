extends SceneTree
# Windowed: close-ups of a wolf attacking the player (it must face them and bite) and of jelly slimes idling and hopping.
# Run: godot --path godot -s res://tests/monstershots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
var out := "user://monsters"
var main: Node

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(960, 600))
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
	p.yaw = PI * 0.5
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.make_current()
	var w: Node3D = Monster.new()
	main.add_child(w)
	w.setup("wolf", base + Vector3(-2.5, 0, 0), 3)
	w.player = p
	w.state = "chase"
	w.aggro = true
	cam.look_at_from_position(base + Vector3(-1.0, 1.4, 4.2), base + Vector3(-1.0, 0.6, 0))
	var n := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 7000 and n < 3:
		await process_frame
		if w.atk_t > 0.12 and w.atk_t < 0.16 or w.atk_t > 0.42 and w.atk_t < 0.46:
			await shot("wolf_%d" % n)
			n += 1
	w.queue_free()
	for i in 3:
		var s: Node3D = Monster.new()
		main.add_child(s)
		s.setup("slime", base + Vector3(-1.5 + i * 1.5, 0, -2.0), 10 + i)
		s.player = null
	p.global_position = base + Vector3(0, 0.3, 8.0)        # out of the shot
	cam.look_at_from_position(base + Vector3(0, 1.1, 1.0), base + Vector3(0, 0.3, -2.0))
	await create_timer(1.0).timeout
	await shot("slimes_idle")
	for s in get_nodes_in_group("monsters"):
		s.velocity = Vector3(1.5, 0, 0)
		s.target = s.global_position + Vector3(6, 0, 0)
	await create_timer(0.35).timeout
	await shot("slimes_hop")
	quit()
