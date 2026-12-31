extends Node
# The parchment map. One texture of the whole Meadowlands (1024 m) is drawn once at load, from the real level data: the height field (ground
# wash, hachures, painted water: shaders/map_ground.gdshader), then in ink on top of it the forest, fields, roads and streets, Aldwick's wall
# and every building footprint at its true place, size and turn, the bridge, the ruins, the cave and the windmill. The minimap
# (hud.gd) and the full map (mapview.gd) show that texture through shaders/map_view.gdshader.
# It is drawn into SubViewports that render once (a second one halves it, for the small minimap: a clean 2:1 filter instead of mipmaps), so
# nothing is read back from the GPU. Also here: the icon atlas (marker badges and the minimap ring, drawn the same way), the world <-> map
# conversions, the places on the map, and the fog grid (saved with the game).
# Map space: x east, z south, World.SIZE metres over the texture from (World.X0, World.Z0), so north is up and one metre is TEX / SIZE pixels.

const World := preload("res://scripts/world.gd")
const Level := preload("res://scripts/level.gd")
const Outskirts := preload("res://scripts/outskirts.gd")
const GROUND := preload("res://shaders/map_ground.gdshader")

signal built

const ORIGIN := Vector2(World.X0, World.Z0)
const SIZE := World.SIZE
const TEX := 3072                              # 3 px per metre
const TEX_LO := 1536
const FOG_N := 128                             # fog cells: 8 m each
const OLD_FOG_N := 60                          # the fog of a save before MX.1 (version 8): 480 m from (-240, -240), at cell (6, 34) of the new grid
const OLD_FOG_AT := Vector2i(6, 34)
const FOG_CELL := 8.0
const CELL := 40                               # the atlas: 40 px cells, 10 per row
const ATLAS := 512
const RING_AT := Vector2(0, 208)               # the ring's square in the atlas
const RING_PX := 288.0
const RING_HOLE := 130.0                       # the radius of the ring texture's hole (the map shows through it)
const ICONS := ["guild", "shop", "inn", "smithy", "church", "gate", "board", "claw", "quest", "ruins", "cave", "forest", "coast", "arrow", "map", "seal", "tick", "claw_big", "partner", "den"]

const INK := Color(0.19, 0.12, 0.08)
const CREAM := Color(0.97, 0.92, 0.78)
const WAX := Color(0.62, 0.14, 0.12)
const BRASS := Color(0.84, 0.68, 0.34)
const LEATHER := Color(0.27, 0.17, 0.10)
# colours the tests look for on the finished map (the paper grain moves each by a few percent)
const COL_DIRT := Color(0.86, 0.70, 0.46)
const COL_COBBLE := Color(0.90, 0.86, 0.78)
const COL_ROOF := Color(0.76, 0.42, 0.30)

static var _B64 := _b64_re()
var tex_hi: Texture2D
var tex_lo: Texture2D
var atlas: Texture2D
var vp_hi: SubViewport
var vp_lo: SubViewport
var vp_atlas: SubViewport
var done := false
var build_ms := 0.0                            # CPU time spent building the commands (the GPU draws in the frame after)

class Painter extends Node2D:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)

# ---- map <-> world ----

static func w2m(x: float, z: float, px := TEX) -> Vector2:
	return Vector2((x - ORIGIN.x) / SIZE, (z - ORIGIN.y) / SIZE) * float(px)

static func m2w(p: Vector2, px := TEX) -> Vector2:
	return p / float(px) * SIZE + ORIGIN

static func w2uv(p: Vector2) -> Vector2:
	return (p - ORIGIN) / SIZE

# ---- places ----
# The key places, each at its true spot. "far": may be pinned dimly to the minimap's rim when off it. The positions come from the level's own
# constants (the four buildings from Level.SPOTS, the gates, church, ruins, cave from World).
# `den`: the Goblin Den is shown (the guild scouts' map revealed it: quests.gd goblin_scouts done, M4.3b); before, nothing is there.
static func places(den := false) -> Array:
	var sp: Dictionary = Level.SPOTS
	var out := []
	var names := {"guild": "Adventurer's Guild", "shop": "Aldwick Goods", "inn": "The Sleeping Slime", "smithy": "Ironhand Smithy"}
	for id in ["guild", "shop", "inn", "smithy"]:
		out.append({"id": id, "icon": id, "name": names[id], "pos": Vector2(sp[id].pos.x, sp[id].pos.z), "far": id == "guild"})
	out.append({"id": "church", "icon": "church", "name": "Church", "pos": World.CHURCH, "far": false})
	out.append({"id": "gate_s", "icon": "gate", "name": "South Gate", "pos": World.GATE_S, "far": false})
	out.append({"id": "gate_n", "icon": "gate", "name": "North Gate", "pos": World.GATE_N, "far": false})
	out.append({"id": "board", "icon": "board", "name": "Notice board", "pos": Vector2(-9.5, 12.5), "far": false})
	out.append({"id": "ruins", "icon": "ruins", "name": "Spire Ruins", "pos": World.RUINS, "far": true})
	out.append({"id": "cave", "icon": "cave", "name": "Cave", "pos": World.CAVE, "far": true})
	if den:
		out.append({"id": "den", "icon": "den", "name": "Goblin Den", "pos": World.DEN, "far": true})
	out.append({"id": "forest", "icon": "forest", "name": "Whisperwood", "pos": Vector2(0, -134), "far": true})
	out.append({"id": "coast", "icon": "coast", "name": "Coast", "pos": Vector2(-178, 74), "far": true})
	return out

# the names written on the full map: [text, world position, size class (0 big, 1 medium, 2 small)]
static func den_known(pl) -> bool:
	return pl != null and int(pl.quests.done.get("goblin_scouts", 0)) > 0

static func labels(den := false) -> Array:
	var out := [["Aldwick", Vector2(0, -74), 0], ["Spire Ruins", Vector2(158, -83), 1], ["Whisperwood", Vector2(0, -170), 0], ["Cave", Vector2(187, -9), 2],
		["Stone Bridge", Vector2(26, 94), 2], ["Farms", Vector2(34, 156), 1], ["Windmill", Vector2(-34, 118), 2], ["The Coast", Vector2(-205, 30), 1],
		["Whisper Lake", Vector2(118, 44), 2], ["Brookwater", Vector2(-60, 90), 2],
		["The Crags", Vector2(460, -320), 0], ["The Downs", Vector2(470, 90), 0], ["Southfields", Vector2(30, 300), 1], ["Stillwater", Vector2(World.LAKE_S.x, World.LAKE_S.y), 1]]
	if den:
		out.append(["Goblin Den", Vector2(World.DEN.x - 4.0, World.DEN.y - 15.0), 2])
	return out

# ---- fog ----
# one byte per 8 m cell, 255 where the player has been; the fog texture is this grid (128 x 128) with linear filtering

static func new_fog() -> PackedByteArray:
	var f := PackedByteArray()
	f.resize(FOG_N * FOG_N)
	f.fill(0)
	reveal(f, 0.0, 0.0, 80.0)                                # Aldwick starts on the map
	return f

# clears the cells whose centre lies within r metres of (x, z); true when something changed
static func reveal(fog: PackedByteArray, x: float, z: float, r: float) -> bool:
	var changed := false
	var i0 := maxi(int((x - r - ORIGIN.x) / FOG_CELL), 0)
	var i1 := mini(int((x + r - ORIGIN.x) / FOG_CELL), FOG_N - 1)
	var j0 := maxi(int((z - r - ORIGIN.y) / FOG_CELL), 0)
	var j1 := mini(int((z + r - ORIGIN.y) / FOG_CELL), FOG_N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var cx := (i + 0.5) * FOG_CELL + ORIGIN.x
			var cz := (j + 0.5) * FOG_CELL + ORIGIN.y
			if (cx - x) * (cx - x) + (cz - z) * (cz - z) <= r * r and fog[j * FOG_N + i] != 255:
				fog[j * FOG_N + i] = 255
				changed = true
	return changed

static func seen(fog: PackedByteArray, x: float, z: float) -> bool:
	var i := int(floorf((x - ORIGIN.x) / FOG_CELL))
	var j := int(floorf((z - ORIGIN.y) / FOG_CELL))
	if i < 0 or j < 0 or i >= FOG_N or j >= FOG_N or fog.size() != FOG_N * FOG_N:
		return false
	return fog[j * FOG_N + i] == 255

static func fog_image(fog: PackedByteArray) -> Image:
	return Image.create_from_data(FOG_N, FOG_N, false, Image.FORMAT_R8, fog)

static func fog_pack(fog: PackedByteArray) -> String:
	if fog.size() != FOG_N * FOG_N:
		return ""
	var bits := PackedByteArray()
	bits.resize((FOG_N * FOG_N + 7) / 8)
	bits.fill(0)
	for i in fog.size():
		if fog[i] > 127:
			bits[i >> 3] = bits[i >> 3] | (1 << (i & 7))
	return Marshalls.raw_to_base64(bits)

static func _b64_re() -> RegEx:
	var r := RegEx.new()
	r.compile("^[A-Za-z0-9+/]+={0,2}$")
	return r

static func fog_unpack(s: String) -> PackedByteArray:
	if s == "":
		return new_fog()
	if not _B64.search(s):
		return new_fog()
	var bits := Marshalls.base64_to_raw(s)
	var n := FOG_N
	if bits.size() == (OLD_FOG_N * OLD_FOG_N + 7) / 8:
		n = OLD_FOG_N                                     # an older save's smaller grid
	if bits.size() != (n * n + 7) / 8:
		return new_fog()
	var f := PackedByteArray()
	f.resize(n * n)
	for i in f.size():
		f[i] = 255 if (bits[i >> 3] >> (i & 7)) & 1 == 1 else 0
	if n == FOG_N:
		return f
	var big := PackedByteArray()
	big.resize(FOG_N * FOG_N)
	for j in n:
		for i in n:
			big[(j + OLD_FOG_AT.y) * FOG_N + i + OLD_FOG_AT.x] = f[j * n + i]
	return big

# ---- building the textures ----

func build(level: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return                                                # nothing to draw on (the headless tests have no map)
	var t0 := Time.get_ticks_usec()
	var hm := _height_tex()
	vp_hi = _viewport(TEX, false)
	var bg := ColorRect.new()
	bg.size = Vector2(TEX, TEX)
	var mat := ShaderMaterial.new()
	mat.shader = GROUND
	mat.set_shader_parameter("hmap", hm)
	mat.set_shader_parameter("origin", ORIGIN)
	mat.set_shader_parameter("world_size", SIZE)
	mat.set_shader_parameter("grid_n", float(World.N))
	bg.material = mat
	vp_hi.add_child(bg)
	var pt := Painter.new()
	pt.fn = _paint_map.bind(level)
	vp_hi.add_child(pt)
	vp_atlas = _viewport(ATLAS, true)
	var pa := Painter.new()
	pa.fn = _paint_atlas
	vp_atlas.add_child(pa)
	add_child(vp_hi)
	add_child(vp_atlas)
	tex_hi = vp_hi.get_texture()
	atlas = vp_atlas.get_texture()
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp_lo = _viewport(TEX_LO, false)
	var tr := TextureRect.new()
	tr.texture = tex_hi
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size = Vector2(TEX_LO, TEX_LO)
	vp_lo.add_child(tr)
	add_child(vp_lo)
	tex_lo = vp_lo.get_texture()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	done = true
	built.emit()

func _viewport(px: int, transparent: bool) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i(px, px)
	v.transparent_bg = transparent
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	return v

# the height grid for the ground shader: R height, G water (0.5 at the shore), B beach, A hill shade (lit from the north-west)
func _height_tex() -> ImageTexture:
	World.ensure()
	var n := World.N
	var data := PackedByteArray()
	data.resize(n * n * 4)
	var light := Vector3(-0.55, 0.75, -0.45).normalized()
	for j in n:
		for i in n:
			var h: float = World.grid[j * n + i]
			var hx: float = World.grid[j * n + mini(i + 1, n - 1)] - World.grid[j * n + maxi(i - 1, 0)]
			var hz: float = World.grid[mini(j + 1, n - 1) * n + i] - World.grid[maxi(j - 1, 0) * n + i]
			var nrm := Vector3(-hx / (2.0 * World.CELL) * 2.2, 1.0, -hz / (2.0 * World.CELL) * 2.2).normalized()
			var shade := clampf(0.5 + (nrm.dot(light) - light.y) * 1.6, 0.0, 1.0)
			var o := (j * n + i) * 4
			data[o] = int(clampf((h + 8.0) / 38.0, 0.0, 1.0) * 255.0)
			data[o + 1] = int(clampf(0.5 + (World.SEA_Y - h) / 2.0, 0.0, 1.0) * 255.0)
			data[o + 2] = int(clampf(World.shore[j * n + i], 0.0, 1.0) * 255.0)
			data[o + 3] = int(shade * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data))

# ---- the ink ----

static func _o(p: Vector2) -> Vector2:                     # world metres -> the map's own space (0..SIZE)
	return p - ORIGIN

static func _oa(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = _o(pts[i])
	return out

func _paint_map(cv: Node2D, level: Node) -> void:
	var t0 := Time.get_ticks_usec()
	cv.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * (float(TEX) / SIZE))
	_waves(cv)
	_forest(cv, level)
	_fields(cv)
	_roads(cv)
	_town(cv, level)
	_country(cv, level)
	build_ms += (Time.get_ticks_usec() - t0) / 1000.0

func _waves(cv: Node2D) -> void:                           # little ink ripples on the open sea
	var z := World.Z0 + 10.0
	var row := 0
	while z < World.Z0 + SIZE:
		var x := World.X0 + 6.0 + (row % 2) * 7.0
		while x < World.X0 + SIZE:
			var jx := x + sin(x * 12.9 + z * 4.1) * 3.0
			var jz := z + sin(x * 3.3 + z * 9.7) * 3.0
			if World.height(jx, jz) < -3.5 and sin(x * 1.7 + z * 2.3) > 0.1:
				var a := _o(Vector2(jx, jz))
				cv.draw_polyline(PackedVector2Array([a + Vector2(-2.2, 0.3), a + Vector2(-0.8, -0.7), a + Vector2(0.8, 0.5), a + Vector2(2.2, -0.4)]),
					Color(0.28, 0.40, 0.46, 0.55), 0.22, true)
			x += 14.0
		z += 12.0
		row += 1

func _forest(cv: Node2D, level: Node) -> void:
	var trees: Array = level.map_trees
	for t in trees:                                          # a soft green wash first, so woods read as a tint
		cv.draw_circle(_o(t[0]), 6.5 * float(t[1]), Color(0.36, 0.52, 0.30, 0.26))
	for t in trees:
		var c := _o(t[0])
		var s: float = t[1]
		if t[2] == 1:                                         # a pine: a little triangle
			var tri := PackedVector2Array([c + Vector2(0, -2.8) * s, c + Vector2(1.5, 1.0) * s, c + Vector2(-1.5, 1.0) * s])
			cv.draw_colored_polygon(tri, Color(0.30, 0.45, 0.28))
			tri.append(tri[0])
			cv.draw_polyline(tri, Color(0.14, 0.2, 0.10, 0.9), 0.3, true)
		else:                                                 # a broadleaf: a round crown on a trunk
			cv.draw_line(c + Vector2(0, 0.4) * s, c + Vector2(0, 1.5) * s, INK, 0.35)
			cv.draw_circle(c + Vector2(0, -0.6) * s, 1.8 * s, Color(0.45, 0.60, 0.34) if t[2] != 2 else Color(0.78, 0.55, 0.55))
			cv.draw_arc(c + Vector2(0, -0.6) * s, 1.8 * s, 0.0, TAU, 12, Color(0.14, 0.2, 0.10, 0.9), 0.3, true)

func _fields(cv: Node2D) -> void:
	var cols := {"wheat": Color(0.88, 0.74, 0.36), "cabbage": Color(0.60, 0.74, 0.40), "tilled": Color(0.62, 0.47, 0.32)}
	for f in Outskirts.FIELDS + Outskirts.SOUTH_FIELDS:
		var c: Vector2 = f.c
		var h: Vector2 = f.h
		var r := Rect2(_o(c - h), h * 2.0)
		cv.draw_rect(r, cols[f.crop])
		var y := r.position.y + 0.8
		while y < r.end.y - 0.4:
			cv.draw_line(Vector2(r.position.x + 0.5, y), Vector2(r.end.x - 0.5, y), Color(0.3, 0.2, 0.1, 0.32), 0.14)
			y += 1.6
		cv.draw_rect(r, INK, false, 0.35)
	var pen := Rect2(_o(Vector2(38, 97)), Vector2(22, 15))                # the pen east of the barn: a dashed fence
	var cn := [pen.position, Vector2(pen.end.x, pen.position.y), pen.end, Vector2(pen.position.x, pen.end.y), pen.position]
	for k in 4:
		cv.draw_dashed_line(cn[k], cn[k + 1], Color(0.3, 0.2, 0.1, 0.8), 0.28, 1.0)

func _roads(cv: Node2D) -> void:
	var lines := World.lines()
	var dirt_edge := Color(0.36, 0.25, 0.14, 0.85)
	var cob_edge := Color(0.30, 0.22, 0.15, 0.9)
	for pass_i in 2:                                          # all the edges first, then all the fills: junctions merge cleanly
		for kind in ["dirt", "cobble"]:
			for l in lines:
				if l[2] != kind:
					continue
				var pts := _oa(l[0])
				var w: float = l[1]
				if pass_i == 0:
					cv.draw_polyline(pts, dirt_edge if kind == "dirt" else cob_edge, w + 1.0, true)
				else:
					cv.draw_polyline(pts, COL_DIRT if kind == "dirt" else COL_COBBLE, w, true)
	# the market square
	var sq := _o(Vector2.ZERO)
	cv.draw_circle(sq, World.SQUARE_R + 0.5, cob_edge)
	cv.draw_circle(sq, World.SQUARE_R, COL_COBBLE)
	cv.draw_arc(sq, World.SQUARE_R - 2.5, 0.0, TAU, 48, Color(0.3, 0.22, 0.15, 0.4), 0.18, true)
	cv.draw_circle(sq, 3.7, INK)
	cv.draw_circle(sq, 3.2, Color(0.55, 0.72, 0.78))
	cv.draw_arc(sq, 1.6, 0.0, TAU, 16, Color(0.9, 0.95, 0.9, 0.8), 0.2, true)

func _town(cv: Node2D, level: Node) -> void:
	var wall: Array = World.WALL
	var n := wall.size()
	var stone := Color(0.78, 0.72, 0.62)
	for i in n - 1:                                           # the wall: segment n-1 (the south gate) and segment 8 (the north gate) are open
		if i == 8:
			continue
		var a := _o(wall[i])
		var b := _o(wall[i + 1])
		cv.draw_line(a, b, Color(0.20, 0.14, 0.09), 2.7, true)
		cv.draw_line(a, b, stone, 1.5, true)
	for i in range(1, n - 1):
		var c := _o(wall[i])
		cv.draw_circle(c, 3.1, INK)
		cv.draw_circle(c, 2.6, Color(0.83, 0.77, 0.66))
		cv.draw_arc(c, 1.5, 0.0, TAU, 12, Color(0.3, 0.22, 0.15, 0.6), 0.2, true)
	_buildings(cv, level)
	# fences and fountain-like round things from the level's own footprint circles
	for ci in level.map_circles:
		var r: float = ci[1]
		var cp: Vector2 = ci[0]
		if r < 1.5 or ci[2] != "building" or cp.length() < 5.0 or r > 20.0:
			continue
		var is_tower := false
		for wv in wall:
			if (wv as Vector2).distance_to(cp) < 0.6:
				is_tower = true
		if is_tower or cp.distance_to(World.MILL) < 1.0:
			continue
		var c := _o(cp)
		cv.draw_circle(c, r + 0.3, INK)
		cv.draw_circle(c, r, Color(0.9, 0.78, 0.40) if r < 2.5 else Color(0.84, 0.78, 0.66))

func _buildings(cv: Node2D, level: Node) -> void:
	var roofs := [COL_ROOF, Color(0.72, 0.50, 0.32), Color(0.58, 0.42, 0.36), Color(0.66, 0.36, 0.28)]
	var k := 0
	for p in level.map_polys:
		var pts: PackedVector2Array = p[0]
		if pts.size() != 4:
			continue
		var e0: float = pts[0].distance_to(pts[1])
		var e1: float = pts[1].distance_to(pts[2])
		var c := (pts[0] + pts[2]) * 0.5
		if minf(e0, e1) < 3.5 or maxf(e0, e1) > 20.0:         # thin ones are wall runs, the bridge's rails and ruin stones: drawn elsewhere
			if c.distance_to(World.RUINS) < 22.0 and maxf(e0, e1) < 6.0 and minf(e0, e1) > 0.9 and c.distance_to(World.RUINS) > 4.0:
				_poly(cv, pts, Color(0.80, 0.76, 0.68), 0.22, Vector2.ZERO)       # a broken wall or a fallen stone
			continue
		var op := _oa(pts)
		var shadow := PackedVector2Array()
		for v in op:
			shadow.append(v + Vector2(0.9, 0.9))
		cv.draw_colored_polygon(shadow, Color(0.2, 0.12, 0.06, 0.28))
		var col: Color = roofs[k % roofs.size()]
		k += 1
		if c.distance_to(World.GATE_S) < 8.0:
			col = Color(0.74, 0.68, 0.58)                       # the gatehouse is stone
		if c.distance_to(World.CHURCH) < 9.0:
			col = Color(0.80, 0.74, 0.66)
		cv.draw_colored_polygon(op, col)
		var edge := op.duplicate()
		edge.append(op[0])
		cv.draw_polyline(edge, INK, 0.36, true)
		var long_a: Vector2 = (pts[0] + pts[1]) * 0.5 if e0 < e1 else (pts[1] + pts[2]) * 0.5            # a ridge line along the long axis
		var long_b: Vector2 = (pts[2] + pts[3]) * 0.5 if e0 < e1 else (pts[3] + pts[0]) * 0.5
		cv.draw_line(_o(long_a), _o(long_b), Color(0.2, 0.12, 0.08, 0.6), 0.2, true)

func _poly(cv: Node2D, pts: PackedVector2Array, col: Color, ink_w: float, off: Vector2) -> void:
	var op := _oa(pts)
	for i in op.size():
		op[i] += off
	cv.draw_colored_polygon(op, col)
	var edge := op.duplicate()
	edge.append(op[0])
	cv.draw_polyline(edge, INK, ink_w, true)

func _country(cv: Node2D, level: Node) -> void:
	# the stone bridge
	var b := _o(World.BRIDGE)
	var br := Rect2(b - Vector2(3.0, 13.0), Vector2(6.0, 26.0))
	cv.draw_rect(Rect2(br.position - Vector2(0.4, 0.4), br.size + Vector2(0.8, 0.8)), INK)
	cv.draw_rect(br, Color(0.86, 0.82, 0.72))
	for sx in [-2.75, 2.75]:
		cv.draw_line(b + Vector2(sx, -13.0), b + Vector2(sx, 13.0), Color(0.3, 0.22, 0.15), 0.4)
	for k in 7:
		var y := -11.0 + k * 3.7
		cv.draw_line(b + Vector2(-2.5, y), b + Vector2(2.5, y), Color(0.3, 0.22, 0.15, 0.4), 0.15)
	# the windmill: a round tower and four sails
	var m := _o(World.MILL)
	cv.draw_circle(m, 4.1, INK)
	cv.draw_circle(m, 3.6, Color(0.92, 0.86, 0.72))
	var yaw := atan2(0.55, 0.83)
	for i in 4:
		var d := Vector2(cos(yaw + i * PI * 0.5), sin(yaw + i * PI * 0.5))
		cv.draw_line(m + d * 3.0, m + d * 9.0, INK, 0.45, true)
		cv.draw_line(m + d * 4.5 + d.orthogonal() * 0.8, m + d * 8.8 + d.orthogonal() * 0.8, Color(0.5, 0.4, 0.3), 1.3)
	# the Spire Ruins: the flagged floor, the standing columns, a ring of broken walls (drawn with the buildings), the old tower
	var rc := _o(World.RUINS)
	cv.draw_circle(rc, 8.3, Color(0.82, 0.78, 0.68, 0.8))
	cv.draw_arc(rc, 8.3, 0.0, TAU, 40, Color(0.3, 0.22, 0.15, 0.7), 0.25, true)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		cv.draw_circle(rc + Vector2(cos(a), sin(a)) * 5.6, 0.8, INK)
	# the cave: a dark mouth in the cliff, boulders either side
	var cc := _o(World.CAVE)
	cv.draw_rect(Rect2(cc + Vector2(-2.0, -3.6), Vector2(4.4, 7.2)), Color(0.46, 0.40, 0.34))
	cv.draw_rect(Rect2(cc + Vector2(-2.0, -3.6), Vector2(4.4, 7.2)), INK, false, 0.35)
	cv.draw_rect(Rect2(cc + Vector2(-0.6, -2.0), Vector2(2.6, 4.0)), Color(0.09, 0.07, 0.07))
	for q in [Vector2(-3.0, -6.0), Vector2(-2.5, 6.5), Vector2(1.0, -8.5), Vector2(1.0, 9.0)]:
		cv.draw_circle(cc + q, 1.5, Color(0.58, 0.54, 0.48))
		cv.draw_arc(cc + q, 1.5, 0.0, TAU, 10, INK, 0.3, true)
	# the forest barrier: two rune stones and a blue dashed line between them
	var fz := _o(Vector2(0, -134))
	cv.draw_dashed_line(fz + Vector2(-14.5, 0), fz + Vector2(14.5, 0), Color(0.25, 0.5, 0.8, 0.9), 0.6, 1.4)
	for sx in [-15.5, 15.5]:
		cv.draw_rect(Rect2(fz + Vector2(sx - 1.1, -1.1), Vector2(2.2, 2.2)), Color(0.62, 0.64, 0.68))
		cv.draw_rect(Rect2(fz + Vector2(sx - 1.1, -1.1), Vector2(2.2, 2.2)), INK, false, 0.3)
	# a little ship out at sea, because every map has one
	var sh := _o(Vector2(-212, -72))
	cv.draw_colored_polygon(PackedVector2Array([sh + Vector2(-5, 0), sh + Vector2(5, 0), sh + Vector2(3, 2.6), sh + Vector2(-3, 2.6)]), Color(0.45, 0.3, 0.2))
	cv.draw_polyline(PackedVector2Array([sh + Vector2(-5, 0), sh + Vector2(-3, 2.6), sh + Vector2(3, 2.6), sh + Vector2(5, 0), sh + Vector2(-5, 0)]), INK, 0.3, true)
	cv.draw_line(sh + Vector2(0, 0), sh + Vector2(0, -7.5), INK, 0.35)
	cv.draw_colored_polygon(PackedVector2Array([sh + Vector2(0.4, -7), sh + Vector2(4.2, -1.2), sh + Vector2(0.4, -1.2)]), CREAM)
	cv.draw_colored_polygon(PackedVector2Array([sh + Vector2(-0.4, -6), sh + Vector2(-3.4, -1.2), sh + Vector2(-0.4, -1.2)]), Color(0.9, 0.84, 0.7))

# ---- the icon atlas: badges for the markers, the player's arrow and the minimap ring ----

static func cell_rect(id: String) -> Rect2:
	var i: int = ICONS.find(id)
	if i < 0:
		i = 0
	return Rect2(Vector2((i % 10) * CELL, (i / 10) * CELL), Vector2(CELL, CELL))

func _paint_atlas(cv: Node2D) -> void:
	for id in ICONS:
		var r := cell_rect(id)
		_icon(cv, id, r.position + r.size * 0.5)
	_ring(cv, RING_AT + Vector2(RING_PX, RING_PX) * 0.5)

static func _pts(c: Vector2, s: float, a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in a:
		out.append(c + (v as Vector2) * s)
	return out

static func _wax(cv: Node2D, c: Vector2, r: float, col: Color) -> void:             # an irregular blob of wax with a pressed ring
	var edge := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.0
		edge.append(c + Vector2(cos(a), sin(a)) * r * (1.0 + 0.06 * sin(a * 5.0 + 1.0) + 0.03 * sin(a * 9.0)))
	cv.draw_colored_polygon(edge, col.darkened(0.25))
	for i in edge.size():
		edge[i] = c + (edge[i] - c) * 0.92
	cv.draw_colored_polygon(edge, col)
	cv.draw_arc(c, r * 0.76, 0.0, TAU, 24, col.darkened(0.3), 1.0, true)

static func _ink_badge(cv: Node2D, c: Vector2, r: float) -> void:                  # a parchment disc in an inked ring
	cv.draw_circle(c + Vector2(0, 1.2), r + 1.0, Color(0, 0, 0, 0.28))
	cv.draw_circle(c, r, INK)
	cv.draw_circle(c, r - 1.8, Color(0.93, 0.86, 0.66))
	cv.draw_arc(c, r - 3.4, 0.0, TAU, 28, Color(0.19, 0.12, 0.08, 0.45), 0.8, true)

func _icon(cv: Node2D, id: String, c: Vector2) -> void:
	var S := 10.5
	var R := 18.0
	match id:
		"guild":
			_wax(cv, c, R, WAX)
			cv.draw_colored_polygon(_pts(c, S, [Vector2(-0.8, -0.85), Vector2(0.8, -0.85), Vector2(0.8, 0.1), Vector2(0, 0.95), Vector2(-0.8, 0.1)]), CREAM)
			cv.draw_line(c + Vector2(0, -0.7) * S, c + Vector2(0, 0.55) * S, WAX, 2.2)
			cv.draw_line(c + Vector2(-0.55, -0.2) * S, c + Vector2(0.55, -0.2) * S, WAX, 2.2)
		"shop":
			_ink_badge(cv, c, R)
			cv.draw_circle(c + Vector2(0, 0.3) * S, 0.72 * S, INK)
			cv.draw_colored_polygon(_pts(c, S, [Vector2(-0.28, -0.55), Vector2(0.28, -0.55), Vector2(0.42, -0.15), Vector2(-0.42, -0.15)]), INK)
			cv.draw_line(c + Vector2(-0.45, -0.6) * S, c + Vector2(0.45, -0.6) * S, INK, 2.4)
			cv.draw_circle(c + Vector2(0, 0.32) * S, 0.24 * S, CREAM)
		"inn":
			_ink_badge(cv, c, R)
			cv.draw_rect(Rect2(c + Vector2(-0.95, -0.6) * S, Vector2(0.2, 1.25) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.75, 0.05) * S, Vector2(1.7, 0.28) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(0.78, -0.15) * S, Vector2(0.17, 0.8) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.6, -0.3) * S, Vector2(0.55, 0.28) * S), Color(0.97, 0.9, 0.75))
			cv.draw_rect(Rect2(c + Vector2(-0.6, -0.3) * S, Vector2(0.55, 0.28) * S), INK, false, 1.0)
			cv.draw_rect(Rect2(c + Vector2(0.0, -0.2) * S, Vector2(0.8, 0.28) * S), INK)
		"smithy":
			_ink_badge(cv, c, R)
			cv.draw_colored_polygon(_pts(c, S, [Vector2(-1.15, -0.4), Vector2(-0.7, -0.58), Vector2(0.78, -0.58), Vector2(0.78, -0.25), Vector2(0.28, -0.2),
				Vector2(0.32, 0.22), Vector2(0.72, 0.28), Vector2(0.72, 0.6), Vector2(-0.72, 0.6), Vector2(-0.72, 0.28), Vector2(-0.32, 0.22),
				Vector2(-0.28, -0.2), Vector2(-0.72, -0.2)]), INK)
		"church":
			_ink_badge(cv, c, R)
			cv.draw_colored_polygon(_pts(c, S, [Vector2(-0.8, -0.05), Vector2(0, -0.6), Vector2(0.8, -0.05), Vector2(0.8, 0.85), Vector2(-0.8, 0.85)]), INK)
			cv.draw_line(c + Vector2(0, -1.0) * S, c + Vector2(0, -0.55) * S, INK, 2.0)
			cv.draw_line(c + Vector2(-0.22, -0.85) * S, c + Vector2(0.22, -0.85) * S, INK, 2.0)
			cv.draw_rect(Rect2(c + Vector2(-0.18, 0.3) * S, Vector2(0.36, 0.55) * S), CREAM)
			cv.draw_circle(c + Vector2(0, 0.0) * S, 0.17 * S, CREAM)
		"gate":
			_ink_badge(cv, c, R)
			cv.draw_rect(Rect2(c + Vector2(-0.95, -0.55) * S, Vector2(1.9, 1.4) * S), INK)
			for k in 4:
				cv.draw_rect(Rect2(c + Vector2(-0.95 + k * 0.55, -0.82) * S, Vector2(0.3, 0.3) * S), INK)
			cv.draw_circle(c + Vector2(0, 0.1) * S, 0.4 * S, CREAM)
			cv.draw_rect(Rect2(c + Vector2(-0.4, 0.1) * S, Vector2(0.8, 0.75) * S), CREAM)
			for k in 3:
				cv.draw_line(c + Vector2(-0.28 + k * 0.28, -0.1) * S, c + Vector2(-0.28 + k * 0.28, 0.85) * S, INK, 1.0)
		"board":
			_ink_badge(cv, c, R)
			cv.draw_line(c + Vector2(-0.55, 0.2) * S, c + Vector2(-0.55, 0.95) * S, INK, 2.0)
			cv.draw_line(c + Vector2(0.55, 0.2) * S, c + Vector2(0.55, 0.95) * S, INK, 2.0)
			cv.draw_rect(Rect2(c + Vector2(-0.95, -0.8) * S, Vector2(1.9, 1.1) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.75, -0.62) * S, Vector2(0.6, 0.7) * S), CREAM)
			cv.draw_rect(Rect2(c + Vector2(0.1, -0.55) * S, Vector2(0.62, 0.7) * S), CREAM)
		"claw", "claw_big":
			var big: bool = id == "claw_big"
			cv.draw_circle(c + Vector2(0, 1.0), R + 1.0, Color(0, 0, 0, 0.3))
			cv.draw_circle(c, R, Color(0.38, 0.05, 0.05) if big else Color(0.13, 0.08, 0.07))
			cv.draw_arc(c, R - 1.0, 0.0, TAU, 28, Color(0.9, 0.25, 0.2) if big else Color(0.62, 0.16, 0.14), 1.6, true)
			for k in 3:
				var o := (k - 1) * 0.5
				cv.draw_colored_polygon(_pts(c, S, [Vector2(o - 0.42, -0.95), Vector2(o - 0.1, -0.95), Vector2(o + 0.4, 0.95), Vector2(o + 0.28, 0.95), Vector2(o - 0.3, -0.2)]), Color(0.95, 0.24, 0.18))
		"partner":                                              # the Tamer's partner: a green disc with a paw
			cv.draw_circle(c + Vector2(0, 1.0), R + 1.0, Color(0, 0, 0, 0.3))
			cv.draw_circle(c, R, Color(0.08, 0.22, 0.10))
			cv.draw_arc(c, R - 1.0, 0.0, TAU, 28, Color(0.45, 0.85, 0.40), 1.8, true)
			cv.draw_circle(c + Vector2(0, 0.28) * S, 0.5 * S, Color(0.6, 0.95, 0.5))
			for k in 4:
				cv.draw_circle(c + Vector2(-0.62 + k * 0.41, -0.42 - (0.2 if k == 1 or k == 2 else 0.0)) * S, 0.2 * S, Color(0.6, 0.95, 0.5))
		"quest":
			cv.draw_circle(c + Vector2(0, 1.2), R + 1.0, Color(0, 0, 0, 0.28))
			cv.draw_circle(c, R, Color(0.50, 0.34, 0.08))
			cv.draw_circle(c, R - 1.6, Color(0.92, 0.72, 0.26))
			cv.draw_arc(c, R - 3.4, 0.0, TAU, 28, Color(0.5, 0.34, 0.08, 0.6), 0.9, true)
			cv.draw_line(c + Vector2(0, -0.65) * S, c + Vector2(0, 0.2) * S, INK, 3.2)
			cv.draw_circle(c + Vector2(0, 0.65) * S, 1.9, INK)
		"ruins":
			_ink_badge(cv, c, R)
			cv.draw_rect(Rect2(c + Vector2(-0.82, -0.1) * S, Vector2(0.34, 0.95) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.17, -0.72) * S, Vector2(0.36, 1.57) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(0.48, 0.25) * S, Vector2(0.36, 0.6) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.95, 0.78) * S, Vector2(1.9, 0.18) * S), INK)
			cv.draw_rect(Rect2(c + Vector2(-0.27, -0.82) * S, Vector2(0.56, 0.14) * S), INK)
		"cave":
			_ink_badge(cv, c, R)
			cv.draw_colored_polygon(_pts(c, S, [Vector2(-1.0, 0.8), Vector2(-0.7, -0.2), Vector2(-0.2, -0.72), Vector2(0.4, -0.62), Vector2(0.9, 0.1), Vector2(1.0, 0.8)]), Color(0.52, 0.46, 0.40))
			cv.draw_polyline(_pts(c, S, [Vector2(-1.0, 0.8), Vector2(-0.7, -0.2), Vector2(-0.2, -0.72), Vector2(0.4, -0.62), Vector2(0.9, 0.1), Vector2(1.0, 0.8)]), INK, 1.4, true)
			cv.draw_circle(c + Vector2(0.05, 0.38) * S, 0.38 * S, INK)
			cv.draw_rect(Rect2(c + Vector2(-0.33, 0.38) * S, Vector2(0.76, 0.42) * S), INK)
		"den":                                                  # a ring of stakes round a fire
			_ink_badge(cv, c, R)
			for sx in [-0.66, -0.22, 0.22, 0.66]:
				cv.draw_colored_polygon(_pts(c, S, [Vector2(sx - 0.17, 0.85), Vector2(sx - 0.17, -0.05), Vector2(sx, -0.55), Vector2(sx + 0.17, -0.05), Vector2(sx + 0.17, 0.85)]), INK)
			cv.draw_circle(c + Vector2(0, 0.5) * S, 0.34 * S, Color(0.95, 0.5, 0.15))
			cv.draw_circle(c + Vector2(0, 0.58) * S, 0.18 * S, Color(1.0, 0.85, 0.3))
		"forest":
			_ink_badge(cv, c, R)
			cv.draw_rect(Rect2(c + Vector2(-0.1, 0.35) * S, Vector2(0.2, 0.6) * S), INK)
			cv.draw_circle(c + Vector2(0, -0.2) * S, 0.62 * S, Color(0.28, 0.42, 0.22))
			cv.draw_circle(c + Vector2(-0.4, 0.1) * S, 0.42 * S, Color(0.28, 0.42, 0.22))
			cv.draw_circle(c + Vector2(0.4, 0.1) * S, 0.42 * S, Color(0.28, 0.42, 0.22))
			cv.draw_arc(c + Vector2(0, -0.2) * S, 0.62 * S, PI * 0.9, PI * 2.1, 14, INK, 1.2, true)
		"coast":
			_ink_badge(cv, c, R)
			for row in 2:
				var pl := PackedVector2Array()
				for i in 9:
					pl.append(c + Vector2(-0.9 + i * 0.225, -0.25 + row * 0.55 + sin(i * 1.6) * 0.22) * S)
				cv.draw_polyline(pl, Color(0.16, 0.30, 0.42), 2.0, true)
		"arrow":                                                # the player: a cream arrowhead in ink, pointing up
			var tri := _pts(c, 12.0, [Vector2(0, -1.15), Vector2(0.8, 0.9), Vector2(0, 0.45), Vector2(-0.8, 0.9)])
			cv.draw_colored_polygon(_pts(c + Vector2(0, 1.2), 12.0, [Vector2(0, -1.15), Vector2(0.8, 0.9), Vector2(0, 0.45), Vector2(-0.8, 0.9)]), Color(0, 0, 0, 0.3))
			cv.draw_colored_polygon(tri, Color(0.80, 0.17, 0.12))
			tri.append(tri[0])
			cv.draw_polyline(tri, INK, 3.6, true)
			cv.draw_polyline(tri, CREAM, 1.4, true)
		"map":                                                  # the menu button's glyph: a rolled-out map
			cv.draw_rect(Rect2(c + Vector2(-1.0, -0.75) * S, Vector2(2.0, 1.5) * S), Color(0.97, 0.9, 0.7))
			cv.draw_rect(Rect2(c + Vector2(-1.0, -0.75) * S, Vector2(2.0, 1.5) * S), INK, false, 1.6)
			cv.draw_polyline(_pts(c, S, [Vector2(-0.6, 0.3), Vector2(-0.1, -0.3), Vector2(0.3, 0.2), Vector2(0.7, -0.4)]), Color(0.45, 0.28, 0.14), 1.6, true)
			cv.draw_line(c + Vector2(0.2, 0.3) * S, c + Vector2(0.55, 0.6) * S, WAX, 2.0)
			cv.draw_line(c + Vector2(0.55, 0.3) * S, c + Vector2(0.2, 0.6) * S, WAX, 2.0)
		"seal":                                                 # blank wax: the compass's N sits on it
			_wax(cv, c, R, WAX)
		"tick":                                                 # a small brass diamond for the other compass points
			cv.draw_colored_polygon(_pts(c, 7.0, [Vector2(0, -1), Vector2(0.7, 0), Vector2(0, 1), Vector2(-0.7, 0)]), BRASS)
			cv.draw_polyline(_pts(c, 7.0, [Vector2(0, -1), Vector2(0.7, 0), Vector2(0, 1), Vector2(-0.7, 0), Vector2(0, -1)]), LEATHER, 1.4, true)

func _ring(cv: Node2D, c: Vector2) -> void:                    # the minimap's leather rim with brass studs; the hole is the map
	var r_out := RING_PX * 0.5 - 1.0
	var w := 13.0
	cv.draw_arc(c, r_out - w * 0.5, 0.0, TAU, 160, LEATHER, w, true)
	cv.draw_arc(c, r_out - w * 0.5 + 2.5, 0.0, TAU, 160, Color(0.38, 0.25, 0.15), 3.0, true)
	cv.draw_arc(c, r_out - 0.6, 0.0, TAU, 160, Color(0.08, 0.05, 0.03), 1.8, true)
	cv.draw_arc(c, r_out - w + 0.8, 0.0, TAU, 160, BRASS, 2.2, true)
	cv.draw_arc(c, r_out - w - 0.4, 0.0, TAU, 160, Color(0.16, 0.10, 0.06, 0.8), 1.2, true)
	for i in 36:
		var a := TAU * i / 36.0
		var p := c + Vector2(cos(a), sin(a)) * (r_out - w * 0.5)
		cv.draw_circle(p, 2.1, Color(0.12, 0.07, 0.04))
		cv.draw_circle(p + Vector2(0, -0.3), 1.6, BRASS)
