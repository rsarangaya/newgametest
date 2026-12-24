extends SceneTree
# Needs a window
# Windowed: the HUD. Checks that the controls box is gone, the skill circles show the right icon per slot (Mage, Swordsman), the cooldown
# sweep shows after casting and clears (with the ready pulse), a skill dims when MP is short, the tooltip shows on hover with the mouse free,
# the target frame follows the lock-on, the minimap is top right, the Status button opens the window, and the Controls and Credits
# pages open from the Esc menu. Screenshots at 1280x720 and 1920x1080.
# Run: godot --path godot -s res://tests/hudtest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://hud"
var fails := 0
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
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func shot(n: String) -> Image:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(n + ".png"))
	return im

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.06)

func mouse_to(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await wait(0.25)

func click(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.08)

func hit_of(kind: String, id: String) -> Dictionary:
	for h in hud.hits:
		if h.kind == kind and h.id == id:
			return h
	return {}

func spawn(kind: String, at: Vector3) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 7)
	m.player = p
	m.stats.base.VIT = 80
	m.stats.full()
	m.state = "idle"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func button(screen: String, text: String) -> Button:
	for b in main.menu.screens[screen].find_children("*", "Button", true, false):
		if (b as Button).text == text:
			return b
	return null

func set_class(cls: String) -> void:
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.art_cd.clear()
	await wait(0.4)

# the screenshots of one window size
func shots(sfx: String, first: bool) -> void:
	var vs := root.get_visible_rect().size
	await set_class("mage")
	await clear()
	p.lock_target = null
	p.stats.points = 3
	await wait(0.3)
	await shot("01_town_" + sfx)
	# a fight: a slime locked on, Fire Bolt on cooldown, a goblin in the background
	var base: Vector3 = p.global_position
	var sl := spawn("goblin", base + Vector3(0, 0, -6))
	p.lock_target = sl
	p.combat_t = 6.0
	await tap(KEY_1)
	await wait(0.5)
	await shot("02_fight_" + sfx)
	if first:
		check(hud.target_shown and hud.target_name == "Goblin", "the target frame shows the locked goblin (%s)" % hud.target_name)
		check(float(hud.slot_info[0].sweep) > 0.0 and float(hud.slot_info[0].cd) > 0.0, "the cooldown sweep shows after casting Fire Bolt (cd %.1f)" % float(hud.slot_info[0].cd))
		check(not bool(hud.slot_info[1].dim) and float(hud.slot_info[1].sweep) == 0.0, "Ice Lance is ready")
	# low MP
	p.stats.mp = 3.0
	await wait(0.3)
	await shot("03_low_mp_" + sfx)
	if first:
		check(bool(hud.slot_info[1].dim) and bool(hud.slot_info[2].dim), "skills dim when MP is too low")
	p.stats.mp = p.stats.max_mp()
	p.lock_target = null
	await clear()
	# the tooltip, mouse free
	p.art_cd.clear()
	await wait(0.4)
	var h := hit_of("art", "ice_lance")
	await mouse_to(h.c)
	await shot("04_tooltip_" + sfx)
	if first:
		check(hud.tip.visible and hud.tip_name.text == "Ice Lance", "the tooltip shows on hover (%s)" % hud.tip_name.text)
		check(hud.tip_meta.text.contains("12 MP") and hud.tip_meta.text.contains("4"), "it lists the cost and cooldown (%s)" % hud.tip_meta.text)
	var cim := await shot("05_skillbar_" + sfx)
	var w := cim.get_width()
	var ht := cim.get_height()
	var crop := cim.get_region(Rect2i(int(w * 0.18), ht - int(ht * 0.2), int(w * 0.64), int(ht * 0.2)))
	crop.resize(crop.get_width() * 2, crop.get_height() * 2, Image.INTERPOLATE_LANCZOS)
	crop.save_png(out.path_join("05_skillbar_closeup_" + sfx + ".png"))
	await mouse_to(Vector2(vs.x * 0.5, vs.y * 0.3))
	if first:
		check(not hud.tip.visible, "the tooltip hides when the mouse moves away")
	# the Esc menu pages
	main.pause()
	await wait(0.4)
	await shot("06_pause_" + sfx)
	button("pause", "Controls").pressed.emit()
	await wait(0.5)
	await shot("07_controls_" + sfx)
	if first:
		check(main.menu.current == "controls" and main.menu.ctl_grids[0].get_child_count() > 4, "the Controls page opens from the pause menu")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	if first:
		check(main.menu.current == "pause", "Esc goes back to the pause menu")
	button("pause", "Credits").pressed.emit()
	await wait(0.5)
	await shot("08_credits_" + sfx)
	if first:
		check(main.menu.current == "credits", "the Credits page opens from the pause menu")
		check(button("title", "Credits") != null, "the title menu has Credits too")
	main.resume()
	await wait(0.4)

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	# ---- the controls box is gone ----
	check(hud.get("help_box") == null and not hud.has_method("refresh_help"), "the controls help box is gone")
	check(hud.quest_box != null and not hud.quest_box.visible, "the quest area exists and is hidden while empty")
	# ---- icons per slot ----
	await set_class("mage")
	await wait(0.3)
	var ids: Array = []
	for s in hud.slot_info:
		ids.append(s.icon)
	check(ids == ["fire_bolt", "ice_lance", "thunder"], "Mage slots show fire_bolt, ice_lance, thunder: %s" % str(ids))
	await set_class("swordsman")
	await wait(0.3)
	ids = []
	for s in hud.slot_info:
		ids.append(s.icon)
	check(ids == ["power_slash", "whirlwind", "war_cry"], "Swordsman slots show power_slash, whirlwind, war_cry: %s" % str(ids))
	for s in hud.slot_info:
		check(Icons_has(s.icon), "icon file exists: " + s.icon)
	# a Guardian shows the Swordsman's three, then its own
	await set_class("guardian")
	await wait(0.3)
	check(hud.slot_info.size() == 6 and hud.slot_info[3].icon == "shield_bash", "a Guardian has six circles, the second three starting with shield_bash")
	# ---- the minimap is top right ----
	var vs := root.get_visible_rect().size
	var mc: Vector2 = hud.map.get_global_rect().get_center()
	check(mc.x > vs.x * 0.8 and mc.y < vs.y * 0.3, "the minimap is top right (%s of %s)" % [mc, vs])
	check(hud.map.size.x == hud.map.size.y, "the minimap is round (square box %s with a circular mask)" % hud.map.size)
	# ---- Status button ----
	await set_class("mage")
	await wait(0.3)
	var sb := hit_of("menu", "status")
	await mouse_to(sb.c)
	check(hud.hover.get("id", "") == "status", "the Status button reacts to the mouse")
	await click(sb.c)
	await wait(0.3)
	check(hud.status_box.visible, "clicking Status opens the status window")
	# the click only reaches the button while the HUD's hover (set once a frame from the last mouse position) is on it, so put the mouse
	# back and wait for that, as a player's hand would; then the click is judged on its own
	await mouse_to(sb.c)
	var tries := 0
	while hud.hover.get("id", "") != "status" and tries < 20:
		await wait(0.1)
		tries += 1
	await click(sb.c)
	tries = 0
	while hud.status_box.visible and tries < 20:
		await wait(0.1)
		tries += 1
	if hud.status_box.visible:
		print("  (second click lost: hover %s, mouse mode %d, modal %s)" % [str(hud.hover.get("id", "")), Pointer.mode(), str(hud.modal != null and hud.modal.is_open())])
	check(not hud.status_box.visible, "clicking it again closes it")
	# ---- target frame: shown when locked on, hidden when not ----
	await clear()
	var sl := spawn("slime", p.global_position + Vector3(9, 0, -3))
	await wait(0.3)
	check(not hud.target_shown, "no target frame with nothing locked")
	p.lock_target = sl
	await wait(0.3)
	check(hud.target_shown, "the target frame shows when locked on")
	p.lock_target = null
	await wait(0.3)
	check(not hud.target_shown, "and hides again when the lock is released")
	await clear()
	# ---- M4.4a: the guild rank badge on the player frame, and the status rank line ----
	var guild0: Dictionary = p.guild
	var points0: int = p.stats.points
	p.guild = {}
	await wait(0.3)
	check(hud.rank_badge_rect.size == Vector2.ZERO, "not registered: no rank badge")
	hud._update_status()
	check(hud.status_lines.text.contains("Not registered"), "not registered: the status window keeps its old line")
	p.guild = {"name": "Tester", "rank": "E", "points": 120}
	p.stats.points = 3
	await wait(0.3)
	var fr: Rect2 = hud._frame_geo(root.get_visible_rect().size).pr
	check(hud.rank_badge_rect.size.x > 0.0 and hud.stat_badge_rect.size.x > 0.0, "registered: the rank badge and the stat points badge are both drawn")
	check(not hud.rank_badge_rect.intersects(hud.stat_badge_rect), "the two badges do not overlap")
	check(root.get_visible_rect().encloses(hud.rank_badge_rect) and hud.rank_badge_rect.end.x <= fr.position.x + 1.0, "the rank badge is on screen and left of the frame panel (the name and level text)")
	hud._update_status()
	check(hud.status_lines.text.contains("Rank E Apprentice    Guild points 120 / 400 to D"), "status line: '%s'" % hud.status_lines.text.split("\n")[0])
	check(not hud.status_lines.text.contains("Title:"), "no title: the status window has no Title line")
	p.guild["titles"] = ["Tavern Brawler"]                                     # M4.4b
	hud._update_status()
	check(hud.status_lines.text.contains("Title: Tavern Brawler") and hud.status_lines.text.split("\n")[1] == "Title: Tavern Brawler", "title earned: the status window shows 'Title: Tavern Brawler' under the rank line")
	p.guild["titles"] = []
	hud._update_status()
	check(not hud.status_lines.text.contains("Title:"), "an empty title list shows nothing")
	p.guild = {"name": "Tester", "rank": "S", "points": 9000}
	hud._update_status()
	check(hud.status_lines.text.contains("Rank S Legend    Guild points 9000") and not hud.status_lines.text.contains(" to "), "at S there is no 'to' part")
	await set_class("beast_lord")
	p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": Tamer.max_hp_of("wolf", 6), "seed": 3, "faint": -1.0}
	await wait(1.0)
	check(hud.partner_shown and hud.partner_rect.size.x > 0.0, "a Tamer with a partner shows the partner frame")
	check(not hud.rank_badge_rect.intersects(hud.partner_rect) and not hud.stat_badge_rect.intersects(hud.partner_rect), "the badges do not touch the partner frame")
	await set_class("mage")
	p.partner_data = {}
	await wait(0.5)
	p.guild = guild0
	p.stats.points = points0
	await clear()
	await shots("720", true)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	await wait(1.0)
	await shots("1080", false)
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func Icons_has(id: String) -> bool:
	return ResourceLoader.exists("res://assets/icons/%s.png" % id)
