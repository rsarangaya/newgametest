extends SceneTree
# Needs a window
# Windowed: the status window's Skills section (M4.6b) with real keys, motion and clicks: the rows and their numbers for a mage, a
# fighter and a master, the hover tooltip, the Skill page, Back and Esc, and the stat + buttons. Run: godot --path godot -s res://tests/statuspagetest.gd -- <dir>
const Classes := preload("res://scripts/classes.gd")
const Arts := preload("res://scripts/arts.gd")
const Cheats := preload("res://scripts/cheats.gd")
var out := "user://test/statuspage_out"
var fails := 0
var checks := 0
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

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func mouse_to(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await frames(4)

func click(b: Control) -> void:
	var pos := b.get_global_rect().get_center()
	await mouse_to(pos)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = pos
		e.global_position = pos
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func use_class(cls: String) -> void:
	p.stats.set_class(cls)
	p.equip_class()
	await frames(3)

# the rows a class must show: Item Box, the cheat, the passive, every art of its line
func expected(cls: String, cheat: String) -> Array:
	var ids: Array = ["item_box", cheat, "passive"]
	for e in Arts.hotbar(cls):
		if e[0] != "":
			ids.append(e[0])
	ids.append("sk_other")                            # M4.6e1: the untrained skills (no skill has a level here)
	return ids

func page_text() -> String:
	var s := ""
	for c in hud.skill_view.get_children():
		if c is Label:
			s += (c as Label).text + "\n"
	return s

func inside(c: Control) -> bool:
	var r := c.get_global_rect()
	var vs := root.get_visible_rect().size
	return r.position.x >= 0 and r.position.y >= 0 and r.end.x <= vs.x and r.end.y <= vs.y

func numbers(cls: String) -> void:
	var rows: Array = hud.skill_rows(p)
	for e in Arts.hotbar(cls):
		var a: Dictionary = e[1]
		if str(e[0]) == "" or a.get("todo", false):
			continue
		var row := {}
		for r in rows:
			if r.id == e[0]:
				row = r
		var cost := ("Cost: %d SP" % int(a.sp)) if int(a.sp) > 0 else ("Cost: %d MP" % int(round(float(a.mp) * p.stats.mp_cost())))
		var cd := "Cooldown: %s s" % ("%.1f" % float(a.cd)).trim_suffix(".0")
		check(row.name == a.name and row.lines.has(a.text) and row.lines.has(cost) and row.lines.has(cd), "%s: %s, %s, %s" % [cls, a.name, cost, cd])

func _run() -> void:
	await frames(30)
	hud = main.hud_node
	p = main.player
	p.cheat = "haggler"
	p.guild = {"rank": "F", "points": 0}
	for cls in ["mage", "swordsman"]:
		await use_class(cls)
		await tap(KEY_TAB)
		check(hud.status_box.visible, "%s: Tab opens the status window" % cls)
		var want := expected(cls, "haggler")
		var got: Array = hud.skill_rows(p).map(func(r): return r.id)
		check(got == want and want.size() == 7, "%s rows: %s" % [cls, got])
		check(hud.skill_btns.keys() == want, "%s: a button for each" % cls)
		var passive: Dictionary = Classes.info(cls).passive
		var rows: Array = hud.skill_rows(p)
		check(rows[2].name == passive.name and rows[2].lines == [passive.text] and rows[1].lines.has("Flaw: " + Cheats.info("haggler").flaw), "%s: passive %s and the cheat's flaw" % [cls, passive.name])
		numbers(cls)
		check(inside(hud.status_box), "%s: the window fits 1280x720 (%s)" % [cls, hud.status_box.get_global_rect()])
		await tap(KEY_TAB)
		check(not hud.status_box.visible, "Tab closes it")
	# hover, page, Back, Esc
	await use_class("mage")
	await tap(KEY_TAB)
	await mouse_to(hud.skill_btns["fire_bolt"].get_global_rect().get_center())
	check(hud.tip.visible and hud.tip_name.text == "Fire Bolt" and hud.tip_desc.text.contains("Cost 8 MP") and hud.tip_desc.text.contains("cooldown 1.2 s"), "hover: tooltip '%s' / '%s'" % [hud.tip_name.text, hud.tip_desc.text])
	check(inside(hud.tip), "the tooltip is on screen")
	await mouse_to(Vector2(30, 300))
	check(not hud.tip.visible, "moving away hides it")
	await click(hud.skill_btns["fire_bolt"])
	var text := page_text()
	check(hud.skill_page == "fire_bolt" and hud.skill_view.visible and not hud.skill_list.visible, "click: the Skill page")
	check(text.contains("Fire Bolt") and text.contains("Tier 1") and text.contains(Arts.ARTS.fire_bolt.text) and text.contains("Cost: 8 MP") and text.contains("Cooldown: 1.2 s"), "name, kind, description, numbers")
	await click(hud.skill_back)
	check(hud.skill_page == "" and hud.skill_list.visible and hud.status_box.visible, "Back returns to the list")
	await click(hud.skill_btns["haggler"])
	text = page_text()
	check(text.contains("Haggler") and text.contains("Cheat skill") and text.contains(Cheats.info("haggler").effect) and text.contains("Flaw: " + Cheats.info("haggler").flaw), "the cheat's page has its flaw")
	check(inside(hud.status_box), "the page fits")
	await tap(KEY_ESCAPE)
	check(hud.status_box.visible and hud.skill_page == "" and main.menu.current == "", "Esc goes back, no pause menu")
	await tap(KEY_ESCAPE)
	check(not hud.status_box.visible and main.menu.current == "" and not paused, "a second Esc closes the window")
	await tap(KEY_TAB)
	await click(hud.skill_btns["item_box"])
	await tap(KEY_TAB)
	check(not hud.status_box.visible, "the status key closes it from a page")
	await tap(KEY_TAB)
	check(hud.skill_page == "" and hud.skill_list.visible, "it reopens on the list")
	# stat +
	p.stats.points = 3
	await frames(3)
	var str0: int = p.stats.base.STR
	await click(hud.stat_rows["STR"][1])
	check(p.stats.points == 2 and p.stats.base.STR == str0 + 1, "stat + still spends a point")
	await tap(KEY_TAB)
	# Insight: the MP cost follows the player's numbers; a master's nine arts still fit
	await use_class("archmage")
	await tap(KEY_TAB)
	var rows: Array = hud.skill_rows(p)
	check(rows.size() == 4 + Arts.hotbar("archmage").size(), "a master lists all nine arts (%d rows)" % rows.size())
	check(inside(hud.status_box), "and the window still fits (%s)" % hud.status_box.get_global_rect())
	numbers("archmage")
	await use_class("elder_sage")
	await frames(3)
	numbers("elder_sage")
	await tap(KEY_TAB)
	# a wanderer with no cheat: just the Item Box
	p.cheat = ""
	await use_class("wanderer")
	await tap(KEY_TAB)
	check(hud.skill_btns.keys() == ["item_box", "sk_other"], "adventurer, no cheat: the Item Box and the other skills %s" % [hud.skill_btns.keys()])
	await tap(KEY_TAB)
	print("\n%d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)
