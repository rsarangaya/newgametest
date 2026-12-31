extends Control
# The full-screen map (M): the parchment texture from mapdraw.gd on a leather-framed table, north up, with the key places as badges, their names
# in Cinzel, a legend, a compass rose and the player's arrow. Wheel zooms (towards the cursor), dragging pans. What the player has not seen is
# blank parchment (the fog grid on the player, see mapdraw.gd); names and badges only show where the ground is revealed.
# hud.gd owns it: it opens and closes it, freezes the player and frees the mouse (like the other windows).

const MapDraw := preload("res://scripts/mapdraw.gd")
const Settings := preload("res://scripts/settings.gd")
const VIEW := preload("res://shaders/map_view.gdshader")
const INK := Color(0.19, 0.12, 0.08)
const PAPER := Color(0.93, 0.86, 0.66)
const MID := MapDraw.ORIGIN + Vector2(MapDraw.SIZE, MapDraw.SIZE) * 0.5
const FAR_ZOOM := 1.0                      # zoomed out further than this the town's badges and the small names are left out (they would pile up)
const TOWN_ICONS := ["guild", "shop", "inn", "smithy", "church", "gate", "board"]

var md: Node                              # the MapDraw node (textures)
var hud                                   # for the fog texture, the player and the font
var view: ColorRect
var over: Control
var mat: ShaderMaterial
var center := Vector2.ZERO                # world (x, z) in the middle of the map area
var zoom := 1.0                           # screen pixels per metre
var min_zoom := 1.0
var max_zoom := 9.0
var is_open := false
var dragging := false
var u := 1.0
var panel := Rect2()                      # the map area on screen
var places: Array = []
var legend_rect := Rect2()
var badge_rects: Array = []                # the badges and names drawn last (for the tests): Rect2, and [name, Rect2]
var label_rects: Array = []

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	places = MapDraw.places()
	view = ColorRect.new()
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = VIEW
	mat.set_shader_parameter("circle", false)
	mat.set_shader_parameter("use_fog", true)
	view.material = mat
	add_child(view)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)

func open_map() -> void:
	places = MapDraw.places(MapDraw.den_known(hud.player))      # the Goblin Den appears once the scouts' map is read
	is_open = true
	visible = true
	_layout()
	zoom = min_zoom                                    # the whole region fits on the first look
	center = MID
	_clamp()
	_sync()

func close_map() -> void:
	is_open = false
	visible = false
	dragging = false

func _layout() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var vs := size
	u = clampf(vs.y / 800.0, 0.9, 1.5)
	var side := minf(vs.x * 0.9, vs.y * 0.80)
	panel = Rect2((vs.x - side) * 0.5, vs.y * 0.105, side, side)
	view.position = panel.position
	view.size = panel.size
	min_zoom = minf(panel.size.x, panel.size.y) / MapDraw.SIZE
	zoom = clampf(zoom, min_zoom, max_zoom)

func _clamp() -> void:
	var half := panel.size * 0.5 / zoom                # how much world the area shows either side of the centre
	for ax in 2:
		var lim: float = MapDraw.SIZE * 0.5 - half[ax]
		center[ax] = MID[ax] if lim <= 0.0 else clampf(center[ax], MID[ax] - lim, MID[ax] + lim)

func to_screen(w: Vector2) -> Vector2:
	return panel.position + panel.size * 0.5 + (w - center) * zoom

func to_world(s: Vector2) -> Vector2:
	return center + (s - panel.position - panel.size * 0.5) / zoom

func _sync() -> void:
	mat.set_shader_parameter("center_w", center)
	mat.set_shader_parameter("yaw", 0.0)
	mat.set_shader_parameter("scale", zoom)
	mat.set_shader_parameter("view_px", panel.size)
	mat.set_shader_parameter("use_lo", zoom < 1.3)
	mat.set_shader_parameter("has_map", md != null and md.tex_hi != null)
	if md != null and md.tex_hi != null:
		mat.set_shader_parameter("map_hi", md.tex_hi)
		mat.set_shader_parameter("map_lo", md.tex_lo)
	if hud.fog_tex != null:
		mat.set_shader_parameter("fog", hud.fog_tex)

func _process(_dt: float) -> void:
	if not is_open:
		return
	_layout()
	_clamp()
	_sync()
	queue_redraw()
	over.queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed and panel.has_point(b.position):
				var before := to_world(b.position)
				zoom = clampf(zoom * (1.18 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18), min_zoom, max_zoom)
				center = before - (b.position - panel.position - panel.size * 0.5) / zoom
				_clamp()
			accept_event()
		elif b.button_index == MOUSE_BUTTON_LEFT:
			dragging = b.pressed and panel.has_point(b.position)
			accept_event()
	elif e is InputEventMouseMotion and dragging:
		center -= (e as InputEventMouseMotion).relative / zoom
		_clamp()
		accept_event()

# ---- drawing ----

func _t(c: CanvasItem, pos: Vector2, s: String, fs: float, col: Color, f: Font, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	c.draw_string(f, pos, s, al, w, int(round(fs)), col)

func _draw() -> void:                                   # the table and the leather frame, behind the map
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.06, 0.045, 0.03, 0.86))
	var fr := panel.grow(15.0 * u)
	draw_rect(Rect2(fr.position + Vector2(0, 5), fr.size), Color(0, 0, 0, 0.4))
	draw_rect(fr, Color(0.27, 0.17, 0.10))
	draw_rect(fr.grow(-4.0 * u), Color(0.36, 0.24, 0.14), false, 2.0)
	draw_rect(panel.grow(3.0), Color(0.84, 0.68, 0.34), false, 2.2 * u)
	draw_rect(panel.grow(1.0), Color(0.08, 0.05, 0.03), false, 2.0)
	for sx in [fr.position.x + 7.0 * u, fr.end.x - 7.0 * u]:                 # brass studs along the frame
		for k in 13:
			var y := fr.position.y + 12.0 * u + k * (fr.size.y - 24.0 * u) / 12.0
			draw_circle(Vector2(sx, y), 2.4 * u, MapDraw.BRASS)
	for sy in [fr.position.y + 7.0 * u, fr.end.y - 7.0 * u]:
		for k in 25:
			var x := fr.position.x + 12.0 * u + k * (fr.size.x - 24.0 * u) / 24.0
			draw_circle(Vector2(x, sy), 2.4 * u, MapDraw.BRASS)

func _icon(c: CanvasItem, id: String, at: Vector2, d: float, mod := Color.WHITE) -> void:
	if md == null or md.atlas == null:
		return
	var r := MapDraw.cell_rect(id)
	var k := d / 36.0                                    # the badge fills 36 of the cell's 40 px
	var sz := r.size * k
	c.draw_texture_rect_region(md.atlas, Rect2(at - sz * 0.5, sz), r, mod)

func _draw_over() -> void:
	var c := over
	var f: Font = hud.font_head
	var player = hud.player
	var fog: PackedByteArray = player.fog
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var clip := panel.grow(-6.0)
	# where the badges go (the names keep clear of them)
	var far := zoom < FAR_ZOOM
	var shown := []
	badge_rects.clear()
	for p in places:
		var wp: Vector2 = p.pos
		if (far and p.icon in TOWN_ICONS) or not MapDraw.seen(fog, wp.x, wp.y):
			continue
		var sp := to_screen(wp)
		if not clip.has_point(sp):
			continue
		shown.append([p.icon, sp])
		badge_rects.append(Rect2(sp - Vector2(12.5, 12.5) * u, Vector2(25.0, 25.0) * u))
	# the names, written in ink with a pale halo so they read over hills and trees; one that would cover a badge or another name moves up or down
	label_rects.clear()
	for l in MapDraw.labels(MapDraw.den_known(player)):
		var wp: Vector2 = l[1]
		if (far and int(l[2]) == 2) or (not MapDraw.seen(fog, wp.x, wp.y) and l[0] != "Aldwick"):
			continue
		var sp := to_screen(wp)
		if not clip.has_point(sp):
			continue
		var fs: float = [24.0, 17.0, 13.0][int(l[2])] * u * clampf(0.75 + zoom * 0.25, 0.9, 1.5)
		var tw := f.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x
		var pos := _label_pos(sp, tw, fs)
		if pos == Vector2.INF:
			continue
		label_rects.append([l[0], _label_rect(pos, tw, fs)])
		c.draw_string_outline(f, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), int(maxf(fs * 0.22, 3.0)), Color(0.96, 0.9, 0.72, 0.85))
		c.draw_string(f, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs), Color(0.2, 0.12, 0.07))
	# the badges
	for e in shown:
		_icon(c, e[0], e[1], 25.0 * u)
	var tq = hud.quest_target
	if tq != null and clip.has_point(to_screen(tq)):
		_icon(c, "quest", to_screen(tq), 27.0 * u)
	# the Tamer's partner: the minimap's green paw at its real place, smaller than the arrow and under it
	var pp = hud.partner_world()
	if pp != null and clip.has_point(to_screen(pp)):
		_icon(c, "partner", to_screen(pp), 19.0 * u)
	# the player
	var pw: Vector2 = hud.player_world()
	var ps := to_screen(pw)
	if clip.has_point(ps):
		var ang := -float(hud.player_face())
		c.draw_set_transform(ps, ang, Vector2.ONE)
		_icon(c, "arrow", Vector2.ZERO, 27.0 * u)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_title(c)
	_rose(c, Vector2((panel.end.x + size.x) * 0.5, panel.position.y + 120.0 * u), minf(48.0 * u, (size.x - panel.end.x) * 0.3))
	_legend(c)
	var hint := "Wheel: zoom     Drag: pan     %s or Esc: close" % Settings.key_name("map")
	_t(c, Vector2(panel.position.x + panel.size.x * 0.5 - 190.0 * u, panel.end.y + 36.0 * u), hint, 14.0 * u, Color(0.85, 0.75, 0.55), hud.font, 380.0 * u, HORIZONTAL_ALIGNMENT_CENTER)

static func _label_rect(pos: Vector2, tw: float, fs: float) -> Rect2:
	return Rect2(pos + Vector2(0.0, -fs * 0.8), Vector2(tw, fs))

# the baseline for a name centred on sp: there, or the first free spot beside, above or below it; INF when there is none
func _label_pos(sp: Vector2, tw: float, fs: float) -> Vector2:
	var side := tw * 0.5 + 16.0 * u
	for off in [Vector2(0, 0), Vector2(0, -1), Vector2(0, 1), Vector2(side, 0), Vector2(-side, 0), Vector2(0, -2), Vector2(0, 2), Vector2(0, -3), Vector2(0, 3)]:
		var pos := sp + Vector2(off.x - tw * 0.5, fs * 0.35 + off.y * fs * 0.8)
		var inner := panel.grow(-6.0)
		pos.x = clampf(pos.x, inner.position.x, inner.end.x - tw)          # a name never runs over the frame
		var r := _label_rect(pos, tw, fs)
		var hit := not inner.encloses(r)
		for q in badge_rects:
			hit = hit or r.intersects(q)
		for q in label_rects:
			hit = hit or r.intersects(q[1])
		if not hit:
			return pos
	return Vector2.INF

func _title(c: CanvasItem) -> void:                      # a banner across the top edge of the frame
	var f: Font = hud.font_head
	var s := "THE MEADOWLANDS"
	var fs := int(round(22.0 * u))
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var r := Rect2(panel.position.x + panel.size.x * 0.5 - tw * 0.5 - 28.0 * u, panel.position.y - 31.0 * u, tw + 56.0 * u, 34.0 * u)
	c.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.4))
	c.draw_rect(r, Color(0.35, 0.22, 0.12))
	c.draw_rect(r.grow(-3.0), MapDraw.BRASS, false, 1.6)
	c.draw_string(f, Vector2(r.position.x + 28.0 * u, r.position.y + 25.0 * u), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.98, 0.9, 0.62))

func _rose(c: CanvasItem, at: Vector2, r: float) -> void:          # a compass rose in the corner of the map
	c.draw_circle(at, r * 1.15, Color(0.93, 0.86, 0.66, 0.55))
	c.draw_arc(at, r * 0.95, 0.0, TAU, 48, Color(0.19, 0.12, 0.08, 0.8), 1.4, true)
	c.draw_arc(at, r * 0.78, 0.0, TAU, 48, Color(0.19, 0.12, 0.08, 0.5), 1.0, true)
	for k in 4:                                                        # the long points, N is red
		var d := Vector2(0, -1).rotated(k * PI * 0.5)
		var o := d.orthogonal()
		var tip := at + d * r * 1.05
		var col := MapDraw.WAX if k == 0 else INK
		c.draw_colored_polygon(PackedVector2Array([tip, at + o * r * 0.2, at]), col)
		c.draw_colored_polygon(PackedVector2Array([tip, at - o * r * 0.2, at]), col.lightened(0.25))
	for k in 4:                                                        # and the short ones between
		var d := Vector2(0, -1).rotated(PI * 0.25 + k * PI * 0.5)
		var o := d.orthogonal()
		c.draw_colored_polygon(PackedVector2Array([at + d * r * 0.62, at + o * r * 0.12, at - o * r * 0.12]), Color(0.19, 0.12, 0.08, 0.7))
	var fs := int(round(15.0 * u))
	c.draw_string(hud.font_head, at + Vector2(-fs * 0.4, -r * 1.12), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MapDraw.WAX)

func _legend(c: CanvasItem) -> void:
	var rows := [["guild", "Guild"], ["shop", "Shop"], ["inn", "Inn"], ["smithy", "Smithy"], ["church", "Church"], ["gate", "Town gate"], ["board", "Notice board"],
		["ruins", "Ruins"], ["cave", "Cave"], ["claw", "Monster"], ["arrow", "You"]]
	if MapDraw.den_known(hud.player):
		rows.insert(rows.find(["cave", "Cave"]) + 1, ["den", "Goblin Den"])
	if hud.partner_world() != null:                          # only while you have a partner out
		rows.insert(rows.size() - 1, ["partner", "Partner"])
	var rh := 25.0 * u
	var w := 188.0 * u
	var h := rows.size() * rh + 38.0 * u
	var r := Rect2(maxf((panel.position.x - w) * 0.5, 14.0), panel.position.y + 30.0 * u, w, h)
	legend_rect = r
	c.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.3))
	c.draw_rect(r, Color(0.92, 0.84, 0.63, 0.94))
	c.draw_rect(r, INK, false, 1.6)
	c.draw_rect(r.grow(-4.0), Color(0.19, 0.12, 0.08, 0.45), false, 1.0)
	c.draw_string(hud.font_head, r.position + Vector2(14.0 * u, 24.0 * u), "Legend", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(16.0 * u)), Color(0.35, 0.12, 0.08))
	var y := r.position.y + 38.0 * u + rh * 0.5
	for row in rows:
		_icon(c, row[0], Vector2(r.position.x + 24.0 * u, y), 20.0 * u)
		c.draw_string(hud.font_head, Vector2(r.position.x + 44.0 * u, y + 5.0 * u), row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(13.0 * u)), Color(0.2, 0.12, 0.07))
		y += rh
