extends Node3D
# The Meadowlands: rolling hills with a river, a lake and a coast (world.gd holds the height field and the roads), the walled town of
# Aldwick (town.gd) and the country round it, farms, ruins, a cave and the forest edge (outskirts.gd). This file makes the terrain mesh and
# collider, the water, and the helpers the other two build with: merged boxes and cylinders (one mesh per material and 80 m chunk, one
# static body for all collision), merged kit models, and the scattered nature (MultiMesh).

const Toon := preload("res://scripts/toon.gd")
const World := preload("res://scripts/world.gd")
const Props := preload("res://scripts/props.gd")
const Settings := preload("res://scripts/settings.gd")
const Town := preload("res://scripts/town.gd")
const Outskirts := preload("res://scripts/outskirts.gd")

const GRASS := Color("86c95e")
const GRASS2 := Color("69b453")
const STONE := Color("d8c29e")
const STONE2 := Color("c2a77f")
const WALL := Color("efe2c8")
const WOOD := Color("7b4a33")
const WOOD2 := Color("5a3826")
const WINDOW := Color("3c5d9e")
const ROOFS := [Color("d0483f"), Color("3f95a0"), Color("3d4f86"), Color("e08a3a")]
const MOUNT := Color("8ea6d3")
const SNOW := Color("f4f6ff")
const CASTLE := Color("ece4d6")
const CASTLE_ROOF := Color("4061b3")
const SAND := Color("f1dfae")
const SAND2 := Color("e3cc95")
const ROCK := Color("a79a8e")
const ROCK2 := Color("8f8478")
const DIRT := Color("c9a874")
const SEA_Y := World.SEA_Y
const WATER_SHADER := preload("res://shaders/water.gdshader")
const STONE_TEX := preload("res://assets/village/tex/T_UnevenBrick_BaseColor.png")
const COBBLE_TEX := preload("res://assets/village/tex/T_Brick_BaseColor.png")
# stone blocks in world space (the town wall, the ruins, the bridge): the kit's uneven brick on any shape
const STONE_OPTS := {"use_tri": true, "tri_tex": STONE_TEX, "tri_scale": 0.62}
const CARVED := Color("fff4e4")
const NAT := "res://assets/nature/"
const VILLAGE := "res://assets/village/"
const TOWN := "res://assets/town/"
# kit houses: footprint width (x), length (z), storeys; the front (door) faces +z
const HOUSES := {"house_cottage": [4, 6, 1], "house_small": [4, 4, 1], "house_timber": [6, 8, 2], "house_plaster2": [6, 6, 2],
	"house_long": [6, 10, 2], "house_hall": [8, 12, 3], "house_shop": [8, 10, 2],
	"house_balcony": [6, 8, 2], "house_manor": [8, 10, 2], "house_cottage2": [4, 6, 1], "barn": [8, 12, 1]}
const NEW_KITS := ["house_balcony", "house_manor", "house_cottage2", "barn"]
const ROOF_H := {4: 3.7, 6: 4.9, 8: 6.1}
# scattered nature: file -> [visible from, visible to, casts shadow]. A MultiMesh cell measures its range from the centre of its box (cells are 40, 64 or 128 m).
# The tree ranges here are only the first values: _set_tree_range replaces them per cell and preset (TREE_SWAP).
const VIS := {"tree": [0.0, 115.0, true], "tree_far": [105.0, 700.0, false], "tree_vfar": [105.0, 700.0, false], "tree_dense": [0.0, 115.0, true], "tree_dfar": [105.0, 700.0, false], "bush": [0.0, 95.0, true], "rock": [0.0, 220.0, true],
	"grass": [0.0, 48.0, false], "flower": [0.0, 62.0, false], "pebble": [0.0, 45.0, false]}
var scatter := {}                                   # "file|kind|swap|cell" -> [file, kind, swap, transforms]
var detail_nodes: Array = []                         # [MultiMeshInstance3D, kind], for the quality setting
var _cells: Array = []                               # per scattered node: [node, centre of its box, radius of its box, kind], see _cull_scatter
var _kind_off := {}                                  # kind -> true: not drawn at this preset (grass on Low) ; webbench.gd also hides kinds here
var _cull_i := 0
# A level built at High on the desktop keeps the trees as they were: 128 m cells, a random model per tree, the dense woods as their own nodes, no very simple copy. The small cells and the extra nodes of the
# lower presets cost the desktop about 0.5 ms of render time per frame (measured 2026-12-17), and High must look and run as before.
var _legacy: bool = Settings.quality >= 2 and not OS.has_feature("web")   # the web always uses the cells and the node switch (it blanks past ~600 nodes)
var _cull_on: bool = OS.has_feature("web")              # only the web build needs the node switch; on the desktop it only costs script time
var _cull_prev := Vector3(1e9, 0, 0)
var outline_nodes: Array = []                        # the outline meshes of the merged boxes and cylinders (switched off on Low)

var sea_near: MeshInstance3D
var sea_far: MeshInstance3D
var sea_mat_far: ShaderMaterial

# for the minimap: footprints [PackedVector2Array, kind], circles [centre, radius, kind], roads [PackedVector2Array, width], blips [position, colour, name]
var map_polys: Array = []
var map_circles: Array = []
var map_roads: Array = []
var blips: Array = []
var map_trees: Array = []                           # [position (x, z), scale, kind] of every tree placed, for the parchment map
var rng := RandomNumberGenerator.new()
var keep_clear: Array[Rect2] = []                   # ground reserved for buildings, gardens and fields: no scattered nature
var spots := {}                                     # the town's enterable buildings: id -> {"pos", "yaw", "kit"} (interior.gd)
const SPOTS := {
	"guild": {"kit": "house_hall", "pos": Vector3(0, 0, -22), "yaw": 0.0},
	"shop": {"kit": "house_shop", "pos": Vector3(24, 0, -1), "yaw": -PI * 0.5},
	"inn": {"kit": "house_long", "pos": Vector3(-24, 0, 1), "yaw": PI * 0.5},
	"smithy": {"kit": "house_timber", "pos": Vector3(11, 0, 26), "yaw": -PI * 0.5},
}

var solid_body: StaticBody3D
var batches := {}
var batch_mats := {}
var kit_batches := {}
var fill_batches := {}
var terrain_mat: ShaderMaterial
var windmill_blades: Node3D
var cave_gate: Node3D                                 # the boards, sign and collider over the cave mouth (outskirts.gd)
var cave_gate_shape: CollisionShape3D
var cave_lights: Node3D                               # the cave's two lights
var cave_open := false

func _ready() -> void:
	rng.seed = 7
	solid_body = StaticBody3D.new()
	add_child(solid_body)
	World.ensure()
	World.stamp_roads()
	_build()
	_flush()
	_flush_kit()
	_flush_scatter()
	_block_grid()

# fills World.block from the colliders (see world.gd): one pass over the static shapes, each marking the cells it covers (plus the capsule's radius)
func _block_grid() -> void:
	var grid := PackedByteArray()
	grid.resize(World.BLOCK_N * World.BLOCK_N)
	var pad := 0.32
	for cs in solid_body.get_children():
		if not (cs is CollisionShape3D):
			continue
		var sh: Shape3D = (cs as CollisionShape3D).shape
		var t: Transform3D = (cs as CollisionShape3D).transform
		var half := Vector3.ZERO
		var kind := 0                                     # 1 box (oriented), 2 circle, 3 box by its bounds
		if sh is BoxShape3D:
			half = (sh as BoxShape3D).size * 0.5
			kind = 1
		elif sh is CylinderShape3D:
			half = Vector3((sh as CylinderShape3D).radius, (sh as CylinderShape3D).height * 0.5, (sh as CylinderShape3D).radius)
			kind = 2
		elif sh is SphereShape3D:
			var r: float = (sh as SphereShape3D).radius
			half = Vector3(r, r, r)
			kind = 2
		elif sh is CapsuleShape3D:
			half = Vector3((sh as CapsuleShape3D).radius, (sh as CapsuleShape3D).height * 0.5, (sh as CapsuleShape3D).radius)
			kind = 2
		elif sh is ConvexPolygonShape3D:
			var lo := Vector3(1e9, 1e9, 1e9)
			var hi := Vector3(-1e9, -1e9, -1e9)
			for v in (sh as ConvexPolygonShape3D).points:
				var w: Vector3 = t * v
				lo = lo.min(w)
				hi = hi.max(w)
			t = Transform3D(Basis(), (lo + hi) * 0.5)
			half = (hi - lo) * 0.5
			kind = 3
		if kind == 0:
			continue
		var o := t.origin
		if absf(o.x) > World.BLOCK_R or absf(o.z) > World.BLOCK_R:
			continue
		var gy := World.height(o.x, o.z)
		if o.y + half.y < gy + 0.25 or o.y - half.y > gy + 1.7:
			continue                                      # below the feet or over the head: nothing to walk into
		var reach := maxf(half.x, half.z) * (1.0 if kind != 1 else 1.42) + pad if kind != 3 else Vector2(half.x, half.z).length() + pad
		var i0 := maxi(int((o.x - reach + World.BLOCK_R) / World.BLOCK_CELL), 0)
		var i1 := mini(int((o.x + reach + World.BLOCK_R) / World.BLOCK_CELL), World.BLOCK_N - 1)
		var j0 := maxi(int((o.z - reach + World.BLOCK_R) / World.BLOCK_CELL), 0)
		var j1 := mini(int((o.z + reach + World.BLOCK_R) / World.BLOCK_CELL), World.BLOCK_N - 1)
		var inv := t.affine_inverse()
		for j in range(j0, j1 + 1):
			var z := (j + 0.5) * World.BLOCK_CELL - World.BLOCK_R
			for i in range(i0, i1 + 1):
				var x := (i + 0.5) * World.BLOCK_CELL - World.BLOCK_R
				var hit := false
				if kind == 1:
					var lp := inv * Vector3(x, o.y, z)
					hit = absf(lp.x) <= half.x + pad and absf(lp.z) <= half.z + pad
				elif kind == 2:
					hit = Vector2(x - o.x, z - o.z).length() <= half.x + pad
				else:
					hit = absf(x - o.x) <= half.x + pad and absf(z - o.z) <= half.z + pad
				if hit:
					grid[j * World.BLOCK_N + i] = 1
	World.block = grid

func _build() -> void:
	_ocean()
	_collider()
	Town.new().build(self)
	Outskirts.new().build(self)
	_nature()
	_horizon()
	_terrain()                      # last: the builders may still paint fields into the ground texture
	for l in World.lines():
		map_roads.append([l[0], l[1]])

# ---------------- terrain ----------------

func height_at(x: float, z: float) -> float:
	return World.height(x, z)

func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, World.height(p.x, p.z), p.z)

# the height field as a HeightMapShape3D (1 m samples scaled to the 2 m grid): cheap on the web, nothing like the old convex island
func _collider() -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = World.N
	shape.map_depth = World.N
	var data := World.grid.duplicate()
	for j in World.N:                                     # the cave: no surface under it (see world.gd cave_pit); the patch below takes over round it
		for i in World.N:
			if World.cave_pit(i, j):
				data[j * World.N + i] = -30.0
	shape.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(World.CELL, 1.0, World.CELL)
	var gb := StaticBody3D.new()
	gb.add_child(cs)
	add_child(gb)
	var faces := PackedVector3Array()                      # the same surface as triangles over every cell the sunk nodes touch, but not the mouth's two cells
	for j in World.N - 1:
		for i in World.N - 1:
			if not (World.cave_pit(i, j) or World.cave_pit(i + 1, j) or World.cave_pit(i, j + 1) or World.cave_pit(i + 1, j + 1)) or World.cave_hole(i, j):
				continue
			var p00 := _node(i, j)
			var p10 := _node(i + 1, j)
			var p01 := _node(i, j + 1)
			var p11 := _node(i + 1, j + 1)
			faces.append_array([p00, p10, p01, p10, p11, p01])
	var patch := ConcavePolygonShape3D.new()
	patch.backface_collision = true
	patch.set_faces(faces)
	var pcs := CollisionShape3D.new()
	pcs.shape = patch
	gb.add_child(pcs)

func _node(i: int, j: int) -> Vector3:
	return Vector3(i * World.CELL - World.HALF, World.grid[j * World.N + i], j * World.CELL - World.HALF)

func _terrain() -> void:
	var tex := ImageTexture.create_from_image(Image.create_from_data(World.RS, World.RS, false, Image.FORMAT_RGB8, World.road_img))
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = Toon.TOON
	terrain_mat.set_shader_parameter("use_vcol", true)
	terrain_mat.set_shader_parameter("use_splat", true)
	terrain_mat.set_shader_parameter("splat", tex)
	terrain_mat.set_shader_parameter("cobble_tex", COBBLE_TEX)
	terrain_mat.set_shader_parameter("rim", 0.0)
	var per := 60                                        # cells per chunk side: 4 x 4 chunks
	var n := World.N
	for cj in 4:
		for ci in 4:
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var cols := PackedColorArray()
			for j in per + 1:
				var gj := cj * per + j
				for i in per + 1:
					var gi := ci * per + i
					var x := gi * World.CELL - World.HALF
					var z := gj * World.CELL - World.HALF
					var h: float = World.grid[gj * n + gi]
					var hl: float = World.grid[gj * n + maxi(gi - 1, 0)]
					var hr: float = World.grid[gj * n + mini(gi + 1, n - 1)]
					var hu: float = World.grid[maxi(gj - 1, 0) * n + gi]
					var hd: float = World.grid[mini(gj + 1, n - 1) * n + gi]
					var nm := Vector3(hl - hr, 2.0 * World.CELL, hu - hd).normalized()
					verts.append(Vector3(x, h, z))
					norms.append(nm)
					cols.append(_tcol(x, z, h, nm.y, World.shore[gj * n + gi]))
			var idx := PackedInt32Array()
			for j in per:
				for i in per:
					if World.cave_hole(ci * per + i, cj * per + j):             # the cave mouth
						continue
					var a := j * (per + 1) + i
					var b := a + 1
					var c := a + per + 1
					var d := c + 1
					idx.append_array([a, b, c, b, d, c])             # clockwise seen from above = front face
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = verts
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_COLOR] = cols
			arr[Mesh.ARRAY_INDEX] = idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	# the sea's depth map: how far the ground lies below the water, for the shore foam and the shallow colour
	var img := Image.create(n, n, false, Image.FORMAT_R8)
	for j in n:
		for i in n:
			img.set_pixel(i, j, Color(clampf((SEA_Y - World.grid[j * n + i]) / 12.75, 0.0, 1.0), 0, 0))
	var dt := ImageTexture.create_from_image(img)
	for m in [sea_near.material_override, sea_mat_far]:
		(m as ShaderMaterial).set_shader_parameter("depth_tex", dt)

func _tcol(x: float, z: float, h: float, ny: float, shore: float) -> Color:
	var patch := 0.5 + 0.5 * sin(x * 0.05 + 1.3) * sin(z * 0.043 + 0.4)
	var c := GRASS.lerp(GRASS2, patch)
	c = c.lerp(Color("5aa04e"), World.smoothstep(-96.0, -126.0, z) * 0.6)               # a darker forest floor in the north
	c = c.lerp(Color("9fcf62"), World.rect_mask(x, z, World.FARM_C, World.FARM_H, 14.0) * 0.5)     # sunnier pasture
	c = c.lerp(SAND.lerp(SAND2, patch), shore)
	if h < 0.3:                                                                          # river bed and sea floor
		c = c.lerp(SAND2.darkened(0.15), World.smoothstep(0.3, -0.6, h))
	var rk := World.smoothstep(0.88, 0.70, ny)
	return c.lerp(ROCK.lerp(ROCK2, patch), rk)

# two sheets of the same water: a finely divided one that follows the camera (the waves move its vertices) and a coarse one to the horizon
func _ocean() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(480, 480)
	pm.subdivide_width = 159
	pm.subdivide_depth = 159
	var mn := ShaderMaterial.new()
	mn.shader = WATER_SHADER
	sea_near = MeshInstance3D.new()
	sea_near.mesh = pm
	sea_near.material_override = mn
	sea_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_near.position.y = SEA_Y
	sea_near.extra_cull_margin = 4.0
	add_child(sea_near)
	var pf := PlaneMesh.new()
	pf.size = Vector2(6000, 6000)
	pf.subdivide_width = 40
	pf.subdivide_depth = 40
	sea_mat_far = ShaderMaterial.new()
	sea_mat_far.shader = WATER_SHADER
	sea_mat_far.set_shader_parameter("far", true)
	sea_far = MeshInstance3D.new()
	sea_far.mesh = pf
	sea_far.material_override = sea_mat_far
	sea_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_far.position.y = SEA_Y
	add_child(sea_far)

# The web build (WebGL, measured 2026-12-17 on Intel UHD) draws nothing at all, not even the ground, once about 600 scattered nodes are switched on
# at the same time, even when every one of them is out of its visibility range. So a node is only on while the camera can come within reach of it
# (its range plus a margin), a sixth of the nodes checked every frame, all of them after a jump. The visibility ranges still decide what is drawn.
const CULL_SLACK := 25.0
func _cull_scatter(c: Vector3) -> void:
	var n := _cells.size()
	if n == 0:
		return
	var jump := c.distance_to(_cull_prev) > 20.0
	_cull_prev = c
	var cnt := n if jump else ceili(n / 6.0)
	for k in cnt:
		_cull_i = (_cull_i + 1) % n
		var e: Array = _cells[_cull_i]
		var m: MultiMeshInstance3D = e[0]
		var kind: String = e[3]
		var d := c.distance_to(e[1] as Vector3)
		var r: float = e[2]
		var on: bool = not _kind_off.get(kind, false) and d + r >= m.visibility_range_begin - CULL_SLACK \
			and (m.visibility_range_end <= 0.0 or d - r <= m.visibility_range_end + CULL_SLACK)
		if m.visible != on:
			m.visible = on

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or sea_near == null:
		return
	var c := cam.global_position
	if _cull_on:
		_cull_scatter(c)
	var sx := floorf(c.x / 4.0) * 4.0
	var sz := floorf(c.z / 4.0) * 4.0
	sea_near.position = Vector3(sx, SEA_Y, sz)
	sea_far.position = Vector3(sx, SEA_Y, sz)
	sea_mat_far.set_shader_parameter("near_centre", Vector2(sx, sz))
	if windmill_blades and windmill_blades.visible:
		windmill_blades.rotate_object_local(Vector3.FORWARD, dt * 0.35)

# the cave is shut (boards, "CLOSED", a collider) until the Squeaks in the Cave job is taken; main.gd derives it from the quests
func set_cave_open(open: bool) -> void:
	cave_open = open
	if cave_gate:
		cave_gate.visible = not open
		cave_gate_shape.set_deferred("disabled", open)
	if cave_lights:
		cave_lights.visible = open

# the far country: mountains round the horizon and the king's castle on a rocky island out to sea
func _horizon() -> void:
	for i in 26:
		var a := float(i) / 26.0 * TAU + rng.randf() * 0.2
		var r := rng.randf_range(640.0, 820.0)
		var h := rng.randf_range(120.0, 260.0)
		var w := minf(h * rng.randf_range(0.9, 1.4), r - 460.0)     # the foot stays well out at sea
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		cyl(base + Vector3(0, h * 0.5, 0), 0.0, w, h, MOUNT, false, {"width": 2.5, "rim": 0.2, "noshadow": true})
		cyl(base + Vector3(0, h * 0.84, 0), 0.0, w * 0.32 + 0.5, h * 0.32, SNOW, false, {"width": 2.5, "noshadow": true})
	cyl(Vector3(40, -4, -470), 0.0, 120.0, 60.0, ROCK2, false, {"width": 2.5, "noshadow": true}, 16)
	castle(Vector3(40, 22, -470))

func castle(c: Vector3) -> void:
	box(c + Vector3(0, 9, 0), Vector3(70, 18, 30), CASTLE, Basis(), false, {"width": 2.5})
	box(c + Vector3(0, 24, -4), Vector3(26, 14, 18), CASTLE, Basis(), false, {"width": 2.5})
	var roof := PrismMesh.new()
	roof.size = Vector3(28, 10, 20)
	_place(roof, c + Vector3(0, 36, -4), Basis(), CASTLE_ROOF, true, {"width": 2.5}, null)
	for t in [[-35.0, 15.0, 6.0, 34.0], [35.0, 15.0, 6.0, 34.0], [-35.0, -15.0, 6.0, 30.0], [35.0, -15.0, 6.0, 30.0], [0.0, -4.0, 5.0, 52.0], [-14.0, 10.0, 4.0, 40.0], [14.0, 10.0, 4.0, 40.0]]:
		var tp := c + Vector3(t[0], 0, t[1])
		cyl(tp + Vector3(0, t[3] * 0.5, 0), t[2], t[2], t[3], CASTLE, false, {"width": 2.5})
		cyl(tp + Vector3(0, t[3] + t[2] * 1.3, 0), 0.0, t[2] * 1.3, t[2] * 2.6, CASTLE_ROOF, false, {"width": 2.5})

# ---------------- merged primitives ----------------

func prism_shape(size: Vector3, ltr: float) -> ConvexPolygonShape3D:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var ax := -hx + size.x * ltr
	var pts := PackedVector3Array()
	for z in [-hz, hz]:
		pts.append(Vector3(-hx, -hy, z))
		pts.append(Vector3(hx, -hy, z))
		pts.append(Vector3(ax, hy, z))
	var c := ConvexPolygonShape3D.new()
	c.points = pts
	return c

func frustum_shape(top: float, bottom: float, h: float, segs: int) -> ConvexPolygonShape3D:
	var pts := PackedVector3Array()
	var n := mini(segs, 48)
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector3(cos(a) * bottom, -h * 0.5, sin(a) * bottom))
		if top > 0.001:
			pts.append(Vector3(cos(a) * top, h * 0.5, sin(a) * top))
	if top <= 0.001:
		pts.append(Vector3(0, h * 0.5, 0))
	var c := ConvexPolygonShape3D.new()
	c.points = pts
	return c

func GOLD_COL() -> Color:
	return Color("e0ad4a")

# a collider only (no mesh): a box standing with its base centre at p
func collider(p: Vector3, size: Vector3, yaw := 0.0) -> void:
	var bs := BoxShape3D.new()
	bs.size = size
	var cs := CollisionShape3D.new()
	cs.shape = bs
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, size.y * 0.5, 0))
	solid_body.add_child(cs)

func _blocked(p: Vector3) -> bool:
	for r in keep_clear:
		if r.grow(3.0).has_point(Vector2(p.x, p.z)):
			return true
	return false

# Static scenery is merged: every piece goes into a batch per material and 80 m chunk, with its colour in the vertices and, for boxes,
# the outline push direction in UV/UV2. One mesh and one outline mesh per batch instead of two draws per piece. Collision shapes all
# hang off a single static body. Only the fountain water (animated) stays separate.
func _place(mesh: PrimitiveMesh, pos: Vector3, basis: Basis, col: Color, box_mode: bool, opts: Dictionary, shape: Shape3D) -> void:
	var xf := Transform3D(basis, pos)
	if shape:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = xf
		solid_body.add_child(cs)
	if opts.has("ripple"):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Toon.mat(col, box_mode, opts)
		mi.transform = xf
		add_child(mi)
		return
	var chunk := _chunk(pos)
	var mopts := opts.duplicate()
	var shadow: bool = not mopts.get("noshadow", false)
	mopts.erase("noshadow")
	mopts.erase("nomap")
	var key := str(mopts) + "|" + chunk + "|" + str(shadow)
	if not batches.has(key):
		var st0 := SurfaceTool.new()
		st0.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[key] = [st0, mopts, shadow, 0]
	var b: Array = batches[key]
	var a := mesh.get_mesh_arrays()
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n := vs.size()
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(col)                                   # Godot converts vertex colours from sRGB itself
	var uv := PackedVector2Array()
	uv.resize(n)
	var uv2 := PackedVector2Array()
	uv2.resize(n)
	if box_mode:                                      # outline direction for closed box edges, in world space
		for k in n:
			var d: Vector3 = basis * vs[k].sign()
			uv[k] = Vector2(d.x, d.y)
			uv2[k] = Vector2(d.z, 1.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	(b[0] as SurfaceTool).append_from(tmp, 0, xf)
	b[3] += n

func _chunk(pos: Vector3) -> String:
	return "far" if Vector2(pos.x, pos.z).length() > 300.0 else "%d,%d" % [int(floorf(pos.x / 80.0)), int(floorf(pos.z / 80.0))]

func _flush() -> void:
	for key in batches:
		var b: Array = batches[key]
		var mesh: ArrayMesh = (b[0] as SurfaceTool).commit()
		var opts: Dictionary = b[1]
		var mk := str(opts)
		if not batch_mats.has(mk):
			var m := ShaderMaterial.new()
			m.shader = Toon.TOON
			m.set_shader_parameter("use_vcol", true)
			for k in opts:
				if k != "outline" and k != "width":
					m.set_shader_parameter(k, opts[k])
			var o: ShaderMaterial = null
			if opts.get("outline", true):
				o = ShaderMaterial.new()
				o.shader = Toon.OUTLINE
				o.set_shader_parameter("attr_dir", true)
				o.set_shader_parameter("width_px", opts.get("width", 2.0))
			batch_mats[mk] = [m, o]
		var mats: Array = batch_mats[mk]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mats[0]
		if not b[2]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if mats[1]:
			var ol := MeshInstance3D.new()                 # the outline: same mesh, never in the shadow pass
			ol.mesh = mesh
			ol.material_override = mats[1]
			ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ol)
			outline_nodes.append(ol)
	batches.clear()

func box(pos: Vector3, size: Vector3, col: Color, basis := Basis(), solid := true, opts := {}) -> void:
	var m := BoxMesh.new()
	m.size = size
	var sh: Shape3D = null
	if solid:
		var bs := BoxShape3D.new()
		bs.size = size
		sh = bs
		if size.x * size.z > 1.2 and pos.y < 40.0 and not opts.get("nomap", false):
			_foot(pos, size, basis, "building")
	_place(m, pos, basis, col, true, opts, sh)

# a box standing on the ground at (x, z) (or on y0): base centre, size, yaw
func bx(p: Vector3, size: Vector3, col: Color, yaw := 0.0, solid := false, opts := {}, ground_it := true) -> void:
	var y0 := World.height(p.x, p.z) if ground_it else p.y
	box(Vector3(p.x, y0 + size.y * 0.5, p.z), size, col, Basis(Vector3.UP, yaw), solid, opts)

# a column standing on the ground
func cl(p: Vector3, r_top: float, r_bot: float, h: float, col: Color, solid := false, opts := {}, segs := 12, ground_it := true) -> void:
	var y0 := World.height(p.x, p.z) if ground_it else p.y
	cyl(Vector3(p.x, y0 + h * 0.5, p.z), r_top, r_bot, h, col, solid, opts, segs)

func _foot(pos: Vector3, size: Vector3, basis: Basis, kind: String) -> void:
	var pts := PackedVector2Array()
	for c in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var w: Vector3 = pos + basis * (c * size * 0.5)
		pts.append(Vector2(w.x, w.z))
	map_polys.append([pts, kind])

func cyl(pos: Vector3, top: float, bottom: float, h: float, col: Color, solid := true, opts := {}, segs := 24, basis := Basis()) -> void:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	var sh: Shape3D = null
	if solid and maxf(top, bottom) >= 1.0 and maxf(top, bottom) < 100.0 and not opts.get("nomap", false):
		map_circles.append([Vector2(pos.x, pos.z), maxf(top, bottom), "road" if h < 0.45 else "building"])
	if solid:
		if is_equal_approx(top, bottom):
			var cs := CylinderShape3D.new()
			cs.radius = top
			cs.height = h
			sh = cs
		else:
			sh = frustum_shape(top, bottom, h, segs)
	_place(m, pos, basis, col, false, opts, sh)

# a cone-shaped collider (a tower roof) with its base centre at p
func collider_cone(p: Vector3, r: float, h: float) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = frustum_shape(0.0, r, h, 10)
	cs.position = p + Vector3(0, h * 0.5, 0)
	solid_body.add_child(cs)

func sphere(pos: Vector3, r: float, col: Color, solid := false, opts := {}) -> void:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 14
	m.rings = 7
	var sh: Shape3D = null
	if solid:
		var ss := SphereShape3D.new()
		ss.radius = r
		sh = ss
	_place(m, pos, Basis(), col, false, opts, sh)

# a pitched roof slab: ridge along the box's z
func prism(pos: Vector3, size: Vector3, yaw: float, col: Color, solid := false, opts := {}) -> void:
	var rm := PrismMesh.new()
	rm.size = size
	_place(rm, pos, Basis(Vector3.UP, yaw), col, true, opts, prism_shape(size, 0.5) if solid else null)

# ---------------- merged kit models ----------------

# the kit's models share cel materials by name (props.gd). Merge each into a batch per material and 64 m chunk, so a street of
# houses costs a few draws, not a few per house.
func kit_add(file: String, xf: Transform3D, swap := {}, shadow := true) -> void:
	var m := Props.mesh(file, swap)
	var chunk := _chunk(xf.origin)
	for s in m.get_surface_count():
		var mat: Material = m.surface_get_material(s)
		var key := "%s|%d|%s" % [chunk, mat.get_instance_id(), shadow]
		if not kit_batches.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			kit_batches[key] = [st, mat, shadow]
		(kit_batches[key][0] as SurfaceTool).append_from(m, s, xf)

func fill_add(mesh: Mesh, xf: Transform3D) -> void:
	var chunk := _chunk(xf.origin)
	if not fill_batches.has(chunk):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		fill_batches[chunk] = st
	(fill_batches[chunk] as SurfaceTool).append_from(mesh, 0, xf)

func _flush_kit() -> void:
	for key in kit_batches:
		var e: Array = kit_batches[key]
		var mesh: ArrayMesh = (e[0] as SurfaceTool).commit()
		mesh.surface_set_material(0, e[1])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if not e[2]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	kit_batches.clear()
	for key in fill_batches:
		var mesh: ArrayMesh = (fill_batches[key] as SurfaceTool).commit()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _fill_mat()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	fill_batches.clear()

func kit_file(name: String) -> String:
	return TOWN + name + ".glb" if name in NEW_KITS else VILLAGE + name + ".glb"

# a kit house at ground height with its dark fill, solid walls and a roof you can climb onto; the front (door) faces (sin yaw, cos yaw)
func kit_house(name: String, c: Vector3, yaw: float, fill := true, shadow := true) -> void:
	var d: Array = HOUSES[name]
	var w: float = d[0]
	var l: float = d[1]
	var h: float = d[2] * 3.0
	c.y = World.height(c.x, c.z)
	var b := Basis(Vector3.UP, yaw)
	var xf := Transform3D(b, c)
	kit_add(kit_file(name), xf, {}, shadow)
	if fill:
		fill_add(_house_fill(w, l, h, ROOF_H[int(w)]), xf)
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + 0.2, h, l + 0.2)
	var cs := CollisionShape3D.new()
	cs.shape = bs
	cs.transform = Transform3D(b, c + Vector3(0, h * 0.5, 0))
	solid_body.add_child(cs)
	var rs := Vector3(w + 1.2, ROOF_H[int(w)], l + 0.8)
	var rc := CollisionShape3D.new()
	rc.shape = prism_shape(rs, 0.5)
	rc.transform = Transform3D(b, c + Vector3(0, h + rs.y * 0.5, 0))
	solid_body.add_child(rc)
	_foot(c, Vector3(w, h, l), b, "building")
	var m := maxf(w, l) * 0.75
	keep_clear.append(Rect2(c.x - m, c.z - m, m * 2.0, m * 2.0))

static var _fills := {}
static var _fill_material: StandardMaterial3D

# the Quaternius houses are hollow shells with open windows and doorways (you saw sky through the gables). One cheap dark block
# per house, a little inside the walls and up under the roof: a box for the storeys and a prism for the gable (rh 0: just the box).
# Cached per size.
func _house_fill(w: float, l: float, h: float, rh: float, door := true) -> ArrayMesh:
	var key := Vector4(w, l, h, rh + (0.5 if door else 0.0))
	if _fills.has(key):
		return _fills[key]
	var hx := w * 0.5 - 0.2
	var hz := l * 0.5 - 0.2
	var ay := h + rh * 0.78
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads := [      # box sides (outward), then the two roof slopes
		[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, h, -hz), Vector3(-hx, h, -hz)],
		[Vector3(hx, 0, hz), Vector3(-hx, 0, hz), Vector3(-hx, h, hz), Vector3(hx, h, hz)],
		[Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(hx, h, hz), Vector3(hx, h, -hz)],
		[Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz), Vector3(-hx, h, -hz), Vector3(-hx, h, hz)]]
	if rh > 0.0:
		quads.append([Vector3(hx, h, -hz), Vector3(hx, h, hz), Vector3(0, ay, hz), Vector3(0, ay, -hz)])
		quads.append([Vector3(-hx, h, hz), Vector3(-hx, h, -hz), Vector3(0, ay, -hz), Vector3(0, ay, hz)])
	st.set_color(Color(0.17, 0.13, 0.12))
	for q in quads:
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[i])
	if rh > 0.0:
		for z in [-hz, hz]:                                          # gable triangles
			var tri := [Vector3(-hx, h, z), Vector3(hx, h, z), Vector3(0, ay, z)]
			for i in [0, 1, 2]:
				st.add_vertex(tri[i])
	# a plank door in the front doorway (+Z, the side facing the street; the kit's arch there is open): planks, iron bands, handle
	if door:
		var zf: float = l * 0.5 - 0.13
		_door_box(st, Vector3(0, 0.95, zf), Vector3(1.3, 1.9, 0.08), Color(0.33, 0.22, 0.13))
		for x in [-0.39, -0.13, 0.13, 0.39]:
			_door_box(st, Vector3(x, 0.95, zf + 0.045), Vector3(0.02, 1.84, 0.02), Color(0.2, 0.13, 0.08))
		for y in [0.4, 1.5]:
			_door_box(st, Vector3(0, y, zf + 0.05), Vector3(1.3, 0.1, 0.03), Color(0.14, 0.14, 0.16))
		_door_box(st, Vector3(0.45, 0.95, zf + 0.06), Vector3(0.07, 0.07, 0.04), Color(0.85, 0.68, 0.3))
		_door_box(st, Vector3(0, 0.02, zf + 0.06), Vector3(1.3, 0.04, 0.02), Color(0.95, 0.7, 0.35))   # a line of lamplight under it
	var m := st.commit()
	_fills[key] = m
	return m

static func _door_box(st: SurfaceTool, c: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz * 0.5
	st.set_color(col)
	var corners := []
	for i in 8:
		corners.append(c + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	for f in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(corners[f[i]])

static func _fill_mat() -> StandardMaterial3D:
	if _fill_material == null:
		_fill_material = StandardMaterial3D.new()
		_fill_material.vertex_color_use_as_albedo = true
		_fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED      # winding is not worth getting wrong for a dark block
	return _fill_material

# ---------------- nature ----------------

# M4.8b: ground the class quests need open (the poachers' camp, the trail's blood, the cairn): x, z, width, depth. Only the scenery is left
# out; the random draws are the same, so the rest of the world stays where it was.
const GLADES: Array[Rect2] = [Rect2(58.0, -134.0, 36.0, 36.0), Rect2(-24.5, -86.5, 5.0, 8.0), Rect2(5.5, -106.5, 5.0, 8.0), Rect2(37.5, -123.5, 5.0, 8.0),
	Rect2(-156.0, 54.0, 13.0, 12.0)]

func _glade(p: Vector3) -> bool:
	return GLADES.any(func(r: Rect2) -> bool: return r.has_point(Vector2(p.x, p.z)))

# kind 0 broadleaf, 1 pine, 2 cherry blossom (broadleaf with pink leaves)
func tree(p: Vector3, s: float, kind: int, dense := false) -> void:
	p.y = World.height(p.x, p.z)
	var pick := rng.randi()
	# one model per cell and species: a cell then needs one batch per species, not one per model (the web draws nothing past about 600 batches)
	var hc := absi(int(floorf(p.x / TREE_CELL)) * 73856093 ^ int(floorf(p.z / TREE_CELL)) * 19349663)
	if _legacy:
		hc = pick                                                 # High: a random model per tree, as it was
	var f: String = ("pine_%d" % (hc % 2 + 1)) if kind == 1 else ("commontree_%d" % [1, 3, 5][hc % 3])
	var swap := {"Leaves_NormalTree": "Blossom"} if kind == 2 else {}
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p)
	if _glade(p):
		return
	map_trees.append([Vector2(p.x, p.z), s, kind])
	_add_scatter(NAT + f + ".glb", "tree_dense" if (dense and _legacy) else "tree", swap, xf)
	_add_scatter(NAT + f + "_far.glb", "tree_dfar" if (dense and _legacy) else "tree_far", swap, xf)
	if not _legacy:                                                    # High never shows it, and the extra nodes cost render time even when hidden
		_add_scatter(NAT + f + "_vfar.glb", "tree_vfar", swap, xf)     # a third, very simple copy for the distance (Low and Medium only)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.35 * s
	sh.height = 4.0 * s
	cs.shape = sh
	cs.position = p + Vector3(0, 2.0 * s, 0)
	solid_body.add_child(cs)

# open ground for scenery: dry, not too steep, off the roads and out of anything reserved
func _free(p: Vector3, margin: float, small := false) -> bool:
	var h := World.height(p.x, p.z)
	if h < 0.35:
		return false
	if World.on_road(p.x, p.z, not small):
		return false
	if not small and World.in_town(p.x, p.z, -2.0):
		return false
	if World.slope(p.x, p.z) > (0.7 if small else 0.45):
		return false
	for r in keep_clear:
		if r.grow(margin).has_point(Vector2(p.x, p.z)):
			return false
	return true

func _rand_point(r0: float, r1: float) -> Vector3:
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf_range(r0 * r0, r1 * r1))         # even spread over the area
	return Vector3(cos(a) * r, 0, sin(a) * r)

# bushes, rocks, grass, flowers and pebbles, batched per kind and 40 m cell; the trees of the groves and the forest
func _nature() -> void:
	var tr := Outskirts.tree_spots(rng)
	for t in tr:
		if _free(t[0], 2.2):
			tree(t[0], t[1], t[2], t.size() > 3)
	for i in 300:
		var p := _rand_point(20.0, 205.0)
		if _free(p, 1.5):
			p.y = World.height(p.x, p.z)
			_add_scatter(NAT + ["bush_common", "bush_common_flowers"][rng.randi() % 2] + ".glb", "bush", {} if rng.randf() < 0.2 else {"Leaves_TwistedTree": "BushGreen"}, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.4)), p))
	for i in 90:
		var p := _rand_point(35.0, 205.0)
		if not _free(p, 3.0):
			continue
		_rock(p, rng.randf_range(0.9, 1.4))
	for i in 62000:
		var p := _rand_point(2.0, 206.0)
		if not _free(p, 0.6, true):
			continue
		p.y = World.height(p.x, p.z)
		var f: String = "grass_common_tall" if rng.randf() < 0.03 else ["grass_common_short", "grass_wispy_short"][rng.randi() % 2]
		_add_scatter(NAT + f + ".glb", "grass", {}, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.35, 0.7)), p))
	for i in 16000:                                           # flowers gather in meadows
		var p := _rand_point(2.0, 206.0)
		var meadow := sin(p.x * 0.045) * sin(p.z * 0.052 + 1.3) + sin((p.x + p.z) * 0.021)
		if meadow < 0.75 or not _free(p, 0.8, true):
			continue
		p.y = World.height(p.x, p.z)
		var f: String = ["flower_3_group", "flower_4_group", "clover_1", "fern_1", "plant_1"][rng.randi() % 5]
		_add_scatter(NAT + f + ".glb", "flower", {}, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.5, 0.9)), p))
	for l in World.lines():                                   # pebbles by the roads
		var pts: PackedVector2Array = l[0]
		var k := 0
		while k < pts.size() - 1:
			var tg := (pts[k + 1] - pts[k]).normalized()
			var nrm := Vector2(-tg.y, tg.x) * (1.0 if rng.randf() < 0.5 else -1.0)
			var q: Vector2 = pts[k] + nrm * (float(l[1]) * 0.5 + rng.randf_range(0.2, 1.6))
			if not World.in_town(q.x, q.y) and World.height(q.x, q.y) > 0.3:
				_add_scatter(NAT + ["pebble_round_1", "pebble_round_3"][rng.randi() % 2] + ".glb", "pebble", {}, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.4, 0.9)), Vector3(q.x, World.height(q.x, q.y), q.y)))
			k += 3

static var _rock_shapes := {}

# a boulder with a hull collider; s scales the model (the shape's points are scaled too, nothing is scaled at the node)
func _rock(p: Vector3, s: float, lift := -0.2) -> void:
	var f: String = NAT + "rock_medium_%d.glb" % (rng.randi() % 3 + 1)
	p.y = World.height(p.x, p.z)
	var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p + Vector3(0, lift * s, 0))
	if _glade(p):
		return
	_add_scatter(f, "rock", {}, xf)
	var key := f + str(snappedf(s, 0.1))
	if not _rock_shapes.has(key):
		var base: ConvexPolygonShape3D = Props.mesh(f).create_convex_shape()
		var pts := PackedVector3Array()
		for v in base.points:
			pts.append(v * s)
		var sh := ConvexPolygonShape3D.new()
		sh.points = pts
		_rock_shapes[key] = sh
	var cs := CollisionShape3D.new()
	cs.shape = _rock_shapes[key]
	cs.transform = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin)
	solid_body.add_child(cs)

func _add_scatter(file: String, kind: String, swap: Dictionary, xf: Transform3D) -> void:
	if kind == "bush" and _glade(xf.origin):
		return
	var sz := (128.0 if _legacy else TREE_CELL) if kind.begins_with("tree") else (128.0 if kind == "rock" or kind == "bush" else 64.0)      # big cells for big things: fewer draw calls; trees get small ones so the swap to the simple model can start close (see TREE_SWAP)
	var cell := "%d,%d" % [int(floorf(xf.origin.x / sz)), int(floorf(xf.origin.z / sz))]
	var key := file + "|" + kind + "|" + str(swap) + "|" + cell
	if not scatter.has(key):
		scatter[key] = [file, kind, swap, []]
	scatter[key][3].append(xf)

func _flush_scatter() -> void:
	for key in scatter:
		var e: Array = scatter[key]
		var kind: String = e[1]
		var xs: Array = e[3]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Props.mesh(e[0], e[2])
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var v: Array = VIS[kind]
		mmi.visibility_range_begin = v[0]
		mmi.visibility_range_end = v[1]
		mmi.visibility_range_end_margin = 8.0
		if kind.begins_with("tree") and not _legacy:
			# Godot measures the range from the centre of the node's box. The full and the simple model get the same box (from the trees' positions, grown by
			# the crowns), so their centres agree. Every tree of the cell stands within r of the centre, so a tree is at least (distance to the centre - r)
			# from the camera: the swap distance is TREE_SWAP + r, and then no tree within TREE_SWAP is swapped.
			var lo: Vector3 = (xs[0] as Transform3D).origin
			var hi := lo
			for x in xs:
				lo = lo.min((x as Transform3D).origin)
				hi = hi.max((x as Transform3D).origin)
			mmi.custom_aabb = AABB(lo - Vector3(10, 2, 10), hi - lo + Vector3(20, 26, 20))
			var c: Vector3 = mmi.custom_aabb.get_center()
			var r := 0.0
			for x in xs:
				r = maxf(r, ((x as Transform3D).origin - c).length())
			mmi.set_meta("swap_r", r + TREE_PAD)
			mmi.visibility_range_begin_margin = 0.0
			mmi.visibility_range_end_margin = 0.0
		if not v[2]:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		detail_nodes.append([mmi, kind])
		var box: AABB = mmi.custom_aabb if mmi.custom_aabb.size != Vector3.ZERO else mm.get_aabb()
		if not _legacy:
			_cells.append([mmi, box.get_center(), box.size.length() * 0.5, kind])
			mmi.visible = false                          # _cull_scatter switches it on when the camera comes within reach
			if kind.begins_with("tree"):
				_set_tree_range(mmi, kind, 2)
	scatter.clear()

# graphics quality (Options): 0 Low = no grass, flowers or pebbles, no ink outlines on the scenery, the far
# forest ends at 380 m; 1 Medium = grass etc. to 65% of the distance, far forest to 520 m; 2 High = all (the VIS table).
# The distance where full trees give way to simple ones is TREE_SWAP per preset, counted from the nearest tree of a cell (not its centre).
# Each triangle on screen costs the integrated graphics about 25 ns (Intel UHD in a browser: 60 ms of card time in the town square), and the
# outlines double every opaque piece, so these cut the card's work, not the processor's.
const TREE_FAR_END := [380.0, 520.0, 700.0]
# Trees sit in 40 m cells. No tree within TREE_SWAP metres of the camera is drawn as its simple model or left out (tests/treegrid.gd checks it).
# High keeps the old look: the swap lies around 110 m and beyond.
const TREE_CELL := 40.0
const TREE_SWAP := [45.0, 60.0, 85.0]
const TREE_VFAR := [170.0, 210.0, 0.0]               # from the nearest tree of a cell: the very simple model (about a third of the triangles); High has none
const TREE_PAD := 6.0                                # the crown reaches past the trunk's position
func _set_tree_range(mmi: MultiMeshInstance3D, kind: String, q: int) -> void:
	if _legacy:                                       # built at High: the ranges of the VIS table, only the far forest ends sooner on the lower presets
		if kind == "tree_far" or kind == "tree_dfar":
			mmi.visibility_range_end = TREE_FAR_END[q]
		return
	var r := float(mmi.get_meta("swap_r"))
	var sw: float = TREE_SWAP[q] + r
	var vsw: float = TREE_VFAR[q] + r
	if kind == "tree":
		mmi.visibility_range_end = sw + 1.0               # the models overlap by 2 m, so there is never a hole
	elif kind == "tree_far":
		mmi.visibility_range_begin = sw - 1.0
		mmi.visibility_range_end = vsw + 1.0 if q < 2 else TREE_FAR_END[q]
	else:
		mmi.visibility_range_begin = vsw - 1.0 if q < 2 else TREE_FAR_END[q] - 1.0
		mmi.visibility_range_end = TREE_FAR_END[q]

func set_detail(q: int) -> void:
	for d in detail_nodes:
		var kind: String = d[1]
		var mmi: MultiMeshInstance3D = d[0]
		if kind.begins_with("tree"):
			_set_tree_range(mmi, kind, q)
		if kind in ["grass", "flower", "pebble"]:
			_kind_off[kind] = q == 0
			mmi.visibility_range_end = VIS[kind][1] * (0.65 if q == 1 else 1.0)
	_kind_off["tree_vfar"] = q == 2
	_cull_prev = Vector3(1e9, 0, 0)                      # redo every node at the next frame
	if not _cull_on:
		for d in detail_nodes:
			(d[0] as MultiMeshInstance3D).visible = not _kind_off.get(d[1], false)
	for ol in outline_nodes:
		(ol as Node3D).visible = q > 0
	Props.set_outlines(q > 0)
