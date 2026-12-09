extends SceneTree
# Times test_move for one monster against the world, then with the ground collider or the scenery body removed.
var main: Node
var f := 0
func _initialize() -> void:
	main = load("res://main.tscn").instantiate()
	root.add_child(main)

func bench(m: CharacterBody3D, label: String) -> void:
	var t0 := Time.get_ticks_usec()
	for i in 200:
		m.test_move(m.global_transform, Vector3(0.05, -0.02, 0.03))
	print("%-28s %.1f us per test_move" % [label, (Time.get_ticks_usec() - t0) / 200.0])

func _physics_process(_dt: float) -> bool:
	f += 1
	if f < 60:
		return false
	var mons := get_nodes_in_group("monsters")
	for n in mons:
		n.set_physics_process(false)
	var m: CharacterBody3D = mons[0]
	print("monster ", m.kind, " at ", m.global_position, "  shapes on scenery body: ", main.hud_node.level.solid_body.get_child_count())
	bench(m, "world")
	bench(main.player, "player")
	var ground: StaticBody3D = null
	for c in main.hud_node.level.get_children():
		if c is StaticBody3D and c != main.hud_node.level.solid_body:
			ground = c
	main.hud_node.level.remove_child(ground)
	return f > 62 if _two(m) else true

func _two(m) -> bool:
	bench(m, "no ground collider")
	main.hud_node.level.remove_child(main.hud_node.level.solid_body)
	bench(m, "no ground, no scenery")
	return true
