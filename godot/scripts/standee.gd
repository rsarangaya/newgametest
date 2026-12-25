extends Node3D
# A townsperson with a job (guild.gd, interior.gd): stands, sits, works (a looping clip such as Sitting_Idle, Idle_Talking,
# Fixing_Kneeling, Push) or walks a short route, stopping at each point. Talks in a speech bubble: say() for one-off lines,
# talk() for the next of its own `lines` when the player presses E next to it. It is the driver for a character.gd, so it
# offers the same fields the player does. No physics: the owner adds a collider for the ones that stand still.

const Character := preload("res://scripts/character.gd")
const Races := preload("res://scripts/races.gd")
const Screen := preload("res://scripts/screen.gd")
const Quests := preload("res://scripts/quests.gd")

var st := 0                       # always GROUND
var crouch_amt := 0.0
var inp := Vector2.ZERO
var yaw := 0.0
var m_from := Vector3.ZERO
var m_to := Vector3.ZERO
var wall_n := Vector3.ZERO
var land_clock := 9.0
var land_speed := 0.0
var velocity := Vector3.ZERO
var action := ""
var action_id := 0
var loop_clip := ""               # held while standing still: "Sitting_Idle", "Sitting_Talking", "Idle_Talking", "Fixing_Kneeling", "Push", "Dance"
var weapon_model = null            # something in the right hand (character.gd), shown while `combat` is on: the smith's hammer
var combat := false
var title := ""                   # shown in the talk prompt ("the innkeeper"); empty = not someone you talk to
var lines = []                    # Array of lines, or (M4.4a) a Dictionary keyed by the player's guild rank letter with a "default" entry
var line_i := 0
var path: Array = []              # walk between these points (global), waiting a little at each
var path_i := 0
var once := false                 # walk the path once and stop (go), no waiting at the points
var race := ""                    # "" = human, else races.gd's look (as npc.gd)
var face_dir := Vector3.ZERO      # turn (standing) towards this: character.gd ignores a changed `yaw` at rest
var wait := 0.0
var speed := 1.15
var body: Node3D
var say: Label3D
var say_t := 0.0

func setup(model: String, at: Vector3, look: Vector3, height := 0.93, kind := "") -> void:      # folk models are ~1.8 m tall
	race = kind
	global_position = at
	add_to_group("standee")                         # the talk camera keeps them out of the way (hud.gd)
	var to := look - at
	yaw = atan2(-to.x, -to.z)
	body = Character.new()
	add_child(body)
	body.setup(load("res://models/" + model + ".glb"), height)
	body.driver = self
	if race != "":                                  # an elf, beastfolk or dwarf: the same model, another shape and extras
		(body.get_child(0) as Node3D).scale *= Races.scale_of(race)
		Races.dress(body, race)
	for mi in body.find_children("*", "GeometryInstance3D", true, false):   # no shadows (2 splits), hidden past 40 m: characters are costly
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as GeometryInstance3D).visibility_range_end = 40.0
	say = Label3D.new()
	say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	say.font_size = 40
	say.fixed_size = true                                   # same size on screen near or far
	say.pixel_size = 0.0011
	say.outline_size = 12
	say.width = 560.0                                        # about 28 characters a line
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.no_depth_test = true
	say.render_priority = 10
	say.position = Vector3.UP * (2.15 * Races.scale_of(race).y)
	say.visible = false
	say.add_to_group("bubble")                              # popups keep off it (screen.gd)
	add_child(say)

# walk these points (global) once, then stand
func go(points: Array) -> void:
	path = points
	path_i = 0
	wait = 0.0
	say_t = 0.0
	once = true

func vis_pos() -> Vector3:
	return global_position

func act(a: String) -> void:
	action = a
	action_id += 1

func speak(text: String, secs := 3.5) -> void:
	say.text = text
	say_t = secs

# the line set for a player of this guild rank ("" = not registered): an Array as it is, a Dictionary by rank with "default" as the fallback.
# A dictionary may also be keyed by quest state, the most specific first: a choice "flour.kobold=feed", "done:flour", "active:flour"; then the rank.
func lines_for(rank: String, quests := {}) -> Array:
	if lines is Dictionary:
		var by_state := _state_key(quests)
		if by_state != "":
			return lines[by_state]
		return lines.get(rank, lines.get("default", []))
	return lines

func _state_key(quests: Dictionary) -> String:
	if quests.is_empty():
		return ""
	var best := ""
	var score := 0
	for k in lines:
		var key := str(k)
		var s := 0
		if key.contains("="):
			if Quests.choice(quests, key.get_slice("=", 0)) == key.get_slice("=", 1):
				s = 3
		elif key.begins_with("done:"):
			if Quests.times_done(quests, key.trim_prefix("done:")) > 0:
				s = 2
		elif key.begins_with("active:") and Quests.is_active(quests, key.trim_prefix("active:")):
			s = 1
		if s > score:
			score = s
			best = key
	return best

# the next of its own lines, in order
func talk(rank := "", quests := {}) -> void:
	var ls: Array = lines_for(rank, quests)
	if ls.is_empty():
		return
	speak(ls[line_i % ls.size()], 4.5)
	line_i += 1
	if loop_clip == "" and path.is_empty():
		act("talk")

func _process(dt: float) -> void:
	say_t -= dt
	say.visible = say_t > 0.0
	say.modulate.a = clampf(say_t * 2.0, 0.0, 1.0)
	if say.visible and Screen.under_window(say):            # not round the desk or appraisal panel
		say.visible = false
	if path.is_empty():
		return
	if wait > 0.0 or say_t > 0.0:                       # stops to talk
		wait -= dt
		velocity = Vector3.ZERO
		return
	var to: Vector3 = path[path_i] - global_position
	to.y = 0
	if to.length() < 0.15:
		velocity = Vector3.ZERO
		if once:
			path_i += 1
			if path_i >= path.size():
				path = []
				path_i = 0
				once = false
			return
		path_i = (path_i + 1) % path.size()
		wait = randf_range(1.5, 4.0)
		return
	velocity = to.normalized() * speed
	global_position += velocity * dt
	yaw = atan2(-velocity.x, -velocity.z)
