extends SceneTree
# Windowed, real key presses (Input events): records every rendered frame while the Mage walks, sprints, turns, strafes, starts and
# stops, and rolls, then prints what makes the movement feel stiff (frames to full speed and to a stop, the rig's yaw per frame on a
# turn, animation switches and their blends, stride per clip, per-frame jitter of the rig and the camera). Saves movetrace.csv and a
# contact sheet of a 180 degree turn while running (turn_sheet.png).
# Run: godot --path godot --fixed-fps 120 -s res://tests/movetrace.gd -- <dir>   (fixed 120 fps: two frames per physics tick, so the
# interpolation is exercised and frame-time noise from the machine is out of the numbers)
var out := "user://move"
var main: Node
var p
var rig
var cam
var rows: Array = []
var scen := ""
var t0 := 0.0
var rec := false
var marks := {}                                    # scenario -> {label: time}
var base := Vector3(0, 0.3, 95)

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

var clk := 0.0                                      # a virtual clock (sum of frame deltas): the trace is the same on a slow or a busy machine

func now() -> float:
	return clk

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func mark(label: String) -> void:
	if not marks.has(scen):
		marks[scen] = {}
	marks[scen][label] = now() - t0

func start(n: String) -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R]:
		key(k, false)
	await wait(0.3)
	p.global_position = base
	p.velocity = Vector3.ZERO
	p.prev_pos = base
	p.cur_pos = base
	p.yaw = 0.0
	p.pitch = -0.12
	p.stats.full()
	p.combat_t = 0.0
	await wait(0.9)
	scen = n
	t0 = now()
	rec = true

func stop() -> void:
	rec = false
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R]:
		key(k, false)

func _process(dt: float) -> bool:
	clk += dt
	if not rec or p == null or rig == null:
		return false
	var v: Vector3 = p.velocity
	var cp: Vector3 = cam.cam.global_position
	var clip: String = rig.ap.current_animation
	var len := 1.0
	if rig.ap.has_animation(clip):
		len = rig.ap.get_animation(clip).length
	var xf: Transform3D = rig.global_transform.affine_inverse() * rig.skel.global_transform
	var lf: Vector3 = xf * rig.skel.get_bone_global_pose(rig.idx["foot.L"]).origin      # the feet in the rig's own frame (forward is -Z)
	var rf: Vector3 = xf * rig.skel.get_bone_global_pose(rig.idx["foot.R"]).origin
	rows.append([scen, now() - t0, dt, rig.global_position.x, rig.global_position.z, rad_to_deg(rig.rotation.y), v.x, v.z,
		Vector2(v.x, v.z).length(), clip, rig.last_blend, rig.ap.speed_scale, len, cp.x, cp.y, cp.z, rad_to_deg(rig.rotation.z), rad_to_deg(rig.rotation.x),
		lf.y, lf.z, rf.y, rf.z])
	return false

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	rig = main.rig_node
	cam = main.cam_node
	# walk (the game's run) 2 s, stop
	await start("run")
	key(KEY_W, true); mark("press")
	await wait(2.0)
	key(KEY_W, false); mark("release")
	await wait(1.0)
	stop()
	await start("sprint")
	key(KEY_W, true); key(KEY_SHIFT, true); mark("press")
	await wait(0.05)
	key(KEY_SHIFT, false)
	await wait(2.0)
	key(KEY_W, false); mark("release")
	await wait(1.0)
	stop()
	# turns while moving
	await start("turn90")
	key(KEY_W, true); mark("press")
	await wait(1.2)
	key(KEY_W, false); key(KEY_D, true); mark("turn")
	await wait(1.2)
	stop()
	await start("turn180")
	key(KEY_W, true); mark("press")
	await wait(1.2)
	key(KEY_W, false); key(KEY_S, true); mark("turn")
	await wait(1.4)
	stop()
	await start("strafe")
	key(KEY_A, true); mark("press")
	await wait(1.0)
	key(KEY_A, false); key(KEY_D, true); mark("turn")
	await wait(1.0)
	key(KEY_D, false)
	await wait(0.6)
	stop()
	await start("startstop")
	for i in 4:
		key(KEY_W, true); mark("press%d" % i)
		await wait(0.45)
		key(KEY_W, false); mark("release%d" % i)
		await wait(0.55)
	stop()
	await start("roll")
	key(KEY_W, true); mark("press")
	await wait(0.8)
	key(KEY_R, true); mark("roll")
	await wait(0.05)
	key(KEY_R, false)
	await wait(0.9)
	key(KEY_W, false); mark("release")
	await wait(0.8)
	stop()
	_csv()
	_report()
	await _sheet()
	quit()

func _csv() -> void:
	var f := FileAccess.open(out.path_join("movetrace.csv"), FileAccess.WRITE)
	f.store_line("scenario,t,dt,rig_x,rig_z,rig_yaw_deg,vel_x,vel_z,speed,anim,blend,speed_scale,clip_len,cam_x,cam_y,cam_z,rig_roll_deg,rig_pitch_deg,lfoot_y,lfoot_z,rfoot_y,rfoot_z")
	for r in rows:
		var parts := PackedStringArray()
		for c in r:
			parts.append("%.4f" % c if c is float else str(c))
		f.store_line(",".join(parts))

func sel(n: String) -> Array:
	return rows.filter(func(r): return r[0] == n)

# first time at/after `from` that `pred` holds
func first_after(rs: Array, from: float, pred: Callable) -> int:
	for i in rs.size():
		if rs[i][1] >= from and pred.call(rs[i]):
			return i
	return -1

func _report() -> void:
	print("---- MOVETRACE ----")
	print("rendered frames: %d, mean dt %.2f ms" % [rows.size(), rows.reduce(func(a, r): return a + r[2], 0.0) / maxf(rows.size(), 1) * 1000.0])
	for n in ["run", "sprint"]:
		var rs := sel(n)
		var m: Dictionary = marks[n]
		var peak := 0.0
		for r in rs:
			peak = maxf(peak, r[8])
		var i0 := first_after(rs, m["press"], func(r): return r[8] > 0.05)
		var i95 := first_after(rs, m["press"], func(r): return r[8] >= 0.95 * peak)
		var ip := first_after(rs, m["press"], func(r): return true)
		var ir := first_after(rs, m["release"], func(r): return true)
		var is0 := first_after(rs, m["release"], func(r): return r[8] < 0.3)
		var rig_move := first_after(rs, m["press"], func(r): return Vector2(r[3] - rs[ip][3], r[4] - rs[ip][4]).length() > 0.02)
		print("%s: peak %.2f m/s | press -> moving %d frames (%.0f ms) | -> 95%% speed %d frames (%.0f ms) | rig first moves %.0f ms after press | release -> <0.3 m/s %d frames (%.0f ms)" % [
			n, peak, i0 - ip, (rs[i0][1] - rs[ip][1]) * 1000.0, i95 - ip, (rs[i95][1] - rs[ip][1]) * 1000.0, (rs[rig_move][1] - rs[ip][1]) * 1000.0,
			is0 - ir, (rs[is0][1] - rs[ir][1]) * 1000.0])
	for n in ["turn90", "turn180"]:
		var rs := sel(n)
		var tt: float = marks[n]["turn"]
		var i := first_after(rs, tt, func(r): return true)
		var maxd := 0.0
		var y_start: float = rs[i][5]
		var y_goal := 0.0
		var done_ms := -1.0
		var fr_to_done := -1
		var total := 0.0
		# the rig's own yaw: degrees per frame after the key change
		for j in range(i + 1, rs.size()):
			var d := absf(angle_difference(deg_to_rad(rs[j - 1][5]), deg_to_rad(rs[j][5]))) * 180.0 / PI
			maxd = maxf(maxd, d)
		# the body velocity's heading vs the rig's: how long until the velocity points the new way, and until the rig does
		var vy_goal: float = rad_to_deg(atan2(-rs[rs.size() - 8][6], -rs[rs.size() - 8][7]))
		var iv := -1
		var ir2 := -1
		for j in range(i, rs.size()):
			if rs[j][8] < 0.5:
				continue
			var vh: float = rad_to_deg(atan2(-rs[j][6], -rs[j][7]))
			if iv < 0 and absf(angle_difference(deg_to_rad(vh), deg_to_rad(vy_goal))) < deg_to_rad(10.0):
				iv = j
			if ir2 < 0 and absf(angle_difference(deg_to_rad(rs[j][5]), deg_to_rad(vy_goal))) < deg_to_rad(10.0):
				ir2 = j
		var minv := 99.0
		for j in range(i, rs.size()):
			minv = minf(minv, rs[j][8])
		print("%s: rig yaw max %.1f deg/frame (frames %.1f ms) | velocity within 10 deg of new heading after %.0f ms (%d frames) | rig within 10 deg after %.0f ms | min speed during the turn %.2f m/s" % [
			n, maxd, rs[i][2] * 1000.0, (rs[iv][1] - rs[i][1]) * 1000.0, iv - i, (rs[ir2][1] - rs[i][1]) * 1000.0, minv])
	# strafe: time to 95% sideways speed, and the rig's yaw wobble
	var rs := sel("strafe")
	print("strafe: rig yaw range during strafe %.1f .. %.1f deg" % [rs.reduce(func(a, r): return minf(a, r[5]), 999.0), rs.reduce(func(a, r): return maxf(a, r[5]), -999.0)])
	# start / stop repeated
	rs = sel("startstop")
	var sp_peaks := []
	for k in 4:
		var a: float = marks["startstop"]["press%d" % k]
		var b: float = marks["startstop"]["release%d" % k]
		var pk := 0.0
		for r in rs:
			if r[1] >= a and r[1] < b:
				pk = maxf(pk, r[8])
		var ip := first_after(rs, a, func(r): return true)
		var i95 := first_after(rs, a, func(r): return r[8] >= 0.95 * 6.2)
		var ir := first_after(rs, b, func(r): return true)
		var is0 := first_after(rs, b, func(r): return r[8] < 0.3)
		sp_peaks.append("%.1f (%s, stop %s)" % [pk, ("%d fr to 95%%" % (i95 - ip)) if i95 >= 0 else "never 95%", ("%d fr" % (is0 - ir)) if is0 >= 0 else "?"])
	print("startstop peaks per 0.45 s tap: ", sp_peaks)
	# lean: the rig's roll / pitch range
	for n in ["run", "sprint", "turn90", "turn180"]:
		var lo := 0.0
		var hi := 0.0
		var plo := 0.0
		var phi := 0.0
		for r in sel(n):
			lo = minf(lo, r[16]); hi = maxf(hi, r[16]); plo = minf(plo, r[17]); phi = maxf(phi, r[17])
		print("%s rig lean: roll %.1f..%.1f deg, pitch %.1f..%.1f deg" % [n, lo, hi, plo, phi])
	# roll
	rs = sel("roll")
	var rt: float = marks["roll"]["roll"]
	var ir := first_after(rs, rt, func(r): return true)
	var peak := 0.0
	var iroll := -1
	for j in range(ir, rs.size()):
		if rs[j][9] == "Roll" and iroll < 0:
			iroll = j
		peak = maxf(peak, rs[j][8])
	print("roll: peak %.1f m/s, roll clip starts %.0f ms after the key, speed on the key frame %.2f -> next frames %s" % [peak, (rs[iroll][1] - rs[ir][1]) * 1000.0 if iroll >= 0 else -1.0, rs[ir][8], str([rs[ir + 1][8], rs[ir + 2][8], rs[ir + 3][8]])])
	# animation switches
	print("animation switches (t, from -> to, blend, speed m/s, cycles/s after):")
	for n in ["run", "sprint", "turn180", "startstop", "roll"]:
		rs = sel(n)
		var last := ""
		for r in rs:
			if r[9] != last:
				if last != "":
					print("  %-9s %.2fs  %s -> %s  blend %.2f  v=%.2f  scale %.2f  cycle %.2f/s" % [n, r[1], last, r[9], r[10], r[8], r[11], r[11] / maxf(r[12], 0.01)])
				last = r[9]
	# stride per clip at steady speed
	rs = sel("run")
	var seen := {}
	for n in ["run", "sprint", "strafe"]:
		for r in sel(n):
			if r[8] > 1.0 and r[1] > 0.0 and r[9] != "Jump_Land":
				var k: String = r[9]
				var cyc: float = r[11] / maxf(r[12], 0.01)
				if not seen.has(k):
					seen[k] = []
				seen[k].append(r[8] / maxf(cyc, 0.01))
	for k in seen:
		var arr: Array = seen[k]
		arr.sort()
		print("stride (m of ground per clip cycle) %s: median %.2f, min %.2f, max %.2f over %d frames" % [k, arr[arr.size() / 2], arr[0], arr[-1], arr.size()])
	# foot sliding: a planted foot (on the floor) should move back through the rig at exactly the ground speed
	for n in ["run", "sprint"]:
		rs = sel(n)
		var ratios := []
		for side in [[18, 19], [20, 21]]:
			var lo := 99.0
			var hi := -99.0
			for r in rs:
				if r[1] >= marks[n]["press"] + 0.9 and r[1] <= marks[n]["release"] - 0.1:
					lo = minf(lo, r[side[0]])
					hi = maxf(hi, r[side[0]])
			for j in range(1, rs.size()):
				if rs[j][1] < marks[n]["press"] + 0.9 or rs[j][1] > marks[n]["release"] - 0.1 or rs[j][2] <= 0.0:
					continue
				if rs[j][side[0]] < lo + 0.3 * (hi - lo) and rs[j - 1][side[0]] < lo + 0.3 * (hi - lo):     # on the ground part of its cycle
					var v: float = ((rs[j][side[1]] - rs[j - 1][side[1]]) / rs[j][2]) / maxf(rs[j][8], 0.1)
					if v > 0.2:                                                                                   # and moving back through the rig
						ratios.append(v)
		ratios.sort()
		if ratios.size() > 4:
			print("%s foot slip: planted-foot backward speed / ground speed, median %.2f (1.0 = no sliding), p25 %.2f, p75 %.2f over %d frames" % [n, ratios[ratios.size() / 2], ratios[ratios.size() / 4], ratios[ratios.size() * 3 / 4], ratios.size()])
		else:
			print("%s foot slip: only %d planted frames" % [n, ratios.size()])
	# jitter at a steady speed: the rig's and the camera's per-frame speed in the middle of the run / sprint
	for n in ["run", "sprint"]:
		rs = sel(n)
		var rv := []
		var cv := []
		var zero := 0
		var steps := []
		var wv := []                                   # speed against the wall clock between frames (what the eye sees)
		for j in range(1, rs.size()):
			if rs[j][1] < marks[n]["press"] + 1.0 or rs[j][1] > marks[n]["release"] - 0.1:
				continue
			var d := Vector2(rs[j][3] - rs[j - 1][3], rs[j][4] - rs[j - 1][4]).length() / maxf(rs[j][2], 0.0001)
			var cd := Vector3(rs[j][13] - rs[j - 1][13], rs[j][14] - rs[j - 1][14], rs[j][15] - rs[j - 1][15]).length() / maxf(rs[j][2], 0.0001)
			rv.append(d)
			cv.append(cd)
			steps.append(Vector2(rs[j][3] - rs[j - 1][3], rs[j][4] - rs[j - 1][4]).length())
			wv.append(Vector2(rs[j][3] - rs[j - 1][3], rs[j][4] - rs[j - 1][4]).length() / maxf(rs[j][1] - rs[j - 1][1], 0.0001))
			if d < 0.01:
				zero += 1
		steps.sort()
		var med: float = steps[steps.size() / 2]
		var odd := steps.filter(func(x): return absf(x - med) > 0.15 * med).size()
		print("%s step per frame: median %.1f mm, %d of %d frames (%.1f%%) off by more than 15%%" % [n, med * 1000.0, odd, steps.size(), odd * 100.0 / steps.size()])
		print("%s rig speed vs the wall clock between frames: sd %.1f%% of the mean (0 = every frame lands exactly where the time says)" % [n, _sd(wv) / maxf(_mean(wv), 0.01) * 100.0])
		print("%s jitter: rig per-frame speed mean %.2f sd %.3f (%.1f%%) min %.2f max %.2f, %d zero-move frames | camera mean %.2f sd %.3f (%.1f%%) min %.2f max %.2f" % [
			n, _mean(rv), _sd(rv), _sd(rv) / maxf(_mean(rv), 0.01) * 100.0, rv.min(), rv.max(), zero, _mean(cv), _sd(cv), _sd(cv) / maxf(_mean(cv), 0.01) * 100.0, cv.min(), cv.max()])

func _mean(a: Array) -> float:
	return a.reduce(func(s, x): return s + x, 0.0) / maxf(a.size(), 1)

func _sd(a: Array) -> float:
	var m := _mean(a)
	return sqrt(a.reduce(func(s, x): return s + (x - m) * (x - m), 0.0) / maxf(a.size(), 1))

# a contact sheet of the 180 degree turn: 12 frames, one every ~50 ms from just before the key change, cropped round the character
func _sheet() -> void:
	await start("sheet")
	rec = false
	p.yaw = 0.0
	key(KEY_W, true)
	await wait(1.2)
	var imgs: Array = []
	var cell := Vector2i(300, 400)
	var tn := now()
	var turned := false
	for i in 12:
		if i == 2:
			key(KEY_W, false)
			key(KEY_S, true)
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		imgs.append(im.get_region(Rect2i(Vector2i(640 - cell.x / 2 - 60, 180), cell)))
		var tt := now() + 0.05
		while now() < tt:
			await process_frame
	stop()
	var sheet := Image.create(cell.x * 6, cell.y * 2, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(Vector2i.ZERO, cell), Vector2i((i % 6) * cell.x, (i / 6) * cell.y))
	sheet.save_png(out.path_join("turn_sheet.png"))
	print("saved turn_sheet.png")
