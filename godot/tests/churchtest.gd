extends SceneTree
# Needs a window
# Windowed: the church. Part 1 is data and rules (church.gd, stats.gd, savegame.gd): the prices, healing (free to level 5, charged after, refused
# when too poor, nothing when whole, bad effects cleared, a fainted partner on its feet), returning your blessings (exact points per stat,
# exact gold, the first free, the second charged, refused when too poor or nothing spent, growth and the appraisal bonus kept, HP and MP
# clamped not refilled), the guess for a save without a record, saves and reloads, and a fuzz of random level-ups, spends, respecs and saves
# against a shadow model. Part 2 plays it with real keys and clicks: the front door, the priest, both tabs, the question, the Status window
# spending the points again, and out again.
# Run: godot --path godot -s res://tests/churchtest.gd -- <dir>
const Church := preload("res://scripts/church.gd")
const Stats := preload("res://scripts/stats.gd")
const Classes := preload("res://scripts/classes.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Tamer := preload("res://scripts/tamer.gd")
var out := "user://church"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var cv
var I
var stub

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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.08)
	key(k, false)
	await wait(0.2)

func wpos(pos: Vector2) -> Vector2:
	return pos * float(DisplayServer.window_get_size().y) / root.get_visible_rect().size.y

func mouse_move(pos_v: Vector2) -> void:
	var pos := wpos(pos_v)
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await wait(0.08)

func mouse_btn(pos_v: Vector2, down: bool) -> void:
	var pos := wpos(pos_v)
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	Input.parse_input_event(e)
	await wait(0.08)

func click(pos: Vector2) -> void:
	await mouse_move(pos)
	await mouse_btn(pos, true)
	await mouse_btn(pos, false)

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func install_stub() -> void:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar log: Array = []\nfunc play(n: String, db := 0.0, pitch := 1.0) -> void:\n\tlog.append(n)\n"
	g.reload()
	stub = Node.new()
	stub.set_script(g)
	root.add_child(stub)
	p.sfx = stub

func heard(n: String) -> bool:
	return stub.log.has(n)

# ---------- helpers ----------

# a character at level 1 with nothing spent: the class (with the appraisal grade, "S" gives +2 to its first main stat), gold, no respecs
func fresh(cls: String, grade := "", gold := 0) -> void:
	var s = p.stats
	s.level = 1
	s.xp = 0
	s.points = 0
	for k in Stats.PRIMARY:
		s.base[k] = 5
		s.spent[k] = 0
	s.class_levels = {}
	s.set_class(cls, grade)
	s.full()
	p.money = gold
	p.respecs = 0
	stub.log.clear()

func lv_up(n: int) -> void:
	for i in n:
		p.stats.gain_xp(p.stats.xp_next())

func spend(k: String, n: int) -> void:
	for i in n:
		p.stats.spend(k)

func total(d: Dictionary) -> int:
	var t := 0
	for k in d:
		t += int(d[k])
	return t

func base_sum() -> int:
	var t := 0
	for k in Stats.PRIMARY:
		t += int(p.stats.base[k])
	return t

func door_of(id: String) -> Dictionary:
	for x in I.buildings:
		if x.id == id:
			return x
	return {}

func priest():
	for s in I.rooms[I.inside].people:
		if s.has_meta("church"):
			return s
	return null

func stand_by_priest() -> void:
	var who = priest()
	var to: Vector3 = who.global_position - p.global_position
	to.y = 0
	p.global_position = who.global_position - to.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to.x, -to.z)
	p.velocity = Vector3.ZERO
	await wait(0.5)

# ---------- part 1: prices ----------

func part_prices() -> void:
	for lv in [1, 3, 5]:
		check(Church.heal_cost(lv) == 0, "healing is free at level %d" % lv)
	var want := {6: 10, 7: 15, 8: 15, 9: 20, 10: 20, 12: 25, 15: 30, 20: 40, 33: 65, 50: 100, 99: 200}
	for lv in want:
		check(Church.heal_cost(int(lv)) == int(want[lv]), "healing at level %d costs %d G (2 G a level, rounded to 5): %d" % [lv, want[lv], Church.heal_cost(int(lv))])
	check(Church.heal_cost(6) % 5 == 0 and Church.heal_cost(97) % 5 == 0, "always a multiple of 5")
	check(Church.respec_cost(1, 0) == 0 and Church.respec_cost(40, 0) == 0, "the first return is free at any level")
	check(Church.respec_cost(1, 1) == 50 and Church.respec_cost(9, 1) == 450 and Church.respec_cost(30, 7) == 1500, "later returns cost 50 G x level")

# ---------- part 1: healing ----------

func hurt(hp_frac := 0.3, mp_frac := 0.2) -> void:
	p.stats.hp = p.stats.max_hp() * hp_frac
	p.stats.mp = p.stats.max_mp() * mp_frac

func part_heal() -> void:
	fresh("swordsman")
	p.stats.level = 5
	hurt()
	p.money = 50
	var r := Church.heal(p)
	check(r.ok and r.cost == 0 and p.money == 50, "level 5: healing is free (gold %d)" % p.money)
	check(p.stats.hp == p.stats.max_hp() and p.stats.mp == p.stats.max_mp() and p.stats.sp == p.stats.max_sp(), "...HP, MP and stamina are full")
	check(heard("chime"), "...a chime sounds")
	# whole: nothing happens, nothing is paid
	stub.log.clear()
	r = Church.heal(p)
	check(not r.ok and r.kind == "heal_full" and p.money == 50 and not heard("chime"), "already whole: it says so, takes nothing, no chime")
	check(not bool(Church.heal_needs(p).needed), "...heal_needs agrees")
	# level 6: charged
	p.stats.level = 6
	hurt()
	p.money = 100
	r = Church.heal(p)
	check(r.ok and r.cost == 10 and p.money == 90, "level 6: 10 G (gold %d)" % p.money)
	# too poor: nothing changes
	hurt(0.25, 0.1)
	var hp0: float = p.stats.hp
	var mp0: float = p.stats.mp
	p.money = 9
	stub.log.clear()
	r = Church.heal(p)
	check(not r.ok and r.kind == "heal_poor" and p.money == 9 and p.stats.hp == hp0 and p.stats.mp == mp0, "9 G is not enough: refused, nothing changes")
	check(heard("refused") and not heard("chime"), "...the refusal sounds")
	p.money = 10
	r = Church.heal(p)
	check(r.ok and p.money == 0 and p.stats.hp == p.stats.max_hp(), "exactly 10 G is enough")
	# only MP missing, only HP missing
	p.stats.level = 20
	p.stats.mp = 0.0
	p.money = 100
	r = Church.heal(p)
	check(r.ok and r.cost == 40 and p.money == 60, "level 20, only MP missing: 40 G")
	p.stats.hp = p.stats.max_hp() - 3.0
	r = Church.heal(p)
	check(r.ok and p.money == 20, "level 20, 3 HP missing: still 40 G")
	# the window's numbers
	hurt(0.5, 0.5)
	var n := Church.heal_needs(p)
	check(absf(float(n.hp) - p.stats.max_hp() * 0.5) < 0.01 and n.ailments.is_empty() and n.partner.is_empty(), "heal_needs: half the HP missing, no ailments, no partner")

func part_partner() -> void:
	fresh("tamer", "", 500)
	p.stats.level = 8
	p.stats.full()
	check(Church.partner_info(p).is_empty(), "no partner: nothing to show")
	# a partner out in the world: burning, chilled, blind
	var node: Node3D = Tamer.spawn(p, {"kind": "wolf", "level": 4, "xp": 0, "hp": 10.0, "seed": 1, "faint": -1.0})
	p.partner = node
	p.partner_data = Tamer.snapshot(node)
	check(Tamer.valid(node) and Church.partner_info(p).kind == "wolf", "a wolf partner stands beside you")
	node.burn_t = 3.0
	node.slow_t = 2.0
	node.blind_t = 1.0
	var a: Array = Church.ailments(p)
	check(a.size() == 3, "its three bad effects are listed: %s" % str(a))
	check(bool(Church.heal_needs(p).needed), "...so healing is needed although you are whole")
	stub.log.clear()
	var r := Church.heal(p)
	check(r.ok and r.cost == 15 and p.money == 485, "healing the partner costs the same offering (15 G at level 8)")
	check(node.burn_t == 0.0 and node.slow_t == 0.0 and node.blind_t == 0.0 and Church.ailments(p).is_empty(), "burn, chill and blindness are cleared")
	check(absf(node.stats.hp - node.stats.max_hp()) < 0.01, "its HP is full (%d / %d)" % [node.stats.hp, node.stats.max_hp()])
	check("burn" in r.msg or "bad effects" in r.msg, "the message says so: %s" % r.msg)
	# fainted
	node.stats.hp = 0.0
	node._faint(false)
	check(node.fainted and bool(Church.partner_info(p).fainted), "the wolf has fainted")
	p.stats.hp = 1.0
	r = Church.heal(p)
	check(r.ok and not node.fainted and absf(node.stats.hp - node.stats.max_hp()) < 0.01, "healing stands it up at full HP")
	check(p.stats.hp == p.stats.max_hp() and p.money == 470, "...and you are full too (gold %d)" % p.money)
	# a partner that is only hurt, you whole
	node.stats.hp = node.stats.max_hp() * 0.5
	var before: int = p.money
	r = Church.heal(p)
	check(r.ok and absf(node.stats.hp - node.stats.max_hp()) < 0.01 and p.money == before - 15, "a hurt partner alone is worth healing")
	r = Church.heal(p)
	check(not r.ok and r.kind == "heal_full" and p.money == before - 15, "then everyone is whole")
	# too poor: the partner stays as it was
	node.stats.hp = 5.0
	p.money = 14
	r = Church.heal(p)
	check(not r.ok and node.stats.hp == 5.0 and p.money == 14, "14 G at level 8: refused, the partner is not touched")
	node.queue_free()                                          # Tamer.valid() already says it is gone
	p.partner = null
	# a partner at rest (the data only): healed in the data
	p.partner_data = {"kind": "wolf", "level": 4, "xp": 0, "hp": 1.0, "seed": 1, "faint": 12.0}
	p.money = 100
	check(bool(Church.partner_info(p).fainted) and bool(Church.heal_needs(p).needed), "a resting partner that has fainted needs healing")
	r = Church.heal(p)
	check(r.ok and float(p.partner_data.faint) < 0.0 and float(p.partner_data.hp) == Tamer.max_hp_of("wolf", 4), "its data says it is up at full HP")
	# a class outside the Tamer line does not show or heal a resting partner
	p.stats.set_class("swordsman")
	p.partner_data = {"kind": "wolf", "level": 4, "xp": 0, "hp": 1.0, "seed": 1, "faint": 12.0}
	p.stats.full()
	check(Church.partner_info(p).is_empty() and not bool(Church.heal_needs(p).needed), "a Swordsman with a resting partner: nothing to heal")
	p.partner_data = {}

# ---------- part 1: returning the blessings ----------

func part_respec() -> void:
	fresh("swordsman", "S", 500)                               # S: +2 STR from the appraisal
	lv_up(8)
	check(p.stats.level == 9 and p.stats.points == 24, "level 9 with 24 points (%d)" % p.stats.points)
	var base0: Dictionary = p.stats.base.duplicate()
	var grown: int = base_sum()
	check(int(base0.STR) == 5 + 2 + 8 * 2 and int(base0.VIT) == 5 + 8, "growth and the appraisal are in the stats: STR %d, VIT %d" % [base0.STR, base0.VIT])
	check(Church.respec_info(p).total == 0, "nothing spent yet: nothing to return")
	spend("STR", 10)
	spend("VIT", 6)
	spend("AGI", 3)
	check(p.stats.points == 5 and p.stats.spent.STR == 10 and p.stats.spent.VIT == 6 and p.stats.spent.AGI == 3 and p.stats.spent_total() == 19, "19 points spent: STR 10, VIT 6, AGI 3")
	check(not p.stats.spend("XXX") and p.stats.spend("LUK") and p.stats.points == 4 and p.stats.spent.LUK == 1, "spend() takes a real stat only, one point at a time")
	check(p.stats.points == 4, "4 points left")
	var inf := Church.respec_info(p)
	check(inf.total == 20 and inf.free and inf.cost == 0 and inf.back.STR == 10 and inf.back.LUK == 1 and not inf.back.has("DEX"), "the preview: 20 points, free, per stat")
	check(Church.back_text(inf.back) == "STR +10, VIT +6, AGI +3, LUK +1", "the text: %s" % Church.back_text(inf.back))
	# HP and MP: cut to the new maxima, never refilled
	p.stats.hp = p.stats.max_hp()
	p.stats.mp = p.stats.max_mp()
	var old_max_hp: float = p.stats.max_hp()
	stub.log.clear()
	var r := Church.respec(p)
	check(r.ok and r.cost == 0 and p.money == 500 and p.respecs == 1, "the first return is free (gold %d, respecs %d)" % [p.money, p.respecs])
	check(r.back.STR == 10 and r.back.VIT == 6 and r.back.AGI == 3 and r.back.LUK == 1 and total(r.back) == 20, "exactly the points spent come back")
	check(p.stats.base == base0, "every stat is back to growth plus appraisal")
	check(p.stats.points == 24 and p.stats.spent_total() == 0, "24 points to spend again, record empty")
	check(base_sum() == grown, "the stats add up as before spending")
	check(p.stats.hp == p.stats.max_hp() and p.stats.max_hp() < old_max_hp, "full HP is cut to the lower maximum (%d -> %d)" % [old_max_hp, p.stats.max_hp()])
	check(heard("blessing"), "a blessing sounds")
	# hurt stays hurt
	spend("VIT", 5)
	p.stats.hp = 40.0
	p.stats.mp = 3.0
	p.respecs = 1
	p.money = 450
	r = Church.respec(p)
	check(r.ok and p.stats.hp == 40.0 and p.stats.mp == 3.0, "a hurt character is not healed by the return (HP %d, MP %d)" % [p.stats.hp, p.stats.mp])
	# the second return: 50 G x level 9 = 450
	check(r.cost == 450 and p.money == 0 and p.respecs == 2, "the second return cost 450 G (gold %d)" % p.money)
	spend("STR", 7)
	p.money = 449
	var pts: int = p.stats.points
	var spent_before: Dictionary = p.stats.spent.duplicate()
	var base_before: Dictionary = p.stats.base.duplicate()
	stub.log.clear()
	r = Church.respec(p)
	check(not r.ok and r.kind == "respec_poor" and p.money == 449 and p.respecs == 2 and p.stats.points == pts and p.stats.spent == spent_before and p.stats.base == base_before, "449 G is one short: refused, nothing changes")
	check(heard("refused") and not heard("blessing"), "...with the refusal sound")
	p.money = 450
	r = Church.respec(p)
	check(r.ok and p.money == 0 and p.respecs == 3 and p.stats.base == base0 and p.stats.points == 24, "450 G is enough")
	# nothing to return: refused, and the free one is not used up
	r = Church.respec(p)
	check(not r.ok and r.kind == "respec_none" and p.money == 0 and p.respecs == 3, "nothing spent: refused, nothing taken")
	fresh("mage", "", 100)
	lv_up(2)
	r = Church.respec(p)
	check(not r.ok and p.respecs == 0 and p.money == 100, "nothing to return does not use up the free one")
	spend("INT", 2)
	r = Church.respec(p)
	check(r.ok and p.money == 100 and p.respecs == 1 and p.stats.points == 6, "...it is still free afterwards")
	# the level is the cost: level 25 asks 1250
	p.stats.level = 25
	check(Church.respec_info(p).cost == 1250, "level 25: 1250 G")
	# more than the record can give: a stat is never taken below 1
	fresh("swordsman")
	p.stats.spent.STR = 50
	check(Church.respec_info(p).back.STR == 4, "a record larger than the stat can give is cut (STR 5: 4 back)")
	r = Church.respec(p)
	check(p.stats.base.STR == 1 and p.stats.spent.STR == 0, "...and the record is cleared")

func part_status_window() -> void:
	fresh("swordsman", "", 0)
	lv_up(2)
	spend("DEX", 2)
	Church.respec(p)
	check(p.stats.points == 6, "6 points to spend")
	if not hud.status_box.visible:
		hud.toggle_status()
	hud._update_status()
	var b: Button = hud.stat_rows["VIT"][1]
	check(not b.disabled, "the + button is live")
	var vit: int = p.stats.base.VIT
	b.pressed.emit()
	check(p.stats.points == 5 and p.stats.base.VIT == vit + 1 and p.stats.spent.VIT == 1, "the Status window spends a returned point (VIT %d, record %d)" % [p.stats.base.VIT, p.stats.spent.VIT])
	for i in 8:
		b.pressed.emit()
	check(p.stats.points == 0 and p.stats.spent.VIT == 6, "...and no more than there are")
	hud._update_status()
	check(b.disabled, "the buttons go dim at 0 points")
	if hud.status_box.visible:
		hud.toggle_status()
	check(Church.respec_info(p).back.VIT == 6, "those points can be returned again")

# ---------- part 1: the guess for an old save, saves and reloads ----------

func part_guess() -> void:
	# one class all the way, no appraisal bonus: the guess is exact
	var g := {"STR": 2, "VIT": 1}
	var b := {"STR": 5 + 9 * 2 + 10, "VIT": 5 + 9 * 1 + 6, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5}
	var gs := Stats.guess_spent(10, 11, b, "swordsman")                      # level 10: 27 points in all, 16 spent, 11 left
	check(total(gs) == 16 and gs.STR == 10 and gs.VIT == 6 and gs.AGI == 0, "one class, no bonus: the guess is the real split %s" % str(gs))
	# the appraisal's +2 counts as spent (up to that much comes back as points); the total is still exact
	b.STR += 2
	gs = Stats.guess_spent(10, 11, b, "swordsman")
	check(total(gs) == 16 and gs.STR >= 10 and gs.STR <= 12 and gs.VIT >= 4 and gs.VIT <= 6, "with the S bonus: the total is exact, the +2 is spread over the two stats %s" % str(gs))
	# nothing spent
	gs = Stats.guess_spent(5, 12, {"STR": 5 + 8, "VIT": 5 + 4, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5}, "swordsman")
	check(total(gs) == 0, "level 5 with 12 unspent: nothing was spent")
	# growth from another class: a Mage who was a Swordsman. The total is exact whatever the split, and no stat goes below 5
	var mixed := {"STR": 5 + 8 * 2, "VIT": 5 + 8, "AGI": 5, "DEX": 5, "INT": 5 + 3, "MND": 5, "LUK": 5 + 4}
	gs = Stats.guess_spent(9, 24 - 7, mixed, "mage")
	var ok := total(gs) == 7
	for k in Stats.PRIMARY:
		ok = ok and int(mixed[k]) - int(gs[k]) >= 5
	check(ok, "after a class change the total (7) is still exact and no stat goes under 5: %s" % str(gs))
	# more spent than the stats show (a corrupt save): only what can be taken
	gs = Stats.guess_spent(30, 0, {"STR": 20, "VIT": 5, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5}, "swordsman")
	check(total(gs) == 15 and gs.STR == 15, "a total larger than the stats hold is cut to what they hold")
	check(total(Stats.guess_spent(1, 0, {}, "")) == 0 and total(Stats.guess_spent(3, 99, {}, "wanderer")) == 0, "level 1, or more unspent than earned: nothing spent")

func part_save() -> void:
	fresh("swordsman", "", 700)
	lv_up(6)
	spend("STR", 5)
	spend("LUK", 2)
	Church.respec(p)                                           # the free one
	spend("DEX", 4)
	spend("STR", 3)
	var want_spent: Dictionary = p.stats.spent.duplicate()
	var want_base: Dictionary = p.stats.base.duplicate()
	var pts: int = p.stats.points
	check(SaveGame.save(p), "saved")
	check(SaveGame.PATH.contains("/test/"), "(the save is the test one: %s)" % SaveGame.PATH)
	p.respecs = 0
	for k in Stats.PRIMARY:
		p.stats.spent[k] = 0
		p.stats.base[k] = 9
	p.stats.points = 0
	check(SaveGame.load_into(p), "loaded")
	check(p.stats.spent == want_spent and p.stats.base == want_base and p.stats.points == pts, "the record, the stats and the points come back: %s" % str(p.stats.spent))
	check(p.respecs == 1, "the free-used flag comes back (respecs %d)" % p.respecs)
	p.money = 1000
	var r := Church.respec(p)
	check(r.ok and r.cost == 350 and p.money == 650, "after the reload the next return is charged (350 G at level 7)")
	check(r.back.DEX == 4 and r.back.STR == 3 and total(r.back) == 7, "...and gives back the points spent after the first return")
	# saved again, loaded again
	spend("MND", 2)
	SaveGame.save(p)
	var snap: Dictionary = p.stats.spent.duplicate()
	for k in Stats.PRIMARY:
		p.stats.spent[k] = 0
	SaveGame.load_into(p)
	check(p.stats.spent == snap and p.respecs == 2, "a second save and load keep both")
	# an old save: no record, no flag
	var f := FileAccess.open(SaveGame.PATH, FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	d.erase("spent")
	d.erase("respecs")
	d.version = 8
	var f2 := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	var sum_before := 0
	for k in Stats.PRIMARY:
		sum_before += int(d.base[k])
	sum_before += int(d.points)
	for k in Stats.PRIMARY:
		p.stats.spent[k] = 0
	p.respecs = 5
	check(SaveGame.load_into(p), "an old save (no record, no flag) loads")
	var lv: int = p.stats.level
	check(p.respecs == 0, "...the free return is still there")
	check(p.stats.spent_total() == 3 * (lv - 1) - p.stats.points, "...the spent total is what can be proved: 3 x (level - 1) - unspent = %d" % p.stats.spent_total())
	check(p.stats.spent.MND == 2 and total(p.stats.spent) == 2, "...and the guess finds the split here: %s" % str(p.stats.spent))
	var base_then: Dictionary = p.stats.base.duplicate()
	r = Church.respec(p)
	var low := 99
	for k in Stats.PRIMARY:
		low = mini(low, int(p.stats.base[k]))
	check(r.ok and r.cost == 0 and base_sum() + p.stats.points == sum_before and low >= 5, "respeccing it keeps the stats and points adding up (%d) and no stat under 5" % sum_before)
	# a corrupt record is cut to what the stats can give
	d["spent"] = {"STR": 9999, "VIT": -4, "AGI": "x"}
	f2 = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	check(SaveGame.load_into(p) and p.stats.spent.STR == p.stats.base.STR - 1 and p.stats.spent.VIT == 0 and p.stats.spent.AGI == 0, "a corrupt record is cut: STR %d, VIT %d, AGI %d" % [p.stats.spent.STR, p.stats.spent.VIT, p.stats.spent.AGI])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))

# ---------- part 1: a fuzz against a shadow model ----------

func part_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	fresh("swordsman", "S", 0)
	var grow := {}
	var spent := {}
	var growth: Dictionary = Classes.info("swordsman").growth
	for k in Stats.PRIMARY:
		grow[k] = int(p.stats.base[k])
		spent[k] = 0
	var points := 0
	var money := 0
	var respecs := 0
	var level := 1
	var bad := 0
	var ops := {"up": 0, "spend": 0, "respec": 0, "refused": 0, "save": 0}
	for step in 600:
		var op := rng.randi() % 10
		if op < 2:
			lv_up(1)
			level += 1
			points += 3
			for k in growth:
				grow[k] += int(growth[k])
			ops.up += 1
		elif op < 6:
			var k: String = Stats.PRIMARY[rng.randi() % 7]
			var ok: bool = p.stats.spend(k)
			if ok != (points > 0):
				bad += 1
			if ok:
				points -= 1
				spent[k] += 1
				ops.spend += 1
		elif op < 8:
			p.money = rng.randi() % 2000
			money = p.money
			var tot := 0
			for k in Stats.PRIMARY:
				tot += int(spent[k])
			var cost := 0 if respecs == 0 else 50 * level
			var r := Church.respec(p)
			var want_ok := tot > 0 and money >= cost
			if bool(r.ok) != want_ok:
				bad += 1
			if want_ok:
				money -= cost
				respecs += 1
				points += tot
				for k in Stats.PRIMARY:
					spent[k] = 0
				ops.respec += 1
			else:
				ops.refused += 1
		elif op < 9:
			p.money = rng.randi() % 100
			money = p.money
			var before_hp: float = p.stats.hp
			var r := Church.heal(p)
			if not r.ok and p.stats.hp != before_hp:
				bad += 1
			if r.ok:
				money -= int(r.cost)
		else:
			if SaveGame.save(p):
				for k in Stats.PRIMARY:                           # wipe, then load: everything must come back
					p.stats.spent[k] = 0
					p.stats.base[k] = 1
				p.stats.points = 0
				p.respecs = 99
				SaveGame.load_into(p)
				ops.save += 1
		for k in Stats.PRIMARY:
			if int(p.stats.base[k]) != int(grow[k]) + int(spent[k]) or int(p.stats.spent[k]) != int(spent[k]):
				bad += 1
		if p.stats.points != points or p.stats.level != level or p.respecs != respecs or p.money != money:
			bad += 1
		if bad > 0:
			print("INFO  fuzz went wrong at step %d (op %d): points %d/%d level %d/%d respecs %d/%d money %d/%d" % [step, op, p.stats.points, points, p.stats.level, level, p.respecs, respecs, p.money, money])
			break
	check(bad == 0, "600 random level-ups, spends, returns, healings and saves agree with the shadow model (%s)" % str(ops))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))

# ---------- part 2: with keys and clicks ----------

func visit_church() -> void:
	var b := door_of("church")
	var f: Vector3 = b.face_out
	p.global_position = b.door_out + f * 1.0 + Vector3.UP * 0.2
	p.yaw = atan2(f.x, f.z)
	for i in 12:                                                   # the prompt comes with the next frames; give it up to 2 s
		await wait(0.2)
		if hud.prompt.contains("Enter Church of the Dawn"):
			break
	check(hud.prompt.contains("Enter Church of the Dawn"), "at the church door: the prompt says '%s'" % hud.prompt)
	await tap(Settings.keys["interact"])
	await wait(1.2)

func leave_church() -> void:
	if hud.shop_open:
		await tap(KEY_ESCAPE)
	var r: Dictionary = I.rooms[I.inside]
	p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
	p.yaw = 0.0
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.2)

func btn(id: String) -> Vector2:
	return (cv.L[id] as Rect2).get_center()

func part_play() -> void:
	fresh("swordsman", "", 0)
	lv_up(6)                                                   # level 7: healing 15 G, returning 350 G
	p.money = 0
	var b := door_of("church")
	check(not b.is_empty() and I.rooms.has("church"), "the church is a building of the town")
	check(Vector2(b.door_out.x, b.door_out.z).distance_to(Vector2(32.0, -42.0 + 10.0)) < 1.0, "its door is on the front of the church tower (%s)" % str(b.door_out))
	await visit_church()
	check(I.inside == "church" and not main.level_node.visible, "inside the church, the outside hidden")
	var r: Dictionary = I.rooms["church"]
	check(priest() != null and priest().title == "the priest", "the priest is at the altar")
	var folk := 0
	for s in r.people:
		if s != priest() and not s.has_meta("mentor"):         # M4.8b: Maren and Ysolde are not the congregation
			folk += 1
	check(folk == 2, "two townsfolk are praying in the church (%d)" % folk)
	var y: Node3D = r.ysolde
	check((r.maren as Node3D).visible and (r.maren as Node3D).title == "Sister Maren", "Sister Maren is in the church")
	check(not y.visible and y.title == "" and (y.get_meta("shape") as CollisionShape3D).disabled, "before the trial Ysolde is hidden: no name, no collider")
	var was: Vector3 = p.global_position
	p.global_position = y.global_position + Vector3(0.4, 0, -0.9)          # beside her spot: nothing is offered
	await wait(0.5)
	check(not str(hud.prompt).contains("Ysolde") and not str(hud.prompt).contains("Talk to"), "and she is no one to talk to (%s)" % hud.prompt)
	p.global_position = was                                     # stand_by_priest() walks up from wherever you are
	check(r.lights.size() == 2, "the room has two lights, the smithy's number (%d)" % r.lights.size())
	# the window: opens at the priest, closes with Esc and with the talk key
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.4)
	check(hud.shop_open and hud.service == cv and cv.is_open and priest().say_t > 0.0, "E at the priest opens his window and he speaks")
	await tap(KEY_ESCAPE)
	check(not hud.shop_open and not cv.is_open and not p.ui_lock, "Esc closes it and frees the player")
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.6)
	await tap(Settings.keys["interact"])
	check(not hud.shop_open, "the talk key closes it too")
	# healing, level 7: 15 G
	hurt(0.3, 0.1)
	p.money = 14
	stub.log.clear()
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.5)
	check(cv.tab == 0 and cv.btn_state("act") == "poor" and cv.act_label().begins_with("Need 1 more"), "level 7 with 14 G: the button says '%s'" % cv.act_label())
	var hp0: float = p.stats.hp
	await click(btn("act"))
	check(p.money == 14 and p.stats.hp < hp0 + 5.0 and p.stats.hp < p.stats.max_hp() - 10.0 and heard("refused"), "a click is refused: nothing changes (the slow regeneration aside), refusal sound")
	p.money = 40
	await wait(0.3)
	check(cv.btn_state("act") == "ok", "40 G: the button is live ('%s')" % cv.act_label())
	await click(btn("act"))
	await wait(0.2)
	check(p.money == 25 and p.stats.hp == p.stats.max_hp() and p.stats.mp == p.stats.max_mp(), "a click heals for 15 G (gold %d)" % p.money)
	check(heard("chime") and cv.msg.begins_with("Healed") and cv.msg_t > 0.0, "the chime and a line: '%s'" % cv.msg)
	check(cv.btn_state("act") == "off" and cv.act_label() == "You are whole", "now whole: the button is off")
	await click(btn("act"))
	check(p.money == 25, "clicking it takes nothing")
	await tap(KEY_ENTER)
	check(p.money == 25 and cv.msg.begins_with("You are whole"), "Enter says so too: '%s'" % cv.msg)
	# the second tab with the arrow keys
	await tap(KEY_RIGHT)
	check(cv.tab == 1, "Right goes to the second tab")
	check(cv.btn_state("act") == "off" and cv.act_label() == "Nothing to return", "nothing spent: 'Nothing to return'")
	await tap(KEY_LEFT)
	check(cv.tab == 0, "Left goes back")
	await click((cv.L["tab1"] as Rect2).get_center())
	check(cv.tab == 1, "a click on the tab works")
	await tap(KEY_ESCAPE)
	await wait(0.2)
	# spend points for real, the HUD way, then come back
	var base0: Dictionary = p.stats.base.duplicate()
	var pts0: int = p.stats.points
	spend("STR", 7)
	spend("VIT", 5)
	spend("DEX", 3)
	check(p.stats.points == pts0 - 15, "15 points spent (%d left)" % p.stats.points)
	var base1: Dictionary = p.stats.base.duplicate()
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.4)
	await tap(KEY_RIGHT)
	check(cv.btn_state("act") == "ok" and cv.act_label().contains("15 points") and cv.act_label().contains("free"), "the button: '%s'" % cv.act_label())
	var gold0: int = p.money
	await click(btn("act"))
	await wait(0.3)
	check(cv.confirming() and p.stats.spent_total() == 15 and p.stats.base == base1, "a click asks first; nothing is done yet")
	await tap(KEY_ESCAPE)
	check(not cv.confirming() and hud.shop_open and p.stats.spent_total() == 15, "Esc answers no and the window stays")
	await click(btn("act"))
	await wait(0.3)
	check(cv.confirming(), "asked again")
	await click(btn("c_no"))
	check(not cv.confirming() and p.stats.spent_total() == 15, "'Keep them' answers no")
	await click(btn("act"))
	await wait(0.3)
	stub.log.clear()
	await click(btn("c_yes"))
	await wait(0.3)
	check(not cv.confirming() and p.stats.spent_total() == 0 and p.stats.base == base0 and p.stats.points == pts0, "'Return them': every point back, the stats as before spending")
	check(p.money == gold0 and p.respecs == 1, "the first time cost nothing (gold %d)" % p.money)
	check(heard("blessing") and cv.msg.contains("15 points") and cv.msg.contains("Status window"), "the blessing and a line: '%s'" % cv.msg)
	check(cv.btn_state("act") == "off", "nothing left to return: the button is off")
	await tap(KEY_ESCAPE)
	# the second time costs 50 G x 7 = 350
	spend("INT", 4)
	spend("LUK", 2)
	p.money = 349
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.4)
	await tap(KEY_RIGHT)
	check(cv.act_label().begins_with("Need 1 more") and cv.btn_state("act") == "poor", "the second time with 349 G: '%s'" % cv.act_label())
	stub.log.clear()
	await click(btn("act"))
	await wait(0.2)
	check(not cv.confirming() and p.stats.spent_total() == 6 and p.money == 349 and heard("refused"), "refused without a question")
	p.money = 350
	await wait(0.3)
	check(cv.act_label().contains("350"), "350 G: '%s'" % cv.act_label())
	await tap(KEY_ENTER)
	await wait(0.2)
	check(cv.confirming(), "Enter asks")
	await tap(KEY_ENTER)
	await wait(0.3)
	check(p.stats.spent_total() == 0 and p.money == 0 and p.respecs == 2 and p.stats.base == base0, "Enter answers yes: 350 G paid, points back")
	await tap(KEY_ESCAPE)
	# the Status window spends them again
	hud.toggle_status()
	hud._update_status()
	var pts: int = p.stats.points
	var str0: int = p.stats.base.STR
	(hud.stat_rows["STR"][1] as Button).pressed.emit()
	check(p.stats.points == pts - 1 and p.stats.base.STR == str0 + 1 and p.stats.spent.STR == 1, "the Status window spends a returned point")
	hud.toggle_status()
	# the priest and the walls: out through the inner door
	await leave_church()
	check(I.inside == "" and main.level_node.visible and p.global_position.distance_to(b.door_out) < 3.0, "out again in front of the church")
	# walking away closes the window
	await visit_church()
	await stand_by_priest()
	await tap(Settings.keys["interact"])
	await wait(0.4)
	check(hud.shop_open, "(open again)")
	p.global_position += Vector3(0, 0, -14)
	await wait(0.5)
	check(not hud.shop_open, "moved far away (a respawn): the window closes by itself")
	if I.inside != "":
		await leave_church()

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	I = main.interior_node
	cv = hud.churchview
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	clear_monsters()
	install_stub()
	part_prices()
	part_heal()
	part_partner()
	part_respec()
	part_status_window()
	part_guess()
	part_save()
	part_fuzz()
	await part_play()
	print("church test: %d failed of %d" % [fails, checks])
	quit(1 if fails > 0 else 0)
