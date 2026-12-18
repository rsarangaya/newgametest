extends Node3D
# The examiner of the E-rank exam (M4.3b, quests.gd "exam_e"): a Standee that exists only while the exam is taken. She waits outside the goblin den's gate
# (world.gd DEN); the talk key makes her say the watch has begun (the quest's "talk" objective) and from then on she follows the player in and round the den,
# 6 to 9 m away, never inside a post, tent, crate or the fire (World.den_blocked), through the gate (never through the palisade), and stops at the edge of the
# den's area (AREA_R from its centre) when the player goes further. She has no body: monsters ignore her, nothing can hit or target her. She comments once each
# on the first den kill, the chief engaged, the player badly hurt and the chief down (speech bubble and the system feed). Nothing is saved: she is made again
# from the quest state (a loaded save with the exam taken has her at the gate). Nothing runs per frame while no exam is taken but one integer compare.
# Prompt: shares the interact key with loot.gd (it asks `also`): the nearest wins, each keeps `prompt_d`.

const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const Standee := preload("res://scripts/standee.gd")

const AREA_R := 30.0                     # the den's area: she follows the player inside this, and waits at its edge when he goes out
const NEAR := 5.5                        # she keeps this far from the player at least ...
const FAR := 9.5                         # ... and comes closer when further than this (spots are 7.5 m from the player)
const TALK_R := 2.8
const MODEL := "folk_ranger"
const LINES := ["Take your time. I only watch.", "Five of them, and the chief in the big tent. Mind his swings.", "I will stay out of your way."]

var player
var hud
var loot: Node
var prompt_d := INF
var ex: Standee = null
var rev := -1                            # player.quest_rev when the quest was last read
var said := {}                           # the comments already made: "kill", "chief", "hurt", "down"
var spot := Vector2.ZERO                 # where she wants to stand (recomputed a few times a second)
var spot_t := 0.0
var watch_t := 0.0
var far_t := 0.0

func _den_dir() -> Vector2:
	return Vector2(cos(World.DEN_GATE), sin(World.DEN_GATE))

# the place outside the gate where she waits: a few metres beside the opening, on the road side
func wait_spot() -> Vector2:
	var gd := _den_dir()
	return World.DEN + gd * (World.DEN_R + 2.6) + Vector2(-gd.y, gd.x) * 3.4

func talked() -> bool:
	return Quests.progress(player.quests, "exam_e", 0) >= 1

func pos2() -> Vector2:
	return Vector2(ex.global_position.x, ex.global_position.z)

func _sync() -> void:
	var active: bool = Quests.is_active(player.quests, "exam_e")
	if active and ex == null:
		_spawn()
	elif not active and ex != null:
		ex.queue_free()
		ex = null
		prompt_d = INF

func _spawn() -> void:
	var w := wait_spot()
	ex = Standee.new()
	add_child(ex)
	ex.setup(MODEL, Vector3(w.x, World.height(w.x, w.y), w.y), Vector3(World.DEN.x, 0.0, World.DEN.y), 0.94)
	ex.title = "the examiner"
	ex.lines = LINES
	said.clear()
	if Quests.progress(player.quests, "exam_e", 1) >= 1:         # a save in the middle of the exam: what was done is not commented on again
		said["kill"] = true
	if Quests.progress(player.quests, "exam_e", 2) >= 1:
		said["chief"] = true
		said["down"] = true
	spot = w
	spot_t = 0.0

func _process(dt: float) -> void:
	if player == null:
		return
	if player.quest_rev != rev:
		rev = player.quest_rev
		_sync()
	prompt_d = INF
	if ex == null:
		return
	var pp: Vector3 = player.global_position
	var pl := Vector2(pp.x, pp.z)
	far_t -= dt
	if far_t <= 0.0:                                                   # her animation is paused when you are far
		far_t = 0.5
		var pm := Node.PROCESS_MODE_INHERIT if pos2().distance_to(pl) < 60.0 else Node.PROCESS_MODE_DISABLED
		var ch: Node = ex.get_child(0)
		if ch.process_mode != pm:
			ch.process_mode = pm
	_move(dt, pl)
	watch_t -= dt
	if watch_t <= 0.0:
		watch_t = 0.3
		if talked():
			_watch(pl)
	var live: bool = player.dead_t < 0.0 and not player.ui_lock
	var d := pos2().distance_to(pl)
	if not live or d > TALK_R or absf(ex.global_position.y - pp.y) > 3.0:
		return
	prompt_d = d
	if loot != null and float(loot.prompt_d) <= d:
		return
	if hud != null:
		hud.offer("%s  Talk to the examiner" % Settings.key_name("interact").to_upper(), d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		_talk()

func _talk() -> void:
	var to: Vector3 = ex.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	ex.act("talk")
	player.play.talks += 1
	var first := not talked()
	var line: String = player.quest_talk("examiner")
	if first and talked():
		ex.speak("Show me what you can do. I'll stay out of your way.", 5.0)
	elif line != "":
		ex.speak(line, 5.0)
	else:
		ex.talk()

# ---------- walking ----------

func _inside(p: Vector2) -> int:                                       # -1 inside the palisade, 1 outside, 0 in the gate's lane
	var r := p.distance_to(World.DEN)
	return -1 if r < World.DEN_R - 1.2 else (1 if r > World.DEN_R + 1.2 else 0)

# where she goes next to reach `to`: straight, or through the gate when the palisade is between
func _route(from: Vector2, to: Vector2) -> Vector2:
	var a := _inside(from)
	var b := _inside(to)
	if a * b >= 0 and not (a == 0 and b != 0):
		return to
	var gd := _den_dir()
	var g_in := World.DEN + gd * (World.DEN_R - 2.4)
	var g_out := World.DEN + gd * (World.DEN_R + 2.4)
	if a == -1:
		return g_in if from.distance_to(g_in) > 1.2 else g_out
	if a == 1:
		return g_out if from.distance_to(g_out) > 1.2 else g_in
	return g_out if b == 1 else g_in

func _pick_spot(pl: Vector2, me: Vector2) -> Vector2:
	if not talked():
		return wait_spot()
	if pl.distance_to(World.DEN) > AREA_R:                             # he left the den's area: she waits at its edge, on his side
		return World.DEN + (pl - World.DEN).normalized() * (AREA_R - 1.0)
	var zp := _inside(pl)
	var dme := me.distance_to(pl)
	if dme > NEAR and dme < FAR and not World.den_blocked(me, 0.4) and (zp == 0 or _inside(me) == zp):
		return me                                                       # a good place already: stay
	var base := (me - pl).angle() if dme > 0.5 else (pl - World.DEN).angle()
	var best := me
	for k in 13:                                                        # round the player from where she is, nearest direction first
		var off := ((k + 1) / 2) * (PI / 6.0) * (1.0 if k % 2 == 1 else -1.0)
		var c := pl + Vector2.from_angle(base + off) * 7.5
		if c.distance_to(World.DEN) > AREA_R - 1.0 or World.den_blocked(c, 0.9):
			continue
		if zp != 0 and _inside(c) != zp:
			continue
		best = c
		break
	return best

func _move(dt: float, pl: Vector2) -> void:
	spot_t -= dt
	if spot_t <= 0.0:
		spot_t = 0.35
		spot = _pick_spot(pl, pos2())
	var me := pos2()
	var dest := _route(me, spot)
	var to := dest - me
	var d := to.length()
	if d > 80.0:                                                        # carried far away (fast travel): back to the gate
		var w := wait_spot()
		ex.global_position = Vector3(w.x, World.height(w.x, w.y), w.y)
		ex.velocity = Vector3.ZERO
		return
	if d < 0.35:
		ex.velocity = Vector3.ZERO
		return
	var speed := clampf(d * 1.4, 1.4, 7.5)
	var dir := to / d
	var step := minf(speed * dt, d)
	var next := me
	var moved := false
	for off in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:                  # round what is in the way
		var cand := me + dir.rotated(off) * step
		if not World.den_blocked(cand, 0.2) or World.den_blocked(me, 0.2):
			next = cand
			dir = dir.rotated(off)
			moved = true
			break
	if not moved:
		ex.velocity = Vector3.ZERO
		return
	var gy := World.height(next.x, next.y)
	ex.global_position = Vector3(next.x, lerpf(ex.global_position.y, gy, minf(dt * 12.0, 1.0)), next.y)
	ex.velocity = Vector3(dir.x, 0.0, dir.y) * speed
	ex.yaw = atan2(-dir.x, -dir.y)

# ---------- comments ----------

func _say(key: String, text: String) -> void:
	if said.has(key):
		return
	said[key] = true
	ex.speak(text, 5.0)
	player.system("Examiner: %s" % text)

func _watch(pl: Vector2) -> void:
	if Quests.progress(player.quests, "exam_e", 1) >= 1:
		_say("kill", "Good. Keep going.")
	if Quests.progress(player.quests, "exam_e", 2) >= 1:
		_say("down", "That's the exam. Report to the guild.")
	elif not said.has("chief"):
		for m in get_tree().get_nodes_in_group("monsters"):
			if m.kind == "goblin_chief" and m.alive() and m.aggro and Vector2(m.global_position.x, m.global_position.z).distance_to(pl) < 20.0:
				_say("chief", "That is their chief. Watch his swings: slow, and heavy.")
				break
	if player.dead_t < 0.0 and player.stats.hp < player.stats.max_hp() * 0.3:
		_say("hurt", "You are hurt. Back off if you must: I will wait.")
