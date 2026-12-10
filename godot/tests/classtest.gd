extends SceneTree
# Headless: the class rules in stats.gd and classes.gd (growth, multipliers, proficiency, armour, passives, class levels,
# aptitude). Run: godot --headless --path godot -s res://tests/classtest.gd
const Stats := preload("res://scripts/stats.gd")
const Classes := preload("res://scripts/classes.gd")
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1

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

	var apt := Classes.aptitude(Stats.new(1, {"STR": 9, "VIT": 7, "AGI": 4, "DEX": 4, "INT": 3, "MND": 3, "LUK": 4}), {"hits": 60, "kills": 12})
	print("aptitude (strong, sword-heavy): ", apt)
	check(Classes.GRADES.find(apt.swordsman) < Classes.GRADES.find(apt.mage), "a strong sword fighter rates Swordsman above Mage")
	var apt2 := Classes.aptitude(Stats.new(1, {"STR": 4, "VIT": 4, "AGI": 8, "DEX": 6, "INT": 4, "MND": 4, "LUK": 6}), {"dodges": 40, "slides": 30})
	print("aptitude (nimble, dodgy): ", apt2)
	check(Classes.GRADES.find(apt2.thief) < Classes.GRADES.find(apt2.swordsman), "a nimble dodger rates Thief above Swordsman")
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
	check(Classes.promote_level("swordsman") == 20 and Classes.promote_level("knight") == 40, "upgrade at class level 20, master at 40")
	print("classtest: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
