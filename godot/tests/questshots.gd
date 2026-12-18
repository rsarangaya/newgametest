extends SceneTree
# Windowed: pictures of the quest tracker (top left), the quest log (J), the guild's quest board window, the herb spots near and far, the farmer
# and the message feed during a hunt, at 1280x720 and 1920x1080. Run: godot --path godot -s res://tests/questshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
var out := "user://questshots"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var farm
var made: Array = []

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

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func snap(n: String) -> void:
	await wait(0.3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	made.append(n + ".png")

func put(pos: Vector3, look_at_: Vector3, pitch := -0.15) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await wait(0.6)

func clear_feed() -> void:
	hud.feed_items.clear()
	for c in hud.feed.get_children():
		c.queue_free()
	p.sys_queue.clear()

func shots(tag: String) -> void:
	# the tracker and the log, with a hunt and a herb job going
	p.quests = Quests.blank()
	p.quests.done["herbs"] = 1
	p.guild = {"name": "Tester", "rank": "F", "points": 15}
	p.inv.clear()
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "herbs")
	p.quest_kill("slime")
	p.quest_kill("slime")
	p.inv.add("healing_herb", 3)
	Quests.check_bag(p)
	await put(Vector3(-5.0, 0.0, 90.0), Vector3(-5.0, 0.0, 104.0))
	hud.quest_seen = -1
	await snap(tag + "_tracker")
	hud.toggle_quests()
	hud.questview.set_tab(0)
	hud.questview.select("slime_farm")
	await snap(tag + "_log_slime")
	hud.questview.select("herbs")
	await snap(tag + "_log_herbs")
	hud.questview.act_abandon()
	await snap(tag + "_log_abandon_question")
	hud.questview.confirm_no()
	hud.questview.set_tab(1)
	await snap(tag + "_log_done")
	hud.toggle_quests()
	# the board
	p.quests = Quests.blank()
	p.quests.done["herbs"] = 1
	p.quest_rev += 1
	hud.open_board()
	await snap(tag + "_board_list")
	hud.boardview.select("slime_farm")
	await snap(tag + "_board_slime")
	hud.boardview.act_accept()
	await snap(tag + "_board_taken")
	hud.close_shop()
	var gd: Dictionary = p.guild
	p.guild = {}
	hud.open_board()
	await snap(tag + "_board_unregistered")
	hud.close_shop()
	p.guild = gd
	# the herbs, near and far, and the farmer (the feed cleared: it waited while the windows were open)
	clear_feed()
	await put(farm.spot_pos(1) + Vector3(5.0, 0, 3.0), farm.spot_pos(1) + Vector3(0, 0.5, 0), -0.2)
	await snap(tag + "_herbs_near")
	await put(farm.spot_pos(1) + Vector3(2.0, 0, 0.5), farm.spot_pos(1), -0.35)
	await snap(tag + "_herb_prompt")
	await put(Vector3(-53.0, 0.0, 141.0), Vector3(-52.0, 0.0, 111.0), -0.08)
	await snap(tag + "_herbs_far")
	var fp: Vector3 = farm.farmer.global_position
	await put(fp + Vector3(3.2, 0, -3.2), fp + Vector3(0, 1, 0), -0.1)
	await snap(tag + "_farmer")
	await put(fp + Vector3(1.6, 0, -1.4), fp + Vector3(0, 1, 0), -0.1)
	farm.farmer.speak("Mind the slimes in the east fields, they ruin the wheat.", 6.0)
	await snap(tag + "_farmer_talk")
	# the feed during a hunt: many kills, one box for the quest
	await put(Vector3(56, 0.5, 140), Vector3(56, 0, 153))
	p.quests = Quests.blank()
	p.quests.done["herbs"] = 1
	Quests.accept(p, "slime_farm")
	clear_feed()
	p.quest_kill("slime")
	p.system("Obtained: Slime core x1")
	p.quest_kill("slime")
	p.quest_kill("slime")
	p.system("Found: Linen cap (common cloth)")
	p.quest_kill("slime")
	await snap(tag + "_feed_hunt")
	check(hud.feed_items.size() <= 5, "%s: the feed shows %d boxes" % [tag, hud.feed_items.size()])

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	for c in main.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("farm.gd"):
			farm = c
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	for m in get_nodes_in_group("monsters"):
		m.hide()
		m.set_physics_process(false)
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	check(made.size() == 30, "pictures: %d" % made.size())
	print("quest shots: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)
