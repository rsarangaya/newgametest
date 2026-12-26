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
const CHURCH_DOOR := Vector2(32.0, -31.0)
# the Archer (M4.8b): Wren's range west of the north gate, the blood trail into the woods, the poachers' camp
const WREN_AT := Vector2(-14.5, -66.5)
const FIRE_AT := Vector2(-17.0, -72.0)           # behind the low fence, where you shoot from
const RANGE_SECS := 40.0
const TARGETS := [Vector3(-29.0, -72.0, 0.0), Vector3(-31.0, -72.0, 2.1), Vector3(-33.0, -72.0, 4.0), Vector3(-35.0, -72.0, 1.0), Vector3(-37.0, -72.0, 5.2)]   # x, lane centre z, phase
const TRAIL := [Vector2(-22.0, -84.0), Vector2(8.0, -104.0), Vector2(40.0, -121.0)]
const CAMP := Vector2(75.0, -120.0)              # south of the Whisperwood's sealed wall (z -134.5)
const HASK_AT := Vector2(75.0, -122.0)
const POACHERS := [Vector2(71.5, -118.0), Vector2(78.5, -117.5)]
# the Acolyte (M4.8b): the pilgrims' shrine by the coast road, the restless dead, Ysolde's walk and the cairn further out
const SHRINE := Vector2(-108.0, 59.0)
const SHRINE_RING := Vector2(-108.0, 60.7)       # where you ring the bell
const YSOLDE_AT := Vector2(-107.0, 63.0)         # where she waits at the shrine
const DEAD := [Vector2(-113.0, 56.5), Vector2(-103.5, 56.0), Vector2(-112.0, 63.0), Vector2(-101.5, 62.0)]
const PILGRIM_FROM := Vector2(0.6, 63.5)         # outside the south gate
const CAIRN := Vector2(-150.0, 60.0)
const CAIRN_READ := Vector2(-148.6, 60.6)

# who sets the trial of a class that has one (the guild's words)
const MENTORS := {"swordsman": "Corwin at The Sleeping Slime", "mage": "Magister Orla in the guild hall",
	"archer": "Wren outside the north gate", "acolyte": "Sister Maren at the church"}

const PERKS := {
	"notched_stance": {"name": "Notched Stance", "text": "Blocking takes 20% less damage."},
	"sealbound": {"name": "Sealbound", "text": "Fire Bolt and Ice Lance are cast at tier 2."},
	"hunters_eye": {"name": "Hunter's Eye", "text": "Arrows deal 10% more damage."},
	"pilgrims_grace": {"name": "Pilgrim's Grace", "text": "Heal and Minor Heal restore 20% more."},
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
	"one_arrow_1": {"title": "One Arrow", "giver": "Wren", "giver_npc": "wren", "rank": "F", "side": true, "cls": "archer", "min_class_level": 5,
		"desc": "Wren, a huntress outside the north gate, wants to see whether you can hit something that moves.",
		"offer": "An archer. Good. Anyone can hit a tree. Show me you can hit something that walks about.",
		"accepted": "Talk to me when your string is ready. Five straw men, forty seconds, and only arrows count.",
		"objectives": [
			{"type": "range", "npc": "wren", "text": "Hit all five targets on Wren's range", "mark": WREN_AT},
			{"type": "talk", "npc": "wren", "text": "Talk to Wren", "mark": WREN_AT, "says": [
				"Five of five. You have an eye.",
				"A stag came through this morning with an arrow in its flank, and the fletching was not mine.",
				"Somebody is hunting my woods who has no business there. Poachers. Remember that, when you are ready."]}],
		"reward": {"gold": 60, "xp": 150, "points": 0, "items": []},
		"rel": [["wren", 1, "range"]],
		"line": "Take this for your trouble. I will keep an eye on the woods."},
	"one_arrow_trial": {"title": "Class Trial: One Arrow", "giver": "Wren", "giver_npc": "wren", "rank": "E", "side": true, "cls": "archer",
		"class_trial": true, "prereq": "one_arrow_1", "min_class_level": 10, "min_rank": "E",
		"desc": "Poachers are hunting Wren's woods. Follow the blood from her range to their camp and put a stop to it.",
		"offer": "Those poachers have not moved on. Follow the blood from my range and put a stop to it. That is your trial.",
		"accepted": "Start past the targets. Look for red on the grass, and keep your bow up.",
		"objectives": [
			{"type": "clue", "spots": [TRAIL[0]], "area": "the edge of the range", "mark": TRAIL[0], "verbs": ["Study the blood"], "quiet": true,
				"texts": ["Fresh blood on the grass. It leads north-east, into the woods."]},
			{"type": "clue", "spots": [TRAIL[1]], "area": "the woods", "mark": TRAIL[1], "verbs": ["Study the blood"], "quiet": true,
				"texts": ["A dragging hoof print, and more blood. The stag went on, and someone followed it."]},
			{"type": "clue", "spots": [TRAIL[2]], "area": "the deep woods", "mark": TRAIL[2], "verbs": ["Study the blood"], "quiet": true,
				"texts": ["A broken arrow in the moss, and boot prints heading to a camp not far off."]},
			{"type": "kill", "kind": "poacher", "n": 2, "label": "the poachers", "mark": CAMP},
			{"type": "kill", "kind": "hask", "n": 1, "label": "Hask, their leader", "mark": CAMP},
			{"type": "choice", "key": "poachers", "npc": "hask", "text": "Decide what to do with Hask", "mark": CAMP,
				"tell": ["Enough, enough! You've got me."],
				"prompt": "The guild pays in paper. I pay in coin: a hundred and fifty, and this camp was empty when you got here.",
				"options": [{"id": "report", "text": "Report them to the guild", "line": "You'll regret this, straw-shooter."},
					{"id": "bribe", "text": "Take the bribe", "line": "Sensible. Take this too, a little something for a friend."}]},
			{"type": "talk", "npc": "wren", "text": "Tell Wren", "mark": WREN_AT}],
		"reward": {"gold": 200, "xp": 400, "points": 0, "items": []},
		"outcomes": {
			"poachers=report": {"perk": "hunters_eye", "reward": {"points": 40}, "rel": [["wren", 2, "friend"], ["hask", -1, "hates"]],
				"line": "The guild has them. Good. Watch: draw, breathe, and let the arrow find its own way. You have passed."},
			"poachers=bribe": {"reward": {"gold": 350, "items": [["barbed_quiver", 1]]}, "rel": [["wren", 0, "suspicious"], ["hask", 0, "paid"]],
				"line": "You found their camp empty, did you? ...You shoot well enough. You have passed."}}},
	"pilgrim_1": {"title": "The Pilgrim's Bell", "giver": "Sister Maren", "giver_npc": "maren", "rank": "F", "side": true, "cls": "acolyte", "min_class_level": 5,
		"desc": "Sister Maren says the dead are restless along the pilgrims' road, by the shrine on the coast.",
		"offer": "The dead are restless along the pilgrims' road. They need quiet more than they need a fight, but they will give you a fight first.",
		"accepted": "The shrine stands off the coast road west of the south gate. Ring its bell when it is safe.",
		"objectives": [
			{"type": "kill", "kind": "restless_dead", "n": 4, "label": "the restless dead", "mark": SHRINE},
			{"type": "clue", "spots": [SHRINE_RING], "area": "the pilgrims' shrine", "mark": SHRINE_RING, "verbs": ["Ring the bell"], "quiet": true,
				"texts": ["The bell rings out over the road, and the restless fall quiet at last."]},
			{"type": "talk", "npc": "maren", "text": "Tell Sister Maren", "mark": CHURCH_DOOR}],
		"reward": {"gold": 60, "xp": 150, "points": 0, "items": []},
		"rel": [["maren", 1, "bell"]],
		"line": "I heard it from here. Thank you. You have a steady faith."},
	"pilgrim_trial": {"title": "Class Trial: The Pilgrim's Bell", "giver": "Sister Maren", "giver_npc": "maren", "rank": "E", "side": true, "cls": "acolyte",
		"class_trial": true, "prereq": "pilgrim_1", "min_class_level": 10, "min_rank": "E",
		"desc": "A young pilgrim means to walk to the shrine alone. Walk with her: the dead are abroad.",
		"offer": "A pilgrim, Ysolde, means to walk to the shrine. The road is not safe. Walk with her and bring her there. That is your trial.",
		"accepted": "She waits outside the south gate. Keep her close.",
		"objectives": [
			{"type": "escort", "name": "Ysolde", "who": "pilgrim", "model": "folk_scout", "hp": 260, "from": PILGRIM_FROM, "to": YSOLDE_AT, "r": 4.0,
				"dest": "the pilgrims' shrine", "ambush": [[0.45, "skeleton", 2], [0.72, "skeleton", 2]], "qkind": "-", "dress": "pilgrim",
				"thanks": "The shrine... can you hear that?"},
			{"type": "choice", "key": "charm", "npc": "ysolde", "text": "Talk to Ysolde", "mark": YSOLDE_AT,
				"tell": ["Her eyes glow violet. The shrine bell tolls, though no hand touches it.",
					"'He calls to me... the dead sleep so poorly, and he would wake them all.'"],
				"prompt": "A charm hangs at her throat, cold as the grave. What do you do?",
				"options": [{"id": "break", "text": "Break the charm", "line": "The charm cracks. Ysolde blinks, and the violet drains from her eyes."},
					{"id": "follow", "text": "Follow it", "line": "You let the charm lead. She walks into the dusk, towards a cairn further west."}]},
			{"type": "reach", "at": CAIRN, "r": 6.0, "label": "the stone cairn", "mark": CAIRN, "if": "charm=follow"},
			{"type": "clue", "spots": [CAIRN_READ], "area": "the stone cairn", "mark": CAIRN_READ, "verbs": ["Take the letter"], "quiet": true, "if": "charm=follow",
				"texts": ["A letter sealed in black wax lies under the top stone."], "keeps": ["black_letter"]},
			{"type": "talk", "npc": "maren", "text": "Tell Sister Maren", "mark": CHURCH_DOOR, "if": "charm=break"},
			{"type": "talk", "npc": "maren", "text": "Tell Sister Maren", "mark": CHURCH_DOOR, "if": "charm=follow"}],
		"reward": {"gold": 200, "xp": 400, "points": 0, "items": []},
		"outcomes": {
			"charm=break": {"perk": "pilgrims_grace", "rel": [["maren", 2, "friend"], ["ysolde", 2, "friend"]],
				"line": "She has asked to stay with us. Your hands have grown kinder: your prayers will mend more. You have passed."},
			"charm=follow": {"reward": {"items": [["pilgrims_bell", 1]]}, "rel": [["maren", 0, "worried"], ["ysolde", 0, "lost"]],
				"line": "A letter about raising the dead... I do not like it. Keep this bell close. You have passed."}}},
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
	"wren": {"name": "Wren", "title": "Wren", "h": 1.7, "lines": {
		"after:one_arrow_trial.poachers=report": ["The woods are quiet. I hear your shooting has improved."],
		"after:one_arrow_trial.poachers=bribe": ["Funny. That camp was never found twice. Hm."],
		"done:one_arrow_1": ["Poachers. Come back when you can handle them."],
		"active:one_arrow_1": ["Talk to me when your string is ready."],
		"default": ["Quiet, please. Something is moving over there."]}},
	"maren": {"name": "Sister Maren", "title": "Sister Maren", "h": 1.7, "lines": {
		"after:pilgrim_trial.charm=break": ["Ysolde is learning the hymns. She sings them badly, and often."],
		"after:pilgrim_trial.charm=follow": ["That letter troubles me. Be careful who you tell."],
		"done:pilgrim_1": ["Ysolde speaks of the shrine every day. Soon, I think."],
		"active:pilgrim_1": ["Ring the bell when the road is quiet."],
		"default": ["Peace be with you."]}},
	"hask": {"name": "Hask", "title": "Hask", "h": 1.8, "lines": {"default": ["..."]}},
	"ysolde": {"name": "Ysolde", "title": "Ysolde", "h": 1.65, "lines": {
		"after:pilgrim_trial.charm=break": ["I still hear the bell. Only the bell, now.", "Sister Maren says I may sing with the choir. She has not heard me sing."],
		"default": ["..."]}},
}
# the people who are met the first time they speak to you (relations.gd)
const MEET_ON_TALK := ["corwin", "orla", "wren", "maren"]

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
