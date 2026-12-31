extends RefCounted
const Classes := preload("res://scripts/classes.gd")
# Class arts (PLANS.md "Classes": each class's signature arts). Three per class; a promoted class keeps the arts of the classes before it
# (hotbar keys 1-9: actions art1-art9).
# Magic arts carry a `tier` 1-6 (magic.gd: circles, cast time, chant); weapon arts have none.
# Data here; player.gd performs them (_use_art) and hud.gd draws the hotbar. Arts not built yet are listed with `todo` so the
# hotbar can show what is coming. Costs: sp = stamina, mp = mana; cd = cooldown in seconds.

const ARTS := {
	# Swordsman
	"power_slash": {"name": "Power Slash", "class": "swordsman", "slot": 1, "sp": 22, "mp": 0, "cd": 4.0,
		"desc": "A heavy cleave that sends enemies flying.",
		"text": "A heavy forward cleave (x2.6) that sends enemies flying."},
	"whirlwind": {"name": "Whirlwind", "class": "swordsman", "slot": 2, "sp": 30, "mp": 0, "cd": 8.0,
		"ground": true, "desc": "Spin and hit everything around you.",
		"text": "Three spinning cuts that hit everything around you."},
	"war_cry": {"name": "War Cry", "class": "swordsman", "slot": 3, "sp": 0, "mp": 12, "cd": 20.0,
		"desc": "Boosts your attack for 12 s; nearby enemies turn on you.",
		"text": "+30% attack for 12 s; nearby enemies flinch and turn on you."},
	# Guardian (Swordsman upgrade)
	"shield_bash": {"name": "Shield Bash", "class": "guardian", "slot": 1, "sp": 15, "mp": 0, "cd": 3.5,
		"desc": "Slam your shield to stun the enemy ahead.",
		"text": "Slam your shield forward: the enemy in front is stunned."},
	"parry_counter": {"name": "Parry Counter", "class": "guardian", "slot": 2, "sp": 10, "mp": 0, "cd": 6.0,
		"desc": "Brace, parry the next blow and strike back hard.",
		"text": "Brace for a second: a blow that lands is parried and answered with a crushing counter."},
	"rally": {"name": "Rally", "class": "guardian", "slot": 3, "sp": 0, "mp": 15, "cd": 25.0,
		"desc": "More defence and slow healing for 12 s.",
		"text": "+40% defence and steady healing for 12 s."},
	# Mage (spells use magic attack, INT; their element meets the monster's resistances)
	"fire_bolt": {"tier": 1, "name": "Fire Bolt", "class": "mage", "slot": 1, "sp": 0, "mp": 8, "cd": 1.2,
		"desc": "Hurl a bolt of fire that leaves the target burning.",
		"text": "A bolt of fire (x2.2) that sets the target burning for 3 s."},
	"ice_lance": {"tier": 1, "name": "Ice Lance", "class": "mage", "slot": 2, "sp": 0, "mp": 12, "cd": 4.0,
		"desc": "A lance of ice that chills and slows.",
		"text": "A lance of ice (x1.8) that chills: slowed for 4 s."},
	"thunder": {"tier": 2, "name": "Thunder", "class": "mage", "slot": 3, "sp": 0, "mp": 20, "cd": 8.0,
		"desc": "Lightning that stuns and jumps to nearby foes.",
		"text": "Lightning strikes the target (x2.6, stuns) and leaps to two more nearby."},
	# Acolyte
	"heal": {"tier": 1, "name": "Heal", "class": "acolyte", "slot": 1, "sp": 0, "mp": 14, "cd": 6.0,
		"desc": "Restore a third of your health.",
		"text": "Restore 35% of your HP (Blessing: +20%)."},
	"barrier": {"tier": 2, "name": "Barrier", "class": "acolyte", "slot": 2, "sp": 0, "mp": 18, "cd": 18.0,
		"desc": "A shield that soaks up damage for 10 s.",
		"text": "A shield that absorbs damage worth 40% of your HP, for 10 s."},
	"holy_smite": {"tier": 2, "name": "Holy Smite", "class": "acolyte", "slot": 3, "sp": 0, "mp": 16, "cd": 5.0,
		"desc": "A pillar of light that hurts everything around the target.",
		"text": "A column of holy light on the target (x2.4, light): hits everything around it."},
	# Archer (arrows: pierce damage; Hawk Eye makes aimed shots crit more)
	"charged_shot": {"name": "Charged Shot", "class": "archer", "slot": 1, "sp": 15, "mp": 0, "cd": 3.0,
		"stages": [1.6, 2.4, 3.4], "times": [0.5, 1.0, 1.5], "hold": 3.0,
		"desc": "Hold the key to charge a heavy arrow that pierces every enemy in line.",
		"text": "Hold to charge, rooted: x1.6 / x2.4 / x3.4 at 0.5 / 1.0 / 1.5 s. Release to loose (it looses itself at 3 s). Pierces every enemy in its line and knocks them back."},
	"multishot": {"name": "Multishot", "class": "archer", "slot": 2, "sp": 20, "mp": 0, "cd": 6.0,
		"mult": 1.5, "desc": "Loose five arrows in a fan.",
		"text": "Five arrows in a fan (x1.5 each)."},
	"trap": {"name": "Trap", "class": "archer", "slot": 3, "sp": 10, "mp": 0, "cd": 12.0,
		"ground": true, "desc": "Set a snare: the first enemy to step in is held.",
		"text": "Set a snare at your feet: the first enemy to step in is caught (x1.5) and held for 2.5 s. Two at a time."},
	# Thief (Shadow Step: backstabs always crit)
	"backstab": {"name": "Backstab", "class": "thief", "slot": 1, "sp": 18, "mp": 0, "cd": 5.0,
		"ground": true, "desc": "Slip behind the target and stab. Always a critical.",
		"text": "Step through the shadows behind the target and stab (x3.0, always critical)."},
	"smoke_bomb": {"name": "Smoke Bomb", "class": "thief", "slot": 2, "sp": 15, "mp": 0, "cd": 14.0,
		"desc": "A smoke cloud: enemies inside cannot see you.",
		"text": "A cloud of smoke for 5 s: enemies inside lose sight of you and cannot attack."},
	"steal": {"name": "Steal", "class": "thief", "slot": 3, "sp": 8, "mp": 0, "cd": 6.0,
		"ground": true, "desc": "Lift gold from the enemy in front of you.",
		"text": "Lift gold from the enemy in front of you (once per enemy; LUK helps)."},
	# Monk (Acolyte upgrade; fists: blunt damage; Flow: chained hits speed up attacks)
	"rush_combo": {"name": "Rush Combo", "class": "monk", "slot": 1, "sp": 20, "mp": 0, "cd": 6.0,
		"ground": true, "desc": "A flurry of punches ending in a launching blow.",
		"text": "Six lightning punches (x0.7) and a last blow (x1.5) that sends the enemy flying."},
	"ki_blast": {"tier": 1, "name": "Ki Blast", "class": "monk", "slot": 2, "sp": 0, "mp": 10, "cd": 3.0,
		"desc": "Push out a ball of force that staggers.",
		"text": "Push your ki out from the palms as a ball of force (x2.0) that staggers."},
	"counter_stance": {"name": "Counter Stance", "class": "monk", "slot": 3, "sp": 10, "mp": 0, "cd": 7.0,
		"ground": true, "desc": "Turn the next blow aside and hit back with a critical hook.",
		"text": "Wait for the blow: it is turned aside and answered with a crushing hook (critical)."},
	# Tamer (one partner at a time; tamer.gd has the rules, monster.gd the partner)
	"tame": {"tier": 1, "cast": 1.2, "name": "Tame", "class": "tamer", "slot": 1, "sp": 0, "mp": 15, "cd": 4.0,
		"desc": "Try to make a weakened monster your partner.",
		"text": "Try to calm the monster you are locked on to or aiming at (within 7 m). Lower HP gives a better chance, higher levels a worse one; it is never certain, and failing angers it. Not on people, bosses or contract targets."},
	"command": {"name": "Command", "class": "tamer", "slot": 2, "sp": 10, "mp": 0, "cd": 3.0,
		"desc": "Send your partner at an enemy, or call it back.",
		"text": "Your partner goes for the enemy you are locked on to or aiming at (within 25 m) with +30% damage for 6 s. With none there, it comes back to heel."},
	"beast_heal": {"tier": 1, "name": "Beast Heal", "class": "tamer", "slot": 3, "sp": 0, "mp": 14, "cd": 8.0,
		"desc": "Heal your partner, or wake it if it has fainted.",
		"text": "Restore 45% of your partner's HP. A fainted partner stands up at once with half its HP."},
	# ---- tree arts (skills.gd: the root of each skill tree). Any weapon, no proficiency; "tree" marks them, "skill" is theirs ----
	"rising_cut": {"tree": true, "skill": "sword", "class": "", "slot": 0, "name": "Rising Cut", "icon": "power_slash", "sp": 18, "mp": 0, "cd": 5.0,
		"mult": 1.8, "desc": "An upward cut that lifts the enemy.", "text": "An upward cut (x1.8) with any weapon that lifts the enemy."},
	"aimed_shot": {"tree": true, "skill": "archery", "class": "", "slot": 0, "name": "Aimed Shot", "icon": "charged_shot", "sp": 12, "mp": 0, "cd": 4.0,
		"mult": 1.6, "draw": 0.25, "speed": 85.0, "far": 20.0, "far_bonus": 0.4, "desc": "A quick snap shot that always crits. Needs a bow.",
		"text": "A snap shot (x1.6) that always crits, +40% when the target is 20 m or more away. No charge. Needs a bow in hand."},
	"blast": {"tree": true, "skill": "magic", "class": "", "slot": 0, "tier": 1, "name": "Blast", "icon": "ki_blast", "sp": 0, "mp": 6, "cd": 1.5,
		"mult": 1.6, "off_mult": 0.6, "focus": ["staff", "wand", "tome"], "desc": "A plain mana bolt; weaker without a staff, wand or tome.",
		"text": "A bolt of plain mana: x1.6 magic attack with a staff, wand or tome in hand, x0.96 without one."},
	"minor_heal": {"tree": true, "skill": "faith", "class": "", "slot": 0, "tier": 1, "name": "Minor Heal", "icon": "heal", "sp": 0, "mp": 10, "cd": 8.0,
		"heal": 0.15, "desc": "Restore a little health.", "text": "Restore 15% of your HP."},
	"sneak": {"tree": true, "skill": "stealth", "class": "", "slot": 0, "name": "Sneak", "icon": "shadow_cloak", "sp": 0, "mp": 0, "cd": 20.0,
		"dur": 15.0, "notice": 0.45, "desc": "Crouch unseen for a while. Press again to stop.",
		"text": "Crouch and move quietly for 15 s: monsters notice you only at under half their usual distance. Press again to stop."},
	"calm_beast": {"tree": true, "skill": "taming", "class": "", "slot": 0, "tier": 1, "name": "Calm Beast", "icon": "lullaby", "sp": 0, "mp": 6, "cd": 6.0,
		"dur": 6.0, "range": 12.0, "desc": "A beast stops chasing you for a while.",
		"text": "A monster within 12 m (not a boss or a person) stops chasing you for 6 s."},
	"brace": {"tree": true, "skill": "defence", "class": "", "slot": 0, "name": "Brace", "icon": "rally", "sp": 15, "mp": 0, "cd": 15.0,
		"dur": 6.0, "def": 0.2, "desc": "More defence for a few seconds.", "text": "+20% defence for 6 s."},
	"palm_strike": {"tree": true, "skill": "martial", "class": "", "slot": 0, "name": "Palm Strike", "icon": "rush_combo", "sp": 12, "mp": 0, "cd": 4.0,
		"mult": 1.5, "desc": "An open-hand strike that staggers.", "text": "An unarmed strike (x1.5) that staggers what it hits."},
	# the second art of each class skill (M4.8r), learned at skill level 2
	"sweeping_cut": {"tree": true, "skill": "sword", "class": "", "slot": 0, "name": "Sweeping Cut", "icon": "whirlwind", "sp": 16, "mp": 0, "cd": 6.0,
		"mult": 1.2, "range": 3.0, "desc": "A wide arc in front.", "text": "A wide arc (x1.2) with any weapon that hits everything in front within 3 m."},
	"pinning_shot": {"tree": true, "skill": "archery", "class": "", "slot": 0, "name": "Pinning Shot", "icon": "trap", "sp": 14, "mp": 0, "cd": 6.0,
		"mult": 1.0, "slow": 3.0, "draw": 0.35, "desc": "An arrow that slows. Needs a bow.", "text": "A quick-drawn arrow (x1.0) that halves its target's speed for 3 s. Needs a bow in hand."},
	"arc_burst": {"tree": true, "skill": "magic", "class": "", "slot": 0, "tier": 1, "name": "Arc Burst", "icon": "war_cry", "sp": 0, "mp": 10, "cd": 6.0,
		"mult": 1.2, "range": 4.0, "desc": "A burst of mana around you.", "text": "A burst of mana (x1.2 magic attack) around you, 4 m, that knocks enemies back."},
	"sacred_spark": {"tree": true, "skill": "faith", "class": "", "slot": 0, "tier": 1, "name": "Sacred Spark", "icon": "holy_smite", "sp": 0, "mp": 8, "cd": 5.0,
		"mult": 1.2, "drain": 0.5, "desc": "A holy bolt that heals you.", "text": "A holy bolt (x1.2 magic attack) that heals you for half the damage it deals."},
	"shadow_step": {"tree": true, "skill": "stealth", "class": "", "slot": 0, "name": "Shadow Step", "icon": "backstab", "sp": 10, "mp": 0, "cd": 10.0,
		"range": 8.0, "window": 2.0, "ground": true, "desc": "Blink behind a target.", "text": "Blink behind a target within 8 m. A dagger hit within 2 s counts as a backstab."},
	"beast_ally": {"tree": true, "skill": "taming", "class": "", "slot": 0, "tier": 1, "name": "Beast Ally", "icon": "beast_rage", "sp": 0, "mp": 12, "cd": 20.0,
		"dur": 15.0, "range": 12.0, "desc": "A beast fights beside you for a while.",
		"text": "A beast within 12 m (not a boss, person or contract target) fights beside you for 15 s, then stays calm 3 s. One at a time."},
}

# the cast time an art sets itself, in seconds (0: the tier's own)
static func cast_of(id: String) -> float:
	return float(ARTS.get(id, {}).get("cast", 0.0))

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
				out.append([n, {"name": n, "class": c, "desc": "Not awakened yet.", "todo": true}] if n != "" else ["", {}])
	return out
