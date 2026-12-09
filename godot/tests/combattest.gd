extends SceneTree
# Headless combat check: stand by the slime camp, keep attacking the nearest slime, report damage, kills, XP and damage taken.
var main: Node
var p
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
func _physics_process(_dt: float) -> bool:
	f += 1
	if p == null:
		p = main.player
	if f == 20:
		p.global_position = Vector3(70, 0.3, -63)
	if f > 40:
		var best = null
		var bd := 1e9
		for m in p.get_tree().get_nodes_in_group("monsters"):
			if m.alive() and m.kind == "slime" and m.global_position.distance_to(p.global_position) < bd:
				bd = m.global_position.distance_to(p.global_position)
				best = m
		if best:
			var d: Vector3 = best.global_position - p.global_position
			p.yaw = atan2(-d.x, -d.z)
			if bd > 1.6:
				Input.action_press("fwd")
			else:
				Input.action_release("fwd")
			if f % 20 == 0:
				Input.action_press("attack")
			elif f % 20 == 2:
				Input.action_release("attack")
	if f % 120 == 0:
		var n := 0
		for m in p.get_tree().get_nodes_in_group("monsters"):
			if m.alive() and m.kind == "slime" and m.global_position.distance_to(Vector3(70, 0, -70)) < 25.0:
				n += 1
		print("t%d  hp %d/%d  lv %d xp %d  money %d  slimes alive near camp %d  stamina %d" % [f / 60, p.stats.hp, p.stats.max_hp(), p.stats.level, p.stats.xp, p.money, n, p.stats.sp])
	return f > 1500
