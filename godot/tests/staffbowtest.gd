extends SceneTree
# Windowed, real keys: casters cast from the weapon, archers fight with the bow.
# (a) a Mage's bolt leaves within 0.25 m of the staff's head, well away from the hand, and still hits what the crosshair is on;
# (b) the Acolyte casts from its mace, the Monk (fists) from the hand; (c) an archer holds a bow and no dagger (any class line),
# LMB (key F here) looses arrows for no stamina and holding it looses nothing until the release; (d) V is the bow strike and hurts a slime 1.5 m away;
# (e) B is the camera view (and V is not), an old settings file with view on V is migrated; (f) a Swordsman keeps the combo, V does nothing.
# Screenshots (side and 3/4 views) go to <dir>. Run: godot --path godot -s res://tests/staffbowtest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const Classes := preload("res://scripts/classes.gd")
var out := "user://staffbow"
var fails := 0
var main: Node
var p
var side: Camera3D
var game_cam: Camera3D
var base := Vector3.ZERO
var spawned: Array = []                 # projectiles that appeared, with where they started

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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.06)
	key(k, false)

func spawn(kind: String, at: Vector3, vit := 400) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "idle"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func look(pt: Vector3) -> void:
	for i in 4:
		var cam := root.get_viewport().get_camera_3d()
		var d: Vector3 = pt - cam.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await wait(0.12)

func ready_up(cls: String) -> void:
	await clear()
	game_cam.make_current()
	p.stats.set_class(cls)
	p.eq.clear()                      # start each class from its own starter gear (a kept staff would make the Monk a caster)
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.art_cd.clear()
	p.combat_t = 8.0
	await wait(0.5)

# a camera beside the player: `off` is right / up / forward-of-the-player, `at` what it looks at (same axes), facing -Z
func cam_at(off: Vector3, at: Vector3, fov := 55.0) -> void:
	side.fov = fov
	side.global_position = p.global_position + Vector3(off.x, off.y, -off.z)
	side.look_at(p.global_position + Vector3(at.x, at.y, -at.z), Vector3.UP)
	side.make_current()
	var fw: Vector3 = p.rig.global_basis * Vector3(0, 0, -1)
	print("cam at %s, player %s yaw %.2f, body faces %s, camera is %.2f ahead of the body" % [side.global_position, p.global_position, p.yaw, fw, (side.global_position - p.global_position).dot(fw)])

func on_child(n: Node) -> void:
	if n.get("kind") != null and n.has_method("launch"):          # a projectile: note its kind and where it was launched from (once launch has run)
		(func():
			if is_instance_valid(n):
				spawned.append({"kind": n.kind, "start": n.global_position})).call_deferred()

# the highest point of the staff model, found on its own from the meshes' world corners (not through the game's tip code)
func staff_head() -> Vector3:
	var m: Node3D = p.rig.sword_model
	var axis := m.global_basis.y.normalized()
	var best := -1e9
	var pt := Vector3.ZERO
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (mi as MeshInstance3D).get_aabb()
		for i in 8:
			var w: Vector3 = (mi as MeshInstance3D).global_transform * bb.get_endpoint(i)
			if w.dot(axis) > best:
				best = w.dot(axis)
				pt = w
	return pt

func hand_pos() -> Vector3:
	var sk: Skeleton3D = p.rig.skel
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin

# LMB down until the string is fully drawn (an arrow flies only from a full draw); the caller releases. Bounded in frames.
func draw_full() -> void:
	key(KEY_F, true)
	for i in 300:
		await physics_frame
		if p.atk_kind == "shot" and p.atk_t >= 0.85:
			return

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	base = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	game_cam = root.get_viewport().get_camera_3d()
	side = Camera3D.new()
	main.add_child(side)
	main.child_entered_tree.connect(on_child)
	# ---- (a) the Mage: the bolt leaves the staff's head ----
	await ready_up("mage")
	check(p.rig.sword_model != null and p.weapon_model == "staff", "the Mage holds a staff")
	var sl0 := spawn("slime", base + Vector3(-1.6, 0, -7.0))                   # first: the reticle alone (no lock-on) still finds it
	await look(sl0.global_position + Vector3.UP * 0.4)
	var hr0: float = sl0.stats.hp
	await tap(KEY_1)
	await wait(1.0)
	check(sl0.stats.hp < hr0, "a bolt from the staff hits the slime the reticle is on (no lock-on)")
	await ready_up("mage")
	var sl := spawn("slime", base + Vector3(1.4, 0, -7.0))
	await look(sl.global_position + Vector3.UP * 0.4)
	var h0: float = sl.stats.hp
	p.lock_target = sl                                         # the side camera is the current one when the key is pressed: lock on
	spawned.clear()
	cam_at(Vector3(3.0, 1.5, 0.3), Vector3(0, 1.4, 0.8))
	await tap(KEY_1)
	await wait(0.1)
	await shot("mage_side_a")
	await wait(0.12)
	var tip: Vector3 = p.last_cast_from
	var head := staff_head()
	var hand := hand_pos()
	print("bolt from %s, staff head %s (%.2f m), hand %s (%.2f m)" % [tip, head, tip.distance_to(head), hand, tip.distance_to(hand)])
	check(tip != Vector3.INF and tip.distance_to(head) < 0.25, "the Fire Bolt leaves within 0.25 m of the staff's head")
	check(tip.distance_to(hand) > 0.3, "...and not from the hand (%.2f m away)" % tip.distance_to(hand))
	check(tip.y > p.global_position.y + 1.3, "the staff's head is raised (%.2f m up)" % (tip.y - p.global_position.y))
	await wait(0.05)
	var pr = null
	for s in spawned:
		if s.kind == "fire":
			pr = s
	check(pr != null and (pr.start as Vector3).distance_to(tip) < 0.25, "the bolt itself starts at the staff's head")
	await shot("mage_side_b")
	await wait(1.0)
	print("slime %d -> %d, aim_mon %s, target %s, bolt %s" % [h0, sl.stats.hp, p.aim_mon, p.atk_target, pr])
	check(sl.stats.hp < h0, "the bolt from the staff hits the locked-on slime")
	# 3/4 view from the front right
	await ready_up("mage")
	var sl2 := spawn("slime", base + Vector3(0, 0, -7.0))
	await look(sl2.global_position + Vector3.UP * 0.4)
	p.lock_target = sl2                                        # the side cameras are not where the player aims: lock on
	p.art_cd.clear()
	cam_at(Vector3(2.2, 1.7, 2.6), Vector3(0, 1.4, 0.0), 50.0)
	await tap(KEY_1)
	await wait(0.17)
	await shot("mage_34_a")
	await wait(0.1)
	await shot("mage_34_b")
	await wait(1.2)
	p.art_cd.clear()
	cam_at(Vector3(-2.4, 1.6, 2.0), Vector3(0, 1.5, 0.4), 50.0)         # the same from the other side
	await tap(KEY_2)
	await wait(0.2)
	await shot("mage_34_ice")
	await wait(1.0)
	# ---- (b) Acolyte: its mace; Monk: the hand ----
	await ready_up("acolyte")
	var sl3 := spawn("slime", base + Vector3(0, 0, -6.0))
	await look(sl3.global_position + Vector3.UP * 0.4)
	p.lock_target = sl3
	cam_at(Vector3(2.6, 1.5, 1.8), Vector3(0, 1.4, 0.2), 50.0)
	await tap(KEY_3)                                           # Holy Smite
	await wait(0.2)
	var atip: Vector3 = p.rig.cast_tip()
	check(atip != Vector3.INF and atip.distance_to(hand_pos()) > 0.4, "the Acolyte casts from the head of its mace (%.2f m from the hand)" % atip.distance_to(hand_pos()))
	await shot("acolyte_a")
	await wait(0.15)
	await shot("acolyte_b")
	await wait(1.2)
	await ready_up("monk")
	check(p.rig.cast_tip() == Vector3.INF, "the Monk has no casting weapon: spells come from the hand")
	# ---- (c) archers hold a bow, no dagger ----
	for cls in ["archer", "hunter", "bard"]:
		var info: Dictionary = Classes.info(cls)
		var g: Array = Classes.gear(cls)
		check(not info.weapons.has("dagger") and g[0] != "dagger" and g[1] != "dagger" and g[2] != "dagger" and Classes.is_bow(g[0]), "%s: a bow, no dagger (%s)" % [cls, str(g)])
	for cls in ["warden", "skald"]:
		check(not Classes.info(cls).weapons.has("dagger"), "%s: no dagger either" % cls)
	for cls in ["thief", "rogue", "assassin"]:
		check(Classes.info(cls).weapons.has("dagger"), "%s keeps its dagger" % cls)
	await ready_up("archer")
	p.weapon_model = "dagger"                                  # what an old save of an archer left in the hands
	p.stats.weapon_kind = "dagger"
	p.equip_class()
	await wait(0.4)
	check(p.stats.weapon_kind == "bow" and p.weapon_model == "" and p.offhand_model == "bow_wooden", "an old save's archer ends up with the bow in hand")
	# LMB: an arrow, no stamina
	var sl4 := spawn("slime", base + Vector3(-1.0, 0, -7.0))
	await look(sl4.global_position + Vector3.UP * 0.4)
	p.lock_target = null
	var hq: float = sl4.stats.hp
	var hp4: float
	await draw_full()                                          # first with the game camera: the reticle is on the slime
	key(KEY_F, false)
	await wait(1.0)
	check(sl4.stats.hp < hq, "an arrow hits the slime the reticle is on (no lock-on)")
	p.lock_target = sl4
	p.stats.sp = 50.0
	spawned.clear()
	hp4 = sl4.stats.hp
	cam_at(Vector3(3.0, 1.4, 0.4), Vector3(0, 1.3, 0.5), 52.0)
	key(KEY_F, true)
	await wait(0.4)
	print("after F: atk_kind %s atk_t %.2f sp %.1f spawned %d lock %s" % [p.atk_kind, p.atk_t, p.stats.sp, spawned.size(), p.lock_target])
	await shot("archer_draw")
	await draw_full()
	key(KEY_F, false)
	await wait(0.05)
	await shot("archer_release_a")
	await wait(0.08)
	await shot("archer_release_b")
	await wait(0.2)
	var arrows := 0
	for s in spawned:
		if s.kind == "arrow":
			arrows += 1
	check(arrows == 1, "LMB looses one arrow (%d)" % arrows)
	check(p.stats.sp >= 50.0, "...for no stamina (sp %.1f)" % p.stats.sp)
	await wait(0.8)
	check(sl4.stats.hp < hp4, "the arrow hits the locked-on slime")
	# held: the string stays drawn, one arrow on the release
	sl4.set_physics_process(false)                             # a bite would flinch the draw away
	spawned.clear()
	key(KEY_F, true)
	await wait(1.6)
	arrows = 0
	for s in spawned:
		if s.kind == "arrow":
			arrows += 1
	check(arrows == 0, "holding LMB looses nothing (%d arrows in 1.6 s)" % arrows)
	key(KEY_F, false)
	await wait(0.4)
	arrows = 0
	for s in spawned:
		if s.kind == "arrow":
			arrows += 1
	check(arrows == 1, "the release looses one (%d)" % arrows)
	check(p.stats.sp >= 50.0, "...still no stamina spent")
	await wait(0.6)
	# Charged Shot still works on 1
	await ready_up("archer")
	var sl5 := spawn("slime", base + Vector3(0, 0, -7.0))
	await look(sl5.global_position + Vector3.UP * 0.4)
	var h5: float = sl5.stats.hp
	await tap(KEY_1)
	await wait(1.4)
	check(sl5.stats.hp < h5, "Charged Shot (1) still hits")
	# ---- (d) V: the bow strike ----
	await ready_up("archer")
	var sl6 := spawn("slime", base + Vector3(0, 0, -1.5))
	sl6.set_physics_process(false)
	await look(sl6.global_position + Vector3.UP * 0.4)
	p.lock_target = sl6
	var h6: float = sl6.stats.hp
	var first0: bool = main.cam_node.first
	cam_at(Vector3(2.6, 1.3, 0.0), Vector3(0, 1.1, -0.6), 52.0)
	await tap(KEY_V)
	await wait(0.1)
	await shot("bowstrike_a")
	await wait(0.1)
	await shot("bowstrike_b")
	await wait(0.4)
	print("bow strike: slime %d -> %d, atk_kind %s" % [h6, sl6.stats.hp, p.atk_kind])
	check(sl6.stats.hp < h6, "V swings the bow and hurts a slime 1.5 m away")
	check(main.cam_node.first == first0, "V does not change the camera view")
	game_cam.make_current()
	# ---- (e) B is the camera view ----
	await tap(KEY_B)
	await wait(0.2)
	check(main.cam_node.first != first0, "B toggles the camera view")
	await tap(KEY_B)
	await wait(0.2)
	check(main.cam_node.first == first0, "B toggles it back")
	var seen := {}
	var dup := ""
	for k in S.keys:
		if seen.has(S.keys[k]):
			dup = "%s and %s" % [k, seen[S.keys[k]]]
		seen[S.keys[k]] = k
	check(dup == "", "no two actions share a key by default %s" % dup)
	check(S.keys.view == KEY_B and S.keys.bow_strike == KEY_V, "defaults: view on B, bow strike on V")
	# an old settings file (view on V, no bow_strike) is migrated
	check(S.PATH.begins_with("user://test/"), "tests use their own settings file")
	var cf := ConfigFile.new()
	for a in S.ACTIONS:
		if a[0] != "bow_strike":
			cf.set_value("keys", a[0], KEY_V if a[0] == "view" else a[2])
	cf.save(S.PATH)
	S.load_file()
	check(S.keys.view == KEY_B and S.keys.bow_strike == KEY_V and S.clash("view", S.keys.view) == "", "an old settings file with the view on V loads with the view on B")
	S.defaults()
	S.save_file()
	S.apply_keys()
	# ---- (f) a Swordsman keeps the combo; V does nothing ----
	await ready_up("swordsman")
	var sl7 := spawn("slime", base + Vector3(0, 0, -1.5))
	sl7.set_physics_process(false)
	await look(sl7.global_position + Vector3.UP * 0.4)
	await tap(KEY_V)
	await wait(0.1)
	print("swordsman after V: atk_kind %s atk_t %.2f" % [p.atk_kind, p.atk_t])
	check(p.atk_t < 0.0, "V does nothing for a Swordsman")
	var sp7: float = p.stats.sp
	await tap(KEY_F)
	await wait(0.1)
	check(p.atk_kind == "light" and p.stats.sp < sp7, "LMB is still the sword combo for a Swordsman")
	print("staff and bow test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
