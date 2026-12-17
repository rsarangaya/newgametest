extends SceneTree
# Trees and their simple models (level.gd: TREE_CELL, TREE_SWAP, _set_tree_range). Nothing within 40 m of the camera may ever show a simple
# model or vanish, whatever the cell. Not headless (part 1 needs the renderer).
# Part 1: the engine measures a visibility range from the centre of the node's box (a one-off scene with known numbers, counting triangles drawn).
# Part 2: the real level, every preset: a camera walks over a grid; for every tree cell, the distance to its nearest tree against what is shown.
# Run: godot --path godot --quit-after 60000 -s res://tests/treegrid.gd -- <out dir>
const Settings := preload("res://scripts/settings.gd")
const Level := preload("res://scripts/level.gd")
var fails := 0
var checks := 0

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(640, 480))
	_run()

func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)

# what the engine does with visibility_range_begin / end on a MultiMesh, for nodes whose box is far from their origin
func _engine_rule() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var near := MultiMeshInstance3D.new()
	var far := MultiMeshInstance3D.new()
	var centre := Vector3(300, 0, 300)                  # the box is nowhere near the node's origin
	var n := 10
	for k in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = BoxMesh.new() if k == 0 else PrismMesh.new()          # 12 and 8 triangles
		mm.instance_count = n
		for i in n:
			mm.set_instance_transform(i, Transform3D(Basis(), centre + Vector3((i % 5) * 8.0 - 16.0, 0, (i / 5) * 30.0 - 15.0)))
		(near if k == 0 else far).multimesh = mm
		holder.add_child(near if k == 0 else far)
	var box := AABB(centre - Vector3(30, 5, 30), Vector3(60, 12, 60))      # set by hand on both, as level.gd does for its trees
	near.custom_aabb = box
	far.custom_aabb = box
	var c := box.get_center()
	near.visibility_range_end = 70.0
	far.visibility_range_begin = 70.0
	var cam := Camera3D.new()
	cam.far = 1000.0
	root.add_child(cam)
	cam.make_current()
	var bad := 0
	for d in [20.0, 50.0, 66.0, 69.0, 71.0, 74.0, 100.0, 140.0]:
		cam.global_position = c + Vector3(d, 0, 0)       # d from the centre of the box
		cam.look_at(c)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var expect := 12 * n if d < 70.0 else 8 * n
		if prims != expect:
			bad += 1
			print("  at ", d, " m: drew ", prims, " triangles, expected ", expect)
	_ok(bad == 0, "the engine measures the range from the centre of the node's custom box")
	holder.queue_free()
	cam.queue_free()
	await process_frame

# visible by the engine's rule: begin <= distance < end (0 = no limit)
func _shown(mmi: MultiMeshInstance3D, cam: Vector3, ctr: Vector3) -> bool:
	var d := cam.distance_to(ctr)
	return d >= mmi.visibility_range_begin and (mmi.visibility_range_end <= 0.0 or d < mmi.visibility_range_end)

func _grid() -> void:
	Settings.quality = 0                                # the very simple trees are only built below High
	var lv: Node3D = Level.new()
	root.add_child(lv)
	await process_frame
	var near: Array = []                                # [mmi, centre, origins, rmax]
	var far: Array = []                                 # the simple and the very simple models, both
	var vfar: Array = []
	for d in lv.detail_nodes:
		var kind: String = d[1]
		if not kind.begins_with("tree"):
			continue
		var mmi: MultiMeshInstance3D = d[0]
		var mm := mmi.multimesh
		var origins := PackedVector3Array()
		for i in mm.instance_count:
			origins.append(mm.get_instance_transform(i).origin)
		var ctr: Vector3 = mmi.global_transform * mmi.custom_aabb.get_center()
		var rmax := 0.0
		for o in origins:
			rmax = maxf(rmax, o.distance_to(ctr))
		var ent := [mmi, ctr, origins, rmax]
		if kind == "tree_vfar":
			vfar.append(ent)
		if kind.ends_with("far"):
			far.append(ent)
		else:
			near.append(ent)
	print("tree cells: ", near.size(), " full-model, ", far.size() - vfar.size(), " simple, ", vfar.size(), " very simple; cell size ", Level.TREE_CELL, " m")
	var step := 10.0
	for q in 3:
		Settings.quality = q
		lv.set_detail(q)
		var bad_vanish := 0
		var bad_simple := 0
		var gap := 0
		var cams := 0
		var first_simple := 9999.0                      # the nearest tree that is drawn simple, over every camera spot
		var near_draws := 0
		var x := -230.0
		while x <= 230.0:
			var z := -230.0
			while z <= 230.0:
				var cam := Vector3(x, 1.7, z)
				cams += 1
				var sc := 0
				for e in near:
					var d: float = cam.distance_to(e[1])
					if d - e[3] > 60.0 and d > 140.0 + e[3]:
						continue
					var nearest := 9999.0
					for o in e[2]:
						nearest = minf(nearest, cam.distance_to(o))
					if nearest < 40.0 and not _shown(e[0], cam, e[1]):
						bad_vanish += 1
					if _shown(e[0], cam, e[1]):
						near_draws += 1
				for e in far:
					var d2: float = cam.distance_to(e[1])
					if not _shown(e[0], cam, e[1]):
						continue
					var nearest2 := 9999.0
					for o in e[2]:
						nearest2 = minf(nearest2, cam.distance_to(o))
					first_simple = minf(first_simple, nearest2)
					if nearest2 < 40.0:
						bad_simple += 1
				z += step
			x += step
		# the node switch of level.gd (_cull_scatter) never leaves off a node that is inside its range, and keeps few on (the web draws nothing past about 600)
		var off_in_range := 0
		var most_on := 0
		var cx := -230.0
		while cx <= 230.0:
			var cz := -230.0
			while cz <= 230.0:
				var cc := Vector3(cx, 1.7, cz)
				lv._cull_prev = Vector3(1e9, 0, 0)
				lv._cull_scatter(cc)
				var on := 0
				for d in lv.detail_nodes:
					var m: MultiMeshInstance3D = d[0]
					if m.visible:
						on += 1
					elif String(d[1]).begins_with("tree"):
						var ctr: Vector3 = m.custom_aabb.get_center()
						if _shown(m, cc, ctr):
							off_in_range += 1
				most_on = maxi(most_on, on)
				cz += 23.0
			cx += 23.0
		_ok(off_in_range == 0, "preset %d: the node switch never leaves off a tree node that is inside its range" % q)
		_ok(most_on < 450, "preset %d: at most %d scattered nodes are on at once (web limit is about 600)" % [q, most_on])
		# no gap in between: a cell is shown by its full or its simple model out to the far end (checked at one spot per cell)
		for i in near.size():
			var e: Array = near[i]
			var shown_near: float = e[0].visibility_range_end
			var far_begin: float = -1.0
			for f in far:
				if f[1].distance_to(e[1]) < 0.01 and (f[2] as PackedVector3Array).size() == (e[2] as PackedVector3Array).size():
					far_begin = f[0].visibility_range_begin
					break
			if far_begin >= 0.0 and (far_begin > shown_near or shown_near - far_begin > 2.5):
				print("  cell ", e[1], " near end ", shown_near, " far begin ", far_begin)
				gap += 1
		var vgap := 0
		for v in vfar:
			for f in far:
				if f[1].distance_to(v[1]) < 0.01 and (f[2] as PackedVector3Array).size() == (v[2] as PackedVector3Array).size() and f[0] != v[0] and f[0].visibility_range_begin < v[0].visibility_range_begin:
					if f[0].visibility_range_end < v[0].visibility_range_begin or f[0].visibility_range_end - v[0].visibility_range_begin > 2.5:
						if q < 2:
							vgap += 1
					break
		_ok(vgap == 0, "preset %d: the simple and the very simple model overlap by at most 2.5 m (no hole)" % q)
		_ok(bad_vanish == 0, "preset %d: no tree within 40 m is ever left out (%d camera spots, %d full-model cells drawn in all)" % [q, cams, near_draws])
		_ok(bad_simple == 0, "preset %d: no tree within 40 m is ever drawn as its simple model (nearest simple tree seen: %.0f m)" % [q, first_simple])
		_ok(gap == 0, "preset %d: each cell's full and simple model overlap by at most 2.5 m (no hole)" % q)
	lv.queue_free()

func _run() -> void:
	await create_timer(0.5, true, false, true).timeout
	await _engine_rule()
	await _grid()
	print("treegrid: ", checks - fails, "/", checks, " passed, ", fails, " FAIL")
	quit(1 if fails > 0 else 0)
