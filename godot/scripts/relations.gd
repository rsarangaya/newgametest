extends RefCounted
# The people the player knows (M4.6c, DESIGN "Relationships"): data and pure helpers, no nodes. The saved state is
# player.relations: id -> {"aff": -1..3, "met": key, "note": key, "n": order met}. Shown by friendview.gd (K).

const AFFINITY := {-1: "Rival", 0: "Stranger", 1: "Acquaintance", 2: "Friend", 3: "Close friend"}
const AFF_COL := {-1: Color(0.95, 0.4, 0.35), 0: Color(0.6, 0.65, 0.75), 1: Color(0.5, 0.75, 1.0), 2: Color(0.5, 0.9, 0.55), 3: Color(1.0, 0.82, 0.3)}

# who can be met: the first "note" is the one a new acquaintance gets
const PEOPLE := {
	"elise": {"name": "Elise", "where": "The Adventurer's Guild, Aldwick", "tag": "Receptionist", "col": Color(0.85, 0.55, 0.35),
		"met": {"registered": "Registered you at the Adventurer's Guild."},
		"notes": {"desk": "Keeps the guild's books. Hand in jobs and apply for a class at her desk."}},
	"garrick": {"name": "Garrick", "where": "The Adventurer's Guild, Aldwick", "tag": "Rank C veteran", "col": Color(0.45, 0.55, 0.35),
		"met": {"pocket": "Congratulated you on registering and gave you pocket money."},
		"notes": {"veteran": "Watches the hall with his arms folded. Says to buy a weapon and a potion before anything else."}},
	"brann": {"name": "Brann the Boulder", "where": "The Sleeping Slime, Aldwick", "tag": "Rank D brawler", "col": Color(0.7, 0.35, 0.3),
		"met": {"callout": "Called you out in The Sleeping Slime."},
		"notes": {"rival": "Says a Novice is nobody and wants you to step outside.",
			"beaten": "Yielded in the brawl. Says to call him if a dungeon ever needs clearing."}},
	"marta": {"name": "Marta", "where": "The square, Aldwick", "tag": "Baker", "col": Color(0.82, 0.62, 0.35),
		"met": {"bread": "Asked you where her flour keeps going."},
		"notes": {"chase": "Thinks the town is safer with you around.", "feed": "Gave a kobold a job on your word."}},
	"pip": {"name": "Pip", "where": "Marta's stall, Aldwick", "tag": "Kobold helper", "col": Color(0.72, 0.45, 0.3),
		"met": {"hideout": "Found hiding behind crates by the west wall."},
		"notes": {"helper": "Carries Marta's sacks and remembers who fed him."}},
	"lina": {"name": "Lina", "where": "By the fountain, Aldwick", "tag": "Townswoman", "col": Color(0.55, 0.7, 0.85),
		"met": {"fountain": "Asked you to carry a letter to Tomas."},
		"notes": {"courier": "You carried her letter and asked nothing about it.", "teased": "Calls you the town's best reader. Not entirely annoyed."}},
	"tomas": {"name": "Tomas", "where": "Ironhand Smithy, Aldwick", "tag": "Smith's apprentice", "col": Color(0.5, 0.5, 0.58),
		"met": {"smithy": "You brought him a letter from Lina."},
		"notes": {"letter": "Keeps Lina's letter in his apron pocket.", "laughed": "Laughed when you admitted reading it. Shares the secret."}},
	# M4.7b: The Weeping Well
	"hanne": {"name": "Hanne", "where": "By the old well, Aldwick", "tag": "Neighbour", "col": Color(0.6, 0.55, 0.7),
		"met": {"well": "Told you she hears crying from the old well."},
		"notes": {"worried": "Hears a child crying at night, and cannot sleep for it.", "rest": "Grateful the church brought the child to rest.",
			"peace": "Says the well is quiet now, and the child at peace."}},
	"priest": {"name": "Father Anselm", "where": "Church of the Dawn, Aldwick", "tag": "Priest", "col": Color(0.9, 0.85, 0.55),
		"met": {"history": "Told you the history of the old well."},
		"notes": {"history": "Remembers the winter the girl went missing.", "grateful": "Grateful you brought the matter to the church.",
			"meddled": "Thinks you meddled with the dead."}},
	# M4.8a: the class quests
	"corwin": {"name": "Corwin", "where": "The Sleeping Slime, Aldwick", "tag": "Old swordsman", "col": Color(0.62, 0.66, 0.72),
		"met": {"inn": "Watched you come in and looked at your stance."},
		"notes": {"swords": "Says the goblins of the north-east den have his old blade.", "friend": "You brought his sword home. He calls you a swordsman.",
			"disappointed": "You kept his old blade. He has little to say about it."}},
	"orla": {"name": "Magister Orla", "where": "The Adventurer's Guild, Aldwick", "tag": "Archivist", "col": Color(0.6, 0.45, 0.8),
		"met": {"archive": "Asked you about a book that left her shelf."},
		"notes": {"books": "Keeps the guild archive, and counts her books daily.", "friend": "Sealed the grimoire with you. Counts you a friend.",
			"uneasy": "Does not like the bargain you made with that book."}},
	"grimoire": {"name": "The grimoire", "where": "In your pack", "tag": "Talking book", "col": Color(0.75, 0.5, 0.95),
		"met": {"bargain": "Struck a bargain with you at the standing stones."},
		"notes": {"bargain": "Comments on your fighting whether or not you ask."}},
	# M4.8b: the Archer and Acolyte quests
	"wren": {"name": "Wren", "where": "Outside the north gate, Aldwick", "tag": "Huntress", "col": Color(0.5, 0.65, 0.35),
		"met": {"range": "Sized up your bow from across the grass."},
		"notes": {"range": "Says poachers are hunting the woods.", "friend": "You reported the poachers. She calls you a hunter.",
			"suspicious": "Suspects the camp was not empty when you found it."}},
	"hask": {"name": "Hask", "where": "A poachers' camp", "tag": "Poacher", "col": Color(0.6, 0.4, 0.3),
		"met": {"camp": "Met you at the end of your arrow."},
		"notes": {"hates": "Hates you. You handed him to the guild.", "paid": "Paid you off, and thinks you are friends."}},
	"maren": {"name": "Sister Maren", "where": "Church of the Dawn, Aldwick", "tag": "Sister", "col": Color(0.6, 0.7, 0.9),
		"met": {"nave": "Asked you about the pilgrims' road."},
		"notes": {"bell": "Heard the shrine bell ring and thanks you for it.", "friend": "Brought Ysolde home. She counts you a friend.",
			"worried": "Worried about the black letter."}},
	"ysolde": {"name": "Ysolde", "where": "The pilgrims' road", "tag": "Pilgrim", "col": Color(0.8, 0.7, 0.55),
		"met": {"road": "Walked the pilgrims' road with you."},
		"notes": {"friend": "Free of the charm, and staying at the church.", "lost": "Lost to the charm."}},
	"mira": {"name": "Mira", "where": "The old well, Aldwick", "tag": "A child's ghost", "col": Color(0.65, 0.8, 1.0),
		"met": {"well": "Waits by the well for someone who never came."},
		"notes": {"promise": "Waits for him still. She does not know how long it has been.", "peace": "At peace."}},
}

# Garrick's words and the pocket money: the cheapest dagger a level 1 can wear (hunting knife, 21) and light armour piece (hide, 21) at
# the smithy and a health potion (25), rounded up to 10. friendtest checks it against the shop data.
const POCKET := 70
const GARRICK_LINES := [
	"Hold up. That's a fresh card in your hand, isn't it? Congratulations.",
	"A word of advice: buy a dagger at the smithy, or a bow or sword if your skill wants one.",
	"Then a healing potion at Aldwick Goods. Armour when there's coin to spare.",
	"Here, take this. Call it a welcome from an old hand.",
]
# what he says afterwards, by guild rank (standee.gd lines_for)
const GARRICK_AFTER := {
	"default": ["Spent it well? Good.", "Rest at the inn when the road has worn you down."],
	"F": ["Mind the slimes. Even they can knock you flat.", "Armour first, pride second."],
	"E": ["Rank E already. You've used that money better than I did.", "Keep a potion in your belt, always."],
}

# the key of how this person is met (the first one listed)
static func first_met(id: String) -> String:
	return str((info(id).get("met", {"": ""}) as Dictionary).keys()[0])

static func has(id: String) -> bool:
	return PEOPLE.has(id)

static func info(id: String) -> Dictionary:
	return PEOPLE.get(id, {})

static func affinity_word(aff: int) -> String:
	return str(AFFINITY.get(clampi(aff, -1, 3), "Stranger"))

static func known(pl, id: String) -> bool:
	return (pl.relations as Dictionary).has(id)

# a first meeting; someone already known stays as they are
static func meet(pl, id: String, met_key: String, aff: int) -> void:
	if not has(id) or known(pl, id):
		return
	pl.relations[id] = {"aff": clampi(aff, -1, 3), "met": met_key, "note": str((PEOPLE[id].notes as Dictionary).keys()[0]), "n": (pl.relations as Dictionary).size()}

static func set_aff(pl, id: String, aff: int, note_key: String) -> void:
	if not known(pl, id):
		return
	pl.relations[id].aff = clampi(aff, -1, 3)
	pl.relations[id].note = note_key

# what the card says beats a stale record: Brann beaten is a friend (the window asks when it opens)
static func sync(pl) -> void:
	# Mira is listed only while her chain is running, or for ever after her business was finished (M4.7b). The quest state is read
	# plainly: quests.gd preloads this file
	if known(pl, "mira") and not (pl.quests.active as Dictionary).has("well"):
		var at_peace: bool = int((pl.quests.done as Dictionary).get("well", 0)) > 0 and str((pl.quests.get("choices", {}) as Dictionary).get("well.fate", "")) == "business"
		if not at_peace:
			(pl.relations as Dictionary).erase("mira")
	if str(pl.guild.get("bully", "")) == "won" and (not known(pl, "brann") or int(pl.relations.brann.aff) < 2):
		meet(pl, "brann", "callout", -1)
		set_aff(pl, "brann", 2, "beaten")

# ids in meeting order
static func list(pl) -> Array:
	var out: Array = (pl.relations as Dictionary).keys()
	out.sort_custom(func(a, b): return int(pl.relations[a].n) < int(pl.relations[b].n))
	return out

static func met_text(pl, id: String) -> String:
	return str((info(id).get("met", {}) as Dictionary).get(pl.relations[id].met, ""))

static func note_text(pl, id: String) -> String:
	return str((info(id).get("notes", {}) as Dictionary).get(pl.relations[id].note, ""))

# a saved state: unknown people and broken entries are dropped
static func sanitize(d) -> Dictionary:
	var out := {}
	if not (d is Dictionary):
		return out
	for id in d:
		var e = d[id]
		if not has(str(id)) or not (e is Dictionary):
			continue
		out[str(id)] = {"aff": clampi(int(e.get("aff", 0)), -1, 3), "met": str(e.get("met", "")), "note": str(e.get("note", "")), "n": int(e.get("n", out.size()))}
	return out

# a save from before relations: the people it has certainly met
static func derive(guild: Dictionary) -> Dictionary:
	var out := {}
	if guild.has("rank"):
		out["elise"] = {"aff": 1, "met": "registered", "note": "desk", "n": 0}
	if str(guild.get("bully", "")) == "won":
		out["brann"] = {"aff": 2, "met": "callout", "note": "beaten", "n": out.size()}
	return out
