extends Node
# Wren's range (M4.8b, "One Arrow"): a timed round of five straw men sliding on their lines 12 to 20 m out behind the low fence. Only your
# arrows count (projectile.gd: the targets are in "arrow_targets", not "monsters", so blows, spells and lock-on never reach them). Start by
# talking to her; all five hit finishes the quest step; time out, walking off, a window, dying or a door ends the round (nothing saved).
# A Node (not a Node3D): a room must not switch it off, so it can end a round when you go in.

const Quests := preload("res://scripts/quests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const World := preload("res://scripts/world.gd")
const Critters := preload("res://scripts/critters.gd")
const FX := preload("res://scripts/fx.gd")

const QUEST := "one_arrow_1"
const LEAVE := 30.0                    # this far from the fence, the round is off
const WIDTH := 4.5                     # each target slides this far either way of its lane
const PACE := [0.45, 0.55, 0.38, 0.5, 0.42]

var player
var hud
var interior: Node3D
var state := ""                        # "": nothing, "round", "after" (all hit, they lie a moment)
var targets: Array = []                # the nodes, five while a round runs
var t_left := 0.0
var hits := 0
var clock := 0.0
var after_t := 0.0
var shown := -1                        # the second on the tracker
var still := false                     # tests hold them still

func _step_on() -> bool:
	var i := Quests.current(player.quests, QUEST)
	return i >= 0 and str(Quests.objectives(QUEST)[i].type) == "range"

func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, World.height(x, z), z)

func start() -> void:
	_clear()
	state = "round"
	hits = 0
	clock = 0.0
	t_left = ClassQ.RANGE_SECS
	for i in ClassQ.TARGETS.size():
		var spot: Vector3 = ClassQ.TARGETS[i]
		var tg := Critters.target()
		get_parent().add_child(tg)
		tg.position = _ground(spot.x, spot.y + WIDTH * sin(spot.z))
		tg.add_to_group("arrow_targets")
		tg.set_meta("hit", _hit.bind(tg))
		targets.append(tg)
	_live()
	player.system("Wren: Loose when you are ready. Forty seconds.")

func _hit(tg: Node3D) -> void:
	if state != "round" or not tg.is_in_group("arrow_targets"):
		return
	tg.remove_from_group("arrow_targets")
	hits += 1
	FX.popup(get_parent(), tg.global_position + Vector3.UP * 1.9, "Hit!", Color(1.0, 0.85, 0.4), 1.2)
	FX.burst(get_parent(), tg.global_position + Vector3.UP * 1.2, Color(0.95, 0.8, 0.45), 14, 3.0)
	player._snd("hit", -6.0, 1.3)
	create_tween().tween_property(tg, "rotation:z", PI * 0.47, 0.25).set_trans(Tween.TRANS_BOUNCE)       # it topples back
	if hits >= targets.size():
		state = "after"
		after_t = 1.2
		Quests.live.erase(QUEST)
		var i := Quests.current(player.quests, QUEST)
		Quests.mark_done(player, QUEST, i)
		player.quest_rev += 1
		player.system("Wren: Five of five. Come and talk to me.")
		get_parent().class_node.say("wren", "Five of five!")
	else:
		_live()

# the tracker line: hits and time left
func _live() -> void:
	shown = int(ceil(t_left))
	Quests.live[QUEST] = {"line": "Targets %d/%d    0:%02d" % [hits, targets.size(), shown], "mark": ClassQ.WREN_AT}
	player.quest_rev += 1

func _clear() -> void:
	for tg in targets:
		if is_instance_valid(tg):
			tg.remove_from_group("arrow_targets")
			tg.queue_free()
	targets.clear()

# the round is over (time out, or you walked off, opened a window...): the step stays as it was
func stop(msg := "") -> void:
	if state == "":
		return
	state = ""
	_clear()
	if Quests.live.has(QUEST):
		Quests.live.erase(QUEST)
		player.quest_rev += 1
	if msg != "":
		player.system(msg)

func _process(dt: float) -> void:
	if player == null:
		return
	if state == "":
		if player.range_wanted and not hud.talk_open and not hud.ui_open():
			player.range_wanted = false
			if _step_on():
				start()
		return
	if state == "after":
		after_t -= dt
		if after_t <= 0.0:
			stop()
		return
	var pp: Vector3 = player.global_position
	if hud.ui_open() or player.dead_t >= 0.0 or interior.inside != "" or player.outside_spot != null or not _step_on() \
			or Vector2(pp.x - ClassQ.FIRE_AT.x, pp.z - ClassQ.FIRE_AT.y).length() > LEAVE:
		stop("The round is off. Talk to Wren to try again.")
		return
	if not still:
		clock += dt
	for i in targets.size():
		var tg: Node3D = targets[i]
		if not tg.is_in_group("arrow_targets"):
			continue
		var spot: Vector3 = ClassQ.TARGETS[i]
		tg.position = _ground(spot.x, spot.y + WIDTH * sin(spot.z + clock * float(PACE[i])))
	t_left -= dt
	if t_left <= 0.0:
		get_parent().class_node.say("wren", "Not bad. Again?")
		stop("Wren: Not bad. Again? (%d of 5)" % hits)
		return
	if int(ceil(t_left)) != shown:
		_live()

func _exit_tree() -> void:
	Quests.live.erase(QUEST)
