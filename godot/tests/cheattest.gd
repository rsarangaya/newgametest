extends SceneTree
# Windowed (it uses the game's player, shop window and HUD): the six cheat skills (M4.6a, cheats.gd), each measured with and without.
# Run: godot --path godot -s res://tests/cheattest.gd -- <dir>
const Cheats := preload("res://scripts/cheats.gd")
const Shops := preload("res://scripts/shops.gd")
const Loot := preload("res://scripts/loot.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Stats := preload("res://scripts/stats.gd")
const Items := preload("res://scripts/items.gd")

# a target that counts crits (player._hit's side of a monster)
class Dummy extends Node3D:
	var stats
	var spec := {"h": 1.0}
	var radius := 0.4
	var last_by := ""
	var crits := 0
	var hits := 0
	func take_hit(_d, crit: bool, _from, _type, _push, _lift) -> void:
		hits += 1
		if crit:
			crits += 1
	func alive() -> bool:
		return true

var fails := 0
var checks := 0
var main: Node
var p
var hud

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 900) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false

func _run() -> void:
	await frames(20)
	p = main.player
	hud = main.hud_node
	hud.playing = true
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)
		m.global_position = Vector3(400, -40, 400)
	for id in Cheats.POOL:
		var c := Cheats.info(id)
		check(c.name != "" and c.effect != "" and c.flaw != "", "%s has a name, an effect and a flaw" % id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var seen := {}
	for i in 400:
		seen[Cheats.roll(rng)] = true
	check(seen.size() == Cheats.POOL.size() and Cheats.POOL.size() == 6, "a roll reaches all six skills")
	await haggler()
	lucky()
	await second_wind()
	beast()
	green()
	await appraisal()
	print("\n%d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)

func haggler() -> void:
	check(Shops.buy_price("potion_hp") == 25 and Shops.buy_price("potion_hp", "haggler") == 23, "buy x0.9: 25 -> %d" % Shops.buy_price("potion_hp", "haggler"))
	check(Shops.sell_price("potion_hp") == 10 and Shops.sell_price("potion_hp", "haggler") == 11, "sell x1.1: 10 -> %d" % Shops.sell_price("potion_hp", "haggler"))
	check(Shops.sell_price("iron_sword", "haggler") == 1 and Shops.buy_price("nonsense", "haggler") == 1, "never below 1")
	check(Shops.buy_price("potion_hp", "lucky") == 25, "another skill changes no price")
	p.cheat = "haggler"
	p.money = 500
	p.inv.add("slime_core", 3)
	hud.open_shop("aldwick_goods")
	await frames(5)
	var sv = hud.shopview
	var row: Array = sv.list.filter(func(r): return r.id == "potion_hp")
	check(not row.is_empty() and int(row[0].price) == 23, "the Buy list shows the haggled price")
	var m0: int = p.money
	check(sv.buy("potion_hp", 1, Shops.buy_price("potion_hp", p.cheat)).ok and m0 - p.money == 23, "bought for 23")
	m0 = p.money
	check(sv.sell("bag", "slime_core", 1).ok and p.money - m0 == 44, "a slime core sells for 44 (40 x1.1)")
	check(int(sv.buyback[0].price) == 44, "bought back at what it fetched")
	hud.close_shop()
	await frames(3)
	p.cheat = ""
	p.inv.remove("slime_core", 2)

func lucky() -> void:
	# drops
	var n := 40000
	var count := func(mult: float) -> Array:
		var r := RandomNumberGenerator.new()
		r.seed = 7
		var mats := 0
		var gear := 0
		for i in n:
			mats += Loot.roll("slime", 2, r, mult).filter(func(e): return e[0] == "slime_core").size()
			if Loot.gear_roll("goblin", 3, r, mult) != "":
				gear += 1
		return [float(mats) / n, float(gear) / n]
	var a: Array = count.call(1.0)
	var b: Array = count.call(Cheats.num("lucky", "drop_mult", 1.0))
	check(absf(b[0] / a[0] - 1.25) < 0.07, "material drop chance x1.25 (%.3f -> %.3f)" % [a[0], b[0]])
	check(absf(b[1] / a[1] - 1.25) < 0.08, "gear drop chance x1.25 (%.3f -> %.3f)" % [a[1], b[1]])
	# the drop() the monsters call reads the player's skill
	var drops := func(cheat: String) -> int:
		p.cheat = cheat
		var r := RandomNumberGenerator.new()
		r.seed = 11
		var total := 0
		for i in 600:
			total += p.loot.drop("wolf", Vector3(300, 0, 300), 3, r).size()
		return total
	var d0: int = drops.call("")
	var d1: int = drops.call("lucky")
	check(d1 > d0 * 1.1, "a monster's drops with Lucky Star: %d against %d" % [d1, d0])
	p.cheat = ""
	# crits
	seed(99)
	var rate := func(cheat: String) -> float:
		p.cheat = cheat
		var c := 0
		for i in 40000:
			var r: Array = p.lucky_crit(100.0, false)
			if r[1]:
				c += 1 if r[0] == 150.0 else 0
		return c / 40000.0
	var r0: float = rate.call("")
	var r1: float = rate.call("lucky")
	check(r0 == 0.0 and absf(r1 - 0.05) < 0.006, "a 5%% crit for 1.5x with Lucky Star only (%.4f, without %.4f)" % [r1, r0])
	check(p.lucky_crit(100.0, true) == [100.0, true], "a blow that crit already is left as it is")
	seed(5)
	var x := randf()
	seed(5)
	p.cheat = ""
	p.lucky_crit(10.0, false)
	check(randf() == x, "no random number drawn without the skill")
	var dum := Dummy.new()
	main.add_child(dum)
	dum.global_position = p.global_position + Vector3(0, 0, -2)
	dum.stats = Stats.new(1, {"STR": 5, "VIT": 5, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5})
	var hits := func(cheat: String) -> float:
		p.cheat = cheat
		seed(21)
		dum.crits = 0
		dum.hits = 0
		for i in 3000:
			p.counter_t = 0.0
			p._hit(dum, 1.0, 0.0, 0.0)
		return float(dum.crits) / dum.hits
	var h0: float = hits.call("")
	var h1: float = hits.call("lucky")
	check(h1 - h0 > 0.025 and h1 - h0 < 0.075, "the game's blows crit more with it (%.3f -> %.3f)" % [h0, h1])
	p.cheat = ""
	Engine.time_scale = 1.0
	p.stop_left = 0.0
	dum.queue_free()

func die_blow() -> void:
	p.iframe = 0.0
	p.blocking = false
	p.counter_stance_t = 0.0
	p.take_hit(99999.0, false, p.global_position + Vector3(0, 0, -2))

func second_wind() -> void:
	p.respawn()
	await frames(3)
	p.cheat = ""
	die_blow()
	check(p.dead_t >= 0.0, "without it a killing blow kills")
	p.respawn()
	await frames(3)
	p.cheat = "second_wind"
	die_blow()
	check(p.dead_t < 0.0 and p.stats.hp == 1.0 and p.cheat_used, "Second Wind: 1 HP left")
	check(p.sys_queue.any(func(s): return s.begins_with("Second Wind")) or hud.feed_items.size() > 0, "a feed line")
	die_blow()
	check(p.dead_t >= 0.0, "once only: the next killing blow kills")
	p.respawn()
	check(not p.cheat_used, "a respawn gives it back")
	await frames(3)
	die_blow()
	check(p.dead_t < 0.0 and p.cheat_used, "used again")
	p.money = 100
	var inter = main.interior_node
	inter._rest(speaker())
	check(await until(func(): return not inter.busy and not p.cheat_used), "a night at the inn gives it back")
	# a long fall
	p.cheat_used = false
	p.stats.hp = 2.0
	p._die()
	check(p.dead_t < 0.0 and p.stats.hp == 1.0, "the other killing paths (a fall) count too")
	p.cheat = ""
	p.cheat_used = false
	p.respawn()

# someone to do the innkeeper's talking
func speaker() -> Node3D:
	var s := preload("res://scripts/standee.gd").new()
	main.add_child(s)
	s.setup("folk_baker", Vector3(300, 0, 300), Vector3(300, 0, 301))
	return s

func beast() -> void:
	var dum := Dummy.new()
	main.add_child(dum)
	dum.stats = Stats.new(p.stats.level, {"STR": 5, "VIT": 5, "AGI": 5, "DEX": 5, "INT": 5, "MND": 5, "LUK": 5})
	dum.spec = {"h": 1.0, "elite": false}
	dum.stats.hp = dum.stats.max_hp() * 0.5
	p.cheat = ""
	var a := Tamer.chance_for(p, dum)
	p.cheat = "beast"
	var b := Tamer.chance_for(p, dum)
	check(absf(b - a - 0.10) < 0.0001, "tame chance +10 points (%.2f -> %.2f)" % [a, b])
	dum.stats.hp = 0.0
	var c := Tamer.chance_for(p, dum)
	dum.stats.level = maxi(p.stats.level - 100, 1)
	check(c <= Tamer.CHANCE_MAX and Tamer.chance_for(p, dum) == Tamer.CHANCE_MAX, "still capped at 90%% (%.2f)" % c)
	p.cheat = ""
	dum.queue_free()

func green() -> void:
	var farm: Node = null
	for c in main.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("farm.gd"):
			farm = c
	var count := func(cheat: String) -> Array:
		p.cheat = cheat
		seed(17)
		var doubles := 0
		var total := 0
		for i in 800:
			farm.left[0] = 0.0
			var before: int = p.inv.count("healing_herb")
			farm.pick(0)
			var got: int = p.inv.count("healing_herb") - before
			total += got
			if got == 2:
				doubles += 1
			p.inv.remove("healing_herb", got)
		return [doubles / 800.0, total]
	var a: Array = count.call("")
	var b: Array = count.call("green")
	check(a[0] == 0.0 and a[1] == 800, "without it one herb a pick")
	check(absf(b[0] - 0.25) < 0.04 and b[1] == 800 + int(round(b[0] * 800)), "Green Thumb: 2 herbs on %.1f%% of picks" % (b[0] * 100.0))
	p.cheat = ""

func appraisal() -> void:
	p.respawn()
	await frames(20)
	var m = main.debug_spawn("slime", 3)
	m.set_physics_process(false)
	p.lock_target = m
	p.cheat = ""
	check(await until(func(): return hud.target_shown), "the target frame is up")
	await frames(40)
	check(hud.appraisal_text == "", "nothing extra without the skill")
	var plain: float = hud.target_rect.size.y
	p.cheat = "appraisal"
	check(await until(func(): return hud.appraisal_text != ""), "Appraisal+ adds lines")
	var t: String = hud.appraisal_text.replace("\n", " ")
	check(t.contains("Lv 3") and t.contains("HP %d / %d" % [int(ceilf(m.stats.hp)), int(m.stats.max_hp())]), "level and exact HP (%s)" % t)
	check(t.contains("Drops:") and t.contains(Items.item_name("slime_jelly")) and t.contains(Items.item_name("slime_core")) and t.contains("gear"), "the possible drops")
	check(hud.target_rect.size.y > plain, "the feed and tame box move down with it")
	m.stats.hp = m.stats.max_hp() - 7.0
	check(await until(func(): return hud.appraisal_text.contains("HP %d /" % int(ceilf(m.stats.hp)))), "the HP line follows damage")
	hud.toggle_status()
	await frames(5)
	check(hud.status_lines.text.contains("Cheat skill: Appraisal+") and hud.status_lines.text.contains(Cheats.info("appraisal").effect), "the status window names the skill")
	hud.toggle_status()
	var dv = hud.debugview
	check(dv.act_cheat("green").contains("Green Thumb") and p.cheat == "green", "the debug panel sets the skill")
	dv.act_cheat("")
	check(p.cheat == "", "and clears it")
