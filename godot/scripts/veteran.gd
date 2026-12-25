extends Node
# Garrick's scene (M4.6c): once the new adventurer's card is closed and the tutorial's "veteran" step is open, the arms-folded
# veteran in the guild hall walks over, the player is held, he talks (dialogue.gd) and gives pocket money (relations.gd), then
# walks out; the next visit he is back at his spot. guild.gd owns it and calls step() every frame; interior.gd calls reset() when
# the room is left. Keys while it talks: Space / Enter / E / click completes a line then advances; Esc ends it at once (the money
# is given). States: "" waiting, "walk", "talk", "release" (two physics ticks, so the ending key does nothing else),
# "leaving" (walking to the door), "gone" (hidden until the hall is entered again).

const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const Dialogue := preload("res://scripts/dialogue.gd")
const Settings := preload("res://scripts/settings.gd")
const Pointer := preload("res://scripts/pointer.gd")
const Screen := preload("res://scripts/screen.gd")

const STOP_AT := 1.6                # how close he stops
const AISLE_Z := 1.5                # a clear lane across the hall (hall-local), between the tables and the crystal
const WAIT := 0.6                   # a breath after the card is closed
const SPEED := 1.6
const KEEP := 1.5                   # on the way out he stays this far from you (and his feet out of your box on screen)
# hall-local circles (x, z, radius) he must not walk into: the crystal, the counter, the board, the two tables with their seats, the
# arguing pair and the dwarf's barrel
const BLOCKS := [[-2.6, 3.5, 0.7], [-0.9, 4.5, 0.9], [0.9, 4.5, 0.9], [3.4, 4.9, 1.0], [-3.6, -2.2, 1.45], [3.8, -2.6, 1.45], [-4.9, 0.3, 1.0], [6.7, 1.4, 0.8]]

var guild: Node3D
var player: Node3D
var hud: Node
var man: Node3D                      # the Standee
var shape: CollisionShape3D          # his collider, off while he is away from his spot
var home := Vector3.ZERO
var home_yaw := 0.0
var door := Vector3.ZERO             # hall-local way out
var state := ""
var line := 0
var wait_t := 0.0
var ticks := 0
var box: PanelContainer
var layer: CanvasLayer

func setup(g: Node3D, font: Font, font_head: Font) -> void:
	guild = g
	player = g.player
	hud = g.hud
	man = g.onlookers[0]
	home = man.global_position
	home_yaw = man.yaw
	layer = CanvasLayer.new()
	layer.layer = 13
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	box = Dialogue.new()
	box.setup(font, font_head)
	root.add_child(box)
	set_physics_process(false)

# the player is held: no pause, window keys or desk talk
func scene_on() -> bool:
	return state == "walk" or state == "talk" or state == "release"

func talking() -> bool:
	return state == "talk"

func step(dt: float) -> void:
	_refresh()
	if player.dead_t >= 0.0 and scene_on():
		reset()
		return
	match state:
		"":
			if Quests.tutorial_step(player.quests) == "veteran" and not guild.open and guild.reading < 0.0 and not hud.ui_open() and player.dead_t < 0.0:
				wait_t += dt
				if wait_t >= WAIT:
					_start()
			else:
				wait_t = 0.0
		"walk":
			player.ui_lock = true
			if man.path.is_empty() and not hud.ui_open():
				_talk()
		"talk":
			player.ui_lock = true
			box.tick(dt)
			_frame_above_box()
		"leaving":
			if man.path.is_empty():
				man.visible = false
				state = "gone"

# once you have met him he can be talked to, with new lines
func _refresh() -> void:
	if state == "" and man.title == "" and Relations.known(player, "garrick"):       # not while he is on his way out
		man.title = "Garrick"
		man.lines = Relations.GARRICK_AFTER

func _local(p: Vector3) -> Vector3:
	return guild.get_parent().to_local(p)

func _world(p: Vector3) -> Vector3:
	return guild.get_parent().to_global(p)

func _free(p: Vector3) -> bool:
	if absf(p.x) > 6.6 or p.z < -5.6 or p.z > 4.1:
		return false
	for b in BLOCKS:
		if Vector2(p.x - b[0], p.z - b[1]).length() < b[2] + 0.3:
			return false
	return true

func _clear_line(a: Vector3, b: Vector3) -> bool:
	for i in 21:
		var p := a.lerp(b, i / 20.0)
		if i > 0 and not _free(p):
			return false
	return true

# a free spot 1.6 m from the player, the side he faces first, else the nearest free direction
func _spot() -> Vector3:
	var lp := _local(player.global_position)
	var fwd: Vector3 = guild.get_parent().global_transform.basis.inverse() * Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	for i in 16:
		var a := ceili(i / 2.0) * PI / 8.0 * (1.0 if i % 2 == 1 else -1.0)
		var p: Vector3 = lp + fwd.rotated(Vector3.UP, a) * STOP_AT
		p.y = 0.0
		if _free(p):
			return p
	return Vector3(0.0, 0.0, AISLE_Z)

# straight there if nothing is in the way, else by the aisle
func _route(from: Vector3, to: Vector3) -> Array:
	if _clear_line(from, to):
		return [_world(to)]
	return [_world(Vector3(from.x, 0, AISLE_Z)), _world(Vector3(to.x, 0, AISLE_Z)), _world(to)]

func _start() -> void:
	wait_t = 0.0
	state = "walk"
	player.ui_lock = true
	player.velocity = Vector3.ZERO
	player.lock_target = null
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	_collide(false)
	man.loop_clip = "Idle_FoldArms"
	man.speed = SPEED
	man.say_t = 0.0
	man.face_dir = Vector3.ZERO
	man.go(_route(_local(man.global_position), _spot()))

func _talk() -> void:
	state = "talk"
	line = 0
	var to: Vector3 = player.global_position - man.global_position
	man.yaw = atan2(-to.x, -to.z)
	man.face_dir = Vector3(to.x, 0, to.z)
	man.loop_clip = "Idle_Talking"
	var face := atan2(to.x, to.z)                        # face him, a little aside so the camera sees him past the player's shoulder
	var out: Vector3 = _world(door) - player.global_position   # ...turned to the side that leaves the door behind the camera (his way out)
	var turn := 0.9 if Vector3(-sin(face + 0.9), 0.0, -cos(face + 0.9)).dot(out) <= Vector3(-sin(face - 0.9), 0.0, -cos(face - 0.9)).dot(out) else -0.9
	player.yaw = face + turn
	player.pitch = -0.12
	_say()

func _say() -> void:
	box.say("Garrick", Relations.GARRICK_LINES[line])

# the dialogue box sits over the bottom of the screen: the lens is slid down until you stand whole above it (Garrick, farther off,
# stands higher anyway)
func _frame_above_box() -> void:
	var cam := guild.get_viewport().get_camera_3d()
	if cam == null or not box.visible:
		return
	var low := Screen.body_rect(cam, player).end.y
	var over: float = low - (box.get_global_rect().position.y - 14.0)
	if over > 0.5:
		cam.v_offset -= over * Screen.depth(cam, player.global_position) / Screen.factor(cam)

func advance() -> void:
	if state != "talk":
		return
	if box.typing():
		box.finish()
	elif line + 1 < Relations.GARRICK_LINES.size():
		line += 1
		guild._snd("ui_hover", -14.0, 1.2)
		_say()
	else:
		_give()
		_release(false)

# the money, the friend and the step, once (the step guards it)
func _give() -> void:
	if Quests.tutorial_step(player.quests) != "veteran":
		return
	player.money += Relations.POCKET
	player.system("Received %d gold from Garrick" % Relations.POCKET)
	guild._snd("cash", -5.0)
	Relations.meet(player, "garrick", "pocket", 1)
	Quests.flag(player, "veteran")

func skip() -> void:
	_give()
	_release(true)

func _release(skipped: bool) -> void:
	box.visible = false
	var cam := guild.get_viewport().get_camera_3d()
	if cam != null:
		cam.v_offset = 0.0
	state = "release"
	ticks = 2
	man.path = []
	man.velocity = Vector3.ZERO
	man.face_dir = Vector3.ZERO
	man.loop_clip = "Idle_FoldArms"
	if skipped:
		man.visible = false
	set_physics_process(true)

func _physics_process(_dt: float) -> void:
	ticks -= 1
	if ticks > 0:
		return
	set_physics_process(false)
	_free_player()
	if man.visible:
		state = "leaving"
		man.go(_way_out())
	else:
		state = "gone"

# the way to the door: straight, by the aisle, or after stepping aside first, whichever keeps clear of you (KEEP, and his feet never
# in your box as the camera sees it now; _talk turns you so that the door is behind the camera). The shortest clear one.
func _way_out() -> Array:
	var from := _local(man.global_position)
	var starts: Array = [from]
	for rad in [1.0, 2.2]:
		for i in 8:
			var w: Vector3 = from + Vector3(sin(i * PI / 4.0), 0.0, cos(i * PI / 4.0)) * rad
			if _free(w) and _clear_line(from, w):
				starts.append(w)
	var cam := get_viewport().get_camera_3d()
	var body := Screen.body_rect(cam, player)
	var best: Array = []
	var best_score := INF
	for w in starts:
		var routes: Array = [[w, Vector3(w.x, 0, AISLE_Z), Vector3(0.6, 0, AISLE_Z), door]]
		if _clear_line(w, Vector3(door.x, 0, -5.5)):
			routes.append([w, door])
		for route in routes:
			var bad := 0                                 # steps too close or behind you on screen
			var length := 0.0
			var at := from
			for to in route:
				var seg: float = at.distance_to(to)
				for i in range(1, int(seg / 0.15) + 2):
					var p := _world(at.lerp(to, minf(i * 0.15 / maxf(seg, 0.001), 1.0)))
					if Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() < KEEP + 0.05 \
							or (cam != null and not cam.is_position_behind(p) and body.has_point(cam.unproject_position(p))):
						bad += 1
				length += seg
				at = to
			if bad * 100.0 + length < best_score:
				best_score = bad * 100.0 + length
				best = route
	return best.map(func(q): return _world(q))

func _free_player() -> void:
	player.ui_lock = false
	player.click_grace = 0.3
	if hud.playing and not Engine.has_meta("no_capture"):
		Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# the room was left (or the player died): he is at his spot again; a scene without its money plays again on the next visit
func reset() -> void:
	if scene_on():
		box.visible = false
		var cam := guild.get_viewport().get_camera_3d()
		if cam != null:
			cam.v_offset = 0.0
		set_physics_process(false)
		_free_player()
	state = ""
	wait_t = 0.0
	man.path = []
	man.velocity = Vector3.ZERO
	man.global_position = home
	man.yaw = home_yaw
	man.face_dir = Vector3.ZERO
	man.body.face = home_yaw                     # back where he stood, turned as before
	man.body.face_goal = home_yaw
	man.body.face_vel = 0.0
	man.speed = 1.15
	man.loop_clip = "Idle_FoldArms"
	man.visible = true
	_collide(true)

func _collide(on: bool) -> void:
	if shape:
		shape.disabled = not on

# the scene takes its keys before the HUD, the menu or the game can see them
func _input(e: InputEvent) -> void:
	if not scene_on():
		return
	if e is InputEventKey:
		get_viewport().set_input_as_handled()
		if not e.pressed or e.echo or state == "release":
			return
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if k == KEY_ESCAPE:
			skip()
		elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == int(Settings.keys.get("interact", KEY_E)):
			advance()
	elif e is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			advance()
