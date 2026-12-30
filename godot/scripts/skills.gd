extends RefCounted
# Skills (PLANS.md M4.6e1; DESIGN.md "Skills, the crystal and applying for a class"): eight skills that grow by use, their level
# bonus, and a small tree each. Pure data and rules on plain dictionaries: player.gd holds `skills` {id: {lv, xp}}, `skill_nodes`
# [node ids] and `skill_pts`. `xp` is the total ever earned (XP_AT is cumulative).

const Classes := preload("res://scripts/classes.gd")

# the goddess's nudges are class ids (opening.gd): the skill each one moves (defence and martial get none)
const NUDGE := {"swordsman": "sword", "mage": "magic", "archer": "archery", "acolyte": "faith", "thief": "stealth", "tamer": "taming"}

const MAX_LV := 10
const XP_AT := [0, 10, 35, 75, 140, 230]       # total XP to reach level n; XP_STEP more for each level after the last one listed
const XP_STEP := 120
# the crystal's grade per skill speeds or slows growth (e2 sets guild.skill_apt); no grade yet = 1.0
const GRADE_RATE := {"S": 1.6, "A": 1.3, "B": 1.15, "C": 1.0, "D": 0.85, "E": 0.7, "F": 0.55, "": 1.0}

const ORDER := ["sword", "archery", "magic", "faith", "stealth", "taming", "defence", "martial"]
# cls: the class it opens (e2); per_lv: its small bonus per level; tree: root first, then each node needs the one before
const SKILLS := {
	"sword": {"name": "Swordsmanship", "cls": "swordsman", "desc": "The way of blades: swords, axes and spears.",
		"grows": "Sword, axe or spear hits; Rising and Sweeping Cut with any weapon.", "per_lv": 0.02, "bonus": "damage with blades",
		"tree": ["rising_cut", "keen_edge", "second_cut", "sweeping_cut"]},
	"archery": {"name": "Archery", "cls": "archer", "desc": "Drawing and loosing: bows and crossbows.",
		"grows": "Hit with arrows from a bow (Aimed and Pinning Shot too).", "per_lv": 0.02, "bonus": "arrow damage",
		"tree": ["aimed_shot", "steady_aim", "quick_draw", "pinning_shot"]},
	"magic": {"name": "Magic", "cls": "mage", "desc": "Shaping mana into spells.",
		"grows": "Cast spells (2 XP a cast).", "per_lv": 0.02, "bonus": "spell damage",
		"tree": ["blast", "mana_thrift", "focused_blast", "arc_burst"]},
	"faith": {"name": "Faith", "cls": "acolyte", "desc": "Holy arts that heal and punish.",
		"grows": "Holy arts 2 XP; Minor Heal 5 (+3 in a fight, 1 at full HP).", "per_lv": 0.02, "bonus": "healing and holy damage",
		"tree": ["minor_heal", "gentle_hands", "quiet_prayer", "sacred_spark"]},
	"stealth": {"name": "Stealth", "cls": "thief", "desc": "Moving unseen and striking with daggers.",
		"grows": "Dagger hits (a backstab 3), Shadow Step 2, crouching near an unaware monster.", "per_lv": 0.02, "bonus": "dagger damage",
		"tree": ["sneak", "light_feet", "cheap_shot", "shadow_step"]},
	"taming": {"name": "Beast Taming", "cls": "tamer", "desc": "Calming and leading beasts.",
		"grows": "Calm Beast, beast kills, fighting beside them, Tame and Command.", "per_lv": 0.02, "bonus": "tame chance",
		"tree": ["calm_beast", "patient_voice", "soothing", "beast_ally"]},
	"defence": {"name": "Defence", "cls": "", "desc": "Holding a guard with shield and armour.",
		"grows": "Block a blow (1 XP) or parry it (2 XP).", "per_lv": 0.02, "bonus": "cheaper blocking", "down": true,
		"tree": ["brace", "firm_stance", "iron_will"]},
	"martial": {"name": "Martial Arts", "cls": "", "desc": "Fighting with the body.",
		"grows": "Hit with bare hands, fists or gauntlets, or Palm Strike.", "per_lv": 0.02, "bonus": "unarmed damage",
		"tree": ["palm_strike", "hard_knuckles", "flowing_step"]},
}

# (the last art node of a class skill has the root as parent: a second active art at skill level 2)
# need_lv: skill level needed; parent: the node before; art: an art it puts on the bar; mods: passive numbers (mod())
const NODES := {
	"rising_cut": {"name": "Rising Cut", "skill": "sword", "art": "rising_cut", "desc": "An upward cut (x1.8) with any weapon."},
	"sweeping_cut": {"name": "Sweeping Cut", "skill": "sword", "need_lv": 2, "parent": "rising_cut", "art": "sweeping_cut", "desc": "A wide arc in front (x1.2) with any weapon."},
	"keen_edge": {"name": "Keen Edge", "skill": "sword", "need_lv": 3, "parent": "rising_cut", "mods": {"blade_dmg": 0.05}, "desc": "+5% blade damage."},
	"second_cut": {"name": "Second Cut", "skill": "sword", "need_lv": 5, "parent": "keen_edge", "mods": {"rising_cut_dmg": 0.2}, "desc": "+20% Rising Cut damage."},
	"aimed_shot": {"name": "Aimed Shot", "skill": "archery", "art": "aimed_shot", "desc": "A snap shot (x1.6, sure crit, +40% from 20 m). Needs a bow."},
	"pinning_shot": {"name": "Pinning Shot", "skill": "archery", "need_lv": 2, "parent": "aimed_shot", "art": "pinning_shot", "desc": "A quick arrow (x1.0) that halves its target's speed for 3 s. Needs a bow."},
	"steady_aim": {"name": "Steady Aim", "skill": "archery", "need_lv": 3, "parent": "aimed_shot", "mods": {"arrow_dmg": 0.05}, "desc": "+5% arrow damage."},
	"quick_draw": {"name": "Quick Draw", "skill": "archery", "need_lv": 5, "parent": "steady_aim", "mods": {"aimed_shot_cd": -0.2}, "desc": "Aimed Shot cooldown -20%."},
	"blast": {"name": "Blast", "skill": "magic", "art": "blast", "desc": "A plain mana bolt, weaker without a staff, wand or tome."},
	"arc_burst": {"name": "Arc Burst", "skill": "magic", "need_lv": 2, "parent": "blast", "art": "arc_burst", "desc": "A burst of mana around you that knocks enemies back."},
	"mana_thrift": {"name": "Mana Thrift", "skill": "magic", "need_lv": 3, "parent": "blast", "mods": {"spell_mp": -0.1}, "desc": "Spells cost 10% less MP."},
	"focused_blast": {"name": "Focused Blast", "skill": "magic", "need_lv": 5, "parent": "mana_thrift", "mods": {"blast_dmg": 0.25}, "desc": "+25% Blast damage."},
	"minor_heal": {"name": "Minor Heal", "skill": "faith", "art": "minor_heal", "desc": "Restore 15% of your HP."},
	"sacred_spark": {"name": "Sacred Spark", "skill": "faith", "need_lv": 2, "parent": "minor_heal", "art": "sacred_spark", "desc": "A holy bolt that heals you for half its damage."},
	"gentle_hands": {"name": "Gentle Hands", "skill": "faith", "need_lv": 3, "parent": "minor_heal", "mods": {"heal": 0.1}, "desc": "+10% healing."},
	"quiet_prayer": {"name": "Quiet Prayer", "skill": "faith", "need_lv": 5, "parent": "gentle_hands", "mods": {"minor_heal_cd": -0.2}, "desc": "Minor Heal cooldown -20%."},
	"sneak": {"name": "Sneak", "skill": "stealth", "art": "sneak", "desc": "Crouch unseen for 15 s: monsters notice you only up close."},
	"shadow_step": {"name": "Shadow Step", "skill": "stealth", "need_lv": 2, "parent": "sneak", "art": "shadow_step", "desc": "Blink behind a target; the next dagger hit is a backstab."},
	"light_feet": {"name": "Light Feet", "skill": "stealth", "need_lv": 3, "parent": "sneak", "mods": {"sneak_time": 5.0}, "desc": "Sneak lasts 5 s longer."},
	"cheap_shot": {"name": "Cheap Shot", "skill": "stealth", "need_lv": 5, "parent": "light_feet", "mods": {"dagger_dmg": 0.1}, "desc": "+10% dagger damage."},
	"calm_beast": {"name": "Calm Beast", "skill": "taming", "art": "calm_beast", "desc": "A monster stops chasing you for 6 s."},
	"beast_ally": {"name": "Beast Ally", "skill": "taming", "need_lv": 2, "parent": "calm_beast", "art": "beast_ally", "desc": "A beast joins your side for 15 s."},
	"patient_voice": {"name": "Patient Voice", "skill": "taming", "need_lv": 3, "parent": "calm_beast", "mods": {"tame": 0.05}, "desc": "+5% tame chance."},
	"soothing": {"name": "Soothing", "skill": "taming", "need_lv": 5, "parent": "patient_voice", "mods": {"calm_time": 3.0}, "desc": "Calm Beast lasts 3 s longer."},
	"brace": {"name": "Brace", "skill": "defence", "art": "brace", "desc": "+20% defence for 6 s."},
	"firm_stance": {"name": "Firm Stance", "skill": "defence", "need_lv": 3, "parent": "brace", "mods": {"block_cost": -0.1}, "desc": "Blocking costs 10% less stamina."},
	"iron_will": {"name": "Iron Will", "skill": "defence", "need_lv": 5, "parent": "firm_stance", "mods": {"brace_def": 0.1}, "desc": "Brace gives 10% more defence."},
	"palm_strike": {"name": "Palm Strike", "skill": "martial", "art": "palm_strike", "desc": "An open-hand strike (x1.5) that staggers."},
	"hard_knuckles": {"name": "Hard Knuckles", "skill": "martial", "need_lv": 3, "parent": "palm_strike", "mods": {"fist_dmg": 0.08}, "desc": "+8% unarmed damage."},
	"flowing_step": {"name": "Flowing Step", "skill": "martial", "need_lv": 5, "parent": "hard_knuckles", "mods": {"palm_strike_cd": -0.25}, "desc": "Palm Strike cooldown -25%."},
}

# what one event gives: [skill, XP]
const GROWTH := {
	"blade": ["sword", 1], "dagger": ["stealth", 1], "backstab": ["stealth", 3], "arrow": ["archery", 1], "fist": ["martial", 1],
	"spell": ["magic", 2], "holy": ["faith", 2], "tame": ["taming", 2], "block": ["defence", 1], "parry": ["defence", 2],
	"sneak": ["stealth", 1], "step": ["stealth", 2],
	"calm": ["taming", 5], "beast_kill": ["taming", 2], "beast_fight": ["taming", 1], "ally_kill": ["taming", 3],
	"minor_heal": ["faith", 5], "heal_fight": ["faith", 3], "heal_full": ["faith", 1],
}
const SNEAK_EVERY := 2.0        # seconds of sneaking near an unaware monster for one "sneak" event
const SNEAK_NEAR := 10.0

# the weapon kind in hand decides which skill a melee blow belongs to ("" = none: mace, staff, whip...)
const WEAPON_SRC := {"sword": "blade", "greatsword": "blade", "axe": "blade", "battleaxe": "blade", "spear": "blade",
	"dagger": "dagger", "dual_daggers": "dagger", "fists": "fist", "gauntlets": "fist"}
# damage source -> [the skill whose level adds to it, the passive key that adds to it]
const DAMAGE := {"blade": ["sword", "blade_dmg"], "dagger": ["stealth", "dagger_dmg"], "backstab": ["stealth", "dagger_dmg"],
	"arrow": ["archery", "arrow_dmg"], "spell": ["magic", ""], "holy": ["faith", ""], "fist": ["martial", "fist_dmg"]}
# the hit sources that grow a skill when they land (spells grow at the cast, not the hit)
const GROW_ON_HIT := ["blade", "dagger", "backstab", "arrow", "fist"]
# casts that are not plain spells: holy arts and heals feed Faith, beast arts feed Taming (every other cast with a tier is Magic).
# Minor Heal and Calm Beast have their own events (player.gd _release_spell).
const CAST_EVENT := {"heal": "holy", "barrier": "holy", "holy_smite": "holy", "beast_heal": "holy", "sacred_spark": "holy",
	"beast_ally": "tame"}
# the tree arts whose blows grow their own skill, whatever weapon is in hand (player.gd _strike)
const ART_GROW := {"rising_cut": "blade", "sweeping_cut": "blade", "palm": "fist"}

static func rate(grade: String) -> float:
	return float(GRADE_RATE.get(grade, 1.0))

# ---- the crystal (e2): a grade S..F per skill from the character's seed, the same odds as the classes; it never rerolls ----

static func aptitude(seed: int, nudges := {}) -> Dictionary:
	var by_skill := {}
	for c in nudges:
		if NUDGE.has(c):
			by_skill[NUDGE[c]] = nudges[c]
	return Classes.roll_grades(seed, ORDER, by_skill)

# the six skills that open a class (the crystal only ever wakes one of these)
static func class_skills() -> Array:
	return ORDER.filter(func(id): return str(SKILLS[id].cls) != "")

# the skill the crystal awakens: the best grade of the six, ties picked by the seed (a reload awakens the same one)
static func awaken_pick(grades: Dictionary, seed: int) -> String:
	var top := 99
	for id in class_skills():
		top = mini(top, Classes.GRADES.find(str(grades.get(id, "F"))))
	var tied: Array = class_skills().filter(func(id): return Classes.GRADES.find(str(grades.get(id, "F"))) == top)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return str(tied[rng.randi() % tied.size()])

static func xp_at(n: int) -> int:
	var last := XP_AT.size() - 1
	return int(XP_AT[n]) if n <= last else int(XP_AT[last]) + (n - last) * XP_STEP

static func level(skills: Dictionary, id: String) -> int:
	return int(skills.get(id, {}).get("lv", 0))

static func xp(skills: Dictionary, id: String) -> float:
	return float(skills.get(id, {}).get("xp", 0.0))

# XP earned by use; returns the levels gained
static func add_xp(skills: Dictionary, id: String, n: float) -> int:
	if not SKILLS.has(id) or n <= 0.0:
		return 0
	if not skills.has(id):
		skills[id] = {"lv": 0, "xp": 0.0}
	var e: Dictionary = skills[id]
	var before := int(e.lv)
	e.xp = minf(float(e.xp) + n, float(xp_at(MAX_LV)))
	while int(e.lv) < MAX_LV and float(e.xp) >= float(xp_at(int(e.lv) + 1)) - 0.001:
		e.lv = int(e.lv) + 1
	return int(e.lv) - before

# set a level outright (debug, the crystal, old saves): the XP is that level's start
static func set_level(skills: Dictionary, id: String, lv: int) -> void:
	lv = clampi(lv, 0, MAX_LV)
	if lv == 0:
		skills.erase(id)
	else:
		skills[id] = {"lv": lv, "xp": float(xp_at(lv))}

# the registration's gift, and what an older registered save gets on load: the awakened skill at level 3 or more (never lowered) with
# its tree root learned (no point spent). Returns the root's id when it was just learned, "" else.
static func awaken(skills: Dictionary, nodes: Array, id: String) -> String:
	if not class_skills().has(id):
		return ""
	if level(skills, id) < int(Classes.APPLY_REQ.skill):
		set_level(skills, id, int(Classes.APPLY_REQ.skill))
	var root := str(SKILLS[id].tree[0])
	if nodes.has(root):
		return ""
	nodes.append(root)
	return root

# the level's own bonus, as a fraction (0.06 = 6%)
static func bonus(skills: Dictionary, id: String) -> float:
	return float(SKILLS[id].per_lv) * level(skills, id)

static func bonus_text(skills: Dictionary, id: String) -> String:
	return "%s%d%% %s" % ["-" if SKILLS[id].get("down", false) else "+", roundi(bonus(skills, id) * 100.0), SKILLS[id].bonus]

# the sum of a passive number over the learned nodes (0 when none has it)
static func mod(nodes: Array, key: String) -> float:
	var t := 0.0
	for n in nodes:
		t += float(NODES.get(n, {}).get("mods", {}).get(key, 0.0))
	return t

# why a node is locked ("" = its requirements are met; the point is checked apart)
static func locked_reason(skills: Dictionary, nodes: Array, id: String) -> String:
	var n: Dictionary = NODES[id]
	var out: Array = []
	var parent := str(n.get("parent", ""))
	if parent != "" and not nodes.has(parent):
		out.append("%s first" % NODES[parent].name)
	var need := int(n.get("need_lv", 0))
	if level(skills, str(n.skill)) < need:
		out.append("%s %d" % [SKILLS[n.skill].name, need])
	return "" if out.is_empty() else "needs " + " and ".join(out)

static func key_skill(cls: String) -> String:
	for id in ORDER:
		if str(SKILLS[id].cls) == cls:
			return id
	return ""

# ---- applying for a class: the guild's requirements (classes.gd APPLY_REQ) ----

static func apply_rows(cls: String, char_level: int, skills: Dictionary) -> Array:
	var sk := key_skill(cls)
	var need_lv := int(Classes.APPLY_REQ.level)
	var need_sk := int(Classes.APPLY_REQ.skill)
	return [
		{"key": "level", "ok": char_level >= need_lv, "text": "Character level %d (you are %d)" % [need_lv, char_level]},
		{"key": "skill", "ok": level(skills, sk) >= need_sk, "text": "%s level %d (you are %d)" % [SKILLS[sk].name, need_sk, level(skills, sk)]},
	]

static func can_apply(cls: String, char_level: int, skills: Dictionary) -> bool:
	return apply_rows(cls, char_level, skills).all(func(r): return r.ok)

# "" when some class is open, else what is missing in one sentence
static func apply_refusal(char_level: int, skills: Dictionary) -> String:
	for c in Classes.base_ids():
		if can_apply(c, char_level, skills):
			return ""
	var need_lv := int(Classes.APPLY_REQ.level)
	var need_sk := int(Classes.APPLY_REQ.skill)
	var has_skill: bool = Classes.base_ids().any(func(c): return level(skills, key_skill(c)) >= need_sk)
	var parts: Array = []
	if char_level < need_lv:
		parts.append("to be level %d (you are %d)" % [need_lv, char_level])
	if not has_skill:
		parts.append("one of your skills at level %d for its class" % need_sk)
	if char_level < need_lv:
		return "You need " + ", and ".join(parts) + "."
	return "You need " + str(parts[0]) + "."

# saved data: unknown ids drop, numbers are clamped
static func clean_skills(d) -> Dictionary:
	var out := {}
	if not d is Dictionary:
		return out
	for id in ORDER:
		var e = d.get(id, null)
		if e is Dictionary:
			var lv := clampi(int(e.get("lv", 0)), 0, MAX_LV)
			var x := clampf(float(e.get("xp", 0.0)), 0.0, float(xp_at(MAX_LV)))
			out[id] = {"lv": lv, "xp": maxf(x, float(xp_at(lv)))}
	return out

static func clean_nodes(a) -> Array:
	var out: Array = []
	if a is Array:
		for n in a:
			if n is String and NODES.has(n) and not out.has(n):
				out.append(n)
	return out
