extends Control
# The talk window (M4.7a): the glass dialogue box (dialogue.gd: a name plate and a typed line) with up to four option rows above it, for
# the side-quest people and for reading a letter. hud.gd owns it like the shop window (open_talk / close_talk: the player is held, the mouse
# freed). Keys (given to it by hud.gd): 1-4 pick, Up/Down then Enter / E pick, Space / Enter / E / a click finishes a line, goes on or
# closes; Esc first puts a question away, then closes. The talker is kept above the box (the lens is slid down) and the options go to the
# side of the screen the talker is not on. The words and what a pick does come from the static functions below (the quest state).
# Tests read `page`, `line_i`, `sel`, `rows`, `box` and `panel`.

const Quests := preload("res://scripts/quests.gd")
const Sides := preload("res://scripts/sidequests.gd")
const Items := preload("res://scripts/items.gd")
const Settings := preload("res://scripts/settings.gd")
const Dialogue := preload("res://scripts/dialogue.gd")
const Screen := preload("res://scripts/screen.gd")
const Relations := preload("res://scripts/relations.gd")
const Classes := preload("res://scripts/classes.gd")

const SPAR_LINE := "Ready when you are. We do it out in the street."
const RANGE_LINE := "Five straw men, forty seconds. Only arrows count."
const NO_BOW_LINE := "You'll want a bow in your hand first."
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const TEXT := Color(0.93, 0.95, 1.0)
const COLUMN := 360.0             # the option rows' width
const ROW := 38.0
const GAP := 14.0                 # kept between the feet of whoever is on screen and the box
const OPEN_GUARD := 0.2           # the key that opened the window does nothing in it

var hud
var is_open := false
var age_open := 0.0
var page: Dictionary = {}         # {"who", "lines": [], "options": [{id, text}], "back": words for Esc, "quest"}
var line_i := 0
var sel := 0
var npc := ""                     # the person spoken to ("" while reading a letter)
var node: Node3D = null           # where they stand
var height := 1.7
var box: PanelContainer
var panel: PanelContainer
var list: VBoxContainer
var rows: Array = []              # the option buttons showing

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	box = Dialogue.new()
	box.setup(hud.font, hud.font_head)
	add_child(box)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.13, 0.96)
	sb.border_color = BRASS
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	panel.visible = false
	add_child(panel)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	panel.add_child(list)

# ---------- opening and pages ----------

func open_page(p: Dictionary, who_id := "", who: Node3D = null, h := 1.7) -> void:
	is_open = true
	visible = true
	age_open = 0.0
	npc = who_id
	node = who
	height = h
	set_process(true)
	show_page(p)

func close_window() -> void:
	is_open = false
	visible = false
	set_process(false)
	box.visible = false
	panel.visible = false
	page = {}
	node = null

func show_page(p: Dictionary) -> void:
	page = p
	line_i = 0
	sel = 0
	_say()

func _say() -> void:
	box.say(str(page.who), str(page.lines[line_i]))
	box.more_lbl.text = "Space / %s / click  >      Esc: close" % Settings.key_name("interact").to_upper()
	_options()

func _last() -> bool:
	return line_i >= (page.lines as Array).size() - 1

# the rows show with the page's last line
func _options() -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	rows.clear()
	var opts: Array = page.get("options", []) if _last() else []
	panel.visible = not opts.is_empty()
	for i in opts.size():
		var b := Button.new()
		b.text = "%d   %s" % [i + 1, str(opts[i].text)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(COLUMN, ROW)
		b.add_theme_font_override("font", hud.font)
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", TEXT)
		b.pressed.connect(pick.bind(i))
		b.mouse_entered.connect(_hover.bind(i))
		list.add_child(b)
		rows.append(b)
	panel.reset_size()
	_paint()

func _hover(i: int) -> void:
	sel = i
	_paint()

func _paint() -> void:
	for i in rows.size():
		var on: bool = i == sel
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.2, 0.27, 0.52) if on else Color(0.1, 0.14, 0.3)
		st.border_color = GOLD if on else Color(0.45, 0.4, 0.3)
		st.set_border_width_all(2 if on else 1)
		st.set_corner_radius_all(5)
		st.content_margin_left = 12.0
		for s in ["normal", "hover", "pressed"]:
			(rows[i] as Button).add_theme_stylebox_override(s, st)

# ---------- keys and clicks ----------

# next line, or the chosen row, or close
func advance() -> void:
	if age_open < OPEN_GUARD:
		return
	if box.typing():
		box.finish()
	elif not _last():
		line_i += 1
		_say()
	elif not rows.is_empty():
		pick(sel)
	else:
		hud.close_talk()

func pick(i: int) -> void:
	if age_open < OPEN_GUARD or i < 0 or i >= rows.size():
		return
	var opt: Dictionary = page.options[i]
	var next := pick_page(hud.player, npc, page, str(opt.id))
	if next.is_empty():
		hud.close_talk()
		return
	show_page(next)

# Esc: a question on screen is put away first
func cancel() -> void:
	if not rows.is_empty():
		show_page({"who": page.who, "lines": [str(page.get("back", "Another time, then."))], "options": []})
	else:
		hud.close_talk()

func key(code: int) -> void:
	var interact := int(Settings.keys.get("interact", KEY_E))
	if code == KEY_ESCAPE:
		cancel()
	elif code >= KEY_1 and code <= KEY_4:
		pick(code - KEY_1)
	elif code >= KEY_KP_1 and code <= KEY_KP_4:
		pick(code - KEY_KP_1)
	elif (code == KEY_UP or code == KEY_DOWN) and not rows.is_empty():
		sel = posmod(sel + (-1 if code == KEY_UP else 1), rows.size())
		_paint()
	elif code == KEY_SPACE or code == KEY_ENTER or code == KEY_KP_ENTER or code == interact:
		advance()

# ---------- per frame ----------

func _process(dt: float) -> void:
	age_open += dt
	box.tick(dt)
	_place()
	_frame()

# the box's top edge (the options sit on it, on the side away from the talker; slid further if you or they are in the way)
func _place() -> void:
	if not panel.visible:
		return
	panel.reset_size()
	var br := box.get_global_rect()
	var cam := get_viewport().get_camera_3d()
	var left := false
	var bodies: Array[Rect2] = []
	if cam != null and node != null and is_instance_valid(node) and not cam.is_position_behind(node.global_position + Vector3.UP):
		left = cam.unproject_position(node.global_position + Vector3.UP).x > get_viewport_rect().size.x * 0.5
		bodies.append(Screen.body_rect(cam, node, height))
		bodies.append(Screen.body_rect(cam, hud.player))
	var w := panel.size.x
	var y := br.position.y - panel.size.y - 8.0
	var xs: Array[float] = [br.position.x, br.end.x - w]
	if not left:
		xs.reverse()
	for r in bodies:                                                 # just clear of either of them
		xs.append(r.position.x - w - 8.0)
		xs.append(r.end.x + 8.0)
	panel.position = Vector2(xs[0], y)
	for x in xs:
		var at := Rect2(clampf(x, 8.0, get_viewport_rect().size.x - w - 8.0), y, w, panel.size.y)
		if not bodies.any(func(r: Rect2) -> bool: return r.intersects(at)):
			panel.position = at.position
			return

# you and the talker stand above the box: the lens is slid down until the lowest feet clear it (and back up when they have room)
func _frame() -> void:
	var cam := get_viewport().get_camera_3d()
	var top := box.get_global_rect()
	if cam == null or not box.visible or top.size.y < 60.0 or top.position.y < get_viewport_rect().size.y * 0.4:      # not laid out yet
		return
	var low := Screen.body_rect(cam, hud.player).end.y
	var who := hud.player as Node3D
	if node != null and is_instance_valid(node):
		var r := Screen.body_rect(cam, node, height)
		if r.has_area() and r.end.y > low:
			low = r.end.y
			who = node
	var over: float = low - (top.position.y - GAP)
	if over > 0.5 or (over < -6.0 and cam.v_offset < 0.0):
		cam.v_offset = minf(0.0, cam.v_offset - over * Screen.depth(cam, who.global_position) / Screen.factor(cam))

# ---------- what is said (the quest state) ----------

static func _page(who: String, lines: Array, options: Array = [], back := "Another time, then.") -> Dictionary:
	return {"who": who, "lines": lines, "options": options, "back": back}

static func who_name(id: String) -> String:
	return str(Sides.PEOPLE.get(id, {}).get("name", id.capitalize()))

# the person's line for the quest state (standee.gd's rule, on the data)
static func greeting(pl, id: String) -> String:
	var lines: Dictionary = Sides.PEOPLE[id].lines
	var after := after_line(pl, id)
	if after != "":
		return after
	for key in lines:
		var k := str(key)
		if k.contains("=") and Quests.choice(pl.quests, k.get_slice("=", 0)) == k.get_slice("=", 1):
			return str(lines[k][0])
	for key in lines:
		var k := str(key)
		if k.begins_with("done:") and Quests.times_done(pl.quests, k.trim_prefix("done:")) > 0:
			return str(lines[k][0])
	for key in lines:
		var k := str(key)
		if k.begins_with("active:") and Quests.is_active(pl.quests, k.trim_prefix("active:")):
			return str(lines[k][0])
	return str((lines.default as Array)[0])

# the line kept for when that quest is over and that choice was made ("after:<quest>.<key>=<id>"), "" when none
static func after_line(pl, id: String) -> String:
	var lines: Dictionary = Sides.PEOPLE[id].lines
	for key in lines:
		var k := str(key)
		if not k.begins_with("after:"):
			continue
		var cond := k.trim_prefix("after:")
		var choice_key := cond.get_slice("=", 0)
		if Quests.times_done(pl.quests, choice_key.get_slice(".", 0)) > 0 and Quests.choice(pl.quests, choice_key) == cond.get_slice("=", 1):
			return str(lines[k][0])
	return ""

# the choice step of an active side quest waiting on this person: [quest, objective] or []
static func _choice_step(pl, id: String) -> Array:
	for q in (pl.quests.active as Dictionary).keys():
		if not Quests.is_side(str(q)):
			continue
		var i := Quests.current(pl.quests, str(q))
		if i >= 0 and str(Quests.objectives(str(q))[i].type) == "choice" and str(Quests.objectives(str(q))[i].npc) == id:
			return [str(q), Quests.objectives(str(q))[i]]
	return []

static func _choice_page(pl, id: String, step: Array, before := "") -> Dictionary:
	var o: Dictionary = step[1]
	var lines: Array = (o.get("tell", []) as Array).duplicate()        # what they have to say before the question
	if before != "":
		lines.push_front(before)
	lines.append(str(o.prompt))
	var opts: Array = []
	for opt in o.options:
		opts.append({"id": str(opt.id), "text": str(opt.text)})
	var p := _page(who_name(id), lines, opts)
	p["quest"] = step[0]
	return p

# talking to a side-quest person: what was owed is delivered, finished business is paid, a decision is asked, a job is offered, else a line
static func talk_page(pl, id: String) -> Dictionary:
	if Sides.MEET_ON_TALK.has(id):
		Relations.meet(pl, id, Relations.first_met(id), 0)
	var story: Array = []                                           # a talk step with something to tell ("says")
	for q in (pl.quests.active as Dictionary).keys():
		var i := Quests.current(pl.quests, str(q))
		if i >= 0 and str(Quests.objectives(str(q))[i].get("npc", "")) == id:
			story = (Quests.objectives(str(q))[i].get("says", []) as Array).duplicate()
	var spar := _spar_step(pl, id)
	if spar != "":
		var sp := _page(who_name(id), [SPAR_LINE], [{"id": "spar", "text": "Spar"}, {"id": "no", "text": "Not yet"}])
		sp["quest"] = spar
		return sp
	var shoot := _range_step(pl, id)
	if shoot != "":
		if not Classes.is_bow(pl.stats.weapon_kind):
			return _page(who_name(id), [NO_BOW_LINE])
		var rp := _page(who_name(id), [RANGE_LINE], [{"id": "range", "text": "Start a round"}, {"id": "no", "text": "Not yet"}])
		rp["quest"] = shoot
		return rp
	var said := Quests.on_talk(pl, id)
	if not story.is_empty():
		return _page(who_name(id), story)
	for q in (pl.quests.active as Dictionary).keys():
		var d := Quests.def(str(q))
		if Quests.is_side(str(q)) and str(d.get("giver_npc", "")) == id and Quests.ready(pl.quests, str(q)):
			var r := Quests.complete(pl, str(q))
			var words := str(r.line) if bool(r.ok) else str(r.msg)
			return _page(who_name(id), [words if words != "" else "Thank you."])
	var step := _choice_step(pl, id)
	if not step.is_empty():
		return _choice_page(pl, id, step, said)
	if said != "":
		return _page(who_name(id), [said])
	for q in Quests.DEFS:
		var d: Dictionary = Quests.DEFS[q]
		if bool(d.get("side", false)) and str(d.giver_npc) == id \
				and Quests.can_accept(pl.quests, str(q), str(pl.guild.get("rank", "")), int(pl.guild.get("points", 0)), Quests.player_ctx(pl)) == "":
			var p := _page(who_name(id), [str(d.offer)], [{"id": "accept", "text": "Accept"}, {"id": "no", "text": "Not now"}])
			p["quest"] = str(q)
			return p
	var why := _mentor_refusal(pl, id)
	return _page(who_name(id), [why if why != "" else greeting(pl, id)])

# what a mentor says to one of their own who is not ready yet (class level, rank); "" to anyone else: they get the ambient line
static func _mentor_refusal(pl, id: String) -> String:
	var ctx := Quests.player_ctx(pl)
	for q in Quests.DEFS:
		var d: Dictionary = Quests.DEFS[q]
		if not d.has("cls") or str(d.giver_npc) != id or str(d.cls) != str(ctx.cls) or Quests.times_done(pl.quests, str(q)) > 0 \
				or Quests.is_active(pl.quests, str(q)) or (d.has("prereq") and Quests.times_done(pl.quests, str(d.prereq)) <= 0):
			continue
		return Quests.can_accept(pl.quests, str(q), str(pl.guild.get("rank", "")), int(pl.guild.get("points", 0)), ctx)
	return ""

# the quest whose current step is a spar with this person, else ""
static func _spar_step(pl, id: String) -> String:
	for q in (pl.quests.active as Dictionary).keys():
		var i := Quests.current(pl.quests, str(q))
		if i >= 0 and str(Quests.objectives(str(q))[i].type) == "spar" and str(Quests.objectives(str(q))[i].npc) == id:
			return str(q)
	return ""

# the quest whose current step is a round on this person's range, else ""
static func _range_step(pl, id: String) -> String:
	for q in (pl.quests.active as Dictionary).keys():
		var i := Quests.current(pl.quests, str(q))
		if i >= 0 and str(Quests.objectives(str(q))[i].type) == "range" and str(Quests.objectives(str(q))[i].npc) == id:
			return str(q)
	return ""

# an option picked: the next page, {} to close the window
static func pick_page(pl, id: String, p: Dictionary, opt_id: String) -> Dictionary:
	var q := str(p.get("quest", ""))
	if opt_id == "no":
		return {}
	if opt_id == "spar":
		pl.spar_wanted = true                       # spar.gd starts it once the window is gone
		return {}
	if opt_id == "range":
		pl.range_wanted = true                      # range.gd starts the round once the window is gone
		return {}
	if opt_id == "accept":
		var why := Quests.accept(pl, q)
		return _page(who_name(id), [why if why != "" else str(Quests.def(q).accepted)])
	var i := Quests.current(pl.quests, q)
	var line := ""
	if i >= 0 and str(Quests.objectives(q)[i].type) == "choice":
		for opt in Quests.objectives(q)[i].options:
			if str(opt.id) == opt_id:
				line = str(opt.get("line", ""))
	var refused := Quests.choose(pl, q, opt_id)
	if refused != "":                                                # still to be decided: the same options under the reason
		var again := p.duplicate()
		again.who = ""                                               # the game speaking, not them
		again.lines = [refused]
		return again
	return _page(who_name(id), [line]) if line != "" else {}

# the words of a letter from the bag
# words from someone with no window of their own (the innkeeper over the menu board)
static func note_page(who: String, line: String) -> Dictionary:
	return _page(who, [line])

static func letter_page(item: String) -> Dictionary:
	return _page(str(Items.info(item).get("head", "Lina's letter")), (Items.info(item).get("read", []) as Array).duplicate(), [], "You fold the letter away.")
