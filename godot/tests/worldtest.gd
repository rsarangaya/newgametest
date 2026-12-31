extends SceneTree
# Needs a window
# Windowed (the scatter's instances need the renderer): the bigger world (MX.1 stage A). Heights of the old map unchanged, the cave under rock,
# every rock, tree and tuft on the ground, the player kept inside every edge, the scatter switched on at once. Run: tools/test.sh world
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const Base := preload("res://tests/worldbase.gd")
const Outskirts := preload("res://scripts/outskirts.gd")
var fails := 0
var checks := 0
var main: Node
var p

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	Settings.defaults()
	Settings.quality = 1                              # Medium: the cells and the node switch the web uses
	Settings.quality_chosen = true
	Settings.save_file()
	change_scene_to_file("res://main.tscn")
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print(("PASS  " if ok else "FAIL  ") + what)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _run() -> void:
	while current_scene == null or current_scene.get("player") == null or current_scene.get("level_node") == null:
		await process_frame
	await frames(20)
	main = current_scene
	p = main.player
	_heights()
	_old_area()
	_scatter_switch()
	_grounded()
	_zones()
	await _roads()
	await _edges()
	Settings.defaults()
	Settings.save_file()
	print("worldtest: %d/%d passed, %d failed" % [checks - fails, checks, fails])
	quit(1 if fails > 0 else 0)

# ---- MX.1 stage B: the zones ----
# every new road starts on the road network of the South Gate and runs on dry, walkable ground with nothing solid on it
func _roads() -> void:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	var reached := {"south": true, "east": true, "coast": true}          # they leave from the gates (ROADS)
	for l in World.lines():
		if reached.has(l[3]):
			continue
		var start: Vector2 = l[0][0]
		for o in World.lines():
			if o != l and reached.has(o[3]) and Array(o[0]).any(func(q): return start.distance_to(q) < 3.0):
				reached[l[3]] = true
				break
	for r in World.NEW_ROADS:
		var pts := World.line(r.id)
		var bad: Array = []
		var steep := 0.0
		var length := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var n := maxi(int(ceilf(a.distance_to(b))), 1)
			for k in n:
				var q := a.lerp(b, float(k) / n)
				var q2 := a.lerp(b, float(k + 1) / n)
				var run := q.distance_to(q2)
				var h := World.height(q.x, q.y)
				length += run
				steep = maxf(steep, absf(World.height(q2.x, q2.y) - h) / maxf(run, 0.01))
				if h < 0.3 and bad.size() < 4:
					bad.append("wet at %s" % q)
				if int(length) % 2 == 0:
					var ask := PhysicsShapeQueryParameters3D.new()
					ask.shape = ball
					ask.transform = Transform3D(Basis(), Vector3(q.x, h + 1.0, q.y))
					ask.collision_mask = 1
					for hit in space.intersect_shape(ask, 4):
						var body: Object = hit.collider
						if body is StaticBody3D and q.distance_to(pts[pts.size() - 1]) > 1.5 and bad.size() < 4:
							bad.append("blocked at %s" % q)
		check(reached.has(r.id) and bad.is_empty() and steep < 0.7,
				"road %s: %.0f m, joined to the South Gate's, dry, clear and walkable (steepest %.2f) %s" % [r.id, length, steep, bad])
	# the zones are on those roads
	for z in [["the Crags", "crag", Rect2(240, -480, 460, 340)], ["the Downs", "east_far", Rect2(240, -100, 460, 350)],
			["Southfields", "south_far", Rect2(-100, 200, 300, 280)], ["the southern lake", "lake", Rect2(120, 290, 60, 60)]]:
		check(Array(World.line(z[1])).any(func(q): return (z[2] as Rect2).has_point(q)), "%s is reached by the %s road" % [z[0], z[1]])
	await frames(1)

# the barricade and its sign before each pass; the lake holds water and is closed in by land
func _zones() -> void:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for id in World.BARRICADES:
		var at: Vector2 = Outskirts.barricade(id)[0]
		var dir: Vector2 = Outskirts.barricade(id)[1]
		var from := at - dir * 6.0
		var ray := PhysicsRayQueryParameters3D.create(Vector3(from.x, World.height(from.x, from.y) + 1.0, from.y),
				Vector3(at.x + dir.x * 4.0, World.height(at.x, at.y) + 1.0, at.y + dir.y * 4.0), 1)
		var hit := space.intersect_ray(ray)
		var signs: Array = main.level_node.find_children("*", "Label3D", true, false).filter(func(s):
			return "ROAD CLOSED" in s.text and Vector2(s.global_position.x, s.global_position.z).distance_to(at) < 12.0)
		var near: Array = World.PASSES.filter(func(q): return q.distance_to(at) < 25.0)
		check(not hit.is_empty() and Vector2(hit.position.x, hit.position.z).distance_to(at) < 1.0 and not signs.is_empty() and not near.is_empty(),
				"the %s road ends before its pass at a barricade with a sign (%s)" % [id, at])
	var c := Vector2(World.LAKE_S.x, World.LAKE_S.y)
	var deep := World.height(c.x, c.y)
	var wet := 0
	var shut := 0
	for k in 36:
		var d := Vector2.from_angle(TAU * k / 36.0)
		var p1: Vector2 = c + d * (World.LAKE_S.z - 8.0)
		var p2: Vector2 = c + d * (World.LAKE_S.z + 14.0)
		wet += 1 if World.height(p1.x, p1.y) < World.SEA_Y else 0
		shut += 1 if World.height(p2.x, p2.y) > World.SEA_Y + 0.5 else 0
	check(deep < World.SEA_Y - 1.5 and wet == 36 and shut == 36, "the southern lake holds water (%.1f m at its middle) inside a closed bank (%d, %d of 36)" % [deep, wet, shut])

# ---- the old area's bushes, rocks, grass, flowers and pebbles are where the old build put them (counts and sums of x + z, from commit 4fdea06),
# but for what stood within 6 m of a road added since (NEW_ROADS) ----
const OLD_AREA := {"ConvexPolygonShape3D": [121, 1379.0], "bush": [142, -5077.0], "flower": [1714, -131104.0], "grass": [29782, -518084.0],
	"pebble": [101, 5159.0], "rock": [35, -60.0]}

func _old_area() -> void:
	var got := {}
	for k in OLD_AREA:
		got[k] = [0, 0.0]
	var lv = main.level_node
	var near: Array = []
	for r in World.NEW_ROADS:
		near.append_array(Array(World.smooth(r.pts)))
	var off_new := func(x: float, z: float) -> bool: return not near.any(func(q): return Vector2(x, z).distance_squared_to(q) < 36.0)
	for c in lv.find_children("*", "CollisionShape3D", true, false):
		var at: Vector3 = c.global_position
		if c.shape is ConvexPolygonShape3D and Vector2(at.x, at.z).length() < 180.0 and off_new.call(at.x, at.z):
			got["ConvexPolygonShape3D"][0] += 1
			got["ConvexPolygonShape3D"][1] += at.x + at.z
	for d in lv.detail_nodes:
		if not got.has(d[1]):
			continue
		var m: MultiMeshInstance3D = d[0]
		for i in m.multimesh.instance_count:
			var at := m.position + m.multimesh.get_instance_transform(i).origin
			if Vector2(at.x, at.z).length() < 180.0 and off_new.call(at.x, at.z):
				got[d[1]][0] += 1
				got[d[1]][1] += at.x + at.z
	for k in OLD_AREA:
		check(got[k][0] == OLD_AREA[k][0] and absf(got[k][1] - OLD_AREA[k][1]) < 3.0, "old area %s: as before (%d, %.0f)" % [k, got[k][0], got[k][1]])

# ---- criterion 1: the old map's heights and the cave's cover ----
func _heights() -> void:
	var f := FileAccess.open("res://tests/world_baseline.bin", FileAccess.READ)
	var want := f.get_buffer(f.get_length()).to_float32_array()
	var pts := Base.points()
	check(want.size() == pts.size(), "the baseline has %d heights" % want.size())
	var bad := 0
	var worst := 0.0
	for i in mini(want.size(), pts.size()):
		var d := absf(World.height(pts[i].x, pts[i].y) - want[i])
		worst = maxf(worst, d)
		if d > 0.001:
			bad += 1
	check(bad == 0, "heights within 182 m of the fountain and over the cave hill are as before (%d off, worst %.3f m)" % [bad, worst])
	var lo := 1e9
	for x in range(int(World.CAVE_ROOM.position.x), int(World.CAVE_ROOM.end.x) + 1):
		for z in range(int(World.CAVE_ROOM.position.y), int(World.CAVE_ROOM.end.y) + 1):
			lo = minf(lo, World.height(x, z))
	check(lo - World.CAVE_Y >= 15.0, "the cave chamber has %.1f m of rock or more over its floor" % (lo - World.CAVE_Y))
	check(World.height(-260.0, 300.0) < World.SEA_Y and World.height(-260.0, -300.0) < World.SEA_Y, "the sea runs north and south in the west")
	check(World.height(720.0, 0.0) < World.SEA_Y and World.height(0.0, 500.0) < World.SEA_Y and World.height(500.0, -500.0) < World.SEA_Y, "the sea lies beyond the rim east, south and north-east")
	for q in World.PASSES:
		var crest: float = World.height(q.x, q.y)
		var side: float = World.height(q.x + 90.0, q.y) if q.y != 40.0 else World.height(q.x, q.y + 90.0)
		check(crest > World.SEA_Y + 0.5 and crest < side - 3.0, "the pass at %s is low (%.1f m, the rim beside it %.1f m)" % [q, crest, side])

# ---- criterion 3: nothing floats or sinks ----
func _grounded() -> void:
	var lv = main.level_node
	var cells := 0
	for i in range(int(floorf(World.WALL_W / lv.PATCH)), int(floorf(World.WALL_E / lv.PATCH)) + 1):
		for j in range(int(floorf(World.WALL_N / lv.PATCH)), int(floorf(World.WALL_S / lv.PATCH)) + 1):
			if not lv.patches.has(Vector2i(i, j)):
				lv.build_patch(Vector2i(i, j))
				cells += 1
	var bad := {}
	var count := {}
	var far_count := 0
	for d in lv.detail_nodes:
		var mm: MultiMesh = (d[0] as MultiMeshInstance3D).multimesh
		var kind: String = d[1]
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var at := t.origin
			var dy := at.y - World.height(at.x, at.z)
			var lo := -0.3
			if kind == "rock":
				lo = -0.55 * t.basis.get_scale().x - 0.3             # a boulder is sunk into the ground by design (up to half its size)
			count[kind] = count.get(kind, 0) + 1
			if at.x * at.x + at.z * at.z > 206.0 * 206.0:
				far_count += 1
			if dy > 0.3 or dy < lo:
				bad[kind] = bad.get(kind, 0) + 1
				if bad[kind] <= 3:
					print("      ", kind, " at ", at, " ", dy, " m off the ground")
	check(bad.is_empty(), "every scattered instance stands on the ground (%s of %s off)" % [bad, count])
	check(far_count > 100000 and count.get("wild", 0) > 500 and count.get("rock", 0) > 100, "the new land has its scenery (%d instances beyond the old map)" % far_count)
	for key in lv.patches.keys():
		lv._drop_patch(key)

# ---- criterion 7: nodes switched on at once, from each probe spot and preset ----
func _scatter_switch() -> void:
	var lv = main.level_node
	check(not lv._legacy and lv._cells.size() > 0, "built with the web's cells (%d scattered nodes)" % lv._cells.size())
	var spots := {"town": Vector2(0, 13), "south": Vector2(120, 340), "east": Vector2(450, 60), "north-east": Vector2(430, -300), "pass": Vector2(680, 40),
		"beach": Vector2(-200, 300), "south pass": Vector2(60, 460), "far south": Vector2(60, 200),
		"lake": Vector2(128, 319), "crags road": Vector2(262, -128), "coast north": Vector2(-160, -20), "southfields": Vector2(60, 300), "downs road": Vector2(250, 37)}
	var was: bool = lv._cull_on
	for q in 3:
		lv.set_detail(q)
		var worst := 0
		var at := ""
		for name in spots:
			var c: Vector2 = spots[name]
			lv._cull_prev = Vector3(1e9, 0, 0)
			lv._cull_scatter(Vector3(c.x, World.height(c.x, c.y) + 3.0, c.y))
			var on := 0
			for e in lv._cells:
				if (e[0] as MultiMeshInstance3D).visible:
					on += 1
			for key in lv.patches.keys():                      # the grass and flower squares of the new land round this spot
				lv._drop_patch(key)
			lv._patch_from = Vector3(1e9, 0, 0)
			lv._patches(Vector3(c.x, World.height(c.x, c.y) + 3.0, c.y))
			for key in lv.patches:
				on += (lv.patches[key] as Array).size()
			if on > worst:
				worst = on
				at = name
		check(worst <= 400, "preset %d: at most %d scattered nodes on at once, at the %s spot (limit 400)" % [q, worst, at])
	for key in lv.patches.keys():
		lv._drop_patch(key)
	lv._patch_from = Vector3(1e9, 0, 0)
	lv._cull_on = was
	lv.set_detail(1)
	for e in lv._cells:
		(e[0] as MultiMeshInstance3D).visible = true

# ---- criterion 4: the player cannot leave ----
func _place(at: Vector3, face: Vector2) -> void:
	for a in ["fwd", "jump", "sprint"]:
		Input.action_release(a)
	p._halt_actions()
	p.st = p.AIR
	p.velocity = Vector3.ZERO
	p.global_position = at
	p.prev_pos = at
	p.cur_pos = at
	p.climb_ok = true
	p.yaw = atan2(-face.x, -face.y)

# walks, jumps and climbs at `at` facing `dir` for `secs`; returns the furthest the player got towards dir from the start of the push
func _push(at: Vector2, dir: Vector2, secs: float, lift := 0.3, speed := 0.0) -> Dictionary:
	_place(Vector3(at.x, World.height(at.x, at.y) + lift, at.y), dir)
	await frames(3)
	if speed > 0.0:
		p.velocity = Vector3(dir.x, 0.0, dir.y) * speed
	Input.action_press("fwd")
	var out := {"x": [at.x, at.x], "z": [at.y, at.y], "y": p.global_position.y, "splash": false, "climbed": false}
	var n := int(secs * 60.0)
	for i in n:
		if i % 40 == 0:
			Input.action_press("jump")
		elif i % 40 == 30:
			Input.action_release("jump")
		await physics_frame
		var q: Vector3 = p.global_position
		if q.distance_to(Vector3(0, q.y, 10)) < 3.0 and i > 5:          # respawned (fell in the sea)
			out.splash = true
			break
		out.x = [minf(out.x[0], q.x), maxf(out.x[1], q.x)]
		out.z = [minf(out.z[0], q.z), maxf(out.z[1], q.z)]
		out.y = maxf(out.y, q.y)
		out.climbed = out.climbed or p.st == p.CLIMB
	Input.action_release("fwd")
	Input.action_release("jump")
	return out

func _edges() -> void:
	for m in get_nodes_in_group("monsters"):
		m.process_mode = Node.PROCESS_MODE_DISABLED
		m.collision_layer = 0
	var cases := [
		["the east rim", Vector2(692, 150), Vector2(1, 0), "x_max", World.WALL_E],
		["the east pass", Vector2(690, 40), Vector2(1, 0), "x_max", World.WALL_E],
		["the south rim", Vector2(300, 468), Vector2(0, 1), "z_max", World.WALL_S],
		["the south pass", Vector2(60, 466), Vector2(0, 1), "z_max", World.WALL_S],
		["the south-east corner", Vector2(692, 468), Vector2(0.7071, 0.7071), "x_max", World.WALL_E],
		["the north-east rim", Vector2(420, -468), Vector2(0, -1), "z_min", World.WALL_N],
		["the north-east pass", Vector2(520, -466), Vector2(0, -1), "z_min", World.WALL_N],
		["the cliff ridge", Vector2(250, -300), Vector2(-1, 0), "x_min", World.CLIFF_X],
		["the cliff ridge's foot", Vector2(246, -150), Vector2(-0.7071, -0.7071), "x_min", World.CLIFF_X],
		["the sealed forest by the road", Vector2(6, -126), Vector2(0, -1), "z_min", World.BARRIER_Z],
		["the sealed forest in the west", Vector2(-190, -126), Vector2(0, -1), "z_min", World.BARRIER_Z],
		["the sealed forest by the cliff", Vector2(228, -126), Vector2(0, -1), "z_min", World.BARRIER_Z],
		["the Crags into the forest", Vector2(250, -135), Vector2(-1, 0), "x_min", World.CLIFF_X],
	]
	var climbs := 0
	for c in cases:
		var out: Dictionary = await _push(c[1], c[2], 5.0)
		var ok := true
		var got := 0.0
		match c[3]:
			"x_max":
				got = out.x[1]
				ok = got < c[4]
			"x_min":
				got = out.x[0]
				ok = got > c[4]
			"z_max":
				got = out.z[1]
				ok = got < c[4]
			"z_min":
				got = out.z[0]
				ok = got > c[4]
		var near: float = absf(got - float(c[4]))
		check(ok and near < 12.0, "%s: walking, jumping and climbing into it stops at %.1f (the wall %.1f)" % [c[0], got, c[4]])
		climbs += 1 if out.climbed else 0
		# thrown at it (a jump pad or a fling): no tunnelling
		var thrown: Dictionary = await _push(c[1], c[2], 1.0, 2.0, 60.0)
		var t: float = thrown.x[1] if c[3] == "x_max" else (thrown.x[0] if c[3] == "x_min" else (thrown.z[1] if c[3] == "z_max" else thrown.z[0]))
		check(t < c[4] if String(c[3]).ends_with("max") else t > c[4], "%s: flung at it at 60 m/s: stops (%.1f)" % [c[0], t])
	check(climbs > 0, "the walls were climbed on in %d of the pushes, and none let the player over" % climbs)
	# the west: walking down the beach into the sea ends in the water (a splash back to the start), never beyond the wall
	for z in [-100.0, 300.0, 470.0]:
		var out: Dictionary = await _push(Vector2(-190, z), Vector2(-1, 0), 14.0)
		check(out.splash and out.x[0] > World.WALL_W, "the west sea at z %.0f: into the water and back to the start (furthest x %.1f)" % [z, out.x[0]])
	var hi: Dictionary = await _push(Vector2(-240, 100), Vector2(-1, 0), 1.0, 25.0, 40.0)
	check(hi.x[0] > World.WALL_W, "flung out over the sea: stopped by the wall (x %.1f)" % hi.x[0])
