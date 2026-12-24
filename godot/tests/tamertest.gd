extends SceneTree
# Needs a window
# Windowed: the Tamer's partner (tamer.gd, monster.gd "tamed", arts Tame / Command / Beast Heal). Every rule of the brief: the refusals
# (and that they spend nothing), taming, two presses to swap, Command, Beast Heal, the player's blows not touching the partner, the partner
# fighting a real wolf, fainting and both ways up, growth and the level cap, follow and catch-up, the old partner leaving, save and load
# (and an older save), changing class, a building in and out, dying and the spawn point filling again. Prints the balance numbers too.
# Run: godot --path godot --quit-after 12000 -s res://tests/tamertest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const Stats := preload("res://scripts/stats.gd")
const Tamer := preload("res://scripts/tamer.gd")
const SaveGame := preload("res://scripts/savegame.gd")
var out := "user://tamer"
var fails := 0
var main: Node
var p
var base := Vector3.ZERO

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

# wild monster of a kind, set to wander (it does not notice anyone unless asked)
func spawn(kind: String, at: Vector3, vit := 30) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	return m

# where a node is on the screen: {on: inside the picture (3% margin), pos, cd: pixels from the centre (the crosshair)}
func screen_of(n: Node3D) -> Dictionary:
	var cam := root.get_viewport().get_camera_3d()
	var wp: Vector3 = n.global_position + Vector3.UP * 0.5
	var vs: Vector2 = root.get_visible_rect().size
	if cam == null or cam.is_position_behind(wp):
		return {"on": false, "pos": Vector2.ZERO, "cd": 0.0}
	var sp := cam.unproject_position(wp)
	return {"on": Rect2(vs * 0.03, vs * 0.94).has_point(sp), "pos": sp, "cd": sp.distance_to(vs * 0.5)}

# the "!" tells floating in the world right now
func tells() -> int:
	var n := 0
	for c in main.get_children():
		if c is Label3D and (c as Label3D).text == "!":
			n += 1
	return n

# the direction (a camera yaw) with the longest clear dry run from `from`: no wall, no water, so a run of a few seconds is not cut short
func run_yaw(from: Vector3) -> float:
	var best := 0.0
	var best_len := -1.0
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for k in 16:
		var yaw := float(k) * TAU / 16.0
		var dir := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var len := 0.0
		while len < 40.0:
			var at: Vector3 = from + dir * (len + 1.0)
			if World.height(at.x, at.z) < World.SEA_Y + 0.6:
				break
			var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.0, at + Vector3.UP * 1.0, 1)
			if not space.intersect_ray(q).is_empty():
				break
			len += 1.0
		if len > best_len:
			best_len = len
			best = yaw
	return best

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	for m in get_nodes_in_group("allies"):
		m.queue_free()
	p.partner = null
	p.partner_data = {}
	await wait(0.3)

func face(at: Vector3) -> void:
	var d: Vector3 = at - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = -0.2

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z) + 0.3, z)

func home_player() -> void:
	if p.dead_t >= 0.0 or p.stats.hp <= 0.0:                              # (a test that left the player down)
		p.respawn()
	p.global_position = base
	p.prev_pos = base
	p.cur_pos = base
	p.velocity = Vector3.ZERO
	p.yaw = 0.0

# the system messages one action produced (the HUD does not drain them meanwhile)
func listen(on: bool) -> void:
	main.hud_node.set_process(not on)
	if on:
		p.sys_queue.clear()

func said(part: String) -> bool:
	for s in p.sys_queue:
		if str(s).contains(part):
			return true
	return false

func untilf(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await wait(0.1)
		t += 0.1
	return cond.call()

# a weak wolf (30% HP) in front of the player, locked on
func weak(kind: String, dist := 4.0, frac := 0.3) -> Node3D:
	var m := spawn(kind, base + Vector3(0, 0, -dist))
	m.stats.hp = m.stats.max_hp() * frac
	return m

# presses Tame on `m` (locked on) and waits for the cast
func do_tame(m: Node3D) -> void:
	p.lock_target = m
	p.art_cd.erase("tame")
	p.stats.mp = p.stats.max_mp()
	p._use_art(1)
	var why: Array = p.sys_queue.duplicate()
	var mid := ""
	await wait(1.9)
	if p.partner == null:
		print("INFO  tame did not take: said %s, cast %d, lock %s, dist %.1f, hp %.0f%%, state %s, %s, cls %s dead %.1f cd %s" % [str(why), p.cast.size(), str(p.lock_target), m.global_position.distance_to(p.global_position), m.stats.hp / m.stats.max_hp() * 100.0, m.state, mid, p.stats.cls, p.dead_t, str(p.art_cd)])
	p.lock_target = null

func partner_of(kind: String, lv := 3) -> Node3D:
	var m := weak(kind)
	if p.stats.level < int(m.stats.level) - 2:
		p.stats.level = int(m.stats.level)
	await do_tame(m)
	return p.partner

# Tamer.chance on its own: the curve, the level gap, elite, the bounds, and seeded rolls against it
func chance_curve() -> void:
	print("CHANCE  HP%     gap -3  gap 0   gap +2  gap +5")
	for hp in [1.0, 0.75, 0.5, 0.35, 0.2, 0.05]:
		var row := "CHANCE  %3d%%  " % roundi(hp * 100.0)
		for g in [-3, 0, 2, 5]:
			row += "  %4d%% " % roundi(Tamer.chance(hp, g, false) * 100.0)
		print(row)
	check(Tamer.chance(1.0, 0, false) == 0.05 and Tamer.chance(0.0, 0, false) == 0.85, "same level: 5% at full HP, 85% with none")
	var mid := Tamer.chance(0.35, 0, false)
	check(mid >= 0.5 and mid <= 0.6, "35%% HP: 50 to 60%% (%.2f)" % mid)
	check(Tamer.chance(0.25, 0, false) - Tamer.chance(0.5, 0, false) > Tamer.chance(0.75, 0, false) - Tamer.chance(1.0, 0, false), "steeper at the low end")
	var mono := true
	var bounds := true
	for g in range(-12, 31):
		for i in 101:
			var c := Tamer.chance(i / 100.0, g, false)
			bounds = bounds and c >= 0.01 and c <= 0.9
			if i > 0:
				mono = mono and c <= Tamer.chance((i - 1) / 100.0, g, false)
			mono = mono and Tamer.chance(i / 100.0, g + 1, false) <= c
	check(mono, "never better with more HP or a higher level")
	check(bounds and Tamer.chance(0.0, -100, false) == 0.9 and Tamer.chance(1.0, 100, false) == 0.01, "always 1% to 90%")
	check(Tamer.chance(0.2, 2, true) < Tamer.chance(0.2, 2, false) * 0.55 and Tamer.chance(0.2, 2, true) > Tamer.chance(0.2, 2, false) * 0.45, "elite halves it")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	p.tame_roll = rng.randf
	for c in [0.05, 0.37, 0.65, 0.9]:
		var won := 0
		for i in 4000:
			if Tamer.roll_ok(p, c):
				won += 1
		check(absf(won / 4000.0 - c) < 0.025, "4000 seeded rolls at %.2f: %.3f" % [c, won / 4000.0])
	p.tame_roll = func(): return 0.0

func popup_shown(text: String) -> bool:
	for c in main.get_children():
		if c is Label3D and (c as Label3D).text == text:
			return true
	return false

# the roll in the game: the number shown is the one rolled, success, failure, a partner kept, a target lost mid-cast
func chance_in_play() -> void:
	var hud = main.hud_node
	await clear()
	p.skills = {}                                     # the bare chance: Beast Taming grown by the checks above would add to it (skilltest covers that)
	p.stats.level = 5
	home_player()
	face(base + Vector3(0, 0, -10))
	var m := weak("wolf", 4.0, 0.35)
	m.set_physics_process(false)
	p.lock_target = m
	p.art_cd.clear()
	await wait(0.6)
	var want_pct := roundi(Tamer.chance(0.35, int(m.stats.level) - 5, false) * 100.0)
	check(hud.tame_pct == want_pct and hud.tame_rect.size.x > 0.0, "the HUD shows Tame %d%% (%d)" % [want_pct, hud.tame_pct])
	check(not hud.tame_rect.intersects(hud.target_rect) and root.get_visible_rect().encloses(hud.tame_rect), "beside the target frame, on the screen")
	await shot("20_chance_locked")
	m.stats.hp = m.stats.max_hp() * 0.05
	await wait(0.4)
	check(hud.tame_pct > want_pct, "it follows the monster's HP (%d%%)" % hud.tame_pct)
	m.stats.hp = m.stats.max_hp() * 0.35
	await wait(0.4)
	p.lock_target = null
	p.combat_t = 0.0
	face(m.global_position)
	await wait(0.6)
	if p.aim_mon == null:
		p.pitch = -0.1
		await wait(0.4)
	print("INFO  crosshair: pct %d, frame %s, rect %s" % [hud.tame_pct, str(hud.target_shown), str(hud.tame_rect)])
	await shot("21_chance_crosshair")
	p.stats.set_class("swordsman")
	p.lock_target = m
	await wait(0.4)
	check(hud.tame_pct == -1 and hud.tame_rect.size.x == 0.0, "another class sees no chance")
	p.stats.set_class("tamer")
	p.equip_class()
	for k in ["yeti", "bandit", "greyfang"]:
		var bm := spawn(k, base + Vector3(2, 0, -4))
		bm.set_physics_process(false)
		p.lock_target = bm
		await wait(0.4)
		check(hud.tame_pct == -1, "%s: no chance shown" % k)
		bm.queue_free()
	m.global_position = base + Vector3(0, 0, -14)
	p.lock_target = m
	await wait(0.4)
	check(hud.tame_pct == -1, "out of Tame's range: no chance shown")
	m.global_position = base + Vector3(0, 0, -4)
	await wait(0.4)
	# the shown number is the rolled one: a roll just above it fails...
	var shown: int = hud.tame_pct
	check(shown == want_pct, "(shown again: %d%%)" % shown)
	m.set_physics_process(true)
	m.state = "wander"
	m.aggro = false
	p.tame_roll = func(): return shown / 100.0 + 0.001
	p.stats.full()
	p.art_cd.clear()
	listen(true)
	var mp0: float = p.stats.mp
	p._use_art(1)
	await wait(1.4)
	check(p.partner == null and not m.tamed and m.is_in_group("monsters") and popup_shown("It broke free!"), "a roll above the chance: 'It broke free!'")
	check(mp0 - p.stats.mp > 12.0 and p.art_cd.get("tame", 0.0) > 1.0, "the MP is spent (%.1f) and the cooldown runs" % (mp0 - p.stats.mp))
	check(m.aggro and m.state == "chase", "it is angry and comes for you (%s)" % m.state)
	await shot("22_broke_free")
	listen(false)
	# ...and one just below it takes
	m.set_physics_process(false)
	m.global_position = base + Vector3(0, 0, -4)
	m.stats.hp = m.stats.max_hp() * 0.35
	p.tame_roll = func(): return shown / 100.0 - 0.001
	p.art_cd.clear()
	p.lock_target = m
	p._use_art(1)
	await wait(1.6)
	m.set_physics_process(true)
	check(p.partner == m and m.tamed, "a roll below the chance: tamed")
	# a failed roll keeps the partner
	p.tame_roll = func(): return 0.999
	var other := weak("slime", 4.0, 0.1)
	p.lock_target = other
	p.art_cd.clear()
	p.stats.full()
	p._use_art(1)
	await wait(0.2)
	p._use_art(1)
	await wait(1.6)
	check(p.partner == m and m.tamed and not m.leaving and p.partner_data.kind == "wolf" and not other.tamed and other.aggro, "a failed swap: the wolf stays, the slime is angry")
	# the target dies or runs off mid-cast: the MP comes back
	p.tame_roll = func(): return 0.0
	for how in ["dies", "runs"]:
		var t := weak("slime", 4.0, 0.2)
		p.lock_target = t
		p.art_cd.clear()
		p.stats.full()
		p.tame_swap_t = 4.0
		mp0 = p.stats.mp
		p._use_art(1)
		await wait(0.3)
		check(p.cast.size() > 0 and p.stats.mp < mp0, "(%s: the cast started)" % how)
		if how == "dies":
			t.take_hit(t.stats.max_hp() * 5.0, false, base, "blunt")
		else:
			t.set_physics_process(false)
			t.global_position = base + Vector3(0, 0, -20)
		await wait(1.4)
		check(p.partner == m and p.stats.mp >= mp0 - 1.0, "the target %s mid-cast: 'It got away', the MP back (%.1f of %.1f)" % [how, p.stats.mp, mp0])
		if is_instance_valid(t):
			t.queue_free()
	p.tame_roll = func(): return 0.0
	p.lock_target = null
	await clear()

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	base = ground(World.BASE.x, World.BASE.y)
	p.stats.set_class("tamer")
	p.equip_class()
	p.stats.full()
	p.tame_roll = func(): return 0.0                                      # Tame takes unless a check below says otherwise
	home_player()
	await clear()
	await wait(0.5)
	chance_curve()

	# ---------------- the arts are on the bar ----------------
	var bar: Array = p.arts_bar()
	check(bar.size() == 3 and bar[0][0] == "tame" and bar[1][0] == "command" and bar[2][0] == "beast_heal", "the Tamer's bar is Tame, Command, Beast Heal")
	check(not bar[0][1].get("todo", false) and not bar[1][1].get("todo", false) and not bar[2][1].get("todo", false), "none of them is 'soon' any more")
	check(float(bar[0][1].mp) == 15.0 and float(bar[0][1].cd) == 4.0 and int(bar[0][1].tier) == 1, "Tame: tier 1, 15 MP, 4 s")
	check(float(bar[1][1].sp) == 10.0 and float(bar[1][1].cd) == 3.0, "Command: 10 stamina, 3 s")
	check(float(bar[2][1].mp) == 14.0 and float(bar[2][1].cd) == 8.0 and int(bar[2][1].tier) == 1, "Beast Heal: tier 1, 14 MP, 8 s")

	# ---------------- refusals spend nothing ----------------
	listen(true)
	home_player()
	var mp0: float = p.stats.mp
	var sp0: float = p.stats.sp
	p._use_art(1)
	check(p.partner == null and p.stats.mp == mp0 and p.art_cd.get("tame", 0.0) <= 0.0 and said("Aim at a monster"), "Tame with nobody to tame: says so, spends nothing")
	p.sys_queue.clear()
	p._use_art(2)
	check(p.stats.sp >= sp0 - 0.5 and p.art_cd.get("command", 0.0) <= 0.0 and said("No partner yet"), "Command with no partner: 'No partner yet', nothing spent")
	p.sys_queue.clear()
	p._use_art(3)
	check(p.stats.mp == mp0 and p.art_cd.get("beast_heal", 0.0) <= 0.0 and said("No partner yet"), "Beast Heal with no partner: 'No partner yet', nothing spent")
	p.sys_queue.clear()
	var wolf := spawn("wolf", base + Vector3(0, 0, -4))
	p.stats.level = 3
	p.lock_target = wolf
	wolf.global_position = base + Vector3(0, 0, -11)
	wolf.stats.hp = wolf.stats.max_hp() * 0.2
	p._use_art(1)
	check(p.partner == null and p.stats.mp == mp0 and said("Too far"), "11 m away: too far, nothing spent")
	p.sys_queue.clear()
	var yeti := spawn("yeti", base + Vector3(0, 0, -5))
	yeti.stats.hp = yeti.stats.max_hp() * 0.05
	p.stats.level = 12
	p.lock_target = yeti
	p._use_art(1)
	check(p.partner == null and p.stats.mp == mp0 and said("Too strong to tame"), "a boss at 5% HP: 'Too strong to tame', nothing spent")
	p.sys_queue.clear()
	yeti.queue_free()
	# people, named and contract targets are refused before anything is spent
	for r in [["bandit", "cannot tame a person"], ["bully", "cannot tame a person"], ["greyfang", "Too strong to tame"], ["wolf", "Too strong to tame"]]:
		var rm := spawn(str(r[0]), base + Vector3(0, 0, -5))
		rm.stats.hp = rm.stats.max_hp() * 0.05
		rm.contract_foe = str(r[0]) == "wolf"                             # (a wolf spawned for a contract)
		p.lock_target = rm
		p.sys_queue.clear()
		p._use_art(1)
		check(p.partner == null and p.stats.mp == mp0 and p.art_cd.get("tame", 0.0) <= 0.0 and said(str(r[1])), "%s: '%s', nothing spent" % [r[0], r[1]])
		rm.queue_free()
	p.sys_queue.clear()
	var gob := spawn("goblin", base + Vector3(0, 0, -5))                  # full HP, three levels above: no gate, only a poor chance
	p.stats.level = 1
	p.lock_target = gob
	p._use_art(1)
	check(p.cast.size() > 0 and p.stats.mp < mp0 and not said("level is too high") and not said("Weaken"), "a full-HP level-4 goblin for a level-1 Tamer is not refused: the cast starts")
	await wait(0.2)
	p._cancel_cast(false)
	p.art_cd.clear()
	p.stats.full()
	p.sys_queue.clear()
	p.lock_target = null
	listen(false)
	await clear()

	# ---------------- taming ----------------
	listen(true)
	p.stats.level = 3
	home_player()
	await wait(0.2)
	wolf = weak("wolf", 4.0, 0.3)
	var wl: int = int(wolf.stats.level)
	var xp0: int = p.stats.xp
	var money0: int = p.money
	var hp_before: float = wolf.stats.hp
	var max_hp: float = wolf.stats.max_hp()
	p.stats.mp = p.stats.max_mp()
	mp0 = p.stats.mp
	p.lock_target = wolf
	p._use_art(1)
	await wait(0.4)
	check(p.cast.size() > 0 and p.partner == null, "Tame: a cast circle first, the wolf is not yours yet")
	await shot("01_tame_cast")
	await wait(1.5)
	await shot("02_tamed")
	check(p.partner == wolf and wolf.tamed and wolf.is_in_group("allies") and not wolf.is_in_group("monsters"), "Tame: the wolf is the partner, out of the enemies' group")
	check(mp0 - p.stats.mp > 12.0 and mp0 - p.stats.mp < 15.01, "Tame cost 15 MP (%.1f gone, a little regenerated meanwhile)" % (mp0 - p.stats.mp))
	check(p.art_cd.get("tame", 0.0) > 1.0, "Tame went on a 4 s cooldown (%.1f s left)" % p.art_cd.get("tame", 0.0))
	check(said("Wolf is now your partner"), "system message: 'Wolf is now your partner'")
	var nmax: float = wolf.stats.max_hp()                                # (its own stats now: the test's tough wolf is an ordinary one)
	check(absf(wolf.stats.hp - minf(nmax, nmax * 0.3 + nmax * 0.5)) < 1.5, "half its HP back (30%% -> 80%% of %d: %d)" % [nmax, wolf.stats.hp])
	check(p.stats.xp == xp0 and p.money == money0, "no XP and no money for taming")
	check(wolf.atk_t < 0.0 and not wolf.aggro and wolf.state == "follow", "the wolf is calm at once")
	check(int(wolf.stats.level) == wl and p.partner_data.kind == "wolf", "it keeps its level (%d); partner_data says wolf" % wl)
	listen(false)
	# the camp it came from fills again
	var ci := -1
	for i in main.camps.size():
		if main.camps[i].def[0] == "slime":
			ci = i
			break
	main._fill_camp(ci, true)                                            # (the clear-ups above removed the camp's monsters)
	await wait(0.2)
	var camp: Dictionary = main.camps[ci]
	var cm = null
	for m in camp.alive:
		if is_instance_valid(m) and m.alive():
			cm = m
			break
	cm.stats.hp = cm.stats.max_hp() * 0.2
	var want_n: int = camp.def[2]
	check(camp.alive.size() == want_n, "the slime camp is full to start with (%d)" % want_n)
	p.partner_data = {}
	var keep = p.partner
	p.partner = null
	var old_pos: Vector3 = p.global_position
	p.global_position = cm.global_position + Vector3(0, 0.5, 5.0)
	p.stats.level = 3
	await wait(0.3)
	p.lock_target = cm
	await do_tame(cm)
	check(p.partner == cm and cm.tamed, "a camp slime tamed")
	main._fill_camp(ci, true)
	camp = main.camps[ci]
	var fresh := 0
	for m in camp.alive:
		if is_instance_valid(m) and m.alive() and not m.tamed:
			fresh += 1
	check(fresh == want_n and not camp.alive.has(cm), "its spawn point filled again as if it had died (%d of %d, tamed one not counted)" % [fresh, want_n])
	cm.queue_free()
	p.partner = null
	p.partner_data = {}
	if is_instance_valid(keep):
		keep.queue_free()
	home_player()
	await clear()

	# ---------------- Command, Beast Heal, swap (a wolf partner) ----------------
	p.stats.level = 6
	p.stats.full()
	home_player()
	await wait(0.3)
	var pw: Node3D = await partner_of("wolf")
	check(pw != null and pw.tamed, "a wolf partner to work with")
	pw.global_position = base + Vector3(2.0, 0.2, 0.5)
	await wait(0.5)
	# Beast Heal at full health: refused
	listen(true)
	mp0 = p.stats.mp
	pw.stats.hp = pw.stats.max_hp()
	p._use_art(3)
	check(p.stats.mp == mp0 and p.art_cd.get("beast_heal", 0.0) <= 0.0 and said("full health"), "Beast Heal at full health: says so, nothing spent")
	p.sys_queue.clear()
	pw.stats.hp = pw.stats.max_hp() * 0.2
	pw.calm_t = -100.0                                                    # no natural healing during the test
	p.stats.mp = p.stats.max_mp()
	mp0 = p.stats.mp
	var h0: float = pw.stats.hp
	p._use_art(3)
	await wait(0.9)
	check(absf((pw.stats.hp - h0) - round(pw.stats.max_hp() * 0.45)) <= 1.5, "Beast Heal gave 45%% (%d -> %d of %d)" % [h0, pw.stats.hp, pw.stats.max_hp()])
	check(mp0 - p.stats.mp > 12.0 and mp0 - p.stats.mp < 14.01 and p.art_cd.get("beast_heal", 0.0) > 6.0, "it cost 14 MP and went on cooldown (%.1f gone)" % (mp0 - p.stats.mp))
	await shot("03_beast_heal")
	listen(false)
	# Command on an enemy
	var foe := spawn("slime", base + Vector3(0, 0, -14), 400)
	await wait(0.2)
	p.lock_target = foe
	p.stats.sp = p.stats.max_sp()
	sp0 = p.stats.sp
	p._use_art(2)
	await wait(0.1)
	check(pw.foe == foe and pw.cmd_foe == foe and pw.cmd_t > 5.0 and pw.mark != null and is_instance_valid(pw.mark), "Command: the partner is sent after the locked slime, +30%% for 6 s, a marker over it (cmd_t %.1f)" % pw.cmd_t)
	check(p.art_cd.get("command", 0.0) > 2.0 and p.stats.sp < sp0 - 5.0, "Command cost stamina and went on cooldown")
	await wait(1.8)
	await shot("04_command_attack")
	check(pw.global_position.distance_to(foe.global_position) < 8.0, "it runs at the target (%.1f m)" % pw.global_position.distance_to(foe.global_position))
	await untilf(func(): return foe.stats.hp < foe.stats.max_hp(), 6.0)
	check(foe.stats.hp < foe.stats.max_hp() and foe.ally_hit, "it bit the slime, and the slime knows who hit it")
	# Command on nothing: heel
	p.lock_target = null
	p.art_cd.erase("command")
	p.global_position = base
	face(base + Vector3(0, 0, 40))
	await wait(0.5)
	p._use_art(2)
	await wait(0.2)
	check(pw.foe == null and pw.cmd_foe == null and pw.heel_hold, "Command with no enemy in sight: heel, no fight")
	await wait(2.5)
	check(pw.global_position.distance_to(base) < 5.0, "it came back to heel (%.1f m)" % pw.global_position.distance_to(base))
	# it stays out of the fight until the player hits something
	foe.global_position = base + Vector3(3, 0, 3)
	var fhp: float = foe.stats.hp
	await wait(1.5)
	check(pw.foe == null and pw.heel_hold, "heeling: it ignores the slime close by")
	p._hit(foe, 0.2, 0.0, 0.0)
	await wait(0.6)
	check(not pw.heel_hold, "the player attacks again: it may fight again")
	foe.queue_free()
	await clear()

	# ---------------- swap ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("wolf")
	var old_node = pw
	var old_id: int = pw.get_instance_id()
	var bat := weak("bat", 4.0, 0.2)
	listen(true)
	p.lock_target = bat
	p.art_cd.clear()
	p.stats.mp = p.stats.max_mp()
	mp0 = p.stats.mp
	p._use_art(1)
	check(p.partner == old_node and p.stats.mp == mp0 and said("Press again to let Wolf go and tame this one"), "with a partner: the first press only asks (nothing spent, the wolf stays)")
	await wait(1.5)
	check(p.partner == old_node and not bat.tamed, "one press loses no partner")
	p.sys_queue.clear()
	p._use_art(1)                                                          # a second press, within 4 s
	await wait(0.3)
	check(p.cast.size() > 0 and p.stats.mp < mp0, "the second press within 4 s starts the cast")
	await wait(1.8)
	check(p.partner == bat and bat.tamed and p.partner_data.kind == "bat", "the bat is the partner now")
	check(old_node.leaving and not old_node.is_in_group("allies"), "the wolf walks off")
	await untilf(func(): return old_node.leave_t > 1.5, 3.0)
	check(is_instance_valid(old_node) and old_node.scale.x > 0.99 and old_node.leave_t < 2.5, "it walks off at full size first (%.1f s in)" % old_node.leave_t)
	await shot("05_old_one_leaves")
	var clear_mesh := true
	for gi in old_node.flash_meshes:
		if is_instance_valid(gi) and (gi as GeometryInstance3D).transparency != 0.0:
			clear_mesh = false
	check(clear_mesh, "no transparency fade (the Compatibility renderer has none)")
	await untilf(func(): return not is_instance_valid(old_node) or old_node.leave_t > 2.58, 4.0)
	check(is_instance_valid(old_node) and old_node.scale.x < 1.0, "then it shrinks into the puff")
	await untilf(func(): return not is_instance_valid(old_node), 6.0)
	check(not is_instance_valid(old_node), "and is gone")
	listen(false)
	# the swap prompt times out after 4 s
	var wolf2 := weak("wolf", 4.0, 0.2)
	p.lock_target = wolf2
	p.art_cd.clear()
	listen(true)
	p._use_art(1)
	check(said("Press again"), "again a prompt for the next one")
	await wait(4.3)
	p.sys_queue.clear()
	mp0 = p.stats.mp
	p._use_art(1)
	check(said("Press again") and p.stats.mp == mp0, "after 4 s the confirmation has lapsed: asks again")
	listen(false)
	await clear()

	await chance_in_play()

	# ---------------- the player's blows do not touch the partner ----------------
	p.stats.level = 8
	home_player()
	pw = await partner_of("goblin")
	pw.calm_t = -1000.0
	pw.global_position = base + Vector3(0, 0.2, -1.2)
	pw.velocity = Vector3.ZERO
	pw.moving = false
	var php: float = pw.stats.hp
	p.yaw = 0.0
	p.atk_target = null
	p.lock_target = null
	p.stats.sp = p.stats.max_sp()
	pw.set_physics_process(false)                                        # held where it stands, in the way of everything below
	p._start_attack(false, false)
	await wait(0.5)
	p._spin(1.0)
	p._whirl_hit()
	p._plunge_land()
	check(pw.stats.hp >= php - 0.01, "melee swing, spin, whirl and a plunge pass through the partner")
	
	p._arrow(Vector3(0, 0, -1), 3.0, null, 0.0, true, 30.0, 2.5, base + Vector3(0, 1.0, 0.0))
	p.atk_target = pw                                                    # aimed at it on purpose
	p._bolt("fire", 2.2, func(m): m.status("burn", 3.0, 5.0))
	p._thunder()
	p._set_trap(pw.global_position)
	p._smoke(pw.global_position)
	p.atk_target = null
	await wait(1.5)
	check(pw.stats.hp >= php - 0.01 and pw.burn_t <= 0.0 and pw.blind_t <= 0.0 and p.traps.size() == 1, "arrow, fire bolt, thunder, a trap and smoke leave it alone (hp %d/%d)" % [pw.stats.hp, php])
	pw.set_physics_process(true)
	p.lock_target = null
	Input.action_press("lockon")
	await wait(0.15)
	Input.action_release("lockon")
	check(p.lock_target == null or p.lock_target != pw, "lock-on never picks the partner")
	check(not p._monsters_near(50.0).has(pw), "_monsters_near does not list it")
	p._steal()
	check(not pw.has_meta("stolen"), "Steal cannot take from it")
	await clear()

	# ---------------- the partner fights a real wolf and wins ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("goblin")
	pw.calm_t = -1000.0
	var wild := spawn("wolf", base + Vector3(0, 0, -9), 3)
	wild.stats.full()
	var wxp := int(wild.spec.xp)
	var pxp0: int = p.stats.xp
	var kills0: int = p.play.kills
	var pl0: int = pw.stats.level
	await wait(1.0)
	check(pw.foe == null, "it does not start fights on its own (a wild wolf 9 m away, unhurt: no foe)")
	p._hit(wild, 0.3, 0.0, 0.0)
	await wait(0.6)
	check(pw.foe == wild, "what the player hit is its foe")
	await shot("06_partner_fights")
	await untilf(func(): return not is_instance_valid(wild) or not wild.alive(), 14.0)
	check(not is_instance_valid(wild) or not wild.alive(), "the partner killed the wild wolf")
	check(p.stats.xp > pxp0 or p.stats.level > 6, "the player got the XP")
	check(p.play.kills > kills0, "and the kill counts")
	check(pw.stats.xp > 0 or pw.stats.level > pl0, "the partner got XP too (level %d, xp %d)" % [pw.stats.level, pw.stats.xp])
	await wait(0.5)
	check(pw.foe == null or not pw.foe.alive(), "the foe died: it goes back to following")
	# a wild one that is hit by the partner may turn on it; one that hits it gets bitten back
	var wild2 := spawn("goblin", base + Vector3(6, 0, -4), 40)
	wild2.state = "chase"
	wild2.aggro = true
	pw.stats.hp = pw.stats.max_hp()
	await wait(0.2)
	pw.foe = wild2
	pw.foe_tick = 5.0
	pw.global_position = wild2.global_position + Vector3(1.0, 0, 0)
	pw.atk_cd = 0.0
	await untilf(func(): return wild2.ally_hit, 5.0)
	check(wild2.ally_hit, "the wild goblin was hit by the partner")
	await wait(0.2)
	check(wild2.foe_t > 0.0 and wild2.foe_t <= 4.0, "and it goes for the partner for about 4 s (%.1f left)" % wild2.foe_t)
	var php2: float = pw.stats.hp
	await untilf(func(): return pw.stats.hp < php2 or not pw.alive(), 6.0)
	check(pw.stats.hp < php2 or pw.fainted, "monsters can hurt the partner (hp %d -> %d)" % [php2, pw.stats.hp])
	await clear()

	# ---------------- fainting ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("wolf")
	pw.calm_t = -1000.0
	await wait(0.5)
	pw.take_hit(pw.stats.max_hp() * 5.0, false, base + Vector3(3, 0, 0), "blunt", 3.0)
	await wait(0.5)
	check(pw.fainted and not pw.alive() and pw.stats.hp == 0.0 and is_instance_valid(pw), "0 HP: it faints, it is not killed")
	await wait(1.5)
	await shot("07_fainted")
	check(pw.fainted and pw.faint_t > 1.5 and pw.is_in_group("allies"), "it stays down (%.1f s)" % pw.faint_t)
	var at_down := pw.global_position
	pw.take_hit(50.0, false, base, "blunt", 3.0)
	check(pw.stats.hp == 0.0 and pw.fainted, "a fainted partner takes no more damage")
	listen(true)
	p._use_art(2)
	check(said("has fainted") and p.art_cd.get("command", 0.0) <= 0.0, "Command on a fainted partner is refused, nothing spent")
	p.sys_queue.clear()
	listen(false)
	pw.faint_t = 29.6
	await wait(0.8)
	check(not pw.fainted and absf(pw.stats.hp - round(pw.stats.max_hp() * 0.3)) < 2.5, "after 30 s it gets up by itself with 30%% HP (%d of %d)" % [pw.stats.hp, pw.stats.max_hp()])
	# Beast Heal on a fainted one
	pw.take_hit(pw.stats.max_hp() * 5.0, false, base + Vector3(3, 0, 0), "blunt", 3.0)
	await wait(0.4)
	check(pw.fainted, "down again")
	p.art_cd.clear()
	p.stats.mp = p.stats.max_mp()
	p._use_art(3)
	await wait(0.9)
	check(not pw.fainted and absf(pw.stats.hp - round(pw.stats.max_hp() * 0.5)) < 2.5, "Beast Heal stands a fainted partner up with 50%% (%d of %d)" % [pw.stats.hp, pw.stats.max_hp()])
	# fainted and left far behind: only after the same 30 s does it come back
	pw.take_hit(pw.stats.max_hp() * 5.0, false, base + Vector3(3, 0, 0), "blunt", 3.0)
	await wait(0.4)
	var left_at := pw.global_position
	p.global_position = base + Vector3(60, 0, 0)
	p.global_position.y = World.height(p.global_position.x, p.global_position.z) + 0.3
	await wait(3.0)
	check(pw.fainted and pw.global_position.distance_to(left_at) < 1.0, "60 m away: it stays fainted where it fell (no early return)")
	pw.faint_t = 29.5
	await wait(1.5)
	check(not pw.fainted and pw.global_position.distance_to(p.global_position) < 6.0, "after the 30 s it is up and beside the player (%.1f m)" % pw.global_position.distance_to(p.global_position))
	home_player()
	await wait(0.6)
	# healing when calm
	pw.stats.hp = pw.stats.max_hp() * 0.4
	pw.calm_t = 3.5
	var hc0: float = pw.stats.hp
	await wait(6.0)
	var gain: float = (pw.stats.hp - hc0) / pw.stats.max_hp()
	check(gain > 0.10 and gain < 0.22, "out of combat it heals about 1/40 of its HP a second (%.0f%% in 6 s, expect 15%%)" % (gain * 100.0))
	await clear()

	# ---------------- growth, the level cap ----------------
	p.stats.level = 3
	p.stats.xp = 0
	home_player()
	pw = await partner_of("slime")
	var l0: int = pw.stats.level
	check(l0 == 1, "a slime partner starts at its own level (1)")
	var sp_atk0: float = pw.stats.patk()
	pw.gain_pxp(100000)
	check(pw.stats.level == 3, "100000 XP: the level stops at the player's (%d)" % pw.stats.level)
	check(pw.stats.patk() > sp_atk0 and pw.stats.max_hp() > 60.0 + 2.0 * 12.0 + 3.0 * 8.0 + 2.0, "stats grew with the level (attack %.1f -> %.1f, HP %d)" % [sp_atk0, pw.stats.patk(), pw.stats.max_hp()])
	p.stats.level = 5
	check(pw.stats.level == 3, "a rise of the player's level alone does not raise it")
	pw.gain_pxp(100000)
	check(pw.stats.level == 5, "level 5 for the player: the partner catches up to 5")
	await clear()

	# ---------------- Pack Leader and Command damage ----------------
	var dummy := Stats.new(5, {"VIT": 0})
	var avg_t := 0.0
	var avg_b := 0.0
	var avg_c := 0.0
	var wolfstats := Stats.new(3, {"STR": 7, "VIT": 4, "AGI": 10})
	for i in 600:
		avg_t += Stats.roll(wolfstats, dummy, 1.0, "blunt")[0]
		avg_b += Stats.roll(wolfstats, dummy, 1.0 * 1.2, "blunt")[0]
		avg_c += Stats.roll(wolfstats, dummy, 1.0 * 1.2 * 1.3, "blunt")[0]
	p.stats.set_class("beast_lord")
	check(p.stats.has_passive("pack_leader") and p.stats.has_passive("beast_bond"), "a Beast Lord has Pack Leader and keeps Beast Bond")
	p.stats.set_class("tamer")
	check(avg_b / avg_t > 1.15 and avg_b / avg_t < 1.25 and avg_c / avg_b > 1.25 and avg_c / avg_b < 1.35, "Pack Leader +20%% and Command +30%% (x%.2f, x%.2f)" % [avg_b / avg_t, avg_c / avg_b])
	# the real thing: the partner's strike, with and without the passive
	p.stats.level = 5
	home_player()
	pw = await partner_of("wolf")
	var dum := spawn("goblin", base + Vector3(0, 0, -2.0), 0)
	dum.stats.base.VIT = 0
	dum.stats.hp = 1e9
	var sums := [0.0, 0.0]
	for pass_i in 2:
		p.stats.set_class("tamer" if pass_i == 0 else "beast_lord")
		for i in 150:
			dum.stats.hp = 1e9
			pw.foe = dum
			pw._ally_strike()
			sums[pass_i] += 1e9 - dum.stats.hp
	p.stats.set_class("tamer")
	check(sums[1] / sums[0] > 1.1 and sums[1] / sums[0] < 1.3, "the partner's blows with Pack Leader: x%.2f (expect ~1.2)" % (sums[1] / sums[0]))
	pw.cmd_t = 6.0
	var s3 := 0.0
	for i in 150:
		dum.stats.hp = 1e9
		pw._ally_strike()
		s3 += 1e9 - dum.stats.hp
	pw.cmd_t = 0.0
	check(s3 / sums[0] > 1.15 and s3 / sums[0] < 1.45, "with Command's 6 s: x%.2f (expect ~1.3)" % (s3 / sums[0]))
	dum.queue_free()
	await clear()

	# ---------------- follow, catch-up, standing still, not in front ----------------
	p.stats.level = 6
	home_player()
	await wait(0.3)
	pw = await partner_of("wolf")
	check(p.collision_mask & pw.collision_layer == 0 and pw.collision_mask & 1 == 1, "you pass through each other; it still collides with the world")
	await wait(0.5)
	p.yaw = run_yaw(base)
	Input.action_press("fwd")
	Input.action_press("sprint")
	await wait(3.2)
	var sprint_v: float = p.hspeed()
	await shot("08_following_run")
	var dist_run: float = pw.global_position.distance_to(p.global_position)
	Input.action_release("fwd")
	Input.action_release("sprint")
	await wait(2.5)
	var dpl: float = pw.global_position.distance_to(p.global_position)
	check(sprint_v > 7.0 and dist_run < 12.0, "it keeps up on a sprint (%.1f m behind, the player at %.1f m/s)" % [dist_run, sprint_v])
	check(dpl > 1.0 and dpl < 3.8, "it stands beside the player when they stop (%.1f m)" % dpl)
	var fwdv := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
	var rel: Vector3 = pw.global_position - p.global_position
	rel.y = 0.0
	check(fwdv.dot(rel.normalized()) < 0.5, "and it is not in front of the camera (dot %.2f)" % fwdv.dot(rel.normalized()))
	var spd := Vector3(pw.velocity.x, 0, pw.velocity.z).length()
	check(spd < 0.4, "it stands still when you do (speed %.2f)" % spd)
	# in view: standing, with the camera turning a little on the spot, and running
	var sc := screen_of(pw)
	check(sc.on and sc.cd > 90.0, "standing: it is on the screen and off the crosshair (%.0f px from the centre)" % sc.cd)
	await untilf(func(): return Vector2(pw.velocity.x, pw.velocity.z).length() < 0.3 and not pw.moving, 4.0)      # (settled after the sprint)
	var yaw0: float = p.yaw
	var path := 0.0
	var last_pp: Vector3 = pw.global_position
	for i in 24:
		p.yaw = yaw0 + sin(float(i) * 0.5) * 0.3
		await wait(0.08)
		path += pw.global_position.distance_to(last_pp)
		last_pp = pw.global_position
	check(path < 1.0, "the camera turning a little on the spot: it hardly moves (%.2f m)" % path)
	home_player()
	p.yaw = run_yaw(base)
	pw.warp_to_player(false)
	await wait(0.6)
	Input.action_press("fwd")
	await wait(3.0)
	var seen := 0
	var cross := 0
	var smax := 0.0
	for i in 20:
		await wait(0.1)
		var s2 := screen_of(pw)
		seen += 1 if s2.on else 0
		cross += 1 if (s2.on and s2.cd < 90.0) else 0
		smax = maxf(smax, p.hspeed())
	Input.action_release("fwd")
	check(smax > 5.5, "(the player really ran: %.1f m/s)" % smax)
	check(seen >= 18, "running for 3 s and on: it is on the screen (%d of 20 samples, running at %.1f m/s)" % [seen, smax])
	check(cross == 0, "and never on the crosshair")
	await wait(1.0)
	# a long way behind: brought back
	pw.global_position = p.global_position + Vector3(0, 0, 45)
	pw.global_position.y = World.height(pw.global_position.x, pw.global_position.z) + 0.3
	await wait(1.0)
	check(pw.global_position.distance_to(p.global_position) < 5.0, "more than 30 m away: it reappears beside the player (%.1f m)" % pw.global_position.distance_to(p.global_position))
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.9, pw.global_position + Vector3.UP * 0.9, 1)
	check(space.intersect_ray(q).is_empty(), "with no wall between it and the player")
	var q2 := PhysicsRayQueryParameters3D.create(pw.global_position + Vector3.UP * 0.5, pw.global_position + Vector3.DOWN * 1.0, 1)
	check(not space.intersect_ray(q2).is_empty(), "on ground")
	# fallen
	pw.global_position = Vector3(base.x, -8.0, base.z)
	await wait(1.0)
	check(pw.global_position.y > -1.0 and pw.global_position.distance_to(p.global_position) < 5.0, "fallen into the sea or a hole: it is brought back")
	# stuck
	pw.stuck_t = 3.1
	pw.global_position = p.global_position + Vector3(3, 0, 3)
	await wait(0.4)
	check(pw.stuck_t < 1.0, "stuck for 3 s: it is brought back (stuck_t reset)")
	await clear()

	# a flier keeps its height over the ground near the player
	p.stats.level = 6
	home_player()
	pw = await partner_of("bat")
	await wait(1.5)
	var gy := World.height(pw.global_position.x, pw.global_position.z)
	check(pw.global_position.y > gy + 1.0 and pw.global_position.y < gy + 4.0, "the bat hovers about 2 m over the ground by the player (%.1f over)" % (pw.global_position.y - gy))
	var hill := Vector2(-20.0, -116.0)                                       # the wolf camp: a different height from `home.y` (where it was tamed)
	p.global_position = ground(hill.x, hill.y)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	pw.global_position = p.global_position + Vector3(3, 2, 3)
	for k in 25:                                                             # (the wolves of the camp there would kill the player)
		p.stats.full()
		await wait(0.1)
	var gy2 := World.height(pw.global_position.x, pw.global_position.z)
	check(absf(pw.global_position.y - (gy2 + 2.2)) < 2.0 and pw.global_position.distance_to(p.global_position) < 8.0, "elsewhere too: over the ground there, not over its old home height (%.1f over)" % (pw.global_position.y - gy2))
	home_player()
	await clear()

	# ---------------- a slime keeps up; the bar and the name; the tell; the MP of a failed Tame ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("slime")
	p.yaw = run_yaw(base)
	Input.action_press("fwd")
	await wait(3.5)
	var slime_v: float = p.hspeed()
	var slime_d: float = pw.global_position.distance_to(p.global_position)
	var sl_on: bool = screen_of(pw).on
	Input.action_release("fwd")
	check(slime_v > 5.5 and slime_d < 5.0, "a slime partner keeps up with a normal run (%.1f m from the player, who ran at %.1f m/s)" % [slime_d, slime_v])
	check(sl_on, "and is on the screen")
	await clear()
	home_player()
	pw = await partner_of("wolf")
	pw.bar_t = 0.0
	pw.foe = null
	await wait(0.4)
	check(not pw.bar.visible, "no bar over the partner outside a fight")
	check(pw.name_lbl.visible and pw.name_lbl.font_size <= 28, "just its name, small (size %d)" % pw.name_lbl.font_size)
	pw.take_hit(4.0, false, pw.global_position + Vector3(1, 0, 0), "blunt", 0.0)
	await wait(0.3)
	check(pw.bar.visible and pw.name_lbl.font_size > 28, "just after it is hurt: the bar shows")
	await wait(4.3)
	check(not pw.bar.visible, "and goes again a few seconds later")
	pw.heal_frac(0.05)
	await wait(0.3)
	check(pw.bar.visible, "a heal shows it too")
	pw.bar_t = 0.0
	var fw := spawn("goblin", base + Vector3(0, 0, -9), 40)
	pw.foe = fw
	pw.foe_tick = 5.0
	await wait(0.3)
	check(pw.bar.visible, "in a fight the bar shows")
	pw.foe = null
	fw.queue_free()
	pw.bar_t = 4.0
	var cam := root.get_viewport().get_camera_3d()
	for d in [3.0, 6.0, 12.0]:
		pw.global_position = cam.global_position - cam.global_basis.z * d + Vector3.UP * 0.3
		pw.bar_t = 4.0
		await physics_frame
		await process_frame
		var gap: float = 999.0
		if pw.bar.visible and not cam.is_position_behind(pw.bar.global_position) and not cam.is_position_behind(pw.name_lbl.global_position):
			gap = cam.unproject_position(pw.bar.global_position).distance_to(cam.unproject_position(pw.name_lbl.global_position))
		check(gap < 50.0, "the name sits on the bar at %.0f m from the camera (%.0f px apart)" % [d, gap])
	await clear()
	# the "!" tell is the player's signal: only when the target is the player
	home_player()
	pw = await partner_of("wolf")
	pw.stats.base.VIT = 400
	pw.stats.full()
	var g1 := spawn("goblin", pw.global_position + Vector3(1.0, 0, 0), 40)
	g1.state = "chase"
	g1.aggro = true
	g1.ally_hit = true
	g1.foe_t = 4.0
	var tmax := 0
	var attacked := false
	for i in 50:
		await wait(0.06)
		p.stats.full()
		pw.stats.full()
		g1.foe_t = maxf(g1.foe_t, 3.0)
		tmax = maxi(tmax, tells())
		attacked = attacked or g1.atk_t >= 0.0
	check(attacked, "(the wild goblin attacked the partner)")
	check(tmax == 0, "attacking the partner: no '!' over it (%d seen)" % tmax)
	g1.ally_hit = false
	g1.foe_t = 0.0
	g1.global_position = p.global_position + Vector3(0, 0, -1.3)
	g1.atk_cd = 0.0
	tmax = 0
	for i in 50:
		await wait(0.06)
		p.stats.full()
		g1.ally_hit = false
		g1.foe_t = 0.0
		tmax = maxi(tmax, tells())
	check(tmax >= 1, "attacking the player: the '!' shows (%d seen)" % tmax)
	await clear()
	# a Tame that breaks off gives the MP back
	p.stats.level = 6
	home_player()
	var wk := weak("wolf", 4.0, 0.2)
	p.lock_target = wk
	p.art_cd.erase("tame")
	p.stats.mp = p.stats.max_mp()
	var mp_full: float = p.stats.mp
	listen(true)
	p._use_art(1)
	await wait(0.4)
	check(p.cast.size() > 0 and p.stats.mp < mp_full - 10.0, "(the cast started and cost its MP)")
	p.lock_target = null
	wk.queue_free()                                                         # the target is gone before the cast ends
	await wait(1.6)
	check(p.partner == null and p.stats.mp >= mp_full - 1.0, "it got away: the 15 MP come back (%.1f of %.1f)" % [p.stats.mp, mp_full])
	listen(false)
	p.lock_target = null
	await clear()

	# ---------------- save and load, an older save ----------------
	p.stats.level = 7
	home_player()
	pw = await partner_of("goblin")
	pw.gain_pxp(300)
	pw.stats.hp = pw.stats.max_hp() * 0.6
	var lv: int = pw.stats.level
	var xpv: int = pw.stats.xp
	var hpv: float = pw.stats.hp
	var seedv: int = pw.seed_v
	var ok := SaveGame.save(p)
	check(ok and SaveGame.PATH.contains("/test/") and SaveGame.VERSION >= 8, "saved under user://test/ (version %d)" % SaveGame.VERSION)
	var raw := FileAccess.get_file_as_string(SaveGame.PATH)
	var d: Dictionary = JSON.parse_string(raw)
	check(d.has("partner") and d.partner.kind == "goblin" and int(d.partner.level) == lv and int(d.partner.seed) == seedv, "the file has the partner: kind, level, xp, hp, seed (%s)" % JSON.stringify(d.partner))
	await clear()
	check(p.partner == null, "(the partner is gone from the world)")
	check(SaveGame.load_into(p), "load")
	await wait(0.4)
	check(Tamer.valid(p.partner) and p.partner.kind == "goblin" and int(p.partner.stats.level) == lv and int(p.partner.stats.xp) == xpv, "loaded: a goblin of level %d and %d XP is back" % [lv, xpv])
	check(absf(p.partner.stats.hp - hpv) < 1.0 and p.partner.seed_v == seedv and p.partner.global_position.distance_to(p.global_position) < 6.0, "with its HP (%d), its look (seed) and beside the player" % p.partner.stats.hp)
	# fainted partner saved
	p.partner.take_hit(p.partner.stats.max_hp() * 5.0, false, base, "blunt", 3.0)
	await wait(0.3)
	p.partner.faint_t = 12.0
	SaveGame.save(p)
	await clear()
	SaveGame.load_into(p)
	await wait(0.5)
	check(Tamer.valid(p.partner) and p.partner.fainted and p.partner.faint_t >= 12.0 and p.partner.faint_t < 14.0, "a partner saved while fainted loads fainted, the timer kept (%.1f s)" % p.partner.faint_t)
	await clear()
	# an older save (version 7, no partner key)
	d = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	d.erase("partner")
	d["version"] = 7
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	check(SaveGame.load_into(p), "an older save (version 7) loads")
	await wait(0.6)
	check(p.partner == null and p.partner_data.is_empty() and get_nodes_in_group("allies").is_empty(), "...without a partner")

	# ---------------- changing class ----------------
	p.stats.level = 7
	home_player()
	pw = await partner_of("wolf")
	var pid: int = pw.get_instance_id()
	p.stats.set_class("swordsman")
	p.equip_class()
	await wait(0.5)
	check(not p.partner_data.is_empty() and not Tamer.valid(p.partner) and get_nodes_in_group("allies").is_empty(), "to a Swordsman: the partner rests (out of the world, kept in the data)")
	check(p.partner_view().is_empty(), "and no partner frame")
	SaveGame.save(p)
	check(JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH)).partner.kind == "wolf", "a resting partner is kept in the save")
	p.stats.set_class("tamer")
	p.equip_class()
	await wait(0.6)
	check(Tamer.valid(p.partner) and p.partner.kind == "wolf" and p.partner.stats.level == p.partner_data.level, "back to a Tamer: the wolf is back at its level")
	for c in ["beast_lord", "summoner"]:
		p.stats.set_class(c)
		p.equip_class()
		await wait(0.5)
		check(Tamer.valid(p.partner) and p.partner.is_in_group("allies"), "%s keeps the partner" % c)
	p.stats.set_class("tamer")
	p.equip_class()
	await wait(0.4)
	await clear()

	# ---------------- a building ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("wolf")
	var I = main.interior_node
	I.enter("guild")
	await wait(1.2)
	check(I.inside == "guild" and not pw.visible, "inside a building: the partner waits outside, out of sight")
	check(Tamer.valid(p.partner), "it is not lost")
	I.leave()
	await wait(1.4)
	check(I.inside == "" and pw.visible and pw.global_position.distance_to(p.global_position) < 6.0, "coming out: it stands beside the player (%.1f m)" % pw.global_position.distance_to(p.global_position))
	await clear()

	# ---------------- dying ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("wolf")
	pw.stats.hp = 5.0
	p.stats.hp = 1.0
	p._die()
	await wait(4.0)
	check(p.is_alive() and Tamer.valid(p.partner) and not p.partner.fainted and p.partner.stats.hp >= p.partner.stats.max_hp() - 1.0 and p.partner.global_position.distance_to(p.global_position) < 6.0, "after dying and waking up the partner comes along, healed (%d/%d)" % [p.partner.stats.hp, p.partner.stats.max_hp()])
	await clear()

	# ---------------- HUD ----------------
	p.stats.level = 6
	home_player()
	pw = await partner_of("wolf")
	await wait(0.8)
	var hud = main.hud_node
	check(hud.partner_shown and hud.partner_rect.size.x > 100.0, "the HUD shows a partner frame at 1280x720 (%s)" % hud.partner_rect)
	var pr: Rect2 = hud._frame_geo(hud.ui.size).pr
	check(not hud.partner_rect.intersects(pr) and hud.partner_rect.position.x >= 0.0 and hud.partner_rect.end.y <= pr.position.y + 0.5, "it overlaps nothing of the player's frame")
	var tagged := false
	for m in hud.marks:
		if m.id == "partner":
			tagged = true
	check(tagged, "the minimap has a partner badge")
	await shot("09_hud_1280")
	p.stats.set_class("swordsman")
	p.equip_class()
	await wait(0.4)
	check(not hud.partner_shown, "no frame when the class is outside the Tamer line")
	p.stats.set_class("tamer")
	p.equip_class()
	await wait(0.5)

	# ---------------- the balance numbers (printed) ----------------
	print("BALANCE  partner against a same-level Tamer (whip, no free stat points), both vs a defender with 4 VIT")
	var defd := Stats.new(1, {"VIT": 4})
	for kind in ["slime", "wolf", "goblin"]:
		for L in [3, 6, 10]:
			var spec: Dictionary = Monster.KINDS[kind]
			var ps := Stats.new(L, Tamer.base_stats(spec, L))
			var ts := Stats.new(L, {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4 + L - 1, "LUK": 4 + 2 * (L - 1)})
			ts.cls = "tamer"
			ts.weapon_kind = "whip"
			var pd := 0.0
			var td := 0.0
			var cmult := [1.0, 1.1, 1.25, 2.0]
			var n := 800
			for i in n:
				pd += Stats.roll(ps, defd, float(spec.mult), "blunt")[0]
				for k in 4:
					td += Stats.roll(ts, defd, cmult[k], "blunt")[0] / 4.0
			pd /= n
			td /= n
			var p_dps := pd / 1.35                                        # one blow every 1.1 to 1.6 s
			var t_dps := td * 4.0 / 2.02                                  # the light combo: 4 blows in 2.02 s
			print("BALANCE  %-7s L%-2d  hit %5.1f  dps %5.1f   Tamer dps %5.1f   partner adds %3.0f%%   HP %3d" % [kind, L, pd, p_dps, t_dps, p_dps / t_dps * 100.0, int(ps.max_hp())])

	print("tamertest: %d failures" % fails)
	quit(1 if fails > 0 else 0)
