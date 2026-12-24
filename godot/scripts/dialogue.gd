extends PanelContainer
# The dialogue box in the opening's glass style (a name plate and a typed line) at the bottom of the screen, for scenes that run in
# the world (veteran.gd). The owner takes the input: finish() completes a typing line, typing() says whether there is one.

const Opening := preload("res://scripts/opening.gd")
const TYPE_SPEED := 45.0

var name_lbl: Label
var text_lbl: Label
var more_lbl: Label
var typed := 0.0
var line_len := 0

func setup(font: Font, font_head: Font) -> void:
	add_theme_stylebox_override("panel", Opening._glass(2))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_top = -20.0
	offset_bottom = -20.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	visible = false
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	name_lbl = _label(v, font_head, 21, Color(1.0, 0.84, 0.48))
	text_lbl = _label(v, font, 22, Color(0.93, 0.95, 1.0))
	text_lbl.custom_minimum_size = Vector2(820, 66)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	more_lbl = _label(v, font, 14, Color(0.65, 0.78, 1.0))
	more_lbl.text = "Space / click  >      Esc: skip"
	more_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _label(parent: Node, f: Font, size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func say(who: String, text: String) -> void:
	visible = true
	name_lbl.text = who
	text_lbl.text = text
	line_len = text.length()
	typed = 0.0
	text_lbl.visible_characters = 0

func typing() -> bool:
	return visible and text_lbl.visible_characters < line_len

func finish() -> void:
	text_lbl.visible_characters = line_len
	typed = line_len

func tick(dt: float) -> void:
	if typing():
		typed += dt * TYPE_SPEED
		text_lbl.visible_characters = mini(int(typed), line_len)
