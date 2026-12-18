extends Node3D
# A townsperson with a job (guild.gd, interior.gd): stands, sits, works (a looping clip such as Sitting_Idle, Idle_Talking,
# Fixing_Kneeling, Push) or walks a short route, stopping at each point. Talks in a speech bubble: say() for one-off lines,
# talk() for the next of its own `lines` when the player presses E next to it. It is the driver for a character.gd, so it
# offers the same fields the player does. No physics: the owner adds a collider for the ones that stand still.

const Character := preload("res://scripts/character.gd")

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
var wait := 0.0
var speed := 1.15
var body: Node3D
var say: Label3D
var say_t := 0.0

func setup(model: String, at: Vector3, look: Vector3, height := 0.93) -> void:      # folk models are ~1.8 m tall
	global_position = at
	var to := look - at
	yaw = atan2(-to.x, -to.z)
	body = Character.new()
	add_child(body)
	body.setup(load("res://models/" + model + ".glb"), height)
	body.driver = self
	for mi in body.find_children("*", "GeometryInstance3D", true, false):   # no shadows (2 splits), hidden past 40 m: characters are costly
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as GeometryInstance3D).visibility_range_end = 40.0
	say = Label3D.new()
	say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	say.font_size = 40
	say.fixed_size = true                                   # same size on screen near or far
	say.pixel_size = 0.0011
	say.outline_size = 12
	say.no_depth_test = true
	say.render_priority = 10
	say.position = Vector3.UP * 2.15
	say.visible = false
	add_child(say)

func vis_pos() -> Vector3:
	return global_position

func act(a: String) -> void:
	action = a
	action_id += 1

func speak(text: String, secs := 3.5) -> void:
	say.text = text
	say_t = secs

# the line set for a player of this guild rank ("" = not registered): an Array as it is, a Dictionary by rank with "default" as the fallback
func lines_for(rank: String) -> Array:
	if lines is Dictionary:
		return lines.get(rank, lines.get("default", []))
	return lines

# the next of its own lines, in order
func talk(rank := "") -> void:
	var ls: Array = lines_for(rank)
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
	if path.is_empty():
		return
	if wait > 0.0 or say_t > 0.0:                       # stops to talk
		wait -= dt
		velocity = Vector3.ZERO
		return
	var to: Vector3 = path[path_i] - global_position
	to.y = 0
	if to.length() < 0.15:
		path_i = (path_i + 1) % path.size()
		wait = randf_range(1.5, 4.0)
		velocity = Vector3.ZERO
		return
	velocity = to.normalized() * speed
	global_position += velocity * dt
	yaw = atan2(-velocity.x, -velocity.z)
