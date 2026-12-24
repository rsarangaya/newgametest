extends CanvasLayer
# Title screen, pause menu and options (controls with key rebinding, sound, graphics). Runs while the game is paused.
# main.gd opens it: "title" at start, "pause" on Esc (or when the browser releases the mouse).
# Look: an isekai "status window": deep-blue glass panels with a glowing edge and gold corner trim, a slowly turning magic
# circle with drifting mana motes behind, Cinzel (OFL) for headings and buttons.

const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const CINZEL := preload("res://assets/fonts/Cinzel.ttf")
const Credits := preload("res://scripts/credits.gd")
const GLASS := Color(0.035, 0.06, 0.15, 0.86)
const EDGE := Color(0.5, 0.78, 1.0, 0.9)
const GOLD := Color(1.0, 0.84, 0.48)
const MANA := Color(0.5, 0.8, 1.0)

var main: Node
var root: Control
var fx: Control                   # background: vignette, magic circle, mana motes
var screens := {}
var current := ""
var back_to := "title"
var waiting := ""                 # the action waiting for a new key
var key_btns := {}
var ctl_grids: Array = []         # the Controls page: two label/key tables, filled each time the page opens
var font: FontVariation           # body text
var font_head: FontVariation      # Cinzel bold: titles
var font_btn: FontVariation       # Cinzel semibold: buttons and tabs
var load_btns: Array = []
var load_infos: Array = []
var export_btn: Button              # the title's Export Save (greyed without a save; the pause one saves first)
var native_dialogs := true          # desktop: the system's file dialogs (a test turns them off to drive Godot's own)
var file_dialog: FileDialog
var file_saving := false            # what the open file dialog is for
var export_data := ""
var pending_import := ""            # the validated file waiting for the Yes of the confirm question
var confirm_no: Button
var web_cb                          # the web file picker's callback (must stay referenced)
var tabs := {}
var tab_btns := {}
var toast: Label
var toast_t := 0.0
var theme_: Theme
var rebind_note: Label
var debug_check: CheckBox
var t := 0.0
var motes: Array = []
var glyphs: Array = []            # rune shapes for the circle's outer band

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.4
	font_head = FontVariation.new()
	font_head.base_font = CINZEL
	font_head.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 800}
	font_btn = FontVariation.new()
	font_btn.base_font = CINZEL
	font_btn.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 650}
	theme_ = _make_theme()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = theme_
	add_child(root)
	fx = Control.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx.draw.connect(_draw_fx)
	root.add_child(fx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 70:
		motes.append([Vector2(rng.randf(), rng.randf()), rng.randf_range(0.012, 0.04), rng.randf_range(1.2, 3.2), rng.randf() * TAU])
	for i in 40:                                         # each rune: 2-4 short strokes in a small box
		var strokes := []
		for s in rng.randi_range(2, 4):
			strokes.append([Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)), Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))])
		glyphs.append(strokes)
	_build_title()
	_build_pause()
	_build_options()
	_build_controls()
	_build_credits()
	_build_confirm()
	toast = Label.new()
	toast.add_theme_font_override("font", font_btn)
	toast.add_theme_font_size_override("font_size", 24)
	toast.add_theme_color_override("font_color", GOLD)
	toast.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.02))
	toast.add_theme_constant_override("outline_size", 7)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(toast)
	open("")

# ---------- look ----------

func _style(bg: Color, border: Color, bw: int, glow := 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	if glow > 0.0:
		sb.shadow_color = Color(MANA.r, MANA.g, MANA.b, glow)
		sb.shadow_size = 10
	return sb

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 19
	th.set_stylebox("normal", "Button", _style(Color(0.05, 0.09, 0.2, 0.78), Color(0.42, 0.62, 0.95, 0.45), 1))
	var hov := _style(Color(0.1, 0.2, 0.42, 0.92), GOLD, 1, 0.35)
	hov.border_width_left = 4
	th.set_stylebox("hover", "Button", hov)
	var pr := _style(Color(0.2, 0.34, 0.62, 1.0), GOLD, 1, 0.5)
	pr.border_width_left = 4
	th.set_stylebox("pressed", "Button", pr)
	th.set_stylebox("disabled", "Button", _style(Color(0.04, 0.06, 0.12, 0.55), Color(0.3, 0.35, 0.45, 0.3), 1))
	var foc := _style(Color(0, 0, 0, 0), Color(GOLD.r, GOLD.g, GOLD.b, 0.8), 1)
	th.set_stylebox("focus", "Button", foc)
	th.set_font("font", "Button", font_btn)
	th.set_font_size("font_size", "Button", 22)
	th.set_color("font_color", "Button", Color(0.88, 0.93, 1.0))
	th.set_color("font_hover_color", "Button", Color(1.0, 0.95, 0.8))
	th.set_color("font_pressed_color", "Button", Color(1.0, 1.0, 1.0))
	th.set_color("font_focus_color", "Button", Color(1.0, 0.95, 0.8))
	th.set_color("font_disabled_color", "Button", Color(0.45, 0.5, 0.6))
	th.set_color("font_color", "Label", Color(0.88, 0.93, 1.0))
	th.set_color("font_color", "CheckBox", Color(0.88, 0.93, 1.0))
	th.set_stylebox("normal", "OptionButton", _style(Color(0.05, 0.09, 0.2, 0.85), Color(0.42, 0.62, 0.95, 0.6), 1))
	th.set_stylebox("hover", "OptionButton", _style(Color(0.1, 0.2, 0.42, 0.92), GOLD, 1))
	th.set_font("font", "OptionButton", font_btn)
	# sliders: a thin mana line with a gold grabber
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.2, 0.3, 0.5, 0.8)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	th.set_stylebox("slider", "HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = MANA
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	th.set_stylebox("grabber_area", "HSlider", fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", fill)
	return th

func _panel(w: float) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS
	sb.border_color = EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(30)
	sb.shadow_color = Color(0.25, 0.55, 1.0, 0.32)
	sb.shadow_size = 26
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.x = w
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.draw.connect(func() -> void: _draw_trim(p))
	root.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	return v

# gold corner brackets, an inner hairline and diamonds top and bottom: the status-window frame
func _draw_trim(p: Control) -> void:
	var s := p.size
	var g := Color(GOLD.r, GOLD.g, GOLD.b, 0.95)
	var L := 26.0
	for c in [[Vector2(0, 0), Vector2(1, 1)], [Vector2(s.x, 0), Vector2(-1, 1)], [Vector2(0, s.y), Vector2(1, -1)], [Vector2(s.x, s.y), Vector2(-1, -1)]]:
		var o: Vector2 = c[0] + c[1] * -3.0
		var d: Vector2 = c[1]
		p.draw_line(o, o + Vector2(d.x * L, 0), g, 3.0)
		p.draw_line(o, o + Vector2(0, d.y * L), g, 3.0)
		p.draw_rect(Rect2(o + d * 6.0 - Vector2(2, 2), Vector2(4, 4)), g)
	p.draw_rect(Rect2(Vector2(7, 7), s - Vector2(14, 14)), Color(0.6, 0.85, 1.0, 0.16), false, 1.0)
	for y in [0.0, s.y]:
		var m := Vector2(s.x * 0.5, y)
		p.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -8), m + Vector2(8, 0), m + Vector2(0, 8), m + Vector2(-8, 0)]), g)
		p.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -4), m + Vector2(4, 0), m + Vector2(0, 4), m + Vector2(-4, 0)]), Color(0.05, 0.08, 0.18))

func _title_label(text: String, size: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_head)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))
	l.add_theme_color_override("font_outline_color", Color(0.22, 0.12, 0.03))
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_shadow_color", Color(1.0, 0.72, 0.3, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _note(text: String, parent: Node, size := 16) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.68, 0.78, 0.92))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

# a divider: a fading line with a gold diamond in the middle
func _divider(parent: Node) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = 16
	c.draw.connect(func() -> void:
		var w := c.size.x
		var y := c.size.y * 0.5
		for i in 2:
			var a := Vector2(w * 0.5 + (14.0 if i == 0 else -14.0), y)
			var b := Vector2(w if i == 0 else 0.0, y)
			c.draw_polyline_colors(PackedVector2Array([a, b]), PackedColorArray([Color(GOLD.r, GOLD.g, GOLD.b, 0.8), Color(GOLD.r, GOLD.g, GOLD.b, 0.0)]), 1.5)
		var m := Vector2(w * 0.5, y)
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -6), m + Vector2(6, 0), m + Vector2(0, 6), m + Vector2(-6, 0)]), GOLD))
	parent.add_child(c)

func _button(text: String, parent: Node, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 50
	var back := text in ["Back", "Resume", "Quit to Title"]
	b.pressed.connect(func() -> void:
		_ui_sound("ui_back" if back else "ui_confirm")
		cb.call())
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			_ui_sound("ui_hover"))
	# a gold diamond marks the hovered or focused choice, like a cursor in an RPG menu
	b.draw.connect(func() -> void:
		if b.disabled or not (b.is_hovered() or b.has_focus() or b.button_pressed):
			return
		var m := Vector2(16, b.size.y * 0.5)
		b.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -7), m + Vector2(7, 0), m + Vector2(0, 7), m + Vector2(-7, 0)]), GOLD))
	parent.add_child(b)
	return b

# menu sounds are ZzFX like the rest (sfx.gd: ui_hover, ui_confirm, ui_back)
func _ui_sound(n: String) -> void:
	if main and main.get("sfx_node"):
		main.sfx_node.play(n, -4.0)

# ---------- background: vignette, magic circle, mana motes ----------

func _draw_fx() -> void:
	var vs := fx.size
	var title := current == "title"
	fx.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.03, 0.09, 0.28 if title else 0.5))
	# vignette: dark bands that fade toward the middle
	var e := Color(0.01, 0.02, 0.07, 0.75)
	var n := Color(0.01, 0.02, 0.07, 0.0)
	var bw := vs.x * 0.22
	fx.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(bw, 0), Vector2(bw, vs.y), Vector2(0, vs.y)]), PackedColorArray([e, n, n, e]))
	fx.draw_polygon(PackedVector2Array([Vector2(vs.x - bw, 0), Vector2(vs.x, 0), Vector2(vs.x, vs.y), Vector2(vs.x - bw, vs.y)]), PackedColorArray([n, e, e, n]))
	var bh := vs.y * 0.25
	fx.draw_polygon(PackedVector2Array([Vector2(0, vs.y - bh), Vector2(vs.x, vs.y - bh), Vector2(vs.x, vs.y), Vector2(0, vs.y)]), PackedColorArray([n, n, e, e]))
	# the magic circle
	var c := vs * 0.5
	var R := minf(vs.x, vs.y) * (0.47 if title else 0.42)
	var pulse := (0.75 + 0.25 * sin(t * 1.3)) * (1.7 if title else 1.0)     # brighter over the sunlit title view
	var col := Color(MANA.r, MANA.g, MANA.b, 0.42 * pulse)
	var dimc := Color(MANA.r, MANA.g, MANA.b, 0.18 * pulse)
	var gold := Color(GOLD.r, GOLD.g, GOLD.b, 0.4 * pulse)
	fx.draw_arc(c, R * 1.04, 0, TAU, 160, Color(MANA.r, MANA.g, MANA.b, 0.08), 18.0)     # soft glow
	fx.draw_arc(c, R, 0, TAU, 160, col, 2.0)
	fx.draw_arc(c, R * 0.9, 0, TAU, 160, col, 1.0)
	# runes between the two outer rings, turning
	var rot := t * 0.06
	for i in glyphs.size():
		var a := rot + TAU * i / glyphs.size()
		var gc := c + Vector2(cos(a), sin(a)) * R * 0.95
		var basis := Transform2D(a + PI * 0.5, gc)
		for s in glyphs[i]:
			fx.draw_line(basis * (s[0] * R * 0.022), basis * (s[1] * R * 0.022), col, 1.4)
	# hexagram, turning the other way, with small circles at its points
	var r2 := R * 0.78
	for k in 2:
		var pts := PackedVector2Array()
		for j in 4:
			var a := -t * 0.04 + k * PI / 3.0 + TAU * j / 3.0 - PI * 0.5
			pts.append(c + Vector2(cos(a), sin(a)) * r2)
		fx.draw_polyline(pts, gold, 1.6)
	for j in 6:
		var a := -t * 0.04 + TAU * j / 6.0 - PI * 0.5
		fx.draw_arc(c + Vector2(cos(a), sin(a)) * r2, R * 0.05, 0, TAU, 32, col, 1.2)
	fx.draw_arc(c, r2, 0, TAU, 140, dimc, 1.0)
	fx.draw_arc(c, R * 0.42, 0, TAU, 120, dimc, 1.0)
	# inner square pair, slowly turning
	for k in 2:
		var pts := PackedVector2Array()
		for j in 5:
			var a := t * 0.09 + k * PI * 0.25 + TAU * j / 4.0
			pts.append(c + Vector2(cos(a), sin(a)) * R * 0.4)
		fx.draw_polyline(pts, dimc, 1.0)
	# mana motes drifting up
	for m in motes:
		var p: Vector2 = m[0]
		var pos := Vector2(p.x * vs.x + sin(t * 0.7 + m[3]) * 14.0, p.y * vs.y)
		var tw := 0.5 + 0.5 * sin(t * 2.3 + m[3] * 3.0)
		var mc := MANA if int(m[3] * 10.0) % 4 != 0 else GOLD
		fx.draw_circle(pos, m[2] * 2.6, Color(mc.r, mc.g, mc.b, 0.08 * tw))
		fx.draw_circle(pos, m[2], Color(mc.r, mc.g, mc.b, 0.7 * tw))

# ---------- screens ----------

func _build_title() -> void:
	var v := _panel(460)
	v.add_theme_constant_override("separation", 8)
	_title_label("ISEKAI", 76, v)
	var sub := _note("~ a tale of another world ~", v, 17)
	sub.add_theme_font_override("font", font_btn)
	sub.add_theme_color_override("font_color", Color(0.78, 0.86, 1.0))
	_divider(v)
	_button("Start Game", v, func() -> void: main.start_game(false))
	var lb := _button("Load Game", v, func() -> void: main.start_game(true))
	load_btns.append(lb)
	load_infos.append(_note("", v, 15))
	export_btn = _save_file_row(v, func() -> void: _export_save())
	_button("Options", v, func() -> void: _open_options("title"))
	_button("Credits", v, func() -> void: _open_page("credits", "title"))
	_button("Exit", v, func() -> void: main.exit_game())
	_divider(v)
	_note("working title", v, 13)
	screens["title"] = v.get_parent()

func _build_pause() -> void:
	var v := _panel(420)
	v.add_theme_constant_override("separation", 7)
	_title_label("PAUSED", 50, v)
	_divider(v)
	_button("Resume", v, func() -> void: main.resume())
	_button("Save Game", v, func() -> void:
		show_toast("Game saved" if SaveGame.save(main.player) else "Could not save")
		_refresh_load())
	var lb := _button("Load Game", v, func() -> void: main.start_game(true))
	load_btns.append(lb)
	load_infos.append(_note("", v, 15))
	_save_file_row(v, func() -> void:
		if SaveGame.save(main.player):              # export what is being played, not the last save
			_refresh_load()
			_export_save()
		else:
			show_toast("Could not save"))
	_button("Options", v, func() -> void: _open_options("pause"))
	_button("Controls", v, func() -> void: _open_page("controls", "pause"))
	_button("Credits", v, func() -> void: _open_page("credits", "pause"))
	_button("Quit to Title", v, func() -> void: main.quit_to_title())
	_button("Exit Game", v, func() -> void: main.exit_game())
	for c in v.find_children("*", "Button", true, false):
		(c as Button).custom_minimum_size.y = 44
	screens["pause"] = v.get_parent()

# Export Save and Import Save side by side (one row, so the menus still fit 720p); returns the Export button
func _save_file_row(v: VBoxContainer, export_cb: Callable) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var out: Button = null
	for spec in [["Export Save", export_cb], ["Import Save", func() -> void: _pick_import()]]:
		var b := _button(spec[0], row, spec[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		if out == null:
			out = b
	return out

func _build_confirm() -> void:
	var v := _panel(520)
	_title_label("IMPORT SAVE", 34, v)
	_divider(v)
	_note("Replace your current save with this one? Your current save is kept as a backup.", v, 19)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var yes := _button("Yes", row, func() -> void: _do_import())
	confirm_no = _button("No", row, func() -> void: _cancel_import())
	for b in [yes, confirm_no]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screens["confirm"] = v.get_parent()

# ---------- save export and import ----------

func _export_save() -> void:
	var text := SaveGame.export_text()
	if text == "":
		show_toast("Could not read the save")
		return
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), SaveGame.export_name(), "application/json")
		show_toast("Save exported")
		return
	export_data = text
	_file_dialog(true)

func _pick_import() -> void:
	if not OS.has_feature("web"):
		_file_dialog(false)
		return
	# a hidden file input, clicked from the button press (the browser wants the player's click for it)
	JavaScriptBridge.eval("""window.isekaiPick = function(cb) {
		var i = document.createElement('input');
		i.type = 'file'; i.accept = '.json,application/json'; i.style.display = 'none';
		i.onchange = function() {
			var f = i.files[0]; i.remove();
			if (!f) return;
			if (f.size > %d) { cb(false); return; }
			var r = new FileReader();
			r.onload = function() { cb(r.result); };
			r.onerror = function() { cb(null); };
			r.readAsText(f);
		};
		document.body.appendChild(i);
		i.click();
	};""" % SaveGame.MAX_BYTES, true)
	web_cb = JavaScriptBridge.create_callback(_on_web_file)
	JavaScriptBridge.get_interface("window").isekaiPick(web_cb)

func _on_web_file(args: Array) -> void:
	if args.size() > 0 and args[0] is String:
		import_file_text(args[0])
	elif args.size() > 0 and args[0] is bool:
		show_toast("The file is too large")
	else:
		show_toast("Could not read the file")

func _file_dialog(saving: bool) -> void:
	if file_dialog == null:
		file_dialog = FileDialog.new()
		file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		file_dialog.filters = PackedStringArray(["*.json ; JSON save"])
		file_dialog.file_selected.connect(_on_file_selected)
		add_child(file_dialog)
	file_saving = saving
	file_dialog.use_native_dialog = native_dialogs
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.title = "Export Save" if saving else "Import Save"
	file_dialog.current_file = SaveGame.export_name() if saving else ""
	file_dialog.popup_centered(Vector2i(800, 520))

func _on_file_selected(path: String) -> void:
	if file_saving:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			show_toast("Could not write the file")
			return
		f.store_string(export_data)
		var ok := f.get_error() == OK
		f.close()
		show_toast("Save exported" if ok else "Could not write the file")
		return
	var src := FileAccess.open(path, FileAccess.READ)
	if src == null:
		show_toast("Could not read the file")
	elif src.get_length() > SaveGame.MAX_BYTES:
		show_toast("The file is too large")
	else:
		import_file_text(src.get_buffer(src.get_length()).get_string_from_utf8())

# the chosen file's text: refused with a reason, or (after the question, when there is a save to replace) imported
func import_file_text(text: String) -> void:
	if current != "title" and current != "pause":              # the menu was left while the picker was open
		return
	var why := SaveGame.validate(text)
	if why != "":
		show_toast(why)
		return
	pending_import = text
	if not SaveGame.exists():
		_do_import()
		return
	back_to = current
	open("confirm")
	confirm_no.grab_focus.call_deferred()

func _do_import() -> void:
	var text := pending_import
	pending_import = ""
	var why := SaveGame.import_text(text)
	if why != "":
		show_toast(why)
		if current == "confirm":
			open(back_to)
		return
	main.start_game(true)                 # hides the menu, or reloads the scene with it (no open() first: its focus call would outlive the menu)

func _cancel_import() -> void:
	pending_import = ""
	open(back_to)

func _build_options() -> void:
	var v := _panel(780)
	_title_label("OPTIONS", 38, v)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 8)
	tb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tb)
	for name in ["Controls", "Sound", "Graphics"]:
		var b := _button(name, tb, func() -> void: _show_tab(name))
		b.custom_minimum_size.x = 180
		b.toggle_mode = true
		tab_btns[name] = b
	_divider(v)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(720, 370)
	v.add_child(holder)
	tabs["Controls"] = _controls_tab(holder)
	tabs["Sound"] = _sound_tab(holder)
	tabs["Graphics"] = _graphics_tab(holder)
	_debug_row(v)
	_button("Back", v, func() -> void: _close_options())
	screens["options"] = v.get_parent()
	_show_tab("Controls")

# the debug mode switch, under every tab: one line, so the window still fits at 1280x720
func _debug_row(parent: Node) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	parent.add_child(h)
	var c := CheckBox.new()
	c.text = "Debug mode"
	c.button_pressed = Settings.debug
	c.toggled.connect(func(on: bool) -> void:
		Settings.debug = on
		if not on and main and main.get("hud_node"):
			main.hud_node.debug_off()                      # god mode and the tier override go with it
		_changed())
	h.add_child(c)
	debug_check = c
	var n := Label.new()
	n.text = "Cheats and a status overlay for testing. Off for normal play."
	n.add_theme_font_size_override("font_size", 15)
	n.add_theme_color_override("font_color", Color(0.62, 0.72, 0.9))
	h.add_child(n)

# the Controls page (Esc menu): what each key does, read from the current bindings (Options > Controls rebinds them)
func _build_controls() -> void:
	var v := _panel(800)
	_title_label("CONTROLS", 38, v)
	_divider(v)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 40)
	v.add_child(cols)
	for i in 2:
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 22)
		g.add_theme_constant_override("v_separation", 7)
		g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cols.add_child(g)
		ctl_grids.append(g)
	_note("Change keys in Options > Controls.", v, 15)
	_button("Back", v, func() -> void: open(back_to))
	screens["controls"] = v.get_parent()

func _controls_rows() -> Array:
	var k := func(a: String) -> String: return Settings.key_name(a)
	var move: String = "%s %s %s %s" % [k.call("fwd"), k.call("left"), k.call("back"), k.call("right")]
	var left := [["Movement", ""], ["Move", move], ["Look", "Mouse"], ["Jump / climb", k.call("jump")], ["Sprint", k.call("sprint")],
		["Slide / crouch", k.call("crouch")], ["Dodge roll", k.call("dodge")], ["Camera view", k.call("view")]]
	var right := [["Fighting and use", ""], ["Attack / shoot (archer)", "Left click / %s" % k.call("attack")], ["Bow strike (archer)", k.call("bow_strike")], ["Block", "Right click / %s" % k.call("block")],
		["Lock on", k.call("lockon")], ["Skills", "%s - %s" % [k.call("art1"), k.call("art9")]], ["Talk / use", k.call("interact")],
		["Status window", k.call("status")], ["Map", k.call("map")], ["Bag and Item Box", k.call("bag")], ["Quick-use item", k.call("quick")], ["Quest log", k.call("quests")], ["Relationships", k.call("friends")], ["Respawn", k.call("respawn")], ["Menu", "Esc"]]
	return [left, right]

func _fill_controls() -> void:
	var rows := _controls_rows()
	for i in 2:
		var g: GridContainer = ctl_grids[i]
		for c in g.get_children():
			c.queue_free()
			g.remove_child(c)
		for r in rows[i]:
			var head: bool = r[1] == ""
			var l := Label.new()
			l.text = r[0]
			l.custom_minimum_size.x = 150
			l.add_theme_font_override("font", font_btn if head else font)
			l.add_theme_color_override("font_color", GOLD if head else Color(0.78, 0.86, 1.0))
			g.add_child(l)
			var kl := Label.new()
			kl.text = r[1]
			kl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85))
			g.add_child(kl)

# the Credits page: every asset source, with the licence terms that ask for a mention (game-icons.net, CC BY 3.0)
func _build_credits() -> void:
	var v := _panel(820)
	_title_label("CREDITS", 38, v)
	_divider(v)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(760, 400)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size.x = 730
	sc.add_child(box)
	for sec in Credits.SECTIONS:
		var h := Label.new()
		h.text = sec[0]
		h.add_theme_font_override("font", font_btn)
		h.add_theme_font_size_override("font_size", 22)
		h.add_theme_color_override("font_color", GOLD)
		box.add_child(h)
		for line in sec[1]:
			var l := Label.new()
			l.text = line
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 730
			l.add_theme_font_size_override("font_size", 16)
			l.add_theme_color_override("font_color", Color(0.82, 0.9, 1.0))
			box.add_child(l)
		var sp := Control.new()
		sp.custom_minimum_size.y = 8
		box.add_child(sp)
	_button("Back", v, func() -> void: open(back_to))
	screens["credits"] = v.get_parent()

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
		b.pressed.connect(func() -> void:
			_ui_sound("ui_confirm")
			_wait_key(a[0]))
		h.add_child(b)
		key_btns[a[0]] = b
	var hs := _row(v, "Mouse sensitivity")
	var s := HSlider.new()
	s.min_value = 0.3
	s.max_value = 3.0
	s.step = 0.05
	s.value = Settings.sens
	s.custom_minimum_size.x = 260
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x: float) -> void:
		Settings.sens = x
		_changed())
	hs.add_child(s)
	var rb := _button("Reset controls to defaults", v, func() -> void:
		var keep := [Settings.master, Settings.effects, Settings.mute, Settings.quality, Settings.fullscreen, Settings.auto_res, Settings.show_headgear, Settings.debug]
		Settings.defaults()
		Settings.master = keep[0]; Settings.effects = keep[1]; Settings.mute = keep[2]
		Settings.quality = keep[3]; Settings.fullscreen = keep[4]; Settings.auto_res = keep[5]; Settings.show_headgear = keep[6]; Settings.debug = keep[7]
		s.value = Settings.sens
		_changed())
	rb.custom_minimum_size.y = 42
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
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	_note("Music comes later; these control the game's sound effects (all made with ZzFX).", v, 15)
	return v

func _graphics_tab(holder: Control) -> Control:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 9)
	holder.add_child(v)
	var h := _row(v, "Quality")
	var ob := OptionButton.new()
	for q in Settings.QUALITY:
		ob.add_item(q)
	ob.selected = Settings.quality
	ob.custom_minimum_size.x = 220
	ob.item_selected.connect(func(i: int) -> void:
		Settings.quality = i
		Settings.quality_chosen = true
		_changed())
	h.add_child(ob)
	_note("Low: no grass, fewer far trees (slow PCs).  Medium: less grass.  High: everything.", v, 15)
	var hf := _row(v, "Fullscreen")
	var cf := CheckBox.new()
	cf.button_pressed = Settings.fullscreen
	cf.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.set_fullscreen(on)          # needs the click's user gesture on the web, so only here and on Start
		_changed())
	hf.add_child(cf)
	_note("Fullscreen also locks Ctrl+W and Ctrl+T (Chrome, Edge). Hold Esc to leave it.", v, 15)
	var ha := _row(v, "Automatic resolution")
	var ca := CheckBox.new()
	ca.button_pressed = Settings.auto_res
	ca.toggled.connect(func(on: bool) -> void:
		Settings.auto_res = on
		_changed())
	ha.add_child(ca)
	_note("Lowers the 3D resolution a little when frames come in slow.", v, 15)
	var hh := _row(v, "Show headgear")
	var ch := CheckBox.new()
	ch.button_pressed = Settings.show_headgear
	ch.toggled.connect(func(on: bool) -> void:
		Settings.show_headgear = on
		_changed())
	hh.add_child(ch)
	_note("Hoods, caps and helmets show on your character. Off: your hair shows (the gear still counts).", v, 15)
	var hg := _row(v, "Prefer high-performance graphics card")
	var cg := CheckBox.new()
	cg.button_pressed = Settings.high_gpu
	cg.toggled.connect(func(on: bool) -> void:
		Settings.high_gpu = on
		Settings.apply_gpu_preference()
		show_toast("Applies the next time the game starts")
		_changed())
	hg.add_child(cg)
	var gpu := Settings.gpu_name()
	var tip := "Drawing with: %s." % gpu
	if OS.has_feature("web") and Settings.gpu_is_integrated(gpu):
		tip += "  Browsers use the card Windows gives them: for the fast one, set your browser to High performance in Windows Settings > System > Display > Graphics."
	_note(tip, v, 15)
	return v

func _show_tab(name: String) -> void:
	for tn in tabs:
		tabs[tn].visible = tn == name
		tab_btns[tn].button_pressed = tn == name

func _changed() -> void:
	Settings.save_file()
	Settings.apply_keys()
	Settings.apply_audio()
	if main:
		Settings.apply_graphics(main)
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
		if current == "confirm":                              # the question first: Esc answers No
			_ui_sound("ui_back")
			_cancel_import()
		elif current == "options":
			_ui_sound("ui_back")
			_close_options()
		elif current == "controls" or current == "credits":
			_ui_sound("ui_back")
			open(back_to)
		elif current == "pause":
			_ui_sound("ui_back")
			main.resume()

func _label_of(action: String) -> String:
	for a in Settings.ACTIONS:
		if a[0] == action:
			return a[1]
	return action

func _open_page(name: String, from: String) -> void:
	back_to = from
	open(name)

func _open_options(from: String) -> void:
	back_to = from
	open("options")

func _close_options() -> void:
	waiting = ""
	open(back_to)

func open(name: String) -> void:
	current = name
	if name == "controls":
		_fill_controls()
	for s in screens:
		screens[s].visible = s == name
	root.visible = name != ""
	_refresh_load()
	_refresh_keys()
	if name != "":
		var scr: Control = screens[name]
		scr.modulate.a = 0.0                     # fade the window in
		var tw := scr.create_tween()
		tw.tween_property(scr, "modulate:a", 1.0, 0.22)
		var first := _first_button(scr)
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
	export_btn.disabled = not has
	for l in load_infos:
		l.text = SaveGame.info() if has else "No saved game yet"

func show_toast(text: String) -> void:
	toast.text = text
	toast_t = 2.5

func _process(dt: float) -> void:
	if main and (current == "title" or (current == "confirm" and back_to == "title")):
		main.title_orbit(dt)
	if root.visible:
		t += dt
		for m in motes:                          # drift up, wrap round
			m[0].y -= m[1] * dt
			if m[0].y < -0.02:
				m[0].y = 1.02
		fx.queue_redraw()
	toast_t -= dt
	toast.visible = toast_t > 0.0
	toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	if toast.visible:
		_place_toast()

# along the bottom; on the title and pause menus, whose panels reach that low, in the column left of the panel
func _place_toast() -> void:
	var vs := get_viewport().get_visible_rect().size
	var beside := current == "title" or current == "pause"
	var w: float = (screens[current] as Control).position.x - 40.0 if beside else vs.x
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if beside else TextServer.AUTOWRAP_OFF
	toast.size = Vector2(w, 0)
	toast.position = Vector2(20.0 if beside else 0.0, vs.y - (170.0 if beside else 120.0))
