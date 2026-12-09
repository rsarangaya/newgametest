extends SceneTree
# Prints each monster model's materials: type, colour, texture, vertex colours.
func _initialize() -> void:
	for k in ["slime", "wolf", "greendemon", "skeleton", "bat", "yeti"]:
		var n: Node = (load("res://assets/monsters/" + k + ".glb") as PackedScene).instantiate()
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = mi.mesh
			for s in m.get_surface_count():
				var mat = m.surface_get_material(s)
				var has_col: bool = m.surface_get_format(s) & Mesh.ARRAY_FORMAT_COLOR != 0
				var info := "null"
				if mat is StandardMaterial3D:
					info = "albedo %s tex %s vcol %s" % [mat.albedo_color, mat.albedo_texture != null, mat.vertex_color_use_as_albedo]
				print("%-10s %-14s s%d  %s  mesh-colors %s" % [k, mi.name, s, info, has_col])
		n.free()
	quit()
