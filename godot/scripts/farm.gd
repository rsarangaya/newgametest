extends Node3D
# Farm work outside Aldwick (M4.2): the healing herbs of the "Healing Herbs" job and the farmer of "A Delivery for the Farm" (quests.gd).
# Herbs: SPOTS are small green plants at the meadow's edge west of the farm fields, drawn as ONE MultiMesh with a shared mesh and material (no lights,
# one draw call), picked with the interact key (1 healing herb each, counted for the quest), hidden for REGROW seconds and then back. Not saved:
# every plant is back after a load. Nothing runs per frame but a few timers and, near the spots, a distance check.
# Farmer: a Standee by the farmhouse. The talk key calls player.quest_talk("farmer") and he says what the delivery needs, or his own lines.
# Prompts: loot.gd and this share the interact key, the nearest thing wins (each keeps `prompt_d`, the distance of what its key would do, INF if none).
# outskirts.gd reserves ground round each spot (keep_clear), so no rock or tree grows on a plant. main.gd makes the one Farm node.

const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const Standee := preload("res://scripts/standee.gd")
const Cheats := preload("res://scripts/cheats.gd")

const HERB := "healing_herb"
const SPOTS := [Vector2(-42.0, 97.0), Vector2(-47.0, 105.0), Vector2(-41.5, 113.0), Vector2(-50.0, 120.0), Vector2(-57.0, 108.0),
	Vector2(-59.0, 98.0), Vector2(-54.0, 127.0), Vector2(-63.0, 116.0)]
const CENTRE := Vector2(-52.0, 111.0)
const NEAR_ZONE := 40.0                  # beyond this from CENTRE the herbs do no distance checks
const REGROW := 60.0                     # seconds until a picked plant is back
const USE_R := 2.2
const FARMER_AT := Vector3(-9.5, 0.0, 100.0)
const FARMER_LOOK := Vector3(-9.5, 0.0, 92.0)
const FARMER_R := 2.8
const FARMER_LINES := ["Mind the slimes in the east fields, they ruin the wheat.", "The wife says the herbs from the west meadow make the best salve.",
	"Thank the guild for sending you. We cannot leave the farm to do it ourselves."]

var player
var hud
var loot: Node
var on_pick: Callable                    # main.gd: the tutorial's slime ambush watches the picking
var prompt_d := INF
var left: Array = []                     # per plant: seconds until it is back (0 = standing)
var mm: MultiMesh
var mmi: MultiMeshInstance3D
var farmer: Standee
var t_far := 0.0

func _ready() -> void:
	for i in SPOTS.size():
		left.append(0.0)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.mesh = _tuft()
	mm.instance_count = SPOTS.size()
	for i in SPOTS.size():
		mm.set_instance_transform(i, _xf(i))
	mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 70.0
	add_child(mmi)
	farmer = Standee.new()
	add_child(farmer)
	farmer.setup("folk_farmer", Vector3(FARMER_AT.x, World.height(FARMER_AT.x, FARMER_AT.z), FARMER_AT.z), Vector3(FARMER_LOOK.x, 0.0, FARMER_LOOK.z))
	farmer.title = "the farmer"
	farmer.lines = FARMER_LINES
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position = farmer.global_position + Vector3.UP * 0.85
	body.add_child(cs)
	add_child(body)

func spot_pos(i: int) -> Vector3:
	var p: Vector2 = SPOTS[i]
	return Vector3(p.x, World.height(p.x, p.y), p.y)

# a plant's place, turned and sized a little differently each (hidden: scaled to nothing)
func _xf(i: int) -> Transform3D:
	var s := 0.0 if float(left[i]) > 0.0 else 0.9 + 0.06 * float(i % 4)
	return Transform3D(Basis(Vector3.UP, float(i) * 2.4).scaled(Vector3.ONE * maxf(s, 0.0001)), spot_pos(i))

func standing(i: int) -> bool:
	return float(left[i]) <= 0.0

# a bright tuft of nine leaves leaning out of the ground with a pale glowing bud (surface 0, vertex colours, a little emission so it never goes dark
# in shade) and a faint column of light over it (surface 1, additive) so it can be seen from far across the meadow
func _tuft() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var dark := Color("4fa83a")
	var light := Color("b6f07a")
	for b in 9:
		var a := TAU * float(b) / 9.0
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var base := dir * 0.05
		var tip := dir * (0.5 + 0.08 * float(b % 2)) + Vector3.UP * (0.55 + 0.12 * float(b % 3))
		for v in [[base - side * 0.11, dark], [base + side * 0.11, dark], [tip, light]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var c := Vector3(0, 0.7, 0)                                       # the bud: a pale diamond
	var r := 0.15
	var ring := [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for j in 4:
		for v in [[c + ring[j], Color("f4fff0")], [c + ring[(j + 1) % 4], Color("f4fff0")], [c + Vector3(0, 0.28, 0), Color("ffffff")]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
		for v in [[c + ring[(j + 1) % 4], Color("c9f5d8")], [c + ring[j], Color("c9f5d8")], [c - Vector3(0, 0.18, 0), Color("9fe0b4")]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.35, 0.6, 0.3)
	mat.emission_energy_multiplier = 0.5
	m.surface_set_material(0, mat)
	var gt := SurfaceTool.new()                                        # two crossed quads, fading out upwards
	gt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := 0.4
	var hgt := 3.2
	var low := Color(0.7, 1.0, 0.75, 0.6)
	var high := Color(0.7, 1.0, 0.75, 0.0)
	for ax in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		for v in [[-ax * hw, low], [ax * hw, low], [ax * hw + Vector3.UP * hgt, high], [-ax * hw, low], [ax * hw + Vector3.UP * hgt, high], [-ax * hw + Vector3.UP * hgt, high]]:
			gt.set_color(v[1])
			gt.add_vertex(v[0])
	gt.commit(m)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.vertex_color_use_as_albedo = true
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.no_depth_test = false
	m.surface_set_material(1, gm)
	return m

# ---------- per frame ----------

func _process(dt: float) -> void:
	for i in left.size():                                              # regrowing
		if float(left[i]) > 0.0:
			left[i] = float(left[i]) - dt
			if float(left[i]) <= 0.0:
				left[i] = 0.0
				mm.set_instance_transform(i, _xf(i))
	prompt_d = INF
	if player == null:
		return
	var pp: Vector3 = player.global_position
	t_far -= dt
	if t_far <= 0.0:                                                   # the farmer's animation is paused when you are far
		t_far = 0.5
		var awake := Vector2(pp.x - FARMER_AT.x, pp.z - FARMER_AT.z).length() < 40.0
		var ch: Node = farmer.get_child(0)
		var pm := Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
		if ch.process_mode != pm:
			ch.process_mode = pm
	var live: bool = player.dead_t < 0.0 and not player.ui_lock
	if not live:
		return
	var best := -1                                                     # the nearest standing herb in reach
	var best_d := USE_R
	if Vector2(pp.x - CENTRE.x, pp.z - CENTRE.y).length() < NEAR_ZONE:
		for i in SPOTS.size():
			if not standing(i):
				continue
			var sp := spot_pos(i)
			var d := Vector2(sp.x - pp.x, sp.z - pp.z).length()
			if d < best_d and absf(sp.y - pp.y) < 3.0:
				best_d = d
				best = i
	var fd := Vector2(farmer.global_position.x - pp.x, farmer.global_position.z - pp.z).length()
	var talk_it := fd < FARMER_R and absf(farmer.global_position.y - pp.y) < 3.0 and (best < 0 or fd <= best_d)
	if talk_it:
		prompt_d = fd
	elif best >= 0:
		prompt_d = best_d
	else:
		return
	if loot != null and float(loot.prompt_d) <= prompt_d:              # a pickup on the ground is nearer: loot.gd's prompt and key
		return
	if loot != null:
		for o in loot.also:                                            # so is the examiner, an escort's client or a clue
			if float(o.prompt_d) < prompt_d:
				return
	var key := Settings.key_name("interact").to_upper()
	if hud != null:
		hud.offer("%s  %s" % [key, "Talk to the farmer" if talk_it else "Pick the healing herb"], prompt_d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		if talk_it:
			_talk()
		else:
			pick(best)

# picks plant i: 1 herb into the bag (a full bag leaves it standing); true when it went in
func pick(i: int) -> bool:
	if not standing(i):
		return false
	var n := 2 if player.cheat == "green" and randf() < Cheats.num("green", "double", 0.0) else 1      # Green Thumb
	n -= player.inv.add(HERB, n)
	if n <= 0:
		player.system("Your bag is full: the %s stays where it grows" % Items.item_name(HERB))
		return false
	if loot != null:
		loot._got(HERB, n)
	player.quest_item(HERB, n)
	left[i] = REGROW
	mm.set_instance_transform(i, _xf(i))
	if on_pick.is_valid():
		on_pick.call()
	return true

func _talk() -> void:
	var to: Vector3 = farmer.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	farmer.act("talk")
	player.play.talks += 1
	var line: String = player.quest_talk("farmer")
	if line != "":
		farmer.speak(line, 5.0)
	else:
		farmer.talk()
