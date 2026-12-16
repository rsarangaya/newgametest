extends Control
# The bag window (I): on the left the 20-slot bag, on the right the Item Box (the isekai cheat skill: unlimited, with a search box, a
# category filter and a scroll), and under them the details of the selected item with its buttons. Click to select; drag, shift-click
# or double-click to send a stack across; right-click uses a potion or food; Sort, Store all, Use, Quick slot, Split and Discard
# (always asked first) are buttons, so the mouse is enough. Everything is drawn here in screen pixels times k, so it fits 800x600
# and 1920x1080. hud.gd owns it: it opens and closes it, freezes the player and frees the mouse (like the map).
# The logic lives in inventory.gd; this only shows it and calls it. Tests read `hits` and `L` and call the act_* functions.

const Items := preload("res://scripts/items.gd")
const Settings := preload("res://scripts/settings.gd")

const W := 900.0                          # the window's size at k = 1
const H := 590.0
const COLS := 8                           # Item Box columns
const CELL := 54.0
const GAP := 6.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const CHIPS := [["All", 40.0], ["Materials", 84.0], ["Usable", 64.0], ["Key", 44.0]]

var hud                                   # for the player and the fonts
var is_open := false
var k := 1.0
var win := Rect2()
var L := {}                               # the layout: named rects in screen pixels
var hits: Array = []                      # {r, kind, idx, id}: slot, box, btn, chip, sbar, close, yes, no
var hover: Dictionary = {}
var sel := {"src": "", "idx": -1, "id": ""}      # src: bag (idx) or box (id)
var filter := 0                           # the Item Box category chip
var query := ""
var scroll := 0.0                         # Item Box scroll, in pixels at k = 1
var press: Dictionary = {}                # a left press on an item, until it turns into a drag or a click
var drag: Dictionary = {}                 # {src, idx, id, n} while an item is carried
var confirm: Dictionary = {}              # a discard waiting for yes or no: {src, idx, id, n}
var sbar_drag := false
var mouse := Vector2.ZERO
var msg := ""
var msg_t := 0.0
var list: Array = []                      # the Item Box ids shown (after search and filter)
var bag_origin := Vector2.ZERO
var search: LineEdit
var gridc: Control                        # the Item Box grid (clips what scrolls out of it)
var over: Control                         # tooltip, the carried item and the discard question on top

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	search = LineEdit.new()
	search.placeholder_text = "Search the Item Box"
	search.max_length = 24
	search.focus_mode = Control.FOCUS_CLICK
	var sbe := StyleBoxFlat.new()                         # the box behind it is drawn by the window
	sbe.bg_color = Color(0, 0, 0, 0)
	sbe.set_content_margin_all(5)
	for n in ["normal", "focus", "read_only"]:
		search.add_theme_stylebox_override(n, sbe)
	search.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	search.add_theme_color_override("font_placeholder_color", Color(0.5, 0.58, 0.75))
	search.add_theme_color_override("caret_color", GOLD)
	search.add_theme_font_override("font", hud.font)
	search.text_changed.connect(func(t: String) -> void:
		query = t.strip_edges().to_lower()
		scroll = 0.0)
	add_child(search)
	gridc = Control.new()
	gridc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gridc.clip_contents = true
	gridc.draw.connect(_draw_grid)
	add_child(gridc)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)

# ---------- opening ----------

func open_bag() -> void:
	is_open = true
	visible = true
	drag = {}
	press = {}
	confirm = {}
	msg = ""
	search.release_focus()
	_layout()
	layout_sig = 0
	win_sig = 0                                          # drawn afresh on opening
	over_sig = 0
	age = 0.0
	if not _inv().box_seen:                              # the first time: the system voice announces the cheat skill
		_inv().box_seen = true
		hud.player.system("Unique Skill acquired: Item Box. It holds anything, without limit")

func close_bag() -> void:
	is_open = false
	visible = false
	drag = {}
	press = {}
	confirm = {}
	sbar_drag = false
	search.release_focus()

func typing() -> bool:
	return is_open and search.has_focus()

# Esc with a question on the screen answers "no" instead of closing the window; true when it did
func cancel_confirm() -> bool:
	if confirm.is_empty():
		return false
	confirm = {}
	return true

func _inv():
	return hud.player.inv

func say(t: String) -> void:
	msg = t
	msg_t = 4.5

# ---------- the selection ----------

# what is selected: {src, idx, id, n}; id is "" when nothing (or an empty slot) is
func selected() -> Dictionary:
	var inv = _inv()
	if sel.src == "bag" and sel.idx >= 0 and inv.slots[sel.idx] != null:
		return {"src": "bag", "idx": sel.idx, "id": str(inv.slots[sel.idx].id), "n": int(inv.slots[sel.idx].n)}
	if sel.src == "box" and inv.box_count(str(sel.id)) > 0 and Items.has(str(sel.id)):
		return {"src": "box", "idx": -1, "id": str(sel.id), "n": inv.box_count(str(sel.id))}
	return {"src": str(sel.src), "idx": int(sel.idx), "id": "", "n": 0}

func select_bag(i: int) -> void:
	sel = {"src": "bag", "idx": i, "id": ""}

func select_box(id: String) -> void:
	sel = {"src": "box", "idx": -1, "id": id}

# ---------- actions (the buttons, and what a drag or a double-click does) ----------

func act_use() -> void:
	var s := selected()
	if s.id == "":
		return
	if not Items.usable(s.id):
		say("The %s cannot be used." % Items.item_name(s.id).to_lower())
		return
	var why: String = hud.player.use_item(s.id, s.src == "box")
	say(why if why != "" else "Used the %s." % Items.item_name(s.id).to_lower())

func act_quick() -> void:
	var s := selected()
	if s.id == "" or not Items.usable(s.id):
		return
	if hud.player.quick == s.id:
		hud.player.quick = ""
		say("The quick-use key is empty.")
	else:
		hud.player.quick = s.id
		say("%s is on the quick-use key (%s)." % [Items.item_name(s.id), Settings.key_name("quick").to_upper()])

# the selected stack goes to the other side: bag to Item Box (all of it), Item Box to bag (up to one stack, as far as there is room)
func act_move() -> void:
	var s := selected()
	if s.id == "":
		return
	var inv = _inv()
	if s.src == "bag":
		var n: int = inv.store(s.idx)
		select_box(s.id)
		say("Stored %d %s in the Item Box." % [n, Items.item_name(s.id)])
	else:
		var n: int = inv.take(s.id, mini(s.n, Items.stack(s.id)))
		say(("Took %d %s." % [n, Items.item_name(s.id)]) if n > 0 else "Your bag is full.")

func act_split() -> void:
	var s := selected()
	if s.src != "bag" or s.id == "" or s.n < 2:
		return
	var e: int = _inv().split(s.idx)
	if e < 0:
		say("There is no free slot.")
	else:
		select_bag(e)
		say("Split the stack.")

func act_sort() -> void:
	_inv().sort()
	if sel.src == "bag":
		sel = {"src": "", "idx": -1, "id": ""}
	say("The bag is sorted.")

func act_store_all() -> void:
	var n: int = _inv().store_all()
	say(("Stored %d items in the Item Box." % n) if n > 0 else "The bag is empty.")

# asks before throwing a stack away
func act_discard(s := {}) -> void:
	if s.is_empty():
		s = selected()
	if s.id == "":
		return
	var n: int = s.n if s.src == "bag" else mini(s.n, Items.stack(s.id))
	confirm = {"src": s.src, "idx": s.idx, "id": s.id, "n": n}
	_layout()

func confirm_yes() -> void:
	if confirm.is_empty():
		return
	var inv = _inv()
	var c := confirm
	confirm = {}
	if c.src == "bag":
		if inv.slots[c.idx] != null and inv.slots[c.idx].id == c.id:
			inv.slots[c.idx] = null
	else:
		inv.box_remove(c.id, c.n)
	if hud.player.quick == c.id and inv.count_all(c.id) <= 0:
		hud.player.quick = ""
	say("Threw away %d %s." % [c.n, Items.item_name(c.id)])

func act_filter(i: int) -> void:
	filter = i
	scroll = 0.0

# a stack let go at `pos`: onto a bag slot, onto the Item Box, or outside the window (discard, after asking)
func drop_at(d: Dictionary, pos: Vector2) -> void:
	var inv = _inv()
	var h := hit_at(pos)
	if d.src == "bag":
		if h.get("kind", "") == "slot":
			inv.move(d.idx, int(h.idx))
			select_bag(int(h.idx))
		elif L.boxp.has_point(pos):
			var n: int = inv.store(d.idx)
			select_box(d.id)
			say("Stored %d %s in the Item Box." % [n, Items.item_name(d.id)])
		elif not win.has_point(pos):
			act_discard({"src": "bag", "idx": d.idx, "id": d.id, "n": d.n})
	else:
		if h.get("kind", "") == "slot" or L.bagp.has_point(pos):
			var n: int = mini(inv.box_count(d.id), Items.stack(d.id))
			var j := int(h.idx) if h.get("kind", "") == "slot" else -1
			if j >= 0 and inv.slots[j] == null:                    # an empty slot: the stack lands exactly there
				inv.slots[j] = {"id": d.id, "n": n}
				inv.box_remove(d.id, n)
				select_bag(j)
			else:
				var got: int = inv.take(d.id, n)
				say(("Took %d %s." % [got, Items.item_name(d.id)]) if got > 0 else "Your bag is full.")
		elif not win.has_point(pos):
			act_discard({"src": "box", "idx": -1, "id": d.id, "n": inv.box_count(d.id)})

# ---------- layout (rects and hit areas) ----------

func _layout() -> void:
	var vs := get_viewport_rect().size
	position = Vector2.ZERO
	size = vs
	k = clampf(minf(vs.x * 0.96 / W, vs.y * 0.94 / H), 0.7, 1.5)
	var o := ((vs - Vector2(W, H) * k) * 0.5).floor()
	win = Rect2(o, Vector2(W, H) * k)
	L.title = Rect2(o, Vector2(W * k, 46.0 * k))
	L.close = Rect2(o + Vector2(W - 44.0, 8.0) * k, Vector2(30.0, 30.0) * k)
	L.bagp = Rect2(o + Vector2(16.0, 54.0) * k, Vector2(334.0, 346.0) * k)
	bag_origin = L.bagp.position + Vector2(20.0, 44.0) * k
	L.sort = Rect2(L.bagp.position + Vector2(20.0, 294.0) * k, Vector2(140.0, 32.0) * k)
	L.storeall = Rect2(L.bagp.position + Vector2(174.0, 294.0) * k, Vector2(140.0, 32.0) * k)
	L.boxp = Rect2(o + Vector2(362.0, 54.0) * k, Vector2(522.0, 346.0) * k)
	L.search = Rect2(L.boxp.position + Vector2(14.0, 58.0) * k, Vector2(200.0, 28.0) * k)
	L.grid = Rect2(L.boxp.position + Vector2(14.0, 98.0) * k, Vector2(474.0, 234.0) * k)
	L.sbar = Rect2(L.boxp.position + Vector2(497.0, 98.0) * k, Vector2(10.0, 234.0) * k)
	L.detail = Rect2(o + Vector2(16.0, 412.0) * k, Vector2(868.0, 154.0) * k)
	var bx: float = L.detail.position.x + 590.0 * k
	var by: float = L.detail.position.y + 14.0 * k
	L.b_use = Rect2(bx, by, 126.0 * k, 30.0 * k)
	L.b_quick = Rect2(bx + 138.0 * k, by, 126.0 * k, 30.0 * k)
	L.b_move = Rect2(bx, by + 38.0 * k, 126.0 * k, 30.0 * k)
	L.b_split = Rect2(bx + 138.0 * k, by + 38.0 * k, 126.0 * k, 30.0 * k)
	L.b_discard = Rect2(bx, by + 76.0 * k, 264.0 * k, 30.0 * k)
	search.position = L.search.position
	search.size = L.search.size
	search.add_theme_font_size_override("font_size", int(round(14.0 * k)))
	gridc.position = L.grid.position
	gridc.size = L.grid.size
	# the Item Box list, after search and filter
	var inv = _inv()
	list = []
	for id in inv.box_ids():
		if not Items.has(id):
			continue
		var kd := Items.kind(id)
		if (filter == 1 and kd != "material") or (filter == 2 and kd != "consumable") or (filter == 3 and kd != "key"):
			continue
		if query != "" and not Items.item_name(id).to_lower().contains(query):
			continue
		list.append(id)
	scroll = clampf(scroll, 0.0, max_scroll())
	if sel.src == "box" and inv.box_count(str(sel.id)) <= 0:
		sel = {"src": "", "idx": -1, "id": ""}
	# the hit areas, front to back (the last one wins)
	hits = []
	for i in inv.BAG_SLOTS:
		hits.append({"r": bag_slot_rect(i), "kind": "slot", "idx": i, "id": ""})
	for j in list.size():
		var r := box_rect(j)
		var c := r.intersection(L.grid)
		if c.size.x > 4.0 and c.size.y > 4.0:
			hits.append({"r": c, "kind": "box", "idx": j, "id": list[j]})
	hits.append({"r": L.sbar.grow_individual(8.0 * k, 0, 4.0 * k, 0), "kind": "sbar", "idx": 0, "id": ""})
	for b in ["sort", "storeall", "b_use", "b_quick", "b_move", "b_split", "b_discard", "close"]:
		hits.append({"r": L[b], "kind": "btn", "idx": 0, "id": b})
	var cx: float = L.boxp.position.x + 14.0 * k + 200.0 * k + 12.0 * k
	for i in CHIPS.size():
		var r := Rect2(cx, L.boxp.position.y + 58.0 * k, float(CHIPS[i][1]) * k, 28.0 * k)
		L["chip%d" % i] = r
		hits.append({"r": r, "kind": "chip", "idx": i, "id": ""})
		cx += (float(CHIPS[i][1]) + 6.0) * k
	if not confirm.is_empty():                       # a question on the screen: only its two buttons answer
		hits = []
		var cr := Rect2(win.get_center() - Vector2(190.0, 70.0) * k, Vector2(380.0, 140.0) * k)
		L.confirm = cr
		L.c_yes = Rect2(cr.position + Vector2(40.0, 92.0) * k, Vector2(130.0, 34.0) * k)
		L.c_no = Rect2(cr.position + Vector2(210.0, 92.0) * k, Vector2(130.0, 34.0) * k)
		hits.append({"r": L.c_yes, "kind": "yes", "idx": 0, "id": ""})
		hits.append({"r": L.c_no, "kind": "no", "idx": 0, "id": ""})

func bag_slot_rect(i: int) -> Rect2:
	return Rect2(bag_origin + Vector2(i % 5, i / 5) * (CELL + GAP) * k, Vector2(CELL, CELL) * k)

# the Item Box entry at list position j, scrolled
func box_rect(j: int) -> Rect2:
	var at: Vector2 = L.grid.position + Vector2((j % COLS) * (CELL + GAP) * k, ((j / COLS) * (CELL + GAP) - scroll) * k)
	return Rect2(at, Vector2(CELL, CELL) * k)

func max_scroll() -> float:
	var rows := ceili(float(list.size()) / float(COLS))
	return maxf(0.0, rows * (CELL + GAP) - GAP - 234.0)

func hit_at(p: Vector2) -> Dictionary:
	for i in range(hits.size() - 1, -1, -1):
		if (hits[i].r as Rect2).has_point(p):
			return hits[i]
	return {}

func _btn_enabled(id: String) -> bool:
	var s := selected()
	match id:
		"b_use", "b_quick":
			return s.id != "" and Items.usable(s.id)
		"b_move", "b_discard":
			return s.id != ""
		"b_split":
			return s.src == "bag" and s.id != "" and s.n >= 2 and _inv().first_empty() >= 0
	return true

func _press_btn(id: String) -> void:
	if not _btn_enabled(id):
		return
	match id:
		"sort": act_sort()
		"storeall": act_store_all()
		"b_use": act_use()
		"b_quick": act_quick()
		"b_move": act_move()
		"b_split": act_split()
		"b_discard": act_discard()
		"close": hud.toggle_bag()

# ---------- input ----------

# The window is laid out and drawn again only when something it shows changed: a signature of the layout inputs, of the contents and
# of what is highlighted or carried (the tooltip and the carried item follow the mouse, so the top layer includes it while they show).
# A safety net draws it anyway every REDRAW_MAX seconds.
const REDRAW_MAX := 0.25
var layout_sig := 0
var win_sig := 0
var over_sig := 0
var age := 0.0

func _process(dt: float) -> void:
	if not is_open:
		return
	msg_t = maxf(msg_t - dt, 0.0)
	age += dt
	var inv = _inv()
	var late: bool = age >= REDRAW_MAX
	var ls := hash([get_viewport_rect().size, filter, query, scroll, inv.box_rev, confirm.is_empty()])
	if ls != layout_sig:
		layout_sig = ls
		_layout()
	var inv_sig: int = inv.box_rev
	for sl in inv.slots:
		inv_sig = hash([inv_sig, 0 if sl == null else sl.id, 0 if sl == null else sl.n])
	var ws := hash([ls, inv_sig, str(hover.get("kind", "")), int(hover.get("idx", 0)), str(hover.get("id", "")), str(sel.src), int(sel.idx), str(sel.id), int(hud.player.money),
			str(hud.player.quick), msg, int(minf(msg_t, 0.6) * 30.0) if msg_t > 0.0 else -1, not drag.is_empty(), confirm.is_empty(), sbar_drag])
	if ws != win_sig:
		win_sig = ws
		queue_redraw()
		gridc.queue_redraw()
	var tip: bool = hover.get("kind", "") == "slot" or hover.get("kind", "") == "box"
	var os := hash([ws, str(drag.get("id", "")), mouse if (not drag.is_empty() or tip) else Vector2.ZERO])
	if os != over_sig:
		over_sig = os
		over.queue_redraw()
	if late:
		age = 0.0
		_layout()
		queue_redraw()
		gridc.queue_redraw()
		over.queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseMotion:
		mouse = (e as InputEventMouseMotion).position
		hover = hit_at(mouse)
		if sbar_drag:
			_scroll_to(mouse.y)
		elif not press.is_empty() and drag.is_empty() and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
			if mouse.distance_to(press.pos) > 7.0 * k:
				drag = press
		accept_event()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse = b.position
		hover = hit_at(mouse)
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed and L.boxp.has_point(mouse):
				scroll = clampf(scroll + (CELL + GAP) * (-1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0), 0.0, max_scroll())
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				search.release_focus()
				_left_down(b)
			else:
				sbar_drag = false
				if not drag.is_empty():
					var d := drag
					drag = {}
					press = {}
					drop_at(d, mouse)
				press = {}
		elif b.button_index == MOUSE_BUTTON_RIGHT and b.pressed:
			var h := hit_at(mouse)
			if h.get("kind", "") == "slot":
				select_bag(int(h.idx))
			elif h.get("kind", "") == "box":
				select_box(str(h.id))
			if h.get("kind", "") in ["slot", "box"] and confirm.is_empty():
				act_use()
		accept_event()

func _left_down(b: InputEventMouseButton) -> void:
	var h := hit_at(b.position)
	match h.get("kind", ""):
		"yes":
			confirm_yes()
		"no":
			confirm = {}
		"btn":
			_press_btn(str(h.id))
		"chip":
			act_filter(int(h.idx))
		"sbar":
			sbar_drag = true
			_scroll_to(b.position.y)
		"slot", "box":
			if h.kind == "slot":
				select_bag(int(h.idx))
			else:
				select_box(str(h.id))
			var s := selected()
			if s.id == "":
				return
			if b.shift_pressed or b.double_click:                 # a quick way across
				act_move()
				press = {}
			else:
				press = {"src": s.src, "idx": s.idx, "id": s.id, "n": s.n, "pos": b.position}

func _scroll_to(y: float) -> void:
	var f := clampf((y - L.sbar.position.y) / L.sbar.size.y, 0.0, 1.0)
	scroll = f * max_scroll()

# ---------- drawing ----------

func _t(c: CanvasItem, pos: Vector2, s: String, fs: float, col: Color, f: Font = null, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var fnt: Font = f if f else hud.font
	var sz := int(round(fs * k))
	c.draw_string_outline(fnt, pos, s, al, w, sz, 3, Color(0, 0, 0, 0.7 * col.a))
	c.draw_string(fnt, pos, s, al, w, sz, col)

var _sb := StyleBoxFlat.new()             # one style box, set again for each panel (drawing reads it at once), so a frame makes none

func _box(c: CanvasItem, r: Rect2, fill: Color, border: Color, bw := 1.5, round_it := 4.0) -> void:
	var sb := _sb
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(int(maxf(bw * k, 1.0)))
	sb.set_corner_radius_all(int(round_it * k))
	c.draw_style_box(sb, r)

func _button(c: CanvasItem, id: String, label: String, tone := Color(0.12, 0.17, 0.34)) -> void:
	var r: Rect2 = L[id]
	var on := _btn_enabled(id)
	var hov: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == id and on
	var fill := tone.lightened(0.18 if hov else 0.0) if on else Color(0.1, 0.11, 0.16)
	_box(c, r, fill, (GOLD if hov else Color(0.72, 0.58, 0.3)) if on else Color(0.3, 0.32, 0.4), 1.6)
	_t(c, r.position + Vector2(0, r.size.y * 0.5 + 5.0 * k), label, 14.0, Color(1.0, 0.93, 0.74) if on else Color(0.5, 0.52, 0.6), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

func _fmt(n: int) -> String:
	if n < 1000:
		return str(n)
	if n < 10000:
		return "%.1fk" % (n / 1000.0)
	if n < 1000000:
		return "%dk" % (n / 1000)
	return "%.1fM" % (n / 1000000.0)

# one slot: the dark square, the rarity border, the icon and the count
func _slot(c: CanvasItem, r: Rect2, id: String, n: int, selected_: bool, hov: bool) -> void:
	var rc: Color = Items.rarity_col(id) if id != "" else Color(0.3, 0.36, 0.52, 0.55)
	_box(c, r, Color(0.07, 0.09, 0.17, 0.95) if hov else Color(0.03, 0.04, 0.09, 0.95), Color(rc.r, rc.g, rc.b, 0.9 if id != "" else 0.55), 1.8 if id != "" else 1.0, 3.0)
	if id == "":
		return
	if Items.rarity(id) > 0:                                            # a faint wash of the rarity colour under the icon
		c.draw_rect(r.grow(-3.0 * k), Color(rc.r, rc.g, rc.b, 0.1))
	Items.draw_icon(c, id, r.get_center() + Vector2(0, -1.5 * k), r.size.x * 0.74)
	if n > 1:
		var s := _fmt(n)
		var fs := int(round(13.0 * k))
		c.draw_string_outline(hud.font, r.position + Vector2(0, r.size.y - 4.0 * k), s, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4.0 * k, fs, 4, Color(0, 0, 0, 0.9))
		c.draw_string(hud.font, r.position + Vector2(0, r.size.y - 4.0 * k), s, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4.0 * k, fs, Color(1, 1, 1))
	if hud.player.quick == id:                                           # the quick-use key's item wears a small gold dot
		c.draw_circle(r.position + Vector2(8.0, 8.0) * k, 4.0 * k, Color(0.05, 0.04, 0.02))
		c.draw_circle(r.position + Vector2(8.0, 8.0) * k, 3.0 * k, GOLD)

func _frame_sel(c: CanvasItem, r: Rect2) -> void:
	_box(c, r.grow(1.5 * k), Color(1, 0.84, 0.4, 0.1), GOLD, 2.6, 4.0)

func _draw() -> void:
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.0, 0.0, 0.02, 0.55))
	var inv = _inv()
	# the window: a deep blue board in a brass frame with corner studs
	_box(self, Rect2(win.position + Vector2(0, 6.0 * k), win.size), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), 0, 6.0)
	_box(self, win, Color(0.04, 0.06, 0.13, 0.98), BRASS, 3.0, 6.0)
	_box(self, win.grow(-6.0 * k), Color(0, 0, 0, 0), Color(0.36, 0.28, 0.14, 0.9), 1.0, 4.0)
	for p in [win.position + Vector2(12, 12) * k, win.position + Vector2(win.size.x - 12.0 * k, 12.0 * k), win.position + Vector2(12.0 * k, win.size.y - 12.0 * k), win.end - Vector2(12, 12) * k]:
		draw_circle(p, 3.2 * k, BRASS)
	# the title band
	draw_rect(Rect2(win.position + Vector2(6, 6) * k, Vector2(win.size.x - 12.0 * k, 40.0 * k)), Color(0.08, 0.11, 0.24))
	draw_line(win.position + Vector2(6.0, 46.0) * k, win.position + Vector2(win.size.x / k - 6.0, 46.0) * k, Color(0.72, 0.58, 0.3, 0.9), 1.6 * k)
	_t(self, win.position + Vector2(26.0, 35.0) * k, "BAG AND ITEM BOX", 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	var money := "%d G" % int(hud.player.money)
	var mw: float = hud.font_money.get_string_size(money, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(18.0 * k))).x
	var mx: float = L.close.position.x - 22.0 * k - mw
	draw_circle(Vector2(mx - 14.0 * k, win.position.y + 26.0 * k), 7.5 * k, Color(0.55, 0.38, 0.05))
	draw_circle(Vector2(mx - 14.0 * k, win.position.y + 26.0 * k), 6.2 * k, Color(1.0, 0.82, 0.28))
	_t(self, Vector2(mx, win.position.y + 33.0 * k), money, 18.0, Color(1.0, 0.86, 0.4), hud.font_money)
	var ch: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == "close"
	_box(self, L.close, Color(0.35, 0.1, 0.12) if ch else Color(0.16, 0.12, 0.2), GOLD if ch else Color(0.72, 0.58, 0.3), 1.6)
	var cc: Vector2 = L.close.get_center()
	draw_line(cc + Vector2(-6, -6) * k, cc + Vector2(6, 6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	draw_line(cc + Vector2(-6, 6) * k, cc + Vector2(6, -6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	# the bag
	_box(self, L.bagp, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var bp: Vector2 = L.bagp.position
	_t(self, bp + Vector2(20.0, 30.0) * k, "BAG", 18.0, GOLD, hud.font_head)
	var used: int = inv.used()
	_t(self, bp + Vector2(20.0, 30.0) * k, "%d / %d slots" % [used, inv.BAG_SLOTS], 14.0, Color(1.0, 0.6, 0.5) if used >= inv.BAG_SLOTS else Color(0.7, 0.86, 1.0), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 294.0 * k)
	for i in inv.BAG_SLOTS:
		var r := bag_slot_rect(i)
		var s = inv.slots[i]
		var hov: bool = hover.get("kind", "") == "slot" and int(hover.idx) == i
		_slot(self, r, "" if s == null else str(s.id), 0 if s == null else int(s.n), false, hov)
		if sel.src == "bag" and sel.idx == i:
			_frame_sel(self, r)
	_button(self, "sort", "Sort")
	_button(self, "storeall", "Store all")
	# the Item Box
	_box(self, L.boxp, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var xp: Vector2 = L.boxp.position
	_t(self, xp + Vector2(14.0, 30.0) * k, "ITEM BOX", 18.0, Color(0.7, 0.92, 1.0), hud.font_head)
	_t(self, xp + Vector2(14.0, 30.0) * k, "%d kinds  ·  %s items" % [inv.box.size(), _fmt(inv.box_total())], 14.0, Color(0.7, 0.86, 1.0), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 494.0 * k)
	_t(self, xp + Vector2(14.0, 50.0) * k, "Unique Skill: a pocket of space that holds anything, without limit.", 13.0, Color(0.62, 0.74, 0.95), hud.font)
	_box(self, L.search.grow(1.0 * k), Color(0.02, 0.03, 0.07), Color(0.55, 0.45, 0.24, 0.9), 1.4, 3.0)
	for i in CHIPS.size():
		var r: Rect2 = L["chip%d" % i]
		var on := filter == i
		var hov: bool = hover.get("kind", "") == "chip" and int(hover.idx) == i
		_box(self, r, Color(0.2, 0.26, 0.5) if on else (Color(0.12, 0.16, 0.3) if hov else Color(0.07, 0.09, 0.18)), GOLD if on else Color(0.55, 0.45, 0.24, 0.8), 1.4, 4.0)
		_t(self, r.position + Vector2(0, r.size.y * 0.5 + 5.0 * k), str(CHIPS[i][0]), 13.0, Color(1.0, 0.93, 0.74) if on else Color(0.78, 0.82, 0.92), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	# the scroll bar
	draw_rect(L.sbar, Color(0.02, 0.03, 0.07, 0.9))
	var ms := max_scroll()
	if ms > 0.0:
		var rows := ceili(float(list.size()) / float(COLS))
		var th: float = maxf(L.sbar.size.y * 234.0 / (rows * (CELL + GAP) - GAP), 24.0 * k)
		var ty: float = L.sbar.position.y + (L.sbar.size.y - th) * scroll / ms
		_box(self, Rect2(L.sbar.position.x, ty, L.sbar.size.x, th), Color(0.72, 0.58, 0.3), Color(0.35, 0.28, 0.14), 1.0, 3.0)
	_draw_detail()
	var hint := "%s or Esc: close     Drag, double-click or shift-click: move across     Right-click: use" % Settings.key_name("bag").to_upper()
	_t(self, Vector2(win.position.x, win.end.y - 9.0 * k), hint, 12.0, Color(0.78, 0.7, 0.5), hud.font, HORIZONTAL_ALIGNMENT_CENTER, win.size.x)

# the Item Box grid, in its own clipped control (coordinates are local to it)
func _draw_grid() -> void:
	var inv = _inv()
	var off: Vector2 = -L.grid.position
	if list.is_empty():
		var t := "Nothing stored yet.\nDrag items here, or press Store all." if inv.box.is_empty() else "Nothing matches."
		var y := 40.0 * k
		for ln in t.split("\n"):
			_t(gridc, Vector2(0, y), ln, 15.0, Color(0.6, 0.68, 0.85), hud.font, HORIZONTAL_ALIGNMENT_CENTER, L.grid.size.x)
			y += 24.0 * k
		return
	for j in list.size():
		var r := box_rect(j)
		if r.end.y < L.grid.position.y or r.position.y > L.grid.end.y:
			continue
		var id: String = list[j]
		var hov: bool = hover.get("kind", "") == "box" and str(hover.id) == id
		var rr := Rect2(r.position + off, r.size)
		_slot(gridc, rr, id, inv.box_count(id), false, hov)
		if sel.src == "box" and sel.id == id:
			_frame_sel(gridc, rr)

func _draw_detail() -> void:
	var d: Rect2 = L.detail
	_box(self, d, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var s := selected()
	var ir := Rect2(d.position + Vector2(14.0, 14.0) * k, Vector2(76.0, 76.0) * k)
	if s.id == "":
		_slot(self, ir, "", 0, false, false)
		_t(self, d.position + Vector2(104.0, 38.0) * k, "Nothing selected", 20.0, Color(0.75, 0.8, 0.95), hud.font_head)
		_t(self, d.position + Vector2(104.0, 64.0) * k, "Click an item to see what it is. Drag it, or double-click it, to move it", 14.0, Color(0.62, 0.7, 0.88), hud.font)
		_t(self, d.position + Vector2(104.0, 84.0) * k, "between the bag and the Item Box. Right-click a potion to drink it.", 14.0, Color(0.62, 0.7, 0.88), hud.font)
	else:
		var id: String = s.id
		_slot(self, ir, id, 0, false, false)
		var rc := Items.rarity_col(id)
		_t(self, d.position + Vector2(104.0, 34.0) * k, Items.item_name(id), 20.0, rc, hud.font_head)
		var where := ("In the bag: %d" % s.n) if s.src == "bag" else ("In the Item Box: %s" % _fmt(s.n))
		_t(self, d.position + Vector2(104.0, 56.0) * k, "%s  ·  %s  ·  %s" % [Items.RARITY_NAMES[Items.rarity(id)], Items.KIND_NAMES[Items.kind(id)], where], 14.0, Color(0.7, 0.86, 1.0), hud.font)
		var y := 80.0
		for ln in _wrap(str(Items.info(id).desc), 15.0, 470.0 * k, hud.font):
			_t(self, d.position + Vector2(104.0, y) * k, ln, 15.0, Color(0.92, 0.94, 1.0), hud.font)
			y += 19.0
		var eff := str(Items.info(id).get("effect", ""))
		if eff != "":
			_t(self, d.position + Vector2(104.0, 143.0) * k, eff, 14.0, Color(0.55, 0.95, 0.6), hud.font)
		_t(self, d.position + Vector2(104.0, 143.0) * k, "Sells for %d G each" % Items.value(id), 14.0, Color(1.0, 0.86, 0.4), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 460.0 * k)
	var moving := "To the bag" if s.src == "box" else "To the Item Box"
	_button(self, "b_use", "Use")
	var is_quick: bool = s.id != "" and hud.player.quick == s.id
	_button(self, "b_quick", "Quick: off" if is_quick else "Quick slot")
	_button(self, "b_move", moving)
	_button(self, "b_split", "Split")
	_button(self, "b_discard", "Discard", Color(0.34, 0.1, 0.12))
	if msg_t > 0.0 and msg != "":
		_t(self, Vector2(L.b_use.position.x, d.end.y - 12.0 * k), msg, 13.0, Color(1.0, 0.95, 0.75, clampf(msg_t / 0.6, 0.0, 1.0)), hud.font, HORIZONTAL_ALIGNMENT_LEFT, 270.0 * k)

func _wrap(s: String, fs: float, w: float, f: Font) -> Array:
	var lines: Array = []
	var cur := ""
	var sz := int(round(fs * k))
	for word in s.split(" "):
		var t: String = word if cur == "" else cur + " " + word
		if cur != "" and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > w:
			lines.append(cur)
			cur = word
		else:
			cur = t
	if cur != "":
		lines.append(cur)
	return lines

# tooltip, the carried item, the discard question
func _draw_over() -> void:
	if not is_open:
		return
	var c := over
	if not drag.is_empty():
		var gh := Rect2(mouse - Vector2(CELL, CELL) * k * 0.5, Vector2(CELL, CELL) * k)
		c.draw_rect(gh, Color(0.05, 0.07, 0.14, 0.75))
		Items.draw_icon(c, str(drag.id), gh.get_center(), gh.size.x * 0.74, 0.9)
	elif confirm.is_empty():
		var tid := ""
		if hover.get("kind", "") == "slot":
			var sl = _inv().slots[int(hover.idx)]
			tid = "" if sl == null else str(sl.id)
		elif hover.get("kind", "") == "box":
			tid = str(hover.id)
		if tid != "":
			_tooltip(c, tid)
	if not confirm.is_empty():
		c.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		var r: Rect2 = L.confirm
		_box(c, r, Color(0.05, 0.07, 0.15, 0.99), BRASS, 2.6, 6.0)
		_t(c, r.position + Vector2(0, 34.0 * k), "Throw it away?", 20.0, Color(1.0, 0.92, 0.7), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_t(c, r.position + Vector2(0, 62.0 * k), "%d x %s" % [int(confirm.n), Items.item_name(str(confirm.id))], 16.0, Items.rarity_col(str(confirm.id)), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_t(c, r.position + Vector2(0, 82.0 * k), "It is gone for good.", 13.0, Color(0.75, 0.8, 0.95), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		for pair in [["c_yes", "Discard", Color(0.4, 0.1, 0.12), "yes"], ["c_no", "Keep it", Color(0.12, 0.17, 0.34), "no"]]:
			var br: Rect2 = L[pair[0]]
			var hov: bool = hover.get("kind", "") == pair[3]
			_box(c, br, (pair[2] as Color).lightened(0.18 if hov else 0.0), GOLD if hov else Color(0.72, 0.58, 0.3), 1.6)
			_t(c, br.position + Vector2(0, br.size.y * 0.5 + 5.0 * k), str(pair[1]), 14.0, Color(1.0, 0.93, 0.74), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)

func _tooltip(c: CanvasItem, id: String) -> void:
	var info := Items.info(id)
	var tw := 250.0 * k
	var lines := _wrap(str(info.desc), 14.0, tw, hud.font)
	var eff := str(info.get("effect", ""))
	var h := (34.0 + 20.0 + lines.size() * 18.0 + (20.0 if eff != "" else 0.0) + 24.0) * k
	var r := Rect2(mouse + Vector2(18.0, 18.0) * k, Vector2(tw + 24.0 * k, h))
	if r.end.x > size.x - 6.0:
		r.position.x = mouse.x - r.size.x - 12.0 * k
	if r.end.y > size.y - 6.0:
		r.position.y = size.y - 6.0 - r.size.y
	_box(c, r, Color(0.03, 0.05, 0.12, 0.97), Color(Items.rarity_col(id).r, Items.rarity_col(id).g, Items.rarity_col(id).b, 0.9), 1.8, 5.0)
	var x := r.position.x + 12.0 * k
	var y := r.position.y + 24.0 * k
	_t(c, Vector2(x, y), Items.item_name(id), 16.0, Items.rarity_col(id), hud.font_head)
	y += 20.0 * k
	_t(c, Vector2(x, y), "%s  ·  %s" % [Items.RARITY_NAMES[Items.rarity(id)], Items.KIND_NAMES[Items.kind(id)]], 13.0, Color(0.7, 0.86, 1.0), hud.font)
	y += 20.0 * k
	for ln in lines:
		_t(c, Vector2(x, y), ln, 14.0, Color(0.93, 0.95, 1.0), hud.font)
		y += 18.0 * k
	if eff != "":
		_t(c, Vector2(x, y + 2.0 * k), eff, 13.0, Color(0.55, 0.95, 0.6), hud.font)
		y += 20.0 * k
	_t(c, Vector2(x, y + 4.0 * k), "Sells for %d G each" % Items.value(id), 13.0, Color(1.0, 0.86, 0.4), hud.font)
