extends SceneTree
# Windowed, real keys: aimed arts follow the camera crosshair (screen centre), not the body's facing.
# (a) a small slime off to the side is hit by Fire Bolt and Ice Lance; (b) of two goblins the camera's one is hit, not the other;
# (c) Charged Shot hits a slime; (d) Thunder lands where the crosshair is, not on the closer goblin; (e) the crosshair shows for a Mage in
# combat, not for a Swordsman; lock-on beats the crosshair unless the crosshair is on another monster.
# Run: godot --path godot -s res://tests/aimtest.gd -- <dir>
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://aim"
var fails := 0
var main: Node
var p

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func tap(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await wait(0.06)
	var u := InputEventKey.new()
	u.keycode = k
	u.physical_keycode = k
	u.pressed = false
	Input.parse_input_event(u)

func spawn(kind: String, at: Vector3, vit := 60) -> Node3D:
	var m: Node3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, randi())
	m.player = p
	m.stats.base.VIT = vit
	m.stats.full()
	m.state = "wander"
	return m

func clear() -> void:
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await wait(0.2)

# point the camera (yaw and pitch) so the screen centre is on `pt`; the camera sits over the shoulder, so iterate
func look(pt: Vector3) -> void:
	for i in 4:
		var cam := root.get_viewport().get_camera_3d()
		var d: Vector3 = pt - cam.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await wait(0.12)

func ready_up(cls: String) -> void:
	await clear()
	p.stats.set_class(cls)
	p.equip_class()
	p.stats.full()
	p.lock_target = null
	p.global_position = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	p.velocity = Vector3.ZERO
	p.art_cd.clear()
	await wait(0.4)

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	var hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	var base := Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	# ---- (a) small slime, camera pitched down at it, no lock-on ----
	await ready_up("mage")
	var sl := spawn("slime", base + Vector3(1.6, 0, -6.0), 400)
	sl.state = "idle"
	await look(sl.global_position + Vector3.UP * 0.4)
	var h0: float = sl.stats.hp
	await tap(KEY_1)
	await wait(0.2)
	await shot("02_bolt_in_flight")
	await wait(0.9)
	print("fire bolt: slime %d -> %d, aim_mon=%s" % [h0, sl.stats.hp, p.aim_mon])
	check(sl.stats.hp < h0, "Fire Bolt hits a slime 6 m ahead, off to the side, with no lock-on")
	p.stats.full()
	await wait(1.0)
	var h1: float = sl.stats.hp
	await look(sl.global_position + Vector3.UP * 0.4)
	await tap(KEY_2)
	await wait(1.0)
	check(sl.stats.hp < h1, "Ice Lance hits the slime too")
	# ---- crosshair shots ----
	await clear()
	p.combat_t = 6.0
	await look(base + Vector3(0, 0, -12))
	await wait(0.3)
	await shot("00_crosshair_idle")
	check(hud.aim_shown, "the crosshair shows for a Mage in combat")
	var sl2 := spawn("slime", base + Vector3(0, 0, -7.0), 400)
	sl2.state = "idle"
	await look(sl2.global_position + Vector3.UP * 0.4)
	p.combat_t = 6.0
	await wait(0.3)
	await shot("01_crosshair_on_enemy")
	check(p.aim_mon == sl2, "the crosshair snaps onto the slime it is over")
	p.combat_t = 0.0
	await wait(0.3)
	check(not hud.aim_shown, "the crosshair is hidden out of combat")
	# ---- (b) two goblins, aim at the right one ----
	await ready_up("mage")
	var gl := spawn("goblin", base + Basis(Vector3.UP, deg_to_rad(15.0)) * Vector3(0, 0, -9.0), 400)
	var gr := spawn("goblin", base + Basis(Vector3.UP, deg_to_rad(-15.0)) * Vector3(0, 0, -9.0), 400)
	gl.state = "idle"
	gr.state = "idle"
	await look(gr.global_position + Vector3.UP * 0.6)
	var hl: float = gl.stats.hp
	var hr: float = gr.stats.hp
	await tap(KEY_1)
	await wait(1.2)
	check(gr.stats.hp < hr and gl.stats.hp >= hl, "aiming at the right goblin: it is hit, the left one is not")
	# ---- (d) Thunder at the far goblin, not the closer one in front ----
	await ready_up("mage")
	var near := spawn("goblin", base + Vector3(-2.5, 0, -3.0), 400)
	var far := spawn("goblin", base + Vector3(3.0, 0, -10.0), 400)
	near.state = "idle"
	far.state = "idle"
	await look(far.global_position + Vector3.UP * 0.6)
	var hn: float = near.stats.hp
	var hf: float = far.stats.hp
	await tap(KEY_3)
	await wait(0.7)
	check(far.stats.hp < hf and near.stats.hp >= hn, "Thunder lands on the aimed goblin, not the closer one")
	# ---- (c) Charged Shot at a slime ----
	await ready_up("archer")
	var sl3 := spawn("slime", base + Vector3(-1.4, 0, -7.0), 400)
	sl3.state = "idle"
	await look(sl3.global_position + Vector3.UP * 0.4)
	var h3: float = sl3.stats.hp
	await tap(KEY_1)
	await wait(1.4)
	print("charged shot: slime %d -> %d" % [h3, sl3.stats.hp])
	check(sl3.stats.hp < h3, "Charged Shot hits a slime")
	# ---- lock-on vs crosshair ----
	await ready_up("mage")
	var la := spawn("goblin", base + Vector3(-4.0, 0, -8.0), 400)
	var lb := spawn("goblin", base + Vector3(4.0, 0, -8.0), 400)
	la.state = "idle"
	lb.state = "idle"
	p.lock_target = la
	await look(la.global_position + Vector3.UP * 0.6)
	await look((base + Vector3(0, 0, -30)))                    # looking at empty ground: the lock-on target is still shot
	var ha: float = la.stats.hp
	await tap(KEY_1)
	await wait(1.2)
	check(la.stats.hp < ha, "locked on and looking at nothing: the lock-on target is hit")
	# ---- (e) Swordsman: no crosshair ----
	await ready_up("swordsman")
	p.combat_t = 6.0
	await wait(0.3)
	await shot("03_swordsman_none")
	check(not hud.aim_shown, "the crosshair is hidden for a Swordsman in combat")
	print("aim test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
