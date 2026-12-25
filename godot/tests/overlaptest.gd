extends SceneTree
# Overlap pass (M4.6f): UI never covers characters, other UI or text. Each check runs at 1280x720 and 1920x1080 (the root size; the
# HUD is laid out in canvas units). Run: godot --headless --path godot -s res://tests/overlaptest.gd
const SaveGame := preload("res://scripts/savegame.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Skills := preload("res://scripts/skills.gd")
const Monster := preload("res://scripts/monster.gd")
const Screen := preload("res://scripts/screen.gd")
const FX := preload("res://scripts/fx.gd")
const Relations := preload("res://scripts/relations.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080)]
const CORNERS := ["player_frame", "partner_frame", "target_frame", "minimap", "gold", "skills", "menu_buttons"]

var fails := 0
var checks := 0
var main: Node
var p
var g
var I
var hud

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	if not SaveGame.PATH.begins_with("user://test/"):
		print("FAIL  not on the test save (%s)" % SaveGame.PATH)
		quit(1)
		return
	for f in [SaveGame.PATH, Settings.PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	root.size = SIZES[0]
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, limit := 1500) -> bool:
	for i in limit:
		if cond.call():
			return true
		await process_frame
	return false

func size_to(sz: Vector2i) -> void:
	root.size = sz
	await frames(12)

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await frames(3)
	key(k, false)
	await frames(3)

func put(pos: Vector3, look_at_: Vector3, pitch := -0.15) -> void:
	p.global_position = pos + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	var to := look_at_ - pos
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = pitch
	await frames(45)

func cam() -> Camera3D:
	return root.get_camera_3d()

func body() -> Rect2:
	return Screen.body_rect(cam(), p)

func vs() -> Vector2:
	return root.get_visible_rect().size

func on_screen(r: Rect2) -> bool:
	return r.has_area() and Rect2(Vector2.ZERO, vs()).grow(1.0).encloses(r)

func enter(id: String) -> void:
	for b in I.buildings:
		if b.id == id:
			await put(b.door_out + b.face_out * 1.0, b.door_out)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == id and not I.busy, 900)
	await frames(20)

func leave() -> void:
	var r: Dictionary = I.rooms[I.inside]
	var ex: Vector3 = r.node.to_global(r.exit)
	await put(ex, ex - r.node.global_transform.basis.z * 1.0)
	await tap(KEY_E)
	await until(func() -> bool: return I.inside == "" and not I.busy, 900)
	await frames(20)

func monster(kind: String, at: Vector3) -> Node3D:
	var m: CharacterBody3D = Monster.new()
	main.add_child(m)
	m.setup(kind, at, 7)
	m.player = p
	m.set_physics_process(true)
	return m

# Label3D children of main that were not there before (popups)
func popups(before: Array) -> Array:
	return main.get_children().filter(func(c): return c is Label3D and not before.has(c))

func labels() -> Array:
	return main.get_children().filter(func(c): return c is Label3D)

# a popup's box now and at the top of its rise
func sweep(l: Label3D) -> Rect2:
	var s := Screen.label_size(cam(), l)
	return Screen.world_rect(cam(), l.global_position, s).merge(Screen.world_rect(cam(), l.global_position + Vector3.UP * 0.9, s))

func free_window(label: String) -> void:
	for sz in SIZES:
		await size_to(sz)
		var r: Dictionary = hud.ui_rects()
		var w: Rect2 = r.get("window", Rect2())
		var bad: Array = []
		for k in CORNERS:
			if r.has(k) and w.intersects(r[k]):
				bad.append(k)
		check(on_screen(w) and bad.is_empty(), "A2 %s at %d: the window %s clear of the HUD corners %s" % [label, sz.y, w, bad])
		check(not hud.quest_box.visible, "A2 %s at %d: the quest tracker is hidden" % [label, sz.y])
	await size_to(SIZES[0])

func _run() -> void:
	await frames(60)
	Settings.defaults()
	Settings.apply_keys()
	hud = main.hud_node
	hud.playing = true
	hud.hint_t = 0.0
	p = main.player
	g = main.guild_node
	I = main.interior_node
	p.cheat = ""
	p.quests.done["tut_status"] = 1
	p.quests.active.erase("tut_status")
	p.guild = {"rank": "F", "name": "Aria", "points": 0, "apt_seed": 5, "registered": "x", "branch": "Aldwick", "awakened": "magic", "grade": "C"}
	for i in 12:
		p.stats.level = maxi(p.stats.level, 6)
	Skills.set_level(p.skills, "magic", 3)
	p.skill_rev += 1
	p.skill_pts = 5
	p.money = 500
	Quests.accept(p, "herbs")
	for m in get_nodes_in_group("monsters"):
		m.queue_free()
	await frames(20)
	check(hud.quest_box.visible, "A2 the tracker shows with no window open")
	await _windows()
	await _tooltips()
	await _desk()
	await _walkout()
	await _brann()
	await _popups()
	await _bars()
	await _plates()
	await _prompts()
	print("\n%d checks, %d failed" % [checks, fails])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.PATH))
	quit(1 if fails > 0 else 0)

# ---------- A2: windows ----------

func _windows() -> void:
	hud.toggle_status()
	await frames(15)
	await free_window("status")
	# with a locked target too: the status window stays under the target frame
	var m := monster("slime", p.global_position + Vector3(0, 0.5, -6))
	m.set_physics_process(false)
	p.lock_target = m
	await frames(15)
	await free_window("status with a target")
	p.lock_target = null
	m.queue_free()
	hud.open_skill("sk_magic")
	await frames(10)
	await free_window("status skill page")
	hud.toggle_status()
	await frames(10)
	for d in [["shop", func(): hud.open_shop("aldwick_goods", "Hello.")], ["church", func(): hud.open_church("Peace.")], ["board", func(): hud.open_board()]]:
		d[1].call()
		await frames(15)
		await free_window(d[0])
		hud.close_shop()
		await frames(10)
	for d in [["quest log", hud.toggle_quests], ["bag", hud.toggle_bag], ["friends", hud.toggle_friends]]:
		d[1].call()
		await frames(15)
		await free_window(d[0])
		d[1].call()
		await frames(10)
	check(hud.quest_box.visible, "A2 the tracker is back once every window is closed")

# ---------- A3: tooltips ----------

func _tooltips() -> void:
	hud.toggle_status()
	await frames(10)
	for sz in SIZES:
		await size_to(sz)
		var bad: Array = []
		var worded: Array = []
		var n := 0
		for id in [""] + Skills.ORDER.map(func(s): return "sk_" + s) + ["sk_other"]:
			hud.open_skill(id)
			await frames(6)
			var hover: Array = hud.node_btns.keys() if id != "" else hud.skill_btns.keys()
			for h in hover:
				hud.skill_hover = str(h)
				await frames(4)
				var t: Rect2 = hud.tip.get_global_rect()
				n += 1
				if not hud.tip.visible or not on_screen(t):
					bad.append("%s/%s off screen %s" % [id, h, t])
					continue
				for text_r in hud.status_texts():
					if t.intersects(text_r):
						worded.append("%s/%s %s on %s" % [id, h, t, text_r])
				for dict in [hud.node_btns, hud.skill_btns]:
					for other in dict:
						if str(other) != str(h) and dict[other].is_visible_in_tree() and t.intersects(dict[other].get_global_rect()):
							bad.append("%s/%s covers %s" % [id, h, other])
		check(worded.is_empty(), "A3 at %d: no tooltip on any words or button in the window %s" % [sz.y, worded.slice(0, 4)])
		check(bad.is_empty() and n > 20, "A3 at %d: %d tooltips beside their row, covering no other node or row %s" % [sz.y, n, bad.slice(0, 4)])
	await size_to(SIZES[0])
	hud.skill_hover = ""
	hud.open_skill("")
	hud.toggle_status()
	await frames(10)

# ---------- A2 (desk) and A4: the guild desk ----------

func _desk() -> void:
	await enter("guild")
	for sz in SIZES:
		await size_to(sz)
		await put(g.desk_spot, g.receptionist.global_position)
		g.talk()
		await frames(10)
		await free_window("desk greeting")
		await size_to(sz)
		g._apply_window()
		await frames(10)
		await free_window("apply list")
		await size_to(sz)
		g._ask_apply("mage")
		await frames(10)
		await free_window("apply confirm")
		await size_to(sz)
		g._card("Well done, Aria! D-rank Exam: The Ashen Alpha: job done. Your reward is paid, and the guild notes the points on your card. Congratulations: you are now rank D, Journeyman! The guild is proud of you. A rank D adventurer may now ask for the class trial on the board. Pass it, and a higher class is yours.")
		await frames(10)
		await free_window("a long guild card")
		check(g.box.get_combined_minimum_size().y <= g.scroll.size.y + 1.0, "A2 at %d: the long card's buttons show without scrolling (%.0f in %.0f)" % [sz.y, g.box.get_combined_minimum_size().y, g.scroll.size.y])
		await size_to(sz)
		# A4: the onlookers speak with the desk panel open
		var to: Vector3 = g.crystal.global_position - p.global_position           # as after touching the crystal
		p.yaw = atan2(-to.x, -to.z)
		await frames(45)
		g.apt = p.skill_grades()
		g._results()
		await frames(10)
		for o in g.onlookers:
			o.speak("An S?! At registration?", 8.0)
		await frames(10)
		var win: Rect2 = hud.desk_rect()
		for b in get_nodes_in_group("bubble"):
			if (b as Label3D).text != "" and (b as Label3D).is_visible_in_tree():
				print("      bubble ", (b as Label3D).text, " ", Screen.label_rect(cam(), b), " panel ", win)
		var shown: Array = []
		var cut: Array = []
		var would := 0
		for b in get_nodes_in_group("bubble"):
			var l := b as Label3D
			if l.text == "" or not l.is_inside_tree():
				continue
			var lr := Screen.label_rect(cam(), l)
			if Screen.shown(l) and lr.has_area() and not Rect2(Vector2.ZERO, vs()).encloses(lr):
				cut.append("%s %s" % [l.text, lr])
			if lr.intersects(win):
				would += 1
				if l.visible and l.is_visible_in_tree():
					shown.append(l.text)
		check(win.has_area() and shown.is_empty() and would > 0, "A4 at %d: no visible bubble on the appraisal panel (%d would have been) %s" % [sz.y, would, shown])
		check(cut.is_empty(), "A4 at %d: no bubble cut off at the screen edge with the panel open %s" % [sz.y, cut])
		g.close()
		await frames(10)
	await size_to(SIZES[0])

# ---------- A6: Garrick walks out ----------

func _walkout() -> void:
	for sz in SIZES:
		await size_to(sz)
		var v = g.veteran
		v.reset()
		p.quests.done.erase("tut_guild")
		p.quests.done.erase("tut_shop")
		p.quests.active.erase("tut_shop")
		p.quests.active["tut_guild"] = {"progress": [1, 1, 0], "track": true}
		p.relations.erase("garrick")
		await put(g.desk_spot, g.receptionist.global_position)
		check(await until(func() -> bool: return v.state == "talk", 3000), "A6 at %d: Garrick walks over and talks" % sz.y)
		await frames(20)
		var top: float = v.box.get_global_rect().position.y
		var yours := body()
		var his := Screen.body_rect(cam(), v.man)
		check(yours.end.y <= top and his.end.y <= top and on_screen(yours) and on_screen(his), "A1b at %d: you (to %.0f) and Garrick (to %.0f) stand whole above the box (%.0f)" % [sz.y, yours.end.y, his.end.y, top])
		for i in 40:
			if v.state != "talk":
				break
			v.advance()
			await frames(2)
		check(await until(func() -> bool: return v.state == "leaving", 600), "A6 at %d: ...and leaves" % sz.y)
		var near := 99.0
		var hits := 0
		var n := 0
		while v.state == "leaving" and n < 3000:
			var man: Node3D = v.man
			near = minf(near, Vector2(man.global_position.x - p.global_position.x, man.global_position.z - p.global_position.z).length())
			if cam().is_position_in_frustum(man.global_position) and body().has_point(cam().unproject_position(man.global_position)):
				hits += 1
			n += 1
			await process_frame
		check(cam().v_offset == 0.0, "A1b at %d: the lens is back after the talk" % sz.y)
		check(v.state == "gone" and near >= 1.5 and hits == 0, "A6 at %d: his walk out keeps %.2f m from you, feet in your box %d frames (%d frames)" % [sz.y, near, hits, n])
	await size_to(SIZES[0])
	p.quests.active.erase("tut_guild")
	p.quests.done["tut_guild"] = 1
	await leave()

# ---------- A7: Brann's call-out ----------

func _brann() -> void:
	var B = main.bully_node
	for sz in SIZES:
		await size_to(sz)
		B.lost = false
		await enter("inn")
		check(await until(func() -> bool: return B.calls > 0 and I.rooms["inn"].bully.say.visible, 900), "A7 at %d: Brann calls out" % sz.y)
		await frames(10)
		var s: Node3D = I.rooms["inn"].bully
		var br := Screen.body_rect(cam(), s, 1.95)
		var pr := body()
		var over := br.intersection(pr).get_area() / maxf(br.get_area(), 1.0)
		check(on_screen(br.intersection(Rect2(Vector2.ZERO, vs()))) and over < 0.2, "A7 at %d: your box covers %.0f%% of Brann's (%s, you %s)" % [sz.y, over * 100.0, br, pr])
		var say := Screen.label_rect(cam(), s.say)
		check(Screen.shown(s.say) and on_screen(say) and not say.intersects(body()) and say.size.x <= 0.6 * vs().x, "A7 at %d: his wrapped line %s is clear of you %s" % [sz.y, say, body()])
		check(br.get_center().x > 0.0 and br.get_center().x < vs().x, "A7 at %d: he is on screen" % sz.y)
		B.calls = 0
		await leave()
	await size_to(SIZES[0])

# ---------- A5 and A8: popups ----------

func _popups() -> void:
	var at := Vector3(6.0, 0.0, -2.0)
	await put(at, at + Vector3(0, 0, -5))
	var Client = load("res://scripts/standee.gd")
	var c: Node3D = Client.new()
	main.add_child(c)
	c.setup("folk_farmer", p.global_position + Vector3(0.4, 0, -2.6), p.global_position)
	c.say.position.y = 2.95
	c.speak("Look out!", 30.0)
	await frames(10)
	for sz in SIZES:
		await size_to(sz)
		var bubble := Screen.label_rect(cam(), c.say)
		var hits := 0
		var would := 0
		for i in 12:
			var before := labels()
			var pos := c.global_position + Vector3.UP * (2.0 + 0.1 * (i % 3))
			FX.popup(main, pos, "23", Color.WHITE)
			var made := popups(before)
			if made.size() == 1 and sweep(made[0]).intersects(bubble):
				hits += 1
			if Screen.world_rect(cam(), pos, Screen.label_size(cam(), made[0])).merge(Screen.world_rect(cam(), pos + Vector3.UP * 0.9, Screen.label_size(cam(), made[0]))).intersects(bubble):
				would += 1
			made[0].queue_free()
		check(bubble.has_area() and would > 0 and hits == 0, "A5 at %d: damage numbers at the client stay off 'Look out!' (%d of 12 would have, %d do)" % [sz.y, would, hits])
	await size_to(SIZES[0])
	c.queue_free()

	# A8: a monster in melee range, several camera pitches
	for sz in SIZES:
		await size_to(sz)
		for pitch in [-0.1, -0.35, -0.6]:
			await put(at, at + Vector3(0, 0, -5), pitch)
			var m := monster("slime" if pitch != -0.35 else "goblin", p.global_position + Vector3(0.2, 0.3, -1.3))
			m.set_physics_process(true)
			await frames(5)
			m.global_position = p.global_position + Vector3(0.2, 0.0, -1.2)
			m.velocity = Vector3.ZERO
			m.bar_t = 6.0
			var bad: Array = []
			var me := body()
			var before := labels()
			m.take_hit(3.0, true, p.global_position, "slash", 0.0)
			FX.popup(main, m.global_position + Vector3.UP * (float(m.spec.h) + 0.35), "!", Color(1.0, 0.3, 0.2), 1.4)
			p.gain_xp(1, 1, m.global_position + Vector3.UP * float(m.spec.h))
			for l in popups(before):
				if sweep(l).intersects(me):
					bad.append(l.text)
			await frames(2)
			var br: Rect2 = m.bar_rect(cam())
			check(not popups(before).is_empty() and bad.is_empty(), "A8 at %d pitch %.2f: numbers and '!' off your box %s" % [sz.y, pitch, bad])
			check(not m.bar.visible or not br.intersects(body()), "A8 at %d pitch %.2f: its HP bar hidden or clear of you (%s)" % [sz.y, pitch, "hidden" if not m.bar.visible else str(br)])
			m.queue_free()
			await frames(3)
		# "+1 item" behind the message boxes
		await put(at, at + Vector3(0, 0, -5))
		for i in 4:
			p.system("A message line that stacks up %d" % i)
		await frames(10)
		var before2 := labels()
		main.player.loot._got("potion_hp", 1)
		p.system("Quest updated: queued after the pickup")             # as a herb does: the box comes after "+1"
		await process_frame
		var made := popups(before2)
		await frames(10)
		var feed_hit: Array = []
		for k in hud.ui_rects():
			if str(k).begins_with("feed_") and made.size() > 0 and sweep(made[0]).intersects(hud.ui_rects()[k]):
				feed_hit.append(k)
		check(made.size() == 1 and feed_hit.is_empty(), "A8 at %d: '+1 item' off the message boxes %s" % [sz.y, feed_hit])
		# a damage number and a pickup at the same spot: text keeps off text
		var before3 := labels()
		var spot: Vector3 = p.global_position + Vector3.UP * 2.1
		FX.popup(main, spot, "9999", Color.WHITE)
		FX.popup(main, spot, "+2 Slime jelly", Color.WHITE)
		var two := popups(before3)
		check(two.size() == 2 and not Screen.label_rect(cam(), two[0]).intersects(Screen.label_rect(cam(), two[1])), "A8 at %d: two popups keep off each other" % sz.y)
		await frames(200)
		# the camera turns after the spawn: a popup that swings behind a message box (or you) is hidden
		for target in ["a message box", "you"]:
			await put(at, at + Vector3(0, 0, -5))
			p.system("A box for the popup to swing behind")
			await frames(30)
			var box_r: Rect2 = body()
			for k in hud.ui_rects():
				if target == "a message box" and str(k).begins_with("feed_"):
					box_r = hud.ui_rects()[k]
			var spot2: Vector3 = cam().project_position(box_r.get_center() + Vector2(0, 8), 7.0)
			var yaw0: float = p.yaw
			p.yaw = yaw0 + 0.9
			await frames(10)
			var before4 := labels()
			FX.popup(main, spot2, "+1 Healing herb", Color.WHITE)
			var pop: Label3D = popups(before4)[0]
			await frames(2)
			var first_shown := Screen.shown(pop)
			p.yaw = yaw0
			var hid := 0
			var over: Array = []
			for i in 25:
				await process_frame
				if not is_instance_valid(pop):
					break
				var pr2 := Screen.label_rect(cam(), pop)
				var on_box: bool = pr2.intersects(body())
				for k in hud.ui_rects():
					if str(k).begins_with("feed_") and pr2.intersects(hud.ui_rects()[k]):
						on_box = true
				if not Screen.shown(pop):
					hid += 1
				elif on_box and i > 1:
					over.append(i)
			check(first_shown and hid > 0 and over.is_empty(), "A8 at %d: a popup that swings behind %s after it spawned is hidden (%d frames), never drawn over it %s" % [sz.y, target, hid, over])
			await frames(120)
	await size_to(SIZES[0])

# ---------- A7: the HP bar's size ----------

func _bars() -> void:
	var at := Vector3(6.0, 0.0, -2.0)
	await put(at, at + Vector3(0, 0, -5), -0.1)
	var rig = main.cam_node
	for kind in ["slime", "yeti", "bully"]:
		var m := monster(kind, p.global_position + Vector3(0, 0.2, -8))
		m.set_physics_process(true)
		await frames(5)
		m.bar_t = 99.0
		rig.set_process(false)
		for sz in SIZES:
			await size_to(sz)
			for d in [1.5, 6.0, 20.0]:
				var head: Vector3 = m.bar.global_position
				rig.cam.global_transform = Transform3D(Basis(), head + Vector3(0, 0, d))
				m.bar_t = 99.0
				m.set_physics_process(false)
				m._physics_process(0.0)
				var br: Rect2 = m.bar_rect(cam())
				var lim := 110.0 * Screen.ui_scale(vs())
				check(br.size.x > 10.0 and br.size.x <= lim + 0.5, "A7 at %d: %s bar %.0f px wide with the camera %.1f m away (at most %.0f)" % [sz.y, kind, br.size.x, d, lim])
		rig.set_process(true)
		m.queue_free()
		await frames(3)
	await size_to(SIZES[0])

# ---------- A8: plates and bars over heads ----------

func _plates() -> void:
	var at := Vector3(6.0, 0.0, -2.0)
	await put(at, at + Vector3(0, 0, -5))
	var c = load("res://scripts/client.gd").new()
	main.add_child(c)
	c.make({"name": "Mira", "who": "weaver", "model": "folk_weaver", "hp": 200}, p.global_position + Vector3(2.0, -0.1, -5.0), p.global_position)
	var bully := monster("bully", p.global_position + Vector3(-2.0, 0.0, -5.0))
	bully.set_physics_process(false)
	for sz in SIZES:
		await size_to(sz)
		await frames(10)
		for who in [["the client", c, c.plate], ["Brann", bully, bully.name_lbl]]:
			var plate_r := Screen.label_rect(cam(), who[2])
			var bar_r: Rect2 = who[1].bar_rect(cam())
			var before := labels()
			FX.popup(main, (who[2] as Label3D).global_position, "128", Color.WHITE)
			var pop: Label3D = popups(before)[0]
			var shown_bar: bool = who[1].bar.is_visible_in_tree()
			var sw := sweep(pop)
			check(plate_r.has_area() and not sw.intersects(plate_r) and (not shown_bar or not sw.intersects(bar_r)), "A8 at %d: a number at %s's plate is put clear of the plate and bar (%s, plate %s)" % [sz.y, who[0], sw, plate_r])
			pop.queue_free()
			await frames(2)
	# a line over a head with a plate does not print on the plate
	c.speak("Look out!", 30.0)
	for sz in SIZES:
		await size_to(sz)
		await put(at + Vector3(0, 0, 7.0), at + Vector3(2.0, 0, -5))
		await frames(10)
		var say := Screen.label_rect(cam(), c.say)
		var pl := Screen.label_rect(cam(), c.plate)
		check(Screen.shown(c.say) and pl.has_area() and not say.intersects(pl) and not say.intersects(body()), "A8 at %d: the client's line is clear of her name plate (%s, plate %s)" % [sz.y, say, pl])
	await size_to(SIZES[0])
	c.queue_free()
	bully.queue_free()
	await frames(3)

# ---------- A8: the prompt ----------

func prompt_clear(label: String) -> void:
	for sz in SIZES:
		await size_to(sz)
		var r: Rect2 = hud.prompt_rect
		var me := body()
		var others: Array = []
		var rs: Dictionary = hud.ui_rects()
		for k in rs:
			if k != "prompt" and r.intersects(rs[k]):
				others.append(k)
		check(on_screen(r) and not r.intersects(me) and others.is_empty(), "A8 %s at %d: the prompt '%s' %s clear of you %s and of the HUD %s" % [label, sz.y, hud.prompt, r, me, others])
	await size_to(SIZES[0])

func _prompts() -> void:
	for pitch in [-0.15, -0.5]:
		# a shop counter
		await enter("shop")
		var r: Dictionary = I.rooms["shop"]
		var keeper: Node3D = r.people.filter(func(s): return s.has_meta("shop"))[0]
		await put(keeper.global_position - r.node.global_transform.basis.z * 1.4, keeper.global_position, pitch)
		await prompt_clear("at the shop counter, pitch %.2f" % pitch)
		await leave()
		await enter("guild")
		await put(g.board_spot, g.qb_pos, pitch)
		await prompt_clear("at the board, pitch %.2f" % pitch)
		await leave()
		# a herb
		var farm: Node3D = p.loot.farm
		var hp: Vector3 = farm.spot_pos(0)
		await put(hp + Vector3(0, 0, 0.6), hp, pitch)
		await prompt_clear("at a herb, pitch %.2f" % pitch)
		# loot on the ground
		var at := Vector3(6.0, 0.0, -2.0)
		await put(at, at + Vector3(0, 0, -5), pitch)
		p.loot.spawn("jerky", 1, p.global_position + Vector3(0, 0, -2.0))
		await frames(20)
		await prompt_clear("by loot, pitch %.2f" % pitch)
		p.loot.clear()
		await frames(5)
