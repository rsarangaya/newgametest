extends SceneTree
# Headless: the numbers of the smith's upgrades (upgrades.gd), printed: pieces where a level shows no change, a +5 piece next to the
# next better one, and how many kills each step costs for a level 4, 6 and 8 piece (loot.gd's tables). Prints only; smithtest.gd checks the rules.
# Run: godot --headless --path godot --quit-after 600 -s res://tests/upgradetable.gd
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Shops := preload("res://scripts/shops.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")

func _initialize() -> void:
	var ids: Array = []
	for id in Gear.all_ids():
		if Gear.can_raise(str(id)):
			ids.append(id)
	print("%d pieces can be raised (starter pieces cannot)" % ids.size())
	flaws(ids)
	table(ids)
	kills()
	quit(0)

func shown(id: String) -> String:
	var parts: Array = []
	var st: Dictionary = Gear.stats(id)
	for k in Gear.STATS:
		if st.has(k):
			parts.append("%s=%s" % [k, Gear.num(float(st[k]) * (100.0 if k == "crit" else 1.0))])
	return " ".join(parts)

func stat_line(id: String) -> String:
	return shown(id)

func flaws(ids: Array) -> void:
	print("")
	print("---- levels that change no stat the player can see (the shown text, one decimal at most) ----")
	var n_bad := 0
	var pieces_bad := 0
	for id in ids:
		var bad: Array = []
		for n in range(1, Upgrades.MAX + 1):
			if shown(Gear.with_plus(str(id), n)) == shown(Gear.with_plus(str(id), n - 1)):
				bad.append("+%d" % n)
		if not bad.is_empty():
			n_bad += bad.size()
			pieces_bad += 1
			print("  %-18s %-24s no change at %s" % [id, stat_line(str(id)), ", ".join(bad)])
	print("%d pieces, %d levels" % [pieces_bad, n_bad])

func main_of(id: String) -> float:
	var st: Dictionary = Gear.stats(id)
	var k := Upgrades.main_stat(Gear.stats(Gear.base_id(id)), Gear.slot_of(id))
	return float(st.get(k, 0.0))

func table(ids: Array) -> void:
	var beats := 0
	print("")
	print("---- every weapon and body armour: base -> +5, and the next better piece of its kind ----")
	print("%-18s %-3s | %-30s | %-30s | next better" % ["piece", "lv", "base", "+5"])
	for id in Gear.all_ids():
		var d: Dictionary = Gear.info(str(id))
		if d.get("start", false):
			continue
		if not (d.slot == "main" or d.slot == "off" or d.slot == "body"):
			continue
		var m: float = main_of(str(id))
		var nxt := ""
		for o in Gear.all_ids():
			var od: Dictionary = Gear.info(str(o))
			if o == id or od.get("start", false) or od.slot != d.slot:
				continue
			if d.slot == "body" and od.wt != d.wt:
				continue
			if d.slot != "body" and od.wk != d.wk:
				continue
			if int(od.lv) > int(d.lv) and (nxt == "" or int(od.lv) < Gear.lv(nxt)):
				nxt = str(o)
		var nt := "-"
		if nxt != "":
			nt = "%s lv%d: %s" % [nxt, Gear.lv(nxt), stat_line(nxt)]
			if main_of(Gear.with_plus(str(id), 5)) >= main_of(nxt):
				nt += "   <-- +5 reaches it"
				beats += 1
		print("%-18s %-3d | %-30s | %-30s | %s" % [id, int(d.lv), stat_line(str(id)), stat_line(Gear.with_plus(str(id), 5)), nt])
	print("%d pieces whose +5 main stat reaches the next better piece" % beats)
	var worst := 0.0
	var worst_id := ""
	for id in ids:
		var b := main_of(str(id))
		if b > 0.0 and main_of(Gear.with_plus(str(id), 5)) / b > worst:
			worst = main_of(Gear.with_plus(str(id), 5)) / b
			worst_id = str(id)
	print("largest rise of a main stat at +5: x%.2f (%s)" % [worst, worst_id])
	var rises: Array = []
	for id in ids:
		var b := main_of(str(id))
		if b > 0.0:
			rises.append(main_of(Gear.with_plus(str(id), 5)) / b)
	rises.sort()
	print("main stat at +5 against +0: median x%.2f, 90th percentile x%.2f" % [rises[rises.size() / 2], rises[int(rises.size() * 0.9)]])

# ---------- kills ----------

func rate(kind: String, id: String) -> float:
	var r := 0.0
	for e in Loot.TABLES.get(kind, []):
		var item: String = Items.stone_for(int(Monster.KINDS[kind].lv)) if e[0] == "stone" else str(e[0])
		if item == id:
			r += float(e[1]) * (float(e[2]) + float(e[3])) * 0.5
	return r

# the fewest kills that bring all of `need` (item id -> count): each item comes from one kind; a kind's kills are the most any of its items asks
func kills_for(need: Dictionary) -> Array:
	var items: Array = need.keys()
	var opts: Array = []
	for id in items:
		var o: Array = []
		for kind in Monster.KINDS:
			if rate(str(kind), str(id)) > 0.0:
				o.append(str(kind))
		opts.append(o)
	var best := 1.0e9
	var best_pick := ""
	var idx: Array = []
	idx.resize(items.size())
	idx.fill(0)
	while true:
		var per := {}
		var ok := true
		for i in items.size():
			if (opts[i] as Array).is_empty():
				ok = false
				break
			var kind: String = opts[i][idx[i]]
			per[kind] = maxf(float(per.get(kind, 0.0)), float(need[items[i]]) / rate(kind, str(items[i])))
		if ok:
			var tot := 0.0
			for kind in per:
				tot += float(per[kind])
			if tot < best:
				best = tot
				best_pick = ", ".join(per.keys())
		var j := 0
		while j < items.size():
			idx[j] += 1
			if idx[j] < (opts[j] as Array).size():
				break
			idx[j] = 0
			j += 1
		if j >= items.size():
			break
	return [best, best_pick]

func kills() -> void:
	print("")
	print("---- kills per step (the fewest, hunting the kinds that drop it; an expected value) ----")
	print("target: +1 about 5, +3 15 to 25, +5 40 to 70")
	for g in Upgrades.RECIPES:
		for lv in [4, 6, 8]:
			var line := "%-7s lv%d |" % [g, lv]
			for n in range(1, 6):
				var need: Dictionary = Upgrades.mats(str(g), n, Items.stone_for(lv))
				var k: Array = kills_for(need)
				line += " +%d: %5.1f |" % [n, float(k[0])]
			print(line)
	print("")
	print("---- gold per step for a few pieces (buy price, +1 to +5, total, worth at +5) ----")
	for id in ["steel_sword", "hand_axe", "stiletto", "round_shield", "studded_jerkin_light", "scale_cuirass_medium", "silk_robe_cloth", "moon_ring", "knight_sword"]:
		if not Gear.has(id):
			continue
		var buy := Shops.buy_price(id)
		var line := "%-22s buy %4d |" % [id, buy]
		for n in range(1, 6):
			line += " %4d" % Upgrades.gold(buy, n)
		line += " | total %5d | worth %4d (base %d)" % [Upgrades.gold_total(buy, 5), Items.value(Gear.with_plus(id, 5)), Items.value(id)]
		print(line)
