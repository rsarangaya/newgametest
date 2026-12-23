extends RefCounted
# Player settings, kept in user://settings.cfg (on the web Godot stores user:// in the browser's IndexedDB):
# key bindings, mouse sensitivity, volumes, graphics quality, fullscreen. Applied at start and whenever the options change.

static var PATH: String = _path("settings.cfg")
# rebindable actions: [action, label, default key]; mouse buttons (attack_m, block_m) and arrow-key alternates stay fixed
const ACTIONS := [
	["fwd", "Move forward", KEY_W], ["back", "Move back", KEY_S], ["left", "Move left", KEY_A], ["right", "Move right", KEY_D],
	["jump", "Jump / climb", KEY_SPACE], ["sprint", "Sprint", KEY_SHIFT], ["crouch", "Slide / crouch", KEY_C],
	["attack", "Attack (also left click)", KEY_F], ["block", "Block (also right click)", KEY_G], ["dodge", "Dodge roll", KEY_R],
	["lockon", "Lock on", KEY_Q], ["status", "Status window", KEY_TAB], ["view", "Camera view", KEY_B], ["bow_strike", "Bow strike (archers)", KEY_V],
	["interact", "Talk / use", KEY_E], ["art1", "Art 1", KEY_1], ["art2", "Art 2", KEY_2], ["art3", "Art 3", KEY_3],
	["art4", "Art 4", KEY_4], ["art5", "Art 5", KEY_5], ["art6", "Art 6", KEY_6], ["art7", "Art 7", KEY_7], ["art8", "Art 8", KEY_8], ["art9", "Art 9", KEY_9],
	["respawn", "Respawn", KEY_F9], ["map", "Map", KEY_M], ["bag", "Bag and Item Box", KEY_I], ["quick", "Quick-use item", KEY_H], ["quests", "Quest log", KEY_J],
	["debug", "Debug panel", KEY_F7],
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
static var high_gpu := true      # prefer the high-performance graphics card where there is a choice
static var show_headgear := true   # hoods, caps and helmets show on the character (off: the hair shows, the gear still counts)
static var quality_chosen := false   # the player picked a quality in Options (otherwise it follows the device: see auto_quality)
static var debug := false         # debug mode: the F7 panel, the DEBUG mark and the cheats (off for normal play; kept here, never in the save)

static func defaults() -> void:
	keys.clear()
	for a in ACTIONS:
		keys[a[0]] = a[2]
	sens = 1.0
	master = 0.8
	effects = 0.9
	mute = false
	quality = auto_quality()
	quality_chosen = false
	fullscreen = false
	auto_res = true
	high_gpu = true
	show_headgear = true
	debug = false

static func load_file() -> void:
	defaults()
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for a in ACTIONS:
		keys[a[0]] = int(cf.get_value("keys", a[0], a[2]))
	_migrate_v(cf)
	_migrate_map(cf)
	_migrate_free(cf, "bag", [KEY_O, KEY_U, KEY_N, KEY_K, KEY_L, KEY_P])
	_migrate_free(cf, "quick", [KEY_Y, KEY_T, KEY_J, KEY_U, KEY_X, KEY_Z])
	_migrate_free(cf, "quests", [KEY_O, KEY_U, KEY_N, KEY_K, KEY_L, KEY_P])
	_migrate_free(cf, "debug", [KEY_F6, KEY_F10, KEY_F4, KEY_F3])
	debug = bool(cf.get_value("game", "debug", false))
	sens = float(cf.get_value("controls", "sens", sens))
	master = float(cf.get_value("sound", "master", master))
	effects = float(cf.get_value("sound", "effects", effects))
	mute = bool(cf.get_value("sound", "mute", mute))
	quality_chosen = bool(cf.get_value("graphics", "quality_chosen", false))
	if quality_chosen:
		quality = clampi(int(cf.get_value("graphics", "quality", quality)), 0, 2)
	fullscreen = bool(cf.get_value("graphics", "fullscreen", fullscreen))
	auto_res = bool(cf.get_value("graphics", "auto_res", auto_res))
	high_gpu = bool(cf.get_value("graphics", "high_gpu", high_gpu))
	show_headgear = bool(cf.get_value("graphics", "show_headgear", show_headgear))

# Camera view used to be V, which is now the archer's bow strike. A settings file from before has no bow_strike key: move the
# view to B (or the strike to a free key when V was bound to something else) so two actions never share V.
static func _migrate_v(cf: ConfigFile) -> void:
	if cf.has_section_key("keys", "bow_strike"):
		return
	if int(keys.get("view", KEY_B)) == KEY_V:
		keys["view"] = KEY_B
	for a in keys:                                          # whatever else took B or V by hand: the strike gives way
		if a != "bow_strike" and keys[a] == KEY_V:
			for k in [KEY_B, KEY_N, KEY_M, KEY_Z, KEY_X]:
				if clash("bow_strike", k) == "":
					keys["bow_strike"] = k
					break
			break
	if clash("view", keys["view"]) != "":                  # the view's B was already taken: it moves on
		for k in [KEY_N, KEY_M, KEY_Z, KEY_X, KEY_J]:
			if clash("view", k) == "":
				keys["view"] = k
				break

# The map key (M) is new: a settings file from before has no "map" entry. If the player had put another action on M, the map takes a free key.
static func _migrate_map(cf: ConfigFile) -> void:
	if cf.has_section_key("keys", "map") or clash("map", keys["map"]) == "":
		return
	for k in [KEY_N, KEY_K, KEY_L, KEY_Z, KEY_X, KEY_COMMA, KEY_PERIOD]:
		if clash("map", k) == "":
			keys["map"] = k
			return

# The bag (I) and the quick-use item (H) are new: a settings file from before has no entry for them. If the player had put another
# action on that key, the new action takes a free one instead.
static func _migrate_free(cf: ConfigFile, action: String, spare: Array) -> void:
	if cf.has_section_key("keys", action) or clash(action, keys[action]) == "":
		return
	for k in spare:
		if clash(action, k) == "":
			keys[action] = k
			return

static func save_file() -> void:
	var cf := ConfigFile.new()
	for a in keys:
		cf.set_value("keys", a, keys[a])
	cf.set_value("controls", "sens", sens)
	cf.set_value("sound", "master", master)
	cf.set_value("sound", "effects", effects)
	cf.set_value("sound", "mute", mute)
	cf.set_value("graphics", "quality", quality)
	cf.set_value("graphics", "quality_chosen", quality_chosen)
	cf.set_value("graphics", "fullscreen", fullscreen)
	cf.set_value("graphics", "auto_res", auto_res)
	cf.set_value("graphics", "high_gpu", high_gpu)
	cf.set_value("graphics", "show_headgear", show_headgear)
	cf.set_value("game", "debug", debug)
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

# quality: Low = no shadows, no MSAA, no grass, no scenery outlines, fewer far trees; Medium = one shadow split, no MSAA, shorter grass;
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
	main.set("res_cap", 1.0)                           # full sharpness on every preset: the scene is bound by triangles, not pixels, so a smaller picture only blurs the HUD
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

# --- graphics card ---
# Asking for the high-performance GPU where a machine has two (a laptop's integrated + dedicated card):
# - Web: export_presets.cfg's head include makes Godot's WebGL context ask for powerPreference 'high-performance' unless
#   localStorage 'isekai_gpu' is 'default'; this setting writes that flag (it applies from the next page load).
# - Windows: Godot's executable already exports NvOptimusEnablement / AmdPowerXpressRequestHighPerformance. On top, the game
#   sets Windows' own per-app preference for itself (Settings > System > Display > Graphics: 'High performance'), in
#   HKCU\Software\Microsoft\DirectX\UserGpuPreferences; it applies from the next launch. Turning the option off removes it.
const GPU_KEY := "HKCU\\Software\\Microsoft\\DirectX\\UserGpuPreferences"

static func apply_gpu_preference() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try { localStorage.setItem('isekai_gpu', '%s'); } catch (e) {}" % ("high" if high_gpu else "default"))
		return
	if OS.get_name() != "Windows" or OS.has_feature("editor"):
		return                               # the editor is not the game: leave its GPU choice alone
	var exe := OS.get_executable_path().replace("/", "\\")
	var out := []
	OS.execute("reg", ["query", GPU_KEY, "/v", exe], out, true)
	var has := "GpuPreference=2" in "".join(out)
	if high_gpu and not has:
		OS.execute("reg", ["add", GPU_KEY, "/v", exe, "/t", "REG_SZ", "/d", "GpuPreference=2;", "/f"], [], true)
	elif not high_gpu and has:
		OS.execute("reg", ["delete", GPU_KEY, "/v", exe, "/f"], [], true)

# the graphics card the game is drawing with (on the web the browser may only give a generic name)
static func gpu_name() -> String:
	if OS.has_feature("web"):
		# the real card behind the browser's WebGL (e.g. "ANGLE (Intel, Intel(R) UHD Graphics (0x...) Direct3D11 ...)")
		var r := str(JavaScriptBridge.eval("""
			(function () {
				try {
					var gl = document.createElement('canvas').getContext('webgl2');
					var d = gl && gl.getExtension('WEBGL_debug_renderer_info');
					return d ? gl.getParameter(d.UNMASKED_RENDERER_WEBGL) : '';
				} catch (e) { return ''; }
			})()
		"""))
		if r.begins_with("ANGLE (") and r.get_slice_count(",") > 1:
			r = r.get_slice(",", 1).strip_edges().split(" (0x")[0].split(" Direct3D")[0]
		if r != "":
			return r
	var n := RenderingServer.get_video_adapter_name()
	var v := RenderingServer.get_video_adapter_vendor()
	return n if n != "" else v

# the starting quality until the player picks one: native = High; the web (WebGL, one thread) = Medium, or Low when the browser
# draws on integrated graphics (e.g. Intel UHD, which Chromium on Windows uses unless told otherwise)
static func auto_quality() -> int:
	if not OS.has_feature("web"):
		return 2
	return 0 if gpu_is_integrated(gpu_name()) else 1

# integrated graphics (a likely sign a faster card is sitting unused on a laptop)
static func gpu_is_integrated(name: String) -> bool:
	var s := name.to_lower()
	return s.contains("intel") or s.contains("uhd") or s.contains("iris") or (s.contains("radeon") and s.contains("graphics") and not s.contains(" rx"))

# A test run (godot -s res://tests/...) uses its own files under user://test/, so a test that is killed half-way
# can never touch the player's real save or settings.
static func _testing() -> bool:
	for a in OS.get_cmdline_args():
		if str(a).begins_with("res://tests/") or str(a).contains("/tests/"):
			return true
	return false

static func _path(file: String) -> String:
	if _testing():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
		return "user://test/" + file
	return "user://" + file
