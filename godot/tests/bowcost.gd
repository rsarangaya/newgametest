extends SceneTree
# Draw calls with the bow idle and drawn, and the time of one _bow_pose call. Run: godot --path godot -s res://tests/bowcost.gd
const World := preload("res://scripts/world.gd")
func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout
func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run(main)
func calls() -> int:
	await RenderingServer.frame_post_draw
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
func _run(main) -> void:
	await wait(4.0)
	var p = main.player
	p.global_position = Vector3(World.BASE.x, World.height(World.BASE.x, World.BASE.y) + 0.3, World.BASE.y)
	p.stats.set_class("archer")
	p.equip_class()
	p.combat_t = 8.0
	await wait(1.0)
	var idle := await calls()
	var drawn := 0
	var e := InputEventKey.new()
	e.keycode = KEY_2
	e.physical_keycode = KEY_2
	e.pressed = true
	Input.parse_input_event(e)                                  # Multishot is short; use Charged Shot (1) for a long hold instead
	e.pressed = false
	Input.parse_input_event(e)
	var k := InputEventKey.new()
	k.keycode = KEY_1
	k.physical_keycode = KEY_1
	k.pressed = true
	await wait(1.2)
	Input.parse_input_event(k)
	await wait(0.4)
	drawn = await calls()
	print("draw calls: bow idle %d, charged draw held %d (nock %s)" % [idle, drawn, p.rig.nock.visible])
	await wait(1.0)
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		p.rig._bow_pose(0.016)
	print("_bow_pose: %.1f us per call (rest/after the shot)" % ((Time.get_ticks_usec() - t0) / 1000.0))
	p.atk_kind = "aim"
	p.atk_t = 0.3
	p.rig.drel = -1.0
	t0 = Time.get_ticks_usec()
	for i in 1000:
		p.rig._bow_pose(0.016)
	print("_bow_pose: %.1f us per call (full draw)" % ((Time.get_ticks_usec() - t0) / 1000.0))
	quit()
