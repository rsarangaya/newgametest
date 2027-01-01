extends Node3D
# Loot drops: a monster rolls its table when it dies (monster.gd _die) and the items lie on the ground as small glowing gems,
# collected by walking over them or with the interact key. A full bag leaves the pickup where it is (with a message). At most
# MAX_PICKUPS at once (the oldest goes first) and each one expires after LIFE seconds (it blinks for the last few).
# Cheap to draw: one shared gem mesh, one shared glow quad, a material per item colour, no lights, and nothing animates
# when it is far from the player. main.gd makes the one Loot node and gives it to the player (player.loot).
# Money and XP are not items: they are paid out as before (player.gain_xp).

const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const FX := preload("res://scripts/fx.gd")
const Settings := preload("res://scripts/settings.gd")
const Gear := preload("res://scripts/gear.gd")
const Cheats := preload("res://scripts/cheats.gd")

const MAX_PICKUPS := 40
const LIFE := 240.0                      # seconds on the ground
const BLINK := 10.0                      # the last seconds, it blinks
const AUTO_R := 1.25                     # walk this close and it is yours
const USE_R := 2.7                       # the interact key reaches this far
const FAR := 45.0                        # beyond this it is neither drawn nor animated

# kind -> [item, chance, min, max]; "stone" is the magic stone for the monster's level (Items.stone_for)
const TABLES := {
	"slime": [["slime_jelly", 0.85, 1, 2], ["slime_core", 0.06, 1, 1], ["stone", 0.10, 1, 1], ["potion_hp", 0.05, 1, 1]],
	"wolf": [["wolf_pelt", 0.75, 1, 1], ["wolf_fang", 0.45, 1, 2], ["jerky", 0.25, 1, 1], ["stone", 0.15, 1, 1]],
	"rat": [["rat_tail", 0.80, 1, 1], ["rat_fang", 0.30, 1, 1], ["jerky", 0.08, 1, 1], ["stone", 0.08, 1, 1]],
	"goblin": [["goblin_ear", 0.80, 1, 1], ["club_scrap", 0.50, 1, 1], ["rusty_blade", 0.30, 1, 1], ["jerky", 0.12, 1, 1], ["stone", 0.20, 1, 1], ["potion_hp", 0.08, 1, 1], ["potion_mp", 0.05, 1, 1]],
	"goblin_scout": [["goblin_ear", 0.80, 1, 1], ["rusty_blade", 0.35, 1, 1], ["club_scrap", 0.40, 1, 1], ["jerky", 0.20, 1, 1], ["stone", 0.22, 1, 1], ["potion_hp", 0.12, 1, 1], ["potion_mp", 0.06, 1, 1]],
	"den_goblin": [["goblin_ear", 0.85, 1, 1], ["rusty_blade", 0.35, 1, 1], ["club_scrap", 0.40, 1, 1], ["jerky", 0.20, 1, 1], ["stone", 0.25, 1, 1], ["potion_hp", 0.14, 1, 1], ["potion_mp", 0.07, 1, 1]],
	"goblin_chief": [["goblin_ear", 1.0, 2, 3], ["rusty_blade", 0.6, 1, 1], ["stone", 1.0, 1, 2], ["potion_hp", 0.8, 1, 2], ["potion_mp", 0.4, 1, 1], ["jerky", 0.5, 1, 2]],
	# MX.2: the new species
	"boar": [["boar_hide", 0.75, 1, 1], ["boar_tusk", 0.40, 1, 2], ["jerky", 0.35, 1, 2], ["stone", 0.15, 1, 1]],
	"hobgoblin": [["hob_badge", 0.70, 1, 1], ["goblin_ear", 0.40, 1, 1], ["rusty_blade", 0.35, 1, 1], ["stone", 0.35, 1, 1], ["potion_hp", 0.20, 1, 1], ["potion_mp", 0.10, 1, 1]],
	"goblin_archer": [["goblin_ear", 0.80, 1, 1], ["jerky", 0.15, 1, 1], ["stone", 0.20, 1, 1], ["potion_hp", 0.10, 1, 1]],
	"orc": [["orc_tusk", 0.70, 1, 2], ["orc_hide", 0.45, 1, 1], ["stone", 0.45, 1, 1], ["potion_hp", 0.30, 1, 1], ["potion_mp", 0.15, 1, 1], ["jerky", 0.30, 1, 2]],
	"hill_giant": [["giant_horn", 1.0, 2, 3], ["giant_eye", 0.6, 1, 1], ["stone", 1.0, 2, 3], ["potion_hp", 1.0, 2, 3], ["potion_mp", 0.6, 1, 2]],
	"skeleton": [["old_bone", 0.85, 1, 3], ["skull_shard", 0.25, 1, 1], ["stone", 0.20, 1, 1], ["potion_mp", 0.08, 1, 1]],
	"bat": [["bat_wing", 0.80, 1, 2], ["stone", 0.08, 1, 1]],
	"yeti": [["yeti_fur", 1.0, 2, 3], ["frost_core", 0.5, 1, 1], ["stone", 1.0, 1, 2], ["potion_hp", 0.6, 1, 2], ["potion_mp", 0.4, 1, 1]],
	"greyfang": [["wolf_pelt", 1.0, 2, 3], ["wolf_fang", 1.0, 1, 2], ["jerky", 0.4, 1, 1], ["stone", 0.6, 1, 1], ["potion_hp", 0.5, 1, 1]],       # the bounty monsters (M4.5a)
	"ashen_alpha": [["wolf_pelt", 1.0, 3, 4], ["wolf_fang", 1.0, 2, 3], ["stone", 1.0, 1, 2], ["potion_hp", 0.8, 1, 2], ["potion_mp", 0.4, 1, 1]],
	"king_wobble": [["slime_jelly", 1.0, 3, 5], ["slime_core", 0.5, 1, 1], ["stone", 0.5, 1, 1], ["potion_hp", 0.4, 1, 2]],
	"skrag": [["goblin_ear", 1.0, 1, 2], ["rusty_blade", 0.5, 1, 1], ["club_scrap", 0.5, 1, 1], ["stone", 0.7, 1, 1], ["potion_hp", 0.5, 1, 1], ["potion_mp", 0.3, 1, 1]],
	"old_rattlebones": [["old_bone", 1.0, 3, 5], ["skull_shard", 0.6, 1, 1], ["stone", 0.6, 1, 1], ["potion_mp", 0.4, 1, 1]],
	"bandit": [["rusty_blade", 0.35, 1, 1], ["club_scrap", 0.30, 1, 1], ["jerky", 0.30, 1, 1], ["stone", 0.30, 1, 1], ["potion_hp", 0.18, 1, 1]],   # the wanted camps and culprits (M4.5b)
	"red_jory": [], "hal_ferry": [], "cob_ferry": [],               # leaders yield and are led off: they drop nothing (the bounty pays)
	"bully": [],                                                    # Brann yields and never dies: he drops nothing (monster.gd _yield)
	# the class quests (M4.8a): Corwin and the grimoire yield; the warlord and the possessed things drop a little
	"corwin": [], "grimoire": [],
	"goblin_warlord": [["goblin_ear", 1.0, 2, 3], ["rusty_blade", 0.6, 1, 1], ["stone", 1.0, 1, 2], ["potion_hp", 0.8, 1, 2], ["potion_mp", 0.4, 1, 1]],
	"possessed": [["stone", 0.10, 1, 1], ["potion_mp", 0.08, 1, 1]],
	# M4.8b: the poachers drop a little, their leader yields
	"poacher": [["rusty_blade", 0.35, 1, 1], ["jerky", 0.40, 1, 1], ["stone", 0.40, 1, 1], ["potion_hp", 0.25, 1, 1]], "hask": [],
}

# gear: kind -> [chance of a piece, the kinds of gear it may be (gear.gd tags; none = anything)]. A piece is matched to the monster's
# level (gear.gd pool). Goblins carry weapons; the yeti nearly always leaves something good.
const GEAR := {
	"slime": [0.04, ["cloth", "accessory", "wand", "staff", "tome"]],
	"wolf": [0.05, ["light", "cloak", "dagger", "bow", "shortbow", "whip"]],
	"goblin": [0.12, ["weapon"]],
	"goblin_scout": [0.15, ["weapon"]],
	"den_goblin": [0.16, ["weapon"]],
	"goblin_chief": [0.65, ["weapon"]],
	"skeleton": [0.06, ["heavy", "medium", "mace", "shield", "sword"]],
	"boar": [0.05, ["light", "cloak", "accessory"]],
	"hobgoblin": [0.22, ["weapon", "shield", "medium"]],
	"goblin_archer": [0.16, ["bow", "shortbow", "light"]],
	"orc": [0.28, ["weapon", "heavy", "medium"]],
	"hill_giant": [0.9, []],
	"bat": [0.04, ["accessory", "cloak", "wand"]],
	"yeti": [0.7, []],
	"goblin_warlord": [0.6, ["weapon"]],
}
const ELITE_GEAR := 3.0                                          # an elite drops gear this much more often, and better (MX.2)
const GEAR_WEIGHT_ELITE := [0.5, 1.0, 0.7, 0.25]
const GEAR_WEIGHT := [1.0, 0.6, 0.25, 0.06]                     # a common piece is likelier than an epic one
const GEAR_WEIGHT_BIG := [0.2, 1.0, 1.2, 0.5]                   # ... except from the yeti

var player
var hud
var pickups: Array = []                  # {node, id, n, age, warned, base_y, phase}
var warn_cd := 0.0
var prompt_d := INF                      # how far the pickup the key would take is (INF: none): farm.gd's herbs and this one let the nearest win
var farm: Node                           # farm.gd's herbs
var also: Array = []                     # other things that use the interact key and keep a `prompt_d` (the examiner)
var _gem: Mesh
var _glow: Mesh
var _beam: Mesh
var _mats := {}                          # item colour -> [gem material, glow material, beam material]

# what a monster of this kind and level leaves: [[item id, count], ...] (the rng makes it repeatable)
static func roll(kind: String, level: int, rng: RandomNumberGenerator, mult := 1.0) -> Array:
	var out: Array = []
	for e in TABLES.get(kind, []):
		if rng.randf() < float(e[1]) * mult:
			var id: String = Items.stone_for(level) if e[0] == "stone" else str(e[0])
			out.append([id, rng.randi_range(int(e[2]), int(e[3]))])
	return out

# the piece of gear a monster of this kind and level leaves, or "" (its own roll, so the material tables above stay as they were)
static func gear_roll(kind: String, level: int, rng: RandomNumberGenerator, mult := 1.0, elite := false) -> String:
	if not GEAR.has(kind) or rng.randf() >= float(GEAR[kind][0]) * mult * (ELITE_GEAR if elite else 1.0):
		return ""
	var pool: Array = Gear.pool(GEAR[kind][1], level)
	if pool.is_empty():
		return ""
	var w: Array = GEAR_WEIGHT_BIG if kind == "yeti" or kind == "hill_giant" else (GEAR_WEIGHT_ELITE if elite else GEAR_WEIGHT)
	var total := 0.0
	for id in pool:
		total += float(w[Gear.info(id).rar])
	var r := rng.randf() * total
	for id in pool:
		r -= float(w[Gear.info(id).rar])
		if r <= 0.0:
			return id
	return pool[pool.size() - 1]

# the monster died at `at`: roll its table and put what it left on the ground round that spot
func drop(kind: String, at: Vector3, level: int, rng: RandomNumberGenerator, elite := false) -> Array:
	var made: Array = []
	var mult := Cheats.num(player.cheat, "drop_mult", 1.0) if player != null else 1.0      # Lucky Star
	var items := roll(kind, level, rng, mult)
	var g := gear_roll(kind, level, rng, mult, elite)
	if g != "":
		items.append([g, 1])
	for i in items.size():
		var a := rng.randf() * TAU + i * 2.1
		var r := 0.0 if items.size() == 1 else rng.randf_range(0.5, 1.0)
		made.append(spawn(items[i][0], items[i][1], at + Vector3(cos(a) * r, 0, sin(a) * r)))
	return made

# one pickup on the ground under `at` (its height is the terrain's)
func spawn(id: String, n: int, at: Vector3) -> Dictionary:
	_build_shared()
	while pickups.size() >= MAX_PICKUPS:
		_remove(0)
	var col: Color = Items.info(id).get("col", Color.WHITE)
	if Gear.has(id):
		col = Items.rarity_col(id)                                # gear lies as a gem in its rarity's colour
	var m: Array = _mat_for(col, Items.rarity(id) >= 2)
	var root := Node3D.new()
	var gem := MeshInstance3D.new()
	gem.mesh = _gem
	gem.material_override = m[0]
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gem.visibility_range_end = FAR
	gem.position.y = 0.5
	root.add_child(gem)
	var glow := MeshInstance3D.new()
	glow.mesh = _glow
	glow.material_override = m[1]
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = FAR
	glow.position.y = 0.5
	root.add_child(glow)
	if Items.rarity(id) >= 2:                                    # rare and epic: a thin column of light
		var beam := MeshInstance3D.new()
		beam.mesh = _beam
		beam.material_override = m[2]
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visibility_range_end = FAR
		beam.position.y = 1.2
		root.add_child(beam)
	add_child(root)
	var y := World.height(at.x, at.z)
	root.global_position = Vector3(at.x, y, at.z)
	root.scale = Vector3.ONE * 0.01
	var p := {"node": root, "gem": gem, "id": id, "n": n, "age": 0.0, "warned": false, "phase": randf() * TAU}
	pickups.append(p)
	return p

func _build_shared() -> void:
	if _gem != null:
		return
	var s := SphereMesh.new()                                   # six sides and two rings: a cut stone
	s.radius = 0.19
	s.height = 0.38
	s.radial_segments = 6
	s.rings = 2
	_gem = s
	var q := QuadMesh.new()
	q.size = Vector2(1.7, 1.7)
	_glow = q
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.16
	c.height = 2.4
	c.radial_segments = 6
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	_beam = c

func _mat_for(col: Color, beam: bool) -> Array:
	var key := col.to_html()
	if not _mats.has(key):
		var g := StandardMaterial3D.new()
		g.albedo_color = col.lightened(0.15)
		g.emission_enabled = true
		g.emission = col
		g.emission_energy_multiplier = 1.4
		g.roughness = 0.35
		var w := FX.soft_mat(Color(col.r, col.g, col.b, 0.8), FX.soft_tex(), 1)
		var b := StandardMaterial3D.new()
		b.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		b.cull_mode = BaseMaterial3D.CULL_DISABLED
		b.albedo_color = Color(col.r, col.g, col.b, 0.16)
		_mats[key] = [g, w, b]
	return _mats[key]

func _remove(i: int) -> void:
	var p: Dictionary = pickups[i]
	if is_instance_valid(p.node):
		(p.node as Node).queue_free()
	pickups.remove_at(i)

func clear() -> void:
	while pickups.size() > 0:
		_remove(0)

# ---------- per frame ----------

func _process(dt: float) -> void:
	warn_cd = maxf(warn_cd - dt, 0.0)
	if player == null:
		return
	var pp: Vector3 = player.global_position
	var live: bool = player.dead_t < 0.0 and not player.ui_lock
	prompt_d = INF
	var near_best = null
	var near_d := USE_R
	for i in range(pickups.size() - 1, -1, -1):
		var p: Dictionary = pickups[i]
		p.age += dt
		if p.age >= LIFE:
			_remove(i)
			continue
		var node: Node3D = p.node
		var d := Vector2(node.global_position.x - pp.x, node.global_position.z - pp.z).length()
		var near_y := absf(node.global_position.y + 0.5 - pp.y) < 3.0
		if d > FAR:
			node.visible = false
			continue
		node.visible = p.age < LIFE - BLINK or int(p.age * 4.0) % 2 == 0
		var k := minf(p.age / 0.35, 1.0)
		node.scale = Vector3.ONE * (k * (2.0 - k))                    # pops up
		(p.gem as Node3D).rotation.y += dt * 1.8
		(p.gem as Node3D).position.y = 0.5 + sin(p.age * 2.4 + p.phase) * 0.07
		if d > AUTO_R * 3.0:
			p.warned = false
		if live and near_y:
			if d < AUTO_R and p.age > 0.5:
				if _collect(p, false):
					_remove(i)
					continue
			elif d < near_d:
				near_d = d
				near_best = p
	if not live or near_best == null:
		return
	var np: Dictionary = near_best
	prompt_d = near_d
	if farm != null and farm.prompt_d < near_d:                     # a herb is nearer: its prompt and key
		return
	for o in also:
		if o.prompt_d < near_d:
			return
	if hud != null:
		hud.offer("%s  Pick up %s%s" % [Settings.key_name("interact").to_upper(), Items.item_name(np.id), (" x%d" % int(np.n)) if int(np.n) > 1 else ""], near_d)
	if Input.is_action_just_pressed("interact") and not (hud != null and hud.ui_open()):
		if _collect(np, true):
			_remove(pickups.find(np))

# puts the pickup into the bag: true when all of it went in. A partial fit shrinks the pickup; nothing fitting says so.
func _collect(p: Dictionary, asked: bool) -> bool:
	var inv = player.inv
	var left: int = inv.add(p.id, int(p.n))
	var got: int = int(p.n) - left
	if got > 0:
		_got(p.id, got)
		player.quest_item(str(p.id), got)
	p.n = left
	if left <= 0:
		return true
	if (asked or not p.warned) and warn_cd <= 0.0:
		player.system("Your bag is full: the %s stays on the ground" % Items.item_name(p.id))
		warn_cd = 2.5
	p.warned = true
	return false

func _pop(text: String, col: Color) -> void:
	FX.popup(get_parent(), player.global_position + Vector3.UP * 2.1, text, col, 0.85)

func _got(id: String, n: int) -> void:
	var col := Items.rarity_col(id)
	if player.has_method("_snd"):
		player._snd("cash", -9.0, 1.6)
	if Gear.has(id):
		player.system("Found: %s (%s %s)" % [Items.item_name(id), Items.RARITY_NAMES[Items.rarity(id)].to_lower(), Gear.type_text(id).split("  ·  ")[0].to_lower()])
	elif Items.rarity(id) >= 2:
		player.system("Obtained: %s x%d" % [Items.item_name(id), n])
	_pop.call_deferred("+%d %s" % [n, Items.item_name(id)], col)        # after the quest messages this pickup queues, so it keeps off them
	if player.quick == "" and Items.usable(id):                    # the first potion you find is ready on the quick-use key
		player.quick = id
