extends RefCounted
# Generated guild contracts (M4.5a, DESIGN "Guild board, live"): the templates, names, parties, bounty monsters and sites as DATA, and the pure
# functions that draw a set of contracts from a seed. No nodes, no player: quests.gd keeps the state and registers the defs built here.
# A contract is saved as its recipe (ints and strings only: id, template, rank, seed and its parameters); build(recipe) makes the def (the
# Quests.DEFS shape) again, the same every time, so a save and a load rebuild identical contracts. World entries ("w_<n>") are other parties'
# and high-rank contracts that are shown on the board and never takeable.

const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")

const RANKS := ["F", "E", "D", "C", "B", "A", "S"]
const DAY_SECS := 1200.0               # an "in-game day" is 20 minutes of play (there is no clock yet)
const TAKE_MIN := 4                    # takeable contracts per refresh
const TAKE_MAX := 6
const WORLD_MIN := 4                   # world entries per refresh
const WORLD_MAX := 6
const TOP := 2                         # the highest rank that has templates in M4.5a (index of "D")
const CAMP_GAP := 35.0                 # a bounty site is at least this far from the town wall, the camps, the den and the cave

# the D-rank exam's lair (quests.gd exam_d): north-west in the forest (this side of the sealed wall), clear of every camp
const LAIR := Vector2(-62, -119)
const LAIR_NAME := "the Ashen Hollow"

# rewards by rank: [min, max] each; a bounty is paid more. Phase 3 prices: a level 8 common weapon is about 260 G to buy.
const BANDS := {
	"F": {"gold": [30, 70], "xp": [30, 90], "points": [5, 10]},
	"E": {"gold": [80, 180], "xp": [100, 220], "points": [15, 30]},
	"D": {"gold": [150, 300], "xp": [250, 450], "points": [25, 40]},
	"bounty_E": {"gold": [200, 300], "xp": [150, 250], "points": [40, 50]},
	"bounty_D": {"gold": [300, 400], "xp": [300, 450], "points": [50, 60]},
}

# places for the named bounty monsters: open ground (not water, not steep), reachable on foot, 35 m clear of the town wall, camps, den and cave
const SITES := [
	{"name": "the western meadow", "at": Vector2(-125, -50)},
	{"name": "the hills west of town", "at": Vector2(-130, 25)},
	{"name": "the west side of the southern fields", "at": Vector2(-110, 112)},
	{"name": "the east side of the southern fields", "at": Vector2(100, 112)},
	{"name": "the lakeside hills", "at": Vector2(165, 25)},
	{"name": "the northern forest", "at": Vector2(87, -82)},
]

# the named monsters (monster.gd KINDS): their text, their sites (indexes of SITES) and their rank
const BOUNTIES := {
	"greyfang": {"name": "Greyfang", "rank": "E", "sites": [0, 1, 5], "title": "Wanted: Greyfang",
		"text": ["A huge silver wolf the herders call Greyfang has taken a dozen sheep. It lairs in %s. Hunt it down."]},
	"king_wobble": {"name": "King Wobble", "rank": "E", "sites": [2, 3, 1], "title": "Wanted: King Wobble",
		"text": ["A slime the size of a cart has crowned itself in %s and swallowed three scarecrows. Burst it."]},
	"skrag": {"name": "Skrag One-Ear", "rank": "E", "sites": [4, 3, 0], "title": "Wanted: Skrag One-Ear",
		"text": ["A one-eared goblin raider has gathered a boastful reputation round %s. The guild wants him gone."]},
	"old_rattlebones": {"name": "Old Rattlebones", "rank": "D", "sites": [5, 4, 2], "title": "Wanted: Old Rattlebones",
		"text": ["An armoured skeleton keeps rising from its grave in %s, no matter how often it is laid to rest. Lay it down for good."]},
}

# hunts: kill n of a kind whose camp is open. "gate": needs the cave open (rats). Den goblins never.
const HUNTS := [
	{"kind": "slime", "rank": "F", "n": [4, 8], "what": "slimes", "text": [
		["Slimes in the Cabbages", "%s found slimes oozing through the cabbage rows. Clear %d of them from the fields."],
		["Jelly Where It Shouldn't Be", "Blue goo on the doorsteps again, says %g. Thin the slimes out: %d will do."]]},
	{"kind": "rat", "rank": "F", "n": [3, 6], "what": "giant rats", "gate": "cave", "text": [
		["Rats in the Cellar Wall", "%s swears the squeaks come from the old cave. Kill %d giant rats."]]},
	{"kind": "bat", "rank": "F", "n": [3, 5], "what": "bats", "text": [
		["Bats in the Belfry", "%s cannot sleep for the flapping. Bring down %d bats round the old ruins."]]},
	{"kind": "wolf", "rank": "E", "n": [3, 5], "what": "wolves", "text": [
		["Wolves on the Forest Road", "Carters will not use the north road, says %g. Drive off %d wolves."],
		["A Hungry Winter Pack", "%s lost a calf last night. Cull %d wolves at the forest's edge."]]},
	{"kind": "goblin", "rank": "E", "n": [3, 6], "what": "goblins", "text": [
		["Goblins on the Ruins Road", "%s was robbed of a cart of turnips. Defeat %d goblins near the ruins."]]},
	{"kind": "skeleton", "rank": "E", "n": [2, 4], "what": "skeletons", "text": [
		["Restless Bones", "The graves by the ruins are open again, reports %g. Put %d skeletons back to rest."]]},
	{"kind": "bat", "rank": "E", "n": [4, 7], "what": "bats", "text": [
		["Bat Swarm at the Ruins", "%s's hunters came back bitten. Clear %d bats from the hill."]]},
	{"kind": "boar", "rank": "E", "n": [3, 5], "what": "wild boars", "text": [
		["Boars in the Barley", "%s says wild boars are rooting up whatever they like. Bring down %d of them."]]},
	{"kind": "goblin_archer", "rank": "E", "n": [2, 4], "what": "goblin archers", "text": [
		["Arrows from the Brush", "Travellers on the Downs come home full of holes, says %g. Deal with %d goblin archers."]]},
	{"kind": "hobgoblin", "rank": "D", "n": [2, 3], "what": "hobgoblins", "text": [
		["The Goblins Have Captains", "%s reports shields and helmets among the goblins. Defeat %d hobgoblins."]]},
	{"kind": "orc", "rank": "D", "n": [2, 3], "what": "orcs", "text": [
		["Orcs in the Crags", "%s saw big grey shapes coming down from the Crags. Kill %d orcs."]]},
	{"kind": "hill_giant", "rank": "D", "n": [1, 1], "what": "Hill Giant", "text": [
		["The Giant on the Downs", "The ground shakes on the Downs, says %g. Bring down the Hill Giant."]]},
	{"kind": "yeti", "rank": "D", "n": [1, 1], "what": "yeti", "text": [
		["The Meadow Yeti", "A great white beast stalks the southern meadow, warns %g. Slay the yeti."]]},
]

# gathering: collect n of an item and hand it in. `from`: the monster kind (or "herbs") that gives it, which is where the map mark goes.
const GATHERS := [
	{"item": "healing_herb", "rank": "F", "n": [4, 7], "from": "herbs", "text": [
		["Herbs for the Apothecary", "%s is short of healing herbs. Pick %d at the meadow's edge."]]},
	{"item": "slime_jelly", "rank": "F", "n": [4, 8], "from": "slime", "text": [
		["Jelly for the Alchemist", "%s boils slime jelly into salves. Bring %d."]]},
	{"item": "rat_tail", "rank": "F", "n": [3, 6], "from": "rat", "gate": "cave", "text": [
		["Tails by the Dozen", "The watch pays by the rat tail: %g wants %d."]]},
	{"item": "wolf_pelt", "rank": "E", "n": [3, 5], "from": "wolf", "text": [
		["Pelts for the Tanner", "%s needs %d wolf pelts before the first frost."]]},
	{"item": "goblin_ear", "rank": "E", "n": [4, 7], "from": "goblin", "text": [
		["Ears for the Bounty", "The guild pays for goblin ears, and %g counts them: bring %d."]]},
	{"item": "bat_wing", "rank": "E", "n": [4, 7], "from": "bat", "text": [
		["Wings for the Potion-Maker", "%s brews with bat wings. Gather %d."]]},
	{"item": "old_bone", "rank": "E", "n": [4, 7], "from": "skeleton", "text": [
		["Old Bones for the Sculptor", "%s carves with old bone. Fetch %d."]]},
	{"item": "boar_hide", "rank": "E", "n": [3, 5], "from": "boar", "text": [
		["Hides for the Saddler", "%s is cutting harness from boar hide. Bring %d."]]},
	{"item": "orc_tusk", "rank": "D", "n": [2, 4], "from": "orc", "text": [
		["Tusks for the Collector", "%s pays well for orc tusks. Fetch %d."]]},
	{"item": "goblin_ear", "rank": "D", "n": [8, 12], "from": "goblin", "text": [
		["A Sack of Goblin Ears", "%s is stuffing a scarecrow, or so it says. Bring %d goblin ears."]]},
	{"item": "wolf_pelt", "rank": "D", "n": [7, 10], "from": "wolf", "text": [
		["A Winter's Worth of Pelts", "%s is outfitting a caravan. %d wolf pelts, please."]]},
]

# deliveries: buy `item` in town and bring n of it to an NPC that takes it (they already answer the talk key: quests.gd on_talk)
const DELIVERIES := [
	{"item": "jerky", "rank": "F", "n": [4, 8], "npc": "farmer", "at": Vector2(-5, 100), "text": [
		["Rations for the Harvest", "The farm hands are hungry. %s asks for %d dried meats, delivered to the farmer."],
		["Lunch for the Reapers", "%s wants %d dried meats taken to the farmer by the farmhouse."]]},
	{"item": "potion_hp", "rank": "E", "n": [3, 5], "npc": "farmer", "at": Vector2(-5, 100), "text": [
		["Potions for the Farm", "%s wants %d healing potions delivered to the farmer. Buy them at Aldwick Goods."]]},
	{"item": "potion_mp", "rank": "D", "n": [3, 5], "npc": "farmer", "at": Vector2(-5, 100), "text": [
		["Mana for the Hedge-Witch", "A hedge-witch lodges at the farm, says %g. Bring the farmer %d mana potions."]]},
]

# who posts a job: [how the board names them, how a sentence names them mid-way ("%g" in a text; "%s" starts a sentence)]
const GIVERS := [["Farmer Hobb", "Farmer Hobb"], ["Widow Marrow", "Widow Marrow"], ["The miller", "the miller"], ["Old Tam the shepherd", "Old Tam the shepherd"], ["Innkeeper Maud", "Innkeeper Maud"],
	["The apothecary", "the apothecary"], ["A worried mother", "a worried mother"], ["The ferryman", "the ferryman"], ["Brother Aldo", "Brother Aldo"], ["The baker", "the baker"]]
const PARTIES := ["the Iron Wolves", "the Silver Lanterns", "the Crimson Ravens", "the Hollow Oak Company", "the Brass Hounds", "the Night Owls"]
const DONE_BY := {"hunt": "Hunt", "gather": "Gathering", "delivery": "Delivery", "bounty": "Bounty", "escort": "Escort", "bandit": "Wanted", "investigate": "Investigation"}

# other parties' contracts (E and D; never takeable) and the high ranks (C to S). `kind` includes the template kinds of M4.5b.
const OTHERS := [
	{"kind": "escort", "rank": "E", "title": "Escort: The Salt Merchant", "text": "Walk a salt merchant and two mules to the coast road."},
	{"kind": "bandit", "rank": "E", "title": "Wanted: Red Jory", "text": "A highwayman who robs carters at the east ford. Bring him in alive."},
	{"kind": "investigate", "rank": "E", "title": "The Missing Shepherds", "text": "Three shepherds vanished near the old milestone. Find the clues."},
	{"kind": "hunt", "rank": "D", "title": "The Boar of Thornwood", "text": "A tusked boar the size of a haystack. Slay it."},
	{"kind": "bandit", "rank": "D", "title": "Wanted: The Ferry Brothers", "text": "Two brothers who rob the river ferry. Dead or alive."},
	{"kind": "escort", "rank": "D", "title": "Escort: The Pilgrim Caravan", "text": "Guard a caravan of pilgrims on the road to the monastery."},
	{"kind": "gather", "rank": "E", "title": "Moonpetal for the Alchemist", "text": "Moonpetals bloom only at night. Gather ten."},
	{"kind": "investigate", "rank": "D", "title": "Lights Over the Marsh", "text": "Strange lights over the marsh. Report what you find."},
]
const HIGH := [
	{"kind": "hunt", "rank": "B", "title": "Wyvern Nest, Ironcrest Road", "text": "A wyvern has nested above the Ironcrest road. Only veterans need apply."},
	{"kind": "bandit", "rank": "C", "title": "Wanted: The Black Banner Band", "text": "A bandit army camps in the northern pass."},
	{"kind": "hunt", "rank": "A", "title": "The Drowned Hydra", "text": "A many-headed beast in the sunken quarter of the old capital."},
	{"kind": "escort", "rank": "C", "title": "Escort: The Duke's Daughter", "text": "See a noble's daughter safely across the border."},
	{"kind": "investigate", "rank": "B", "title": "The Silent Lighthouse", "text": "The lighthouse keeper has not answered in a month."},
	{"kind": "hunt", "rank": "S", "title": "The Ember Drake of Mount Vael", "text": "A calamity: a drake that burns whole villages."},
	{"kind": "bandit", "rank": "A", "title": "Wanted: The Pale Marquis", "text": "A noble turned assassin, with a price on his head in three kingdoms."},
]

# ---------- M4.5b: escorts, wanted bandits and investigations (DESIGN "Guild board, live") ----------

# escorts: the client waits just outside a gate (START_*, on the road, 8 m out), then follows the player to `to` (80-170 m away, open ground validated like SITES)
const START_S := Vector2(0.6, 63.5)
const START_N := Vector2(0.0, -71.0)
const ESCORT_R := 6.0                  # the client is "there" within this of the destination
const ROUTES := [
	{"id": "south_fields", "name": "the southern fields", "from": START_S, "to": Vector2(100, 112), "ranks": ["F", "E", "D"]},
	{"id": "west_fields", "name": "the west side of the southern fields", "from": START_S, "to": Vector2(-110, 112), "ranks": ["F", "E", "D"]},
	{"id": "lakeside", "name": "the lakeside hills", "from": START_S, "to": Vector2(165, 25), "ranks": ["E", "D"]},
	{"id": "coast_road", "name": "the coast road", "from": START_S, "to": Vector2(-115, 68), "ranks": ["F", "E", "D"]},
	{"id": "west_hills", "name": "the hills west of town", "from": START_S, "to": Vector2(-130, 25), "ranks": ["E", "D"]},
	{"id": "west_meadow", "name": "the western meadow", "from": START_N, "to": Vector2(-125, -50), "ranks": ["F", "E", "D"]},
	{"id": "north_forest", "name": "the northern forest", "from": START_N, "to": Vector2(87, -82), "ranks": ["F", "E"]},
	{"id": "ruins_road", "name": "the road to the ruins", "from": START_N, "to": Vector2(100, -60), "ranks": ["E", "D"]},
]
# the clients: name, trade (how the guild words it), a townsfolk model
const CLIENTS := [
	{"name": "Mira", "who": "weaver", "model": "folk_weaver"}, {"name": "Garrick", "who": "salt merchant", "model": "folk_elder"},
	{"name": "Tilda", "who": "baker", "model": "folk_baker"}, {"name": "Hobb", "who": "peddler", "model": "folk_farmer"},
]
const ESCORT_HP := {"F": 120, "E": 220, "D": 320}
const ESCORT_TEXT := [
	"%s the %s has business in %s and no sword to speak of. Meet the client outside the %s gate and see them there alive. Beasts have been seen on the road.",
	"The guild has been asked to guard %s the %s on the way to %s. The client waits outside the %s gate. Keep close, and keep the client breathing.",
]

# wanted bandits: a hideout (open ground, 35 m clear), the named leader(s) who yield at 0 HP and bandits who do not. A wanted camp is at most 5 characters.
const HIDEOUTS := [
	{"name": "the north-western woods", "at": Vector2(-100, -100)},
	{"name": "the forest clearing north of town", "at": Vector2(45, -112)},
	{"name": "the south-eastern flats", "at": Vector2(160, 95)},
	{"name": "the riverside meadow", "at": Vector2(-60, 100)},
]
const WANTED := {
	"red_jory": {"name": "Red Jory", "rank": "E", "leaders": ["red_jory"], "qkind": "red_jory", "bandits": 3, "sites": [1, 2, 0], "title": "Wanted: Red Jory",
		"text": ["Red Jory, a highwayman with a red scarf, robs carters from his hideout in %s. Bring him in: he gives himself up when beaten. His gang will not."]},
	"ferry_brothers": {"name": "The Ferry Brothers", "rank": "D", "leaders": ["hal_ferry", "cob_ferry"], "qkind": "ferry_brother", "bandits": 3, "sites": [3, 2, 0], "title": "Wanted: The Ferry Brothers",
		"text": ["Hal and Cob Ferry rob the river crossings and lie low in %s. Bring in both brothers; they yield when beaten. Their gang fights on."]},
}

# investigations: an area with candidate clue spots (open ground, clear of trees) and what each spot says. The seed picks 3 (F, E) or 4 (D) of them.
const AREAS := {
	"sheepfold": {"name": "the old sheepfold", "at": Vector2(60, 108),
		"spots": [Vector2(56.5, 113), Vector2(54, 106.5), Vector2(59, 102), Vector2(65, 105), Vector2(65, 111.5), Vector2(53.5, 99)],
		"texts": ["Torn wool on a thorn bush, and drag marks towards the river.", "A broken hurdle: the posts were pulled out from the outside.", "A cold fire ring, and mutton bones that no wolf cracked.",
			"Boot prints in the mud, too large for any shepherd.", "A bloodless smear on the gatepost, and a scrap of red cloth.", "A flock bell in the grass, its clapper cut off."]},
	"willows": {"name": "the riverside willows", "at": Vector2(-90, 55),
		"spots": [Vector2(-93.5, 60), Vector2(-96, 53.5), Vector2(-85, 52), Vector2(-85, 58.5), Vector2(-93, 47), Vector2(-79.5, 52.5)],
		"texts": ["Wheel ruts that end at the water's edge.", "A lantern, still warm, hung on a willow bough.", "A satchel of letters, soaked and unread.",
			"Footprints go in and none come out.", "A child's shoe on a root, laces cut, not torn.", "A rope tied to a trunk and trailing into the river."]},
	"milestone": {"name": "the old milestone", "at": Vector2(-115, -85),
		"spots": [Vector2(-118.5, -80), Vector2(-121, -86.5), Vector2(-116, -91), Vector2(-110, -88), Vector2(-110, -81.5), Vector2(-121.5, -94)],
		"texts": ["Three crooks lie in the grass, snapped clean.", "Scratches on the milestone: tally marks, and one name.", "A dead campfire with three bedrolls, untouched.",
			"A trail of crushed grass leading to the hills.", "A pipe, still smelling of sweet tobacco.", "Dried blood on a flat stone, and no body."]},
	"wagon": {"name": "the broken wagon", "at": Vector2(-100, 105),
		"spots": [Vector2(-103.5, 110), Vector2(-106, 103.5), Vector2(-101, 99), Vector2(-95, 102), Vector2(-95, 108.5), Vector2(-106.5, 96)],
		"texts": ["A wagon axle sawn halfway through.", "Crates split open and emptied; the straw is still fresh.", "Hoof prints, shod, circling the wagon.",
			"A strongbox without its lock, lid thrown back.", "A torn sleeve with the guild's grey stitching.", "A handbill pinned to a wheel: a price on the carter's head."]},
	"stones": {"name": "the standing stones", "at": Vector2(-75, -105),
		"spots": [Vector2(-78.5, -100), Vector2(-76, -111), Vector2(-70, -108), Vector2(-70, -101.5), Vector2(-83.5, -105), Vector2(-81.5, -114)],
		"texts": ["Candle wax and a chalk circle between the stones.", "A hooded cloak snagged on a stone, singed at the hem.", "Lines of fresh footprints, all leading in the same direction.",
			"A ledger page: dates, weights, and the word 'tonight'.", "A scorched patch where no grass will grow.", "A whistle carved from bone, still warm."]},
}
const INVEST := [
	{"area": "sheepfold", "rank": "F", "title": "The Vanishing Sheep", "text": "Sheep keep vanishing from %s and the shepherds will not say why. Search the area for clues and report to the guild."},
	{"area": "willows", "rank": "F", "title": "A Cart Without a Carter", "text": "A carter's goods were found at %s, and the carter was not. Look for clues and report what you find."},
	{"area": "milestone", "rank": "E", "title": "The Silent Milestone", "text": "Three travellers stopped at %s and were never seen again. Find out why."},
	{"area": "wagon", "rank": "E", "title": "The Wagon Left Behind", "text": "A wagon was left at %s with its goods scattered. Search for clues to who did it."},
	{"area": "stones", "rank": "D", "title": "Candles at the Standing Stones", "text": "Lights burn at night in %s, and a farmhand who went to look has not come back. Find the clues. Be ready for whoever left them.", "culprit": true},
	{"area": "willows", "rank": "D", "title": "The Ferryman's Missing Toll", "text": "A ferryman swears someone is robbing him near %s. Find the clues, and do not trust the willows.", "culprit": true},
	{"area": "sheepfold", "rank": "D", "title": "Fires Round the Sheepfold", "text": "Someone camps at %s and lights fires at night. Search the area and report what the clues say."},
]

# ---------- helpers ----------

static func rank_n(r: String) -> int:
	return RANKS.find(r)

# a number inside [lo, hi] (the pair), rounded to `step`
static func _lerp_i(pair: Array, v: float, step := 5) -> int:
	var x := lerpf(float(pair[0]), float(pair[1]), clampf(v, 0.0, 1.0))
	return clampi(int(roundf(x / step)) * step, int(pair[0]), int(pair[1]))

static func _rng(seed_v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	return r

static func _pick(rng: RandomNumberGenerator, a: Array):
	return a[rng.randi() % a.size()]

# the centre of a camp of this kind (the ungated one if there is one), or of the herb meadow
static func camp_at(kind: String, rng: RandomNumberGenerator) -> Vector2:
	if kind == "herbs":
		return Vector2(-50, 110)
	var open: Array = []
	var gated: Array = []
	for c in World.CAMPS:
		if c.size() <= 6 and str(c[0]) == kind:                  # the old camps first: a mark for an old kind stays where it was
			(gated if c.size() > 4 and str(c[4]) != "" else open).append(c[1])
	var l: Array = open if not open.is_empty() else gated
	if l.is_empty():
		l = zone_camps(kind)
	return _pick(rng, l) if not l.is_empty() else Vector2.ZERO

# the centres of the new land's camps with this kind, those near its own level (all of them if none is)
static func zone_camps(kind: String) -> Array:
	var own := int(load("res://scripts/monster.gd").KINDS[kind].lv)
	var near: Array = []
	var all: Array = []
	for c in World.CAMPS:
		if c.size() > 6 and (c[6].mix as Array).has(kind):
			all.append(c[1])
			if int(c[6].get("lv", World.camp_level(c[1]))) <= own + 2:
				near.append(c[1])
	return near if not near.is_empty() else all

# what a recipe is about, to avoid giving the same job twice in one set: "hunt:slime", "gather:wolf_pelt", "bounty:greyfang"
static func key_of(r: Dictionary) -> String:
	match str(r.get("t", "")):
		"hunt":
			return "hunt:%s" % str(r.get("kind", ""))
		"gather", "delivery":
			return "%s:%s" % [str(r.t), str(r.get("item", ""))]
		"bounty":
			return "bounty:%s" % str(r.get("mon", ""))
		"escort":
			return "escort:%s" % str(r.get("route", ""))
		"wanted":
			return "wanted:%s" % str(r.get("mon", ""))
		"investigate":
			return "investigate:%s" % str(r.get("area", ""))
	return ""

static func _rewards(rng: RandomNumberGenerator, band: Dictionary, v: float) -> Dictionary:
	var j := v * 0.7 + rng.randf() * 0.3                       # bigger jobs pay nearer the top of the band
	return {"gold": _lerp_i(band.gold, j), "xp": _lerp_i(band.xp, j + 0.1 * (rng.randf() - 0.5), 5), "points": _lerp_i(band.points, j, 1), "items": []}

# a text with a giver ("%s" at the start of a sentence, "%g" mid-sentence) and a count ("%d"); either may be left out
static func _fmt(text: String, giver: Array, n: int) -> String:
	text = text.replace("%g", str(giver[1]))
	var args: Array = []
	if text.contains("%s"):
		args.append(giver[0])
	if text.contains("%d"):
		args.append(n)
	return text % args if not args.is_empty() else text

static func _share(n: int, pair: Array) -> float:
	return 0.5 if int(pair[1]) <= int(pair[0]) else float(n - int(pair[0])) / float(int(pair[1]) - int(pair[0]))

# ---------- build: a recipe makes its def ----------

# the def of a recipe; {} when the recipe is not valid (an old or damaged save)
static func build(r) -> Dictionary:
	if not (r is Dictionary) or not (r as Dictionary).has("t") or not (r as Dictionary).has("id"):
		return {}
	var rng := _rng(int(r.get("seed", 0)))
	var rank := str(r.get("rank", ""))
	if rank_n(rank) < 0:
		return {}
	var t := str(r.t)
	var gv: Array = _pick(rng, GIVERS)
	var giver := str(gv[0])
	var d: Dictionary
	match t:
		"hunt":
			var h := _find(HUNTS, "kind", str(r.get("kind", "")), rank)
			if h.is_empty():
				return {}
			var n := clampi(int(r.get("n", 1)), int(h.n[0]), int(h.n[1]))
			var tx: Array = _pick(rng, h.text)
			d = {"title": str(tx[0]), "desc": _fmt(str(tx[1]), gv, n), "rank": rank, "giver": giver, "mark": camp_at(str(h.kind), rng),
				"objectives": [{"type": "kill", "kind": str(h.kind), "n": n}], "reward": _rewards(rng, BANDS[rank], _share(n, h.n))}
		"gather":
			var g := _find(GATHERS, "item", str(r.get("item", "")), rank)
			if g.is_empty():
				return {}
			var n := clampi(int(r.get("n", 1)), int(g.n[0]), int(g.n[1]))
			var tx: Array = _pick(rng, g.text)
			d = {"title": str(tx[0]), "desc": _fmt(str(tx[1]), gv, n), "rank": rank, "giver": giver, "mark": camp_at(str(g.from), rng),
				"objectives": [{"type": "collect", "item": str(g.item), "n": n, "turn_in": true}], "reward": _rewards(rng, BANDS[rank], _share(n, g.n))}
		"delivery":
			var l := _find(DELIVERIES, "item", str(r.get("item", "")), rank)
			if l.is_empty():
				return {}
			var n := clampi(int(r.get("n", 1)), int(l.n[0]), int(l.n[1]))
			var tx: Array = _pick(rng, l.text)
			var rw := _rewards(rng, BANDS[rank], _share(n, l.n))
			var cost := n * Items.value(str(l.item))                   # the potions and rations are bought: the job always pays more than they cost
			rw.gold = clampi(maxi(int(rw.gold), int(ceil(cost * 1.4 / 5.0)) * 5), int(BANDS[rank].gold[0]), int(BANDS[rank].gold[1]))
			d = {"title": str(tx[0]), "desc": _fmt(str(tx[1]), gv, n), "rank": rank, "giver": giver, "mark": l.at,
				"objectives": [{"type": "deliver", "item": str(l.item), "n": n, "npc": str(l.npc), "thanks": "Just what I was told to expect. Thank you, adventurer!"}], "reward": rw}
		"bounty":
			var m: Dictionary = BOUNTIES.get(str(r.get("mon", "")), {})
			if m.is_empty() or str(m.rank) != rank:
				return {}
			var si := int(r.get("site", 0))
			if si < 0 or si >= SITES.size():
				return {}
			var site: Vector2 = SITES[si].at
			d = {"title": str(m.title), "desc": str(_pick(rng, m.text)) % str(SITES[si].name), "rank": rank, "giver": giver, "mark": site,
				"objectives": [{"type": "kill", "kind": str(r.mon), "n": 1, "label": str(m.name)}], "bounty": true,
				"spawn": {"kind": str(r.mon), "at": site}, "reward": _rewards(rng, BANDS["bounty_" + rank], 0.5)}
		"escort":
			d = _build_escort(r, rng, rank, gv)
		"wanted":
			d = _build_wanted(r, rng, rank, gv)
		"investigate":
			d = _build_invest(r, rng, rank, gv)
		"world":
			return _build_world(r, rng)
		_:
			return {}
	if d.is_empty():
		return {}
	d["repeatable"] = false
	d["recipe"] = r
	d["gen"] = true
	return d

static func _route(id: String) -> Dictionary:
	for r in ROUTES:
		if str(r.id) == id:
			return r
	return {}

# an escort: the client, the route and the ambushes of its rank (F none; E one of wolves or goblins at 35%; D two bands of bandits at 35% and 70% of the way)
static func _build_escort(r: Dictionary, rng: RandomNumberGenerator, rank: String, gv: Array) -> Dictionary:
	var rt := _route(str(r.get("route", "")))
	var ci := int(r.get("client", 0))
	if rt.is_empty() or not (rt.ranks as Array).has(rank) or ci < 0 or ci >= CLIENTS.size() or not ESCORT_HP.has(rank):
		return {}
	var c: Dictionary = CLIENTS[ci]
	var gate := "south" if (rt.from as Vector2).y > 0.0 else "north"
	var tx: String = _pick(rng, ESCORT_TEXT)
	var amb: Array = []
	if rank == "E":
		amb.append([0.35, str(_pick(rng, ["wolf", "goblin"])), rng.randi_range(2, 3)])
	elif rank == "D":
		amb.append([0.35, "bandit", 3])
		amb.append([0.7, "bandit", 3])
	var dist := (rt.from as Vector2).distance_to(rt.to)
	var o := {"type": "escort", "from": rt.from, "to": rt.to, "r": ESCORT_R, "name": str(c.name), "who": str(c.who), "model": str(c.model), "hp": int(ESCORT_HP[rank]),
		"dest": str(rt.name), "ambush": amb}
	return {"title": "Escort: %s the %s" % [c.name, str(c.who).capitalize()], "desc": tx % [c.name, c.who, rt.name, gate], "rank": rank, "giver": str(c.name), "mark": rt.from,
		"objectives": [o], "reward": _rewards(rng, BANDS[rank], clampf((dist - 80.0) / 90.0, 0.0, 1.0))}

# a wanted band: its hideout, the leader(s) (kill objective on the leader's quest kind) and the bandits; paid from the bounty bands
static func _build_wanted(r: Dictionary, rng: RandomNumberGenerator, rank: String, gv: Array) -> Dictionary:
	var w: Dictionary = WANTED.get(str(r.get("mon", "")), {})
	var si := int(r.get("site", -1))
	if w.is_empty() or str(w.rank) != rank or si < 0 or si >= HIDEOUTS.size() or not (w.sites as Array).has(si):
		return {}
	var h: Dictionary = HIDEOUTS[si]
	var nl: int = (w.leaders as Array).size()
	var nb := int(w.bandits)
	return {"title": str(w.title), "desc": str(_pick(rng, w.text)) % str(h.name), "rank": rank, "giver": str(gv[0]), "mark": h.at,
		"objectives": [{"type": "kill", "kind": str(w.qkind), "n": nl, "label": str(w.name), "verb": "Bring in"}, {"type": "kill", "kind": "bandit", "n": nb, "label": "bandits"}],
		"wanted": {"at": h.at, "leaders": (w.leaders as Array).duplicate(), "bandits": nb, "leader_obj": 0, "bandit_obj": 1},
		"reward": _rewards(rng, BANDS["bounty_" + rank], 0.5)}

# an investigation: n of the area's spots (3 for F and E, 4 for D), and for a `culprit` template a fight at the end (2-3 bandits, a kill objective)
static func _build_invest(r: Dictionary, rng: RandomNumberGenerator, rank: String, gv: Array) -> Dictionary:
	var t := _find(INVEST, "area", str(r.get("area", "")), rank)
	if t.is_empty():
		return {}
	var a: Dictionary = AREAS[str(t.area)]
	var n := 4 if rank == "D" else 3
	var idx: Array = range((a.spots as Array).size())
	for i in range(idx.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = idx[i]
		idx[i] = idx[j]
		idx[j] = tmp
	idx = idx.slice(0, n)
	var spots: Array = []
	var texts: Array = []
	for i in idx:
		spots.append(a.spots[i])
		texts.append(a.texts[i])
	var os: Array = [{"type": "clue", "spots": spots, "texts": texts, "area": str(a.name)}]
	var d := {"title": str(t.title), "desc": str(t.text) % str(a.name), "rank": rank, "giver": str(gv[0]), "mark": a.at, "objectives": os,
		"reward": _rewards(rng, BANDS[rank], 0.3 + 0.4 * rng.randf())}
	if bool(t.get("culprit", false)):
		var cn := rng.randi_range(2, 3)
		os.append({"type": "kill", "kind": "culprit", "n": cn, "label": "the culprits"})
		d["culprit"] = {"at": a.at, "n": cn, "obj": 1, "kind": "bandit"}
	return d

static func _find(list: Array, field: String, value: String, rank: String) -> Dictionary:
	for e in list:
		if str(e[field]) == value and str(e.rank) == rank:
			return e
	return {}

# other parties' and high-rank contracts: shown, never takeable (`why` is the board's reason)
static func _build_world(r: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var src: Array = HIGH if str(r.get("src", "")) == "high" else OTHERS
	var i := int(r.get("i", 0))
	if i < 0 or i >= src.size():
		return {}
	var e: Dictionary = src[i]
	var rank := str(e.rank)
	var taken := src == OTHERS
	var party := ""
	if taken:
		var pi := int(r.get("party", 0))
		party = str(PARTIES[clampi(pi, 0, PARTIES.size() - 1)])
	var gold := [80, 180] if rank == "E" else [150, 300] if rank == "D" else [400, 800] if rank == "C" else [900, 1600] if rank == "B" else [2500, 4000] if rank == "A" else [6000, 9000]
	var pts := [15, 30] if rank == "E" else [30, 50] if rank == "D" else [60, 100] if rank == "C" else [120, 200] if rank == "B" else [250, 400] if rank == "A" else [500, 800]
	var v := rng.randf()
	return {"title": str(e.title), "desc": str(e.text), "rank": rank, "giver": "Guild notice" if not taken else party.trim_prefix("the ").capitalize(),
		"objectives": [{"type": "info", "text": "%s contract: %s" % [DONE_BY.get(str(e.kind), "Job"), str(e.title)]}], "repeatable": false,
		"reward": {"gold": _lerp_i(gold, v), "xp": _lerp_i([gold[0] / 2, gold[1] / 2], v), "points": _lerp_i(pts, v, 1), "items": []},
		"world": true, "party": party, "state": "others" if taken else "locked",
		"why": ("Taken by %s." % party) if taken else "Rank %s and above." % rank, "recipe": r, "gen": true}

# ---------- generate ----------

# One refresh: 4 to 6 takeable contracts (ranks around `rank`: its own, one above, at most one below) and 4 to 6 world entries, as defs in the
# Quests.DEFS shape, each with its "recipe" and its id ("c_<n>" / "w_<n>" from ctx.serial on). ctx: {"serial": int, "cave_open": bool, "busy": [key_of of
# the contracts already taken]}. The same seed and ctx always give the same set.
static func generate(seed_v: int, rank: String, ctx := {}) -> Array:
	var rng := _rng(seed_v)
	var serial := int(ctx.get("serial", 0))
	var cave_open := bool(ctx.get("cave_open", false))
	var used := {}
	for k in ctx.get("busy", []):
		used[str(k)] = true
	var base := clampi(rank_n(rank), 0, TOP)
	var types := ["hunt", "gather", "delivery", "bounty", "hunt", "gather", "escort", "wanted", "investigate"]
	for i in range(types.size() - 1, 0, -1):                            # a shuffled order of kinds, so a refresh is not always the same mix
		var j := rng.randi() % (i + 1)
		var tmp = types[i]
		types[i] = types[j]
		types[j] = tmp
	var want := rng.randi_range(TAKE_MIN, TAKE_MAX)
	var out: Array = []
	var tries := 0
	while out.size() < want and tries < 60:
		var t: String = types[tries % types.size()]
		tries += 1
		var roll := rng.randf()
		var rk := base
		if roll >= 0.45 and roll < 0.8:
			rk = mini(base + 1, TOP)
		elif roll >= 0.8:
			rk = maxi(base - 1, 0)
		var rec := _recipe(rng, t, RANKS[rk], cave_open, used)
		if rec.is_empty():
			continue
		used[key_of(rec)] = true
		rec["id"] = "c_%d" % (serial + out.size())
		out.append(build(rec))
	# the world's: 2-3 taken by other parties (E-D), 2-3 above anyone's rank here (C-S)
	var wn := rng.randi_range(WORLD_MIN, WORLD_MAX)
	var n_others := wn / 2
	var n_high := wn - n_others
	var pool_o := range(OTHERS.size())
	var pool_h := range(HIGH.size())
	var titles := {}
	for d in out:
		titles[str(d.title)] = true
	for k in wn:
		var high := k >= n_others
		var pool: Array = pool_h if high else pool_o
		var pi := rng.randi() % pool.size()
		var idx: int = pool[pi]
		if titles.has(str((HIGH if high else OTHERS)[idx].title)) and pool.size() > 1:          # not the same title as a takeable contract (Red Jory, the Ferry Brothers)
			pi = (pi + 1) % pool.size()
			idx = pool[pi]
		pool.remove_at(pi)
		var rec := {"t": "world", "id": "w_%d" % (serial + out.size()), "rank": str((HIGH if high else OTHERS)[idx].rank), "seed": rng.randi() % 1000000,
			"src": "high" if high else "others", "i": idx, "party": rng.randi() % PARTIES.size()}
		out.append(build(rec))
	return out

# a recipe of template `t` at rank `rk` that is not in `used`; {} if there is none
static func _recipe(rng: RandomNumberGenerator, t: String, rk: String, cave_open: bool, used: Dictionary) -> Dictionary:
	var seed_v := rng.randi() % 1000000
	var cands: Array = []
	match t:
		"hunt":
			for h in HUNTS:
				if str(h.rank) == rk and (str(h.get("gate", "")) != "cave" or cave_open) and not used.has("hunt:%s" % h.kind):
					cands.append({"t": "hunt", "rank": rk, "kind": str(h.kind), "n": rng.randi_range(int(h.n[0]), int(h.n[1])), "seed": seed_v})
		"gather":
			for g in GATHERS:
				if str(g.rank) == rk and (str(g.get("gate", "")) != "cave" or cave_open) and not used.has("gather:%s" % g.item):
					cands.append({"t": "gather", "rank": rk, "item": str(g.item), "n": rng.randi_range(int(g.n[0]), int(g.n[1])), "seed": seed_v})
		"delivery":
			for l in DELIVERIES:
				if str(l.rank) == rk and not used.has("delivery:%s" % l.item):
					cands.append({"t": "delivery", "rank": rk, "item": str(l.item), "n": rng.randi_range(int(l.n[0]), int(l.n[1])), "seed": seed_v})
		"bounty":
			for k in BOUNTIES:
				if str(BOUNTIES[k].rank) == rk and not used.has("bounty:%s" % k):
					var sites: Array = BOUNTIES[k].sites
					cands.append({"t": "bounty", "rank": rk, "mon": str(k), "site": int(sites[rng.randi() % sites.size()]), "seed": seed_v})
		"escort":
			var one := false                                           # one escort at a time: none while one is held (or already drawn into this set)
			for k in used:
				one = one or str(k).begins_with("escort:")
			for ri in ROUTES.size():
				if not one and (ROUTES[ri].ranks as Array).has(rk):
					cands.append({"t": "escort", "rank": rk, "route": str(ROUTES[ri].id), "client": rng.randi() % CLIENTS.size(), "seed": seed_v})
		"wanted":
			for k in WANTED:
				if str(WANTED[k].rank) == rk and not used.has("wanted:%s" % k):
					var sites: Array = WANTED[k].sites
					cands.append({"t": "wanted", "rank": rk, "mon": str(k), "site": int(sites[rng.randi() % sites.size()]), "seed": seed_v})
		"investigate":
			for e in INVEST:
				if str(e.rank) == rk and not used.has("investigate:%s" % e.area):
					cands.append({"t": "investigate", "rank": rk, "area": str(e.area), "seed": seed_v})
	return cands[rng.randi() % cands.size()] if not cands.is_empty() else {}
