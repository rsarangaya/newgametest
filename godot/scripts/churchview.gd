extends Control
# The priest's window (talk to the priest in the church): the shop window's frame, colours, keys and sizes (shopview.gd), with two tabs.
#   HEALING: what the blessing would restore (HP, MP, bad effects, a Tamer's partner) with a bar for each, and the offering. One button.
#   RETURN YOUR BLESSINGS: the seven stats with the points spent in each and what each would be after; the offering (the first return is free)
#   and a question before it is done (what comes back, per stat).
# The prices, the lines and the rules are in church.gd; this only shows them and calls it. hud.gd owns the window like the shop's: it opens and
# closes it, freezes the player and frees the mouse; Esc, the talk key and the X close it (an open question is answered by Esc first).
# Drawn here in screen pixels times k and only when something changed. Tests read `L` and `hits` and call the act_* functions.

const Church := preload("res://scripts/church.gd")
const Stats := preload("res://scripts/stats.gd")
const Settings := preload("res://scripts/settings.gd")

const W := 940.0                          # the window's size at k = 1 (the shop window's)
const H := 612.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const COIN := Color(1.0, 0.82, 0.28)
const TABS := ["HEALING", "RETURN YOUR BLESSINGS"]
const ROW_H := 62.0
const ROW_STEP := 70.0
const STAT_H := 40.0
const STAT_STEP := 46.0
const FAR_AWAY := 12.0                    # the player further from where he stood than this was moved out of the room: the window closes

var hud
var is_open := false
var age_open := 0.0                       # seconds since it opened (the press of the talk key that opened it must not close it)
var say_line := ""
var k := 1.0
var win := Rect2()
var L := {}
var hits: Array = []                      # {r, kind, idx, id}: tab, btn, yes, no
var hover: Dictionary = {}
var tab := 0                              # 0 Healing, 1 Return your blessings
var confirm: Dictionary = {}              # the question on the screen: {"kind": "respec", "back": {...}, "total", "cost"}
var msg := ""
var msg_t := 0.0
var anchor := Vector3.ZERO
var say_n := 0
var over: Control

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)

# ---------- opening ----------

func open_church(greeting := "") -> void:
	say_line = greeting if greeting != "" else str((Church.CHURCH.lines as Array)[0])
	is_open = true
	visible = true
	set_process(true)
	age_open = 0.0
	tab = 0
	confirm = {}
	msg = ""
	msg_t = 0.0
	hover = {}
	anchor = hud.player.global_position
	_layout()
	layout_sig = 0
	win_sig = 0
	over_sig = 0
	age = 0.0

func close_church() -> void:
	is_open = false
	visible = false
	set_process(false)
	confirm = {}

func confirming() -> bool:
	return not confirm.is_empty()

# Esc with a question on the screen answers "no" instead of closing the window; true when it did
func cancel_confirm() -> bool:
	if confirm.is_empty():
		return false
	confirm = {}
	_layout()
	return true

func _pl():
	return hud.player

func _money() -> int:
	return int(hud.player.money)

func say(t: String) -> void:
	msg = t
	msg_t = 4.5

func _reply(kind: String) -> void:
	var rs: Array = (Church.CHURCH.replies as Dictionary).get(kind, [])
	if rs.is_empty():
		return
	say_line = str(rs[say_n % rs.size()])
	say_n += 1

func set_tab(t: int) -> void:
	tab = posmod(t, 2)
	confirm = {}
	_layout()

# ---------- what the window shows ----------

func needs() -> Dictionary:
	return Church.heal_needs(_pl())

func heal_cost() -> int:
	return Church.heal_price(_pl())

# the offering's heading: says when the church's thanks are in the price
func _offering_head(cost: int) -> String:
	return "OFFERING  (20% OFF)" if cost > 0 and Church.discount(_pl()) < 1.0 else "OFFERING"

# the line under a price rule, so the rule's numbers still match the price asked
func _thanks(cost: int) -> String:
	return "20% off: the church's thanks." if cost > 0 and Church.discount(_pl()) < 1.0 else ""

func info() -> Dictionary:
	return Church.respec_info(_pl())

# ---------- the services ----------

# the Healing button
func act_heal() -> Dictionary:
	var r := Church.heal(_pl())
	_reply(str(r.kind))
	say(str(r.msg))
	_layout()
	return r

# the Return button: asks first (true when it did); the question's Yes does it
func act_respec() -> Dictionary:
	var inf := info()
	if int(inf.total) <= 0 or not bool(inf.can_pay):
		var r := Church.respec(_pl())                       # refused with its sound and a line
		_reply(str(r.kind))
		say(str(r.msg))
		_layout()
		return r
	confirm = {"kind": "respec", "back": inf.back, "total": inf.total, "cost": inf.cost, "free": inf.free}
	_layout()
	return {"ok": false, "msg": "", "asked": true}

func act_main() -> Dictionary:
	return act_heal() if tab == 0 else act_respec()

func confirm_yes() -> void:
	if confirm.is_empty():
		return
	confirm = {}
	var r := Church.respec(_pl())
	_reply(str(r.kind))
	say(str(r.msg))
	_layout()

func confirm_no() -> void:
	confirm = {}
	_layout()

# the panel on screen (empty when closed)
func window_rect() -> Rect2:
	return win if is_open else Rect2()

# ---------- layout ----------

func _layout() -> void:
	if not is_open:
		return
	var vs := get_viewport_rect().size
	position = Vector2.ZERO
	size = vs
	var fit: Dictionary = hud.fit_window(W, H)          # clear of the player frame and the minimap
	k = fit.k
	var o: Vector2 = fit.o
	win = Rect2(o, Vector2(W, H) * k)
	L.close = Rect2(o + Vector2(W - 44.0, 8.0) * k, Vector2(30.0, 30.0) * k)
	L.say = Rect2(o + Vector2(16.0, 54.0) * k, Vector2(W - 32.0, 34.0) * k)
	L.left = Rect2(o + Vector2(16.0, 96.0) * k, Vector2(520.0, 490.0) * k)
	L.right = Rect2(o + Vector2(548.0, 96.0) * k, Vector2(376.0, 490.0) * k)
	for i in 2:
		L["tab%d" % i] = Rect2(L.left.position + Vector2(10.0 + i * 256.0, 8.0) * k, Vector2(248.0, 30.0) * k)
	L.act = Rect2(L.right.position + Vector2(16.0, 434.0) * k, Vector2(344.0, 42.0) * k)
	hits = []
	for i in 2:
		hits.append({"r": L["tab%d" % i], "kind": "tab", "idx": i, "id": ""})
	for b in ["act", "close"]:
		hits.append({"r": L[b], "kind": "btn", "idx": 0, "id": b})
	if not confirm.is_empty():                       # a question on the screen: only its two buttons answer
		hits = []
		var rows: int = (confirm.back as Dictionary).size()
		var cr := Rect2(win.get_center() - Vector2(240.0, 105.0) * k, Vector2(480.0, 210.0) * k)
		L.confirm = cr
		L.c_yes = Rect2(cr.position + Vector2(70.0, 156.0) * k, Vector2(150.0, 38.0) * k)
		L.c_no = Rect2(cr.position + Vector2(260.0, 156.0) * k, Vector2(150.0, 38.0) * k)
		hits.append({"r": L.c_yes, "kind": "yes", "idx": rows, "id": ""})
		hits.append({"r": L.c_no, "kind": "no", "idx": 0, "id": ""})

func hit_at(p: Vector2) -> Dictionary:
	for i in range(hits.size() - 1, -1, -1):
		if (hits[i].r as Rect2).has_point(p):
			return hits[i]
	return {}

# "ok" (a live button), "poor" (the offering is more than you have: dim, says how much is missing) or "off"
func btn_state(id: String) -> String:
	if id != "act":
		return "ok"
	if tab == 0:
		if not bool(needs().needed):
			return "off"
		return "poor" if _money() < heal_cost() else "ok"
	var inf := info()
	if int(inf.total) <= 0:
		return "off"
	return "ok" if bool(inf.can_pay) else "poor"

func act_label() -> String:
	if tab == 0:
		if not bool(needs().needed):
			return "You are whole"
		var c := heal_cost()
		if _money() < c:
			return "Need %s more G" % _fmt(c - _money())
		return "Receive the blessing" + ("  (free)" if c == 0 else "  (%s G)" % _fmt(c))
	var inf := info()
	if int(inf.total) <= 0:
		return "Nothing to return"
	if not bool(inf.can_pay):
		return "Need %s more G" % _fmt(int(inf.cost) - _money())
	return "Return %d point%s  %s" % [int(inf.total), "" if int(inf.total) == 1 else "s", "(free)" if int(inf.cost) == 0 else "(%s G)" % _fmt(int(inf.cost))]

func _press_btn(id: String) -> void:
	if id == "close":
		hud.close_shop()
		return
	if id == "act" and btn_state("act") != "off":
		act_main()                                      # too poor: church.gd refuses with a sound and a line

func hint_text() -> String:
	return "Enter: %s     Left and Right: change tab     Esc or %s: leave" % ["receive the blessing" if tab == 0 else "return your points", Settings.key_name("interact").to_upper()]

# ---------- input ----------

const REDRAW_MAX := 0.25
var layout_sig := 0
var win_sig := 0
var over_sig := 0
var age := 0.0
var draws := 0

func _process(dt: float) -> void:
	if not is_open:
		return
	msg_t = maxf(msg_t - dt, 0.0)
	age += dt
	age_open += dt
	var pl = hud.player
	if pl.global_position.distance_to(anchor) > FAR_AWAY:         # moved out of the room (a respawn, a test): the church is left behind
		hud.close_shop()
		return
	var st = pl.stats
	var pi := Church.partner_info(pl)
	var ls := hash([get_viewport_rect().size, tab, confirm.is_empty(), st.level, int(round(st.hp)), int(round(st.mp)), st.max_hp(), st.max_mp(), st.points,
			st.spent_total(), int(pl.respecs), int(pl.money), str(pi), (Church.ailments(pl) as Array).size()])
	if ls != layout_sig:
		layout_sig = ls
		_layout()
	var ws := hash([ls, str(hover.get("kind", "")), int(hover.get("idx", 0)), str(hover.get("id", "")), msg, int(minf(msg_t, 0.6) * 30.0) if msg_t > 0.0 else -1, say_line])
	if ws != win_sig:
		win_sig = ws
		queue_redraw()
	var os := hash([ws, confirm.hash()])
	if os != over_sig:
		over_sig = os
		over.queue_redraw()
	if age >= REDRAW_MAX:
		age = 0.0
		_layout()
		queue_redraw()
		over.queue_redraw()

func invalidate() -> void:
	layout_sig = 0
	win_sig = 0
	over_sig = 0

func _input(e: InputEvent) -> void:
	if not is_open or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_KP_ENTER:          # not Space: that is the jump key
		get_viewport().set_input_as_handled()
		if not confirm.is_empty():
			confirm_yes()
		else:
			act_main()
	elif e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		if confirm.is_empty():
			set_tab(tab + (-1 if e.is_action_pressed("ui_left") else 1))

func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseMotion:
		hover = hit_at((e as InputEventMouseMotion).position)
		accept_event()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		hover = hit_at(b.position)
		if b.button_index == MOUSE_BUTTON_LEFT and b.pressed:
			var h := hit_at(b.position)
			match h.get("kind", ""):
				"yes":
					confirm_yes()
				"no":
					confirm_no()
				"btn":
					_press_btn(str(h.id))
				"tab":
					set_tab(int(h.idx))
		accept_event()

# ---------- drawing ----------

func _t(c: CanvasItem, pos: Vector2, s: String, fs: float, col: Color, f: Font = null, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var fnt: Font = f if f else hud.font
	var sz := int(round(fs * k))
	c.draw_string_outline(fnt, pos, s, al, w, sz, 3, Color(0, 0, 0, 0.7 * col.a))
	c.draw_string(fnt, pos, s, al, w, sz, col)

var _sb := StyleBoxFlat.new()

func _box(c: CanvasItem, r: Rect2, fill: Color, border: Color, bw := 1.5, round_it := 4.0) -> void:
	var sb := _sb
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(int(maxf(bw * k, 1.0)))
	sb.set_corner_radius_all(int(round_it * k))
	c.draw_style_box(sb, r)

func _width(s: String, fs: float, f: Font) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(fs * k))).x

func _fit(s: String, fs: float, w: float, f: Font) -> String:
	if _width(s, fs, f) <= w:
		return s
	while s.length() > 1 and _width(s + "...", fs, f) > w:
		s = s.substr(0, s.length() - 1)
	return s.strip_edges() + "..."

func _coin(c: CanvasItem, at: Vector2, r: float) -> void:
	c.draw_circle(at, r * 1.25, Color(0.55, 0.38, 0.05))
	c.draw_circle(at, r, COIN)

func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _wrap(s: String, fs: float, w: float, f: Font) -> Array:
	var lines: Array = []
	var cur := ""
	for word in s.split(" "):
		var t: String = word if cur == "" else cur + " " + word
		if cur != "" and _width(t, fs, f) > w:
			lines.append(cur)
			cur = word
		else:
			cur = t
	if cur != "":
		lines.append(cur)
	return lines

func _button(c: CanvasItem, r: Rect2, label: String, id: String, st: String, tone := Color(0.12, 0.17, 0.34), fs := 14.0) -> void:
	var on := st == "ok"
	var hov: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == id and st != "off"
	var fill := tone.lightened(0.18 if hov else 0.0) if on else Color(0.1, 0.11, 0.16)
	_box(c, r, fill, (GOLD if hov else Color(0.72, 0.58, 0.3)) if on else (Color(0.5, 0.3, 0.3) if st == "poor" else Color(0.3, 0.32, 0.4)), 1.6)
	var col := Color(1.0, 0.93, 0.74) if on else (Color(0.85, 0.6, 0.55) if st == "poor" else Color(0.5, 0.52, 0.6))
	_t(c, r.position + Vector2(0, r.size.y * 0.5 + (fs * 0.36) * k), _fit(label, fs, r.size.x - 16.0 * k, hud.font_head), fs, col, hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

# a bar with a border: `frac` filled
func _bar(c: CanvasItem, r: Rect2, frac: float, col: Color) -> void:
	_box(c, r, Color(0.02, 0.03, 0.07), Color(0.4, 0.34, 0.2, 0.9), 1.2, 3.0)
	var f := clampf(frac, 0.0, 1.0)
	if f > 0.0:
		c.draw_rect(Rect2(r.position + Vector2(2, 2) * k, Vector2((r.size.x - 4.0 * k) * f, r.size.y - 4.0 * k)), col)

func _draw() -> void:
	draws += 1
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.0, 0.0, 0.02, 0.55))
	var pl = hud.player
	_box(self, Rect2(win.position + Vector2(0, 6.0 * k), win.size), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), 0, 6.0)
	_box(self, win, Color(0.04, 0.06, 0.13, 0.98), BRASS, 3.0, 6.0)
	_box(self, win.grow(-6.0 * k), Color(0, 0, 0, 0), Color(0.36, 0.28, 0.14, 0.9), 1.0, 4.0)
	for p in [win.position + Vector2(12, 12) * k, win.position + Vector2(win.size.x - 12.0 * k, 12.0 * k), win.position + Vector2(12.0 * k, win.size.y - 12.0 * k), win.end - Vector2(12, 12) * k]:
		draw_circle(p, 3.2 * k, BRASS)
	draw_rect(Rect2(win.position + Vector2(6, 6) * k, Vector2(win.size.x - 12.0 * k, 40.0 * k)), Color(0.08, 0.11, 0.24))
	draw_line(win.position + Vector2(6.0, 46.0) * k, win.position + Vector2(win.size.x / k - 6.0, 46.0) * k, Color(0.72, 0.58, 0.3, 0.9), 1.6 * k)
	var money := "%s G" % _fmt(int(pl.money))
	var mw: float = _width(money, 18.0, hud.font_money)
	var mx: float = L.close.position.x - 22.0 * k - mw
	_t(self, win.position + Vector2(26.0, 35.0) * k, _fit(str(Church.CHURCH.title).to_upper(), 22.0, mx - win.position.x - 80.0 * k, hud.font_head), 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	_coin(self, Vector2(mx - 14.0 * k, win.position.y + 26.0 * k), 6.2 * k)
	_t(self, Vector2(mx, win.position.y + 33.0 * k), money, 18.0, Color(1.0, 0.86, 0.4), hud.font_money)
	var chv: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == "close"
	_box(self, L.close, Color(0.35, 0.1, 0.12) if chv else Color(0.16, 0.12, 0.2), GOLD if chv else Color(0.72, 0.58, 0.3), 1.6)
	var cc: Vector2 = L.close.get_center()
	draw_line(cc + Vector2(-6, -6) * k, cc + Vector2(6, 6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	draw_line(cc + Vector2(-6, 6) * k, cc + Vector2(6, -6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	# the priest's line
	_box(self, L.say, Color(0.06, 0.08, 0.17, 0.95), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var who := str(Church.CHURCH.keeper).to_upper()
	var wx: float = L.say.position.x + 14.0 * k
	var by: float = L.say.position.y + L.say.size.y * 0.5 + 5.0 * k
	_t(self, Vector2(wx, by), who, 13.0, GOLD, hud.font_head)
	var tx: float = wx + _width(who, 13.0, hud.font_head) + 14.0 * k
	_t(self, Vector2(tx, by), _fit("\"%s\"" % say_line, 15.0, L.say.end.x - 14.0 * k - tx, hud.font), 15.0, Color(0.95, 0.93, 0.85), hud.font)
	# the left panel with its two tabs
	_box(self, L.left, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	for i in 2:
		var tr: Rect2 = L["tab%d" % i]
		var on := tab == i
		var thov: bool = hover.get("kind", "") == "tab" and int(hover.idx) == i
		_box(self, tr, Color(0.2, 0.26, 0.5) if on else (Color(0.12, 0.16, 0.3) if thov else Color(0.07, 0.09, 0.18)), GOLD if on else Color(0.55, 0.45, 0.24, 0.8), 1.6, 4.0)
		_t(self, tr.position + Vector2(0, tr.size.y * 0.5 + 6.0 * k), TABS[i], 15.0, Color(1.0, 0.92, 0.7) if on else Color(0.62, 0.68, 0.82), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x)
	if tab == 0:
		_draw_heal()
	else:
		_draw_respec()
	if msg_t > 0.0 and msg != "":
		_t(self, Vector2(win.position.x, win.end.y - 9.0 * k), _fit(msg, 14.0, win.size.x - 40.0 * k, hud.font), 14.0, Color(1.0, 0.95, 0.75, clampf(msg_t / 0.6, 0.0, 1.0)), hud.font, HORIZONTAL_ALIGNMENT_CENTER, win.size.x)
		return
	_t(self, Vector2(win.position.x, win.end.y - 9.0 * k), hint_text(), 12.0, Color(0.78, 0.7, 0.5), hud.font, HORIZONTAL_ALIGNMENT_CENTER, win.size.x)

# one row of the Healing tab: a name and a note on the left, a bar with its numbers in the middle, the outcome on the right
func _heal_row(i: int, name: String, note: String, frac: float, bar_col: Color, nums: String, outcome: String, out_col: Color, sub: String) -> void:
	var r := Rect2(L.left.position + Vector2(10.0, 58.0 + i * ROW_STEP) * k, Vector2(500.0, ROW_H) * k)
	_box(self, r, Color(0.045, 0.06, 0.13, 0.9), Color(0.3, 0.26, 0.2, 0.9), 1.0, 4.0)
	var x0: float = r.position.x
	_t(self, Vector2(x0 + 14.0 * k, r.position.y + 27.0 * k), _fit(name, 15.0, 104.0 * k, hud.font_head), 15.0, GOLD, hud.font_head)
	_t(self, Vector2(x0 + 14.0 * k, r.position.y + 47.0 * k), _fit(note, 12.5, 104.0 * k, hud.font), 12.5, Color(0.62, 0.7, 0.85), hud.font)
	if frac >= 0.0:
		_bar(self, Rect2(x0 + 128.0 * k, r.position.y + 12.0 * k, 236.0 * k, 16.0 * k), frac, bar_col)
		_t(self, Vector2(x0 + 128.0 * k, r.position.y + 49.0 * k), nums, 14.0, Color.WHITE, hud.font_money)
	else:
		_t(self, Vector2(x0 + 128.0 * k, r.position.y + 36.0 * k), _fit(nums, 14.0, 236.0 * k, hud.font), 14.0, Color(0.85, 0.88, 0.98), hud.font)
	_t(self, Vector2(x0 + 376.0 * k, r.position.y + 29.0 * k), _fit(outcome, 16.0, 114.0 * k, hud.font_head), 16.0, out_col, hud.font_head, HORIZONTAL_ALIGNMENT_RIGHT, 114.0 * k)
	if sub != "":
		_t(self, Vector2(x0 + 360.0 * k, r.position.y + 48.0 * k), _fit(sub, 12.5, 130.0 * k, hud.font), 12.5, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 130.0 * k)

func _draw_heal() -> void:
	var pl = hud.player
	var st = pl.stats
	var n := needs()
	var green := Color(0.4, 0.9, 0.5)
	var grey := Color(0.55, 0.6, 0.72)
	var i := 0
	var hp_miss := int(ceil(float(n.hp) - 0.5)) if float(n.hp) > 0.5 else 0
	_heal_row(i, "HP", "Hit points", st.hp / maxf(st.max_hp(), 1.0), Color(0.82, 0.25, 0.25), "%d / %d" % [int(round(st.hp)), int(round(st.max_hp()))], ("+%d" % hp_miss) if hp_miss > 0 else "Full", green if hp_miss > 0 else grey, "restored" if hp_miss > 0 else "")
	i += 1
	var mp_miss := int(ceil(float(n.mp) - 0.5)) if float(n.mp) > 0.5 else 0
	_heal_row(i, "MP", "Magic points", st.mp / maxf(st.max_mp(), 1.0), Color(0.3, 0.5, 0.95), "%d / %d" % [int(round(st.mp)), int(round(st.max_mp()))], ("+%d" % mp_miss) if mp_miss > 0 else "Full", green if mp_miss > 0 else grey, "restored" if mp_miss > 0 else "")
	i += 1
	var ail: Array = n.ailments
	_heal_row(i, "AILMENTS", "Bad effects", -1.0, Color.WHITE, ", ".join(ail) if not ail.is_empty() else "None upon you", "Cleared" if not ail.is_empty() else "Clear", green if not ail.is_empty() else grey, "")
	i += 1
	var pi: Dictionary = n.partner
	if not pi.is_empty():
		var pcol := Color(0.4, 0.8, 0.45)
		var out := "Well"
		var oc := grey
		var sub := ""
		if bool(pi.fainted):
			out = "Stands up"
			oc = Color(1.0, 0.7, 0.4)
			sub = "at full HP"
		elif float(pi.hp) < float(pi.max) - 0.5:
			out = "+%d" % int(ceil(float(pi.max) - float(pi.hp)))
			oc = green
			sub = "restored"
		_heal_row(i, "PARTNER", _fit("%s Lv %d" % [pi.name, int(pi.level)], 12.5, 104.0 * k, hud.font), (float(pi.hp) / maxf(float(pi.max), 1.0)) if not bool(pi.fainted) else 0.0, pcol,
			("Fainted" if bool(pi.fainted) else "%d / %d" % [int(round(float(pi.hp))), int(round(float(pi.max)))]), out, oc, sub)
		i += 1
	_t(self, L.left.position + Vector2(14.0, 58.0 + i * ROW_STEP + 22.0) * k, "Stamina is restored with the rest. A fainted partner stands up.", 12.5, Color(0.62, 0.7, 0.85), hud.font)
	# the right panel
	var d: Rect2 = L.right
	_box(self, d, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	_t(self, d.position + Vector2(16.0, 38.0) * k, "HEALING", 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	_t(self, d.position + Vector2(16.0, 60.0) * k, "The dawn mends body and spirit.", 13.5, Color(0.7, 0.86, 1.0), hud.font)
	var cost := heal_cost()
	_t(self, d.position + Vector2(16.0, 108.0) * k, _offering_head(cost), 12.0, GOLD, hud.font_head)
	if not bool(n.needed):
		_t(self, d.position + Vector2(16.0, 142.0) * k, "Nothing to pay", 24.0, green, hud.font_money)
	elif cost == 0:
		_t(self, d.position + Vector2(16.0, 142.0) * k, "Free", 28.0, green, hud.font_money)
	else:
		_coin(self, d.position + Vector2(30.0, 132.0) * k, 8.0 * k)
		_t(self, d.position + Vector2(48.0, 142.0) * k, "%s G" % _fmt(cost), 28.0, Color(1.0, 0.86, 0.4), hud.font_money)
	var rule := "Healing costs nothing up to level %d." % Church.FREE_UNTIL if cost == 0 else "Free up to level %d. After that %d G a level, rounded to %d G." % [Church.FREE_UNTIL, Church.HEAL_PER_LEVEL, Church.HEAL_ROUND]
	var y := 172.0
	for ln in _wrap(rule, 13.5, d.size.x - 32.0 * k, hud.font):
		_t(self, d.position + Vector2(16.0, y) * k, str(ln), 13.5, Color(0.8, 0.84, 0.95), hud.font)
		y += 19.0
	_t(self, d.position + Vector2(16.0, y) * k, _thanks(cost), 13.5, GOLD, hud.font)
	_t(self, d.position + Vector2(16.0, 258.0) * k, "YOU CARRY", 12.0, GOLD, hud.font_head)
	_coin(self, d.position + Vector2(26.0, 282.0) * k, 6.0 * k)
	_t(self, d.position + Vector2(42.0, 288.0) * k, "%s G" % _fmt(int(pl.money)), 18.0, Color(1.0, 0.86, 0.4), hud.font_money)
	var mends: Array = []
	if hp_miss > 0:
		mends.append("%d HP" % hp_miss)
	if mp_miss > 0:
		mends.append("%d MP" % mp_miss)
	if not ail.is_empty():
		mends.append("bad effects")
	if not pi.is_empty() and (bool(pi.fainted) or float(pi.hp) < float(pi.max) - 0.5 or bool(pi.ailing)):
		mends.append("your partner")
	var status := "You are whole already: nothing to mend, nothing to pay." if not bool(n.needed) else "The blessing mends %s." % ", ".join(mends)
	var sc := Color(0.62, 0.7, 0.85) if bool(n.needed) else Color(0.55, 0.9, 0.6)
	y = 330.0
	for ln in _wrap(status, 14.0, d.size.x - 32.0 * k, hud.font):
		_t(self, d.position + Vector2(16.0, y) * k, str(ln), 14.0, sc, hud.font)
		y += 19.0
	_button(self, L.act, act_label(), "act", btn_state("act"), Color(0.16, 0.3, 0.2), 17.0)

func _draw_respec() -> void:
	var pl = hud.player
	var st = pl.stats
	var inf := info()
	var back: Dictionary = inf.back
	var green := Color(0.4, 0.9, 0.5)
	_t(self, L.left.position + Vector2(14.0, 66.0) * k, "Points you have spent, and what each stat would be after.", 13.0, Color(0.7, 0.78, 0.92), hud.font)
	for i in Stats.PRIMARY.size():
		var key: String = Stats.PRIMARY[i]
		var n: int = int(back.get(key, 0))
		var r := Rect2(L.left.position + Vector2(10.0, 80.0 + i * STAT_STEP) * k, Vector2(500.0, STAT_H) * k)
		_box(self, r, Color(0.045, 0.06, 0.13, 0.9), GOLD if n > 0 else Color(0.3, 0.26, 0.2, 0.9), 1.4 if n > 0 else 1.0, 4.0)
		var x0: float = r.position.x
		var mid: float = r.position.y + r.size.y * 0.5 + 6.0 * k
		_t(self, Vector2(x0 + 14.0 * k, mid), key, 16.0, GOLD if n > 0 else Color(0.62, 0.68, 0.82), hud.font_head)
		_t(self, Vector2(x0 + 80.0 * k, mid), "%d" % int(st.base[key]), 17.0, Color.WHITE, hud.font_money)
		if n > 0:
			_t(self, Vector2(x0 + 122.0 * k, mid), "to", 13.0, Color(0.62, 0.7, 0.85), hud.font)
			_t(self, Vector2(x0 + 150.0 * k, mid), "%d" % (int(st.base[key]) - n), 17.0, Color(1.0, 0.8, 0.5), hud.font_money)
			_t(self, Vector2(x0 + 190.0 * k, mid), "%d point%s spent" % [n, "" if n == 1 else "s"], 13.0, Color(0.7, 0.78, 0.92), hud.font)
			_t(self, Vector2(x0 + 270.0 * k, mid), "+%d back" % n, 16.0, green, hud.font_head, HORIZONTAL_ALIGNMENT_RIGHT, 216.0 * k)
		else:
			_t(self, Vector2(x0 + 270.0 * k, mid), "nothing spent", 13.0, Color(0.5, 0.55, 0.68), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 216.0 * k)
	var d: Rect2 = L.right
	_box(self, d, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	_t(self, d.position + Vector2(16.0, 38.0) * k, "RETURN YOUR BLESSINGS", 19.0, Color(1.0, 0.92, 0.7), hud.font_head)
	var y := 66.0
	for ln in _wrap("Every stat point you spent comes back to you, to spend again in the Status window. Growth from your levels and the guild's appraisal bonus stay. HP and MP are not refilled.", 13.5, d.size.x - 32.0 * k, hud.font):
		_t(self, d.position + Vector2(16.0, y) * k, str(ln), 13.5, Color(0.85, 0.88, 0.98), hud.font)
		y += 19.0
	_t(self, d.position + Vector2(16.0, 188.0) * k, _offering_head(int(inf.cost)), 12.0, GOLD, hud.font_head)
	if bool(inf.free):
		_t(self, d.position + Vector2(16.0, 222.0) * k, "Free", 28.0, green, hud.font_money)
		_t(self, d.position + Vector2(100.0, 220.0) * k, "your first time", 14.0, Color(0.8, 0.9, 0.8), hud.font)
	else:
		_coin(self, d.position + Vector2(30.0, 212.0) * k, 8.0 * k)
		_t(self, d.position + Vector2(48.0, 222.0) * k, "%s G" % _fmt(int(inf.cost)), 28.0, Color(1.0, 0.86, 0.4) if bool(inf.can_pay) else Color(1.0, 0.5, 0.45), hud.font_money)
	var rule := "After the first, %d G a level (you are level %d)." % [Church.RESPEC_PER_LEVEL, st.level]
	_t(self, d.position + Vector2(16.0, 250.0) * k, _fit(rule, 13.5, d.size.x - 32.0 * k, hud.font), 13.5, Color(0.8, 0.84, 0.95), hud.font)
	_t(self, d.position + Vector2(16.0, 269.0) * k, _thanks(int(inf.cost)), 13.5, GOLD, hud.font)
	_t(self, d.position + Vector2(16.0, 292.0) * k, "POINTS TO SPEND", 12.0, GOLD, hud.font_head)
	var after: int = int(st.points) + int(inf.total)
	_t(self, d.position + Vector2(16.0, 324.0) * k, "%d" % int(st.points), 22.0, Color.WHITE, hud.font_money)
	_t(self, d.position + Vector2(70.0, 322.0) * k, "now", 13.0, Color(0.62, 0.7, 0.85), hud.font)
	if int(inf.total) > 0:
		_t(self, d.position + Vector2(130.0, 322.0) * k, "->", 16.0, Color(0.62, 0.7, 0.85), hud.font)
		_t(self, d.position + Vector2(168.0, 324.0) * k, "%d" % after, 22.0, green, hud.font_money)
		_t(self, d.position + Vector2(224.0, 322.0) * k, "after", 13.0, Color(0.62, 0.7, 0.85), hud.font)
	var line := "You have not spent a point yet." if int(inf.total) <= 0 else "The Status window (%s) spends them again." % Settings.key_name("status").to_upper()
	_t(self, d.position + Vector2(16.0, 366.0) * k, _fit(line, 13.5, d.size.x - 32.0 * k, hud.font), 13.5, Color(0.62, 0.7, 0.85), hud.font)
	_button(self, L.act, act_label(), "act", btn_state("act"), Color(0.16, 0.3, 0.2), 17.0)

# the question on top: what comes back, stat by stat
func _draw_over() -> void:
	if not is_open or confirm.is_empty():
		return
	var c := over
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var r: Rect2 = L.confirm
	_box(c, r, Color(0.05, 0.07, 0.15, 0.99), BRASS, 2.6, 6.0)
	_t(c, r.position + Vector2(0, 36.0 * k), "Return your blessings?", 20.0, Color(1.0, 0.92, 0.7), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(c, r.position + Vector2(0, 60.0 * k), "%d point%s come back to you:" % [int(confirm.total), "s" if int(confirm.total) != 1 else ""], 14.0, Color(0.75, 0.8, 0.95), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var back: Dictionary = confirm.back
	var cells: Array = []
	for key in Stats.PRIMARY:
		if int(back.get(key, 0)) > 0:
			cells.append(key)
	var cw := 58.0
	var x: float = r.position.x + (r.size.x - cells.size() * cw * k) * 0.5
	for key in cells:
		var cr := Rect2(x + 3.0 * k, r.position.y + 72.0 * k, (cw - 6.0) * k, 52.0 * k)
		_box(c, cr, Color(0.09, 0.12, 0.24, 0.95), Color(0.55, 0.45, 0.24, 0.9), 1.2, 4.0)
		_t(c, cr.position + Vector2(0, 19.0 * k), str(key), 13.0, GOLD, hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		_t(c, cr.position + Vector2(0, 42.0 * k), "+%d" % int(back[key]), 18.0, Color(0.5, 1.0, 0.55), hud.font_money, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		x += cw * k
	var cost: String = "for free: this is your first time." if int(confirm.cost) == 0 else "for %s G. Growth and the appraisal bonus stay." % _fmt(int(confirm.cost))
	_t(c, r.position + Vector2(0, 144.0 * k), _fit(cost, 13.0, r.size.x - 30.0 * k, hud.font), 13.0, Color(0.75, 0.8, 0.95), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	for pair in [["c_yes", "Return them", Color(0.14, 0.3, 0.2), "yes"], ["c_no", "Keep them", Color(0.12, 0.17, 0.34), "no"]]:
		var br: Rect2 = L[pair[0]]
		var hv: bool = hover.get("kind", "") == pair[3]
		_box(c, br, (pair[2] as Color).lightened(0.18 if hv else 0.0), GOLD if hv else Color(0.72, 0.58, 0.3), 1.6)
		_t(c, br.position + Vector2(0, br.size.y * 0.5 + 5.0 * k), str(pair[1]), 14.0, Color(1.0, 0.93, 0.74), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)
