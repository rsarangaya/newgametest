extends SceneTree
# Plays the same clip on the animation pack's own skeleton and on the player model and prints where the upper arm,
# forearm and thigh point (world directions), to compare retargeting results.
const BONES := [["LeftUpperArm", "LeftLowerArm"], ["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Neck", "Head"]]
var clip := "Idle"

func _initialize() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		clip = OS.get_cmdline_user_args()[0]
	var src: Node3D = (load("res://assets/anim/ual_standard.glb") as PackedScene).instantiate()
	root.add_child(src)
	var lib: AnimationLibrary = null
	var sap: AnimationPlayer = src.find_child("AnimationPlayer", true, false)
	for n in ["player", "npc_office_worker"]:
		var m: Node3D = (load("res://models/" + n + ".glb") as PackedScene).instantiate()
		root.add_child(m)
		m.position.x = 5
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		var l := AnimationLibrary.new()
		l.add_animation(clip, sap.get_animation(clip))
		ap.add_animation_library("", l)
		ap.play(clip)
		ap.seek(0.5, true)
		_report(n, m)
		ap.stop()
		ap.seek(0, true)
		var sk: Skeleton3D = m.find_child("GeneralSkeleton", true, false)
		sk.reset_bone_poses()
		_report(n + " REST", m)
		m.queue_free()
	sap.play(clip)
	sap.seek(0.5, true)
	_report("UAL source", src)
	sap.stop()
	var ssk: Skeleton3D = src.find_child("GeneralSkeleton", true, false)
	ssk.reset_bone_poses()
	_report("UAL REST", src)
	quit()

func _report(label: String, n: Node) -> void:
	var sk: Skeleton3D = n.find_child("GeneralSkeleton", true, false)
	var s := ""
	for b in BONES:
		var a := sk.find_bone(b[0])
		var c := sk.find_bone(b[1])
		if a < 0 or c < 0:
			s += "%s ? " % b[0]
			continue
		var pa := sk.global_transform * sk.get_bone_global_pose(a).origin
		var pc := sk.global_transform * sk.get_bone_global_pose(c).origin
		var d := (pc - pa).normalized()
		s += "%s (%.2f %.2f %.2f)  " % [b[0], d.x, d.y, d.z]
	for hb in ["Neck", "Head", "UpperChest"]:
		var hi := sk.find_bone(hb)
		var gb: Basis = (sk.global_transform * sk.get_bone_global_pose(hi)).basis.orthonormalized()
		var gr: Basis = (sk.global_transform * sk.get_bone_global_rest(hi)).basis.orthonormalized()
		s += "| %s pose.y %s rest.y %s " % [hb, gb.y.snapped(Vector3.ONE * 0.01), gr.y.snapped(Vector3.ONE * 0.01)]
	print("%-22s %s" % [label, s])
