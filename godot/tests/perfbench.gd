extends SceneTree
# Windowed, vsync off: a repeatable frame-time benchmark at fixed spots, and an A/B mode that toggles parts of the HUD in the same
# process (toggle, measure, toggle back, several rounds) so the machine's throttling hits both sides equally.
# Per spot: warm up, then median and 95th-percentile frame time, script time (Performance TIME_PROCESS: _process and the draw
# callbacks of the HUD), physics time per step (TIME_PHYSICS_PROCESS), render CPU and GPU time (the viewport's measured render
# time; the Compatibility renderer may report 0 for the GPU), draw calls and triangles.
# Run: godot --path godot --quit-after 4000 -s res://tests/perfbench.gd -- <dir> [spot ...] [ab:<name> ...]
#   spots: square gate bridge meadow forest fight spell (all when none is named)
#   armour:<set>[+<cloak>]: wear that full set (linen hide chain scale iron steel) and cloak (cloak wayfarer mantle) during the run, e.g. armour:steel+wayfarer
#   wolf: one more wild wolf in the fight spot (the reference for what a partner costs there)
#   partner / tamer: play as a Tamer, with a wolf partner out (partner) or without (tamer), e.g. square fight partner
#   ab:    hud (the HUD parts one by one at the square), bag (the bag window), post (the screen pass), all of them with "ab"
const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
var out := "user://perf"
var args: Array = []
var main: Node
var p
var hud
var vp: RID
var rows: Array = []
var lines: PackedStringArray = []

# Marker nodes: one runs first and one last in every _process / _physics_process, so the gap is the script time of the whole tree.
class Probe extends Node:
	var first := true
	var t0 := 0
	var t1 := 0
	var acc := 0                                   # usec in the HUD's own _process (called from here) this frame
	var peer: Probe = null
	var phys0 := 0
	var phys_us := 0
	var script_us := 0
	func _process(dt: float) -> void:
		if first:
			t0 = Time.get_ticks_usec()
		else:
			t1 = Time.get_ticks_usec()
			script_us = t1 - peer.t0
	func _physics_process(dt: float) -> void:
		if first:
			phys0 = Time.get_ticks_usec()
		else:
			phys_us = Time.get_ticks_usec() - peer.phys0

# the HUD's own _process, timed: the HUD is told to stop and this node calls it
class HudCall extends Node:
	var hud_node: Node
	var us := 0
	var draw_us := 0                               # the HUD's draw callbacks this frame
	func _process(dt: float) -> void:
		var t := Time.get_ticks_usec()
		hud_node._process(dt)
		us = Time.get_ticks_usec() - t

# runs the physics callbacks of the player, the NPCs and the monsters itself, timing each kind (they are switched off in the tree meanwhile)
class PhysCall extends Node:
	var bench: SceneTree
	var main_node: Node
	var us := {"player": 0, "npcs": 0, "monsters": 0, "awake": 0}
	var steps := 0
	func _physics_process(dt: float) -> void:
		var t := Time.get_ticks_usec()
		main_node.player._physics_process(dt)
		us.player += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for n in main_node.people_list:
			n._physics_process(dt)
		us.npcs += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		for m in bench.get_nodes_in_group("monsters"):
			if m.global_position.distance_to(main_node.player.global_position) <= 90.0:
				us.awake += 1
			m._physics_process(dt)
		us.monsters += Time.get_ticks_usec() - t
		steps += 1

var probe_a: Probe
var probe_b: Probe
var hudcall: HudCall
var draw_acc := 0
var ui_wrap: Callable

const SPOTS := {
	"square": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	"gate": [Vector3(0, 0, 68), Vector3(0, 4, 55), 0.0],
	"bridge": [Vector3(0, 0, 100), Vector3(0, 0, 70), -0.1],
	"meadow": [Vector3(-70, 0, 20), Vector3(-110, 0, -20), -0.08],
	"forest": [Vector3(0, 0, -108), Vector3(0, 4, -134), -0.02],
	"fight": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
	"spell": [Vector3(0, 0, 13), Vector3(0, 1, -14), -0.04],
}

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	for i in range(1, a.size()):
		args.append(a[i])
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func say(s: String) -> void:
	print(s)
	lines.append(s)

func goto(name: String) -> void:
	var v: Array = SPOTS[name]
	var pos: Vector3 = v[0]
	var d: Vector3 = v[1] - pos
	p.stats.full()
	p.global_position = Vector3(pos.x, World.height(pos.x, pos.z) + 0.3, pos.z)
	p.prev_pos = p.global_position
	p.cur_pos = p.global_position
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = v[2]

# frames of one measurement: returns {frame, script, phys, rcpu, rgpu, draws, tris} as arrays of ms
func sample(n: int, each: Callable = Callable()) -> Dictionary:
	var r := {"frame": [], "script": [], "phys": [], "rcpu": [], "rgpu": [], "draws": [], "tris": [], "hudp": [], "hudd": [], "pstep": []}
	var last := Time.get_ticks_usec()
	var pf := Engine.get_physics_frames()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		r.frame.append((now - last) / 1000.0)
		last = now
		r.script.append(probe_b.script_us / 1000.0)
		r.hudp.append(hudcall.us / 1000.0)
		r.hudd.append(draw_acc / 1000.0)
		draw_acc = 0
		if Engine.get_physics_frames() != pf:                         # a physics step ran since the last sample: its time is fresh
			pf = Engine.get_physics_frames()
			r.phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			r.pstep.append(probe_b.phys_us / 1000.0)
		r.rcpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
		r.rgpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		r.draws.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))
		r.tris.append(float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)) / 1000.0)
		if each.is_valid():
			each.call(i)
	return r

func pct(a: Array, q: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return float(s[clampi(int(floor(q * (s.size() - 1))), 0, s.size() - 1)])

func summary(r: Dictionary) -> Dictionary:
	return {"med": pct(r.frame, 0.5), "p95": pct(r.frame, 0.95), "script": pct(r.script, 0.5), "hudp": pct(r.hudp, 0.5), "hudd": pct(r.hudd, 0.5), "pnode": pct(r.pstep, 0.5), "phys": pct(r.phys, 0.5), "physmax": pct(r.phys, 0.95),
		"rcpu": pct(r.rcpu, 0.5), "rgpu": pct(r.rgpu, 0.5), "draws": pct(r.draws, 0.5), "tris": pct(r.tris, 0.5)}

func fmt(label: String, s: Dictionary) -> String:
	return "%-9s frame %6.2f (p95 %6.2f)  script %5.2f [hud proc %4.2f, hud draw %4.2f]  phys step %5.2f (p95 %5.2f; scripts %4.2f)  render cpu %5.2f gpu %5.2f  draws %4d  tris %5dk  (%.0f fps)" % [
		label, s.med, s.p95, s.script, s.hudp, s.hudd, s.phys, s.physmax, s.pnode, s.rcpu, s.rgpu, int(s.draws), int(s.tris), 1000.0 / maxf(s.med, 0.001)]

# ---- the spots ----
func run_spot(name: String) -> void:
	goto(name)
	await wait(2.0)
	var each := Callable()
	var holders: Array = []
	if name == "fight":
		p.stats.base.VIT = 80
		for i in 5:
			var m: Node3D = Monster.new()
			main.add_child(m)
			var a := TAU * float(i) / 5.0
			var at: Vector3 = p.global_position + Vector3(cos(a), 0, sin(a)) * 5.0
			m.setup("goblin", at, 300 + i)
			m.player = p
			m.stats.base.VIT = 400
			m.stats.full()
			m.state = "chase"
			holders.append(m)
		if "wolf" in args:                                     # one more wild wolf in the fight: what a partner is measured against
			var wm: Node3D = Monster.new()
			main.add_child(wm)
			wm.setup("wolf", p.global_position + Vector3(0.0, 0, 5.0), 77)
			wm.player = p
			wm.stats.base.VIT = 400
			wm.stats.full()
			wm.state = "chase"
			holders.append(wm)
		Input.action_press("attack")
		each = func(i: int) -> void:
			if i % 20 == 0:
				p.stats.full()
				for m in holders:
					if is_instance_valid(m):
						m.stats.full()
	elif name == "spell":
		p.stats.set_class("mage")
		p.equip_class()
		p.tier_override = 2
		each = func(i: int) -> void:
			if i % 45 == 0:
				p.art_cd.clear()
				p.stats.full()
				p._use_art(1)
	await wait(1.0)
	var r: Dictionary = await sample(300, each)
	var s := summary(r)
	rows.append([name, s])
	say(fmt(name, s))
	Input.action_release("attack")
	for m in holders:
		if is_instance_valid(m):
			m.queue_free()
	if name == "spell":
		p.tier_override = 0
		p.stats.set_class("swordsman")
		p.equip_class()
	await wait(0.3)

var fight_mons: Array = []
func run_spot_setup_fight() -> void:
	for i in 5:
		var m: Node3D = Monster.new()
		main.add_child(m)
		var a := TAU * float(i) / 5.0
		m.setup("goblin", p.global_position + Vector3(cos(a), 0, sin(a)) * 5.0, 300 + i)
		m.player = p
		m.stats.base.VIT = 400
		m.stats.full()
		m.state = "chase"
		fight_mons.append(m)
	Input.action_press("attack")
	await wait(1.0)

func clear_fight() -> void:
	Input.action_release("attack")
	for m in fight_mons:
		if is_instance_valid(m):
			m.queue_free()
	fight_mons = []
	await wait(0.3)

# ---- A/B ----
# variants: [name, on Callable, off Callable]; each round measures every variant "off" and then "on", the base ("on" state first) interleaved
func ab(title: String, variants: Array, rounds := 5, frames := 120) -> void:
	say("--- A/B %s (%d rounds x %d frames; A = as shipped, B = part switched off) ---" % [title, rounds, frames])
	var base_acc := {"frame": [], "script": [], "rcpu": [], "rgpu": [], "draws": [], "phys": [], "pstep": []}
	var acc: Dictionary = {}
	for v in variants:
		acc[v[0]] = {"frame": [], "script": [], "rcpu": [], "rgpu": [], "draws": [], "phys": [], "pstep": []}
	for round_i in rounds:
		for v in variants:
			v[2].call()                                      # on (as shipped)
			await wait(0.25)
			var ra: Dictionary = await sample(frames)
			base_acc.frame.append(pct(ra.frame, 0.5))
			base_acc.script.append(pct(ra.script, 0.5))
			base_acc.rcpu.append(pct(ra.rcpu, 0.5))
			base_acc.rgpu.append(pct(ra.rgpu, 0.5))
			base_acc.draws.append(pct(ra.draws, 0.5))
			base_acc.phys.append(pct(ra.phys, 0.5))
			base_acc.pstep.append(pct(ra.pstep, 0.5))
			v[1].call()                                      # off
			await wait(0.25)
			var rb: Dictionary = await sample(frames)
			acc[v[0]].frame.append(pct(rb.frame, 0.5))
			acc[v[0]].script.append(pct(rb.script, 0.5))
			acc[v[0]].rcpu.append(pct(rb.rcpu, 0.5))
			acc[v[0]].rgpu.append(pct(rb.rgpu, 0.5))
			acc[v[0]].draws.append(pct(rb.draws, 0.5))
			acc[v[0]].phys.append(pct(rb.phys, 0.5))
			acc[v[0]].pstep.append(pct(rb.pstep, 0.5))
			v[2].call()
	say("  A (all as shipped, median of rounds): frame %.2f ms  script %.2f  render cpu %.2f  draws %d  phys step %.2f (callbacks %.2f)" % [pct(base_acc.frame, 0.5), pct(base_acc.script, 0.5), pct(base_acc.rcpu, 0.5), int(pct(base_acc.draws, 0.5)), pct(base_acc.phys, 0.5), pct(base_acc.pstep, 0.5)])
	for v in variants:
		var a: Dictionary = acc[v[0]]
		var df: float = pct(base_acc.frame, 0.5) - pct(a.frame, 0.5)
		say("  without %-22s frame %6.2f ms (saves %5.2f)  script %5.2f (saves %5.2f)  render cpu %5.2f  draws %4d  phys step %5.2f (callbacks %5.2f)" % [v[0], pct(a.frame, 0.5), df, pct(a.script, 0.5), pct(base_acc.script, 0.5) - pct(a.script, 0.5), pct(a.rcpu, 0.5), int(pct(a.draws, 0.5)), pct(a.phys, 0.5), pct(a.pstep, 0.5)])

func monsters() -> Array:
	return get_nodes_in_group("monsters")

func set_phys(who: String, on: bool) -> void:
	if who == "npcs" or who == "all":
		for n in main.people_list:
			n.set_physics_process(on)
	if who == "monsters" or who == "all":
		for m in monsters():
			m.set_physics_process(on)
	if who == "player":
		p.set_physics_process(on)

func set_scenery(on: bool) -> void:
	var lv = main.level_node
	if on and lv.solid_body.get_parent() == null:
		lv.add_child(lv.solid_body)
	elif not on and lv.solid_body.get_parent() != null:
		lv.remove_child(lv.solid_body)

var ground_body: Node = null
func set_ground(on: bool) -> void:
	var lv = main.level_node
	if ground_body == null:
		for c in lv.get_children():
			if c is StaticBody3D and c != lv.solid_body:
				ground_body = c
	if on and ground_body.get_parent() == null:
		lv.add_child(ground_body)
	elif not on and ground_body.get_parent() != null:
		lv.remove_child(ground_body)

# takes a part of the scene out of the tree (and puts it back): to find what the physics step's fixed cost is made of
var detached := {}
func set_part(name: String, on: bool) -> void:
	var nodes: Array = []
	match name:
		"level": nodes = [main.level_node]
		"npcs": nodes = main.people_list
		"monsters": nodes = monsters()
		"interior": nodes = [main.interior_node]
		"hud": nodes = [main.hud_node]
	if on:
		for n in detached.get(name, []):
			if is_instance_valid(n) and n.get_parent() == null:
				main.add_child(n)
		detached[name] = []
	else:
		detached[name] = []
		for n in nodes:
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
				detached[name].append(n)

func gfx_shadow(q: int) -> void:
	main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	main.sun.directional_shadow_max_distance = 60.0 if q == 2 else 40.0

func set_ui(on: bool) -> void:
	for c in [hud.ui, hud.ui_bars, hud.ui_act, hud.ui_cd]:
		c.visible = on

func set_bag(open: bool) -> void:
	if hud.bag_open != open:
		hud.toggle_bag()

# ---- the parts of the HUD's main canvas (the original single _draw_ui): time of each, and A/B with each part skipped ----
var part_mask := 0x7F
var part_us := {}
const PARTS := ["gold", "frame", "target", "actions", "menu buttons", "prompt", "hint"]

func parts_draw() -> void:
	var t_all := Time.get_ticks_usec()
	hud.hits = []
	var vs: Vector2 = hud.ui.size
	var open: bool = hud.ui_open()
	for i in PARTS.size():
		if (part_mask & (1 << i)) == 0:
			continue
		if open and (i == 3 or i == 5 or i == 6):
			continue
		var t := Time.get_ticks_usec()
		match i:
			0: hud._draw_gold(vs)
			1: hud._draw_frame(vs)
			2: hud._draw_target(vs)
			3: hud._draw_actions(vs)
			4: hud._draw_menu_buttons(vs)
			5: hud._draw_prompt(vs)
			6: hud._draw_hint(vs)
		part_us[i] = int(part_us.get(i, 0)) + Time.get_ticks_usec() - t
	draw_acc += Time.get_ticks_usec() - t_all

func ab_parts() -> void:
	if hud.get("ui_act") != null:
		return                                       # the canvas was split: this walks the original single one
	say("--- HUD main canvas, part by part (script time of each, ms per frame, 300 frames) ---")
	hud.ui.draw.disconnect(ui_wrap)
	hud.ui.draw.connect(parts_draw)
	for k in 2:
		part_us = {}
		part_mask = 0x7F
		await sample(300)
		var line := ""
		for i in PARTS.size():
			line += "%s %.2f  " % [PARTS[i], float(part_us.get(i, 0)) / 300000.0]
		say("  " + line)
	var variants: Array = []
	for i in PARTS.size():
		variants.append(["part: " + PARTS[i], func(): part_mask = 0x7F & ~(1 << i), func(): part_mask = 0x7F])
	await ab("main canvas parts", variants, 4, 100)

func post_rect() -> ColorRect:
	for c in main.get_children():
		if c is CanvasLayer and c.layer == 1:
			for k in c.get_children():
				if k is ColorRect:
					return k
	return null

func hud_variants() -> Array:
	var vs: Array = []
	vs.append(["whole HUD (layer)", func(): hud.visible = false, func(): hud.visible = true])
	vs.append(["HUD script (_process)", func(): hudcall.set_process(false), func(): hudcall.set_process(true)])
	if hud.get("ui_act") != null:
		vs.append(["ui layers (all four)", func(): set_ui(false), func(): set_ui(true)])
		vs.append(["ui_cd (sweeps)", func(): hud.ui_cd.visible = false, func(): hud.ui_cd.visible = true])
	else:
		vs.append(["ui layer", func(): hud.ui.visible = false, func(): hud.ui.visible = true])
	vs.append(["lock layer", func(): hud.lock_ui.visible = false, func(): hud.lock_ui.visible = true])
	vs.append(["minimap (all)", func(): hud.map.visible = false, func(): hud.map.visible = true])
	vs.append(["minimap quad", func(): hud.map_view.visible = false, func(): hud.map_view.visible = true])
	vs.append(["minimap marks", func(): hud.map_marks.visible = false, func(): hud.map_marks.visible = true])
	vs.append(["minimap ring", func(): hud.map_ring.visible = false, func(): hud.map_ring.visible = true])
	var pr := post_rect()
	if pr != null:
		vs.append(["screen pass (post)", func(): pr.visible = false, func(): pr.visible = true])
	return vs

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	vp = root.get_viewport_rid()
	for ar in args:                                        # "armour:linen" / "armour:hide": the player wears a full set during the run
		if str(ar).begins_with("armour:"):
			var sets := {"linen": ["linen_hood_cloth", "linen_robe_cloth", "linen_gloves_cloth", "linen_sandals_cloth"], "hide": ["hide_cap_light", "hide_jerkin_light", "hide_gloves_light", "hide_boots_light"],
				"chain": ["chain_coif_medium", "chain_hauberk_medium", "chain_gloves_medium", "chain_boots_medium"],
				"scale": ["scale_helm_medium", "scale_cuirass_medium", "scale_gauntlets_medium", "scale_greaves_medium"],
				"iron": ["iron_helm_heavy", "iron_cuirass_heavy", "iron_gauntlets_heavy", "iron_greaves_heavy"],
				"steel": ["steel_greathelm_heavy", "steel_plate_heavy", "steel_gauntlets_heavy", "steel_sabatons_heavy"],
				"cloak": ["traveller_cloak"], "wayfarer": ["wayfarer_cloak"], "mantle": ["wind_mantle"]}
			var ids: Array = []                                 # "armour:steel+wayfarer": a set and a cloak together
			for part in str(ar).trim_prefix("armour:").split("+"):
				ids.append_array(sets[part])
			for id in ids:
				p.eq.slots[load("res://scripts/gear.gd").slot_of(str(id))] = id
			p.refresh_gear()
	probe_a = Probe.new()
	probe_a.process_priority = -100000
	probe_a.process_physics_priority = -100000
	probe_b = Probe.new()
	probe_b.first = false
	probe_b.peer = probe_a
	probe_b.process_priority = 100000
	probe_b.process_physics_priority = 100000
	main.add_child(probe_a)
	main.add_child(probe_b)
	hudcall = HudCall.new()
	hudcall.hud_node = hud
	hud.set_process(false)
	main.add_child(hudcall)
	var pairs: Array = [[hud.ui, hud._draw_ui], [hud.lock_ui, hud._draw_lock], [hud.map_marks, hud._draw_marks], [hud.map_ring, hud._draw_ring]]
	if hud.get("aim_ui") != null:
		pairs.append([hud.aim_ui, hud._draw_aim])
	if hud.get("ui_act") != null:                                  # the canvas split of the frame-rate pass
		pairs.append([hud.ui_bars, hud._draw_bars])
		pairs.append([hud.ui_act, hud._draw_act])
		pairs.append([hud.ui_cd, hud._draw_cd])
	for pair in pairs:
		var ci: CanvasItem = pair[0]
		var cb: Callable = pair[1]
		ci.draw.disconnect(cb)
		var wrapper := func():
			var t := Time.get_ticks_usec()
			cb.call()
			draw_acc += Time.get_ticks_usec() - t
		if ci == hud.ui:
			ui_wrap = wrapper
		ci.draw.connect(wrapper)
	RenderingServer.viewport_set_measure_render_time(vp, true)
	hud.playing = true
	hud.hint_t = 0.0
	p.stats.set_class("swordsman")
	p.equip_class()
	if "partner" in args or "tamer" in args:                    # a Tamer (with a level-6 wolf partner out for "partner", a tough one so it never faints)
		p.stats.set_class("tamer")
		p.equip_class()
		if "partner" in args:
			p.partner_data = {"kind": "wolf", "level": 6, "xp": 0, "hp": 99999.0, "seed": 7, "faint": -1.0}
			p.partner_sync()
			p.partner.stats.base.VIT = 400
			p.partner.stats.full()
	var all := args.is_empty()
	say("perfbench %s" % Time.get_datetime_string_from_system())
	var names := ["square", "gate", "bridge", "meadow", "forest", "fight", "spell"]
	for n in names:
		if all or (n in args):
			await run_spot(n)
	if all or ("ab" in args) or ("ab:hud" in args):
		goto("square")
		await wait(2.0)
		var vs := hud_variants()
		await ab("HUD at the square", vs)
		# with a target, cooldowns and system messages up
		for i in 3:
			p.sys_queue.append("System message %d" % i)
		p.stats.set_class("mage")
		p.equip_class()
		p.stats.full()
		for i in 3:
			p.art_cd[p.arts_bar()[i][0]] = 8.0
		await wait(0.5)
		var pin := func():
			for k in hud.feed_items:
				k[1] = 99.0
			for i in 3:
				p.art_cd[p.arts_bar()[i][0]] = 8.0
		var sm := func(i: int): pin.call()
		await sample(30, sm)
		await ab("HUD, cooldowns and feed up", hud_variants(), 4, 120)
		for k in hud.feed_items:
			k[1] = 0.1
		p.art_cd.clear()
		p.stats.set_class("swordsman")
		p.equip_class()
	for spot in ["square", "bridge", "gate"]:
		if ("ab:phys" in args) or ("ab:phys_" + spot in args):
			goto(spot)
			await wait(2.0)
			var pv: Array = []
			var hist := {}
			for n in main.find_children("*", "", true, false):
				if n.is_physics_processing() or n.is_physics_processing_internal():
					var k := "%s%s%s" % [n.get_class(), (":" + str(n.get_script().resource_path.get_file())) if n.get_script() != null else "", " (internal)" if n.is_physics_processing_internal() else ""]
					hist[k] = int(hist.get(k, 0)) + 1
			say("  nodes with a physics callback: " + str(hist))
			pv.append(["NPCs (10)", set_phys.bind("npcs", false), set_phys.bind("npcs", true)])
			pv.append(["monsters (%d)" % monsters().size(), set_phys.bind("monsters", false), set_phys.bind("monsters", true)])
			pv.append(["NPCs and monsters", set_phys.bind("all", false), set_phys.bind("all", true)])
			pv.append(["player", set_phys.bind("player", false), set_phys.bind("player", true)])
			pv.append(["all three (floor)", func(): set_phys("all", false); set_phys("player", false), func(): set_phys("all", true); set_phys("player", true)])
			for part in ["level", "npcs", "monsters", "interior"]:
				pv.append(["detach " + part, set_part.bind(part, false), set_part.bind(part, true)])
			pv.append(["scenery shapes", func(): set_scenery(false), func(): set_scenery(true)])
			pv.append(["ground collider", func(): set_ground(false), func(): set_ground(true)])
			await ab("physics at the " + spot, pv, 4, 150)
			var awake := 0
			for m in monsters():
				if m.global_position.distance_to(p.global_position) <= 90.0:
					awake += 1
			say("  monsters within 90 m of the player: %d of %d" % [awake, monsters().size()])
	for spot in ["square", "bridge", "gate", "fight"]:
		if "ab:calls" in args or ("ab:calls_" + spot in args):
			goto(spot)
			await wait(1.5)
			if spot == "fight":
				await run_spot_setup_fight()
			var pc := PhysCall.new()
			pc.bench = self
			pc.main_node = main
			main.add_child(pc)
			set_phys("all", false)
			set_phys("player", false)
			await wait(0.5)
			pc.us = {"player": 0, "npcs": 0, "monsters": 0, "awake": 0}
			pc.steps = 0
			var r: Dictionary = await sample(300)
			var n := float(maxi(pc.steps, 1))
			say("physics callbacks at the %s, per step (%d steps): player %.2f ms, 10 NPCs %.2f ms, %d monsters %.2f ms (%.1f of them within 90 m); whole step %.2f ms" % [spot, pc.steps, pc.us.player / 1000.0 / n, pc.us.npcs / 1000.0 / n, monsters().size(), pc.us.monsters / 1000.0 / n, float(pc.us.awake) / n, pct(r.phys, 0.5)])
			set_phys("all", true)
			set_phys("player", true)
			pc.queue_free()
			await clear_fight()
	if "presets" in args:                                  # what Low / Medium / High cost, in three views, three rounds interleaved
		var Settings := load("res://scripts/settings.gd")
		var keep: int = Settings.quality
		var acc2 := {}
		for round_i in 3:
			for q in [2, 1, 0]:
				Settings.quality = q
				Settings.apply_graphics(main)
				for spot in ["square", "forest", "gate"]:
					goto(spot)
					await wait(1.2)
					var r2: Dictionary = await sample(150)
					var key := "%s|%d" % [spot, q]
					if not acc2.has(key):
						acc2[key] = []
					acc2[key].append(summary(r2))
		for spot in ["square", "forest", "gate"]:
			for q in [2, 1, 0]:
				var list: Array = acc2["%s|%d" % [spot, q]]
				var fr: Array = []
				var gp: Array = []
				var rc: Array = []
				var dr: Array = []
				var tr: Array = []
				for e in list:
					fr.append(e.med)
					gp.append(e.rgpu)
					rc.append(e.rcpu)
					dr.append(e.draws)
					tr.append(e.tris)
				say("preset %-6s at the %-7s frame %5.2f ms (%3.0f fps)  render cpu %4.2f gpu %4.2f  draws %4d  tris %5dk" % [["Low", "Medium", "High"][q], spot, pct(fr, 0.5), 1000.0 / pct(fr, 0.5), pct(rc, 0.5), pct(gp, 0.5), int(pct(dr, 0.5)), int(pct(tr, 0.5))])
		Settings.quality = keep
		Settings.apply_graphics(main)
	if "ab:gfx" in args:                                   # the preset settings one at a time, from High (the shipped look)
		for spot in ["square", "forest"]:
			goto(spot)
			await wait(2.0)
			var gv: Array = []
			gv.append(["MSAA 2x off", func(): root.msaa_3d = Viewport.MSAA_DISABLED, func(): root.msaa_3d = Viewport.MSAA_2X])
			gv.append(["shadows off", func(): main.sun.shadow_enabled = false, func(): main.sun.shadow_enabled = true])
			gv.append(["one shadow split, 40 m", func(): gfx_shadow(1), func(): gfx_shadow(2)])
			gv.append(["no grass/flowers/pebbles", func(): main.level_node.set_detail(0), func(): main.level_node.set_detail(2)])
			gv.append(["3D at 75% scale", func(): root.scaling_3d_scale = 0.75, func(): root.scaling_3d_scale = 1.0])
			await ab("graphics settings at the " + spot, gv, 4, 120)
	if "ab:ui" in args:
		goto("square")
		await wait(2.0)
		await ab_parts()
	if all or ("ab" in args) or ("ab:bag" in args):
		goto("square")
		await wait(2.0)
		var swapped: Array = [["bag window open (A closed)", set_bag.bind(true), set_bag.bind(false)]]
		await ab("bag window", swapped, 5, 120)
	if all or ("ab" in args) or ("ab:post" in args):
		goto("square")
		await wait(2.0)
		var pr := post_rect()
		if pr != null:
			await ab("screen pass", [["screen pass (post)", func(): pr.visible = false, func(): pr.visible = true]])
	var f := FileAccess.open(out.path_join("perfbench.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	quit()
