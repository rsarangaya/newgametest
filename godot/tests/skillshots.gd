extends SceneTree
# Windowed: screenshots of the skills (M4.6e1) at 1280x720 and 1920x1080: the Skills column, a tooltip, the Magic tree, the hotbar with
# Blast, a Blast cast with its circle, and a full column. Run: godot --path godot -s res://tests/skillshots.gd -- <dir>
const Skills := preload("res://scripts/skills.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://test/skill_shots"
var main: Node
var p
var hud
var base: Vector3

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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await frames(4)
	key(k, false)
	await frames(4)

func mouse_to(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await frames(8)

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	print("shot ", n)

func _run() -> void:
	await create_timer(3.0).timeout
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	p.cheat = "haggler"
	p.guild = {"rank": "F", "points": 0}
	p.quests.done["tut_status"] = 1
	p.quests.active.erase("tut_status")
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await frames(20)
		await _shots("%d" % sz.y)
	quit()

func _shots(tag: String) -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	p.stats.set_class("wanderer")
	p.equip_class()
	p.eq.slots["main"] = "iron_dagger"
	p.refresh_gear()
	p.skills = {}
	p.skill_nodes = []
	p.skill_pts = 2
	p.learn_node("blast")
	Skills.set_level(p.skills, "magic", 3)
	Skills.set_level(p.skills, "stealth", 1)
	p.skill_xp("stealth", 8.0)
	p.skill_pts = 2
	p.skill_rev += 1
	p.global_position = base
	p.yaw = 0.0
	p.pitch = -0.2
	p.stats.full()
	await frames(20)
	await tap(KEY_TAB)
	await shot("01_skills_column_" + tag)
	await mouse_to(hud.skill_btns["sk_magic"].get_global_rect().get_center())
	await shot("02_tooltip_" + tag)
	hud.open_skill("sk_magic")
	await frames(8)
	await shot("03_magic_tree_" + tag)
	await mouse_to(hud.node_btns["mana_thrift"].get_global_rect().get_center())
	await shot("04_node_tooltip_" + tag)
	hud.learn_ask = "mana_thrift"
	await frames(8)
	await shot("05_confirm_" + tag)
	hud.open_skill("sk_other")
	await frames(8)
	await shot("06_other_skills_" + tag)
	await tap(KEY_TAB)
	await mouse_to(Vector2(20, 200))
	await frames(10)
	await shot("07_hotbar_" + tag)
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup("slime", base + Vector3(0, 0, -7.0), 3)
	m.player = p
	m.set_physics_process(false)
	p.lock_target = m
	await frames(10)
	await tap(KEY_1)
	await create_timer(0.1).timeout
	await shot("08_blast_cast_" + tag)
	await create_timer(0.15).timeout
	await shot("09_blast_bolt_" + tag)
	await create_timer(1.5).timeout
	# M4.8r: the four-node trees, the hover over the second art, and a Beast Ally fight
	for m2 in get_nodes_in_group("monsters"):
		m2.queue_free()
	p.stats.set_class("wanderer")
	p.equip_class()
	p.eq.slots["main"] = "iron_dagger"
	p.refresh_gear()
	p.skills = {}
	p.skill_nodes = []
	for id in Skills.class_skills():
		Skills.set_level(p.skills, id, 3)
		p.skill_nodes.append(Skills.SKILLS[id].tree[0])
	p.skill_pts = 3
	p.skill_rev += 1
	await tap(KEY_TAB)
	for id in Skills.class_skills():
		hud.open_skill("sk_" + id)
		await frames(8)
		await shot("11_tree_%s_%s" % [id, tag])
	hud.open_skill("sk_taming")
	await frames(8)
	await mouse_to(hud.node_btns["beast_ally"].get_global_rect().get_center())
	await shot("12_ally_tooltip_" + tag)
	await tap(KEY_TAB)
	await mouse_to(Vector2(20, 200))
	p.skill_nodes = ["calm_beast", "beast_ally"]
	p.skill_rev += 1
	p.global_position = base
	p.yaw = 0.0
	p.pitch = -0.3
	p.stats.full()
	p.art_cd = {}
	var wolf: Node3D = Monster.new()
	main.add_child(wolf)
	wolf.setup("wolf", base + Vector3(-2.0, 0, -5.0), 5)
	wolf.player = p
	var prey: Node3D = Monster.new()
	main.add_child(prey)
	prey.setup("slime", base + Vector3(2.0, 0, -8.0), 7)
	prey.player = p
	prey.stats.base.VIT = 4000
	prey.stats.full()
	prey.state = "chase"
	p.lock_target = wolf
	await frames(10)
	await tap(KEY_2)
	await create_timer(2.5).timeout
	p.lock_target = null
	await shot("13_beast_ally_" + tag)
	await create_timer(1.5).timeout
	await shot("14_beast_ally_fight_" + tag)
	p.end_ally()
	wolf.queue_free()
	prey.queue_free()

	# a full column: a master with every skill
	p.stats.set_class("archmage")
	p.equip_class()
	for id in Skills.ORDER:
		Skills.set_level(p.skills, id, 2)
	p.skill_rev += 1
	p.lock_target = null
	await tap(KEY_TAB)
	await shot("10_full_column_" + tag)
	await tap(KEY_TAB)
	# MX.1b: the Guard line, on a Knight (inherited from the Swordsman)
	p.stats.set_class("knight")
	p.equip_class()
	p.skill_rev += 1
	await tap(KEY_TAB)
	print("status text: ", hud.status_lines.text.replace("\n", " | "))
	await shot("15_guard_status_" + tag)
	await tap(KEY_TAB)
