extends RefCounted
# Player settings, kept in user://settings.cfg (on the web Godot stores user:// in the browser's IndexedDB):
# key bindings, mouse sensitivity, volumes, graphics quality, fullscreen. Applied at start and whenever the options change.

const PATH := "user://settings.cfg"
# rebindable actions: [action, label, default key]; mouse buttons (attack_m, block_m) and arrow-key alternates stay fixed
const ACTIONS := [
	["fwd", "Move forward", KEY_W], ["back", "Move back", KEY_S], ["left", "Move left", KEY_A], ["right", "Move right", KEY_D],
	["jump", "Jump / climb", KEY_SPACE], ["sprint", "Sprint", KEY_SHIFT], ["crouch", "Slide / crouch", KEY_C],
	["attack", "Attack (also left click)", KEY_F], ["block", "Block (also right click)", KEY_G], ["dodge", "Dodge roll", KEY_R],
	["lockon", "Lock on", KEY_Q], ["status", "Status window", KEY_TAB], ["view", "Camera view", KEY_V], ["help", "Controls box", KEY_H],
	["respawn", "Respawn", KEY_F9],
]
const QUALITY := ["Low", "Medium", "High"]

static var keys := {}            # action -> physical keycode
static var sens := 1.0           # mouse sensitivity multiplier
static var master := 0.8
static var effects := 0.9
static var mute := false
static var quality := 2          # index into QUALITY
static var fullscreen := false
static var auto_res := true      # adaptive render scale

static func defaults() -> void:
	keys.clear()
	for a in ACTIONS:
		keys[a[0]] = a[2]
	sens = 1.0
	master = 0.8
	effects = 0.9
	mute = false
	quality = 2
	fullscreen = false
	auto_res = true

static func load_file() -> void:
	defaults()
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for a in ACTIONS:
		keys[a[0]] = int(cf.get_value("keys", a[0], a[2]))
	sens = float(cf.get_value("controls", "sens", sens))
	master = float(cf.get_value("sound", "master", master))
	effects = float(cf.get_value("sound", "effects", effects))
	mute = bool(cf.get_value("sound", "mute", mute))
	quality = clampi(int(cf.get_value("graphics", "quality", quality)), 0, 2)
	fullscreen = bool(cf.get_value("graphics", "fullscreen", fullscreen))
	auto_res = bool(cf.get_value("graphics", "auto_res", auto_res))

static func save_file() -> void:
	var cf := ConfigFile.new()
	for a in keys:
		cf.set_value("keys", a, keys[a])
	cf.set_value("controls", "sens", sens)
	cf.set_value("sound", "master", master)
	cf.set_value("sound", "effects", effects)
	cf.set_value("sound", "mute", mute)
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "fullscreen", fullscreen)
	cf.set_value("graphics", "auto_res", auto_res)
	cf.save(PATH)

# the action's main key is the first key event in its InputMap entry: replace it, keep any others (arrows) and mouse buttons
static func apply_keys() -> void:
	for a in keys:
		if not InputMap.has_action(a):
			continue
		var first: InputEventKey = null
		for e in InputMap.action_get_events(a):
			if e is InputEventKey:
				first = e
				break
		if first:
			InputMap.action_erase_event(a, first)
		var k := InputEventKey.new()
		k.physical_keycode = keys[a]
		var rest := InputMap.action_get_events(a)
		InputMap.action_erase_events(a)
		InputMap.action_add_event(a, k)
		for e in rest:
			InputMap.action_add_event(a, e)

static func key_name(action: String) -> String:
	return OS.get_keycode_string(keys.get(action, KEY_NONE)) if keys.has(action) else "?"

# a key already used by another action, or ""
static func clash(action: String, code: int) -> String:
	for a in keys:
		if a != action and keys[a] == code:
			return a
	return ""

static func apply_audio() -> void:
	var fx := AudioServer.get_bus_index("Effects")
	if fx < 0:
		AudioServer.add_bus()
		fx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(fx, "Effects")
		AudioServer.set_bus_send(fx, "Master")
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master, 0.0001)))
	AudioServer.set_bus_mute(0, mute or master <= 0.001)
	AudioServer.set_bus_volume_db(fx, linear_to_db(maxf(effects, 0.0001)))
	AudioServer.set_bus_mute(fx, effects <= 0.001)

# quality: Low = no shadows, no MSAA, no grass, render scale up to 75%; Medium = one shadow split, no MSAA, shorter grass;
# High = everything (the default look)
static func apply_graphics(main: Node) -> void:
	var vp: Viewport = main.get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED
	if main.get("sun"):
		var sun: DirectionalLight3D = main.sun
		sun.shadow_enabled = quality > 0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 60.0 if quality == 2 else 40.0
	if main.get("level_node") and main.level_node.has_method("set_detail"):
		main.level_node.set_detail(quality)
	main.set("res_cap", 0.75 if quality == 0 else 1.0)
	if not auto_res:
		vp.scaling_3d_scale = main.get("res_cap") if main.get("res_cap") else 1.0
	if main.get("player"):
		main.player.sens = 0.0024 * sens

static func set_fullscreen(on: bool) -> void:
	if OS.has_feature("web"):
		# the page's own fullscreen, plus the Keyboard Lock API (Chrome, Edge): in fullscreen even Ctrl+W and Ctrl+T reach the game
		if on:
			JavaScriptBridge.eval("if (!document.fullscreenElement) { document.documentElement.requestFullscreen().then(function(){ if (navigator.keyboard && navigator.keyboard.lock) navigator.keyboard.lock(); }).catch(function(){}); }")
		else:
			JavaScriptBridge.eval("if (navigator.keyboard && navigator.keyboard.unlock) navigator.keyboard.unlock(); if (document.fullscreenElement) document.exitFullscreen();")
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
