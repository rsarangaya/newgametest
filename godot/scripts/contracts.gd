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

# the D-rank exam's lair (quests.gd exam_d): far north-west in the forest, clear of every camp
const LAIR := Vector2(-60, -150)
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
	{"name": "the northern forest", "at": Vector2(45, -150)},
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
		if str(c[0]) == kind:
			(gated if c.size() > 4 and str(c[4]) != "" else open).append(c[1])
	var l: Array = open if not open.is_empty() else gated
	return _pick(rng, l) if not l.is_empty() else Vector2.ZERO

# what a recipe is about, to avoid giving the same job twice in one set: "hunt:slime", "gather:wolf_pelt", "bounty:greyfang"
static func key_of(r: Dictionary) -> String:
	match str(r.get("t", "")):
		"hunt":
			return "hunt:%s" % str(r.get("kind", ""))
		"gather", "delivery":
			return "%s:%s" % [str(r.t), str(r.get("item", ""))]
		"bounty":
			return "bounty:%s" % str(r.get("mon", ""))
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
		"world":
			return _build_world(r, rng)
		_:
			return {}
	d["repeatable"] = false
	d["recipe"] = r
	d["gen"] = true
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
	var types := ["hunt", "gather", "delivery", "bounty", "hunt", "gather"]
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
	for k in wn:
		var high := k >= n_others
		var pool: Array = pool_h if high else pool_o
		var pi := rng.randi() % pool.size()
		var idx: int = pool[pi]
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
	return cands[rng.randi() % cands.size()] if not cands.is_empty() else {}
