extends RefCounted
# The quest engine: the quest data and the rules, with no UI (the tracker is in hud.gd, the log window is questview.gd). Like church.gd
# and shops.gd it is static: the state lives on the player as `player.quests`:
#   {"active": {id: {"progress": [n per objective], "track": bool}}, "done": {id: times completed}}
# Objectives: {"type": "kill", "kind": monster kind, "n"} | {"type": "collect", "item": id, "n", "turn_in"?} | {"type": "talk", "npc": key} |
# {"type": "reach", "at": Vector2(x, z), "r": metres}. Kills, talks and reaching a place count once done and stay done; a collect objective
# always shows what is in the bag now (it can go down again) and takes the items only at the end when it says "turn_in".
# Progress is always within 0..n of its objective. Messages go through player.system (the HUD's feed).

const Items := preload("res://scripts/items.gd")
const Inventory := preload("res://scripts/inventory.gd")
const RANKS := ["F", "E", "D", "C", "B", "A", "S"]
const TRACK_MAX := 3                  # quests the HUD tracker shows at once

# test quests for the engine; the real content comes with the guild board
const DEFS := {
	"slime_farm": {"title": "Slimes in the Fields", "giver": "Guild receptionist", "rank": "F", "repeatable": false,
		"desc": "Slimes are creeping over the farm fields. Clear five of them.",
		"objectives": [{"type": "kill", "kind": "slime", "n": 5}],
		"reward": {"gold": 60, "xp": 80, "points": 10, "items": [["potion_hp", 2]]}},
	"herbs": {"title": "Healing Herbs", "giver": "Guild receptionist", "rank": "F", "repeatable": true,
		"desc": "The apothecary needs healing herbs from the meadow's edge. Bring five.",
		"objectives": [{"type": "collect", "item": "healing_herb", "n": 5, "turn_in": true}],
		"reward": {"gold": 40, "xp": 40, "points": 5, "items": []}},
	"first_steps": {"title": "First Steps", "giver": "A voice in the meadow", "rank": "F", "repeatable": false,
		"desc": "Walk to the signpost by Aldwick's south gate.",
		"objectives": [{"type": "reach", "at": Vector2(4.6, 63.5), "r": 5.0, "label": "the signpost at Aldwick's gate"}],
		"reward": {"gold": 10, "xp": 20, "points": 1, "items": []}},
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

# "" when the quest can be taken now, else why not
static func can_accept(q: Dictionary, id: String) -> String:
	if not has(id):
		return "No such quest."
	if is_active(q, id):
		return "You already have that quest."
	if times_done(q, id) > 0 and not bool(def(id).get("repeatable", false)):
		return "You have done that one."
	var pre := str(def(id).get("prereq", ""))
	if pre != "" and times_done(q, pre) <= 0:
		return "You are not ready for that one yet."
	return ""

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
	var why := can_accept(pl.quests, id)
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

static func on_talk(pl, key: String) -> void:
	key = key.to_lower()
	for id in (pl.quests.active as Dictionary).keys():
		var os := objectives(str(id))
		for i in os.size():
			if str(os[i].type) == "talk" and str(os[i].npc).to_lower() == key:
				_put(pl, str(id), i, 1)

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
	_changed(pl)
	pl.system("Quest complete: %s  (%s)" % [title(id), reward_text(id)])
	if int(rw.get("xp", 0)) > 0:
		pl.add_xp(int(rw.xp))
	return {"ok": true, "msg": reward_text(id)}
