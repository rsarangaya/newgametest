extends RefCounted
# The country round Aldwick: the stone bridge over the river, signposts, farms (a barn, a farmhouse, fields, a pen, an orchard and a
# windmill), the Spire Ruins on their hill, the closed cave in the east cliff, the forest edge with its glowing barrier, and the coast
# with a pier and a boat. Every road in world.gd ends at one of these. Built by level.gd with its helpers.

const World := preload("res://scripts/world.gd")
const Toon := preload("res://scripts/toon.gd")
const Town := preload("res://scripts/town.gd")
const Farm := preload("res://scripts/farm.gd")
const DECK_Y := 0.86                           # the bridge deck's top; the ground there is World.BRIDGE_Y
const CARVED := Color("fff4e4")
const WOOD := Color("7b4a33")
const WOOD2 := Color("5a3826")
const PLANK := Color("a8794e")
const IRON := Color("3b3b44")
const GOLD := Color("e0ad4a")
const STRAW := Color("e0bb5a")
const FIELDS := [
	{"c": Vector2(14, 141), "h": Vector2(11, 7.5), "crop": "wheat"},
	{"c": Vector2(38, 141), "h": Vector2(11, 7.5), "crop": "cabbage"},
	{"c": Vector2(62, 141), "h": Vector2(11, 7.5), "crop": "wheat"},
	{"c": Vector2(-10, 142), "h": Vector2(10, 7.5), "crop": "tilled"},
	{"c": Vector2(-26, 106), "h": Vector2(9, 8), "crop": "cabbage"},
]
# the southern farmland's (MX.1 stage B), fenced, and its hedges
const SOUTH_FIELDS := [
	{"c": Vector2(34, 258), "h": Vector2(16, 9), "crop": "wheat"},
	{"c": Vector2(34, 282), "h": Vector2(16, 9), "crop": "cabbage"},
	{"c": Vector2(92, 262), "h": Vector2(18, 10), "crop": "tilled"},
	{"c": Vector2(90, 388), "h": Vector2(18, 11), "crop": "wheat"},
	{"c": Vector2(30, 392), "h": Vector2(16, 11), "crop": "cabbage"},
]
const HEDGES := [[Vector2(14, 242), Vector2(52, 242)], [Vector2(70, 246), Vector2(114, 246)], [Vector2(66, 406), Vector2(114, 406)],
	[Vector2(6, 312), Vector2(6, 368)], [Vector2(8, 410), Vector2(52, 410)]]

var lv: Node3D
var rng := RandomNumberGenerator.new()

# the trees of the countryside: broadleaf and cherry round the walls, groves, the dense forest in the north, an orchard, pines on the
# hills. Returns [position, scale, kind]; level.gd places the ones that land on open ground.
static func tree_spots(r: RandomNumberGenerator) -> Array:
	var out := []
	for i in 70:                                              # round the town's wall
		var a := r.randf() * TAU
		out.append([Vector3(cos(a), 0, sin(a)) * r.randf_range(70.0, 112.0), r.randf_range(0.85, 1.2), 2 if r.randf() < 0.45 else 0])
	for g in 18:
		var ga := r.randf() * TAU
		var gc := Vector2(cos(ga), sin(ga)) * r.randf_range(85.0, 195.0)
		for k in 20:
			var off := Vector2(r.randfn(0.0, 9.0), r.randfn(0.0, 9.0))
			out.append([Vector3(gc.x + off.x, 0, gc.y + off.y), r.randf_range(0.75, 1.15), 1 if g % 3 == 0 else (0 if r.randf() < 0.85 else 1)])
	for i in 520:                                             # the Whisperwood: thick in the north
		var x := r.randf_range(-185.0, 185.0)
		var z := r.randf_range(-210.0, -108.0)
		var dens := World.smoothstep(-100.0, -120.0, z)
		if r.randf() < dens:
			out.append([Vector3(x, 0, z), r.randf_range(0.8, 1.3), 1 if r.randf() < 0.6 else 0, true])
	for i in 110:                                             # a dense tree line right at the barrier
		out.append([Vector3(r.randf_range(-110.0, 110.0), 0, r.randf_range(-128.0, -112.0)), r.randf_range(0.9, 1.3), 1 if r.randf() < 0.7 else 0, true])
	for ix in 5:                                              # the orchard
		for iz in 4:
			out.append([Vector3(70.0 + ix * 7.0, 0, 98.0 + iz * 7.0 + (ix % 2) * 3.0), 0.9, 2 if (ix + iz) % 2 == 0 else 0])
	for i in 130:                                             # the old rim's pines, now on the new rim: still drawn here, never planted (5th entry),
		var a := r.randf() * TAU                              # so everything after them stays put
		out.append([Vector3(cos(a), 0, sin(a)) * r.randf_range(168.0, 205.0), r.randf_range(0.9, 1.4), 1, true, true])
	for i in 16:                                              # round the lake and the ruins' hill
		var a := r.randf() * TAU
		out.append([Vector3(World.LAKE.x, 0, World.LAKE.y) + Vector3(cos(a), 0, sin(a)) * r.randf_range(25.0, 36.0), r.randf_range(0.8, 1.1), 0])
		out.append([Vector3(World.RUINS.x, 0, World.RUINS.y) + Vector3(cos(a), 0, sin(a)) * r.randf_range(33.0, 48.0), r.randf_range(0.9, 1.2), 1])
	return out

func build(level: Node3D) -> void:
	lv = level
	rng.seed = 919
	_bridge()
	_signs()
	_farms()
	_windmill()
	_ruins()
	_den()
	_cave()
	_forest_edge()
	_coast()
	_beach_rocks()
	_south()
	_barricades()
	_coast_rocks()
	_bounds()

# ---------------- the bridge ----------------

func _bridge() -> void:
	var b := World.BRIDGE
	# The ground is levelled to exactly 0.8 round the bridge (world.gd) and the river banks fall away from it, so a deck top at 0.8 was
	# coplanar with the ground (grass flickering through the stones). The deck is 6 cm higher, with a long, shallow ramp at each end that
	# starts under the ground, so there is no step and no flat surface at the ground's height.
	var y := DECK_Y
	var span := 26.0
	for e: float in [-1.0, 1.0]:
		var ramp := 3.0
		var rise := DECK_Y - World.BRIDGE_Y                  # the deck stands this high over the ground
		var ang: float = atan2(rise + 0.06, ramp) * e             # north end rises toward +z, south end toward -z
		var zc: float = b.y + e * (span * 0.5 + ramp * 0.5)
		var top := DECK_Y - (rise + 0.06) * 0.5
		lv.box(Vector3(b.x, top - 0.15, zc), Vector3(6.0, 0.3, ramp + 0.05), CARVED, Basis(Vector3.RIGHT, ang), true, lv.STONE_OPTS)
	lv.box(Vector3(b.x, y - 0.3, b.y), Vector3(6.0, 0.6, span), CARVED, Basis(), true, lv.STONE_OPTS)
	for sx in [-1.0, 1.0]:
		lv.box(Vector3(b.x + sx * 2.75, y + 0.65, b.y), Vector3(0.5, 1.1, span), CARVED, Basis(), true, lv.STONE_OPTS)
		lv.box(Vector3(b.x + sx * 2.75, y + 1.25, b.y), Vector3(0.75, 0.2, span + 0.2), Color("cfc2a8"), Basis(), false, lv.STONE_OPTS)
		for k in 5:                                            # a post at each end and in between
			var z := b.y - span * 0.5 + 0.5 + k * (span - 1.0) / 4.0
			lv.box(Vector3(b.x + sx * 2.75, y + 1.0, z), Vector3(0.8, 1.7, 0.8), CARVED, Basis(), false, lv.STONE_OPTS)
		# arched abutments in the water: two piers each side
		for sz in [-1.0, 1.0]:
			lv.box(Vector3(b.x + sx * 2.0, -1.0, b.y + sz * 5.4), Vector3(1.8, 3.6, 1.6), CARVED, Basis(), false, lv.STONE_OPTS)
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			_lamp(Vector3(b.x + sx * 2.75, y + 1.35, b.y + sz * (span * 0.5 - 0.6)))
	lv.keep_clear.append(Rect2(b.x - 9.0, b.y - 15.0, 18.0, 30.0))

func _lamp(p: Vector3) -> void:
	lv.box(p + Vector3(0, 0.9, 0), Vector3(0.12, 1.8, 0.12), IRON, Basis(), false, {"outline": false})
	lv.box(p + Vector3(0, 2.0, 0), Vector3(0.28, 0.38, 0.28), Color("ffd98a"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})

# ---------------- signposts ----------------

func _signs() -> void:
	var tw := Town.new()
	tw.lv = lv
	tw._signpost(Vector3(5.2, 0, 68.0), 0.0, ["Coast", "Ruins & Cave", "Farms"])
	tw._signpost(Vector3(4.8, 0, -70.0), PI, ["WHISPERWOOD"])
	tw._signpost(Vector3(8.0, 0, 97.0), 0.0, ["Barn", "Windmill"])
	tw._signpost(Vector3(150.0, 0, -35.0), 0.0, ["Spire Ruins", "Cave"])

# ---------------- farms ----------------

func _farms() -> void:
	lv.kit_house("barn", Vector3(26, 0, 106), -PI * 0.5)
	lv.kit_house("house_cottage2", Vector3(-5, 0, 104), PI * 0.5)
	lv.kit_house("house_small", Vector3(-6, 0, 118), PI * 0.5 + 0.2)
	for f in FIELDS:
		_field(f)
	# healing herbs at the meadow's edge (farm.gd draws them): no rock, bush or tree on a plant, and none on the farmer
	for sp in Farm.SPOTS:
		lv.keep_clear.append(Rect2(sp.x - 1.6, sp.y - 1.6, 3.2, 3.2))
	lv.keep_clear.append(Rect2(Farm.FARMER_AT.x - 1.5, Farm.FARMER_AT.z - 1.5, 3.0, 3.0))
	# a scarecrow in the first field
	var sc := Vector3(14.0, World.height(14.0, 141.0), 141.0)
	lv.box(sc + Vector3(0, 1.1, 0), Vector3(0.12, 2.2, 0.12), WOOD2, Basis(), false)
	lv.box(sc + Vector3(0, 1.7, 0), Vector3(1.5, 0.12, 0.12), WOOD2, Basis(), false)
	lv.box(sc + Vector3(0, 1.45, 0), Vector3(0.5, 0.7, 0.3), Color("3f95a0"), Basis(), false)
	lv.sphere(sc + Vector3(0, 2.05, 0), 0.22, Color("e8c98a"))
	lv.cyl(sc + Vector3(0, 2.35, 0), 0.0, 0.34, 0.3, Color("c9a050"), false, {}, 8)
	# the pen east of the barn: a fence, hay bales and a haystack
	var pen := [Vector2(38, 97), Vector2(60, 97), Vector2(60, 112), Vector2(38, 112)]
	var tw := Town.new()
	tw.lv = lv
	for k in 4:
		if k == 3:
			tw._fence(pen[3], pen[0] + Vector2(0, 6.0), "fence_wood")
		else:
			tw._fence(pen[k], pen[k + 1], "fence_wood")
	lv.keep_clear.append(Rect2(36.0, 95.0, 26.0, 19.0))
	for k in 5:
		lv.cl(Vector3(41.0 + (k % 3) * 1.0, 0, 100.0 + (k / 3) * 1.1), 0.5, 0.5, 0.9, STRAW, false, {"width": 1.5}, 8, true)
	lv.cl(Vector3(50.0, 0, 104.0), 0.0, 2.0, 2.8, Color("d9b552"), true, {"width": 1.5}, 10)
	lv.cl(Vector3(-14.0, 0, 100.0), 0.0, 1.8, 2.5, Color("d9b552"), true, {"width": 1.5}, 10)
	# a cart and a few crates by the barn
	lv.kit_add("res://assets/village/prop_wagon.glb", Transform3D(Basis(Vector3.UP, 0.4), Vector3(15.0, World.height(15.0, 100.0), 100.0)))
	lv.collider(Vector3(15.0, World.height(15.0, 100.0), 100.0), Vector3(2.2, 1.5, 3.6), 0.4)
	lv.bx(Vector3(18.5, 0, 112.5), Vector3(0.8, 0.8, 0.8), Color("b98a58"), 0.2, true, {"nomap": true})
	lv.bx(Vector3(18.0, 0, 113.4), Vector3(0.8, 0.8, 0.8), Color("b98a58"), 0.6, true, {"nomap": true})
	lv.keep_clear.append(Rect2(18.0, 96.0, 17.0, 20.0))
	lv.keep_clear.append(Rect2(-9.0, 98.0, 8.0, 28.0))
	lv.keep_clear.append(Rect2(-18.0, 94.0, 22.0, 10.0))
	lv.keep_clear.append(Rect2(-14.0, 112.0, 14.0, 12.0))

# fields: ploughed ground (painted into the ground texture) and rows of crops
func _field(f: Dictionary) -> void:
	var c: Vector2 = f.c
	var h: Vector2 = f.h
	World.stamp_field(c, h + Vector2(0.8, 0.8), 0.0)
	lv.keep_clear.append(Rect2(c.x - h.x - 1.5, c.y - h.y - 1.5, h.x * 2.0 + 3.0, h.y * 2.0 + 3.0))
	var y0 := World.height(c.x, c.y)
	var rows := int(h.y * 2.0 / 1.4)
	for r in rows:
		var z := c.y - h.y + 0.7 + r * 1.4
		match f.crop:
			"wheat":
				lv.box(Vector3(c.x, y0 + 0.3, z), Vector3(h.x * 2.0 - 0.6, 0.6, 0.85), Color("e3bf55") if r % 2 == 0 else Color("d9ae48"), Basis(), false, {"outline": false})
			"cabbage":
				lv.box(Vector3(c.x, y0 + 0.17, z), Vector3(h.x * 2.0 - 0.6, 0.34, 0.8), Color("6eb04c") if r % 2 == 0 else Color("8cc45a"), Basis(), false, {"outline": false})
				if r % 2 == 0:
					for k in int(h.x * 2.0 / 2.0):
						lv.sphere(Vector3(c.x - h.x + 1.0 + k * 2.0, y0 + 0.4, z), 0.3, Color("a6d46e"), false, {"outline": false})
			_:
				lv.box(Vector3(c.x, y0 + 0.12, z), Vector3(h.x * 2.0 - 0.6, 0.24, 0.8), Color("5c3d27"), Basis(), false, {"outline": false})

# ---------------- the windmill ----------------

func _windmill() -> void:
	var c := Vector3(World.MILL.x, 0, World.MILL.y)
	c.y = World.height(c.x, c.z)
	lv.cyl(c + Vector3(0, 3.5, 0), 2.3, 3.7, 7.0, Color("f3e8d0"), true, lv.STONE_OPTS, 14)
	lv.cyl(c + Vector3(0, 7.15, 0), 2.7, 2.7, 0.3, Color("8b5a3a"), false, {}, 14)
	lv.cyl(c + Vector3(0, 8.85, 0), 0.2, 2.8, 3.1, Color("c23a36"), false, {}, 14)
	lv.box(c + Vector3(0, 0.9, 3.45), Vector3(1.3, 1.8, 0.2), WOOD2, Basis(), false)                  # door (front is +z, turned below)
	lv.box(c + Vector3(0, 4.5, 2.4), Vector3(0.7, 0.9, 0.2), Color("2c2a34"), Basis(), false, {"outline": false})
	lv.keep_clear.append(Rect2(c.x - 6.0, c.z - 6.0, 12.0, 12.0))
	# the sails: a hub and four arms with lattice sails, turning slowly (level.gd _process)
	var yaw := atan2(0.55, 0.83)
	var hub := Node3D.new()
	hub.position = c + Vector3(0, 8.4, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 3.0)
	hub.basis = Basis(Vector3.UP, yaw)
	lv.add_child(hub)
	var wood := Toon.mat(WOOD2, true)
	var cloth := Toon.mat(Color("f4ecd8"), true)
	for i in 4:
		var arm := Node3D.new()
		arm.rotation.z = i * PI * 0.5
		hub.add_child(arm)
		_mesh(arm, Vector3(0, 4.6, 0), Vector3(0.28, 9.2, 0.22), wood)
		_mesh(arm, Vector3(0.65, 5.8, 0.0), Vector3(1.2, 6.2, 0.05), cloth)
		for k in 4:
			_mesh(arm, Vector3(0.65, 3.0 + k * 1.6, 0.04), Vector3(1.25, 0.08, 0.06), wood)
	_mesh(hub, Vector3.ZERO, Vector3(0.6, 0.6, 0.9), wood)
	lv.windmill_blades = hub

func _mesh(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

# ---------------- the Spire Ruins ----------------

func _ruins() -> void:
	var cc := World.RUINS
	var y := World.height(cc.x, cc.y)
	var st: Dictionary = lv.STONE_OPTS
	var cols := [Color("e6dccb"), Color("d4c9b6"), Color("ccc0ab")]
	# a ring of broken walls with gaps at the south (the way in) and the north-east
	var gaps := [PI * 0.5, PI * 0.5 - 0.35, PI * 0.5 + 0.35, -PI * 0.25]
	var k := 0
	for i in 12:
		var a := TAU * i / 12.0
		var skip := false
		for g in gaps:
			if absf(angle_difference(a, g)) < 0.2:
				skip = true
		if skip:
			continue
		var p := Vector3(cc.x + cos(a) * 9.5, y, cc.y + sin(a) * 9.5)
		var hgt: float = [1.4, 2.6, 4.6, 1.9, 3.3, 5.2, 2.2][k % 7]
		k += 1
		var yaw := -a + PI * 0.5
		lv.bx(p, Vector3(5.2, hgt, 1.3), cols[k % 3], yaw, true, st)
		if hgt > 2.5:                                          # a broken top: a lower tooth beside the high part
			lv.bx(p + Basis(Vector3.UP, yaw) * Vector3(1.6, 0, 0), Vector3(1.6, hgt + 0.9, 1.3), cols[(k + 1) % 3], yaw, true, st)
	# columns: some standing, some snapped, some fallen
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(cc.x + cos(a) * 5.6, y, cc.y + sin(a) * 5.6)
		var hh: float = [4.4, 1.8, 3.2, 4.4, 2.4, 1.2, 4.0, 2.8][i]
		lv.cl(p, 0.5, 0.55, hh, cols[i % 3], true, st, 10)
		lv.cl(p, 0.7, 0.7, 0.3, Color("cbbfa8"), false, st, 10)
		if hh > 3.5:
			lv.cl(p + Vector3(0, hh, 0), 0.75, 0.6, 0.35, Color("cbbfa8"), false, st, 10)
	for fp in [[Vector3(-3.0, 0.5, 3.2), 0.5], [Vector3(2.8, 0.5, -2.0), 1.9]]:                  # fallen drums lying on the floor
		var yaw: float = fp[1]
		lv.cyl(Vector3(cc.x + fp[0].x, y + 0.5, cc.y + fp[0].z), 0.5, 0.5, 2.6, Color("d4c9b6"), true, st, 10, Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5))
	# the old tower: a stump with a jagged top and a stair of blocks winding up round it to the view
	lv.cl(Vector3(cc.x, 0, cc.y - 1.0), 3.3, 3.5, 7.0, Color("e0d6c2"), true, st, 14)
	for i in 9:
		var a := TAU * i / 9.0
		var tp := Vector3(cc.x + cos(a) * 3.1, y + 7.0, cc.y - 1.0 + sin(a) * 3.1)
		lv.bx(tp, Vector3(1.5, [0.9, 0.4, 1.4, 0.7, 0.2, 1.1, 0.5, 1.3, 0.8][i], 1.0), cols[i % 3], -a + PI * 0.5, false, st, false)
	for i in 15:
		var a := PI * 0.1 + i * 0.36
		var sp := Vector3(cc.x + cos(a) * 4.9, 0, cc.y - 1.0 + sin(a) * 4.9)
		var top := 0.5 + i * 0.5
		lv.bx(Vector3(sp.x, y - 0.3, sp.z), Vector3(1.7, top + 0.6, 1.5), cols[i % 3], -a + PI * 0.5, true, st, false)
	# the gateway at the south: two pillars and a cracked lintel
	for sx in [-1.0, 1.0]:
		lv.bx(Vector3(cc.x + sx * 2.5, 0, cc.y + 9.5), Vector3(1.1, 4.6, 1.1), cols[0], 0.0, true, st)
	lv.box(Vector3(cc.x + 0.8, y + 4.6 + 0.4, cc.y + 9.5), Vector3(4.0, 0.8, 1.3), cols[1], Basis(Vector3.UP, 0.0), true, st)
	lv.bx(Vector3(cc.x + 3.0, 0, cc.y + 11.0), Vector3(1.8, 0.9, 1.0), cols[2], 0.4, true, st)
	# an altar, the flagged floor and rubble
	lv.bx(Vector3(cc.x - 3.5, 0, cc.y - 6.5), Vector3(2.2, 1.1, 1.1), Color("d8cfc0"), 0.3, true, st)
	lv.cyl(Vector3(cc.x, y + 0.05, cc.y), 8.2, 8.2, 0.12, Color("cfc4b0"), false, {"use_tri": true, "tri_tex": lv.COBBLE_TEX, "tri_scale": 0.5, "outline": false, "nomap": true})
	for i in 26:
		var a := rng.randf() * TAU
		var rr := rng.randf_range(2.0, 12.0)
		var p := Vector3(cc.x + cos(a) * rr, 0, cc.y + sin(a) * rr)
		var s := rng.randf_range(0.35, 1.1)
		lv.bx(p, Vector3(s * 1.2, s * 0.7, s), cols[i % 3], rng.randf() * TAU, s > 0.8, {"width": 1.5, "nomap": true})
	lv.keep_clear.append(Rect2(cc.x - 14.0, cc.y - 14.0, 28.0, 28.0))
	lv.map_circles.append([cc, 1.0, "hill"])

# ---------------- the goblin den ----------------

# A palisade ring of sharpened logs on level ground in the north-eastern hills (M4.3b), a gate gap facing the ruins road with two taller gate posts and a
# beam, three hide tents (the chief's is the big one, opposite the gate), a campfire (emissive flame, no light), crates, barrels, bones and a totem.
# Static and merged like the ruins; the palisade's collision is a ring of box segments (not one body per log). Always built: it is cheap scenery.
# Its own random generator, so the scatter built after it is the same as before.
func _den() -> void:
	var cc := World.DEN
	var cy := World.height(cc.x, cc.y)
	var r := World.DEN_R
	var g := World.DEN_GATE
	var rg := RandomNumberGenerator.new()
	rg.seed = 4303
	var wood := [Color("7a5636"), Color("6a4a30"), Color("84603c")]
	var dark := Color("3b2a1d")
	var po := {"nomap": true}
	var no_ol := {"nomap": true, "outline": false}
	var glow := {"emission": 0.95, "outline": false, "rim": 0.0, "noshadow": true, "nomap": true}
	var bone := Color("e4dcc6")
	var gate_half := 2.5 / r                                  # the gap: 5 m wide
	# the posts: close together along the circle, every one a different height, a sharp tip on each; none in the gate
	var n := 82
	for i in n:
		var a := TAU * (float(i) + 0.5) / float(n)
		if absf(angle_difference(a, g)) < gate_half + 0.015:
			continue
		var p := Vector2(cc.x + cos(a) * r, cc.y + sin(a) * r)
		var h := rg.randf_range(3.0, 3.9)
		var col: Color = wood[i % 3]
		lv.cl(Vector3(p.x, 0, p.y), 0.31, 0.34, h, col, false, po, 6)
		var gy := World.height(p.x, p.y)
		lv.cyl(Vector3(p.x, gy + h + 0.28, p.y), 0.02, 0.31, 0.56, col.darkened(0.12), false, po, 6)
	# the solid ring: box segments between the gate's posts, a rail of lashed logs along each at head height
	var segs := 44
	for i in segs:
		var a := TAU * (float(i) + 0.5) / float(segs)
		if absf(angle_difference(a, g)) < gate_half + 0.02:
			continue
		var p := Vector2(cc.x + cos(a) * r, cc.y + sin(a) * r)
		var gy := World.height(p.x, p.y)
		var yaw := -a + PI * 0.5
		var seg_len := TAU * r / float(segs) + 0.3
		lv.collider(Vector3(p.x, gy - 0.3, p.y), Vector3(seg_len, 3.6, 0.75), yaw)
		lv.box(Vector3(p.x, gy + 1.7, p.y), Vector3(seg_len, 0.16, 0.16), dark, Basis(Vector3.UP, yaw), false, po)
	# the gate: two tall posts and a beam across with skulls
	var gd := Vector2(cos(g), sin(g))
	var gt := Vector2(-gd.y, gd.x)                              # along the palisade at the gate
	var gp := cc + gd * r
	for sd in [-1.0, 1.0]:
		var q: Vector2 = gp + gt * sd * (2.5 + 0.35)
		lv.cl(Vector3(q.x, 0, q.y), 0.5, 0.55, 5.6, wood[1], true, po, 8)
		lv.cyl(Vector3(q.x, World.height(q.x, q.y) + 5.6 + 0.4, q.y), 0.03, 0.5, 0.8, wood[1].darkened(0.12), false, po, 8)
	var by := World.height(gp.x, gp.y) + 4.7
	lv.box(Vector3(gp.x, by, gp.y), Vector3(0.3, 0.4, 6.4), dark, Basis(Vector3.UP, -g), false, po)       # (a box's z is along the palisade after this yaw)
	for sd in [-1.6, 0.0, 1.6]:                                 # skulls hanging from the beam on short ropes, facing out
		var q: Vector2 = gp + gt * sd + gd * 0.3
		lv.box(Vector3(q.x, by - 0.45, q.y), Vector3(0.05, 0.5, 0.05), dark, Basis(), false, no_ol)
		_skull(Vector3(q.x, by - 0.9, q.y), Vector3(gd.x, 0, gd.y), 1.0)
	# the fire: a ring of stones, crossed logs, a flame and a hot core (emissive; the den adds no light)
	lv.collider(Vector3(cc.x, cy - 0.2, cc.y), Vector3(1.9, 0.7, 1.9), 0.0)
	lv.cyl(Vector3(cc.x, cy + 0.05, cc.y), 2.0, 2.0, 0.08, Color("5a4630"), false, no_ol, 20)
	for i in 9:
		var a := TAU * float(i) / 9.0
		lv.bx(Vector3(cc.x + cos(a) * 0.95, 0, cc.y + sin(a) * 0.95), Vector3(0.42, 0.3, 0.36), Color("8a8780"), -a, false, no_ol)
	for k in 3:
		lv.bx(Vector3(cc.x, 0, cc.y), Vector3(1.5, 0.2, 0.2), wood[k % 3].darkened(0.3), k * PI / 3.0 + 0.3, false, no_ol)
	for fl in [[Vector2(0.0, 0.0), 0.2, 0.82, Color("c8400a")], [Vector2(0.22, 0.1), 0.15, 0.56, Color("e0701a")], [Vector2(-0.18, 0.16), 0.15, 0.62, Color("d85a10")],
			[Vector2(0.02, -0.22), 0.14, 0.5, Color("e89a24")], [Vector2(0.04, 0.03), 0.1, 0.5, Color("f0c030")]]:      # a cluster of tongues, hot yellow in the heart
		var fp: Vector2 = cc + fl[0]
		lv.cl(Vector3(fp.x, 0, fp.y), 0.02, fl[1], fl[2], fl[3], false, glow, 5)
	# the tents: hide over a ridge, the door facing the fire; the big one stands opposite the gate
	var big_apex := Vector3.ZERO
	for t in World.DEN_TENTS:
		var a: float = t[0]
		var sz: Vector3 = t[2]
		var tp := Vector2(cc.x + cos(a) * float(t[1]), cc.y + sin(a) * float(t[1]))
		var yaw := atan2(-cos(a), -sin(a))
		var fwd := Vector3(sin(yaw), 0, cos(yaw))               # the ridge's direction, pointing at the fire
		var low := 1e9
		for off in [Vector3.ZERO, fwd * sz.z * 0.5, -fwd * sz.z * 0.5, Vector3(fwd.z, 0, -fwd.x) * sz.x * 0.5, -Vector3(fwd.z, 0, -fwd.x) * sz.x * 0.5]:
			low = minf(low, World.height(tp.x + off.x, tp.y + off.z))
		var pos := Vector3(tp.x, low - 0.12 + sz.y * 0.5, tp.y)
		lv.prism(pos, sz, yaw, t[3], true, po)
		var door := Vector3(tp.x, low + sz.y * 0.25, tp.y) + fwd * (sz.z * 0.5 + 0.02)
		lv.box(door, Vector3(sz.x * 0.34, sz.y * 0.5, 0.12), Color("1d1511"), Basis(Vector3.UP, yaw), false, no_ol)
		if t == World.DEN_TENTS[0]:
			big_apex = Vector3(tp.x, low - 0.12 + sz.y, tp.y)
		for sd in [-1.0, 1.0]:                                   # two crossed door poles
			var pp: Vector3 = pos + fwd * (sz.z * 0.5 + 0.1) + Vector3(fwd.z, 0, -fwd.x) * sd * sz.x * 0.32
			lv.cl(Vector3(pp.x, low - 0.12, pp.z), 0.07, 0.09, sz.y + 0.8, dark, false, no_ol, 5)
	lv.cl(big_apex - Vector3(0, 0.1, 0), 0.04, 0.06, 0.8, dark, false, no_ol, 5, false)             # a skull on a short pole at the big tent's peak
	_skull(big_apex + Vector3(0, 0.95, 0), Vector3(cos(g), 0, sin(g)), 1.3)
	# crates, barrels, a rack of spears and bones round the camp
	for j in World.DEN_JUNK:
		var a: float = j[0]
		var jp := Vector3(cc.x + cos(a) * float(j[1]), 0, cc.y + sin(a) * float(j[1]))
		if int(j[2]) == 2:
			lv.cl(jp, 0.42, 0.45, 0.95, Color("6b4a32"), true, po, 9)
			lv.cl(jp + Vector3(0, 0.95, 0), 0.4, 0.4, 0.06, dark, false, no_ol, 9)
		else:
			var s := 0.9 if int(j[2]) == 0 else 0.7
			lv.bx(jp, Vector3(s, s, s), Color("a8794e"), rg.randf() * TAU, true, po)
	for i in 10:                                                  # skulls and bones, trodden into the dirt
		var a := rg.randf() * TAU
		var rr := rg.randf_range(3.0, 11.0)
		var bp := Vector3(cc.x + cos(a) * rr, 0, cc.y + sin(a) * rr)
		if rr > 6.5 and absf(angle_difference(a, g)) < 0.35:        # keep the way in from the gate clear
			continue
		if i % 3 == 0:
			_skull(Vector3(bp.x, World.height(bp.x, bp.z) + 0.1, bp.z), Vector3(cos(a + 1.0), 0, sin(a + 1.0)), 0.55)
		else:
			lv.bx(bp, Vector3(0.5, 0.07, 0.09), bone, rg.randf() * TAU, false, no_ol)
	var tt := World.DEN_TOTEM_AT                                           # a totem inside the gate: a pole of skulls and red rag
	lv.cl(Vector3(tt.x, 0, tt.y), 0.28, 0.34, 4.6, Color("5c4028"), true, po, 7)
	var ty := World.height(tt.x, tt.y)
	for k in 3:                                                  # skulls stacked on the pole, facing the gate
		_skull(Vector3(tt.x + cos(g) * 0.3, ty + 2.2 + k * 0.8, tt.y + sin(g) * 0.3), Vector3(cos(g), 0, sin(g)), 1.0)
	lv.box(Vector3(tt.x, ty + 4.4, tt.y), Vector3(1.4, 0.12, 0.7), Color("a02a22"), Basis(Vector3.UP, -g), false, no_ol)
	lv.keep_clear.append(Rect2(cc.x - 20.0, cc.y - 20.0, 40.0, 40.0))

# a skull: a rounded cranium, a jaw block and two dark eye sockets on the side that faces `face` (a unit vector in x, z); `s` scales it
func _skull(c: Vector3, face: Vector3, s: float) -> void:
	var bone := Color("e4dcc6")
	var ol := {"nomap": true, "outline": false}
	var side := Vector3(-face.z, 0, face.x)
	lv.sphere(c, 0.2 * s, bone, false, ol)
	lv.box(c + face * 0.1 * s - Vector3(0, 0.17 * s, 0), Vector3(0.18, 0.1, 0.18) * s, bone, Basis(Vector3.UP, atan2(face.x, face.z)), false, ol)
	for sd in [-1.0, 1.0]:
		lv.box(c + face * 0.17 * s + side * sd * 0.075 * s + Vector3(0, 0.02 * s, 0), Vector3(0.07, 0.08, 0.05) * s, Color("1d1511"), Basis(Vector3.UP, atan2(face.x, face.z)), false, ol)

# ---------------- the cave ----------------

func _cave() -> void:
	var c := World.CAVE
	var y := World.CAVE_Y                                       # the hill is cut back to a flat apron at this height (world.gd cave_pad)
	var rock := Color("8f8478")
	var dark := Color("575049")
	var so: Dictionary = lv.STONE_OPTS
	# the stone portal in the cut: two pillars and a lintel round a 4 m wide, 4.6 m high mouth; a cap block fills the two height-field cells left out
	# over the passage (world.gd cave_hole) up to the hill's face, so nothing but rock shows above the lintel
	for sz in [-1.0, 1.0]:
		lv.box(Vector3(c.x + 1.2, y + 4.0, c.y + sz * 3.2), Vector3(3.2, 8.0, 2.4), rock, Basis(), true, so)
	lv.box(Vector3(c.x + 2.2, y + 6.6, c.y), Vector3(4.4, 4.0, 8.8), rock, Basis(), true, so)
	lv.box(Vector3(c.x + 3.2, y + 11.6, c.y), Vector3(1.8, 6.8, 4.4), rock, Basis(Vector3.BACK, -0.14), true, so)      # leans back with the hill
	var room := World.CAVE_ROOM
	var x0 := c.x + 2.4                                         # the passage behind the pillars runs to the chamber
	var x1 := room.position.x + 0.2
	lv.box(Vector3((x0 + x1) * 0.5, y + 5.4, c.y), Vector3(x1 - x0, 1.6, 6.8), dark, Basis(), true, so)   # its roof (4.6 m clear above the floor, like the mouth; the hill is above)
	for sz in [-1.0, 1.0]:
		lv.box(Vector3((x0 + x1) * 0.5, y + 2.4, c.y + sz * 2.6), Vector3(x1 - x0, 4.8, 1.2), dark, Basis(), true, so)
	lv.box(Vector3((c.x - 0.8 + x1) * 0.5, y - 0.6, c.y), Vector3(x1 - (c.x - 0.8), 1.2, 4.4), Color("6a6159"), Basis(), true, so)     # the passage floor, from the mouth
	# the chamber: floor, four walls and a roof, all thick so nothing can be seen or walked through; the hill covers it
	var cx := room.position.x + room.size.x * 0.5
	var cz := room.position.y + room.size.y * 0.5
	var hh := 6.0                                               # the roof's top stays under the hill's surface all round (cavetest)
	var wt := 2.4                                               # wall thickness: the collider's steep edge (world.gd cave_pit) lies inside it
	lv.box(Vector3(cx, y - 0.6, cz), Vector3(room.size.x + wt * 2.0, 1.2, room.size.y + wt * 2.0), Color("6a6159"), Basis(), true, so)
	lv.box(Vector3(cx, y + hh + 0.6, cz), Vector3(room.size.x + wt * 2.0, 1.2, room.size.y + wt * 2.0), dark, Basis(), true, so)
	for sz in [-1.0, 1.0]:                                      # north and south
		lv.box(Vector3(cx, y + hh * 0.5, cz + sz * (room.size.y * 0.5 + wt * 0.5)), Vector3(room.size.x + wt * 2.0, hh + 2.4, wt), dark, Basis(), true, so)
	lv.box(Vector3(room.position.x + room.size.x + wt * 0.5, y + hh * 0.5, cz), Vector3(wt, hh + 2.4, room.size.y), dark, Basis(), true, so)      # east
	for sz in [-1.0, 1.0]:                                      # west, either side of the passage
		var zl := room.size.y * 0.5 - 2.6
		lv.box(Vector3(room.position.x - wt * 0.5, y + hh * 0.5, cz + sz * (zl * 0.5 + 2.6)), Vector3(wt, hh + 2.4, zl), dark, Basis(), true, so)
	# stalagmites and fallen rock so the room is not a box; pale crystals to the north and a lantern corner to the south (the two lights)
	var cr := RandomNumberGenerator.new()
	cr.seed = 187
	for sp in [Vector2(-5.5, -6.5), Vector2(-1.5, 6.0), Vector2(5.0, -3.0), Vector2(7.5, 5.5), Vector2(1.5, -8.0), Vector2(-7.5, 3.5)]:
		var h := cr.randf_range(1.8, 4.4)
		lv.cl(Vector3(cx + sp.x, y, cz + sp.y), 0.0, cr.randf_range(0.7, 1.1), h, rock, true, so, 7, false)
	for sp in [Vector2(-8.6, -8.4), Vector2(8.6, -8.6), Vector2(8.4, 8.5), Vector2(-8.6, 8.6), Vector2(0.0, -9.2), Vector2(9.0, 0.0), Vector2(-3.0, 9.1)]:
		var s := cr.randf_range(1.1, 2.0)
		lv.bx(Vector3(cx + sp.x, y, cz + sp.y), Vector3(s * 1.4, s * 0.9, s), rock, cr.randf() * TAU, true, so, false)
	var glow := {"emission": 0.4, "outline": false, "rim": 0.0, "noshadow": true}
	for k in 5:
		lv.bx(Vector3(cx - 1.5 + k * 1.1, y, cz - 9.0 + (k % 2) * 0.5), Vector3(0.28, 0.9 + (k % 3) * 0.5, 0.28), Color("5aa8e0"), cr.randf() * TAU, false, glow, false)
	for gx in [2.0, 3.2]:
		lv.bx(Vector3(cx + gx, y, cz + 9.1), Vector3(0.3, 0.8, 0.3), Color("ffb860"), cr.randf() * TAU, false, glow, false)
	# two lights at most (Compatibility lights every object in range again), switched on with the cave and faded out with distance
	var lights := Node3D.new()
	lights.visible = false
	lv.add_child(lights)
	for e in [[Vector3(cx - 4.0, y + 4.2, cz + 6.0), Color(1.0, 0.78, 0.5), 0.55, 15.0], [Vector3(cx + 2.0, y + 4.5, cz - 6.5), Color(0.55, 0.78, 1.0), 0.45, 14.0]]:
		var l := OmniLight3D.new()
		l.position = e[0]
		l.light_color = e[1]
		l.light_energy = e[2]
		l.omni_range = e[3]
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 70.0
		l.distance_fade_length = 15.0
		lights.add_child(l)
	lv.cave_lights = lights
	# boarded shut until the Squeaks in the Cave job is taken (level.gd set_cave_open): planks, braces, a dark panel, a warning and a collider, one node
	var gate := Node3D.new()
	lv.add_child(gate)
	lv.cave_gate = gate
	# the boards are ONE mesh (vertex colours, no outline, no shadow): the first version was eight meshes and cost 47 draws at the mouth
	var parts: Array = [[Vector3(c.x + 0.5, y + 2.1, c.y), Vector3(0.5, 4.2, 3.96), Color("08060a"), Basis()]]     # the dark inside
	for i in 5:
		parts.append([Vector3(c.x - 0.3, y + 0.8 + i * 0.75, c.y), Vector3(0.16, 0.34, 3.9), PLANK if i % 2 == 0 else WOOD, Basis()])
	for sz in [-1.0, 1.0]:
		parts.append([Vector3(c.x - 0.45, y + 2.3, c.y + sz * 1.0), Vector3(0.14, 4.6, 0.3), WOOD2, Basis(Vector3.RIGHT, sz * 0.25)])
	var gv := PackedVector3Array()
	var gn := PackedVector3Array()
	var gc := PackedColorArray()
	var gi := PackedInt32Array()
	for pt in parts:
		var bm := BoxMesh.new()
		bm.size = pt[1]
		var arr := bm.get_mesh_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var base := gv.size()
		for k in vs.size():
			gv.append(pt[0] + (pt[3] as Basis) * vs[k])
			gn.append((pt[3] as Basis) * ns[k])
			gc.append(pt[2])
		for ix in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
			gi.append(base + ix)
	var garr := []
	garr.resize(Mesh.ARRAY_MAX)
	garr[Mesh.ARRAY_VERTEX] = gv
	garr[Mesh.ARRAY_NORMAL] = gn
	garr[Mesh.ARRAY_COLOR] = gc
	garr[Mesh.ARRAY_INDEX] = gi
	var gm := ArrayMesh.new()
	gm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, garr)
	var gmi := MeshInstance3D.new()
	gmi.mesh = gm
	gmi.material_override = Toon.mat(Color.WHITE, false, {"use_vcol": true, "outline": false})
	gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.add_child(gmi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.2, 4.5, 4.0)
	cs.shape = bs
	cs.position = Vector3(c.x - 0.6, y + 2.25, c.y)
	body.add_child(cs)
	gate.add_child(body)
	lv.cave_gate_shape = cs
	var lab := Label3D.new()
	lab.text = "CLOSED"
	lab.font_size = 60
	lab.pixel_size = 0.005
	lab.modulate = Color(0.95, 0.3, 0.2)
	lab.outline_size = 10
	lab.outline_modulate = Color(0.1, 0.03, 0.02)
	lab.position = Vector3(c.x - 0.55, y + 3.0, c.y)
	lab.rotation.y = -PI * 0.5
	gate.add_child(lab)
	# boulders and lanterns at the mouth
	for p in [Vector3(c.x - 3.0, 0, c.y - 6.0), Vector3(c.x - 2.5, 0, c.y + 6.5), Vector3(c.x - 1.0, 0, c.y - 8.5), Vector3(c.x - 1.0, 0, c.y + 9.0)]:
		lv._rock(p, rng.randf_range(1.8, 2.6))
	for sz in [-1.0, 1.0]:
		var lp := Vector3(c.x - 3.2, World.height(c.x - 3.2, c.y + sz * 3.6), c.y + sz * 3.6)
		lv.box(lp + Vector3(0, 0.9, 0), Vector3(0.12, 1.8, 0.12), IRON, Basis(), false, {"outline": false})
		lv.box(lp + Vector3(0, 2.0, 0), Vector3(0.28, 0.38, 0.28), Color("ffd98a"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})
	lv.keep_clear.append(Rect2(c.x - 10.0, c.y - 10.0, 34.0, 20.0))
	lv.map_circles.append([c, 1.0, "hill"])

# ---------------- the forest edge ----------------

func _forest_edge() -> void:
	var z := -134.0
	var y := World.height(0.0, z)
	# the barrier: a faint curtain of light between two rune stones across the road, closed for now
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.55, 0.8, 1.0, 0.3)
	m.emission_enabled = true
	m.emission = Color(0.4, 0.7, 1.0)
	m.emission_energy_multiplier = 0.6
	var qm := QuadMesh.new()
	qm.size = Vector2(30, 11)
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.material_override = m
	mi.position = Vector3(0, y + 5.0, z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lv.add_child(mi)
	var glow := Toon.mat(Color("bfe4ff"), true, {"emission": 0.9, "outline": false, "rim": 0.0})
	for sx in [-1.0, 1.0]:
		lv.bx(Vector3(sx * 15.5, 0, z), Vector3(2.0, 8.5, 2.0), Color("9a9ea8"), 0.0, true, lv.STONE_OPTS)
		lv.box(Vector3(sx * 15.5, y + 6.0, z + 1.03), Vector3(0.5, 2.2, 0.05), Color("bfe4ff"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})
		lv.box(Vector3(sx * 15.5, y + 3.2, z + 1.03), Vector3(1.0, 0.18, 0.05), Color("bfe4ff"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})
	# an invisible wall right across the forest so the sealed way cannot be walked round
	var wall := BoxShape3D.new()
	wall.size = Vector3(World.CLIFF_X - World.X0, 180.0, 1.0)          # from out in the sea to the cliff ridge
	var cs := CollisionShape3D.new()
	cs.shape = wall
	cs.position = Vector3((World.CLIFF_X + World.X0) * 0.5, 40.0, z - 0.5)
	lv.solid_body.add_child(cs)
	lv.keep_clear.append(Rect2(-18.0, z - 4.0, 36.0, 10.0))
	var lab := Label3D.new()
	lab.text = "The Whisperwood is sealed"
	lab.font_size = 40
	lab.pixel_size = 0.006
	lab.modulate = Color(0.8, 0.93, 1.0)
	lab.outline_size = 8
	lab.outline_modulate = Color(0.05, 0.1, 0.2)
	lab.position = Vector3(0, y + 8.6, z + 0.1)
	lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lv.add_child(lab)

# ---------------- the coast ----------------

func _coast() -> void:
	var y := 0.55
	for k in 8:                                                  # the pier: planks on posts running out over the water
		var x := -178.0 - k * 2.4
		lv.box(Vector3(x, y, 76.5), Vector3(2.5, 0.16, 3.0), PLANK if k % 2 == 0 else Color("94673f"), Basis(), false)
	lv.box(Vector3(-188.0, y - 0.08, 76.5), Vector3(20.0, 0.1, 3.0), WOOD2, Basis(), true, {"nomap": true})
	for k in 8:
		for sz in [-1.0, 1.0]:
			lv.box(Vector3(-178.0 - k * 2.4, y - 1.1, 76.5 + sz * 1.4), Vector3(0.25, 2.4, 0.25), WOOD2, Basis(), false)
	lv.cyl(Vector3(-197.0, y + 0.8, 75.2), 0.18, 0.18, 1.6, WOOD2, false, {}, 6)
	lv.box(Vector3(-197.0, y + 0.8, 77.8), Vector3(0.3, 1.6, 0.3), WOOD2, Basis(), false)
	# a rowing boat tied up on the north side, nets drying on a rack, barrels and crates
	var bp := Vector3(-191.0, -0.35, 79.6)
	lv.box(bp, Vector3(3.6, 0.5, 1.4), Color("8a5a3a"), Basis(Vector3.UP, 0.1), false)
	lv.box(bp + Vector3(0, 0.3, 0), Vector3(3.2, 0.1, 1.0), Color("c9a070"), Basis(Vector3.UP, 0.1), false)
	lv.box(bp + Vector3(1.9, 0.15, 0.1), Vector3(0.7, 0.4, 0.8), Color("8a5a3a"), Basis(Vector3.UP, 0.4), false)
	lv.box(bp + Vector3(0, 0.45, 0.8), Vector3(0.1, 0.1, 1.8), WOOD2, Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, 0.3), false)
	for sx in [-1.0, 1.0]:
		lv.bx(Vector3(-170.0 + sx * 2.5, 0, 69.0), Vector3(0.14, 2.2, 0.14), WOOD2, 0.0, false)
	lv.bx(Vector3(-170.0, 0, 69.0), Vector3(5.2, 0.1, 0.1), WOOD2, 0.0, false, {}, true)
	var net := Toon.mat(Color("8ea6a0"), true)
	_mesh(lv, Vector3(-170.0, World.height(-170.0, 69.0) + 1.1, 69.0), Vector3(4.6, 1.8, 0.04), net)
	for p in [Vector3(-181.0, y + 0.08, 75.4), Vector3(-181.6, y + 0.08, 78.0), Vector3(-184.5, y + 0.08, 78.0)]:
		lv.cl(p, 0.4, 0.4, 0.9, WOOD, false, {}, 10, false)
	lv.bx(Vector3(-186.0, y + 0.08, 75.3), Vector3(0.8, 0.8, 0.8), Color("b98a58"), 0.2, false, {}, false)
	lv.kit_house("house_small", Vector3(-160, 0, 62), PI * 0.5 + 0.35)
	lv.keep_clear.append(Rect2(-170.0, 55.0, 22.0, 30.0))

# ---------------- boulders on the beach ----------------

func _beach_rocks() -> void:
	rng.state = 3678424423314905445                             # as before MX.1 (the rim rocks drew first): the beach rocks stay put
	for i in 14:                                                # rocks on the beach and in the shallows
		var p := Vector3(-rng.randf_range(168.0, 190.0), 0, rng.randf_range(30.0, 120.0))
		if World.height(p.x, p.z) > 0.0 and not World.on_road(p.x, p.z, true, true) and Vector2(p.x, p.z).distance_to(Vector2(-186, 76)) > 14.0:
			lv._rock(p, rng.randf_range(0.8, 1.6))

# ---------------- the southern farmland (MX.1 stage B): scenery only ----------------

func _south() -> void:
	for f in SOUTH_FIELDS:
		_field(f)
		_fence(f.c, f.h + Vector2(1.6, 1.6))
	for h in [["house_cottage2", Vector3(40, 0, 326), PI * 0.5], ["barn", Vector3(36, 0, 352), PI * 0.5], ["house_small", Vector3(80, 0, 420), -PI * 0.5]]:
		lv.kit_house(h[0], h[1], h[2])
		var at: Vector3 = h[1]
		lv.keep_clear.append(Rect2(at.x - 8.0, at.z - 8.0, 16.0, 16.0))
	var r := RandomNumberGenerator.new()
	r.seed = 5151
	for l in HEDGES:
		var a: Vector2 = l[0]
		var b: Vector2 = l[1]
		var n := int(a.distance_to(b) / 1.3)
		for i in n + 1:
			var p := a.lerp(b, float(i) / n)
			lv._add_scatter(lv.NAT + "bush_common.glb", "bush", {"Leaves_TwistedTree": "BushGreen"},
					Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.9, 1.2)), Vector3(p.x, World.height(p.x, p.y), p.y)))
		lv.keep_clear.append(Rect2(a, Vector2.ZERO).expand(b).grow(1.2))

# a post and two rails round a field, a gap in the middle of the side that faces the road (x 58)
func _fence(c: Vector2, h: Vector2) -> void:
	var corners := [c + Vector2(-h.x, -h.y), c + Vector2(h.x, -h.y), c + Vector2(h.x, h.y), c + Vector2(-h.x, h.y)]
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		if (k == 1 and c.x < 58.0) or (k == 3 and c.x > 58.0):
			var m := (a + b) * 0.5
			var d := (b - a).normalized() * 2.2
			_rails(a, m - d)
			_rails(m + d, b)
		else:
			_rails(a, b)

func _rails(a: Vector2, b: Vector2) -> void:
	var len := a.distance_to(b)
	var n := maxi(int(ceilf(len / 3.0)), 1)
	var yaw := atan2(-(b.y - a.y), b.x - a.x)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		lv.bx(Vector3(p.x, 0, p.y), Vector3(0.18, 1.1, 0.18), WOOD2, yaw, false, {"outline": false})
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		var y0 := World.height(a.lerp(b, float(i) / n).x, a.lerp(b, float(i) / n).y)
		var y1 := World.height(a.lerp(b, float(i + 1) / n).x, a.lerp(b, float(i + 1) / n).y)
		var step := len / n
		var tilt := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, atan2(y1 - y0, step))
		for up in [0.55, 0.95]:
			lv.box(Vector3(p.x, (y0 + y1) * 0.5 + up, p.y), Vector3(sqrt(step * step + (y1 - y0) * (y1 - y0)), 0.1, 0.09), WOOD, tilt, false, {"outline": false})
	var mid := (a + b) * 0.5                                  # one thin collider along the run (the ground is level here)
	var shape := BoxShape3D.new()
	shape.size = Vector3(len, 1.2, 0.2)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, World.height(mid.x, mid.y) + 0.6, mid.y))
	lv.solid_body.add_child(cs)

# ---------------- the roads' ends at the passes ----------------

# where the barricade stands and which way the road runs on beyond it
static func barricade(id: String) -> Array:
	var pts := World.line(id)
	var end := pts[pts.size() - 1]
	return [end, (end - pts[pts.size() - 4]).normalized()]

func _barricades() -> void:
	var tw := Town.new()
	tw.lv = lv
	for id in World.BARRICADES:
		var at: Vector2 = barricade(id)[0]
		var dir: Vector2 = barricade(id)[1]
		var side := Vector2(-dir.y, dir.x)
		var yaw := atan2(-side.y, side.x)                       # a box's x along the barricade
		var y := World.height(at.x, at.y)
		for k in range(-3, 4):                                  # trestles of crossed stakes with two beams
			var p := at + side * k * 2.0
			for lean in [-0.5, 0.5]:
				lv.box(Vector3(p.x, World.height(p.x, p.y) + 0.8, p.y), Vector3(0.2, 2.0, 0.2), WOOD2, Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean), false)
		for up in [0.7, 1.25]:
			lv.box(Vector3(at.x, y + up, at.y), Vector3(12.6, 0.24, 0.16), Color("c23a36") if up > 1.0 else WOOD, Basis(Vector3.UP, yaw), false)
		var shape := BoxShape3D.new()
		shape.size = Vector3(12.8, 2.0, 0.6)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, y + 1.0, at.y))
		lv.solid_body.add_child(cs)
		var post := at - dir * 5.0 - side * 3.6                  # beside the road, its boards across the walker's view
		tw._signpost(Vector3(post.x, World.height(post.x, post.y), post.y), yaw, ["ROAD CLOSED", "Not yet open"])
		lv.keep_clear.append(Rect2(at.x - 8.0, at.y - 8.0, 16.0, 16.0))

# boulders along the beach beyond the old map's
func _coast_rocks() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 6262
	for i in 60:
		var p := Vector3(-r.randf_range(178.0, 205.0), 0.0, r.randf_range(130.0, 455.0) if i % 3 != 0 else r.randf_range(-128.0, -25.0))
		if World.height(p.x, p.z) > 0.0 and not World.on_road(p.x, p.z, true):
			lv._rock(p, r.randf_range(0.7, 1.9), -0.2, i % 3, r)

# ---------------- the edge of the land ----------------

# invisible walls the player cannot climb over: out in the sea in the west, just inside the rim's crest elsewhere, and along the cliff ridge
# between the sealed forest and the Crags (the barrier in _forest_edge closes the north)
func _bounds() -> void:
	_wall(Vector2(World.WALL_W, World.BARRIER_Z - 2.0), Vector2(World.WALL_W, World.WALL_S))
	_wall(Vector2(World.WALL_W, World.WALL_S), Vector2(World.WALL_E, World.WALL_S))
	_wall(Vector2(World.WALL_E, World.WALL_S), Vector2(World.WALL_E, World.WALL_N))
	_wall(Vector2(World.WALL_E, World.WALL_N), Vector2(World.CLIFF_X, World.WALL_N))
	_wall(Vector2(World.CLIFF_X, World.WALL_N), Vector2(World.CLIFF_X, World.BARRIER_Z))

# an axis-aligned wall from a to b, 4 m thick (the point a to b is its inner face's middle), from under the sea to far over any climb
func _wall(a: Vector2, b: Vector2) -> void:
	var d := b - a
	var mid := (a + b) * 0.5
	var sz := Vector3(maxf(absf(d.x), 4.0) + (4.0 if absf(d.x) > 0.1 else 0.0), 180.0, maxf(absf(d.y), 4.0) + (4.0 if absf(d.y) > 0.1 else 0.0))
	var shape := BoxShape3D.new()
	shape.size = sz
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(mid.x, 40.0, mid.y)
	lv.solid_body.add_child(cs)
