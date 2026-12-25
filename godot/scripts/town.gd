extends RefCounted
# Aldwick, the starting village: a stone wall with towers and two gates, the cobbled market square (fountain, stalls, notice board) with
# the guild hall, the shop, the inn and the smithy facing it, winding streets, a church on a mound, and homes in rows along the streets
# with fenced gardens, barrels, crates, washing lines and lamp posts. Built by level.gd with its merged-box and kit helpers.

const World := preload("res://scripts/world.gd")
const Sides := preload("res://scripts/sidequests.gd")
const CARVED := Color("fff4e4")
const WOOD := Color("7b4a33")
const WOOD2 := Color("5a3826")
const PLANK := Color("a8794e")
const IRON := Color("3b3b44")
const GOLD := Color("e0ad4a")
const CLOTH := [Color("d0483f"), Color("3f95a0"), Color("e08a3a"), Color("6a8fd0"), Color("f0d67a"), Color("8cc063")]
const HOME_KITS := ["house_cottage", "house_small", "house_timber", "house_plaster2", "house_balcony", "house_manor", "house_cottage2", "house_long",
	"house_cottage", "house_small", "house_balcony", "house_timber"]

var lv: Node3D
var placed: Array = []                  # [centre Vector2, radius]: ground taken by buildings
var homes: Array = []                   # {"kit", "c", "yaw", "w", "l", "f"}
var rng := RandomNumberGenerator.new()

func build(level: Node3D) -> void:
	lv = level
	rng.seed = 311
	for id in lv.SPOTS:
		var s: Dictionary = lv.SPOTS[id]
		var d: Array = lv.HOUSES[s.kit]
		placed.append([Vector2(s.pos.x, s.pos.z), maxf(d[0], d[1]) * 0.62 + 1.0])
	placed.append([Vector2.ZERO, World.SQUARE_R + 1.5])
	placed.append([World.CHURCH, 13.0])
	placed.append([World.GATE_S + Vector2(0, -4), 9.0])
	placed.append([World.GATE_N + Vector2(0, 4), 7.0])
	_square()
	for id in lv.SPOTS:
		var s: Dictionary = lv.SPOTS[id]
		lv.kit_house(s.kit, s.pos, s.yaw)
	_civic_yards()
	_church()
	_wall()
	_gate_south()
	_gate_north()
	_homes()
	_gardens()
	_lamps_and_trees()
	_weeping_well()                        # M4.7b: last, so the homes and trees stand where they did before
	_hero_statue()
	_diary()
	_reeds()
	lv.keep_clear.append(Rect2(-19, -19, 38, 38))
	lv.blips = [[Vector2(0, -22), Color("f0c419"), "Guild"], [Vector2(World.RUINS.x, World.RUINS.y), Color("a970ff"), "Ruins"],
		[Vector2(World.CAVE.x, World.CAVE.y), Color("ff8a2a"), "Cave"], [Vector2(0, -134), Color("38d6e0"), "Forest"],
		[Vector2(-178, 74), Color("5a8cff"), "Coast"]]

# ---------------- the market square ----------------

func _square() -> void:
	lv.cyl(Vector3(0, 0.4, 0), 3.2, 3.4, 0.8, CARVED, true, lv.STONE_OPTS)
	lv.cyl(Vector3(0, 0.62, 0), 2.8, 2.8, 0.4, Color("5fb6d6"), false, {"emission": 0.25, "outline": false, "rim": 0.0, "ripple": 0.12, "spec": 1.0})
	lv.cyl(Vector3(0, 1.6, 0), 0.35, 0.45, 2.4, CARVED, true, lv.STONE_OPTS)
	lv.cyl(Vector3(0, 2.4, 0), 1.1, 0.4, 0.3, CARVED, false, lv.STONE_OPTS)
	lv.sphere(Vector3(0, 3.0, 0), 0.6, GOLD, false)
	# four market stalls on the diagonals, the counters facing the fountain
	var specs := [[Color("d0483f"), "apples"], [Color("3f95a0"), "bread"], [Color("e08a3a"), "pots"], [Color("6a8fd0"), "cloth"]]
	for k in 4:
		var a := deg_to_rad(45.0 + 90.0 * k)
		var c := Vector3(cos(a), 0, sin(a)) * 9.5
		_stall(c, atan2(-c.x, -c.z), specs[k][0], specs[k][1])
	# a notice board beside the main street's mouth, benches, a cart and flowering trees round the edge
	_notice_board(Vector3(-9.5, 0, 12.5), deg_to_rad(205.0))
	_bench(Vector3(-5.2, 0, 4.2), atan2(5.2, -4.2))
	_bench(Vector3(5.2, 0, -4.2), atan2(-5.2, 4.2))
	for a in [-18.0, 18.0, 162.0, 198.0, 112.0, 68.0]:
		var p := Vector3(cos(deg_to_rad(a)), 0, sin(deg_to_rad(a))) * 14.6
		lv.tree(p, 1.0, 2)
		_planter(Vector3(cos(deg_to_rad(a + 8.0)), 0, sin(deg_to_rad(a + 8.0))) * 14.2)
	lv.map_circles.append([Vector2.ZERO, World.SQUARE_R, "road"])

func _at(c: Vector3, yaw: float, l: Vector3) -> Vector3:
	return c + Basis(Vector3.UP, yaw) * l

func _stall(c: Vector3, yaw: float, tone: Color, goods: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	for sx in [-1.5, 1.5]:
		for sz in [-1.05, 1.05]:
			lv.box(_at(c, yaw, Vector3(sx, 1.25, sz)), Vector3(0.16, 2.5, 0.16), WOOD2, b, false)
	lv.box(_at(c, yaw, Vector3(0, 0.48, 0.75)), Vector3(3.0, 0.96, 0.7), WOOD, b, true, {"nomap": true})
	lv.box(_at(c, yaw, Vector3(0, 0.99, 0.75)), Vector3(3.2, 0.08, 0.95), PLANK, b, false)
	lv.box(_at(c, yaw, Vector3(0, 0.7, -1.0)), Vector3(3.0, 1.4, 0.3), WOOD, b, true, {"nomap": true})
	lv.box(_at(c, yaw, Vector3(0, 1.45, -0.95)), Vector3(3.0, 0.07, 0.5), PLANK, b, false)
	# the awning: stripes sloping down toward the customers, a scalloped fringe
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(12.0))
	for i in 6:
		var col := tone if i % 2 == 0 else Color("f6ead2")
		var x := -1.4 + i * 0.56
		lv.box(_at(c, yaw, Vector3(x, 2.62, 0.0)), Vector3(0.56, 0.06, 2.9), col, b * tilt, false)
		lv.box(_at(c, yaw, Vector3(x, 2.27, 1.43)), Vector3(0.56, 0.26, 0.04), col, b, false)
	match goods:
		"apples":
			for i in 7:
				lv.sphere(_at(c, yaw, Vector3(-1.2 + i * 0.4, 1.17, 0.6 + (i % 2) * 0.2)), 0.12, Color("d63a30") if i % 3 else Color("93c94a"))
		"bread":
			for i in 5:
				lv.box(_at(c, yaw, Vector3(-1.1 + i * 0.55, 1.1, 0.7)), Vector3(0.38, 0.16, 0.2), Color("c98a4a"), b * Basis(Vector3.UP, 0.3 * (i % 2)), false)
		"pots":
			for i in 5:
				lv.cyl(_at(c, yaw, Vector3(-1.1 + i * 0.55, 1.2, 0.7)), 0.18, 0.12, 0.3, Color("c8683a") if i % 2 else Color("e4a050"), false, {}, 8)
		"cloth":
			for i in 4:
				lv.box(_at(c, yaw, Vector3(-1.1 + i * 0.7, 1.12, 0.7)), Vector3(0.5, 0.2, 0.4), CLOTH[(i + 2) % 6], b, false)
	var mark := Node3D.new()                        # posts and awning have no collider: the plaque's camera steers round this spot (hud.gd)
	mark.position = c
	mark.add_to_group("view_block")
	lv.add_child(mark)
	_lantern(_at(c, yaw, Vector3(1.5, 2.15, 1.05)))
	_barrel(_at(c, yaw, Vector3(2.1, 0, -0.4)))
	_crate(_at(c, yaw, Vector3(-2.0, 0, -0.5)), yaw + 0.3, 0.7)
	lv.keep_clear.append(Rect2(c.x - 3.0, c.z - 3.0, 6.0, 6.0))

func _lantern(p: Vector3) -> void:
	lv.box(p, Vector3(0.22, 0.3, 0.22), Color("ffd98a"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})

func _barrel(p: Vector3) -> void:
	lv.cl(p, 0.4, 0.4, 0.9, WOOD, true, {}, 10)
	for y in [0.2, 0.7]:
		lv.cl(p + Vector3(0, y, 0), 0.43, 0.43, 0.06, IRON, false, {"outline": false}, 10)

func _crate(p: Vector3, yaw: float, s: float) -> void:
	lv.bx(p, Vector3(s, s, s), Color("b98a58"), yaw, true, {"nomap": true})

func _bench(c: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	lv.box(Vector3(c.x, 0.5, c.z), Vector3(1.8, 0.08, 0.5), PLANK, b, false)
	lv.box(Vector3(c.x, 0.85, c.z) + b * Vector3(0, 0, -0.22), Vector3(1.8, 0.4, 0.06), PLANK, b, false)
	for sx in [-0.75, 0.75]:
		lv.box(Vector3(c.x, 0.25, c.z) + b * Vector3(sx, 0, 0), Vector3(0.1, 0.5, 0.45), WOOD2, b, false)
	lv.collider(Vector3(c.x, 0, c.z), Vector3(1.8, 0.6, 0.5), yaw)

func _planter(p: Vector3) -> void:
	lv.cl(p, 0.55, 0.45, 0.5, Color("b8a07c"), true, {}, 10)
	for i in 5:
		var a := TAU * i / 5.0
		lv.sphere(p + Vector3(cos(a) * 0.25, 0.62 + 0.04 * (i % 2), sin(a) * 0.25), 0.2, CLOTH[(i + 1) % 6], false)

func _notice_board(c: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for sx in [-1.0, 1.0]:
		lv.box(_at(c, yaw, Vector3(sx, 1.3, 0)), Vector3(0.2, 2.6, 0.2), WOOD2, b, false)
	lv.box(_at(c, yaw, Vector3(0, 1.9, 0.02)), Vector3(2.4, 1.4, 0.1), WOOD, b, false)
	lv.collider(c, Vector3(2.4, 2.0, 0.4), yaw)
	lv.prism(_at(c, yaw, Vector3(0, 2.85, 0.1)), Vector3(2.9, 0.55, 0.9), yaw, Color("d0483f"))
	for i in 6:
		var px := -0.8 + (i % 3) * 0.8
		var py := 1.55 + (i / 3) * 0.6
		lv.box(_at(c, yaw, Vector3(px, py, 0.09)), Vector3(0.42, 0.5, 0.03), Color("f4ecd8") if i % 2 == 0 else Color("e8d9a8"), b * Basis(Vector3.BACK, 0.08 * (i - 3)), false)
	# M4.7b: the old missing-person notice, curled and faded, with a child's face drawn on it
	lv.box(_at(c, yaw, Vector3(0.0, 1.88, 0.12)), Vector3(0.46, 0.62, 0.02), Color("d9c58c"), b * Basis(Vector3.BACK, -0.06), false)
	lv.box(_at(c, yaw, Vector3(0.0, 2.09, 0.14)), Vector3(0.34, 0.08, 0.01), Color("9a3a30"), b * Basis(Vector3.BACK, -0.06), false, {"outline": false})
	lv.sphere(_at(c, yaw, Vector3(0.0, 1.88, 0.12)), 0.09, Color("8a6a4a"))
	var lab := Label3D.new()
	lab.text = "NOTICES"
	lab.font_size = 44
	lab.pixel_size = 0.004
	lab.modulate = Color(0.95, 0.85, 0.5)
	lab.outline_size = 8
	lab.outline_modulate = Color(0.2, 0.1, 0.05)
	lab.position = _at(c, yaw, Vector3(0, 2.52, 0.17))
	lab.basis = Basis(Vector3.UP, yaw)
	lv.add_child(lab)
	lv.keep_clear.append(Rect2(c.x - 2.0, c.z - 2.0, 4.0, 4.0))

# yards of the four enterable buildings: barrels, crates, a cart
func _civic_yards() -> void:
	_flour_store()
	_hideout()
	_barrel(Vector3(-5.6, 0, -15.0))
	_barrel(Vector3(-6.3, 0, -15.5))
	_crate(Vector3(5.8, 0, -15.2), 0.4, 0.8)
	_crate(Vector3(5.2, 0, -14.6), 1.0, 0.6)
	_wagon(Vector3(19.0, 0, -11.0), 0.9)
	_barrel(Vector3(18.6, 0, 6.0))
	_crate(Vector3(18.4, 0, 5.0), 0.2, 0.7)
	_barrel(Vector3(-18.5, 0, -6.0))
	_barrel(Vector3(-18.7, 0, 7.0))
	_crate(Vector3(-18.6, 0, 8.0), 0.5, 0.7)
	_barrel(Vector3(6.2, 0, 21.0))
	_crate(Vector3(6.4, 0, 31.0), 0.3, 0.8)
	# the smith's forge-yard: an anvil on a stump and a quench trough
	lv.cl(Vector3(6.4, 0, 25.5), 0.35, 0.4, 0.6, WOOD, true, {}, 8)
	lv.bx(Vector3(6.4, 0.6, 25.5), Vector3(0.7, 0.25, 0.3), Color("3a3a44"), 0.4, false, {}, false)

func _wagon(p: Vector3, yaw: float) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, lv.height_at(p.x, p.z), p.z))
	lv.kit_add("res://assets/village/prop_wagon.glb", xf)
	lv.collider(p, Vector3(2.2, 1.5, 3.6), yaw)

# M4.7a, "The Vanishing Flour": the gnawed sack and the footprints behind the bread stall (the clue spots, sidequests.gd)
func _flour_store() -> void:
	var sack := Sides.stall_at(-1.1, -1.9)
	lv.box(sack + Vector3(0, 0.28, 0), Vector3(0.5, 0.56, 0.42), Color("c8b48a"), Basis(Vector3.UP, 0.4), false)
	lv.box(sack + Vector3(0, 0.6, 0), Vector3(0.3, 0.12, 0.26), Color("b39c72"), Basis(Vector3.UP, 0.4), false)
	lv.box(sack + Vector3(0.26, 0.012, 0.14), Vector3(0.55, 0.02, 0.45), Color("f2ead8"), Basis(Vector3.UP, 0.8), false, {"outline": false})    # spilt flour
	var prints := Sides.stall_at(1.2, -2.5)
	lv.box(prints + Vector3(0, 0.01, 0), Vector3(0.9, 0.016, 0.7), Color("efe6d2"), Basis(Vector3.UP, Sides.STALL_YAW), false, {"outline": false})
	for k in 6:
		var at := prints + Basis(Vector3.UP, Sides.STALL_YAW) * Vector3(-0.3 + 0.12 * k, 0.03, (0.12 if k % 2 == 0 else -0.08) - 0.04 * k)
		lv.box(at, Vector3(0.1, 0.012, 0.15), Color("6a5848"), Basis(Vector3.UP, Sides.STALL_YAW + 0.5), false, {"outline": false})

# Pip's hideout: crates and a barrel by the west wall, open to the wall side
func _hideout() -> void:
	var h := Sides.HIDEOUT
	_crate(Vector3(h.x + 1.3, 0, h.y - 0.7), 0.3, 0.9)
	_crate(Vector3(h.x + 1.4, 0, h.y + 0.35), -0.2, 0.75)
	_crate(Vector3(h.x + 1.35, 0, h.y - 0.2), 0.8, 0.5)
	_barrel(Vector3(h.x + 0.2, 0, h.y - 1.4))

# ---------------- the Weeping Well and the hero (M4.7b) ----------------

# an old stone well below the church mound: a ring of merged blocks, dark water, two posts and a little roof over a bucket
func _weeping_well() -> void:
	var w := Sides.WELL
	var c := Vector3(w.x, World.height(w.x, w.y), w.y)
	var stones := [Color("a8a298"), Color("8f8a80"), Color("b7b0a4")]
	for k in 10:
		var a := k * TAU / 10.0
		var p := c + Vector3(cos(a) * 0.85, 0.0, sin(a) * 0.85)
		var b := Basis(Vector3.UP, -a)
		lv.box(p + Vector3(0, 0.36, 0), Vector3(0.34, 0.72, 0.6), stones[k % 3], b, false, lv.STONE_OPTS)
		lv.box(p + Vector3(0, 0.77, 0), Vector3(0.42, 0.11, 0.64), Color("c2bbae"), b, false, lv.STONE_OPTS)
	lv.box(c + Vector3(0, 0.52, 0), Vector3(1.4, 0.04, 1.4), Color("10161e"), Basis(Vector3.UP, 0.7), false, {"outline": false})
	for s in [-1.0, 1.0]:
		lv.box(c + Vector3(s * 0.9, 1.15, 0), Vector3(0.14, 2.3, 0.14), WOOD2, Basis(), false)
		lv.box(c + Vector3(0, 2.3, s * 0.34), Vector3(2.3, 0.08, 0.78), Color("7a4a3a"), Basis(Vector3.RIGHT, s * 0.45), false)
	lv.box(c + Vector3(0, 1.85, 0), Vector3(1.8, 0.12, 0.12), WOOD, Basis(), false)
	lv.box(c + Vector3(0.15, 1.52, 0), Vector3(0.03, 0.62, 0.03), Color("6a5a40"), Basis(), false, {"outline": false})
	lv.cyl(c + Vector3(0.15, 1.1, 0), 0.19, 0.15, 0.28, WOOD, false, {}, 8)
	lv.collider(c, Vector3(2.1, 2.4, 2.1))

# the Hero of Aldwick: a stone figure on a plinth whose feet are carved as sneakers (laces, a pale sole stripe), with a plaque
func _hero_statue() -> void:
	var s := Sides.STATUE
	var yaw := atan2(-s.x, -s.y)                        # facing the fountain (+z forward)
	var b := Basis(Vector3.UP, yaw)
	var c := Vector3(s.x, World.height(s.x, s.y), s.y)
	var stone := Color("c3c0b8")
	var dark := Color("9a978f")
	lv.box(_at(c, yaw, Vector3(0, 0.1, 0)), Vector3(1.6, 0.2, 1.6), dark, b, false, lv.STONE_OPTS)
	lv.box(_at(c, yaw, Vector3(0, 0.65, 0)), Vector3(1.2, 0.9, 1.2), stone, b, false, lv.STONE_OPTS)
	lv.box(_at(c, yaw, Vector3(0, 1.16, 0)), Vector3(1.4, 0.12, 1.4), CARVED, b, false, lv.STONE_OPTS)
	lv.box(_at(c, yaw, Vector3(0, 0.7, 0.61)), Vector3(0.82, 0.4, 0.04), Color("a9813c"), b, false, {"outline": false})     # the plaque
	var lab := Label3D.new()
	lab.text = "THE HERO\nOF ALDWICK"
	lab.font_size = 40
	lab.pixel_size = 0.0021
	lab.outline_size = 6
	lab.modulate = Color(1.0, 0.95, 0.75)
	lab.outline_modulate = Color(0.25, 0.16, 0.05)
	lab.position = _at(c, yaw, Vector3(0, 0.7, 0.64))
	lab.basis = b
	lv.add_child(lab)
	# the sneakers, on the plinth's top (y 1.22): a thick pale sole with a red stripe, a low toe, and a sloped front with dark crossed laces
	var shoe := Color("56698a")
	var sole := Color("f6f2e8")
	var lace := Color("fdfbf4")
	var slope := b * Basis(Vector3.RIGHT, 0.62)                                   # the laced face rises from the toe to the ankle, toward the viewer
	for sx in [-0.26, 0.26]:
		lv.box(_at(c, yaw, Vector3(sx, 1.31, 0.16)), Vector3(0.38, 0.18, 0.76), sole, b, false, {"outline": false})
		lv.box(_at(c, yaw, Vector3(sx, 1.31, 0.16)), Vector3(0.4, 0.06, 0.78), Color("c8423c"), b, false, {"outline": false})       # the stripe
		lv.box(_at(c, yaw, Vector3(sx, 1.47, 0.14)), Vector3(0.34, 0.16, 0.6), shoe, b, false)
		lv.box(_at(c, yaw, Vector3(sx, 1.45, 0.47)), Vector3(0.34, 0.12, 0.14), sole, b, false, {"outline": false})                # the toe cap
		lv.box(_at(c, yaw, Vector3(sx, 1.63, 0.0)), Vector3(0.34, 0.26, 0.3), shoe, b, false)                                      # the heel and ankle
		lv.box(_at(c, yaw, Vector3(sx, 1.62, 0.24)), Vector3(0.24, 0.06, 0.4), Color("22304a"), slope, false, {"outline": false})  # the tongue
		for k in 3:                                                                                                                # laces
			for d in [-1.0, 1.0]:
				lv.box(_at(c, yaw, Vector3(sx, 1.57 + k * 0.075, 0.37 - k * 0.1)), Vector3(0.28, 0.035, 0.035), lace, slope * Basis(Vector3.UP, d * 0.42), false, {"outline": false})
		for d in [-1.0, 1.0]:                                                                                                      # the bow
			lv.box(_at(c, yaw, Vector3(sx + d * 0.07, 1.8, 0.14)), Vector3(0.14, 0.05, 0.05), lace, b * Basis(Vector3.BACK, d * 0.55), false, {"outline": false})
		lv.box(_at(c, yaw, Vector3(sx, 2.0, -0.02)), Vector3(0.22, 0.5, 0.24), stone, b, false)                                 # legs
	lv.box(_at(c, yaw, Vector3(0, 2.15, -0.02)), Vector3(0.6, 0.2, 0.34), dark, b, false)                                       # belt
	lv.box(_at(c, yaw, Vector3(0, 2.5, -0.02)), Vector3(0.66, 0.6, 0.38), stone, b, false)                                      # chest
	lv.box(_at(c, yaw, Vector3(0, 2.25, -0.28)), Vector3(0.82, 1.3, 0.08), dark, b * Basis(Vector3.RIGHT, 0.12), false)         # cape
	for sx in [-0.43, 0.43]:
		lv.box(_at(c, yaw, Vector3(sx, 2.38, 0.0)), Vector3(0.17, 0.66, 0.2), stone, b * Basis(Vector3.BACK, sx * 0.3), false)
	lv.sphere(_at(c, yaw, Vector3(0, 3.02, 0.0)), 0.23, stone)
	lv.sphere(_at(c, yaw, Vector3(0, 3.09, -0.07)), 0.23, dark)                                                                 # hair
	lv.box(_at(c, yaw, Vector3(0.58, 1.95, 0.12)), Vector3(0.07, 1.35, 0.05), Color("d8d8e0"), b, false)                       # a sword at his side, point down
	lv.box(_at(c, yaw, Vector3(0.58, 2.62, 0.12)), Vector3(0.3, 0.07, 0.08), GOLD, b, false)
	lv.collider(c, Vector3(1.6, 3.4, 1.6), yaw)
	lv.keep_clear.append(Rect2(c.x - 1.5, c.z - 1.5, 3.0, 3.0))

# the diary on the step of a shut house (DIARY_HOUSE, sidequests.gd)
func _diary() -> void:
	var d := Sides.DIARY
	var y := World.height(d.x, d.y)
	lv.box(Vector3(d.x, y + 0.06, d.y), Vector3(1.0, 0.12, 0.7), Color("b0a898"), Basis(Vector3.UP, Sides.DIARY_YAW), false, lv.STONE_OPTS)
	lv.box(Vector3(d.x, y + 0.155, d.y), Vector3(0.3, 0.07, 0.22), Color("7a3a40"), Basis(Vector3.UP, Sides.DIARY_YAW + 0.4), false)
	lv.box(Vector3(d.x, y + 0.195, d.y), Vector3(0.26, 0.012, 0.18), Color("e8dcc0"), Basis(Vector3.UP, Sides.DIARY_YAW + 0.4), false, {"outline": false})
	lv.box(Vector3(d.x + 0.06, y + 0.21, d.y + 0.02), Vector3(0.09, 0.02, 0.07), GOLD, Basis(Vector3.UP, Sides.DIARY_YAW + 1.1), false, {"outline": false})

# a clump of reeds on the river bank, where Mira's locket fell
func _reeds() -> void:
	var r := Sides.REEDS
	var rr := RandomNumberGenerator.new()
	rr.seed = 77
	for k in 22:
		var p := Vector2(r.x + rr.randf_range(-1.1, 1.1), r.y + rr.randf_range(-0.9, 0.9))
		var h := rr.randf_range(0.6, 1.2)
		var y := World.height(p.x, p.y)
		var tilt := Basis(Vector3.RIGHT, rr.randf_range(-0.15, 0.15)) * Basis(Vector3.BACK, rr.randf_range(-0.15, 0.15))
		lv.box(Vector3(p.x, y + h * 0.5, p.y), Vector3(0.05, h, 0.05), Color("6e9a44") if k % 3 else Color("8aae52"), tilt, false, {"outline": false})
		if k % 3 == 0:
			lv.box(Vector3(p.x, y + h + 0.08, p.y), Vector3(0.09, 0.22, 0.09), Color("6a4a2a"), tilt, false, {"outline": false})

# ---------------- the church ----------------

func _church() -> void:
	var c := Vector3(World.CHURCH.x, World.height(World.CHURCH.x, World.CHURCH.y), World.CHURCH.y)
	var xf := Transform3D(Basis(), c)
	lv.kit_add("res://assets/town/church.glb", xf)
	lv.fill_add(lv._house_fill(6, 12, 6.0, 4.9), xf)
	lv.fill_add(lv._house_fill(4, 4, 9.0, 0.0), Transform3D(Basis(), c + Vector3(0, 0, 8)))
	lv.collider(c, Vector3(6.2, 6.0, 12.2))
	lv.collider(c + Vector3(0, 0, 8), Vector3(4.2, 9.0, 4.2))
	var rc := CollisionShape3D.new()
	rc.shape = lv.prism_shape(Vector3(7.2, 4.9, 12.8), 0.5)
	rc.transform = Transform3D(Basis(), c + Vector3(0, 6.0 + 2.45, 0))
	lv.solid_body.add_child(rc)
	lv.collider_cone(c + Vector3(0, 9.0, 8), 2.4, 4.4)
	lv._foot(c, Vector3(6, 6, 12), Basis(), "building")
	lv._foot(c + Vector3(0, 0, 8), Vector3(4, 9, 4), Basis(), "building")
	# a stone doorstep and a flagged path to the street
	lv.box(c + Vector3(0, 0.1, 10.9), Vector3(3.0, 0.2, 1.4), CARVED, Basis(), false, lv.STONE_OPTS)
	# the churchyard: an iron fence round the mound's top with a gate gap at the front, and gravestones
	var fl := World.CHURCH + Vector2(-9.0, 12.5)
	var fr := World.CHURCH + Vector2(9.0, 12.5)
	_fence(fl, World.CHURCH + Vector2(-2.6, 12.5), "fence_iron", true)
	_fence(World.CHURCH + Vector2(2.6, 12.5), fr, "fence_iron", true)
	_fence(fl, World.CHURCH + Vector2(-9.0, -7.0), "fence_iron", true)
	_fence(fr, World.CHURCH + Vector2(9.0, -7.0), "fence_iron", true)
	_fence(World.CHURCH + Vector2(-9.0, -7.0), World.CHURCH + Vector2(9.0, -7.0), "fence_iron", true)
	for side in [-1.0, 1.0]:
		for k in 6:
			var gp := Vector3(World.CHURCH.x + side * (5.2 + (k % 2) * 1.8), 0, World.CHURCH.y - 5.0 + k * 1.7)
			var gy := rng.randf_range(-0.2, 0.2)
			lv.bx(gp, Vector3(0.6, 0.95, 0.16), Color("c9c4bc") if k % 3 else Color("b0aca4"), gy, true, {"nomap": true, "width": 1.5})
			lv.bx(gp + Vector3(0, 0, 0.9), Vector3(0.7, 0.18, 1.3), Color("86b060"), gy, false, {"width": 1.0})
	lv.keep_clear.append(Rect2(World.CHURCH.x - 11.0, World.CHURCH.y - 9.0, 22.0, 25.0))
	lv.map_circles.append([World.CHURCH, 1.0, "hill"])

# a fence line on the ground: 2 m pieces of the kit's wooden or iron fence; the iron one also gets a collider
func _fence(a: Vector2, b: Vector2, model: String, solid := false) -> void:
	var len := a.distance_to(b)
	var n := maxi(int(roundf(len / 2.0)), 1)
	var d := (b - a) / len
	var yaw := atan2(-d.y, d.x)
	if model == "fence_iron":                          # bars with spear tips and two rails, from boxes (the kit's model is 2.7k triangles a piece)
		var bars := int(len / 0.3)
		for i in bars + 1:
			var p := a + d * (len * i / maxf(bars, 1))
			var y0: float = lv.height_at(p.x, p.y)
			lv.box(Vector3(p.x, y0 + 0.8, p.y), Vector3(0.05, 1.6, 0.05), IRON, Basis(Vector3.UP, yaw), false, {"outline": false})
			lv.box(Vector3(p.x, y0 + 1.68, p.y), Vector3(0.09, 0.14, 0.09), IRON, Basis(Vector3.UP, yaw + 0.8), false, {"outline": false})
		var m2 := (a + b) * 0.5
		for hy in [0.35, 1.3]:
			lv.box(Vector3(m2.x, lv.height_at(m2.x, m2.y) + hy, m2.y), Vector3(len, 0.06, 0.06), IRON, Basis(Vector3.UP, yaw), false, {"outline": false})
		if solid:
			lv.collider(Vector3(m2.x, lv.height_at(m2.x, m2.y) - 0.3, m2.y), Vector3(len, 2.2, 0.3), yaw)
		return
	var file := "res://assets/town/" + model + ".glb"
	var sx := len / n / 2.0                              # the models are about 2 m wide
	for i in n:
		var p := a + d * (len / n * (i + 0.5))
		var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sx, 1.0, 1.0)), Vector3(p.x, lv.height_at(p.x, p.y), p.y))
		lv.kit_add(file, xf)
	if solid:
		var m := (a + b) * 0.5
		lv.collider(Vector3(m.x, lv.height_at(m.x, m.y) - 0.3, m.y), Vector3(len, 3.0, 0.3), yaw)

# ---------------- the wall ----------------

func _wall() -> void:
	var n: int = World.WALL.size()
	var T := 2.2
	var H := 6.0
	var wall_col := CARVED
	for i in n:
		var a: Vector2 = World.WALL[i]
		var b: Vector2 = World.WALL[(i + 1) % n]
		if (i == n - 1) or i == 8:                          # the two gate passages
			continue
		var d := b - a
		var L := d.length()
		var yaw := atan2(-d.y, d.x)
		var m := (a + b) * 0.5
		var basis := Basis(Vector3.UP, yaw)
		lv.box(Vector3(m.x, H * 0.5 - 0.5, m.y), Vector3(L, H + 1.0, T), wall_col, basis, true, lv.STONE_OPTS)
		lv.box(Vector3(m.x, H + 0.1, m.y), Vector3(L, 0.25, T + 0.3), Color("cfc2a8"), basis, false, lv.STONE_OPTS)    # a coping on top
		var out := Vector3(-d.y, 0, d.x).normalized()
		out = out if out.dot(Vector3(m.x, 0, m.y)) > 0.0 else -out
		var k := 0
		while 1.4 + k * 2.4 < L - 1.0:                    # merlons along the outer edge
			var t := 1.4 + k * 2.4
			var p := a + d / L * t
			lv.box(Vector3(p.x, H + 0.8, p.y) + out * (T * 0.5 - 0.35), Vector3(1.3, 1.2, 0.7), wall_col, basis, false, lv.STONE_OPTS)
			k += 1
		if L > 16.0:                                        # a buttress at the middle of the long walls
			var mid := a + d * 0.5
			lv.box(Vector3(mid.x, 3.4, mid.y) + out * (T * 0.5 + 0.4), Vector3(1.6, 6.8, 0.9), wall_col, basis, false, lv.STONE_OPTS)
	# round towers with tiled roofs at the corners (the two gatehouse blocks are built separately)
	for i in n:
		if i == 0 or i == n - 1:
			continue
		var v: Vector2 = World.WALL[i]
		_tower(Vector3(v.x, 0, v.y))

func _tower(p: Vector3) -> void:
	lv.cyl(Vector3(p.x, 4.4, p.z), 2.7, 2.9, 9.0, CARVED, true, lv.STONE_OPTS, 14)
	lv.cyl(Vector3(p.x, 9.1, p.z), 3.0, 3.0, 0.3, Color("cfc2a8"), false, lv.STONE_OPTS, 14)
	lv.kit_add("res://assets/town/tower_roof.glb", Transform3D(Basis(), Vector3(p.x, 9.1, p.z)))
	lv.collider_cone(Vector3(p.x, 9.3, p.z), 2.9, 5.6)
	var out := Vector3(p.x, 0, p.z).normalized()
	for s in [-0.5, 0.5]:                                   # arrow slits, dark inside
		var q: Vector3 = Vector3(p.x, 6.0, p.z) + out * 2.7 + Vector3(-out.z, 0, out.x) * s
		lv.box(q, Vector3(0.32, 1.1, 0.2), Color("221c1c"), Basis.looking_at(-out), false, {"outline": false})

func _gate_south() -> void:
	var z := World.GATE_S.y
	var stone := CARVED
	for sx in [-1.0, 1.0]:
		var x: float = sx * 5.25
		lv.box(Vector3(x, 4.5, z), Vector3(5.5, 9.0, 7.0), stone, Basis(), true, lv.STONE_OPTS)
		lv.box(Vector3(x, 9.15, z), Vector3(6.0, 0.3, 7.5), Color("cfc2a8"), Basis(), false, lv.STONE_OPTS)
		lv.kit_add("res://assets/town/tower_roof.glb", Transform3D(Basis().scaled(Vector3(1.0, 1.0, 1.2)), Vector3(x, 9.3, z)))
		lv.collider_cone(Vector3(x, 9.3, z), 2.8, 6.0)
		# a banner on the outer face and a lantern by the passage
		lv.box(Vector3(x, 5.6, z + 3.55), Vector3(1.5, 3.2, 0.06), Color("c23a36"), Basis(), false)
		lv.box(Vector3(x, 7.35, z + 3.58), Vector3(1.7, 0.18, 0.1), GOLD, Basis(), false)
		lv.box(Vector3(x, 3.9, z + 3.56), Vector3(0.5, 0.5, 0.02), GOLD, Basis(), false)
		_lantern(Vector3(sx * 3.0, 3.3, z + 3.7))
		for sy in [2.0, 3.8, 5.6, 7.4]:                    # arrow slits
			lv.box(Vector3(x, sy + 0.2, z + 3.52), Vector3(0.24, 0.9, 0.1), Color("221c1c"), Basis(), false, {"outline": false})
	lv.box(Vector3(0, 7.4, z), Vector3(5.6, 3.4, 7.0), stone, Basis(), true, lv.STONE_OPTS)           # over the passage: 5.7 m clear below
	lv.box(Vector3(0, 5.65, z), Vector3(5.6, 0.3, 7.2), WOOD2, Basis(), false)
	for k in 4:                                             # merlons over the passage, both faces
		for sz in [-3.5, 3.5]:
			lv.box(Vector3(-2.1 + k * 1.4, 9.7, z + sz * 0.96), Vector3(0.8, 1.2, 0.7), stone, Basis(), false, lv.STONE_OPTS)
	# the doors stand open against the passage walls; the portcullis is raised inside
	for sx in [-1.0, 1.0]:
		lv.box(Vector3(sx * 2.45, 2.3, z - 1.4), Vector3(0.22, 4.4, 2.6), WOOD, Basis(), false)
		for y in [0.8, 2.3, 3.8]:
			lv.box(Vector3(sx * 2.33, y, z - 1.4), Vector3(0.06, 0.2, 2.6), IRON, Basis(), false)
	for k in 10:
		lv.box(Vector3(-2.25 + k * 0.5, 5.0, z + 1.2), Vector3(0.1, 1.2, 0.1), IRON, Basis(), false)
	lv.box(Vector3(0, 5.2, z + 1.2), Vector3(5.2, 0.12, 0.12), IRON, Basis(), false)
	_signpost(Vector3(4.6, 0, z + 8.5), 0.0, ["ALDWICK"], 1.0)
	lv.keep_clear.append(Rect2(-9, z - 4, 18, 9))
	lv.map_circles.append([World.GATE_S, 1.0, "hill"])

func _gate_north() -> void:
	var z := World.GATE_N.y
	var stone := CARVED
	lv.box(Vector3(0, 5.35, z), Vector3(6.8, 0.55, 1.1), WOOD2, Basis(), false)                      # a timber beam between the two towers
	for sx in [-1.0, 1.0]:
		lv.box(Vector3(sx * 3.0, 2.5, z), Vector3(0.5, 5.0, 0.8), WOOD2, Basis(), false)
		lv.box(Vector3(sx * 2.7, 1.2, z - 0.9), Vector3(0.22, 2.4, 1.8), WOOD, Basis(), false)        # open doors
		_lantern(Vector3(sx * 3.1, 3.4, z + 1.5))
	lv.box(Vector3(0, 6.4, z), Vector3(5.2, 1.3, 0.3), Color("c23a36"), Basis(), false)               # a pennant board
	lv.keep_clear.append(Rect2(-9, z - 4, 18, 9))

func _signpost(p: Vector3, yaw: float, lines: Array, scale := 1.0) -> void:
	var b := Basis(Vector3.UP, yaw)
	lv.bx(p, Vector3(0.25, 3.2, 0.25), WOOD2, yaw, true, {"nomap": true})
	var y0 := World.height(p.x, p.z)
	for k in lines.size():
		var y := y0 + 2.6 - k * 0.8
		lv.box(Vector3(p.x, y, p.z) + b * Vector3(1.4 * scale, 0, 0), Vector3(2.5 * scale, 0.7, 0.1), Color("d8b57a"), b, false)
		lv.box(Vector3(p.x, y, p.z) + b * Vector3(2.75 * scale, 0, 0), Vector3(0.5, 0.5, 0.1), Color("d8b57a"), b * Basis(Vector3.BACK, PI * 0.25), false)
		for s in [-1.0, 1.0]:
			var lab := Label3D.new()
			lab.text = lines[k]
			lab.font_size = 56
			lab.pixel_size = 0.0042
			lab.modulate = Color(0.25, 0.12, 0.05)
			lab.outline_size = 0
			lab.position = Vector3(p.x, y, p.z) + b * Vector3(1.4 * scale, 0, 0.065 * s)
			lab.basis = b * Basis(Vector3.UP, 0.0 if s > 0 else PI)
			lv.add_child(lab)

# ---------------- homes along the streets ----------------

func _homes() -> void:
	for id in ["main", "ring", "lane_nw", "lane_ne", "lane_se", "lane_sw"]:
		var pts: PackedVector2Array = World.line(id)
		var hw: float = 2.5 if id == "main" else (2.0 if id == "ring" else 1.7)
		var acc := 0.0
		var next := rng.randf_range(4.0, 9.0)
		for i in pts.size() - 1:
			var seg := pts[i + 1] - pts[i]
			acc += seg.length()
			if acc < next:
				continue
			next = acc + rng.randf_range(9.0, 13.0)
			var t := seg.normalized()
			for side in [-1.0, 1.0]:
				if rng.randf() < 0.12:
					continue
				_try_home(pts[i], t, side, hw)

func _try_home(pos: Vector2, t: Vector2, side: float, hw: float) -> void:
	var kit: String = HOME_KITS[rng.randi() % HOME_KITS.size()]
	var d: Array = lv.HOUSES[kit]
	var w: float = d[0]
	var l: float = d[1]
	var n := Vector2(-t.y, t.x) * side
	var f := -n
	var c := pos + n * (hw + 1.4 + l * 0.5)
	var yaw := atan2(f.x, f.y)
	var r := 0.5 * sqrt(w * w + l * l) + 0.8
	if not World.in_town(c.x, c.y, 6.0):
		return
	for q in placed:
		if c.distance_to(q[0]) < r + q[1] - 1.5:
			return
	var bs := Basis(Vector3.UP, yaw)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var w3: Vector3 = bs * Vector3(cx * (w * 0.5 + 0.6), 0, cz * (l * 0.5 + 0.6))
			if World.on_road(c.x + w3.x, c.y + w3.z, false) or not World.in_town(c.x + w3.x, c.y + w3.z, 3.0):
				return
	if World.on_road(c.x, c.y, false):
		return
	placed.append([c, r])
	lv.kit_house(kit, Vector3(c.x, 0, c.y), yaw, true, false)
	homes.append({"kit": kit, "c": c, "yaw": yaw, "w": w, "l": l, "f": f})
	# by the door: a barrel or a crate, sometimes a bench
	var side_v := Vector2(f.y, -f.x)
	var door := c + f * (l * 0.5 + 0.8)
	match rng.randi() % 4:
		0:
			_barrel(Vector3(door.x + side_v.x * (w * 0.5 + 0.3), 0, door.y + side_v.y * (w * 0.5 + 0.3)))
		1:
			_crate(Vector3(door.x - side_v.x * (w * 0.5 + 0.2), 0, door.y - side_v.y * (w * 0.5 + 0.2)), yaw, 0.7)
		2:
			_barrel(Vector3(door.x + side_v.x * (w * 0.5 + 0.3), 0, door.y + side_v.y * (w * 0.5 + 0.3)))
			_barrel(Vector3(door.x + side_v.x * (w * 0.5 + 0.9), 0, door.y + side_v.y * (w * 0.5 + 0.5)))
		_:
			pass

# a fenced kitchen garden behind some homes: crop rows, a barrel and a washing line
func _gardens() -> void:
	for h in homes:
		if rng.randf() > 0.7:
			continue
		var f: Vector2 = h.f
		var gw: float = h.w + 2.0
		var gd := 5.0
		var gc: Vector2 = h.c - f * (h.l * 0.5 + 0.8 + gd * 0.5)
		if not World.in_town(gc.x, gc.y, 3.0):
			continue
		var ok := true
		for q in placed:
			if q[1] < 8.0 and gc.distance_to(q[0]) < q[1] + 2.6 and q[0] != h.c:
				ok = false
		if not ok or World.on_road(gc.x, gc.y, true):
			continue
		var side := Vector2(f.y, -f.x)
		var corners := [gc + side * gw * 0.5 + f * gd * 0.5, gc - side * gw * 0.5 + f * gd * 0.5, gc - side * gw * 0.5 - f * gd * 0.5, gc + side * gw * 0.5 - f * gd * 0.5]
		var bad := false
		for cc in corners:
			if World.on_road(cc.x, cc.y, false) or not World.in_town(cc.x, cc.y, 2.0):
				bad = true
		if bad:
			continue
		for k in 4:
			_fence(corners[k], corners[(k + 1) % 4], "fence_wood")
		for r in 3:                                          # crop rows along the width
			var rp := gc + f * (gd * 0.5 - 1.2 - r * 1.3)
			var col: Color = [Color("5fa545"), Color("7ab34e"), Color("8a5aa6")][r]
			lv.bx(Vector3(rp.x, 0, rp.y), Vector3(gw - 1.0, 0.35, 0.55), col, h.yaw, false, {"width": 1.0})
			lv.bx(Vector3(rp.x, 0, rp.y), Vector3(gw - 1.0, 0.12, 0.9), Color("6b4a30"), h.yaw, false, {"outline": false})
		lv.keep_clear.append(Rect2(gc.x - gw * 0.5 - 1.0, gc.y - gw * 0.5 - 1.0, gw + 2.0, gw + 2.0))
		if rng.randf() < 0.35:                                # a washing line across the garden's back
			var a := gc - f * (gd * 0.5 - 0.6) + side * (gw * 0.5 - 0.4)
			var b := gc - f * (gd * 0.5 - 0.6) - side * (gw * 0.5 - 0.4)
			lv.bx(Vector3(a.x, 0, a.y), Vector3(0.12, 2.2, 0.12), WOOD2, 0.0, false)
			lv.bx(Vector3(b.x, 0, b.y), Vector3(0.12, 2.2, 0.12), WOOD2, 0.0, false)
			var m := (a + b) * 0.5
			var ang := atan2(-(b - a).y, (b - a).x)
			lv.box(Vector3(m.x, 2.1, m.y), Vector3(a.distance_to(b), 0.03, 0.03), Color("d8d0c0"), Basis(Vector3.UP, ang), false, {"outline": false})
			for k in 3:
				var cp := a.lerp(b, (k + 0.7) / 3.5)
				lv.box(Vector3(cp.x, 1.7, cp.y), Vector3(0.5, 0.7, 0.04), CLOTH[(k * 2 + h.kit.length()) % 6], Basis(Vector3.UP, ang), false, {"width": 1.0})
		if rng.randf() < 0.5:
			var bp := gc + side * (gw * 0.5 - 0.6) - f * 0.5
			_barrel(Vector3(bp.x, 0, bp.y))

# lamp posts along the streets and flowering trees on the street verges
func _lamps_and_trees() -> void:
	for id in ["main", "ring", "north_in", "church"]:
		var pts: PackedVector2Array = World.line(id)
		var hw: float = 2.7 if id == "main" else 2.2
		var acc := 0.0
		var next := 6.0
		var side := 1.0
		for i in pts.size() - 1:
			var seg := pts[i + 1] - pts[i]
			acc += seg.length()
			if acc < next:
				continue
			next = acc + (15.0 if id != "church" else 11.0)
			side = -side
			var t := seg.normalized()
			var p := pts[i] + Vector2(-t.y, t.x) * side * hw
			if not World.in_town(p.x, p.y, 1.5) or p.length() < World.SQUARE_R + 1.0:
				continue
			var blocked := false
			for q in placed:
				if p.distance_to(q[0]) < q[1] * 0.8:
					blocked = true
			if blocked:
				continue
			_lamp(Vector3(p.x, 0, p.y))
	# a few more flowering trees along the ring road, outside the houses
	for k in 14:
		var a := rng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(38.0, 50.0)
		var ok: bool = World.in_town(p.x, p.y, 7.0) and not World.on_road(p.x, p.y, true)
		for q in placed:
			if p.distance_to(q[0]) < q[1] + 1.5:
				ok = false
		if ok:
			lv.tree(Vector3(p.x, 0, p.y), rng.randf_range(0.85, 1.15), 2 if rng.randf() < 0.6 else 0)
			placed.append([p, 2.5])

func _lamp(p: Vector3) -> void:
	lv.cl(p, 0.09, 0.12, 3.2, IRON, false, {"outline": false}, 6)
	lv.cl(p, 0.2, 0.2, 0.25, IRON, false, {"outline": false}, 6)
	var y := World.height(p.x, p.z) + 3.4
	lv.box(Vector3(p.x, y, p.z), Vector3(0.3, 0.42, 0.3), Color("ffd98a"), Basis(), false, {"emission": 0.9, "outline": false, "rim": 0.0, "noshadow": true})
	lv.box(Vector3(p.x, y + 0.3, p.z), Vector3(0.42, 0.1, 0.42), IRON, Basis(), false, {"outline": false})
