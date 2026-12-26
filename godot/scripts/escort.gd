extends Node3D
# The escort contract's client (M4.5b, contracts.gd ROUTES, quests.gd objective "escort"): made from the quest state like examiner.gd, nothing saved. While an escort
# contract is taken a client (client.gd: a townsperson with HP, a name plate and a bar) waits on the road 8 m outside a town gate; the talk key starts the walk. The client
# then follows the player along the player's own trail (so it takes the gate and the bridge the player took), 3 to 5 m behind: it walks, jogs when more than 8 m behind
# and stops with "Not so fast!" when the player is more than 25 m ahead. It never leaves the ground or wades into water, and is put 4 m behind the player when it is stuck
# or far away for a while. At the destination (within the objective's r) the objective is done, the client thanks you, cannot be hurt any more and stays until the contract
# ends (turn-in, abandon, failure). Ambushes (E one, D two) spawn at fractions of the route and go for the client (monster.gd `prey`). The client at 0 HP fails the contract
# (Quests.fail). The player's death or a reload puts the client back at the start spot, healed, and the walk must be begun again. Nothing here runs per frame but one
# integer compare while no escort is taken. Prompt: shares the interact key with loot.gd and farm.gd (nearest wins, `prompt_d`).

const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const Client := preload("res://scripts/client.gd")
const Monster := preload("res://scripts/monster.gd")
const Critters := preload("res://scripts/critters.gd")

const TALK_R := 2.8
const GAP_MIN := 3.0                     # stops this close (path distance behind the player)
const GAP_MAX := 5.0
const JOG_GAP := 8.0
const LEAD_MAX := 25.0                   # the player this far ahead: "Not so fast!"
const WALK_V := 2.2
const JOG_V := 5.4
const TRAIL_MAX := 140

var player
var hud
var loot: Node
var prompt_d := INF
var cl: Client = null
var qid := ""                            # the escort contract taken ("" = none)
var oi := 0                              # its escort objective
var obj: Dictionary = {}
var st := "wait"                         # wait (at the start spot) | follow | done (arrived) | fallen
var rev := -1
var pending := false                     # a client is due but the player is indoors: it appears on the street
var start := Vector2.ZERO
var dest := Vector2.ZERO
var trail: Array = []                    # the player's recent places (Vector2), 1 m apart
var ti := 0                              # the trail point the client heads for
var fired: Array = []                    # ambushes already sprung
var ambushers: Array = []
var stuck_t := 0.0
var far_t := 0.0
var chk_t := 0.0
var shout_t := 0.0
var last_pos := Vector2.ZERO
var side_end := Vector3.INF              # where a class quest's client was when it arrived: classfolk.gd stands there from then on

func pos2() -> Vector2:
	return Vector2(cl.global_position.x, cl.global_position.z)

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, World.height(p.x, p.y), p.y)

# water or the deep river: the client does not wade (the town's flat ground is y = 0, the river bed is below -2)
func _wet(p: Vector2) -> bool:
	return World.height(p.x, p.y) < -0.3

# ---------- from the quest state ----------

func _find() -> void:
	qid = ""
	for id in player.quests.active:
		var os := Quests.objectives(str(id))
		for i in os.size():
			if str(os[i].type) != "escort":
				continue
			var side := Quests.is_side(str(id))
			if side and Quests.progress(player.quests, str(id), i) >= 1:
				continue                                   # a class quest's arrived client is classfolk.gd's
			if qid == "" or side:                          # one escort at a time: a class quest's walk goes first
				qid = str(id)
				oi = i
				obj = os[i]
			if side:
				return

func _sync() -> void:
	var was := qid
	_find()
	if qid == "" or qid != was:
		_clear()
	if qid == "":
		return
	if cl == null:
		pending = true
	var arrived := Quests.progress(player.quests, qid, oi) >= 1
	if cl != null and arrived and st != "done":
		_arrive(false)
	elif cl != null and st != "done" and not Quests.live.has(qid):         # the state was replaced (a load): back to the start, the walk begun again
		_reset()

# everything of the last contract goes: the ambushers, the client (a fallen one lies a moment first)
func _clear() -> void:
	_free_ambushers()
	pending = false
	prompt_d = INF
	if cl != null:
		if cl.fallen:
			cl.get_tree().create_timer(4.0).timeout.connect(cl.queue_free)
		else:
			cl.queue_free()
		cl = null
	st = "wait"
	trail.clear()
	fired.clear()
	ti = 0

func _free_ambushers() -> void:
	for m in ambushers:
		if is_instance_valid(m) and m.tamed:                            # a tamed one is the partner now: not ours to free
			m.prey = null
		elif is_instance_valid(m) and m.alive():
			if player.lock_target == m:
				player.lock_target = null
			if player.get("aim_mon") == m:
				player.aim_mon = null
			m.queue_free()
	ambushers.clear()

func _spawn() -> void:
	pending = false
	start = obj.from
	dest = obj.to
	var done := Quests.progress(player.quests, qid, oi) >= 1
	var at: Vector2 = dest if done else start
	var look: Vector2 = start if done else dest
	cl = Client.new()
	add_child(cl)
	cl.make(obj, _ground(at), Vector3(look.x, 0.0, look.y))
	if str(obj.get("dress", "")) == "pilgrim":
		Critters.pilgrim(cl)
	cl.hurt.connect(_hurt)
	st = "done" if done else "wait"
	if done:
		cl.safe = true
	else:
		_set_live(false)
	fired.clear()
	trail.clear()
	ti = 0
	last_pos = at

# the tracker line and the map mark: the HP of the client, and where it is going once the walk has begun
func _set_live(walking: bool) -> void:
	if qid == "":
		return
	var e := {"line": "Escort: %s (HP %d/%d)" % [str(obj.name), cl.hp(), cl.hp_max()]}
	e["mark"] = dest if walking else start
	Quests.live[qid] = e
	player.quest_rev += 1
	rev = player.quest_rev                                          # this change is ours: no need to read the state again

func _hurt() -> void:
	if cl == null or qid == "":
		return
	if cl.fallen:
		st = "fallen"
		player.system("The %s has fallen..." % str(obj.who))
		var id := qid
		Quests.fail(player, id)                                      # (quest_rev changes: _sync clears the client and the ambushers)
		return
	_set_live(st == "follow")

# ---------- per frame ----------

func _process(dt: float) -> void:
	if player == null:
		return
	if player.quest_rev != rev:
		rev = player.quest_rev
		_sync()
	prompt_d = INF
	if cl == null:
		if pending and player.outside_spot == null:
			_spawn()
		return
	var pp: Vector3 = player.global_position
	var pl := Vector2(pp.x, pp.z)
	far_t -= dt
	if far_t <= 0.0:                                                   # its animation is paused when you are far
		far_t = 0.5
		var pm := Node.PROCESS_MODE_INHERIT if pos2().distance_to(pl) < 70.0 else Node.PROCESS_MODE_DISABLED
		var ch: Node = cl.get_child(0)
		if ch.process_mode != pm:
			ch.process_mode = pm
	if cl.fallen:
		return
	if st == "follow":
		if player.dead_t >= 0.0:
			_reset("You fell. %s goes back to the %s gate; begin the walk again." % [str(obj.name), "south" if start.y > 0.0 else "north"])
			return
		_follow(dt, pl)
	elif st == "wait" and player.dead_t < 0.0 and not player.ui_lock:
		var d := pos2().distance_to(pl)
		if d <= TALK_R and absf(cl.global_position.y - pp.y) < 3.0:
			prompt_d = d
			if loot != null and float(loot.prompt_d) <= d:
				return
			if loot != null and loot.farm != null and float(loot.farm.prompt_d) <= d:
				return
			if hud != null:
				hud.offer("%s  Talk to %s" % [Settings.key_name("interact").to_upper(), str(obj.name)], d)
			if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
				begin()

# the talk key: the walk begins
func begin() -> void:
	if cl == null or st != "wait":
		return
	var to: Vector3 = cl.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	cl.act("talk")
	player.play.talks += 1
	cl.speak("Lead on. I will keep close.", 4.0)
	st = "follow"
	trail.clear()
	ti = 0
	stuck_t = 0.0
	trail.append(Vector2(player.global_position.x, player.global_position.z))
	_set_live(true)

# the player fell, or a reload: the client is back at the start, healed; the walk is begun again
func _reset(msg := "") -> void:
	_free_ambushers()
	fired.clear()
	trail.clear()
	ti = 0
	st = "wait"
	cl.stats.full()
	cl._bar_set()
	cl.global_position = _ground(start)
	cl.velocity = Vector3.ZERO
	_set_live(false)
	if msg != "":
		player.system(msg)

func _follow(dt: float, pl: Vector2) -> void:
	if player.outside_spot != null:                                     # indoors: it waits where it stands
		cl.velocity = Vector3.ZERO
		return
	var me := pos2()
	if trail.is_empty() or pl.distance_to(trail[trail.size() - 1]) >= 1.0:
		if not trail.is_empty() and pl.distance_to(trail[trail.size() - 1]) > 30.0:
			trail.clear()                                              # carried off (fast travel): a new trail from here
			ti = 0
		trail.append(pl)
		if trail.size() > TRAIL_MAX:
			trail.remove_at(0)
			ti = maxi(ti - 1, 0)
	while ti < trail.size() - 1 and me.distance_to(trail[ti]) < 0.9:
		ti += 1
	var gap := 0.0
	if not trail.is_empty():
		gap = me.distance_to(trail[ti])
		for k in range(ti, trail.size() - 1):
			gap += trail[k].distance_to(trail[k + 1])
		gap += trail[trail.size() - 1].distance_to(pl)
	else:
		gap = me.distance_to(pl)
	chk_t -= dt
	if chk_t <= 0.0:
		chk_t = 0.25
		_check(me, pl, gap)
		if st != "follow":
			return
	var speed := 0.0
	shout_t -= dt
	if gap > LEAD_MAX:                                                  # the player is far ahead: it stops and calls
		if shout_t <= 0.0:
			shout_t = 6.0
			cl.speak("Not so fast!", 3.0)
	elif gap > JOG_GAP:
		speed = JOG_V
	elif gap > GAP_MAX:
		speed = lerpf(WALK_V + 0.4, JOG_V, (gap - GAP_MAX) / (JOG_GAP - GAP_MAX))
	elif gap > GAP_MIN:
		speed = WALK_V
	if speed <= 0.0 or trail.is_empty():
		cl.velocity = Vector3.ZERO
		return
	var aim: Vector2 = trail[ti] if me.distance_to(trail[ti]) > 0.3 else pl
	var to := aim - me
	var d := to.length()
	if d < 0.05:
		cl.velocity = Vector3.ZERO
		return
	var dir := to / d
	var step := minf(speed * dt, d)
	var nx := me + dir * step
	if _wet(nx):                                                       # never into the water
		cl.velocity = Vector3.ZERO
		stuck_t += dt
		return
	cl.global_position = Vector3(nx.x, lerpf(cl.global_position.y, World.height(nx.x, nx.y), minf(dt * 12.0, 1.0)), nx.y)
	cl.velocity = Vector3(dir.x, 0.0, dir.y) * speed
	cl.yaw = atan2(-dir.x, -dir.y)

# every quarter second: arrival, ambushes, and being stuck or lost
func _check(me: Vector2, pl: Vector2, gap: float) -> void:
	if me.distance_to(dest) <= float(obj.r):
		_arrive(true)
		return
	var total := start.distance_to(dest)
	var f := clampf(1.0 - me.distance_to(dest) / maxf(total, 1.0), 0.0, 1.0)
	var amb: Array = obj.get("ambush", [])
	for k in amb.size():
		if not fired.has(k) and f >= float(amb[k][0]) and _ambush(str(amb[k][1]), int(amb[k][2])):
			fired.append(k)
	var moved := me.distance_to(last_pos)
	last_pos = me
	if gap > JOG_GAP and moved < 0.2:
		stuck_t += 0.25
	elif moved >= 0.2:
		stuck_t = 0.0
	if (stuck_t >= 6.0 and me.distance_to(pl) > 12.0) or me.distance_to(pl) > 70.0:
		var behind := Vector2(sin(player.yaw), cos(player.yaw)) * 4.0     # 4 m behind the player
		var np := pl + behind
		if _wet(np):
			np = pl
		cl.global_position = _ground(np)
		cl.velocity = Vector3.ZERO
		trail.clear()
		trail.append(pl)
		ti = 0
		stuck_t = 0.0

func _arrive(announce: bool) -> void:
	st = "done"
	cl.safe = true
	cl.velocity = Vector3.ZERO
	cl.act("talk")
	if announce:
		cl.speak(str(obj.get("thanks", "Thank you! I can manage from here. Tell the guild you did well.")), 6.0)
		player.system("%s has arrived safely." % str(obj.name))
	Quests.live.erase(qid)
	player.quest_rev += 1
	rev = player.quest_rev
	Quests.mark_done(player, qid, oi)
	rev = player.quest_rev
	_free_ambushers_far()
	if Quests.is_side(qid):
		side_end = cl.global_position
		ambushers.clear()                                  # those still up go on fighting you
		rev = -1                                           # next frame: hand over to classfolk.gd (and to a waiting contract)

# ambushers still alive when the client is safe go for the player now; those far off are let go
func _free_ambushers_far() -> void:
	var pl := Vector2(player.global_position.x, player.global_position.z)
	for m in ambushers.duplicate():
		if is_instance_valid(m) and m.tamed:
			m.prey = null
			ambushers.erase(m)
		elif is_instance_valid(m) and m.alive():
			m.prey = null
			if Vector2(m.global_position.x, m.global_position.z).distance_to(pl) > 60.0:
				m.queue_free()
				ambushers.erase(m)

# ---------- ambush ----------

# `n` monsters of `kind` 14 to 18 m ahead of the client and to its side, on open ground, behind the player's view when it can be; true when they came
func _ambush(kind: String, n: int) -> bool:
	var me := pos2()
	var pl := Vector2(player.global_position.x, player.global_position.z)
	var fwd := (dest - me).normalized()
	var perp := Vector2(-fwd.y, fwd.x)
	var pf := Vector2(-sin(player.yaw), -cos(player.yaw))               # where the player looks
	var best := Vector2.INF
	var best_s := -9.0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for k in 14:
		var side := -1.0 if k % 2 == 0 else 1.0
		var c := me + fwd * rng.randf_range(14.0, 18.0) + perp * side * rng.randf_range(4.0, 9.0)
		if not _open(c):
			continue
		var s := -(c - pl).normalized().dot(pf)                          # behind the player's back scores higher
		if s > best_s:
			best_s = s
			best = c
	if best == Vector2.INF:
		return false
	var made := 0
	for i in n:
		var p := best
		for k in 8:
			var c := best + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.8, 3.2)
			if _open(c):
				p = c
				break
		var m: CharacterBody3D = Monster.new()
		get_parent().add_child(m)
		m.setup(kind, Vector3(p.x, World.height(p.x, p.y) + 0.2, p.y), rng.randi())
		m.player = player
		m.prey = cl
		m.aggro = true
		m.state = "chase"
		m.qkind = str(obj.get("qkind", ""))
		if kind == "bandit":
			m.qkind = "-"                                              # these are not the wanted camp's bandits
		ambushers.append(m)
		made += 1
	cl.speak("Look out!", 3.0)
	player.system("Ambush! %d %s are after %s." % [made, {"bandit": "bandits", "wolf": "wolves"}.get(kind, kind + "s"), str(obj.name)])
	return true

# open ground: dry, outside the town wall and not steep
func _open(p: Vector2) -> bool:
	return World.height(p.x, p.y) > 0.4 and not World.in_town(p.x, p.y, -8.0) and World.slope(p.x, p.y) < 0.7
