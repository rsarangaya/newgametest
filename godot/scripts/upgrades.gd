extends RefCounted
# The smith's upgrades as data (PLANS.md "Shops, Economy"): every number in one place, no preloads, so gear.gd can use it. A piece goes
# from +0 to +5 for gold and monster materials, one level at a time, and it never fails. The raised piece is the same id with "+N" on
# the end ("steel_sword+2", gear.gd); what it costs, what it gains and what it is worth are decided here; the window is shopview.gd and
# the glue that knows the item tables is shops.gd (upgrade_cost).

const MAX := 5                            # the highest level
const PCT := 0.06                         # each level adds this share of the piece's own stats (so +5 is +30%)
const GOLD_SHARE := 0.25                  # gold for level n: n x this x the base piece's buy price...
const GOLD_ROUND := 5                     # ...rounded up to this many gold
const VALUE_SHARE := 0.25                 # what a raised piece is worth: the base value plus this share of all the gold spent on it

# Rounding: 6% of a small stat is under a whole point, so a stat whose base is under FINE_BELOW (in the unit it is shown in; a crit chance
# in percent) is rounded to a tenth (a crit chance to 0.1%), the rest to whole points. That alone makes every level show for nearly every
# piece. The main stat (see main_stat) also never falls, gains at least one step on every second level (+2, +4) and, when a level would
# change nothing the player can see, one step on that level. (Read as "1 point" rather than "one step", the second-level rule lifts a small
# piece far past the next better one: a linen hood 0.5 -> 2.5; tests/upgradetable.gd prints both.)
const FINE_BELOW := 17.0
const STEP_FINE := 0.1
const STEP_FINE_CRIT := 0.001
const STEP_WHOLE := 1.0
const STEP_WHOLE_CRIT := 0.01

# which materials a piece takes, by its gear.gd tags (the first tag that is listed here decides)
const GROUP_OF := {"sword": "blade", "greatsword": "blade", "axe": "blade", "battleaxe": "blade", "dagger": "blade",
	"mace": "blunt", "shield": "blunt", "heavy": "blunt", "medium": "blunt",
	"bow": "hunter", "shortbow": "hunter", "whip": "hunter", "gauntlets": "hunter", "light": "hunter", "cloak": "hunter",
	"staff": "caster", "wand": "caster", "tome": "caster", "cloth": "caster", "accessory": "caster"}
const GROUP_NAMES := {"blade": "blades, axes and daggers", "blunt": "maces, shields, medium and heavy armour", "hunter": "bows, whips, wraps, light armour and cloaks",
	"caster": "staves, wands, tomes, cloth and charms"}

# the materials for each level of each group: [[item id, count], ...]. "stone" is the magic stone for the piece's level (Items.stone_for)
# and "core" is a slime core.
const RECIPES := {
	"blade": [
		[["rusty_blade", 2]],
		[["rusty_blade", 3]],
		[["rusty_blade", 4], ["wolf_fang", 3]],
		[["rusty_blade", 5], ["wolf_fang", 4], ["stone", 1]],
		[["rusty_blade", 6], ["wolf_fang", 6], ["stone", 2], ["slime_core", 1]],
	],
	"blunt": [
		[["club_scrap", 2], ["old_bone", 3]],
		[["club_scrap", 3], ["old_bone", 4]],
		[["old_bone", 8], ["skull_shard", 4]],
		[["old_bone", 10], ["skull_shard", 6], ["stone", 1]],
		[["old_bone", 12], ["skull_shard", 9], ["stone", 2], ["slime_core", 1]],
	],
	"hunter": [
		[["wolf_pelt", 4]],
		[["wolf_pelt", 6]],
		[["wolf_pelt", 8], ["wolf_fang", 11]],
		[["wolf_pelt", 10], ["wolf_fang", 14], ["stone", 1]],
		[["wolf_pelt", 12], ["wolf_fang", 18], ["stone", 2], ["slime_core", 1]],
	],
	"caster": [
		[["slime_jelly", 3], ["bat_wing", 3]],
		[["slime_jelly", 6], ["bat_wing", 6]],
		[["slime_jelly", 8], ["bat_wing", 8], ["stone", 2]],
		[["slime_jelly", 10], ["bat_wing", 10], ["stone", 3]],
		[["slime_jelly", 14], ["bat_wing", 14], ["stone", 4], ["slime_core", 1]],
	],
}

# ---------- the group, the gold, the value ----------

static func group_of(tags: Array) -> String:
	for t in tags:
		if GROUP_OF.has(str(t)):
			return str(GROUP_OF[str(t)])
	return ""

# the materials for level n (1 to MAX): item id -> count, with the stone and core named
static func mats(group: String, n: int, stone: String) -> Dictionary:
	var out := {}
	if not RECIPES.has(group) or n < 1 or n > MAX:
		return out
	for e in RECIPES[group][n - 1]:
		var id: String = stone if e[0] == "stone" else str(e[0])
		out[id] = int(out.get(id, 0)) + int(e[1])
	return out

# the gold for level n of a piece whose base buys for `buy` G
static func gold(buy: int, n: int) -> int:
	if n < 1 or n > MAX:
		return 0
	var g: float = float(n) * GOLD_SHARE * float(buy)
	return int(ceil(g / float(GOLD_ROUND) - 0.0001)) * GOLD_ROUND

# all the gold spent to reach level n
static func gold_total(buy: int, n: int) -> int:
	var t := 0
	for i in range(1, n + 1):
		t += gold(buy, i)
	return t

# what a piece at level n is worth: its base value plus a share of the gold spent (so buy, raise and sell never makes money)
static func value(base_value: int, buy: int, n: int) -> int:
	return base_value + int(round(float(gold_total(buy, n)) * VALUE_SHARE))

# ---------- the stats ----------

# the stat that has to keep climbing: attack or magic for a weapon, defence (else magic defence) for armour and shields, the largest for the rest
static func main_stat(base: Dictionary, slot: String) -> String:
	if base.is_empty():
		return ""
	if slot == "main":
		return "atk" if base.has("atk") else ("matk" if base.has("matk") else _largest(base))
	if slot in ["off", "head", "body", "hands", "feet"]:
		return "def" if base.has("def") else ("mdef" if base.has("mdef") else _largest(base))
	return _largest(base)

static func _largest(base: Dictionary) -> String:
	var best := ""
	var bv := -1.0
	for k in base:
		var v: float = float(base[k]) * (100.0 if k == "crit" else 1.0)         # a crit chance is shown in percent
		if v > bv:
			bv = v
			best = str(k)
	return best

# the step a stat is rounded to, from its base value
static func step(k: String, base: float) -> float:
	var crit: bool = k == "crit"
	if absf(base) * (100.0 if crit else 1.0) < FINE_BELOW:
		return STEP_FINE_CRIT if crit else STEP_FINE
	return STEP_WHOLE_CRIT if crit else STEP_WHOLE

static func _snap(k: String, v: float, base: float) -> float:
	return snappedf(v, step(k, base))

# the stats of a piece at level n (0 to MAX) from the base piece's: 6% of each a level, rounded to its step; no stat ever falls. A level that
# would show nothing new gives the main stat one step, and the main stat gains at least one on every second level.
static func stats(base: Dictionary, n: int, slot: String) -> Dictionary:
	n = clampi(n, 0, MAX)
	var main := main_stat(base, slot)
	var lv: Array = [base.duplicate()]
	for i in range(1, n + 1):
		var prev: Dictionary = lv[i - 1]
		var cur := {}
		for k in base:
			cur[k] = maxf(_snap(str(k), float(base[k]) * (1.0 + PCT * float(i)), float(base[k])), float(prev[k]))
		if main != "":
			if i % 2 == 0:
				cur[main] = maxf(float(cur[main]), float((lv[i - 2] as Dictionary)[main]) + step(main, float(base[main])))
			if cur == prev:
				cur[main] = float(cur[main]) + step(main, float(base[main]))
		lv.append(cur)
	var out := {}
	for k in base:
		out[k] = _snap(str(k), float((lv[n] as Dictionary)[k]), float(base[k]))
	return out
