extends SceneTree
# Windowed: the goblin is our own model on the humanoid rig (tools/blender/make_goblin.py), with a hunch laid over the clips.
# (a) the new model loads, one surface for the body and one for the weapon, under 10k triangles and 1 MB; (b) every clip the goblin
# uses exists and every track finds its bone; the hunch bends the spine and knees; (c) it chases and hits the player, and the swing's
# blow lands in the attack clip at the moment the damage does; (d) it takes damage, staggers and dies, XP and money unchanged;
# (e) goblins differ a little (size, skin shade, club or knife); (f) lock-on aims at its body, which is where the model is.
# Run: godot --path godot -s res://tests/goblintest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://goblin"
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

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func spawn(kind: String, at: Vector3, seed := 400, vit := 60) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, seed)
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

func ready_up() -> void:
	await clear()
	p.stats.set_class("swordsman")
	p.equip_class()
	p.stats.base.VIT = 80
	p.stats.full()
	p.lock_target = null
	p.global_position = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	p.velocity = Vector3.ZERO
	await wait(0.4)

func tris_of(n: Node) -> int:
	var t := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			t += (idx.size() if idx != null and idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t

func surfaces_of(n: Node) -> int:
	var c := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		c += (mi as MeshInstance3D).mesh.get_surface_count()
	return c

func bone_world(g: Node3D, b: String) -> Vector3:
	return g.skel.global_transform * g.skel.get_bone_global_pose(g.skel.find_bone(b)).origin

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	var hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	# ---- (a) the model ----
	await ready_up()
	var g := spawn("goblin", base + Vector3(0, 0, -40.0))
	g.state = "wander"
	g.wait = 99.0
	await wait(0.8)
	check(g.spec.model == "goblin" and g.skel != null, "the goblin uses the new model on the humanoid rig")
	var size := FileAccess.get_file_as_bytes("res://assets/monsters/goblin.glb").size()
	check(size < 1000000, "goblin.glb is %d KB (under 1 MB)" % (size / 1024))
	check(tris_of(g.model) < 10000, "%d triangles for one goblin (under 10k)" % tris_of(g.model))
	check(surfaces_of(g.model) == 1, "one goblin = %d surface (body and weapon in one mesh)" % surfaces_of(g.model))
	var weapons: Array = g.model.find_children("Goblin_*", "MeshInstance3D", true, false)
	check(weapons.size() == 1, "exactly one goblin mesh is kept (%s)" % (weapons[0].name if weapons.size() > 0 else "none"))
	var mat = (g.model.find_children("Goblin_*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_surface_override_material(0)
	check(mat is ShaderMaterial and mat.get_shader_parameter("use_vcol") == true and mat.next_pass != null, "toon vertex-colour material with the ink outline")
	var ab := AABB()
	var first := true
	for mi in g.model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	var hgt: float = ab.size.y * g.model.scale.y
	check(hgt > 1.1 and hgt < 1.6 and absf(hgt / (float(g.spec.model_h) * g.size_var) - 1.0) < 0.03, "model %.2f m tall at rest (this one %.0f%%), bent to stand about %.2f m" % [hgt, g.size_var * 100.0, g.spec.h])
	# ---- (b) clips and posture ----
	var all_ok := true
	for role in ["idle", "walk", "run", "attack", "hit", "death"]:
		var nm: String = g.clips.get(role, "")
		if nm == "" or not g.ap.has_animation(nm):
			all_ok = false
			print("  missing clip for ", role)
			continue
		var an: Animation = g.ap.get_animation(nm)
		var bad := 0
		for i in an.get_track_count():
			var tp := an.track_get_path(i)
			if g.model.get_node_or_null(NodePath(str(tp).get_slice(":", 0))) == null or g.skel.find_bone(str(tp.get_subname(0))) < 0:
				bad += 1
		if bad > 0:
			all_ok = false
			print("  %s (%s): %d tracks do not resolve" % [role, nm, bad])
	check(all_ok, "idle, walk, run, attack, hit and death clips exist and every track finds its bone")
	g._anim("idle", 1.0, true)
	await wait(0.6)
	var hips_y: float = bone_world(g, "Hips").y - g.global_position.y
	var rest_y: float = g.skel.global_transform.basis.get_scale().y * g.skel.get_bone_rest(g.skel.find_bone("Hips")).origin.y
	var head_fwd: float = (bone_world(g, "Head") - bone_world(g, "Hips")).dot(g.global_transform.basis.z)
	var pitch := rad_to_deg(atan2((bone_world(g, "Neck") - bone_world(g, "Hips")).dot(g.global_transform.basis.z), (bone_world(g, "Neck") - bone_world(g, "Hips")).y))
	print("hunch: hips %.3f m (rest %.3f), head %.2f m ahead of the hips, spine leaning %.0f deg" % [hips_y, rest_y, head_fwd, pitch])
	check(pitch > 12.0, "the spine is bent forward (%.0f deg)" % pitch)
	check(head_fwd > 0.12, "the head is pushed forward (%.2f m ahead of the hips)" % head_fwd)
	check(hips_y < rest_y - 0.01, "the knees are bent: hips %.0f cm lower than standing" % ((rest_y - hips_y) * 100.0))
	var foot_low := minf(bone_world(g, "LeftFoot").y, bone_world(g, "RightFoot").y) - g.global_position.y
	check(foot_low > -0.05 and foot_low < 0.18, "the feet stay on the ground (lowest foot bone %.2f m above it)" % foot_low)
	# ---- (c) it chases and hits the player; the blow lands in the clip at the moment of damage ----
	await ready_up()
	g = spawn("goblin", base + Vector3(0, 0, -9.0), 777)
	g.state = "chase"
	g.aggro = true
	var hp0: float = p.stats.hp
	var t0 := Time.get_ticks_msec()
	var started := -1.0
	var land_pos := -1.0
	var land_clip := ""
	var seen_attack_clip := false
	var hit_ms := -1.0
	var moved := false
	var d0: float = g.global_position.distance_to(p.global_position)
	while Time.get_ticks_msec() - t0 < 9000 and hit_ms < 0.0:
		await physics_frame
		if g.global_position.distance_to(p.global_position) < d0 - 3.0:
			moved = true
		if g.atk_t >= 0.0 and started < 0.0:
			started = Time.get_ticks_msec()
			seen_attack_clip = g.ap.current_animation == g.clips.attack
		if g.atk_hit and land_pos < 0.0:
			land_pos = g.ap.current_animation_position
			land_clip = g.ap.current_animation
		if p.stats.hp < hp0 - 0.5:
			hit_ms = Time.get_ticks_msec()
	check(moved, "it runs at the player")
	check(started > 0.0 and seen_attack_clip, "it winds up with the attack clip (%s)" % g.clips.attack)
	check(hit_ms > 0.0, "it hits the player (hp %d -> %d)" % [hp0, p.stats.hp])
	print("attack: damage landed %.2f s after the wind-up began; clip position at that moment %.2f s (%s)" % [(hit_ms - started) / 1000.0, land_pos, land_clip])
	check(land_clip == g.clips.attack and land_pos > 0.34 and land_pos < 0.56, "the swing's blow lands %.2f s into the clip, right where the damage does" % land_pos)
	check((hit_ms - started) / 1000.0 < 0.75, "damage %.2f s after the red '!' tell" % ((hit_ms - started) / 1000.0))
	await shot("goblin_attack")
	# ---- (d) damage, stagger, death; XP and money as before ----
	await ready_up()
	g = spawn("goblin", base + Vector3(0, 0, -6.0), 888)
	g.state = "wander"
	g.wait = 99.0
	await wait(0.3)
	var hpg: float = g.stats.hp
	g.take_hit(5.0, false, p.global_position)
	await wait(0.1)
	check(g.stats.hp < hpg and g.state == "chase", "a hit hurts it and it turns on you")
	check(g.ap.current_animation == g.clips.hit, "it flinches (%s)" % g.ap.current_animation)
	var money0: int = p.money
	p.stats.level = 6                                  # a level where 34 XP is no level-up
	p.stats.xp = 0
	var xp0: int = p.stats.xp
	var lv0: int = p.stats.level
	var kills0: int = p.play.kills
	g.take_hit(99999.0, true, p.global_position)
	await wait(0.5)
	check(not g.alive() and g.ap.current_animation == g.clips.death, "it dies and plays the death clip")
	check(p.money - money0 == int(round(9 * p.stats.gold_mult())) and p.play.kills == kills0 + 1, "money unchanged (+%d), one kill" % (p.money - money0))
	check(p.stats.level == lv0 and p.stats.xp - xp0 == 34, "XP unchanged (+%d)" % (p.stats.xp - xp0))
	await wait(1.0)
	print("death state: active %s processing %s hunch %.2f alive %s anim %s" % [g.ap.active, g.is_processing(), g.hunch_w, g.alive(), g.ap.current_animation])
	check(g.hunch_w < 0.05, "the hunch is let go in death (%.2f)" % g.hunch_w)
	await clear()
	# ---- (e) variety ----
	var scales := []
	var tints := {}
	var kinds := {}
	for i in 14:
		var v := spawn("goblin", base + Vector3(i * 2.0 - 14.0, 0, -50.0), 1000 + i * 31)
		scales.append(v.size_var)
		tints[str(v.skin_tint)] = true
		kinds[(v.model.find_children("Goblin_*", "MeshInstance3D", true, false)[0] as Node).name] = true
	var lo: float = scales.min()
	var hi: float = scales.max()
	print("variety: sizes %.3f..%.3f, %d skin shades, weapons %s" % [lo, hi, tints.size(), kinds.keys()])
	check(lo >= 0.919 and hi <= 1.081 and hi - lo > 0.06, "sizes differ by about +/-8%% (%.2f..%.2f)" % [lo, hi])
	check(tints.size() >= 3, "%d different skin shades" % tints.size())
	check(kinds.size() == 2, "both a club and a knife turn up")
	await clear()
	# ---- (f) lock-on at the body ----
	await ready_up()
	g = spawn("goblin", base + Vector3(0, 0, -6.0), 1234)
	g.state = "wander"
	g.wait = 99.0
	p.lock_target = g
	await wait(0.8)
	var from: Vector3 = p.global_position + Vector3.UP * 1.4
	var dirv: Vector3 = p._aim_at(g, 1.4)
	var pt: Vector3 = g.global_position + Vector3.UP * float(g.spec.h) * 0.5
	check(dirv.dot((pt - from).normalized()) > 0.999, "lock-on aims from the chest at the goblin's middle")
	var chest := bone_world(g, "Chest")
	var head_w := bone_world(g, "Head")
	var foot_w := bone_world(g, "LeftFoot")
	print("lock-on point %.2f up; chest %.2f, head %.2f, foot %.2f" % [pt.y - g.global_position.y, chest.y - g.global_position.y, head_w.y - g.global_position.y, foot_w.y - g.global_position.y])
	check(pt.distance_to(chest) < 0.30 and pt.y > foot_w.y and pt.y < head_w.y, "the aim point is on its body (%.2f m from the chest)" % pt.distance_to(chest))
	check(g.bar.position.y > head_w.y - g.global_position.y + 0.2 and g.bar.position.y < head_w.y - g.global_position.y + 0.8, "the health bar floats just above the hunched head (%.2f vs head %.2f)" % [g.bar.position.y, head_w.y - g.global_position.y])
	var capsule_ok: bool = g.radius > 0.2 and g.radius < 0.45
	check(capsule_ok, "body radius %.2f" % g.radius)
	# a Mage's Fire Bolt aimed at it hits
	p.stats.set_class("mage")
	p.equip_class()
	p.stats.full()
	var hgb: float = g.stats.hp
	p.lock_target = g
	var e := InputEventKey.new()
	e.keycode = KEY_1
	e.physical_keycode = KEY_1
	e.pressed = true
	Input.parse_input_event(e)
	await wait(0.06)
	e = InputEventKey.new()
	e.keycode = KEY_1
	e.physical_keycode = KEY_1
	e.pressed = false
	Input.parse_input_event(e)
	await wait(1.4)
	check(g.stats.hp < hgb, "a locked-on Fire Bolt hits the goblin (hp %d -> %d)" % [hgb, g.stats.hp])
	print("goblin test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
