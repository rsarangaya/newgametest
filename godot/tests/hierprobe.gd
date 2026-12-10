extends SceneTree
# Prints parent, rest direction and animated direction of the shoulder/arm bones on the source and target skeletons.
func _initialize() -> void:
	for f in ["res://assets/anim/ual_standard.glb", "res://models/player.glb"]:
		var n: Node3D = (load(f) as PackedScene).instantiate()
		root.add_child(n)
		var sk: Skeleton3D = n.find_child("GeneralSkeleton", true, false)
		for b in ["LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand"]:
			var i := sk.find_bone(b)
			var p := sk.get_bone_parent(i)
			var rest := sk.get_bone_global_rest(i)
			print("%-12s %-14s parent %-14s rest origin %s  basis.y %s" % [f.get_file().left(10), b, sk.get_bone_name(p) if p >= 0 else "-", rest.origin.snapped(Vector3.ONE * 0.01), rest.basis.y.snapped(Vector3.ONE * 0.01)])
		n.queue_free()
	quit()
