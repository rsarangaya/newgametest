extends CanvasLayer
# Title screen, pause menu and options (controls with key rebinding, sound, graphics). Runs while the game is paused.
# main.gd opens it: "title" at start, "pause" on Esc (or when the browser releases the mouse).

const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const BLUE := Color(0.06, 0.1, 0.2, 0.92)
const EDGE := Color(0.45, 0.7, 1.0, 0.9)

var main: Node
var root: Control
var dim: ColorRect
var screens := {}
var current := ""
var back_to := "title"
var waiting := ""                 # the action waiting for a new key
var key_btns := {}
var font: FontVariation
var font_big: FontVariation
var load_btns: Array = []
var load_infos: Array = []
var tabs := {}
var tab_btns := {}
var toast: Label
var toast_t := 0.0
var theme_: Theme
var rebind_note: Label

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.5
	font_big = FontVariation.new()
	font_big.base_font = ThemeDB.fallback_font
	font_big.variation_embolden = 1.2
	theme_ = _make_theme()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme_
	add_child(root)
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.09, 0.55)
	root.add_child(dim)
	_build_title()
	_build_pause()
	_build_options()
	toast = Label.new()
	toast.add_theme_font_override("font", font)
	toast.add_theme_font_size_override("font_size", 22)
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 6)
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position.y -= 80
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast)
	open("")

func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font
	t.default_font_size = 20
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(10)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		match st:
			"normal": sb.bg_color = Color(0.1, 0.16, 0.3, 0.95)
			"hover": sb.bg_color = Color(0.2, 0.32, 0.55, 1.0)
			"pressed": sb.bg_color = Color(0.32, 0.5, 0.8, 1.0)
			"disabled": sb.bg_color = Color(0.08, 0.1, 0.16, 0.7)
			"focus":
				sb.bg_color = Color(0, 0, 0, 0)
				sb.border_color = EDGE
				sb.set_border_width_all(2)
		t.set_stylebox(st, "Button", sb)
	t.set_color("font_color", "Button", Color(0.92, 0.95, 1.0))
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.55, 0.65))
	t.set_color("font_color", "Label", Color(0.92, 0.95, 1.0))
	t.set_color("font_color", "CheckBox", Color(0.92, 0.95, 1.0))
	return t

func _panel(w: float) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = BLUE
	sb.border_color = EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(26)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.x = w
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	return v

func _title_label(text: String, size: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_big)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.85, 0.93, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.1, 0.3))
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _note(text: String, parent: Node, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.7, 0.78, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(text: String, parent: Node, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 48
	var back := text in ["Back", "Resume", "Quit to Title"]
	b.pressed.connect(func() -> void:
		_ui_sound("ui_back" if back else "ui_confirm")
		cb.call())
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			_ui_sound("ui_hover"))
	parent.add_child(b)
	return b

# menu sounds are ZzFX like the rest (sfx.gd: ui_hover, ui_confirm, ui_back)
func _ui_sound(n: String) -> void:
	if main and main.get("sfx_node"):
		main.sfx_node.play(n, -4.0)

func _build_title() -> void:
	var v := _panel(440)
	_title_label("ISEKAI", 64, v)
	_note("an open-world adventure (working title)", v, 17)
	v.add_child(HSeparator.new())
	_button("Start Game", v, func() -> void: main.start_game(false))
	var lb := _button("Load Game", v, func() -> void: main.start_game(true))
	load_btns.append(lb)
	load_infos.append(_note("", v, 15))
	_button("Options", v, func() -> void: _open_options("title"))
	_button("Exit", v, func() -> void: main.exit_game())
	screens["title"] = v.get_parent()

func _build_pause() -> void:
	var v := _panel(400)
	_title_label("PAUSED", 46, v)
	v.add_child(HSeparator.new())
	_button("Resume", v, func() -> void: main.resume())
	_button("Save Game", v, func() -> void:
		show_toast("Game saved" if SaveGame.save(main.player) else "Could not save")
		_refresh_load())
	var lb := _button("Load Game", v, func() -> void: main.start_game(true))
	load_btns.append(lb)
	load_infos.append(_note("", v, 15))
	_button("Options", v, func() -> void: _open_options("pause"))
	_button("Quit to Title", v, func() -> void: main.quit_to_title())
	_button("Exit Game", v, func() -> void: main.exit_game())
	screens["pause"] = v.get_parent()

func _build_options() -> void:
	var v := _panel(760)
	_title_label("OPTIONS", 40, v)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 8)
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tb)
	for name in ["Controls", "Sound", "Graphics"]:
		var b := _button(name, tb, func() -> void: _show_tab(name))
		b.custom_minimum_size.x = 170
		b.toggle_mode = true
		tab_btns[name] = b
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(700, 440)
	v.add_child(holder)
	tabs["Controls"] = _controls_tab(holder)
	tabs["Sound"] = _sound_tab(holder)
	tabs["Graphics"] = _graphics_tab(holder)
	_button("Back", v, func() -> void: _close_options())
	screens["options"] = v.get_parent()
	_show_tab("Controls")

func _row(parent: Node, label: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 300
	h.add_child(l)
	parent.add_child(h)
	return h

func _controls_tab(holder: Control) -> Control:
	var sc := ScrollContainer.new()
	sc.set_anchors_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	holder.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	rebind_note = _note("Click a key, then press the new key (Esc cancels). Arrow keys and mouse buttons always work too.", v, 15)
	for a in Settings.ACTIONS:
		var h := _row(v, a[1])
		var b := Button.new()
		b.custom_minimum_size = Vector2(220, 38)
		b.pressed.connect(func() -> void: _wait_key(a[0]))
		h.add_child(b)
		key_btns[a[0]] = b
	var hs := _row(v, "Mouse sensitivity")
	var s := HSlider.new()
	s.min_value = 0.3
	s.max_value = 3.0
	s.step = 0.05
	s.value = Settings.sens
	s.custom_minimum_size.x = 260
	s.value_changed.connect(func(x: float) -> void:
		Settings.sens = x
		_changed())
	hs.add_child(s)
	var rb := _button("Reset controls to defaults", v, func() -> void:
		var keep := [Settings.master, Settings.effects, Settings.mute, Settings.quality, Settings.fullscreen, Settings.auto_res]
		Settings.defaults()
		Settings.master = keep[0]; Settings.effects = keep[1]; Settings.mute = keep[2]
		Settings.quality = keep[3]; Settings.fullscreen = keep[4]; Settings.auto_res = keep[5]
		s.value = Settings.sens
		_changed())
	rb.custom_minimum_size.y = 40
	_refresh_keys()
	return sc

func _slider(parent: Node, label: String, value: float, cb: Callable) -> HSlider:
	var h := _row(parent, label)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.value = value
	s.custom_minimum_size.x = 300
	s.value_changed.connect(cb)
	h.add_child(s)
	return s

func _sound_tab(holder: Control) -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 18)
	holder.add_child(v)
	_slider(v, "Master volume", Settings.master, func(x: float) -> void:
		Settings.master = x
		_changed())
	_slider(v, "Effects volume", Settings.effects, func(x: float) -> void:
		Settings.effects = x
		_changed()
		if main and main.get("sfx_node"):
			main.sfx_node.play("cash", -6.0))
	var h := _row(v, "Mute all sound")
	var c := CheckBox.new()
	c.button_pressed = Settings.mute
	c.toggled.connect(func(on: bool) -> void:
		Settings.mute = on
		_changed())
	h.add_child(c)
	_note("Music comes later; these control the game's sound effects.", v, 15)
	return v

func _graphics_tab(holder: Control) -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 18)
	holder.add_child(v)
	var h := _row(v, "Quality")
	var ob := OptionButton.new()
	for q in Settings.QUALITY:
		ob.add_item(q)
	ob.selected = Settings.quality
	ob.custom_minimum_size.x = 220
	ob.item_selected.connect(func(i: int) -> void:
		Settings.quality = i
		_changed())
	h.add_child(ob)
	_note("Low: no shadows or grass, lower resolution (for slow PCs).  Medium: simpler shadows, less grass.  High: everything.", v, 15)
	var hf := _row(v, "Fullscreen")
	var cf := CheckBox.new()
	cf.button_pressed = Settings.fullscreen
	cf.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.set_fullscreen(on)          # needs the click's user gesture on the web, so only here and on Start
		_changed())
	hf.add_child(cf)
	_note("In fullscreen (Chrome and Edge), browser shortcuts like Ctrl+W and Ctrl+T are locked too; hold Esc to leave fullscreen.", v, 15)
	var ha := _row(v, "Automatic resolution")
	var ca := CheckBox.new()
	ca.button_pressed = Settings.auto_res
	ca.toggled.connect(func(on: bool) -> void:
		Settings.auto_res = on
		_changed())
	ha.add_child(ca)
	_note("Lowers the 3D resolution a little when frames come in slow; the menus and HUD stay sharp.", v, 15)
	return v

func _show_tab(name: String) -> void:
	for t in tabs:
		tabs[t].visible = t == name
		tab_btns[t].button_pressed = t == name

func _changed() -> void:
	Settings.save_file()
	Settings.apply_keys()
	Settings.apply_audio()
	if main:
		Settings.apply_graphics(main)
		if main.get("hud_node"):
			main.hud_node.refresh_help()
	_refresh_keys()

func _refresh_keys() -> void:
	for a in key_btns:
		key_btns[a].text = "Press a key..." if waiting == a else Settings.key_name(a)

func _wait_key(action: String) -> void:
	waiting = action
	_refresh_keys()

func _input(e: InputEvent) -> void:
	if current == "":
		return
	if waiting != "" and e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		var code: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if code != KEY_ESCAPE:
			var other := Settings.clash(waiting, code)
			if other != "":                      # swap: the other action takes this action's old key
				Settings.keys[other] = Settings.keys[waiting]
				show_toast("%s now uses %s" % [_label_of(other), Settings.key_name(other)])
			Settings.keys[waiting] = code
		waiting = ""
		_changed()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if current == "options":
			_close_options()
		elif current == "pause":
			main.resume()

func _label_of(action: String) -> String:
	for a in Settings.ACTIONS:
		if a[0] == action:
			return a[1]
	return action

func _open_options(from: String) -> void:
	back_to = from
	open("options")

func _close_options() -> void:
	waiting = ""
	open(back_to)

func open(name: String) -> void:
	current = name
	for s in screens:
		screens[s].visible = s == name
	root.visible = name != ""
	dim.color = Color(0.02, 0.03, 0.09, 0.35 if name == "title" else 0.55)
	_refresh_load()
	_refresh_keys()
	if name != "":
		var first := _first_button(screens[name])
		if first:
			first.grab_focus.call_deferred()

func _first_button(n: Node) -> Button:
	for c in n.find_children("*", "Button", true, false):
		if not (c as Button).disabled:
			return c
	return null

func _refresh_load() -> void:
	var has := SaveGame.exists()
	for b in load_btns:
		b.disabled = not has
	for l in load_infos:
		l.text = SaveGame.info() if has else "No saved game yet"

func show_toast(t: String) -> void:
	toast.text = t
	toast_t = 2.5

func _process(dt: float) -> void:
	if current == "title" and main:
		main.title_orbit(dt)
	toast_t -= dt
	toast.visible = toast_t > 0.0
	toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	var vs := get_viewport().get_visible_rect().size
	toast.size.x = vs.x
	toast.position = Vector2(0, vs.y - 120)
