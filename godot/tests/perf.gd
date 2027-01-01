extends SceneTree
# Counts what the level puts in front of the renderer: mesh instances, physics bodies, triangles.
func _initialize() -> void:
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var mi := 0
	var tris := 0
	var bodies := 0
	var shapes := 0
	var outlined := 0
	var stack: Array = [main]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children(): stack.append(c)
		if n is MeshInstance3D:
			mi += 1
			var m: Mesh = n.mesh
			if m is PrimitiveMesh:
				var a: Array = (m as PrimitiveMesh).get_mesh_arrays()
				var ix = a[Mesh.ARRAY_INDEX]
				tris += (ix.size() if ix != null else a[Mesh.ARRAY_VERTEX].size()) / 3
			elif m is ArrayMesh and m.get_surface_count() > 0:
				var a2: Array = (m as ArrayMesh).surface_get_arrays(0)
				var ix2 = a2[Mesh.ARRAY_INDEX]
				tris += (ix2.size() if ix2 != null else a2[Mesh.ARRAY_VERTEX].size()) / 3
			var mat = n.material_override
			if mat and mat.next_pass: outlined += 1
		if n is StaticBody3D: bodies += 1
		if n is CollisionShape3D: shapes += 1
	var CampSpot = load("res://tests/campspot.gd")                      # the new camps' spot (MX.2 stage B)
	main.hud_node.playing = true
	CampSpot.stand(main)
	for i in 200:
		await physics_frame
	var extra: Array = CampSpot.top_up(main)
	for i in 30:
		await physics_frame
	var seen: Array = CampSpot.in_view(main)
	var mm := 0
	var mt := 0
	for m in seen:
		for g in m.find_children("*", "MeshInstance3D", true, false):
			if g.is_visible_in_tree() and g.mesh != null:
				mm += 1
				for s in g.mesh.get_surface_count():
					var a: Array = g.mesh.surface_get_arrays(s)
					var ix = a[Mesh.ARRAY_INDEX]
					mt += (ix.size() if ix != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	print("camps spot: %d monsters in view (%d topped up), %d mesh instances, %d triangles" % [seen.size(), extra.size(), mm, mt])
	print("mesh instances %d (with an outline pass %d)  triangles %d  static bodies %d  collision shapes %d" % [mi, outlined, tris, bodies, shapes])
	quit()
