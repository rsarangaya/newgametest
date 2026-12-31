extends Node
# Frame-cost probe for the web build. Does nothing unless the page address has bench=1 (main.gd checks that before it creates this).
# It puts window.gb(cmd, arg) on the page: a measuring script (tests/webbench.js) moves the player to a spot, switches parts of the game off
# and on, and reads Godot's own timers back from window.gbOut (a JSON string). Everything here is for measuring, nothing the player sees.
#   goto <square|bridge|fight>   put the player there (fight also adds five goblins and holds the attack)
#   tog <name> <0|1>             switch a part off (1) or back on (0): see TOGGLES below
#   reset / stats                clear the counters / write them to window.gbOut
#   quality <0|1|2>, scale <f>, steps <n> (max physics steps a frame), hz <n> (physics rate)
#   give <gold|item id> <n>      add gold or items (the bag, what does not fit goes to the Item Box); a new character has none, so this is
#                                how the shops and the smith get tested in the browser
#   give xp <n>                  gain n levels (3 stat points each); give points <n>, give hp <n> and give mp <n> set unspent points, HP and MP
#   spend <STAT> <n>             put n unspent points into a stat (as the Status window's + does)
#   enter <id> / leave           go in through a building's door without walking to it (guild, shop, inn, smithy, church) / out again
#   talk <shop|church|rest>      talk to the nearest person in the room with that job (opens the shop's or the priest's window)
#   peek                         write gold, bag, Item Box, worn gear, attack, level, points, spent, respecs, HP/MP, the room and the window to window.gbOut (to check a save after a reload)

const Monster := preload("res://scripts/monster.gd")
const Loot := preload("res://scripts/loot.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")
const Items := preload("res://scripts/items.gd")

var main: Node
var win: JavaScriptObject
var cb: JavaScriptObject
var fight: Array = []
var timed_phys := false
var timed_proc := false
var us := {}                                       # timed callbacks, microseconds summed since reset
var n_frames := 0
var n_steps := 0
var rows := {"proc": [], "phys": [], "steps": [], "rcpu": [], "draws": [], "objs": [], "tris": []}
var last_pf := 0
var held: Dictionary = {}                          # toggle name -> bool

const SPOTS := {
	"square": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	"bridge": [Vector3(0, 0, 100), Vector3(0, 0, 70), -0.1],
	"fight": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	"gate": [Vector3(0, 0, 68), Vector3(0, 4, 55), 0.0],
	"meadow": [Vector3(-70, 0, 20), Vector3(-110, 0, -20), -0.08],
	"inforest": [Vector3(20, 0, -150), Vector3(20, 4, -190), 0.0],
	"forestedge": [Vector3(-30, 0, -96), Vector3(-10, 4, -140), 0.0],
	"farwest": [Vector3(-200, 0, 0), Vector3(-240, 0, -30), 0.0],
	"farsouth": [Vector3(60, 0, 200), Vector3(60, 0, 160), 0.0],
	"downs": [Vector3(450, 0, 60), Vector3(490, 2, 60), 0.0],             # MX.1: the new land (east, south, north-east)
	"southland": [Vector3(120, 0, 340), Vector3(150, 2, 370), 0.0],
	"crags": [Vector3(430, 0, -300), Vector3(400, 2, -340), 0.0],
	"church": [Vector3(32, 0, -30.6), Vector3(32, 3, -42), -0.05],         # at the church's front door
}

func setup(m: Node) -> void:
	main = m
	process_priority = 1000                        # after everything else in the frame
	process_physics_priority = 1000
	win = JavaScriptBridge.get_interface("window")
	cb = JavaScriptBridge.create_callback(_call)
	win.gb = cb
	last_pf = Engine.get_physics_frames()
	m.add_child(self)

func _call(a: Array) -> void:
	var cmd := str(a[0])
	var arg := str(a[1]) if a.size() > 1 else ""
	var arg2 := str(a[2]) if a.size() > 2 else ""
	match cmd:
		"goto": _goto(arg)
		"tog": _tog(arg, arg2 == "1")
		"reset": _reset()
		"stats": win.gbOut = JSON.stringify(_stats())
		"give": _give(arg, int(arg2) if arg2 != "" else 1)
		"spend":
			for i in (int(str(a[2])) if a.size() > 2 else 1):
				main.player.stats.spend(arg)
		"enter": main.interior_node.enter(arg)
		"leave": main.interior_node.leave()
		"talk": _talk(arg)
		"peek": win.gbOut = JSON.stringify(_peek())
		"quality":
			Settings.quality = int(arg)
			Settings.apply_graphics(main)
		"scale":
			Settings.auto_res = false
			main.get_viewport().scaling_3d_scale = float(arg)
		"autores": Settings.auto_res = (arg == "1")
		"shadowdist": main.sun.directional_shadow_max_distance = float(arg)
		"steps": Engine.max_physics_steps_per_frame = int(arg)
		"hz": Engine.physics_ticks_per_second = int(arg)
		"kids": win.gbOut = JSON.stringify(_kids(main.level_node if arg == "" else main.level_node.get_node(arg)))
		"hide": _hide(arg, arg2 == "1")
		"hudhide":
			var hn = main.hud_node.get(arg)
			if hn is CanvasItem:
				(hn as CanvasItem).visible = arg2 != "1"
		"hidecls":                                  # hide the level's direct children of one class; arg3 = "big" keeps those with a mesh of 500+ triangles
			for c in main.level_node.get_children():
				if c.is_class(arg) and c is Node3D:
					(c as Node3D).visible = arg2 != "1"
		"hidekind":                                 # the level's scattered nature by kind (tree, tree_far, bush, rock, grass ...)
			main.level_node._kind_off[arg] = arg2 == "1"
			main.level_node._cull_prev = Vector3(1e9, 0, 0)
		"mmiset":                                   # mmiset <kind> <property> <number or "noaabb">: set a property on every scattered MultiMeshInstance of a kind
			var idx := 0
			for d in main.level_node.detail_nodes:
				if d[1] == arg:
					idx += 1
					if arg2.begins_with("only"):                # only<N>=<K>: of every N cells keep K visible
						var nk := arg2.substr(4).split("=")
						(d[0] as MultiMeshInstance3D).visible = (idx % int(nk[0])) < int(nk[1])
					elif arg2.begins_with("custom_aabb"):
						(d[0] as MultiMeshInstance3D).custom_aabb = AABB()
					else:
						var parts := arg2.split("=")
						(d[0] as MultiMeshInstance3D).set(parts[0], float(parts[1]))
		"kinds":
			var kd := {}
			var cam: Vector3 = main.player.global_position
			for d in main.level_node.detail_nodes:
				var mmi: MultiMeshInstance3D = d[0]
				var e: Dictionary = kd.get(d[1], {"cells": 0, "inst": 0, "near_inst": 0, "tris_inst": 0, "mi": 0})
				var mm: MultiMesh = mmi.multimesh
				e.cells += 1
				e.on = int(e.get("on", 0)) + (1 if mmi.visible else 0)
				e.inst += mm.instance_count
				var tp := 0
				for si in mm.mesh.get_surface_count():
					var arr = mm.mesh.surface_get_arrays(si)
					tp += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				e.tris_inst = tp
				var dist := cam.distance_to(mmi.global_transform * mmi.get_aabb().get_center())
				if dist < mmi.visibility_range_end and dist >= mmi.visibility_range_begin and mmi.visible:
					e.near_inst += mm.instance_count
					e.mi += 1
				kd[d[1]] = e
			win.gbOut = JSON.stringify(kd)
		"outline":                                  # 1 = take the ink outline pass off every material in the level, characters and monsters
			_outlines(arg == "1")
		"sky":                                      # 0 as shipped, 1 plain colour, 2 radiance cube 32 px, 3 sky only drawn, never lit (ambient colour)
			var env: Environment = (main.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment
			match arg:
				"0":
					env.background_mode = Environment.BG_SKY
					env.sky.radiance_size = Sky.RADIANCE_SIZE_256
					env.sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC
				"1": env.background_mode = Environment.BG_COLOR
				"2": env.sky.radiance_size = Sky.RADIANCE_SIZE_32
				"3": env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		"vis":                                      # visible geometry outside the level, townspeople and monsters, grouped by parent
			var vd := {}
			for g in main.find_children("*", "GeometryInstance3D", true, false):
				if g.is_visible_in_tree() and not main.level_node.is_ancestor_of(g):
					var par := str(g.get_parent().name) + "/" + str(g.get_parent().get_parent().name)
					vd[par] = int(vd.get(par, 0)) + 1
			win.gbOut = JSON.stringify(vd)
		"mi_top":                                   # the level's biggest meshes in view: [tris, distance m, in frustum, has outline pass]
			var cam := main.get_viewport().get_camera_3d()
			var rows2: Array = []
			var tot_in := 0
			for c in main.level_node.get_children():
				if c is MeshInstance3D and c.mesh and c.visible:
					var t := 0
					for si in c.mesh.get_surface_count():
						var arr = c.mesh.surface_get_arrays(si)
						var idx = arr[Mesh.ARRAY_INDEX]
						t += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
					var ab: AABB = c.global_transform * c.get_aabb()
					var inf := false
					for k in 8:
						if cam.is_position_in_frustum(ab.get_endpoint(k)):
							inf = true
					if cam.is_position_in_frustum(ab.get_center()):
						inf = true
					if inf:
						tot_in += t
					rows2.append([t, snappedf(cam.global_position.distance_to(ab.get_center()), 1.0), inf, c.material_override != null and c.material_override.next_pass != null])
			rows2.sort_custom(func(a, b): return a[0] > b[0])
			win.gbOut = JSON.stringify({"in_frustum_tris": tot_in, "top": rows2.slice(0, 16)})
		"clscount":
			var d := {}
			for c in main.level_node.get_children():
				d[c.get_class()] = int(d.get(c.get_class(), 0)) + 1
			win.gbOut = JSON.stringify(d)
		"info":
			win.gbOut = JSON.stringify({"quality": Settings.quality, "auto_res": Settings.auto_res, "scale": main.get_viewport().scaling_3d_scale, "canvas": JavaScriptBridge.eval("document.querySelector('canvas').width + 'x' + document.querySelector('canvas').height"),
				"res_cap": main.res_cap, "gpu": Settings.gpu_name(), "monsters": get_tree().get_nodes_in_group("monsters").size(),
				"max_steps": Engine.max_physics_steps_per_frame, "hz": Engine.physics_ticks_per_second})

var _stash := {}
var _casts := {}
func _outlines(off: bool) -> void:
	var mats := {}
	for g in main.find_children("*", "GeometryInstance3D", true, false):
		if g is MeshInstance3D:
			var mi := g as MeshInstance3D
			if mi.mesh:
				for si in mi.mesh.get_surface_count():
					var m := mi.get_active_material(si)
					if m:
						mats[m] = true
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			var mesh: Mesh = (g as MultiMeshInstance3D).multimesh.mesh
			for si in mesh.get_surface_count():
				var m2 := mesh.surface_get_material(si)
				if m2:
					mats[m2] = true
	for m in mats:
		if off and m.next_pass != null and m.next_pass.shader == load("res://shaders/outline.gdshader"):
			_stash[m] = m.next_pass
			m.next_pass = null
		elif not off and _stash.has(m):
			m.next_pass = _stash[m]
	if not off:
		_stash.clear()

func _kids(n: Node) -> Array:
	var r: Array = []
	for c in n.get_children():
		var meshes := 0
		var multi := 0
		var tris := 0
		var cs: Array = c.find_children("*", "GeometryInstance3D", true, false)
		if c is GeometryInstance3D:
			cs.append(c)
		for g in cs:
			if g is MeshInstance3D and g.mesh:
				meshes += 1
				for si in g.mesh.get_surface_count():
					var arr = g.mesh.surface_get_arrays(si)
					var idx = arr[Mesh.ARRAY_INDEX]
					tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
			elif g is MultiMeshInstance3D and g.multimesh:
				multi += g.multimesh.instance_count
		r.append([c.name, c.get_class(), c.get_child_count(), meshes, multi, tris])
	return r

# hide / show one child of the level by name
func _hide(path: String, on: bool) -> void:
	var n: Node = main.level_node.get_node_or_null(path)
	if n:
		n.visible = not on

func _give(what: String, n: int) -> void:
	var p = main.player
	if what == "gold":
		p.money = maxi(int(p.money) + n, 0)
	elif what == "xp":
		for i in n:
			p.stats.gain_xp(p.stats.xp_next())
	elif what == "points":
		p.stats.points = maxi(n, 0)
	elif what == "hp":
		p.stats.hp = clampf(float(n), 1.0, p.stats.max_hp())
	elif what == "mp":
		p.stats.mp = clampf(float(n), 0.0, p.stats.max_mp())
	elif Items.has(what) and n > 0:
		var left: int = p.inv.add(what, n)
		if left > 0:
			p.inv.box_add(what, left)

func _peek() -> Dictionary:
	var p = main.player
	var bag := {}
	for s in p.inv.slots:
		if s != null:
			bag[s.id] = int(bag.get(s.id, 0)) + int(s.n)
	return {"gold": int(p.money), "bag": bag, "box": p.inv.box.duplicate(), "worn": p.eq.to_dict(), "atk": p.stats.weapon_atk, "def": p.stats.armor, "hp": p.stats.hp, "level": p.stats.level,
		"mp": p.stats.mp, "max_hp": p.stats.max_hp(), "max_mp": p.stats.max_mp(), "points": p.stats.points, "base": p.stats.base, "spent": p.stats.spent, "respecs": p.respecs,
		"inside": main.interior_node.inside, "window": ("church" if main.hud_node.service == main.hud_node.churchview else "shop") if main.hud_node.shop_open else ""}

# talk to the nearest person in the room we are in who has this job (a meta flag set in interior.gd)
func _talk(job: String) -> void:
	var I = main.interior_node
	if I.inside == "":
		return
	var best: Node3D = null
	var bd := 1e9
	for s in I.rooms[I.inside].people:
		if s.has_meta(job):
			var d: float = s.global_position.distance_to(main.player.global_position)
			if d < bd:
				bd = d
				best = s
	if best != null:
		I._talk(best)

func _goto(name: String) -> void:
	clear_fight()
	var v: Array = SPOTS[name]
	var pos: Vector3 = v[0]
	var d: Vector3 = v[1] - pos
	var p = main.player
	p.stats.full()
	p.global_position = Vector3(pos.x, World.height(pos.x, pos.z) + 0.3, pos.z)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = v[2]
	if name == "fight":
		p.stats.base.VIT = 80
		for i in 5:
			var m: Node3D = Monster.new()
			main.add_child(m)
			var ang := TAU * float(i) / 5.0
			m.setup("goblin", p.global_position + Vector3(cos(ang), 0, sin(ang)) * 5.0, 300 + i)
			m.player = p
			m.stats.base.VIT = 400
			m.stats.full()
			m.state = "chase"
			fight.append(m)
		Input.action_press("attack")

func clear_fight() -> void:
	Input.action_release("attack")
	for m in fight:
		if is_instance_valid(m):
			m.queue_free()
	fight = []

func _monsters() -> Array:
	return get_tree().get_nodes_in_group("monsters")

func _chars() -> Array:
	var r: Array = [main.rig_node]
	for n in main.people_list:
		r.append(n.body)
	return r

func _tog(name: String, on: bool) -> void:
	held[name] = on
	match name:
		"npc_phys": for n in main.people_list: n.set_physics_process(not on)
		"mon_phys": for m in _monsters(): m.set_physics_process(not on)
		"player_phys": main.player.set_physics_process(not on)
		"npc_hide": for n in main.people_list: n.visible = not on
		"mon_hide": for m in _monsters(): m.visible = not on
		"npc_proc": for c in _chars().slice(1): c.set_process(not on)
		"mon_proc": for m in _monsters(): m.set_process(not on and m.spec.has("rig"))
		"player_proc": main.rig_node.set_process(not on)
		"hud_off":
			main.hud_node.visible = not on
			main.hud_node.set_process(not on)
		"post_off": main.post.shader = null if on else load("res://shaders/post.gdshader")
		"level_hide": main.level_node.visible = not on
		"level_proc": main.level_node.set_process(not on)
		"shadows": main.sun.shadow_enabled = not on
		"loot_proc":
			for c in main.get_children():
				if c.get_script() == Loot:
					c.set_process(not on)
		"cam_proc": main.cam_node.set_process(not on)
		"rig_hide": main.rig_node.visible = not on
		"sea_hide":
			main.level_node.sea_near.visible = not on
			main.level_node.sea_far.visible = not on
		"terrain_hide":
			for c in main.level_node.get_children():
				if c is MeshInstance3D and c.material_override == main.level_node.terrain_mat:
					c.visible = not on
		"casters_off":                              # the level's meshes stop casting shadows (on) and are put back (off)
			for c in main.level_node.get_children():
				if c is GeometryInstance3D:
					if on:
						_casts[c] = c.cast_shadow
						c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif _casts.has(c):
						c.cast_shadow = _casts[c]
			if not on:
				_casts.clear()
		"hud_part":                                 # hud field name in arg2 slot (see command hudhide)
			pass
		"no3d": main.get_viewport().disable_3d = on
		"all_hide":                                 # every visible child of main that draws, except the camera and light: what is still drawn is the fixed cost
			for c in main.get_children():
				if c != main.cam_node and c != main.sun and c is CanvasItem or (c is Node3D and c != main.cam_node and c != main.sun and c != main.player):
					c.set("visible", not on)
		"fog":
			(main.find_children("*", "WorldEnvironment", false, false)[0] as WorldEnvironment).environment.fog_enabled = not on
		"timed_phys": _timed_phys(on)
		"timed_proc": _timed_proc(on)

# the physics callbacks of the player, townspeople and monsters are run from here, timed, instead of by the tree
func _timed_phys(on: bool) -> void:
	timed_phys = on
	main.player.set_physics_process(not on)
	for n in main.people_list: n.set_physics_process(not on)
	for m in _monsters(): m.set_physics_process(not on)
	set_physics_process(on)

func _timed_proc(on: bool) -> void:
	timed_proc = on
	for c in _chars(): c.set_process(not on)
	for m in _monsters(): m.set_process(not on and m.spec.has("rig"))
	main.hud_node.set_process(not on)
	main.cam_node.set_process(not on)
	main.level_node.set_process(not on)
	set_process(true)

func _t(key: String, t0: int) -> void:
	us[key] = int(us.get(key, 0)) + Time.get_ticks_usec() - t0

func _physics_process(dt: float) -> void:
	if not timed_phys:
		return
	n_steps += 1
	var t := Time.get_ticks_usec()
	main.player._physics_process(dt)
	_t("p_player", t)
	t = Time.get_ticks_usec()
	for n in main.people_list:
		n._physics_process(dt)
	_t("p_npcs", t)
	t = Time.get_ticks_usec()
	for m in _monsters():
		m._physics_process(dt)
	_t("p_monsters", t)

func _process(dt: float) -> void:
	n_frames += 1
	rows.proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	rows.phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	var pf := Engine.get_physics_frames()
	rows.steps.append(pf - last_pf)
	last_pf = pf
	rows.rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()))
	rows.draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
	rows.objs.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)))
	rows.tris.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
	if not timed_proc:
		return
	var t := Time.get_ticks_usec()
	main.rig_node._process(dt)
	_t("c_player", t)
	t = Time.get_ticks_usec()
	for n in main.people_list:
		if n.body.visible and n.visible:
			n.body._process(dt)
	_t("c_npcs", t)
	t = Time.get_ticks_usec()
	for m in _monsters():
		if m.is_processing():
			m._process(dt)
		elif m.spec.has("rig"):
			m._process(dt)
	_t("c_monsters", t)
	t = Time.get_ticks_usec()
	main.hud_node._process(dt)
	_t("hud", t)
	t = Time.get_ticks_usec()
	main.cam_node._process(dt)
	_t("cam", t)
	t = Time.get_ticks_usec()
	main.level_node._process(dt)
	_t("level", t)

func _reset() -> void:
	us.clear()
	n_frames = 0
	n_steps = 0
	for k in rows:
		rows[k] = []

func _med(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return float(s[s.size() / 2])

func _stats() -> Dictionary:
	var r := {"frames": n_frames, "steps": n_steps,
		"proc": _med(rows.proc), "phys": _med(rows.phys), "steps_per_frame": _med(rows.steps),
		"steps_mean": 0.0,
		"rcpu": _med(rows.rcpu), "draws": _med(rows.draws), "objs": _med(rows.objs), "ktris": _med(rows.tris) / 1000.0}
	var sm := 0.0
	for x in rows.steps:
		sm += x
	r.steps_mean = sm / maxf(1.0, rows.steps.size())
	for k in us:                                   # per frame (c_, hud, ...) or per physics step (p_)
		r[k] = float(us[k]) / 1000.0 / maxf(1.0, float(n_steps if str(k).begins_with("p_") else n_frames))
	return r
