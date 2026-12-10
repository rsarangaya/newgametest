extends SceneTree
# Prints each surface of a kit model: material name, vertex count, bounds (to check surfaces get the right material).
func _initialize() -> void:
	var f: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "res://assets/village/house_small.glb"
	var n: Node = (load(f) as PackedScene).instantiate()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		for s in m.get_surface_count():
			var mat = m.surface_get_material(s)
			var a := m.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var box := AABB(vs[0], Vector3.ZERO)
			for v in vs:
				box = box.expand(v)
			print("surf %d  %-16s verts %5d  y %.1f..%.1f" % [s, mat.resource_name if mat else "-", vs.size(), box.position.y, box.end.y])
	quit()
