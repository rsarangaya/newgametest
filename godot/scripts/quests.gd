extends RefCounted
# The quest engine: the quest data and the rules, with no UI (the tracker is in hud.gd, the log window is questview.gd). Like church.gd
# and shops.gd it is static: the state lives on the player as `player.quests`:
#   {"active": {id: {"progress": [n per objective], "track": bool}}, "done": {id: times completed}}
# Objectives: {"type": "kill", "kind": monster kind, "n"} | {"type": "collect", "item": id, "n", "turn_in"?} | {"type": "talk", "npc": key} |
# {"type": "reach", "at": Vector2(x, z), "r": metres} | {"type": "deliver", "item": id, "n", "npc": key, "thanks"?}: talking to that person with n of the item
# in the bag takes them and marks it done (like "talk"). Kills, talks and reaching a place count once done and stay done; a collect objective
# always shows what is in the bag now (it can go down again) and takes the items only at the end when it says "turn_in".
# Progress is always within 0..n of its objective. Messages go through player.system (the HUD's feed).

const Items := preload("res://scripts/items.gd")
const Inventory := preload("res://scripts/inventory.gd")
const RANKS := ["F", "E", "D", "C", "B", "A", "S"]
const RANK_POINTS := {"E": 100, "D": 400, "C": 1200, "B": 3000, "A": 7000}   # guild points that qualify for each rank (DESIGN "Adventurer ranks"); S has none
const TRACK_MAX := 3                  # quests the HUD tracker shows at once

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
		"trial": true, "min_rank": "D", "min_class_level": 20, "tier": 1,
		"desc": "Before the guild lets you walk a higher path, it wants proof. A yeti has taken the southern meadow: defeat it alone, and come back.",
		"objectives": [{"type": "kill", "kind": "yeti", "n": 1}],
		"reward": {"gold": 300, "xp": 400, "points": 30, "items": []}},
}

# ---------- the data ----------

static func has(id: String) -> bool:
	return DEFS.has(id)

static func def(id: String) -> Dictionary:
	return DEFS.get(id, {})

static func title(id: String) -> String:
	return str(def(id).get("title", id))

static func objectives(id: String) -> Array:
	return def(id).get("objectives", [])

# how much of an objective makes it done
static func goal(o: Dictionary) -> int:
	return maxi(int(o.get("n", 1)), 1) if str(o.type) in ["kill", "collect"] else 1

static func obj_text(o: Dictionary) -> String:
	match str(o.type):
		"kill":
			return "Defeat %s" % _plural(str(o.kind).capitalize(), goal(o))
		"collect":
			return "Collect %s" % _plural(Items.item_name(str(o.item)), goal(o))
		"talk":
			return "Talk to the %s" % str(o.npc)
		"deliver":
			return "Bring %s to the %s" % [_plural(Items.item_name(str(o.item)), int(o.get("n", 1))), str(o.npc)]
		"reach":
			return "Go to %s" % str(o.get("label", "the marked place"))
	return "?"

static func _plural(s: String, n: int) -> String:
	return s if n == 1 else "%d %ss" % [n, s]

static func reward_text(id: String) -> String:
	var r: Dictionary = def(id).get("reward", {})
	var parts: Array = []
	if int(r.get("gold", 0)) > 0:
		parts.append("%d G" % int(r.gold))
	if int(r.get("xp", 0)) > 0:
		parts.append("%d XP" % int(r.xp))
	if int(r.get("points", 0)) > 0:
		parts.append("%d guild points" % int(r.points))
	for e in r.get("items", []):
		parts.append("%s x%d" % [Items.item_name(str(e[0])), int(e[1])])
	return ", ".join(parts)

# ---------- the state ----------

static func blank() -> Dictionary:
	return {"active": {}, "done": {}}

static func is_active(q: Dictionary, id: String) -> bool:
	return (q.active as Dictionary).has(id)

static func times_done(q: Dictionary, id: String) -> int:
	return int((q.done as Dictionary).get(id, 0))

static func progress(q: Dictionary, id: String, i: int) -> int:
	if not is_active(q, id):
		return 0
	var p: Array = q.active[id].progress
	return int(p[i]) if i < p.size() else 0

# every objective is met
static func ready(q: Dictionary, id: String) -> bool:
	if not is_active(q, id):
		return false
	var os := objectives(id)
	for i in os.size():
		if progress(q, id, i) < goal(os[i]):
			return false
	return true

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
static func player_ctx(pl) -> Dictionary:
	return {"class_level": pl.stats.class_level(), "tier": int(pl.stats.info().get("tier", 0))}

# what the guild board offers a player of this rank: quests of his rank and one above, whose prerequisite is done, that are not taken
# (and, unless repeatable, not finished). Empty when not registered ("").
static func board(q: Dictionary, rank: String, points = null, ctx = null) -> Array:
	var out: Array = []
	if rank == "":
		return out
	for id in DEFS:
		if can_accept(q, str(id), rank, points, ctx) == "" and rank_n(str(DEFS[id].get("rank", "F"))) <= rank_n(rank) + 1:
			out.append(str(id))
	return out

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
		var os := objectives(id)
		for i in os.size():
			if str(os[i].type) == "reach" and progress(q, id, i) < 1:
				return os[i].at
		if def(id).has("mark") and not ready(q, id):
			return def(id).mark
	return null

# a state read from a save (or anything else): unknown quests dropped, progress made to fit, nothing negative or past its goal
static func sanitize(d) -> Dictionary:
	var q := blank()
	if not (d is Dictionary):
		return q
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
				p.append(clampi(v, 0, goal(os[i])))
			q.active[str(id)] = {"progress": p, "track": bool(a[id].get("track", true))}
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
		p.append(0)
	# a new quest is tracked unless the tracker is already full
	pl.quests.active[id] = {"progress": p, "track": track_count(pl.quests) < TRACK_MAX}
	_changed(pl)
	pl.system("Quest accepted: %s" % title(id))
	check_bag(pl, true)
	return ""

static func abandon(pl, id: String) -> bool:
	if not is_active(pl.quests, id):
		return false
	(pl.quests.active as Dictionary).erase(id)
	_changed(pl)
	pl.system("Quest abandoned: %s" % title(id))
	return true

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
	return true

static func on_kill(pl, kind: String) -> void:
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "kill" and str(os[i].kind) == kind:
				_put(pl, str(id), i, progress(pl.quests, str(id), i) + 1)

# Talking to someone: "talk" objectives for him are done; a "deliver" objective takes the items from the bag when it can. Returns what he
# should say about a delivery ("" when there is none): thanks when it was made, what is missing when not (nothing is taken then).
static func on_talk(pl, key: String) -> String:
	key = key.to_lower()
	var line := ""
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].npc if os[i].has("npc") else "").to_lower() != key:
				continue
			if str(os[i].type) == "talk":
				_put(pl, str(id), i, 1)
			elif str(os[i].type) == "deliver" and progress(pl.quests, str(id), i) < 1:
				var it := str(os[i].item)
				var n := maxi(int(os[i].get("n", 1)), 1)
				if pl.inv.count(it) >= n:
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
	if pl.outside_spot != null or pl.dead_t >= 0.0:           # indoors or dead: no place is reached
		return
	var at := Vector2(pl.global_position.x, pl.global_position.z)
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "reach" and progress(pl.quests, str(id), i) < 1 and at.distance_to(os[i].at) <= float(os[i].r):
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
	var rw: Dictionary = def(id).get("reward", {})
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
	pl.quests.done[id] = times_done(pl.quests, id) + 1
	var g := int(rw.get("gold", 0))
	if g > 0:
		pl.money += g
	var pts := int(rw.get("points", 0))
	if pts > 0:
		pl.guild["points"] = int(pl.guild.get("points", 0)) + pts
	for e in rw.get("items", []):
		pl.inv.add(str(e[0]), int(e[1]))
	var up := str(rw.get("rank_up", ""))                       # an exam: the guild rank rises (never falls)
	if up != "" and rank_n(up) > rank_n(str(pl.guild.get("rank", ""))):
		pl.guild["rank"] = up
		pl.system("Rank up: %s" % up)
	_changed(pl)
	pl.system("Quest complete: %s  (%s)" % [title(id), reward_text(id)])
	if int(rw.get("xp", 0)) > 0:
		pl.add_xp(int(rw.xp))
	return {"ok": true, "msg": reward_text(id)}
