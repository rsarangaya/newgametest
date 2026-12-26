extends RefCounted
# The class quests (M4.8a, PLANS.md "M4.8"): pure data, no nodes, no preload of the engine (quests.gd merges DEFS and sidequests.gd's
# PEOPLE at load). They are side quests with "cls" (the first class of your line) and "min_class_level"; "class_trial": true marks the
# one that replaces the yeti trial for that class (classes.gd trial_for). Outcomes may give a "perk" (PERKS) and a "title".

const INN_DOOR := Vector2(-18.9, 1.0)
const GUILD_DOOR := Vector2(0.0, -15.9)
# where the three possessed objects hop, off the roads and clear of walls (the last is where the torn pages lie)
const POSSESSED := [Vector2(-29.0, 7.0), Vector2(22.0, 13.0), Vector2(-11.0, -38.0)]
const GRIMOIRE := Vector2(-34.0, -94.0)          # its hiding place: a ring of standing stones north-west of the north gate
const WARLORD := Vector2(121.0, -103.0)          # in the goblin den
const RACK := Vector2(116.3, -112.8)             # the trophy rack by the big tent
const RACK_READ := Vector2(116.55, -111.55)      # where you stand to take from it
const DEN_AT := Vector2(118.0, -104.0)

# who sets the trial of a class that has one (the guild's words)
const MENTORS := {"swordsman": "Corwin at The Sleeping Slime", "mage": "Magister Orla in the guild hall"}

const PERKS := {
	"notched_stance": {"name": "Notched Stance", "text": "Blocking takes 20% less damage."},
	"sealbound": {"name": "Sealbound", "text": "Fire Bolt and Ice Lance are cast at tier 2."},
}

# the Talking grimoire's remarks, while worn
const GRIMOIRE_KILL := [
	"Another one down. I shall add it to my index.",
	"Sloppy wrist work. Effective, but sloppy.",
	"I have read of better spellcasters. Not many, I admit.",
	"Did you see its face? Page ninety-four, footnote three.",
]
const GRIMOIRE_LOW := ["You are bleeding on my binding. Retreat.", "I refuse to be inherited by a goblin. Drink something."]
const GRIMOIRE_LEVEL := ["A new level. I suppose you are welcome.", "Growth. How tediously predictable. Well done."]

static var DEFS := {
	"notched_1": {"title": "The Notched Blade", "giver": "Corwin", "giver_npc": "corwin", "rank": "F", "side": true, "cls": "swordsman", "min_class_level": 5,
		"desc": "Corwin, an old swordsman at The Sleeping Slime, will teach you a thing or two, if you can stand in front of him first.",
		"offer": "A swordsman, eh? Your stance is all elbows. Spar with me and I will tell you something worth hearing.",
		"accepted": "Good. Say the word when you are ready. I'll meet you outside; I don't bruise as easy as I look.",
		"objectives": [
			{"type": "spar", "npc": "corwin", "text": "Spar with Corwin", "mark": INN_DOOR},
			{"type": "talk", "npc": "corwin", "text": "Talk to Corwin", "mark": INN_DOOR, "says": [
				"You fight like you mean it. That is half of it.",
				"I carried a blade with a notch in it for thirty years. The goblins of the north-east den took it off me as a trophy.",
				"I am too old to fetch it back. Remember that, for when you are ready."]}],
		"reward": {"gold": 60, "xp": 150, "points": 0, "items": []},
		"rel": [["corwin", 1, "swords"]],
		"line": "Here. Coin for your trouble, and my thanks for yours."},
	"notched_trial": {"title": "Class Trial: The Notched Blade", "giver": "Corwin", "giver_npc": "corwin", "rank": "E", "side": true, "cls": "swordsman",
		"class_trial": true, "prereq": "notched_1", "min_class_level": 10, "min_rank": "E",
		"desc": "Corwin's old sword hangs on the goblins' trophy rack. Their warlord will not give it up without a fight.",
		"offer": "The den has a new warlord, and my old sword is on his trophy rack. Bring it out of there. That is your trial.",
		"accepted": "North-east, past the ruins road. He swings from the shoulder: watch for it.",
		"objectives": [
			{"type": "kill", "kind": "goblin_warlord", "n": 1, "label": "the goblin warlord", "mark": DEN_AT},
			{"type": "clue", "spots": [RACK_READ], "area": "the goblins' trophy rack", "mark": RACK_READ, "gives": ["notched_relic"], "verbs": ["Take the blade"], "quiet": true,
				"texts": ["Among the trophies hangs an old sword with a notch in its edge."]},
			{"type": "choice", "key": "blade", "npc": "corwin", "text": "Decide what to do with the notched blade", "mark": INN_DOOR,
				"tell": ["...That is it. I would know that notch anywhere."],
				"prompt": "You won it, so you may as well say: is it going back on my hip, or staying on yours?",
				"options": [{"id": "return", "text": "Give it back", "line": "You would give an old man his sword? ...Hand it over, then."},
					{"id": "keep", "text": "Keep it", "line": "Hm. It's yours, then."}]},
			{"type": "deliver", "item": "notched_relic", "n": 1, "npc": "corwin", "if": "blade=return", "text": "Hand Corwin his blade", "mark": INN_DOOR,
				"thanks": "There you are, old friend."}],
		"reward": {"gold": 200, "xp": 400, "points": 0, "items": []},
		"outcomes": {
			"blade=return": {"perk": "notched_stance", "rel": [["corwin", 2, "friend"]],
				"line": "Keep the guard I teach you; keep the sword where it belongs. You've passed."},
			"blade=keep": {"reward": {"items": [["notched_blade", 1]]}, "rel": [["corwin", 0, "disappointed"]],
				"line": "You passed. Use it well. I won't ask for it again."}}},
	"overdue_1": {"title": "Overdue", "giver": "Magister Orla", "giver_npc": "orla", "rank": "F", "side": true, "cls": "mage", "min_class_level": 5,
		"desc": "A grimoire has escaped the guild archive and is possessing things around town.",
		"offer": "A book has left my shelf. Without permission. It is making crates hop. Would you quiet them?",
		"accepted": "Three of them, last I counted. Look about town. Do not let it see you counting.",
		"objectives": [
			{"type": "kill", "kind": "possessed", "n": 3, "label": "possessed objects", "mark": Vector2(-29.0, 7.0)},
			{"type": "clue", "spots": [Vector2(-11.0, -38.0)], "area": "the last disturbance", "mark": Vector2(-11.0, -38.0), "verbs": ["Read the torn pages"], "quiet": true,
				"texts": ["Torn pages, scribbled over: the book flew out past the north gate, to the old standing stones."]},
			{"type": "talk", "npc": "orla", "text": "Tell Magister Orla", "mark": GUILD_DOOR}],
		"reward": {"gold": 60, "xp": 150, "points": 0, "items": []},
		"rel": [["orla", 1, "books"]],
		"line": "Past the north gate. Naturally. It always did like a dramatic exit."},
	"overdue_trial": {"title": "Class Trial: Overdue", "giver": "Magister Orla", "giver_npc": "orla", "rank": "E", "side": true, "cls": "mage",
		"class_trial": true, "prereq": "overdue_1", "min_class_level": 10, "min_rank": "E",
		"desc": "The grimoire is hiding among the standing stones outside the walls. Bring it to heel.",
		"offer": "The book is at the standing stones, north-west of the gate, and it is in a mood. Retrieving it is your trial.",
		"accepted": "Do try not to get ink on your robes.",
		"objectives": [
			{"type": "reach", "at": GRIMOIRE, "r": 6.0, "label": "the standing stones", "mark": GRIMOIRE},
			{"type": "kill", "kind": "grimoire", "n": 1, "label": "the grimoire", "mark": GRIMOIRE},
			{"type": "choice", "key": "grimoire", "npc": "grimoire", "text": "Decide the grimoire's fate", "mark": GRIMOIRE,
				"tell": ["Oof. Very well. You have bested a book."],
				"prompt": "Seal me in a box, or take me along? I know things no shelf has heard.",
				"options": [{"id": "seal", "text": "Seal it", "line": "A box. How original. ...Very well."},
					{"id": "bargain", "text": "Strike a bargain", "line": "Excellent. I will try not to judge your handwriting."}]},
			{"type": "talk", "npc": "orla", "text": "Tell Magister Orla", "mark": GUILD_DOOR}],
		"reward": {"gold": 200, "xp": 400, "points": 0, "items": []},
		"outcomes": {
			"grimoire=seal": {"perk": "sealbound", "rel": [["orla", 2, "friend"]],
				"line": "Sealed and catalogued. The words you pried from it are yours now: you will find your spells come easier."},
			"grimoire=bargain": {"reward": {"items": [["talking_grimoire", 1]]}, "rel": [["orla", 0, "uneasy"], ["grimoire", 1, "bargain"]],
				"line": "You made a bargain with it. ...I am not going to ask. Return it if it talks too much."}}},
}

# who stands where: the talk window's name, height (for framing) and lines by quest state (talkview.gd greeting)
const PEOPLE := {
	"corwin": {"name": "Corwin", "title": "Corwin", "h": 1.75, "lines": {
		"after:notched_trial.blade=return": ["My sword is home. Keep your guard up, like I showed you."],
		"after:notched_trial.blade=keep": ["Hm. It suits you, I suppose. That's all I have to say."],
		"done:notched_1": ["Those goblins still have my old blade. Come back when you have grown."],
		"active:notched_1": ["Outside, when you are ready."],
		"default": ["Hm. A good day to sit still."]}},
	"orla": {"name": "Magister Orla", "title": "Magister Orla", "h": 1.7, "lines": {
		"after:overdue_trial.grimoire=seal": ["The box has not rattled once. A fine piece of work."],
		"after:overdue_trial.grimoire=bargain": ["I can hear it from here. Do be careful what you promise it."],
		"done:overdue_1": ["The book is still out there. I am keeping its shelf warm."],
		"active:overdue_1": ["Anything hopping? Do not let it see you counting."],
		"default": ["Archive hours are whenever I say they are."]}},
	"grimoire": {"name": "The grimoire", "title": "the grimoire", "h": 0.8, "lines": {
		"default": ["..."]}},
}
# the people who are met the first time they speak to you (relations.gd)
const MEET_ON_TALK := ["corwin", "orla"]

# the trial quest of a first class ("" when it has none yet)
static func trial_of(cls: String) -> String:
	for id in DEFS:
		var d: Dictionary = DEFS[id]
		if bool(d.get("class_trial", false)) and str(d.cls) == cls:
			return str(id)
	return ""

# a saved perk list: known ids only, once each
static func clean_perks(v) -> Array:
	var out: Array = []
	if v is Array:
		for p in v:
			if PERKS.has(str(p)) and not out.has(str(p)):
				out.append(str(p))
	return out
