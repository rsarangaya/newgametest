extends Node3D
# Aldwick's Adventurer's Guild desk, inside the guild hall (interior.gd builds the hall and calls setup() with the middle of the
# wall behind the counter and the direction from the door towards it): a counter with the receptionist, the appraisal crystal on its pedestal, a quest board, the guild sign and
# two adventurers loitering. Talk to the receptionist (interact, E) to register:
#   welcome -> your name for the card -> touch the crystal (it reads a grade for each of the eight skills, skills.gd aptitude();
#   its glow is the best grade's colour, an A makes it flare, an S makes it flare and crack, and the onlookers react) ->
#   the appraisal: the grades and the skill the crystal awakens -> guild card (rank F) and system messages. No class is chosen:
#   a registered Adventurer applies for one from the card (level and key skill, classes.gd APPLY_REQ). Registered players get
#   their guild card when they talk to her again.
# The world part and the window both live here; interior.gd adds it and hands it the player, HUD, sounds and the menu's theme.

const Classes := preload("res://scripts/classes.gd")
const Skills := preload("res://scripts/skills.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const GRADE_COL := {"S": Color(1.0, 0.8, 0.25), "A": Color(0.95, 0.45, 1.0), "B": Color(0.4, 0.7, 1.0), "C": Color(0.4, 0.95, 0.6),
	"D": Color(0.75, 0.8, 0.85), "E": Color(0.6, 0.6, 0.66), "F": Color(0.8, 0.42, 0.42)}
const LINES := {
	"S": ["An S?! At registration?", "The crystal... it's cracking!", "Who IS that?"],
	"A": ["An A grade. Not bad, rookie.", "That's a strong glow.", "Keep an eye on that one."],
	"B": ["Decent. Plenty of B's make it.", "Another rookie, huh.", "Good luck out there."],
	"low": ["Hah, it barely lit up.", "Don't die to the first slime.", "Everyone starts somewhere."],
}
const RANKS := {"F": "Novice", "E": "Apprentice", "D": "Journeyman", "C": "Veteran", "B": "Elite", "A": "Hero-class", "S": "Legend"}

const Standee := preload("res://scripts/standee.gd")
const Veteran := preload("res://scripts/veteran.gd")
const Relations := preload("res://scripts/relations.gd")
const Quests := preload("res://scripts/quests.gd")
const Pointer := preload("res://scripts/pointer.gd")

var player: Node3D
var hud: Node
var sfx: Node
var theme_: Theme
var font_head: Font

var out := Vector3.ZERO           # from the hall's door towards the counter
var anchor := Vector3.ZERO        # the middle of the wall behind the counter (inside the hall)
var side := Vector3.ZERO
var desk_spot := Vector3.ZERO     # where the player stands to talk
var board_spot := Vector3.ZERO    # where the player stands at the quest board
var qb_pos := Vector3.ZERO        # the board itself
var receptionist: Standee
var onlookers: Array = []
var shapes := {}                  # Standee -> its collider (veteran.gd turns Garrick's off while he walks)
var veteran: Node                 # Garrick's scene (veteran.gd)
var beside: Array = []            # people standing by the board (hall.gd): nearer one of them, E talks instead
var marker: MeshInstance3D        # the gold pointer over the desk while the tutorial says "register"
var crystal: Node3D
var crystal_mat: StandardMaterial3D
var crystal_light: OmniLight3D
var sparks: CPUParticles3D
var crack: Node3D
var glow_col := Color(0.55, 0.8, 1.0)
var glow := 0.25                  # 0..1 brightness
var reading := -1.0               # seconds into a crystal reading, -1 when not reading
var flared := false
var greeted := false
var t := 0.0

var ui: CanvasLayer
var panel: PanelContainer
var box: VBoxContainer
var scroll: ScrollContainer        # holds the box: a window taller than the free room scrolls
var open := false
var name_edit: LineEdit
var apt := {}                      # skill id -> grade, from the last reading
var asking := ""                   # the class in the "Become a ...?" question ("" = none): Esc answers it first

func setup(p: Node3D, h: Node, s: Node, th: Theme, fh: Font, at: Vector3, towards: Vector3) -> void:
	player = p
	hud = h
	sfx = s
	theme_ = th
	font_head = fh
	anchor = at
	out = towards.normalized()
	side = Vector3(-out.z, 0, out.x)
	var face := Basis.looking_at(out, Vector3.UP)          # +Z towards the door: the front of everything here
	var body := StaticBody3D.new()
	add_child(body)
	# the counter and its top
	_box(_o(19.5), Vector3(3.4, 1.05, 0.7), face, Color("6b4a2e"), body)
	_box(_o(19.5) + Vector3.UP * 1.09, Vector3(3.6, 0.08, 0.85), face, Color("8a6440"), null)
	# the sign over the desk, on two posts
	for s2 in [-1.0, 1.0]:
		_box(_o(20.9) + side * s2 * 2.45 + Vector3.UP * 1.6, Vector3(0.18, 3.2, 0.18), face, Color("5a3d24"), body)
	_box(_o(20.9) + Vector3.UP * 3.2, Vector3(5.2, 0.8, 0.12), face, Color("2b3a66"), null)
	_label3d("ADVENTURER'S GUILD", _o(20.82) + Vector3.UP * 3.22, face, 72, Color(1.0, 0.84, 0.48), false)
	# the quest board: the talk key opens its window (boardview.gd)
	var qb := _o(19.9) - side * 3.4
	_notice_board(qb, face, body)
	# the appraisal crystal on its pedestal, in front of the desk to one side
	var cp := _o(18.5) + side * 2.6
	_cyl(cp + Vector3.UP * 0.5, 0.32, 0.4, 1.0, Color("b9b2a6"), body)
	_cyl(cp + Vector3.UP * 1.04, 0.42, 0.36, 0.08, Color("d8cfbf"), null)
	crystal = Node3D.new()
	crystal.position = cp + Vector3.UP * 1.55
	add_child(crystal)
	crystal_mat = StandardMaterial3D.new()
	crystal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crystal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for half in [1.0, -1.0]:                                  # two six-sided cones: a gem
		var m := CylinderMesh.new()
		m.top_radius = 0.0 if half > 0.0 else 0.24
		m.bottom_radius = 0.24 if half > 0.0 else 0.0
		m.height = 0.42 if half > 0.0 else 0.28
		m.radial_segments = 6
		m.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = crystal_mat
		mi.position.y = 0.21 if half > 0.0 else -0.14
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crystal.add_child(mi)
	crack = Node3D.new()                                       # bright lines across the gem, shown after an S
	crystal.add_child(crack)
	var crack_mat := StandardMaterial3D.new()
	crack_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	crack_mat.albedo_color = Color(1, 1, 0.9)
	for i in 5:
		var cm := BoxMesh.new()
		cm.size = Vector3(0.012, 0.22 + 0.06 * (i % 3), 0.012)
		var ci := MeshInstance3D.new()
		ci.mesh = cm
		ci.material_override = crack_mat
		ci.rotation = Vector3(0.5 * (i - 2), i * 1.3, 0.4 * (i % 2) - 0.2)
		ci.position = Vector3(cos(i * 1.3), 0.3 * (i % 3) - 0.2, sin(i * 1.3)) * 0.16
		crack.add_child(ci)
	crack.visible = false
	crystal_light = OmniLight3D.new()
	crystal_light.omni_range = 3.0
	crystal_light.shadow_enabled = false
	crystal_light.visible = false
	crystal.add_child(crystal_light)
	sparks = CPUParticles3D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = 70
	sparks.lifetime = 1.4
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 4.5
	sparks.gravity = Vector3(0, -3.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	var spm := StandardMaterial3D.new()
	spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spm.vertex_color_use_as_albedo = true
	sm.material = spm
	sparks.mesh = sm
	crystal.add_child(sparks)
	# people: the receptionist behind the counter, two adventurers hanging around
	desk_spot = _o(18.4)
	board_spot = qb - out * 1.0
	qb_pos = qb
	receptionist = _person("folk_baker", _o(20.2), _o(15.0), body)
	for d in [["folk_hunter", _o(17.4) + side * 4.6], ["folk_ranger", _o(18.6) - side * 1.9 + out * -1.6]]:   # only two: each VRoid character costs ~60 draw calls
		onlookers.append(_person(d[0], d[1], cp, body))
	onlookers[0].loop_clip = "Idle_FoldArms"                   # the veteran watches with arms folded (UAL2)
	_build_marker()
	_build_ui()
	veteran = Veteran.new()
	add_child(veteran)
	veteran.setup(self, theme_.default_font if theme_ and theme_.default_font else font_head, font_head)
	veteran.shape = shapes[onlookers[0]]
	veteran.door = Vector3(0, 0, -5.8)

# the quest board: a framed cork board on two legs with a carved "QUESTS" header and pinned papers, all one mesh with vertex colours
# (a draw call and the header's text). `face`'s +Z is its front, towards the door.
func _notice_board(at: Vector3, face: Basis, body: StaticBody3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color("5a3d24")
	var trim := Color("8a6440")
	var cork := Color("a9784a")
	for s in [-1.0, 1.0]:                                             # legs and their feet
		_vbox(st, Vector3(s * 0.98, 1.2, -0.02), Vector3(0.14, 2.4, 0.12), wood)
		_vbox(st, Vector3(s * 0.98, 0.04, 0.0), Vector3(0.24, 0.08, 0.5), wood)
	_vbox(st, Vector3(0, 1.55, 0.0), Vector3(1.86, 1.2, 0.05), cork)
	for y in [0.93, 2.17]:                                            # the frame
		_vbox(st, Vector3(0, y, 0.015), Vector3(2.02, 0.1, 0.09), trim)
	for s in [-1.0, 1.0]:
		_vbox(st, Vector3(s * 0.94, 1.55, 0.015), Vector3(0.1, 1.3, 0.09), trim)
	_vbox(st, Vector3(0, 2.43, 0.02), Vector3(1.24, 0.34, 0.09), wood)      # the carved header
	for y in [2.62, 2.24]:
		_vbox(st, Vector3(0, y, 0.025), Vector3(1.34, 0.04, 0.11), trim)
	for s in [-1.0, 1.0]:
		_vbox(st, Vector3(s * 0.66, 2.43, 0.03), Vector3(0.05, 0.34, 0.11), Color("e0b050"))
	# the notices: [x, y, width, height, tilt (degrees), paper, pin]
	var papers := [[-0.64, 1.87, 0.3, 0.38, -6, "efe4c8", "c0392b"], [-0.28, 1.91, 0.26, 0.3, 4, "d9c9a3", "2e6fb0"],
		[0.1, 1.82, 0.34, 0.42, -2, "f4efe0", "e0b050"], [0.54, 1.88, 0.3, 0.34, 7, "e6d2b0", "c0392b"],
		[-0.62, 1.37, 0.24, 0.32, 3, "cfe0d0", "e0b050"], [-0.3, 1.3, 0.32, 0.4, -5, "f0dcc0", "c0392b"],
		[0.11, 1.23, 0.26, 0.28, 6, "d6dce8", "2e6fb0"], [0.44, 1.32, 0.3, 0.44, -4, "efe4c8", "c0392b"],
		[0.74, 1.46, 0.14, 0.24, 10, "e8c9b0", "2e6fb0"], [0.75, 1.17, 0.2, 0.22, -8, "f4efe0", "e0b050"]]
	for p in papers:
		var b := Basis(Vector3(0, 0, 1), deg_to_rad(float(p[4])))
		var c := Vector3(p[0], p[1], 0.036)
		_vbox(st, c, Vector3(p[2], p[3], 0.006), Color(p[5]), b)
		for k in 3:                                                   # a few lines of writing
			var w: float = float(p[2]) * (0.72 if k < 2 else 0.45)
			_vbox(st, c + b * Vector3(-(float(p[2]) * 0.72 - w) * 0.5, float(p[3]) * (0.1 - 0.19 * k), 0.005), Vector3(w, 0.018, 0.002), Color(0.3, 0.24, 0.18), b)
		_vbox(st, c + b * Vector3(0, float(p[3]) * 0.38, 0.012), Vector3(0.05, 0.05, 0.02), Color(p[6]), b)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	var mi := MeshInstance3D.new()
	mi.name = "quest_board"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.transform = Transform3D(face, at)
	add_child(mi)
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.05, 2.5, 0.14)
	var cs := CollisionShape3D.new()
	cs.shape = bs
	cs.transform = Transform3D(face, at + Vector3.UP * 1.25)
	body.add_child(cs)
	var front: Vector3 = face.z
	_label3d("QUESTS", at + Vector3.UP * 2.43 + front * 0.075, face, 52, Color(1.0, 0.86, 0.5), true)

# a box's faces added to `st`, coloured, at `c` in the mesh's own space
func _vbox(st: SurfaceTool, c: Vector3, size: Vector3, col: Color, b := Basis()) -> void:
	var m := BoxMesh.new()
	m.size = size
	var arr: Array = m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
		st.set_color(col)
		st.set_normal(b * n[i])
		st.add_vertex(c + b * v[i])

# a point `d` along the old outdoor layout (metres from the fountain, the wall behind the counter at 21.5), now measured from the anchor
func _o(d: float) -> Vector3:
	return anchor + out * (d - 21.5)

func _person(model: String, at: Vector3, look: Vector3, body: StaticBody3D) -> Standee:
	var s := Standee.new()
	add_child(s)
	s.setup(model, at, look)
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position = at + Vector3.UP * 0.88
	body.add_child(cs)
	shapes[s] = cs
	return s

# two unshaded cones, no light: it hangs and bobs over the receptionist
func _build_marker() -> void:
	marker = MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.22
	m.bottom_radius = 0.0
	m.height = 0.4
	m.radial_segments = 4
	m.rings = 1
	marker.mesh = m
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.2)
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position = _o(20.2) + Vector3.UP * 2.55
	marker.visible = false
	add_child(marker)

# Garrick's scene holds the player (pause and window keys wait)
func scene_on() -> bool:
	return veteran != null and veteran.scene_on()

func talking() -> bool:
	return veteran != null and veteran.talking()

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m

func _box(at: Vector3, size: Vector3, b: Basis, c: Color, body: StaticBody3D) -> void:
	var m := BoxMesh.new()
	m.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(c)
	mi.transform = Transform3D(b, at + Vector3.UP * (size.y * 0.5 if absf(at.y - anchor.y) < 0.001 else 0.0))   # on the floor: sits on it
	add_child(mi)
	if body:
		var bs := BoxShape3D.new()
		bs.size = size
		var cs := CollisionShape3D.new()
		cs.shape = bs
		cs.transform = mi.transform
		body.add_child(cs)

func _cyl(at: Vector3, top: float, bottom: float, h: float, c: Color, body: StaticBody3D) -> void:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(c)
	mi.position = at
	add_child(mi)
	if body:
		var cy := CylinderShape3D.new()
		cy.radius = maxf(top, bottom)
		cy.height = h
		var cs := CollisionShape3D.new()
		cs.shape = cy
		cs.position = at
		body.add_child(cs)

func _label3d(text: String, at: Vector3, b: Basis, size: int, c: Color, outline: bool) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.modulate = c
	l.outline_size = 10 if outline else 0
	l.transform = Transform3D(b, at)
	l.double_sided = false
	add_child(l)

# ---------- world: the crystal, the prompt, the onlookers ----------

func registered() -> bool:
	return player.guild.has("rank")

func _process(dt: float) -> void:
	if player == null:
		return
	t += dt
	if Quests.tutorial_step(player.quests) == "guild_enter" and is_visible_in_tree():      # the quest came while already inside
		Quests.flag(player, "guild_enter")
	marker.visible = Quests.tutorial_step(player.quests) == "register"
	if marker.visible:
		marker.position.y = anchor.y + 2.55 + sin(t * 3.0) * 0.1
		marker.rotation.y = t * 1.5
	veteran.step(dt)
	# the crystal turns and breathes; while reading it brightens and cycles colours, then settles on the best grade's colour
	crystal.rotation.y += dt * (0.6 + 4.0 * clampf(reading, 0.0, 3.0) / 3.0 * (1.0 if reading >= 0.0 else 0.0))
	crystal.position.y = anchor.y + 1.55 + sin(t * 1.6) * 0.03
	var target := 0.25 + 0.06 * sin(t * 2.0)
	if reading >= 0.0:
		reading += dt
		if reading < 3.0:
			var hue := fmod(t * 0.5, 1.0)
			glow_col = glow_col.lerp(Color.from_hsv(hue, 0.55, 1.0), dt * 3.0)
			target = 0.3 + reading / 3.0 * 0.6
		elif not flared:
			_flare()
		else:
			target = 0.9 if reading < 4.5 else 0.6
			if reading > 4.6 and not open:
				reading = -1.0
				_results()
	elif registered():
		target = 0.45 + 0.08 * sin(t * 2.0)
	glow = lerpf(glow, target, 1.0 - exp(-dt * 5.0))
	crystal_mat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.55 + glow * 0.4)
	crystal_light.light_color = glow_col
	crystal_light.light_energy = minf(glow, 1.0) * 1.1
	crystal_light.visible = reading >= 0.0           # lit only while reading: in the Compatibility renderer every object a light touches is drawn again
	# the prompt, and E to talk
	var near := _near()
	var at_board := _at_board() and not near_desk_closer()
	if scene_on():
		return
	if hud:
		if near and not at_board and not open and reading < 0.0:
			hud.offer("%s  %s" % [_key("interact"), "Guild card" if registered() else "Talk to the receptionist"])
		elif at_board and not open and reading < 0.0:
			hud.offer("%s  Quest board" % _key("interact"))
	if (near or at_board) and not open and reading < 0.0 and Input.is_action_just_pressed("interact") and player.dead_t < 0.0 and not (hud and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		if at_board:
			hud.open_board()
		else:
			talk()
	# a greeting from the onlookers when a newcomer walks up
	var pd := Vector2(player.global_position.x - desk_spot.x, player.global_position.z - desk_spot.z).length()
	var awake := pd < 30.0 or reading >= 0.0 or open                # far away: freeze their animation (it costs CPU every frame)
	for s in [receptionist] + onlookers:
		var ch: Node = s.get_child(0)
		var pm := Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED
		if ch.process_mode != pm:
			ch.process_mode = pm
	if not greeted and pd < 8.0 and not registered():
		greeted = true
		onlookers[1].speak("A fresh face. Here to register?")

# at the quest board (and not nearer the desk)
func _at_board() -> bool:
	var p: Vector3 = player.global_position
	var d := Vector2(p.x - board_spot.x, p.z - board_spot.z).length()
	for s in beside:
		if Vector2(p.x - s.global_position.x, p.z - s.global_position.z).length() < d:
			return false
	return d < 1.9 and absf(p.y - board_spot.y) < 3.0

func near_desk_closer() -> bool:
	var p: Vector3 = player.global_position
	return Vector2(p.x - desk_spot.x, p.z - desk_spot.z).length() < Vector2(p.x - board_spot.x, p.z - board_spot.z).length()

func _near() -> bool:
	var p: Vector3 = player.global_position
	return Vector2(p.x - desk_spot.x, p.z - desk_spot.z).length() < 2.4 or Vector2(p.x - crystal.global_position.x, p.z - crystal.global_position.z).length() < 1.9

func _key(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string((e as InputEventKey).physical_keycode)
	return "?"

func _flare() -> void:
	flared = true
	var best := _best()
	glow_col = GRADE_COL[best]
	var big := best == "S" or best == "A"
	sparks.color = glow_col
	sparks.amount = 120 if best == "S" else 70
	if big:
		sparks.restart()
		sparks.emitting = true
		_snd("flare", -2.0 if best == "S" else -6.0)
	else:
		_snd("ui_confirm", -6.0, 0.8)
	crack.visible = best == "S"
	glow = 1.4 if best == "S" else (1.1 if big else 0.8)
	var lines: Array = LINES.get(best, LINES.low) if best in ["S", "A", "B"] else (LINES.B if best == "C" else LINES.low)
	for i in onlookers.size():
		var o: Standee = onlookers[i]
		get_tree().create_timer(0.3 + i * 0.6).timeout.connect(func(): o.speak(lines[i % lines.size()]))

func _best() -> String:
	var b := "F"
	for id in apt:
		if Classes.GRADES.find(apt[id]) < Classes.GRADES.find(b):
			b = apt[id]
	return b

func _snd(n: String, db := 0.0, pitch := 1.0) -> void:
	if sfx:
		sfx.play(n, db, pitch)

# ---------- the window ----------

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 12
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if theme_:
		root.theme = theme_
	ui.add_child(root)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.06, 0.15, 0.92)
	sb.border_color = Color(0.5, 0.78, 1.0, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(22)
	sb.shadow_color = Color(0.5, 0.8, 1.0, 0.3)
	sb.shadow_size = 12
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	box.minimum_size_changed.connect(func() -> void:      # wrapped text finds its height late: fit the window again
		if open:
			_place.call_deferred())
	panel.visible = false

func is_open() -> bool:                 # the window, or the crystal reading (the mouse stays free throughout)
	return open or reading >= 0.0

func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	scroll.scroll_vertical = 0
	name_edit = null
	asking = ""

func _title(text: String, c := Color(1.0, 0.84, 0.48)) -> void:
	var l := Label.new()
	l.text = text
	if font_head:
		l.add_theme_font_override("font", font_head)
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", c)
	box.add_child(l)

func _text(text: String, size := 19, parent: Node = null) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	l.add_theme_font_size_override("font_size", size)
	(parent if parent else box).add_child(l)
	return l

func _buttons(list: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(row)
	for b in list:
		var btn := Button.new()
		btn.text = b[0]
		btn.name = "btn_" + str(b[0]).to_lower().replace(" ", "_")
		btn.pressed.connect(b[1])
		btn.pressed.connect(func(): _snd("ui_back" if b.size() > 2 else "ui_confirm", -6.0))
		row.add_child(btn)
		# a little spare width: at 1080 the text shapes a pixel wider than measured, and a Button drops the last letter
		var pad := btn.get_theme_stylebox("normal").get_minimum_size().x
		var wide := btn.get_theme_font("font").get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, btn.get_theme_font_size("font_size")).x
		btn.custom_minimum_size.x = ceilf(wide + pad) + 8.0

func _show() -> void:
	open = true
	panel.visible = true
	player.ui_lock = true
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	_place.call_deferred()
	get_tree().process_frame.connect(_place, CONNECT_ONE_SHOT)     # again once the wrapped text has its width

# centred, but clear of the player's frame and the minimap (the content scrolls when it is taller than that room)
func _place() -> void:
	var vs := panel.get_viewport_rect().size
	var chrome := panel.get_theme_stylebox("panel").get_minimum_size().y
	var a: Rect2 = hud.free_area() if hud else Rect2(Vector2(8, 8), vs - Vector2(16, 16))
	if hud and box.get_combined_minimum_size().y + chrome > a.size.y:     # a long page: the room under it too
		a = hud.free_area(panel.get_combined_minimum_size().x)
	scroll.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, a.size.y - chrome)
	panel.reset_size()
	var cs := panel.get_combined_minimum_size()
	panel.position = hud.place_in(a, cs, vs) if hud else (vs - cs) * 0.5

# the desk or appraisal panel on screen (empty when not up): speech bubbles keep off it
func panel_rect() -> Rect2:
	return panel.get_global_rect() if open and panel.visible else Rect2()

func close() -> void:
	asking = ""
	open = false
	panel.visible = false
	player.ui_lock = false
	if hud and hud.playing and not Engine.has_meta("no_capture"):
		Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

func _input(e: InputEvent) -> void:
	if open and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if asking != "":
			_apply_window()
		else:
			close()

func talk() -> void:
	var to: Vector3 = receptionist.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)                     # face her
	receptionist.act("talk")
	player.play.talks += 1
	player.quest_talk("receptionist")
	if registered():
		var turned := _turn_in()
		var nxt: Array = Classes.next_classes(player.stats.cls)                  # after the turn-in: a trial may just have opened the upgrade
		var lvl_ok: bool = nxt.size() > 0 and player.stats.class_level() >= Classes.promote_level(player.stats.cls)
		var miss := _unmet()
		var ready: bool = nxt.size() > 0 and miss == ""
		var hint: String = miss if lvl_ok and not ready else ""                 # level met, something else missing: she says what
		var hint_apply := ""
		if player.stats.cls == "wanderer" and Skills.apply_refusal(player.stats.level, player.skills) == "":
			hint_apply = " You're ready to apply for a class, if you wish."
		if turned != "":
			_card(turned + (" Also, your class level is high enough for an upgrade." if ready else (" Your class level is high enough, but " + _lower(hint) if hint != "" else "")) + hint_apply)
			return
		_card(("Welcome back, %s! Your class level is high enough for an upgrade. Shall we look at it?" if ready
			else "Welcome back, %s! Here's your card. Take a job from the quest board and hand it in here when it is done." + ((" Your class level is high enough, but " + _lower(hint)) if hint != "" else "")) % player.guild.name + hint_apply)
		return
	_clear()
	_title("Receptionist")
	_text("Welcome to the Adventurer's Guild, Aldwick branch! I'm Elise. You're new here, aren't you? Registration is free for newcomers: you get a guild card, and the appraisal crystal will read your gift for each skill. A class can be applied for once you reach level %d.\n\nShall we make you an adventurer?" % int(Classes.APPLY_REQ.level))
	_buttons([["Maybe later", close, true], ["Register", _ask_name]])
	_show()

# the first unmet promotion requirement as a sentence ("" = open, or no next step)
func _unmet() -> String:
	return Classes.unmet_requirement(player.stats.cls, player.stats.class_level(), str(player.guild.get("rank", "")), player.quests)

# "An upgrade needs rank D." -> "an upgrade needs rank D."
func _lower(t: String) -> String:
	return t.substr(0, 1).to_lower() + t.substr(1)

# pays every finished quest (quests.gd complete) with a sound; returns her line ("" when none was finished)
func _turn_in() -> String:
	var paid: Array = []
	var done_ids: Array = []
	var why := ""
	for id in (player.quests.active as Dictionary).keys():
		if Quests.ready(player.quests, str(id)) and not Quests.is_side(str(id)):      # a side quest is handed in to its giver
			var r: Dictionary = Quests.complete(player, str(id))
			if bool(r.ok):
				paid.append(Quests.title(str(id)))
				done_ids.append(id)
			else:
				why = str(r.msg)
	if paid.is_empty():
		return ("I'd pay you, but: " + why) if why != "" else ""
	_snd("cash", -3.0)
	var reveal := ""
	for id in done_ids:                                  # a job may reveal something (M4.3a: the goblin den): the receptionist says so and the feed names the place
		var rv: Dictionary = Quests.def(str(id)).get("reveal", {})
		if not rv.is_empty():
			reveal += " " + str(rv.line)
			player.system("New place: %s" % str(rv.place))
		var up := str(Quests.def(str(id)).get("reward", {}).get("rank_up", ""))       # an exam passed: the rank is already raised (quests.gd complete)
		if up != "":
			reveal += " Congratulations: you are now rank %s, %s! The guild is proud of you." % [up, RANKS.get(up, "")]
			if up == "D":
				var line: Array = Classes.lineage(player.stats.cls)                  # a class with a mentor hears about them
				var mentor := str(ClassQ.MENTORS.get(str(line[0]) if not line.is_empty() else "", ""))
				reveal += (" A rank D adventurer may now ask for the class trial: %s sets yours. Pass it, and a higher class is yours." % mentor) if mentor != "" \
					else " A rank D adventurer may now ask for the class trial on the board. Pass it, and a higher class is yours."
	return "Well done, %s! %s: job done. Your reward is paid, and the guild notes the points on your card.%s%s" % [
		player.guild.name, " and ".join(paid), reveal, (" But: " + why) if why != "" else ""]

func _ask_name() -> void:
	_clear()
	_title("Receptionist")
	_text("First, the name for your guild card.")
	name_edit = LineEdit.new()
	name_edit.max_length = 16
	name_edit.text = player.player_name if player.player_name != "" else "Traveller"
	name_edit.custom_minimum_size = Vector2(320, 0)
	name_edit.select_all_on_focus = true
	name_edit.text_submitted.connect(func(_s): _ask_crystal())
	box.add_child(name_edit)
	_buttons([["Back", talk, true], ["Continue", _ask_crystal]])
	_place.call_deferred()
	name_edit.grab_focus.call_deferred()

func _ask_crystal() -> void:
	var n := name_edit.text.strip_edges() if name_edit else ""
	player.player_name = n if n != "" else "Traveller"
	_clear()
	_title("Receptionist")
	_text("%s... got it. Now place your hand on the appraisal crystal. It shows how quickly each of your skills will grow, and wakes the brightest of the skills that open a class." % player.player_name)
	_buttons([["Back", _ask_name, true], ["Touch the crystal", _touch]])
	_place.call_deferred()

func _touch() -> void:
	panel.visible = false
	open = false
	apt = player.roll_skill_grades()
	var to: Vector3 = crystal.global_position - player.global_position
	player.yaw = atan2(-to.x, -to.z)
	reading = 0.0
	flared = false
	crack.visible = false
	_snd("crystal", -3.0)

func _results() -> void:
	_clear()
	_title("Appraisal")
	_text("The crystal shows how quickly each skill will grow: the higher the grade, the faster. It wakes the brightest class skill.", 17)
	var wake: String = Skills.awaken_pick(apt, int(player.guild.get("apt_seed", 0)))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for id in Skills.ORDER:
		var woke: bool = id == wake
		var l := Label.new()
		l.name = "grade_" + id
		l.text = "%s   %s%s" % [apt[id], Skills.SKILLS[id].name, "   (awakened)" if woke else ""]
		l.custom_minimum_size = Vector2(270, 0)
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", GRADE_COL[apt[id]])
		if woke:
			l.add_theme_color_override("font_outline_color", Color(1.0, 0.84, 0.48, 0.55))
			l.add_theme_constant_override("outline_size", 6)
		grid.add_child(l)
	var w := _text("Skill awakened: %s (grade %s)" % [Skills.SKILLS[wake].name, apt[wake]], 20)
	w.name = "awakened"
	w.add_theme_color_override("font_color", Color(1.0, 0.84, 0.48))
	_buttons([["Receive guild card", _register]])
	_show()

# the card: no class yet, the crystal wakes a class skill to the level a class asks, with its first art
func _register() -> void:
	var id: String = Skills.awaken_pick(apt, int(player.guild.apt_seed))
	var learned: String = Skills.awaken(player.skills, player.skill_nodes, id)
	player.skill_rev += 1
	player.guild["name"] = player.player_name
	player.guild["rank"] = "F"
	player.guild["points"] = 0
	player.guild["grade"] = apt[id]
	player.guild["awakened"] = id
	player.guild["registered"] = Time.get_date_string_from_system()
	player.guild["branch"] = "Aldwick"
	player.system("Skill awakened: %s (level %d)" % [Skills.SKILLS[id].name, Skills.level(player.skills, id)])
	if learned != "":
		player.system("Learned: %s" % Skills.NODES[learned].name)
	player.system("Guild card obtained: Rank F")
	Relations.meet(player, "elise", "registered", 1)
	Quests.flag(player, "register")
	_snd("levelup", -4.0)
	receptionist.act("talk")
	_card("Congratulations, %s, you're an adventurer now! Rank F to start: take quests, earn points and you'll climb. Your %s already stands at level %d. Come back once you are level %d and apply for a class." % [player.player_name, Skills.SKILLS[id].name, Skills.level(player.skills, id), int(Classes.APPLY_REQ.level)])

# ---------- applying for a first class (a registered Adventurer) ----------

func _apply_window() -> void:
	var lv: int = player.stats.level
	var miss: String = Skills.apply_refusal(lv, player.skills)
	_clear()
	_title("Apply for a class")
	var say := _text("Which path will you take? Every class you qualify for is open to you." if miss == "" else miss, 18)
	say.name = "apply_say"
	if miss != "":
		say.add_theme_color_override("font_color", Color(1.0, 0.7, 0.6))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	for id in Classes.base_ids():
		var c: Dictionary = Classes.BASE[id]
		var card := PanelContainer.new()
		card.name = "cls_" + id
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.14, 0.3, 0.9)
		sb.border_color = Color(1.0, 0.84, 0.48, 0.5)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", sb)
		grid.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		card.add_child(v)
		var head := _small(c.name, 19, Color(1.0, 0.84, 0.48), v)
		if font_head:
			head.add_theme_font_override("font", font_head)
		_small(c.role, 15, Color(0.7, 0.86, 1.0), v)
		_small("Arts: " + ", ".join(c.arts), 15, Color(0.95, 0.96, 1.0), v)
		for r in Skills.apply_rows(id, lv, player.skills):
			var rl := _small("%s  %s" % ["[x]" if r.ok else "[ ]", r.text], 14, Color(0.55, 0.9, 0.55) if r.ok else Color(1.0, 0.55, 0.45), v)
			rl.name = "req_%s_%s" % [r.key, id]
		var b := Button.new()
		b.name = "apply_" + id
		b.text = "Apply"
		b.add_theme_font_size_override("font_size", 16)
		b.disabled = not Skills.can_apply(id, lv, player.skills)
		b.pressed.connect(_ask_apply.bind(id))
		b.pressed.connect(func(): _snd("ui_confirm", -6.0))
		v.add_child(b)
	_buttons([["Back", func(): _card("Here's your card."), true]])
	_show()

func _small(text: String, size: int, col: Color, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(280, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l

func _a(word: String) -> String:
	return ("an " if "AEIOU".contains(word.substr(0, 1)) else "a ") + word

func _ask_apply(id: String) -> void:
	var name_: String = Classes.BASE[id].name
	_clear()
	asking = id
	_title("Receptionist")
	_text("Become %s?" % _a(name_))
	_buttons([["Back", _apply_window, true], ["Yes, become %s" % _a(name_), _apply.bind(id)]])
	_show()

# the class is given: grade of its key skill (S/A: +2 main stat), its weapon in hand, its arts announced, a fresh start
func _apply(id: String) -> void:
	if not Skills.can_apply(id, player.stats.level, player.skills):
		return
	var c: Dictionary = Classes.BASE[id]
	var g: String = player.skill_grades().get(Skills.key_skill(id), "")
	player.stats.set_class(id, g)
	player.equip_class()
	var learned := 0
	for ab in player.arts_bar():                           # the system voice announces the class arts
		if ab[0] != "" and not ab[1].get("todo", false) and not ab[1].get("tree", false):
			player.system("Art learned: %s" % ab[1].name)
			learned += 1
	if learned == 0:
		player.system("%s arts: they will awaken soon" % c.name)
	player.stats.full()                                   # HP, MP and stamina filled to the new maximums
	player.guild["grade"] = g
	player.system("Class acquired: %s" % c.name)
	if g == "S" or g == "A":
		player.system("Aptitude bonus: +2 %s" % c.main[0])
	_snd("levelup", -4.0)
	receptionist.act("talk")
	_card("Congratulations, %s! From today you're %s. Train well." % [player.player_name, _a(c.name)])

# "\nTitles:  Tavern Brawler" when the player has earned any (bully.gd), else nothing
func _titles_line(gd: Dictionary) -> String:
	var t = gd.get("titles", [])
	return "\nTitles:  " + ", ".join(PackedStringArray(t)) if t is Array and not (t as Array).is_empty() else ""

# "\nPerks:  Notched Stance" (class quests), else nothing
func _perks_line() -> String:
	var names: Array = player.perks.map(func(id): return ClassQ.PERKS[id].name)
	return "\nPerks:  " + ", ".join(PackedStringArray(names)) if not names.is_empty() else ""

func _card(say: String) -> void:
	_clear()
	_title("Receptionist")
	_text(say)
	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.09, 0.05, 0.95)
	sb.border_color = Color(1.0, 0.84, 0.48)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", sb)
	box.add_child(card)
	var v := VBoxContainer.new()
	card.add_child(v)
	var gd: Dictionary = player.guild
	var st = player.stats
	var ci: Dictionary = st.info()
	var head := Label.new()
	head.text = "GUILD CARD  ·  Adventurer's Guild of %s" % gd.get("branch", "Aldwick")
	if font_head:
		head.add_theme_font_override("font", font_head)
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color(1.0, 0.84, 0.48))
	v.add_child(head)
	var line := []
	for c in Classes.lineage(st.cls):
		line.append(Classes.info(c).name)
	var cls_text := "%s (class Lv %d, aptitude %s)" % [ci.get("name", ""), st.class_level(), gd.get("grade", "-")]
	if st.cls == "wanderer":                               # no class yet: what the crystal woke instead of a class aptitude
		var w := str(gd.get("awakened", ""))
		cls_text = str(ci.get("name", ""))
		if Skills.SKILLS.has(w):
			cls_text += "\nAwakened:  %s (grade %s)" % [Skills.SKILLS[w].name, gd.get("grade", "-")]
	var line_text := "" if line.is_empty() else "\nLine:  " + " > ".join(line)     # an Adventurer has no class line
	var body := _text("Name:  %s\nClass:  %s%s\nRank:  %s  %s\nLevel:  %d\nGuild points:  %d\nMonsters defeated:  %d\nRegistered:  %s" % [
		gd.get("name", ""), cls_text, line_text, gd.rank, RANKS.get(gd.rank, ""), st.level,
		int(gd.get("points", 0)), int(player.play.kills), gd.get("registered", "")] + _titles_line(gd) + _perks_line(), 18, v)
	body.custom_minimum_size = Vector2(440, 0)
	var more: Array = []
	if st.cls == "wanderer":
		more.append(["Apply for a class", _apply_window])
	elif Classes.next_classes(st.cls).size() > 0:
		more.append(["Class upgrade", _upgrades])
	_buttons([["Close", close]] + more)
	_show()

# ---------- class upgrades (promotion): Swordsman -> Knight or Guardian at class level 15, then the master class at 30 ----------

func _upgrades() -> void:
	var st = player.stats
	var need: int = Classes.promote_level(st.cls)
	var rows: Array = Classes.promotion_rows(st.cls, st.class_level(), str(player.guild.get("rank", "")), player.quests)
	var ready: bool = _unmet() == ""
	_clear()
	_title("Class upgrade")
	if ready:
		_text("You've mastered the basics of the %s. Choose your path; you keep everything you've learned so far." % st.info().name, 17)
	elif st.class_level() >= need:
		_text("Your class level is high enough, but the guild wants more before it lets you walk a higher path. Here's what's waiting for you.", 17)
	else:
		_text("A %s can be upgraded at class level %d (you are %d). Here's what's waiting for you." % [st.info().name, need, st.class_level()], 17)
	for r in rows:                                        # one line per requirement: a tick or a cross (named for tests)
		var rl := _text("%s  %s" % ["[x]" if bool(r.ok) else "[ ]", r.text], 16, box)
		rl.name = "req_" + str(r.key)
		rl.add_theme_color_override("font_color", Color(0.55, 0.9, 0.55) if bool(r.ok) else Color(1.0, 0.55, 0.45))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var opts: Array = []
	for id in Classes.next_classes(st.cls):
		var c: Dictionary = Classes.info(id)
		var growth := []
		for k in c.growth:
			growth.append("+%d %s" % [c.growth[k], k])
		var w := []
		for k in c.weapons:
			w.append(str(k).replace("_", " "))
		var nx := []
		for b in Classes.next_classes(id):
			nx.append(Classes.info(b).name)
		var d := RichTextLabel.new()
		d.bbcode_enabled = true
		d.fit_content = true
		d.custom_minimum_size = Vector2(330, 0)
		d.add_theme_font_size_override("normal_font_size", 16)
		d.add_theme_font_size_override("bold_font_size", 19)
		var cg := Classes.guard(id)
		var guard_text := "  Guard: %d%% less damage taken." % int(round((1.0 - cg) * 100.0)) if cg < 1.0 else ""
		d.text = "[b][color=#ffd47a]%s[/color][/b]\n%s\nPer level: %s\nHP x%.2f   MP x%.2f   Stamina x%.2f\nWeapons: %s\nArmour: up to %s\n[color=#ffd47a]%s:[/color] %s\nNew arts: %s%s" % [
			c.name, c.role, ", ".join(growth), c.hp, c.mp, c.sp, ", ".join(w), c.armour, c.passive.name, str(c.passive.text) + guard_text,
			", ".join(c.arts), ("\nLater: %s (class Lv %d)" % [" or ".join(nx), Classes.MASTER_REQ.level]) if nx.size() > 0 else ""]
		d.name = "up_" + id
		row.add_child(d)
		if ready:
			opts.append(["Become " + str(c.name), func(): _promote(id)])
	_buttons([["Back", func(): _card("Here's your card."), true]] + opts)
	_show()

func _promote(id: String) -> void:
	var st = player.stats
	var before: String = st.info().name
	st.set_class(id)
	player.equip_class()
	st.full()
	var c: Dictionary = Classes.info(id)
	player.system("Class upgraded: %s > %s" % [before, c.name])
	var bar: Array = player.arts_bar().filter(func(e): return not e[1].get("tree", false))     # tree arts are not the class's
	var learned := 0
	for ab in bar.slice(bar.size() - 3):
		if ab[0] != "" and not ab[1].get("todo", false):
			player.system("Art learned: %s" % ab[1].name)
			learned += 1
	if learned == 0:
		player.system("%s arts: they will awaken soon" % c.name)
	player.system("Passive: %s" % c.passive.name)
	_snd("levelup", -4.0)
	receptionist.act("talk")
	_card("Congratulations, %s! From today you're a %s. Your new gear is ready." % [player.player_name, c.name])
