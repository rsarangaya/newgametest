extends SceneTree
# Needs a window
# Windowed: visits every enterable building with real key presses: stand at the front door (prompt), E to enter (fade, outside
# hidden, inside lit and furnished), look around (screenshots from the door and turned), talk to someone, rest at the inn,
# E at the inner door to leave (back outside in front of the building). Run: godot --path godot -s res://tests/interiortest.gd -- <dir>
var out := "user://interior"
var fails := 0
var main: Node
const Shops := preload("res://scripts/shops.gd")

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
	await create_timer(t, true).timeout

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await process_frame
	await process_frame
	key(k, false)
	await wait(0.1)

func _run() -> void:
	await wait(4.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	var I = main.interior_node
	var p = main.player
	var save_path := ProjectSettings.globalize_path(preload("res://scripts/savegame.gd").PATH)
	var had := FileAccess.file_exists(preload("res://scripts/savegame.gd").PATH)
	var backup := FileAccess.get_file_as_bytes(preload("res://scripts/savegame.gd").PATH) if had else PackedByteArray()
	p.money = 20
	for b in I.buildings:
		var f: Vector3 = b.face_out
		p.global_position = b.door_out + f * 1.0 + Vector3.UP * 0.2
		p.yaw = atan2(f.x, f.z)                                     # facing the door
		p.pitch = -0.1
		await wait(0.6)
		check(main.hud_node.prompt.contains("Enter " + b.name), "%s: prompt at the door ('%s')" % [b.id, main.hud_node.prompt])
		await shot(b.id + "_0_door")
		await tap(KEY_E)
		await wait(1.0)
		check(I.inside == b.id and not main.level_node.visible, "%s: inside, the outside world hidden" % b.id)
		await shot(b.id + "_1_inside")
		p.yaw += PI * 0.75
		await wait(0.5)
		await shot(b.id + "_2_left")
		p.yaw -= PI * 1.5
		await wait(0.5)
		await shot(b.id + "_3_right")
		# walk up to someone who talks and press E
		var r: Dictionary = I.rooms[b.id]
		var who = null
		for s in r.people:
			# someone standing alone: of two side by side (the guild's arguers) the nearer one answers
			if s.title != "" and s.path.is_empty() and not r.people.any(func(o): return o != s and o.title != "" and o.global_position.distance_to(s.global_position) < 2.0) and not (b.id == "guild" and s.global_position.distance_to(main.guild_node.board_spot) < 2.5):
				who = s
				break
		if who:
			var to: Vector3 = who.global_position - p.global_position
			to.y = 0
			p.global_position = who.global_position - to.normalized() * 1.5 + Vector3.UP * 0.1
			p.yaw = atan2(-to.x, -to.z)
			await wait(0.5)
			var hp_before: float = p.stats.hp
			p.stats.hp = p.stats.max_hp() * 0.5
			await tap(KEY_E)
			await wait(1.6 if who.has_meta("rest") else 0.6)
			await shot(b.id + "_4_talk")
			if who.has_meta("rest"):
				check(p.stats.hp >= p.stats.max_hp() - 0.5 and p.money == 15, "inn: resting heals and costs 5 coins (money %d)" % p.money)
			elif who.has_meta("church"):
				check(main.hud_node.shop_open and main.hud_node.service == main.hud_node.churchview and who.say_t > 0.0, "%s: %s answers and the priest's window opens" % [b.id, who.title])
				await tap(KEY_ESCAPE)
				check(not main.hud_node.shop_open, "%s: Esc closes the priest's window" % b.id)
			elif who.has_meta("shop"):
				check(main.hud_node.shop_open and who.say_t > 0.0, "%s: %s answers and the shop window opens" % [b.id, who.title])
				await tap(KEY_ESCAPE)
				check(not main.hud_node.shop_open, "%s: Esc closes the shop window" % b.id)
			else:
				check(who.say_t > 0.0, "%s: %s answers" % [b.id, who.title])
		# back to the inner door and out
		p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
		p.yaw = 0.0                                                   # facing the door (-Z)
		await wait(0.6)
		check(main.hud_node.prompt.contains("Leave"), "%s: leave prompt at the inner door" % b.id)
		await tap(KEY_E)
		await wait(1.0)
		check(I.inside == "" and main.level_node.visible and p.global_position.distance_to(b.door_out) < 3.0, "%s: back outside at the door" % b.id)
	# M4.4a: lines by guild rank (Standee.lines as a Dictionary), an Array stays as it was
	var drinker = null
	var old_lady = null
	var keeper = null
	for s in I.rooms.inn.people:
		if s.title == "the drinker":
			drinker = s
	for s in I.rooms.shop.people:
		if s.title == "the old lady":
			old_lady = s
		if s.has_meta("shop"):
			keeper = s
	check(drinker != null and drinker.lines is Dictionary and drinker.lines.has("default") and drinker.lines.has("F") and drinker.lines.has("E"), "the inn drinker has lines by rank (default, F, E)")
	var seen := {}
	for rk in ["F", "E", "", "D"]:
		drinker.line_i = 0
		drinker.talk(rk)
		seen[rk] = drinker.say.text
	check(seen["F"] in drinker.lines.F and seen["E"] in drinker.lines.E and seen["F"] != seen["E"], "rank F hears the F set, rank E the E set (%s / %s)" % [seen["F"], seen["E"]])
	check(seen[""] in drinker.lines.default and seen["D"] in drinker.lines.default, "unregistered and rank D hear the default set")
	check(drinker.lines_for("F") == drinker.lines.F and drinker.lines_for("S") == drinker.lines.default, "lines_for: the rank's set, else default")
	check(old_lady != null and old_lady.lines is Array and old_lady.lines_for("F") == old_lady.lines, "an Array-lines Standee is unchanged at any rank")
	old_lady.line_i = 0
	old_lady.talk("F")
	check(old_lady.say.text == old_lady.lines[0], "...and speaks its first line at rank F")
	check(keeper != null and keeper.lines is Dictionary and keeper.lines_for("F")[0] != keeper.lines_for("E")[0] and keeper.lines_for("D") == Shops.SHOPS.aldwick_goods.lines, "the Aldwick keeper: rank_lines for F and E, the shop's own lines otherwise")
	check(Shops.line_set("ironhand_smithy") is Array, "a shop without rank_lines gives its Array")
	# the guild desk is inside the hall now
	check(main.guild_node != null and main.hud_node.modal == main.guild_node, "the guild desk exists (inside the hall)")
	if had:
		var fh := FileAccess.open(preload("res://scripts/savegame.gd").PATH, FileAccess.WRITE)
		fh.store_buffer(backup)
		fh.close()
	else:
		DirAccess.remove_absolute(save_path)
	print("interior test: %d failed" % fails)
	quit(1 if fails > 0 else 0)
