extends SceneTree
func _initialize() -> void:
	var s: Node = (load("res://assets/anim/ual_standard.glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = s.get_node("AnimationPlayer")
	print("libraries ", ap.get_animation_library_list())
	var lib := ap.get_animation_library("")
	print("count ", lib.get_animation_list().size())
	var a := lib.get_animation("Sword_Attack")
	print("Sword_Attack length %.2f tracks %d" % [a.length, a.get_track_count()])
	for i in mini(6, a.get_track_count()):
		print("  ", a.track_get_path(i), " type ", a.track_get_type(i))
	print("skeleton ", s.find_child("GeneralSkeleton", true, false))
	quit()
