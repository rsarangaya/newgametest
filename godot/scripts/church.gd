extends RefCounted
# The church as data and rules (PLANS.md "Economy", "Changing class"): what the priest says, what each service costs, and what it does. The
# window is churchview.gd; the talking and the room are interior.gd. Two services:
#   Healing: HP and MP back to full (and stamina), bad effects cleared, a fainted Tamer partner on its feet at full HP. Free up to FREE_UNTIL,
#     then HEAL_PER_LEVEL gold a level rounded to HEAL_ROUND. Already whole: it says so and takes nothing.
#   Return your blessings (a respec): every stat point the player spent comes back to spend again in the Status window (stats.gd `spent`);
#     growth from levels and the appraisal bonus stay. RESPEC_PER_LEVEL gold a level, the first one free (player.respecs counts them).
# Every function takes the player and does the whole job (money, stats, partner, sound), so a test needs no window.
# Bad effects: the player has none yet (no poison, burn or chill on the player exists); a partner can burn, be chilled or be blinded.

const Tamer := preload("res://scripts/tamer.gd")
const Stats := preload("res://scripts/stats.gd")
const Quests := preload("res://scripts/quests.gd")

const FREE_UNTIL := 5                 # healing costs nothing up to this character level
const HEAL_PER_LEVEL := 2             # gold a level after that...
const HEAL_ROUND := 5                 # ...rounded to this many gold (at least this much)
const RESPEC_PER_LEVEL := 50          # gold a level for a respec; the first is free

const CHURCH := {
	"title": "Church of the Dawn", "keeper": "the priest",
	"lines": ["Peace be with you, traveller. The dawn finds all who walk in its light.",
		"Wounds I can mend. And if you have chosen your strengths badly, I can return your blessings.",
		"The first renewal is free, and healing costs nothing until the fifth level. After that, a small offering."],
	"replies": {
		"heal": ["Rise, and walk in the light.", "The dawn mends what the road has broken.", "Go gently. You are whole again."],
		"heal_full": ["You are whole already, child. Keep your offering.", "Not a scratch on you. The dawn has nothing to mend."],
		"heal_poor": ["The offering is small, but it must be made.", "Come back with a few coins, and the dawn will follow you."],
		"respec": ["Your blessings are returned. Spend them well.", "The slate is clean. The road ahead is yours."],
		"respec_poor": ["A renewal asks an offering, and your purse is light.", "Gather the offering and return."],
		"respec_none": ["There is nothing to return: you have not spent a single point."],
	},
	"bless": ["The dawn keep you.", "Walk in the light.", "May the road be kind."],
}

# ---------- prices ----------

# the offering for healing at this character level
static func heal_cost(level: int) -> int:
	if level <= FREE_UNTIL:
		return 0
	return maxi(HEAL_ROUND, int(round(float(HEAL_PER_LEVEL * level) / float(HEAL_ROUND))) * HEAL_ROUND)

# the offering for a respec: `used` is how many the player has had (the first is free)
static func respec_cost(level: int, used: int) -> int:
	return 0 if used <= 0 else RESPEC_PER_LEVEL * level

# ---------- the church's thanks (M4.7b) ----------

const THANKS := 0.8                   # what a friend of the church pays: the Weeping Well was laid to rest by the church

static func discount(p) -> float:
	var q: Dictionary = p.quests
	return THANKS if Quests.times_done(q, "well") > 0 and Quests.choice(q, "well.fate") == "church" else 1.0

static func heal_price(p) -> int:
	return roundi(heal_cost(p.stats.level) * discount(p))

static func respec_price(p) -> int:
	return roundi(respec_cost(p.stats.level, int(p.respecs)) * discount(p))

# ---------- healing ----------

# the partner as the church sees it, {} when there is none to heal (no partner, or the class is outside the Tamer line, as the HUD shows it)
static func partner_info(p) -> Dictionary:
	var v: Dictionary = p.partner_view()
	if v.is_empty():
		return {}
	var node = p.partner
	var ailing := Tamer.valid(node) and (float(node.burn_t) > 0.0 or float(node.slow_t) > 0.0 or float(node.blind_t) > 0.0)
	return {"kind": str(v.kind), "name": Tamer.name_of(str(v.kind)), "level": int(v.level), "hp": float(v.hp), "max": float(v.max), "fainted": bool(v.fainted), "ailing": ailing}

# the bad effects on the player and the partner, as words ("Burn (partner)")
static func ailments(p) -> Array:
	var out: Array = []
	var node = p.partner
	if not partner_info(p).is_empty() and Tamer.valid(node):
		if float(node.burn_t) > 0.0:
			out.append("Burn (%s)" % Tamer.name_of(str(node.kind)))
		if float(node.slow_t) > 0.0:
			out.append("Chill (%s)" % Tamer.name_of(str(node.kind)))
		if float(node.blind_t) > 0.0:
			out.append("Blind (%s)" % Tamer.name_of(str(node.kind)))
	return out

# what healing would do now: {"hp", "mp" (how much is missing), "ailments", "partner" ({} or partner_info), "needed": any of it}
static func heal_needs(p) -> Dictionary:
	var st = p.stats
	var hp_miss := maxf(st.max_hp() - st.hp, 0.0)
	var mp_miss := maxf(st.max_mp() - st.mp, 0.0)
	var pi := partner_info(p)
	var partner_needs := not pi.is_empty() and (bool(pi.fainted) or float(pi.hp) < float(pi.max) - 0.5 or bool(pi.ailing))
	var ail := ailments(p)
	return {"hp": hp_miss, "mp": mp_miss, "ailments": ail, "partner": pi,
		"needed": hp_miss > 0.5 or mp_miss > 0.5 or not ail.is_empty() or partner_needs}

# the blessing: {"ok", "msg", "cost", "kind" (the keeper's reply: heal, heal_full, heal_poor)}. Nothing changes unless "ok".
static func heal(p) -> Dictionary:
	var st = p.stats
	var n := heal_needs(p)
	if not n.needed:
		p._snd("ui_back", -6.0)
		return {"ok": false, "msg": "You are whole already: nothing to mend, nothing to pay.", "cost": 0, "kind": "heal_full"}
	var cost := heal_price(p)
	if int(p.money) < cost:
		p._snd("refused", -4.0)
		return {"ok": false, "msg": "The offering is %d G. You need %d more." % [cost, cost - int(p.money)], "cost": cost, "kind": "heal_poor"}
	p.money -= cost
	st.full()
	var pi: Dictionary = n.partner
	if not pi.is_empty():
		var node = p.partner
		if Tamer.valid(node):
			if node.fainted:
				node.get_up(1.0)
			node.stats.hp = node.stats.max_hp()
			node.burn_t = 0.0
			node.slow_t = 0.0
			node.blind_t = 0.0
		elif Tamer.data_ok(p.partner_data):
			var d: Dictionary = p.partner_data                     # resting data (the node is not in the world)
			d["hp"] = Tamer.max_hp_of(str(d.kind), int(d.level))
			d["faint"] = -1.0
	p._snd("chime", -3.0)
	var text := "Healed: HP and MP full" + (" and %s on its feet" % pi.name if not pi.is_empty() and (bool(pi.fainted) or float(pi.hp) < float(pi.max) - 0.5) else "")
	if not (n.ailments as Array).is_empty():
		text += ", bad effects cleared"
	text += (" for %d G." % cost) if cost > 0 else ", free of charge."
	return {"ok": true, "msg": text, "cost": cost, "kind": "heal", "healed": n}

# ---------- return your blessings ----------

# what a respec would do now: {"back": stat -> points, "total", "cost", "free": the first one, "can_pay"}
static func respec_info(p) -> Dictionary:
	var back: Dictionary = p.stats.refundable()
	var total := 0
	for k in back:
		total += int(back[k])
	var cost := respec_price(p)
	return {"back": back, "total": total, "cost": cost, "free": int(p.respecs) <= 0, "can_pay": int(p.money) >= cost}

# returns every spent point: {"ok", "msg", "cost", "back", "kind"}. Nothing changes unless "ok"; a refusal for no points does not use up the free one.
static func respec(p) -> Dictionary:
	var info := respec_info(p)
	if int(info.total) <= 0:
		p._snd("refused", -4.0)
		return {"ok": false, "msg": "You have not spent a point: there is nothing to return.", "cost": 0, "back": {}, "kind": "respec_none"}
	if not bool(info.can_pay):
		p._snd("refused", -4.0)
		return {"ok": false, "msg": "The offering is %d G. You need %d more." % [int(info.cost), int(info.cost) - int(p.money)], "cost": int(info.cost), "back": {}, "kind": "respec_poor"}
	p.money -= int(info.cost)
	var back: Dictionary = p.stats.respec()
	p.respecs += 1
	p._snd("blessing", -3.0)
	var text := "%d points returned: spend them in the Status window" % int(info.total)
	text += (" for %d G." % int(info.cost)) if int(info.cost) > 0 else ". The first return is free."
	return {"ok": true, "msg": text, "cost": int(info.cost), "back": back, "kind": "respec"}

# "STR +4, VIT +3" (the stats in their usual order, those with something only)
static func back_text(back: Dictionary) -> String:
	var parts: Array = []
	for k in Stats.PRIMARY:
		if int(back.get(k, 0)) > 0:
			parts.append("%s +%d" % [k, int(back[k])])
	return ", ".join(parts)
