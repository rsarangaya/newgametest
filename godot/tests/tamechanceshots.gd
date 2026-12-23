extends SceneTree
# Windowed pictures of Tame's shown chance at 1280x720 and 1920x1080: locked (beside the target frame, with messages under it) and under the
# crosshair (no frame), and after a failed roll. Run: godot --path godot --quit-after 6000 -s res://tests/tamechanceshots.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://tamechance"
var main: Node
var p
var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)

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
	print("shot %s  pct %d  rect %s  frame %s" % [n, main.hud_node.tame_pct, str(main.hud_node.tame_rect), str(main.hud_node.target_rect)])

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.level = 5
	p.stats.full()
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	p.global_position = base
	p.prev_pos = base
	p.cur_pos = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.2
	var w: Node3D = Monster.new()
	main.add_child(w)
	w.setup("wolf", base + Vector3(0, 0, -4.5), 15)
	w.player = p
	w.set_physics_process(false)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(size)
		var tag := str(size.y)
		w.stats.hp = w.stats.max_hp() * 0.35
		p.stats.full()
		p.combat_t = 0.0
		p.lock_target = w
		await wait(1.5)
		p.system("A message under the target frame")
		p.system("And a second one")
		await wait(0.6)
		await shot("locked_%s" % tag)
		p.lock_target = null
		p.combat_t = 0.0
		await wait(4.5)
		await shot("crosshair_%s" % tag)
		p.lock_target = w
		p.tame_roll = func(): return 0.999
		p.art_cd.clear()
		p._use_art(1)
		await wait(1.6)
		await shot("broke_free_%s" % tag)
		await wait(1.0)
	print("tamechanceshots done")
	quit(0)
