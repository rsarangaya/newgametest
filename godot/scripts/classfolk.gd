extends Node3D
# What the class quests (M4.8a, classquests.gd) put in the world, made from the quest state (nothing saved): the possessed things, the
# goblin warlord and his three, the grimoire, the trophy rack, the torn pages, the fallen grimoire and its standing stones. Monsters
# exist only once their step is current, and go when their quest is no longer active (finished or dropped). Also the Talking grimoire's
# remarks while it is worn. A main child, so a room hides it all. Spar with Corwin: spar.gd. M4.8b: Wren by her range, the blood trail,
# the poachers' camp and Hask, the pilgrims' shrine and bell, the cairn, the restless dead and Ysolde once her walk is over. Wren's round
# itself: range.gd.

const Quests := preload("res://scripts/quests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const World := preload("res://scripts/world.gd")
const Monster := preload("res://scripts/monster.gd")
const Critters := preload("res://scripts/critters.gd")
const Settings := preload("res://scripts/settings.gd")
const Standee := preload("res://scripts/standee.gd")
const Sides := preload("res://scripts/sidequests.gd")
const FX := preload("res://scripts/fx.gd")

const REACH := 2.4
const TALK_REACH := 2.6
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
var folk := {}                         # "wren" always; "hask" / "ysolde" only while they are there (standees)
var charm_nodes: Array = []            # Ysolde's violet eyes
var blood: Array = []                  # the three splats of the trail
var camp_root: Node3D
var camp_shape: CollisionShape3D
var ring_step := -2                    # the step of "The Pilgrim's Bell" seen last (the bell rings as it passes)
var tolled := false                    # the charm's bell has tolled in this talk

func _ready() -> void:
	_stones()
	_wren()
	_shrine_and_cairn()
	_camp()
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

# Wren by the low fence of her range (west of the north gate), and the fence itself
func _wren() -> void:
	var at := _ground(ClassQ.WREN_AT)
	var s := _stand("wren", "folk_ranger", at, at + Vector3(10.0, 0.0, 2.0), 0.93)
	s.set_meta("mentor", "wren")
	Critters.wren_kit(s)
	var cap := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.7
	cap.shape = shape
	var body := StaticBody3D.new()
	body.add_child(cap)
	add_child(body)
	cap.position = at + Vector3.UP * 0.85
	var x := ClassQ.FIRE_AT.x
	var z := ClassQ.FIRE_AT.y
	var f := Critters.fence(12.0, func(dz: float) -> float: return World.height(x, z + dz))
	add_child(f)
	f.position = Vector3(x, 0.0, z)
	_solid(f, Vector3(0.3, 0.8, 12.0), Vector3(0, 0.4, 0))

func _shrine_and_cairn() -> void:
	var sh := Critters.shrine()
	add_child(sh)
	sh.position = _ground(ClassQ.SHRINE)
	_solid(sh, Vector3(1.9, 1.0, 1.0), Vector3(0, 0.5, -0.1))
	var c := Critters.cairn()
	add_child(c)
	c.position = _ground(ClassQ.CAIRN)
	_solid(c, Vector3(1.0, 1.0, 1.0), Vector3(0, 0.5, 0))
	for m in sh.find_children("*", "MeshInstance3D", true, false) + c.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).visibility_range_end = 120.0

func _camp() -> void:
	camp_root = Critters.camp()
	add_child(camp_root)
	camp_root.position = _ground(ClassQ.CAMP) + Vector3(0.0, -0.05, -3.0)
	camp_root.visible = false
	camp_shape = _solid(camp_root, Vector3(2.7, 1.2, 1.0), Vector3(0, 0.6, -2.7))
	for p in ClassQ.TRAIL:
		var b := Critters.blood()
		add_child(b)
		b.position = _ground(p)
		b.visible = false
		blood.append(b)

# a standee of this room, turned to `look`
func _stand(id: String, model: String, at: Vector3, look: Vector3, height: float) -> Node3D:
	var s := Standee.new()
	add_child(s)
	s.setup(model, at, look, height)
	s.title = str(Sides.PEOPLE[id].title)
	s.set_meta("home_face", Vector3(look.x - at.x, 0.0, look.z - at.z))
	folk[id] = s
	return s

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
	get_parent().add_child(m)                          # (before setup: a townsperson's kind needs the tree for its materials)
	m.setup(kind, _ground(at) + Vector3.UP * 0.2, randi() if kind != "possessed" else ClassQ.POSSESSED.find(at))
	return m

func _make(id: String) -> void:
	var list: Array = []
	var q: Dictionary = player.quests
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
		"pilgrim_1":
			for i in range(Quests.progress(q, id, 0), ClassQ.DEAD.size()):
				list.append(_monster("skeleton", ClassQ.DEAD[i], "restless_dead"))
		"one_arrow_trial":
			for i in range(Quests.progress(q, id, 3), ClassQ.POACHERS.size()):
				list.append(_monster("poacher", ClassQ.POACHERS[i]))
		"hask":
			list.append(_monster("hask", ClassQ.HASK_AT))
			list[0]._say("Who told you about this place? Get them!", 3.0)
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

# what stands where: key -> [quest, the step its monsters stand on]
const STEP := {"overdue_1": ["overdue_1", 0], "notched_trial": ["notched_trial", 0], "overdue_trial": ["overdue_trial", 1],
	"pilgrim_1": ["pilgrim_1", 0], "one_arrow_trial": ["one_arrow_trial", 3], "hask": ["one_arrow_trial", 4]}

func sync() -> void:
	var q: Dictionary = player.quests
	for id in mobs.keys():
		if not Quests.is_active(q, str(STEP[id][0])):
			_drop(id)
	for id in STEP:
		if not mobs.has(id) and Quests.current(q, str(STEP[id][0])) == int(STEP[id][1]):
			_make(id)
	_sync_b(q)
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

# the Archer's and Acolyte's scenes from the quest state
func _sync_b(q: Dictionary) -> void:
	var trail := Quests.current(q, "one_arrow_trial")
	for i in blood.size():
		(blood[i] as Node3D).visible = trail >= i                     # one after another, the trail stays while the trial runs
	var camp_on := Quests.is_active(q, "one_arrow_trial")
	camp_root.visible = camp_on
	camp_shape.disabled = not camp_on
	# the beaten leader: a standee where he gave in, until the question is answered
	var hask_on := trail == 5
	if hask_on and not folk.has("hask"):
		var at := _ground(ClassQ.HASK_AT)
		for m in mobs.get("hask", []):
			if is_instance_valid(m) and m.yielded and not m.is_queued_for_deletion():
				at = _ground(Vector2(m.global_position.x, m.global_position.z))
				m.queue_free()
		var h := _stand("hask", "folk_labourer", at, player.global_position, 0.97)
		h.set_meta("mentor", "hask")
		Critters.outlaw(h, true)
	elif not hask_on and folk.has("hask"):
		(folk.hask as Node).queue_free()
		folk.erase("hask")
	# Ysolde after her walk, charmed, until the choice is made
	var ysolde_on := Quests.current(q, "pilgrim_trial") == 1
	if ysolde_on and not folk.has("ysolde"):
		var end: Vector3 = get_parent().escort_node.side_end
		var at := end if end != Vector3.INF else _ground(ClassQ.YSOLDE_AT)
		var s := _stand("ysolde", "folk_scout", at, player.global_position, 0.9)
		s.set_meta("mentor", "ysolde")
		Critters.pilgrim(s)
		charm_nodes = Critters.charm(s)
	elif not ysolde_on and folk.has("ysolde"):
		var s: Node3D = folk.ysolde
		var broke := Quests.choice(q, "pilgrim_trial.charm") == "break"
		if Quests.choice(q, "pilgrim_trial.charm") != "":
			FX.burst(get_parent(), s.global_position + Vector3.UP * 1.2, Color(1.0, 0.95, 0.8) if broke else Color(0.7, 0.3, 1.0), 30, 3.2)
			FX.ring(get_parent(), s.global_position, Color(1.0, 0.9, 0.6) if broke else Color(0.65, 0.3, 1.0), 2.6, 0.6)
		s.queue_free()
		folk.erase("ysolde")
		charm_nodes.clear()
	# the shrine's bell, rung when the step passes
	var step := Quests.current(q, "pilgrim_1")
	if ring_step == 1 and step == 2:
		toll()
	ring_step = step

# the bell over the road: a ring of light and its note
func toll() -> void:
	var at := _ground(ClassQ.SHRINE)
	FX.ring(get_parent(), at, Color(1.0, 0.9, 0.55), 6.0, 0.9)
	FX.ring(get_parent(), at + Vector3.UP * 1.8, Color(1.0, 0.95, 0.7), 2.4, 0.7)
	player._snd("bell", -2.0)

# a word over a standee's head (range.gd: "Not bad. Again?")
func say(id: String, line: String) -> void:
	if folk.has(id):
		(folk[id] as Node3D).speak(line, 3.0)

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
	if player.quest_rev != rev and not (talking and hud.talkview.npc in ["grimoire", "hask", "ysolde"]):       # they do not go mid-word
		rev = player.quest_rev
		sync()
	var charmed: bool = talking and hud.talkview.npc == "ysolde"
	if charmed and not tolled:
		toll()                                                      # her charm makes it ring by itself
	tolled = charmed
	prompt_d = INF
	if player.dead_t >= 0.0 or player.ui_lock or player.outside_spot != null:
		return
	var pp: Vector3 = player.global_position
	var who := ""
	var node: Node3D = null
	var d := INF
	for id in folk:
		var n: Node3D = folk[id]
		var nd := Vector2(n.global_position.x - pp.x, n.global_position.z - pp.z).length()
		if nd < TALK_REACH and nd < d and absf(n.global_position.y - pp.y) < 3.0:
			who = id
			node = n
			d = nd
	var book: Node3D = props.book
	if book.visible:
		var bd := Vector2(book.global_position.x - pp.x, book.global_position.z - pp.z).length()
		if bd < REACH and bd < d and absf(book.global_position.y - pp.y) <= 3.0:
			who = "grimoire"
			node = book
			d = bd
	if node == null:
		return
	prompt_d = d
	if loot != null:
		if float(loot.prompt_d) <= d or (loot.farm != null and float(loot.farm.prompt_d) <= d):
			return
		for o in loot.also:
			if o != self and float(o.prompt_d) < d:
				return
	if hud != null:
		hud.offer("%s  Talk to %s" % [Settings.key_name("interact").to_upper(), str(Sides.PEOPLE[who].title)], d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		hud.open_talk(who, node)
