extends SceneTree
# Windowed, real key events, fixed 120 fps (a virtual clock): does the player slide in a swing pose after a sword swing, as the roll once did?
# A swing's action clip keeps the body for clip length / speed * fraction (character.gd ACTIONS) while the driver's lockout (atk_dur) is
# shorter. For the light hits and the finisher, with W held: how long after the lockout ended (atk_t back to -1) does the swing clip go on
# playing while the player is running? With no key held the clip should play out. The damage frame, the reach and the combo timing are
# read as well, to show they do not change.
# Run: godot --path godot --fixed-fps 120 -s res://tests/swingslide.gd -- <dir>
var out := "user://swing"
var main: Node
var p
var rig
var rows: Array = []                          # per frame: [t, speed, clip, atk_t, action_left, atk_kind, combo, wish_len, velocity length]
var clk := 0.0
var rec := false
var fails := 0
const SWING_CLIPS := ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C", "Sword_Attack", "Sword_Dash_RM"]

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
		rows.append([clk, Vector2(v.x, v.z).length(), rig.ap.current_animation, p.atk_t, rig.action_left, p.atk_kind, p.combo, p.wish.length(), p.atk_dur])
	return false

func start() -> void:
	for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_R, KEY_F]:
		key(k, false)
	rec = false
	p.lock_target = null
	await wait(0.4)
	p.global_position = Vector3(0, 1.0, 95)
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.yaw = 0.0
	p.pitch = -0.12
	p.stats.full()
	p.combat_t = 0.0
	p.combo = 0
	p.combo_t = 0.0
	await wait(1.5)
	rows = []
	rec = true

func tap(k: Key, hold := 0.05) -> void:
	key(k, true)
	await wait(hold)
	key(k, false)

# for each swing (a run of rows with atk_t >= 0): its lockout, the time after it ended during which a swing clip still plays,
# and the speed over that stretch
func swings() -> Array:
	var res: Array = []
	var i := 0
	while i < rows.size():
		var a: float = float(rows[i][3])
		if a >= 0.0 and (i == 0 or float(rows[i - 1][3]) < 0.0 or a < float(rows[i - 1][3]) - 0.0001):      # a swing begins (or the next of a chain)
			var j := i + 1
			while j < rows.size() and float(rows[j][3]) >= float(rows[j - 1][3]) and float(rows[j][3]) >= 0.0:
				j += 1
			if j >= rows.size():
				break
			var ended: bool = float(rows[j][3]) < 0.0                      # false: the next swing of the chain began here
			var kind: String = str(rows[i][5])
			var combo: int = int(rows[i][6])
			var lock: float = float(rows[j][0]) - float(rows[i][0])
			var k := j
			var tail := 0.0
			var spd := 0.0
			var n := 0
			if ended:
				while k < rows.size() and str(rows[k][2]) in SWING_CLIPS and float(rows[k][3]) < 0.0:
					k += 1
				if k > j:
					tail = float(rows[k - 1][0]) - float(rows[j][0])
					for q in range(j, k):
						spd += float(rows[q][1])
						n += 1
			res.append({"kind": kind, "combo": combo, "lock": lock, "tail": tail, "speed": spd / maxf(n, 1.0), "t_end": float(rows[j][0]), "ended": ended})
			i = j
		else:
			i += 1
	return res

func report(n: String) -> Array:
	var sw := swings()
	for s in sw:
		print("%s: %s (combo %d): lockout %.3f s%s" % [n, s.kind, s.combo, s.lock, (", then the swing clip plays %.3f s more at %.1f m/s" % [s.tail, s.speed]) if s.ended else " (chained into the next)"])
	return sw

func _run() -> void:
	await wait(4.0)
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	rig = main.rig_node
	p.stats.set_class("swordsman")
	p.equip_class()
	var lib = rig.lib
	for c in SWING_CLIPS:
		print("clip %s: %.3f s" % [c, lib.get_animation(c).length])
	# 1. W held, a four-hit combo (taps spaced like a player mashing), then keep running
	await start()
	key(KEY_W, true)
	await wait(0.8)
	for i in 4:
		await tap(KEY_F)
		await wait(0.33)
	await wait(1.5)
	rec = false
	var sw := report("W held")
	var fin := {}
	for s in sw:
		if s.kind == "finisher":
			fin = s
	check(not fin.is_empty(), "the combo reaches its finisher")
	if not fin.is_empty():
		check(float(fin.tail) <= 0.06, "W held: the finisher's swing clip hands over to the run within 60 ms of the lockout (%.0f ms)" % (float(fin.tail) * 1000.0))
		check(absf(float(fin.lock) - 0.72) < 0.05, "the finisher's lockout is still 0.72 s (%.3f)" % float(fin.lock))
	for s in sw:
		if s.kind == "light" and s.ended:
			check(float(s.tail) <= 0.06, "W held: a light hit (combo %d) hands over within 60 ms (%.0f ms)" % [int(s.combo), float(s.tail) * 1000.0])
	# 2. no key held: the swing plays out (the clip is not cut short)
	await start()
	for i in 4:
		await tap(KEY_F)
		await wait(0.33)
	await wait(2.0)
	rec = false
	var sw2 := report("no key")
	var fin2 := {}
	for s in sw2:
		if s.kind == "finisher":
			fin2 = s
	if not fin2.is_empty():
		print("no key: the finisher clip plays %.3f s after the lockout" % float(fin2.tail))
		check(float(fin2.tail) > 0.2, "no key held: the swing clip still plays out after the lockout (%.0f ms)" % (float(fin2.tail) * 1000.0))
	for k in [KEY_W, KEY_F]:
		key(k, false)
	print("SWINGSLIDE done, %d failures" % fails)
	quit()
