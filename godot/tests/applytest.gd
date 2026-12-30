extends SceneTree
# Needs a window
# Windowed: the crystal and applying for a class (M4.6e2) with real keys and mouse: register (eight grades, the best skill awakened, no
# class or gear), the refusal at level 3, Blast learned and grown to Magic 3 in real fights, Mage applied for; nudges and no reroll; old saves.
# Run: godot --path godot -s res://tests/applytest.gd -- <dir>
const Skills := preload("res://scripts/skills.gd")
const Classes := preload("res://scripts/classes.gd")
const Monster := preload("res://scripts/monster.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const World := preload("res://scripts/world.gd")
var out := "user://test/apply_out"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var g
var I
var lines: Array = []

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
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
		_read_feed()

func until(cond: Callable, limit := 900) -> bool:
	for i in limit:
		if cond.call():
			return true
		await frames(1)
	return false

func _read_feed() -> void:
	if hud == null:
		return
	for it in hud.feed_items:
		if is_instance_valid(it[0]):
			var t: String = ((it[0] as Control).get_child(0) as Label).text
			if not lines.has(t):
				lines.append(t)

func said(part: String) -> bool:
	_read_feed()
	for l in lines:
		if str(l).contains(part):
			return true
	for l in p.sys_queue:
		if str(l).contains(part):
			return true
	return false

func key(k: Key, down := true, uni := 0) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.unicode = uni
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key, uni := 0) -> void:
	key(k, true, uni)
	await frames(4)
	key(k, false)
	await frames(4)

func click_at(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await frames(3)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = pos
		e.global_position = pos
		e.pressed = down
		Input.parse_input_event(e)
		await frames(3)

func find_button(text: String, parent: Node = null) -> Button:
	for b in (parent if parent else g).find_children("*", "Button", true, false):
		if ((b as Button).text == text or (b as Button).name == text) and (b as Button).is_visible_in_tree():
			return b
	return null

func click(text: String) -> bool:
	await frames(8)
	var b := find_button(text)
	if b == null:
		check(false, "button '%s' visible" % text)
		return false
	await click_at(b.get_global_rect().get_center())
	await frames(8)
	return true

# a button in the status window's skill column
func click_skill(b: Control) -> void:
	if b == null:
		check(false, "a skill button to click")
		return
	await frames(3)
	hud.skill_scroll.ensure_control_visible(b)
	await frames(3)
	await click_at(b.get_global_rect().get_center())
	await frames(4)

func panel_text() -> String:
	var s := ""
	for l in g.box.find_children("*", "Label", true, false):
		s += (l as Label).text + "\n"
	return s

func put(pos: Vector3, look_at_: Vector3) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	await frames(30)

func enter_guild() -> void:
	var b: Dictionary = I.buildings[0]
	await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "guild", 600)
	await frames(30)

func leave_guild() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "", 600)
	await frames(30)

func talk() -> void:
	await put(g.desk_spot, g.receptionist.global_position)
	await tap(KEY_E)
	await until(func() -> bool: return g.open, 300)
	await frames(10)

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await frames(3)

# the casting player: ready for the next cast
func ready_player() -> void:
	p.velocity = Vector3.ZERO
	p.art_cd = {}
	p.stats.full()
	await until(func() -> bool: return p.atk_t < 0.0 and p.cast.is_empty() and p.roll_t <= 0.0)

# a seed whose crystal wakes something else than Magic and gives Magic at least C, so Magic grows from casts only
func pick_seed() -> int:
	for s in range(1, 4000):
		var a := Skills.aptitude(s)
		if Skills.awaken_pick(a, s) != "magic" and Classes.GRADES.find(a.magic) <= 3 and Classes.GRADES.find(a.magic) >= 2:
			return s
	return 1

func _run() -> void:
	await frames(60)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	g = main.guild_node
	I = main.interior_node
	p.cheat = ""
	p.quests.done["tut_status"] = 1
	p.quests.active.erase("tut_status")
	await clear()
	await _register()
	await _refused()
	await _blast_and_magic()
	await _apply_mage()
	await _nudges()
	await _old_saves()
	print("\n%d checks, %d failed" % [checks, fails])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	quit(1 if fails > 0 else 0)

# ---------- 1a: registration ----------

func _register() -> void:
	var seed := pick_seed()
	p.guild = {"apt_seed": seed}
	var want := Skills.aptitude(seed)
	var wake := Skills.awaken_pick(want, seed)
	await enter_guild()
	await talk()
	check(g.open and panel_text().contains("A class can be applied for once you reach level 5"), "the welcome names level 5 for a class")
	var gear0: Dictionary = p.eq.slots.duplicate(true)
	var bag0: String = JSON.stringify(p.inv.to_dict())
	await click("Register")
	g.name_edit.grab_focus()
	await tap(KEY_A, KEY_A)
	for c in "ria":
		await tap(OS.find_keycode_from_string(c.to_upper()), c.unicode_at(0))
	await click("Continue")
	check(not panel_text().contains("class suits"), "the crystal line no longer talks of classes")
	await click("Touch the crystal")
	await until(func() -> bool: return g.open and g.box.find_child("grade_magic", true, false) != null, 1500)
	await frames(10)
	var shown := 0
	for id in Skills.ORDER:
		var l: Label = g.box.find_child("grade_" + id, true, false)
		if l != null and l.text.begins_with(str(want[id]) + "   " + Skills.SKILLS[id].name):
			shown += 1
	check(shown == 8, "the reading shows the 8 skills with their grades (%d)" % shown)
	var wl: Label = g.box.find_child("grade_" + wake, true, false)
	check(wl != null and wl.text.ends_with("(awakened)") and panel_text().contains("Skill awakened: %s" % Skills.SKILLS[wake].name), "the best skill is shown awakened (%s %s)" % [wake, want[wake]])
	var best := 99
	for id in Skills.class_skills():
		best = mini(best, Classes.GRADES.find(want[id]))
	check(Skills.class_skills().has(wake) and Classes.GRADES.find(want[wake]) == best, "and it has the best grade of the six class skills")
	check(find_button("class_swordsman") == null and find_button("class_mage") == null, "no class is offered")
	await click("Receive guild card")
	check(p.stats.cls == "wanderer" and p.guild.rank == "F" and p.guild.name == "Aria" and int(p.guild.points) == 0, "registered: still an Adventurer, rank F, card in Aria's name")
	check(p.skills.size() == 1 and Skills.level(p.skills, wake) == 3 and p.guild.awakened == wake and p.guild.grade == want[wake], "the awakened skill is level 3 and stored (%s)" % [p.skills])
	check(p.skill_nodes == [Skills.SKILLS[wake].tree[0]], "and its first art is learned (%s)" % [p.skill_nodes])
	check(p.guild.skill_apt == want and int(p.guild.apt_seed) == seed and not p.guild.has("apt"), "the eight grades are stored from the seed")
	check(p.eq.slots == gear0 and JSON.stringify(p.inv.to_dict()) == bag0, "no class gear was given")
	check(said("Skill awakened: %s" % Skills.SKILLS[wake].name), "the feed: Skill awakened")
	check(panel_text().contains("Awakened:  %s (grade %s)" % [Skills.SKILLS[wake].name, want[wake]]) and panel_text().contains("Class:  Adventurer\n") and not panel_text().contains("aptitude"), "the card shows the awakened skill, no class aptitude")
	check(find_button("Apply for a class") != null and find_button("Class upgrade") == null, "the card offers Apply for a class")
	await tap(KEY_ESCAPE)
	check(not g.open and not p.ui_lock, "Esc closes")

# ---------- 1b: too low: refused ----------

func _refused() -> void:
	while p.stats.level < 3:
		p.add_xp(p.stats.xp_next() - p.stats.xp)
	p.eq.slots["main"] = "iron_dagger"
	p.eq.slots["off"] = ""
	p.refresh_gear()
	check(p.stats.level == 3 and p.stats.weapon_kind == "dagger", "level 3 with a dagger")
	await talk()
	await click("Apply for a class")
	var say: Label = g.box.find_child("apply_say", true, false)
	check(say != null and say.text == "You need to be level 5 (you are 3).", "the refusal names the level (the awakened skill is already 3): '%s'" % (say.text if say else ""))
	var rows_ok := true
	var disabled := 0
	for id in Classes.base_ids():
		var rl: Label = g.box.find_child("req_level_" + id, true, false)
		var rs: Label = g.box.find_child("req_skill_" + id, true, false)
		var skill_row := "[x]  %s level 3" if Skills.key_skill(id) == p.guild.awakened else "[ ]  %s level 3 (you are "
		rows_ok = rows_ok and rl != null and rs != null and rl.text == "[ ]  Character level 5 (you are 3)" and rs.text.begins_with(skill_row % Skills.SKILLS[Skills.key_skill(id)].name)
		var b := find_button("apply_" + id)
		if b != null and b.disabled:
			disabled += 1
	check(rows_ok and disabled == 6, "six classes, the level row crossed (the awakened skill ticked), every Apply disabled (%d)" % disabled)
	var mb := find_button("apply_mage")
	await click_at(mb.get_global_rect().get_center())
	await frames(8)
	check(p.stats.cls == "wanderer" and g.asking == "", "a disabled Apply does nothing")
	await tap(KEY_ESCAPE)
	check(not g.open and not p.ui_lock, "Esc closes the apply window")

# ---------- 1c: learn Blast and grow Magic in real fights ----------

func _blast_and_magic() -> void:
	await leave_guild()
	await clear()
	await tap(KEY_TAB)
	check(hud.status_box.visible, "Tab opens the status window")
	await click_skill(hud.skill_btns.get("sk_other"))
	await click_skill(hud.skill_btns.get("sk_magic"))
	var mg: String = p.skill_grade("magic")
	var found := false
	for c in hud.skill_view.get_children():
		if c is Label and (c as Label).text.begins_with("Skill  ·  Lv 0  ·  " + mg):
			found = true
	check(found, "the Magic page shows its grade %s" % mg)
	await click_skill(hud.node_btns.get("blast"))
	await click_skill(hud.learn_yes)
	check(p.skill_nodes == [Skills.SKILLS[p.guild.awakened].tree[0], "blast"], "Blast learned")
	await tap(KEY_TAB)
	check(not hud.status_box.visible, "the status window closed")
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	var m: Node3D = null
	var casts := 0
	var kills := 0
	var kills0: int = int(p.play.kills)
	while Skills.level(p.skills, "magic") < 3 and casts < 200:
		if m == null or not is_instance_valid(m) or not m.alive():
			await clear()
			m = Monster.new()
			main.add_child(m)
			m.setup("slime", base + Vector3(0, 0, -5), 11 + kills)
			m.player = p
			kills += 1
		p.global_position = base
		p.yaw = 0.0
		p.pitch = -0.2
		await ready_player()
		p.lock_target = m
		var x0 := Skills.xp(p.skills, "magic")
		await tap(blast_key())
		await until(func() -> bool: return Skills.xp(p.skills, "magic") > x0, 120)
		casts += 1
		await frames(20)
	check(Skills.level(p.skills, "magic") >= 3, "Magic %d from %d casts in fights (%d slimes, %d killed)" % [Skills.level(p.skills, "magic"), casts, kills, int(p.play.kills) - kills0])
	check(int(p.play.kills) > kills0, "slimes died in the fights")
	while p.stats.level < 5:
		p.add_xp(p.stats.xp_next() - p.stats.xp)
	check(p.stats.level >= 5, "level %d" % p.stats.level)
	await clear()

func blast_key() -> Key:
	var bar: Array = p.arts_bar().map(func(e): return e[0])
	return (KEY_1 + bar.find("blast")) as Key

# ---------- 1d: apply ----------

func _apply_mage() -> void:
	await enter_guild()
	await talk()
	check(panel_text().contains("You're ready to apply for a class"), "she says the player is ready")
	await click("Apply for a class")
	var say: Label = g.box.find_child("apply_say", true, false)
	var mb := find_button("apply_mage")
	var sb := find_button("apply_swordsman")
	var rs: Label = g.box.find_child("req_skill_mage", true, false)
	check(say.text.begins_with("Which path") and mb != null and not mb.disabled and rs.text.begins_with("[x]  Magic level 3") and (g.box.find_child("req_level_mage", true, false) as Label).text.begins_with("[x]"), "Mage: both rows ticked, Apply enabled")
	check(sb != null and sb.disabled, "Swordsman: not open (no Swordsmanship 3)")
	await click("apply_mage")
	check(g.asking == "mage" and panel_text().contains("Become a Mage?"), "asks 'Become a Mage?'")
	await tap(KEY_ESCAPE)
	check(g.open and g.asking == "" and find_button("apply_mage") != null and p.stats.cls == "wanderer", "Esc answers the question: back to the classes, nothing done")
	await click("apply_mage")
	await click("Back")
	check(find_button("apply_mage") != null, "Back does the same")
	var grade: String = p.skill_grade("magic")
	var int0: int = p.stats.base.INT
	await click("apply_mage")
	await click("Yes, become a Mage")
	check(p.stats.cls == "mage" and p.stats.class_level() == 1 and p.guild.grade == grade, "Mage, class Lv 1, grade %s of Magic" % grade)
	var bonus := 2 if grade in ["S", "A"] else 0
	check(p.stats.base.INT == int0 + bonus, "S/A adds +2 to the main stat (%s: INT %d -> %d)" % [grade, int0, p.stats.base.INT])
	var bar: Array = p.arts_bar().map(func(e): return e[0])
	var root: String = Skills.SKILLS[p.guild.awakened].tree[0]
	check(bar == ["fire_bolt", "ice_lance", "thunder", root, "blast"], "class arts on keys 1-3, the awakened art and Blast after %s" % [bar])
	check(p.stats.weapon_kind in ["staff", "wand", "tome"], "the class weapon is in hand (%s)" % p.stats.weapon_kind)
	check(p.eq.get_id("body") == "" or not p.eq.get_id("body").ends_with("_light"), "no starter set given")
	check(p.stats.hp >= p.stats.max_hp() - 0.1 and p.stats.mp >= p.stats.max_mp() - 0.1, "filled up")
	check(said("Class acquired: Mage") and said("Art learned: Fire Bolt"), "the feed: class and arts")
	check(panel_text().contains("Class:  Mage (class Lv 1, aptitude %s)" % grade) and find_button("Class upgrade") != null and find_button("Apply for a class") == null, "the card shows Mage; upgrades, no more applying")
	await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	check(hud.status_title.text.contains("Mage") and hud.status_title.text.contains("class Lv 1"), "status window: %s" % hud.status_title.text)
	await tap(KEY_TAB)
	await talk()
	check(not panel_text().contains("apply for a class") and find_button("Apply for a class") == null, "a classed player gets the card as before")
	await tap(KEY_ESCAPE)
	await leave_guild()
	await clear()
	p.global_position = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	await ready_player()
	var mp0: float = p.stats.mp
	await tap(blast_key())
	await frames(10)
	check(p.stats.mp < mp0 - 3.0, "its key casts Blast (%.1f MP)" % (mp0 - p.stats.mp))
	await frames(60)

# ---------- 2: nudges, no reroll ----------

func _nudges() -> void:
	var seed := -1
	for s in range(1, 4000):
		var a := Skills.aptitude(s)
		if Classes.GRADES.find(a.magic) >= 3 and a.values().any(func(x): return x == "S" or x == "A"):
			seed = s
			break
	var plain := Skills.aptitude(seed)
	var up := Skills.aptitude(seed, {"mage": 1})
	check(Classes.GRADES.find(up.magic) == Classes.GRADES.find(plain.magic) - 1, "seed %d: magic %s -> %s with the nudge" % [seed, plain.magic, up.magic])
	var same := true
	for id in Skills.ORDER:
		same = same and (id == "magic" or up[id] == plain[id])
	check(same, "only magic moves")
	var t := Skills.aptitude(seed, {"thief": -1, "nothing": 1, "wanderer": 1})
	check(Classes.GRADES.find(t.stealth) >= Classes.GRADES.find(plain.stealth), "a thief nudge moves stealth; unknown ids do nothing (%s -> %s)" % [plain.stealth, t.stealth])
	check(Skills.aptitude(seed) == plain, "the same seed, the same grades")
	for s in range(1, 300):
		var a := Skills.aptitude(s)
		if not a.values().any(func(x): return x == "S" or x == "A") or a.size() != 8:
			check(false, "seed %d: eight grades with at least one A (%s)" % [s, a])
			break
	var keep: Dictionary = p.guild.duplicate(true)
	p.guild = {"apt_seed": seed, "nudges": {"mage": 1}}
	g.apt = {}
	g._touch()
	check(g.apt == up and p.guild.skill_apt == up, "the crystal reads the stored nudges")
	g._touch()
	p.guild.nudges = {"mage": -1}
	g._touch()
	check(g.apt == up, "a second touch never rerolls")
	g.reading = -1.0
	check(SaveGame.save(p), "saved")
	p.guild = {}
	check(SaveGame.load_into(p) and p.guild.skill_apt == up and int(p.guild.apt_seed) == seed, "a reload keeps the grades and the seed")
	g.apt = {}
	g._touch()
	g.reading = -1.0
	check(g.apt == up, "and the crystal reads them back after a reload")
	check(SaveGame.validate(SaveGame.export_text()) == "", "the export is valid")
	var d: Dictionary = JSON.parse_string(SaveGame.export_text())
	for bad in [["skill_apt", 3], ["skill_apt", {"magic": 2}], ["awakened", 4]]:
		var c := d.duplicate(true)
		c.guild[bad[0]] = bad[1]
		check(SaveGame.validate(JSON.stringify(c)) != "", "refused: guild.%s = %s" % [bad[0], bad[1]])
	p.guild = keep
	p.ui_lock = false

# ---------- old cards ----------

func _old_saves() -> void:
	# a card from before e2 with a class: the class, its grades and card line stay; skill grades come from the seed
	p.stats.set_class("swordsman")
	p.guild = {"name": "Old", "rank": "E", "points": 130, "grade": "B", "registered": "2026-01-01", "branch": "Aldwick", "apt_seed": 77, "apt": {"swordsman": "B", "mage": "D"}}
	check(p.skill_grade("magic") == Skills.aptitude(77).magic and p.guild.apt == {"swordsman": "B", "mage": "D"}, "an old card gets skill grades from its seed, keeps the old ones")
	g._card("Hello.")
	await frames(5)
	check(panel_text().contains("Class:  Swordsman (class Lv %d, aptitude B)" % p.stats.class_level()) and find_button("Apply for a class") == null and find_button("Class upgrade") != null, "a classed card as before")
	await tap(KEY_ESCAPE)
	# a card with no seed rolls one when first needed
	p.guild = {"name": "Older", "rank": "F", "points": 0, "grade": "F", "registered": "2026-01-01", "branch": "Aldwick"}
	var first: String = p.skill_grade("sword")
	check(first != "" and p.guild.has("apt_seed") and p.guild.skill_apt == Skills.aptitude(int(p.guild.apt_seed)) and p.skill_grade("sword") == first, "a card with no seed rolls and stores one (%s)" % first)
	# an unregistered newcomer has no grades
	p.guild = {}
	check(p.skill_grade("sword") == "" and p.guild.is_empty(), "no card: no grade, nothing stored")
	# a registered Adventurer from debug gets the apply option; skills trained before registering stay (+1 to the awakened one)
	p.stats.set_class("wanderer")
	p.equip_class()
	hud.debugview._card()
	p.guild["name"] = "Dbg"
	g._card("Hello.")
	await frames(5)
	check(find_button("Apply for a class") != null, "a debug card without a class: Apply for a class")
	await tap(KEY_ESCAPE)
	p.guild = {"apt_seed": 5}
	g.apt = p.roll_skill_grades()
	var wake := Skills.awaken_pick(g.apt, 5)
	p.skills = {}
	Skills.set_level(p.skills, wake, 2)
	Skills.set_level(p.skills, "defence", 4 if wake != "defence" else 2)
	g._register()
	await frames(5)
	check(Skills.level(p.skills, wake) == 3 and Skills.level(p.skills, "defence") >= 3, "trained skills stay; the awakened one rises to 3 (%s)" % [p.skills])
	await tap(KEY_ESCAPE)
