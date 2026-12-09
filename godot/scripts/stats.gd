extends RefCounted
# RPG stats for the player and monsters: primary stats, level and XP, HP/MP/stamina, derived values, resistances and the damage
# formula. Damage types: physical slash/pierce/blunt and magic fire/ice/lightning/wind/earth/light/dark (see PLANS.md).

const PRIMARY := ["STR", "VIT", "AGI", "DEX", "INT", "MND", "LUK"]
const TYPES := ["slash", "pierce", "blunt", "fire", "ice", "lightning", "wind", "earth", "light", "dark"]
const MAGIC := ["fire", "ice", "lightning", "wind", "earth", "light", "dark"]

var level := 1
var xp := 0
var points := 0                       # unspent stat points
var base := {"STR": 5, "VIT": 5, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5}
var resist := {}                      # type -> fraction (0.3 = takes 30% less; negative = weakness)
var weapon_atk := 0.0
var armor := 0.0
var hp := 0.0
var mp := 0.0
var sp := 0.0                         # stamina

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

func max_hp() -> float: return 60.0 + base.VIT * 12.0 + level * 8.0
func max_mp() -> float: return 20.0 + base.INT * 8.0 + base.MND * 3.0
func max_sp() -> float: return 80.0 + base.AGI * 4.0
func patk() -> float: return 4.0 + base.STR * 2.2 + weapon_atk + level
func matk() -> float: return 4.0 + base.INT * 2.4 + level
func pdef() -> float: return base.VIT * 1.2 + armor
func mdef() -> float: return base.MND * 1.4
func crit() -> float: return 0.05 + base.DEX * 0.004 + base.LUK * 0.002
func xp_next() -> int: return int(30.0 * pow(level, 1.55))

# damage dealt by `attacker` with power multiplier `mult` of `type`; returns [amount, crit]
static func roll(attacker, defender, mult: float, type: String) -> Array:
	var magic := MAGIC.has(type)
	var atk: float = attacker.matk() if magic else attacker.patk()
	var def: float = defender.mdef() if magic else defender.pdef()
	var dmg := maxf(1.0, atk * mult * randf_range(0.9, 1.1) - def * 0.5)
	dmg *= 1.0 - float(defender.resist.get(type, 0.0))
	var c := randf() < float(attacker.crit())
	if c:
		dmg *= 1.6
	return [maxf(1.0, round(dmg)), c]

# returns the number of levels gained
func gain_xp(n: int) -> int:
	xp += n
	var ups := 0
	while xp >= xp_next():
		xp -= xp_next()
		level += 1
		points += 3
		ups += 1
	if ups > 0:
		full()
	return ups

func regen(dt: float, fighting: bool) -> void:
	sp = minf(max_sp(), sp + dt * (18.0 if fighting else 30.0))
	mp = minf(max_mp(), mp + dt * (0.6 + base.MND * 0.08))
	if not fighting:
		hp = minf(max_hp(), hp + dt * (1.0 + base.VIT * 0.15))
