extends SceneTree
# Windowed: the town's buildings seen from the street (same cameras before and after changes), with fps and draw calls.
# Run: godot --path godot -s res://tests/bldshots.gd -- <out_dir>
var main: Node
var out := "user://bld"
const VIEWS := [
	["guild", Vector3(7, 0.5, -9), Vector3(13.75, 0, -23.8), 0.02],
	["smithy", Vector3(10, 0.5, 4), Vector3(23.8, 0, 13.75), 0.02],
	["plaster", Vector3(-6, 0.5, 9), Vector3(-13.75, 0, 23.8), 0.02],
	["shop_inn", Vector3(-4, 0.5, -3), Vector3(-23.8, 0, -13.75), 0.02],
	["timber_close", Vector3(14, 0.5, 6), Vector3(23.8, 0, 13.75), 0.05],
	["road_house", Vector3(-55, 0.5, 2), Vector3(-62, 0, -12), 0.05],
	["cottage", Vector3(18, 0.5, 52), Vector3(9, 0, 52), 0.05],
]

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

func _run() -> void:
	await create_timer(4.0).timeout
	var p = main.player
	main.hud_node.playing = true
	main.hud_node.visible = false
	for v in VIEWS:
		p.global_position = v[1]
		p.velocity = Vector3.ZERO
		var d: Vector3 = v[2] - v[1]
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = v[3]
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(v[0] + ".png"))
		print("%-12s draws %d  tris %dk" % [v[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	# each enterable building square on to its front door (the plaza's stalls can hide a door from the street views)
	p.visible = false
	for b in main.interior_node.buildings:
		var f: Vector3 = b.face_out
		p.global_position = b.door_out + f * 4.2 + Vector3.UP * 0.3
		p.velocity = Vector3.ZERO
		p.yaw = atan2(f.x, f.z)
		p.pitch = 0.0
		await create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(str(b.id) + "_front.png"))
		print("%-12s draws %d" % [str(b.id) + "_front", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	# M4.8r: the guild hall from the door (the notice board), and the hall's draw calls with and without the board
	var I = main.interior_node
	var hall: Dictionary = I.buildings[0]
	main.player.visible = true
	main.player.global_position = hall.door_out + hall.face_out * 1.0 + Vector3.UP * 0.3
	I.enter("guild")
	for i in 300:
		await process_frame
		if I.inside == "guild" and not I.busy:
			break
	var g = main.guild_node
	main.player.visible = false
	var from: Vector3 = main.player.global_position
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 70.0
	cam.make_current()
	var to: Vector3 = g.qb_pos - from
	cam.global_position = from + Vector3.UP * 1.9
	cam.rotation = Vector3(-0.08, atan2(-to.x, -to.z), 0)
	var board: Node = main.find_children("quest_board*", "MeshInstance3D", true, false)[0]
	for row in [["hall_board", true], ["hall_no_board", false]]:
		board.visible = row[1]
		for i in 40:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s.png" % row[0]))
		print("%-14s draws %d" % [row[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	board.visible = true
	cam.global_position = g.qb_pos - (g.qb_pos - g.board_spot) * 2.6 + Vector3.UP * 1.6
	cam.look_at(g.qb_pos + Vector3.UP * 1.35)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("hall_board_close.png"))
	quit()
