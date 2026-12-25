extends CanvasLayer
# The opening (M4.6a): the bedroom and the truck, then the goddess in a white void, then the landing in Aldwick. main.gd runs it for a
# new game only. The tree is paused under it (so the player is frozen and no window key or pause menu works), the main world's 3D is
# off, and the two sets live in a SubViewport with a world of their own. Words and numbers are in cheats.gd.
# Keys: Space / Enter / E / click completes a typing line, then advances; Esc asks to skip; arrows or 1-6 choose.

const Cheats := preload("res://scripts/cheats.gd")
const Standee := preload("res://scripts/standee.gd")
const Toon := preload("res://scripts/toon.gd")
const Settings := preload("res://scripts/settings.gd")
const Pointer := preload("res://scripts/pointer.gd")

const TYPE_SPEED := 45.0            # characters a second
const BLIPS := [0.9, 1.5, 2.1]      # the game on the monitor
const HORN_AT := 3.2                # the first, faint horn
const LINE_AT := 4.8                # "...huh?"
const LINE_HOLD := 1.3              # how long it waits after the line before the second horn
const BURST_AFTER := 0.9            # the second horn, then the wall
const BURST_TIME := 0.55
const WHITE_HOLD := 0.8
const TRUCK_FROM := -3.25           # the cab's front, before (behind the left wall) and after
const TRUCK_TO := 0.55

var main: Node
var rng := RandomNumberGenerator.new()

# what the tests read
var stage := "earth"                # earth | void
var beat := "earth"                 # earth | line | burst | white | talk | menu | excuse | card | question
var tried: Array = []               # indices of the grand skills asked for
var nudges := {}                    # class id -> -1..1, from the answers
var cheat := ""                     # the rolled skill
var q_index := 0
var skipping := false
var done := false                   # the landing has begun

var t := 0.0                        # the earth clock (stopped while the skip question is up)
var bt := 0.0                       # seconds in the burst / white / fade
var blip_i := 0
var horn_done := false
var wait_t := -1.0                  # >= 0: counting to the second horn or the wall
var typed := 0.0
var line_len := 0
var next := Callable()              # what the line in the box leads to
var land_in := -1

var sv: SubViewport
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D
var earth: Node3D
var void_set: Node3D
var player_body: Node3D
var truck: Node3D
var goddess: Node3D
var halo: MeshInstance3D
var motes: MultiMeshInstance3D
var mote_base: Array = []
var chunks: Array = []              # {node, vel, spin}
var shake := 0.0
var face_to := INF
var side_shift := 0.0              # the camera slides so the goddess stands left of the menu

var ui: Control
var dialog: PanelContainer
var name_lbl: Label
var text_lbl: Label
var more_lbl: Label
var menu_box: PanelContainer
var menu_btns: Array = []           # the grand skills' buttons, then "Just give me anything"
var answer_box: PanelContainer
var answer_btns: Array = []
var card: PanelContainer
var card_name: Label
var card_effect: Label
var card_flaw: Label
var card_btn: Button
var confirm: Control
var yes_btn: Button
var no_btn: Button
var skip_lbl: Label
var flash: ColorRect

func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	_build_view()
	_build_earth()
	_build_ui()
	main.get_viewport().disable_3d = true
	if main.post_rect:
		main.post_rect.visible = false
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	flash.color = Color(0, 0, 0, 1)

func _exit_tree() -> void:
	if main and is_instance_valid(main) and main.get_viewport():
		main.get_viewport().disable_3d = false

func typing() -> bool:
	return dialog.visible and text_lbl.visible_characters < line_len and text_lbl.visible_characters >= 0

func asking_skip() -> bool:
	return confirm.visible

# ---------- the frame ----------

func _process(dt: float) -> void:
	if land_in >= 0:
		land_in -= 1
		if land_in < 0:
			_land()
		return
	if done:
		return
	_animate(dt)
	if confirm.visible:
		return                                   # the story waits for the answer
	if typing():
		var was := int(typed)
		typed += dt * TYPE_SPEED
		text_lbl.visible_characters = mini(int(typed), line_len)
		if int(typed) / 3 != was / 3:
			_snd("ui_hover", -22.0, 1.4)
		if not typing():
			_typed()
	match beat:
		"earth":
			t += dt
			flash.color.a = maxf(flash.color.a - dt * 1.6, 0.0)
			if blip_i < BLIPS.size() and t >= BLIPS[blip_i]:
				_snd("ui_confirm", -10.0, [1.5, 1.2, 1.8][blip_i])
				blip_i += 1
			if not horn_done and t >= HORN_AT:
				horn_done = true
				_horn(-14.0)
			if t >= LINE_AT:
				flash.color.a = 0.0
				beat = "line"
				face_to = PI * 0.2                  # turns round in the chair
				_say("You", Cheats.LINES.bedroom, Callable())
		"line":
			if wait_t >= 0.0:
				wait_t += dt
				if wait_t >= BURST_AFTER:
					_burst()
			elif not typing():
				t += dt
				if t >= LINE_AT + LINE_HOLD:
					_second_horn()
		"burst":
			bt += dt
			var k := clampf(bt / BURST_TIME, 0.0, 1.0)
			truck.position.x = lerpf(TRUCK_FROM, TRUCK_TO, k * k)
			if k >= 1.0:
				beat = "white"                      # hard cut
				bt = 0.0
				flash.color = Color(1, 1, 1, 1)
				_snd("flare", -2.0, 0.6)
		"white":
			bt += dt
			if bt >= WHITE_HOLD:
				_to_void()
				_say("Goddess", Cheats.LINES.exposition[0], _exposition.bind(1))
				beat = "talk"
	if stage == "void" and beat != "white":
		flash.color.a = maxf(flash.color.a - dt * 1.2, 0.0)

func _animate(dt: float) -> void:
	if stage == "earth":
		if face_to != INF and player_body.body:
			player_body.body.face = lerp_angle(player_body.body.face, face_to, 1.0 - exp(-dt * 7.0))
		if beat == "burst" or beat == "white":
			for c in chunks:
				var n: Node3D = c.node
				if n.position.y > 0.12 or c.vel.y > 0.0:
					c.vel.y -= 11.0 * dt
					n.position += c.vel * dt
					n.rotation += c.spin * dt
		shake = maxf(shake - dt * 1.6, 0.0)
		cam.h_offset = rng.randf_range(-1.0, 1.0) * shake * 0.09
		cam.v_offset = rng.randf_range(-1.0, 1.0) * shake * 0.09
	else:
		var now := Time.get_ticks_msec() * 0.001
		goddess.position.y = 0.22 + sin(now * 1.3) * 0.05
		halo.position.y = goddess.position.y + 1.76
		var mm := motes.multimesh
		for i in mote_base.size():
			var b: Vector3 = mote_base[i]
			var y := fmod(b.y + now * 0.09 + i * 0.13, 2.8)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sin(y / 2.8 * PI)), Vector3(b.x + sin(now * 0.5 + i) * 0.1, y, b.z)))
		var want := 0.72 if menu_box.visible or card.visible or beat == "question" else 0.0
		side_shift = lerpf(side_shift, want, 1.0 - exp(-dt * 6.0))
		cam.h_offset = side_shift
		cam.v_offset = 0.0
		var talking := typing() and name_lbl.text == "Goddess"
		goddess.loop_clip = "Idle_Talking" if talking else "Idle"

# ---------- input ----------

func _input(e: InputEvent) -> void:
	if done or land_in >= 0:
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
	var focus := get_viewport().gui_get_focus_owner()
	var arrow := k == KEY_UP or k == KEY_DOWN or k == KEY_LEFT or k == KEY_RIGHT
	if confirm.visible:
		if k == KEY_ESCAPE or k == KEY_N:
			_handled()
			_skip_no()
		elif k == KEY_Y:
			_handled()
			_skip_yes()
		elif arrow and focus == null:
			_handled()
			no_btn.grab_focus()
		return                                       # Enter and Space press the focused button
	var btns := _choices()
	if k == KEY_ESCAPE:
		_handled()
		if not (beat == "card" and skipping):
			_ask_skip()
	elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER or k == int(Settings.keys.get("interact", KEY_E)):
		if focus != null and btns.has(focus) and k != int(Settings.keys.get("interact", KEY_E)):
			return                                   # the focused choice takes it
		_handled()
		advance()
	elif k >= KEY_1 and k <= KEY_9 and k - KEY_1 < btns.size():
		_handled()
		var b: Button = btns[k - KEY_1]
		if not b.disabled:
			b.pressed.emit()
	elif arrow and not btns.is_empty() and focus == null:
		_handled()
		for b in btns:
			if not (b as Button).disabled:
				(b as Button).grab_focus()
				break

func _unhandled_input(e: InputEvent) -> void:
	if done or land_in >= 0 or confirm.visible:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_handled()
		advance()

func _handled() -> void:
	get_viewport().set_input_as_handled()

# the choice buttons on screen
func _choices() -> Array:
	if menu_box.visible:
		return menu_btns
	if answer_box.visible:
		return answer_btns
	return []

func advance() -> void:
	if done or confirm.visible:
		return
	if typing():
		text_lbl.visible_characters = line_len
		typed = line_len
		_typed()
		return
	match beat:
		"line":
			if wait_t < 0.0:
				_second_horn()
		"talk", "excuse":
			if next.is_valid():
				next.call()
		"card":
			_card_done()

# ---------- the story ----------

func _say(who: String, text: String, then: Callable) -> void:
	dialog.visible = true
	name_lbl.text = who
	text_lbl.text = text
	line_len = text.length()
	typed = 0.0
	text_lbl.visible_characters = 0
	next = then
	more_lbl.modulate.a = 0.0

func _typed() -> void:
	more_lbl.modulate.a = 1.0 if beat == "line" or beat == "talk" or beat == "excuse" or beat == "card" else 0.0
	if beat == "question":
		answer_box.visible = true

func _second_horn() -> void:
	wait_t = 0.0
	_horn(-3.0)

func _burst() -> void:
	beat = "burst"
	bt = 0.0
	dialog.visible = false
	truck.visible = true
	shake = 1.0
	_snd("slam", 2.0, 0.7)
	_snd("splash", -2.0, 0.55)
	_horn(0.0)
	for c in chunks:
		var n: Node3D = c.node
		var out := Vector3(rng.randf_range(2.5, 6.5), rng.randf_range(0.5, 4.5), rng.randf_range(-1.5, 1.8))
		if absf(n.position.z - truck.position.z) > 1.5:            # beside the truck: they only topple
			out *= 0.35
		c.vel = out
		c.spin = Vector3(rng.randf_range(-7, 7), rng.randf_range(-7, 7), rng.randf_range(-7, 7))

func _to_void() -> void:
	if stage == "void":
		return
	stage = "void"
	earth.visible = false
	earth.process_mode = Node.PROCESS_MODE_DISABLED
	_build_void()
	env.background_color = Color(0.93, 0.94, 1.0)
	env.ambient_light_color = Color(0.95, 0.94, 1.0)
	env.ambient_light_energy = 0.36
	sun.rotation_degrees = Vector3(-42, -20, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.52
	sun.shadow_enabled = false
	cam.position = Vector3(0, 1.25, 3.65)               # back and low: she stands whole above the dialogue box
	cam.look_at(Vector3(0, 0.85, 0))
	cam.fov = 45.0

func _exposition(i: int) -> void:
	if i < Cheats.LINES.exposition.size():
		var last: bool = i == Cheats.LINES.exposition.size() - 1
		_say("Goddess", Cheats.LINES.exposition[i], _open_menu if last else _exposition.bind(i + 1))
	else:
		_open_menu()

func _open_menu() -> void:
	beat = "menu"
	menu_box.visible = true
	more_lbl.modulate.a = 0.0
	next = Callable()

func _pick_grand(i: int) -> void:
	if confirm.visible or not (beat == "menu" or beat == "excuse") or tried.size() >= Cheats.TRIES or tried.has(i):
		return
	tried.append(i)
	var b: Button = menu_btns[i]
	b.disabled = true
	b.release_focus()
	_snd("refused", -6.0)
	beat = "excuse"
	_say("Goddess", Cheats.GRAND[i].excuse, _give_up if tried.size() >= Cheats.TRIES else _open_menu)

func _pick_any() -> void:
	if confirm.visible or not (beat == "menu" or beat == "excuse"):
		return
	_give_up()

func _give_up() -> void:
	menu_box.visible = false
	beat = "talk"
	_say("Goddess", Cheats.LINES.giveup, _reveal)

func _reveal() -> void:
	_roll()
	beat = "card"
	_show_card()
	_say("Goddess", Cheats.LINES.reveal, Callable())

func _roll() -> void:
	if cheat == "":
		cheat = Cheats.roll(rng)

func _show_card() -> void:
	var c: Dictionary = Cheats.info(cheat)
	card_name.text = str(c.name)
	card_effect.text = str(c.effect)
	card_flaw.text = "Flaw: " + str(c.flaw)
	card.visible = true
	_snd("levelup", -4.0)

func _card_done() -> void:
	if beat != "card" or confirm.visible:
		return
	card.visible = false
	card_btn.release_focus()
	if skipping:
		_start_landing()
		return
	beat = "talk"
	_say("Goddess", Cheats.LINES.questions, _ask.bind(0))

func _ask(i: int) -> void:
	q_index = i
	var q: Dictionary = Cheats.QUESTIONS[i]
	beat = "question"
	answer_box.visible = false
	for j in answer_btns.size():
		(answer_btns[j] as Button).text = "%d.  %s" % [j + 1, q.a[j].t]
		(answer_btns[j] as Button).release_focus()
	_say("Goddess", q.q, Callable())

func _pick_answer(j: int) -> void:
	if confirm.visible or beat != "question" or not answer_box.visible:
		return
	Cheats.nudge(nudges, Cheats.QUESTIONS[q_index].a[j])
	_snd("ui_confirm", -6.0)
	answer_box.visible = false
	if q_index + 1 < Cheats.QUESTIONS.size():
		_ask(q_index + 1)
	else:
		beat = "talk"
		_say("Goddess", Cheats.LINES.farewell, _start_landing)

# ---------- skipping ----------

func _ask_skip() -> void:
	confirm.visible = true
	yes_btn.release_focus()
	no_btn.release_focus()
	_snd("ui_confirm", -8.0, 0.8)

func _skip_no() -> void:
	confirm.visible = false
	_snd("ui_back", -6.0)

# no more story: the skill is rolled and shown on one card (answers already given count), then the landing
func _skip_yes() -> void:
	confirm.visible = false
	skipping = true
	menu_box.visible = false
	answer_box.visible = false
	dialog.visible = false
	next = Callable()
	line_len = 0
	wait_t = -1.0
	_to_void()
	flash.color = Color(1, 1, 1, 0.0)
	_roll()
	beat = "card"
	_show_card()

# ---------- the landing ----------

# (a couple of frames later: the key or click that ended it must not jump or strike in the game)
func _start_landing() -> void:
	done = true
	land_in = 2

func _land() -> void:
	var p = main.player
	p.cheat = cheat
	p.cheat_used = false
	if not nudges.is_empty():
		p.guild["nudges"] = nudges
	main.get_viewport().disable_3d = false
	if main.post_rect:
		main.post_rect.visible = true
	ui.visible = false
	sv.queue_free()
	flash.color = Color(1, 1, 1, 1)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.opening = null
	if skipping:                               # a skipped story skips the pan and the reaction too
		main.arrived()
	else:
		main.start_arrival()
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.9)
	tw.tween_callback(queue_free)

func _snd(n: String, db := 0.0, pitch := 1.0) -> void:
	if main.sfx_node:
		main.sfx_node.play(n, db, pitch)

func _horn(db: float) -> void:
	_snd("horn", db, 1.0)
	_snd("horn", db - 3.0, 1.26)

# ---------- the sets ----------

func _build_view() -> void:
	sv = SubViewport.new()
	sv.own_world_3d = true
	sv.gui_disable_input = true
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.msaa_3d = Viewport.MSAA_2X if Settings.quality == 2 else Viewport.MSAA_DISABLED
	add_child(sv)
	_fit()
	get_tree().root.size_changed.connect(_fit)
	var view := TextureRect.new()
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_SCALE
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture = sv.get_texture()
	add_child(view)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	sun = DirectionalLight3D.new()
	sv.add_child(sun)
	cam = Camera3D.new()
	sv.add_child(cam)
	cam.current = true

func _fit() -> void:
	if is_instance_valid(sv):
		var s := get_tree().root.size
		sv.size = Vector2i(maxi(s.x, 16), maxi(s.y, 16))

func _box(parent: Node, size: Vector3, pos: Vector3, col: Color, outline := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	mi.material_override = Toon.mat(col, true, {"width": 1.6} if outline else {"outline": false})
	parent.add_child(mi)
	return mi

# a self-lit box (screens, headlights): no shading
func _glow_box(parent: Node, size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _wheel(parent: Node, pos: Vector3, r: float, w: float) -> void:
	for d in [[r, w, Color(0.1, 0.1, 0.13)], [r * 0.45, w + 0.04, Color(0.75, 0.77, 0.82)]]:
		var mi := MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = d[0]
		m.bottom_radius = d[0]
		m.height = d[1]
		m.radial_segments = 20
		mi.mesh = m
		mi.position = pos
		mi.rotation.x = PI / 2.0
		mi.material_override = Toon.mat(d[2], false, {"width": 1.6})
		parent.add_child(mi)

func _build_earth() -> void:
	env.background_color = Color(0.05, 0.055, 0.11)
	env.ambient_light_color = Color(0.6, 0.64, 0.9)
	env.ambient_light_energy = 0.42
	sun.rotation_degrees = Vector3(-48, 24, 0)
	sun.light_color = Color(1.0, 0.9, 0.76)
	sun.light_energy = 0.62
	sun.shadow_enabled = false
	cam.position = Vector3(0.1, 2.15, 5.1)
	cam.look_at(Vector3(0.0, 1.05, -0.4))
	cam.fov = 48.0
	earth = Node3D.new()
	sv.add_child(earth)
	# floor boards, the walls (the left one in pieces), a rug
	for i in 10:
		_box(earth, Vector3(6.2, 0.1, 0.5), Vector3(0, -0.05, -2.25 + i * 0.5), Color(0.52, 0.36, 0.24) if i % 2 == 0 else Color(0.47, 0.32, 0.21), false)
	var wall := Color(0.55, 0.6, 0.76)
	_box(earth, Vector3(6.3, 3.0, 0.15), Vector3(0, 1.5, -2.57), wall)
	_box(earth, Vector3(0.15, 3.0, 5.0), Vector3(3.07, 1.5, -0.0), wall.darkened(0.08))
	for zi in 6:
		for yi in 5:
			var c := _box(earth, Vector3(0.16, 0.6, 0.834), Vector3(-3.07, 0.3 + yi * 0.6, -2.085 + zi * 0.834), wall.darkened(0.08), true)
			chunks.append({"node": c, "vel": Vector3.ZERO, "spin": Vector3.ZERO})
	_box(earth, Vector3(2.4, 0.02, 1.7), Vector3(0.2, 0.01, 0.4), Color(0.62, 0.26, 0.28), false)
	# bed
	_box(earth, Vector3(2.0, 0.3, 1.0), Vector3(-1.5, 0.2, -1.95), Color(0.42, 0.28, 0.2))
	_box(earth, Vector3(1.94, 0.18, 0.94), Vector3(-1.5, 0.44, -1.95), Color(0.92, 0.9, 0.86))
	_box(earth, Vector3(1.3, 0.1, 0.98), Vector3(-1.2, 0.56, -1.94), Color(0.3, 0.42, 0.75))
	_box(earth, Vector3(0.4, 0.14, 0.7), Vector3(-2.26, 0.6, -1.95), Color(0.97, 0.97, 1.0))
	_box(earth, Vector3(0.12, 0.9, 1.0), Vector3(-2.52, 0.55, -1.95), Color(0.42, 0.28, 0.2))
	# window: night sky, a moon
	_box(earth, Vector3(1.3, 1.05, 0.06), Vector3(0.2, 1.75, -2.47), Color(0.86, 0.84, 0.8))
	_glow_box(earth, Vector3(1.14, 0.9, 0.04), Vector3(0.2, 1.75, -2.44), Color(0.09, 0.12, 0.3))
	_glow_box(earth, Vector3(0.17, 0.17, 0.02), Vector3(0.48, 1.95, -2.41), Color(1.0, 0.95, 0.7))
	_box(earth, Vector3(0.05, 0.9, 0.04), Vector3(0.2, 1.75, -2.4), Color(0.86, 0.84, 0.8), false)
	_box(earth, Vector3(1.14, 0.05, 0.04), Vector3(0.2, 1.75, -2.4), Color(0.86, 0.84, 0.8), false)
	# door
	_box(earth, Vector3(0.95, 2.15, 0.08), Vector3(1.85, 1.075, -2.46), Color(0.55, 0.38, 0.25))
	_box(earth, Vector3(0.7, 0.75, 0.03), Vector3(1.85, 1.55, -2.41), Color(0.62, 0.44, 0.3))
	_box(earth, Vector3(0.7, 0.75, 0.03), Vector3(1.85, 0.6, -2.41), Color(0.62, 0.44, 0.3))
	_box(earth, Vector3(0.09, 0.09, 0.09), Vector3(1.5, 1.05, -2.39), Color(1.0, 0.82, 0.35))
	# poster: a hero and a very big sword
	_box(earth, Vector3(0.9, 1.15, 0.03), Vector3(-1.45, 1.75, -2.47), Color(0.95, 0.82, 0.4))
	_box(earth, Vector3(0.78, 1.0, 0.02), Vector3(-1.45, 1.75, -2.45), Color(0.2, 0.28, 0.55), false)
	_box(earth, Vector3(0.22, 0.42, 0.02), Vector3(-1.55, 1.55, -2.43), Color(0.85, 0.3, 0.3))
	_box(earth, Vector3(0.18, 0.18, 0.02), Vector3(-1.55, 1.86, -2.43), Color(0.98, 0.8, 0.66))
	var blade := _box(earth, Vector3(0.09, 0.78, 0.02), Vector3(-1.27, 1.82, -2.42), Color(0.86, 0.9, 0.96))
	blade.rotation.z = -0.35
	# desk, monitor, keyboard, tower, mug, chair
	var wood := Color(0.4, 0.27, 0.18)
	_box(earth, Vector3(0.95, 0.06, 1.75), Vector3(2.5, 0.76, 0.3), wood)
	for x in [2.1, 2.9]:
		for z in [-0.52, 1.12]:
			_box(earth, Vector3(0.07, 0.73, 0.07), Vector3(x, 0.365, z), wood.darkened(0.2))
	_box(earth, Vector3(0.1, 0.06, 0.3), Vector3(2.78, 0.82, 0.3), Color(0.14, 0.14, 0.18))
	_box(earth, Vector3(0.06, 0.62, 0.95), Vector3(2.74, 1.22, 0.3), Color(0.13, 0.13, 0.17))
	_glow_box(earth, Vector3(0.01, 0.54, 0.86), Vector3(2.705, 1.22, 0.3), Color(0.35, 0.82, 0.95))
	for i in 5:                                                 # a game on it: a ground, a slime, a life bar
		_glow_box(earth, Vector3(0.005, 0.07, 0.17), Vector3(2.698, 0.99, -0.04 + i * 0.17), Color(0.32, 0.66, 0.34) if i % 2 == 0 else Color(0.27, 0.56, 0.3))
	_glow_box(earth, Vector3(0.005, 0.12, 0.15), Vector3(2.697, 1.085, 0.45), Color(0.3, 0.45, 0.95))
	_glow_box(earth, Vector3(0.005, 0.04, 0.36), Vector3(2.697, 1.42, 0.08), Color(0.92, 0.3, 0.3))
	_box(earth, Vector3(0.28, 0.035, 0.62), Vector3(2.28, 0.81, 0.3), Color(0.2, 0.2, 0.25))
	_box(earth, Vector3(0.45, 0.5, 0.2), Vector3(2.55, 0.25, 0.98), Color(0.16, 0.16, 0.2))
	_glow_box(earth, Vector3(0.01, 0.3, 0.03), Vector3(2.32, 0.27, 0.98), Color(0.4, 0.95, 0.6))
	_box(earth, Vector3(0.1, 0.13, 0.1), Vector3(2.3, 0.855, -0.3), Color(0.9, 0.35, 0.3))
	var chair := Color(0.24, 0.25, 0.32)
	_box(earth, Vector3(0.62, 0.07, 0.5), Vector3(1.52, 0.46, 0.3), chair)
	_box(earth, Vector3(0.07, 0.72, 0.48), Vector3(1.11, 0.85, 0.3), chair)
	_box(earth, Vector3(0.08, 0.42, 0.08), Vector3(1.58, 0.22, 0.3), chair.darkened(0.3))
	_box(earth, Vector3(0.46, 0.06, 0.08), Vector3(1.58, 0.05, 0.3), chair.darkened(0.3))
	_box(earth, Vector3(0.08, 0.06, 0.46), Vector3(1.58, 0.05, 0.3), chair.darkened(0.3))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(2.0, 1.3, 0.3)
	lamp.light_color = Color(0.45, 0.8, 1.0)
	lamp.light_energy = 0.35
	lamp.omni_range = 1.5
	earth.add_child(lamp)
	player_body = Standee.new()
	earth.add_child(player_body)
	player_body.loop_clip = "Sitting_Idle"
	player_body.setup("player", Vector3(1.68, 0.0, 0.3), Vector3(3.0, 0.0, 0.3), 1.08)
	_build_truck()

# the truck faces +x; its origin is the middle of its front bumper on the floor. Far too big for the room.
func _build_truck() -> void:
	truck = Node3D.new()
	earth.add_child(truck)
	truck.position = Vector3(TRUCK_FROM, 0, 0.25)
	truck.visible = false
	var red := Color(0.82, 0.18, 0.16)
	var chrome := Color(0.78, 0.8, 0.86)
	_box(truck, Vector3(1.55, 1.9, 2.3), Vector3(-0.95, 1.55, 0), red)              # cab
	_box(truck, Vector3(1.75, 0.18, 2.45), Vector3(-0.95, 2.58, 0), red.darkened(0.2))
	_glow_box(truck, Vector3(0.04, 0.72, 1.9), Vector3(-0.155, 1.98, 0), Color(0.6, 0.86, 1.0))     # windshield
	_box(truck, Vector3(0.06, 0.74, 0.08), Vector3(-0.14, 1.98, 0), red.darkened(0.3), false)
	_box(truck, Vector3(0.1, 0.82, 1.35), Vector3(-0.12, 1.05, 0), Color(0.16, 0.16, 0.2))          # grille
	for i in 6:
		_box(truck, Vector3(0.05, 0.72, 0.07), Vector3(-0.05, 1.05, -0.55 + i * 0.22), chrome, false)
	_box(truck, Vector3(0.3, 0.32, 2.5), Vector3(-0.08, 0.52, 0), chrome)            # bumper
	for s in [-1.0, 1.0]:
		_box(truck, Vector3(0.12, 0.36, 0.42), Vector3(-0.15, 0.95, s * 0.93), chrome)
		_glow_box(truck, Vector3(0.04, 0.24, 0.3), Vector3(-0.07, 0.95, s * 0.93), Color(1.0, 0.97, 0.7))
		_box(truck, Vector3(0.1, 0.42, 0.22), Vector3(-0.3, 1.95, s * 1.33), Color(0.16, 0.16, 0.2))   # mirrors
		_glow_box(truck, Vector3(0.7, 0.6, 0.02), Vector3(-0.85, 1.98, s * 1.156), Color(0.45, 0.66, 0.85))
		_wheel(truck, Vector3(-0.65, 0.48, s * 1.08), 0.48, 0.34)
		_wheel(truck, Vector3(-2.9, 0.48, s * 1.08), 0.48, 0.34)
	_box(truck, Vector3(3.2, 0.24, 1.9), Vector3(-2.6, 0.7, 0), Color(0.2, 0.2, 0.24))          # chassis
	_box(truck, Vector3(2.7, 2.0, 2.35), Vector3(-3.15, 1.82, 0), Color(0.93, 0.93, 0.9))       # cargo box
	_box(truck, Vector3(2.72, 0.35, 2.37), Vector3(-3.15, 1.55, 0), Color(0.2, 0.45, 0.8), false)

func _radial(col: Color) -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	return m

func _quad(parent: Node, size: float, pos: Vector3, col: Color, flat: bool) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	if flat:
		q.orientation = PlaneMesh.FACE_Y
	mi.mesh = q
	mi.position = pos
	mi.material_override = _radial(col)
	parent.add_child(mi)

func _build_void() -> void:
	void_set = Node3D.new()
	sv.add_child(void_set)
	_quad(void_set, 9.0, Vector3(0, 0.0, 0), Color(1.0, 0.82, 0.45, 0.8), true)        # soft ground glow
	_quad(void_set, 2.2, Vector3(0, 0.01, 0), Color(0.6, 0.66, 0.95, 0.55), true)       # and her shadow on it
	_quad(void_set, 3.6, Vector3(0, 1.45, -0.9), Color(1.0, 0.85, 0.5, 0.6), false)     # light behind her
	goddess = Standee.new()
	void_set.add_child(goddess)
	goddess.loop_clip = "Idle"
	goddess.setup("folk_baker", Vector3(0, 0.22, 0), Vector3(0, 0.22, 3.0), 0.94)
	_dress(goddess.body)
	_gown(goddess)
	halo = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.17
	tm.outer_radius = 0.225
	halo.mesh = tm
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color(1.0, 0.78, 0.2)
	halo.material_override = gold
	halo.position = Vector3(0, 1.98, -0.02)
	halo.rotation.x = 0.55
	void_set.add_child(halo)
	motes = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var s := SphereMesh.new()
	s.radius = 0.018
	s.height = 0.036
	s.radial_segments = 6
	s.rings = 3
	s.material = gold
	mm.mesh = s
	mm.instance_count = 40
	mote_base.clear()
	for i in 40:
		mote_base.append(Vector3(rng.randf_range(-2.4, 2.4), rng.randf_range(0.0, 2.8), rng.randf_range(-1.6, 0.8)))
	motes.multimesh = mm
	void_set.add_child(motes)

# the goddess is a townswoman's model in white and gold: flat ivory cloth, gold shoes and hair
func _dress(body: Node3D) -> void:
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		var n := str(mi.name)
		var col := Color(0, 0, 0, 0)
		var cloth := false
		if n.contains("Feet") or n.contains("Hair") or n.contains("Eyebrows"):
			col = Color(0.98, 0.76, 0.28)
		elif n.contains("Peasant"):
			col = Color(0.93, 0.9, 0.84)
			cloth = true
		if col.a == 0.0:
			continue
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var m = (mi as MeshInstance3D).get_surface_override_material(i)
			if m is ShaderMaterial:
				m.set_shader_parameter("albedo", col)
				m.set_shader_parameter("shadow_tint", Vector3(0.84, 0.8, 0.92))
				if cloth:
					m.set_shader_parameter("use_tex", false)
					m.set_shader_parameter("rim", 0.15)
					if m.next_pass:                    # a soft brown line: black ink speckles the cuffs on so pale a cloth
						(m.next_pass as ShaderMaterial).set_shader_parameter("color", Color(0.58, 0.46, 0.34))
						(m.next_pass as ShaderMaterial).set_shader_parameter("width_px", 0.9)
				else:
					m.set_shader_parameter("tex_gray", 1.0)
					m.set_shader_parameter("tex_gain", 2.3)

# a long gown over the legs, with a gold sash and hem (it floats with her)
func _gown(who: Node3D) -> void:
	var skirt := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.135
	c.bottom_radius = 0.43
	c.height = 0.96
	c.radial_segments = 28
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	skirt.mesh = c
	skirt.position.y = 0.55
	skirt.scale.z = 0.82
	skirt.material_override = Toon.mat(Color(0.93, 0.89, 0.8), false, {"width": 1.4, "shadow_tint": Vector3(0.72, 0.68, 0.86), "rim": 0.2})
	who.add_child(skirt)
	for ring in [[0.145, 1.03, 0.035], [0.425, 0.09, 0.022]]:        # [radius, height, thickness]
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = ring[0] - ring[2]
		tm.outer_radius = ring[0] + ring[2]
		mi.mesh = tm
		mi.position.y = ring[1]
		mi.scale.z = 0.82
		mi.material_override = Toon.mat(Color(0.98, 0.76, 0.28), false, {"width": 1.2})
		who.add_child(mi)

# ---------- the words ----------

static func _glass(bw := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.06, 0.15, 0.92)
	sb.border_color = Color(0.84, 0.68, 0.34)
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	return sb

func _label(parent: Node, text: String, size: int, col: Color, head := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", main.menu.font_head if head else main.menu.font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, cb: Callable, w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 40)
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func() -> void: _snd("ui_hover", -10.0))
	parent.add_child(b)
	return b

# a panel with a column in it, hung at (ax, ay) of the screen
func _panel(ax: float, ay: float, offset: Vector2, grow_h: int, grow_v: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _glass())
	p.anchor_left = ax
	p.anchor_right = ax
	p.anchor_top = ay
	p.anchor_bottom = ay
	p.offset_left = offset.x
	p.offset_right = offset.x
	p.offset_top = offset.y
	p.offset_bottom = offset.y
	p.grow_horizontal = grow_h
	p.grow_vertical = grow_v
	ui.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	p.visible = false
	return p

func _build_ui() -> void:
	var gold := Color(1.0, 0.84, 0.48)
	var white := Color(0.93, 0.95, 1.0)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = main.menu.theme_
	add_child(ui)
	# the dialogue box: a name plate, the line typing out, "Space" when it can go on
	dialog = _panel(0.5, 1.0, Vector2(0, -20), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = dialog.get_child(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl = _label(v, "", 21, gold, true)
	text_lbl = _label(v, "", 22, white)
	text_lbl.custom_minimum_size = Vector2(820, 66)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_lbl.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	more_lbl = _label(v, "Space / click  >", 14, Color(0.65, 0.78, 1.0))
	more_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	more_lbl.modulate.a = 0.0                          # (see-through, not hidden: the box keeps its height)
	# the cheat menu, on the right
	menu_box = _panel(1.0, 0.0, Vector2(-28, 56), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	v = menu_box.get_child(0)
	_label(v, "CHEAT SKILLS", 24, gold, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in Cheats.GRAND.size():
		menu_btns.append(_button(v, "%d.  %s" % [i + 1, Cheats.GRAND[i].name], _pick_grand.bind(i), 300.0))
	v.add_child(HSeparator.new())
	menu_btns.append(_button(v, "%d.  Just give me anything" % (Cheats.GRAND.size() + 1), _pick_any, 300.0))
	for b in menu_btns:
		(b as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT
	# the answers, on the right too, so she stays in view
	answer_box = _panel(1.0, 0.0, Vector2(-28, 130), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	v = answer_box.get_child(0)
	for j in 3:
		var b := _button(v, "", _pick_answer.bind(j), 560.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		answer_btns.append(b)
	# the reveal card, on the right
	card = _panel(1.0, 0.0, Vector2(-28, 70), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	v = card.get_child(0)
	_label(v, "CHEAT SKILL ACQUIRED", 20, gold, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_name = _label(v, "", 36, Color(1.0, 0.95, 0.75), true)
	card_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_effect = _label(v, "", 20, white)
	card_flaw = _label(v, "", 17, Color(1.0, 0.66, 0.6))
	for l in [card_effect, card_flaw]:
		(l as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		(l as Label).custom_minimum_size.x = 380
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(v, "Item Box: included, standard issue.", 15, Color(0.7, 0.8, 1.0)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_btn = _button(v, "Continue", _card_done)
	# "Esc: skip"
	skip_lbl = _label(ui, "Esc: skip", 16, Color(0.95, 0.96, 1.0))
	skip_lbl.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.18))
	skip_lbl.add_theme_constant_override("outline_size", 6)
	skip_lbl.anchor_left = 0.0
	skip_lbl.position = Vector2(18, 12)
	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	# the skip question, over everything (the white cuts included)
	confirm = ColorRect.new()
	(confirm as ColorRect).color = Color(0.0, 0.0, 0.04, 0.55)
	confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.theme = main.menu.theme_
	add_child(confirm)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _glass(3))
	center.add_child(p)
	v = VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	_label(v, "Skip the opening?", 28, gold, true).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	yes_btn = _button(h, "Yes", _skip_yes, 130.0)
	no_btn = _button(h, "No", _skip_no, 130.0)
	_label(v, "Y: yes    N or Esc: no", 14, Color(0.65, 0.78, 1.0)).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm.visible = false
