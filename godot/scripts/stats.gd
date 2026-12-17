extends RefCounted
# RPG stats for the player and monsters: primary stats, level and XP, HP/MP/stamina, derived values, resistances and the damage
# formula. Damage types: physical slash/pierce/blunt and magic fire/ice/lightning/wind/earth/light/dark (see PLANS.md).
# The class (classes.gd) adds growth per level, HP/MP/stamina multipliers, weapon proficiency, armour weight and the stat
# passives. Monsters have no class (cls == ""), so none of that applies to them.

const Classes := preload("res://scripts/classes.gd")
const PRIMARY := ["STR", "VIT", "AGI", "DEX", "INT", "MND", "LUK"]
const TYPES := ["slash", "pierce", "blunt", "fire", "ice", "lightning", "wind", "earth", "light", "dark"]
const MAGIC := ["fire", "ice", "lightning", "wind", "earth", "light", "dark"]

var level := 1
var xp := 0
var points := 0                       # unspent stat points
var base := {"STR": 5, "VIT": 5, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5}
var resist := {}                      # type -> fraction (0.3 = takes 30% less; negative = weakness)
var weapon_atk := 0.0                 # attack from the gear worn (player.gd refresh_gear): the weapon and anything else with +attack
var gear_matk := 0.0                  # the rest of what gear adds (monsters wear none)
var gear_mdef := 0.0
var gear_hp := 0.0
var gear_mp := 0.0
var gear_crit := 0.0
var weapon_kind := ""                 # "sword", "bow"... checked against the class's proficiencies
var armor := 0.0
var armor_weight := "cloth"           # cloth, light, medium, heavy
var hp := 0.0
var mp := 0.0
var sp := 0.0                         # stamina

var cls := ""                         # class id; "" = no class (monsters); the player starts as "wanderer"
var atk_buff := 1.0                    # War Cry and the like (player.gd times them)
var def_buff := 1.0                    # Rally
var class_levels := {}                # class id -> {"lv": n, "xp": n}: each class keeps its own level (tier requirements)

func _init(lv := 1, stats := {}) -> void:
	level = lv
	for k in stats:
		base[k] = stats[k]
	for t in TYPES:
		resist[t] = resist.get(t, 0.0)
	full()

func full() -> void:
	hp = max_hp()
	mp = max_mp()
	sp = max_sp()

func info() -> Dictionary:
	return Classes.info(cls) if cls != "" else {}

func _mult(k: String) -> float:
	return float(info().get(k, 1.0))

func passive() -> String:
	return str(info().get("passive", {}).get("id", ""))

# a passive of this class or of any class before it in its line (a Monk keeps the Acolyte's Blessing)
func has_passive(id: String) -> bool:
	if cls == "":
		return false
	for c in Classes.lineage(cls):
		if str(Classes.info(c).get("passive", {}).get("id", "")) == id:
			return true
	return false
func _mastery() -> float: return 1.1 if has_passive("mastery") else 1.0

func max_hp() -> float: return (60.0 + base.VIT * 12.0 + level * 8.0) * _mult("hp") * _mastery() + gear_hp
func max_mp() -> float: return (20.0 + base.INT * 8.0 + base.MND * 3.0) * _mult("mp") + gear_mp
func max_sp() -> float: return (80.0 + base.AGI * 4.0) * _mult("sp")
func patk() -> float:
	var a: float = (4.0 + base.STR * 2.2 + weapon_atk + level) * atk_buff
	if has_passive("valor"):                                     # Knight
		a *= 1.15
	a *= _mastery()
	if has_passive("battle_spirit") and max_hp() > 0.0:          # Swordsman line: up to +30% as HP falls
		a *= 1.0 + 0.3 * (1.0 - clampf(hp / max_hp(), 0.0, 1.0))
	return a
func matk() -> float: return (4.0 + base.INT * 2.4 + gear_matk + level) * (1.15 if has_passive("spell_mastery") else 1.0) * _mastery()
func pdef() -> float: return (base.VIT * 1.2 + armor) * def_buff
func mdef() -> float: return base.MND * 1.4 + gear_mdef
func crit() -> float:
	var c: float = 0.05 + base.DEX * 0.004 + base.LUK * 0.002 + gear_crit
	for k in [["hawk_eye", 0.05], ["shadow_step", 0.03], ["keen_eye", 0.05], ["lethal", 0.05]]:
		if has_passive(k[0]):
			c += k[1]
	return c
func xp_next() -> int: return int(30.0 * pow(level, 1.55))

# damage multiplier for the weapon in hand: full power with a class weapon, reduced otherwise
func proficiency() -> float:
	if cls == "":
		return 1.0
	if cls == "wanderer":
		return Classes.WANDERER
	return 1.0 if weapon_kind == "" or info().weapons.has(weapon_kind) else Classes.OFF_CLASS

# armour heavier than the class allows: slower movement and stamina regen
func over_armoured() -> bool:
	return cls != "" and Classes.heavier(armor_weight, str(info().get("armour", "heavy")))
func move_mult() -> float: return 0.9 if over_armoured() else 1.0
func block_cost() -> float: return 0.6 if has_passive("guardian") else 1.0
func heal_mult() -> float: return (1.2 if has_passive("blessing") else 1.0) * (1.2 if has_passive("devotion") else 1.0)
func mp_cost() -> float: return 0.8 if has_passive("insight") else 1.0
func gold_mult() -> float: return 1.25 if has_passive("plunder") else 1.0

# damage dealt by `attacker` with power multiplier `mult` of `type`; returns [amount, crit]
static func roll(attacker, defender, mult: float, type: String) -> Array:
	var magic := MAGIC.has(type)
	var atk: float = attacker.matk() if magic else attacker.patk()
	var def: float = defender.mdef() if magic else defender.pdef()
	var dmg := maxf(1.0, atk * mult * attacker.proficiency() * randf_range(0.9, 1.1) - def * 0.5)
	dmg *= 1.0 - float(defender.resist.get(type, 0.0))
	var c := randf() < float(attacker.crit())
	if c:
		dmg *= 1.6
	return [maxf(1.0, round(dmg)), c]

# Take a class (at the guild). `grade` is the appraisal grade: S or A gives +2 to the class's first main stat.
# Growth already gained stays; stat points are never refunded (PLANS.md "Changing class").
func set_class(id: String, grade := "") -> void:
	cls = id
	if not class_levels.has(id):
		class_levels[id] = {"lv": 1, "xp": 0}
		var main: Array = info().get("main", [])
		if (grade == "S" or grade == "A") and main.size() > 0:
			base[main[0]] += 2
	hp = minf(hp, max_hp())
	mp = minf(mp, max_mp())
	sp = minf(sp, max_sp())

func class_level() -> int:
	return int(class_levels.get(cls, {}).get("lv", 0))

# returns the number of levels gained; the current class gains the same XP towards its own level
func gain_xp(n: int) -> int:
	xp += n
	var ups := 0
	while xp >= xp_next():
		xp -= xp_next()
		level += 1
		points += 3
		var g: Dictionary = info().get("growth", {})
		for k in g:
			base[k] += int(g[k])
		ups += 1
	if class_levels.has(cls):
		var c: Dictionary = class_levels[cls]
		c.xp += n
		while c.xp >= int(30.0 * pow(c.lv, 1.55)):
			c.xp -= int(30.0 * pow(c.lv, 1.55))
			c.lv += 1
	if ups > 0:
		full()
	return ups

func regen(dt: float, fighting: bool) -> void:
	var sp_rate := (18.0 if fighting else 30.0) * (0.7 if over_armoured() else 1.0) * (1.3 if has_passive("rhythm") else 1.0)
	sp = minf(max_sp(), sp + dt * sp_rate)
	mp = minf(max_mp(), mp + dt * (0.6 + base.MND * 0.08) * (1.6 if has_passive("mana_flow") else 1.0))
	if not fighting:
		hp = minf(max_hp(), hp + dt * (1.0 + base.VIT * 0.15))
