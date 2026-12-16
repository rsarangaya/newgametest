extends SceneTree
# Windowed: HUD screenshots with the 3D view switched off, so every pixel is the HUD's and two runs can be compared exactly:
# the full HUD (a Mage with a lock-on target, three cooldowns running at fixed values, three system messages, a potion on the quick slot,
# the minimap), the same with the bag open, and an idle one (Swordsman, nothing running). With a second argument (the directory of an
# earlier run) the pictures are compared and the number of differing pixels is printed.
# Run: godot --path godot -s res://tests/hudshots.gd -- <dir> [<earlier dir>]
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://hudshots"
var ref := ""
var main: Node
var p
var hud
var pin_on := false
var hint_pin := false
var diffs := 0

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		ref = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func pin() -> void:
	while pin_on or hint_pin:
		await process_frame
		if hint_pin:
			hud.hint_t = 6.0
		if not pin_on:
			continue
		for k in hud.feed_items:
			k[1] = 99.0
		var bar: Array = p.arts_bar()
		for i in mini(3, bar.size()):
			if bar[i][0] != "":
				p.art_cd[bar[i][0]] = 7.3 + i
		p.stats.mp = p.stats.max_mp() * 0.7

func shot(n: String) -> void:
	await wait(0.4)
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(n + ".png"))
	if ref != "" and FileAccess.file_exists(ref.path_join(n + ".png")):
		var im0 := Image.load_from_file(ref.path_join(n + ".png"))
		var d := 0
		var minx := 9999
		var maxx := -1
		var miny := 9999
		var maxy := -1
		if im0.get_size() != im.get_size():
			d = -1
		else:
			for y in im.get_height():
				for x in im.get_width():
					if x > 580 and x < 680 and y > 310 and y < 390:
						continue                                         # the aiming reticle turns with the clock
					if im.get_pixel(x, y) != im0.get_pixel(x, y):
						d += 1
						minx = mini(minx, x)
						maxx = maxi(maxx, x)
						miny = mini(miny, y)
						maxy = maxi(maxy, y)
		print("DIFF %s: %d pixels differ%s" % [n, d, (" in x %d-%d y %d-%d" % [minx, maxx, miny, maxy]) if d > 0 else ""])
		diffs += maxi(d, 0)

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	hud.playing = true
	hud.hint_t = 0.0
	root.get_viewport().disable_3d = true
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	p.global_position = Vector3(0, World.height(0, 13) + 0.3, 13)
	p.yaw = 0.0
	p.stats.set_class("mage")
	p.equip_class()
	p.stats.level = 7
	p.stats.points = 3
	p.stats.full()
	p.money = 1234
	p.inv.add("potion_hp", 5)
	p.inv.add("goblin_ear", 3)
	p.quick = "potion_hp"
	var g: Node3D = Monster.new()
	main.add_child(g)
	g.setup("goblin", p.global_position + Vector3(0, 0, -8), 77)
	g.player = p
	g.stats.hp = g.stats.max_hp() * 0.6
	g.state = "wander"
	g.set_physics_process(false)
	p.lock_target = g
	for i in 3:
		p.sys_queue.append("System message number %d" % (i + 1))
	pin_on = true
	pin()
	await wait(1.0)
	await shot("hud_full")
	hud.toggle_bag()
	await wait(0.5)
	await shot("hud_bag")
	hud.toggle_bag()
	pin_on = false
	await wait(0.3)
	for k in hud.feed_items:
		k[1] = 0.01
	p.lock_target = null
	p.art_cd.clear()
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.full()
	await wait(1.0)
	await shot("hud_idle")
	# the same with the first-run hint and a key-cap prompt up
	hint_pin = true
	pin()
	await wait(0.5)
	await shot("hud_hint")
	hint_pin = false
	print("HUDSHOTS done, total differing pixels %d" % diffs)
	quit()
