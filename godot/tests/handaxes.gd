extends SceneTree
var main: Node
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()
func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	p.stats.set_class("mage")
	p.equip_class()
	p.combat_t = 30.0
	await create_timer(1.0).timeout
	var rig = main.rig_node
	for slot in [rig.sword, rig.offhand]:
		var b: Basis = rig.global_basis.orthonormalized().inverse() * slot.get_parent().global_basis.orthonormalized()
		print("slot ", slot.get_parent().name, " X=", b.x.snapped(Vector3.ONE * 0.01), " Y=", b.y.snapped(Vector3.ONE * 0.01), " Z=", b.z.snapped(Vector3.ONE * 0.01))
	print("rig forward test: head local z of rig? facing: ", rig.global_basis.z)
	quit()
