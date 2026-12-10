extends RefCounted
const Classes := preload("res://scripts/classes.gd")
# Class arts (PLANS.md "Classes": each class's signature arts). Three per class; a promoted class keeps the arts of the classes before it
# (hotbar keys 1-9: actions art1-art9).
# Data here; player.gd performs them (_use_art) and hud.gd draws the hotbar. Arts not built yet are listed with `todo` so the
# hotbar can show what is coming. Costs: sp = stamina, mp = mana; cd = cooldown in seconds.

const ARTS := {
	# Swordsman
	"power_slash": {"name": "Power Slash", "class": "swordsman", "slot": 1, "sp": 22, "mp": 0, "cd": 4.0,
		"text": "A heavy forward cleave (x2.6) that sends enemies flying."},
	"whirlwind": {"name": "Whirlwind", "class": "swordsman", "slot": 2, "sp": 30, "mp": 0, "cd": 8.0,
		"text": "Three spinning cuts that hit everything around you."},
	"war_cry": {"name": "War Cry", "class": "swordsman", "slot": 3, "sp": 0, "mp": 12, "cd": 20.0,
		"text": "+30% attack for 12 s; nearby enemies flinch and turn on you."},
	# Guardian (Swordsman upgrade)
	"shield_bash": {"name": "Shield Bash", "class": "guardian", "slot": 1, "sp": 15, "mp": 0, "cd": 3.5,
		"text": "Slam your shield forward: the enemy in front is stunned."},
	"parry_counter": {"name": "Parry Counter", "class": "guardian", "slot": 2, "sp": 10, "mp": 0, "cd": 6.0,
		"text": "Brace for a second: a blow that lands is parried and answered with a crushing counter."},
	"rally": {"name": "Rally", "class": "guardian", "slot": 3, "sp": 0, "mp": 15, "cd": 25.0,
		"text": "+40% defence and steady healing for 12 s."},
	# Mage (spells use magic attack, INT; their element meets the monster's resistances)
	"fire_bolt": {"name": "Fire Bolt", "class": "mage", "slot": 1, "sp": 0, "mp": 8, "cd": 1.2,
		"text": "A bolt of fire (x2.2) that sets the target burning for 3 s."},
	"ice_lance": {"name": "Ice Lance", "class": "mage", "slot": 2, "sp": 0, "mp": 12, "cd": 4.0,
		"text": "A lance of ice (x1.8) that chills: slowed for 4 s."},
	"thunder": {"name": "Thunder", "class": "mage", "slot": 3, "sp": 0, "mp": 20, "cd": 8.0,
		"text": "Lightning strikes the target (x2.6, stuns) and leaps to two more nearby."},
	# Acolyte
	"heal": {"name": "Heal", "class": "acolyte", "slot": 1, "sp": 0, "mp": 14, "cd": 6.0,
		"text": "Restore 35% of your HP (Blessing: +20%)."},
	"barrier": {"name": "Barrier", "class": "acolyte", "slot": 2, "sp": 0, "mp": 18, "cd": 18.0,
		"text": "A shield that absorbs damage worth 40% of your HP, for 10 s."},
	"holy_smite": {"name": "Holy Smite", "class": "acolyte", "slot": 3, "sp": 0, "mp": 16, "cd": 5.0,
		"text": "A column of holy light on the target (x2.4, light): hits everything around it."},
	# Archer (arrows: pierce damage; Hawk Eye makes aimed shots crit more)
	"charged_shot": {"name": "Charged Shot", "class": "archer", "slot": 1, "sp": 15, "mp": 0, "cd": 3.0,
		"text": "Draw and loose a heavy arrow (x3.0) that pierces every enemy in its line; +25% crit."},
	"multishot": {"name": "Multishot", "class": "archer", "slot": 2, "sp": 20, "mp": 0, "cd": 6.0,
		"text": "Five arrows in a fan (x1.1 each)."},
	"trap": {"name": "Trap", "class": "archer", "slot": 3, "sp": 10, "mp": 0, "cd": 12.0,
		"text": "Set a snare at your feet: the first enemy to step in is caught (x1.5) and held for 2.5 s. Two at a time."},
	# Thief (Shadow Step: backstabs always crit)
	"backstab": {"name": "Backstab", "class": "thief", "slot": 1, "sp": 18, "mp": 0, "cd": 5.0,
		"text": "Step through the shadows behind the target and stab (x3.0, always critical)."},
	"smoke_bomb": {"name": "Smoke Bomb", "class": "thief", "slot": 2, "sp": 15, "mp": 0, "cd": 14.0,
		"text": "A cloud of smoke for 5 s: enemies inside lose sight of you and cannot attack."},
	"steal": {"name": "Steal", "class": "thief", "slot": 3, "sp": 8, "mp": 0, "cd": 6.0,
		"text": "Lift gold from the enemy in front of you (once per enemy; LUK helps)."},
	# Monk (Acolyte upgrade; fists: blunt damage; Flow: chained hits speed up attacks)
	"rush_combo": {"name": "Rush Combo", "class": "monk", "slot": 1, "sp": 20, "mp": 0, "cd": 6.0,
		"text": "Six lightning punches (x0.7) and a last blow (x1.5) that sends the enemy flying."},
	"ki_blast": {"name": "Ki Blast", "class": "monk", "slot": 2, "sp": 0, "mp": 10, "cd": 3.0,
		"text": "Push your ki out from the palms as a ball of force (x2.0) that staggers."},
	"counter_stance": {"name": "Counter Stance", "class": "monk", "slot": 3, "sp": 10, "mp": 0, "cd": 7.0,
		"text": "Wait for the blow: it is turned aside and answered with a crushing hook (critical)."},
}

# the hotbar for a class: the arts of every class in its line, three per class (a Monk has the Acolyte's three on 1-3 and its
# own on 4-6). Each entry is [id, data], or [name, {"todo": true}] for arts not built yet (names from classes.gd).
static func hotbar(cls: String) -> Array:
	var out := []
	for c in Classes.lineage(cls):
		var names: Array = Classes.info(c).get("arts", [])
		for slot in [1, 2, 3]:
			var found := false
			for id in ARTS:
				if ARTS[id].class == c and ARTS[id].slot == slot:
					out.append([id, ARTS[id]])
					found = true
					break
			if not found:
				var n: String = names[slot - 1] if slot - 1 < names.size() else ""
				out.append([n, {"name": n, "todo": true}] if n != "" else ["", {}])
	return out
