extends SceneTree
# Windowed, real key events: the roll hand-over at the frame rates of the web build, in combat, per class weapon, with keys pressed late, etc.
# Metric: the time from "the travel is over AND a move key is down" to the first run clip (Walk/Jog/Sprint). Must be within 0.05 s.
# Run: godot --path godot --fixed-fps 30 --quit-after 60000 -s res://tests/roll2test.gd -- <dir> [uneven]
#   "uneven": no fixed fps; the frames alternate between 1/25 and 1/60 s (a busy wait in _process).
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://roll2"
var uneven := false
var main: Node
var p
var rig
var rows: Array = []        # [t, clip, action_left, roll_tail, post_roll, speed, move_target, roll_exit, wish_len, roll_t, face]
var clk := 0.0
var rec := false
var fails := 0
var flip := false
var cur_cls := ""
const LOCO := ["Walk", "Walk_Formal", "Jog_Fwd", "Sprint", "Crouch_Fwd"]

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	uneven = a.size() > 1 and a[1] == "uneven"
	if uneven:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

var _t0 := 0
var hitch_at := 0.0
var bl := -1
var br := -1
# how far apart the feet are along the body's forward axis (skeleton space): it swings while the legs run and stays put while they do not
func _sep() -> float:
	var sk: Skeleton3D = rig.skel
	if bl < 0:
		bl = sk.find_bone("LeftFoot")
		br = sk.find_bone("RightFoot")
		if bl < 0:
			bl = sk.find_bone("foot.L")
			br = sk.find_bone("foot.R")
	if bl < 0:
		return 0.0
	return sk.get_bone_global_pose(bl).origin.z - sk.get_bone_global_pose(br).origin.z
func _process(dt: float) -> bool:
	if uneven:
		var want := 40000 if flip else 16667
		flip = not flip
		while Time.get_ticks_usec() - _t0 < want:
			pass
		_t0 = Time.get_ticks_usec()
	clk += dt
	if hitch_at > 0.0 and clk >= hitch_at:        # one long frame (a shader compile, a garbage collection)
		hitch_at = 0.0
		var u := Time.get_ticks_usec()
		while Time.get_ticks_usec() - u < 300000:
			pass
	if rec and p != null and rig != null:
		var v: Vector3 = p.velocity
		rows.append([clk, rig.ap.current_animation, rig.action_left, rig.roll_tail, rig.post_roll, Vector2(v.x, v.z).length(), p.move_target, p.roll_exit, p.wish.length(), p.roll_t, rig.face, _sep()])
	return false

func start(pos := Vector3(0, 1.0, 95)) -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R, KEY_F, KEY_C, KEY_G, KEY_SPACE]:
		key(k, false)
	rec = false
	p.lock_target = null
	await wait(0.4)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.yaw = 0.0
	p.pitch = -0.12
	p.stats.full()
	p.combat_t = 0.0
	p.atk_t = -1.0
	await wait(1.2)
	rows = []
	rec = true

func set_class(cls: String) -> void:
	if cur_cls == cls:
		return
	cur_cls = cls
	p.stats.set_class(cls)
	p.eq.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.full()
	await wait(0.5)

# cfg: cls, before [keys held before the roll], run [s of running before the roll], late [keys], late_at [s after the roll press],
#      combat, lock, swing (cancel a swing with the roll), twice
func scenario(name: String, cfg: Dictionary) -> void:
	await set_class(cfg.get("cls", "swordsman"))
	await start()
	var m: Node3D = null
	if cfg.get("lock", false) or cfg.get("swing", false):
		m = Monster.new()
		main.add_child(m)
		m.setup("slime", p.global_position + Vector3(0, 0, -2.2 if cfg.get("swing", false) else -25.0), 7)
		m.player = p
		m.state = "idle"
		m.set_physics_process(false)
		m.stats.base.VIT = 500
		m.stats.full()
		if cfg.get("lock", false):
			p.lock_target = m
	if cfg.get("goblin", false):
		m = Monster.new()
		main.add_child(m)
		m.setup("goblin", p.global_position + Vector3(0, 0, -6.0), 7)
		m.player = p
		m.state = "chase"
	if cfg.get("combat", false):
		p.combat_t = 6.0
	for k in cfg.get("before", []):
		key(k, true)
	await wait(cfg.get("run", 0.0))
	if cfg.get("swing", false):
		key(KEY_F, true)
		await wait(0.05)
		key(KEY_F, false)
		await wait(0.12)
	if cfg.has("pre_tap"):
		key(cfg.pre_tap, true)
		await wait(0.05)
		key(cfg.pre_tap, false)
		await wait(0.15)
	var t_press := clk
	key(KEY_R, true)
	if cfg.has("slow"):
		p.slow_left = 0.75                     # a perfect dodge
	if cfg.has("stop"):
		p.hitstop(0.14)                        # a hit's freeze right as the roll starts
	await wait(0.04)
	key(KEY_R, false)
	if cfg.has("stop2"):
		await wait(0.2)
		p.hitstop(0.1)
	if cfg.has("hitch"):
		hitch_at = clk + cfg.hitch
	var t_key := t_press if cfg.get("before", []).size() > 0 else -1.0
	var late: Array = cfg.get("late", [])
	if late.size() > 0:
		await wait(maxf(cfg.get("late_at", 0.0) - 0.04, 0.0))
		for k in late:
			key(k, true)
		t_key = clk
	if cfg.get("twice", false):
		await wait(0.55)
		key(KEY_R, true)
		await wait(0.04)
		key(KEY_R, false)
	if cfg.get("mash", false):
		for i in 8:
			await wait(0.12)
			key(KEY_F, true)
			await wait(0.03)
			key(KEY_F, false)
	await wait(1.6)
	while clk < t_press + 1.8:                    # timers run on the wall clock: wait out a slow-motion stretch in game time
		await wait(0.1)
	rec = false
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_C, KEY_G, KEY_SPACE]:
		key(k, false)
	p.lock_target = null
	if m != null:
		m.queue_free()
	_report(name, t_press, t_key, cfg)

func _report(name: String, t_press: float, t_key: float, cfg: Dictionary) -> void:
	# the (last, if twice) roll: the last row with roll_t > 0 and its first following row
	var i_end := -1
	for i in rows.size() - 1:
		if rows[i][9] > 0.0 and rows[i + 1][9] <= 0.0 and rows[i][0] > t_press:
			i_end = i + 1
			if not cfg.get("twice", false):
				break
	if i_end < 0:
		check(false, "%s: no roll happened (sp %.0f)" % [name, p.stats.sp])
		return
	var t_end: float = rows[i_end][0]
	var ref := t_end
	if t_key >= 0.0:                           # a key pressed in the test: from the first frame in which the game saw it (input latency is not the clip's)
		for r in rows:
			if r[0] >= t_key and r[8] > 0.1:
				ref = maxf(t_end, r[0])
				break
	var gap := -1.0
	for i in range(0, rows.size()):
		if rows[i][0] >= ref and rows[i][1] in LOCO:
			gap = rows[i][0] - ref
			break
	var worst_face := 0.0                      # biggest per-frame turn of the body after the travel
	for i in range(i_end, rows.size() - 1):
		worst_face = maxf(worst_face, absf(angle_difference(rows[i][10], rows[i + 1][10])))
	var drop := 0.0                            # time in a non-run clip in the 0.8 s after the hand-over (a dip back to Idle, a Jump, the Roll again)
	if gap >= 0.0:
		for i in range(0, rows.size() - 1):
			if rows[i][0] >= ref + gap and rows[i][0] < ref + 0.8 and not (rows[i][1] in LOCO):
				drop += rows[i + 1][0] - rows[i][0]
	var lo := 99.0                             # the swing of the feet in 0.1 .. 0.5 s after the hand-over: the legs really run
	var hi := -99.0
	for r in rows:
		if r[0] >= ref + 0.1 and r[0] <= ref + 0.5:
			lo = minf(lo, r[11])
			hi = maxf(hi, r[11])
	var swing := hi - lo
	var ok: bool = gap >= 0.0 and gap <= 0.05 and (drop <= 0.05 or cfg.get("mash", false)) and swing > 0.15
	check(ok, "%s: run clip %s after travel/key (%.0f ms), %.0f ms out of the run clip after, feet swing %.2f m, worst turn per frame %.2f rad" % [name, "at" if gap >= 0.0 else "NEVER", gap * 1000.0, drop * 1000.0, swing, worst_face])
	var dump := false
	var early: bool = cfg.get("before", []).has(KEY_W) and cfg.get("run", 0.0) >= 0.5 and not cfg.has("hitch") and not cfg.has("slow") and not cfg.has("stop") and not cfg.has("stop2") and not cfg.get("swing", false) and not cfg.get("goblin", false) and not cfg.get("twice", false)
	if early:
		# W held through the roll: the tumble ends by ~0.33 s (plus a frame, the log is a frame stale) and the legs stride like a normal run at once
		var t_h := -1.0
		var dtf := 0.0                         # the longest frame: the clip can only change on a frame
		for i in rows.size() - 1:
			dtf = maxf(dtf, rows[i + 1][0] - rows[i][0])
		for r in rows:
			if r[0] > t_press + 0.05 and r[1] != "Roll":
				t_h = r[0] - t_press
				break
		var lo2 := 99.0
		var hi2 := -99.0
		for r in rows:
			if r[0] >= t_press + t_h and r[0] <= t_press + t_h + 0.15:
				lo2 = minf(lo2, r[11])
				hi2 = maxf(hi2, r[11])
		var base := 99.0                       # the least swing of any 0.15 s window of the steady run before the roll
		for i in rows.size():
			if rows[i][0] >= t_press - 0.45 and rows[i][0] <= t_press - 0.2:
				var a := 99.0
				var b := -99.0
				for j in range(i, rows.size()):
					if rows[j][0] > rows[i][0] + 0.15:
						break
					a = minf(a, rows[j][11])
					b = maxf(b, rows[j][11])
				base = minf(base, b - a)
		var cond: bool = t_h >= 0.0 and t_h <= 0.33 + 1.5 * dtf and (hi2 - lo2) >= base * 0.9
		dump = not cond
		check(cond, "%s: the Roll clip ends %.0f ms in (limit %.0f), feet swing %.2f m in the next 0.15 s (a normal run's least: %.2f)" % [name, t_h * 1000.0, (0.33 + 1.5 * dtf) * 1000.0, hi2 - lo2, base])
	if not ok or dump:
		var f := FileAccess.open(out.path_join("fail_%s.csv" % name.replace(" ", "_").replace("/", "_")), FileAccess.WRITE)
		f.store_line("t,clip,action_left,roll_tail,post_roll,speed,move_target,roll_exit,wish,roll_t,face")
		for r in rows:
			if r[0] >= t_press - 0.05 and r[0] < t_end + 0.8:
				f.store_line("%.3f,%s,%.3f,%s,%s,%.2f,%.2f,%.2f,%.2f,%.3f,%.2f" % [r[0] - t_press, r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10]])
		f.close()

# rolls with W held at many places and headings over the open ground: slopes and bumps (the body may leave the floor for a frame)
func terrain(n: int) -> void:
	await set_class("swordsman")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var bad := 0
	for i in n:
		var x := rng.randf_range(-70.0, 70.0)
		var z := rng.randf_range(60.0, 150.0)
		await start(Vector3(x, World.height(x, z) + 0.4, z))
		p.yaw = rng.randf_range(-PI, PI)
		p.combat_t = 6.0
		key(KEY_W, true)
		await wait(0.9)
		var t_press := clk
		key(KEY_R, true)
		await wait(0.04)
		key(KEY_R, false)
		await wait(1.3)
		rec = false
		key(KEY_W, false)
		var before := fails
		_report("terrain %d (%.0f,%.0f)" % [i, x, z], t_press, t_press, {})
		if fails > before:
			bad += 1
	print("terrain: %d of %d rolls failed" % [bad, n])

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	rig = main.rig_node
	var W := [KEY_W]
	if OS.get_cmdline_user_args().has("terrain"):
		await terrain(30)
		print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
		quit(fails)
		return
	await scenario("W held", {"before": W, "run": 0.9})
	await scenario("W held combat", {"before": W, "run": 0.9, "combat": true})
	await scenario("W held lock-on", {"before": W, "run": 0.9, "combat": true, "lock": true})
	await scenario("W during roll 0.15", {"late": W, "late_at": 0.15})
	await scenario("W during roll 0.30", {"late": W, "late_at": 0.30})
	await scenario("W during roll 0.45", {"late": W, "late_at": 0.45})
	await scenario("W after travel 0.55", {"late": W, "late_at": 0.55})
	await scenario("W after travel 0.7", {"late": W, "late_at": 0.7})
	await scenario("W after travel combat 0.6", {"late": W, "late_at": 0.6, "combat": true})
	await scenario("W held from standing", {"before": W})
	await scenario("Shift W held", {"before": [KEY_W, KEY_SHIFT], "run": 0.9})
	await scenario("W+A held", {"before": [KEY_W, KEY_A], "run": 0.9})
	await scenario("A held", {"before": [KEY_A], "run": 0.7})
	await scenario("D held combat", {"before": [KEY_D], "run": 0.7, "combat": true})
	await scenario("two rolls", {"before": W, "run": 0.9, "twice": true})
	await scenario("swing cancel", {"before": W, "run": 0.0, "swing": true, "combat": true})
	await scenario("slide then roll", {"before": W, "run": 0.9, "pre_tap": KEY_C})
	await scenario("crouch held", {"before": [KEY_W, KEY_C], "run": 0.9})
	await scenario("block held", {"before": [KEY_W, KEY_G], "run": 0.9, "combat": true})
	await scenario("attack mashed", {"before": W, "run": 0.9, "combat": true, "mash": true})
	await scenario("jump key held", {"before": [KEY_W, KEY_SPACE], "run": 0.9})
	await scenario("hitch 0.1 into roll", {"before": W, "run": 0.9, "combat": true, "hitch": 0.1})
	await scenario("hitch 0.4 into roll", {"before": W, "run": 0.9, "combat": true, "hitch": 0.4})
	await scenario("hitch 0.05 W late", {"late": W, "late_at": 0.3, "hitch": 0.05})
	await scenario("perfect dodge slow-mo", {"before": W, "run": 0.9, "combat": true, "slow": true})
	await scenario("hit-stop at start", {"before": W, "run": 0.9, "combat": true, "stop": true})
	await scenario("hit-stop mid roll", {"before": W, "run": 0.9, "combat": true, "stop2": true})
	await scenario("slow-mo W late", {"late": W, "late_at": 0.3, "combat": true, "slow": true})
	await scenario("goblin fight", {"before": W, "run": 0.9, "combat": true, "goblin": true})
	for cls in ["archer", "mage", "thief", "tamer"]:
		await scenario("%s W held combat" % cls, {"cls": cls, "before": W, "run": 0.9, "combat": true})
		await scenario("%s W late combat" % cls, {"cls": cls, "late": W, "late_at": 0.3, "combat": true})
	await scenario("swordsman again", {"cls": "swordsman", "before": W, "run": 0.9, "combat": true})
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
