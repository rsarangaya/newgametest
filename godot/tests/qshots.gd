extends SceneTree
# Screenshots of one spot at Low, Medium and High (and optionally the tree/outline settings): the quality presets side by side.
# Run: godot --path godot --quit-after 3000 -s res://tests/qshots.gd -- <out dir> [spot] [q ...]
const Settings := preload("res://scripts/settings.gd")
const World := preload("res://scripts/world.gd")
var main: Node
var out := "user://qshots"
const SPOTS := {
	"square": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	"bridge": [Vector3(0, 0, 100), Vector3(0, 0, 70), -0.1],
	"gate": [Vector3(0, 0, 68), Vector3(0, 4, 55), 0.0],
	"meadow": [Vector3(-70, 0, 20), Vector3(-110, 0, -20), -0.08],
	"forest": [Vector3(0, 0, -108), Vector3(0, 4, -134), -0.02],
	"far": [Vector3(0, 0, 95), Vector3(0, 8, -40), 0.12],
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
	_run(a)

func _run(a: PackedStringArray) -> void:
	var spot := a[1] if a.size() > 1 else "square"
	var qs: Array = []
	for i in range(2, a.size()):
		qs.append(int(a[i]))
	if qs.is_empty():
		qs = [0, 1, 2]
	await create_timer(2.0, true, false, true).timeout
	var p = main.player
	var v: Array = SPOTS[spot]
	var pos: Vector3 = v[0]
	var d: Vector3 = v[1] - pos
	p.global_position = Vector3(pos.x, World.height(pos.x, pos.z) + 0.3, pos.z)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = v[2]
	for q in qs:
		Settings.quality = q
		Settings.apply_graphics(main)
		await create_timer(1.5, true, false, true).timeout
		var img := root.get_viewport().get_texture().get_image()
		img.save_png(out.path_join("%s_q%d.png" % [spot, q]))
		print("saved ", spot, " q", q)
	quit(0)
