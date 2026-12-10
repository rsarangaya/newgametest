extends SceneTree
# Windowed: the animation pack's own mannequin and the player model playing the same clip, seen from the side.
var out := "user://sbs"
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DisplayServer.window_set_size(Vector2i(900, 600))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	root.add_child(sun)
	var src: Node3D = (load("res://assets/anim/ual_standard.glb") as PackedScene).instantiate()
	root.add_child(src)
	src.position = Vector3(0, 0, -0.6)
	var sap: AnimationPlayer = src.find_child("AnimationPlayer", true, false)
	var m: Node3D = (load("res://models/player.glb") as PackedScene).instantiate()
	root.add_child(m)
	m.position = Vector3(0, 0, 0.6)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	var l := AnimationLibrary.new()
	for c in ["Idle", "Walk"]:
		l.add_animation(c, sap.get_animation(c).duplicate(true))
	load("res://scripts/character.gd")._posture_fix(l, src.find_child("GeneralSkeleton", true, false), m.find_child("GeneralSkeleton", true, false))
	ap.add_animation_library("", l)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 1.0, 0)
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(3.6, 1.0, 0), Vector3(0, 0.95, 0))     # from the side (+X); both models face +Z
	_run(sap, ap)
func _run(sap: AnimationPlayer, ap: AnimationPlayer) -> void:
	for c in ["Idle", "Walk"]:
		sap.play(c)
		ap.play(c)
		await create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "_" + c + ".png")
	quit()
