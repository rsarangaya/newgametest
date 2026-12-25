extends Control
# The Relationships window (K, or the round button by the bag): the people you have met (relations.gd) in meeting order on the left
# (name, affinity word, a coloured pip), the picked one on the right (where, how met, affinity, note). Built from nodes like the
# quest log; hud.gd opens and closes it (toggle_friends: the player is held, the mouse freed), Esc or K closes it.
# Tests read `sel`, `rows` and `win`.

const Relations := preload("res://scripts/relations.gd")

const W := 780.0                          # the window's size at k = 1
const H := 440.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const TEXT := Color(0.93, 0.95, 1.0)
const DIM := Color(0.65, 0.72, 0.88)

var hud
var is_open := false
var sel := ""                             # the person picked in the list
var k := 1.0
var win: Control
var rows: Array = []                      # the list buttons, in meeting order
var sized := Vector2.ZERO

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)

func open_window() -> void:
	is_open = true
	visible = true
	set_process(true)
	Relations.sync(hud.player)
	var ids := Relations.list(hud.player)
	if not ids.has(sel):
		sel = str(ids[0]) if ids.size() > 0 else ""
	_rebuild()

func close_window() -> void:
	is_open = false
	visible = false
	set_process(false)

func select(id: String) -> void:
	sel = id
	_rebuild()

func _step(d: int) -> void:
	var ids := Relations.list(hud.player)
	if ids.size() > 0:
		select(str(ids[posmod(ids.find(sel) + d, ids.size())]))

func _process(_dt: float) -> void:
	if get_viewport_rect().size != sized:
		_rebuild()

func _input(e: InputEvent) -> void:
	if is_open and e is InputEventKey and e.pressed and not e.echo and (e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down")):
		get_viewport().set_input_as_handled()
		_step(-1 if e.is_action_pressed("ui_up") else 1)

func _gui_input(e: InputEvent) -> void:
	if is_open and e is InputEventMouseButton:
		accept_event()                                    # the window swallows clicks that miss its buttons

func _style(fill: Color, border: Color, bw := 1, pad := 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(int(pad * k))
	return sb

func _lbl(parent: Node, text: String, fs: float, col: Color, f: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f else hud.font)
	l.add_theme_font_size_override("font_size", int(round(fs * k)))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

# a round coloured mark (the affinity pip, or the portrait with the initial)
func _disc(parent: Node, d: float, col: Color, initial := "") -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(d, d) * k
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head: Font = hud.font_head
	var sz := int(round(d * 0.5 * k))
	c.draw.connect(func():
		var mid := c.size * 0.5
		c.draw_circle(mid, mid.x, col.darkened(0.35) if initial != "" else col)
		c.draw_arc(mid, mid.x - 1.0, 0.0, TAU, 40, col.lightened(0.3), maxf(1.5 * k, 1.0), true)
		if initial != "":
			c.draw_string(head, Vector2(0, mid.y + sz * 0.36), initial, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, sz, Color.WHITE))
	parent.add_child(c)
	return c

# the panel on screen (empty when closed)
func window_rect() -> Rect2:
	return (win as Control).get_global_rect() if is_open and is_instance_valid(win) else Rect2()

func _rebuild() -> void:
	sized = get_viewport_rect().size
	k = clampf(minf(sized.x / 1280.0, sized.y / 720.0), 0.9, 1.5)
	if win:
		remove_child(win)
		win.queue_free()
	rows = []
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.035, 0.06, 0.15, 0.95), BRASS, 2, 18.0))
	panel.size = Vector2(W, H) * k
	panel.position = (sized - panel.size) * 0.5
	win = panel
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(10 * k))
	panel.add_child(col)
	var title := _lbl(col, "Relationships", 28, GOLD, hud.font_head)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var line := ColorRect.new()
	line.color = Color(BRASS.r, BRASS.g, BRASS.b, 0.6)
	line.custom_minimum_size.y = 1
	col.add_child(line)
	var ids := Relations.list(hud.player)
	if ids.is_empty():
		var none := _lbl(col, "You don't know anyone here yet.", 19, DIM)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.size_flags_vertical = Control.SIZE_EXPAND_FILL
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(14 * k))
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(row)
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.x = 320.0 * k
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		row.add_child(scroll)
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", int(6 * k))
		scroll.add_child(list)
		for id in ids:
			rows.append(_row(list, str(id)))
		_detail(row)
	var hint := _lbl(col, "Esc or %s: close" % _key(), 13, Color(0.6, 0.66, 0.8))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _key() -> String:
	return load("res://scripts/settings.gd").key_name("friends").to_upper()

func _row(parent: Node, id: String) -> Button:
	var aff := int(hud.player.relations[id].aff)
	var on := id == sel
	var b := Button.new()
	b.name = "rel_" + id
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 44.0 * k
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, _style(Color(0.16, 0.22, 0.42) if on else (Color(0.13, 0.18, 0.34) if st == "hover" else Color(0.08, 0.12, 0.26)),
			BRASS if on else Color(0.45, 0.6, 0.9, 0.4)))
	b.pressed.connect(select.bind(id))
	parent.add_child(b)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12.0 * k
	h.offset_right = -12.0 * k
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", int(8 * k))
	b.add_child(h)
	_disc(h, 12.0, Relations.AFF_COL[aff])
	var nm := _lbl(h, str(Relations.info(id).name), 16, TEXT)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var af := _lbl(h, Relations.affinity_word(aff), 14, Relations.AFF_COL[aff])
	af.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return b

func _detail(parent: Node) -> void:
	var box := PanelContainer.new()
	box.name = "detail"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", _style(Color(0.07, 0.1, 0.23, 0.9), Color(0.45, 0.6, 0.9, 0.5), 1, 16.0))
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * k))
	box.add_child(v)
	var d := Relations.info(sel)
	var aff := int(hud.player.relations[sel].aff)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(14 * k))
	v.add_child(head)
	_disc(head, 56.0, d.col, str(d.name).substr(0, 1))
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(who)
	_lbl(who, str(d.name), 22, GOLD, hud.font_head)
	_lbl(who, str(d.tag), 14, DIM)
	_field(v, "Where", str(d.where))
	_field(v, "How you met", Relations.met_text(hud.player, sel))
	_field(v, "Affinity", Relations.affinity_word(aff), Relations.AFF_COL[aff])
	_field(v, "Note", Relations.note_text(hud.player, sel))

func _field(parent: Node, label: String, text: String, col := TEXT) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	parent.add_child(v)
	_lbl(v, label, 13, DIM)
	_lbl(v, text, 16, col, null, true)
