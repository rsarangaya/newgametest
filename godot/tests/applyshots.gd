extends SceneTree
# Windowed: screenshots of the crystal and applying for a class (M4.6e2) at 1280x720 and 1920x1080: the skill reading with the awakened
# skill, the card, the refusal, the apply window with met and unmet rows, the question, the class card, the skill page with its grade.
# Each size is its own run (a window resized with a panel open keeps stale button widths).
# Run: godot --path godot -s res://tests/applyshots.gd -- <dir> [1080]
const Skills := preload("res://scripts/skills.gd")
var out := "user://test/apply_shots"
var main: Node
var p
var hud
var g
var I
var size := Vector2i(1280, 720)

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1 and a[1] == "1080":
		size = Vector2i(1920, 1080)
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(size)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(n: String) -> void:
	await frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("%s_%d.png" % [n, size.y]))
	print("shot ", n, " ", size.y)

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await frames(4)

func click(text: String) -> void:
	await frames(8)
	for b in g.find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
			var pos: Vector2 = root.get_final_transform() * (b as Button).get_global_rect().get_center()     # events come in window pixels
			var m := InputEventMouseMotion.new()
			m.position = pos
			Input.parse_input_event(m)
			await frames(3)
			for down in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.position = pos
				e.pressed = down
				Input.parse_input_event(e)
				await frames(3)
			await frames(8)
			return
	print("no button ", text)

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = -0.2
	await frames(30)

func talk() -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await frames(30)

func _run() -> void:
	await frames(120)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	g = main.guild_node
	I = main.interior_node
	p.quests.done["tut_status"] = 1
	p.quests.active.erase("tut_status")
	var b: Dictionary = I.buildings[0]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await frames(60)
	p.guild = {"apt_seed": 11}
	await talk()
	await shot("01_welcome")
	await click("Register")
	await click("Continue")
	await click("Touch the crystal")
	for i in 2000:
		if g.open and g.box.find_child("grade_magic", true, false) != null:
			break
		await process_frame
	await shot("02_reading")
	await click("Receive guild card")
	await shot("03_card")
	await tap(KEY_ESCAPE)
	while p.stats.level < 3:
		p.add_xp(p.stats.xp_next() - p.stats.xp)
	await talk()
	await click("Apply for a class")
	await shot("04_refusal")
	await tap(KEY_ESCAPE)
	while p.stats.level < 5:
		p.add_xp(p.stats.xp_next() - p.stats.xp)
	hud.debugview.act_skill("magic", 3)
	hud.debugview.act_skill("sword", 2)
	await talk()
	await shot("05_ready_card")
	await click("Apply for a class")
	await shot("06_apply")
	await click("apply_mage")
	await shot("07_confirm")
	await click("Yes, become a Mage")
	await shot("08_mage_card")
	await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	await frames(20)
	await shot("09_status_skills")
	hud.open_skill("sk_magic")
	await shot("10_skill_page")
	quit(0)
