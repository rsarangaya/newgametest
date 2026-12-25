extends RefCounted
# The side quests (M4.7a, PLANS.md "M4.7 Side quests"): pure data, no nodes, no preload of the engine (quests.gd merges DEFS into its
# own at load). Objectives of a side quest are done in order; "if": "<key>=<id>" makes one count only when that choice was made.
# "mark" on an objective is where the map points while it is the current one. `outcomes` ("<key>=<id>") override reward fields and
# say who thinks what of you (rel: [person, affinity, note key]); `rel` and `line` on the def are the default.

# the bread stall on the square (town.gd _square: the diagonal at 135 degrees), and its local frame (+z = toward the fountain)
const STALL := Vector3(-6.7175, 0.0, 6.7175)
const STALL_YAW := 2.35619
const HIDEOUT := Vector2(-50.0, 17.0)          # where Pip hides, behind crates by the west wall
const SMITHY_DOOR := Vector2(6.9, 26.0)
const LINA_AT := Vector2(4.6, 1.5)

static func stall_at(x: float, z: float) -> Vector3:
	return STALL + Basis(Vector3.UP, STALL_YAW) * Vector3(x, 0.0, z)

static func stall_2d(x: float, z: float) -> Vector2:
	var p := stall_at(x, z)
	return Vector2(p.x, p.z)

static var DEFS := {
	"flour": {"title": "The Vanishing Flour", "giver": "Marta the baker", "giver_npc": "marta", "rank": "F", "side": true,
		"desc": "Marta's flour keeps vanishing from her stall on the square. Find out where it goes.",
		"offer": "Three sacks gone in a week, and my customers think I'm short-weighting them. Would you look at my store behind the stall?",
		"accepted": "Bless you. Have a good look round the back.",
		"objectives": [
			{"type": "clue", "spots": [stall_2d(-1.1, -1.9), stall_2d(1.2, -2.5)], "area": "Marta's stall", "mark": stall_2d(0.0, -2.0),
				"texts": ["A sack, gnawed open at the bottom. Flour dusts the cobbles.", "Tiny clawed footprints in the flour. Too small for a rat."]},
			{"type": "kill", "kind": "flour_rat", "n": 3, "label": "giant rats", "mark": stall_2d(0.0, -4.0)},
			{"type": "reach", "at": HIDEOUT, "r": 4.5, "label": "where the footprints lead", "mark": HIDEOUT},
			{"type": "choice", "key": "kobold", "npc": "pip", "text": "Decide what to do about the kobold", "mark": HIDEOUT,
				"prompt": "Pip... Pip only takes a little. Pip hungry. Please don't hit Pip.",
				"options": [{"id": "chase", "text": "Chase it off", "line": "Eep! Pip goes! Pip goes!"},
					{"id": "feed", "text": "Share your food", "need": "food",
						"line": "For Pip? ...Pip has not eaten in days. Pip will say sorry to the flour lady."}]},
			{"type": "talk", "npc": "marta", "text": "Tell Marta", "mark": stall_2d(0.0, 1.5)}],
		"reward": {"gold": 0, "xp": 60, "points": 0, "items": []},
		"outcomes": {
			"kobold=chase": {"reward": {"gold": 90}, "rel": [["marta", 1, "chase"]],
				"line": "A kobold! And you sent it packing. Here, you've earned every coin."},
			"kobold=feed": {"reward": {"gold": 40, "items": [["jerky", 3]]}, "rel": [["marta", 2, "feed"], ["pip", 2, "helper"]],
				"line": "A kobold? Stealing from me? ...Oh, look at the poor mite. Fine! He can carry sacks. Here's your pay."}}},
	"letter": {"title": "A Letter for Tomas", "giver": "Lina", "giver_npc": "lina", "rank": "F", "side": true,
		"desc": "Lina, by the fountain, wants a sealed letter taken to Tomas, the apprentice at Ironhand Smithy.",
		"offer": "Could you carry something for me? A letter, for Tomas at the smithy. I can't go in there. His master talks.",
		"accepted": "Thank you! Put it into his hands, nobody else's. And please don't peek.",
		"give": ["love_letter"],
		"objectives": [
			{"type": "deliver", "item": "love_letter", "n": 1, "npc": "tomas", "text": "Take the letter to Tomas at Ironhand Smithy", "mark": SMITHY_DOOR,
				"thanks": "For me? From Lina? ...Give it here, quick, before the old man sees."},
			{"type": "choice", "key": "confess", "npc": "tomas", "if": "read=yes", "text": "Answer Tomas", "mark": SMITHY_DOOR,
				"prompt": "She sealed it with wax and you've got a guilty face. Did you read it?",
				"options": [{"id": "tell", "text": "Tell him you read it",
						"line": "Ha! Then you know about the hamburg steak. Don't you dare let her find out you know."},
					{"id": "silent", "text": "Say nothing", "line": "Hm. Well. Tell her I'll be there."}]},
			{"type": "talk", "npc": "lina", "text": "Tell Lina it was delivered", "mark": LINA_AT}],
		"reward": {"gold": 50, "xp": 40, "points": 0, "items": []},
		"rel": [["lina", 2, "courier"], ["tomas", 1, "letter"]],
		"line": "He has it? Oh, thank you. You carried it and asked no questions. That's rare in this town.",
		"choice_text": {"read=yes": "You read Lina's letter."},
		"outcomes": {
			"confess=tell": {"rel": [["lina", 1, "teased"], ["tomas", 2, "laughed"]],
				"line": "He told me you know about the dish. Nosy! Well... here's your pay, you snoop."}}},
}

# who stands where: the talk window's name, height (for framing) and lines by quest state (standee.gd lines_for)
const PEOPLE := {
	"marta": {"name": "Marta", "title": "Marta", "h": 1.7, "lines": {
		"flour.kobold=chase": ["No more missing flour. The town feels safer with you about."],
		"flour.kobold=feed": ["Pip! Careful with that sack. ...He's a good helper, I'll admit it."],
		"active:flour": ["Have you had a look round the back yet?"],
		"default": ["Fresh bread! ...What there is of it."]}},
	"pip": {"name": "Pip", "title": "the kobold", "h": 0.85, "lines": {
		"flour.kobold=feed": ["Pip carries! Pip does not eat the flour. ...Not much."],
		"default": ["Pip hungry."]}},
	"lina": {"name": "Lina", "title": "Lina", "h": 1.7, "lines": {
		"letter.confess=tell": ["Well, if it isn't the town's best reader. Keep your eyes off my post."],
		"done:letter": ["If you see Tomas, tell him the eighth evening. He'll know."],
		"active:letter": ["Did you give it to him? The smithy, remember."],
		"default": ["The fountain is the best place to watch the street."]}},
	"tomas": {"name": "Tomas", "title": "Tomas", "h": 1.7, "lines": {
		"letter.confess=tell": ["Our secret, eh? The hamburg, I mean."],
		"done:letter": ["The eighth evening. I haven't forgotten."],
		"active:letter": ["Yes? I've got steel cooling."],
		"default": ["Mind the sparks."]}},
}
