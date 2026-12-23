extends SceneTree
# Windowed: pictures of debug mode: the Options screen with the switch (each tab), the DEBUG mark with the overlay under a full quest tracker,
# the mark indoors, and the panel, at 1280x720 and 1920x1080.
# Run: godot --path godot -s res://tests/debugshots.gd -- <dir>
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
var out := "user://debugshots"
var main: Node
var p
var hud

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DirAccess.remove_absolute(Settings.PATH)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func snap(n: String) -> void:
	await frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n)

func _run() -> void:
	await frames(30)
	p = main.player
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)
	Settings.debug = true
	main.menu.debug_check.set_pressed_no_signal(true)
	p.stats.set_class("swordsman")
	p.equip_class()
	hud.debugview.act_rank("S")
	Quests.refresh(p, 3)
	var n := 0
	for id in Quests.DEFS.keys():
		if n < 3:
			var prog: Array = []
			for o in Quests.objectives(str(id)):
				prog.append(0)
			p.quests.active[str(id)] = {"progress": prog, "track": true}
			n += 1
	p.quest_rev += 1
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var tag := "%d" % size.y
		DisplayServer.window_set_size(size)
		await frames(40)
		main._set_menu("pause")
		main.menu.back_to = "pause"
		main.menu.open("options")
		for t in ["Controls", "Sound", "Graphics"]:
			main.menu._show_tab(t)
			await snap("options_%s_%s" % [t.to_lower(), tag])
		main._set_menu("")
		hud.debug_overlay = true
		p.system("Quest updated: a long title of a contract at the board (1/3)")
		await snap("hud_%s" % tag)
		hud.toggle_debug()
		hud.debugview.act_give("potion_hp", 2)
		await snap("panel_%s" % tag)
		hud.debugview.item_ob.show_popup()
		await snap("panel_list_%s" % tag)
		hud.toggle_debug()
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await frames(30)
	main.interior_node.enter("inn")
	for i in 600:
		if main.interior_node.inside == "inn" and not main.interior_node.busy:
			break
		await process_frame
	await snap("indoors_720")
	DirAccess.remove_absolute(Settings.PATH)
	Settings.defaults()
	quit(0)
