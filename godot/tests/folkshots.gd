extends SceneTree
# Windowed: the fantasy townsfolk (models/folk_*.glb) side by side on the open south road, idling, with the player for scale;
# a wide shot and a close-up of the faces. Run: godot --path godot -s res://tests/folkshots.gd -- <dir>
const Standee := preload("res://scripts/standee.gd")
const FOLK := ["folk_farmer", "folk_labourer", "folk_baker", "folk_weaver", "folk_hunter", "folk_scout", "folk_elder", "folk_ranger"]
var out := "user://folk"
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
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func _run() -> void:
	await create_timer(4.0).timeout
	main.hud_node.visible = false
	var base := Vector3(0, 0, 100)
	main.player.global_position = base + Vector3(-5.0, 0.3, 0)
	main.player.yaw = 0.0
	for i in FOLK.size():
		var s := Standee.new()
		main.add_child(s)
		s.setup(FOLK[i], base + Vector3(-3.5 + i * 1.0, 0, 0), base + Vector3(-3.5 + i * 1.0, 0, 5))
		if i == 2:
			s.act("talk")
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.make_current()
	cam.look_at_from_position(base + Vector3(-0.8, 1.3, 7.5), base + Vector3(-0.8, 0.95, 0))
	await create_timer(1.5).timeout
	await shot("folk_all")
	cam.look_at_from_position(base + Vector3(-2.5, 1.65, 2.2), base + Vector3(-2.5, 1.5, 0))
	await create_timer(0.5).timeout
	await shot("folk_faces_left")
	cam.look_at_from_position(base + Vector3(1.5, 1.65, 2.2), base + Vector3(1.5, 1.5, 0))
	await create_timer(0.5).timeout
	await shot("folk_faces_right")
	quit()
