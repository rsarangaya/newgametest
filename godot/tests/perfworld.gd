extends SceneTree
# Windowed probe for the big world (MX.1): level build time, frame time, draws, triangles (all and the terrain's) and switched-on scatter
# nodes at fixed spots. Run: bash tools/test.sh --window perfworld -- <out dir> <quality 0|1|2>
const Settings := preload("res://scripts/settings.gd")
const World := preload("res://scripts/world.gd")
# name: [x, z, yaw]
const SPOTS := {"town": [0.0, 13.0, 0.0], "farwest": [-200.0, 0.0, 1.2], "farsouth": [60.0, 200.0, 0.0], "south": [120.0, 340.0, 0.6],
	"east": [450.0, 60.0, 1.57], "northeast": [430.0, -300.0, -0.6], "pass_e": [680.0, 40.0, -1.57], "beach": [-200.0, 300.0, 1.57],
	"lake": [128.0, 319.0, -1.57], "crags_road": [262.0, -128.0, -0.72], "pass_ne": [515.0, -458.0, -0.46]}
var main: Node
var p

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var a := OS.get_cmdline_user_args()
	Settings.defaults()
	Settings.quality = int(a[1]) if a.size() > 1 else 1
	Settings.quality_chosen = true
	Settings.save_file()
	var scn: PackedScene = load("res://main.tscn")
	var t0 := Time.get_ticks_usec()
	main = scn.instantiate()
	root.add_child(main)
	_run(t0)

func _prims() -> int:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func a_has(w: String) -> bool:
	return w in OS.get_cmdline_user_args()

func _scatter() -> Array:                              # [switched on by the web's rule from the camera, total]
	var lv = main.level_node
	var cam := root.get_camera_3d()
	lv._cull_prev = Vector3(1e9, 0, 0)
	lv._cull_scatter(cam.global_position)
	var on := 0
	var total := 0
	var kinds := {}
	for d in lv.detail_nodes:
		total += 1
		if not kinds.has(d[1]):
			kinds[d[1]] = 0
		if (d[0] as MultiMeshInstance3D).visible:
			on += 1
			kinds[d[1]] += 1
	return [on, total, kinds]

func _run(t0: int) -> void:
	await process_frame                                # the level builds in _ready, before the first frame
	print("quality %d  main scene build %.0f ms" % [Settings.quality, (Time.get_ticks_usec() - t0) / 1000.0])
	await create_timer(3.0).timeout
	p = main.player
	var lv = main.level_node
	if main.hud_node.md != null:
		print("map draw commands %.0f ms" % main.hud_node.md.build_ms)
	lv._cull_on = true                                 # as on the web
	var terrain := []
	for mi in lv.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override == lv.terrain_mat:
			terrain.append(mi)
	if lv.has_method("build_patch"):                   # the cost of one streamed grass patch (one is built a frame while walking)
		var worst := 0.0
		var sum := 0.0
		for k in [Vector2i(2, 5), Vector2i(6, 1), Vector2i(5, -5), Vector2i(1, 5), Vector2i(7, 3)]:
			var t2 := Time.get_ticks_usec()
			lv.build_patch(k)
			var d := (Time.get_ticks_usec() - t2) / 1000.0
			sum += d
			worst = maxf(worst, d)
			lv._drop_patch(k)
		print("patch build: average %.1f ms, worst %.1f ms" % [sum / 5.0, worst])
	for id in SPOTS:
		if a_has("kinds") and id != "town":
			continue
		var s: Array = SPOTS[id]
		if absf(s[0]) > 240.0 or absf(s[1]) > 240.0:
			if not (World as Script).get_script_constant_map().has("X0"):
				continue
		p.global_position = Vector3(s[0], World.height(s[0], s[1]) + 0.3, s[1])
		p.velocity = Vector3.ZERO
		p.yaw = s[2]
		p.pitch = -0.1
		await create_timer(2.0).timeout
		var sc := _scatter()
		await create_timer(0.3).timeout
		var t1 := Time.get_ticks_usec()
		var n := 0
		while Time.get_ticks_usec() - t1 < 2000000:
			await process_frame
			n += 1
		var ms := (Time.get_ticks_usec() - t1) / 1000.0 / n
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		for t in terrain:
			t.visible = false
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var prims2 := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		for t in terrain:
			t.visible = true
		print("SPOT %-10s %6.2f ms  draws %4d  tris %7d  terrain tris %6d  scatter on %d of %d" % [id, ms, draws, prims, prims - prims2, sc[0], sc[1]])
		print("     ", sc[2])
		if id == "town" and a_has("kinds"):
			lv._cull_on = false
			var groups := {}
			for k in sc[2]:
				groups[k] = lv.detail_nodes.filter(func(d): return d[1] == k).map(func(d): return d[0])
			var all := []
			for g in groups.values():
				all.append_array(g)
			groups["ALL scatter"] = all
			groups["level meshes"] = lv.get_children().filter(func(n): return n is MeshInstance3D and n.material_override != lv.terrain_mat)
			groups["not the level"] = main.get_children().filter(func(n): return n != lv and n is Node3D)
			for k in groups:
				var ref := await _prims()
				var was: Array = groups[k].map(func(m): return m.visible)
				for m in groups[k]:
					m.visible = false
				var after := await _prims()
				for i in groups[k].size():
					groups[k][i].visible = was[i]
				print("     - ", k, "  tris ", ref - after, " of ", ref)
	if lv.has_method("_job_step"):                     # running across new land: what growing the grass costs a frame
		for run in [[Vector2(60, 196), Vector2(60, 440)], [Vector2(250, 37), Vector2(660, 40)], [Vector2(-165, 420), Vector2(-165, 160)]]:
			var a: Vector2 = run[0]
			var b: Vector2 = run[1]
			p.global_position = Vector3(a.x, World.height(a.x, a.y) + 0.3, a.y)
			p.yaw = atan2(a.x - b.x, a.y - b.y)
			await create_timer(1.5).timeout
			lv.patch_worst_us = 0
			var frame_worst := 0.0
			var sum := 0.0
			var n := int(a.distance_to(b) / 0.25)          # (15 m/s at 60 frames a second: faster than a sprint)
			var last := Time.get_ticks_usec()
			for i in n:
				var q := a.lerp(b, float(i) / n)
				p.global_position = Vector3(q.x, World.height(q.x, q.y) + 0.3, q.y)
				p.velocity = Vector3.ZERO
				await process_frame
				var now := Time.get_ticks_usec()
				frame_worst = maxf(frame_worst, (now - last) / 1000.0)
				sum += (now - last) / 1000.0
				last = now
			print("RUN %s -> %s: grass worst %.1f ms in a frame, frames average %.1f ms, worst %.1f ms, %d squares standing" % [a, b, lv.patch_worst_us / 1000.0, sum / n, frame_worst, lv.patches.size()])
	quit()
