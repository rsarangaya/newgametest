extends Node3D
# Buildings you can enter (after ComboTest's interior.js / game.js enterBuilding): the guild hall, the general store, the inn and
# the smithy round Aldwick's plaza, and the church on its mound, get a front door with a hanging sign. At the door, E enters: the screen fades, the outside
# world is hidden (and frozen: monsters, NPCs, the sun's shadows), and the player stands inside a furnished room with people who
# have jobs: sitting and chatting, serving, working the forge, walking between the shelves. E next to someone with something to
# say talks to them (speech bubbles); the innkeeper lets you rest (heal and save, 5 coins). The door inside (E) takes you back
# out in front of the building. The rooms are built once at start, far from the island (x 600+, y 80), hidden until used.
# The Adventurer's Guild desk (guild.gd: receptionist, crystal, registration) stands at the back of the guild hall.

const Guild := preload("res://scripts/guild.gd")
const Standee := preload("res://scripts/standee.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Shops := preload("res://scripts/shops.gd")
const Bully := preload("res://scripts/bully.gd")
const Church := preload("res://scripts/church.gd")
const Quests := preload("res://scripts/quests.gd")
const Sides := preload("res://scripts/sidequests.gd")
const Critters := preload("res://scripts/critters.gd")
const TalkView := preload("res://scripts/talkview.gd")
const World := preload("res://scripts/world.gd")
const Hall := preload("res://scripts/hall.gd")
const TEX := "res://assets/village/tex/"
const Level := preload("res://scripts/level.gd")           # where each building stands (Level.SPOTS) and its size (Level.HOUSES)
const BUILDINGS := [
	{"id": "guild", "name": "Adventurer's Guild", "kit": "house_hall", "room": Vector3(15, 5.4, 13)},
	{"id": "shop", "name": "Aldwick Goods", "kit": "house_shop", "room": Vector3(11, 4.2, 9)},
	{"id": "inn", "name": "The Sleeping Slime", "kit": "house_long", "room": Vector3(13, 4.4, 11)},
	{"id": "smithy", "name": "Ironhand Smithy", "kit": "house_timber", "room": Vector3(10, 4.4, 9)},
	{"id": "church", "name": "Church of the Dawn", "kit": "", "room": Vector3(12, 7.2, 16), "nave": true},      # not a kit house: its door is on the tower (_church_spot)
]
const REST_COST := 5
const MENU_LINE := "The hamburg steak? Our cook learned it from a strange traveller, years back."
const MENU := "TODAY\n\nRabbit stew\nBlack bread\nApple tart\nSmall ale\n\nHamburg steak (new!)"

var main: Node
var player: Node3D
var hud: Node
var sfx: Node
var guild: Node3D
var buildings: Array = []           # BUILDINGS with their door spots filled in
var rooms := {}                   # id -> {"node", "origin", "b", "door_out", "face_out", "people", "lights", "fx"}
var inside := ""                  # id of the room the player is in
var hidden: Array = []            # [node, visible, process_mode] of the outside world while inside
var busy := false                 # fading
var fade: ColorRect
var mats := {}
var t := 0.0
var hammer_t := 0.0

func setup(m: Node) -> void:
	main = m
	player = m.player
	hud = m.hud_node
	sfx = m.sfx_node
	var layer := CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	buildings = BUILDINGS.duplicate(true)
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		_front_door(b)
		_build_room(b, Vector3(600.0 + i * 45.0, 80.0, 600.0))

# ---------- outside: a door and a sign on each building ----------

func _front_door(b: Dictionary) -> void:
	var sp: Dictionary = Level.SPOTS[b.id] if Level.SPOTS.has(b.id) else _church_spot()
	var c: Vector3 = sp.pos
	var f := Vector3(sin(float(sp.yaw)), 0, cos(float(sp.yaw)))      # the front faces the square (or the main street)
	var l: float = Level.HOUSES[b.kit][1] if Level.HOUSES.has(b.kit) else float(sp.len)
	var face := Basis.looking_at(-f, Vector3.UP)                      # +Z out of the front wall
	var door := c + f * (l * 0.5 + 0.06)
	b["door_out"] = door
	b["face_out"] = f
	var n := Node3D.new()
	add_child(n)
	# The 8 m kit houses have their own doorway a metre to the side (no middle piece in a four-piece wall), so with ours there were two
	# doors, and ours cut across the window on the other side: wall both up with the same rubble stone, just behind our door.
	if Level.HOUSES.has(b.kit) and int(Level.HOUSES[b.kit][0]) == 8:
		var wall := _box(n, door + face.x * 0.35 + face.z * -0.02 + Vector3.UP * 1.33, Vector3(2.6, 2.68, 0.08), face, _mat("stone"), null)
		wall.name = "doorway_wall"
		# the window beside it has a frame that stands further out: a shallow stone pier over it
		_box(n, door + face.x * -1.27 + face.z * 0.09 + Vector3.UP * 1.33, Vector3(0.66, 2.68, 0.22), face, _mat("stone"), null)
	_box(n, door + Vector3.UP * 1.15, Vector3(1.5, 2.3, 0.12), face, _mat("wood_dark"), null)
	_box(n, door + Vector3.UP * 2.36, Vector3(1.8, 0.16, 0.2), face, _mat("wood"), null)
	for s in [-1.0, 1.0]:
		_box(n, door + face.x * s * 0.84 + Vector3.UP * 1.18, Vector3(0.16, 2.36, 0.2), face, _mat("wood"), null)
	_box(n, door + face.x * 0.5 + face.z * 0.08 + Vector3.UP * 1.1, Vector3(0.08, 0.08, 0.06), face, _mat("gold"), null)   # handle
	# a hanging sign on a bracket beside the door, and a lantern
	var sign_at := door + face.x * 1.6 + face.z * 0.55 + Vector3.UP * 2.75
	_box(n, door + face.x * 1.6 + face.z * 0.3 + Vector3.UP * 3.1, Vector3(0.08, 0.08, 0.65), face, _mat("iron"), null)
	_box(n, sign_at, Vector3(0.06, 0.62, 1.15), face, _mat("wood"), null)
	for s in [-1.0, 1.0]:
		var lab := _label(n, b.name, sign_at + face.x * s * 0.04, 30, Color(1.0, 0.86, 0.5))
		lab.basis = Basis.looking_at(face.x * -s, Vector3.UP)
		lab.width = 260
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box(n, door - face.x * 1.2 + face.z * 0.15 + Vector3.UP * 2.3, Vector3(0.22, 0.3, 0.22), face, _mat("lamp"), null)

# the church stands on a mound at World.CHURCH with its tower (4 m wide, 10 m from the middle) on the front: the door is on the tower, on the
# top of the stone doorstep (town.gd _church). "len" stands in for the kit house's length: the door is len / 2 in front of the middle.
func _church_spot() -> Dictionary:
	return {"pos": Vector3(World.CHURCH.x, World.height(World.CHURCH.x, World.CHURCH.y) + 0.2, World.CHURCH.y), "yaw": 0.0, "len": 20.0}

# ---------- inside ----------

func _mat(k: String) -> StandardMaterial3D:
	if mats.has(k):
		return mats[k]
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	var tex := {"wood": ["T_WoodTrim_BaseColor.png", Color(0.85, 0.7, 0.55), 0.6], "floor": ["T_WoodTrim_BaseColor.png", Color(0.75, 0.6, 0.45), 0.35],
		"plaster": ["T_Plaster_BaseColor.png", Color(1.0, 0.96, 0.9), 0.25], "stone": ["T_UnevenBrick_BaseColor.png", Color(0.95, 0.92, 0.88), 0.35],
		"brick": ["T_RedBrick_BaseColor.png", Color(1, 1, 1), 0.4]}
	if tex.has(k):
		var d: Array = tex[k]
		m.albedo_texture = load(TEX + d[0])
		m.albedo_color = d[1]
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * float(d[2])
	else:
		var cols := {"wood_dark": Color("4a3020"), "gold": Color("e0b050"), "iron": Color("3b3b40"), "cloth_blue": Color("2b3f7a"),
			"cloth_red": Color("8a2a2a"), "cloth_green": Color("2f6a3a"), "rug": Color("7a3b2a"), "barrel": Color("7a5232"), "steel": Color("b8bcc4"),
			"glass_r": Color("d94a4a"), "glass_b": Color("4a7ad9"), "glass_g": Color("4ad97a"), "glass_y": Color("e0c050"), "bread": Color("c08a4a"),
			"sack": Color("c8b48a"), "coal": Color("2a2422"), "white": Color("efe9dc")}
		m.albedo_color = cols.get(k, Color.MAGENTA)
		if k.begins_with("glass"):
			m.emission_enabled = true
			m.emission = m.albedo_color * 0.35
	if k == "lamp" or k == "fire" or k == "window" or k.begins_with("stain_"):
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = {"lamp": Color(1.0, 0.82, 0.45), "fire": Color(1.0, 0.5, 0.12), "window": Color(0.78, 0.88, 1.0),
			"stain_r": Color(0.86, 0.26, 0.26), "stain_b": Color(0.3, 0.5, 0.95), "stain_g": Color(0.3, 0.8, 0.46)}[k]
	elif k == "shaft":                                          # a slant of daylight: additive, fading along its length (the church's light shafts)
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.26))
		gr.set_color(1, Color(1, 1, 1, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = gr
		gt.width = 64
		gt.height = 4
		gt.fill_from = Vector2(0, 0.5)
		gt.fill_to = Vector2(1, 0.5)
		m.albedo_texture = gt
		m.albedo_color = Color(1.0, 0.86, 0.55)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats[k] = m
	return m

func _box(parent: Node3D, at: Vector3, size: Vector3, b: Basis, m: Material, body: StaticBody3D) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.transform = Transform3D(b, at)
	parent.add_child(mi)
	if body:
		var bs := BoxShape3D.new()
		bs.size = size
		var cs := CollisionShape3D.new()
		cs.shape = bs
		cs.transform = mi.transform
		body.add_child(cs)
	return mi

# A box merged into the room's one mesh for that material (_flush makes one MeshInstance3D a material): the church's pews, windows and candles
# cost a draw call a material, not a draw call a box. `solid` adds a collider.
func _bb(r: Dictionary, mat: String, at: Vector3, size: Vector3, b := Basis(), solid := false) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_bm(r, mat, bm, Transform3D(b, at))
	if solid:
		var bs := BoxShape3D.new()
		bs.size = size
		var cs := CollisionShape3D.new()
		cs.shape = bs
		cs.transform = Transform3D(b, at)
		r.body.add_child(cs)

func _bm(r: Dictionary, mat: String, mesh: Mesh, xf: Transform3D) -> void:
	var bat: Dictionary = r.bat
	if not bat.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		bat[mat] = st
	(bat[mat] as SurfaceTool).append_from(mesh, 0, xf)

func _flush(r: Dictionary) -> void:
	for mat in r.bat:
		var mi := MeshInstance3D.new()
		mi.mesh = (r.bat[mat] as SurfaceTool).commit()
		mi.material_override = _mat(str(mat))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.node.add_child(mi)
	r.bat = {}

func _cyl(parent: Node3D, at: Vector3, r: float, h: float, m: Material, body: StaticBody3D, seg := 12) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	if body:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		cs.position = at
		body.add_child(cs)

func _label(parent: Node3D, text: String, at: Vector3, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = col
	l.outline_size = 6
	l.position = at
	parent.add_child(l)
	return l

func _light(r: Dictionary, at: Vector3, col: Color, energy: float, rng: float, flicker := false) -> void:
	var o := OmniLight3D.new()
	o.light_color = col
	o.light_energy = energy
	o.omni_range = rng
	o.omni_attenuation = 0.8
	o.shadow_enabled = false
	o.position = at
	r.node.add_child(o)
	r.lights.append([o, energy, flicker])

func _person(r: Dictionary, model: String, at: Vector3, look: Vector3, clip := "", title := "", lines = [], solid := true, height := 0.93, race := "") -> Node3D:
	var s := Standee.new()
	r.node.add_child(s)
	s.setup(model, r.node.to_global(at), r.node.to_global(look), height, race)
	s.loop_clip = clip
	s.title = title
	s.lines = lines
	r.people.append(s)
	if solid:
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3
		cap.height = 1.6
		var cs := CollisionShape3D.new()
		cs.shape = cap
		cs.position = at + Vector3.UP * 0.8
		r.body.add_child(cs)
		s.set_meta("shape", cs)
	return s

func _walker(r: Dictionary, model: String, pts: Array, title := "", lines: Array = []) -> Node3D:
	var s := _person(r, model, pts[0], pts[1], "", title, lines, false)
	for p in pts:
		s.path.append(r.node.to_global(p))
	return s

func _table(r: Dictionary, at: Vector3, round := true) -> void:
	if round:
		_cyl(r.node, at + Vector3.UP * 0.74, 0.65, 0.06, _mat("wood"), r.body, 16)
	else:
		_box(r.node, at + Vector3.UP * 0.74, Vector3(1.6, 0.06, 0.9), Basis(), _mat("wood"), r.body)
	_cyl(r.node, at + Vector3.UP * 0.37, 0.08, 0.72, _mat("wood_dark"), null)
	_cyl(r.node, at + Vector3(0.15, 0.82, 0.1), 0.06, 0.12, _mat("barrel"), null)          # a mug
	_box(r.node, at + Vector3(-0.2, 0.79, -0.15), Vector3(0.3, 0.03, 0.22), Basis(), _mat("white"), null)

func _stool(r: Dictionary, at: Vector3) -> void:
	_cyl(r.node, at + Vector3.UP * 0.23, 0.22, 0.46, _mat("wood_dark"), null, 10)

func _seat(r: Dictionary, model: String, table: Vector3, ang: float, clip: String, lines) -> void:
	var at := table + Vector3(sin(ang), 0, cos(ang)) * 1.05
	_stool(r, at)
	_person(r, model, at, table, clip, "", lines)

func _shelf(r: Dictionary, at: Vector3, yaw: float, w: float, goods: Array) -> void:
	var b := Basis(Vector3.UP, yaw)
	_box(r.node, at + b * Vector3(0, 1.1, -0.2), Vector3(w, 2.2, 0.05), b, _mat("wood"), null)          # open shelving: a back, two sides, boards
	for e in [-1.0, 1.0]:
		_box(r.node, at + b * Vector3(e * (w * 0.5 - 0.03), 1.1, 0.03), Vector3(0.06, 2.2, 0.5), b, _mat("wood_dark"), null)
	var col := BoxShape3D.new()
	col.size = Vector3(w, 2.2, 0.5)
	var cs := CollisionShape3D.new()
	cs.shape = col
	cs.transform = Transform3D(b, at + b * Vector3(0, 1.1, 0.03))
	r.body.add_child(cs)
	for lv in 4:
		var y := 0.35 + lv * 0.5
		_box(r.node, at + b * Vector3(0, y - 0.03, 0.08), Vector3(w - 0.1, 0.04, 0.5), b, _mat("wood_dark"), null)
		var n := int(w / 0.32)
		for k in n:
			var g: String = goods[(k + lv) % goods.size()]
			var x := -w * 0.5 + 0.2 + k * (w - 0.3) / maxf(n - 1, 1)
			if g.begins_with("glass"):
				_cyl(r.node, at + b * Vector3(x, y + 0.11, 0.12), 0.06, 0.2, _mat(g), null, 6)
			else:
				_box(r.node, at + b * Vector3(x, y + 0.08, 0.12), Vector3(0.2, 0.16, 0.2), b, _mat(g), null)

func _barrel(r: Dictionary, at: Vector3) -> void:
	_cyl(r.node, at + Vector3.UP * 0.45, 0.35, 0.9, _mat("barrel"), r.body, 12)
	for y in [0.15, 0.75]:
		_cyl(r.node, at + Vector3.UP * y, 0.36, 0.05, _mat("iron"), null, 12)

func _build_room(b: Dictionary, origin: Vector3) -> void:
	var node := Node3D.new()
	add_child(node)
	node.global_position = origin
	var body := StaticBody3D.new()
	node.add_child(body)
	var r := {"node": node, "origin": origin, "b": b, "people": [], "lights": [], "body": body, "fx": []}
	rooms[b.id] = r
	var W: float = b.room.x
	var H: float = b.room.y
	var D: float = b.room.z
	var hw := W * 0.5
	var hd := D * 0.5
	var I := Basis()
	# shell: plank floor, plaster walls over a stone footing, timber posts and beams, a ceiling
	_box(node, Vector3(0, -0.1, 0), Vector3(W + 0.6, 0.2, D + 0.6), I, _mat("floor"), body)
	_box(node, Vector3(0, H + 0.1, 0), Vector3(W + 0.6, 0.2, D + 0.6), I, _mat("plaster"), body)
	for s in [-1.0, 1.0]:
		_box(node, Vector3(s * (hw + 0.15), H * 0.5, 0), Vector3(0.3, H, D), I, _mat("plaster"), body)
		_box(node, Vector3(0, H * 0.5, s * (hd + 0.15)), Vector3(W + 0.6, H, 0.3), I, _mat("plaster"), body)
		_box(node, Vector3(s * (hw - 0.02), 0.45, 0), Vector3(0.08, 0.9, D), I, _mat("stone"), null)
		_box(node, Vector3(0, 0.45, s * (hd - 0.02)), Vector3(W, 0.9, 0.08), I, _mat("stone"), null)
	for x in range(-int(hw), int(hw) + 1, 3):
		_box(node, Vector3(x, H - 0.15, 0), Vector3(0.25, 0.3, D), I, _mat("wood_dark"), null)
	for s in [-1.0, 1.0]:
		for z in [-hd + 0.12, hd - 0.12]:
			_box(node, Vector3(s * (hw - 0.12), H * 0.5, z), Vector3(0.25, H, 0.25), I, _mat("wood_dark"), null)
		for z in ([] if b.get("nave", false) else range(-int(hd) + 2, int(hd) - 1, 3)):      # daylight windows on the side walls (the nave has its own)
			_box(node, Vector3(s * (hw - 0.01), H * 0.55, z), Vector3(0.04, 1.2, 0.9), I, _mat("window"), null)
			_box(node, Vector3(s * (hw - 0.03), H * 0.55, z), Vector3(0.06, 1.3, 0.08), I, _mat("wood_dark"), null)
			_box(node, Vector3(s * (hw - 0.03), H * 0.55, z), Vector3(0.06, 0.08, 1.0), I, _mat("wood_dark"), null)
	# the way out: a closed plank door in the middle of the -Z wall (frame, planks, iron bands, a handle), with only a thread of
	# daylight under it
	var zd := -hd + 0.06
	_box(node, Vector3(0, 1.15, zd), Vector3(1.44, 2.3, 0.1), I, _mat("wood_dark"), null)
	for k in 5:
		_box(node, Vector3(-0.56 + k * 0.28, 1.13, zd + 0.06), Vector3(0.25, 2.2, 0.04), I, _mat("wood" if k % 2 == 0 else "floor"), null)
	for y in [0.45, 1.85]:
		_box(node, Vector3(0, y, zd + 0.09), Vector3(1.4, 0.13, 0.03), I, _mat("iron"), null)
		for sx in [-0.62, 0.62]:
			_box(node, Vector3(sx, y, zd + 0.11), Vector3(0.07, 0.07, 0.02), I, _mat("gold"), null)     # rivets
	for sx in [-0.8, 0.8]:                                              # posts and lintel
		_box(node, Vector3(sx, 1.2, zd + 0.02), Vector3(0.16, 2.4, 0.18), I, _mat("wood"), null)
	_box(node, Vector3(0, 2.4, zd + 0.02), Vector3(1.8, 0.2, 0.2), I, _mat("wood"), null)
	_box(node, Vector3(0.5, 1.05, zd + 0.1), Vector3(0.05, 0.28, 0.05), I, _mat("gold"), null)         # handle
	_box(node, Vector3(0.5, 1.05, zd + 0.12), Vector3(0.1, 0.1, 0.03), I, _mat("iron"), null)           # its plate
	_box(node, Vector3(0, 0.006, zd + 0.1), Vector3(1.3, 0.012, 0.12), I, _mat("lamp"), null)            # light under the door
	r["entry"] = Vector3(0, 0.05, -hd + 1.4)
	r["exit"] = Vector3(0, 0, -hd + 0.7)
	match b.id:
		"guild": _guild_hall(r, W, H, D)
		"shop": _shop(r, W, H, D)
		"inn": _inn(r, W, H, D)
		"smithy": _smithy(r, W, H, D)
		"church": _church(r, W, H, D)
	node.visible = false
	node.process_mode = Node.PROCESS_MODE_DISABLED

func _guild_hall(r: Dictionary, W: float, H: float, D: float) -> void:
	var hw := W * 0.5
	var hd := D * 0.5
	var n: Node3D = r.node
	var I := Basis()
	# guild banners on the side walls, a long rug from the door to the desk, a chandelier, a weapon rack, tables of adventurers
	for s in [-1.0, 1.0]:
		for z in [-1.5, 2.5]:
			_box(n, Vector3(s * (hw - 0.06), H - 1.6, z), Vector3(0.03, 2.2, 1.0), I, _mat("cloth_blue"), null)
			_box(n, Vector3(s * (hw - 0.08), H - 1.3, z), Vector3(0.03, 0.4, 0.4), I, _mat("gold"), null)
	_box(n, Vector3(0, 0.01, -0.5), Vector3(2.4, 0.02, D - 4.0), I, _mat("cloth_red"), null)
	_cyl(n, Vector3(0, H - 1.2, -0.5), 1.0, 0.08, _mat("iron"), null, 16)
	for k in 6:
		var a := k * TAU / 6.0
		_box(n, Vector3(cos(a) * 1.0, H - 1.05, -0.5 + sin(a)), Vector3(0.08, 0.2, 0.08), I, _mat("lamp"), null)
	_box(n, Vector3(0, H - 0.6, -0.5), Vector3(0.04, 1.2, 0.04), I, _mat("iron"), null)
	_light(r, Vector3(0, H - 1.4, -0.5), Color(1.0, 0.85, 0.6), 1.6, 11.0)
	_light(r, Vector3(0, H - 1.0, hd - 3.0), Color(1.0, 0.9, 0.75), 1.2, 9.0)
	_box(n, Vector3(-hw + 0.35, 1.0, -hd + 3.0), Vector3(0.25, 2.0, 2.2), I, _mat("wood_dark"), r.body)   # weapon rack
	for k in 4:
		_box(n, Vector3(-hw + 0.5, 1.15, -hd + 2.2 + k * 0.5), Vector3(0.05, 1.6, 0.1), Basis(Vector3.RIGHT, 0.1), _mat("steel"), null)
	_seat_table(r, Vector3(-3.6, 0, -2.2), ["folk_hunter", "folk_scout"],
		[_ranked(["The yeti up north? Level 10, they say. Don't even think about it.", "Slimes shrug off blunt hits. Use a blade on them."],
			["Another fresh Novice? Mind the slimes.", "Rank F, huh? Stay off the yeti's meadow."],
			["Rank E already? Not bad. The den toughens a person.", "Mind the yeti still. It's no goblin."]),
		_ranked(["Wolves hunt in packs. Rookies always forget that.", "I made rank E last week. That goblin den nearly had me."],
			["Wolves hunt in packs, kid. Bring a friend.", "Rookies like you last a week, tops. Prove me wrong."],
			["You cleared the den? Then you're no rookie. Good work.", "Wolves hunt in packs. You know that by now."])])
	_seat_table(r, Vector3(3.8, 0, -2.6), ["folk_ranger"],
		[_ranked(["The receptionist remembers everyone's grade. Scary, right?", "I'm saving up for a real bow."],
			["A Novice, eh? Everyone starts somewhere. Don't die.", "The receptionist remembers everyone's grade. Even yours."],
			["An Apprentice! The receptionist will have jobs for you.", "I'm saving up for a real bow. You, you've earned yours."])])
	# the desk, crystal, receptionist and onlookers (guild.gd), against the back wall
	guild = Guild.new()
	guild.top_level = true                                      # its props are placed in world coordinates
	n.add_child(guild)
	guild.setup(player, hud, sfx, main.menu.theme_, main.menu.font_head, n.to_global(Vector3(0, 0, hd)), Vector3(0, 0, 1))
	hud.modal = guild
	r.people.append(guild.onlookers[0])                        # Garrick: talkable once you have met him (veteran.gd)
	Hall.build(self, r)
	# Magister Orla, the archivist (M4.8a), by her shelf in the front left corner past the weapon rack, well clear of Garrick and the desk
	_shelf(r, Vector3(-hw + 1.6, 0, -hd + 0.3), 0.0, 2.0, ["cloth_red", "cloth_blue", "wood_dark", "cloth_red", "gold"])
	for k in 3:
		_box(n, Vector3(-hw + 0.45, 0.05 + 0.09 * k, -hd + 0.85), Vector3(0.34, 0.08, 0.26), Basis(Vector3.UP, 0.5 * k), _mat(["cloth_blue", "cloth_red", "wood_dark"][k]), null)
	var orla := _person(r, "folk_weaver", Vector3(-hw + 1.6, 0, -hd + 1.3), Vector3(-1.0, 0, -1.0), "", "Magister Orla", [])
	orla.set_meta("mentor", "orla")
	r["orla"] = orla

# lines by guild rank (M4.4a): F teases the novice, E respects the apprentice, `default` is for everyone else (and the unregistered)
func _ranked(default: Array, f: Array, e: Array) -> Dictionary:
	return {"default": default, "F": f, "E": e}

func _seat_table(r: Dictionary, at: Vector3, models: Array, lines: Array) -> void:
	_table(r, at)
	for i in models.size():
		_seat(r, models[i], at, PI * 0.5 + i * PI, "Sitting_Talking", lines[i] if i < lines.size() else [])
	if models.size() == 1:
		_stool(r, at + Vector3(sin(-PI * 0.5), 0, cos(-PI * 0.5)) * 1.05)

func _shop(r: Dictionary, W: float, H: float, D: float) -> void:
	var hw := W * 0.5
	var hd := D * 0.5
	var n: Node3D = r.node
	var I := Basis()
	# a counter across the back, shelves of potions and goods along the walls, barrels, sacks and crates
	_box(n, Vector3(0, 0.55, hd - 2.0), Vector3(4.2, 1.1, 0.8), I, _mat("wood"), r.body)
	_box(n, Vector3(0, 1.12, hd - 2.0), Vector3(4.4, 0.05, 0.95), I, _mat("wood_dark"), null)
	for k in 5:
		_cyl(n, Vector3(-1.6 + k * 0.4, 1.25, hd - 2.0), 0.07, 0.22, _mat(["glass_r", "glass_b", "glass_g", "glass_y", "glass_r"][k]), null, 6)
	_box(n, Vector3(1.4, 1.2, hd - 2.0), Vector3(0.4, 0.12, 0.3), I, _mat("gold"), null)   # scales
	_shelf(r, Vector3(0, 0, hd - 0.3), PI, W - 2.0, ["glass_r", "glass_b", "glass_g", "glass_y", "bread", "sack"])
	for s in [-1.0, 1.0]:
		_shelf(r, Vector3(s * (hw - 0.3), 0, 0.2), -s * PI * 0.5, D - 4.0, ["glass_r", "bread", "glass_b", "sack", "glass_g"] if s < 0 else ["sack", "bread", "glass_y", "iron"])
	_barrel(r, Vector3(-hw + 1.0, 0, -hd + 1.0))
	_barrel(r, Vector3(-hw + 1.8, 0, -hd + 0.9))
	_box(n, Vector3(hw - 1.0, 0.35, -hd + 1.0), Vector3(0.7, 0.7, 0.7), I, _mat("wood"), r.body)
	_box(n, Vector3(hw - 1.1, 1.0, -hd + 1.0), Vector3(0.55, 0.6, 0.55), Basis(Vector3.UP, 0.4), _mat("wood"), null)
	_box(n, Vector3(0, 0.01, 0.0), Vector3(3.0, 0.02, 2.2), I, _mat("rug"), null)
	_light(r, Vector3(0, H - 0.8, 0.0), Color(1.0, 0.88, 0.65), 1.5, 10.0)
	_light(r, Vector3(0, H - 0.8, hd - 2.0), Color(1.0, 0.88, 0.65), 0.9, 6.0)
	_box(n, Vector3(0, H - 0.6, 0.0), Vector3(0.3, 0.3, 0.3), I, _mat("lamp"), null)
	_person(r, "folk_farmer", Vector3(0.6, 0, hd - 1.2), Vector3(0, 0, -hd), "", Shops.SHOPS.aldwick_goods.keeper, Shops.line_set("aldwick_goods"))
	r.people[-1].set_meta("shop", "aldwick_goods")                    # E opens the shop window (shopview.gd)
	_walker(r, "folk_weaver", [Vector3(-hw + 1.6, 0, 1.5), Vector3(-hw + 1.6, 0, -1.2), Vector3(-1.0, 0, hd - 3.0), Vector3(hw - 1.6, 0, 0.5)],
		"the old lady", ["These prices! In my day a loaf was two coppers.", "Are you one of those adventurers? Do be careful, dear."]).body.gait = "elderly"

func _inn(r: Dictionary, W: float, H: float, D: float) -> void:
	var hw := W * 0.5
	var hd := D * 0.5
	var n: Node3D = r.node
	var I := Basis()
	# the bar down the right wall with bottles behind it, a fireplace at the back, round tables, a sign over the bar
	_box(n, Vector3(hw - 2.0, 0.55, 0.5), Vector3(0.8, 1.1, D - 5.0), I, _mat("wood"), r.body)
	_box(n, Vector3(hw - 2.0, 1.12, 0.5), Vector3(0.95, 0.05, D - 4.8), I, _mat("wood_dark"), null)
	_shelf(r, Vector3(hw - 0.3, 0, 0.5), -PI * 0.5, D - 5.0, ["glass_g", "glass_y", "barrel", "glass_r", "glass_b"])
	for k in 3:
		_stool(r, Vector3(hw - 3.0, 0, -1.2 + k * 1.3))
	var inn_sign := _label(n, "THE SLEEPING SLIME", Vector3(hw - 0.1, H - 0.7, 3.2), 60, Color(1.0, 0.86, 0.5))
	inn_sign.basis = Basis(Vector3.UP, -PI * 0.5)
	r["inn_sign"] = inn_sign
	# fireplace
	_box(n, Vector3(-1.0, 1.1, hd - 0.5), Vector3(2.6, 2.2, 0.9), I, _mat("stone"), r.body)
	_box(n, Vector3(-1.0, 0.55, hd - 0.96), Vector3(1.4, 1.0, 0.06), I, _mat("coal"), null)
	_box(n, Vector3(-1.0, 0.3, hd - 1.0), Vector3(1.0, 0.35, 0.05), I, _mat("fire"), null)
	_box(n, Vector3(-1.0, H * 0.5 + 1.1, hd - 0.4), Vector3(1.4, H - 2.2, 0.7), I, _mat("stone"), null)
	_light(r, Vector3(-1.0, 0.7, hd - 1.6), Color(1.0, 0.55, 0.2), 1.8, 7.0, true)
	_light(r, Vector3(-1.5, H - 0.9, -1.0), Color(1.0, 0.82, 0.55), 1.2, 10.0)
	_light(r, Vector3(hw - 2.0, H - 0.9, 0.5), Color(1.0, 0.82, 0.55), 0.9, 7.0)
	_box(n, Vector3(-1.0, 0.01, hd - 2.4), Vector3(2.6, 0.02, 1.6), I, _mat("rug"), null)
	_person(r, "folk_elder", Vector3(hw - 1.2, 0, 0.0), Vector3(hw - 4.0, 0, 0.0), "", "the innkeeper", [])
	r.people[-1].set_meta("rest", true)
	r["innkeeper"] = r.people[-1]
	_menu_board(r, Vector3(hw - 2.0, 2.3, -2.1), H)
	_person(r, "folk_labourer", Vector3(hw - 3.0, 0, 2.6), Vector3(hw - 2.0, 0, 2.6), "Consume", "the drinker",
		_ranked(["Another round! ...Put it on my tab.", "Adventuring's thirsty work. So I hear."],
			["A Novice at the bar? Drink milk, kid. The slimes are watching.", "Another round! ...Not for you, Novice."],
			["An Apprentice! Have one on me.", "Adventuring's thirsty work. You've earned the rest."]))
	_seat_table(r, Vector3(-3.6, 0, -1.6), ["folk_labourer", "folk_hunter"],
		[_ranked(["To the new adventurer! ...Whoever that is.", "The stew's good. Don't ask what's in it."],
			["To the new Novice! May the slimes be gentle.", "Careful, Novice. The stew bites back."],
			["To the Apprentice who cleared the den!", "The stew's on the house for den-slayers. Almost."]),
		_ranked(["They say the guild crystal cracked for someone today."],
			["Rank F? Hah. Come back when you have scars.", "They say the guild crystal cracked for someone today. Not you, Novice."],
			["Rank E, was it? The whole inn heard about the den.", "They say the guild crystal cracked for someone today."])])
	_seat_table(r, Vector3(-0.6, 0, 1.3), ["folk_farmer"],
		[_ranked(["Ten years of ledgers. Maybe I should become an adventurer."],
			["Ten years of ledgers. Even a Novice has a better story than me."],
			["Ten years of ledgers. An Apprentice! I'd faint at the den."])])
	_table(r, Vector3(-3.6, 0, 2.2))
	# Brann the Boulder (M4.4b, bully.gd): a big man at the bar end nearest the door; E talks to him (meta "bully"); a rank F newcomer is picked on
	_person(r, "folk_labourer", Vector3(hw - 2.3, 0, -hd + 2.0), Vector3(0, 0, -hd + 1.4), "", Bully.NAME, Bully.LINES, true, 0.93 * Bully.SIZE)
	r.people[-1].set_meta("bully", true)
	r["bully"] = r.people[-1]
	# Corwin, the old swordsman (M4.8a): in the front left corner, off the barmaid's round and clear of the tables; E opens his talk window
	var corwin := _person(r, "folk_farmer", Vector3(-hw + 1.7, 0, -hd + 1.7), Vector3(0, 0, -hd + 1.9), "", "Corwin", [], true, 0.93)
	corwin.set_meta("mentor", "corwin")
	r["corwin"] = corwin
	Critters.grey_hair(corwin)
	Critters.scabbard(corwin)
	_person(r, "folk_baker", Vector3(1.4, 0, hd - 2.0), Vector3(-1.0, 0, hd - 1.0), "Dance", "the dancer", ["La la la~ The fire's warm and the stew's hot!"])
	_walker(r, "folk_weaver", [Vector3(hw - 3.0, 0, 1.8), Vector3(-2.6, 0, -1.6), Vector3(-0.2, 0, 0.3), Vector3(-2.6, 0, 2.8)], "the barmaid",
		["Coming through!", "Rooms upstairs are for paying guests, love."])

# a chalk board with the day's dishes hung over the bar, by the innkeeper so you see who answers (the first hint of a traveller from far away)
func _menu_board(r: Dictionary, at: Vector3, H: float) -> void:
	var n: Node3D = r.node
	_box(n, at, Vector3(0.05, 1.4, 1.7), Basis(), _mat("wood"), null)
	r["menu_panel"] = _box(n, at + Vector3(-0.03, 0, 0), Vector3(0.02, 1.26, 1.56), Basis(), _mat("coal"), null)
	for s in [-0.7, 0.7]:                                            # the chains
		_box(n, at + Vector3(0, (H - at.y + 0.7) * 0.5, s), Vector3(0.03, H - at.y - 0.7, 0.03), Basis(), _mat("iron"), null)
	var lab := _label(n, MENU, at + Vector3(-0.055, 0, 0), 30, Color(0.95, 0.94, 0.88))
	lab.pixel_size = 0.0034                                          # the eight lines stay inside the panel
	lab.basis = Basis(Vector3.UP, -PI * 0.5)
	r["menu_label"] = lab
	r["menu"] = Vector3(at.x - 1.3, 0, at.z)

# The nave: a red carpet from the door to the altar on its two steps, rows of pews, tall stained windows down both sides with slants of light
# from them, a big window of coloured glass behind the altar, candles, banners and a hanging ring of flames. Everything but the people goes
# through the batcher (_bb), and the flames, the glass and the shafts are unshaded, so the room has two lights (the smithy's number) and a
# handful of draw calls.
func _church(r: Dictionary, W: float, H: float, D: float) -> void:
	var hw := W * 0.5
	var hd := D * 0.5
	var I := Basis()
	r["bat"] = {}
	for c in n_shell(r):                                              # the walls, floor, posts and door need not cast shadows: the ceiling alone keeps the sun out
		if (c as MeshInstance3D).position.y < H + 0.01:
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bb(r, "cloth_red", Vector3(0, 0.014, -0.8), Vector3(1.9, 0.028, 10.8))                       # the carpet, edged in gold
	for s in [-1.0, 1.0]:
		_bb(r, "gold", Vector3(s * 0.98, 0.016, -0.8), Vector3(0.07, 0.032, 10.8))
	# the altar: two steps, a stone block under a white cloth, a cross and candles, a candelabrum on each side
	_bb(r, "stone", Vector3(0, 0.08, hd - 2.0), Vector3(8.6, 0.16, 3.9))
	_bb(r, "stone", Vector3(0, 0.24, hd - 1.1), Vector3(4.8, 0.16, 2.1))
	_bb(r, "cloth_red", Vector3(0, 0.17, hd - 3.1), Vector3(2.0, 0.02, 1.7))                       # the carpet goes up both steps
	_bb(r, "cloth_red", Vector3(0, 0.33, hd - 1.8), Vector3(2.0, 0.02, 0.85))
	var ay := 0.32
	_bb(r, "stone", Vector3(0, ay + 0.5, hd - 0.9), Vector3(2.6, 1.0, 0.95), I, true)
	_bb(r, "white", Vector3(0, ay + 1.015, hd - 0.9), Vector3(2.9, 0.03, 1.15))
	_bb(r, "white", Vector3(0, ay + 0.72, hd - 1.39), Vector3(1.9, 0.92, 0.02))
	_bb(r, "gold", Vector3(0, ay + 0.8, hd - 1.41), Vector3(0.12, 0.7, 0.02))
	_bb(r, "gold", Vector3(0, ay + 0.95, hd - 1.41), Vector3(0.56, 0.1, 0.02))
	_bb(r, "gold", Vector3(0, ay + 1.45, hd - 0.9), Vector3(0.1, 0.85, 0.06))                      # the cross
	_bb(r, "gold", Vector3(0, ay + 1.62, hd - 0.9), Vector3(0.46, 0.1, 0.06))
	for x in [-1.05, -0.7, 0.7, 1.05]:
		_candle(r, Vector3(x, ay + 1.03, hd - 0.9), 0.3)
	for s in [-1.0, 1.0]:                                                                           # candelabra: a pole with three candles
		var cx: float = s * 2.6
		_bb(r, "gold", Vector3(cx, 0.19, hd - 1.9), Vector3(0.44, 0.06, 0.44), I, true)
		_bb(r, "gold", Vector3(cx, 0.9, hd - 1.9), Vector3(0.07, 1.4, 0.07))
		_bb(r, "gold", Vector3(cx, 1.6, hd - 1.9), Vector3(0.78, 0.05, 0.05))
		for dx in [-0.34, 0.0, 0.34]:
			_candle(r, Vector3(cx + dx, 1.625, hd - 1.9), 0.28)
	# the window of coloured glass behind the altar: a dark frame, lead lines and panes (unshaded: it glows)
	var wy := 4.3
	_bb(r, "wood_dark", Vector3(0, wy, hd - 0.04), Vector3(3.8, 5.1, 0.06))
	_bb(r, "lamp", Vector3(0, wy, hd - 0.075), Vector3(3.5, 4.8, 0.02))
	var pane := [["stain_b", "stain_g", "stain_b"], ["stain_r", "lamp", "stain_r"], ["stain_g", "stain_b", "stain_g"], ["lamp", "stain_r", "lamp"]]
	for row in 4:
		for col in 3:
			_bb(r, pane[row][col], Vector3((col - 1) * 1.1, wy + 1.8 - row * 1.2, hd - 0.09), Vector3(0.96, 1.04, 0.02))
	for k in 4:
		_bb(r, "wood_dark", Vector3(-1.65 + k * 1.1, wy, hd - 0.1), Vector3(0.07, 4.8, 0.03))
	for k in 5:
		_bb(r, "wood_dark", Vector3(0, wy + 2.4 - k * 1.2, hd - 0.1), Vector3(3.5, 0.07, 0.03))
	# pews: four rows each side of the aisle (a seat, a back, a rail, two ends), solid
	for s in [-1.0, 1.0]:
		for z in [-4.4, -2.8, -1.2, 0.4]:
			var cx: float = s * 3.05
			_bb(r, "wood", Vector3(cx, 0.425, z), Vector3(3.1, 0.07, 0.48))
			_bb(r, "wood", Vector3(cx, 0.8, z - 0.26), Vector3(3.1, 0.62, 0.07))
			_bb(r, "wood_dark", Vector3(cx, 1.13, z - 0.26), Vector3(3.14, 0.05, 0.12))
			for e in [-1.0, 1.0]:
				_bb(r, "wood_dark", Vector3(cx + e * 1.52, 0.5, z - 0.04), Vector3(0.09, 1.0, 0.62))
			_bb(r, "wood_dark", Vector3(cx, 0.1, z + 0.52), Vector3(2.9, 0.2, 0.22))                  # the kneeler
			var shp := BoxShape3D.new()
			shp.size = Vector3(3.1, 1.1, 0.8)
			var cs := CollisionShape3D.new()
			cs.shape = shp
			cs.position = Vector3(cx, 0.55, z - 0.05)
			r.body.add_child(cs)
	# the side walls: three tall windows each (a lead frame round three panes), a banner between them, and a slant of light from the first two
	for s in [-1.0, 1.0]:
		for z in [-4.4, -0.4, 3.6]:
			var x: float = s * (hw - 0.04)
			_bb(r, "wood_dark", Vector3(x, 3.75, z), Vector3(0.06, 3.5, 1.3))
			for k in 3:
				_bb(r, ["stain_b", "lamp", "stain_r"][(k + int(z + 5.0)) % 3], Vector3(s * (hw - 0.065), 2.75 + k * 1.1, z), Vector3(0.02, 1.0, 1.0))
			for k in 4:
				_bb(r, "wood_dark", Vector3(s * (hw - 0.08), 2.2 + k * 1.1, z), Vector3(0.03, 0.07, 1.2))
			for e in [-0.5, 0.0, 0.5]:
				_bb(r, "wood_dark", Vector3(s * (hw - 0.08), 3.75, z + e), Vector3(0.03, 3.3, 0.07))
		for z in [-2.4, 1.6]:
			_bb(r, "cloth_blue", Vector3(s * (hw - 0.06), 3.9, z), Vector3(0.03, 2.8, 0.8))
			_bb(r, "gold", Vector3(s * (hw - 0.08), 5.2, z), Vector3(0.04, 0.1, 0.9))
			_bb(r, "gold", Vector3(s * (hw - 0.08), 3.9, z), Vector3(0.04, 0.5, 0.12))
		for z in [-4.4, -0.4]:                                                                      # a slant of light from the window to the floor
			var dir := Vector3(-s * cos(deg_to_rad(50.0)), -sin(deg_to_rad(50.0)), 0.0)
			var qm := QuadMesh.new()
			qm.size = Vector2(4.6, 1.0)
			var yb := Vector3(0, 0, 1)
			_bm(r, "shaft", qm, Transform3D(Basis(dir, yb, dir.cross(yb)), Vector3(s * (hw - 0.1), 3.7, z) + dir * 2.3))
	# a ring of flames hung over the aisle
	var ch := Vector3(0, H - 1.7, -1.6)
	_bb(r, "wood_dark", ch + Vector3(0, 1.0, 0), Vector3(0.05, 2.0, 0.05))
	for k in 8:
		var a := k * TAU / 8.0
		var p := ch + Vector3(cos(a) * 0.9, 0, sin(a) * 0.9)
		_bb(r, "wood_dark", ch + Vector3(cos(a + TAU / 16.0) * 0.9, 0, sin(a + TAU / 16.0) * 0.9), Vector3(0.72, 0.05, 0.06), Basis(Vector3.UP, -(a + TAU / 16.0) - PI * 0.5))
		_candle(r, p + Vector3(0, 0.15, 0), 0.22)
	# the offering chest by the door, a stone font on the other side
	_bb(r, "wood_dark", Vector3(-hw + 0.8, 0.32, -hd + 1.0), Vector3(0.9, 0.64, 0.5), I, true)
	_bb(r, "gold", Vector3(-hw + 0.8, 0.67, -hd + 1.0), Vector3(0.94, 0.05, 0.54))
	_bb(r, "gold", Vector3(-hw + 0.8, 0.4, -hd + 1.26), Vector3(0.1, 0.16, 0.03))
	_bb(r, "stone", Vector3(hw - 0.9, 0.5, -hd + 1.2), Vector3(0.36, 1.0, 0.36), I, true)
	_bb(r, "stone", Vector3(hw - 0.9, 1.03, -hd + 1.2), Vector3(0.7, 0.12, 0.7))
	_bb(r, "stain_b", Vector3(hw - 0.9, 1.1, -hd + 1.2), Vector3(0.56, 0.03, 0.56))
	_flush(r)
	# two lights: the glow behind the altar (warm), and the nave's (paler); the candles and the glass are unshaded
	_light(r, Vector3(0, 4.2, hd - 2.2), Color(1.0, 0.8, 0.48), 2.0, 11.0, true)
	_light(r, Vector3(0, H - 1.2, -1.0), Color(1.0, 0.92, 0.78), 1.3, 14.0)
	# the priest at the altar and two townsfolk praying: one in a pew, one kneeling on the step (a person costs about 18 draw calls: with a third the
	# room would cost more than the smithy)
	_person(r, "folk_elder", Vector3(0, 0.16, hd - 3.3), Vector3(0, 0, -hd), "", Church.CHURCH.keeper, Church.CHURCH.lines)
	r.people[-1].set_meta("church", true)                              # E opens the priest's window (churchview.gd)
	_pew_sitter(r, "folk_weaver", Vector3(-2.4, 0, -2.8), ["...and keep my brother safe on the road. Amen.", "Shh. I am in the middle of a prayer.", "The priest mends wounds for free, if you are new to the road."])
	_person(r, "folk_baker", Vector3(-1.5, 0.16, hd - 3.7), Vector3(-1.5, 0, hd), "Fixing_Kneeling", "a penitent", ["I came to ask for a second chance. Everyone should get one.", "Did you know the priest can return a stat blessing? Just once for free."])
	# M4.8b: Sister Maren, the Acolyte's mentor, at the front right of the nave, past the last pew and clear of the altar steps and Father Anselm
	var maren := _person(r, "folk_weaver", Vector3(3.9, 0, 2.6), Vector3(0.4, 0, -0.6), "", "Sister Maren", [], true, 0.93)
	maren.set_meta("mentor", "maren")
	Critters.veil(maren)
	r["maren"] = maren
	# and Ysolde, at the front left, once you broke the charm (hidden till then: no title, no collider)
	var ysolde := _person(r, "folk_scout", Vector3(-3.9, 0, 2.6), Vector3(-0.4, 0, -0.6), "", "", [], true, 0.9)
	ysolde.set_meta("mentor", "ysolde")                                  # a talk window: it frames her clear of you
	Critters.pilgrim(ysolde)
	r["ysolde"] = ysolde
	_sync_church()

# Ysolde is in the nave only after you broke her charm and the trial is done
var church_rev := -1
func _sync_church() -> void:
	church_rev = player.quest_rev
	if not rooms.has("church") or not (rooms.church as Dictionary).has("ysolde"):
		return
	var y: Node3D = rooms.church.ysolde
	var on := Quests.times_done(player.quests, "pilgrim_trial") > 0 and Quests.choice(player.quests, "pilgrim_trial.charm") == "break"
	y.visible = on
	y.title = "Ysolde" if on else ""
	(y.get_meta("shape") as CollisionShape3D).disabled = not on

func n_shell(r: Dictionary) -> Array:
	var out: Array = []
	for c in (r.node as Node3D).get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out

# a candle: wax and a flame on top (batched); `h` is its height
func _candle(r: Dictionary, at: Vector3, h: float) -> void:
	_bb(r, "white", at + Vector3(0, h * 0.5, 0), Vector3(0.07, h, 0.07))
	_bb(r, "lamp", at + Vector3(0, h + 0.05, 0), Vector3(0.05, 0.1, 0.05))

# a townsperson sitting on a pew, facing the altar
func _pew_sitter(r: Dictionary, model: String, at: Vector3, lines: Array) -> void:
	_person(r, model, at, at + Vector3(0, 0, 5.0), "Sitting_Idle", "a parishioner", lines, false)

func _smithy(r: Dictionary, W: float, H: float, D: float) -> void:
	var hw := W * 0.5
	var hd := D * 0.5
	var n: Node3D = r.node
	var I := Basis()
	# the forge in the back corner with glowing coals and a hood, an anvil, racks of blades, a quench barrel
	var fg := Vector3(-hw + 1.6, 0, hd - 1.4)
	_box(n, fg + Vector3.UP * 0.5, Vector3(2.0, 1.0, 1.6), I, _mat("brick"), r.body)
	_box(n, fg + Vector3.UP * 1.03, Vector3(1.4, 0.06, 1.0), I, _mat("fire"), null)
	_box(n, fg + Vector3.UP * 2.4, Vector3(2.2, 0.6, 1.8), I, _mat("iron"), null)
	_box(n, fg + Vector3.UP * (2.7 + (H - 2.7) * 0.5), Vector3(0.7, H - 2.7, 0.7), I, _mat("brick"), null)
	_light(r, fg + Vector3(0.6, 1.4, -0.8), Color(1.0, 0.45, 0.15), 2.2, 8.0, true)
	_light(r, Vector3(1.5, H - 0.8, -0.5), Color(1.0, 0.85, 0.65), 1.0, 9.0)
	var anv := Vector3(0.8, 0, 1.0)
	_box(n, anv + Vector3.UP * 0.3, Vector3(0.45, 0.6, 0.35), I, _mat("wood_dark"), r.body)
	_box(n, anv + Vector3.UP * 0.7, Vector3(0.75, 0.22, 0.3), I, _mat("iron"), null)
	_box(n, anv + Vector3(0.45, 0.72, 0), Vector3(0.25, 0.1, 0.15), I, _mat("iron"), null)
	r["anvil"] = n.to_global(anv + Vector3.UP * 0.85)
	var sp := CPUParticles3D.new()
	sp.emitting = false
	sp.one_shot = true
	sp.amount = 24
	sp.lifetime = 0.5
	sp.explosiveness = 1.0
	sp.direction = Vector3.UP
	sp.spread = 70.0
	sp.initial_velocity_min = 2.0
	sp.initial_velocity_max = 4.0
	sp.gravity = Vector3(0, -9.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.02
	sm.height = 0.04
	sm.material = _mat("fire")
	sp.mesh = sm
	sp.position = anv + Vector3.UP * 0.85
	n.add_child(sp)
	r["sparks"] = sp
	for s in [-1.0, 1.0]:                                             # racks of blades on the side wall
		var rk := Vector3(hw - 0.25, 0, s * 2.0)
		_box(n, rk + Vector3.UP * 1.3, Vector3(0.12, 1.8, 1.8), I, _mat("wood_dark"), r.body)
		for k in 5:
			_box(n, rk + Vector3(-0.12, 1.3, -0.7 + k * 0.35), Vector3(0.04, 1.3, 0.09), I, _mat("steel"), null)
			_box(n, rk + Vector3(-0.12, 0.62, -0.7 + k * 0.35), Vector3(0.06, 0.08, 0.28), I, _mat("gold"), null)
	_barrel(r, Vector3(-hw + 3.4, 0, hd - 1.2))
	_box(n, Vector3(-hw + 0.8, 0.4, -1.0), Vector3(1.0, 0.8, 2.4), I, _mat("wood"), r.body)   # workbench
	for k in 3:
		_box(n, Vector3(-hw + 0.8, 0.84, -1.8 + k * 0.7), Vector3(0.5, 0.08, 0.14), I, _mat("steel"), null)
	_person(r, "folk_labourer", anv + Vector3(-0.85, 0, -0.1), anv, "", Shops.SHOPS.ironhand_smithy.keeper, Shops.SHOPS.ironhand_smithy.lines)
	r["smith"] = r.people[-1]
	r.smith.set_meta("shop", "ironhand_smithy")
	r.smith.loop_clip = "TreeChopping"                     # the chopping swing makes a good hammer stroke (UAL2)
	r.smith.weapon_model = "hammer_small"
	r.smith.combat = true
	_person(r, "folk_farmer", fg + Vector3(1.4, 0, -0.5), fg, "Push", "the apprentice", ["Pumping these bellows all day... my arms!"])
	# M4.7a: Tomas, filing blades at the workbench ("A Letter for Tomas")
	_person(r, "folk_hunter", Vector3(-hw + 1.75, 0, -1.0), Vector3(-hw, 0, -1.0), "Idle", "Tomas", Sides.PEOPLE.tomas.lines, true, 0.91)
	r.people[-1].set_meta("side", "tomas")

# ---------- entering and leaving ----------

func _process(dt: float) -> void:
	if player == null:
		return
	t += dt
	if inside == "":
		if main.brawling():                                           # no door while a fight in the street runs
			return
		for b in buildings:                                           # at a front door
			var d: Vector3 = b.door_out
			if Vector2(player.global_position.x - d.x, player.global_position.z - d.z).length() < 1.8 and absf(player.global_position.y - d.y) < 2.0:
				hud.offer("%s  Enter %s" % [_key(), b.name])
				if Input.is_action_just_pressed("interact") and not busy and not hud.ui_open():
					enter(b.id)
				break
		return
	var r: Dictionary = rooms[inside]
	if player.global_position.distance_to(r.origin) > 70.0:          # teleported away (respawn): just give the world back
		_show_world()
		_close_room()
		return
	for c in main.get_children():                                     # monsters respawning outside while we are in here
		if c is Node3D and c.visible and not _keep(c):
			hidden.append([c, true, c.process_mode])
			c.visible = false
			c.process_mode = Node.PROCESS_MODE_DISABLED
	for l in r.lights:                                                # fires flicker
		if l[2]:
			(l[0] as OmniLight3D).light_energy = l[1] * (0.85 + 0.15 * sin(t * 13.0) * sin(t * 7.3 + 1.0))
	if inside == "church" and player.quest_rev != church_rev:
		_sync_church()
	if r.has("chatter"):                                              # the hall talks among itself
		Hall.tick(r, player, dt)
	if r.has("smith"):                                                # the smith hammers away
		hammer_t -= dt
		if hammer_t <= 0.0 and r.smith.say_t <= 0.0:
			hammer_t = 0.97                                   # one stroke of the looping clip
			get_tree().create_timer(0.42).timeout.connect(func():
				if inside == "smithy":
					(r.sparks as CPUParticles3D).restart()
					_snd("clang", -10.0, randf_range(0.9, 1.1)))
	if busy or hud.ui_open() or (guild and (guild._near() or guild.scene_on() or (inside == "guild" and guild._at_board()))) or hud.shop_closed_at == Engine.get_process_frames():
		return
	var lp: Vector3 = r.node.to_local(player.global_position)
	if Vector2(lp.x - r.exit.x, lp.z - r.exit.z).length() < 1.3:
		hud.offer("%s  Leave" % _key())
		if Input.is_action_just_pressed("interact"):
			leave()
		return
	var best: Node3D = null
	var bd := 2.2
	for s in r.people:
		if s.title == "":
			continue
		var d: float = Vector2(s.global_position.x - player.global_position.x, s.global_position.z - player.global_position.z).length()
		if d < bd:
			bd = d
			best = s
	if r.has("menu"):                                              # M4.7a: the inn's menu board, unless a person is nearer
		var md := Vector2(lp.x - r.menu.x, lp.z - r.menu.z).length()
		if md < 1.3 and md < bd - 0.6:                  # the bar is shared: someone you are about as near to keeps the key
			hud.offer("%s  Read the menu board" % _key())
			if Input.is_action_just_pressed("interact"):
				hud.say_note("The innkeeper", MENU_LINE, (r.menu_panel as Node3D).global_position, r.innkeeper)
			return
	if best:
		hud.offer("%s  Talk to %s" % [_key(), best.title])
		if Input.is_action_just_pressed("interact"):
			_talk(best)

# the flourish after an upgrade at the smith (shopview.gd): the forge throws sparks and the anvil rings
func forge_strike() -> void:
	if inside == "smithy" and rooms.has("smithy") and (rooms.smithy as Dictionary).has("sparks"):
		(rooms.smithy.sparks as CPUParticles3D).restart()
	_snd("clang", -3.0, 0.85)

func _talk(s: Node3D) -> void:
	var to: Vector3 = s.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	player.play.talks += 1
	if s.has_meta("mentor"):
		hud.open_talk(str(s.get_meta("mentor")), s)                # M4.8a: the class quests' people
		return
	if s.has_meta("side") and (Quests.is_active(player.quests, "letter") or Quests.times_done(player.quests, "letter") > 0):
		hud.open_talk(str(s.get_meta("side")), s)                  # M4.7a: the talk window while his letter is in play
		return
	if s.has_meta("church") and Quests.waiting(player.quests, "priest"):
		hud.open_talk("priest", s)                                 # M4.7b: the Weeping Well has something to ask him
		return
	player.quest_talk(str(s.title))
	var rk := str(player.guild.get("rank", ""))
	if s.has_meta("rest"):
		_rest(s)
		return
	if s.has_meta("bully"):                                         # Brann: taunts a rank F newcomer, then the brawl outside (bully.gd)
		main.bully_node.talk(s)
		return
	if s.has_meta("church"):                                        # the priest's window: healing, and returning your blessings
		var greet: String = str(s.lines[s.line_i % s.lines.size()])
		var kept: String = TalkView.after_line(player, "priest")     # M4.7b: how he takes what you did at the well
		if kept != "":
			s.speak(kept, 4.5)
			greet = kept
		else:
			s.talk()
		hud.open_church(greet)
		return
	if s.has_meta("shop"):                                          # the shopkeeper and the smith open their window with the next greeting
		var ls: Array = s.lines_for(rk)
		var greet: String = str(ls[s.line_i % ls.size()])
		s.talk(rk)
		hud.open_shop(str(s.get_meta("shop")), greet)
		return
	s.talk(rk, player.quests)

func _rest(s: Node3D) -> void:
	if player.money < REST_COST:
		s.speak("A room's %d gold a night, love. Come back when you've got it." % REST_COST, 4.0)
		return
	if player.stats.hp >= player.stats.max_hp() - 0.5 and player.stats.mp >= player.stats.max_mp() - 0.5:
		s.speak("You look fresh as a daisy! I'll save you a bed for later.", 3.5)
	busy = true
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.5)
	tw.tween_interval(0.6)
	tw.tween_callback(func():
		player.money -= REST_COST
		player.stats.full()
		player.cheat_used = false                                # Second Wind is back
		Quests.refresh(player)                                   # a night's rest: new contracts on the guild board (before the save, so it keeps them)
		var ok: bool = SaveGame.save(player)
		player.system("Rested at The Sleeping Slime (-%d gold): HP and MP restored" % REST_COST)
		if ok:
			player.system("Game saved")
		s.speak("Sleep well? Breakfast is on the house.", 3.5))
	tw.tween_property(fade, "color:a", 0.0, 0.5)
	tw.tween_callback(func(): busy = false)

func _keep(c: Node) -> bool:
	return c == player or c == main.rig_node or c == main.cam_node or c == self

func enter(id: String) -> void:
	if busy or inside != "" or main.brawling():
		return
	busy = true
	_snd("door", -4.0)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.22)
	tw.tween_callback(func():
		var r: Dictionary = rooms[id]
		if id == "church":
			_sync_church()
		player.end_ally()                                    # an ally does not come in
		hidden.clear()
		for c in main.get_children():
			if c is Node3D and not _keep(c):
				hidden.append([c, c.visible, c.process_mode])
				c.visible = false
				c.process_mode = Node.PROCESS_MODE_DISABLED
		r.node.visible = true
		r.node.process_mode = Node.PROCESS_MODE_INHERIT
		inside = id
		var b: Dictionary = r.b
		var f: Vector3 = b.face_out
		player.outside_spot = b.door_out + f * 1.2 + Vector3.UP * 0.1
		player.outside_yaw = atan2(-f.x, -f.z)
		_place(r.node.to_global(r.entry), PI)                        # facing into the room (+Z)
		hud.map.visible = false
		player.system(b.name)
		if id == "guild":
			Quests.flag(player, "guild_enter")
		if id == "inn":
			main.bully_node.visit())                                 # Brann calls out to a rank F newcomer
	tw.tween_property(fade, "color:a", 0.0, 0.3)
	tw.tween_callback(func(): busy = false)

# leave, then `then` runs (inside the black, the world shown again and the player placed): the brawl starts from here (bully.gd)
func leave(then := Callable()) -> void:
	if busy or inside == "":
		return
	busy = true
	_snd("door", -4.0)
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.22)
	tw.tween_callback(func():
		var spot: Vector3 = player.outside_spot
		var yaw: float = player.outside_yaw
		_close_room()
		_show_world()
		_place(spot, yaw)
		player.partner_rejoin()                                     # the partner waited outside: it stands beside you again
		if then.is_valid():
			then.call())
	tw.tween_property(fade, "color:a", 0.0, 0.3)
	tw.tween_callback(func(): busy = false)

# a short black-out with `mid` run at the darkest moment (bully.gd: Brann goes back into the inn)
func fade_beat(mid: Callable) -> void:
	if busy:
		mid.call()
		return
	busy = true
	var tw := create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.3)
	tw.tween_callback(mid)
	tw.tween_interval(0.25)
	tw.tween_property(fade, "color:a", 0.0, 0.3)
	tw.tween_callback(func(): busy = false)

func _close_room() -> void:
	if inside == "":
		return
	var r: Dictionary = rooms[inside]
	if guild and guild.is_open():
		guild.close()
	if guild and inside == "guild":
		guild.veteran.reset()
	if hud.shop_open:
		hud.close_shop()
	hud.close_talk()
	r.node.visible = false
	r.node.process_mode = Node.PROCESS_MODE_DISABLED
	inside = ""
	player.outside_spot = null

func _show_world() -> void:
	for h in hidden:
		if is_instance_valid(h[0]):
			h[0].visible = h[1]
			h[0].process_mode = h[2]
	hidden.clear()
	hud.map.visible = true

func _place(at: Vector3, yaw: float) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.prev_pos = at
	player.cur_pos = at
	player.yaw = yaw
	player.pitch = -0.15
	player.lock_target = null

func _key() -> String:
	for e in InputMap.action_get_events("interact"):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return "E"

func _snd(n: String, db := 0.0, pitch := 1.0) -> void:
	if sfx:
		sfx.play(n, db, pitch)
