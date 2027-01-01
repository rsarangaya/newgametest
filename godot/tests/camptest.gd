extends "res://tests/archbase.gd"
# Headless (PLANS.md "MX.2" stage B): the camps and packs of the new land. The data (zones, levels, safe roads), every spawn point, filling and emptying by
# distance, respawns, elites, the giant, the packs over five game minutes and a level-1 walk down the roads. Run: bash tools/test.sh camp
# CAMP=data|spawn|life|packs|walk runs one part.
const Monster := preload("res://scripts/monster.gd")
const ZoneCamps := preload("res://scripts/zonecamps.gd")
const Loot := preload("res://scripts/loot.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Contracts := preload("res://scripts/contracts.gd")

const NEW_KINDS_LV_UNDER := 2

func _run() -> void:
	await boot()
	var part := OS.get_environment("CAMP")
	if part == "" or part == "data":
		data()
		roads_rule()
		contracts_clear()
	if part == "" or part == "spawn":
		await spawns()
	if part == "" or part == "life":
		await dormancy()
		await respawn_near()
		await elites()
		await giant()
		await pack_fight()
	if part == "" or part == "packs":
		await packs()
	if part == "" or part == "walk":
		await walk()
	done()

func zone_camps() -> Array:
	return main.camps.filter(func(c): return ZoneCamps.is_zone(c.def))

func camp_of(kind: String, zone: String) -> Dictionary:
	for c in zone_camps():
		var o: Dictionary = c.def[6]
		if o.zone == zone and (o.mix as Array).has(kind) and not o.has("path"):
			return c
	return {}

func flat2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func put(q: Vector2) -> void:
	p.global_position = Vector3(q.x, World.height(q.x, q.y) + 0.1, q.y)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.iframe = 1.0e9

func road_dist(q: Vector2) -> float:
	var best := 1e9
	for l in World.lines():
		var pts: PackedVector2Array = l[0]
		for i in pts.size() - 1:
			best = minf(best, Geometry2D.get_closest_point_to_segment(q, pts[i], pts[i + 1]).distance_to(q))
	return best

func formula(q: Vector2) -> int:
	return clampi(roundi(1.0 + (q.length() - 60.0) / 60.0), 1, 12)

# ---------- the data ----------

func data() -> void:
	print("\n-- the camps")
	var per := {}
	var camps := 0
	var packs_n := 0
	var giants := 0
	var bad := []
	for c in zone_camps():
		var d: Array = c.def
		var o: Dictionary = d[6]
		var rect: Rect2 = World.ZONES[o.zone]
		var lv := ZoneCamps.level_of(d)
		if not rect.has_point(d[1]) or (o.get("path", []) as Array).any(func(q): return not rect.has_point(q)):
			bad.append("%s %s outside %s" % [d[0], d[1], o.zone])
		if (o.mix as Array).size() != int(d[2]) or str(d[0]) != str(o.mix[0]):
			bad.append("%s %s: count or kind does not match its mix" % [d[0], d[1]])
		if (o.mix as Array).has("hill_giant"):
			giants += 1
			if lv != int(Monster.KINDS.hill_giant.lv) or float(o.respawn) != 900.0 or int(d[2]) != 1 or o.has("elite"):
				bad.append("the giant's camp")
		else:
			if lv != formula(d[1]):
				bad.append("%s %s level %d, the formula gives %d" % [d[0], d[1], lv, formula(d[1])])
			for k in o.mix:
				if lv < int(Monster.KINDS[k].lv) - NEW_KINDS_LV_UNDER:
					bad.append("%s (lv %d) in a level %d camp at %s" % [k, Monster.KINDS[k].lv, lv, d[1]])
				if k == "boar" and lv > 8:
					bad.append("boars above their band at %s" % [d[1]])
		if o.has("path"):
			packs_n += 1
		elif not (o.mix as Array).has("hill_giant"):
			camps += 1
			per[o.zone] = int(per.get(o.zone, 0)) + 1
		print("  %-11s %-14s %3.0f m  Lv %2d  %s%s%s" % [o.zone, str(d[1]), (d[1] as Vector2).length(), lv, ",".join(PackedStringArray(o.mix)),
			"  elite %s" % o.mix[o.elite] if o.has("elite") else "", "  PACK" if o.has("path") else ""])
	check(bad.is_empty(), "every camp is in its zone, at the level the formula gives, with kinds that fit it %s" % str(bad))
	for z in World.ZONES:
		check(int(per.get(z, 0)) >= 2, "%s has at least 2 camps (%d)" % [z, int(per.get(z, 0))])
	check(camps + giants >= 14 and camps + giants <= 18, "14 to 18 new camps (%d, and the giant's)" % camps)
	check(giants == 1 and packs_n >= 3 and packs_n <= 4, "one Hill Giant and %d roaming packs" % packs_n)
	var elites := zone_camps().filter(func(c): return c.def[6].has("elite"))
	check(elites.size() >= 3 and elites.size() < camps, "some camps, not all, have an elite (%d)" % elites.size())

# within 250 m of the fountain no camp of level 4 or more has its ring and sight within 10 m of a road; packs keep 30 m off those roads
func roads_rule() -> void:
	var bad := []
	var near := 0
	for c in zone_camps():
		var d: Array = c.def
		var o: Dictionary = d[6]
		if o.has("path"):
			var path: Array = o.path
			for i in path.size():
				var a: Vector2 = path[i]
				var b: Vector2 = path[(i + 1) % path.size()]
				for k in int(a.distance_to(b) / 2.0) + 1:
					var q := a.lerp(b, float(k) * 2.0 / maxf(a.distance_to(b), 0.1))
					var need := 30.0 if q.length() < 250.0 else 12.0
					if road_dist(q) < need:
						bad.append("pack point %s is %.0f m from a road" % [q, road_dist(q)])
			continue
		if (d[1] as Vector2).length() > 250.0:
			continue
		near += 1
		var sight := 0.0
		for k in o.mix:
			sight = maxf(sight, float(Monster.KINDS[k].sight))
		var gap: float = road_dist(d[1]) - float((d[5] as Vector2).y) - sight
		if ZoneCamps.level_of(d) >= 4 and gap < 10.0:
			bad.append("%s %s lv %d: %.0f m" % [d[0], d[1], ZoneCamps.level_of(d), gap])
	check(bad.is_empty(), "the safe-road rule (%d camps within 250 m) %s" % [near, str(bad.slice(0, 5))])

# no escort route, ambush, bounty site, hideout or clue area passes through a new camp of level 4 or more (the client would walk into it)
func contracts_clear() -> void:
	var spots: Array = [Contracts.LAIR]
	for e in Contracts.SITES + Contracts.HIDEOUTS:
		spots.append(e.at)
	for k in Contracts.AREAS:
		spots.append(Contracts.AREAS[k].at)
	var bad := []
	var closest := 1.0e9
	for c in zone_camps():
		var d: Array = c.def
		if ZoneCamps.level_of(d) < 4:
			continue
		var reach: float = (d[5] as Vector2).y + float(c.def[6].get("wander", 6.0))
		var sight := 0.0
		for k in d[6].mix:
			sight = maxf(sight, float(Monster.KINDS[k].sight))
		var at: Array = d[6].get("path", [d[1]])
		for q in at:
			var best := 1.0e9
			for r in Contracts.ROUTES:
				best = minf(best, Geometry2D.get_closest_point_to_segment(q, r.from, r.to).distance_to(q))
			for s in spots:
				best = minf(best, (s as Vector2).distance_to(q))
			closest = minf(closest, best - reach - sight)
			if best - reach - sight < 10.0:
				bad.append("%s %s: %.0f m" % [d[0], q, best])
	check(bad.is_empty(), "no route, bounty site, hideout or clue area runs into a camp of level 4 or more (nearest reach %.0f m off) %s" % [closest, str(bad.slice(0, 5))])

# ---------- the spawn points ----------

# what item 6 asks of a point, looked at here and not through the game's own check
func point_problem(q: Vector2) -> String:
	var h := World.height(q.x, q.y)
	if h < World.SEA_Y + 0.5:
		return "in water (%.2f)" % h
	if rad_to_deg(atan(World.slope(q.x, q.y))) >= 35.0:
		return "too steep"
	if not World.playable(q.x, q.y):
		return "out of bounds"
	if World.in_town(q.x, q.y):
		return "inside the wall"
	var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 30.0, q.y), Vector3(q.x, h - 3.0, q.y), 1)
	var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return "no ground under the ray"
	if hit.collider != main.level_node.terrain_body:
		return "something over it"
	return ""

func spawns() -> void:
	print("\n-- spawn points")
	put(Vector2(0, 40))
	await frames(5)
	var bad := []
	var worst := 1.0
	var total := 0
	for c in zone_camps():
		main.zones_node._state(c)
		var d: Array = c.def
		for i in 20:
			var q = main.zones_node.spawn_point(c)
			total += 1
			if q == null:
				bad.append("%s %s: no point found" % [d[0], d[1]])
				continue
			var why := point_problem(q)
			if why != "":
				bad.append("%s %s at %s: %s" % [d[0], d[1], q, why])
		var ok := 0
		var ring: Vector2 = d[5]
		for i in 100:                                   # how much of the ring is usable: a camp must not be a thin sliver
			var a := TAU * i / 100.0
			var q: Vector2 = main.zones_node._at(c) + Vector2(cos(a), sin(a)) * (ring.x + (ring.y - ring.x) * sqrt((i % 10 + 0.5) / 10.0))
			ok += 1 if point_problem(q) == "" else 0
		worst = minf(worst, ok / 100.0)
		if ok < 70:
			bad.append("%s %s: only %d%% of its ring is usable" % [d[0], d[1], ok])
	# pack loops: walkable all the way round
	for c in zone_camps():
		if not c.def[6].has("path"):
			continue
		var path: Array = c.def[6].path
		for i in path.size():
			var a: Vector2 = path[i]
			var b: Vector2 = path[(i + 1) % path.size()]
			for k in int(a.distance_to(b) / 2.0) + 1:
				var q := a.lerp(b, float(k) * 2.0 / maxf(a.distance_to(b), 0.1))
				var why := point_problem(q)
				if why != "":
					bad.append("loop of the %s pack at %s: %s" % [c.def[0], q, why])
	check(bad.is_empty(), "%d spawn points (20 a camp) and the pack loops are dry, gentle, open, in bounds and outside the wall (least usable ring %.0f%%) %s" % [total, worst * 100.0, str(bad.slice(0, 8))])

# ---------- filling, emptying, respawns ----------

func alive_in(c: Dictionary) -> Array:
	return c.alive.filter(func(m): return is_instance_valid(m) and m.alive() and not m.tamed)

func tick() -> void:
	await game_wait(1.4)
	await settle()

# the camps spawn one monster a frame: wait for the queue to run out
func settle() -> void:
	await frames(1)
	while main.camps.any(func(c): return c.get("want", false)):
		await frames(1)

func dormancy() -> void:
	print("\n-- far camps")
	var c := camp_of("hobgoblin", "downs")
	var at: Vector2 = c.def[1]
	var spawned := {}                                     # frame -> monsters that appeared in it
	node_added.connect(func(n):
		if n is CharacterBody3D and n.get_script() == Monster:
			spawned[Engine.get_process_frames()] = int(spawned.get(Engine.get_process_frames(), 0)) + 1)
	put(Vector2(0, 40))
	await tick()
	check(alive_in(c).is_empty(), "far away the camp holds no monsters")
	put(at + Vector2(-160, 0))
	await tick()
	var first := alive_in(c)
	check(first.size() == int(c.def[2]), "within 170 m it fills (%d of %d)" % [first.size(), int(c.def[2])])
	check(first.map(func(m): return m.kind) == c.def[6].mix, "with its mix")
	put(at + Vector2(-185, 0))
	await tick()
	check(alive_in(c).size() == first.size(), "between 170 and 200 m it keeps them")
	put(at + Vector2(-215, 0))
	await tick()
	await frames(5)
	check(alive_in(c).is_empty() and first.all(func(m): return not is_instance_valid(m)), "beyond 200 m they are freed")
	put(at + Vector2(-185, 0))
	await tick()
	check(alive_in(c).is_empty(), "and not made again until 170 m")
	put(at + Vector2(-150, 0))
	await tick()
	check(alive_in(c).size() == int(c.def[2]), "filled again on coming back")
	check(not spawned.is_empty() and spawned.values().max() == 1, "a camp appears one monster a frame (%d spawns)" % spawned.size())
	var old: Dictionary = main.camps[0]
	check(not ZoneCamps.is_zone(old.def) and alive_in(old).size() == int(old.def[2]), "an old camp keeps its monsters from any distance")

func kill(m: Node3D) -> void:
	m.take_hit(1.0e7, false, m.global_position + Vector3(0, 0, 2.0), "slash", 0.0)

func respawn_near() -> void:
	print("\n-- respawns")
	var c := camp_of("boar", "southfields")
	var at: Vector2 = c.def[1]
	var i: int = main.camps.find(c)
	put(at + Vector2(60, 0))
	await tick()
	check(alive_in(c).size() == int(c.def[2]), "the camp is full")
	for m in alive_in(c):
		kill(m)
	put(at + Vector2(25, 0))
	await tick()
	main._fill_camp(i, false)
	await settle()
	check(alive_in(c).is_empty(), "no respawn 25 m from the camp")
	put(at + Vector2(36, 0))
	main._fill_camp(i, false)
	await settle()
	var back := alive_in(c)
	var near := 1e9
	for m in back:
		near = minf(near, flat2(m.global_position).distance_to(at + Vector2(36, 0)))
	check(back.size() > 0 and near >= 34.5, "36 m off it fills, none of them within 35 m of you (%d made, nearest %.1f m)" % [back.size(), near])
	put(at + Vector2(60, 0))
	main._fill_camp(i, false)
	await settle()
	check(alive_in(c).size() == int(c.def[2]), "the 20 s check fills the rest")

# ---------- elites ----------

func elites() -> void:
	print("\n-- elites")
	var c := camp_of("boar", "southfields")
	var at: Vector2 = c.def[1]
	put(at + Vector2(60, 0))
	await tick()
	var lv := ZoneCamps.level_of(c.def)
	var e: Node3D = null
	var plain: Node3D = null
	for m in alive_in(c):
		if m.spec.get("elite", false):
			e = m
		elif m.kind == "boar":
			plain = m
	check(e != null and plain != null and alive_in(c).filter(func(m): return m.spec.get("elite", false)).size() == 1, "one elite boar among plain ones")
	if e == null or plain == null:
		return
	check(int(e.stats.level) == lv + 2 and int(plain.stats.level) == lv, "two levels up (%d against %d)" % [e.stats.level, plain.stats.level])
	var same: Node3D = Monster.new()
	main.add_child(same)
	same.setup("boar", plain.global_position + Vector3(0, 0, 8), 5)
	same.set_camp_level(lv + 2)
	var ratio: float = e.stats.max_hp() / same.stats.max_hp()
	check(ratio > 2.4 and ratio < 2.6 and e.stats.hp == e.stats.max_hp(), "2.5x the HP of its level (%.2f)" % ratio)
	check(absf(e.radius / plain.radius - 1.2) < 0.02 and absf(e.base_scale.x / plain.base_scale.x - 1.2) < 0.02, "1.2x the size")
	check(e.name_lbl != null and e.name_lbl.text == "Elite Boar  Lv %d" % (lv + 2) and e.name_lbl.modulate.r > 0.9 and e.name_lbl.modulate.b < 0.4, "a gold plate '%s'" % (e.name_lbl.text if e.name_lbl else ""))
	check(plain.name_lbl == null, "a plain one has none")
	check(int(e.spec.xp) > int(plain.spec.xp) * 2 and int(e.spec.money) > int(plain.spec.money), "more XP and money (%d and %d against %d and %d)" % [e.spec.xp, e.spec.money, plain.spec.xp, plain.spec.money])
	check(int(Monster.KINDS.boar.xp) == int(plain.spec.xp) and not Monster.KINDS.boar.has("elite"), "the kind's own numbers are untouched")
	var r := RandomNumberGenerator.new()
	r.seed = 9
	var g := 0
	var ge := 0
	for i in 3000:
		g += 1 if Loot.gear_roll("boar", lv, r) != "" else 0
		ge += 1 if Loot.gear_roll("boar", lv, r, 1.0, true) != "" else 0
	check(ge > g * 2, "a better gear roll (%d against %d in 3000)" % [ge, g])
	check(Tamer.refusal(e) != "" and not Tamer.allyable(e), "it cannot be tamed or befriended: %s" % Tamer.refusal(e))
	check(Tamer.refusal(plain) == "", "a plain one can")
	check(e._quest_kind() == "boar", "its death counts for a boar hunt")
	var xp0: int = p.stats.xp
	var money0: int = p.money
	kill(e)
	await frames(5)
	check(p.stats.xp != xp0 and p.money > money0, "killing it pays")
	var bad := []
	for z in zone_camps():
		var o: Dictionary = z.def[6]
		if o.has("elite") and Monster.KINDS[o.mix[o.elite]].get("big", false):
			bad.append(o.mix[o.elite])
	check(bad.is_empty(), "no boss is ever elite")
	same.queue_free()

# ---------- the giant ----------

func giant() -> void:
	print("\n-- the Hill Giant's camp")
	var c := camp_of("hill_giant", "downs")
	var at: Vector2 = c.def[1]
	var i: int = main.camps.find(c)
	put(at + Vector2(-100, 0))
	await tick()
	var a := alive_in(c)
	check(a.size() == 1 and a[0].kind == "hill_giant" and not a[0].spec.get("elite", false) and int(a[0].stats.level) == 14, "he stands alone at level 14")
	if a.is_empty():
		return
	check(World.height(at.x, at.y) > 6.0, "on a hill (%.1f m)" % World.height(at.x, at.y))
	kill(a[0])
	await tick()
	main._fill_camp(i, false)
	await settle()
	check(alive_in(c).is_empty(), "dead, he stays dead at the 20 s check")
	main.zones_node.clock += 880.0
	main._fill_camp(i, false)
	await settle()
	check(alive_in(c).is_empty(), "and 14 minutes later")
	main.zones_node.clock += 30.0
	main._fill_camp(i, false)
	await settle()
	check(alive_in(c).size() == 1, "he is back after 15 minutes")

# ---------- a pack fights as one ----------

func pack_of(zone: String) -> Dictionary:
	for c in zone_camps():
		if c.def[6].zone == zone and c.def[6].has("path"):
			return c
	return {}

func pack_fight() -> void:
	print("\n-- a pack fights together")
	var c := pack_of("crags")
	var at: Vector2 = c.def[6].path[0]
	put(at + Vector2(-60, 0))
	await tick()
	var m := alive_in(c)
	check(m.size() == int(c.def[2]) and m.all(func(x): return x.state == "wander"), "the orc patrol walks its loop (%d)" % m.size())
	if m.is_empty():
		return
	put(flat2(m[0].global_position) + Vector2(-6, 0))
	m[0].take_hit(1.0, false, p.global_position, "slash", 0.0)
	m[0].anger()
	await game_wait(1.0)
	check(alive_in(c).all(func(x): return x.state == "chase"), "one is hit and they all come")

# ---------- the loops over five game minutes ----------

func packs() -> void:
	print("\n-- the packs over five game minutes")
	put(Vector2(0, 40))
	main.zones_node.dormant = false
	await tick()
	var list := zone_camps().filter(func(c): return c.def[6].has("path"))
	var stats := {}
	for c in list:
		for m in alive_in(c):
			m.sleep_far = 1.0e9                          # as if someone were near enough to see them
		stats[c.def[0] + c.def[6].zone] = {"out": 0, "road": 0, "turns": 0, "next": int(c.next), "far": 0.0, "moved": 0.0, "last": c.anchor}
	var t0 := clock
	while clock - t0 < 300.0:
		await game_wait(0.5)
		for c in list:
			var s: Dictionary = stats[c.def[0] + c.def[6].zone]
			if int(c.next) != int(s.next):
				s.next = int(c.next)
				s.turns += 1
			s.moved += (c.anchor as Vector2).distance_to(s.last)
			s.last = c.anchor
			for m in alive_in(c):
				var q := flat2(m.global_position)
				if not World.ZONES[c.def[6].zone].has_point(q):
					s.out += 1
				if road_dist(q) < (30.0 if q.length() < 250.0 else 10.0):
					s.road += 1
				s.far = maxf(s.far, q.distance_to(c.anchor))
	for c in list:
		var s: Dictionary = stats[c.def[0] + c.def[6].zone]
		var n := alive_in(c).size()
		check(n == int(c.def[2]) and s.out == 0 and s.road == 0, "the %s pack stays in %s and off the roads (%d out, %d near a road)" % [c.def[0], c.def[6].zone, s.out, s.road])
		check(s.turns >= 4 and s.moved > 150.0 and s.far < 15.0, "and walks its loop together (%d corners, %.0f m, never over %.1f m from its place)" % [s.turns, s.moved, s.far])
	main.zones_node.dormant = true

# ---------- a level-1 walk ----------

# the country roads out to 250 m of the fountain, both ways from the South Gate (south, the coast, east and its branches) and the north road
func walk() -> void:
	print("\n-- a level-1 walk down the roads")
	await ready_up("swordsman", 1)
	p.god = false
	var chased := []
	var seen := {}
	var length := 0.0
	var step := 8.0 / 60.0
	for l in World.lines():
		if l[2] != "dirt":
			continue
		var pts: PackedVector2Array = l[0]
		for i in pts.size() - 1:
			var n := int(pts[i].distance_to(pts[i + 1]) / step) + 1
			for k in n:
				var q: Vector2 = pts[i].lerp(pts[i + 1], float(k) / n)
				if q.length() > 250.0 or World.in_town(q.x, q.y):
					continue
				put(q)
				p.stats.hp = p.stats.max_hp()
				await physics_frame
				length += pts[i].distance_to(pts[i + 1]) / n
				if int(length) % 3 == 0:
					for c in zone_camps():
						for m in alive_in(c):
							seen[main.camps.find(c)] = true
							if m.state == "chase":
								var tag := "%s at %s, player %s" % [m.kind, flat2(m.global_position).round(), q.round()]
								if chased.size() < 6 and not chased.any(func(x): return x.begins_with(m.kind)):
									chased.append(tag)
	check(length > 800.0 and seen.size() >= 1, "walked %.0f m of road with %d new camps awake near it" % [length, seen.size()])
	check(chased.is_empty(), "no monster of the new camps or packs ever came for him %s" % str(chased))
