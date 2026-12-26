extends Node
# The spar with Corwin (M4.8a, "The Notched Blade"), after Brann's brawl (bully.gd, which it leaves alone): talk to him and pick "Spar";
# the screen fades, you stand outside The Sleeping Slime and he (monster.gd kind "corwin") stands about 5 m off. Not lethal
# (player.brawl: HP never below 1) and he never dies: at 0 HP he yields, and the spar step is done. Losing or walking off costs nothing:
# talk to him again. A Node (not a Node3D): a room must not switch it off.

const Quests := preload("res://scripts/quests.gd")
const Monster := preload("res://scripts/monster.gd")
const FX := preload("res://scripts/fx.gd")

const RING := 20.0
const RING_SECS := 3.0
const GAP := 5.0
const BEAT := 2.0
const HELP_HP := 0.5                   # he helps you up to this much
const LOSE_LINE := "Up you get. Nothing broken. Come and try me again."
const WIN_LINE := "Ha! There it is. Come inside, we should talk."

var player
var hud
var interior: Node3D
var state := ""                        # "": nothing, "fight", "after" (the beat before the fade)
var foe: Node3D = null
var centre := Vector3.ZERO
var ring_t := 0.0

func _step_on() -> bool:
	var i := Quests.current(player.quests, "notched_1")
	return i >= 0 and str(Quests.objectives("notched_1")[i].type) == "spar"

func _start() -> void:
	state = "fight"
	player.brawl = true
	player.brawl_down = false
	ring_t = 0.0
	if interior.inside != "":
		interior.leave(_spawn)
	else:
		_spawn()

# outside the inn door (inside the black of the leave fade)
func _spawn() -> void:
	var b: Dictionary = {}
	for x in interior.buildings:
		if x.id == "inn":
			b = x
	var f: Vector3 = b.face_out
	var at: Vector3 = player.global_position
	foe = Monster.new()
	foe.player = player
	get_parent().add_child(foe)
	var bp := at + f * GAP
	foe.setup("corwin", bp + Vector3.UP * 0.3, randi())
	foe.contract_foe = true
	foe.yaw = atan2(-f.x, -f.z)
	foe.rotation.y = foe.yaw
	centre = at + f * (GAP * 0.5)
	foe.home = centre
	foe.blind_t = 2.0                  # he sets his feet before he comes on
	foe.wait = 3.0
	foe.bar_t = 9999.0

func _process(dt: float) -> void:
	if player == null:
		return
	if state == "":
		if player.spar_wanted and not hud.talk_open and not hud.ui_open() and not interior.busy:
			player.spar_wanted = false
			if _step_on():
				_start()
		return
	if state != "fight":
		return
	if interior.busy:
		return
	if interior.inside != "" or player.dead_t >= 0.0 or not _step_on():      # went indoors, died, or dropped the quest: off
		_cleanup()
		return
	if foe == null or not is_instance_valid(foe):
		_cleanup()
		return
	if player.brawl_down:
		_end(false)
	elif foe.yielded:
		_end(true)
	elif Vector2(player.global_position.x - centre.x, player.global_position.z - centre.z).length() > RING:
		ring_t += dt
		if ring_t >= RING_SECS:
			player.system("You walked away from the spar.")
			_end(false)
	else:
		ring_t = 0.0

func _end(won: bool) -> void:
	state = "after"
	foe.status("blind", 30.0)          # he stands down
	foe.atk_t = -1.0
	var up := foe.global_position + Vector3.UP * 2.6
	if won:
		Quests.spar_won(player, "corwin")
		player.system("Corwin: %s" % WIN_LINE)
		FX.popup(get_parent(), up, "Well struck!", Color(1.0, 0.9, 0.6), 1.2)
	else:
		player.stats.hp = maxf(player.stats.hp, player.stats.max_hp() * HELP_HP)
		player.system("Corwin: %s" % LOSE_LINE)
		FX.popup(get_parent(), up, "Up you get.", Color(0.85, 0.9, 1.0), 1.1)
	get_tree().create_timer(BEAT).timeout.connect(func():
		if state == "after":
			interior.fade_beat(_cleanup))

func _cleanup() -> void:
	player.brawl = false
	player.brawl_down = false
	if foe != null and is_instance_valid(foe):
		foe.queue_free()
	foe = null
	state = ""

func _exit_tree() -> void:
	if player != null and is_instance_valid(player):
		player.brawl = false
