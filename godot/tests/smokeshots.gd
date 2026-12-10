extends SceneTree
# Smoke Bomb over time (screenshots). Run: godot --path godot -s res://tests/smokeshots.gd -- <dir>
var out := "user://smoke"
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
func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout
func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	var p = main.player
	p.global_position = Vector3(0, 0.3, 95)
	p.stats.set_class("rogue")
	p.equip_class()
	p.stats.full()
	await wait(0.5)
	p._use_art(2)
	for t in [0.3, 1.0, 2.5, 4.5]:
		await wait(t - (0.0 if t == 0.3 else 0.0))
		await shot("smoke_%.1f" % t)
	quit()
