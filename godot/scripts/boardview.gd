extends Control
# The guild's quest board window (talk key at the board in the guild hall, guild.gd): the jobs of your rank and one above whose earlier job is done.
# The list on the left shows the title and rank (jobs you hold say "Taken"); the page on the right shows the text, objectives, reward and an Accept
# button, with a red warning on a job above your rank. Unregistered players are sent to the receptionist. Same frame, colours, freeze and keys as the
# quest log (questview.gd): hud.gd opens and closes it like a shop window (open_board / close_shop); Esc, the talk key and the X close it.
# The rules are in quests.gd; this only shows them. Built from nodes and rebuilt when the quests, the pick, the message or the window size change.
# Tests read `sel`, `msg` and call select / act_accept.

const Quests := preload("res://scripts/quests.gd")

const W := 860.0                          # the window's size at k = 1
const H := 560.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)

var hud
var is_open := false
var age_open := 0.0                       # seconds since it opened (the press of the talk key that opened it must not close it)
var sel := ""
var msg := ""                             # the last answer to Accept
var k := 1.0
var win: Control
var sig := 0
var builds := 0                           # how many times the window was rebuilt (tests)

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)

# ---------- opening ----------

func open_board() -> void:
	is_open = true
	visible = true
	set_process(true)
	age_open = 0.0
	msg = ""
	_pick()
	sig = 0
	_rebuild()

func close_board() -> void:
	is_open = false
	visible = false
	set_process(false)

func _pl():
	return hud.player

func rank() -> String:
	return str(_pl().guild.get("rank", ""))

# the jobs on the board: those you can take, then those you hold
func ids() -> Array:
	var out: Array = []
	var r := rank()
	if r == "":
		return out
	var q: Dictionary = _pl().quests
	var avail := Quests.board(q, r, int(_pl().guild.get("points", 0)), Quests.player_ctx(_pl()))
	for id in Quests.DEFS:
		if avail.has(id) or (Quests.is_active(q, str(id)) and Quests.rank_n(str(Quests.def(id).get("rank", "F"))) <= Quests.rank_n(r) + 1):
			out.append(str(id))
	return out

func _pick() -> void:
	var l := ids()
	if not l.has(sel):
		sel = str(l[0]) if l.size() > 0 else ""

func select(id: String) -> void:
	sel = id
	msg = ""
	_rebuild()

func act_accept() -> void:
	if sel == "":
		return
	var why := Quests.accept(_pl(), sel)
	if why == "":
		msg = "Quest accepted: %s" % Quests.title(sel)
		_pl()._snd("ui_confirm", -6.0)
	else:
		msg = why
	_rebuild()

# no question to answer in this window (hud.gd asks every shop-like window)
func confirming() -> bool:
	return false

func cancel_confirm() -> bool:
	return false

# ---------- building ----------

func _process(dt: float) -> void:
	if not is_open:
		return
	age_open += dt
	var s := hash([_pl().quest_rev, sel, msg, rank(), get_viewport_rect().size])
	if s != sig:
		_pick()
		_rebuild()

func _gui_input(e: InputEvent) -> void:
	if is_open and e is InputEventMouseButton:
		accept_event()                                    # the window swallows clicks that miss its buttons

func _style(fill: Color, border: Color, bw := 1, round_it := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(round_it)
	sb.set_content_margin_all(int(8.0 * k))
	return sb

func _lbl(parent: Node, text: String, fs: float, col: Color, f: Font = null, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f if f else hud.font)
	l.add_theme_font_size_override("font_size", int(round(fs * k)))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func _btn(parent: Node, text: String, fs: float, cb: Callable, lit := false, enabled := true, tone := Color(0.12, 0.17, 0.34)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not enabled
	b.add_theme_font_override("font", hud.font_head)
	b.add_theme_font_size_override("font_size", int(round(fs * k)))
	b.add_theme_color_override("font_color", Color(1.0, 0.93, 0.74))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_disabled_color", Color(0.5, 0.52, 0.6))
	var edge := GOLD if lit else Color(0.72, 0.58, 0.3)
	b.add_theme_stylebox_override("normal", _style(tone, edge, 2 if lit else 1))
	b.add_theme_stylebox_override("hover", _style(tone.lightened(0.18), GOLD, 2))
	b.add_theme_stylebox_override("pressed", _style(tone.darkened(0.2), GOLD, 2))
	b.add_theme_stylebox_override("disabled", _style(Color(0.1, 0.11, 0.16), Color(0.3, 0.32, 0.4), 1))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _rebuild() -> void:
	if not is_open:
		return
	builds += 1
	var q: Dictionary = _pl().quests
	var vs := get_viewport_rect().size
	position = Vector2.ZERO
	size = vs
	sig = hash([_pl().quest_rev, sel, msg, rank(), vs])
	k = clampf(minf(vs.x * 0.96 / W, vs.y * 0.94 / H), 0.7, 1.5)
	if win != null:
		remove_child(win)
		win.queue_free()
	var dim := Control.new()
	win = dim
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.02, 0.55)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(back)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color(0.04, 0.06, 0.13, 0.98), BRASS, 3, 6))
	panel.position = ((vs - Vector2(W, H) * k) * 0.5).floor()
	panel.size = Vector2(W, H) * k
	panel.custom_minimum_size = panel.size
	dim.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(8.0 * k))
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var t := _lbl(head, "QUEST BOARD", 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(head, "X", 16.0, hud.close_shop, false, true, Color(0.16, 0.12, 0.2)).custom_minimum_size = Vector2(36.0, 30.0) * k
	if rank() == "":
		_lbl(col, "Only registered adventurers may take jobs.\nRegister with the receptionist first.", 17.0, Color(1.0, 0.85, 0.6), null, true)
		_lbl(col, "Esc or the talk key: close", 12.0, Color(0.6, 0.66, 0.8))
		return
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", int(14.0 * k))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var list_sc := ScrollContainer.new()
	list_sc.custom_minimum_size.x = 290.0 * k
	list_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(list_sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", int(5.0 * k))
	list_sc.add_child(list)
	var l := ids()
	if l.is_empty():
		_lbl(list, "No jobs for you right now.\nCome back when you have done more.", 14.0, Color(0.7, 0.74, 0.85), null, true)
	for id in l:
		var taken := Quests.is_active(q, id)
		var b := _btn(list, "[%s] %s%s" % [Quests.def(id).get("rank", "F"), Quests.title(id), "   (taken)" if taken else ""], 14.0, select.bind(id), id == sel)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 34.0 * k
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var page_sc := ScrollContainer.new()
	page_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(page_sc)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", int(8.0 * k))
	page_sc.add_child(page)
	if sel != "" and Quests.has(sel):
		_page(page, q)
	_lbl(col, "Esc or the talk key: close     Finished jobs are handed in at the receptionist", 12.0, Color(0.6, 0.66, 0.8))

func _page(page: Control, q: Dictionary) -> void:
	var d := Quests.def(sel)
	var taken := Quests.is_active(q, sel)
	_lbl(page, Quests.title(sel).to_upper(), 20.0, GOLD, hud.font_head, true)
	_lbl(page, "Rank %s     Given by: %s%s" % [d.get("rank", "F"), d.get("giver", "?"), "     Repeatable" if bool(d.get("repeatable", false)) else ""], 13.0, Color(0.7, 0.78, 0.95), null, true)
	if d.has("exam"):
		_lbl(page, "Rank-up exam: pass it and you become rank %s." % str(d.exam), 14.0, GOLD, null, true)
	elif d.has("trial"):
		_lbl(page, "Class trial: pass it to unlock your class upgrade.", 14.0, GOLD, null, true)
	elif Quests.above_rank(sel, rank()):
		_lbl(page, "Warning: this job is above your rank. It will be dangerous.", 14.0, Color(1.0, 0.45, 0.4), null, true)
	_lbl(page, str(d.get("desc", "")), 15.0, Color(0.95, 0.93, 0.85), null, true)
	_lbl(page, "OBJECTIVES", 13.0, GOLD, hud.font_head)
	for o in Quests.objectives(sel):
		_lbl(page, "[ ] " + Quests.obj_text(o), 15.0, Color(0.9, 0.94, 1.0), null, true)
	_lbl(page, "REWARD", 13.0, GOLD, hud.font_head)
	_lbl(page, Quests.reward_text(sel), 15.0, Color(1.0, 0.9, 0.55), null, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10.0 * k))
	page.add_child(row)
	_btn(row, "Taken" if taken else "Accept", 14.0, act_accept, not taken, not taken).custom_minimum_size = Vector2(140.0, 32.0) * k
	if msg != "":
		_lbl(row, msg, 14.0, Color(0.6, 0.9, 0.6) if msg.begins_with("Quest accepted") else Color(1.0, 0.6, 0.5), null, true)
