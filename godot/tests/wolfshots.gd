extends SceneTree
# Windowed: wolves and bats (the coat, the light bands, eyes, outline), wild and tamed, close and at 10 m. Pictures go to <dir>.
# Run: godot --path godot --quit-after 3000 -s res://tests/wolfshots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://wolfshots"
var main: Node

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

func shot(n: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n)

func spawn(kind: String, at: Vector3, tame: bool) -> Node3D:
	var w: Node3D = Monster.new()
	main.add_child(w)
	w.setup(kind, at, 3)
	w.player = main.player
	if tame:
		w.become_partner(main.player, {})
	w.rotation.y = PI * 0.5                      # facing +X: its side to a camera on +Z
	w.yaw = PI * 0.5
	w.global_position.y = World.height(at.x, at.z) + 0.02 + (2.0 if kind == "bat" else 0.0)
	w.set_physics_process(false)
	await create_timer(0.1).timeout
	return w

func _run() -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var p = main.player
	var base := Vector3(0, 0.3, 95)
	base.y = World.height(base.x, base.z) + 0.1
	p.global_position = base + Vector3(0, 0, 30)
	var cam := Camera3D.new()
	cam.fov = 50
	root.add_child(cam)
	cam.make_current()
	for tame in [false, true]:
		var tag := "tamed" if tame else "wild"
		var w := await spawn("wolf", base, tame)
		cam.look_at_from_position(base + Vector3(0.5, 1.0, 2.4), base + Vector3(0.2, 0.55, 0))
		await shot("wolf_%s_side_near" % tag)
		cam.look_at_from_position(base + Vector3(1.6, 0.8, 1.0), base + Vector3(0.45, 0.8, 0))
		await shot("wolf_%s_head" % tag)
		cam.look_at_from_position(base + Vector3(2.4, 1.0, 1.6), base + Vector3(0.2, 0.6, 0))
		await shot("wolf_%s_front_near" % tag)
		cam.look_at_from_position(base + Vector3(0.0, 1.5, 10.0), base + Vector3(0, 0.6, 0))
		await shot("wolf_%s_10m" % tag)
		w.queue_free()
	var b := await spawn("bat", base + Vector3(0, 1.0, 0), false)
	cam.look_at_from_position(base + Vector3(0.5, 2.4, 2.6), base + Vector3(0, 2.1, 0))
	await shot("bat_near")
	cam.look_at_from_position(base + Vector3(0.0, 2.2, 10.0), base + Vector3(0, 2.1, 0))
	await shot("bat_10m")
	b.queue_free()
	print("wolfshots done")
	quit()
