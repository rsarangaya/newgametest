extends SceneTree
# Windowed screenshots of the arrival, the races, the tutorial banner and the status window (M4.6b) at 1280x720 and 1920x1080.
# Run: godot --path godot -s res://tests/arrivalshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const Arrival := preload("res://scripts/arrival.gd")
var out := "user://test/arrivalshots"
var main: Node
var p
var hud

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

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + ".png"))
	print("shot %s %s" % [n, img.get_size()])

# a camera in front of a townsperson (its own facing), at head height
func close_up(n: Node3D, name: String, turn := 0.35) -> void:
	var cam := Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	n.set_physics_process(false)
	var yaw: float = n.yaw
	var f := Vector3(-sin(yaw), 0, -cos(yaw)).rotated(Vector3.UP, turn)       # turn: 0 = from the front, PI/2 the side, PI behind
	var h := 1.5 if n.race != "dwarf" else 1.1
	cam.position = n.global_position + f * 2.3 + Vector3.UP * (h + 0.2)
	cam.look_at(n.global_position + Vector3.UP * (h - 0.25))
	cam.current = true
	await frames(30)
	await shot(name)
	cam.queue_free()
	main.cam_node.cam.make_current()
	n.set_physics_process(true)

func _run() -> void:
	await frames(30)
	p = main.player
	hud = main.hud_node
	p.cheat = "lucky"
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var s := "_%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(20)
		p.quests = Quests.blank()
		p.quest_rev += 1
		for it in hud.feed_items:                # no messages left over from the other size
			it[0].queue_free()
		hud.feed_items.clear()
		p.sys_queue.clear()
		# the pan and the reaction
		main.start_arrival()
		var a = main.arrival
		await frames(3)
		for u in [0.05, 0.5, 0.72, 0.85]:
			a.t = Arrival.PAN_TIME * u
			await frames(4)
			await shot("pan_%02d%s" % [int(u * 100), s])
		a.t = Arrival.PAN_TIME
		await frames(4)
		a.advance()
		await frames(20)
		await shot("reaction1" + s)
		a.advance()
		a.advance()
		a.advance()
		await frames(20)
		await shot("reaction3" + s)
		a.advance()
		a.advance()
		await frames(30)
		hud.hint_t = 0.0
		await shot("banner" + s)
		# the status window: list with the banner under it, a tooltip, the cheat's page
		hud.toggle_status()
		await frames(10)
		await shot("status" + s)
		var b: Button = hud.skill_btns[p.cheat]
		var m := InputEventMouseMotion.new()
		m.position = b.get_global_rect().get_center()
		m.global_position = m.position
		Input.parse_input_event(m)
		await frames(10)
		await shot("tooltip" + s)
		m = InputEventMouseMotion.new()
		m.position = Vector2(10, 300)
		m.global_position = m.position
		Input.parse_input_event(m)
		hud.open_skill(p.cheat)
		await frames(10)
		await shot("skillpage" + s)
		hud.toggle_status()
		await frames(5)
		# a mage and a master, for the long lists
		p.stats.set_class("mage")
		p.equip_class()
		hud.toggle_status()
		await frames(10)
		await shot("status_mage" + s)
		hud.toggle_status()
		p.stats.set_class("archmage")
		p.equip_class()
		hud.toggle_status()
		await frames(10)
		await shot("status_master" + s)
		hud.open_skill(str(p.arts_bar()[0][0]))
		await frames(10)
		await shot("skillpage_art" + s)
		hud.toggle_status()
		p.stats.set_class("wanderer")
		p.equip_class()
		# the races
		# one of each on the open road, the others and the HUD out of the picture
		var seen := {}
		hud.visible = false
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		hud.feed.visible = false
		for n in main.people_list:
			n.visible = false
		p.global_position = Vector3(14, 0.2, 30)
		for n in main.people_list:
			if n.race != "" and not seen.has(n.race):
				seen[n.race] = true
				n.visible = true
				n.global_position = Vector3(0.0, 0.0, 24.0)
				n.yaw = PI
				n.velocity = Vector3.ZERO
				await frames(20)
				await close_up(n, "race_%s%s" % [n.race, s])
				await close_up(n, "race_%s_side%s" % [n.race, s], PI * 0.5)
				await close_up(n, "race_%s_back%s" % [n.race, s], PI * 0.83)
				n.visible = false
		for n in main.people_list:
			n.visible = true
		hud.visible = true
		hud.process_mode = Node.PROCESS_MODE_INHERIT
		p.global_position = Vector3(0, 0.2, 10)
	quit()
