extends SceneTree
# Prints the posture corrections (angle per bone) and whether clip keys change, plus rest segment directions.
func _initialize() -> void:
	var src: Node3D = (load("res://assets/anim/ual_standard.glb") as PackedScene).instantiate()
	var m: Node3D = (load("res://models/player.glb") as PackedScene).instantiate()
	var ssk: Skeleton3D = src.find_child("GeneralSkeleton", true, false)
	var tsk: Skeleton3D = m.find_child("GeneralSkeleton", true, false)
	for pr in [["Hips", "Spine"], ["UpperChest", "Neck"], ["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"]]:
		var ds := (ssk.get_bone_global_rest(ssk.find_bone(pr[1])).origin - ssk.get_bone_global_rest(ssk.find_bone(pr[0])).origin).normalized()
		var dt := (tsk.get_bone_global_rest(tsk.find_bone(pr[1])).origin - tsk.get_bone_global_rest(tsk.find_bone(pr[0])).origin).normalized()
		print("%-14s src %s  tgt %s  angle %.1f" % [pr[0], ds.snapped(Vector3.ONE * 0.01), dt.snapped(Vector3.ONE * 0.01), rad_to_deg(ds.angle_to(dt))])
	var a: Animation = src.find_child("AnimationPlayer", true, false).get_animation("Idle").duplicate(true)
	var ti := a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_ROTATION_3D)
	print("hips track ", ti, " keys ", a.track_get_key_count(ti) if ti >= 0 else -1, " compressed ", a.track_is_compressed(ti) if ti >= 0 else false)
	print("track paths sample: ", a.track_get_path(0), " type ", a.track_get_type(0))
	print("hips rest basis src ", ssk.get_bone_global_rest(ssk.find_bone("Hips")).basis.get_euler().snapped(Vector3.ONE * 0.01), " tgt ", tsk.get_bone_global_rest(tsk.find_bone("Hips")).basis.get_euler().snapped(Vector3.ONE * 0.01))
	quit()
