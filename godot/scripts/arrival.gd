extends CanvasLayer
# The arrival (M4.6b): after the opening's flash a camera flies over Aldwick, down over the plaza where the townsfolk (some of them
# elves, beastfolk and dwarves) walk, and ends behind the player; then you say a few lines. The world runs, the player is held and
# the HUD hidden; no window key, pause or save works. It ends in main.arrived(). Words are in cheats.gd (LINES.arrival).
# Keys: Esc skips to the end (no question); Space / Enter / E / click completes a typing line, then advances.

const Cheats := preload("res://scripts/cheats.gd")
const Settings := preload("res://scripts/settings.gd")
const Opening := preload("res://scripts/opening.gd")
const Races := preload("res://scripts/races.gd")
const World := preload("res://scripts/world.gd")
const Pointer := preload("res://scripts/pointer.gd")

const PAN_TIME := 6.0
const TYPE_SPEED := 45.0
# the flight: camera positions and what they look at; the last of each is the game camera behind the player
const EYES := [Vector3(20, 34, 92), Vector3(8, 17, 50), Vector3(0.6, 6.0, 23)]      # the low point is over the south road: clear of the trees
const LOOKS := [Vector3(0, 4, 12), Vector3(0, 2, 6), Vector3(0.5, 1.0, 3)]
const SPOTS := {                                     # where the non-humans walk for the pan: from, to (x, z)
	"elf": [Vector2(-4.5, 6.5), Vector2(-9, 10)],
	"wolf": [Vector2(3.5, 7.5), Vector2(9, 4)],
	"dwarf": [Vector2(-6.5, 2.5), Vector2(-7, 12)],
	"cat": [Vector2(5.0, 3.0), Vector2(8, -3)],
}

var main: Node
var stage := "pan"                   # pan | talk (tests read it)
var t := 0.0
var line := 0
var typed := 0.0
var line_len := 0
var cam: Camera3D                     # the pan's own camera (null once the game camera is back)
var finish_in := -1                  # >= 0: physics ticks until the game takes over (the key that ended it must not jump or strike)

var dialog: PanelContainer
var name_lbl: Label
var text_lbl: Label
var more_lbl: Label
var skip_lbl: Label

func _ready() -> void:
	layer = 25
	var hud: CanvasLayer = main.hud_node
	hud.visible = false
	hud.process_mode = Node.PROCESS_MODE_DISABLED              # no window keys, no tooltips, the feed waits
	main.player.ui_lock = true
	main.player.velocity = Vector3.ZERO
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	_build_ui()
	_steer()
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 1600.0
	main.add_child(cam)
	_fly(0.0)
	cam.make_current()

# put one of each non-human on the plaza, walking, so the pan has them in shot
func _steer() -> void:
	var left := SPOTS.duplicate()
	for n in main.people_list:
		if left.has(n.race):
			var s: Array = left[n.race]
			var a: Vector2 = s[0]
			var b: Vector2 = s[1]
			n.global_position = Vector3(a.x, World.height(a.x, a.y), a.y)
			n.target = Vector3(b.x, 0, b.y)
			n.wait = 0.0
			n.velocity = Vector3.ZERO
			left.erase(n.race)

# ---------- the pan ----------

# u = 0..1 along the flight, ending exactly on the game camera (which follows the player all along)
func _fly(u: float) -> void:
	var rig: Camera3D = main.cam_node.cam
	var end := rig.global_position
	var eyes: Array = EYES + [end]
	var looks: Array = LOOKS + [end - rig.global_transform.basis.z * 10.0]
	var s := smoothstep(0.0, 1.0, u)
	var seg := mini(int(s * 3.0), 2)
	var w := s * 3.0 - seg
	cam.position = _spline(eyes, seg, w)
	cam.look_at(_spline(looks, seg, w))
	cam.fov = lerpf(62.0, rig.fov, smoothstep(0.6, 1.0, u))

func _spline(p: Array, i: int, w: float) -> Vector3:
	var a: Vector3 = p[i]
	var b: Vector3 = p[i + 1]
	return a.cubic_interpolate(b, p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], w)

func _end_pan() -> void:
	if cam == null:
		return
	main.cam_node.cam.make_current()
	cam.queue_free()
	cam = null

# ---------- the frame ----------

func _process(dt: float) -> void:
	if finish_in >= 0:
		return
	dt = minf(dt, 0.1)                               # the first frame after the story can be long
	if stage == "pan":
		t += dt
		_fly(clampf(t / PAN_TIME, 0.0, 1.0))
		if t >= PAN_TIME:
			_end_pan()
			stage = "talk"
			_say(0)
	elif typing():
		typed += dt * TYPE_SPEED
		text_lbl.visible_characters = mini(int(typed), line_len)
		if not typing():
			more_lbl.modulate.a = 1.0

func _physics_process(_dt: float) -> void:
	if finish_in > 0:
		finish_in -= 1
	elif finish_in == 0:
		_finish()

# ---------- the words ----------

func typing() -> bool:
	return dialog.visible and text_lbl.visible_characters >= 0 and text_lbl.visible_characters < line_len

func _say(i: int) -> void:
	line = i
	dialog.visible = true
	name_lbl.text = "You"
	text_lbl.text = str(Cheats.LINES.arrival[i])
	line_len = text_lbl.text.length()
	typed = 0.0
	text_lbl.visible_characters = 0
	more_lbl.modulate.a = 0.0

func advance() -> void:
	if stage != "talk" or finish_in >= 0:
		return
	if typing():
		text_lbl.visible_characters = line_len
		typed = line_len
		more_lbl.modulate.a = 1.0
	elif line + 1 < Cheats.LINES.arrival.size():
		_snd("ui_hover", -14.0, 1.2)
		_say(line + 1)
	else:
		_end()

# skip or done: the game takes over two physics ticks from now
func _end() -> void:
	_end_pan()
	dialog.visible = false
	skip_lbl.visible = false
	finish_in = 2

func _finish() -> void:
	finish_in = -1
	set_physics_process(false)
	var hud: CanvasLayer = main.hud_node
	hud.process_mode = Node.PROCESS_MODE_INHERIT
	hud.visible = true
	main.player.ui_lock = false
	main.cam_node.first = false
	main.arrival = null
	main.arrived()
	queue_free()

func _snd(n: String, db := 0.0, pitch := 1.0) -> void:
	if main.sfx_node:
		main.sfx_node.play(n, db, pitch)

# ---------- input ----------

# everything is taken here, before the game or the menus can see it
func _input(e: InputEvent) -> void:
	if e is InputEventKey:
		get_viewport().set_input_as_handled()
		if not e.pressed or e.echo or finish_in >= 0:
			return
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if k == KEY_ESCAPE:
			_end()
		elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == int(Settings.keys.get("interact", KEY_E)):
			advance()
	elif e is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			advance()

# ---------- the look ----------

func _label(parent: Node, text: String, size: int, col: Color, head := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", main.menu.font_head if head else main.menu.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _build_ui() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	dialog = PanelContainer.new()                 # the opening's dialogue box
	dialog.add_theme_stylebox_override("panel", Opening._glass(2))
	dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog.anchor_left = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_top = 1.0
	dialog.anchor_bottom = 1.0
	dialog.offset_top = -20.0
	dialog.offset_bottom = -20.0
	dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dialog.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialog.visible = false
	ui.add_child(dialog)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog.add_child(v)
	name_lbl = _label(v, "", 21, Color(1.0, 0.84, 0.48), true)
	text_lbl = _label(v, "", 22, Color(0.93, 0.95, 1.0))
	text_lbl.custom_minimum_size = Vector2(820, 66)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	more_lbl = _label(v, "Space / click  >", 14, Color(0.65, 0.78, 1.0))
	more_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	more_lbl.modulate.a = 0.0
	skip_lbl = _label(ui, "Esc: skip", 16, Color(0.95, 0.96, 1.0))
	skip_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.18))
	skip_lbl.add_theme_constant_override("outline_size", 6)
	skip_lbl.position = Vector2(18, 12)
