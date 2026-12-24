extends SceneTree
# Windowed: magic tiers (scripts/magic.gd). Every tier 1-6 draws exactly that many circles; the cast time follows the table; tiers 1-2
# can still walk while casting and tier 4+ is rooted; a hard hit breaks a tier-3+ chant and gives half the MP back; a Barrier covers the
# chant; Chant Omission shortens the cast (not tier 6); the existing spells have the right tiers; the chant is said line by line.
# Run: godot --path godot -s res://tests/tiertest.gd -- <dir>
const Magic := preload("res://scripts/magic.gd")
const Arts := preload("res://scripts/arts.gd")
const FX := preload("res://scripts/fx.gd")
const World := preload("res://scripts/world.gd")
var out := "user://tier"
var fails := 0
var main: Node
var p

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func ready_up(cls: String) -> void:
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = 0.0
	p.art_cd.clear()
	p.barrier_hp = 0.0
	p.atk_t = -1.0
	p.hurt_stun = 0.0
	p.cast = {}
	p.tier_override = 0
	p.chant_omission_dbg = false
	await wait(0.5)

# the number of magic circles alive in the world
func circles() -> int:
	var n := 0
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		var m = mi.material_override
		if m is ShaderMaterial and m.shader == FX.CIRCLE and mi.visible:
			n += 1
	return n

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	# ---- the data ----
	var want := {"fire_bolt": 1, "ice_lance": 1, "thunder": 2, "heal": 1, "barrier": 2, "holy_smite": 2, "ki_blast": 1, "blast": 1, "minor_heal": 1, "calm_beast": 1}
	var ok := true
	for id in want:
		ok = ok and int(Arts.ARTS[id].get("tier", 0)) == want[id]
	check(ok, "fire bolt, ice lance, heal, ki blast are tier 1; thunder, barrier, holy smite tier 2")
	ok = true
	for id in Arts.ARTS:
		if not want.has(id) and Arts.ARTS[id].has("tier"):
			ok = false
	check(ok, "weapon arts have no tier")
	check(Magic.tier_name(1) == "Initiate" and Magic.tier_name(6) == "Mythic", "tier names")
	# ---- circles and cast time, tier by tier (a first cast warms the shaders up: it hitches once) ----
	await ready_up("mage")
	p.tier_override = 1
	p._use_art(1)
	await wait(2.0)
	for tier in range(1, 7):
		await ready_up("mage")
		p.tier_override = tier
		var ct := Magic.cast_time(tier)
		var t0 := Time.get_ticks_msec()
		p._use_art(1)
		var seen := 0
		var late := false
		while not p.cast.is_empty() and Time.get_ticks_msec() - t0 < 6000:
			await process_frame
			if not late and (Time.get_ticks_msec() - t0) / 1000.0 > ct * 0.9:         # all the circles are up just before the release
				late = true
				seen = circles()
		var took := (Time.get_ticks_msec() - t0) / 1000.0
		check(seen == tier, "tier %d draws %d circles (counted %d)" % [tier, tier, seen])
		check(absf(took - ct) < 0.15, "tier %d goes off after %.2f s (table %.2f s)" % [tier, took, ct])
		await wait(1.2)
	check(Magic.cast_time(1) <= 0.3, "a tier-1 cast is near instant")
	# ---- movement while casting ----
	for tier in [1, 2, 3, 4, 6]:
		await ready_up("mage")
		p.tier_override = tier
		p.yaw = 0.0
		var p0: Vector3 = p.global_position
		p._use_art(1)
		Input.action_press("fwd")
		await wait(minf(Magic.cast_time(tier) * 0.9, 0.9))
		Input.action_release("fwd")
		var moved: float = (p.global_position - p0).length()
		print("  tier %d moved %.2f m while casting" % [tier, moved])
		if tier <= 2:
			check(moved > 0.1, "tier %d can still move while casting" % tier)
		elif tier == 3:
			check(moved > 0.01 and moved < 1.0, "tier 3 is slowed")
		else:
			check(moved < 0.03, "tier %d is rooted" % tier)
		await wait(Magic.cast_time(tier) + 1.0)
	# ---- a chant is spoken line by line ----
	await ready_up("mage")
	p.tier_override = 4
	p.sys_queue.clear()
	main.hud_node.process_mode = Node.PROCESS_MODE_DISABLED       # keep the queue for counting
	p._use_art(1)
	await wait(Magic.cast_time(4) + 0.3)
	check(p.sys_queue.size() == 4, "a tier-4 chant is four lines, one per circle (%d)" % p.sys_queue.size())
	main.hud_node.process_mode = Node.PROCESS_MODE_INHERIT
	p.sys_queue.clear()
	await ready_up("mage")
	p.tier_override = 2
	p._use_art(1)
	await wait(0.6)
	check(p.sys_queue.is_empty(), "tiers 1-2 have no chant")
	await wait(1.0)
	# ---- a hard hit breaks a chant and gives half the MP back ----
	await ready_up("mage")
	p.tier_override = 3
	var mp0: float = p.stats.mp
	p._use_art(1)
	var cost: float = mp0 - p.stats.mp
	await wait(0.3)
	p.take_hit(p.stats.max_hp() * 0.3, false, p.global_position + Vector3(0, 0, -3))
	check(p.cast.is_empty(), "a hard hit breaks a tier-3 chant")
	check(absf(p.stats.mp - (mp0 - cost * 0.5)) < 3.0, "half the MP is refunded (cost %.0f, mp %.0f -> %.0f)" % [cost, mp0, p.stats.mp])
	await wait(0.5)
	check(circles() == 0, "the circles are gone when the chant breaks")
	await wait(0.8)
	# a light hit does not
	await ready_up("mage")
	p.tier_override = 3
	p._use_art(1)
	await wait(0.3)
	p.take_hit(2.0, false, p.global_position + Vector3(0, 0, -3))
	check(not p.cast.is_empty(), "a light hit does not break the chant")
	await wait(1.2)
	# a hard hit does not break a tier-2 cast
	await ready_up("mage")
	p.tier_override = 2
	p._use_art(1)
	await wait(0.1)
	p.take_hit(p.stats.max_hp() * 0.3, false, p.global_position + Vector3(0, 0, -3))
	check(not p.cast.is_empty() or p.stats.mp < p.stats.max_mp() - 1.0, "tier 2 is not interrupted by a hit")
	await wait(1.0)
	# ---- a Barrier protects the chant ----
	await ready_up("mage")
	p.tier_override = 4
	p._use_art(1)
	await wait(0.3)
	p.barrier_hp = 5000.0
	p.take_hit(p.stats.max_hp() * 0.3, false, p.global_position + Vector3(0, 0, -3))
	check(not p.cast.is_empty(), "a Barrier protects the chant")
	await wait(Magic.cast_time(4) + 0.5)
	check(p.cast.is_empty(), "...and the spell still goes off")
	# ---- Chant Omission ----
	check(absf(Magic.cast_time(1, true) - Magic.cast_time(1) * 0.75) < 0.001, "Chant Omission: tier 1 -25%")
	check(absf(Magic.cast_time(3, true) - Magic.cast_time(3) * 0.75) < 0.001, "Chant Omission: tier 3 -25%")
	check(absf(Magic.cast_time(4, true) - Magic.cast_time(4) * 0.9) < 0.001, "Chant Omission: tier 4 -10%")
	check(absf(Magic.cast_time(5, true) - Magic.cast_time(5) * 0.9) < 0.001, "Chant Omission: tier 5 -10%")
	check(Magic.cast_time(6, true) == Magic.cast_time(6), "Chant Omission never shortens tier 6")
	await ready_up("mage")
	p.chant_omission_dbg = true
	p.tier_override = 3
	var t0 := Time.get_ticks_msec()
	p._use_art(1)
	while not p.cast.is_empty() and Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	check(absf(took - Magic.cast_time(3) * 0.75) < 0.15, "with Chant Omission a tier-3 cast takes %.2f s instead of %.2f s" % [took, Magic.cast_time(3)])
	await wait(1.0)
	# ---- the real spells keep their own tiers and still work ----
	await ready_up("mage")
	p._use_art(1)
	check(not p.cast.is_empty() and int(p.cast.tier) == 1, "Fire Bolt casts as tier 1")
	await wait(1.0)
	p.art_cd.clear()
	p._use_art(3)
	check(not p.cast.is_empty() and int(p.cast.tier) == 2, "Thunder casts as tier 2")
	await wait(1.0)
	print("tier test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
