extends Node3D
# Builds the whole game at start: input map, sky and light, the level, the player with its character and camera, the HUD and the screen pass.

const Level := preload("res://scripts/level.gd")
const Player := preload("res://scripts/player.gd")
const Character := preload("res://scripts/character.gd")
const Npc := preload("res://scripts/npc.gd")
# town NPCs: model, role, height scale, gait, walking speed, race (races.gd; none = human). Fantasy townsfolk (tools/blender/make_townsfolk.py, Quaternius CC0; ~1.8 m models)
const NPCS := [
	["folk_farmer", "Farmer", 0.93, "normal", 1.2], ["folk_baker", "Baker", 0.93, "normal", 1.25],
	["folk_labourer", "Labourer", 0.94, "normal", 1.45, "dwarf"], ["folk_elder", "Elder", 0.9, "elderly", 0.75],
	["folk_weaver", "Weaver", 0.92, "elderly", 0.7, "elf"], ["folk_scout", "Scout", 0.93, "jog", 3.4],
	["folk_ranger", "Ranger", 0.94, "normal", 1.35], ["folk_hunter", "Hunter", 0.94, "normal", 1.3],
	["folk_baker", "Baker", 0.91, "normal", 1.25], ["folk_farmer", "Farmer", 0.95, "normal", 1.5, "cat"],
	["folk_ranger", "Herbalist", 0.93, "normal", 1.15, "elf"], ["folk_baker", "Courier", 0.9, "normal", 1.6, "wolf"],
	["folk_farmer", "Mason", 0.95, "normal", 1.0, "dwarf"],
]
const Cam := preload("res://scripts/cam.gd")
const Hud := preload("res://scripts/hud.gd")
const Sfx := preload("res://scripts/sfx.gd")
const SKY := preload("res://shaders/sky.gdshader")
const POST := preload("res://shaders/post.gdshader")

const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Menu := preload("res://scripts/menu.gd")
const Opening := preload("res://scripts/opening.gd")
const Arrival := preload("res://scripts/arrival.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Interior := preload("res://scripts/interior.gd")
const World := preload("res://scripts/world.gd")
const Loot := preload("res://scripts/loot.gd")
const Farm := preload("res://scripts/farm.gd")
const SideFolk := preload("res://scripts/sidefolk.gd")
const Examiner := preload("res://scripts/examiner.gd")
const Bully := preload("res://scripts/bully.gd")
const ClassFolk := preload("res://scripts/classfolk.gd")
const Spar := preload("res://scripts/spar.gd")
const RangeRound := preload("res://scripts/range.gd")
const Escort := preload("res://scripts/escort.gd")
const Clues := preload("res://scripts/clues.gd")

var player: CharacterBody3D
var rig_node: Node3D
var hud_node: CanvasLayer
var cam_node: Node3D
var people_list: Array = []
var post: ShaderMaterial
var post_rect: ColorRect
var opening: CanvasLayer                  # the new game's story while it runs (opening.gd), else null
var arrival: CanvasLayer                  # the pan over town and the reaction after it (arrival.gd), else null
var sun: DirectionalLight3D
var level_node: Node3D
var sfx_node: Node
var menu: CanvasLayer
var guild_node: Node3D                 # the guild desk (inside the guild hall, made by interior.gd)
var interior_node: Node3D
var side_node: Node3D                  # sidefolk.gd
var started := false               # gameplay has begun in this scene (a new game or load after that reloads the scene)
var res_cap := 1.0

func _ready() -> void:
	Settings.load_file()
	if OS.has_feature("web"):
		var qs0 := str(JavaScriptBridge.eval("location.search"))          # ?bench=1&q=0..2: start at that quality (for measuring the web build)
		if qs0.contains("bench=1") and qs0.contains("q="):
			Settings.quality = clampi(int(qs0.split("q=")[1].substr(0, 1)), 0, 2)
	if OS.has_feature("web"):
		Engine.max_physics_steps_per_frame = 4                      # a slow browser gets slow motion, not a spiral of catch-up steps (default 8)
	Settings.apply_gpu_preference()                    # high-performance graphics card where there is one (next launch)
	Settings.apply_audio()
	_inputs()
	Settings.apply_keys()
	_install_key_guard()
	_environment()
	var level: Node3D = Level.new()
	add_child(level)
	level_node = level
	var sfx: Node = Sfx.new()
	sfx.process_mode = Node.PROCESS_MODE_ALWAYS          # menu sounds play while the game is paused
	add_child(sfx)
	sfx_node = sfx
	player = Player.new()
	player.sfx = sfx
	add_child(player)
	var rig: Node3D = Character.new()
	add_child(rig)
	rig.setup(load("res://models/player.glb"), 1.08)
	rig.driver = player
	player.rig = rig
	rig_node = rig
	var cam: Node3D = Cam.new()
	cam_node = cam
	cam.player = player
	cam.rig = rig
	add_child(cam)
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = POST
	rect.material = post
	post_rect = rect
	layer.add_child(rect)
	var people: Array = []
	for k in NPCS.size():
		var d: Array = NPCS[k]
		var npc: Node3D = Npc.new()
		add_child(npc)
		npc.setup(load("res://models/" + d[0] + ".glb"), d[1], d[2], d[3], d[4], 100 + k, str(d[5]) if d.size() > 5 else "")
		npc.player = player
		people.append(npc)
	for npc in people:
		npc.others = people
	people_list = people
	_spawn_monsters()
	var hud: CanvasLayer = Hud.new()
	hud.player = player
	hud.rig = rig
	hud.level = level
	hud_node = hud
	add_child(hud)
	hud.debugview.main = self
	var loot: Node3D = Loot.new()                          # monsters' drops on the ground; a main child, so a room hides them like the rest of the outside
	loot.player = player
	loot.hud = hud
	add_child(loot)
	player.loot = loot
	var farm: Node3D = Farm.new()                          # the herbs and the farmer (a main child too: a room hides them)
	farm.player = player
	farm.hud = hud
	farm.loot = loot
	farm.on_pick = _herb_picked
	add_child(farm)
	loot.farm = farm
	examiner_node = Examiner.new()                  # the E-rank exam's examiner: there only while the exam is taken (M4.3b)
	examiner_node.player = player
	examiner_node.hud = hud
	examiner_node.loot = loot
	add_child(examiner_node)
	loot.also.append(examiner_node)
	escort_node = Escort.new()                      # the escort contract's client: there only while one is taken (M4.5b)
	escort_node.player = player
	escort_node.hud = hud
	escort_node.loot = loot
	add_child(escort_node)
	loot.also.append(escort_node)
	clues_node = Clues.new()                        # the sparkles of a taken investigation's clue spots (M4.5b)
	clues_node.player = player
	clues_node.hud = hud
	clues_node.loot = loot
	add_child(clues_node)
	loot.also.append(clues_node)
	var sidefolk: Node3D = SideFolk.new()           # the side quests' people and rats (M4.7a)
	sidefolk.player = player
	sidefolk.hud = hud
	sidefolk.loot = loot
	add_child(sidefolk)
	loot.also.append(sidefolk)
	side_node = sidefolk
	class_node = ClassFolk.new()                    # the class quests' monsters and props (M4.8a)
	class_node.player = player
	class_node.hud = hud
	class_node.loot = loot
	add_child(class_node)
	loot.also.append(class_node)
	spar_node = Spar.new()                          # Corwin's spar
	spar_node.player = player
	spar_node.hud = hud
	add_child(spar_node)
	range_node = RangeRound.new()                        # Wren's range
	range_node.player = player
	range_node.hud = hud
	add_child(range_node)
	bully_node = Bully.new()                        # made before the interior, which asks it about Brann (M4.4b)
	bully_node.player = player
	bully_node.hud = hud
	add_child(bully_node)
	menu = Menu.new()
	menu.main = self
	add_child(menu)
	interior_node = Interior.new()                         # enterable buildings: guild hall, shop, inn, smithy (needs the menu's theme)
	add_child(interior_node)
	interior_node.setup(self)
	guild_node = interior_node.guild
	bully_node.interior = interior_node
	spar_node.interior = interior_node
	range_node.interior = interior_node
	Settings.apply_graphics(self)
	_debug_at.call_deferred()
	if OS.has_feature("web") and str(JavaScriptBridge.eval("location.search")).contains("bench=1"):
		load("res://scripts/webbench.gd").new().setup(self)         # frame-cost probe for the web build, only with ?bench=1
	# title screen, unless a test or a debug address runs the game, or the scene was reloaded for a new game / load
	var boot: String = Engine.get_meta("boot", "title")
	if Engine.has_meta("boot"):
		Engine.remove_meta("boot")
	var skip := DisplayServer.get_name() == "headless" or (Engine.has_meta("no_capture") and not Engine.has_meta("show_title")) or _debug_query()
	if boot == "load":
		SaveGame.load_into(player)
	if boot == "new" or (skip and boot != "load" and Engine.has_meta("opening")):      # a new character: the story first (tests ask for it)
		_start_opening.call_deferred()
	elif skip or boot != "title":
		_begin.call_deferred()
	else:
		_set_menu("title")

# --- debug mode (debugview.gd) ---

# the floor at (x, z) near height `hint`: a ray from just above, so roofs are not floors
func floor_y(x: float, z: float, hint: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, hint + 2.0, z), Vector3(x, hint - 8.0, z), 1, [player.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else hint

# nothing solid where the player would stand
func _room_at(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.2)
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# puts the player at (at.x, at.z) on the floor (at.y is the height to look from), or on the nearest free spot round it. A building is left first.
# Returns "" or why not.
func debug_teleport(at: Vector3) -> String:
	if interior_node.busy or brawling() or player.dead_t >= 0.0:
		return "Not now."
	if interior_node.inside != "":
		interior_node._close_room()
		interior_node._show_world()
	var best := Vector3(at.x, floor_y(at.x, at.z, at.y), at.z)
	for r in [0.0, 1.2, 2.4, 3.6]:
		var found := false
		for i in (1 if r == 0.0 else 8):
			var x: float = at.x + cos(i * TAU / 8.0) * r
			var z: float = at.z + sin(i * TAU / 8.0) * r
			var p := Vector3(x, floor_y(x, z, at.y), z)
			if _room_at(p):
				best = p
				found = true
				break
		if found:
			break
	player._halt_actions()
	player.lock_target = null
	player.velocity = Vector3.ZERO
	player.st = player.AIR                                # it settles on the floor in the next frames
	player.global_position = best + Vector3.UP * 0.1
	player.prev_pos = player.global_position
	player.cur_pos = player.global_position
	player.partner_rejoin()
	return ""

# a monster of `kind` at level `lv`, about 4 m ahead on the floor, facing the player. Returns it (null indoors).
func debug_spawn(kind: String, lv: int) -> CharacterBody3D:
	if interior_node.inside != "" or not Monster.KINDS.has(kind):
		return null
	var f := Basis(Vector3.UP, player.yaw) * Vector3.FORWARD
	var p: Vector3 = player.global_position + f * 4.0
	var y := floor_y(p.x, p.z, player.global_position.y)
	var m: CharacterBody3D = Monster.new()
	add_child(m)
	m.setup(kind, Vector3(p.x, y + 0.2, p.z), randi())
	m._set_level(lv)
	m.stats.full()
	if m.get("name_lbl") != null:
		m.name_lbl.text = "%s  Lv %d (Rank %s)" % [m.spec.name, lv, m.spec.get("rank", "?")]
	m.player = player
	return m

func _debug_query() -> bool:
	return OS.has_feature("web") and str(JavaScriptBridge.eval("location.search")).contains("at=")

# --- menus and game flow ---

var title_cam: Camera3D
var title_t := 0.0

# behind the title screen: a camera circling slowly over Aldwick (the menu moves it, since the game is paused)
func title_orbit(dt: float) -> void:
	if title_cam == null:
		title_cam = Camera3D.new()
		title_cam.fov = 55.0
		add_child(title_cam)
	title_t += dt * 0.05
	var a := title_t + 0.6
	title_cam.position = Vector3(cos(a) * 44.0, 16.0, sin(a) * 44.0)
	title_cam.look_at(Vector3(0, 3.0, 0))
	if not title_cam.current:
		title_cam.make_current()

func _set_menu(name: String) -> void:
	if name != "title" and title_cam:
		title_cam.queue_free()
		title_cam = null
		for c in cam_node.find_children("*", "Camera3D", true, false):
			(c as Camera3D).make_current()
	menu.open(name)
	if name == "pause":
		hud_node.hint_t = 0.0                     # the first-run hint would sit under the pause window
	get_tree().paused = name != ""
	hud_node.visible = name != "title"
	if name != "":
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	_block_keys(name == "")

func _begin() -> void:
	started = true
	_set_menu("")
	hud_node.playing = true
	_capture()
	if Settings.fullscreen:
		Settings.set_fullscreen(true)

func _capture() -> void:
	player.click_grace = 0.3                     # the click on the menu button is not an attack
	if not Engine.has_meta("no_capture"):
		Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

func start_game(load: bool) -> void:
	if load and not SaveGame.exists():
		return
	if not started:                              # fresh world behind the title: just go
		if load:
			SaveGame.load_into(player)
			_begin()
		else:
			_start_opening()
		return
	Engine.set_meta("boot", "load" if load else "new")
	get_tree().paused = false
	get_tree().reload_current_scene()

# the story before a new game (opening.gd): the tree is paused under it, so the player is frozen, no window key works and there is no save;
# it ends in _begin()
func _start_opening() -> void:
	_set_menu("")
	get_tree().paused = true
	hud_node.visible = false
	opening = Opening.new()
	opening.main = self
	add_child(opening)

# the story has landed: the world is the player's to see, but not yet to play (arrival.gd ends in arrived())
func start_arrival() -> void:
	_set_menu("")
	arrival = Arrival.new()
	arrival.main = self
	add_child(arrival)

# the end of every new game's story, skipped or not: control, the cheat skill in the feed, and the first quest
func arrived() -> void:
	_begin()
	if Cheats.has(player.cheat):
		player.system("Cheat skill: %s. %s" % [Cheats.info(player.cheat).name, Cheats.info(player.cheat).effect])
	Quests.accept(player, "tut_status")

func pause() -> void:
	if arrival != null or guild_node.scene_on():
		return
	Engine.time_scale = 1.0                              # never pause in the middle of a hit-stop
	player.stop_left = 0.0
	player.slow_left = 0.0
	if started and menu.current == "":
		_set_menu("pause")

func resume() -> void:
	_set_menu("")
	_capture()

func quit_to_title() -> void:
	Engine.set_meta("boot", "title")
	get_tree().paused = false
	get_tree().reload_current_scene()

# Exit really closes the game: the desktop build quits; in a browser a page can only close a tab that a script opened,
# so it tries, and otherwise stops the game and leaves a short note in the page.
func exit_game() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""
			window.__gameBlock = false;
			try { window.close(); } catch (e) {}
			setTimeout(function () {
				document.body.innerHTML = '<div style="position:fixed;inset:0;display:flex;align-items:center;justify-content:center;background:#0b1530;color:#dbe8ff;font:600 22px sans-serif;text-align:center">The game is closed.<br>You can close this tab now.</div>';
			}, 150);
		""")
	get_tree().quit()

# Browser shortcuts (Ctrl+B, Ctrl+S, Ctrl+F, F5, Tab...) are blocked while playing and allowed in the menus. Browsers never
# let a page block Ctrl+W, Ctrl+T or Ctrl+N in a normal window, so leaving mid-game asks "Leave site?" first, and in
# fullscreen the Keyboard Lock API (Chrome, Edge) takes those keys too (see settings.gd set_fullscreen).
func _install_key_guard() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""
		if (!window.__gameKeyGuard) {
			window.__gameKeyGuard = true;
			window.__gameBlock = false;
			var block = ['Tab', 'F1', 'F3', 'F5', 'F6', 'F7', 'F10', 'F12', 'Backspace', ' '];
			window.addEventListener('keydown', function (e) {
				if (!window.__gameBlock) return;
				if (e.ctrlKey || e.metaKey || e.altKey || block.indexOf(e.key) >= 0) e.preventDefault();
			}, true);
			window.addEventListener('beforeunload', function (e) {
				if (window.__gameBlock) { e.preventDefault(); e.returnValue = ''; return ''; }
			});
		}
	""")

func _block_keys(on: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__gameBlock = %s;" % ("true" if on else "false"))

# ?at=x,y,z,yaw,pitch in the page address puts the player there (for checking views)
func _debug_at() -> void:
	if not OS.has_feature("web"):
		return
	var q := str(JavaScriptBridge.eval("location.search"))
	var i := q.find("at=")
	if i < 0:
		return
	var v := q.substr(i + 3).split("&")[0].split(",")
	if v.size() < 3:
		return
	player.global_position = Vector3(v[0].to_float(), v[1].to_float(), v[2].to_float())
	player.prev_pos = player.global_position
	player.cur_pos = player.global_position
	if v.size() > 3: player.yaw = deg_to_rad(v[3].to_float())
	if v.size() > 4: player.pitch = deg_to_rad(v[4].to_float())
	var wi := q.find("watch=")
	if wi >= 0:
		cam_node.watch = people_list[clampi(q.substr(wi + 6).split("&")[0].to_int(), 0, people_list.size() - 1)]
	if q.find("close=1") >= 0:
		cam_node.close = 1.1
	if q.find("shot=1") >= 0:
		hud_node.shot = true
	if q.find("turn=1") >= 0:                        # face the camera, for looking at the character
		rig_node.started = true
		rig_node.face = player.yaw + PI
		var ri := q.find("rot=")
		if ri >= 0:
			rig_node.face += deg_to_rad(q.substr(ri + 4).split("&")[0].to_float())

var res_scale := 1.0
var fps_t := 0.0
var fps_low := 0
var fps_high := 0
var res_check := 0                                  # seconds until the last reduction is judged
var res_prev := 1.0
var res_fps0 := 0.0
var res_wait := 0

const Monster := preload("res://scripts/monster.gd")
const ZoneCamps := preload("res://scripts/zonecamps.gd")
const Quests := preload("res://scripts/quests.gd")
const Pointer := preload("res://scripts/pointer.gd")
# monster camps (world.gd CAMPS): slimes by the fields, wolves at the forest edge, goblins, skeletons and bats round the ruins and the
# cave, the yeti alone in the southern meadow. None inside the town wall.
var camps: Array = []
var zones_node: Node                                # zonecamps.gd (MX.2 stage B)
var camp_t := 0.0
var cave_close_pending := false
var cave_chk := 0.0
var examiner_node: Node3D                           # examiner.gd
var escort_node: Node3D                             # escort.gd (M4.5b)
var clues_node: Node3D                              # clues.gd (M4.5b)
var foe_mobs := {}                                  # quest id -> the monsters made for it: a wanted camp's, and an investigation's culprits (M4.5b)
var foe_wait := false                               # a spawn is due but a building is shown: it waits for the street
var bully_node: Node                                # bully.gd: Brann the Boulder's challenge and brawl (M4.4b)
var class_node: Node3D                              # classfolk.gd (M4.8a)
var spar_node: Node                                 # spar.gd: Corwin's spar (M4.8a)
var range_node: Node                                # range.gd: Wren's range (M4.8b)

# a fight in the street that shuts the doors (Brann's brawl, Corwin's spar)
func brawling() -> bool:
	return bully_node.state != "" or spar_node.state != ""
var den_open := false                               # the den's camps have been filled (goblin scouts done)
var cave_rev := -1                                  # player.quest_rev when the cave's gate was last set
var ambusher: CharacterBody3D                       # the tutorial's slime (M4.6d), only while it is after you
var tut_tick := 0.0
var full_t := 0.0                                   # seconds at full HP with the potion step open
var bounty_mobs := {}                               # quest id -> its named monster (a taken bounty's, or the D-rank exam's beast): M4.5a
var bounty_wait := false                            # a spawn is due but a building is shown: it waits for the street
var was_captured := false
func _spawn_monsters() -> void:
	zones_node = ZoneCamps.new()                          # the new land's camps and packs (they fill as you come near)
	zones_node.main = self
	add_child(zones_node)
	for def in World.CAMPS:
		if ZoneCamps.is_zone(def):
			for k in def[6].mix:
				Monster.warm(str(k))
	for i in World.CAMPS.size():
		camps.append({"def": World.CAMPS[i], "alive": []})
		_fill_camp(i, true)

# whether a camp may have monsters: its gate (world.gd CAMPS, fifth entry) is "cave" (while the cave is open), "den" (once the goblin scouts are done:
# the den is on the map by then) or none
func _camp_open(def: Array) -> bool:
	match str(def[4]) if def.size() > 4 else "":
		"cave":
			return level_node.cave_open
		"den":
			return Quests.times_done(player.quests, "goblin_scouts") > 0
	return true

func _fill_camp(i: int, initial: bool) -> void:
	var c: Dictionary = camps[i]
	var def: Array = c.def
	if ZoneCamps.is_zone(def):
		zones_node.fill(c)
		return
	if not _camp_open(def):
		return
	c.alive = c.alive.filter(func(m): return is_instance_valid(m) and m.alive() and not m.tamed)     # a tamed one is the player's: its camp fills as if it had died
	var cc: Vector2 = def[1]
	if not initial and Vector2(player.global_position.x, player.global_position.z).distance_to(cc) < 35.0:
		return                                             # never respawn in plain sight
	while c.alive.size() < def[2]:
		var m: CharacterBody3D = Monster.new()
		add_child(m)
		var a := randf() * TAU
		var ring: Vector2 = def[5] if def.size() > 5 else Vector2(0.0, 6.0)
		var q := cc + Vector2(cos(a), sin(a)) * randf_range(ring.x, ring.y)
		var gy: float = float(def[3]) if def.size() > 3 and def[3] != null else World.height(q.x, q.y)       # a cave camp stands on the cave floor
		m.setup(def[0], Vector3(q.x, gy + 0.2, q.y), randi())
		m.player = player
		c.alive.append(m)

# the cave is open while Squeaks in the Cave is taken or done (derived from the quests: nothing is saved); opening fills its camps
func _sync_cave() -> void:
	var open: bool = Quests.is_active(player.quests, "cave_rats") or Quests.times_done(player.quests, "cave_rats") > 0
	var was: bool = level_node.cave_open
	if not open and was and _in_cave():     # dropped from inside: the gate waits until the player is out
		cave_close_pending = true
		return
	cave_close_pending = false
	level_node.set_cave_open(open)
	if open and not was:
		for i in camps.size():
			if (camps[i].def as Array).size() > 4 and str(camps[i].def[4]) == "cave":
				_fill_camp(i, true)

# the den's camps fill once, when the goblin scouts are done (derived from the quests: nothing is saved); later they respawn like any camp
func _sync_den() -> void:
	var open: bool = Quests.times_done(player.quests, "goblin_scouts") > 0
	if open and not den_open:
		for i in camps.size():
			if (camps[i].def as Array).size() > 4 and str(camps[i].def[4]) == "den":
				_fill_camp(i, true)
	den_open = open

# the named monster of a taken bounty (or the D exam) stands at its site while the contract is taken and not yet won (derived from the quests: nothing is
# saved, so a reload brings it back once); it is removed when the contract ends or is dropped, and never comes back after its kill (the quest is ready then)
func _sync_bounties() -> void:
	var q: Dictionary = player.quests
	for id in bounty_mobs.keys():
		var m = bounty_mobs[id]
		if Quests.is_active(q, str(id)) and is_instance_valid(m):
			continue
		if is_instance_valid(m) and m.alive() and not m.tamed:
			if player.lock_target == m:
				player.lock_target = null
			if player.get("aim_mon") == m:
				player.aim_mon = null
			m.queue_free()
		bounty_mobs.erase(id)
	bounty_wait = false
	for id in q.active:
		var d: Dictionary = Quests.def(str(id))
		if not d.has("spawn") or bounty_mobs.has(id) or Quests.ready(q, str(id)):
			continue
		if interior_node.inside != "":                 # nothing may appear in the hidden world: try again on the street
			bounty_wait = true
			continue
		var at: Vector2 = d.spawn.at
		var m: CharacterBody3D = Monster.new()
		add_child(m)
		m.setup(str(d.spawn.kind), Vector3(at.x, World.height(at.x, at.y) + 0.2, at.y), randi())
		m.contract_foe = true
		m.player = player
		bounty_mobs[str(id)] = m

# The monsters of a taken wanted contract (its hideout: the leaders who have not yielded and the bandits not yet beaten) and of an investigation's culprits (once the
# last clue is read) stand there while the contract is taken (derived from the quests, nothing saved: a reload makes only what is still owed). They are made once per
# contract and never again, and removed when the contract ends or is dropped.
func _sync_foes() -> void:
	var q: Dictionary = player.quests
	for key in foe_mobs.keys():
		var id := str(key).get_slice(":", 0)
		if Quests.is_active(q, id):
			continue
		for m in foe_mobs[key]:
			if is_instance_valid(m) and m.alive() and not m.tamed:
				if player.lock_target == m:
					player.lock_target = null
				if player.get("aim_mon") == m:
					player.aim_mon = null
				m.queue_free()
		foe_mobs.erase(key)
	foe_wait = false
	for id in q.active:
		var d: Dictionary = Quests.def(str(id))
		if d.has("wanted") and not foe_mobs.has(str(id) + ":wanted"):
			var w: Dictionary = d.wanted
			var leaders: Array = (w.leaders as Array).slice(Quests.progress(q, str(id), int(w.leader_obj)))
			var bandits: int = int(w.bandits) - Quests.progress(q, str(id), int(w.bandit_obj))
			if leaders.is_empty() and bandits <= 0:
				foe_mobs[str(id) + ":wanted"] = []
				continue
			if interior_node.inside != "":
				foe_wait = true
				continue
			var made: Array = []
			for kind in leaders:
				made.append(_foe_at(str(kind), w.at, made.size()))
			for i in maxi(bandits, 0):
				made.append(_foe_at("bandit", w.at, made.size()))
			foe_mobs[str(id) + ":wanted"] = made
		if d.has("culprit") and not foe_mobs.has(str(id) + ":culprit"):
			var c: Dictionary = d.culprit
			var clue_ok := true                                    # every clue read (the objectives before the culprits')
			for i in int(c.obj):
				clue_ok = clue_ok and Quests.progress(q, str(id), i) >= Quests.goal(Quests.objectives(str(id))[i])
			var left: int = int(c.n) - Quests.progress(q, str(id), int(c.obj))
			if not clue_ok:
				continue
			if left <= 0:
				foe_mobs[str(id) + ":culprit"] = []
				continue
			if interior_node.inside != "":
				foe_wait = true
				continue
			var made: Array = []
			for i in left:
				var m := _foe_at(str(c.kind), c.at, i + 2)
				m.qkind = "culprit"
				m.aggro = true
				m.state = "chase"
				made.append(m)
			foe_mobs[str(id) + ":culprit"] = made

# a monster of `kind` on the ring round `at` (the n-th of its group)
func _foe_at(kind: String, at: Vector2, n: int) -> CharacterBody3D:
	var a := float(n) * 2.4 + randf() * 0.6
	var q := at + Vector2(cos(a), sin(a)) * (2.5 + float(n % 3) * 0.9)
	var m: CharacterBody3D = Monster.new()
	add_child(m)
	m.setup(kind, Vector3(q.x, World.height(q.x, q.y) + 0.2, q.y), randi())
	m.player = player
	m.contract_foe = true
	return m

# The tutorial's slime ambush (M4.6d): it comes behind you as you pick the second herb of the job, hurts once, and waits for you to kill
# it. Dying, going far or losing it puts it away (the next herb brings it back). Nothing of it is saved.
const AMBUSH_HERBS := 2
const AMBUSH_AREA := 40.0                            # metres from the herb meadow: further and the slime is gone
const AMBUSH_LOST := 20.0
const FULL_WAIT := 4.0                               # full HP at the potion step: it passes on its own after this

func _herb_picked() -> void:
	if Quests.tutorial_step(player.quests) != "ambush" or is_instance_valid(ambusher) or player.inv.count_all(Farm.HERB) < AMBUSH_HERBS:
		return
	var back := Basis(Vector3.UP, player.yaw) * Vector3.BACK
	var at: Vector3 = player.global_position + back * 3.5
	for a in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var p: Vector3 = player.global_position + back.rotated(Vector3.UP, a) * 3.5
		p.y = floor_y(p.x, p.z, player.global_position.y)
		if _room_at(p):
			at = p
			break
	at.y = floor_y(at.x, at.z, player.global_position.y)
	ambusher = Monster.new()
	add_child(ambusher)
	ambusher.setup("slime", at + Vector3.UP * 0.2, randi())
	ambusher.player = player
	ambusher.contract_foe = true                     # not to be tamed
	ambusher.cheap = true
	ambusher.anger()
	ambusher.yaw = atan2(-back.x, -back.z)
	Quests.live["tut_job"] = {"ambush": true, "hit": false}
	player.quest_rev += 1
	player.system("Ambush!")
	# the herbs just picked may have taken the quick-use key (loot.gd): the potion is what it is for now
	if (player.quick == "" or player.quick == Farm.HERB) and player.inv.count_all("potion_hp") > 0:
		player.quick = "potion_hp"
		player.system("Healing potion is on the quick-use key (%s)" % Settings.key_name("quick").to_upper())

func _tut_step(dt: float) -> void:
	var step := Quests.tutorial_step(player.quests)
	if is_instance_valid(ambusher):
		if not ambusher.alive():                     # beaten, by whatever: the step is done
			ambusher = null
			_ambush_over()
			Quests.flag(player, "ambush")
		else:
			var g: Vector3 = player.global_position
			if step != "ambush" or player.dead_t >= 0.0 or interior_node.inside != "" or Vector2(g.x, g.z).distance_to(Farm.CENTRE) > AMBUSH_AREA \
					or ambusher.state == "return" or ambusher.global_position.distance_to(g) > AMBUSH_LOST:
				if player.lock_target == ambusher:
					player.lock_target = null
				if player.get("aim_mon") == ambusher:
					player.aim_mon = null
				ambusher.queue_free()
				ambusher = null
				_ambush_over()
			elif Quests.live.has("tut_job") and ambusher.stats.hp < ambusher.stats.max_hp():
				Quests.live["tut_job"]["hit"] = true
	elif Quests.live.has("tut_job"):
		_ambush_over()
	if step == "potion" and player.dead_t < 0.0 and player.stats.hp >= player.stats.max_hp() - 0.5:
		full_t += dt
		if full_t >= FULL_WAIT:
			Quests.flag(player, "potion")
	else:
		full_t = 0.0

func _ambush_over() -> void:
	Quests.live.erase("tut_job")
	player.quest_rev += 1

# the passage or chamber (under the hill, not on top of it)
func _in_cave() -> bool:
	var g: Vector3 = player.global_position
	return g.x > 187.0 and g.x < 219.0 and g.z > -38.0 and g.z < -14.0 and g.y < 11.0

func _process(dt: float) -> void:
	if cave_close_pending:
		cave_chk -= dt
		if cave_chk <= 0.0:
			cave_chk = 0.3
			if not _in_cave():
				_sync_cave()
	var cap := Pointer.mode() == Input.MOUSE_MODE_CAPTURED
	if was_captured and not cap and not hud_node.ui_open():   # the browser released the pointer (its Esc): pause
		pause()
	was_captured = cap
	if player.quest_rev != cave_rev:
		cave_rev = player.quest_rev
		_sync_cave()
		_sync_den()
		_sync_bounties()
		_sync_foes()
	elif bounty_wait and interior_node.inside == "":
		_sync_bounties()
	elif foe_wait and interior_node.inside == "":
		_sync_foes()
	tut_tick += dt
	if tut_tick >= 0.2:
		_tut_step(tut_tick)
		tut_tick = 0.0
	camp_t -= dt
	if camp_t <= 0.0:
		camp_t = 20.0
		for i in camps.size():
			_fill_camp(i, false)
	var hs: float = player.hspeed()
	post.set_shader_parameter("speed", clampf((hs - 10.5) / 9.0, 0.0, 1.0))
	# adaptive resolution: if frames come in slow, render the 3D a little smaller (the HUD stays sharp); creep back up when there is room.
	# Each reduction is checked three seconds later: if the frame rate did not improve by 10%, the card is not what limits it (the processor is), the
	# step is undone and not tried again for 90 s.
	fps_t += dt
	if not Settings.auto_res:
		return
	if res_scale > res_cap:
		res_scale = res_cap
		get_viewport().scaling_3d_scale = res_scale
	if fps_t >= 1.0:
		fps_t = 0.0
		var fps := Engine.get_frames_per_second()
		if res_check > 0:
			res_check -= 1
			if res_check == 0 and fps < res_fps0 * 1.1:
				res_scale = res_prev
				res_wait = 90
				get_viewport().scaling_3d_scale = res_scale
			return
		res_wait = maxi(res_wait - 1, 0)
		fps_low = fps_low + 1 if fps < 50.0 else 0
		fps_high = fps_high + 1 if fps > 58.0 else 0
		if fps_low >= 2 and res_scale > 0.7 and res_wait == 0:
			res_prev = res_scale
			res_fps0 = fps
			res_scale = maxf(res_scale - 0.15, 0.7)
			res_check = 3
			fps_low = 0
			get_viewport().scaling_3d_scale = res_scale
		elif fps_high >= 5 and res_scale < res_cap:
			res_scale = minf(res_scale + 0.05, res_cap)
			fps_high = 0
			get_viewport().scaling_3d_scale = res_scale

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and Pointer.mode() != Input.MOUSE_MODE_CAPTURED and not (hud_node and hud_node.ui_open()):
		if not Engine.has_meta("no_capture"):
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)
		if hud_node and not hud_node.playing:
			player.click_grace = 0.3                # the click that starts play is not an attack
			hud_node.playing = true                 # hide the card even if the browser refuses pointer lock
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		if hud_node.ui_open():
			return
		pause()

func _inputs() -> void:
	var map := {
		"fwd": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "crouch": [KEY_C], "view": [KEY_B], "bow_strike": [KEY_V], "respawn": [KEY_F9],
		"attack": [KEY_F], "attack_m": [-MOUSE_BUTTON_LEFT], "block": [KEY_G], "block_m": [-MOUSE_BUTTON_RIGHT], "dodge": [KEY_R], "lockon": [KEY_Q], "status": [KEY_TAB], "map": [KEY_M], "bag": [KEY_I], "quick": [KEY_H], "quests": [KEY_J], "friends": [KEY_K], "debug": [KEY_F7], "interact": [KEY_E], "art1": [KEY_1], "art2": [KEY_2], "art3": [KEY_3], "art4": [KEY_4], "art5": [KEY_5], "art6": [KEY_6], "art7": [KEY_7], "art8": [KEY_8], "art9": [KEY_9],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in map[action]:
			if k < 0:                                  # negative: a mouse button
				var mb := InputEventMouseButton.new()
				mb.button_index = -k
				InputMap.action_add_event(action, mb)
				continue
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.64, 0.86)
	env.ambient_light_energy = 0.32
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.74, 0.8, 0.96)
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 0.74
	sun.shadow_enabled = false                        # the owner wants no cast shadows, at any quality
	add_child(sun)
	self.sun = sun
