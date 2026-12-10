extends RefCounted
# Class arts (PLANS.md "Classes": each class's signature arts). Three per class on the hotbar (keys 1, 2, 3: actions art1-3).
# Data here; player.gd performs them (_use_art) and hud.gd draws the hotbar. Arts not built yet are listed with `todo` so the
# hotbar can show what is coming. Costs: sp = stamina, mp = mana; cd = cooldown in seconds.

const ARTS := {
	# Warrior
	"power_slash": {"name": "Power Slash", "class": "warrior", "slot": 1, "sp": 22, "mp": 0, "cd": 4.0,
		"text": "A heavy forward cleave (x2.6) that sends enemies flying."},
	"whirlwind": {"name": "Whirlwind", "class": "warrior", "slot": 2, "sp": 30, "mp": 0, "cd": 8.0,
		"text": "Three spinning cuts that hit everything around you."},
	"war_cry": {"name": "War Cry", "class": "warrior", "slot": 3, "sp": 0, "mp": 12, "cd": 20.0,
		"text": "+30% attack for 12 s; nearby enemies flinch and turn on you."},
	# Knight
	"shield_bash": {"name": "Shield Bash", "class": "knight", "slot": 1, "sp": 15, "mp": 0, "cd": 3.5,
		"text": "Slam your shield forward: the enemy in front is stunned."},
	"parry_counter": {"name": "Parry Counter", "class": "knight", "slot": 2, "sp": 10, "mp": 0, "cd": 6.0,
		"text": "Brace for a second: a blow that lands is parried and answered with a crushing counter."},
	"rally": {"name": "Rally", "class": "knight", "slot": 3, "sp": 0, "mp": 15, "cd": 25.0,
		"text": "+40% defence and steady healing for 12 s."},
	# Mage (spells use magic attack, INT; their element meets the monster's resistances)
	"fire_bolt": {"name": "Fire Bolt", "class": "mage", "slot": 1, "sp": 0, "mp": 8, "cd": 1.2,
		"text": "A bolt of fire (x2.2) that sets the target burning for 3 s."},
	"ice_lance": {"name": "Ice Lance", "class": "mage", "slot": 2, "sp": 0, "mp": 12, "cd": 4.0,
		"text": "A lance of ice (x1.8) that chills: slowed for 4 s."},
	"thunder": {"name": "Thunder", "class": "mage", "slot": 3, "sp": 0, "mp": 20, "cd": 8.0,
		"text": "Lightning strikes the target (x2.6, stuns) and leaps to two more nearby."},
	# Cleric
	"heal": {"name": "Heal", "class": "cleric", "slot": 1, "sp": 0, "mp": 14, "cd": 6.0,
		"text": "Restore 35% of your HP (Blessing: +20%)."},
	"barrier": {"name": "Barrier", "class": "cleric", "slot": 2, "sp": 0, "mp": 18, "cd": 18.0,
		"text": "A shield that absorbs damage worth 40% of your HP, for 10 s."},
	"holy_smite": {"name": "Holy Smite", "class": "cleric", "slot": 3, "sp": 0, "mp": 16, "cd": 5.0,
		"text": "A column of holy light on the target (x2.4, light): hits everything around it."},
}

# the three arts of a class, by slot: [id, data] or [name, {"todo": true}] for ones not built yet (names from classes.gd)
static func hotbar(cls: String, class_arts: Array) -> Array:
	var out := []
	for slot in [1, 2, 3]:
		var found := false
		for id in ARTS:
			if ARTS[id].class == cls and ARTS[id].slot == slot:
				out.append([id, ARTS[id]])
				found = true
				break
		if not found:
			var n: String = class_arts[slot - 1] if slot - 1 < class_arts.size() else ""
			out.append([n, {"name": n, "todo": true}] if n != "" else ["", {}])
	return out
