extends RefCounted
const Quests := preload("res://scripts/quests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
# The class data (PLANS.md "Classes"). New classes are data, not code: stats.gd reads growth, multipliers, proficiency, armour
# and passive from here; the guild registration (appraisal crystal) reads aptitude from here.
#
# growth:    stat points added automatically per level, on top of the 3 free points
# hp/mp/sp:  multipliers on max HP, MP and stamina
# weapons:   kinds used at full power (others hit at OFF_CLASS power and without arts); Wanderer uses everything at WANDERER power
# armour:    the heaviest armour worn without penalty (cloth < light < medium < heavy)
# passive:   id (stats.gd implements the stat ones), name, text
# arts:      the class's three arts; branches: what it can be promoted to; starter: the gear it carries; from: the class before
#
# The tree (after Ragnarok Online's jobs, PLANS.md "Classes"): Wanderer -> one of six first classes applied for at the guild (APPLY_REQ) -> at class
# level 15 one of two upgrades (Swordsman -> Knight or Guardian, Acolyte -> Priest or Monk...) -> at class level 30 its master
# class. A promoted class keeps the arts and passives of the classes before it (hotbar 3 -> 6 -> 9).
# apt:       how the appraisal crystal scores aptitude: stat weights and play counters (see aptitude())

const OFF_CLASS := 0.7
# The range tax (PLANS.md "MX.1b"): ranged attacks keep up damage from anywhere, so arrows hit for less in anyone's hands, the
# Adventurer's too. A class key "power" scales every other blow and spell, "guard" the damage taken;
# both pass down the line to the upgrades and masters (the nearest class that names one wins).
const ARROW_POWER := 0.66
const WANDERER := 0.85
const ARMOUR := ["cloth", "light", "medium", "heavy"]
const GRADES := ["S", "A", "B", "C", "D", "E", "F"]

const BASE := {
	"wanderer": {"name": "Adventurer", "tier": 0, "role": "No class yet", "main": [], "growth": {},
		"hp": 1.0, "mp": 1.0, "sp": 1.0, "weapons": [], "armour": "heavy",
		"passive": {"id": "", "name": "-", "text": "Any weapon at reduced power, no class arts. Apply for a class at the guild from level 5."},
		"arts": [], "branches": [], "starter": {"weapon": "sword"}},
	# ---- tier 1: the six first classes (applied for at the guild) ----
	"swordsman": {"name": "Swordsman", "tier": 1, "role": "Melee fighter", "main": ["STR", "VIT"], "growth": {"STR": 2, "VIT": 1},
		"hp": 1.25, "mp": 0.6, "sp": 1.1, "weapons": ["sword", "greatsword", "axe", "battleaxe", "spear", "shield"], "armour": "heavy",
		"passive": {"id": "battle_spirit", "name": "Battle Spirit", "text": "Damage rises as HP falls (up to +30%)."},
		"arts": ["Power Slash", "Whirlwind", "War Cry"], "branches": ["knight", "guardian"], "guard": 0.88,
		"starter": {"weapon": "sword", "outfit": "swordsman"},
		"apt": {"stats": {"STR": 2.0, "VIT": 1.0}, "play": {"hits": 1.0, "kills": 1.0, "blocks": 0.6}}},
	"mage": {"name": "Mage", "tier": 1, "role": "Elemental magic", "main": ["INT", "MND"], "growth": {"INT": 2, "MND": 1},
		"hp": 0.8, "mp": 1.5, "sp": 0.85, "weapons": ["staff", "wand", "tome"], "armour": "cloth",
		"passive": {"id": "mana_flow", "name": "Mana Flow", "text": "MP regenerates 60% faster."},
		"arts": ["Fire Bolt", "Ice Lance", "Thunder"], "branches": ["wizard", "sage"], "power": 0.75,
		"starter": {"weapon": "staff", "outfit": "mage"},
		"apt": {"stats": {"INT": 2.0, "MND": 1.0}, "play": {"spells": 1.5}}},
	"archer": {"name": "Archer", "tier": 1, "role": "Ranged", "main": ["DEX", "AGI"], "growth": {"DEX": 2, "AGI": 1},
		"hp": 0.95, "mp": 0.8, "sp": 1.1, "weapons": ["bow", "crossbow"], "armour": "light",
		"passive": {"id": "hawk_eye", "name": "Hawk Eye", "text": "+5% crit chance (more on aimed shots); see further."},
		"arts": ["Charged Shot", "Multishot", "Trap"], "branches": ["hunter", "bard"],
		"starter": {"weapon": "bow", "outfit": "archer"},
		"apt": {"stats": {"DEX": 2.0, "AGI": 1.0}, "play": {"distance": 1.0}}},
	"acolyte": {"name": "Acolyte", "tier": 1, "role": "Healer, holy", "main": ["MND", "VIT"], "growth": {"MND": 2, "VIT": 1},
		"hp": 1.0, "mp": 1.3, "sp": 0.95, "weapons": ["mace", "staff", "shield", "fists", "gauntlets"], "armour": "medium",
		"passive": {"id": "blessing", "name": "Blessing", "text": "Healing is 20% stronger and also cleanses."},
		"arts": ["Heal", "Barrier", "Holy Smite"], "branches": ["priest", "monk"], "power": 0.45,
		"starter": {"weapon": "mace", "offhand": "buckler", "outfit": "acolyte"},
		"apt": {"stats": {"MND": 2.0, "VIT": 1.0}, "play": {"spells": 0.8, "talks": 1.0, "climbs": 0.3}}},
	"thief": {"name": "Thief", "tier": 1, "role": "Crits, stealth", "main": ["AGI", "LUK", "DEX"], "growth": {"AGI": 1, "LUK": 1, "DEX": 1},
		"hp": 0.9, "mp": 0.8, "sp": 1.2, "weapons": ["dagger", "dual_daggers", "shortbow"], "armour": "light",
		"passive": {"id": "shadow_step", "name": "Shadow Step", "text": "+3% crit chance, backstabs always crit; better drops."},
		"arts": ["Backstab", "Smoke Bomb", "Steal"], "branches": ["assassin", "rogue"], "power": 0.82,
		"starter": {"weapon": "dagger", "outfit": "thief"},
		"apt": {"stats": {"AGI": 1.2, "LUK": 1.0, "DEX": 0.8}, "play": {"dodges": 1.2, "slides": 0.6}}},
	"tamer": {"name": "Tamer", "tier": 1, "role": "Monster partner", "main": ["LUK", "MND"], "growth": {"LUK": 2, "MND": 1},
		"hp": 0.95, "mp": 1.0, "sp": 1.0, "weapons": ["whip", "shortbow", "dagger"], "armour": "light",
		"passive": {"id": "beast_bond", "name": "Beast Bond", "text": "Taming always works on a monster at 35% HP or less; your tamed partner fights beside you."},
		"arts": ["Tame", "Command", "Beast Heal"], "branches": ["beast_lord", "summoner"], "power": 0.44,
		"starter": {"weapon": "whip", "outfit": "tamer"},
		"apt": {"stats": {"LUK": 2.0, "MND": 1.0}, "play": {"talks": 1.0, "kills": 0.4}}},
	# ---- tier 2: upgrades (class level 15 at a guild); each keeps the arts and passive of the class before it ----
	"knight": {"name": "Knight", "tier": 2, "from": "swordsman", "role": "Two-handed offence", "main": ["STR", "VIT"], "growth": {"STR": 2, "VIT": 1, "AGI": 1},
		"hp": 1.35, "mp": 0.6, "sp": 1.15, "weapons": ["sword", "greatsword", "spear", "axe", "battleaxe"], "armour": "heavy",
		"passive": {"id": "valor", "name": "Valor", "text": "+15% physical attack."},
		"arts": ["Lance Charge", "Earthsplitter", "Valiant Roar"], "branches": ["grand_knight"],
		"starter": {"weapon": "greatsword", "outfit": "knight"}},
	"guardian": {"name": "Guardian", "tier": 2, "from": "swordsman", "role": "Shield and defence", "main": ["VIT", "STR"], "growth": {"VIT": 2, "STR": 1, "MND": 1},
		"hp": 1.45, "mp": 0.7, "sp": 1.05, "weapons": ["sword", "spear", "mace", "shield"], "armour": "heavy",
		"passive": {"id": "guardian", "name": "Bulwark", "text": "Blocking costs 40% less stamina; taunts pull enemies."},
		"arts": ["Shield Bash", "Parry Counter", "Rally"], "branches": ["paladin"],
		"starter": {"weapon": "sword", "offhand": "shield", "outfit": "guardian"}},
	"wizard": {"name": "Wizard", "tier": 2, "from": "mage", "role": "Destructive magic", "main": ["INT", "MND"], "growth": {"INT": 3, "MND": 1},
		"hp": 0.8, "mp": 1.6, "sp": 0.85, "weapons": ["staff", "wand", "tome"], "armour": "cloth",
		"passive": {"id": "spell_mastery", "name": "Spell Mastery", "text": "+15% magic attack."},
		"arts": ["Meteor", "Blizzard", "Chain Lightning"], "branches": ["archmage"],
		"starter": {"weapon": "staff", "outfit": "wizard"}},
	"sage": {"name": "Sage", "tier": 2, "from": "mage", "role": "Scholar of magic", "main": ["INT", "DEX"], "growth": {"INT": 2, "DEX": 1, "MND": 1},
		"hp": 0.9, "mp": 1.5, "sp": 0.95, "weapons": ["tome", "staff", "wand", "dagger"], "armour": "light",
		"passive": {"id": "insight", "name": "Insight", "text": "Arts cost 20% less MP."},
		"arts": ["Earth Spike", "Dispel", "Mana Shield"], "branches": ["elder_sage"],
		"starter": {"weapon": "tome", "outfit": "sage"}},
	"hunter": {"name": "Hunter", "tier": 2, "from": "archer", "role": "Traps and a hawk", "main": ["DEX", "AGI"], "growth": {"DEX": 2, "AGI": 1, "LUK": 1},
		"hp": 1.0, "mp": 0.8, "sp": 1.15, "weapons": ["bow", "crossbow"], "armour": "light",
		"passive": {"id": "keen_eye", "name": "Keen Eye", "text": "+5% more crit chance."},
		"arts": ["Falcon Strike", "Blast Trap", "Rain of Arrows"], "branches": ["warden"],
		"starter": {"weapon": "bow", "outfit": "hunter"}},
	"bard": {"name": "Bard", "tier": 2, "from": "archer", "role": "Songs that aid and hinder", "main": ["DEX", "MND"], "growth": {"DEX": 1, "MND": 2, "AGI": 1},
		"hp": 0.95, "mp": 1.2, "sp": 1.1, "weapons": ["bow", "shortbow"], "armour": "light",
		"passive": {"id": "rhythm", "name": "Rhythm", "text": "Stamina regenerates 30% faster."},
		"arts": ["War Song", "Lullaby", "Discord"], "branches": ["skald"],
		"starter": {"weapon": "shortbow", "outfit": "bard"}},
	"priest": {"name": "Priest", "tier": 2, "from": "acolyte", "role": "Healing and protection", "main": ["MND", "INT"], "growth": {"MND": 3, "INT": 1},
		"hp": 1.0, "mp": 1.5, "sp": 0.95, "weapons": ["mace", "staff", "shield"], "armour": "medium",
		"passive": {"id": "devotion", "name": "Devotion", "text": "Healing is a further 20% stronger."},
		"arts": ["Sanctuary", "Purify", "Revive"], "branches": ["oracle"],
		"starter": {"weapon": "mace", "offhand": "buckler", "outfit": "priest"}},
	"monk": {"name": "Monk", "tier": 2, "from": "acolyte", "role": "Unarmed combos", "main": ["AGI", "STR"], "growth": {"AGI": 2, "STR": 1, "MND": 1},
		"hp": 1.1, "mp": 0.9, "sp": 1.25, "weapons": ["fists", "gauntlets", "staff"], "armour": "light",
		"passive": {"id": "flow", "name": "Flow", "text": "Chained hits build attack speed."},
		"arts": ["Rush Combo", "Ki Blast", "Counter Stance"], "branches": ["grandmaster"], "power": 0.79, "guard": 0.88,
		"starter": {"weapon": "gauntlets", "outfit": "monk"}},
	"assassin": {"name": "Assassin", "tier": 2, "from": "thief", "role": "Lethal strikes", "main": ["AGI", "DEX"], "growth": {"AGI": 2, "DEX": 1, "LUK": 1},
		"hp": 0.95, "mp": 0.8, "sp": 1.25, "weapons": ["dagger", "dual_daggers"], "armour": "light",
		"passive": {"id": "lethal", "name": "Lethal", "text": "+5% more crit chance."},
		"arts": ["Venom Blade", "Shadow Cloak", "Twin Fang"], "branches": ["shadow"],
		"starter": {"weapon": "dual_daggers", "offhand": "dagger", "outfit": "assassin"}},
	"rogue": {"name": "Rogue", "tier": 2, "from": "thief", "role": "Tricks and plunder", "main": ["LUK", "AGI"], "growth": {"LUK": 2, "AGI": 1, "DEX": 1},
		"hp": 1.0, "mp": 0.85, "sp": 1.2, "weapons": ["dagger", "shortbow", "sword"], "armour": "light",
		"passive": {"id": "plunder", "name": "Plunder", "text": "Monsters drop 25% more gold."},
		"arts": ["Ambush", "Dirty Trick", "Pilfer"], "branches": ["trickster"],
		"starter": {"weapon": "dagger", "offhand": "shortbow", "outfit": "rogue"}},
	"beast_lord": {"name": "Beast Lord", "tier": 2, "from": "tamer", "role": "Fights beside big beasts", "main": ["LUK", "STR"], "growth": {"LUK": 2, "STR": 1, "VIT": 1},
		"hp": 1.1, "mp": 0.9, "sp": 1.1, "weapons": ["whip", "spear", "axe"], "armour": "medium",
		"passive": {"id": "pack_leader", "name": "Pack Leader", "text": "Your tamed partner hits 20% harder."},
		"arts": ["Beast Rage", "Ride", "Roar"], "branches": ["beast_king"],
		"starter": {"weapon": "whip", "outfit": "beast_lord"}},
	"summoner": {"name": "Summoner", "tier": 2, "from": "tamer", "role": "Calls spirits", "main": ["MND", "LUK"], "growth": {"MND": 2, "LUK": 1, "INT": 1},
		"hp": 0.9, "mp": 1.4, "sp": 0.95, "weapons": ["whip", "staff", "tome"], "armour": "cloth",
		"passive": {"id": "spirit_bond", "name": "Spirit Bond", "text": "Summoned spirits last longer (once spirits exist)."},
		"arts": ["Spirit Call", "Elemental Pact", "Soul Link"], "branches": ["spirit_caller"],
		"starter": {"weapon": "whip", "outfit": "summoner"}},
}

# tier 3: master classes (class level 30 in the tier-2 class). Same weapons and multipliers as the class before them, a
# little more growth, the Mastery passive (+10% HP, attack and magic) and three more arts.
const MASTERS := {
	"grand_knight": {"name": "Grand Knight", "from": "knight", "arts": ["Dragon Fang", "Sword Storm", "Unbreakable"]},
	"paladin": {"name": "Paladin", "from": "guardian", "arts": ["Holy Shield", "Judgement", "Aegis"]},
	"archmage": {"name": "Archmage", "from": "wizard", "arts": ["Starfall", "Absolute Zero", "Mana Burst"]},
	"elder_sage": {"name": "Elder Sage", "from": "sage", "arts": ["Gravity Well", "Spell Echo", "Arcane Ward"]},
	"warden": {"name": "Warden", "from": "hunter", "arts": ["Piercing Gale", "Hawk Dive", "Camouflage"]},
	"skald": {"name": "Skald", "from": "bard", "arts": ["Battle Hymn", "Requiem", "Encore"]},
	"oracle": {"name": "Oracle", "from": "priest", "arts": ["Divine Light", "Miracle", "Benediction"]},
	"grandmaster": {"name": "Grandmaster", "from": "monk", "arts": ["Hundred Fists", "Ki Explosion", "Iron Body"]},
	"shadow": {"name": "Shadow", "from": "assassin", "arts": ["Death Mark", "Shadow Clone", "Silent Kill"]},
	"trickster": {"name": "Trickster", "from": "rogue", "arts": ["Mirage", "Sleight of Hand", "Grand Heist"]},
	"beast_king": {"name": "Beast King", "from": "beast_lord", "arts": ["Alpha Call", "Primal Fury", "Bond Shield"]},
	"spirit_caller": {"name": "Spirit Caller", "from": "summoner", "arts": ["Great Spirit", "Spirit Storm", "Possession"]},
}
# promotion gates (M4.4a): class level, guild rank (letter) and optionally a trial quest that must be done. A first class with a
# chain of its own (classquests.gd) has its own trial (trial_for); a done "trial_adv" counts for any class.
const ADVANCED_REQ := {"level": Quests.TRIAL_LEVEL, "rank": "D", "trial": "trial_adv"}   # tier 1 -> 2
const MASTER_REQ := {"level": 30, "rank": "B"}                            # tier 2 -> 3 (its master trial comes with later content)
# saves from before the tree (2026-12-10): old class ids -> the tier-1 class of their line (levels kept)
const RENAMED_V3 := {"warrior": "swordsman", "knight": "swordsman", "ranger": "archer", "cleric": "acolyte", "rogue": "thief", "monk": "acolyte"}

# hidden classes: never listed until the appraisal crystal reveals them
const HIDDEN := {
	"magic_swordsman": {"name": "Magic Swordsman", "needs": "Sword skill 20 and a magic school at 10"},
	"magus": {"name": "Magus", "needs": "Four magic schools at 10"},
	"dragon_knight": {"name": "Dragon Knight", "needs": "The Knight line and a tamed wyvern"},
	"hero": {"name": "Hero", "needs": "The main story"},
}

# weapon kind -> model in assets/weapons (tools/blender/make_weapons.py; the whip's handle is tools/blender/make_whip.py, its lash is drawn by
# lash.gd). The free packs have no gauntlets: fists are empty hands.
const MODELS := {"sword": "sword", "greatsword": "claymore", "axe": "axe_small", "battleaxe": "axe_double", "spear": "spear",
	"mace": "hammer_small", "shield": "shield_heater", "buckler": "shield_round", "bow": "bow_wooden", "shortbow": "bow_wooden2",
	"crossbow": "bow_wooden", "dagger": "dagger", "dual_daggers": "dagger", "staff": "staff", "wand": "wand", "tome": "spellbook",
	"whip": "whip", "fists": "", "gauntlets": ""}

# what a class carries: [weapon kind, right-hand model, left-hand model]. A bow is the archer's weapon but is held in the left
# hand (the right draws the string); the Wanderer has a plain sword.
static func gear(id: String) -> Array:
	var st: Dictionary = info(id).get("starter", {})
	var kind: String = st.get("weapon", "sword")
	var right: String = "sword_2" if id == "wanderer" or id == "" else MODELS.get(kind, "")
	var left: String = MODELS.get(st.get("offhand", ""), "")
	if is_bow(kind):
		return [kind, "", MODELS[kind]]
	return [kind, right, left]

# bows (the archer line's weapon): LMB shoots, V strikes with the bow
static func is_bow(kind: String) -> bool:
	return kind in ["bow", "shortbow", "crossbow"]

static var _masters := {}
static func info(id: String) -> Dictionary:
	if BASE.has(id):
		return BASE[id]
	if MASTERS.has(id):                                   # a master: the tier-2 class it comes from, stronger
		if not _masters.has(id):
			var m: Dictionary = MASTERS[id]
			var d: Dictionary = BASE[m.from].duplicate(true)
			d.name = m.name
			d.tier = 3
			d.from = m.from
			d.arts = m.arts
			d.branches = []
			d.role = "Master " + str(d.role).to_lower()
			d.growth[d.main[0]] = int(d.growth.get(d.main[0], 0)) + 1
			d.passive = {"id": "mastery", "name": "Mastery", "text": "+10% HP, attack and magic."}
			_masters[id] = d
		return _masters[id]
	return BASE.wanderer

# the line a class belongs to, first class first: "monk" -> ["acolyte", "monk"]; a master has three
static func lineage(id: String) -> Array:
	var out := []
	var c := id
	while c != "" and (BASE.has(c) or MASTERS.has(c)) and int(info(c).tier) > 0:
		out.push_front(c)
		c = str(info(c).get("from", ""))
	return out

# the value of `key` for a class: the nearest class in its line that names it, else `def`
static func line_value(id: String, key: String, def: float) -> float:
	var line := lineage(id)
	for i in range(line.size() - 1, -1, -1):
		var d := info(str(line[i]))
		if d.has(key):
			return float(d[key])
	return def

# what a blow from `src` (skills.gd DAMAGE sources) is multiplied by for class `id`
static func power(id: String, src: String) -> float:
	if src == "arrow":
		return ARROW_POWER
	return line_value(id, "power", 1.0)

# the share of a blow that gets through (melee classes take less)
static func guard(id: String) -> float:
	return line_value(id, "guard", 1.0)

# the trial that opens a class's first upgrade: its chain's, else the guild's yeti
static func trial_for(cls: String) -> String:
	var line := lineage(cls)
	var own := ClassQ.trial_of(str(line[0]) if not line.is_empty() else cls)
	return own if own != "" else str(ADVANCED_REQ.trial)

# what a class can be promoted to, and the class level that takes ([] when there is no next step)
static func next_classes(id: String) -> Array:
	return info(id).get("branches", [])
static func promote_level(id: String) -> int:
	return int(ADVANCED_REQ.level) if int(info(id).get("tier", 0)) == 1 else int(MASTER_REQ.level)

# the requirements of the next promotion as rows {"key": "level"|"rank"|"trial", "text", "ok"}; [] when the class has no next step.
# `rank` is the guild rank letter ("" = unregistered), `quests` the player's quest state ({"done": {id: n}}).
static func promotion_rows(id: String, class_level: int, rank: String, quests: Dictionary) -> Array:
	var rows: Array = []
	if next_classes(id).is_empty():
		return rows
	var req: Dictionary = ADVANCED_REQ if int(info(id).get("tier", 0)) == 1 else MASTER_REQ
	rows.append({"key": "level", "text": "Class level %d (you are %d)" % [int(req.level), class_level], "ok": class_level >= int(req.level)})
	if req.has("rank"):
		var rn: int = Quests.rank_n(rank)
		rows.append({"key": "rank", "text": "Guild rank %s or higher" % req.rank, "ok": rn >= 0 and rn >= Quests.rank_n(str(req.rank))})
	if req.has("trial"):
		var trial := trial_for(id)
		var done: Dictionary = quests.get("done", {})
		rows.append({"key": "trial", "text": "Pass the class trial: %s" % Quests.title(trial).trim_prefix("Class Trial: "),
			"ok": int(done.get(trial, 0)) > 0 or int(done.get(str(req.trial), 0)) > 0})
	return rows

# "" when the next promotion is open, else the first unmet requirement as a sentence
static func unmet_requirement(id: String, class_level: int, rank: String, quests: Dictionary) -> String:
	for r in promotion_rows(id, class_level, rank, quests):
		if not bool(r.ok):
			match str(r.key):
				"level":
					return "An upgrade needs class level %d." % promote_level(id)
				"rank":
					var req: Dictionary = ADVANCED_REQ if int(info(id).get("tier", 0)) == 1 else MASTER_REQ
					return "An upgrade needs rank %s." % req.rank
				_:
					var line := lineage(id)
					var who := str(ClassQ.MENTORS.get(str(line[0]) if not line.is_empty() else id, ""))
					return "First pass your class trial: %s." % who if who != "" else "First pass the class trial on the board."
	return ""

# what the guild asks before it gives a first class: the character level and the class's key skill (skills.gd)
const APPLY_REQ := {"level": 5, "skill": 3}

static func base_ids() -> Array:
	var a := []
	for id in BASE:
		if BASE[id].tier == 1:
			a.append(id)
	return a

static func heavier(a: String, b: String) -> bool:
	return ARMOUR.find(a) > ARMOUR.find(b)

# The appraisal crystal: a random grade S..F for every base class, fixed by the character's seed (it never rerolls). Returns id -> grade.
# Grade odds per class (S, A, B, C, D, E, F in percent): S is rare, so about 1 character in 6 has an S anywhere; at least one class is always A or better.
# nudges {class_id: -1..1} move a class's grade by one step at most (the hook for the goddess's questions in a future intro; +1 is better).
const APT_ODDS := [3, 14, 22, 25, 18, 11, 7]

static func aptitude(seed: int, nudges := {}) -> Dictionary:
	return roll_grades(seed, base_ids(), nudges)

# the same roll over any list of ids (skills.gd reads the eight skills with it)
static func roll_grades(seed: int, ids: Array, nudges := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var idx := {}
	for id in ids:
		var r := rng.randi_range(1, 100)
		var g := 0
		while g < APT_ODDS.size() - 1 and r > APT_ODDS[g]:
			r -= APT_ODDS[g]
			g += 1
		idx[id] = g
	for id in nudges:
		if idx.has(id):
			idx[id] = clampi(int(idx[id]) - clampi(int(nudges[id]), -1, 1), 0, GRADES.size() - 1)
	var top := 99
	for id in idx:
		top = mini(top, int(idx[id]))
	if top > 1:                                            # no A anywhere: lift one of the tied best, picked at random (no class is favoured)
		var tied: Array = []
		for id in idx:
			if idx[id] == top:
				tied.append(id)
		idx[tied[rng.randi() % tied.size()]] = 1
	var out := {}
	for id in idx:
		out[id] = GRADES[idx[id]]
	return out

static func grade(score: float) -> String:
	if score >= 4.0: return "S"
	if score >= 2.8: return "A"
	if score >= 1.8: return "B"
	if score >= 0.9: return "C"
	if score >= 0.2: return "D"
	if score >= -0.6: return "E"
	return "F"
