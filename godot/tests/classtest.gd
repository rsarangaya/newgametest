extends SceneTree
# Headless: the class rules in stats.gd and classes.gd (growth, multipliers, proficiency, armour, passives, class levels,
# aptitude). Run: godot --headless --path godot -s res://tests/classtest.gd
const Stats := preload("res://scripts/stats.gd")
const Classes := preload("res://scripts/classes.gd")
const Quests := preload("res://scripts/quests.gd")
const Gear := preload("res://scripts/gear.gd")
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

# the class trial's yeti (level 10) against a class-level-15 first class with its starter weapon and no armour, plain blows only: with the free
# points unspent (printed), and spent two to the attack stat and one to VIT a level (checked)
func yeti_at_15() -> void:
	var yk: Dictionary = load("res://scripts/monster.gd").KINDS.yeti
	var yeti = Stats.new(int(yk.lv), yk.st)
	for id in Classes.base_ids():
		for spend in [false, true]:
			var s = Stats.new(1, {})
			s.set_class(id)
			while s.class_level() < 15:
				s.gain_xp(10)
			var w: Dictionary = Gear.info(str(Gear.KIND_START[str(Classes.info(id).starter.weapon)]))
			s.weapon_kind = str(w.get("wk", ""))
			s.weapon_atk = float(w.get("atk", 0.0))
			s.gear_matk = float(w.get("matk", 0.0))
			var magic: bool = id == "mage"                 # (the others swing their weapon)
			if spend:
				var stat: String = "INT" if id == "mage" else "STR"
				var n: int = s.points / 3
				for i in n * 2:
					s.spend(stat)
				for i in n:
					s.spend("VIT")
				s.full()
			var hit: float = maxf(1.0, (s.matk() if magic else s.patk()) - (yeti.mdef() if magic else yeti.pdef()) * 0.5)
			var taken: float = maxf(1.0, yeti.patk() * float(yk.mult) - s.pdef() * 0.5)
			var need := ceili(yeti.max_hp() / hit)
			var lasts := ceili(s.max_hp() / taken)
			print("TRIAL  %-9s %s char L%d  hit %3.0f (yeti HP %d: %d blows)  yeti hits %3.0f (HP %d: %d blows)" % [id, "spent  " if spend else "unspent", s.level, hit, yeti.max_hp(), need, taken, s.max_hp(), lasts])
			if spend:
				check(need <= 20 and lasts >= 3, "%s can beat the trial's yeti at class level 15" % id)

func _initialize() -> void:
	var st := {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4}
	var mon = Stats.new(3, {})
	check(mon.proficiency() == 1.0 and mon.info().is_empty(), "monsters have no class")

	var w = Stats.new(1, st)
	w.set_class("wanderer")
	w.weapon_kind = "sword"
	check(is_equal_approx(w.proficiency(), Classes.WANDERER), "wanderer: reduced power with any weapon")
	var hp0: float = w.max_hp()

	var k = Stats.new(1, st)
	k.set_class("guardian", "A")
	check(k.base.VIT == 8, "aptitude A: +2 to the first main stat (VIT 6 -> 8)")
	check(k.max_hp() > hp0 * 1.3, "guardian: more HP (%d vs %d)" % [k.max_hp(), hp0])
	check(k.block_cost() < 1.0, "guardian: Bulwark makes blocking cheaper")
	k.weapon_kind = "sword"
	check(k.proficiency() == 1.0, "guardian: sword at full power")
	k.weapon_kind = "bow"
	check(is_equal_approx(k.proficiency(), Classes.OFF_CLASS), "guardian: bow at reduced power")
	k.hp = k.max_hp() * 0.1
	var lowhp: float = k.patk()
	k.hp = k.max_hp()
	check(lowhp > k.patk() * 1.2, "guardian keeps the Swordsman's Battle Spirit (inherited passive)")

	var m = Stats.new(1, st)
	m.set_class("mage")
	m.armor_weight = "heavy"
	check(m.over_armoured() and m.move_mult() < 1.0, "mage in heavy armour is slowed")
	m.armor_weight = "cloth"
	check(not m.over_armoured(), "mage in cloth is fine")
	check(m.max_mp() > Stats.new(1, st).max_mp() * 1.4, "mage: more MP")

	var r = Stats.new(1, st)
	r.set_class("swordsman")
	r.full()
	r.weapon_kind = "sword"
	var a_full: float = r.patk()
	r.hp = r.max_hp() * 0.1
	check(r.patk() > a_full * 1.2, "swordsman: Battle Spirit raises damage at low HP")
	var str0: int = r.base.STR
	var ups: int = r.gain_xp(500)
	check(ups > 0 and r.base.STR == str0 + 2 * ups, "swordsman growth: +2 STR per level (%d levels)" % ups)
	check(r.class_level() > 1, "swordsman class level rises with XP (Lv %d)" % r.class_level())
	r.set_class("mage")
	check(r.class_level() == 1 and r.class_levels.swordsman.lv > 1, "changing class keeps the old class level")
	r.set_class("swordsman")
	r.full()
	check(r.class_level() > 1, "returning to a class restores its level")

	# the appraisal crystal is purely random per seed: no sword bias, an A or better always, S rare, nudges of one step
	var ids: Array = Classes.base_ids()
	var any_s := 0
	var s_by := {}
	var all_in := true
	var all_a := true
	var N := 2000
	for sd in N:
		var ap := Classes.aptitude(sd * 7919 + 13)
		var best := 99
		var has_s := false
		for id in ids:
			var gi: int = Classes.GRADES.find(ap.get(id, ""))
			all_in = all_in and gi >= 0
			best = mini(best, gi)
			if gi == 0:
				has_s = true
				s_by[id] = int(s_by.get(id, 0)) + 1
		all_a = all_a and best <= 1
		any_s += 1 if has_s else 0
	check(all_in, "aptitude: every class has a grade S..F over %d seeds" % N)
	check(all_a, "aptitude: at least one class is A or better in every roll")
	var share := float(any_s) / N
	check(share >= 0.10 and share <= 0.25, "aptitude: about 1 in 6 characters has an S (%.1f%%)" % (share * 100.0))
	var a_by := {}
	for sd in N:
		var ap2 := Classes.aptitude(sd * 104729 + 5)
		for id in ids:
			if Classes.GRADES.find(ap2[id]) <= 1:
				a_by[id] = int(a_by.get(id, 0)) + 1
	var amean := 0.0
	for id in ids:
		amean += float(a_by.get(id, 0)) / ids.size()
	var a_ok := true
	for id in ids:
		a_ok = a_ok and absf(float(a_by.get(id, 0)) - amean) <= amean * 0.3
	print("A or better per class over %d seeds: %s" % [N, a_by])
	check(a_ok, "aptitude: every class gets A or better about equally often (within 30%% of the mean %.0f)" % amean)
	var smin := 99999
	var smax := 0
	for id in ids:
		smin = mini(smin, int(s_by.get(id, 0)))
		smax = maxi(smax, int(s_by.get(id, 0)))
	print("S per class over %d seeds: %s" % [N, s_by])
	check(smin > 0 and float(smax) <= float(smin) * 1.8, "aptitude: every class gets S about equally often (%d to %d), no sword bias" % [smin, smax])
	check(Classes.aptitude(4242) == Classes.aptitude(4242), "aptitude: the same seed gives the same grades")
	check(Classes.aptitude(4242) != Classes.aptitude(4243) or Classes.aptitude(4242) != Classes.aptitude(4244), "aptitude: different seeds differ")
	var nudge_ok := true
	for sd in 300:
		var base_ap := Classes.aptitude(sd)
		for id in ids:
			for dn in [-3, -1, 1, 3]:
				var np := Classes.aptitude(sd, {id: dn})
				var d: int = absi(Classes.GRADES.find(np[id]) - Classes.GRADES.find(base_ap[id]))
				if d > 1 and np[id] != "A" and base_ap[id] != "A":   # (the always-an-A rule may lift the best class to A, or leave it there)
					nudge_ok = false
	check(nudge_ok, "aptitude: a nudge moves a grade by one step at most")
	# the tree: six first classes, two upgrades each, a master for each upgrade
	check(Classes.base_ids().size() == 6, "six first classes (%s)" % ", ".join(Classes.base_ids()))
	var n2 := 0
	var n3 := 0
	for id in Classes.base_ids():
		var c: Dictionary = Classes.info(id)
		check(c.branches.size() == 2, "%s has two upgrades" % c.name)
		for b in c.branches:
			var cb: Dictionary = Classes.info(b)
			check(cb.tier == 2 and cb.from == id and cb.branches.size() == 1, "%s -> %s" % [c.name, cb.name])
			n2 += 1
			for mid in cb.branches:
				var cm: Dictionary = Classes.info(mid)
				check(cm.tier == 3 and cm.from == b and cm.arts.size() == 3, "  %s -> %s" % [cb.name, cm.name])
				n3 += 1
	check(n2 == 12 and n3 == 12, "12 upgrades, 12 masters")
	check(Classes.lineage("grandmaster") == ["acolyte", "monk", "grandmaster"], "lineage: Acolyte > Monk > Grandmaster")
	var gm = Stats.new(1, st)
	gm.set_class("grandmaster")
	check(gm.has_passive("blessing") and gm.has_passive("flow") and gm.has_passive("mastery"), "a Grandmaster has Blessing, Flow and Mastery")
	check(Classes.promote_level("swordsman") == 15 and Classes.promote_level("knight") == 30, "upgrade at class level 15, master at 30")
	check(int(Quests.def("trial_adv").min_class_level) == int(Classes.ADVANCED_REQ.level), "the trial on the board opens at the same level")
	# promotion gates (M4.4a): level, rank and the trial; tier 2 -> 3 needs rank B
	check(Classes.ADVANCED_REQ.rank == "D" and Classes.ADVANCED_REQ.trial == "trial_adv" and Classes.MASTER_REQ.rank == "B" and not Classes.MASTER_REQ.has("trial"), "the gates are data: D + trial, then B")
	var done := {"done": {"trial_adv": 1}}
	var none := {"done": {}}
	check(Classes.unmet_requirement("swordsman", 15, "F", done) == "An upgrade needs rank D.", "rank F, level 15, trial done: refused with the rank reason")
	check(Classes.unmet_requirement("swordsman", 15, "E", done) == "An upgrade needs rank D.", "rank E: the same")
	check(Classes.unmet_requirement("swordsman", 15, "", done) == "An upgrade needs rank D.", "unregistered: the same")
	check(Classes.unmet_requirement("swordsman", 15, "D", none) == "First pass your class trial: Corwin at The Sleeping Slime.", "rank D, level 15, trial not done: a class with a chain names its mentor")
	check(Classes.unmet_requirement("archer", 15, "D", none) == "First pass the class trial on the board.", "...and a class without one points at the board")
	check(Classes.unmet_requirement("swordsman", 14, "S", done) == "An upgrade needs class level 15.", "class level 14: the level reason comes first")
	check(Classes.unmet_requirement("swordsman", 15, "D", done) == "" and Classes.unmet_requirement("swordsman", 35, "S", done) == "", "all met: open")
	check(Classes.unmet_requirement("knight", 30, "A", none) == "" and Classes.unmet_requirement("knight", 30, "B", none) == "", "tier 2 -> 3 at rank B or more, no trial needed")
	check(Classes.unmet_requirement("knight", 30, "C", done) == "An upgrade needs rank B.", "tier 2 -> 3 below B: refused")
	check(Classes.unmet_requirement("knight", 29, "B", done) == "An upgrade needs class level 30.", "tier 2 -> 3 below class level 30: refused")
	check(Classes.unmet_requirement("grandmaster", 99, "S", done) == "" and Classes.unmet_requirement("wanderer", 99, "S", done) == "", "masters and the Wanderer have no next step: nothing unmet")
	var rows: Array = Classes.promotion_rows("swordsman", 15, "E", none)
	check(rows.size() == 3 and rows[0].key == "level" and rows[0].ok and rows[1].key == "rank" and not rows[1].ok and rows[2].key == "trial" and not rows[2].ok, "rows: level ticked, rank and trial crossed")
	check(Classes.promotion_rows("knight", 30, "B", none).size() == 2, "tier 2 has two rows (no trial)")
	yeti_at_15()
	print("classtest: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
