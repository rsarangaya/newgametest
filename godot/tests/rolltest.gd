extends SceneTree
# Needs a window
# Windowed, real key events, fixed 120 fps (a virtual clock, so the numbers do not depend on the machine): the dodge roll and what follows.
# The owner's report: holding W after a roll, the player "stands still for half a second but still moves". The roll clip used to outlast the
# 0.5 s of travel by 0.4 s and kept the legs from running. Checks: with W held, a locomotion clip (Walk, Jog, Sprint) plays within 0.05 s
# of the travel ending, the speed never drops below run speed after the hand-over, the distance and the invulnerability are as before
# (about 4.25 m, 0.38 s); with no key held the get-up finishes (the Roll clip plays out) and a key pressed in it breaks into the run at once;
# rolls into a sprint, a sideways and a backward roll, a lock-on, another roll, an attack, and a ledge. Saves a contact sheet of the roll.
# Run: godot --path godot --fixed-fps 120 -s res://tests/rolltest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
var out := "user://roll"
var main: Node
var p
var rig
var rows: Array = []                          # per frame: [t, speed, clip, roll_t, iframe, x, z, atk_t, wish_len]
var clk := 0.0
var rec := false
var fails := 0
const LOCO := ["Walk", "Walk_Formal", "Jog_Fwd", "Sprint", "Sword_Idle_Jog", "Crouch_Fwd"]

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

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func _process(dt: float) -> bool:
	clk += dt
	if rec and p != null and rig != null:
		var v: Vector3 = p.velocity
		rows.append([clk, Vector2(v.x, v.z).length(), rig.ap.current_animation, p.roll_t, p.iframe, p.global_position.x, p.global_position.z, p.atk_t, p.wish.length()])
	return false

func start(yaw := 0.0, pos := Vector3(0, 1.0, 95)) -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R, KEY_F]:
		key(k, false)
	rec = false
	p.lock_target = null
	await wait(0.4)
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.yaw = yaw
	p.pitch = -0.12
	p.stats.full()
	p.combat_t = 0.0
	await wait(1.5)
	rows = []
	rec = true

func tap(k: Key, hold := 0.05) -> void:
	key(k, true)
	await wait(hold)
	key(k, false)

# the report for the roll that begins after row `from`: {t0 (roll starts), t_end (travel ends), dist, iframe (s), clip_at (first loco clip time after t_end or -1), min_speed (after the hand-over)}
func analyse(from := 0) -> Dictionary:
	var i0 := -1
	for i in range(from, rows.size()):
		if rows[i][3] > 0.0:
			i0 = i
			break
	if i0 < 0:
		return {}
	var i1 := i0
	while i1 < rows.size() and rows[i1][3] > 0.0:
		i1 += 1
	var d := {"i0": i0, "i1": i1, "t0": rows[i0][0], "t_end": rows[min(i1, rows.size() - 1)][0], "clip_at": -1.0, "min_speed": 99.0, "iframe": 0.0}
	d.dist = Vector2(rows[min(i1, rows.size() - 1)][5] - rows[i0][5], rows[min(i1, rows.size() - 1)][6] - rows[i0][6]).length()
	for i in range(i0, rows.size() - 1):
		if rows[i][4] > 0.0:
			d.iframe += rows[i + 1][0] - rows[i][0]
	for i in range(i1, rows.size()):
		if float(d.clip_at) < 0.0 and rows[i][2] in LOCO:
			d.clip_at = rows[i][0] - d.t_end
	d.peak = 0.0
	for i in range(i0, i1):
		d.peak = maxf(d.peak, rows[i][1])
	d.min_after = min_speed_after(d, 0.6)
	return d

func min_speed_after(d: Dictionary, secs: float) -> float:
	var m := 99.0
	for i in range(int(d.i1) + 2, rows.size()):
		if rows[i][0] - d.t_end > secs:
			break
		m = minf(m, rows[i][1])
	return m

func report(n: String, d: Dictionary) -> void:
	print("%s: roll %.3f s of travel, %.2f m, peak %.1f m/s, invulnerable %.2f s, locomotion clip %s after travel ended, min speed after hand-over %.2f" % [n, d.t_end - d.t0, d.dist, d.peak, d.iframe,
		("%.0f ms" % (float(d.clip_at) * 1000.0)) if float(d.clip_at) >= 0.0 else "never", float(d.min_after)])

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	rig = main.rig_node
	# 1. holding W, roll forward
	await start()
	key(KEY_W, true)
	await wait(0.9)
	key(KEY_R, true)
	await wait(0.04)
	key(KEY_R, false)
	await wait(1.2)
	var d := analyse()
	rec = false
	report("W held", d)
	_csv("w_held")
	await _sheet("w_held", d)
	check(float(d.clip_at) >= 0.0 and float(d.clip_at) <= 0.05, "W held: a locomotion clip plays within 50 ms of the travel ending (%.0f ms)" % (float(d.clip_at) * 1000.0))
	check(float(d.min_after) >= 6.2 - 0.15, "W held: the speed never drops below run speed after the hand-over (min %.2f m/s)" % float(d.min_after))
	check(absf(float(d.dist) - 4.25) < 0.5 and absf(float(d.t_end) - float(d.t0) - 0.5) < 0.03, "distance %.2f m in %.3f s (about 4.25 m in 0.5 s)" % [d.dist, float(d.t_end) - float(d.t0)])
	check(absf(float(d.iframe) - 0.38) < 0.03, "invulnerable for %.2f s (0.38)" % d.iframe)
	# 2. into a sprint
	await start()
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait(0.9)
	key(KEY_R, true)
	await wait(0.04)
	key(KEY_R, false)
	await wait(1.2)
	d = analyse()
	rec = false
	report("sprint", d)
	check(float(d.clip_at) >= 0.0 and float(d.clip_at) <= 0.05 and float(d.min_after) >= 6.2 - 0.15, "sprint: hands over at once and keeps the speed (%.0f ms, min %.2f)" % [float(d.clip_at) * 1000.0, float(d.min_after)])
	# 3. standing still: the get-up plays out, speed dies away
	await start()
	await tap(KEY_R)
	await wait(1.4)
	d = analyse()
	rec = false
	if d.is_empty():
		print("DIAG no roll happened: sp %.0f st %s atk_t %.2f dead %.2f ui_lock %s frames %d" % [p.stats.sp, p.st, p.atk_t, p.dead_t, p.ui_lock, rows.size()])
		d = {"i1": rows.size(), "t_end": clk, "t0": clk, "dist": 0.0, "peak": 0.0, "iframe": 0.0, "clip_at": -1.0}
	var tail_end := -1.0
	var rolled := false
	for i in range(int(d.i1), rows.size()):
		if rows[i][2] == "Roll":
			rolled = true
			tail_end = rows[i][0] - float(d.t_end)
	report("standing", d)
	check(rolled and tail_end > 0.05, "no key held: the Roll clip plays on after the travel to finish the get-up (%.0f ms)" % (tail_end * 1000.0))
	check(rows[rows.size() - 1][1] < 0.2, "and the body comes to rest")
	# 4. a key pressed in the get-up breaks into the run
	await start()
	await tap(KEY_R)
	await wait(0.62)                                   # travel is over, the get-up is playing
	var tkey := clk
	key(KEY_W, true)
	await wait(0.8)
	rec = false
	var tclip := -1.0
	for r in rows:
		if r[0] >= tkey and r[2] in LOCO:
			tclip = r[0] - tkey
			break
	check(tclip >= 0.0 and tclip <= 0.06, "a key pressed in the get-up starts the run at once (%.0f ms)" % (tclip * 1000.0))
	# 5. sideways and backwards, W not held: the held key decides
	for pair in [["sideways (A)", KEY_A], ["backwards (S)", KEY_S]]:
		await start(0.0, Vector3(0, 1.0, 20) if pair[1] == KEY_A else Vector3(0, 1.0, 95))
		key(pair[1], true)
		await wait(0.7)
		key(KEY_R, true)
		await wait(0.04)
		key(KEY_R, false)
		await wait(1.2)
		d = analyse()
		rec = false
		report(pair[0], d)
		check(float(d.clip_at) >= 0.0 and float(d.clip_at) <= 0.05 and float(d.min_after) >= 6.2 - 0.15 and absf(float(d.dist) - 4.25) < 0.6, "%s: hand-over within 50 ms, speed kept, distance %.2f m" % [pair[0], d.dist])
	# 6. with a lock-on
	await start(0.0, Vector3(0, 1.0, 20))
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup("slime", p.global_position + Vector3(0, 0, -9), 7)
	m.player = p
	m.state = "idle"
	p.lock_target = m
	p.combat_t = 5.0
	key(KEY_D, true)
	await wait(0.7)
	key(KEY_R, true)
	await wait(0.04)
	key(KEY_R, false)
	await wait(1.2)
	d = analyse()
	rec = false
	report("lock-on, strafing", d)
	check(float(d.clip_at) >= 0.0 and float(d.clip_at) <= 0.05, "lock-on: a locomotion clip plays within 50 ms (%.0f ms)" % (float(d.clip_at) * 1000.0))
	p.lock_target = null
	m.queue_free()
	# 7. roll into another roll
	await start()
	key(KEY_W, true)
	await wait(0.8)
	await tap(KEY_R)
	await wait(0.55)
	await tap(KEY_R)
	await wait(1.0)
	rec = false
	var n_rolls := 0
	var was := false
	for r in rows:
		if r[3] > 0.0 and not was:
			n_rolls += 1
		was = r[3] > 0.0
	check(n_rolls == 2, "a second roll right after the first works (%d rolls)" % n_rolls)
	d = analyse(int(analyse().i1) + 5)
	if not d.is_empty():
		check(float(d.clip_at) <= 0.05, "and hands over to the run after it too (%.0f ms)" % (float(d.clip_at) * 1000.0))
	# 8. roll into an attack
	await start()
	key(KEY_W, true)
	await wait(0.8)
	await tap(KEY_R)
	await wait(0.52)
	await tap(KEY_F)
	await wait(0.3)
	rec = false
	var atk := false
	for r in rows:
		atk = atk or float(r[7]) >= 0.0 and r[0] > clk - 0.6
	check(atk, "an attack pressed as the roll ends starts")
	# 8b. a jump pressed as the roll ends is not swallowed by the hand-over
	await start()
	key(KEY_W, true)
	await wait(0.8)
	await tap(KEY_R)
	await wait(0.5)
	var y0: float = p.global_position.y
	var top := y0
	key(KEY_SPACE, true)
	for i in 30:
		await process_frame
		top = maxf(top, p.global_position.y)
	key(KEY_SPACE, false)
	check(top > y0 + 0.4, "a jump pressed as the roll ends jumps (%.2f m up)" % (top - y0))
	await wait(0.8)
	# 9. off a ledge during the get-up: the air takes over
	await start()
	key(KEY_W, true)
	await wait(0.8)
	await tap(KEY_R)
	await wait(0.55)
	p.velocity.y = 9.0
	p.global_position.y += 0.4
	await wait(0.5)
	rec = false
	var air := false
	for r in rows:
		air = air or (r[0] > clk - 0.5 and (r[2] == "Jump" or r[2] == "Jump_Start"))
	check(air, "leaving the ground in the get-up plays the jump clip, not a stuck roll")
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]:
		key(k, false)
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

func _csv(n: String) -> void:
	var f := FileAccess.open(out.path_join("roll_%s.csv" % n), FileAccess.WRITE)
	f.store_line("t,speed,clip,roll_t,iframe,x,z")
	for r in rows:
		f.store_line("%.4f,%.3f,%s,%.3f,%.3f,%.3f,%.3f" % [r[0], r[1], r[2], r[3], r[4], r[5], r[6]])
	f.close()

# a contact sheet of the roll: one frame about every 50 ms from the key press for 1 s, rendered by replaying the scene is not possible, so the
# frames are grabbed live: run the same roll again and save a frame every 6 ticks (50 ms at 120 fps)
func _sheet(n: String, d: Dictionary) -> void:
	await start()
	key(KEY_W, true)
	await wait(0.9)
	var frames: Array = []
	key(KEY_R, true)
	for i in 20:
		await RenderingServer.frame_post_draw
		frames.append(root.get_texture().get_image())
		key(KEY_R, false)
		for j in 5:
			await process_frame
	rec = false
	key(KEY_W, false)
	var cw := 360
	var ch := 240
	var sheet := Image.create(cw * 5, ch * 4, false, Image.FORMAT_RGB8)
	for i in frames.size():
		var im: Image = frames[i]
		var vs := im.get_size()
		var crop := im.get_region(Rect2i(int(vs.x * 0.25), int(vs.y * 0.18), int(vs.x * 0.5), int(vs.y * 0.62)))
		crop.convert(Image.FORMAT_RGB8)
		crop.resize(cw, ch, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(crop, Rect2i(0, 0, cw, ch), Vector2i((i % 5) * cw, (i / 5) * ch))
	sheet.save_png(out.path_join("roll_sheet_%s.png" % n))
