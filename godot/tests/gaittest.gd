extends SceneTree
# Windowed: the wolf's Trot and Gallop clips (made by tools/blender/make_wolf_gait.py) run at a rate that follows its ground speed (monster.gd "walk_v"/"run_v"): wild and as a tamed partner, at 1.5 to 9 m/s.
# Foot speed in ground contact = the clip's measured ground speed x the clip rate; it must be within 25% of the body speed at every speed.
# Also: walk and run switch once each way over a speed ramp, and a frame strip at trot and at gallop.
# The giant rat (M4.3a) is the same model at about half size with its speeds scaled by the size: the same checks run for it at scaled speeds.
# Run: godot --path godot --quit-after 3000 -s res://tests/gaittest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
var out := "user://gait"
var fails := 0
var floor_body: StaticBody3D

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func mk(tamed: bool, kind := "wolf") -> Node3D:
	var m: Node3D = Monster.new()
	root.add_child(m)
	m.setup(kind, Vector3(0, 0.1, 0), 7)
	m.state = "wander"
	m.set_physics_process(false)                       # driven by hand below
	m.set_process(false)
	m.tamed = tamed
	return m

# the measured stride speed of the clip at rate 1: a foot-bone's travel while it is on the ground (lowest 3% of its height range)
func stride_v(m: Node3D, role: String) -> float:
	var sk := m.model.find_child("Skeleton3D", true, false) as Skeleton3D
	var c: String = m.clips[role]
	m.ap.play(c)
	var len: float = m.ap.get_animation(c).length
	var n := 200
	var tot := 0.0
	var feet := 0
	for foot in ["Bone.010_end", "Bone.013_end", "Bone.016_end", "Bone.019_end"]:
		var bi := sk.find_bone(foot)
		var pts: Array = []
		for i in n + 1:
			m.ap.seek(len * float(i) / n, true)
			sk.force_update_all_bone_transforms()
			pts.append(sk.global_transform * sk.get_bone_global_pose(bi).origin)
		var lo := 1e9
		var hi := -1e9
		for p in pts:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		var t := 0.0
		var k := 0
		for i in n:
			if pts[i].y < lo + (hi - lo) * 0.03:
				var d: Vector3 = pts[i + 1] - pts[i]
				t += Vector2(d.x, d.z).length() / (len / n)
				k += 1
		tot += t / maxf(k, 1)
		feet += 1
	return tot / feet

func drive(m: Node3D, v: float, secs: float) -> void:
	var t := 0.0
	while t < secs:
		await physics_frame
		m._locomote(1.0 / 60.0, Vector3.FORWARD, v)
		m.global_position.z -= 0.0       # (the body moves by move_and_slide)
		t += 1.0 / 60.0

func _run() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	root.add_child(env)
	floor_body = StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2000, 1, 2000)
	cs.shape = bx
	floor_body.add_child(cs)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(light)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	await process_frame
	for kt in [["wolf", false], ["wolf", true], ["rat", false], ["rat", true], ["boar", false], ["boar", true]]:
		var tamed: bool = kt[1]
		var kind: String = kt[0]
		var tag := ("partner" if tamed else "wild") + ("" if kind == "wolf" else " " + kind)
		var m: Node3D = mk(tamed, kind)
		var sc: float = float(m.spec.walk_v) / 0.93          # 1 for the wolf: the rat's speeds are scaled by its size
		await process_frame
		var svs := {"walk": stride_v(m, "walk"), "run": stride_v(m, "run")}
		print("measured clip ground speed at rate 1: trot %.3f m/s (spec walk_v %.2f), gallop %.3f m/s (spec run_v %.2f)" % [svs.walk, m.spec.walk_v, svs.run, m.spec.run_v])
		check(absf(svs.walk - float(m.spec.walk_v)) < float(m.spec.walk_v) * 0.15, "%s: spec walk_v within 15%% of the measured trot speed" % tag)
		check(absf(svs.run - float(m.spec.run_v)) < float(m.spec.run_v) * 0.15, "%s: spec run_v within 15%% of the measured gallop speed" % tag)
		var cap: float = float(m.spec.gait_max)
		var seen: Array = []
		for v0 in [1.5, 3.0, 5.0, 7.0, 9.0]:
			var v: float = v0 * sc
			await drive(m, v, 1.5)
			var hs := Vector2(m.velocity.x, m.velocity.z).length()
			var rate: float = m.ap.speed_scale
			var foot: float = float(svs.run if m.gait_run else svs.walk) * rate
			var capped := rate >= cap - 0.001
			print("%s want %.1f body %.2f m/s rate %.2f foot %.2f m/s role %s%s" % [tag, v, hs, rate, foot, "run" if m.gait_run else "walk", " (capped)" if capped else ""])
			check(hs > v * 0.9, "%s: the body reaches %.1f m/s" % [tag, v])
			check(absf(foot - hs) <= hs * 0.25, "%s: foot speed within 25%% of the body at %.1f m/s" % [tag, v])
			seen.append(m.gait_run)
		# a ramp up and down: walk -> run -> walk switch once each way
		var flips := 0
		var last: bool = false
		for v0 in [0.8, 1.2, 1.5, 1.7, 1.8, 2.0, 2.4, 3.0, 2.4, 2.0, 1.8, 1.7, 1.5, 1.2, 0.8]:
			await drive(m, v0 * sc, 0.7)
			if m.gait_run != last:
				flips += 1
				last = m.gait_run
		check(flips == 2, "%s: walk and run switch once each way over a ramp (%d switches)" % [tag, flips])
		# frame strip: 6 frames at walk and at run
		if not tamed and kind == "wolf":
			for mode in [["trot", 1.5], ["gallop", 5.0]]:
				await drive(m, float(mode[1]), 1.0)
				for i in 6:
					var p: Vector3 = m.global_position
					cam.global_position = p + Vector3(2.2, 0.7, 0.0)
					cam.look_at(p + Vector3(0, 0.45, 0))
					await drive(m, float(mode[1]), 0.07)
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(out.path_join("%s_%d.png" % [mode[0], i]))
		m.queue_free()
		await process_frame
	print("gaittest: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
