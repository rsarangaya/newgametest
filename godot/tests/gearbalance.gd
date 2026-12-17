extends SceneTree
# Headless: the gear balance table. For a Swordsman (heavy armour, sword and shield) and a Mage (cloth, staff, Fire Bolt) at levels 1, 5 and
# 10: with bare hands, with the starter gear (the class's weapon and the guild's tier-1 set) and with the best gear wearable at that level,
# against a same-level wolf, goblin and skeleton (monster.gd's stats): expected hits to kill, seconds to kill (a hit every 0.5 s) and the
# number of hits it takes them to kill the player. Expected values (average roll, crits counted, no resistances).
# Run: godot --headless --path godot --quit-after 600 -s res://tests/gearbalance.gd
const Stats := preload("res://scripts/stats.gd")
const Gear := preload("res://scripts/gear.gd")
const Equipment := preload("res://scripts/equipment.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Classes := preload("res://scripts/classes.gd")
const Monster := preload("res://scripts/monster.gd")

func _initialize() -> void:
	for spec in [["swordsman", 1.0, "slash"], ["mage", 2.2, "fire"]]:
		print("")
		print("%s: %s (a hit with power x%.1f); a monster of the same level, its hits at its own power" % [str(spec[0]).capitalize(), "sword combo hit" if spec[0] == "swordsman" else "Fire Bolt", spec[1]])
		print("%-3s %-9s | %-7s | %-26s | %-26s | %-26s" % ["Lv", "gear", "ATK/DEF", "wolf: hits, sec, they need", "goblin: hits, sec, they need", "skeleton: hits, sec, they need"])
		for lv in [1, 5, 10]:
			var rows := {}
			for g in ["bare", "starter", "best"]:
				var st = _player(str(spec[0]), lv, g)
				var line := "%-3d %-9s | %3d/%-3d | " % [lv, g, int(round(st.matk() if spec[0] == "mage" else st.patk())), int(round(st.pdef()))]
				for mk in ["wolf", "goblin", "skeleton"]:
					var ms = Stats.new(lv, Monster.KINDS[mk].st)
					var mult: float = float(Monster.KINDS[mk].mult)
					var mhp: float = ms.max_hp()
					var atk: float = st.matk() if spec[0] == "mage" else st.patk()
					var def: float = ms.mdef() if spec[0] == "mage" else ms.pdef()
					var dmg: float = maxf(1.0, atk * float(spec[1]) * st.proficiency() - def * 0.5) * (1.0 + st.crit() * 0.6)
					var hurt: float = maxf(1.0, ms.patk() * mult - st.pdef() * 0.5) * (1.0 + ms.crit() * 0.6)
					line += "%5.1f %5.1fs %5.1f   | " % [mhp / dmg, mhp / dmg * 0.5, st.max_hp() / hurt]
				print(line)
	print("")
	print("What the best gear is, per level:")
	for cls in ["swordsman", "mage"]:
		for lv in [1, 5, 10]:
			var eq := _best(cls, lv)
			print("  %s Lv%d: %s" % [cls, lv, ", ".join(eq.worn())])
	quit(0)

# a player of this class and level: base stats 6/6/6/5/4/4/4 plus the class's growth and 3 free points a level (two to the first main stat, one to the second)
func _player(cls: String, lv: int, gear: String):
	var st = Stats.new(lv, {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4})
	st.set_class(cls)
	var main: Array = Classes.info(cls).main
	for i in lv - 1:
		for k in Classes.info(cls).growth:
			st.base[k] += int(Classes.info(cls).growth[k])
		st.base[main[0]] += 2
		st.base[main[1]] += 1
	var eq := Equipment.new()
	var inv := Inventory.new()
	if gear == "starter":
		eq.class_change(inv, cls)
		var wt: String = Gear.GIFT.get(cls, "light")
		for id in Gear.set_ids(wt, 1):
			eq.slots[Gear.slot_of(id)] = id
	elif gear == "best":
		eq = _best(cls, lv)
	var t: Dictionary = eq.totals()
	st.weapon_kind = eq.weapon_kind()
	st.weapon_atk = float(t.atk)
	st.armor = float(t.def)
	st.armor_weight = str(t.weight)
	st.gear_matk = float(t.matk)
	st.gear_mdef = float(t.mdef)
	st.gear_hp = float(t.hp)
	st.gear_mp = float(t.mp)
	st.gear_crit = float(t.crit)
	st.full()
	return st

func _score(id: String) -> float:
	var s: Dictionary = Gear.stats(id)
	return float(s.get("atk", 0)) + float(s.get("matk", 0)) + 2.0 * float(s.get("def", 0)) + 0.3 * float(s.get("mdef", 0)) + 0.1 * float(s.get("hp", 0)) + 0.1 * float(s.get("mp", 0)) + 100.0 * float(s.get("crit", 0))

# the best gear a class of this level may wear without a penalty: its weapon kinds, shield, armour up to its weight
func _best(cls: String, lv: int) -> Equipment:
	var eq := Equipment.new()
	var ci: Dictionary = Classes.info(cls)
	var inv := Inventory.new()
	eq.class_change(inv, cls)
	var best := {}
	var acc: Array = []
	for id in Gear.all_ids():
		var d: Dictionary = Gear.info(id)
		if int(d.lv) > lv:
			continue
		var slot: String = d.slot
		if slot == "main":
			if not (ci.weapons as Array).has(d.wk) or (cls == "swordsman" and Gear.is_two(id)):
				continue
			if best.has("main") and _score(id) <= _score(str(best.main)):
				continue
			best["main"] = id
		elif slot == "off":
			if not (ci.weapons as Array).has("shield") and cls != "swordsman":
				continue
			if best.has("off") and _score(id) <= _score(str(best.off)):
				continue
			best["off"] = id
		elif slot == "acc":
			acc.append(id)
		else:
			if d.has("wt") and Classes.heavier(str(d.wt), str(ci.armour)):
				continue
			if best.has(slot) and _score(id) <= _score(str(best[slot])):
				continue
			best[slot] = id
	for slot in best:
		eq.slots[slot] = best[slot]
	acc.sort_custom(func(a, b): return _score(a) > _score(b))
	for i in mini(2, acc.size()):
		eq.slots["acc%d" % (i + 1)] = acc[i]
	return eq
