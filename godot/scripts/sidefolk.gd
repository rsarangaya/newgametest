extends Node3D
# The side quests' people out of doors (M4.7a): Marta at the bread stall, Lina by the fountain and Pip the kobold child (at his hideout,
# later at the stall), and the rats of "The Vanishing Flour" (made from the quest state, like main.gd _sync_foes; nothing saved). A main
# child, so a room hides it all. M4.7b adds Old Hanne by the well, Mira the ghost (there only while the chain waits on her) and the crying
# from the well while the chain is not done. The interact key next to one of them opens the talk window (hud.open_talk); the key is shared with
# loot.gd, farm.gd and clues.gd (the nearest wins, `prompt_d`). Per frame: a distance check and Pip's tremble.

const Quests := preload("res://scripts/quests.gd")
const Sides := preload("res://scripts/sidequests.gd")
const World := preload("res://scripts/world.gd")
const Standee := preload("res://scripts/standee.gd")
const Monster := preload("res://scripts/monster.gd")
const Settings := preload("res://scripts/settings.gd")
const Toon := preload("res://scripts/toon.gd")

const GHOST := preload("res://shaders/ghost.gdshader")
const REACH := {"marta": 2.8, "lina": 2.4, "pip": 2.4, "hanne": 2.4, "mira": 2.8}
const HOVER := 0.14                      # Mira floats this far off the ground, and bobs HOVER_BOB round it
const HOVER_BOB := 0.1
const CRY_R := 14.0                      # the crying is heard this close to the well
const CRY_EVERY := 6.0
const CRY_LINE := "...hic... hic..."
const RATS := 3
const RAT_SPOTS := [Vector2(-1.5, -4.6), Vector2(0.0, -5.2), Vector2(1.5, -4.6)]    # behind the stall, in the stall's frame
const PIP_STALL := Vector2(2.1, 0.6)
const AWAKE := 40.0                      # beyond this their animation is paused

var player
var hud
var loot: Node
var prompt_d := INF
var people := {}                        # id -> the node (Standee, or Pip's mesh node)
var shapes := {}                        # id -> CollisionShape3D
var rats: Array = []
var pip_at := ""                        # "" (not here), "hideout" or "stall"
var rev := -1
var far_t := 0.0
var t := 0.0
var mira_on := false                    # she is there (the quest waits on her)
var mira_fade := 0.0                    # 1 solid, 0 gone: she fades rather than blinks out
var mira_base := Vector3.ZERO
var ghost_mats: Array = []
var cry: Label3D
var cry_t := 1.0
var cry_show := 0.0
var cries := 0                          # sobs heard so far (tests)
const PLAQUE_REACH := 2.6
var plaque: Node3D                      # the hero statue's brass plate (read with the interact key)
var sneakers: Node3D                    # what you look at while reading it

func _ready() -> void:
	_stand("marta", "folk_baker", _ground(Sides.stall_at(0.0, -0.15)), _ground(Sides.stall_at(0.0, 2.0)), 0.93)
	_stand("lina", "folk_weaver", _ground(Vector3(Sides.LINA_AT.x, 0.0, Sides.LINA_AT.y)), _ground(Vector3(Sides.LINA_AT.x + 3.0, 0.0, Sides.LINA_AT.y)), 0.9)
	_stand("hanne", "folk_weaver", _ground(Vector3(Sides.HANNE_AT.x, 0.0, Sides.HANNE_AT.y)), _ground(Vector3(Sides.HANNE_AT.x - 1.0, 0.0, Sides.HANNE_AT.y + 3.0)), 0.88)
	_grey_hair(people.hanne)                                # she is old
	_mira()
	_statue_points()
	var pip := _kobold()
	add_child(pip)
	people["pip"] = pip
	_collider("pip", Vector3.ZERO, 0.22, 0.9)
	var sign_lbl := Label3D.new()                          # the sign over the stall's front
	sign_lbl.text = "Bread"
	sign_lbl.font = hud.font_head
	sign_lbl.font_size = 64
	sign_lbl.pixel_size = 0.006
	sign_lbl.outline_size = 16
	sign_lbl.modulate = Color(1.0, 0.92, 0.66)
	sign_lbl.visibility_range_end = 40.0
	sign_lbl.position = Sides.stall_at(0.0, 1.62) + Vector3.UP * 2.9
	sign_lbl.rotation.y = Sides.STALL_YAW
	add_child(sign_lbl)
	_place_pip("")
	cry = Label3D.new()                                    # the sob from the well
	cry.text = CRY_LINE
	cry.font_size = 34
	cry.fixed_size = true
	cry.pixel_size = 0.0011
	cry.outline_size = 12
	cry.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cry.no_depth_test = true
	cry.render_priority = 10
	cry.modulate = Color(0.72, 0.84, 1.0)
	cry.visible = false
	cry.add_to_group("bubble")
	cry.position = _ground(Vector3(Sides.WELL.x, 0.0, Sides.WELL.y)) + Vector3.UP * 2.0
	add_child(cry)

# silver hair on a townsperson's own hair mesh
func _grey_hair(s: Node3D) -> void:
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not (m.name.contains("Hair") or m.name.contains("Eyebrows")):
			continue
		for i in m.mesh.get_surface_count():
			var mat = m.get_surface_override_material(i)
			if mat is ShaderMaterial:
				mat.set_shader_parameter("albedo", Color(0.78, 0.79, 0.82))
				mat.set_shader_parameter("use_tex", false)

# a small child, pale blue and see-through, without a body to bump into
func _mira() -> void:
	mira_base = _ground(Vector3(Sides.MIRA_AT.x, 0.0, Sides.MIRA_AT.y))
	_stand("mira", "folk_weaver", mira_base, _ground(Vector3(Sides.MIRA_AT.x - 1.0, 0.0, Sides.MIRA_AT.y + 3.0)), 0.6, false)       # a child
	var s: Node3D = people.mira
	for mi in s.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src = m.get_surface_override_material(i)
			var g := ShaderMaterial.new()
			g.shader = GHOST
			if src is ShaderMaterial:
				for k in ["albedo", "use_tex", "albedo_tex"]:
					var v = src.get_shader_parameter(k)
					if v != null:
						g.set_shader_parameter(k, v)
			m.set_surface_override_material(i, g)
			ghost_mats.append(g)
	s.visible = false

func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, World.height(p.x, p.z), p.z)

func _stand(id: String, model: String, at: Vector3, look: Vector3, height: float, solid := true) -> void:
	var s := Standee.new()
	add_child(s)
	s.setup(model, at, look, height)
	s.title = str(Sides.PEOPLE[id].title)
	s.set_meta("home_face", Vector3(look.x - at.x, 0.0, look.z - at.z))
	people[id] = s
	if solid:
		_collider(id, at, 0.3, 1.7)

# a solid body, and the townsfolk's grid cells round it marked so walkers go round (world.gd block)
func _collider(id: String, at: Vector3, radius: float, h: float) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = h
	cs.shape = cap
	cs.position = at + Vector3.UP * h * 0.5
	body.add_child(cs)
	add_child(body)
	shapes[id] = cs
	if id != "pip":
		_block(at, radius + 0.3)

func _block(at: Vector3, r: float) -> void:
	if World.block.is_empty():
		return
	var n := int(ceil(r / World.BLOCK_CELL))
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var x: int = int((at.x + World.BLOCK_R) / World.BLOCK_CELL) + i
			var z: int = int((at.z + World.BLOCK_R) / World.BLOCK_CELL) + j
			if x >= 0 and z >= 0 and x < World.BLOCK_N and z < World.BLOCK_N and Vector2(i, j).length() * World.BLOCK_CELL <= r:
				World.block[z * World.BLOCK_N + x] = 1

# a small, big-eared, rust-brown figure in a rag: one mesh, vertex colours, the townsfolk's ink outline
func _kobold() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skin := Color(0.66, 0.37, 0.22)
	var belly := Color(0.82, 0.6, 0.4)
	var rag := Color(0.36, 0.32, 0.28)
	var dark := Color(0.12, 0.08, 0.06)
	for s in [-1.0, 1.0]:
		_part(st, _cyl(0.055, 0.045, 0.22), Vector3(s * 0.08, 0.11, 0.0), Basis(), skin)                       # legs
		_part(st, _ball(0.06), Vector3(s * 0.08, 0.03, 0.05), Basis().scaled(Vector3(1.0, 0.55, 1.5)), skin)    # feet
		_part(st, _cyl(0.035, 0.03, 0.25), Vector3(s * 0.15, 0.37, 0.09), Basis(Vector3.RIGHT, -1.0) * Basis(Vector3.BACK, s * 0.35), skin)   # arms, held in
		_part(st, _ball(0.045), Vector3(s * 0.09, 0.32, 0.2), Basis(), skin)                                   # paws
		_part(st, _cyl(0.0, 0.075, 0.27), Vector3(s * 0.17, 0.77, -0.01), Basis(Vector3.BACK, -s * 0.8), skin)   # ears
		_part(st, _cyl(0.0, 0.04, 0.17), Vector3(s * 0.165, 0.765, 0.025), Basis(Vector3.BACK, -s * 0.8), belly)
		_part(st, _ball(0.04), Vector3(s * 0.072, 0.655, 0.155), Basis(), Color(1.0, 0.85, 0.3))               # eyes
		_part(st, _ball(0.019), Vector3(s * 0.072, 0.652, 0.192), Basis(), dark)
	_part(st, _ball(0.15), Vector3(0.0, 0.35, 0.0), Basis().scaled(Vector3(1.0, 1.15, 0.9)), skin)              # body
	_part(st, _cyl(0.13, 0.19, 0.24), Vector3(0.0, 0.31, 0.0), Basis(), rag)
	_part(st, _ball(0.18), Vector3(0.0, 0.62, 0.03), Basis().scaled(Vector3(1.0, 0.92, 0.95)), skin)            # head
	_part(st, _ball(0.085), Vector3(0.0, 0.575, 0.18), Basis().scaled(Vector3(1.0, 0.75, 1.0)), belly)          # snout
	_part(st, _ball(0.025), Vector3(0.0, 0.6, 0.262), Basis(), dark)
	_part(st, _cyl(0.005, 0.05, 0.3), Vector3(0.0, 0.25, -0.21), Basis(Vector3.RIGHT, -1.15), skin)            # tail
	var mesh := st.commit()
	mesh.surface_set_material(0, Toon.mat(Color.WHITE, false, {"use_vcol": true, "width": 1.6, "rim": 0.4}))
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = AWAKE
	root.add_child(mi)
	return root

func _ball(r: float) -> Mesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m

func _cyl(top: float, bottom: float, h: float) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	return m

func _part(st: SurfaceTool, m: Mesh, at: Vector3, basis: Basis, col: Color) -> void:
	var a := m.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var nb := basis.inverse().transposed()
	for i in idx:
		st.set_color(col)
		st.set_normal((nb * norms[i]).normalized())
		st.add_vertex(basis * verts[i] + at)

# ---------- who is where ----------

# where Pip is for this state of the flour quest
func pip_place(q: Dictionary) -> String:
	var picked := Quests.choice(q, "flour.kobold")
	if Quests.is_active(q, "flour"):
		var i := Quests.current(q, "flour")
		if picked == "feed":
			return "hideout"
		if picked == "" and (i == 2 or i == 3):
			return "hideout"
		return ""
	return "stall" if Quests.times_done(q, "flour") > 0 and picked == "feed" else ""

func _place_pip(where: String) -> void:
	pip_at = where
	var pip: Node3D = people.pip
	pip.visible = where != ""
	(shapes.pip as CollisionShape3D).disabled = where == ""
	if where == "":
		return
	var at := Vector3(Sides.HIDEOUT.x, 0.0, Sides.HIDEOUT.y)
	var face := Vector3(0.0, 0.0, 1.0)
	if where == "stall":
		at = Sides.stall_at(PIP_STALL.x, PIP_STALL.y)
		face = Basis(Vector3.UP, Sides.STALL_YAW) * Vector3(0.0, 0.0, 1.0)
	at = _ground(at)
	pip.global_position = at
	pip.rotation.y = atan2(face.x, face.z)
	(shapes.pip as CollisionShape3D).global_position = at + Vector3.UP * 0.45

# two points of the statue (town.gd _hero_statue): the plaque on the front face of the plinth and the feet above it
func _statue_points() -> void:
	var s := Sides.STATUE
	var b := Basis(Vector3.UP, atan2(-s.x, -s.y))
	var c := _ground(Vector3(s.x, 0.0, s.y))
	plaque = Node3D.new()
	add_child(plaque)
	plaque.global_position = c + b * Vector3(0.0, 0.7, 0.65)
	sneakers = Node3D.new()
	add_child(sneakers)
	sneakers.global_position = c + b * Vector3(0.0, 1.45, 0.4)

# she is there from the question of her fate until she has what the choice asks
func mira_here(q: Dictionary) -> bool:
	var i := Quests.current(q, "well")
	if i < 0:
		return false
	var o: Dictionary = Quests.objectives("well")[i]
	return str(o.type) == "choice" or o.has("if")

func _mira_step(dt: float, pp: Vector3) -> void:
	var s: Node3D = people.mira
	mira_fade = move_toward(mira_fade, 1.0 if mira_on else 0.0, dt * 1.4)
	s.visible = mira_fade > 0.0
	if not s.visible:
		return
	for m in ghost_mats:
		(m as ShaderMaterial).set_shader_parameter("fade", mira_fade)
	s.global_position = mira_base + Vector3.UP * (HOVER + HOVER_BOB * sin(t * 1.6))

func _cry_step(dt: float, pp: Vector3, talking: bool) -> void:
	cry_show -= dt
	cry_t -= dt
	var d := Vector2(pp.x - Sides.WELL.x, pp.z - Sides.WELL.y).length()
	var heard: bool = d < CRY_R and Quests.times_done(player.quests, "well") <= 0 and player.outside_spot == null
	if heard and cry_t <= 0.0 and not talking and player.dead_t < 0.0 and not (hud != null and hud.ui_open()):
		cry_t = CRY_EVERY
		cry_show = 2.6
		cries += 1
		player._snd("sob", -6.0 - d * 0.9)
	cry.visible = heard and cry_show > 0.0 and not talking
	cry.modulate.a = clampf(cry_show * 2.0, 0.0, 1.0)

# the talk window turns him to you
func face(id: String, to: Vector3) -> void:
	if id == "pip":
		var d := to - (people.pip as Node3D).global_position
		(people.pip as Node3D).rotation.y = atan2(d.x, d.z)

func _rat_step(q: Dictionary) -> int:
	var i := Quests.current(q, "flour")
	return 3 - Quests.progress(q, "flour", i) if i == 1 else 0

func _sync_rats() -> void:
	var owed := _rat_step(player.quests)
	rats = rats.filter(func(m): return is_instance_valid(m) and m.alive())
	if owed <= 0:
		for m in rats:
			if player.lock_target == m:
				player.lock_target = null
			if player.get("aim_mon") == m:
				player.aim_mon = null
			m.queue_free()
		rats.clear()
		return
	for n in range(rats.size(), owed):
		var p := Sides.stall_at(RAT_SPOTS[n].x, RAT_SPOTS[n].y)
		var m: CharacterBody3D = Monster.new()
		get_parent().add_child(m)
		m.setup("rat", _ground(p) + Vector3.UP * 0.2, randi())
		m.player = player
		m.contract_foe = true
		m.qkind = "flour_rat"                              # the cave's rats do not count, and these not for the cave
		rats.append(m)

# ---------- per frame ----------

func _process(dt: float) -> void:
	if player == null:
		return
	t += dt
	var talking: bool = hud != null and hud.talk_open
	if player.quest_rev != rev and not (talking and hud.talkview.npc in ["pip", "mira"]):       # they do not vanish in the middle of their words
		rev = player.quest_rev
		var where := pip_place(player.quests)
		if where != pip_at:
			_place_pip(where)
		mira_on = mira_here(player.quests)
		_sync_rats()
	var pp: Vector3 = player.global_position
	_mira_step(dt, pp)
	_cry_step(dt, pp, talking)
	far_t -= dt
	if far_t <= 0.0:
		far_t = 0.5
		for id in ["marta", "lina", "hanne", "mira"]:
			var s: Node3D = people[id]
			var ch: Node = s.get_child(0)
			var pm := Node.PROCESS_MODE_INHERIT if s.global_position.distance_to(pp) < AWAKE else Node.PROCESS_MODE_DISABLED
			if ch.process_mode != pm:
				ch.process_mode = pm
	if pip_at != "" and people.pip.global_position.distance_to(pp) < AWAKE:           # he trembles in hiding, and bobs at work
		var body: Node3D = people.pip.get_child(0)
		body.rotation.z = sin(t * 21.0) * 0.025 if pip_at == "hideout" and not talking else 0.0
		body.position.y = absf(sin(t * 3.0)) * 0.03 if pip_at == "stall" else 0.0
	prompt_d = INF
	if player.dead_t >= 0.0 or player.ui_lock or player.outside_spot != null:
		return
	var best := ""
	var best_d := INF
	for id in people:
		if (id == "pip" and pip_at == "") or (id == "mira" and not mira_on):
			continue
		var at: Vector3 = people[id].global_position
		var d := Vector2(at.x - pp.x, at.z - pp.z).length()
		if d < float(REACH[id]) and d < best_d and absf(at.y - pp.y) < 3.0:
			best = id
			best_d = d
	var pd := Vector2(plaque.global_position.x - pp.x, plaque.global_position.z - pp.z).length()
	if pd < PLAQUE_REACH and pd < best_d and absf(plaque.global_position.y - pp.y) < 3.0:
		best = "plaque"
		best_d = pd
	if best == "":
		return
	prompt_d = best_d
	if loot != null:
		if float(loot.prompt_d) <= best_d or (loot.farm != null and float(loot.farm.prompt_d) <= best_d):
			return
		for o in loot.also:
			if o != self and float(o.prompt_d) < best_d:
				return
	if hud != null:
		if best == "plaque":
			hud.offer("%s  Read the plaque" % Settings.key_name("interact").to_upper(), best_d)
		else:
			var who: String = "the kobold" if best == "pip" and Quests.choice(player.quests, "flour.kobold") != "feed" else Sides.PEOPLE[best].name
			hud.offer("%s  Talk to %s" % [Settings.key_name("interact").to_upper(), who], best_d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		if best == "plaque":
			hud.say_note("Plaque", Sides.PLAQUE, plaque.global_position, sneakers)
		else:
			hud.open_talk(best, people[best])
