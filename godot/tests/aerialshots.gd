extends "res://tests/archbase.gd"
# Windowed screenshots of M4.8s at 1280x720 and 1920x1080: the archer at half and full draw (string, reticle), Charged Shot at stage 3,
# Aimed Shot's flash, a sword air combo mid-hit, a plunge landing. In each, the player's head is checked clear of the HUD panels.
# Run: bash tools/test.sh --window aerialshots
const Screen := preload("res://scripts/screen.gd")
var out := "user://test/aerialshots"
var suffix := ""
var side: Camera3D = null                        # a three-quarter view for the air shots: from behind, the target hides in the body

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	super._initialize()

func shot(n: String) -> void:
	_clear_of_hud(n)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(n + suffix + ".png"))
	print("shot %s%s %s" % [n, suffix, img.get_size()])

# the player's head is on screen and under no panel, and the reticle does not sit on it
func _clear_of_hud(n: String) -> void:
	var cam := root.get_viewport().get_camera_3d()
	var head: Vector3 = p.global_position + Vector3.UP * 1.6
	var at := cam.unproject_position(head)
	var vs := root.get_viewport().get_visible_rect().size
	var under := ""
	var rects: Dictionary = main.hud_node.ui_rects()
	for k in rects:
		if (rects[k] as Rect2).has_point(at):
			under += k + " "
	check(Rect2(Vector2.ZERO, vs).has_point(at) and under == "", "%s%s: the head (%s) is clear of the HUD %s" % [n, suffix, str(at.round()), under])
	if main.hud_node.aim_root.visible and (side == null or not side.current):
		var c: Vector2 = p.aim_screen()
		check(c.distance_to(at) > 45.0, "%s%s: the reticle is off the head (%.0f px)" % [n, suffix, c.distance_to(at)])

func target(kind: String, dist: float, up := 0.0) -> Node3D:
	var m := dummy(kind, ahead(dist, up))
	m.yaw = PI
	m.stats.base.VIT = 800                                   # max HP raised with the HP: the target frame reads normally
	m.stats.full()
	return m

# from the player's right and a little behind, low enough to see the gap under the feet
func side_view() -> void:
	var back := root.get_viewport().get_camera_3d()
	if side == null:
		side = Camera3D.new()
		main.add_child(side)
	side.fov = 55.0
	side.global_position = base + Vector3(4.2, 1.5, 1.4)
	side.look_at(base + Vector3(0, 1.1, -0.75))
	side.set_meta("back", back)
	side.make_current()

func back_view() -> void:
	(side.get_meta("back") as Camera3D).make_current()

func clear_feed() -> void:
	for it in main.hud_node.feed_items:
		if is_instance_valid(it[0]):
			it[0].queue_free()
	main.hud_node.feed_items.clear()
	p.sys_queue.clear()

func draw_shots() -> void:
	await ready_up("archer")
	var m := target("goblin", 9.0)
	await aim_at(m.global_position + Vector3.UP * 0.8)
	clear_feed()
	key(KEY_F, true)
	await until(func() -> bool: return p.atk_t >= 0.4)
	await shot("1_half_draw")
	await until(func() -> bool: return p.atk_t >= 0.95)
	await shot("2_full_draw")
	key(KEY_F, false)
	await game_wait(0.6)
	await ready_up("archer")
	m = target("goblin", 9.0)
	await aim_at(m.global_position + Vector3.UP * 0.8)
	clear_feed()
	key(KEY_1, true)
	await until(func() -> bool: return p.atk_kind == "charge" and p.atk_t >= 1.62)
	await shot("3_charged_stage3")
	key(KEY_1, false)
	await game_wait(0.8)
	await ready_up("archer")
	p.skill_nodes = ["aimed_shot"]
	m = target("goblin", 9.0)
	await aim_at(m.global_position + Vector3.UP * 0.8)
	clear_feed()
	arrows.clear()
	await tap(KEY_4)
	await until(func() -> bool: return arrows.size() > 0)
	await frames(1)
	await shot("4_aimed_flash")
	await game_wait(0.8)

# the controls hint names the draw: it fits on screen and over no HUD panel
func hint_shot() -> void:
	await ready_up("archer")
	clear_feed()
	var hud = main.hud_node
	hud.hint_t = 6.0
	await frames(5)
	var r: Rect2 = hud.hint_rect
	var body := Screen.body_rect(root.get_viewport().get_camera_3d(), p, 1.9)
	check(r.has_area() and body.has_area() and not r.intersects(body), "hint%s %s is clear of the player's body %s" % [suffix, str(r), str(body)])
	var under := ""
	var rects: Dictionary = hud.ui_rects()
	for k in rects:
		if str(k) != "hint" and (rects[k] as Rect2).intersects(r):
			under += str(k) + " "
	check(r.size.x > 0.0 and Rect2(Vector2.ZERO, root.get_viewport().get_visible_rect().size).encloses(r) and under == "", "hint%s fits %s %s" % [suffix, str(r), under])
	await shot("0_hint")
	hud.hint_t = 0.0

func air_shots() -> void:
	await ready_up("swordsman")
	var m := target("goblin", 1.5)
	p.lock_target = m
	await frames(30)
	clear_feed()
	side_view()
	await tap(KEY_SPACE, 2)
	await until(func() -> bool: return p.global_position.y - base.y > 0.85, 2.0)
	key(KEY_F, true)
	await frames(2)
	key(KEY_F, false)
	await until(func() -> bool: return p.atk_t >= 0.15, 1.0)
	check(p.global_position.y - base.y > 0.8, "5_air_combo%s: the feet are off the ground (%.2f m)" % [suffix, p.global_position.y - base.y])
	await shot("5_air_combo")
	await until(func() -> bool: return p.st == 0, 3.0)
	await ready_up("swordsman")
	m = target("goblin", 1.5)
	p.lock_target = m
	await frames(30)
	clear_feed()
	await tap(KEY_SPACE, 2)
	await until(func() -> bool: return p.global_position.y - base.y > 0.4, 2.0)
	key(KEY_F, true)
	await until(func() -> bool: return p.plunging, 1.0)
	await until(func() -> bool: return not p.plunging, 2.0)
	key(KEY_F, false)
	await frames(2)
	await shot("6_plunge_landing")
	await game_wait(0.8)
	back_view()

func _run() -> void:
	await boot()
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(size)
		suffix = "_%d" % size.y
		await frames(20)
		await hint_shot()
		await draw_shots()
		await air_shots()
	done()
