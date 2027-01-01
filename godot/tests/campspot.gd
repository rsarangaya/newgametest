extends RefCounted
# The perf spot of the new camps (MX.2 stage B), shared by perf.gd and perfprobe.gd: stand the player in the Downs looking east at the camps and the
# Hill Giant, and make sure at least WANT monsters are alive in view (the camps' own, topped up with their mix).
const World := preload("res://scripts/world.gd")
const Monster := preload("res://scripts/monster.gd")
const AT := Vector2(448.0, 118.0)
const WANT := 32
const REAL_AT := Vector2(430.0, 190.0)             # the camps' own monsters only: looking north, where the most of them are in one view
const REAL_YAW := 0.393
const MIX := ["goblin", "goblin_archer", "hobgoblin", "wolf", "boar", "goblin", "orc", "bat", "slime", "skeleton"]

static func in_view(main: Node) -> Array:
	var cam := main.get_viewport().get_camera_3d()
	return main.get_tree().get_nodes_in_group("monsters").filter(func(m):
		return m.alive() and m.global_position.distance_to(cam.global_position) < 90.0 and cam.is_position_in_frustum(m.global_position + Vector3.UP * 0.5))

static func stand(main: Node, at := AT, yaw := -PI * 0.5) -> void:
	var p = main.player
	p.global_position = Vector3(at.x, World.height(at.x, at.y) + 0.2, at.y)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = -0.12
	p.iframe = 1.0e9

# spawns the extras ahead of him; call once the camps have filled. Returns the extras (to free them)
static func top_up(main: Node) -> Array:
	var out: Array = []
	var i := 0
	while in_view(main).size() < WANT and i < 60:
		var q := AT + Vector2(14.0 + float(i % 6) * 5.0, (float((i / 6) % 7) - 3.0) * 4.0 + float(i % 2) * 2.0)
		var m: CharacterBody3D = Monster.new()
		var pos := Vector3(q.x, World.height(q.x, q.y) + 0.2, q.y)
		m.position = pos                                   # as zonecamps.gd: placed before it enters the world
		main.add_child(m)
		m.setup(str(MIX[i % MIX.size()]), pos, 100 + i)
		m.set_camp_level(World.camp_level(q))
		m.player = main.player
		out.append(m)
		i += 1
	return out
