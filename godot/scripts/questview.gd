extends Control
# The quest log (J): a window like the bag's. hud.gd owns it: it opens and closes it, freezes the player and frees the mouse; J, Esc and the X
# close it (an open question is answered by Esc first). Two tabs: ACTIVE (a list of the quests taken; the one picked shows its text,
# objectives with counts, the reward, a Track toggle and Abandon, which asks first) and DONE (what was finished, and how many times).
# The rules are in quests.gd; this only shows them. Built from nodes and rebuilt when the quests, the tab, the pick or the window size change.
# Tests read `tab`, `sel`, `confirm_id` and call set_tab / select / act_track / act_abandon / confirm_yes / confirm_no.

const Quests := preload("res://scripts/quests.gd")
const Settings := preload("res://scripts/settings.gd")

const W := 860.0                          # the window's size at k = 1
const H := 560.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const TABS := ["ACTIVE", "DONE"]

var hud
var is_open := false
var tab := 0                              # 0 active, 1 done
var sel := ""                             # the quest picked in the list
var confirm_id := ""                      # the quest Abandon is asking about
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

func open_log() -> void:
	is_open = true
	visible = true
	set_process(true)
	confirm_id = ""
	_pick()
	sig = 0
	_rebuild()

func close_log() -> void:
	is_open = false
	visible = false
	set_process(false)
	confirm_id = ""

func _pl():
	return hud.player

func ids() -> Array:
	var q: Dictionary = _pl().quests
	var out: Array = (q.active as Dictionary).keys() if tab == 0 else (q.done as Dictionary).keys()
	if tab == 1:
		out.sort_custom(func(a, b): return Quests.title(a) < Quests.title(b))
	return out

# keeps the pick in the list (the first quest when it is gone)
func _pick() -> void:
	var l := ids()
	if not l.has(sel):
		sel = str(l[0]) if l.size() > 0 else ""

func set_tab(t: int) -> void:
	tab = posmod(t, 2)
	confirm_id = ""
	_pick()
	_rebuild()

func select(id: String) -> void:
	sel = id
	confirm_id = ""
	_rebuild()

func act_track() -> void:
	if tab == 0 and Quests.is_active(_pl().quests, sel):
		Quests.set_track(_pl(), sel, not bool(_pl().quests.active[sel].track))
		_rebuild()

# Abandon asks first (the question's Yes does it)
func act_abandon() -> void:
	if tab == 0 and Quests.is_active(_pl().quests, sel):
		confirm_id = sel
		_rebuild()

func confirm_yes() -> void:
	if confirm_id == "":
		return
	Quests.abandon(_pl(), confirm_id)
	confirm_id = ""
	_pick()
	_rebuild()

func confirm_no() -> void:
	confirm_id = ""
	_rebuild()

func confirming() -> bool:
	return confirm_id != ""

# Esc with a question on the screen answers "no" instead of closing the window; true when it did
func cancel_confirm() -> bool:
	if confirm_id == "":
		return false
	confirm_no()
	return true

# ---------- building ----------

func _process(_dt: float) -> void:
	if not is_open:
		return
	var s := hash([_pl().quest_rev, tab, sel, confirm_id, get_viewport_rect().size])
	if s != sig:
		_pick()
		_rebuild()

func _input(e: InputEvent) -> void:
	if not is_open or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		set_tab(tab + (-1 if e.is_action_pressed("ui_left") else 1))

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
	sig = hash([_pl().quest_rev, tab, sel, confirm_id, vs])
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
	# header: the title, the close button
	var head := HBoxContainer.new()
	col.add_child(head)
	var t := _lbl(head, "QUEST LOG", 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn(head, "X", 16.0, hud.toggle_quests, false, true, Color(0.16, 0.12, 0.2)).custom_minimum_size = Vector2(36.0, 30.0) * k
	# tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", int(8.0 * k))
	col.add_child(tabs)
	for i in 2:
		var n := (q.active as Dictionary).size() if i == 0 else (q.done as Dictionary).size()
		_btn(tabs, "%s (%d)" % [TABS[i], n], 14.0, set_tab.bind(i), tab == i).custom_minimum_size = Vector2(170.0, 30.0) * k
	# body: the list, the page
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", int(14.0 * k))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	var list_sc := ScrollContainer.new()
	list_sc.custom_minimum_size.x = 270.0 * k
	list_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(list_sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", int(5.0 * k))
	list_sc.add_child(list)
	var l := ids()
	if l.is_empty():
		_lbl(list, "No quests taken.\nThe guild board has work." if tab == 0 else "Nothing finished yet.", 14.0, Color(0.7, 0.74, 0.85), null, true)
	for id in l:
		var tracked: bool = tab == 0 and bool(q.active[id].track)
		var txt: String = ("* " if tracked else "") + ("[SIDE] " if Quests.is_side(id) else "") + Quests.title(id) + ("   [ready]" if tab == 0 and Quests.ready(q, id) else "")
		var b := _btn(list, txt, 14.0, select.bind(id), id == sel)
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
	# footer
	_lbl(col, "Left and Right: change tab     Esc or %s: close" % Settings.key_name("quests").to_upper(), 12.0, Color(0.6, 0.66, 0.8))

func _page(page: Control, q: Dictionary) -> void:
	var d := Quests.def(sel)
	_lbl(page, Quests.title(sel).to_upper(), 20.0, GOLD, hud.font_head, true)
	var kind := "SIDE QUEST     " if Quests.is_side(sel) else "Rank %s     " % d.get("rank", "F")
	_lbl(page, "%sGiven by: %s%s" % [kind, d.get("giver", "?"), "     Repeatable" if bool(d.get("repeatable", false)) else ""], 13.0, Color(0.7, 0.78, 0.95), null, true)
	_lbl(page, str(d.get("desc", "")), 15.0, Color(0.95, 0.93, 0.85), null, true)
	if tab == 1:
		_lbl(page, "Completed %d time%s." % [Quests.times_done(q, sel), "" if Quests.times_done(q, sel) == 1 else "s"], 14.0, Color(0.6, 0.9, 0.6))
	else:
		_lbl(page, "OBJECTIVES", 13.0, GOLD, hud.font_head)
		var os := Quests.objectives(sel)
		for i in Quests.shown(q, sel):
			var have := Quests.progress(q, sel, i)
			var g := Quests.goal(os[i])
			var fin := have >= g
			_lbl(page, "%s %s%s" % ["[x]" if fin else "[ ]", Quests.line_text(sel, i, fin), ("   %d/%d" % [have, g]) if g > 1 else ""], 15.0, Color(1.0, 0.85, 0.4) if fin else Color(0.9, 0.94, 1.0), null, true)
	var picks := Quests.choice_lines(q, sel)
	if not picks.is_empty():
		_lbl(page, "CHOICES", 13.0, GOLD, hud.font_head)
		for line in picks:
			_lbl(page, line, 15.0, Color(0.75, 0.92, 1.0), null, true)
	_lbl(page, "REWARD", 13.0, GOLD, hud.font_head)
	_lbl(page, Quests.reward_text(sel, -1, q), 15.0, Color(1.0, 0.9, 0.55), null, true)
	if tab != 0:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(10.0 * k))
	page.add_child(row)
	if confirm_id != "":
		_lbl(row, "Abandon this quest?", 15.0, Color(1.0, 0.7, 0.6))
		_btn(row, "Yes", 14.0, confirm_yes, false, true, Color(0.35, 0.1, 0.12)).custom_minimum_size = Vector2(90.0, 32.0) * k
		_btn(row, "No", 14.0, confirm_no, true).custom_minimum_size = Vector2(90.0, 32.0) * k
	else:
		var on: bool = bool(q.active[sel].track)
		_btn(row, "Tracked" if on else "Track", 14.0, act_track, on).custom_minimum_size = Vector2(130.0, 32.0) * k
		if not Quests.is_tutorial(sel):
			_btn(row, "Abandon", 14.0, act_abandon, false, true, Color(0.3, 0.12, 0.14)).custom_minimum_size = Vector2(130.0, 32.0) * k
