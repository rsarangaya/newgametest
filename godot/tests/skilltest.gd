extends SceneTree
# Needs a window
# Windowed: skills, growth and skill trees (M4.6e1). The window and the art keys with real input (Input.parse_input_event): learning Blast,
# casting it, Magic 1-3; every growth event; the trees and root arts; save, export and old saves. Run: godot --path godot -s res://tests/skilltest.gd -- <dir>
const Skills := preload("res://scripts/skills.gd")
const Arts := preload("res://scripts/arts.gd")
const Classes := preload("res://scripts/classes.gd")
const Stats := preload("res://scripts/stats.gd")
const Gear := preload("res://scripts/gear.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://test/skill_out"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var base: Vector3
var lines: Array = []            # every feed line seen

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
	await frames(2)

func mouse_to(pos: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await frames(4)

func click(b: Control) -> void:
	if b == null:
		check(false, "a button to click")
		return
	await frames(3)
	hud.skill_scroll.ensure_control_visible(b)
	await frames(3)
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

func view_text() -> String:
	var s := ""
	for c in hud.skill_view.get_children():
		if c is Label:
			s += (c as Label).text + "\n"
		elif c is Button:
			s += (c as Button).text + "\n"
	return s

func clear() -> void:
	for m in get_nodes_in_group("monsters") + get_nodes_in_group("allies"):
		m.queue_free()
	await frames(3)

# a monster that stands still where it is put (no AI), facing the player
func mon(kind: String, dist: float, vit := 4000) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, base + Vector3(0, 0, -dist), 7)
	m.player = p
	m.stats.base.VIT = vit
	m.stats.base.MND = 0
	m.stats.full()
	m.state = "wander"
	m.set_physics_process(false)
	return m

func ready_player() -> void:
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = -0.2
	p.lock_target = null
	p.art_cd = {}
	p.stats.full()
	await until(func() -> bool: return p.atk_t < 0.0 and p.cast.is_empty() and p.roll_t <= 0.0)

func wear(id: String) -> void:
	p.eq.slots["main"] = id
	p.eq.slots["off"] = ""
	p.refresh_gear()

func slot_of(id: String) -> int:
	var bar: Array = p.arts_bar()
	for i in bar.size():
		if bar[i][0] == id:
			return i + 1
	return -1

# presses the art's key, with the target locked
func press_art(id: String, m: Node3D = null) -> void:
	await ready_player()
	p.lock_target = m
	var s := slot_of(id)
	check(s > 0, "%s is on the bar (slot %d)" % [id, s])
	if s > 0:
		await tap(KEY_1 + s - 1)

func xp(id: String) -> float:
	return Skills.xp(p.skills, id)

func _run() -> void:
	await frames(40)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	p.cheat = ""
	p.quests.done["tut_status"] = 1                # the tutorial's banner is not this test's
	p.quests.active.erase("tut_status")
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	await clear()
	await _criterion_1()
	await _criterion_2()
	await _criterion_3()
	await _criterion_4_5()
	await _runs()
	await _rework_awaken()
	_rework_tuning()
	await _rework_growth()
	await _rework_arts()
	await _rework_ally()
	print("\n%d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)

# ---------- 1: an Adventurer with a dagger learns Blast and grows Magic ----------

func _criterion_1() -> void:
	wear("iron_dagger")
	await ready_player()
	check(p.stats.cls == "wanderer" and p.skills.is_empty() and p.skill_pts == 0 and p.arts_bar().is_empty(), "a new Adventurer: no skill levels, no points, no arts")
	p.add_xp(p.stats.xp_next())
	check(p.stats.level == 2 and p.skill_pts == 1, "level 2: 1 skill point")
	check(said("+1 skill point"), "the level-up line names the skill point")
	await frames(3)
	await tap(KEY_TAB)
	check(hud.status_box.visible and hud.status_title.text.contains("Adventurer"), "Tab opens the status window: Adventurer")
	check(hud.points_lbl != null and hud.points_lbl.text == "Skill points: 1", "the Skills column says Skill points: 1")
	await click(hud.skill_btns.get("sk_other"))
	check(hud.skill_page == "sk_other" and hud.skill_btns.keys().filter(func(k): return str(k).begins_with("sk_")).size() == 8, "Other skills lists all 8 (%s)" % [hud.skill_btns.keys()])
	await click(hud.skill_btns.get("sk_magic"))
	check(hud.skill_page == "sk_magic" and view_text().contains("Blast   [available]") and view_text().contains("Mana Thrift   [locked]") and view_text().contains("Needs Blast first and Magic 3"), "the Magic page: Blast available, Mana Thrift locked with why\n%s" % view_text())
	hud.skill_scroll.ensure_control_visible(hud.node_btns["blast"])
	await frames(3)
	await mouse_to(Vector2(5, 5))
	await mouse_to(hud.node_btns["blast"].get_global_rect().get_center())
	check(hud.tip.visible and hud.tip_name.text == "Blast" and hud.tip_desc.text.contains("Cost 6 MP"), "a node's tooltip: %s / %s" % [hud.tip_name.text, hud.tip_desc.text])
	await click(hud.node_btns["blast"])
	check(hud.learn_ask == "blast" and hud.learn_yes != null and view_text().contains("Learn Blast for 1 skill point?"), "clicking it asks first")
	await tap(KEY_ESCAPE)
	check(hud.learn_ask == "" and hud.skill_page == "sk_magic" and p.skill_pts == 1 and hud.status_box.visible, "Esc answers the question: nothing spent, the page stays")
	await click(hud.node_btns["blast"])
	await click(hud.learn_yes)
	check(p.skill_pts == 0 and p.skill_nodes == ["blast"] and p.arts_bar()[0][0] == "blast", "Yes: the point is spent, Blast is on key 1")
	check(said("Learned: Blast"), "feed: Learned: Blast")
	check(view_text().contains("Blast   [learned]"), "the node reads learned")
	await tap(KEY_TAB)
	check(not hud.status_box.visible, "Tab closes it")
	await frames(10)
	check(hud.slot_info.size() == 1 and hud.slot_info[0].id == "blast", "the hotbar shows Blast (%s)" % [hud.slot_info])

	# cast it: MP spent, the bolt hits, the damage with a dagger and with a staff
	await clear()
	var m := mon("slime", 5.0)
	await ready_player()
	p.lock_target = m
	var mp0: float = p.stats.mp
	var hp0: float = m.stats.hp
	await tap(KEY_1)
	check(mp0 - p.stats.mp > 4.5 and mp0 - p.stats.mp < 6.5 and float(p.art_cd.get("blast", 0.0)) > 0.5, "key 1 casts Blast: %.1f MP spent" % (mp0 - p.stats.mp))
	check(await until(func() -> bool: return m.stats.hp < hp0), "the bolt hits")
	check(is_equal_approx(xp("magic"), 2.0), "the cast gives Magic 2 XP (%.1f)" % xp("magic"))
	var dagger_r: float = await _blast_ratio(m)
	check(dagger_r > 0.96 * 0.85 and dagger_r < 0.96 * 1.13,       # (0.9 x the roll, then rounded to whole HP)
		 "dagger: x%.2f of magic attack (data x0.96)" % dagger_r)
	wear("oak_staff")
	var staff_r: float = await _blast_ratio(m)
	check(staff_r > 1.6 * 0.87 and staff_r < 1.6 * 1.13, "staff: x%.2f of magic attack (data x1.6)" % staff_r)
	wear("iron_dagger")
	check(is_equal_approx(p.blast_mult() / float(Arts.ARTS.blast.mult), float(Arts.ARTS.blast.off_mult)), "without a focus it is the data ratio %.2f" % Arts.ARTS.blast.off_mult)

	# Magic 1, 2, 3 at the data thresholds, a line each
	var casts := int(roundi(xp("magic") / 2.0))
	var at_level := {}
	while Skills.level(p.skills, "magic") < 3 and casts < 60:
		await ready_player()
		p.lock_target = m
		var x0 := xp("magic")
		await tap(KEY_1)
		if not await until(func() -> bool: return xp("magic") > x0, 300):
			break
		casts += 1
		var lv := Skills.level(p.skills, "magic")
		if not at_level.has(lv):
			at_level[lv] = casts
	await frames(5)
	check(at_level.get(1, 0) == 5 and at_level.get(2, 0) == 18 and at_level.get(3, 0) == 38, "levels 1, 2, 3 at 10, 35, 75 XP (casts %s)" % [at_level])
	check(said("Magic rose to level 1") and said("Magic rose to level 2") and said("Magic rose to level 3"), "a feed line for each")
	await clear()

# one Blast at a still slime with a fresh level-independent reading: damage over (matk x proficiency x skill bonus)
func _blast_ratio(m: Node3D) -> float:
	await frames(40)
	await ready_player()
	p.lock_target = m
	p.stats.gear_crit = -1.0
	var hp0: float = m.stats.hp
	await tap(KEY_1)
	await until(func() -> bool: return m.stats.hp < hp0)
	var r: float = (hp0 - m.stats.hp) / (p.stats.matk() * p.stats.proficiency() * p.skill_mult("spell"))
	p.refresh_gear()
	return r

# ---------- 2: every growth event, and the grade rate ----------

func _criterion_2() -> void:
	p.skills = {}
	await ready_player()
	var m := mon("slime", 2.0)
	wear("wanderer_sword")
	p.atk_kind = "light"
	p._hit(m, 1.0, 0.0, 0.0)
	check(xp("sword") == 1.0 and p.skills.size() == 1, "a sword hit: Swordsmanship 1")
	wear("iron_dagger")
	p._hit(m, 1.0, 0.0, 0.0)
	check(xp("stealth") == 1.0 and p.skills.size() == 2, "a dagger hit: Stealth 1")
	p.atk_kind = "backstab"
	p.atk_t = 0.0
	p._hit(m, 1.0, 0.0, 0.0)
	p.atk_t = -1.0
	p.atk_kind = "light"
	check(xp("stealth") == 4.0, "a backstab: Stealth 3 (%.0f)" % xp("stealth"))
	wear("")
	check(p.stats.weapon_kind == "fists", "bare hands")
	p._hit(m, 1.0, 0.0, 0.0)
	check(xp("martial") == 1.0, "a punch: Martial Arts 1")
	wear("oak_staff")
	p._hit(m, 1.0, 0.0, 0.0)
	check(p.skills.size() == 3, "a staff swing belongs to no skill")
	wear("wooden_bow")
	await clear()
	m = mon("slime", 6.0)
	await ready_player()
	var hp0: float = m.stats.hp
	p._arrow(p._aim_at(m, 1.35), 1.0, m)
	await until(func() -> bool: return m.stats.hp < hp0)
	await frames(20)
	check(xp("archery") == 1.0, "an arrow that hits: Archery 1")
	# block and parry
	wear("wanderer_sword")
	await clear()
	await ready_player()
	var from: Vector3 = base + Vector3(0, 0, -2)
	p.blocking = true
	p.block_t = 1.0
	p.take_hit(5.0, false, from)
	check(xp("defence") == 1.0, "a block: Defence 1")
	p.blocking = true
	p.block_t = 0.1
	p.iframe = 0.0
	p.take_hit(5.0, false, from)
	check(xp("defence") == 3.0, "a parry: Defence 2 (%.0f)" % xp("defence"))
	p.blocking = false
	# Sneak-crouch near an unaware monster
	await ready_player()
	m = mon("slime", 6.0)
	var before := xp("stealth")
	key(KEY_C, true)
	await frames(20)
	check(p.crouched, "C crouches")
	await create_timer(2.4, false, false, false).timeout
	key(KEY_C, false)
	await frames(10)
	check(xp("stealth") - before == 1.0, "2 s crouched within 10 m of an unaware monster: Stealth 1 (%.0f)" % (xp("stealth") - before))
	m.state = "chase"
	before = xp("stealth")
	key(KEY_C, true)
	await create_timer(2.6, false, false, false).timeout
	key(KEY_C, false)
	await frames(5)
	check(xp("stealth") == before, "not near one that is after you")
	await clear()
	# tame attempt and Command
	await ready_player()
	m = mon("wolf", 3.0)
	p.tame_target = m
	p.tame_roll = func() -> float: return 0.999
	var tx := xp("taming")
	var magic0 := xp("magic")
	Tamer.tame(p)
	check(xp("taming") - tx == 2.0 and xp("magic") == magic0, "a failed tame attempt: Beast Taming 2, no Magic")
	p.tame_roll = Callable()
	await clear()
	p.stats.set_class("tamer")
	p.equip_class()
	p.partner_data = {"kind": "wolf", "level": 3, "xp": 0, "hp": 60.0, "seed": 5, "faint": -1.0}
	p.partner_sync()
	await frames(10)
	tx = xp("taming")
	var mx := xp("martial")
	await press_art("command")
	await frames(30)
	check(xp("taming") - tx == 2.0, "Command: Beast Taming 2")
	m = mon("slime", 3.0)
	p.partner.order_attack(m)
	var all := str(p.skills)
	await until(func() -> bool: return m.stats.hp < m.stats.max_hp(), 1200)
	check(m.stats.hp < m.stats.max_hp() and str(p.skills) == all and xp("martial") == mx, "the partner's blows grow nothing")
	p.partner.queue_free()
	p.partner = null
	p.partner_data = {}
	p.stats.set_class("wanderer")
	p.equip_class()
	wear("iron_dagger")
	await clear()
	# the grade rate
	p.skills = {}
	p.guild = {"skill_apt": {"sword": "S", "magic": "C"}}
	p.skill_xp("sword", 10.0)
	p.skill_xp("magic", 10.0)
	check(is_equal_approx(xp("sword"), 16.0) and is_equal_approx(xp("magic"), 10.0), "grade S gives 1.6x the XP of C (%.1f, %.1f)" % [xp("sword"), xp("magic")])
	p.guild = {}
	check(p.skill_grade("sword") == "" and Skills.rate("") == 1.0, "no grade yet: 1.0")

# ---------- 3: the trees and the eight root arts ----------

func _criterion_3() -> void:
	p.skills = {}
	p.skill_nodes = []
	p.skill_pts = 0
	p.skill_rev += 1
	check(p.learn_node("blast") != "" and p.skill_nodes.is_empty(), "no point: nothing learned")
	p.skill_pts = 1
	check(p.learn_node("mana_thrift").contains("Blast first") and p.learn_node("blast") == "", "Mana Thrift needs Blast; Blast learns")
	p.skill_pts = 1
	check(p.learn_node("mana_thrift").contains("Magic 3") and p.skill_pts == 1, "and Magic 3")
	var dbg: Control = hud.debugview
	dbg.act_skill("magic", 3)
	check(Skills.level(p.skills, "magic") == 3, "debug: Magic 3")
	var cost0: float = p.art_mp(Arts.ARTS.blast)
	check(p.learn_node("mana_thrift") == "" and is_equal_approx(p.art_mp(Arts.ARTS.blast), cost0 * 0.9), "Mana Thrift: Blast costs 10%% less (%.1f -> %.1f)" % [cost0, p.art_mp(Arts.ARTS.blast)])
	dbg.act_skill_points(9)
	check(p.skill_pts == 9 and p.learn_node("focused_blast").contains("Magic 5"), "debug: 9 points; Focused Blast wants Magic 5")
	dbg.act_skill("magic", 5)
	var m0: float = p.blast_mult()
	check(p.learn_node("focused_blast") == "" and is_equal_approx(p.blast_mult(), m0 * 1.25), "Focused Blast: +25%")
	check(p.skill_mult("spell") > 1.09 and p.skill_mult("spell") < 1.11, "Magic 5: +10% spell damage")
	for n in ["minor_heal", "calm_beast", "rising_cut", "aimed_shot", "sneak", "brace", "palm_strike"]:
		var why: String = p.learn_node(n)
		check(why == "", "learn %s %s" % [n, why])
	var bar: Array = p.arts_bar().map(func(e): return e[0])
	check(bar == ["blast", "minor_heal", "calm_beast", "rising_cut", "aimed_shot", "sneak", "brace", "palm_strike"], "the bar holds the tree arts in the order learned %s" % [bar])
	await frames(5)

	# Rising Cut, with a dagger (no proficiency check)
	wear("iron_dagger")
	await clear()
	var m := mon("goblin", 1.8, 4)
	var hp0: float = m.stats.hp
	await press_art("rising_cut", m)
	await until(func() -> bool: return p.atk_t < 0.0, 600)
	check(m.stats.hp < hp0 and p.art_cd.rising_cut > 3.0, "Rising Cut hits with a dagger (%d damage)" % int(hp0 - m.stats.hp))
	# Palm Strike
	await clear()
	m = mon("goblin", 1.6, 4)
	hp0 = m.stats.hp
	var mx := xp("martial")
	await press_art("palm_strike", m)
	await until(func() -> bool: return m.stats.hp < hp0, 600)
	check(m.stats.hp < hp0 and m.stagger > 0.3 and xp("martial") - mx == 1.0, "Palm Strike hits, staggers and feeds Martial Arts")
	# Aimed Shot: refused without a bow, then with one
	await clear()
	m = mon("slime", 7.0)
	await ready_player()
	var sp0: float = p.stats.sp
	await press_art("aimed_shot", m)
	await frames(5)
	check(said("needs a bow") and p.stats.sp >= sp0 - 0.1 and float(p.art_cd.get("aimed_shot", 0.0)) == 0.0, "Aimed Shot refused without a bow, nothing spent")
	wear("wooden_bow")
	hp0 = m.stats.hp
	var ax := xp("archery")
	await press_art("aimed_shot", m)
	check(p.stats.sp < p.stats.max_sp() - 6.0, "Aimed Shot costs stamina")
	check(await until(func() -> bool: return m.stats.hp < hp0, 300) and xp("archery") - ax == 1.0, "and the arrow hits")
	wear("iron_dagger")
	# Minor Heal
	await clear()
	await ready_player()
	await press_art("minor_heal")
	p.stats.hp = 10.0
	p.hurt_t = 0.0
	var fx := xp("faith")
	var magic0 := xp("magic")
	var want: float = 10.0 + round(p.stats.max_hp() * 0.15 * p.faith_mult())
	await until(func() -> bool: return xp("faith") > fx, 300)
	check(absf(p.stats.hp - want) < 1.5 and xp("faith") - fx == 8.0 and xp("magic") == magic0, "Minor Heal in a fight: 15%% HP (%.0f, want %.0f), Faith 8, not Magic (%.0f)" % [p.stats.hp, want, xp("faith") - fx])
	# Brace
	await ready_player()
	var def0: float = p.stats.pdef()
	await press_art("brace")
	await frames(5)
	check(is_equal_approx(p.stats.pdef(), def0 * 1.2) and p.brace_t > 5.0, "Brace: +20%% defence (%.1f -> %.1f)" % [def0, p.stats.pdef()])
	p.brace_t = 0.05
	await frames(20)
	check(is_equal_approx(p.stats.pdef(), def0), "and it ends")
	# Calm Beast
	await clear()
	m = mon("wolf", 6.0)
	m.set_physics_process(true)
	await until(func() -> bool: return m.state == "chase", 300)
	check(m.state == "chase", "a wolf gives chase")
	tx_check = xp("taming")
	await press_art("calm_beast", m)
	await until(func() -> bool: return m.soothed_t > 0.0, 300)
	await frames(30)
	check(m.state == "wander" and not m.aggro and m.soothed_t > 4.0 and xp("taming") - tx_check == 5.0, "Calm Beast: it stops chasing (%s, %.1f s) and Beast Taming 5" % [m.state, m.soothed_t])
	m.soothed_t = 0.05
	await until(func() -> bool: return m.state == "chase", 300)
	check(m.state == "chase", "when it wears off it chases again")
	await clear()
	await ready_player()
	var boss := mon("yeti", 8.0)
	var mp0: float = p.stats.mp
	await press_art("calm_beast", boss)
	await frames(5)
	check(said("No beast to calm") and p.stats.mp >= mp0 - 0.1, "a boss cannot be calmed, nothing spent")
	# Sneak
	await clear()
	await ready_player()
	await press_art("sneak")
	await frames(20)
	check(p.sneak_t > 13.0 and p.crouched, "Sneak: crouched, %.0f s" % p.sneak_t)
	m = mon("goblin", 9.0)
	m.set_physics_process(true)
	await create_timer(1.0, false, false, false).timeout
	check(m.state == "wander", "a goblin 9 m off (sight 14) does not notice a sneaking player")
	p.art_cd = {}                        # no cooldown in the way of turning it off
	await tap(KEY_1 + slot_of("sneak") - 1)
	await until(func() -> bool: return m.state == "chase", 300)
	check(p.sneak_t == 0.0 and not p.crouched and m.state == "chase", "press again: Sneak off, it notices")
	await clear()

var tx_check := 0.0

# ---------- 4 and 5: save, export, old saves, "Adventurer" ----------

func _criterion_4_5() -> void:
	p.skills = {"magic": {"lv": 3, "xp": 80.0}, "sword": {"lv": 1, "xp": 12.0}}
	p.skill_nodes = ["blast", "mana_thrift"]
	p.skill_pts = 4
	check(SaveGame.save(p), "saved")
	var want := [p.skills.duplicate(true), p.skill_nodes.duplicate(), p.skill_pts]
	p.skills = {}
	p.skill_nodes = []
	p.skill_pts = 0
	check(SaveGame.load_into(p) and [p.skills, p.skill_nodes, p.skill_pts] == want, "save and load: skills, nodes, points %s" % [p.skills])
	var text := SaveGame.export_text()
	check(SaveGame.validate(text) == "" and SaveGame.import_text(text) == "", "export, validate, import")
	p.skills = {}
	SaveGame.load_into(p)
	check([p.skills, p.skill_nodes, p.skill_pts] == want, "and back the same")
	var d: Dictionary = JSON.parse_string(text)
	for bad in [["skills", 3], ["skills", {"magic": "x"}], ["skills", {"magic": {"lv": "x"}}], ["skill_nodes", {}], ["skill_nodes", [1]], ["skill_pts", -1], ["skill_pts", "1"]]:
		var c := d.duplicate(true)
		c[bad[0]] = bad[1]
		check(SaveGame.validate(JSON.stringify(c)) != "", "refused: %s = %s" % [bad[0], bad[1]])
	var u := d.duplicate(true)
	u.skills["nonsense"] = {"lv": 4, "xp": 9}
	u.skill_nodes = ["blast", "nothing"]
	SaveGame.import_text(JSON.stringify(u))
	SaveGame.load_into(p)
	check(not p.skills.has("nonsense") and p.skill_nodes == ["blast"], "unknown ids drop on load")
	# a save from before skills
	var old := d.duplicate(true)
	for k in ["skills", "skill_nodes", "skill_pts"]:
		old.erase(k)
	old.version = 7
	old.level = 8
	old["class"] = "swordsman"
	old.class_levels = {"swordsman": {"lv": 15, "xp": 0}}
	check(SaveGame.import_text(JSON.stringify(old)) == "" and SaveGame.load_into(p), "a version 7 save loads")
	check(p.skill_pts == 7 and Skills.level(p.skills, "sword") == 5 and p.skills.size() == 1 and p.skill_nodes.is_empty(), "level - 1 points, Swordsmanship 2 + 15/5 = 5 (%s, %d)" % [p.skills, p.skill_pts])
	old["class"] = "monk"
	old.class_levels = {"monk": {"lv": 60, "xp": 0}}
	SaveGame.import_text(JSON.stringify(old))
	SaveGame.load_into(p)
	check(Skills.level(p.skills, "faith") == 10, "a monk's key skill is Faith, capped at 10 (%s)" % [p.skills])
	old["class"] = "wanderer"
	old.class_levels = {}
	SaveGame.import_text(JSON.stringify(old))
	SaveGame.load_into(p)
	check(p.skills.is_empty() and p.skill_pts == 7, "an Adventurer's old save: points, no skill levels")
	# the name
	check(Classes.info("wanderer").name == "Adventurer" and SaveGame.info().begins_with("Adventurer  Lv 8"), "class id wanderer reads Adventurer (%s)" % SaveGame.info())
	check(str(Gear.note("iron_dagger", "wanderer")[0]).begins_with("An Adventurer"), "the gear note")
	p.stats.set_class("wanderer")
	await tap(KEY_TAB)
	check(hud.status_title.text.contains("Adventurer"), "status window")
	await tap(KEY_TAB)
	# class arts stay on 1-3, the tree arts after them
	p.skills = {}
	p.skill_nodes = ["blast"]
	p.skill_rev += 1
	p.stats.set_class("mage")
	p.equip_class()
	var bar: Array = p.arts_bar().map(func(e): return e[0])
	check(bar == ["fire_bolt", "ice_lance", "thunder", "blast"], "a Mage: class arts 1-3, Blast on 4 %s" % [bar])
	p.stats.set_class("archmage")
	check(p.arts_bar().size() == 9, "a master's nine arts leave no room (%d)" % p.arts_bar().size())
	p.stats.set_class("wanderer")
	p.equip_class()

# ---------- a normal run to level 5 ----------

func _runs() -> void:
	for mode in ["dagger", "blast"]:
		p.stats = Stats.new(1, {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4})
		p.stats.set_class("wanderer")
		p.skills = {}
		p.skill_nodes = []
		p.skill_pts = 0
		p.skill_rev += 1
		wear("iron_dagger")
		if mode == "blast":
			p.skill_pts = 1
			p.learn_node("blast")
		var kills := 0
		var casts := 0
		var m: Node3D = null
		while p.stats.level < 5 and casts < 900:
			if m == null or not is_instance_valid(m) or not m.alive():
				await clear()
				var kind := "slime" if kills % 3 == 0 else "wolf"
				m = mon(kind, 1.5 if mode == "dagger" else 4.0, 2 if kind == "slime" else 4)
				kills += 1
			casts += 1
			if mode == "dagger":
				p.atk_kind = "light"
				p._hit(m, 1.0, 0.0, 0.0)
				p.stop_left = 0.0
			else:
				await ready_player()
				p.lock_target = m
				var x0 := xp("magic")
				await tap(KEY_1)
				await until(func() -> bool: return xp("magic") > x0 and get_nodes_in_group("monsters").size() >= 0, 300)
				await frames(14)
		var sk := "stealth" if mode == "dagger" else "magic"
		check(p.stats.level >= 5 and Skills.level(p.skills, sk) >= 3, "%s to level %d (%d kills, %d blows): %s %d, %d skill points" % [mode, p.stats.level, kills - 1, casts, sk, Skills.level(p.skills, sk), p.skill_pts])
	await clear()


# ---------- M4.8r: the crystal, old saves ----------

func _rework_awaken() -> void:
	var six := Skills.class_skills()
	check(six == ["sword", "archery", "magic", "faith", "stealth", "taming"], "the six class skills %s" % [six])
	var bad := 0
	var seen := {}
	for seed in 400:
		var id := Skills.awaken_pick(Skills.aptitude(seed), seed)
		seen[id] = true
		if not six.has(id):
			bad += 1
	check(bad == 0 and seen.size() == 6, "400 seeds: every pick is one of the six, all six turn up (%s)" % [seen.keys()])
	var g: Node3D = main.guild_node
	p.stats.set_class("wanderer")
	p.skills = {}
	p.skill_nodes = []
	p.skill_pts = 3
	p.guild = {"apt_seed": 11}
	g.apt = p.roll_skill_grades()
	var wake := Skills.awaken_pick(g.apt, 11)
	g._register()
	await frames(5)
	var root: String = Skills.SKILLS[wake].tree[0]
	check(Skills.level(p.skills, wake) == 3 and p.skill_nodes == [root] and p.skill_pts == 3, "registration: %s level 3, %s learned free, points kept (%s %s %d)" % [wake, root, p.skills, p.skill_nodes, p.skill_pts])
	check(p.arts_bar().any(func(e): return e[0] == root), "and the root art is on the bar")
	check(said("Skill awakened: %s (level 3)" % Skills.SKILLS[wake].name) and said("Learned: %s" % Skills.NODES[root].name), "the feed says so")
	g.close()
	# a debug-raised skill above 3 is not lowered
	p.skills = {}
	p.skill_nodes = []
	Skills.set_level(p.skills, wake, 6)
	p.guild = {"apt_seed": 11}
	g.apt = p.roll_skill_grades()
	g._register()
	await frames(5)
	check(Skills.level(p.skills, wake) == 6, "a skill already at 6 stays 6")
	g.close()
	await frames(5)
	# old saves
	for row in [["taming", 1, 3, ["calm_beast"]], ["taming", 5, 5, ["calm_beast"]], ["defence", 1, 1, []]]:
		p.stats.set_class("wanderer")
		p.skills = {}
		p.skill_nodes = []
		p.skill_pts = 2
		Skills.set_level(p.skills, row[0], row[1])
		p.guild = {"rank": "F", "name": "Old", "points": 0, "apt_seed": 11, "awakened": row[0], "registered": "x", "branch": "Aldwick", "grade": "C"}
		check(SaveGame.save(p), "saved")
		p.skills = {}
		p.skill_nodes = []
		p.skill_pts = 0
		check(SaveGame.load_into(p) and Skills.level(p.skills, row[0]) == row[2] and p.skill_nodes == row[3] and p.skill_pts == 2,
			"old save, awakened %s level %d: loads at %d with %s, points kept (%s %s %d)" % [row[0], row[1], row[2], row[3], p.skills, p.skill_nodes, p.skill_pts])
	p.guild = {}
	p.skills = {"taming": {"lv": 1, "xp": 10.0}}
	p.skill_nodes = []
	SaveGame.save(p)
	SaveGame.load_into(p)
	check(Skills.level(p.skills, "taming") == 1 and p.skill_nodes.is_empty(), "an unregistered save is untouched")

# ---------- M4.8r: the tuning table, from the real growth numbers ----------

# the XP one event gives, at grade C
func gx(event_id: String) -> float:
	return float(Skills.GROWTH[event_id][1])

# average melee hits (a level-4 Adventurer with a level 1 weapon, its 9 stat points spread over STR, VIT and AGI) and Blasts (no focus) to kill the early monsters
func _kill_numbers() -> Dictionary:
	p.stats = Stats.new(4, {"STR": 9, "VIT": 9, "AGI": 9, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4})
	p.stats.set_class("wanderer")
	p.equip_class()
	wear("training_sword")
	var hits := 0.0
	var casts := 0.0
	for kind in ["slime", "wolf", "rat", "goblin"]:
		var m := mon(kind, 30.0, 0)
		var vit: float = float(Monster.KINDS[kind].st.VIT)
		m.stats.base.VIT = vit
		m.stats.full()
		var dmg: float = (p.stats.patk() * p.stats.proficiency() - m.stats.pdef() * 0.5) * (1.0 - float(m.stats.resist.get("slash", 0.0)))
		var spell: float = p.stats.matk() * float(Arts.ARTS.blast.mult) * float(Arts.ARTS.blast.off_mult) - m.stats.mdef() * 0.5
		hits += ceil(m.stats.max_hp() / maxf(dmg, 1.0))
		casts += ceil(m.stats.max_hp() / maxf(spell, 1.0))
		m.queue_free()
	return {"hits": hits / 4.0, "casts": casts / 4.0}

func _rework_tuning() -> void:
	p.skills = {}
	var k := _kill_numbers()
	var hits: float = k.hits
	print("      early kill: %.2f weapon hits, %.2f Blasts with no focus" % [k.hits, k.casts])
	# the loop of each skill, events per early kill. Magic is MP limited: 64 MP and 0.9 a second back feed about 3 Blasts a kill (6 MP each),
	# the weapon finishes; Faith and Taming use their art every other kill or so.
	var loops := {
		"sword": {"blade": hits},
		"archery": {"arrow": hits},
		"magic": {"spell": 3.0},
		"faith": {"minor_heal": 0.6, "heal_fight": 0.6, "holy": 1.0},
		"stealth": {"dagger": hits - 0.5, "backstab": 0.5, "step": 0.5},
		"taming": {"calm": 0.5, "beast_kill": 1.0, "beast_fight": hits * 0.5},
	}
	var need := Skills.xp_at(5) - Skills.xp_at(3)
	for id in Skills.class_skills():
		var per := 0.0
		for e in loops[id]:
			check(Skills.GROWTH[e][0] == id, "%s: %s is a growth event of it" % [id, e])
			per += gx(e) * float(loops[id][e])
		var kills := ceili(float(need) / per)
		print("      TUNING %-8s %.2f XP a kill -> level 3 to 5 in %d kills  %s" % [id, per, kills, loops[id]])
		check(kills >= 20 and kills <= 35, "%s: level 3 to 5 in %d early kills (20-35)" % [id, kills])

# ---------- M4.8r: growth in normal fighting ----------

func only(nodes: Array) -> void:
	p.skill_nodes = nodes
	p.skill_pts = 0
	p.skill_rev += 1

func reset_scene() -> void:
	await clear()
	p.stats = Stats.new(8, {"STR": 8, "VIT": 8, "AGI": 8, "DEX": 8, "INT": 8, "MND": 8, "LUK": 4})
	p.stats.set_class("wanderer")
	p.equip_class()
	p.skills = {}
	p.guild = {}
	p.step_t = 0.0
	p.hurt_t = 9.0
	p.chase_t = 9.0
	await ready_player()

func _rework_growth() -> void:
	await reset_scene()
	wear("iron_dagger")
	only(["calm_beast"])
	check(is_equal_approx(float(Arts.ARTS.calm_beast.cd), 6.0) and is_equal_approx(float(Arts.ARTS.calm_beast.mp), 6.0), "Calm Beast: 6 s, 6 MP")
	var w := mon("wolf", 6.0)
	var t0 := xp("taming")
	await press_art("calm_beast", w)
	await until(func() -> bool: return w.soothed_t > 0.0, 300)
	await frames(3)
	check(xp("taming") - t0 == 5.0 and w.calmed_by_me and float(p.art_cd.calm_beast) > 4.0, "Calm Beast on a calm-free wolf: 5 Taming, cooldown running (%.0f, %.1f)" % [xp("taming") - t0, p.art_cd.calm_beast])
	t0 = xp("taming")
	await press_art("calm_beast", w)
	await until(func() -> bool: return p.cast.is_empty(), 300)
	await frames(3)
	check(xp("taming") == t0, "calming a calm one again gives nothing")
	# a kill beside a calmed beast: +1 a hit, +2 the kill
	var s := mon("slime", 2.0, 0)
	t0 = xp("taming")
	p.atk_kind = "light"
	p._hit(s, 100.0, 0.0, 0.0)
	await frames(3)
	check(xp("taming") - t0 == 3.0, "killing a beast beside a calmed one: 2 for the kill, 1 for the hit (%.0f)" % (xp("taming") - t0))
	await clear()
	s = mon("slime", 2.0, 0)
	t0 = xp("taming")
	p._hit(s, 100.0, 0.0, 0.0)
	await frames(3)
	check(xp("taming") - t0 == 2.0, "a beast kill with Calm Beast learned: Taming 2 (%.0f)" % (xp("taming") - t0))
	only([])
	await clear()
	s = mon("slime", 2.0, 0)
	t0 = xp("taming")
	p._hit(s, 100.0, 0.0, 0.0)
	await frames(3)
	check(xp("taming") == t0, "without the node: none")
	only(["calm_beast"])
	await clear()
	var boss := mon("yeti", 3.0, 0)
	t0 = xp("taming")
	p._hit(boss, 100.0, 0.0, 0.0)
	await frames(3)
	check(xp("taming") == t0, "a boss kill gives no Taming")
	# Minor Heal: at full HP, hurt, hurt in a fight
	await reset_scene()
	only(["minor_heal"])
	for row in [["full HP", 1.0, 9.0, 1.0], ["hurt, at peace", 0.3, 9.0, 5.0], ["in a fight", 0.3, 0.0, 8.0], ["full HP in a fight", 1.0, 0.0, 1.0]]:
		await ready_player()
		p.stats.hp = p.stats.max_hp() * float(row[1])
		p.hurt_t = float(row[2])
		p.chase_t = 9.0
		var f0 := xp("faith")
		await press_art("minor_heal")
		p.stats.hp = p.stats.max_hp() * float(row[1])          # (no regen in the reading)
		p.hurt_t = float(row[2])
		await until(func() -> bool: return xp("faith") > f0, 300)
		check(xp("faith") - f0 == float(row[3]), "Minor Heal %s: Faith %.0f (%.0f)" % [row[0], row[3], xp("faith") - f0])
		p.skills.erase("faith")
	# a chasing monster counts as a fight
	await ready_player()
	var c := mon("wolf", 15.0)
	c.state = "chase"
	p.hurt_t = 9.0
	var f1 := xp("faith")
	await press_art("minor_heal")
	p.stats.hp = 10.0
	p.hurt_t = 9.0
	await until(func() -> bool: return xp("faith") > f1, 300)
	check(xp("faith") - f1 == 8.0, "a monster chasing within 20 m: Faith 8 (%.0f)" % (xp("faith") - f1))
	await clear()

# ---------- M4.8r: the six new arts and Rising Cut with a dagger ----------

func _rework_arts() -> void:
	for nid in ["sweeping_cut", "pinning_shot", "arc_burst", "sacred_spark", "shadow_step", "beast_ally"]:
		var n: Dictionary = Skills.NODES[nid]
		var root: String = Skills.SKILLS[n.skill].tree[0]
		check(Skills.SKILLS[n.skill].tree.has(nid) and n.parent == root and int(n.need_lv) == 2 and Arts.ARTS.has(nid), "%s: a second art of %s, after %s, at level 2" % [nid, n.skill, root])
	await reset_scene()
	p.skill_pts = 1
	check(p.learn_node("sweeping_cut").contains("Rising Cut first"), "Sweeping Cut needs the root")
	Skills.set_level(p.skills, "sword", 1)
	only(["rising_cut"])
	p.skill_pts = 1
	check(p.learn_node("sweeping_cut").contains("Swordsmanship 2"), "and Swordsmanship 2")
	Skills.set_level(p.skills, "sword", 2)
	check(p.learn_node("sweeping_cut") == "" and p.skill_pts == 0, "learned for 1 point")
	# Rising Cut with a dagger feeds Swordsmanship
	await reset_scene()
	only(["rising_cut"])
	wear("iron_dagger")
	var m := mon("goblin", 1.8, 4)
	await press_art("rising_cut", m)
	await until(func() -> bool: return m.stats.hp < m.stats.max_hp(), 600)
	await frames(3)
	check(xp("sword") == 1.0 and xp("stealth") == 0.0, "Rising Cut with a dagger: Swordsmanship 1, not Stealth (%.0f %.0f)" % [xp("sword"), xp("stealth")])
	# Sweeping Cut: everything in front
	await reset_scene()
	only(["sweeping_cut"])
	wear("iron_dagger")
	var front := [mon("slime", 2.0), mon("slime", 2.0)]
	front[0].global_position.x += 1.3
	front[1].global_position.x -= 1.3
	var back := mon("slime", -2.0)
	await ready_player()
	var sp0: float = p.stats.sp
	await press_art("sweeping_cut", null)
	await frames(2)
	check(p.stats.sp < sp0 - 13.0, "Sweeping Cut costs 16 stamina (%.0f)" % (sp0 - p.stats.sp))
	await until(func() -> bool: return p.atk_t < 0.0, 600)
	check(front[0].stats.hp < front[0].stats.max_hp() and front[1].stats.hp < front[1].stats.max_hp() and back.stats.hp >= back.stats.max_hp() - 0.5, "it hits both in front, not the one behind")
	check(xp("sword") == 2.0 and xp("stealth") == 0.0, "1 Swordsmanship a hit (%.0f)" % xp("sword"))
	# Pinning Shot
	await reset_scene()
	only(["pinning_shot"])
	wear("iron_dagger")
	m = mon("slime", 7.0)
	await press_art("pinning_shot", m)
	await frames(3)
	check(said("Pinning Shot needs a bow"), "Pinning Shot wants a bow")
	wear("hunting_bow")
	await ready_player()
	sp0 = p.stats.sp
	await press_art("pinning_shot", m)
	await frames(2)
	check(p.stats.sp < sp0 - 11.0, "costs stamina (%.0f)" % (sp0 - p.stats.sp))
	check(await until(func() -> bool: return m.stats.hp < m.stats.max_hp(), 300), "the arrow hits")
	await frames(2)
	check(m.slow_t > 2.0 and is_equal_approx(m.slow_mult, 0.5) and xp("archery") == 1.0, "slowed by half for 3 s, Archery 1 (%.1f %.2f %.0f)" % [m.slow_t, m.slow_mult, xp("archery")])
	# Arc Burst
	await reset_scene()
	only(["arc_burst"])
	var a := mon("slime", 2.5)
	var b := mon("slime", -2.5)
	var far := mon("slime", 9.0)
	for o in [a, b]:
		o.set_physics_process(false)
	await ready_player()
	var mp0: float = p.stats.mp
	await press_art("arc_burst", null)
	check(mp0 - p.stats.mp > 8.0 and mp0 - p.stats.mp < 11.0, "Arc Burst costs 10 MP (%.1f)" % (mp0 - p.stats.mp))
	check(await until(func() -> bool: return a.stats.hp < a.stats.max_hp() and b.stats.hp < b.stats.max_hp(), 400), "both around you are hit")
	check(a.velocity.z < -1.0 and b.velocity.z > 1.0 and far.stats.hp >= far.stats.max_hp() - 0.5, "knocked back, the far one untouched (%.1f %.1f)" % [a.velocity.z, b.velocity.z])
	await frames(3)
	check(xp("magic") == 2.0, "Magic 2 (%.0f)" % xp("magic"))
	# Sacred Spark
	await reset_scene()
	only(["sacred_spark"])
	m = mon("slime", 6.0)
	await ready_player()
	p.stats.hp = 10.0
	mp0 = p.stats.mp
	await press_art("sacred_spark", m)
	p.stats.hp = 10.0
	check(mp0 - p.stats.mp > 6.0 and mp0 - p.stats.mp < 9.0, "Sacred Spark costs 8 MP (%.1f)" % (mp0 - p.stats.mp))
	check(await until(func() -> bool: return m.stats.hp < m.stats.max_hp(), 400), "the bolt hits")
	await frames(2)
	var dealt: float = m.stats.max_hp() - m.stats.hp
	check(absf(p.stats.hp - (10.0 + round(dealt * 0.5))) < 3.0 and p.stats.hp > 11.0, "half of %.0f damage comes back (HP %.0f)" % [dealt, p.stats.hp])
	check(xp("faith") == 2.0, "Faith 2 (%.0f)" % xp("faith"))
	# Shadow Step
	await reset_scene()
	only(["shadow_step"])
	wear("iron_dagger")
	m = mon("goblin", 6.0, 40)
	await ready_player()
	sp0 = p.stats.sp
	await press_art("shadow_step", m)
	await frames(2)
	var behind: Vector3 = m.global_position - Vector3(sin(m.yaw), 0, cos(m.yaw)) * (m.radius + 0.9)
	check(Vector2(p.global_position.x - behind.x, p.global_position.z - behind.z).length() < 0.6 and p.step_t > 1.0, "behind the target, 2 s window (%.1f m off)" % Vector2(p.global_position.x - behind.x, p.global_position.z - behind.z).length())
	check(p.stats.sp < sp0 - 6.0 and xp("stealth") == 2.0, "costs stamina, Stealth 2 (%.0f)" % xp("stealth"))
	p.atk_kind = "light"
	var x0 := xp("stealth")
	p._hit(m, 1.0, 0.0, 0.0)
	check(xp("stealth") - x0 == 3.0 and p.step_t == 0.0, "the next dagger hit is a backstab: Stealth 3 (%.0f)" % (xp("stealth") - x0))
	x0 = xp("stealth")
	p._hit(m, 1.0, 0.0, 0.0)
	check(xp("stealth") - x0 == 1.0, "only the first")
	# no room behind it: beside it, never inside the wall
	await reset_scene()
	only(["shadow_step"])
	m = mon("goblin", 6.0, 40)
	var wall := StaticBody3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.6, 4.0, 1.0)
	var cs := CollisionShape3D.new()
	cs.shape = bs
	wall.add_child(cs)
	main.add_child(wall)
	wall.global_position = m.global_position - Vector3(0, 0, m.radius + 0.9) + Vector3.UP * 2.0
	await frames(5)
	await ready_player()
	await press_art("shadow_step", m)
	await frames(3)
	var rel: Vector3 = p.global_position - wall.global_position
	check(absf(rel.x) > 0.8 or absf(rel.z) > 0.5, "a wall behind: not inside it (%s)" % [rel])
	check(p.global_position.distance_to(m.global_position) < 3.0 and absf(p.global_position.y - m.global_position.y) < 1.2, "beside the target, on the ground (%.1f m)" % p.global_position.distance_to(m.global_position))
	wall.queue_free()
	await clear()

# ---------- M4.8r: Beast Ally ----------

func _rework_ally() -> void:
	await reset_scene()
	only(["calm_beast", "beast_ally"])
	wear("wanderer_sword")
	var yeti := mon("yeti", 8.0)
	await press_art("beast_ally", yeti)
	await frames(3)
	check(said("No beast to befriend") and yeti.ally_t == 0.0 and p.stats.mp >= p.stats.max_mp() - 0.5, "a boss is refused, nothing spent")
	await clear()
	for kind in ["bandit", "slime"]:
		var r := mon(kind, 5.0)
		if kind == "slime":
			r.contract_foe = true
		await press_art("beast_ally", r)
		await frames(3)
		check(r.ally_t == 0.0 and r.is_in_group("monsters"), "%s (%s) is refused" % [kind, "contract target" if kind == "slime" else "a person"])
		await clear()
	await reset_scene()
	only(["calm_beast", "beast_ally"])
	wear("wanderer_sword")
	var wolf := mon("wolf", 5.0)
	wolf.set_physics_process(true)
	var slime := mon("slime", 9.0, 40)
	slime.state = "chase"
	var mp0: float = p.stats.mp
	var t0 := xp("taming")
	await press_art("beast_ally", wolf)
	check(await until(func() -> bool: return wolf.ally_t > 0.0, 300), "the wolf becomes an ally")
	await frames(3)
	check(mp0 - p.stats.mp > 9.0 and wolf.ally_t > 14.0 and not wolf.is_in_group("monsters") and p.beast_ally == wolf and p.partner == null and p.partner_data.is_empty(), "12 MP, 15 s, out of the enemies, no partner slot")
	check(xp("taming") - t0 == 2.0 and float(p.art_cd.beast_ally) > 15.0, "Taming 2, 20 s cooldown")
	check(await until(func() -> bool: return slime.stats.hp < slime.stats.max_hp(), 900), "it attacks the player's enemy (the slime)")
	# the player's blows pass it by
	await clear_but(wolf, slime)
	wolf.set_physics_process(false)
	var hp0: float = wolf.stats.hp
	wolf.global_position = base + Vector3(0, 0, -1.5)
	slime.global_position = base + Vector3(0, 0, -30.0)
	await ready_player()
	p.atk_kind = "light"
	p.atk_mult = 1.0
	p.atk_target = null
	p._strike()
	await frames(3)
	check(wolf.stats.hp == hp0, "the sword passes through the ally")
	var arrows: float = wolf.stats.hp
	wear("hunting_bow")
	p._arrow(p._aim_at(wolf, 1.35), 1.0, wolf)
	await frames(30)
	check(wolf.stats.hp == arrows, "and so do arrows")
	wear("wanderer_sword")
	wolf.set_physics_process(true)
	# its kill: Taming 3 and the XP to you
	t0 = xp("taming")
	var kills: int = p.play.kills
	var prey := mon("slime", 3.0, 0)
	prey.stats.hp = 1.0
	prey.state = "chase"
	check(await until(func() -> bool: return not prey.alive(), 900), "the ally kills a slime")
	await frames(3)
	check(xp("taming") - t0 == 3.0 and p.play.kills == kills + 1, "its kill: Taming 3 and the XP is yours (%.0f, %d)" % [xp("taming") - t0, p.play.kills - kills])
	# your hits beside it feed Taming
	await clear_but(wolf)
	var dummy := mon("slime", 2.0, 4000)
	t0 = xp("taming")
	p._hit(dummy, 1.0, 0.0, 0.0)
	check(xp("taming") - t0 == 1.0, "your hit beside the ally: Taming 1")
	# it ends after its time: calm for 3 s, a monster again
	wolf.ally_t = 0.1
	await until(func() -> bool: return wolf.ally_t <= 0.0, 300)
	check(wolf.is_in_group("monsters") and not wolf.is_in_group("allies") and wolf.soothed_t > 2.0 and p.beast_ally == null and wolf.collision_layer == 4, "after 15 s: itself again, calm (%.1f s)" % wolf.soothed_t)
	# death of the player and the ally's own death end it cleanly
	await clear()
	await ready_player()
	wolf = mon("wolf", 4.0)
	wolf.start_ally(p, 15.0)
	p.beast_ally = wolf
	p.respawn()
	check(wolf.ally_t == 0.0 and wolf.is_in_group("monsters") and p.beast_ally == null, "a respawn ends it")
	wolf.start_ally(p, 15.0)
	p.beast_ally = wolf
	wolf.take_hit(99999.0, false, wolf.global_position + Vector3(1, 0, 0))
	await frames(3)
	check(p.beast_ally == null and not wolf.is_in_group("allies"), "its death ends it")
	await ready_player()
	wolf = mon("wolf", 4.0)
	wolf.start_ally(p, 15.0)
	p.beast_ally = wolf
	main.interior_node.enter("shop")
	await until(func() -> bool: return main.interior_node.inside == "shop" and not main.interior_node.busy, 600)
	check(p.beast_ally == null and wolf.ally_t == 0.0, "going indoors ends it")
	main.interior_node.leave()
	await until(func() -> bool: return main.interior_node.inside == "" and not main.interior_node.busy, 600)
	await clear()

func clear_but(a: Node, b: Node = null) -> void:
	for m in get_nodes_in_group("monsters") + get_nodes_in_group("allies"):
		if m != a and m != b:
			m.queue_free()
	await frames(3)
