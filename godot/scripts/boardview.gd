extends Control
# The guild's quest board window (talk key at the board in the guild hall, guild.gd): every contract of the world, each with its state (M4.5a, DESIGN
# "Guild board, live"): yours, available, above your rank, locked (with the reason), taken by another party. The list on the left shows the title and
# rank with a coloured state line; the page on the right shows the text, objectives, reward and an Accept button (only on available and above-rank
# contracts; a red warning on the latter; locked and others' pages give the reason instead). Unregistered players are sent to the receptionist. Same frame, colours, freeze and keys as the
# quest log (questview.gd): hud.gd opens and closes it like a shop window (open_board / close_shop); Esc, the talk key and the X close it.
# The rules are in quests.gd; this only shows them. Built from nodes and rebuilt when the quests, the pick, the message or the window size change.
# Tests read `sel`, `msg` and call select / act_accept.

const Quests := preload("res://scripts/quests.gd")

const W := 860.0                          # the window's size at k = 1
const H := 560.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
# the state tags (quests.gd listing): the colour of the tag line, and the tone of the list button
const TAG_COL := {"yours": Color(1.0, 0.84, 0.4), "available": Color(0.5, 0.92, 0.5), "above": Color(1.0, 0.62, 0.34), "locked": Color(0.9, 0.5, 0.5), "others": Color(0.78, 0.64, 0.98)}
const TAG_TONE := {"yours": Color(0.2, 0.17, 0.08), "available": Color(0.12, 0.17, 0.34), "above": Color(0.2, 0.14, 0.12), "locked": Color(0.09, 0.1, 0.17), "others": Color(0.15, 0.1, 0.22)}
const TAG_NAME := {"yours": "YOURS", "available": "AVAILABLE", "above": "ABOVE YOUR RANK", "locked": "LOCKED", "others": "TAKEN"}

var hud
var is_open := false
var age_open := 0.0                       # seconds since it opened (the press of the talk key that opened it must not close it)
var sel := ""
var msg := ""                             # the last answer to Accept
var frame: PanelContainer                  # the panel built by _rebuild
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
	Quests.ensure_board(_pl())                       # a card with no contracts yet (an old save) gets its first set
	Quests.flag(_pl(), "board_open")
	for e in rows():                                 # the tutorial's one job is picked for you
		if e.has("tutorial"):
			sel = str(e.id)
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

# every entry of the board, in order: [{"id", "state", "why"}] (quests.gd listing)
func rows() -> Array:
	if rank() == "":
		return []
	return Quests.listing(_pl().quests, rank(), int(_pl().guild.get("points", 0)), Quests.player_ctx(_pl()))

# the jobs you hold or can take (the rows that are not locked or another party's)
func ids() -> Array:
	var out: Array = []
	for e in rows():
		if str(e.state) in ["yours", "available", "above"]:
			out.append(str(e.id))
	return out

func state_of(id: String) -> Dictionary:
	for e in rows():
		if str(e.id) == id:
			return e
	return {}

func _pick() -> void:
	var l: Array = rows().map(func(e): return str(e.id))
	if not l.has(sel):
		sel = str(l[0]) if l.size() > 0 else ""

func select(id: String) -> void:
	sel = id
	msg = ""
	_rebuild()

func act_accept() -> void:
	if sel == "" or not str(state_of(sel).get("state", "")) in ["available", "above"]:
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

# the panel on screen (empty when closed)
func window_rect() -> Rect2:
	return frame.get_global_rect() if is_open and is_instance_valid(frame) else Rect2()

func _rebuild() -> void:
	if not is_open:
		return
	builds += 1
	var q: Dictionary = _pl().quests
	var vs := get_viewport_rect().size
	position = Vector2.ZERO
	size = vs
	sig = hash([_pl().quest_rev, sel, msg, rank(), vs])
	var fit: Dictionary = hud.fit_window(W, H)          # clear of the player frame and the minimap
	k = fit.k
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
	panel.position = fit.o
	frame = panel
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
	list_sc.custom_minimum_size.x = 320.0 * k
	list_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(list_sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", int(5.0 * k))
	list_sc.add_child(list)
	var l := rows()
	if l.is_empty():
		_lbl(list, "No jobs on the board right now.\nCome back later.", 14.0, Color(0.7, 0.74, 0.85), null, true)
	for e in l:
		var id := str(e.id)
		var st := str(e.state)
		var tut: bool = e.has("tutorial")
		var b := _btn(list, "[%s] %s" % [Quests.def(id).get("rank", "F"), Quests.title(id)], 14.0, select.bind(id), id == sel, true, TAG_TONE[st])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size.y = 46.0 * k
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for sn in ["normal", "hover", "pressed", "disabled"]:                # room under the title for the state line
			var sb := b.get_theme_stylebox(sn) as StyleBoxFlat
			sb.content_margin_top = 3.0 * k
			sb.content_margin_bottom = 19.0 * k
		var tag := _lbl(b, "TUTORIAL" if tut else _tag_text(st, str(e.why)), 11.0, GOLD if tut else TAG_COL[st])
		tag.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		tag.offset_left = 10.0 * k
		tag.offset_right = -6.0 * k
		tag.offset_top = -19.0 * k
		tag.offset_bottom = -2.0 * k
		tag.clip_text = true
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

# the line under a list entry's title
func _tag_text(st: String, why: String) -> String:
	match st:
		"locked":
			return "LOCKED: " + why.trim_suffix(".")
		"others":
			return why.trim_suffix(".")
	return TAG_NAME[st]

func _page(page: Control, q: Dictionary) -> void:
	var d := Quests.def(sel)
	var taken := Quests.is_active(q, sel)
	var e := state_of(sel)
	var st := str(e.get("state", ""))
	_lbl(page, Quests.title(sel).to_upper(), 20.0, GOLD, hud.font_head, true)
	_lbl(page, "Rank %s     Given by: %s%s" % [d.get("rank", "F"), d.get("giver", "?"), "     Repeatable" if bool(d.get("repeatable", false)) else ""], 13.0, Color(0.7, 0.78, 0.95), null, true)
	if d.has("exam"):
		_lbl(page, "Rank-up exam: pass it and you become rank %s." % str(d.exam), 14.0, GOLD, null, true)
	elif d.has("trial"):
		_lbl(page, "Class trial: pass it to unlock your class upgrade.", 14.0, GOLD, null, true)
	elif st == "above":
		_lbl(page, "Warning: this job is above your rank. It will be dangerous.", 14.0, Color(1.0, 0.45, 0.4), null, true)
	if st == "locked":
		_lbl(page, "Locked: %s" % str(e.why), 14.0, TAG_COL.locked, null, true)
	elif st == "others":
		_lbl(page, str(e.why), 14.0, TAG_COL.others, null, true)
	elif st == "yours":
		_lbl(page, "You hold this job.", 14.0, TAG_COL.yours, null, true)
	elif Quests.rank_n(str(d.get("rank", "F"))) < Quests.rank_n(rank()):
		_lbl(page, "Below your rank: it pays half the guild points.", 13.0, Color(0.7, 0.78, 0.95), null, true)
	_lbl(page, str(d.get("desc", "")), 15.0, Color(0.95, 0.93, 0.85), null, true)
	_lbl(page, "OBJECTIVES", 13.0, GOLD, hud.font_head)
	for o in Quests.objectives(sel):
		_lbl(page, "[ ] " + Quests.obj_text(o), 15.0, Color(0.9, 0.94, 1.0), null, true)
	_lbl(page, "REWARD", 13.0, GOLD, hud.font_head)
	_lbl(page, Quests.reward_text(sel), 15.0, Color(1.0, 0.9, 0.55), null, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10.0 * k))
	page.add_child(row)
	if st == "locked" or st == "others":                       # nothing to press: the reason is above
		return
	_btn(row, "Taken" if taken else "Accept", 14.0, act_accept, not taken, not taken).custom_minimum_size = Vector2(140.0, 32.0) * k
	if msg != "":
		_lbl(row, msg, 14.0, Color(0.6, 0.9, 0.6) if msg.begins_with("Quest accepted") else Color(1.0, 0.6, 0.5), null, true)
