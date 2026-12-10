extends RefCounted
# The class data (PLANS.md "Classes"). New classes are data, not code: stats.gd reads growth, multipliers, proficiency, armour
# and passive from here; the guild registration (appraisal crystal) reads aptitude from here.
#
# growth:    stat points added automatically per level, on top of the 3 free points
# hp/mp/sp:  multipliers on max HP, MP and stamina
# weapons:   kinds used at full power (others hit at OFF_CLASS power and without arts); Wanderer uses everything at WANDERER power
# armour:    the heaviest armour worn without penalty (cloth < light < medium < heavy)
# passive:   id (stats.gd implements the stat ones), name, text
# arts:      signature arts (first skills); branches: the two tier-2 classes; starter: kit given at registration
# apt:       how the appraisal crystal scores aptitude: stat weights and play counters (see aptitude())

const OFF_CLASS := 0.7
const WANDERER := 0.85
const ARMOUR := ["cloth", "light", "medium", "heavy"]
const GRADES := ["S", "A", "B", "C", "D", "E", "F"]

const BASE := {
	"wanderer": {"name": "Wanderer", "tier": 0, "role": "No class yet", "main": [], "growth": {},
		"hp": 1.0, "mp": 1.0, "sp": 1.0, "weapons": [], "armour": "heavy",
		"passive": {"id": "", "name": "-", "text": "Any weapon at reduced power, no arts. Register at a guild to choose a class."},
		"arts": [], "branches": [], "starter": {"weapon": "sword"}},
	"warrior": {"name": "Warrior", "tier": 1, "role": "Melee damage", "main": ["STR", "VIT"], "growth": {"STR": 2, "VIT": 1},
		"hp": 1.2, "mp": 0.6, "sp": 1.1, "weapons": ["sword", "greatsword", "axe", "battleaxe"], "armour": "heavy",
		"passive": {"id": "battle_spirit", "name": "Battle Spirit", "text": "Damage rises as HP falls (up to +30%)."},
		"arts": ["Power Slash", "Whirlwind", "War Cry"], "branches": ["berserker", "weapon_master"],
		"starter": {"weapon": "sword", "outfit": "warrior"},
		"apt": {"stats": {"STR": 2.0, "VIT": 1.0}, "play": {"hits": 1.0, "kills": 1.0}}},
	"knight": {"name": "Knight", "tier": 1, "role": "Defender", "main": ["VIT", "STR"], "growth": {"VIT": 2, "STR": 1},
		"hp": 1.35, "mp": 0.6, "sp": 1.0, "weapons": ["sword", "spear", "mace", "shield"], "armour": "heavy",
		"passive": {"id": "guardian", "name": "Guardian", "text": "Blocking costs 40% less stamina; taunts pull enemies."},
		"arts": ["Shield Bash", "Parry Counter", "Rally"], "branches": ["paladin", "guardian"],
		"starter": {"weapon": "sword", "offhand": "shield", "outfit": "knight"},
		"apt": {"stats": {"VIT": 2.0, "STR": 1.0}, "play": {"hits": 0.6, "blocks": 1.5}}},
	"ranger": {"name": "Ranger", "tier": 1, "role": "Ranged", "main": ["DEX", "AGI"], "growth": {"DEX": 2, "AGI": 1},
		"hp": 0.95, "mp": 0.8, "sp": 1.1, "weapons": ["bow", "crossbow", "dagger"], "armour": "light",
		"passive": {"id": "hawk_eye", "name": "Hawk Eye", "text": "+5% crit chance (more on aimed shots); see further."},
		"arts": ["Charged Shot", "Multishot", "Trap"], "branches": ["sniper", "hunter"],
		"starter": {"weapon": "dagger", "offhand": "bow", "outfit": "ranger"},
		"apt": {"stats": {"DEX": 2.0, "AGI": 1.0}, "play": {"distance": 1.0}}},
	"mage": {"name": "Mage", "tier": 1, "role": "Elemental magic", "main": ["INT", "MND"], "growth": {"INT": 2, "MND": 1},
		"hp": 0.8, "mp": 1.5, "sp": 0.85, "weapons": ["staff", "wand", "tome"], "armour": "cloth",
		"passive": {"id": "mana_flow", "name": "Mana Flow", "text": "MP regenerates 60% faster."},
		"arts": ["Fire Bolt", "Ice Lance", "Thunder"], "branches": ["elementalist", "sorcerer"],
		"starter": {"weapon": "staff", "outfit": "mage"},
		"apt": {"stats": {"INT": 2.0, "MND": 1.0}, "play": {"spells": 1.5}}},
	"cleric": {"name": "Cleric", "tier": 1, "role": "Healer, holy", "main": ["MND", "VIT"], "growth": {"MND": 2, "VIT": 1},
		"hp": 1.0, "mp": 1.3, "sp": 0.9, "weapons": ["mace", "staff", "shield"], "armour": "medium",
		"passive": {"id": "blessing", "name": "Blessing", "text": "Healing is 20% stronger and also cleanses."},
		"arts": ["Heal", "Barrier", "Holy Smite"], "branches": ["priest", "inquisitor"],
		"starter": {"weapon": "mace", "offhand": "buckler", "outfit": "cleric"},
		"apt": {"stats": {"MND": 2.0, "VIT": 1.0}, "play": {"spells": 0.8, "talks": 1.0}}},
	"rogue": {"name": "Rogue", "tier": 1, "role": "Crits, stealth", "main": ["AGI", "LUK", "DEX"], "growth": {"AGI": 1, "LUK": 1, "DEX": 1},
		"hp": 0.9, "mp": 0.8, "sp": 1.2, "weapons": ["dagger", "dual_daggers", "shortbow"], "armour": "light",
		"passive": {"id": "shadow_step", "name": "Shadow Step", "text": "+3% crit chance, backstabs always crit; better drops."},
		"arts": ["Backstab", "Smoke Bomb", "Steal"], "branches": ["assassin", "treasure_hunter"],
		"starter": {"weapon": "dagger", "outfit": "rogue"},
		"apt": {"stats": {"AGI": 1.2, "LUK": 1.0, "DEX": 0.8}, "play": {"dodges": 1.2, "slides": 0.6}}},
	"monk": {"name": "Monk", "tier": 1, "role": "Unarmed combos", "main": ["AGI", "STR"], "growth": {"AGI": 2, "STR": 1},
		"hp": 1.05, "mp": 0.8, "sp": 1.25, "weapons": ["fists", "gauntlets", "staff"], "armour": "light",
		"passive": {"id": "flow", "name": "Flow", "text": "Chained hits build attack speed."},
		"arts": ["Rush Combo", "Ki Blast", "Counter Stance"], "branches": ["martial_master", "ki_sage"],
		"starter": {"weapon": "gauntlets", "outfit": "monk"},
		"apt": {"stats": {"AGI": 2.0, "STR": 1.0}, "play": {"dodges": 1.0, "hits": 0.6, "climbs": 0.6}}},
	"tamer": {"name": "Tamer", "tier": 1, "role": "Monster partner", "main": ["LUK", "MND"], "growth": {"LUK": 2, "MND": 1},
		"hp": 0.95, "mp": 1.0, "sp": 1.0, "weapons": ["whip", "shortbow", "dagger"], "armour": "light",
		"passive": {"id": "beast_bond", "name": "Beast Bond", "text": "Taming always works on weakened monsters; tamed monsters fight beside you."},
		"arts": ["Tame", "Command", "Beast Heal"], "branches": ["beast_lord", "summoner"],
		"starter": {"weapon": "whip", "outfit": "tamer"},
		"apt": {"stats": {"LUK": 2.0, "MND": 1.0}, "play": {"talks": 1.0, "kills": 0.4}}},
}

# tier 2: level 20, guild rank D, a promotion exam; tier 3: level 40, rank B, a master trial. Growth and arts to be filled in
# when promotions are built (Phase 5); listed now so the guild can show the tree.
const ADVANCED := {
	"berserker": {"name": "Berserker", "from": "warrior", "master": "warlord"},
	"weapon_master": {"name": "Weapon Master", "from": "warrior", "master": "sword_saint"},
	"paladin": {"name": "Paladin", "from": "knight", "master": "holy_knight"},
	"guardian": {"name": "Guardian", "from": "knight", "master": "bulwark"},
	"sniper": {"name": "Sniper", "from": "ranger", "master": "deadeye"},
	"hunter": {"name": "Hunter", "from": "ranger", "master": "beastmaster"},
	"elementalist": {"name": "Elementalist", "from": "mage", "master": "archmage"},
	"sorcerer": {"name": "Sorcerer", "from": "mage", "master": "warlock"},
	"priest": {"name": "Priest", "from": "cleric", "master": "saint"},
	"inquisitor": {"name": "Inquisitor", "from": "cleric", "master": "templar"},
	"assassin": {"name": "Assassin", "from": "rogue", "master": "shadow"},
	"treasure_hunter": {"name": "Treasure Hunter", "from": "rogue", "master": "phantom_thief"},
	"martial_master": {"name": "Martial Master", "from": "monk", "master": "fist_saint"},
	"ki_sage": {"name": "Ki Sage", "from": "monk", "master": "enlightened"},
	"beast_lord": {"name": "Beast Lord", "from": "tamer", "master": "beast_king"},
	"summoner": {"name": "Summoner", "from": "tamer", "master": "spirit_caller"},
}
const ADVANCED_REQ := {"level": 20, "rank": "D"}
const MASTER_REQ := {"level": 40, "rank": "B"}

# hidden classes: never listed until the appraisal crystal reveals them
const HIDDEN := {
	"magic_swordsman": {"name": "Magic Swordsman", "needs": "Sword skill 20 and a magic school at 10"},
	"sage": {"name": "Sage", "needs": "Four magic schools at 10"},
	"dragon_knight": {"name": "Dragon Knight", "needs": "The Knight line and a tamed wyvern"},
	"hero": {"name": "Hero", "needs": "The main story"},
}

# weapon kind -> model in assets/weapons (tools/blender/make_weapons.py). The free packs have no whip or gauntlets yet: a short
# blade stands in for the whip, fists are empty hands.
const MODELS := {"sword": "sword", "greatsword": "claymore", "axe": "axe_small", "battleaxe": "axe_double", "spear": "spear",
	"mace": "hammer_small", "shield": "shield_heater", "buckler": "shield_round", "bow": "bow_wooden", "shortbow": "bow_wooden2",
	"crossbow": "bow_wooden", "dagger": "dagger", "dual_daggers": "dagger", "staff": "staff", "wand": "wand", "tome": "spellbook",
	"whip": "dagger_2", "fists": "", "gauntlets": ""}

# what a class carries: [weapon kind, right-hand model, left-hand model]. The Ranger holds its bow in the off hand and fights
# with a dagger until the bow moveset exists; the Wanderer has a plain sword.
static func gear(id: String) -> Array:
	var st: Dictionary = info(id).get("starter", {})
	var kind: String = st.get("weapon", "sword")
	var right: String = "sword_2" if id == "wanderer" or id == "" else MODELS.get(kind, "")
	return [kind, right, MODELS.get(st.get("offhand", ""), "")]

static func info(id: String) -> Dictionary:
	return BASE.get(id, BASE.wanderer)

static func base_ids() -> Array:
	var a := []
	for id in BASE:
		if BASE[id].tier == 1:
			a.append(id)
	return a

static func heavier(a: String, b: String) -> bool:
	return ARMOUR.find(a) > ARMOUR.find(b)

# The appraisal crystal: a grade S..F for every base class from the stats and how the player has played so far
# (play counters: hits, kills, blocks, dodges, slides, climbs, spells, talks, distance in km). Returns id -> grade.
static func aptitude(stats, play: Dictionary) -> Dictionary:
	var scores := {}
	var avg := 0.0
	for k in stats.base:
		avg += float(stats.base[k])
	avg /= float(stats.base.size())
	for id in base_ids():
		var apt: Dictionary = BASE[id].apt
		var s := 0.0
		var wsum := 0.0
		for k in apt.stats:
			s += (float(stats.base[k]) - avg) * apt.stats[k]
			wsum += apt.stats[k]
		s /= wsum                                         # stat lean: +1 per point above the average
		for k in apt.play:
			s += log(1.0 + float(play.get(k, 0))) * 0.5 * apt.play[k]
		scores[id] = s
	var out := {}
	for id in scores:
		out[id] = grade(scores[id])
	return out

static func grade(score: float) -> String:
	if score >= 4.0: return "S"
	if score >= 2.8: return "A"
	if score >= 1.8: return "B"
	if score >= 0.9: return "C"
	if score >= 0.2: return "D"
	if score >= -0.6: return "E"
	return "F"
