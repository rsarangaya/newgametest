extends Control
# The debug panel (F7 while debug mode is on, Options): cheats and teleports for testing. hud.gd owns the window like the shop's: it opens and
# closes it, freezes the player and frees the mouse; Esc or F7 closes it. Plain Godot controls in the game's glass-and-gold frame.
# The act_* functions do the work and return the line shown at the bottom; the buttons and the tests call them.

const Settings := preload("res://scripts/settings.gd")
const Classes := preload("res://scripts/classes.gd")
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Quests := preload("res://scripts/quests.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Loot := preload("res://scripts/loot.gd")
const Monster := preload("res://scripts/monster.gd")
const Magic := preload("res://scripts/magic.gd")
const World := preload("res://scripts/world.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Skills := preload("res://scripts/skills.gd")

const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)

var hud
var main: Node
var is_open := false
var panel: PanelContainer
var msg_lbl: Label
var level_box: SpinBox
var gold_box: SpinBox
var class_ob: OptionButton
var clv_box: SpinBox
var rank_ob: OptionButton
var points_box: SpinBox
var item_ob: OptionButton
var count_box: SpinBox
var cheat_ob: OptionButton
var skill_ob: OptionButton
var slv_box: SpinBox
var spts_box: SpinBox
var god_check: CheckBox
var overlay_check: CheckBox
var tier_ob: OptionButton
var place_ob: OptionButton
var kind_ob: OptionButton
var mlv_box: SpinBox
var quest_ob: OptionButton
var _places: Array = []                   # [{"name", "at": Vector3}]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP                  # clicks beside the panel go nowhere
	visible = false
	draw.connect(func() -> void: draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.02, 0.55)))

func open_panel() -> void:
	if panel == null:
		_build()
	is_open = true
	visible = true
	msg_lbl.text = "Esc or %s: close." % Settings.key_name("debug")
	_fill()
	queue_redraw()

func close_panel() -> void:
	is_open = false
	visible = false
	for ob in [cheat_ob, skill_ob, class_ob, rank_ob, item_ob, tier_ob, place_ob, kind_ob, quest_ob]:
		if ob != null:
			ob.get_popup().hide()

func say(t: String) -> String:
	if msg_lbl != null:
		msg_lbl.text = t
	return t

# ---------- the actions ----------

func _pl():
	return hud.player

# the level with what comes with it: 3 points and the class's growth for every level up (taken back going down), and full bars
func act_level(n: int) -> String:
	var st = _pl().stats
	n = clampi(n, 1, 99)
	var d: int = n - int(st.level)
	var g: Dictionary = st.info().get("growth", {})
	for k in g:
		st.base[k] = maxi(int(st.base[k]) + d * int(g[k]), 1)
	st.points = maxi(int(st.points) + d * 3, 0)
	_pl().skill_pts = maxi(int(_pl().skill_pts) + d, 0)
	_pl().skill_rev += 1
	st.level = n
	st.xp = 0
	st.full()
	return say("Level %d." % n)

func act_gold(n: int) -> String:
	_pl().money = clampi(n, 0, 9999999)
	return say("Gold set to %d." % int(_pl().money))

# the same steps as a promotion at the guild (guild.gd _promote)
func act_class(id: String) -> String:
	if not Classes.BASE.has(id) and not Classes.MASTERS.has(id):
		return say("No such class: %s" % id)
	var pl = _pl()
	pl.stats.set_class(id)
	pl.equip_class()
	pl.stats.full()
	return say("Class: %s." % pl.stats.info().name)

# the cheat skill ("" for none); Second Wind comes unspent
func act_cheat(id: String) -> String:
	if id != "" and not Cheats.has(id):
		return say("No such cheat skill: %s" % id)
	_pl().cheat = id
	_pl().cheat_used = false
	return say("Cheat skill: %s." % (Cheats.info(id).name if id != "" else "none"))

func act_skill(id: String, lv: int) -> String:
	if not Skills.SKILLS.has(id):
		return say("No such skill: %s" % id)
	Skills.set_level(_pl().skills, id, lv)
	_pl().skill_rev += 1
	return say("%s level %d." % [Skills.SKILLS[id].name, Skills.level(_pl().skills, id)])

func act_skill_points(n: int) -> String:
	_pl().skill_pts = clampi(n, 0, 999)
	_pl().skill_rev += 1
	return say("Skill points: %d." % int(_pl().skill_pts))

func act_class_level(n: int) -> String:
	var st = _pl().stats
	n = clampi(n, 1, 99)
	st.class_levels[st.cls] = {"lv": n, "xp": 0}
	return say("%s class level %d." % [st.info().name, n])

# a player without a guild card gets one first (what registration writes, without changing the class)
func _card() -> void:
	var pl = _pl()
	if str(pl.guild.get("rank", "")) != "":
		return
	pl.guild["name"] = pl.player_name
	pl.guild["rank"] = "F"
	pl.guild["points"] = 0
	pl.guild["grade"] = "F"
	pl.guild["registered"] = Time.get_date_string_from_system()
	pl.guild["branch"] = "Aldwick"

func act_rank(r: String) -> String:
	if not Quests.RANKS.has(r):
		return say("No such rank: %s" % r)
	_card()
	_pl().guild["rank"] = r
	_pl().quest_rev += 1
	return say("Guild rank %s." % r)

func act_points(n: int) -> String:
	_card()
	_pl().guild["points"] = maxi(n, 0)
	_pl().quest_rev += 1
	return say("Guild points: %d." % maxi(n, 0))

func act_give(id: String, n: int) -> String:
	if Items.info(id).is_empty():
		return say("No such item: %s" % id)
	n = clampi(n, 1, 999)
	var left: int = _pl().inv.add(id, n)
	Quests.check_bag(_pl(), true)
	if left > 0:
		return say("%s: %d added, %d did not fit." % [Items.item_name(id), n - left, left])
	return say("%s x%d added." % [Items.item_name(id), n])

func act_heal() -> String:
	var pl = _pl()
	pl.stats.full()
	if Tamer.valid(pl.partner):
		pl.partner.get_up(1.0)
		pl.partner.stats.full()
	return say("Fully healed.")

func act_god(on: bool) -> String:
	_pl().god = on
	god_check_sync(on)
	return say("God mode %s." % ("on" if on else "off"))

func god_check_sync(on: bool) -> void:
	if god_check != null:
		god_check.set_pressed_no_signal(on)

func act_overlay(on: bool) -> String:
	hud.debug_overlay = on
	if overlay_check != null:
		overlay_check.set_pressed_no_signal(on)
	return say("Status overlay %s." % ("on" if on else "off"))

func act_tier(n: int) -> String:
	_pl().tier_override = clampi(n, 0, Magic.MAX_TIER)
	if tier_ob != null:
		tier_ob.select(_pl().tier_override)
	return say("Spell tier: %s." % (str(_pl().tier_override) if _pl().tier_override > 0 else "their own"))

# the named places, each with the height to look for the floor from
func places() -> Array:
	var out: Array = []
	var add := func(name: String, x: float, z: float, y = null) -> void:
		out.append({"name": name, "at": Vector3(x, float(y) if y != null else World.height(x, z), z)})
	add.call("Town square", 0.0, 7.0)
	add.call("South gate", World.GATE_S.x, World.GATE_S.y - 4.0)
	add.call("North gate", World.GATE_N.x, World.GATE_N.y + 4.0)
	for b in main.interior_node.buildings:
		if b.id == "guild" or b.id == "inn":
			var p: Vector3 = b.door_out + (b.face_out as Vector3) * 1.5
			add.call("Guild hall door" if b.id == "guild" else "Inn door", p.x, p.z, b.door_out.y)
	add.call("Cave mouth", World.CAVE.x - 3.0, World.CAVE.y, World.CAVE_Y)
	var g := World.DEN + Vector2(cos(World.DEN_GATE), sin(World.DEN_GATE)) * (World.DEN_R + 3.0)
	add.call("Goblin den gate", g.x, g.y)
	for h in Contracts.HIDEOUTS:
		add.call("Bandit camp: " + str(h.name).trim_prefix("the "), h.at.x, h.at.y)
	return out

func act_teleport(i: int) -> String:
	var l := places()
	if i < 0 or i >= l.size():
		return say("No such place.")
	var why: String = main.debug_teleport(l[i].at)
	if why != "":
		return say(why)
	_close()
	return say("Teleported: %s." % l[i].name)

# the kinds with a loot table (Brann is left out: he belongs to the inn's brawl)
static func kinds() -> Array:
	var out: Array = []
	for k in Loot.TABLES:
		if Monster.KINDS.has(k) and k != "bully":
			out.append(k)
	return out

func act_spawn(kind: String, lv: int) -> String:
	if not kinds().has(kind):
		return say("No such monster: %s" % kind)
	if main.debug_spawn(kind, clampi(lv, 1, 99)) == null:
		return say("Not indoors.")
	_close()
	return say("Spawned: %s Lv %d." % [kind, lv])

# meets every objective (collect items are put in the bag), then pays as usual
func act_finish(id: String) -> String:
	var pl = _pl()
	if not Quests.is_active(pl.quests, id):
		return say("No such active quest.")
	var os := Quests.objectives(id)
	for i in os.size():
		var o: Dictionary = os[i]
		if str(o.type) == "collect":
			var miss: int = Quests.goal(o) - pl.inv.count(str(o.item))
			if miss > 0:
				pl.inv.add(str(o.item), miss)
		else:
			var p: Array = pl.quests.active[id].progress
			while p.size() <= i:
				p.append(0)
			p[i] = (1 << (o.spots as Array).size()) - 1 if str(o.type) == "clue" else Quests.goal(o)
	Quests.check_bag(pl, false)
	var t := Quests.title(id)
	var r: Dictionary = Quests.complete(pl, id)
	_fill_quests()
	return say(("Finished: %s." % t) if r.ok else str(r.msg))

func act_fail(id: String) -> String:
	var t := Quests.title(id)
	if not Quests.fail(_pl(), id, "debug"):
		return say("No such active quest.")
	_fill_quests()
	return say("Failed: %s." % t)

func act_refresh() -> String:
	if str(_pl().guild.get("rank", "")) == "":
		return say("Register at the guild first (or set a rank).")
	Quests.refresh(_pl())
	_fill_quests()
	return say("The board has new contracts.")

func _close() -> void:
	if hud.debug_open:
		hud.toggle_debug()

# ---------- building ----------

func _theme() -> Theme:
	var th: Theme = main.menu.theme_.duplicate(true)
	th.default_font_size = 15
	th.set_font_size("font_size", "Button", 15)
	th.set_font_size("font_size", "OptionButton", 15)
	for t in ["Button", "OptionButton"]:
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			if th.has_stylebox(s, t):
				var sb: StyleBox = th.get_stylebox(s, t).duplicate()
				sb.set_content_margin_all(4)
				sb.content_margin_left = 10
				sb.content_margin_right = 10
				th.set_stylebox(s, t, sb)
	var pop := StyleBoxFlat.new()                             # the drop-down lists in the same glass
	pop.bg_color = Color(0.035, 0.06, 0.15, 0.98)
	pop.border_color = BRASS
	pop.set_border_width_all(1)
	pop.set_content_margin_all(6)
	th.set_stylebox("panel", "PopupMenu", pop)
	var hov := StyleBoxFlat.new()
	hov.bg_color = Color(0.2, 0.34, 0.62)
	th.set_stylebox("hover", "PopupMenu", hov)
	return th

func _head(text: String, fs: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", hud.font_head)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _line(parent: Node, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	if label != "":
		var l := Label.new()
		l.text = label
		l.custom_minimum_size.x = 100
		l.add_theme_color_override("font_color", GOLD)
		h.add_child(l)
	return h

func _spin(h: Node, lo: int, hi: int, w := 100.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.rounded = true
	s.custom_minimum_size.x = w
	h.add_child(s)
	return s

func _option(h: Node, w: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size.x = w
	ob.clip_text = true
	ob.fit_to_longest_item = false
	ob.focus_mode = Control.FOCUS_NONE
	ob.get_popup().max_size = Vector2i(460, 420)              # long lists scroll instead of leaving the screen
	h.add_child(ob)
	return ob

# value of a spin box, taking what was typed and not yet entered
func _val(s: SpinBox) -> int:
	s.apply()
	return int(s.value)

func _btn(h: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE                         # Space and Enter stay the game's
	b.pressed.connect(func() -> void: cb.call())
	h.add_child(b)
	return b

func _check(h: Node, text: String, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on: bool) -> void: cb.call(on))
	h.add_child(c)
	return c

# the id behind an option button's choice
func _picked(ob: OptionButton) -> String:
	return str(ob.get_item_metadata(ob.selected)) if ob.selected >= 0 else ""

func _add(ob: OptionButton, text: String, id: String) -> void:
	ob.add_item(text)
	ob.set_item_metadata(ob.item_count - 1, id)

func _build() -> void:
	theme = _theme()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.06, 0.15, 0.94)
	sb.border_color = BRASS
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	_head("DEBUG PANEL", 26, v)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)

	_head("Player", 17, left)
	var h := _line(left, "Level")
	level_box = _spin(h, 1, 99)
	_btn(h, "Set", func() -> void: act_level(_val(level_box)))
	h = _line(left, "Gold")
	gold_box = _spin(h, 0, 9999999, 140.0)
	_btn(h, "Set", func() -> void: act_gold(_val(gold_box)))
	h = _line(left, "Class")
	class_ob = _option(h, 200.0)
	for id in Classes.BASE.keys() + Classes.MASTERS.keys():
		_add(class_ob, str(Classes.info(id).name), id)
	_btn(h, "Set", func() -> void:
		act_class(_picked(class_ob))
		_fill())
	h = _line(left, "Class level")
	clv_box = _spin(h, 1, 99)
	_btn(h, "Set", func() -> void: act_class_level(_val(clv_box)))
	h = _line(left, "Guild rank")
	rank_ob = _option(h, 90.0)
	for r in Quests.RANKS:
		_add(rank_ob, r, r)
	_btn(h, "Set", func() -> void: act_rank(_picked(rank_ob)))
	h = _line(left, "Guild points")
	points_box = _spin(h, 0, 999999, 140.0)
	_btn(h, "Set", func() -> void: act_points(_val(points_box)))
	h = _line(left, "Give item")
	item_ob = _option(h, 200.0)
	for id in Items.DB.keys():
		_add(item_ob, "%s  (%s)" % [Items.item_name(id), id], id)
	for id in Gear.all_ids():
		if not Items.DB.has(id):
			_add(item_ob, "%s  (%s)" % [Items.item_name(id), id], id)
	count_box = _spin(h, 1, 999, 80.0)
	_btn(h, "Give", func() -> void: act_give(_picked(item_ob), _val(count_box)))
	h = _line(left, "")
	_btn(h, "Full heal", func() -> void: act_heal())
	god_check = _check(h, "God mode", func(on: bool) -> void: act_god(on))
	overlay_check = _check(h, "Status overlay", func(on: bool) -> void: act_overlay(on))
	h = _line(left, "Spell tier")
	tier_ob = _option(h, 140.0)
	_add(tier_ob, "their own", "0")
	for i in range(1, Magic.MAX_TIER + 1):
		_add(tier_ob, "tier %d" % i, str(i))
	tier_ob.item_selected.connect(func(i: int) -> void: act_tier(i))

	_head("World", 17, right)
	h = _line(right, "Teleport")
	place_ob = _option(h, 250.0)
	_places = places()
	for p in _places:
		_add(place_ob, p.name, p.name)
	_btn(h, "Go", func() -> void: act_teleport(place_ob.selected))
	h = _line(right, "Monster")
	kind_ob = _option(h, 250.0)
	for k in kinds():
		_add(kind_ob, str(Monster.KINDS[k].get("name", str(k).capitalize())), k)
	h = _line(right, "at level")
	mlv_box = _spin(h, 1, 99)
	_btn(h, "Spawn", func() -> void: act_spawn(_picked(kind_ob), _val(mlv_box)))
	h = _line(right, "Quest")
	quest_ob = _option(h, 250.0)
	h = _line(right, "")
	_btn(h, "Finish quest", func() -> void: act_finish(_picked(quest_ob)))
	_btn(h, "Fail quest", func() -> void: act_fail(_picked(quest_ob)))
	h = _line(right, "Board")
	_btn(h, "Refresh board", func() -> void: act_refresh())
	h = _line(right, "Cheat skill")
	cheat_ob = _option(h, 250.0)
	_add(cheat_ob, "none", "")
	for id in Cheats.POOL:
		_add(cheat_ob, str(Cheats.info(id).name), id)
	_btn(h, "Set", func() -> void: act_cheat(_picked(cheat_ob)))
	h = _line(right, "Skill")
	skill_ob = _option(h, 180.0)
	for id in Skills.ORDER:
		_add(skill_ob, str(Skills.SKILLS[id].name), id)
	slv_box = _spin(h, 0, Skills.MAX_LV, 70.0)
	_btn(h, "Set", func() -> void: act_skill(_picked(skill_ob), _val(slv_box)))
	h = _line(right, "Skill points")
	spts_box = _spin(h, 0, 999, 100.0)
	_btn(h, "Set", func() -> void: act_skill_points(_val(spts_box)))

	msg_lbl = Label.new()
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_lbl.custom_minimum_size.x = 400
	msg_lbl.clip_text = true
	msg_lbl.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0))
	v.add_child(msg_lbl)

func _select(ob: OptionButton, id: String) -> void:
	for i in ob.item_count:
		if str(ob.get_item_metadata(i)) == id:
			ob.select(i)
			return

# the controls show what is so now
func _fill() -> void:
	var pl = _pl()
	var st = pl.stats
	level_box.value = st.level
	gold_box.value = pl.money
	_select(class_ob, st.cls)
	_select(cheat_ob, pl.cheat)
	clv_box.value = maxi(st.class_level(), 1)
	_select(rank_ob, str(pl.guild.get("rank", "F")) if str(pl.guild.get("rank", "")) != "" else "F")
	points_box.value = int(pl.guild.get("points", 0))
	mlv_box.value = st.level
	slv_box.value = Skills.level(pl.skills, _picked(skill_ob))
	spts_box.value = pl.skill_pts
	god_check.set_pressed_no_signal(pl.god)
	overlay_check.set_pressed_no_signal(hud.debug_overlay)
	tier_ob.select(clampi(pl.tier_override, 0, Magic.MAX_TIER))
	_fill_quests()

func _fill_quests() -> void:
	if quest_ob == null:
		return
	quest_ob.clear()
	for id in _pl().quests.active:
		_add(quest_ob, Quests.title(str(id)), str(id))
	if quest_ob.item_count == 0:
		_add(quest_ob, "no active quest", "")
