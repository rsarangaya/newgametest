extends SceneTree
# Windowed: pictures of the quest tracker (top left) and the quest log (J): active tab with a quest picked, the abandon question, the
# empty log and the Done tab, at 1280x720 and 1920x1080. Run: godot --path godot -s res://tests/questshots.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
var out := "user://questshots"
var fails := 0
var checks := 0
var main: Node
var p
var hud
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

func shots(tag: String) -> void:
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

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	for m in get_nodes_in_group("monsters"):
		m.hide()
		m.set_physics_process(false)
	p.global_position = Vector3(4.6, 0.5, 130.0)
	p.quests = Quests.blank()
	p.guild = {"name": "Tester", "rank": "F", "points": 0}
	Quests.accept(p, "slime_farm")
	Quests.accept(p, "herbs")
	Quests.accept(p, "first_steps")
	p.quest_kill("slime")
	p.quest_kill("slime")
	p.inv.add("healing_herb", 3)
	Quests.check_bag(p)
	p.quests.done["first_steps"] = 1
	await wait(0.5)
	await shots("w1280")
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.5)
	await shots("w1920")
	# finished quest and an empty log
	p.inv.add("healing_herb", 2)
	await wait(0.6)
	await snap("w1920_tracker_ready")
	p.quests = Quests.blank()
	p.quest_rev += 1
	hud.toggle_quests()
	await snap("w1920_log_empty")
	hud.toggle_quests()
	check(made.size() == 12, "pictures: %s" % ", ".join(made))
	print("quest shots: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)
