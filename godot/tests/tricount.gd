extends SceneTree
# Counts triangles and mesh instances by owner (level, player, each NPC model, each monster kind) to find what makes frames slow.
var main: Node
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func _tris(mi: MeshInstance3D) -> int:
	var n := 0
	if mi.mesh == null:
		return 0
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		n += (idx.size() if idx != null and idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return n

func _process(_dt: float) -> bool:
	f += 1
	if f < 30:
		return false
	var by := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var key := "level/other"
		var n: Node = mi
		while n and n != main:
			if n.get_script() and str(n.get_script().resource_path).contains("monster"):
				key = "monster " + n.kind
				break
			if n.get_script() and str(n.get_script().resource_path).contains("npc"):
				key = "npcs"
				break
			if n == main.player:
				key = "player"
				break
			n = n.get_parent()
		if not by.has(key):
			by[key] = [0, 0, 0]
		by[key][0] += 1
		by[key][1] += _tris(mi)
		by[key][2] += mi.get_surface_override_material_count() if mi.mesh else 0
	var big := []
	for mi in main.find_children("*", "MeshInstance3D", true, false):
		big.append([_tris(mi), str(mi.get_path()).trim_prefix(str(main.get_path())), mi.cast_shadow, mi.mesh.get_class()])
	big.sort_custom(func(a, b): return a[0] > b[0])
	for b in big.slice(0, 14):
		print("  top: %7d  %s  shadow %d  %s" % b)
	for k in by:
		print("%-18s meshes %4d  triangles %7d  surfaces %d" % [k, by[k][0], by[k][1], by[k][2]])
	return true
