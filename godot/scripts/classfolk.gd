extends Node3D
# What the class quests (M4.8a, classquests.gd) put in the world, made from the quest state (nothing saved): the possessed things, the
# goblin warlord and his three, the grimoire, the trophy rack, the torn pages, the fallen grimoire and its standing stones. Monsters
# exist only once their step is current, and go when their quest is no longer active (finished or dropped). Also the Talking grimoire's
# remarks while it is worn. A main child, so a room hides it all. Spar with Corwin: spar.gd.

const Quests := preload("res://scripts/quests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const World := preload("res://scripts/world.gd")
const Monster := preload("res://scripts/monster.gd")
const Critters := preload("res://scripts/critters.gd")
const Settings := preload("res://scripts/settings.gd")

const REACH := 2.4
const STONE_R := 5.2                   # wide enough that the talk camera stays inside the ring
const KILL_GAP := 45.0                 # at least this long between remarks on a kill, and only one kill in three
const LOW_HP := 0.3
const REARM_HP := 0.5                  # healed past this, the next time you are low is a new fight

var player
var hud
var loot: Node
var prompt_d := INF
var rev := -1
var mobs := {}                         # quest id -> the monsters it made (dead ones stay listed, so they are not made again)
var props := {}                        # "rack", "pages", "book"
var rack_shape: CollisionShape3D
var t := 0.0
var roll: Callable                     # tests set it (the one in three)
var said := 0                          # remarks made (tests)
var next_kill_line := 0.0
var low_armed := true
var kills_seen := -1
var level_seen := -1
var line_n := 0

func _ready() -> void:
	_stones()
	var rack := Critters.rack(true)
	var at := _ground(ClassQ.RACK)
	add_child(rack)
	rack.position = at
	var f := ClassQ.RACK_READ - ClassQ.RACK
	rack.rotation.y = atan2(f.x, f.y)
	rack.visible = false
	props["rack"] = rack
	rack_shape = _solid(rack, Vector3(1.9, 1.6, 0.3), Vector3(0, 0.8, 0))
	var pages := _pages()
	add_child(pages)
	pages.position = _ground(ClassQ.POSSESSED[2])
	pages.visible = false
	props["pages"] = pages
	var book := Critters.book()
	add_child(book)
	book.position = _ground(ClassQ.GRIMOIRE) + Vector3.DOWN * 0.22     # lying on the ground
	book.visible = false
	props["book"] = book

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, World.height(p.x, p.y), p.y)

func _solid(parent: Node3D, size: Vector3, at: Vector3, yaw := 0.0) -> CollisionShape3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.disabled = not parent.visible
	body.add_child(cs)
	parent.add_child(body)
	body.position = at
	body.rotation.y = yaw
	return cs

func _stones() -> void:
	var c := _ground(ClassQ.GRIMOIRE)
	var made := Critters.stones(STONE_R, func(x: float, z: float) -> float: return World.height(c.x + x, c.z + z) - c.y)
	var root := Node3D.new()
	add_child(root)
	root.position = c
	root.add_child(made[0])
	for s in made[1]:                                             # as wide as the stone's foot, so the camera never ends up inside one
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var round_ := CylinderShape3D.new()
		round_.radius = 0.46
		round_.height = float(s[1])
		cs.shape = round_
		body.add_child(cs)
		root.add_child(body)
		body.position = (s[0] as Vector3) + Vector3.UP * (float(s[1]) * 0.5 - 0.15)
	props["stones"] = root

# a scatter of pages on the cobbles
func _pages() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.91, 0.78)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var q := PlaneMesh.new()
	q.size = Vector2(0.22, 0.3)
	for k in 7:
		var a := k * 2.4
		var r := 0.15 + 0.11 * k
		st.append_from(q, 0, Transform3D(Basis(Vector3.UP, a * 1.7), Vector3(cos(a) * r, 0.04 + 0.002 * k, sin(a) * r)))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 40.0
	root.add_child(mi)
	return root

# ---------- what the quest state shows ----------

func _monster(kind: String, at: Vector2, qk := "") -> CharacterBody3D:
	var m: CharacterBody3D = Monster.new()
	m.player = player
	m.contract_foe = true                              # a quest's own: it cannot be tamed
	m.qkind = qk
	m.setup(kind, _ground(at) + Vector3.UP * 0.2, randi() if kind != "possessed" else ClassQ.POSSESSED.find(at))
	get_parent().add_child(m)
	return m

func _make(id: String) -> void:
	var list: Array = []
	match id:
		"overdue_1":
			for i in range(Quests.progress(player.quests, id, 0), ClassQ.POSSESSED.size()):
				list.append(_monster("possessed", ClassQ.POSSESSED[i]))
		"notched_trial":
			list.append(_monster("goblin_warlord", ClassQ.WARLORD))
			for o in [Vector2(-3.0, 1.5), Vector2(1.0, 3.6), Vector2(-1.5, -3.0)]:
				list.append(_monster("den_goblin", ClassQ.WARLORD + o, "-" ))
		"overdue_trial":
			list.append(_monster("grimoire", ClassQ.GRIMOIRE))
	mobs[id] = list

func _drop(id: String) -> void:
	for m in mobs[id]:
		if is_instance_valid(m) and not m.is_queued_for_deletion() and (m.alive() or m.yielded) and not m.tamed:
			if player.lock_target == m:
				player.lock_target = null
			if player.get("aim_mon") == m:
				player.aim_mon = null
			m.queue_free()
	mobs.erase(id)

const STEP := {"overdue_1": 0, "notched_trial": 0, "overdue_trial": 1}     # the step each one's monsters stand on

func sync() -> void:
	var q: Dictionary = player.quests
	for id in mobs.keys():
		if not Quests.is_active(q, id):
			_drop(id)
	for id in STEP:
		if not mobs.has(id) and Quests.current(q, id) == int(STEP[id]):
			_make(id)
	var talking: bool = hud != null and hud.talk_open and hud.talkview.npc == "grimoire"
	var choosing := Quests.current(q, "overdue_trial") == 2
	if choosing and mobs.has("overdue_trial"):                  # the beaten book lies where it fell
		for m in mobs.overdue_trial:
			if is_instance_valid(m) and m.yielded and not m.is_queued_for_deletion():
				(props.book as Node3D).position = Vector3(m.global_position.x, World.height(m.global_position.x, m.global_position.z) - 0.22, m.global_position.z)
				m.queue_free()
	if not talking:
		(props.book as Node3D).visible = choosing
	var rack_on := Quests.current(q, "notched_trial") == 1
	(props.rack as Node3D).visible = rack_on
	rack_shape.disabled = not rack_on
	(props.pages as Node3D).visible = Quests.current(q, "overdue_1") == 1

# ---------- the Talking grimoire ----------

func _remark(lines: Array) -> void:
	said += 1
	player.system("Grimoire: %s" % str(lines[line_n % lines.size()]))
	line_n += 1

func _remarks() -> void:
	var kills := int(player.play.kills)
	var lv := int(player.stats.level)
	var worn: bool = player.eq.count("talking_grimoire") > 0
	if worn and kills_seen >= 0 and kills > kills_seen and t >= next_kill_line:
		var r: float = float(roll.call()) if roll.is_valid() else randf()
		if r < 1.0 / 3.0:
			next_kill_line = t + KILL_GAP
			_remark(ClassQ.GRIMOIRE_KILL)
	if worn and level_seen >= 0 and lv > level_seen:
		_remark(ClassQ.GRIMOIRE_LEVEL)
	kills_seen = kills
	level_seen = lv
	var f: float = player.stats.hp / maxf(player.stats.max_hp(), 1.0)
	if worn and low_armed and f < LOW_HP and f > 0.0:
		low_armed = false
		_remark(ClassQ.GRIMOIRE_LOW)
	elif f > REARM_HP:
		low_armed = true

# ---------- per frame ----------

func _process(dt: float) -> void:
	if player == null:
		return
	t += dt
	_remarks()
	var talking: bool = hud != null and hud.talk_open
	if player.quest_rev != rev and not (talking and hud.talkview.npc == "grimoire"):
		rev = player.quest_rev
		sync()
	prompt_d = INF
	var book: Node3D = props.book
	if not book.visible or player.dead_t >= 0.0 or player.ui_lock or player.outside_spot != null:
		return
	var pp: Vector3 = player.global_position
	var d := Vector2(book.global_position.x - pp.x, book.global_position.z - pp.z).length()
	if d >= REACH or absf(book.global_position.y - pp.y) > 3.0:
		return
	prompt_d = d
	if loot != null:
		if float(loot.prompt_d) <= d or (loot.farm != null and float(loot.farm.prompt_d) <= d):
			return
		for o in loot.also:
			if o != self and float(o.prompt_d) < d:
				return
	if hud != null:
		hud.offer("%s  Talk to the grimoire" % Settings.key_name("interact").to_upper(), d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		hud.open_talk("grimoire", book)
