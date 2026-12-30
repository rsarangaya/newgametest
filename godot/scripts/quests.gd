extends RefCounted
# The quest engine: the quest data and the rules, with no UI (the tracker is in hud.gd, the log window is questview.gd). Like church.gd
# and shops.gd it is static: the state lives on the player as `player.quests`:
#   {"active": {id: {"progress": [n per objective], "track": bool}}, "done": {id: times completed}}
# Objectives: {"type": "kill", "kind": monster kind, "n"} | {"type": "collect", "item": id, "n", "turn_in"?} | {"type": "talk", "npc": key} |
# {"type": "reach", "at": Vector2(x, z), "r": metres} | {"type": "deliver", "item": id, "n", "npc": key, "thanks"?}: talking to that person with n of the item
# in the bag takes them and marks it done (like "talk"). Kills, talks and reaching a place count once done and stay done; a collect objective
# always shows what is in the bag now (it can go down again) and takes the items only at the end when it says "turn_in".
# M4.5b: {"type": "clue", "spots": [Vector2], "texts": [str], "area"}: read each spot once (the progress int is a bitmask of the spots read; progress() gives the count) |
# {"type": "escort", "from", "to", "r", "name", "who", "model", "hp", "dest", "ambush"}: done when the client stands within r of `to` (escort.gd). `fail()` ends a contract
# without a reward. `live` holds what the world knows that the state does not: {id: {"line": tracker text, "mark": Vector2}} (escort.gd).
# M4.6b: {"type": "flag", "key", "text"}: a step the UI reports with flag(pl, key); only the first unfinished flag step can be done, and only by its own key. A quest
# with "tutorial": true is given by the story: no board, no listing, no rank rules, not abandonable, and it completes itself when its last step is done (no turn-in).
# M4.7a side quests (sidequests.gd, "side": true, "giver_npc"): never on the board, taken from the giver in the talk window, objectives done
# in order. {"type": "choice", "key", "npc", "prompt", "text", "options": [{"id", "text", "line"?, "need"?: "food"}]}: done when choose() picks one;
# the pick stays in `choices` ("<quest>.<key>": option id), also after the quest ends. "if": "<key>=<id>" on an objective: it only counts and
# shows when that choice was made (else it counts as done). A def's `outcomes` ("<key>=<id>": {"reward" fields, "rel", "line"}) apply on completion.
# "give": items put in the bag on accept and taken back when the quest ends; "self_done": completes itself (no turn-in talk).
# M4.7b: "gives": [item] on an objective, handed over when it is met (the Item Box takes what the bag cannot); taken back like "give" items.
# Progress is always within 0..n of its objective. Messages go through player.system (the HUD's feed).
# Generated contracts (M4.5a, contracts.gd): the saved state also holds {"contracts": {id: recipe}, "world": {id: recipe}, "serial": n, "refresh_t": seconds of play since
# the last refresh}; `GEN` is the registry of their defs, rebuilt from those recipes (register) so `has/def` find them like DEFS. "world" entries are never takeable.

const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Sides := preload("res://scripts/sidequests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const Relations := preload("res://scripts/relations.gd")
const FOOD := ["jerky", "healing_herb", "potion_hp", "potion_mp"]     # what "need": "food" takes, the first you have
const RANKS := ["F", "E", "D", "C", "B", "A", "S"]
const RANK_POINTS := {"E": 100, "D": 400, "C": 1200, "B": 3000, "A": 7000}   # guild points that qualify for each rank (DESIGN "Adventurer ranks"); S has none
const TRIAL_LEVEL := 15               # the class level of the first upgrade: its trial here, its gate in classes.gd ADVANCED_REQ
const TRACK_MAX := 3                  # quests the HUD tracker shows at once
const FORCED_WHY := "Finish your first job first."

# the opening chapter (M4.2): each job needs the one before it. `mark` is the place the map and compass point at while the quest is not finished.
static var DEFS := {                                # a var, not a const, so a test can add its own quests
	"herbs": {"title": "Healing Herbs", "giver": "The apothecary", "rank": "F", "repeatable": true, "mark": Vector2(-50.0, 110.0),
		"desc": "The apothecary needs healing herbs from the meadow's edge, west of the farm fields. Pick five and bring them to the guild.",
		"objectives": [{"type": "collect", "item": "healing_herb", "n": 5, "turn_in": true}],
		"reward": {"gold": 40, "xp": 40, "points": 5, "items": []}},
	"slime_farm": {"title": "Slimes in the Fields", "giver": "Farmers of Aldwick", "rank": "F", "repeatable": false, "prereq": "herbs", "mark": Vector2(56.0, 153.0),
		"desc": "Slimes are creeping over the farm fields. Clear five of them from the camp south of the east fields.",
		"objectives": [{"type": "kill", "kind": "slime", "n": 5}],
		"reward": {"gold": 60, "xp": 80, "points": 10, "items": [["potion_hp", 2]]}},
	"delivery": {"title": "A Delivery for the Farm", "giver": "The farmer", "rank": "F", "repeatable": false, "prereq": "slime_farm", "mark": Vector2(-5.0, 100.0),
		"desc": "The farm is out of healing potions. Buy three at Aldwick Goods and bring them to the farmer by the farmhouse.",
		"objectives": [{"type": "deliver", "item": "potion_hp", "n": 3, "npc": "farmer", "thanks": "Just what we needed. Bless you, adventurer!"}],
		"reward": {"gold": 120, "xp": 60, "points": 10, "items": []}},
	# M4.3a: the cave opens when this is taken (level.gd set_cave_open); the points of the whole chapter add up to 100 (the E-rank exam, M4.3b)
	"cave_rats": {"title": "Squeaks in the Cave", "giver": "Aldwick watch", "rank": "F", "repeatable": false, "prereq": "delivery", "mark": Vector2(187.0, -26.0),
		"desc": "Giant rats and bats have nested in the old cave in the eastern cliff, and the watch has had the boards taken down for you. Clear four rats and three bats.",
		"objectives": [{"type": "kill", "kind": "rat", "n": 4}, {"type": "kill", "kind": "bat", "n": 3}],
		"reward": {"gold": 80, "xp": 120, "points": 30, "items": []}},
	"goblin_scouts": {"title": "Goblin Scouts", "giver": "The guild", "rank": "F", "repeatable": false, "prereq": "cave_rats", "mark": Vector2(99.0, 15.0),
		"desc": "Goblin scouts are watching the east road, a good way out from the walls. Defeat three of them (only the scouts count, not the goblins at the ruins).",
		"objectives": [{"type": "kill", "kind": "goblin_scout", "n": 3}],
		"reward": {"gold": 100, "xp": 150, "points": 45, "items": []},
		"reveal": {"line": "The scouts carried a crude map: it marks a goblin den in the hills. The guild will set an exam for you there.", "place": "Goblin Den"}},
	# M4.3b: the rank-up exam. `min_points`: the board lists it only to a player with that many guild points; `exam`: the rank it gives (`rank_up` reward)
	"exam_e": {"title": "E-rank Exam: The Goblin Den", "giver": "The guild", "rank": "F", "repeatable": false, "prereq": "goblin_scouts", "mark": Vector2(118.0, -104.0),
		"min_points": 100, "exam": "E",
		"desc": "The scouts' map leads to a goblin den in the north-eastern hills. An examiner will meet you at its gate and watch you clear it: five den goblins and their chief. Dying only sends you back to town; what you have defeated stays counted.",
		"objectives": [{"type": "talk", "npc": "examiner"}, {"type": "kill", "kind": "den_goblin", "n": 5}, {"type": "kill", "kind": "goblin_chief", "n": 1}],
		"reward": {"gold": 150, "xp": 200, "points": 20, "items": [], "rank_up": "E"}},
	# M4.4a: the class trial (the promotion gate of the first upgrade, classes.gd ADVANCED_REQ). `trial`: the board shows the gold line;
	# `min_rank` hard floor; `min_class_level`; `tier`: the current class tier. Taken once, its completion is the key `trial_adv` in quests.done.
	"trial_adv": {"title": "Class Trial: Proof of Strength", "giver": "The guild", "rank": "D", "repeatable": false, "mark": Vector2(-60.0, 168.0),
		"trial": true, "min_rank": "D", "min_class_level": TRIAL_LEVEL, "tier": 1,
		"desc": "Before the guild lets you walk a higher path, it wants proof. A yeti has taken the southern meadow: defeat it alone, and come back.",
		"objectives": [{"type": "kill", "kind": "yeti", "n": 1}],
		"reward": {"gold": 300, "xp": 400, "points": 30, "items": []}},
	# M4.5a: the D-rank exam. A unique named beast at a fixed lair (spawned only while this is taken: main.gd _sync_bounties), 400 guild points to take it.
	"exam_d": {"title": "D-rank Exam: The Ashen Alpha", "giver": "The guild", "rank": "E", "repeatable": false, "prereq": "exam_e", "mark": Contracts.LAIR,
		"min_points": 400, "exam": "D",
		"desc": "A huge ash-grey wolf, the Ashen Alpha, rules the pack in the forest hollow far to the north-west. The guild wants proof that a rank D adventurer can face it. Go to the Ashen Hollow and defeat it. Dying only sends you back to town.",
		"objectives": [{"type": "kill", "kind": "ashen_alpha", "n": 1, "label": "The Ashen Alpha"}],
		"spawn": {"kind": "ashen_alpha", "at": Contracts.LAIR},
		"reward": {"gold": 300, "xp": 400, "points": 40, "items": [], "rank_up": "D"}},
	# M4.6b: the first quest, given at the end of the arrival (main.gd arrived): it teaches the status window (hud.gd shows the step as a banner)
	"tut_status": {"title": "A New Life", "giver": "Yourself", "rank": "F", "repeatable": false, "tutorial": true,
		"desc": "A new world, a new body, and apparently a new skill. Take stock of what you have.",
		"objectives": [{"type": "flag", "key": "status_open", "text": "Open your Status window"},
			{"type": "flag", "key": "cheat_page", "text": "Inspect your cheat skill"},
			{"type": "flag", "key": "status_closed", "text": "Close the Status window"}],
		"next": "tut_guild",
		"reward": {"gold": 0, "xp": 10, "points": 0, "items": []}},
	# M4.6c: the second step, given when the first is done. "at" points the map at the guild door while that flag step is open; "have": the step
	# is done already when the player's card has that key (registered before the quest came)
	"tut_guild": {"title": "The Adventurer's Guild", "giver": "Yourself", "rank": "F", "repeatable": false, "tutorial": true,
		"desc": "A card from the guild in Aldwick would make this world a little less strange. Go there and register.",
		"objectives": [{"type": "flag", "key": "guild_enter", "text": "Go to the Adventurer's Guild", "at": Vector2(0.0, -15.9)},
			{"type": "flag", "key": "register", "text": "Register at the reception desk", "have": "rank"},
			{"type": "flag", "key": "veteran", "text": "Meet the veteran"}],
		"next": "tut_shop",
		"reward": {"gold": 0, "xp": 10, "points": 0, "items": []}},
	# M4.6d: the shopping trip and the first job. "need": the step is done as soon as the player has that (see _met); "before": the tracker's
	# words until the world starts the step (live[id].ambush); "end": the tutorial's closing message
	"tut_shop": {"title": "Gearing Up", "giver": "Yourself", "rank": "F", "repeatable": false, "tutorial": true,
		"desc": "Garrick had a point: an empty hand and an empty belt are a poor start. Buy a weapon (a dagger, or a bow or a sword if your skill wants one) and a healing potion.",
		"objectives": [{"type": "flag", "key": "buy_dagger", "text": "Buy a weapon at Ironhand Smithy", "at": Vector2(6.9, 26.0), "need": "owns:dagger|bow|sword"},
			{"type": "flag", "key": "equip_dagger", "text": "Equip the weapon", "need": "wields:dagger|bow|sword"},
			{"type": "flag", "key": "buy_potion", "text": "Buy a healing potion at Aldwick Goods", "at": Vector2(18.9, -1.0), "need": "owns:potion_hp"}],
		"next": "tut_job",
		"reward": {"gold": 0, "xp": 10, "points": 0, "items": []}},
	"tut_job": {"title": "Your First Job", "giver": "Yourself", "rank": "F", "repeatable": false, "tutorial": true, "end": true,
		"desc": "A registered adventurer takes jobs. The quest board in the guild hall is the place to start.",
		"objectives": [{"type": "flag", "key": "board_open", "text": "Check the quest board in the guild hall", "at": Vector2(0.0, -15.9)},
			{"type": "flag", "key": "take_herbs", "text": "Take the Healing Herbs job", "need": "active:herbs"},
			{"type": "flag", "key": "ambush", "text": "Deal with the slime", "before": "Gather healing herbs west of the fields", "at": Vector2(-52.0, 111.0)},
			{"type": "flag", "key": "potion", "text": "Drink a healing potion"}],
		"reward": {"gold": 0, "xp": 20, "points": 0, "items": []}},
}
static func _static_init() -> void:
	DEFS.merge(Sides.DEFS)
	DEFS.merge(ClassQ.DEFS)
	Sides.PEOPLE.merge(ClassQ.PEOPLE)
	Sides.MEET_ON_TALK.append_array(ClassQ.MEET_ON_TALK)

static var GEN := {}                                # the generated contracts' defs (id -> def), from the recipes in the player's quests
static var live := {}                               # quest id -> {"line": an extra tracker line, "mark": where the map points now} (escort.gd: the client's HP, the destination)

# ---------- the data ----------

static func has(id: String) -> bool:
	return DEFS.has(id) or GEN.has(id)

static func def(id: String) -> Dictionary:
	return DEFS[id] if DEFS.has(id) else GEN.get(id, {})

static func is_tutorial(id: String) -> bool:
	return bool(def(id).get("tutorial", false))

static func is_side(id: String) -> bool:
	return bool(def(id).get("side", false))

static func title(id: String) -> String:
	return str(def(id).get("title", id))

static func objectives(id: String) -> Array:
	return def(id).get("objectives", [])

# the words for objective i: a step with "before" reads that until the world has started it (live[id].ambush) or it is done
static func line_text(id: String, i: int, done := false) -> String:
	var o: Dictionary = objectives(id)[i]
	if o.has("before") and not done and not bool(live.get(id, {}).get("ambush", false)):
		return str(o.before)
	return obj_text(o)

# how much of an objective makes it done
static func goal(o: Dictionary) -> int:
	if str(o.type) == "clue":
		return maxi((o.spots as Array).size(), 1)
	return maxi(int(o.get("n", 1)), 1) if str(o.type) in ["kill", "collect"] else 1     # ("info": a line a world contract shows, nothing to do)

static func obj_text(o: Dictionary) -> String:
	if o.has("text") and str(o.type) in ["talk", "deliver"]:
		return str(o.text)
	match str(o.type):
		"kill":
			return "%s %s" % [str(o.get("verb", "Defeat")), str(o.label) if o.has("label") else _plural(str(o.kind).capitalize(), goal(o))]
		"clue":
			return "Find clues near %s" % str(o.get("area", "the marked place"))
		"escort":
			return "Escort %s to %s" % [str(o.get("name", "the client")), str(o.get("dest", "the marked place"))]
		"choice":
			return str(o.get("text", "Make your choice"))
		"spar":
			return str(o.get("text", "Win the spar"))
		"range":
			return str(o.get("text", "Hit the targets"))
		"collect":
			return "Collect %s" % _plural(Items.item_name(str(o.item)), goal(o))
		"talk":
			return "Talk to the %s" % str(o.npc).trim_prefix("the ")
		"deliver":
			return "Bring %s to the %s" % [_plural(Items.item_name(str(o.item)), int(o.get("n", 1))), str(o.npc).trim_prefix("the ")]
		"info", "flag":
			return str(o.get("text", ""))
		"reach":
			return "Go to %s" % str(o.get("label", "the marked place"))
	return "?"

static func _plural(s: String, n: int) -> String:
	return s if n == 1 else "%d %ss" % [n, s]

static func reward_text(id: String, points := -1, q := {}) -> String:       # `points`: what is really paid (a job below your rank pays half), -1 = as written
	var r: Dictionary = reward_of(q, id) if not q.is_empty() else def(id).get("reward", {})
	var parts: Array = []
	if int(r.get("gold", 0)) > 0:
		parts.append("%d G" % int(r.gold))
	if int(r.get("xp", 0)) > 0:
		parts.append("%d XP" % int(r.xp))
	if int(r.get("points", 0)) > 0:
		parts.append("%d guild points" % (int(r.points) if points < 0 else points))
	for e in r.get("items", []):
		parts.append("%s x%d" % [Items.item_name(str(e[0])), int(e[1])])
	return ", ".join(parts)

# the outcome of the choices made ({} when none matches)
static func outcome(q: Dictionary, id: String) -> Dictionary:
	var outs: Dictionary = def(id).get("outcomes", {})
	for cond in outs:
		if choice(q, id + "." + str(cond).get_slice("=", 0)) == str(cond).get_slice("=", 1):
			return outs[cond]
	return {}

static func reward_of(q: Dictionary, id: String) -> Dictionary:
	var rw: Dictionary = (def(id).get("reward", {}) as Dictionary).duplicate()
	rw.merge(outcome(q, id).get("reward", {}), true)
	return rw

# the words for the choices made in this quest (the quest log)
static func choice_lines(q: Dictionary, id: String) -> Array:
	var out: Array = []
	var extra: Dictionary = def(id).get("choice_text", {})
	for cond in extra:
		if choice(q, id + "." + str(cond).get_slice("=", 0)) == str(cond).get_slice("=", 1):
			out.append(str(extra[cond]))
	for o in objectives(id):
		if str(o.type) != "choice":
			continue
		var picked := choice(q, id + "." + str(o.key))
		for opt in o.options:
			if str(opt.id) == picked:
				out.append("You chose: %s" % str(opt.text))
	return out

static func _set_choice(pl, id: String, key: String, value: String) -> void:
	if not pl.quests.has("choices"):
		pl.quests["choices"] = {}
	pl.quests.choices[id + "." + key] = value
	_changed(pl)

# picks an option of the current choice step; "" or why not (nothing is taken then)
static func choose(pl, id: String, opt_id: String) -> String:
	var i := current(pl.quests, id)
	if i < 0 or str(objectives(id)[i].type) != "choice":
		return "There is nothing to decide."
	var o: Dictionary = objectives(id)[i]
	for opt in o.options:
		if str(opt.id) != opt_id:
			continue
		if str(opt.get("need", "")) == "food":
			var food := ""
			for f in FOOD:
				if pl.inv.count_all(f) > 0:
					food = f
					break
			if food == "":
				return "You have nothing to share: dried meat, a healing herb or a potion would do."
			pl.inv.consume(food, 1)
			pl.system("Shared: %s" % Items.item_name(food))
		_set_choice(pl, id, str(o.key), opt_id)
		_put(pl, id, i, 1)
		return ""
	return "There is nothing to decide."

# reading an item (bag): a quest that gave it notes that it was read
static func read_item(pl, item: String) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		if (def(str(id)).get("give", []) as Array).has(item) and choice(pl.quests, str(id) + ".read") != "yes":
			_set_choice(pl, str(id), "read", "yes")

# ---------- the state ----------

static func blank() -> Dictionary:
	GEN.clear()                                                  # the registry belongs to the state it was built from
	live.clear()
	return {"active": {}, "done": {}, "contracts": {}, "world": {}, "serial": 0, "refresh_t": 0.0, "choices": {}}

static func is_active(q: Dictionary, id: String) -> bool:
	return (q.active as Dictionary).has(id)

static func times_done(q: Dictionary, id: String) -> int:
	return int((q.done as Dictionary).get(id, 0))

static func progress(q: Dictionary, id: String, i: int) -> int:
	var v := mask(q, id, i)
	if v != 0 and i < objectives(id).size() and str(objectives(id)[i].type) == "clue":
		var n := 0                                               # a clue objective keeps the spots read as bits: its progress is how many
		while v != 0:
			n += v & 1
			v >>= 1
		return n
	return v

# the raw progress int (for a clue objective: the bits of the spots read)
static func mask(q: Dictionary, id: String, i: int) -> int:
	if not is_active(q, id):
		return 0
	var p: Array = q.active[id].progress
	return int(p[i]) if i < p.size() else 0

# the option picked for "<quest>.<key>", "" when none
static func choice(q: Dictionary, k: String) -> String:
	return str((q.get("choices", {}) as Dictionary).get(k, ""))

# whether objective i counts: its "if" ("<key>=<id>", of this quest's choices) holds
static func applies(q: Dictionary, id: String, i: int) -> bool:
	var cond := str(objectives(id)[i].get("if", ""))
	return cond == "" or choice(q, id + "." + cond.get_slice("=", 0)) == cond.get_slice("=", 1)

# the first unmet objective that counts, -1 when all are met
static func current(q: Dictionary, id: String) -> int:
	if not is_active(q, id):
		return -1
	var os := objectives(id)
	for i in os.size():
		if applies(q, id, i) and progress(q, id, i) < goal(os[i]):
			return i
	return -1

# whether objective i may advance now: side quests are done in order
static func _open(q: Dictionary, id: String, i: int) -> bool:
	return not is_side(id) or current(q, id) == i

# the objectives the tracker and the log list: a side quest shows the steps done and the one in hand (what comes after is a surprise)
static func shown(q: Dictionary, id: String) -> Array:
	var out: Array = []
	var cur := current(q, id)
	for i in objectives(id).size():
		if not applies(q, id, i):
			continue
		if not is_side(id) or cur < 0 or i <= cur:
			out.append(i)
	return out

# every objective is met
static func ready(q: Dictionary, id: String) -> bool:
	if not is_active(q, id):
		return false
	return current(q, id) < 0

# rank letters as numbers (F = 0); -1 for anything else
static func rank_n(r: String) -> int:
	return RANKS.find(r) if r != "" else -1

# "" when the quest can be taken now, else why not. `rank` is the player's guild rank: "" = not registered (refused); null = no rank rules (engine tests).
# A quest one rank above yours is allowed (the board warns), more than that is refused.
# `points` (the player's guild points; null = not checked) must reach the quest's "min_points".
# `ctx` ({"class_level", "tier"} from player_ctx; null = not checked) feeds the class rules "min_class_level" and "tier".
# "min_rank" is a hard floor (no one-above allowance); the board hides what a player cannot take on those rules.
static func can_accept(q: Dictionary, id: String, rank = null, points = null, ctx = null) -> String:
	if not has(id):
		return "No such quest."
	if bool(def(id).get("world", false)):                         # another party's or a high-rank contract: shown, never taken
		return str(def(id).get("why", "Not for you."))
	if is_tutorial(id):                                           # given by the story: no rank, points or prerequisite
		return "You already have that quest." if is_active(q, id) else ("You have done that one." if times_done(q, id) > 0 else "")
	if is_side(id):                                               # from a person, not the board: no rank rules beyond a hard floor
		if is_active(q, id):
			return "You already have that quest."
		if times_done(q, id) > 0 and not bool(def(id).get("repeatable", false)):
			return "You have done that one."
		var first := str(def(id).get("prereq", ""))
		if first != "" and times_done(q, first) <= 0:
			return "You are not ready for that one yet."
		if ctx != null and def(id).has("cls") and str(ctx.get("cls", "")) != str(def(id).cls):
			return "That is for a %s." % str(load("res://scripts/classes.gd").info(str(def(id).cls)).get("name", def(id).cls))
		if ctx != null and def(id).has("min_class_level") and int(ctx.get("line_level", ctx.get("class_level", 0))) < int(def(id).min_class_level):
			return "Come back at class level %d." % int(def(id).min_class_level)
		if rank != null and def(id).has("min_rank") and rank_n(str(rank)) < rank_n(str(def(id).min_rank)):
			return "That is for rank %s adventurers." % def(id).min_rank
		return ""
	if id == "trial_adv" and ctx != null and ClassQ.trial_of(str(ctx.get("cls", ""))) != "":
		return "Your mentor sets your trial."
	if id != "herbs" and forced_job(q):
		return FORCED_WHY
	var who := "The trial" if bool(def(id).get("trial", false)) else "That job"
	if rank != null and def(id).has("min_rank") and str(rank) != "" and rank_n(str(rank)) < rank_n(str(def(id).min_rank)):
		return "%s is for rank %s adventurers." % [who, def(id).min_rank]
	if rank != null:
		if str(rank) == "":
			return "Register at the guild first."
		if rank_n(str(def(id).get("rank", "F"))) - rank_n(str(rank)) > 1:
			return "That job is too dangerous for your rank."
	if is_active(q, id):
		return "You already have that quest."
	if times_done(q, id) > 0 and not bool(def(id).get("repeatable", false)):
		return "You have done that one."
	var pre := str(def(id).get("prereq", ""))
	if pre != "" and times_done(q, pre) <= 0:
		return "You are not ready for that one yet."
	if points != null and int(points) < int(def(id).get("min_points", 0)):
		return "You need %d guild points for the exam." % int(def(id).min_points)
	if ctx != null:
		if int(ctx.get("class_level", 0)) < int(def(id).get("min_class_level", 0)):
			return "%s needs class level %d." % [who, int(def(id).min_class_level)]
		if def(id).has("tier") and int(ctx.get("tier", 0)) != int(def(id).tier):
			return "%s is not for your class." % who
	return ""

# the player facts the class rules of a quest need
# "cls": the first class of your line (a Knight is still a Swordsman); "line_level": your highest class level along it
static func player_ctx(pl) -> Dictionary:
	var line: Array = load("res://scripts/classes.gd").lineage(str(pl.stats.cls))
	var top: int = pl.stats.class_level()
	for c in line:
		top = maxi(top, int(pl.stats.class_levels.get(c, {}).get("lv", 0)))
	return {"class_level": pl.stats.class_level(), "tier": int(pl.stats.info().get("tier", 0)),
		"cls": str(line[0]) if not line.is_empty() else str(pl.stats.cls), "line_level": top}

# what the guild board offers a player of this rank: quests of his rank and one above, whose prerequisite is done, that are not taken
# (and, unless repeatable, not finished). Empty when not registered ("").
static func board(q: Dictionary, rank: String, points = null, ctx = null) -> Array:
	var out: Array = []
	if rank == "":
		return out
	for id in DEFS.keys() + GEN.keys():
		if is_tutorial(str(id)) or is_side(str(id)):
			continue
		if can_accept(q, str(id), rank, points, ctx) == "" and rank_n(str(def(str(id)).get("rank", "F"))) <= rank_n(rank) + 1:
			out.append(str(id))
	return out

# every entry of the guild board with its state (M4.5a, DESIGN "Guild board, live"): [{"id", "state", "why"}] sorted yours, available, above, locked, others'.
#   yours: taken by you; available: you can take it; above: takeable but above your rank (the board warns); locked: `why` says what is missing;
#   others: taken by another party (`why` names it). Finished one-off jobs and the class trial of another tier are left out. Empty when not registered.
const STATES := ["yours", "available", "above", "locked", "others"]
static func listing(q: Dictionary, rank: String, points = null, ctx = null) -> Array:
	var by := {}
	for s in STATES:
		by[s] = []
	if rank == "":
		return []
	for id in DEFS.keys() + GEN.keys():
		var e := _list_entry(q, str(id), rank, points, ctx)
		if not e.is_empty():
			by[e.state].append(e)
	var out: Array = []
	for s in STATES:
		out.append_array(by[s])
	return out

static func _list_entry(q: Dictionary, id: String, rank: String, points, ctx) -> Dictionary:
	var d := def(id)
	if is_tutorial(id) or is_side(id):
		return {}
	if is_active(q, id):
		return {"id": id, "state": "yours", "why": ""}
	if id == "trial_adv" and ctx != null and ClassQ.trial_of(str(ctx.get("cls", ""))) != "":
		return {}                                                  # that class has a trial of its own
	var forced := forced_job(q)
	if forced and id != "herbs":
		var gone := times_done(q, id) > 0 and not bool(d.get("repeatable", false))
		if gone or (d.has("tier") and ctx != null and int(ctx.get("tier", 0)) != int(d.tier)):
			return {}
		return {"id": id, "state": "locked", "why": FORCED_WHY}
	if bool(d.get("world", false)):
		return {"id": id, "state": str(d.state), "why": str(d.why)}
	if times_done(q, id) > 0 and not bool(d.get("repeatable", false)):
		return {}
	if d.has("tier") and ctx != null and int(ctx.get("tier", 0)) != int(d.tier):
		return {}
	var why := can_accept(q, id, rank, points, ctx)
	if why == "":
		var e := {"id": id, "state": "above" if above_rank(id, rank) else "available", "why": ""}
		if forced:
			e["tutorial"] = true                                   # the one job the tutorial makes you take
		return e
	if d.has("min_points") and why.begins_with("You need"):
		why = "Needs %d guild points." % int(d.min_points)
	return {"id": id, "state": "locked", "why": why}

# a quest above the player's rank (the board warns)
static func above_rank(id: String, rank: String) -> bool:
	return rank_n(str(def(id).get("rank", "F"))) > rank_n(rank)

# the tracked quests in the order they were taken (at most TRACK_MAX)
static func tracked(q: Dictionary) -> Array:
	var out: Array = []
	for id in q.active:
		if bool(q.active[id].track) and out.size() < TRACK_MAX:
			out.append(id)
	return out

# where the map and the compass should point: the first unmet "reach" objective (or the quest's own "mark") of the first tracked quest that has one; null if none
static func target(q: Dictionary) -> Variant:
	for id in tracked(q):
		if live.has(id) and live[id].has("mark") and not ready(q, id):       # the escort's destination once it has begun
			return live[id].mark
		var os := objectives(id)
		if is_side(id):
			var c := current(q, id)
			if c >= 0 and os[c].has("mark"):
				return os[c].mark
			continue
		for i in os.size():
			if (str(os[i].type) == "reach" and progress(q, id, i) < 1) or (os[i].has("at") and _open_flag(q, id) == i):
				return os[i].at
		if def(id).has("mark") and not ready(q, id):
			return def(id).mark
	return null

# a state read from a save (or anything else): unknown quests dropped, progress made to fit, nothing negative or past its goal
static func sanitize(d) -> Dictionary:
	var q := blank()
	if not (d is Dictionary):
		return q
	for key in ["contracts", "world"]:                          # the generated contracts' recipes first, so their ids are known to the active list below
		var m = d.get(key, {})
		if m is Dictionary:
			for id in m:
				if m[id] is Dictionary and str(m[id].get("id", "")) == str(id):
					var rec := _whole(m[id])
					if not Contracts.build(rec).is_empty():
						q[key][str(id)] = rec
					if str(id).substr(2).is_valid_int():
						q.serial = maxi(int(q.serial), int(str(id).substr(2)) + 1)
	q.serial = maxi(int(q.serial), maxi(int(d.get("serial", 0)), 0))
	q.refresh_t = maxf(float(d.get("refresh_t", 0.0)), 0.0)
	register(q)
	var a = d.get("active", {})
	if a is Dictionary:
		for id in a:
			if not has(str(id)) or not (a[id] is Dictionary):
				continue
			var os := objectives(str(id))
			var p: Array = []
			var raw = a[id].get("progress", [])
			for i in os.size():
				var v := int(raw[i]) if raw is Array and i < raw.size() else 0
				p.append(clampi(v, 0, (1 << (os[i].spots as Array).size()) - 1 if str(os[i].type) == "clue" else goal(os[i])))
			q.active[str(id)] = {"progress": p, "track": bool(a[id].get("track", true))}
	var ch = d.get("choices", {})
	if ch is Dictionary:
		for k in ch:
			if ch[k] is String and has(str(k).get_slice(".", 0)):
				q.choices[str(k)] = str(ch[k])
	var dn = d.get("done", {})
	if dn is Dictionary:
		for id in dn:
			if has(str(id)) and int(dn[id]) > 0:
				q.done[str(id)] = int(dn[id])
	return q

# ---------- taking and dropping ----------

# takes the quest; returns "" or why not. A collect objective starts at what the bag holds.
static func accept(pl, id: String) -> String:
	var why := can_accept(pl.quests, id, str(pl.guild.get("rank", "")), int(pl.guild.get("points", 0)), player_ctx(pl))
	if why != "":
		return why
	var p: Array = []
	for o in objectives(id):
		p.append(1 if o.has("have") and pl.guild.has(o.have) else 0)
	# a new quest is tracked unless the tracker is already full
	pl.quests.active[id] = {"progress": p, "track": track_count(pl.quests) < TRACK_MAX}
	_changed(pl)
	pl.system("Quest accepted: %s" % title(id))
	_hand(pl, def(id).get("give", []))
	check_bag(pl, true)
	advance(pl)
	return ""

# a save that finished a tutorial quest before the next one existed, and is not classed, gets the next one now (the guild step
# only when not registered yet; a step it already meets is done as it opens)
static func grant_guild_step(pl) -> void:
	if str(pl.stats.cls) != "wanderer":
		return
	if not pl.guild.has("rank") and times_done(pl.quests, "tut_status") > 0:
		accept(pl, "tut_guild")
	for pair in [["tut_guild", "tut_shop"], ["tut_shop", "tut_job"]]:
		if times_done(pl.quests, pair[0]) > 0 and not is_active(pl.quests, pair[1]) and times_done(pl.quests, pair[1]) == 0:
			accept(pl, pair[1])

static func abandon(pl, id: String) -> bool:
	if not is_active(pl.quests, id) or is_tutorial(id):
		return false
	(pl.quests.active as Dictionary).erase(id)
	live.erase(id)
	_take_back(pl, id)
	var ch: Dictionary = pl.quests.get("choices", {})             # taken again, it starts clean
	for k in ch.keys():
		if str(k).get_slice(".", 0) == id:
			ch.erase(k)
	Relations.sync(pl)                                            # someone who only belongs to the quest (Mira) goes with it
	_changed(pl)
	pl.system("Quest abandoned: %s" % title(id))
	return true

# the contract is lost (the escort's client fell): off the active list, no reward and no points; a generated contract goes at the next refresh like an abandoned one
static func fail(pl, id: String, why := "") -> bool:
	if not is_active(pl.quests, id):
		return false
	(pl.quests.active as Dictionary).erase(id)
	live.erase(id)
	if is_side(id):                                             # a fixed quest: taken back to the start, the giver offers it again
		_take_back(pl, id)
		var ch: Dictionary = pl.quests.get("choices", {})
		for k in ch.keys():
			if str(k).get_slice(".", 0) == id:
				ch.erase(k)
		_changed(pl)
		pl.system("Quest failed: %s. %s can offer it again." % [title(id), str(def(id).get("giver", "The giver"))])
		return true
	_changed(pl)
	pl.system("Contract failed: %s%s" % [title(id), (" (%s)" % why) if why != "" else ""])
	return true

# hands over quest items: a full bag sends them to the Item Box
static func _hand(pl, items: Array) -> void:
	for item in items:
		if pl.inv.add(str(item), 1) > 0:
			pl.inv.box_add(str(item), 1)
		pl.system("Received: %s" % Items.item_name(str(item)))

# the quest's "give" and "gives" items leave the bag and the Item Box; "keeps" items stay after a finished quest (`done`), not after a dropped one
static func _take_back(pl, id: String, done := false) -> void:
	var items: Array = (def(id).get("give", []) as Array).duplicate()
	for o in objectives(id):
		items.append_array(o.get("gives", []))
		if not done:
			items.append_array(o.get("keeps", []))
	for item in items:
		var n: int = pl.inv.count_all(str(item))
		if n > 0:
			pl.inv.consume(str(item), n)

# the current step of an active side quest is waiting on this person (a talk or a delivery)
static func waiting(q: Dictionary, npc: String) -> bool:
	for id in (q.active as Dictionary).keys():
		if not is_side(str(id)):
			continue
		var i := current(q, str(id))
		if i >= 0:
			var o: Dictionary = objectives(str(id))[i]
			if str(o.type) in ["talk", "deliver"] and str(o.npc) == npc:
				return true
	return false

static func track_count(q: Dictionary) -> int:
	var n := 0
	for id in q.active:
		if bool(q.active[id].track):
			n += 1
	return n

# turning tracking on is refused (with a message) when TRACK_MAX quests are tracked already
static func set_track(pl, id: String, on: bool) -> void:
	if is_active(pl.quests, id) and bool(pl.quests.active[id].track) != on:
		if on and track_count(pl.quests) >= TRACK_MAX:
			pl.system("You can track up to %d quests" % TRACK_MAX)
			return
		pl.quests.active[id].track = on
		_changed(pl)

static func _changed(pl) -> void:
	pl.quest_rev += 1

# ---------- progress ----------

# sets objective i of a quest to v (clamped to 0..goal) and says so; true when it changed
static func _put(pl, id: String, i: int, v: int, say := true) -> bool:
	var o: Dictionary = objectives(id)[i]
	v = clampi(v, 0, goal(o))
	var e: Dictionary = pl.quests.active[id]
	if int(e.progress[i]) == v:
		return false
	var was := ready(pl.quests, id)
	e.progress[i] = v
	_changed(pl)
	if say:
		if ready(pl.quests, id) and not was:
			pl.system("Quest ready: %s" % title(id))
		elif v > 0 and (str(o.type) == "kill" or str(o.type) == "collect"):
			pl.system("Quest updated: %s (%d/%d)" % [title(id), v, goal(o)])
		elif v > 0:
			pl.system("Quest updated: %s" % title(id))
	if v >= goal(o):
		_hand(pl, (o.get("gives", []) as Array) + (o.get("keeps", []) as Array))
	if bool(def(id).get("self_done", false)) and ready(pl.quests, id):
		complete(pl, id)
	return true

# an objective that is done by an event outside the engine (the escort arrived): 1 of 1
static func mark_done(pl, id: String, i: int) -> bool:
	return is_active(pl.quests, id) and _put(pl, id, i, 1)

# the first unfinished flag step of an active quest is done when `key` is its own; the quest completes with its last step
static func flag(pl, key: String) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		var i := _open_flag(pl.quests, str(id))
		if i >= 0 and str(objectives(str(id))[i].key) == key:
			var last := i == objectives(str(id)).size() - 1
			_put(pl, str(id), i, 1, not last)
			if ready(pl.quests, str(id)) and is_tutorial(str(id)):
				complete(pl, str(id))
	advance(pl)

# the open tutorial step that asks for something the player already has is done (in turn: flag() calls back here)
static func advance(pl) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		if not is_tutorial(str(id)):
			continue
		var i := _open_flag(pl.quests, str(id))
		if i >= 0 and objectives(str(id))[i].has("need") and _met(pl, str(objectives(str(id))[i].need)):
			flag(pl, str(objectives(str(id))[i].key))

# the weapon kind of a piece the tutorial counts: the blade you woke up with is not a purchase
static func _bought_kind(id: String, kinds: PackedStringArray) -> bool:
	return id != "" and not bool(Gear.info(id).get("wanderer", false)) and kinds.has(Gear.wkind(id))

# "a|b" means any of the alternatives
static func _met(pl, need: String) -> bool:
	var what := need.get_slice(":", 1)
	match need.get_slice(":", 0):
		"active":
			return is_active(pl.quests, what)
		"wields":
			return _bought_kind(str(pl.eq.get_id("main")), what.split("|"))
		"owns":
			var kinds := what.split("|")
			if not kinds.has("dagger"):                        # an item id (a potion)
				return pl.inv.count_all(what) > 0
			if _bought_kind(str(pl.eq.get_id("main")), kinds) or _bought_kind(str(pl.eq.get_id("off")), kinds):
				return true
			for s in pl.inv.slots:
				if s != null and _bought_kind(str(s.id), kinds):
					return true
			return pl.inv.box_ids().any(func(x): return _bought_kind(str(x), kinds))
	return false

# true while the tutorial's "take the herbs job" step is open: nothing else on the board can be taken
static func forced_job(q: Dictionary) -> bool:
	return is_active(q, "tut_job") and tutorial_step(q) == "take_herbs"

# a healing potion was drunk: the last tutorial step (done early, during the ambush, it counts when the step opens)
static func drank(pl, item: String) -> void:
	if item != "potion_hp" or not is_active(pl.quests, "tut_job"):
		return
	var step := tutorial_step(pl.quests)
	if step == "potion":
		flag(pl, "potion")
	elif step == "ambush" and bool(live.get("tut_job", {}).get("ambush", false)):
		_put(pl, "tut_job", objectives("tut_job").size() - 1, 1, false)

static func _open_flag(q: Dictionary, id: String) -> int:
	var os := objectives(id)
	for i in os.size():
		if str(os[i].type) == "flag" and progress(q, id, i) < 1:
			return i
	return -1

# the key of the tutorial's current step, "" when there is none (the HUD's banner; read from the saved state, so a load shows the right one)
static func tutorial_step(q: Dictionary) -> String:
	for id in q.active:
		if is_tutorial(str(id)):
			var i := _open_flag(q, str(id))
			if i >= 0:
				return str(objectives(str(id))[i].key)
	return ""

# reads clue spot k of objective i once (sets its bit); true when it was new. Says so in the feed.
# a spar won (spar.gd): the current spar step of a quest of that person is done
static func spar_won(pl, npc: String) -> void:
	for id in pl.quests.active.keys():
		var i := current(pl.quests, str(id))
		if i >= 0 and str(objectives(str(id))[i].type) == "spar" and str(objectives(str(id))[i].npc) == npc:
			_put(pl, str(id), i, 1)

static func read_clue(pl, id: String, i: int, k: int) -> bool:
	if not is_active(pl.quests, id) or i >= objectives(id).size():
		return false
	var o: Dictionary = objectives(id)[i]
	if str(o.type) != "clue" or k < 0 or k >= (o.spots as Array).size() or not _open(pl.quests, id, i):
		return false
	var e: Dictionary = pl.quests.active[id]
	var m := int(e.progress[i])
	if m & (1 << k) != 0:
		return false
	var was := ready(pl.quests, id)
	e.progress[i] = m | (1 << k)
	_changed(pl)
	if ready(pl.quests, id) and not was:
		pl.system("Quest ready: %s" % title(id))
	else:
		pl.system("Quest updated: %s (%d/%d)" % [title(id), progress(pl.quests, id, i), goal(o)])
	if progress(pl.quests, id, i) >= goal(o):
		_hand(pl, (o.get("gives", []) as Array) + (o.get("keeps", []) as Array))
	return true

static func on_kill(pl, kind: String) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "kill" and str(os[i].kind) == kind and _open(pl.quests, str(id), i):
				_put(pl, str(id), i, progress(pl.quests, str(id), i) + 1)

# Talking to someone: "talk" objectives for him are done; a "deliver" objective takes the items from the bag when it can. Returns what he
# should say about a delivery ("" when there is none): thanks when it was made, what is missing when not (nothing is taken then).
static func on_talk(pl, key: String) -> String:
	key = key.to_lower()
	var line := ""
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].npc if os[i].has("npc") else "").to_lower() != key or not _open(pl.quests, str(id), i):
				continue
			if str(os[i].type) == "talk":
				_put(pl, str(id), i, 1)
			elif str(os[i].type) == "deliver" and progress(pl.quests, str(id), i) < 1:
				var it := str(os[i].item)
				var n := maxi(int(os[i].get("n", 1)), 1)
				var keyed := Items.kind(it) == "key"                # a key item may be in the Item Box
				if (pl.inv.count_all(it) if keyed else pl.inv.count(it)) >= n:
					if keyed:
						pl.inv.consume(it, n)
					else:
						pl.inv.remove(it, n)
					pl.system("Delivered: %s" % _plural(Items.item_name(it), n))
					_put(pl, str(id), i, 1)
					line = str(os[i].get("thanks", "Thank you."))
				elif line == "":
					line = "I need %s for the job. Bring it to me." % _plural(Items.item_name(it), n)
	return line

# collect objectives show what the bag holds (the pickup can say so at once; a periodic check catches every other way in and out)
static func check_bag(pl, say := true) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "collect":
				_put(pl, str(id), i, pl.inv.count(str(os[i].item)), say)

static func on_item(pl, _id: String, _n: int) -> void:
	check_bag(pl, true)

# a few times a second: the places reached, and the bag again
static func tick(pl) -> void:
	if (pl.quests.active as Dictionary).is_empty():
		return
	check_bag(pl, true)
	advance(pl)
	if pl.outside_spot != null or pl.dead_t >= 0.0:           # indoors or dead: no place is reached
		return
	var at := Vector2(pl.global_position.x, pl.global_position.z)
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "reach" and _open(pl.quests, str(id), i) and progress(pl.quests, str(id), i) < 1 and at.distance_to(os[i].at) <= float(os[i].r):
				_put(pl, str(id), i, 1)

# ---------- finishing ----------

# pays a finished quest: gold, XP, guild points and items (and takes the "turn_in" items). Nothing happens, and it says why, if the quest is not
# finished or the bag cannot hold the rewards. Returns {"ok", "msg"}.
static func complete(pl, id: String) -> Dictionary:
	if not is_active(pl.quests, id):
		return {"ok": false, "msg": "You do not have that quest."}
	check_bag(pl, false)
	if not ready(pl.quests, id):
		return {"ok": false, "msg": "That quest is not finished."}
	var out := outcome(pl.quests, id)
	var rw: Dictionary = reward_of(pl.quests, id)
	var sim := Inventory.new()                                 # does it all fit? try it on a copy of the bag first
	sim.from_dict(pl.inv.to_dict())
	for o in objectives(id):
		if str(o.type) == "collect" and bool(o.get("turn_in", false)):
			sim.remove(str(o.item), goal(o))
	for e in rw.get("items", []):
		if sim.add(str(e[0]), int(e[1])) > 0:
			return {"ok": false, "msg": "Your bag is too full for the reward."}
	for o in objectives(id):
		if str(o.type) == "collect" and bool(o.get("turn_in", false)):
			pl.inv.remove(str(o.item), goal(o))
	(pl.quests.active as Dictionary).erase(id)
	live.erase(id)
	_take_back(pl, id, true)
	for r in out.get("rel", def(id).get("rel", [])):
		Relations.meet(pl, str(r[0]), str(Relations.first_met(str(r[0]))), int(r[1]))
		Relations.set_aff(pl, str(r[0]), int(r[1]), str(r[2]))
	pl.quests.done[id] = times_done(pl.quests, id) + 1
	Relations.sync(pl)
	var g := int(rw.get("gold", 0))
	if g > 0:
		pl.money += g
	var pts := int(rw.get("points", 0))
	if pts > 0 and rank_n(str(def(id).get("rank", "F"))) < rank_n(str(pl.guild.get("rank", ""))):
		pts = maxi(pts / 2, 1)                                  # a job below your rank pays half the points (DESIGN: lower-rank quests give fewer points)
	if pts > 0:
		pl.guild["points"] = int(pl.guild.get("points", 0)) + pts
	for e in rw.get("items", []):
		pl.inv.add(str(e[0]), int(e[1]))
	var up := str(rw.get("rank_up", ""))                       # an exam: the guild rank rises (never falls)
	if up != "" and rank_n(up) > rank_n(str(pl.guild.get("rank", ""))):
		pl.guild["rank"] = up
		pl.system("Rank up: %s" % up)
	var perk := str(out.get("perk", ""))
	if ClassQ.PERKS.has(perk) and not pl.perks.has(perk):
		pl.perks.append(perk)
		pl.system("Perk gained: %s. %s" % [ClassQ.PERKS[perk].name, ClassQ.PERKS[perk].text])
	var honour := str(out.get("title", ""))
	if honour != "":
		var t = pl.guild.get("titles", [])
		if not (t is Array):
			t = []
		if not (t as Array).has(honour):
			(t as Array).append(honour)
			pl.system("Title earned: %s" % honour)
		pl.guild["titles"] = t
	_changed(pl)
	pl.system("Quest complete: %s  (%s)" % [title(id), reward_text(id, pts, pl.quests)])
	if int(rw.get("xp", 0)) > 0:
		pl.add_xp(int(rw.xp))
	if bool(def(id).get("end", false)):
		pl.tut_end = true                                      # the HUD shows the closing message
	var next := str(def(id).get("next", ""))                   # a story quest may hand over to the next one
	if next != "":
		accept(pl, next)
	return {"ok": true, "msg": reward_text(id, pts), "line": str(out.get("line", def(id).get("line", "")))}

# ---------- the live board (M4.5a) ----------

# the registry again from the recipes in the state; a recipe that no longer builds is dropped
static func register(q: Dictionary) -> void:
	GEN.clear()
	for key in ["contracts", "world"]:
		var m: Dictionary = q[key]
		for id in m.keys():
			var d := Contracts.build(m[id])
			if d.is_empty():
				m.erase(id)
			else:
				GEN[str(id)] = d

# a state made by hand (a test) may lack the generated-contract keys
static func _keys(q: Dictionary) -> void:
	for k in ["contracts", "world"]:
		if not q.has(k):
			q[k] = {}
	if not q.has("serial"):
		q["serial"] = 0
	if not q.has("refresh_t"):
		q["refresh_t"] = 0.0

# a recipe read from a JSON save: whole numbers back to ints (JSON has only floats)
static func _whole(rec: Dictionary) -> Dictionary:
	var o := {}
	for k in rec:
		var v = rec[k]
		o[str(k)] = int(v) if v is float and is_equal_approx(v, roundf(v)) else v
	return o

# a new set of takeable contracts and world entries (rank-based: contracts.gd). Contracts you hold stay; the rest of the old ones, finished or not, go,
# and so do their entries in `done`. `seed_v` < 0: random. Does nothing for an unregistered player.
static func refresh(pl, seed_v := -1) -> void:
	var rank := str(pl.guild.get("rank", ""))
	if rank == "":
		return
	var q: Dictionary = pl.quests
	_keys(q)
	for id in q.contracts.keys():
		if not is_active(q, id):
			q.contracts.erase(id)
			q.done.erase(id)
	q.world.clear()
	var busy: Array = []
	for id in q.active:
		if q.contracts.has(id):
			busy.append(Contracts.key_of(q.contracts[id]))
	var ctx := {"serial": int(q.serial), "cave_open": is_active(q, "cave_rats") or times_done(q, "cave_rats") > 0, "busy": busy}
	var defs := Contracts.generate(seed_v if seed_v >= 0 else randi(), rank, ctx)
	for d in defs:
		(q.world if bool(d.get("world", false)) else q.contracts)[str(d.recipe.id)] = d.recipe
	q.serial = int(q.serial) + defs.size()
	q.refresh_t = 0.0
	register(q)
	_changed(pl)
	pl.system("The guild board has new contracts.")

# the first look at the board of a player who has none (a new card, an old save)
static func ensure_board(pl) -> void:
	_keys(pl.quests)
	if str(pl.guild.get("rank", "")) != "" and (pl.quests.contracts as Dictionary).is_empty() and (pl.quests.world as Dictionary).is_empty():
		refresh(pl)

# `dt` seconds of play: a day (20 minutes) after the last refresh the board changes again
static func clock(pl, dt: float) -> void:
	if str(pl.guild.get("rank", "")) == "":
		return
	_keys(pl.quests)
	pl.quests.refresh_t = float(pl.quests.refresh_t) + dt
	if float(pl.quests.refresh_t) >= Contracts.DAY_SECS:
		refresh(pl)
