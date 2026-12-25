extends SceneTree
# Needs a window
# Windowed: the opening (M4.6a) with real clicks and keys (Input.parse_input_event): Start Game plays the bedroom, the truck and the goddess;
# every cheat option is refused; three tries and she rolls one; the questions nudge the crystal; the landing; skipping from every beat; and
# never on Load Game or an old save. Run: godot --path godot -s res://tests/openingtest.gd -- <dir>
const Screen := preload("res://scripts/screen.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Classes := preload("res://scripts/classes.gd")
const Skills := preload("res://scripts/skills.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://test/opening_out"
var fails := 0
var checks := 0

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	Engine.set_meta("show_title", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))
	change_scene_to_file("res://main.tscn")
	_run()

func main() -> Node:
	return current_scene

func op() -> Node:
	return main().opening

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 4000) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await frames(2)
	key(k, false)
	await frames(2)

func click_at(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	Input.parse_input_event(m)
	await process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		Input.parse_input_event(e)
		await process_frame
	await frames(2)

func click(b: Button) -> void:
	await click_at(b.get_global_rect().get_center())

func title_button(text: String) -> Button:
	for b in main().menu.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null

# the scene after a reload, set up
func reloaded(old: int) -> void:
	await until(func(): return current_scene != null and current_scene.get_instance_id() != old and current_scene.get("menu") != null)
	await frames(15)

func wait_beat(b: String) -> bool:
	return await until(func(): return op() != null and op().beat == b)

# Space through the typing lines until the beat is one of `beats`
func through(beats: Array, k: Key = KEY_SPACE) -> bool:
	for i in 80:
		if op() == null or beats.has(op().beat):
			return op() != null
		await tap(k)
	return false

func landed() -> bool:
	return await until(func(): return main().opening == null and main().find_children("*", "CanvasLayer", false, false).all(func(c): return c.get_script() == null or not str(c.get_script().resource_path).ends_with("opening.gd")))

# the state a new game must be in after the story
func check_landing(label: String) -> void:
	var m := main()
	var p = m.player
	check(not paused and m.started and m.menu.current == "" and m.hud_node.visible and m.hud_node.playing, "%s: the game runs, HUD shown, no menu" % label)
	check(not p.ui_lock and not m.hud_node.ui_open() and not m.get_viewport().disable_3d and m.post_rect.visible, "%s: in control, no window open, the world drawn" % label)
	check(Cheats.has(p.cheat) and not p.cheat_used, "%s: a cheat skill from the pool (%s)" % [label, p.cheat])
	check(m.arrival == null and p.quests.active.has("tut_status"), "%s: no arrival left, A New Life given" % label)
	var z0: float = p.global_position.z
	key(KEY_W, true)
	await create_timer(1.0).timeout
	key(KEY_W, false)
	await frames(20)
	check(p.global_position.z < z0 - 1.5 and absf(p.global_position.x) < 8.0, "%s: walks in town (z %.1f -> %.1f)" % [label, z0, p.global_position.z])

func frozen_check(label: String) -> void:
	var m := main()
	check(paused and not m.hud_node.visible and m.get_viewport().disable_3d and m.menu.current == "", "%s: world paused and off, HUD hidden, no menu" % label)

# Esc then Esc (No) on the current beat changes nothing
func esc_no(label: String) -> void:
	var o = op()
	var b: String = o.beat
	await tap(KEY_ESCAPE)
	var asked: bool = o.asking_skip()
	var t0: float = o.t + o.bt
	await frames(8)
	var still: bool = o.t + o.bt == t0 and o.beat == b
	await tap(KEY_ESCAPE)
	check(asked and still and not o.asking_skip() and o.beat == b and not o.done, "Esc on %s asks, the story waits, Esc again is No" % label)

# M4.6f A1: head to feet above the dialogue box (and left of the menu when it is up), at both sizes
func check_goddess(label: String) -> void:
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = sz
		await frames(60)                                           # the camera's side slide settles
		var o = op()
		var vs: Vector2 = root.get_visible_rect().size
		var h: float = o.halo.global_position.y - o.goddess.global_position.y + 0.1
		var r: Rect2 = Screen.body_rect(o.cam, o.goddess, h)
		var k: Vector2 = vs / Vector2(o.sv.size)
		r = Rect2(r.position * k, r.size * k)
		var d: Rect2 = o.dialog.get_global_rect()
		check(r.has_area() and o.dialog.visible and r.position.y > 4.0 and r.end.y < d.position.y, "%s at %d: the goddess whole above the dialogue box (%d..%d, box from %d)" % [label, sz.y, r.position.y, r.end.y, d.position.y])
		if o.menu_box.visible:
			var m: Rect2 = o.menu_box.get_global_rect()
			check(not r.intersects(m), "%s at %d: and clear of the menu" % [label, sz.y])
	root.size = Vector2i(1280, 720)
	await frames(3)

func _run() -> void:
	await frames(20)
	check(main().menu.current == "title" and main().opening == null, "boots to the title, no story yet")
	await click(title_button("Start Game"))
	check(op() != null and op().stage == "earth", "Start Game plays the bedroom")
	frozen_check("bedroom")
	var p = main().player
	var pos0: Vector3 = p.global_position
	for k in [KEY_TAB, KEY_M, KEY_I, KEY_J, KEY_F5, KEY_W]:
		await tap(k)
	check(not main().hud_node.map_open and not main().hud_node.bag_open and not main().hud_node.quest_open and (main().hud_node.status_box == null or not main().hud_node.status_box.visible) and main().menu.current == "" and p.global_position == pos0, "no window key or movement works during it")
	check(not FileAccess.file_exists(SaveGame.PATH), "nothing is saved")
	await esc_no("the bedroom")
	check(await wait_beat("line"), "the line comes")
	check(op().name_lbl.text == "You" and op().text_lbl.text == Cheats.LINES.bedroom, "...huh?")
	await esc_no("the line")
	check(await wait_beat("burst"), "the truck bursts in")
	check(op().truck.visible, "the truck is in the room")
	await esc_no("the burst")
	check(await wait_beat("white"), "hard cut to white")
	await esc_no("the white")
	check(await wait_beat("talk"), "the goddess speaks")
	check(op().stage == "void" and op().goddess != null and op().name_lbl.text == "Goddess", "in the void")
	await esc_no("the void")
	# click completes a typing line first, then advances
	var line0: String = op().text_lbl.text
	check(op().typing(), "the line types out")
	await click_at(Vector2(200, 200))
	check(not op().typing() and op().text_lbl.text == line0, "a click completes the line")
	await click_at(Vector2(200, 200))
	check(op().text_lbl.text != line0, "a second click advances")
	await check_goddess("a line")
	await tap(KEY_E)
	await tap(KEY_ENTER)
	check(await through(["menu"]), "Space, Enter, E and click go through to the cheat menu")
	var box: Button = op().menu_btns[0]
	check(box.is_visible_in_tree() and op().menu_btns.size() == Cheats.GRAND.size() + 1 and Cheats.GRAND.size() >= 5, "a menu of %d grand skills and give-me-anything" % Cheats.GRAND.size())
	await esc_no("the menu")
	await check_goddess("the cheat menu")
	await click(op().menu_btns[0])
	check(op().beat == "excuse" and op().text_lbl.text == Cheats.GRAND[0].excuse and op().menu_btns[0].disabled and op().cheat == "" and p.cheat == "", "a click: excuse, greyed, nothing granted")
	await esc_no("an excuse")
	await through(["menu"])
	await tap(KEY_2)
	check(op().beat == "excuse" and op().text_lbl.text == Cheats.GRAND[1].excuse and op().menu_btns[1].disabled and op().cheat == "", "key 2: its excuse, greyed")
	await through(["menu"])
	await tap(KEY_DOWN)                                                  # arrows take the first option left, Enter picks it
	await tap(KEY_ENTER)
	check(op().text_lbl.text == Cheats.GRAND[2].excuse and op().menu_btns[2].disabled and op().cheat == "" and op().tried.size() == 3, "arrows and Enter: the third excuse")
	await tap(KEY_4)
	check(op().tried.size() == 3 and not op().menu_btns[3].disabled, "after three tries no more are taken")
	await tap(KEY_SPACE)                                                 # finishes the excuse
	await tap(KEY_SPACE)
	check(not op().menu_box.visible and op().text_lbl.text == Cheats.LINES.giveup, "she gives up")
	check(await through(["card"]), "the reveal card")
	check(Cheats.has(op().cheat) and op().card.visible and op().card_name.text == Cheats.info(op().cheat).name, "a cheat from the pool: %s" % op().cheat)
	await esc_no("the card")
	await tap(KEY_SPACE)                                                 # completes her line
	await click(op().card_btn)
	check(not op().card.visible, "Continue closes the card")
	check(await through(["question"]), "the small talk begins")
	await esc_no("a question")
	var want := {}
	var picks := [0, 1, 2]
	for i in 3:
		check(op().q_index == i and op().text_lbl.text == Cheats.QUESTIONS[i].q, "question %d" % (i + 1))
		if op().typing():
			check(not op().answer_box.visible, "answers wait for the line")
			await tap(KEY_SPACE)
		check(op().answer_box.visible, "answers shown")
		var j: int = picks[i]
		Cheats.nudge(want, Cheats.QUESTIONS[i].a[j])
		if i == 0:
			await tap(KEY_1)
		elif i == 1:
			await click(op().answer_btns[j])
		else:
			await tap(KEY_DOWN)
			await tap(KEY_DOWN)
			await tap(KEY_DOWN)
			await tap(KEY_ENTER)
	check(op().nudges == want and not want.is_empty(), "the answers give the nudges %s (got %s)" % [want, op().nudges])
	var words := str(Cheats.QUESTIONS).to_lower()
	var named: Array = []
	for w in ["sword", "magic", "bow", "dagger", "staff", "mage", "archer", "acolyte", "thief", "tamer\"", "weapon", "class"]:
		for q in Cheats.QUESTIONS:
			var texts: String = q.q + " " + " ".join(q.a.map(func(a): return a.t))
			if texts.to_lower().contains(w.trim_suffix("\"")):
				named.append(w)
	check(named.is_empty(), "no question names a class, weapon or magic %s" % [named])
	Engine.remove_meta("no_capture")                                     # the landing really takes the mouse
	await through([])
	await landed()
	check(main().arrival != null and not main().started and main().player.ui_lock, "then the arrival (M4.6b), the player held")
	await until(func(): return main().arrival.stage == "talk")
	for i in 20:                                                         # its three lines
		if main().arrival == null:
			break
		await tap(KEY_SPACE)
	check(await until(func(): return main().arrival == null), "the arrival ends after the reaction")
	await frames(5)
	var captured: int = Pointer.mode()
	Engine.set_meta("no_capture", true)
	main().was_captured = false                                          # (giving it back must not pause the game)
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	check(captured == Input.MOUSE_MODE_CAPTURED, "the mouse is captured at the landing")
	p = main().player
	check(p.guild.get("nudges", {}) == want, "the nudges are on the character")
	await check_landing("landing")
	await crystal()
	await loads(want)
	await skips()
	print("\n%d checks, %d failed" % [checks, fails])
	for f in [SaveGame.PATH, Settings.PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit(1 if fails > 0 else 0)

# criterion 3: a nudged grade is one step better, and the crystal at the desk uses the stored nudges
func crystal() -> void:
	var seed := -1
	for s in range(1, 3000):
		var a := Classes.aptitude(s)
		if Classes.GRADES.find(a.mage) >= 3 and a.values().any(func(g): return g == "S" or g == "A"):
			seed = s
			break
	var plain := Classes.aptitude(seed)
	var up := Classes.aptitude(seed, {"mage": 1})
	check(Classes.GRADES.find(up.mage) == Classes.GRADES.find(plain.mage) - 1, "seed %d: mage %s -> %s with the nudge" % [seed, plain.mage, up.mage])
	var p = main().player
	var keep: Dictionary = p.guild.duplicate(true)
	p.guild = {"apt_seed": seed, "nudges": {"mage": 1}}
	main().guild_node._touch()
	check(p.guild.skill_apt == Skills.aptitude(seed, {"mage": 1}), "the crystal reads the stored nudges")
	p.guild = keep
	await frames(3)

func to_title() -> void:
	var old := current_scene.get_instance_id()
	main().quit_to_title()
	await reloaded(old)

func loads(want: Dictionary) -> void:
	var p = main().player
	var cheat: String = p.cheat
	check(SaveGame.save(p), "saved")
	await to_title()
	await click(title_button("Load Game"))
	await frames(20)
	check(main().opening == null and main().started and main().player.cheat == cheat and main().player.guild.get("nudges", {}).size() == want.size(), "Load Game: no story, the skill and nudges back")
	# an old save (version 7, no cheat keys)
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	d.erase("cheat")
	d.erase("cheat_used")
	d.guild.erase("nudges")
	d.version = 7
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	await to_title()
	await click(title_button("Load Game"))
	await frames(20)
	check(main().opening == null and main().started and main().player.cheat == "" and not main().player.cheat_used, "an old save: no story, no cheat")
	await to_title()

# Start Game again (from the title, with a save present) and skip: Esc then No continues, Esc then Yes lands
func skips() -> void:
	await click(title_button("Start Game"))
	check(op() != null, "Start Game with a save still plays the story")
	await wait_beat("line")
	await tap(KEY_ESCAPE)
	await click(op().no_btn)
	check(not op().asking_skip() and op().beat == "line", "No by click: the story goes on")
	await tap(KEY_ESCAPE)
	await tap(KEY_Y)
	check(op().beat == "card" and op().stage == "void" and Cheats.has(op().cheat) and op().card.visible and op().nudges.is_empty(), "Yes: one card with a skill, no nudges")
	await tap(KEY_ESCAPE)
	check(not op().asking_skip() and op().beat == "card", "Esc on the skip card does nothing more")
	await click(op().card_btn)
	await landed()
	check(not main().player.guild.has("nudges"), "no nudges stored")
	await check_landing("skip in the bedroom")
	# the same through the test meta (no title), skipping with one question answered: only that nudge
	Engine.remove_meta("show_title")
	Engine.set_meta("opening", true)
	var old := current_scene.get_instance_id()
	reload_current_scene()
	await reloaded(old)
	check(op() != null and paused, "meta opening: the story plays on a test boot")
	await tap(KEY_ESCAPE)
	await click(op().yes_btn)
	check(op().beat == "card", "Yes by click before anything")
	await tap(KEY_SPACE)
	await landed()
	await check_landing("skip at once")
	old = current_scene.get_instance_id()
	reload_current_scene()
	await reloaded(old)
	await wait_beat("talk")
	await through(["menu"])
	await click(op().menu_btns[Cheats.GRAND.size()])
	check(await through(["card"]), "just give me anything: the card at once")
	await tap(KEY_SPACE)
	await tap(KEY_SPACE)
	await through(["question"])
	await tap(KEY_SPACE)
	await tap(KEY_2)
	var rolled: String = op().cheat
	var want := {}
	Cheats.nudge(want, Cheats.QUESTIONS[0].a[1])
	await tap(KEY_ESCAPE)
	await tap(KEY_Y)
	check(op().beat == "card" and op().cheat == rolled, "skip mid-questions keeps the rolled skill")
	await tap(KEY_SPACE)
	await landed()
	check(main().player.guild.get("nudges", {}) == want and main().player.cheat == rolled, "only the answered question's nudge (%s)" % main().player.guild.get("nudges", {}))
	await check_landing("skip mid-questions")
	Engine.remove_meta("opening")
	old = current_scene.get_instance_id()
	reload_current_scene()
	await reloaded(old)
	check(main().opening == null and main().started, "a plain test boot has no story")
