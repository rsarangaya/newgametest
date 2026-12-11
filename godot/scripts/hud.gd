extends CanvasLayer
# GTA-style HUD: a minimap bottom left that turns with the camera (player arrow, north marker, blips that stick to the edge), the
# health, armour and special bars under it (the yellow bar is your slide boost recharging), cash top right with the last bonus under
# it, a black help box top left, subtitles for moves along the bottom, a big red WASTED, and a click-to-play box while the mouse is free.

const P := preload("res://scripts/player.gd")

var player
var playing := false
var rig
var level
var font: FontVariation
var font_money: FontVariation
var root: Control
var map: Control
var bars: Control
var money_lbl: Label
var add_lbl: Label
var help_box: PanelContainer
var help: Label
var sub_lbl: Label
var wasted_lbl: Label
var card: PanelContainer
var help_t := 14.0
var wasted_t := 0.0
var last_event_t := 0.0
var map_t := 0.0
var status_box: PanelContainer
var status_title: Label
var status_lines: Label
var stat_rows := {}
var lock_ui: Control
var aim_shown := false                    # the aiming reticle is on screen this frame
var shot := false                          # ?shot=1: no click-to-play box or help, for screenshots
var prompt := ""                         # "E  Talk to the receptionist": what the player can do here (shown)
var prompt_next := ""                    # offered this frame by guild.gd / interior.gd (the first offer wins)
var prompt_lbl: Label
var chain_lbl: Label                      # "7 HITS": blows landed in a row
var hurt_vig: TextureRect               # red at the screen edges when hit (and a slow pulse at low health)
var artbar: Control                       # the arts hotbar (1, 2, 3), bottom centre
var chain_last := 0
var modal = null                          # a window that has the mouse (guild.gd), besides the status window
var feed: VBoxContainer                   # system messages: blue isekai text boxes, top centre
var feed_items: Array = []                # [panel, seconds left]

const MAP_W := 300.0
const MAP_H := 180.0
const C_SEA := Color("3a6488")
const C_BEACH := Color("b9a877")
const C_LAND := Color("5b7650")
const C_HILL := Color("6d8a5e")
const C_ROAD := Color("9c9c9c")
const C_BUILD := Color("d9d9d9")
const C_EDGE := Color(0.1, 0.1, 0.1, 0.9)

func _ready() -> void:
	layer = 2
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.5
	font_money = FontVariation.new()
	font_money.base_font = ThemeDB.fallback_font
	font_money.variation_embolden = 1.2
	font_money.spacing_glyph = 1
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	map = Control.new()
	map.clip_contents = true
	map.size = Vector2(MAP_W, MAP_H)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.draw.connect(_draw_map)
	root.add_child(map)
	bars = Control.new()
	bars.size = Vector2(MAP_W, 10)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.draw.connect(_draw_bars)
	root.add_child(bars)
	lock_ui = Control.new()
	lock_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_ui.draw.connect(_draw_lock)
	root.add_child(lock_ui)
	money_lbl = _label(font_money, 40, Color(1.0, 0.84, 0.36), 10)      # gold
	add_lbl = _label(font_money, 28, Color(1.0, 0.93, 0.6), 8)
	sub_lbl = _label(font, 26, Color.WHITE, 7)
	wasted_lbl = _label(font_money, 96, Color("c8282d"), 14)
	wasted_lbl.text = "Ya dead idiot"
	prompt_lbl = _label(font, 22, Color(1.0, 0.92, 0.7), 7)
	chain_lbl = _label(font_money, 40, Color(1.0, 0.82, 0.35), 9)
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.0, 0.0, 0.0))
	g.set_color(1, Color(0.85, 0.0, 0.05, 0.85))
	g.set_offset(0, 0.55)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.08, 1.08)
	gt.width = 256
	gt.height = 256
	hurt_vig = TextureRect.new()
	hurt_vig.texture = gt
	hurt_vig.stretch_mode = TextureRect.STRETCH_SCALE
	hurt_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt_vig.modulate.a = 0.0
	root.add_child(hurt_vig)
	root.move_child(hurt_vig, 0)
	artbar = Control.new()
	artbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artbar.size = Vector2(3 * 168 - 8, 50)
	artbar.draw.connect(_draw_artbar)
	root.add_child(artbar)
	feed = VBoxContainer.new()
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.add_theme_constant_override("separation", 6)
	var top := CanvasLayer.new()                       # above windows like the guild desk (layer 12)
	top.layer = 14
	add_child(top)
	top.add_child(feed)
	help_box = _box(Color(0, 0, 0, 0.72))
	help = _label(font, 17, Color.WHITE, 0, help_box)
	refresh_help()
	card = _box(Color(0, 0, 0, 0.78))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var t1 := _label(font_money, 44, Color.WHITE, 10, v)
	t1.text = "Click to play"
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var t2 := _label(font, 18, Color("d0d0d0"), 4, v)
	t2.text = "Click to take the mouse. Esc opens the menu."
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# the controls box, from the current key bindings (Options > Controls can change them)
func refresh_help() -> void:
	if help == null:
		return
	var S = load("res://scripts/settings.gd")
	var k := func(a: String) -> String: return S.key_name(a).to_upper()
	help.text = "Move  %s%s%s%s    Look  MOUSE (or drag)    Jump  %s    Sprint  %s\n" % [k.call("fwd"), k.call("left"), k.call("back"), k.call("right"), k.call("jump"), k.call("sprint")] \
		+ "Attack  LEFT CLICK / %s    Block  RIGHT CLICK / %s    Dodge  %s    Lock on  %s\n" % [k.call("attack"), k.call("block"), k.call("dodge"), k.call("lockon")] \
		+ "Slide / crouch  %s    Climb: hold %s into a wall    Status  %s\n" % [k.call("crouch"), k.call("jump"), k.call("status")] \
		+ "Talk / use  %s    Arts  %s %s %s    " % [k.call("interact"), k.call("art1"), k.call("art2"), k.call("art3")] \
		+ "Camera  %s    Respawn  %s    This box  %s    Menu  ESC" % [k.call("view"), k.call("respawn"), k.call("help")]

func _box(c: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	return p

func _label(f: Font, size: int, c: Color, ow: int, parent: Node = null) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", ow)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else root).add_child(l)
	return l

func _process(dt: float) -> void:
	if status_box == null:
		_build_status()
	prompt = prompt_next
	prompt_next = ""
	lock_ui.queue_redraw()
	if Input.is_action_just_pressed("status") and not (modal and modal.is_open()):
		status_box.visible = not status_box.visible
		if status_box.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif playing and not Engine.has_meta("no_capture"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if status_box.visible:
		_update_status()
	var vs := root.get_viewport_rect().size
	map.position = Vector2(28, vs.y - 34 - MAP_H)
	bars.position = Vector2(28, vs.y - 28)
	map_t -= dt
	if map_t <= 0.0:                            # the minimap redraws 30 times a second, not every frame
		map_t = 1.0 / 30.0
		map.queue_redraw()
		bars.queue_redraw()
	# cash, top right
	money_lbl.text = "%d G" % int(player.money)                 # gold
	money_lbl.position = Vector2(vs.x - 32 - money_lbl.get_minimum_size().x, 22)
	var ct: float = player.cash_t
	add_lbl.visible = ct > 0.0
	if ct > 0.0:
		add_lbl.text = "+%d G" % int(player.cash_add)
		add_lbl.modulate.a = clampf(ct / 0.5, 0.0, 1.0)
		add_lbl.position = Vector2(vs.x - 32 - add_lbl.get_minimum_size().x, 70)
	# help box, top left: shown at the start and on H
	if Input.is_action_just_pressed("help"):
		help_t = 0.0 if help_t > 0.0 else 9999.0
	help_t -= dt
	help_box.visible = help_t > 0.0
	help_box.modulate.a = clampf(help_t, 0.0, 1.0)
	help_box.position = Vector2(28, 24)
	# subtitles for moves, and WASTED
	var ev: String = player.event_name
	var et: float = player.event_t
	if ev == "WASTED" and et > last_event_t:
		wasted_t = 2.5
	last_event_t = et
	wasted_t -= dt
	wasted_lbl.visible = wasted_t > 0.0
	if wasted_t > 0.0:
		var ws := wasted_lbl.get_minimum_size()
		wasted_lbl.position = Vector2(vs.x * 0.5 - ws.x * 0.5, vs.y * 0.42 - ws.y * 0.5)
		wasted_lbl.modulate.a = clampf(wasted_t, 0.0, 1.0)
	sub_lbl.visible = et > 0.0 and ev != "" and ev != "WASTED"
	if sub_lbl.visible:
		var bonus: int = P.BONUS.get(ev, 0)
		sub_lbl.text = ev.capitalize() + ("   +%d G" % bonus if bonus > 0 else "")
		sub_lbl.modulate.a = clampf(et / 0.3, 0.0, 1.0)
		var ss := sub_lbl.get_minimum_size()
		sub_lbl.position = Vector2(vs.x * 0.5 - ss.x * 0.5, vs.y - 92)
	# what you can do here ("E  Talk to the receptionist"), above the subtitles
	prompt_lbl.visible = prompt != "" and not status_box.visible
	if prompt_lbl.visible:
		prompt_lbl.text = prompt
		var ps := prompt_lbl.get_minimum_size()
		prompt_lbl.position = Vector2(vs.x * 0.5 - ps.x * 0.5, vs.y - 140)
	_feed(dt, vs)
	artbar.visible = player.stats.cls != "wanderer" and player.stats.cls != "" and not ui_open()
	if artbar.visible:
		artbar.position = Vector2(vs.x * 0.5 - artbar.size.x * 0.5, vs.y - 64)
		artbar.queue_redraw()
	var low: float = clampf(1.0 - player.stats.hp / maxf(player.stats.max_hp() * 0.25, 1.0), 0.0, 1.0) if player.stats.hp > 0.0 else 0.0
	hurt_vig.modulate.a = maxf(float(player.hurt_flash) * 0.9, low * (0.25 + 0.15 * sin(Time.get_ticks_msec() * 0.006)))
	# the hit counter, right of centre; it pops on every hit
	var cn: int = player.chain_n
	chain_lbl.visible = cn >= 2 and not ui_open()
	if chain_lbl.visible:
		chain_lbl.text = "%d HITS" % cn
		if cn != chain_last:
			chain_lbl.scale = Vector2.ONE * 1.35
		chain_lbl.scale = chain_lbl.scale.lerp(Vector2.ONE, 1.0 - exp(-dt * 14.0))
		chain_lbl.modulate.a = clampf(float(player.chain_t) / 0.4, 0.0, 1.0)
		chain_lbl.pivot_offset = chain_lbl.size * 0.5
		chain_lbl.position = Vector2(vs.x * 0.72, vs.y * 0.36)
	chain_last = cn
	# click to play
	card.visible = not playing and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not shot and not ui_open()
	if shot:
		help_t = 0.0
	if card.visible:
		var cs := card.get_combined_minimum_size()
		card.position = Vector2(vs.x * 0.5 - cs.x * 0.5, vs.y * 0.42 - cs.y * 0.5)

func offer(text: String) -> void:
	if prompt_next == "":
		prompt_next = text

# the arts hotbar: key, name, cost, a cooldown that drains from the top; arts not built yet are greyed ("soon")
func _draw_artbar() -> void:
	var bar: Array = player.arts_bar()
	var S = load("res://scripts/settings.gd")
	var w := 160.0 if bar.size() <= 3 else (128.0 if bar.size() <= 6 else 108.0)    # narrower as a promoted class's bar grows
	artbar.size = Vector2(bar.size() * (w + 8.0) - 8.0 + (bar.size() / 3 - 1) * 10.0, 50)
	for i in bar.size():
		var id: String = bar[i][0]
		var a: Dictionary = bar[i][1]
		var r := Rect2(i * (w + 8.0) + (i / 3) * 10.0, 0, w, 50)                # a small gap between each class's three
		var todo: bool = a.get("todo", false) or id == ""
		var cd: float = float(player.art_cd.get(id, 0.0))
		var afford: bool = not todo and player.stats.sp >= float(a.get("sp", 0)) and player.stats.mp >= float(a.get("mp", 0))
		artbar.draw_rect(r, Color(0.04, 0.08, 0.2, 0.82))
		if cd > 0.0 and not todo:
			var f: float = clampf(cd / float(a.cd), 0.0, 1.0)
			artbar.draw_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * f)), Color(0.0, 0.0, 0.0, 0.55))
		var edge := Color(1.0, 0.84, 0.48) if (not todo and cd <= 0.0 and afford) else Color(0.4, 0.5, 0.7, 0.7)
		artbar.draw_rect(r, edge, false, 2.0)
		var txt := Color(1, 1, 1) if not todo else Color(0.55, 0.6, 0.7)
		artbar.draw_string(font, r.position + Vector2(8, 19), S.key_name("art%d" % (i + 1)).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.84, 0.48))
		artbar.draw_string(font, r.position + Vector2(26, 19), str(a.get("name", "-")), HORIZONTAL_ALIGNMENT_LEFT, w - 30.0, 15 if w > 120.0 else 13, txt)
		var sub := "soon" if todo else ("%.0f s" % ceilf(cd) if cd > 0.0 else ("%d SP" % a.sp if int(a.sp) > 0 else "%d MP" % a.mp))
		artbar.draw_string(font, r.position + Vector2(26, 40), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.85, 1.0) if afford or todo else Color(1.0, 0.5, 0.45))

func ui_open() -> bool:
	return (status_box != null and status_box.visible) or (modal != null and modal.is_open())

# system messages ("Class acquired: Warrior"): blue isekai text boxes stacked on the right under the cash, each for ~4.5 s
func _feed(dt: float, vs: Vector2) -> void:
	while player.sys_queue.size() > 0:
		var text: String = player.sys_queue.pop_front()
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.1, 0.26, 0.86)
		sb.border_color = Color(0.55, 0.82, 1.0, 0.95)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		sb.set_content_margin_all(10)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.shadow_color = Color(0.5, 0.8, 1.0, 0.35)
		sb.shadow_size = 8
		p.add_theme_stylebox_override("panel", sb)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _label(font, 20, Color(0.85, 0.95, 1.0), 4, p)
		l.text = "[ " + text + " ]"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		feed.add_child(p)
		feed_items.append([p, 4.5 + feed_items.size() * 0.6])
	for i in range(feed_items.size() - 1, -1, -1):
		var it: Array = feed_items[i]
		it[1] -= dt
		(it[0] as Control).modulate.a = clampf(it[1] / 0.5, 0.0, 1.0)
		if it[1] <= 0.0:
			(it[0] as Control).queue_free()
			feed_items.remove_at(i)
	feed.reset_size()
	feed.position = Vector2(vs.x - feed.size.x - 28, 118)          # right side, under the cash

# ── minimap ────────────────────────────────────────────────────────────────

func _draw_map() -> void:
	var p: Vector3 = player.vis_pos()
	var yaw: float = player.yaw
	var hs: float = player.hspeed()
	var s := lerpf(1.5, 0.75, clampf(hs / 22.0, 0.0, 1.0))           # zooms out with speed, like the radar in a car
	var centre := Vector2(MAP_W * 0.5, MAP_H * 0.64)
	var me := Vector2(p.x, p.z)
	map.draw_rect(Rect2(Vector2.ZERO, map.size), C_SEA)
	map.draw_set_transform(centre, yaw, Vector2(s, s))
	map.draw_circle(-me, 238.0, C_BEACH)
	map.draw_circle(-me, 232.0, C_LAND)
	if level:
		for kind in ["hill", "road", "building"]:
			var col: Color = {"hill": C_HILL, "road": C_ROAD, "building": C_BUILD}[kind]
			for c in level.map_circles:
				if c[2] == kind:
					map.draw_circle(c[0] - me, c[1], col)
			for poly in level.map_polys:
				if poly[1] == kind:
					var pts: PackedVector2Array = poly[0]
					var q := PackedVector2Array()
					for v in pts:
						q.append(v - me)
					map.draw_colored_polygon(q, col)
					if kind == "building":
						q.append(q[0])
						map.draw_polyline(q, Color(0.55, 0.55, 0.55), 1.0 / s)
	map.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# monsters: small red dots, only while on the map (bosses bigger)
	for m in get_tree().get_nodes_in_group("monsters"):
		if not m.alive():
			continue
		var mp: Vector3 = m.global_position
		var mr: Vector2 = (Vector2(mp.x, mp.z) - me).rotated(yaw) * s
		var ma := centre + mr
		if ma.x > 4 and ma.y > 4 and ma.x < MAP_W - 4 and ma.y < MAP_H - 4:
			var big: bool = m.spec.get("big", false)
			map.draw_circle(ma, 4.5 if big else 3.0, Color(0, 0, 0, 0.8))
			map.draw_circle(ma, 3.3 if big else 2.0, Color(0.95, 0.2, 0.2))
	# blips: on the map, or pinned to its edge in their direction
	if level:
		for b in level.blips:
			var rel: Vector2 = (b[0] - me).rotated(yaw) * s
			var at := _edge(centre, rel, 9.0)
			map.draw_circle(at, 6.0, Color(0, 0, 0, 0.85))
			map.draw_circle(at, 4.5, b[1])
	# north
	var n := _edge(centre, Vector2(0, -1).rotated(yaw) * 2000.0, 12.0)
	map.draw_circle(n, 10.0, Color(0, 0, 0, 0.8))
	map.draw_string(font, n + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	# the player: an arrow pointing where the character faces
	var face: float = rig.face if rig else yaw
	var a := yaw - face
	var tri := PackedVector2Array([Vector2(0, -10), Vector2(7, 7), Vector2(0, 3), Vector2(-7, 7)])
	var out := PackedVector2Array()
	for v in tri:
		out.append(centre + v.rotated(a))
	var edge := out.duplicate()
	edge.append(out[0])
	map.draw_colored_polygon(out, Color.WHITE)
	map.draw_polyline(edge, Color(0, 0, 0), 1.5)
	map.draw_rect(Rect2(Vector2.ZERO, map.size), C_EDGE, false, 2.0)

func _edge(centre: Vector2, rel: Vector2, inset: float) -> Vector2:
	var p := centre + rel
	var lo := Vector2(inset, inset)
	var hi := map.size - Vector2(inset, inset)
	if p.x >= lo.x and p.x <= hi.x and p.y >= lo.y and p.y <= hi.y:
		return p
	var k := 1.0
	if rel.x > 0.0: k = minf(k, (hi.x - centre.x) / rel.x)
	if rel.x < 0.0: k = minf(k, (lo.x - centre.x) / rel.x)
	if rel.y > 0.0: k = minf(k, (hi.y - centre.y) / rel.y)
	if rel.y < 0.0: k = minf(k, (lo.y - centre.y) / rel.y)
	return centre + rel * k

func _draw_bars() -> void:
	var st = player.stats
	var w := MAP_W
	var h := 8.0
	var gap := 3.0
	var hw := w * 0.5 - gap
	var qw := w * 0.25 - gap
	var hpf := clampf(st.hp / st.max_hp(), 0.0, 1.0)
	bars.draw_rect(Rect2(0, 0, hw, h), Color(0.12, 0.25, 0.12, 0.85))
	bars.draw_rect(Rect2(0, 0, hw * hpf, h), Color("57b04a") if hpf > 0.3 else Color("c8282d"))
	bars.draw_rect(Rect2(hw + gap, 0, qw, h), Color(0.08, 0.14, 0.3, 0.85))
	bars.draw_rect(Rect2(hw + gap, 0, qw * clampf(st.mp / st.max_mp(), 0.0, 1.0), h), Color("3d7fe0"))
	bars.draw_rect(Rect2(hw + qw + gap * 2.0, 0, qw, h), Color(0.3, 0.25, 0.05, 0.85))
	bars.draw_rect(Rect2(hw + qw + gap * 2.0, 0, qw * clampf(st.sp / st.max_sp(), 0.0, 1.0), h), Color("f0c419"))
	# level and XP, just above the minimap
	bars.draw_rect(Rect2(0, -MAP_H - 10.0, w, 4.0), Color(0.05, 0.05, 0.1, 0.8))
	bars.draw_rect(Rect2(0, -MAP_H - 10.0, w * clampf(float(st.xp) / float(st.xp_next()), 0.0, 1.0), 4.0), Color("8fd8ff"))
	bars.draw_string(font, Vector2(2, -MAP_H - 16.0), "Lv %d" % st.level + ("   +%d points (Tab)" % st.points if st.points > 0 else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)

# A soft aiming reticle for classes with bolts, arrows or ground spells: at the screen centre (at the cursor when the mouse is free),
# shown in combat or while an art key is held. Warm gold when the aim assist has a monster.
func _draw_aim() -> void:
	aim_shown = false
	if not playing or ui_open() or player.dead_t >= 0.0:
		return
	var has := false
	for e in player.arts_bar():
		if e[0] in P.AIMED_ARTS:
			has = true
			break
	if not has:
		return
	var held := false
	for i in range(1, 10):
		if Input.is_action_pressed("art%d" % i):
			held = true
	if player.combat_t <= 0.0 and not held:
		return
	player._aim_point()
	var c: Vector2 = player.aim_screen()
	var on: bool = player.aim_mon != null
	var col := Color(1.0, 0.82, 0.38, 1.0) if on else Color(0.92, 0.97, 1.0, 0.92)
	var r := 16.0 if on else 19.5                                                    # 1.5x the first size
	var k := Time.get_ticks_msec() * 0.001
	var dark := Color(0.05, 0.04, 0.1, 0.6)
	aim_shown = true
	lock_ui.draw_arc(c, r + 3.0, 0, TAU, 32, Color(0.0, 0.0, 0.0, 0.2), 4.5)           # a faint shadow so it reads on bright sky
	for pass_i in 2:                                                                 # a thin dark outline first, then the bright arcs on it
		for q in 4:                                                                  # four short arcs round a gap, turning slowly
			var a0 := q * PI * 0.5 + k * (0.6 if on else 0.25) + 0.3
			lock_ui.draw_arc(c, r, a0, a0 + PI * 0.38, 10, dark if pass_i == 0 else col, 5.0 if pass_i == 0 else 2.6)
	lock_ui.draw_circle(c, 4.2, dark)
	lock_ui.draw_circle(c, 2.6, col)

# the lock-on mark over the target
func _draw_lock() -> void:
	_draw_aim()
	var t = player.lock_target
	if t == null or not is_instance_valid(t):
		return
	var cam := root.get_viewport().get_camera_3d()
	var p: Vector3 = t.global_position + Vector3.UP * float(t.spec.h) * 0.6
	if cam == null or cam.is_position_behind(p):
		return
	var c := cam.unproject_position(p)
	var r := 16.0 + sin(Time.get_ticks_msec() * 0.008) * 2.0
	lock_ui.draw_arc(c, r, 0, TAU, 24, Color(1.0, 0.85, 0.3, 0.95), 2.5)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		lock_ui.draw_line(c + Vector2(cos(a), sin(a)) * (r + 3.0), c + Vector2(cos(a), sin(a)) * (r + 10.0), Color(1.0, 0.85, 0.3, 0.95), 2.5)

# the status window (Tab): an isekai-style stat sheet; spend points with the + buttons
func _build_status() -> void:
	status_box = _box(Color(0.06, 0.1, 0.2, 0.88))
	var sb := status_box.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = Color("7fc8ff")
	sb.set_border_width_all(2)
	var v := VBoxContainer.new()
	status_box.add_child(v)
	status_title = _label(font_money, 26, Color("bfe6ff"), 6, v)
	status_lines = _label(font, 17, Color.WHITE, 4, v)
	for k in ["STR", "VIT", "AGI", "DEX", "INT", "MND", "LUK"]:
		var row := HBoxContainer.new()
		v.add_child(row)
		var l := _label(font, 18, Color.WHITE, 4, row)
		l.custom_minimum_size = Vector2(170, 0)
		var b := Button.new()
		b.text = "+"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			if player.stats.points > 0:
				player.stats.points -= 1
				player.stats.base[k] += 1)
		row.add_child(b)
		stat_rows[k] = [l, b]
	status_box.visible = false

func _update_status() -> void:
	var st = player.stats
	var ci: Dictionary = st.info()
	status_title.text = "STATUS    Lv %d    %s" % [st.level, ci.get("name", "")] + (" (class Lv %d)" % st.class_level() if ci.get("tier", 0) > 0 else "")
	var gd: Dictionary = player.guild
	var card_line := ("Guild rank %s    %s\n" % [gd.rank, gd.get("name", "")]) if gd.has("rank") else "Not registered: see the receptionist at the Adventurer's Guild\n"
	status_lines.text = card_line + "Passive: %s\n" % ci.get("passive", {}).get("name", "-") + "HP %d / %d    MP %d / %d    Stamina %d
ATK %d   M.ATK %d   DEF %d   M.DEF %d   Crit %d%%
XP %d / %d    Points: %d" % [st.hp, st.max_hp(), st.mp, st.max_mp(), st.max_sp(), st.patk(), st.matk(), st.pdef(), st.mdef(), int(st.crit() * 100.0), st.xp, st.xp_next(), st.points]
	for k in stat_rows:
		stat_rows[k][0].text = "%s   %d" % [k, st.base[k]]
		stat_rows[k][1].disabled = st.points <= 0
	var vs := root.get_viewport_rect().size
	var cs := status_box.get_combined_minimum_size()
	status_box.position = Vector2(vs.x * 0.5 - cs.x * 0.5, vs.y * 0.45 - cs.y * 0.5)
