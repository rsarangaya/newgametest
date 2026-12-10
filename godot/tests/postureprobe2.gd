extends SceneTree
func _initialize() -> void:
	var src: Node3D = (load("res://assets/anim/ual_standard.glb") as PackedScene).instantiate()
	root.add_child(src)
	var m: Node3D = (load("res://models/player.glb") as PackedScene).instantiate()
	root.add_child(m)
	var ssk: Skeleton3D = src.find_child("GeneralSkeleton", true, false)
	var tsk: Skeleton3D = m.find_child("GeneralSkeleton", true, false)
	var sap: AnimationPlayer = src.find_child("AnimationPlayer", true, false)
	var l := AnimationLibrary.new()
	var a: Animation = sap.get_animation("Idle").duplicate(true)
	l.add_animation("Idle", a)
	var ti := a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_ROTATION_3D)
	var before: Quaternion = a.track_get_key_value(ti, 0)
	load("res://scripts/character.gd")._posture_fix(l, ssk, tsk)
	print("hips key0 before ", before, " after ", a.track_get_key_value(ti, 0))
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.add_animation_library("", l)
	ap.play("Idle")
	ap.seek(0.5, true)
	sap.play("Idle")
	sap.seek(0.5, true)
	ap.pause()
	sap.pause()
	_measure(ssk, tsk)

func _measure(ssk: Skeleton3D, tsk: Skeleton3D) -> void:
	await process_frame
	await process_frame
	for pr in [["Hips", "Spine"], ["UpperChest", "Neck"], ["Neck", "Head"], ["LeftUpperLeg", "LeftLowerLeg"]]:
		var s := (ssk.get_bone_global_pose(ssk.find_bone(pr[1])).origin - ssk.get_bone_global_pose(ssk.find_bone(pr[0])).origin).normalized()
		var t := (tsk.get_bone_global_pose(tsk.find_bone(pr[1])).origin - tsk.get_bone_global_pose(tsk.find_bone(pr[0])).origin).normalized()
		print("%-14s src %s tgt %s" % [pr[0], s.snapped(Vector3.ONE * 0.01), t.snapped(Vector3.ONE * 0.01)])
	quit()
