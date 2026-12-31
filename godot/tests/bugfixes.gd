extends SceneTree
# Needs a window
# Windowed, real keys: (1) no lean left over after a slide (chest roll while standing, before vs after);
# (2) getting hit shows: flinch clip, red flash and vignette, a short stun; (3) an enemy's health bar shrinks when hit.
# Run: godot --path godot -s res://tests/bugfixes.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://bugfixes"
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

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

# the spine bones' local rotations (the slide pose rolls Spine, Chest and UpperChest)
func spine_pose() -> Array:
	var sk: Skeleton3D = main.rig_node.skel
	var o := []
	for b in ["Spine", "Chest", "UpperChest"]:
		o.append(sk.get_bone_pose_rotation(sk.find_bone(b)))
	return o

# largest angle between two spine poses, degrees
func spine_diff(a: Array, b: Array) -> float:
	var m := 0.0
	for i in a.size():
		m = maxf(m, rad_to_deg((a[i] as Quaternion).angle_to(b[i])))
	return m

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	p.global_position = base
	p.yaw = 0.0
	await wait(1.0)
	var ap: AnimationPlayer = main.rig_node.ap           # the standing pose only once Idle has blended in (the level build can eat the timed waits)
	for i in 600:
		if ap.current_animation == "Idle" and ap.current_animation_position > 0.4:
			break
		await process_frame
	var r0 := spine_pose()
	await shot("01_before_slide")
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait(1.2)
	key(KEY_C, true)
	await wait(0.6)
	check(p.state_name() == "SLIDE", "sliding")
	var during := spine_diff(spine_pose(), r0)
	key(KEY_C, false)
	key(KEY_SHIFT, false)
	key(KEY_W, false)
	await wait(1.5)
	var r1 := spine_diff(spine_pose(), r0)
	await shot("02_after_slide")
	print("spine turned from standing: during the slide %.1f°, after it %.1f°" % [during, r1])
	check(during > 10.0 and r1 < 6.0, "no lean left after the slide (%.1f° after, %.1f° during)" % [r1, during])
	# getting hit
	p.global_position = base
	var w: Node3D = Monster.new()
	main.add_child(w)
	w.setup("wolf", base + Vector3(0, 0, -1.6), 7)
	w.player = p
	w.stats.base.VIT = 25
	w.stats.full()
	w.state = "chase"
	w.aggro = true
	var hp0: float = p.stats.hp
	var flinched := false
	var flashed := false
	var stunned := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000 and p.stats.hp >= hp0:
		await process_frame
	await process_frame
	flinched = p.action in ["hit", "hit_big"]                # a hard bite (over 15% of the health) knocks back
	var bite: float = hp0 - p.stats.hp
	flashed = p.hurt_flash > 0.5 and main.hud_node.hurt_vig.modulate.a > 0.3
	stunned = p.hurt_stun > 0.0
	await shot("03_hit")
	check(p.stats.hp < hp0, "the wolf hits the player")
	check(flinched, "the player flinches (hit clip)")
	check(flashed, "red flash and vignette")
	check(stunned, "a short stun before the next swing")
	# blocking: hold G well before the next bite
	await wait(0.6)
	key(KEY_G, true)
	var hpb: float = p.stats.hp
	var blocked := false
	var guard_up := false
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 6000:
		await process_frame
		guard_up = guard_up or main.rig_node.guard > 0.9
		if p.block_flash > 0.0 or p.counter_t > 1.0:     # a block, or a parry when the bite lands right after the press
			blocked = true
			break
	await shot("03b_block")
	key(KEY_G, false)
	print("bite: %.1f, block: hp %d -> %d" % [bite, hpb, p.stats.hp])
	check(guard_up, "holding block raises the guard")
	check(blocked and hpb - p.stats.hp < bite * 0.6, "the bite is blocked (little damage, BLOCK feedback)")
	# the enemy's health bar shrinks
	var hpw: float = w.stats.hp
	var d: Vector3 = w.global_position - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	await wait(0.4)
	var flashed_enemy := false
	for i in 3:
		key(KEY_F, true)
		await wait(0.05)
		key(KEY_F, false)
		var tf := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tf < 350:
			await process_frame
			if not flashed_enemy and w.flash_meshes.size() > 0 and (w.flash_meshes[0] as GeometryInstance3D).material_overlay != null:
				flashed_enemy = true
				await shot("05_enemy_flash")
	check(flashed_enemy, "the wolf flashes when hit")
	await wait(0.2)
	await shot("04_enemy_bar")
	print("wolf hp %d -> %d, bar %.2f, chip %.2f" % [hpw, w.stats.hp, w.bar_fg.scale.x, w.bar_chip.scale.x])
	check(w.stats.hp < hpw and w.bar_fg.scale.x < 0.999 and absf(w.bar_fg.scale.x - w.stats.hp / w.stats.max_hp()) < 0.02, "the wolf's bar shrinks with its health")
	await wait(1.5)
	check(w.bar_chip.scale.x <= w.bar_fg.scale.x + 0.05, "the light chip catches up with the red bar")
	check((w.flash_meshes[0] as GeometryInstance3D).material_overlay == null, "the flash overlay comes off afterwards")
	print("bug fix test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
