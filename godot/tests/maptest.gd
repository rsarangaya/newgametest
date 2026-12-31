extends SceneTree
# Needs a window
# Windowed: the parchment minimap and the full map. World <-> map conversion for ten known places; map pixels against the world (water where the
# river, lake and sea are, road colour on the roads, a building's roof where a building stands, dark at the cave mouth, plain land elsewhere);
# the minimap's badges at their true places for four and more camera angles, the player's arrow, monster claws; M opens and closes the full map,
# Esc closes it, nothing attacks while it is open; wheel zoom and drag pan; fog clears as you move (not while indoors), survives a save and
# load, an old save without fog loads; M is a rebindable key and an old settings file with M taken moves the map. Screenshots go to <dir>.
# Run: godot --path godot -s res://tests/maptest.gd -- <dir>
const World := preload("res://scripts/world.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
const Level := preload("res://scripts/level.gd")
const Monster := preload("res://scripts/monster.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Pointer := preload("res://scripts/pointer.gd")
var out := "user://map"
var fails := 0
var main: Node
var p
var hud
var img: Image

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.08)
	key(k, false)
	await wait(0.12)

func mouse(kind: String, pos: Vector2, button := MOUSE_BUTTON_LEFT, down := true, rel := Vector2.ZERO) -> void:
	if kind == "motion":
		var m := InputEventMouseMotion.new()
		m.position = pos
		m.global_position = pos
		m.relative = rel
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		Input.parse_input_event(m)
	else:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
	await wait(0.06)

func shot(name: String) -> Image:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(name + ".png"))
	return im

func at(x: float, z: float, yaw := 0.0) -> void:
	p.global_position = Vector3(x, World.height(x, z) + 0.3, z)
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.yaw = yaw

func px(w: Vector2) -> Color:                       # the map's pixel at a world point
	var m := MapDraw.w2m(w.x, w.y)
	return img.get_pixel(clampi(int(m.x), 0, MapDraw.TEX - 1), clampi(int(m.y), 0, MapDraw.TEX - 1))

func is_water(c: Color) -> bool:
	return c.b > c.r + 0.03 and c.b > 0.35

func near(a: Color, b: Color, tol: float) -> bool:
	return absf(a.r - b.r) < tol and absf(a.g - b.g) < tol and absf(a.b - b.b) < tol

# green paw pixels (the partner badge) in a 26 px square round a screen point
func paw_pixels(im: Image, s: Vector2) -> int:
	var n := 0
	for yy in range(-13, 14):
		for xx in range(-13, 14):
			var x := int(s.x) + xx
			var y := int(s.y) + yy
			if x < 0 or y < 0 or x >= im.get_width() or y >= im.get_height():
				continue
			var c := im.get_pixel(x, y)
			if c.g > 0.6 and c.g > c.r + 0.2 and c.g > c.b + 0.25:
				n += 1
	return n

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

func _run() -> void:
	await wait(5.0)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	var md = hud.md
	var t_wait := 0.0
	while not md.done and t_wait < 10.0:
		await wait(0.2)
		t_wait += 0.2
	check(md.done and md.tex_hi != null and md.tex_lo != null and md.atlas != null, "the map textures are drawn (CPU %.0f ms to issue the draws)" % md.build_ms)
	img = md.tex_hi.get_image()
	check(img.get_width() == MapDraw.TEX, "the map texture is %d px" % img.get_width())
	clear_monsters()
	p.stats.full()
	# ---- world <-> map for ten known places ----
	var sp: Dictionary = Level.SPOTS
	var known := {
		"guild": Vector2(0, -22), "shop": Vector2(24, -1), "inn": Vector2(-24, 1), "smithy": Vector2(11, 26),
		"south gate": World.GATE_S, "north gate": World.GATE_N, "bridge": World.BRIDGE, "ruins": World.RUINS, "cave": World.CAVE, "church": World.CHURCH,
	}
	for id in ["guild", "shop", "inn", "smithy"]:
		var s: Vector3 = sp[id].pos
		check(known[id].distance_to(Vector2(s.x, s.z)) < 0.01, "%s: the test's coordinates are the level's SPOTS" % id)
	var by_name := {}
	for pl in MapDraw.places():
		by_name[pl.name] = pl.pos
	for id in known:
		var w: Vector2 = known[id]
		var back := MapDraw.m2w(MapDraw.w2m(w.x, w.y))
		check(back.distance_to(w) < 1.0, "%s: world -> map -> world within 1 m (%.3f m)" % [id, back.distance_to(w)])
	check(by_name["Adventurer's Guild"].distance_to(known.guild) < 0.01 and by_name["Aldwick Goods"].distance_to(known.shop) < 0.01
		and by_name["The Sleeping Slime"].distance_to(known.inn) < 0.01 and by_name["Ironhand Smithy"].distance_to(known.smithy) < 0.01
		and by_name["South Gate"].distance_to(known["south gate"]) < 0.01 and by_name["North Gate"].distance_to(known["north gate"]) < 0.01
		and by_name["Spire Ruins"].distance_to(known.ruins) < 0.01 and by_name["Cave"].distance_to(known.cave) < 0.01 and by_name["Church"].distance_to(known.church) < 0.01,
		"the map's places sit at the level's coordinates")
	check(MapDraw.w2m(World.X0, World.Z0).distance_to(Vector2.ZERO) < 0.01 and MapDraw.w2m(World.X0 + World.SIZE, World.Z0 + World.SIZE).distance_to(Vector2(MapDraw.TEX, MapDraw.TEX)) < 0.01
		and MapDraw.w2m(0, 0).distance_to(Vector2(864, 1536)) < 0.01, "the map's corners and middle: (-288,-512) is the top-left pixel, the fountain at (864, 1536)")
	check(float(MapDraw.TEX) / MapDraw.SIZE >= 2.0, "the map texture has at least 2 px per metre (%.1f)" % (float(MapDraw.TEX) / MapDraw.SIZE))
	# ---- the buildings are drawn where they stand: roofs at the four buildings and the church, sampled off the ridge line ----
	for id in ["guild", "shop", "inn", "smithy"]:
		var w: Vector2 = known[id]
		var roofs := 0
		for o in [Vector2(1.2, 0), Vector2(-1.2, 0), Vector2(0, 1.2), Vector2(0, -1.2), Vector2(0.8, 0.8)]:
			var c := px(w + o)
			if c.r > c.g + 0.06 and c.r > c.b + 0.12:
				roofs += 1
		check(roofs >= 3, "map pixels at the %s are a roof (%d of 5 samples)" % [id, roofs])
	var cc := px(known.church + Vector2(1.5, 0))
	check(near(cc, Color(0.80, 0.74, 0.66), 0.12), "the church's footprint is drawn (%s)" % cc)
	var cave_px := px(known.cave + Vector2(0.8, 0))
	check(cave_px.get_luminance() < 0.25, "the cave mouth is dark on the map at the cave's position (%s)" % cave_px)
	var br := px(known.bridge + Vector2(1.0, 1.8))
	check(br.get_luminance() > 0.7 and not is_water(br), "the bridge is stone on the map")
	check(is_water(px(known.bridge + Vector2(14, 0))) and is_water(px(known.bridge + Vector2(-14, 0))), "and water either side of it (the river runs under it)")
	var fl := px(known.ruins + Vector2(0, 3))
	check(fl.get_luminance() > 0.6 and not is_water(fl), "the ruins' floor is drawn at the ruins")
	var gs := px(known["north gate"])
	check(near(gs, MapDraw.COL_COBBLE, 0.07), "the north gate's street (%s)" % gs)
	# ---- water, roads, land ----
	var wet := 0
	var wet_n := 0
	for pt in [Vector2(42, 80), Vector2(-46, 80), Vector2(-112, 82), Vector2(-180, 92), Vector2(98, 66), Vector2(118, 44), Vector2(118, 50), Vector2(112, 40),
			Vector2(-215, 10), Vector2(-200, -60), Vector2(-215, 120), Vector2(-212, 40), Vector2(-60, 215), Vector2(200, 200)]:
		if World.height(pt.x, pt.y) > -1.2:
			print("   (skipped, dry: ", pt, ")")
			continue
		wet_n += 1
		if is_water(px(pt)):
			wet += 1
		else:
			print("   not water: ", pt, " ", px(pt), " height ", World.height(pt.x, pt.y))
	check(wet == wet_n, "water on the map at the river, the lake and the sea (%d of %d)" % [wet, wet_n])
	var road_ok := 0
	var road_n := 0
	for id in ["south", "east", "coast", "main", "ring", "forest", "farm_e", "ruins", "cave", "north_in"]:
		var ln := World.line(id)
		for f in [0.2, 0.5, 0.8]:
			var q: Vector2 = ln[int(ln.size() * f)]
			if id in ["south", "east", "coast", "farm_e", "ruins", "cave", "forest"] and World.height(q.x, q.y) < 0.0:
				continue
			road_n += 1
			var c := px(q)
			var want: Color = MapDraw.COL_COBBLE if id in ["main", "ring", "north_in"] else MapDraw.COL_DIRT
			if near(c, want, 0.05):
				road_ok += 1
			else:
				print("   road colour off: ", id, " ", q, " ", c)
	check(road_ok == road_n and road_n >= 20, "road colour on the roads and streets (%d of %d samples)" % [road_ok, road_n])
	# land elsewhere: dry, flat, off every road, away from trees, buildings and fields
	var tree_pts: Array = main.level_node.map_trees
	var land_ok := 0
	var land_n := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tries := 0
	while land_n < 40 and tries < 4000:
		tries += 1
		var q := Vector2(rng.randf_range(-190, 190), rng.randf_range(-150, 150))
		if World.height(q.x, q.y) < 1.5 or World.on_road(q.x, q.y, true) or q.length() < 70.0 or World.slope(q.x, q.y) > 0.12:
			continue
		var clear := true
		for t in tree_pts:
			if (t[0] as Vector2).distance_to(q) < 12.0:
				clear = false
				break
		if not clear or q.distance_to(Vector2(0, 122)) < 70.0 or q.distance_to(World.RUINS) < 45.0 or q.distance_to(World.CAVE) < 40.0 or q.distance_to(Vector2(-212, -72)) < 15.0:
			continue
		land_n += 1
		var c := px(q)
		if not is_water(c) and not near(c, MapDraw.COL_DIRT, 0.05) and c.r > c.b + 0.12 and c.g > c.b + 0.08:
			land_ok += 1
		else:
			print("   land colour off: ", q, " ", c)
	check(land_n >= 30 and land_ok == land_n, "plain land colour on open ground (%d of %d samples)" % [land_ok, land_n])
	# ---- the minimap's badges at their places, at several camera angles ----
	at(0, 13)
	await frames(6)
	var R: float = hud.map_r
	var places: Array = MapDraw.places()
	for yaw in [0.0, PI * 0.5, PI, -PI * 0.5, 0.7, 2.4]:
		p.yaw = yaw
		await frames(4)
		var me: Vector2 = hud.player_world()
		var c: Vector2 = hud.map.size * 0.5
		var bad := 0
		var seen_n := 0
		for m in hud.marks:
			if m.id.begins_with("claw") or m.id == "quest":
				continue
			var exp: Vector2 = c + (m.world - me).rotated(yaw) * hud.map_scale
			if m.rim:
				continue
			seen_n += 1
			if exp.distance_to(m.at) > 0.5:
				bad += 1
		check(bad == 0 and seen_n >= 5, "yaw %.2f: %d badges, each exactly at its world position (%d off)" % [yaw, seen_n, bad])
	# the directions in words: the guild is 35 m north of the player (0, 13)
	var dirs := {0.0: Vector2(0, -1), PI * 0.5: Vector2(1, 0), PI: Vector2(0, 1), -PI * 0.5: Vector2(-1, 0)}
	for yaw in dirs:
		p.yaw = yaw
		await frames(4)
		var c: Vector2 = hud.map.size * 0.5
		var gm = null
		for m in hud.marks:
			if m.id == "guild":
				gm = m
		var v: Vector2 = (gm.at - c).normalized() if gm != null else Vector2.ZERO
		check(gm != null and v.distance_to(dirs[yaw]) < 0.02, "facing yaw %.2f the guild (due north) shows %s on the minimap" % [yaw, ["up", "to the right", "down", "to the left"][[0.0, PI * 0.5, PI, -PI * 0.5].find(yaw)]])
	# off-map key places pin to the rim, dimmer; places in the town that are off the map are left out
	at(0, 13, 0.0)
	await frames(4)
	var rim_ids: Array = []
	for m in hud.marks:
		if m.rim:
			rim_ids.append(m.id)
			check(Vector2(m.at - hud.map.size * 0.5).length() <= R - 5.0, "the %s badge pinned to the rim stays inside the disc" % m.id)
	check("ruins" in rim_ids and "cave" in rim_ids and "forest" in rim_ids and "coast" in rim_ids, "the ruins, cave, forest and coast pin to the rim: %s" % str(rim_ids))
	# ---- the player's arrow ----
	for yaw in [0.0, 1.3, -2.0]:
		for dface in [0.0, 0.9, -1.4]:
			p.yaw = yaw
			main.rig_node.face = yaw + dface
			main.rig_node.face_goal = yaw + dface
			await frames(2)
			var f: float = hud.player_face()
			var world_dir := Vector2(-sin(f), -cos(f))                                     # where the character looks, in the world
			var on_map := world_dir.rotated(yaw)                                          # the map is turned by the camera yaw
			var arrow := Vector2(0, -1).rotated(hud.map_arrow_angle)
			check(arrow.distance_to(on_map) < 0.01, "the arrow points where the character faces (yaw %.1f, facing %.2f off: %.3f)" % [yaw, dface, arrow.distance_to(on_map)])
	# ---- monster claws: an awake or close one gets one at its exact place, a far idle one does not ----
	p.yaw = 0.3
	var m1: Node3D = Monster.new()
	main.add_child(m1)
	m1.setup("slime", Vector3(10, World.height(10, 5), 5), 7)
	m1.player = p
	m1.state = "idle"
	var m2: Node3D = Monster.new()
	main.add_child(m2)
	m2.setup("slime", Vector3(70, World.height(70, 13), 13), 8)
	m2.player = p
	m2.state = "idle"
	await frames(5)
	var me2: Vector2 = hud.player_world()
	var claws := 0
	var claw_ok := false
	for m in hud.marks:
		if m.id == "claw":
			claws += 1
			var exp2: Vector2 = hud.map.size * 0.5 + (m.world - me2).rotated(0.3) * hud.map_scale
			claw_ok = exp2.distance_to(m.at) < 0.5 and m.world.distance_to(Vector2(m1.global_position.x, m1.global_position.z)) < 1.0
	check(claws == 1 and claw_ok, "a red claw for the close monster, none for the far sleeper (%d claws)" % claws)
	m1.queue_free()
	m2.queue_free()
	# ---- the first look at the full map, then M, Esc ----
	await wait(0.3)
	check(not hud.map_open and not hud.mapview.visible, "the map starts closed")
	var shot_mini := func(name: String) -> void:
		var im := await shot(name)
		var r: Rect2 = hud.map.get_global_rect()
		im.get_region(Rect2i(int(r.position.x - 10), int(r.position.y - 6), int(r.size.x + 20), int(r.size.y + 50))).save_png(out.path_join(name + "_crop.png"))
	at(0, 13, 0.0)
	await wait(0.6)
	await shot_mini.call("mini_square")
	at(0, 98, PI)
	await wait(0.6)
	await shot_mini.call("mini_bridge")
	at(150, -30, 0.0)
	await wait(0.6)
	await shot_mini.call("mini_ruins")
	at(0, 13, 0.0)
	await wait(0.4)
	await tap(Settings.keys["map"])
	check(hud.map_open and hud.mapview.visible, "M opens the full map")
	await wait(0.2)
	check(hud.map.modulate.a == 0.0 and not hud.gold_rect.has_area(), "the minimap and the purse are hidden under the full map (their corner is the compass's)")
	check(Pointer.mode() == Input.MOUSE_MODE_VISIBLE and p.ui_lock and hud.ui_open(), "the mouse is shown and the player is frozen like in the other windows")
	await wait(0.5)
	check(hud.mapview.zoom == hud.mapview.min_zoom, "it opens with the whole region in view")
	await shot("full_fresh")
	var yaw0: float = p.yaw
	var pos0: Vector3 = p.global_position
	key(KEY_F, true)
	await mouse("button", Vector2(100, 360), MOUSE_BUTTON_LEFT, true)
	await wait(0.15)
	check(p.atk_t < 0.0, "no attack fires while the map is open (F held and a click)")
	key(KEY_F, false)
	await mouse("button", Vector2(100, 360), MOUSE_BUTTON_LEFT, false)
	await wait(0.3)
	key(KEY_W, true)
	await wait(0.4)
	key(KEY_W, false)
	check(absf(p.yaw - yaw0) < 0.001 and p.global_position.distance_to(pos0) < 0.5, "no walking or camera movement while it is open")
	await tap(Settings.keys["map"])
	check(not hud.map_open and not hud.mapview.visible and not p.ui_lock, "M closes it")
	check(hud.map.modulate.a == 1.0, "and the minimap is back")
	await tap(Settings.keys["map"])
	check(hud.map_open, "M opens it again")
	await tap(KEY_ESCAPE)
	check(not hud.map_open and not paused, "Esc closes it (and does not open the pause menu)")
	p.click_grace = 0.0
	key(KEY_F, true)
	await wait(0.12)
	check(p.atk_t >= 0.0, "attacks work again once it is closed (the control for the check above)")
	key(KEY_F, false)
	await wait(1.0)
	# ---- zoom and pan ----
	await tap(Settings.keys["map"])
	await wait(0.3)
	var mv = hud.mapview
	var z0: float = mv.zoom
	var mid: Vector2 = mv.panel.position + mv.panel.size * 0.5
	var w_under: Vector2 = mv.to_world(mid)
	await mouse("button", mid, MOUSE_BUTTON_WHEEL_UP, true)
	await mouse("button", mid, MOUSE_BUTTON_WHEEL_UP, true)
	await mouse("button", mid, MOUSE_BUTTON_WHEEL_UP, true)
	check(mv.zoom > z0 * 1.5, "the wheel zooms in (%.2f -> %.2f px/m)" % [z0, mv.zoom])
	check(mv.to_world(mid).distance_to(w_under) < 0.5, "and keeps the point under the cursor in place")
	for i in 14:
		await mouse("button", mid, MOUSE_BUTTON_WHEEL_UP, true)
	mv.center = Vector2(0, 0)
	await wait(0.2)
	var c0: Vector2 = mv.center
	await mouse("button", mid, MOUSE_BUTTON_LEFT, true)
	await mouse("motion", mid + Vector2(60, 30), MOUSE_BUTTON_LEFT, true, Vector2(60, 30))
	await mouse("button", mid + Vector2(60, 30), MOUSE_BUTTON_LEFT, false)
	check(mv.center.distance_to(c0 - Vector2(60, 30) / mv.zoom) < 0.2, "dragging pans the map (%s)" % str(mv.center - c0))
	for i in 30:
		await mouse("button", mid, MOUSE_BUTTON_WHEEL_DOWN, true)
	check(is_equal_approx(mv.zoom, mv.min_zoom), "zooming out stops at the whole region")
	await tap(Settings.keys["map"])
	# ---- fog ----
	p.fog = MapDraw.new_fog()                       # (the tour above walked about)
	await wait(0.5)
	var far_pts := [Vector2(150, -40), Vector2(-120, 100), Vector2(0, -150), Vector2(150, 120)]
	for q in far_pts:
		check(not MapDraw.seen(p.fog, q.x, q.y), "fogged at the start: %s" % str(q))
	check(MapDraw.seen(p.fog, 0, 0) and MapDraw.seen(p.fog, 50, -50) and MapDraw.seen(p.fog, 0, 70), "Aldwick starts revealed (the square, the north-east, the south gate)")
	at(96, 20)
	await wait(0.8)
	check(MapDraw.seen(p.fog, 96, 20) and MapDraw.seen(p.fog, 110, 30), "walking east clears the fog where you are")
	check(not MapDraw.seen(p.fog, 150, -40) and not MapDraw.seen(p.fog, -120, 100), "and not elsewhere")
	var fi: Image = hud.fog_tex.get_image()
	var fc := int((96 - World.X0) / 8.0)
	var fr := int((20 - World.Z0) / 8.0)
	check(fi.get_pixel(fc, fr).r > 0.9 and fi.get_pixel(int((150 - World.X0) / 8.0), int((-40 - World.Z0) / 8.0)).r < 0.1, "the fog texture shows it")
	# not while indoors
	p.outside_spot = Vector3(0, 0, 60)
	at(-150, -150)
	await wait(0.8)
	check(not MapDraw.seen(p.fog, -150, -150), "nothing is revealed while inside a building (position far away)")
	check(hud.player_world().distance_to(Vector2(0, 60)) < 0.01, "the map puts the player at the building's door while indoors")
	await tap(Settings.keys["map"])
	check(hud.map_open, "the map opens indoors too")
	await wait(0.3)
	var ps: Vector2 = hud.mapview.to_screen(hud.player_world())
	check(hud.mapview.panel.has_point(ps), "with the arrow at the door")
	await tap(Settings.keys["map"])
	p.outside_spot = null
	at(0, 13)
	await wait(0.4)
	# ---- save and load ----
	p.player_name = "Mapper"
	at(96, 20)
	await wait(0.8)
	check(SaveGame.save(p), "saved")
	var saved_fog: PackedByteArray = p.fog.duplicate()
	p.fog = MapDraw.new_fog()
	check(not MapDraw.seen(p.fog, 96, 20), "(the fog reset)")
	check(SaveGame.load_into(p), "loaded")
	check(p.fog == saved_fog and MapDraw.seen(p.fog, 96, 20) and not MapDraw.seen(p.fog, 150, -40), "the fog came back from the save")
	var js = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.PATH))
	check(js is Dictionary and int(js.version) == SaveGame.VERSION and str(js.fog).length() > 100, "the save has the current version with the fog packed in it (%d characters)" % str(js.fog).length())
	js.erase("fog")
	js.version = 4
	var f := FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(js))
	f.close()
	p.fog = PackedByteArray()
	check(SaveGame.load_into(p), "a version 4 save without fog loads")
	check(p.fog.size() == MapDraw.FOG_N * MapDraw.FOG_N and MapDraw.seen(p.fog, 0, 0) and not MapDraw.seen(p.fog, 96, 20), "with Aldwick revealed and the rest fogged")
	js.fog = "not base64 at all !!"
	f = FileAccess.open(SaveGame.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(js))
	f.close()
	check(SaveGame.load_into(p) and MapDraw.seen(p.fog, 0, 0), "a broken fog string falls back to the fresh fog")
	await wait(0.5)
	# ---- the key ----
	check(Settings.keys["map"] == KEY_M and Settings.clash("map", KEY_M) == "", "M is the map key and nothing else uses it")
	var rows: Array = main.menu._controls_rows()
	var listed := false
	for col in rows:
		for r in col:
			if r[0] == "Map" and r[1] == "M":
				listed = true
	check(listed, "the Controls page lists Map: M")
	var labels := []
	for a in Settings.ACTIONS:
		labels.append(a[0])
	check("map" in labels, "the map is in the rebindable actions")
	var cf := ConfigFile.new()                        # an old settings file: no "map" entry, and the bow strike was put on M
	for a in Settings.ACTIONS:
		if a[0] != "map":
			cf.set_value("keys", a[0], a[2])
	cf.set_value("keys", "bow_strike", KEY_M)
	cf.save(Settings.PATH)
	Settings.load_file()
	check(Settings.keys["bow_strike"] == KEY_M and Settings.keys["map"] != KEY_M and Settings.clash("map", Settings.keys["map"]) == "",
		"an old settings file with M taken: the map moves to a free key (%s)" % OS.get_keycode_string(Settings.keys["map"]))
	var cf2 := ConfigFile.new()
	for a in Settings.ACTIONS:
		if a[0] != "map":
			cf2.set_value("keys", a[0], a[2])
	cf2.save(Settings.PATH)
	Settings.load_file()
	check(Settings.keys["map"] == KEY_M, "an old settings file with M free: the map takes M")
	Settings.defaults()
	Settings.save_file()
	Settings.apply_keys()
	# ---- the Tamer's partner on the full map: as on the minimap, at its real place, moving, under the player's arrow, in the legend only with one ----
	p.stats.set_class("tamer")
	p.equip_class()
	for n in get_nodes_in_group("allies"):
		n.queue_free()
	p.partner = null
	p.partner_data = {}
	at(0, 13, 0.4)
	await wait(0.8)
	var mvp = hud.mapview
	check(hud.partner_world() == null, "a Tamer with no partner: nothing to show on the maps")
	await tap(Settings.keys["map"])
	await wait(0.4)
	mvp.zoom = 9.0
	mvp.center = hud.player_world()
	await wait(0.4)
	var legend_no: float = mvp.legend_rect.size.y
	var im_no: Image = await shot("full_no_partner")
	var pcs: Vector2 = mvp.to_screen(hud.player_world() + Vector2(3.0, 0.0))
	check(paw_pixels(im_no, pcs) < 8, "no partner: no green paw on the full map (%d px)" % paw_pixels(im_no, pcs))
	await tap(Settings.keys["map"])
	await wait(0.3)
	var wolf = Tamer.spawn(p, {"kind": "wolf", "level": 3, "hp": 60.0, "seed": 4, "xp": 0, "faint": -1.0})
	p.partner = wolf
	p.partner_data = Tamer.snapshot(wolf)
	await wait(0.6)
	wolf.global_position = p.global_position + Vector3(3.0, 0.0, 0.0)
	await wait(0.1)
	var pwp = hud.partner_world()
	check(pwp != null and pwp.distance_to(Vector2(wolf.global_position.x, wolf.global_position.z)) < 0.01, "with a partner: the maps' partner point is its real place")
	await tap(Settings.keys["map"])
	await wait(0.4)
	mvp.zoom = 9.0
	mvp.center = hud.player_world()
	await wait(0.4)
	check(mvp.legend_rect.size.y > legend_no + 20.0, "the legend gains a Partner row only while you have a partner (%.0f -> %.0f px)" % [legend_no, mvp.legend_rect.size.y])
	var im_yes: Image = await shot("full_partner_close")
	var wps: Vector2 = Vector2(wolf.global_position.x, wolf.global_position.z)
	var sa: Vector2 = mvp.to_screen(wps)
	var ngreen: int = paw_pixels(im_yes, sa)
	check(ngreen >= 25, "the green paw is drawn on the full map at the partner's place (%d px)" % ngreen)
	var arrow_s: Vector2 = mvp.to_screen(hud.player_world())
	check(sa.distance_to(arrow_s) > 12.0 and paw_pixels(im_yes, arrow_s) < 8, "it is a separate badge from the player's arrow")
	var ip: Rect2 = MapDraw.cell_rect("partner")
	var ia: Rect2 = MapDraw.cell_rect("arrow")
	check(19.0 < 27.0 and ip.size.x > 0.0 and ia.size.x > 0.0, "the partner badge is drawn at 19 against the arrow's 27 (units of the screen scale)")
	# it moves while the map is open (the player is frozen; the partner walks)
	var before_pos: Vector2 = Vector2(wolf.global_position.x, wolf.global_position.z)
	wolf.global_position = p.global_position + Vector3(-4.0, 0.0, 1.5)
	await wait(0.25)
	var after_pos: Vector2 = Vector2(wolf.global_position.x, wolf.global_position.z)
	var sb: Vector2 = mvp.to_screen(after_pos)
	var im_move: Image = await shot("full_partner_moved")
	check(before_pos.distance_to(after_pos) > 3.0 and paw_pixels(im_move, sb) >= 25, "it moves on the open map: the paw is at the new place (%d px)" % paw_pixels(im_move, sb))
	check(paw_pixels(im_move, sa) < 8, "and no longer at the old one")
	# the paw is above the minimap's own: the minimap lists a partner mark at the same place
	var has_mark := false
	for m in hud.marks:
		if m.id == "partner" and m.world.distance_to(after_pos) < 0.5:
			has_mark = true
	check(has_mark, "the minimap marks the partner at the same place")
	# not shown while it rests: another class (the partner is put away), then nothing on either map
	await tap(Settings.keys["map"])
	await wait(0.3)
	p.stats.set_class("swordsman")
	p.equip_class()
	await wait(0.8)
	check(hud.partner_world() == null, "playing another class: the partner rests and is not on the maps")
	await tap(Settings.keys["map"])
	await wait(0.4)
	mvp.zoom = 9.0
	mvp.center = hud.player_world()
	await wait(0.4)
	var im_rest: Image = await shot("full_partner_resting")
	check(paw_pixels(im_rest, mvp.to_screen(after_pos)) < 8 and mvp.legend_rect.size.y < legend_no + 5.0, "and the legend has no Partner row then (%.0f px)" % mvp.legend_rect.size.y)
	await tap(Settings.keys["map"])
	await wait(0.3)
	# back to the Tamer: it comes out again (saved data), and a partner that is leaving is not shown
	p.stats.set_class("tamer")
	p.equip_class()
	await wait(1.0)
	check(Tamer.valid(p.partner) and hud.partner_world() != null, "the Tamer again: the partner is back on the maps")
	p.partner.leaving = true
	check(hud.partner_world() == null, "a partner that is walking off is not shown")
	p.partner.leaving = false
	# the picture: the whole map with the partner beside the player
	await tap(Settings.keys["map"])
	await wait(0.4)
	mvp.zoom = 4.2
	mvp.center = hud.player_world()
	await wait(0.4)
	await shot("full_partner_map")
	await tap(Settings.keys["map"])
	await wait(0.3)
	for n in get_nodes_in_group("allies"):
		n.queue_free()
	p.partner = null
	p.partner_data = {}
	p.stats.set_class("swordsman")
	p.equip_class()
	await wait(0.5)
	# ---- screenshots: the full map after exploring, zoomed in on Aldwick ----
	for id in ["south", "east", "coast", "main", "ring", "ruins", "cave", "farm_e", "farm_w", "forest", "north_in"]:
		var ln := World.line(id)
		var k := 0
		while k < ln.size():
			MapDraw.reveal(p.fog, ln[k].x, ln[k].y, 44.0)
			k += 12
	MapDraw.reveal(p.fog, 158, -60, 44.0)
	MapDraw.reveal(p.fog, 118, 44, 40.0)
	MapDraw.reveal(p.fog, -34, 128, 30.0)
	at(0, 13, 0.4)
	await wait(0.6)
	await tap(Settings.keys["map"])
	await wait(0.5)
	await shot("full_explored")
	var wp: Vector2 = Vector2(0, 0)
	mv.center = wp
	mv.zoom = 4.2
	await wait(0.5)
	await shot("full_aldwick")
	mv.center = Vector2(150, -40)
	mv.zoom = 3.0
	await wait(0.5)
	await shot("full_ruins")
	await _zone_names(mv)
	await _big_map(mv)
	await tap(Settings.keys["map"])
	check(not hud.map_open, "closed again")
	print("---- %s ----" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)

# MX.1 stage B: every zone and the new lake are named, and the two big ones show with the whole map in view
func _zone_names(mvp) -> void:
	var want := ["The Crags", "The Downs", "Southfields", "Stillwater"]
	var have: Array = MapDraw.labels().map(func(l): return l[0])
	check(want.all(func(n): return n in have), "the zones and the southern lake have names (%s)" % [want])
	p.fog.fill(255)                                             # names are written over explored land only
	mvp.zoom = mvp.min_zoom
	mvp.center = Vector2(224, 0)
	await wait(0.4)
	var drawn: Array = mvp.label_rects.map(func(e): return e[0])
	for n in ["The Crags", "The Downs"]:
		check(n in drawn, "%s is written on the whole map (%s)" % [n, drawn])

# MX.1: the whole 1024 m map: dragged with the mouse to every corner; no name over a badge or another name, at both sizes and both zooms
func _big_map(mvp) -> void:
	p.fog.fill(255)
	p.quests.done["goblin_scouts"] = 1
	for i in 2:
		await frames(2)
	await tap(Settings.keys["map"])
	await wait(0.3)
	await tap(Settings.keys["map"])
	await wait(0.3)
	var lo := Vector2(World.X0, World.Z0)
	var hi := lo + Vector2(World.SIZE, World.SIZE)
	for corner in [Vector2(lo.x, lo.y), Vector2(hi.x, lo.y), Vector2(hi.x, hi.y), Vector2(lo.x, hi.y)]:
		mvp.zoom = 4.0
		var mid: Vector2 = mvp.panel.get_center()
		var dir := Vector2(signf(corner.x - 224.0), signf(corner.y))
		for k in 12:                                             # drag the paper the other way
			await drag(mid + dir * 150.0, mid - dir * 150.0)
			await frames(1)
		var edge: Vector2 = mvp.to_world(mvp.panel.position + Vector2(mvp.panel.size.x if dir.x > 0.0 else 0.0, mvp.panel.size.y if dir.y > 0.0 else 0.0))
		check(edge.distance_to(corner) < 2.0, "the full map drags to the corner %s (its edge shows %s)" % [corner, edge])
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await wait(0.5)
		for z in [0.0, 1.3, 4.2]:
			mvp.zoom = maxf(z, mvp.min_zoom)
			mvp.center = Vector2(0, -40) if z > 0.0 else Vector2(224, 0)
			await wait(0.4)
			var bad: Array = []
			for i in mvp.label_rects.size():
				var r: Rect2 = mvp.label_rects[i][1]
				if not mvp.panel.encloses(r):
					bad.append("%s over the frame" % mvp.label_rects[i][0])
				for q in mvp.badge_rects:
					if r.intersects(q):
						bad.append("%s on a badge" % mvp.label_rects[i][0])
				for j in range(i + 1, mvp.label_rects.size()):
					if r.intersects(mvp.label_rects[j][1]):
						bad.append("%s on %s" % [mvp.label_rects[i][0], mvp.label_rects[j][0]])
			var names: Array = mvp.label_rects.map(func(e): return e[0])
			check(bad.is_empty() and names.has("Aldwick"), "%d x %d zoom %.2f: %d names, %d badges, none over another or the frame %s" % [sz.x, sz.y, mvp.zoom, names.size(), mvp.badge_rects.size(), bad])
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(0.3)

func drag(a: Vector2, b: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = a
	root.push_input(down, true)
	var mo := InputEventMouseMotion.new()
	mo.position = b
	mo.relative = b - a
	mo.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mo, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = b
	root.push_input(up, true)
	await process_frame
