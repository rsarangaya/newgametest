extends Node
# The tavern bully (M4.4b, PLANS.md "M4.4b The tavern bully"; DESIGN "Isekai tropes"): Brann the Boulder, a rank D brawler at the bar of The Sleeping Slime.
# A registered rank F newcomer is called out when entering the inn; talking to him twice within 15 s (the first time he taunts, "step outside") starts a brawl:
# the screen fades, the player is outside the inn door and Brann (monster.gd kind "bully") stands about 5 m away. The brawl is not lethal (player.brawl: HP never
# below 1; the blow that would have killed ends the brawl as a loss). Brann never dies: at 0 HP he yields. Win: guild.bully = "won", the title "Tavern Brawler"
# (guild.titles), 80 XP once, and he is a friend with new lines. Loss or forfeit (more than 20 m from the brawl for 3 s, or going into a building): nothing is
# lost or saved, he mocks you and challenges again at the next visit. At rank E or above he only grumbles; the unregistered are nobody to him.
# Not saved: the brawl (a load has none). Only `guild.bully` and `guild.titles` ride in the guild dict. Nothing runs per frame outside a brawl (process is off).

const Relations := preload("res://scripts/relations.gd")
const Monster := preload("res://scripts/monster.gd")
const Standee := preload("res://scripts/standee.gd")
const FX := preload("res://scripts/fx.gd")

const NAME := "Brann the Boulder"
const SIZE := 1.1                         # he is bigger than the townsfolk
const TITLE := "Tavern Brawler"
const WIN_XP := 80
const OFFER_MS := 15000                   # talk to him again within this to start the brawl
const RING := 20.0                        # metres from the brawl centre
const RING_SECS := 3.0                    # beyond it for this long = forfeit
const GAP := 5.0                          # how far in front of the player he stands
const BEAT := 2.0                         # seconds between the end of the brawl and the fade
const CALL_DELAY := 1.0                   # the call-out comes this long after you walk in

const TAUNT := "A Novice playing at adventurer? Step outside. Talk to me again if you've got the guts."
const MOCK := "Back for more, Novice? Step outside. Talk to me again if you've got the guts this time."
const CALL := "Oi, Novice! Fresh from the guild? Come and see what a real adventurer hits like!"
const CALL_AGAIN := "Oi, Novice! Back again? Don't run off this time!"
const LOSS_LINE := "Come back when you've grown some muscle, Novice."
const WIN_LINE := "Enough! Enough... you win."
# the line sets by guild rank ("" = not registered, "default" = D and above); a Standee reads them with lines_for(rank). Once won, WON_LINES replace them.
const LINES := {
	"": ["Not even on the guild's books? Then you're nobody. Move along."],
	"F": [TAUNT],
	"E": ["Hmph. Rank E already. Don't let it go to your head."],
	"default": ["Hmph. A proper adventurer. Don't get in my way."],
}
const WON_LINES := ["Ha! The one who knocked me flat. Drinks are on me... next time.", "Need someone thrown out of a dungeon? Call Brann."]
const WATCH_LINES := ["Fight! Fight!", "Show the Novice how it's done, Brann!"]
const WATCH_MODELS := ["folk_hunter", "folk_farmer"]

var player
var hud
var interior: Node3D
var state := ""                           # "": nothing, "fight", "after" (the beat before the fade)
var offer_until := 0                      # msec (Time.get_ticks_msec) until which a second talk starts the brawl
var calls := 0                            # call-outs made (tests)
var lost := false                         # lost to him this session: he mocks
var brann: Node3D = null                  # the monster
var watchers: Array = []                  # the spectators (Standees)
var centre := Vector3.ZERO
var ring_t := 0.0
var visit_id := 0

func _ready() -> void:
	set_process(false)

func fighting() -> bool:
	return state == "fight"

func rank() -> String:
	return str(player.guild.get("rank", ""))

func won() -> bool:
	return str(player.guild.get("bully", "")) == "won"

# a registered rank F newcomer who has not beaten him yet
func challengeable() -> bool:
	return rank() == "F" and not won()

func _standee() -> Node3D:
	return interior.rooms["inn"].bully

# ---------- in the inn ----------

# called when the player walks into The Sleeping Slime: a challengeable newcomer is called out once per visit
func visit() -> void:
	var s: Node3D = _standee()
	s.lines = WON_LINES if won() else LINES
	if not challengeable():
		return
	visit_id += 1
	var id := visit_id
	get_tree().create_timer(CALL_DELAY).timeout.connect(func():
		if id == visit_id and interior.inside == "inn" and challengeable() and state == "":
			calls += 1
			Relations.meet(player, "brann", "callout", -1)
			var line := CALL_AGAIN if lost else CALL
			s.speak(line, 5.0)
			player.system("%s (Rank D): %s" % [NAME, line]))

# the talk key next to him (interior.gd _talk)
func talk(s: Node3D) -> void:
	var rk := rank()
	if rk == "" or rk != "F" or won():
		s.lines = WON_LINES if won() else LINES
		s.talk(rk)
		return
	var now := Time.get_ticks_msec()
	if now < offer_until:
		offer_until = 0
		if state == "" and not hud.ui_open() and not interior.busy:
			_start(s)
		return
	offer_until = now + OFFER_MS
	Relations.meet(player, "brann", "callout", -1)
	s.speak(MOCK if lost else TAUNT, 5.0)

# ---------- the brawl ----------

func _start(s: Node3D) -> void:
	state = "fight"
	player.brawl = true
	player.brawl_down = false
	ring_t = 0.0
	s.speak("Let's see what you've got!", 3.0)
	interior.leave(_spawn)                   # the same path as walking out: the world is shown again, the player is at the door, the partner rejoins
	set_process(true)

# inside the black of the leave fade: Brann and the spectators go out into the street in front of the inn door
func _spawn() -> void:
	var b: Dictionary = {}
	for x in interior.buildings:
		if x.id == "inn":
			b = x
	var f: Vector3 = b.face_out
	var at: Vector3 = player.global_position
	var main: Node = get_parent()
	brann = Monster.new()
	main.add_child(brann)
	var bp := at + f * GAP
	brann.setup("bully", bp + Vector3.UP * 0.3, randi())
	brann.player = player
	brann.yaw = atan2(-f.x, -f.z)
	brann.rotation.y = brann.yaw
	centre = at + f * (GAP * 0.5)
	brann.home = centre
	brann.blind_t = 2.0                      # he looks you over before he charges (standing: no wandering off meanwhile)
	brann.wait = 3.0
	brann.bar_t = 9999.0                     # his health bar stays up
	var side := Vector3(f.z, 0, -f.x)
	for i in WATCH_MODELS.size():            # two patrons watch from the side of the street
		var w := Standee.new()
		main.add_child(w)
		var wp := at + f * (GAP * 0.5) + side * (3.8 if i == 0 else -4.2) + f * (1.0 + i * 0.8)
		w.setup(WATCH_MODELS[i], Vector3(wp.x, at.y, wp.z), centre)
		w.lines = WATCH_LINES
		w.speak(WATCH_LINES[i], 4.0)
		watchers.append(w)
	set_process(true)

func _process(dt: float) -> void:
	if state != "fight":
		return
	if interior.inside != "" and not interior.busy:       # went back into a building (the door is right there): the brawl is off
		_cleanup()
		return
	if brann == null or not is_instance_valid(brann):
		if not interior.busy and brann != null:
			_cleanup()
		return
	if player.dead_t >= 0.0:
		_cleanup()
		return
	if player.brawl_down:
		_end("lose")
		return
	if brann.yielded:
		_end("win")
		return
	var d := Vector2(player.global_position.x - centre.x, player.global_position.z - centre.z).length()
	if d > RING:
		ring_t += dt
		if ring_t >= RING_SECS:
			_end("forfeit")
	else:
		ring_t = 0.0

func _end(kind: String) -> void:
	if state != "fight":
		return
	state = "after"
	if is_instance_valid(brann):
		brann.status("blind", 30.0)           # he stands down (no chase, no punch)
		brann.atk_t = -1.0
	if kind == "win":
		var g: Dictionary = player.guild
		var t = g.get("titles", [])
		if not (t is Array):
			t = []
		if not (t as Array).has(TITLE):
			(t as Array).append(TITLE)
		g["titles"] = t
		g["bully"] = "won"
		Relations.meet(player, "brann", "callout", -1)
		Relations.set_aff(player, "brann", 2, "beaten")
		player.add_xp(WIN_XP)                  # not gain_xp: a brawl is no kill
		player.system("Title earned: %s" % TITLE)
		player.system("%s: %s" % [NAME, WIN_LINE])
		if is_instance_valid(brann):
			FX.popup(get_parent(), brann.global_position + Vector3.UP * 2.7, "Enough!", Color(1.0, 0.9, 0.6), 1.3)
		for w in watchers:
			w.speak("The Novice did it! Brann went down!", 4.0)
	else:
		lost = true
		if kind == "forfeit":
			player.system("You ran from the fight.")
		player.system("%s: %s" % [NAME, LOSS_LINE])
		if is_instance_valid(brann):
			FX.popup(get_parent(), brann.global_position + Vector3.UP * 2.7, "Ha!", Color(1.0, 0.75, 0.55), 1.2)
	get_tree().create_timer(BEAT).timeout.connect(func():
		if state == "after":
			interior.fade_beat(_cleanup))

# every end path: the brawl floor off, Brann and the spectators removed, Brann standing in the inn again
func _cleanup() -> void:
	player.brawl = false
	player.brawl_down = false
	if brann != null and is_instance_valid(brann):
		brann.queue_free()
	brann = null
	for w in watchers:
		if is_instance_valid(w):
			w.queue_free()
	watchers.clear()
	state = ""
	offer_until = 0
	set_process(false)
	if interior != null and interior.rooms.has("inn"):
		_standee().lines = WON_LINES if won() else LINES

func _exit_tree() -> void:
	if player != null and is_instance_valid(player):
		player.brawl = false
