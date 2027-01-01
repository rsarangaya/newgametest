extends SceneTree
# Needs a window
# Windowed (MX.2 stage B) at 1280x720 and 1920x1080: a camp in each zone, the packs, elite name plates (far, near and locked), the Hill Giant on his hill.
# Every shot also asserts that no monster's name plate or HP bar crosses another, the HUD or the player. Run: bash tools/test.sh --window campshots
const World := preload("res://scripts/world.gd")
const ZoneCamps := preload("res://scripts/zonecamps.gd")
const Screen := preload("res://scripts/screen.gd")
const Settings := preload("res://scripts/settings.gd")
var out := "user://camp"
var main: Node
var p
var fails := 0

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

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))
	overlaps(n)

func overlaps(tag: String) -> void:
	var cam := root.get_camera_3d()
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var things: Array = []                                    # [name, rect]
	for m in get_nodes_in_group("monsters"):
		if not m.alive() or m.global_position.distance_to(cam.global_position) > 100.0:
			continue
		if m.bar != null and m.bar.is_visible_in_tree():
			var r: Rect2 = m.bar_rect(cam)
			if r.has_area() and r.intersects(screen):
				things.append(["bar of %s" % m.kind, r])
		if m.name_lbl != null and m.name_lbl.is_visible_in_tree() and m.global_position.distance_to(cam.global_position) < m.name_lbl.visibility_range_end:
			var r: Rect2 = Screen.label_rect(cam, m.name_lbl)
			if r.has_area() and r.intersects(screen):
				things.append(["plate of %s" % m.kind, r])
	var huds: Dictionary = main.hud_node.ui_rects()
	var body := Screen.body_rect(cam, p)
	var bad := []
	for i in things.size():
		for k in huds:
			if (huds[k] as Rect2).has_area() and (things[i][1] as Rect2).intersects(huds[k]):
				bad.append("%s on the %s" % [things[i][0], k])
		if body.has_area() and (things[i][1] as Rect2).intersects(body):
			bad.append("%s on the player" % things[i][0])
		for j in range(i + 1, things.size()):
			if (things[i][1] as Rect2).intersects(things[j][1]):
				bad.append("%s through %s" % [things[i][0], things[j][0]])
	var ok := bad.is_empty()
	fails += 0 if ok else 1
	print("%s  %s: %d plates and bars clear %s" % ["PASS" if ok else "FAIL", tag, things.size(), str(bad)])

func flat(q: Vector2) -> Vector3:
	return Vector3(q.x, World.height(q.x, q.y) + 0.05, q.y)

func put(q: Vector2, look: Vector2, pitch := -0.15) -> void:
	p.global_position = flat(q)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	var d := look - q
	p.yaw = atan2(-d.x, -d.y)
	p.pitch = pitch
	p.iframe = 1.0e9

func camp(zone: String, kind: String, pack := false) -> Dictionary:
	for c in main.camps:
		if ZoneCamps.is_zone(c.def) and c.def[6].zone == zone and c.def[6].has("path") == pack and (c.def[6].mix as Array).has(kind):
			return c
	return {}

# stand `far` m from the camp's spot (first far off so it fills), calm them, look at them
func visit(c: Dictionary, far: float, from: Vector2, pitch := -0.15) -> Array:
	var at: Vector2 = c.get("anchor", c.def[1])
	put(at + from.normalized() * 60.0, at)
	await frames(100)
	for m in c.alive:
		if is_instance_valid(m):
			m.soothed_t = 1.0e9
	at = c.get("anchor", c.def[1])
	put(at + from.normalized() * far, at, pitch)
	await frames(60)
	return c.alive.filter(func(m): return is_instance_valid(m) and m.alive())

# a monster's box on the screen, feet to head
func box_of(cam: Camera3D, m: Node3D) -> Rect2:
	var foot := cam.unproject_position(m.global_position)
	var head := cam.unproject_position(m.global_position + Vector3.UP * float(m.spec.h))
	var tall := absf(foot.y - head.y)
	var wide := maxf(tall, cam.unproject_position(m.global_position + cam.global_basis.x * float(m.radius)).distance_to(foot) * 2.0)
	return Rect2((foot.x + head.x - wide) * 0.5, minf(foot.y, head.y), wide, tall)

# hedges and bushes have no collider: the sight line is tested against their boxes
func foliage_between(a: Vector3, b: Vector3) -> bool:
	for mmi in main.find_children("*", "MultiMeshInstance3D", true, false):
		if not mmi.is_visible_in_tree():
			continue
		var mm: MultiMesh = mmi.multimesh
		var box: AABB = mm.mesh.get_aabb()
		for i in mm.instance_count:
			var at: Transform3D = mmi.global_transform * mm.get_instance_transform(i)
			if at.origin.distance_squared_to(b) < 400.0 and (at.basis * box.size).y > 0.5 and (at * box).intersects_segment(a, b) != null:
				return true
	return false

# why the pack cannot be seen well from here ("" when every member is big enough, on screen, in the open and clear of the player)
func hidden_why(list: Array) -> String:
	var cam := root.get_camera_3d()
	var vs := root.get_visible_rect().size
	var body := Screen.body_rect(cam, p).grow(12.0)
	var huds: Dictionary = main.hud_node.ui_rects()
	for m in list:
		var r := box_of(cam, m)
		if cam.is_position_behind(m.global_position) or not Rect2(Vector2.ZERO, vs).encloses(r):
			return "%s off screen" % m.kind
		if r.size.y < vs.y * 0.045:
			return "%s too small" % m.kind
		if r.intersects(body):
			return "%s behind the player" % m.kind
		if not Screen.clear(r, huds.values()):
			return "%s under the HUD" % m.kind
		for up in [0.25, 0.8]:                               # terrain, rocks, trees
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position, m.global_position + Vector3.UP * float(m.spec.h) * up, 1)
			if not p.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				return "%s behind something" % m.kind
			if foliage_between(cam.global_position, m.global_position + Vector3.UP * float(m.spec.h) * up):
				return "%s in the leaves" % m.kind
	return ""

# stop the pack and find a spot beside him from which every member shows
func frame_pack(list: Array) -> String:
	var mid := Vector3.ZERO
	for m in list:
		m.set_physics_process(false)
		mid += m.global_position / float(list.size())
	var c := Vector2(mid.x, mid.z)
	var why := "no spot"
	for far in [7.0, 9.0, 11.0, 5.5, 13.0]:
		for k in 24:
			var from := Vector2.from_angle(k * TAU / 24.0)
			put(c + from * far, c, -0.28)
			p.yaw += 0.38                                    # the pack to the right of him
			await frames(40)
			why = hidden_why(list)
			if why == "":
				return ""
	return why

func elite_of(list: Array) -> Node3D:
	for m in list:
		if m.spec.get("elite", false):
			return m
	return null

func _run() -> void:
	await create_timer(3.0).timeout
	Settings.defaults()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	p.stats.level = 8
	p.stats.full()
	for size in [["720", Vector2i(1280, 720)], ["1080", Vector2i(1920, 1080)]]:
		DisplayServer.window_set_size(size[1])
		var tag: String = size[0]
		await frames(5)
		for z in [["crags", "orc", Vector2(-1, 0.4)], ["downs", "goblin", Vector2(-1, 0)], ["southfields", "boar", Vector2(0, -1)],
				["coast_north", "rat", Vector2(1, 0)], ["coast_south", "boar", Vector2(1, 0)]]:
			var c := camp(z[0], z[1])
			var coast: bool = (z[0] as String).begins_with("coast")           # tall flowers by the sea: nearer and looking down
			var list: Array = await visit(c, 7.0 if coast else 14.0, z[2], -0.6 if coast else -0.15)
			var cam := root.get_camera_3d()
			var seen: Array = list.filter(func(m): return cam.is_position_in_frustum(m.global_position + Vector3.UP * 0.3))
			print("%s: %d alive, %d in view %s" % [z[0], list.size(), seen.size(), str(seen.map(func(m): return "%s %.0f m" % [m.kind, m.global_position.distance_to(p.global_position)]))])
			fails += 0 if seen.size() >= 2 else 1
			var e := elite_of(list)
			if e != null:
				e.bar_t = 1.0e6
			await frames(20)
			await shot("camp_%s_%s" % [z[0], tag])
			if e != null:                                     # the elite up close: plate over bar over head
				var at := Vector2(e.global_position.x, e.global_position.z)
				var back: Vector2 = (z[2] as Vector2).normalized()
				put(at + back * 6.5 + back.orthogonal() * 1.5, at, -0.1)
				p.yaw += 0.3                                  # the camera rides his right shoulder: turn left so the elite stands clear of him
				await frames(40)
				await shot("elite_%s_%s" % [z[0], tag])
				p.lock_target = e
				await frames(40)
				await shot("elite_locked_%s_%s" % [z[0], tag])
				p.lock_target = null
		for z in [["downs", "wolf"], ["southfields", "boar"], ["crags", "orc"]]:
			var c := camp(z[0], z[1], true)
			var list: Array = await visit(c, 16.0, Vector2(-1, 0.3))
			for m in list:
				m.bar_t = 0.0
			var why: String = await frame_pack(list) if list.size() == int(c.def[2]) else "only %d alive" % list.size()
			fails += 0 if why == "" else 1
			print("%s  pack_%s_%s: all %d clear of the player and in the open %s" % ["PASS" if why == "" else "FAIL", z[0], tag, list.size(), why])
			await shot("pack_%s_%s" % [z[0], tag])
			for m in list:
				m.set_physics_process(true)
		var g := camp("downs", "hill_giant")
		var at: Vector2 = g.def[1]
		await visit(g, 30.0, Vector2(-1, 0.2), 0.05)
		await shot("giant_hill_%s" % tag)
		put(at + Vector2(-90, 20), at, 0.0)
		await frames(40)
		await shot("giant_far_%s" % tag)
		put(at + Vector2(-13, 7), at, 0.12)
		await frames(40)
		await shot("giant_near_%s" % tag)
	print("RESULT: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
