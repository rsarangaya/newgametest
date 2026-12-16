extends SceneTree
# The townsfolk walk on the height field (npc.gd _walk) and ask World.block for houses, stalls, trees and the wall. Checks, in a real town:
#  1. they stay on the ground (feet within 5 cm of the height field), 2. they never stand inside something solid (the physics space is asked
#  with a capsule: a house, a stall, a tree, the wall), 3. a townsperson sent at a wall stops at it, 4. one that the player stands on makes way,
#  5. they really walk (not frozen), 6. the other townsfolk and the player keep their distance.
# Run: godot --path godot --quit-after 4000 -s res://tests/npcwalk.gd -- <out dir>
const World := preload("res://scripts/world.gd")
var main: Node
var pl: Node3D
var folk: Array = []
var fails := 0
var lines: PackedStringArray = []
var out := "user://npcwalk"

func say(s: String) -> void:
	print(s)
	lines.append(s)

func check(ok: bool, what: String) -> void:
	say(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait_phys(n: int) -> void:
	for i in n:
		await physics_frame

# is a townsperson's capsule (raised 0.25 m so the ground itself does not count) touching anything on the world layer?
func solid_hit(p: Vector3) -> int:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 1.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform = Transform3D(Basis(), p + Vector3(0, 0.25 + 0.6, 0))
	q.collision_mask = 1
	return space.intersect_shape(q, 4).size()

func _run() -> void:
	await wait_phys(30)
	pl = main.player
	folk = main.people_list
	check(folk.size() >= 8, "there are townsfolk (%d)" % folk.size())
	var blocked := 0
	for b in World.block:
		blocked += 1 if b != 0 else 0
	check(blocked > 500, "the blocking grid has cells (%d of %d)" % [blocked, World.block.size()])
	# the player is parked on the square (townsfolk further than 75 m from it stand still)
	pl.global_position = Vector3(0, World.height(0, 6) + 0.3, 6)
	pl.velocity = Vector3.ZERO
	var start: Array = []
	for n in folk:
		start.append(n.global_position)
	var worst_y := 0.0
	var hits := 0
	var samples := 0
	var inside_grid := 0
	var near_pairs := 0
	var travelled := 0.0
	var last: Array = start.duplicate()
	var frames := 900                                           # 15 s
	for f in frames:
		await physics_frame
		for k in folk.size():
			var n: Node3D = folk[k]
			var p: Vector3 = n.global_position
			worst_y = maxf(worst_y, absf(p.y - World.height(p.x, p.z)))
			travelled += Vector2(p.x - last[k].x, p.z - last[k].z).length()
			last[k] = p
			if f > 120:
				if World.block_at(p.x, p.z):
					inside_grid += 1
				if f % 6 == k % 6:
					samples += 1
					if solid_hit(p) > 0:
						hits += 1
				for j in range(k + 1, folk.size()):
					if Vector2(p.x - folk[j].global_position.x, p.z - folk[j].global_position.z).length() < 0.45:
						near_pairs += 1
	check(worst_y < 0.05, "townsfolk stay on the ground (worst height error %.3f m)" % worst_y)
	check(travelled > 20.0, "townsfolk walk (%.0f m in total in 15 s)" % travelled)
	check(float(hits) <= 0.01 * samples, "townsfolk are not inside anything solid (%d of %d capsule checks)" % [hits, samples])
	check(inside_grid == 0, "townsfolk never stand in a blocked cell after the first 2 s (%d samples)" % inside_grid)
	check(near_pairs < 40, "townsfolk keep apart (%d frames with two closer than 0.45 m)" % near_pairs)
	# 3. sent at a wall: the nearest tall box collider in the town, approached head-on
	var level: Node3D = main.level_node
	var box: CollisionShape3D = null
	var best := 1e9
	for c in level.solid_body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var bs: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size
			var o: Vector3 = (c as CollisionShape3D).transform.origin
			var d := Vector2(o.x, o.z).length()
			if bs.y > 2.0 and bs.x > 3.0 and bs.z > 3.0 and d > 20.0 and d < 45.0 and d < best:
				best = d
				box = c
	check(box != null, "found a house to walk into")
	if box:
		var t: Transform3D = box.transform
		var bs2: Vector3 = (box.shape as BoxShape3D).size
		var walker: Node3D = folk[0]
		walker.gait = "normal"
		walker.walk_speed = 1.4
		# stand 3 m outside the box's -z... face (in the box's own frame), aim at its centre
		var outside := t * Vector3(0, -bs2.y * 0.5, bs2.z * 0.5 + 3.0)
		walker.global_position = Vector3(outside.x, World.height(outside.x, outside.z), outside.z)
		walker.velocity = Vector3.ZERO
		walker.wait = 0.0
		var centre := t.origin
		var inside := 0
		for f in 360:
			walker.target = Vector3(centre.x, 0, centre.z)
			walker.wait = 0.0
			await physics_frame
			var lp: Vector3 = t.affine_inverse() * Vector3(walker.global_position.x, t.origin.y, walker.global_position.z)
			if absf(lp.x) < bs2.x * 0.5 - 0.05 and absf(lp.z) < bs2.z * 0.5 - 0.05:
				inside += 1
		check(inside == 0, "a townsperson sent at a house stops at the wall (%d frames inside it)" % inside)
	# 4. the player stands on a townsperson: they walk away
	var w2: Node3D = folk[3]
	w2.wait = 5.0
	var spot := Vector3(0, 0, 24)
	w2.global_position = Vector3(spot.x, World.height(spot.x, spot.z), spot.z)
	w2.velocity = Vector3.ZERO
	await wait_phys(5)
	pl.global_position = w2.global_position + Vector3(0.25, 0.1, 0)
	pl.velocity = Vector3.ZERO
	await wait_phys(150)
	var d_after := Vector2(w2.global_position.x - pl.global_position.x, w2.global_position.z - pl.global_position.z).length()
	check(d_after > 0.7, "a townsperson the player stands against makes way (%.2f m apart after 2.5 s)" % d_after)
	var f := FileAccess.open(out.path_join("npcwalk.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines))
	say("npcwalk: %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
