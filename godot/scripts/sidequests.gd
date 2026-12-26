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
# M4.7b: the Weeping Well below the church mound, and where its story leaves its marks
const WELL := Vector2(14.5, -38.0)
const HANNE_AT := Vector2(16.9, -36.6)
const MIRA_AT := Vector2(12.4, -36.6)
const STATUE := Vector2(11.5, -4.8)            # the Hero of Aldwick, east side of the square facing the fountain, clear of the line to the shop door
const NOTICE := Vector2(-9.9, 11.6)            # in front of the notice board (town.gd _notice_board)
const DIARY := Vector2(-20.3, 15.9)            # the step of a shut house south-west of the square (town.gd _diary)
const DIARY_YAW := 0.735                       # that house's front
const PLAQUE := "To the Hero, who came from beyond the sky and asked for nothing but rice."
const REEDS := Vector2(16.0, 73.2)             # reeds on the river bank, outside the south wall
const CHURCH_DOOR := Vector2(32.0, -31.0)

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
	"well": {"title": "The Weeping Well", "giver": "Old Hanne", "giver_npc": "hanne", "rank": "F", "side": true,
		"desc": "Old Hanne hears a child crying at the old well below the church. Find out who weeps there.",
		"offer": "Do you hear it? Night after night, a child crying at the old well. Nobody believes an old woman. Will you find out what it is?",
		"accepted": "Bless you. Ask about. Somebody in this town must remember something.",
		"objectives": [
			{"type": "clue", "spots": [NOTICE, DIARY], "area": "the square and the old houses", "mark": NOTICE, "verbs": ["Read the notices", "Read the diary"], "quiet": true,
				"texts": ["A faded notice: MISSING. Mira, age 12. Last seen by the old well. The rest has run.",
					"A diary: \"I promised to wait for him at the well.\" A drawing of the statue's funny shoes."]},
			{"type": "talk", "npc": "priest", "text": "Ask the priest about the well", "mark": CHURCH_DOOR, "says": [
				"The old well... Thirty winters ago a girl drew water there every evening. Her name was Mira.",
				"The winter she vanished we searched the river, the woods, the walls. We never found her.",
				"If something still weeps there, the living should not leave it so."]},
			{"type": "reach", "at": WELL, "r": 3.6, "label": "the old well", "mark": WELL},
			{"type": "choice", "key": "fate", "npc": "mira", "text": "Decide what to do for Mira", "mark": WELL,
				"tell": ["...You can see me?", "He said he would be back by sundown. He made me promise to wait. So I waited.",
					"It got so cold. I lost my locket looking for him in the reeds."],
				"prompt": "Is he coming? ...Will you help me?",
				"options": [{"id": "church", "text": "Let the church lay her to rest", "line": "To sleep...? If it stops being cold, then yes."},
					{"id": "business", "text": "Finish her business", "line": "You'd find it? It fell in the reeds by the river. I was looking for him there."}]},
			{"type": "talk", "npc": "priest", "if": "fate=church", "text": "Ask Father Anselm for holy water", "mark": CHURCH_DOOR, "gives": ["holy_water"], "says": [
				"A child, waiting all these years... Here: holy water. Pour it on the stones and speak kindly.",
				"May the dawn take her gently."]},
			{"type": "deliver", "item": "holy_water", "n": 1, "npc": "mira", "if": "fate=church", "text": "Take the holy water to Mira", "mark": WELL,
				"thanks": "...Oh. It's warm. Tell them I'm not scared any more."},
			{"type": "clue", "spots": [REEDS], "if": "fate=business", "area": "the reeds by the river", "mark": REEDS, "gives": ["lost_locket"], "verbs": ["Search the reeds"], "quiet": true,
				"texts": ["A little locket on a faded ribbon, caught among the reeds."]},
			{"type": "deliver", "item": "lost_locket", "n": 1, "npc": "mira", "if": "fate=business", "text": "Take the locket to Mira", "mark": WELL,
				"thanks": "My locket! ...He isn't coming, is he? That's all right. I kept my promise. Keep it for me."},
			{"type": "talk", "npc": "hanne", "text": "Tell Old Hanne", "mark": HANNE_AT}],
		"reward": {"gold": 0, "xp": 120, "points": 0, "items": []},
		"outcomes": {
			"fate=church": {"reward": {"gold": 150}, "rel": [["priest", 2, "grateful"], ["hanne", 2, "rest"]],
				"line": "The Father saw her to rest? Thank you, child. Tonight I will sleep too."},
			"fate=business": {"reward": {"items": [["miras_locket", 1]]}, "rel": [["priest", -1, "meddled"], ["hanne", 2, "peace"], ["mira", 1, "peace"]],
				"line": "At peace, on her own terms. You did right by that little girl. Keep what she gave you."}}},
}

# who stands where: the talk window's name, height (for framing) and lines by quest state (standee.gd lines_for)
static var PEOPLE := {                                  # a var: quests.gd adds the class quests' people (classquests.gd)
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
	# "after:<key>=<id>": the choice made and its quest finished
	"hanne": {"name": "Old Hanne", "title": "Old Hanne", "h": 1.7, "lines": {
		"after:well.fate=church": ["It is quiet now. The Father's prayers were a kindness."],
		"after:well.fate=business": ["No more crying. I think she finished what she was waiting for."],
		"active:well": ["Have you found anything? She cried again last night."],
		"default": ["Some nights I hear things, down by the well."]}},
	"priest": {"name": "Father Anselm", "title": "the priest", "h": 1.7, "lines": {
		"after:well.fate=church": ["Peace to you, friend. The well is quiet, and the church remembers."],
		"after:well.fate=business": ["The dead belong to the dawn, not to bargains. ...Peace be with you."],
		"default": ["Peace be with you, traveller."]}},
	"mira": {"name": "Mira", "title": "Mira", "h": 1.1, "lines": {
		"active:well": ["I'll wait here. I'm good at waiting."],
		"default": ["..."]}},
}
# the people who are met the first time they speak to you (relations.gd)
static var MEET_ON_TALK := ["hanne", "priest", "mira"]
