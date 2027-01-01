extends RefCounted
# The shape of the Meadowlands, shared by the level, the townsfolk, the monster camps and the tests: one height field (rolling hills, a
# flat town, a river and a lake carved below the sea level, a beach on the west, cliffs and a rim of hills round the rest), the roads and
# the town wall polygon. Everything that stands on the ground asks World.height(x, z). x runs east, z south; Aldwick sits at the origin.
# The height field is built once (a 513 x 513 grid, 2 m apart, x -288 to 736, z -512 to 512: MX.1) and the level turns it into the mesh
# and a HeightMapShape3D collider. Outside the old map (r 264 of the fountain) every other node is interpolated, so the far land is a 4 m field.

const X0 := -288.0                             # the grid's west and north edge; offsets from the first map (-240) are whole 8 m fog cells (6, 34)
const Z0 := -512.0
const SIZE := 1024.0
const CELL := 2.0
const N := 513                                 # SIZE / CELL + 1
const FINE_R := 264.0                          # heights are computed at every node inside this radius, at every other one beyond
# the edge of the playable land, where the invisible walls stand (outskirts.gd _bounds): the west one in the sea, the others just inside the
# rim's crest. North of the barrier the Whisperwood is sealed; a cliff ridge at CLIFF_X parts it from the Crags.
const WALL_W := -250.0
const WALL_E := 700.0
const WALL_S := 476.0
const WALL_N := -476.0
const BARRIER_Z := -134.5
const CLIFF_X := 236.0
# low places in the rim (stage B's roads end at them): north-east, east, south
const PASSES := [Vector2(520.0, -480.0), Vector2(704.0, 40.0), Vector2(60.0, 480.0)]
const SEA_Y := -0.5
const TOWN_FLAT := 72.0                        # the ground is exactly y = 0 inside this radius of the fountain

# Aldwick's wall: a closed ring of corner towers (the gaps are the two gates); the south gatehouse stands between the first two
const GATE_S := Vector2(0, 55)
const GATE_N := Vector2(0, -63)
const WALL := [Vector2(8, 55), Vector2(28, 48), Vector2(46, 34), Vector2(56, 12), Vector2(56, -12), Vector2(50, -36), Vector2(40, -53),
	Vector2(22, -62), Vector2(6, -63), Vector2(-6, -63), Vector2(-22, -62), Vector2(-40, -53), Vector2(-52, -36), Vector2(-57, -12),
	Vector2(-57, 12), Vector2(-47, 34), Vector2(-29, 48), Vector2(-8, 55)]

const SQUARE_R := 16.5
const CHURCH := Vector2(32, -42)                # the church's centre; it stands on a mound
const MOUND := Vector2(32, -38)
const RUINS := Vector2(158, -60)                # the hill with the old ruins
const CLIFF := Vector2(206, -26)                # the rock face with the cave
const CAVE := Vector2(187, -26)
const DEN := Vector2(118, -104)                 # the goblin den in the north-eastern hills: a palisade on level ground (M4.3b, outskirts.gd _den)
const DEN_R := 14.0                             # the palisade's radius
const DEN_GATE := 0.83                          # the gate's direction from the centre (radians in x, z): towards the ruins road
const DEN_CHIEF := Vector2(114.6, -107.7)       # where the goblin chief stands: in front of the big tent
# the den's furnishings, shared by the scenery (outskirts.gd _den) and the examiner's walking (examiner.gd): tents [angle, distance from the centre, size
# (width, height, length along the ridge), hide colour], the big one opposite the gate; crates and barrels [angle, distance, 0 big crate / 1 small crate / 2 barrel]
const DEN_TENTS := [[DEN_GATE + PI, 10.0, Vector3(5.2, 3.5, 6.0), Color("8a5e40")], [DEN_GATE + PI + 1.7, 10.2, Vector3(3.6, 2.5, 4.2), Color("a07850")],
	[DEN_GATE + PI - 1.7, 10.2, Vector3(3.6, 2.5, 4.2), Color("96704a")]]
const DEN_JUNK := [[DEN_GATE + PI + 0.62, 11.6, 0], [DEN_GATE + PI + 0.74, 11.5, 1], [DEN_GATE + PI - 0.62, 11.6, 1], [DEN_GATE + 1.9, 11.4, 0],
	[DEN_GATE + 2.05, 11.6, 2], [DEN_GATE - 1.9, 11.5, 2], [DEN_GATE + 0.9, 12.3, 1], [DEN_GATE - 1.0, 12.3, 0]]
const DEN_TOTEM_AT := Vector2(DEN.x + cos(DEN_GATE + 0.5) * 11.2, DEN.y + sin(DEN_GATE + 0.5) * 11.2)
const CAVE_Y := 5.0                             # the cave floor, and the levelled apron in front of the mouth (the hill is cut back to x 188.5)
const CAVE_ROOM := Rect2(195.5, -36.0, 20.0, 20.0)   # the chamber inside the hill (x, z), under 15 m or more of rock
const LAKE := Vector3(118, 44, 17)
const MILL := Vector2(-34, 128)
const FARM_C := Vector2(0, 122)
const FARM_H := Vector2(86, 34)
const BASE := Vector2(-64, 114)                # open meadow where the combat tests put their monsters

# kind "cobble" = streets of the town, "dirt" = country roads. w = width in metres.
const ROADS := [
	{"id": "main", "kind": "cobble", "w": 5.0, "pts": [Vector2(0, 58), Vector2(0, 50), Vector2(0, 43), Vector2(-4, 37), Vector2(-5, 30), Vector2(-2, 23), Vector2(0, 14)]},
	{"id": "ring", "kind": "cobble", "w": 4.0, "pts": [Vector2(-5, 31), Vector2(-17, 32), Vector2(-28, 26), Vector2(-35, 14), Vector2(-35, -2), Vector2(-31, -16),
		Vector2(-22, -26), Vector2(-11, -31), Vector2(0, -34), Vector2(11, -31), Vector2(22, -24), Vector2(30, -14), Vector2(35, -2), Vector2(35, 14),
		Vector2(29, 26), Vector2(18, 32), Vector2(7, 34), Vector2(-3, 36)]},
	{"id": "lane_nw", "kind": "cobble", "w": 3.4, "pts": [Vector2(-14, -11), Vector2(-19, -18), Vector2(-22, -26)]},
	{"id": "lane_ne", "kind": "cobble", "w": 3.4, "pts": [Vector2(14, -11), Vector2(18, -17), Vector2(22, -24)]},
	{"id": "church", "kind": "cobble", "w": 3.0, "pts": [Vector2(22, -24), Vector2(27, -28), Vector2(32, -30)]},
	{"id": "lane_se", "kind": "cobble", "w": 3.4, "pts": [Vector2(13, 13), Vector2(20, 20), Vector2(26, 28)]},
	{"id": "lane_sw", "kind": "cobble", "w": 3.4, "pts": [Vector2(-13, 13), Vector2(-21, 20), Vector2(-27, 27)]},
	{"id": "north_in", "kind": "cobble", "w": 4.0, "pts": [Vector2(0, -34), Vector2(0, -45), Vector2(0, -56), Vector2(0, -64)]},
	{"id": "south", "kind": "dirt", "w": 4.6, "pts": [Vector2(0, 58), Vector2(1, 66), Vector2(-1, 74), Vector2(0, 82), Vector2(0, 92), Vector2(3, 100), Vector2(9, 106)]},
	{"id": "farm_e", "kind": "dirt", "w": 3.4, "pts": [Vector2(9, 106), Vector2(16, 112), Vector2(26, 118), Vector2(36, 124), Vector2(48, 128), Vector2(62, 128)]},
	{"id": "farm_w", "kind": "dirt", "w": 3.4, "pts": [Vector2(9, 106), Vector2(2, 116), Vector2(-10, 124), Vector2(-24, 130), Vector2(-34, 128)]},
	{"id": "coast", "kind": "dirt", "w": 4.0, "pts": [Vector2(1, 66), Vector2(-18, 62), Vector2(-45, 60), Vector2(-80, 62), Vector2(-115, 68), Vector2(-148, 72), Vector2(-178, 74)]},
	{"id": "east", "kind": "dirt", "w": 4.0, "pts": [Vector2(1, 64), Vector2(24, 57), Vector2(52, 50), Vector2(78, 40), Vector2(96, 20), Vector2(112, -6), Vector2(126, -22),
		Vector2(140, -26), Vector2(152, -30)]},
	{"id": "ruins", "kind": "dirt", "w": 3.0, "pts": [Vector2(152, -30), Vector2(154, -40), Vector2(158, -49)]},
	{"id": "cave", "kind": "dirt", "w": 3.4, "pts": [Vector2(152, -30), Vector2(168, -24), Vector2(180, -25), Vector2(184, -26)]},
	{"id": "forest", "kind": "dirt", "w": 4.0, "pts": [Vector2(0, -64), Vector2(0, -74), Vector2(-5, -90), Vector2(-4, -108), Vector2(0, -124), Vector2(0, -134)]},
]
# the roads of the new land (MX.1 stage B), all dirt: each zone and pass is reached from the South Gate. Stamped after ROADS: the old map's
# scatter is decided without them (old_road_img), so only what stands on a new road is gone.
const NEW_ROADS := [
	{"id": "east_far", "kind": "dirt", "w": 4.0, "pts": [Vector2(152, -30), Vector2(162, -14), Vector2(174, 8), Vector2(188, 22), Vector2(208, 30), Vector2(240, 36),
		Vector2(300, 40), Vector2(380, 52), Vector2(470, 42), Vector2(560, 52), Vector2(640, 40), Vector2(694, 40)]},
	{"id": "crag", "kind": "dirt", "w": 3.4, "pts": [Vector2(152, -30), Vector2(140, -34), Vector2(127, -48), Vector2(122, -70), Vector2(134, -87), Vector2(158, -98),
		Vector2(190, -106), Vector2(220, -111), Vector2(252, -120), Vector2(278, -140), Vector2(300, -170), Vector2(324, -225), Vector2(368, -262), Vector2(420, -300),
		Vector2(448, -356), Vector2(486, -405), Vector2(510, -440), Vector2(520, -468)]},
	{"id": "south_far", "kind": "dirt", "w": 4.0, "pts": [Vector2(62, 128), Vector2(78, 135), Vector2(85, 150), Vector2(83, 172), Vector2(72, 198), Vector2(62, 236),
		Vector2(60, 300), Vector2(56, 360), Vector2(58, 420), Vector2(60, 468)]},
	{"id": "lake", "kind": "dirt", "w": 3.0, "pts": [Vector2(60, 300), Vector2(82, 310), Vector2(110, 316), Vector2(137, 319)]},
	{"id": "coast_n", "kind": "dirt", "w": 3.4, "pts": [Vector2(-148, 72), Vector2(-157, 56), Vector2(-161, 30), Vector2(-162, -20), Vector2(-160, -70), Vector2(-152, -118)]},
	{"id": "coast_s", "kind": "dirt", "w": 3.4, "pts": [Vector2(-24, 130), Vector2(-44, 138), Vector2(-68, 142), Vector2(-100, 148), Vector2(-130, 164), Vector2(-150, 192),
		Vector2(-162, 232), Vector2(-165, 300), Vector2(-164, 380), Vector2(-160, 440)]},
]
const BARRICADES := ["east_far", "crag", "south_far"]          # these roads end at a barricade before a pass (outskirts.gd)
const LAKE_S := Vector3(170, 320, 31)                           # the southern lake: centre and the radius of its water
# the Crags' rocky hills: x, z, radius, height
const CRAGS := [Vector4(305, -196, 26, 13), Vector4(392, -188, 30, 15), Vector4(345, -292, 34, 16), Vector4(466, -255, 28, 14), Vector4(566, -302, 40, 18),
	Vector4(628, -186, 30, 13), Vector4(428, -404, 34, 17), Vector4(596, -418, 30, 14), Vector4(296, -396, 36, 16), Vector4(652, -348, 26, 12),
	Vector4(540, -190, 24, 11), Vector4(372, -450, 24, 11)]
const RIVER := [Vector2(110, 52), Vector2(98, 67), Vector2(72, 77), Vector2(42, 80), Vector2(14, 81), Vector2(-14, 82), Vector2(-46, 80),
	Vector2(-80, 77), Vector2(-112, 82), Vector2(-146, 90), Vector2(-180, 92), Vector2(-214, 96)]
const BRIDGE := Vector2(0, 82)
const BRIDGE_Y := 0.8                           # the levelled ground at the bridge (the deck is above it: outskirts.gd)
# monster camps: kind, centre, count (levels rise with the distance from the town: slimes by the fields, wolves at the forest edge,
# goblins, skeletons and bats round the ruins and the cave, the yeti alone in the far southern meadow). An optional fourth entry is the floor height
# (null = the ground), a fifth the gate that fills it ("cave": while the cave is open; "den": once the goblin scouts are done; main.gd) and a sixth the
# spawn ring [min, max] in metres round the centre (default 0 to 6). The goblin scouts sit on the east road, 40 m from the wall.
const CAMPS := [["slime", Vector2(56, 153), 5], ["slime", Vector2(-30, 152), 4], ["wolf", Vector2(-20, -116), 3], ["goblin", Vector2(138, -24), 4],
	["skeleton", Vector2(174, -30), 3], ["bat", Vector2(172, -66), 3], ["yeti", Vector2(-60, 168), 1],
	["goblin_scout", Vector2(99, 15), 3], ["rat", Vector2(205, -27), 4, CAVE_Y, "cave"], ["bat", Vector2(209, -25), 3, CAVE_Y, "cave"],
	["den_goblin", DEN, 5, null, "den", Vector2(2.5, 5.5)], ["goblin_chief", DEN_CHIEF, 1, null, "den", Vector2(0.0, 0.4)],
	# MX.2 stage B: the camps of the new land (zonecamps.gd). Same six fields (no floor, no gate) and a seventh: "zone", "mix" (a kind per place, its size the
	# count), "elite" (the place that is one), "wander" (m), "path" (a pack's loop: the centre is its middle), "lv" (a fixed level, else camp_level of the
	# centre) and "respawn" (s after a death). Added at the end: the indexes above are used by name.
	# the Crags
	["skeleton", Vector2(350, -200), 5, null, "", Vector2(0.0, 6.0), {"zone": "crags", "mix": ["skeleton", "skeleton", "bat", "bat", "goblin"]}],
	["goblin", Vector2(400, -330), 5, null, "", Vector2(0.0, 6.0), {"zone": "crags", "mix": ["goblin", "goblin", "goblin_archer", "hobgoblin", "bat"], "elite": 3}],
	["orc", Vector2(480, -310), 4, null, "", Vector2(0.0, 6.0), {"zone": "crags", "mix": ["orc", "goblin", "goblin", "bat"]}],
	["orc", Vector2(515, -390), 6, null, "", Vector2(0.0, 6.0), {"zone": "crags", "mix": ["orc", "orc", "skeleton", "skeleton", "bat", "bat"], "elite": 0}],
	# the Downs, with the Hill Giant alone on his hill
	["goblin", Vector2(330, 5), 5, null, "", Vector2(0.0, 6.0), {"zone": "downs", "mix": ["goblin", "goblin", "goblin", "goblin_archer", "wolf"], "elite": 0}],
	["goblin", Vector2(385, 145), 4, null, "", Vector2(0.0, 6.0), {"zone": "downs", "mix": ["goblin", "goblin", "hobgoblin", "goblin_archer"]}],
	["wolf", Vector2(480, -15), 5, null, "", Vector2(0.0, 7.0), {"zone": "downs", "mix": ["wolf", "wolf", "wolf", "boar", "boar"], "elite": 0}],
	["hobgoblin", Vector2(565, 130), 5, null, "", Vector2(0.0, 6.0), {"zone": "downs", "mix": ["hobgoblin", "goblin", "goblin", "goblin_archer", "goblin_archer"]}],
	["hill_giant", Vector2(496, 128), 1, null, "", Vector2(0.0, 0.5), {"zone": "downs", "mix": ["hill_giant"], "lv": 14, "respawn": 900.0, "wander": 4.0}],
	# Southfields
	["boar", Vector2(-30, 290), 5, null, "", Vector2(0.0, 7.0), {"zone": "southfields", "mix": ["boar", "boar", "wolf", "wolf", "wolf"], "elite": 0}],
	["rat", Vector2(125, 380), 6, null, "", Vector2(0.0, 6.0), {"zone": "southfields", "mix": ["rat", "rat", "rat", "slime", "slime", "slime"]}],
	["wolf", Vector2(-60, 390), 4, null, "", Vector2(0.0, 6.0), {"zone": "southfields", "mix": ["wolf", "wolf", "boar", "boar"]}],
	# the coast, north and south (a narrow strip of beach: small rings, short wanders, off the coast road)
	["slime", Vector2(-182, -33), 5, null, "", Vector2(0.0, 3.0), {"zone": "coast_north", "mix": ["slime", "slime", "slime", "rat", "rat"], "wander": 3.0}],
	["rat", Vector2(-182, 15), 5, null, "", Vector2(0.0, 3.0), {"zone": "coast_north", "mix": ["rat", "rat", "rat", "slime", "slime"], "wander": 3.0}],
	["slime", Vector2(-188, 200), 5, null, "", Vector2(0.0, 5.0), {"zone": "coast_south", "mix": ["slime", "slime", "slime", "boar", "boar"], "wander": 4.0}],
	["rat", Vector2(-184, 320), 5, null, "", Vector2(0.0, 4.0), {"zone": "coast_south", "mix": ["rat", "rat", "rat", "boar", "boar"], "wander": 3.0}],
	["boar", Vector2(-184, 430), 5, null, "", Vector2(0.0, 4.0), {"zone": "coast_south", "mix": ["boar", "boar", "boar", "rat", "rat"], "elite": 0, "wander": 3.0}],
	# roaming packs: a loop off the roads, walked and fought as one
	["wolf", Vector2(450, 96), 4, null, "", Vector2(0.0, 4.0), {"zone": "downs", "mix": ["wolf", "wolf", "wolf", "wolf"],
		"path": [Vector2(432, 80), Vector2(468, 80), Vector2(468, 112), Vector2(432, 112)]}],
	["boar", Vector2(10, 326), 3, null, "", Vector2(0.0, 4.0), {"zone": "southfields", "mix": ["boar", "boar", "boar"],
		"path": [Vector2(-8, 310), Vector2(28, 310), Vector2(28, 342), Vector2(-8, 342)]}],
	["orc", Vector2(620, -250), 3, null, "", Vector2(0.0, 4.0), {"zone": "crags", "mix": ["orc", "orc", "goblin"],
		"path": [Vector2(607, -263), Vector2(633, -263), Vector2(633, -237), Vector2(607, -237)]}]]
# where the new zones lie (x, z): camps and packs stay in theirs
const ZONES := {"crags": Rect2(280, -440, 380, 260), "downs": Rect2(280, -65, 380, 280), "southfields": Rect2(-115, 235, 330, 190),
	"coast_north": Rect2(-215, -135, 65, 170), "coast_south": Rect2(-215, 150, 65, 320)}

# a zone camp's level by how far from the fountain it is (1 to 12)
static func camp_level(p: Vector2) -> int:
	return clampi(roundi(1.0 + (p.length() - 60.0) / 60.0), 1, 12)

static var grid := PackedFloat32Array()          # heights, row by row (z), N x N
static var shore := PackedFloat32Array()         # 1 at river, lake and beach sand, 0 away from water
static var road_img := PackedByteArray()         # RS x RS, R: dirt, G: cobble; filled by stamp_roads()
static var road_lines: Array = []                # [PackedVector2Array smoothed, width, kind, id]
static var old_road_img := PackedByteArray()     # road_img with ROADS only, while the level is built (level.gd _nature)
const RS := 2186                                 # the road mask: the first map's pixel grid (480 m over 1024 px), carried out over the new bounds
const ROAD_PX := 480.0 / 1024.0                  # (another pixel size would move road edges, and with them the old scatter)
const ROAD_X0 := -240.0 - 103.0 * ROAD_PX
const ROAD_Z0 := -240.0 - 581.0 * ROAD_PX
const ROAD_SIZE := RS * ROAD_PX

# a point of the den where nobody walks: the palisade (but not its gate), a tent, a crate or barrel, the totem, the fire. `pad` widens everything.
static func den_blocked(p: Vector2, pad := 0.0) -> bool:
	var d := p - DEN
	var r := d.length()
	if r > DEN_R - 0.9 - pad and r < DEN_R + 0.9 + pad and absf(angle_difference(d.angle(), DEN_GATE)) > 3.0 / DEN_R - pad * 0.05:
		return true
	if r < 1.7 + pad:
		return true
	for t in DEN_TENTS:
		var sz: Vector3 = t[2]
		if p.distance_to(DEN + Vector2(cos(float(t[0])), sin(float(t[0]))) * float(t[1])) < Vector2(sz.x, sz.z).length() * 0.5 + pad:
			return true
	for j in DEN_JUNK:
		if p.distance_to(DEN + Vector2(cos(float(j[0])), sin(float(j[0]))) * float(j[1])) < 0.9 + pad:
			return true
	return p.distance_to(DEN_TOTEM_AT) < 0.7 + pad

static func smoothstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func bump(d: float, plateau: float, base: float) -> float:
	return 1.0 - smoothstep(plateau, base, d)

static func rect_mask(x: float, z: float, c: Vector2, half: Vector2, fade: float) -> float:
	var dx := maxf(absf(x - c.x) - half.x, 0.0)
	var dz := maxf(absf(z - c.y) - half.y, 0.0)
	return 1.0 - smoothstep(0.0, fade, sqrt(dx * dx + dz * dz))

# a Catmull-Rom line through the points, a sample about every `step` metres
static func smooth(pts: Array, step := 1.5) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, n - 1)]
		var k := maxi(int(p1.distance_to(p2) / step), 1)
		for j in k:
			out.append(p1.cubic_interpolate(p2, p0, p3, float(j) / k))
	out.append(pts[n - 1])
	return out

static func _noise(sd: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = sd
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n

static func ensure() -> void:
	if grid.size() > 0:
		return
	var n1 := _noise(21, 0.0058)
	var n2 := _noise(22, 0.022)
	var n3 := _noise(23, 0.012)
	var n4 := _noise(24, 0.0075)
	# distance to the river, by stamping discs along its line onto the grid
	var rd := PackedFloat32Array()
	rd.resize(N * N)
	rd.fill(99.0)
	_old_nodes.clear()
	for p in smooth(RIVER, 1.5):
		var ci := int(roundf((p.x - X0) / CELL))
		var cj := int(roundf((p.y - Z0) / CELL))
		for j in range(maxi(cj - 6, 0), mini(cj + 7, N)):
			for i in range(maxi(ci - 6, 0), mini(ci + 7, N)):
				var d := Vector2(i * CELL + X0, j * CELL + Z0).distance_to(p)
				if d < rd[j * N + i]:
					rd[j * N + i] = d
	var far_rd := _road_distances()
	grid.resize(N * N)
	shore.resize(N * N)
	for j in N:
		var z := j * CELL + Z0
		for i in N:
			var x := i * CELL + X0
			var r2 := x * x + z * z
			if r2 >= FINE_R * FINE_R and (i % 2 != 0 or j % 2 != 0):
				continue                                                  # interpolated below
			var r := sqrt(r2)
			var a := n1.get_noise_2d(x, z)
			var b := n2.get_noise_2d(x, z)
			var h := maxf(3.2 + 2.8 * a + 0.8 * b, 1.0)
			var d: float = rd[j * N + i]
			var dl := 1e9
			if r < FINE_R:                                                # everything here is local to the old map
				h = lerpf(h, 1.2 + 0.15 * b, rect_mask(x, z, FARM_C, FARM_H, 16.0))        # the farmland is nearly level
				h = lerpf(h, 0.0, 1.0 - smoothstep(TOWN_FLAT, TOWN_FLAT + 26.0, r))         # the town is flat
				h = lerpf(h, BRIDGE_Y, rect_mask(x, z, BRIDGE, Vector2(10.0, 24.0), 12.0))       # level ground at the bridge
				h += 3.0 * bump(Vector2(x, z).distance_to(MILL), 4.0, 14.0)
				h += 3.2 * bump(Vector2(x, z).distance_to(MOUND), 9.0, 16.0)
				h += 13.0 * bump(Vector2(x, z).distance_to(RUINS), 10.0, 36.0)
				h += 17.0 * bump(Vector2(x, z).distance_to(CLIFF), 12.0, 22.0) * (0.8 + 0.4 * (0.5 + 0.5 * n3.get_noise_2d(x * 4.0, z * 4.0)))
				h = minf(h, lerpf(-2.6, h, smoothstep(2.8, 9.0, d)))
				dl = Vector2(x, z).distance_to(Vector2(LAKE.x, LAKE.y))
				h = minf(h, lerpf(-2.8, h, smoothstep(10.0, 27.0, dl)))
			# how much of the first map's edge is kept here: all of it within r 182 of the fountain, over the cave hill and on the west coast
			var west := rect_mask(x, z, Vector2(-230.0, 20.0), Vector2(70.0, 120.0), 30.0)
			var cave := rect_mask(x, z, Vector2(200.0, -25.0), Vector2(30.0, 35.0), 25.0)
			var old := maxf(maxf(1.0 - smoothstep(182.0, 196.0, r), west), cave)
			var beach := 0.0
			var ho := h
			var hn := h
			if old > 0.0:
				var c := -x / maxf(r, 1.0)
				var bw := smoothstep(0.62, 0.92, c)
				var rf := maxf(1.0 - smoothstep(182.0, 194.0, r), cave)             # the old ring of hills ends just past the kept ground
				if rf > 0.0:
					ho += (10.0 + 10.0 * (0.5 + 0.5 * n3.get_noise_2d(x * 1.7, z * 1.7))) * exp(-pow((r - 208.0) / 15.0, 2.0)) * (1.0 - bw) * rf
				ho = lerpf(ho, -4.0, smoothstep(170.0, 225.0, r) * bw)
				ho = lerpf(ho, -8.0, smoothstep(226.0, 244.0, r) * west)             # the old sea ring stays only in the west
				beach = bw * (1.0 - smoothstep(0.5, 1.6, ho)) * smoothstep(150.0, 176.0, r)
			if old < 1.0:
				hn = _outer_land(h, x, z, n3, n4, far_rd[j * N + i])
				beach = lerpf(smoothstep(-150.0, -180.0, x) * (1.0 - smoothstep(0.5, 1.6, hn)), beach, old)
			h = lerpf(hn, ho, old)
			h = lerpf(h, CAVE_Y, cave_pad(x, z))                                         # last, so the rim's ridge cannot lift the apron
			grid[j * N + i] = h
			var sh := maxf(1.0 - smoothstep(7.0, 9.5, d), 1.0 - smoothstep(19.0, 23.0, dl))
			sh = maxf(sh, 1.0 - smoothstep(LAKE_S.z + 2.0, LAKE_S.z + 6.0, Vector2(x, z).distance_to(Vector2(LAKE_S.x, LAKE_S.y))))
			shore[j * N + i] = maxf(sh, beach)
	_fill_coarse()
	_river_d = rd

# distance from the new roads (to 30 m), per node: the zones keep their hills off them
static func _road_distances() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(N * N)
	out.fill(30.0)
	for r in NEW_ROADS:
		for p in smooth(r.pts, 4.0):
			var ci := int(roundf((p.x - X0) / CELL))
			var cj := int(roundf((p.y - Z0) / CELL))
			for j in range(maxi(cj - 13, 0), mini(cj + 14, N)):
				for i in range(maxi(ci - 13, 0), mini(ci + 14, N)):
					var d := Vector2(i * CELL + X0, j * CELL + Z0).distance_to(p)
					if d < out[j * N + i]:
						out[j * N + i] = d
	return out

# the far land's odd nodes, halfway between the computed ones (the same split as the 4 m mesh, so ground and collider agree)
static func _fill_coarse() -> void:
	for j in N:
		var z := j * CELL + Z0
		for i in N:
			if i % 2 == 0 and j % 2 == 0:
				continue
			var x := i * CELL + X0
			if x * x + z * z < FINE_R * FINE_R:
				continue
			var a := j * N + i
			var u := a
			var v := a
			if j % 2 == 0:
				u = a - 1
				v = a + 1
			elif i % 2 == 0:
				u = a - N
				v = a + N
			else:
				u = a - N + 1
				v = a + N - 1
			grid[a] = (grid[u] + grid[v]) * 0.5
			shore[a] = (shore[u] + shore[v]) * 0.5

# The land outside the old map (MX.1): rolling hills, the zones' own shaping, the west beach running north and south, the cliff
# ridge between the sealed forest and the Crags, and the rim of hills that falls to the sea on the north, east and south.
static func _outer_land(h: float, x: float, z: float, n3: FastNoiseLite, n4: FastNoiseLite, road: float) -> float:
	h = maxf(h + 3.5 * n4.get_noise_2d(x, z) + 0.6, 1.0)
	h = _zone_crags(h, x, z, n3, road)
	h = _zone_downs(h, x, z, n3, road)
	h = _zone_south(h, x, z, n3)
	var crag := 14.0 + 7.0 * n3.get_noise_2d(x * 3.0, z * 5.0) + 3.0 * n4.get_noise_2d(x * 7.0, z * 9.0)          # an uneven crest
	h += crag * bump(absf(x - 232.0), 3.0, 18.0) * smoothstep(-134.0, -160.0, z)          # the cliff ridge
	h = lerpf(h, -4.0, smoothstep(170.0, 225.0, -x))                                     # the beach
	h = lerpf(h, -8.0, smoothstep(236.0, 262.0, -x))
	var de := minf(minf(X0 + SIZE - x, Z0 + SIZE - z), z - Z0)                           # to the grid's north, east or south edge
	var land := smoothstep(-205.0, -150.0, x)                                            # no rim where the sea already is
	if de < 90.0 and land > 0.0:
		var ridge := (10.0 + 10.0 * (0.5 + 0.5 * n3.get_noise_2d(x * 1.7, z * 1.7))) * exp(-pow((de - 32.0) / 15.0, 2.0))
		h += ridge * land * pass_gap(x, z)
		h = lerpf(h, -8.0, smoothstep(28.0, 14.0, de) * land)
	return h

# how much of the rim's ridge stands here: little at the three passes
static func pass_gap(x: float, z: float) -> float:
	var k := 1.0
	for p in PASSES:
		k *= 1.0 - 0.85 * bump(Vector2(x, z).distance_to(p), 10.0, 45.0)
	return k

# the zones: the Crags in the north-east (steep rocky hills and outcrops), the Downs in the east (round grassy hills), the level farmland
# and the lake in the south
static func _zone_crags(h: float, x: float, z: float, n3: FastNoiseLite, road: float) -> float:
	var m := rect_mask(x, z, Vector2(470.0, -310.0), Vector2(190.0, 130.0), 40.0)
	if m <= 0.0:
		return h
	var up := 0.0
	for c in CRAGS:
		var d := Vector2(x - c.x, z - c.y)
		if d.length_squared() < c.z * c.z * 1.7:
			var r: float = c.z * (1.0 + 0.22 * sin(d.angle() * 3.0 + c.x))          # not a round hill
			up = maxf(up, c.w * bump(d.length(), r * 0.35, r))
	up += 14.0 * maxf(n3.get_noise_2d(x * 2.6 + 900.0, z * 2.6) - 0.2, 0.0)          # small outcrops between them
	return h + up * m * smoothstep(6.0, 22.0, road)

static func _zone_downs(h: float, x: float, z: float, n3: FastNoiseLite, road: float) -> float:
	var m := rect_mask(x, z, Vector2(470.0, 75.0), Vector2(190.0, 140.0), 45.0)
	if m <= 0.0:
		return h
	var roll := 2.0 + 7.5 * n3.get_noise_2d(x * 1.15 + 500.0, z * 1.15)
	return maxf(h + roll * m * (0.35 + 0.65 * smoothstep(2.0, 24.0, road)), 1.0)

static func _zone_south(h: float, x: float, z: float, n3: FastNoiseLite) -> float:
	h = lerpf(h, 2.0 + 0.5 * n3.get_noise_2d(x * 2.0, z * 2.0), rect_mask(x, z, Vector2(50.0, 330.0), Vector2(165.0, 95.0), 55.0))
	var d := Vector2(x - LAKE_S.x, z - LAKE_S.y).length()
	if d < LAKE_S.z + 16.0:
		var e := d + 3.0 * n3.get_noise_2d(x * 5.0, z * 5.0)                      # a ragged bank
		h = minf(h, lerpf(-2.8, maxf(h, 1.6), smoothstep(LAKE_S.z - 9.0, LAKE_S.z + 9.0, e)))
	return h

# inside the walls at the edge of the playable land (a saved position outside them is moved to the South Gate)
static func playable(x: float, z: float) -> bool:
	return x > WALL_W and x < WALL_E and z > WALL_N and z < WALL_S

# The cave inside the hill needs a hole in the ground: a height field cannot hold a tunnel (its steep foot would stand in the passage). level.gd
# leaves out the two cells of the mouth (x 188 to 190, z -28 to -24) in the mesh and the collider, sinks the collider under the whole cave (nodes
# x 188 to 216, z -36 to -16) and puts a triangle mesh of the same surface, minus the hole, in its place. Indices are grid nodes (cells by their corner).
static func cave_pit(i: int, j: int) -> bool:
	var x := i * CELL + X0
	var z := j * CELL + Z0
	return x >= 188.0 and x <= 216.0 and z >= -36.0 and z <= -16.0

static func cave_hole(i: int, j: int) -> bool:
	return i * CELL + X0 == 188.0 and (j * CELL + Z0 == -28.0 or j * CELL + Z0 == -26.0)

# the apron before the cave mouth: flat at the cave floor from x 178 to 188.5 (the hill is cut back there), easing into the slope on the west
static func cave_pad(x: float, z: float) -> float:
	var dw := maxf(178.0 - x, 0.0) / 6.0
	var de := maxf(x - 188.5, 0.0) / 1.5
	var dz := maxf(absf(z - CAVE.y) - 6.0, 0.0) / 5.0
	return 1.0 - smoothstep(0.0, 1.0, sqrt(dw * dw + de * de + dz * dz))

# ground height at a point (bilinear on the 2 m grid)
static func height(x: float, z: float) -> float:
	ensure()
	var fx := clampf((x - X0) / CELL, 0.0, N - 1.001)
	var fz := clampf((z - Z0) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00: float = grid[j * N + i]
	var h10: float = grid[j * N + i + 1]
	var h01: float = grid[(j + 1) * N + i]
	var h11: float = grid[(j + 1) * N + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

# Where a townsperson (a 0.3 m capsule) cannot stand: a 0.4 m grid over the town, filled by level.gd from the static colliders (houses, stalls,
# trees, the wall, the fountain rim) grown by the capsule radius. The townsfolk walk on the height field and ask this grid instead of
# sweeping a capsule over the ground collider every physics step (that was 3.7 ms of the 4.2 ms step on the web).
const BLOCK_R := 70.0
const BLOCK_CELL := 0.4
const BLOCK_N := 350                                  # BLOCK_R * 2 / BLOCK_CELL
static var block := PackedByteArray()

static func block_at(x: float, z: float) -> bool:
	if block.is_empty():
		return false
	var i := int((x + BLOCK_R) / BLOCK_CELL)
	var j := int((z + BLOCK_R) / BLOCK_CELL)
	if i < 0 or j < 0 or i >= BLOCK_N or j >= BLOCK_N:
		return false
	return block[j * BLOCK_N + i] != 0

static func ground(p: Vector3) -> Vector3:
	return Vector3(p.x, height(p.x, p.z), p.z)

static func slope(x: float, z: float) -> float:
	var e := 1.5
	var dx := (height(x + e, z) - height(x - e, z)) / (2.0 * e)
	var dz := (height(x, z + e) - height(x, z - e)) / (2.0 * e)
	return sqrt(dx * dx + dz * dz)

# ---- the first map's ground (before MX.1) ----
# level.gd makes its old scatter decisions on this, so its random stream, and with it every bush, rock and tuft of the old area, stays as
# it was. Same as height() up to r 178; further out it is the old formula, ring of hills and sea ring included, on the old 480 m square.
static var _river_d := PackedFloat32Array()
static var _old_nodes := {}

static func old_height(x: float, z: float) -> float:
	ensure()
	if x * x + z * z < 178.0 * 178.0:
		return height(x, z)
	var fx := (clampf(x, -240.0, 239.998) - X0) / CELL
	var fz := (clampf(z, -240.0, 239.998) - Z0) / CELL
	var i := int(fx)
	var j := int(fz)
	return lerpf(lerpf(_old_node(i, j), _old_node(i + 1, j), fx - i), lerpf(_old_node(i, j + 1), _old_node(i + 1, j + 1), fx - i), fz - j)

static func old_slope(x: float, z: float) -> float:
	var e := 1.5
	var dx := (old_height(x + e, z) - old_height(x - e, z)) / (2.0 * e)
	var dz := (old_height(x, z + e) - old_height(x, z - e)) / (2.0 * e)
	return sqrt(dx * dx + dz * dz)

static func _old_node(i: int, j: int) -> float:
	var key := j * N + i
	if _old_nodes.has(key):
		return _old_nodes[key]
	if _old_nodes.is_empty():
		_old_nodes[-1] = [_noise(21, 0.0058), _noise(22, 0.022), _noise(23, 0.012)]
	var n: Array = _old_nodes[-1]
	var x := i * CELL + X0
	var z := j * CELL + Z0
	var r := sqrt(x * x + z * z)
	var n3: FastNoiseLite = n[2]
	var h := maxf(3.2 + 2.8 * (n[0] as FastNoiseLite).get_noise_2d(x, z) + 0.8 * (n[1] as FastNoiseLite).get_noise_2d(x, z), 1.0)
	var b := (n[1] as FastNoiseLite).get_noise_2d(x, z)
	h = lerpf(h, 1.2 + 0.15 * b, rect_mask(x, z, FARM_C, FARM_H, 16.0))
	h = lerpf(h, 0.0, 1.0 - smoothstep(TOWN_FLAT, TOWN_FLAT + 26.0, r))
	h = lerpf(h, BRIDGE_Y, rect_mask(x, z, BRIDGE, Vector2(10.0, 24.0), 12.0))
	h += 3.0 * bump(Vector2(x, z).distance_to(MILL), 4.0, 14.0)
	h += 3.2 * bump(Vector2(x, z).distance_to(MOUND), 9.0, 16.0)
	h += 13.0 * bump(Vector2(x, z).distance_to(RUINS), 10.0, 36.0)
	h += 17.0 * bump(Vector2(x, z).distance_to(CLIFF), 12.0, 22.0) * (0.8 + 0.4 * (0.5 + 0.5 * n3.get_noise_2d(x * 4.0, z * 4.0)))
	h = minf(h, lerpf(-2.6, h, smoothstep(2.8, 9.0, _river_d[key])))
	h = minf(h, lerpf(-2.8, h, smoothstep(10.0, 27.0, Vector2(x, z).distance_to(Vector2(LAKE.x, LAKE.y)))))
	var bw := smoothstep(0.62, 0.92, -x / maxf(r, 1.0))
	h += (10.0 + 10.0 * (0.5 + 0.5 * n3.get_noise_2d(x * 1.7, z * 1.7))) * exp(-pow((r - 208.0) / 15.0, 2.0)) * (1.0 - bw)
	h = lerpf(h, -4.0, smoothstep(170.0, 225.0, r) * bw)
	h = lerpf(h, -8.0, smoothstep(226.0, 244.0, r))
	h = lerpf(h, CAVE_Y, cave_pad(x, z))
	_old_nodes[key] = h
	return h

static func in_town(x: float, z: float, margin := 0.0) -> bool:
	if margin == 0.0:
		return Geometry2D.is_point_in_polygon(Vector2(x, z), PackedVector2Array(WALL))
	# a margin inside the wall: shrink toward the centre
	var s := 1.0 - margin / 58.0
	return Geometry2D.is_point_in_polygon(Vector2(x, z) / s, PackedVector2Array(WALL))

# ---- roads ----

static func lines() -> Array:
	if road_lines.is_empty():
		for r in ROADS + NEW_ROADS:
			road_lines.append([smooth(r.pts, 1.5), r.w, r.kind, r.id])
	return road_lines

static func line(id: String) -> PackedVector2Array:
	for l in lines():
		if l[3] == id:
			return l[0]
	return PackedVector2Array()

# draws the roads (and the square) into road_img (RGB8) for the ground shader: R = dirt, G = cobble, B = ploughed fields. The value is 0.5 at the road's edge and
# ramps over 1.6 m, so the shader can cut it there with a smooth edge.
static func stamp_roads() -> void:
	if road_img.size() > 0:
		return
	road_img.resize(RS * RS * 3)
	road_img.fill(0)
	var all := lines()
	for k in all.size():
		if k == ROADS.size():                                  # the old map's roads and square alone, for its scatter
			_disc(Vector2.ZERO, SQUARE_R, 1)
			old_road_img = road_img.duplicate()
		var l: Array = all[k]
		var pts: PackedVector2Array = l[0]
		var ch := 1 if l[2] == "cobble" else 0
		var half: float = l[1] * 0.5
		var prev := Vector2(1e9, 1e9)
		for p in pts:
			if p.distance_to(prev) < 1.1:
				continue
			prev = p
			_disc(p, half, ch)

static func reset_roads() -> void:
	road_img = PackedByteArray()
	old_road_img = PackedByteArray()

static func _disc(c: Vector2, r: float, ch: int) -> void:
	var s := 1.0 / ROAD_PX
	var px := (c.x - ROAD_X0) * s
	var py := (c.y - ROAD_Z0) * s
	var rp := (r + 1.0) * s
	var inv := 1.0 / s
	for j in range(maxi(int(py - rp), 0), mini(int(py + rp) + 1, RS)):
		var dy := j + 0.5 - py
		for i in range(maxi(int(px - rp), 0), mini(int(px + rp) + 1, RS)):
			var dx := i + 0.5 - px
			var d := sqrt(dx * dx + dy * dy) * inv                      # metres from the centre
			var b := int(clampf(0.5 + (r - d) / 1.6, 0.0, 1.0) * 255.0)
			var o := (j * RS + i) * 3 + ch
			if b > road_img[o]:
				road_img[o] = b

# true near a road: wide = within about 2 m of its edge, otherwise on the road itself. old: as before the new roads (MX.1 stage B)
static func on_road(x: float, z: float, wide := true, old := false) -> bool:
	stamp_roads()
	var img := old_road_img if old and old_road_img.size() > 0 else road_img
	if _road_at(img, x, z):
		return true
	if wide:
		for k in 6:
			var a := TAU * k / 6.0
			if _road_at(img, x + cos(a) * 2.6, z + sin(a) * 2.6):
				return true
	return false

static func _road_at(img: PackedByteArray, x: float, z: float) -> bool:
	var s := 1.0 / ROAD_PX
	var i := int((x - ROAD_X0) * s)
	var j := int((z - ROAD_Z0) * s)
	if i < 0 or j < 0 or i >= RS or j >= RS:
		return false
	var o := (j * RS + i) * 3
	return img[o] > 127 or img[o + 1] > 127

# the cobbles of the town, for townsfolk to walk to: along the streets and on the square (never the fountain)
static var _spots: Array = []
static func npc_spots() -> Array:
	if _spots.is_empty():
		for l in lines():
			if l[2] != "cobble" or l[3] == "north_in":
				continue
			var pts: PackedVector2Array = l[0]
			var k := 0
			while k < pts.size():
				if pts[k].length() > SQUARE_R + 1.0 and in_town(pts[k].x, pts[k].y, 4.0):
					_spots.append(Vector3(pts[k].x + (k % 3 - 1) * 0.5, 0.0, pts[k].y))
				k += 4
		for k in 14:
			var a := TAU * k / 14.0 + 0.2
			_spots.append(Vector3(cos(a), 0, sin(a)) * (13.5 if k % 2 == 0 else 6.0))
	return _spots

# a ploughed field (a rotated rectangle) into the blue channel
static func stamp_field(c: Vector2, half: Vector2, yaw: float) -> void:
	stamp_roads()
	var s := 1.0 / ROAD_PX
	var ext := (half.length() + 1.0) * s
	var px := (c.x - ROAD_X0) * s
	var py := (c.y - ROAD_Z0) * s
	var cs := cos(yaw)
	var sn := sin(yaw)
	for j in range(maxi(int(py - ext), 0), mini(int(py + ext) + 1, RS)):
		for i in range(maxi(int(px - ext), 0), mini(int(px + ext) + 1, RS)):
			var dx := (i + 0.5 - px) / s
			var dz := (j + 0.5 - py) / s
			var lx := dx * cs - dz * sn                          # into the field's own axes
			var lz := dx * sn + dz * cs
			var d := maxf(absf(lx) - half.x, absf(lz) - half.y)
			var b := int(clampf(0.5 - d / 1.6, 0.0, 1.0) * 255.0)
			var o := (j * RS + i) * 3 + 2
			if b > road_img[o]:
				road_img[o] = b
