extends SceneTree
# Windowed: the armour that shows on the player. Each piece shows and hides the right parts (body surfaces, hair); every mix of the
# four slots across the sets; class changes; save and load; the Show headgear setting; nothing left behind after taking pieces off;
# the guild's gift at registration; models loaded only when worn; tier 2 detail. Uses its own save under user://test/.
# Run: godot --path godot -s res://tests/armourtest.gd -- <dir>
const Gear := preload("res://scripts/gear.gd")
const Armour := preload("res://scripts/armour.gd")
const Settings := preload("res://scripts/settings.gd")
const SaveGame := preload("res://scripts/savegame.gd")
var out := "user://armourtest"
var fails := 0
var main: Node
var p
var rig

const SETS := {
	"hide": ["hide_cap_light", "hide_jerkin_light", "hide_gloves_light", "hide_boots_light"],
	"studded": ["studded_cap_light", "studded_jerkin_light", "studded_gloves_light", "studded_boots_light"],
	"linen": ["linen_hood_cloth", "linen_robe_cloth", "linen_gloves_cloth", "linen_sandals_cloth"],
	"silk": ["silk_hood_cloth", "silk_robe_cloth", "silk_gloves_cloth", "silk_slippers_cloth"],
	"chain": ["chain_coif_medium", "chain_hauberk_medium", "chain_gloves_medium", "chain_boots_medium"],
	"scale": ["scale_helm_medium", "scale_cuirass_medium", "scale_gauntlets_medium", "scale_greaves_medium"],
	"iron": ["iron_helm_heavy", "iron_cuirass_heavy", "iron_gauntlets_heavy", "iron_greaves_heavy"],
	"steel": ["steel_greathelm_heavy", "steel_plate_heavy", "steel_gauntlets_heavy", "steel_sabatons_heavy"],
}
const CLOAKS := ["traveller_cloak", "wayfarer_cloak", "wind_mantle"]
# triangles allowed per piece
const LIMITS := {"body": 3200, "head": 800, "hands": 700, "feet": 1400, "cloak": 1200}
const SLOTS := ["head", "body", "hands", "feet"]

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

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func wear(ids: Array) -> void:
	for s in SLOTS + ["cloak"]:
		p.eq.slots[s] = ""
	for id in ids:
		p.eq.slots[Gear.slot_of(str(id))] = id
	p.refresh_gear()

var surf_names := {}                              # vertex count of a body surface -> its material name (from the body as imported)

func surfaces() -> Array:                         # the names of the materials of the body's surfaces now
	if surf_names.is_empty():
		var f: Mesh = rig.body_full if rig.body_full != null else rig.body_mi.mesh
		for s in f.get_surface_count():
			surf_names[(f.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()] = str(f.surface_get_material(s).resource_name)
	var r: Array = []
	var m: Mesh = rig.body_mi.mesh
	for s in m.get_surface_count():
		r.append(surf_names.get((m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "?"))
	return r

func has_surface(key: String) -> bool:
	for n in surfaces():
		if str(n).contains(key):
			return true
	return false

# draw calls the rig's meshes cost: every surface once, once more for an outline pass (next_pass), once more in the shadow pass if it casts one
func draws_of(mi: MeshInstance3D) -> int:
	var n := 0
	for si in mi.mesh.get_surface_count():
		var m: Material = mi.get_surface_override_material(si)
		if m == null:
			m = mi.mesh.surface_get_material(si)
		var d := 1
		while m != null and m.next_pass != null:
			d += 1
			m = m.next_pass
		n += d
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			n += 1
	return n

func rig_draws() -> int:                           # the body and every armour piece now on it
	var n := draws_of(rig.body_mi)
	for c in rig.skel.get_children():
		if str(c.name).begins_with("Armour_"):
			n += draws_of(c as MeshInstance3D)
	return n

func worn() -> Array:                             # the armour nodes on the skeleton
	var r: Array = []
	for c in rig.skel.get_children():
		if str(c.name).begins_with("Armour_"):
			r.append(str(c.name).trim_prefix("Armour_"))
	r.sort()
	return r

func tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

func hair_tris() -> int:
	return tris(rig.hair_mi.mesh)

func _run() -> void:
	await wait(4.0)
	Settings.defaults()
	p = main.player
	rig = main.rig_node
	await wait(1.0)
	# --- nothing worn: as today; no model loaded
	wear([])
	await wait(0.3)
	var base_surf: int = rig.body_mi.mesh.get_surface_count()
	surfaces()
	check(worn().is_empty() and has_surface("Tops") and has_surface("Shoes"), "nothing worn: no armour nodes, the hoodie and shoes show")
	var hair0 := hair_tris()
	check(Armour._src.is_empty() or not Armour._src.has("linen"), "no armour model is loaded while none is worn")
	# --- each piece alone
	for sn in SETS:
		var ids: Array = SETS[sn]
		for i in 4:
			wear([ids[i]])
			await wait(0.25)
			var slot: String = SLOTS[i]
			check(worn() == [slot], "%s: only the %s piece shows" % [ids[i], slot])
			check(has_surface("Tops") == (slot != "body"), "%s: the hoodie is %s" % [ids[i], "hidden" if slot == "body" else "left alone"])
			check(has_surface("Shoes") == (slot != "feet"), "%s: the shoes are %s" % [ids[i], "hidden" if slot == "feet" else "left alone"])
			check(has_surface("Bottoms"), "%s: the trousers stay" % ids[i])
			if slot == "head":
				check(hair_tris() < hair0, "%s: the crown of the hair is left out (%d to %d)" % [ids[i], hair0, hair_tris()])
			else:
				check(hair_tris() == hair0, "%s: the hair is untouched" % ids[i])
	# --- every mix: each slot from none or one of the four sets
	var mixes := 0
	var bad := 0
	var names: Array = SETS.keys()
	var ns := SETS.size() + 1
	for a in ns:
		for b in ns:
			for c in ns:
				for d in ns:
					var pick := [a, b, c, d]
					if (a + b * ns + c * ns * ns + d * ns * ns * ns) % 29 != 0 and (a + b + c + d) != 0:
						continue                                         # about a 29th of the mixes, always the empty and some full ones
					var ids: Array = []
					var want: Array = []
					for i in 4:
						if pick[i] > 0:
							ids.append(SETS[names[pick[i] - 1]][i])
							want.append(SLOTS[i])
					wear(ids)
					await process_frame
					await process_frame
					want.sort()
					var ok: bool = worn() == want and has_surface("Tops") == not want.has("body") and has_surface("Shoes") == not want.has("feet") and has_surface("Bottoms")
					mixes += 1
					if not ok:
						bad += 1
						print("   bad mix ", ids, " worn ", worn())
	check(bad == 0, "%d mixes across the sets show exactly their pieces" % mixes)
	# --- a cloak over every body piece (and over the hoodie), each cloak, with the other pieces from the same set
	var cmix := 0
	var cbad := 0
	for cid in CLOAKS:
		for sn in [""] + SETS.keys():
			var ids2: Array = [cid]
			var want2: Array = ["cloak"]
			if sn != "":
				ids2.append_array(SETS[sn])
				want2.append_array(SLOTS)
			wear(ids2)
			await wait(0.1)
			want2.sort()
			var okc: bool = worn() == want2 and has_surface("Tops") == (sn == "") and has_surface("Bottoms")
			cmix += 1
			if not okc:
				cbad += 1
				print("   bad cloak mix ", ids2, " worn ", worn())
	check(cbad == 0, "%d cloak mixes (each cloak over the hoodie and over every set) show the cloak and the set" % cmix)
	# the 10-draw-call limit: a full set and a cloak add at most 10 draws (surfaces, outline passes and shadow passes) to the bare rig
	wear([])
	await wait(0.3)
	var bare_draws: int = rig_draws()
	for sn in ["chain", "scale", "iron", "steel", "hide", "linen"]:
		for cl in CLOAKS:
			wear(SETS[sn] + [cl])
			await wait(0.2)
			var extra: int = rig_draws() - bare_draws
			check(extra <= 10, "%s + %s adds %d draw calls to the bare rig's %d (limit 10)" % [sn, cl, extra, bare_draws])
	wear([CLOAKS[0]])
	await wait(0.3)
	check(worn() == ["cloak"] and has_surface("Tops") and has_surface("Shoes") and hair_tris() == hair0, "a cloak alone changes no body surface and leaves the hair")
	var cn: Node3D = rig.skel.get_node("Armour_cloak")
	check(cn != null and cn.get_parent() == rig.skel, "the cloak hangs on the skeleton (first person hides the rig, and it with it)")
	var vis_before: bool = cn.is_visible_in_tree()
	rig.visible = false
	check(vis_before and not cn.is_visible_in_tree(), "first person (the rig hidden) hides the cloak")
	rig.visible = true
	# the swing follows the speed
	p.velocity = Vector3.ZERO
	await wait(0.4)
	var f0: float = rig.cloak_flare
	for i in 90:
		p.velocity = Vector3(0.0, 0.0, -8.0)
		await process_frame
	var f1: float = rig.cloak_flare
	p.velocity = Vector3.ZERO
	check(f0 < 0.2 and f1 > 0.5, "the cloak swings out with speed (flare %.2f standing, %.2f at 8 m/s)" % [f0, f1])
	# townsfolk wear nothing of ours
	var npc_armour := 0
	for n in main.get_children():
		if n != p and n.get("others") != null:
			npc_armour += n.find_children("Armour_*", "MeshInstance3D", true, false).size()
	check(npc_armour == 0, "townsfolk have no armour nodes")
	# --- the headgear setting
	wear(SETS["linen"])
	await wait(0.3)
	check(worn() == ["body", "feet", "hands", "head"] and hair_tris() < hair0, "a full Linen set shows, the hair crown is out")
	Settings.show_headgear = false
	await wait(0.3)
	check(worn() == ["body", "feet", "hands"] and hair_tris() == hair0, "Show headgear off: the hood is gone and the hair is whole")
	check(p.eq.get_id("head") == "linen_hood_cloth", "Show headgear off: the hood is still worn (for its defence)")
	Settings.show_headgear = true
	await wait(0.3)
	check(worn().has("head"), "Show headgear on again: the hood is back")
	# --- tier 2 adds detail
	var t1: Array = Armour.piece(["linen", 1], "body")
	var t2: Array = Armour.piece(["linen", 2], "body")
	check(tris(t2[0]) > tris(t1[0]), "Silk has detail faces that Linen leaves out (%d against %d triangles)" % [tris(t2[0]), tris(t1[0])])
	var h1: Array = Armour.piece(["hide", 1], "body")
	var h2: Array = Armour.piece(["hide", 2], "body")
	check(tris(h2[0]) > tris(h1[0]), "Studded has studs that Hide leaves out (%d against %d)" % [tris(h2[0]), tris(h1[0])])
	for sn in ["hide", "linen", "chain", "plate"]:
		for sl in SLOTS:
			var pc: Array = Armour.piece([sn, 2], sl)
			check(not pc.is_empty() and tris(pc[0]) > 0 and tris(pc[0]) <= int(LIMITS[sl]), "%s %s: %d triangles are within the limit of %d" % [sn, sl, tris(pc[0]) if not pc.is_empty() else 0, LIMITS[sl]])
	for cl in [["cloak", 1], ["cloak", 2], ["mantle", 1]]:
		var pc: Array = Armour.piece(cl, "cloak")
		check(not pc.is_empty() and tris(pc[0]) > 0 and tris(pc[0]) <= int(LIMITS["cloak"]), "%s tier %d cloak: %d triangles are within the limit of %d" % [cl[0], cl[1], tris(pc[0]) if not pc.is_empty() else 0, LIMITS["cloak"]])
	for pair in [["chain", "chain"], ["plate", "plate"]]:
		for sl in SLOTS:
			var a1: Array = Armour.piece([pair[0], 1], sl)
			var a2: Array = Armour.piece([pair[0], 2], sl)
			check(tris(a2[0]) >= tris(a1[0]), "%s %s: tier 2 has at least tier 1's triangles (%d against %d)" % [pair[0], sl, tris(a2[0]), tris(a1[0])])
	check(tris(Armour.piece(["chain", 2], "body")[0]) > tris(Armour.piece(["chain", 1], "body")[0]), "Scale has scales that Chain leaves out")
	check(tris(Armour.piece(["plate", 2], "head")[0]) > tris(Armour.piece(["plate", 1], "head")[0]), "the Steel greathelm has a visor and crest that the Iron helm leaves out")
	check(tris(Armour.piece(["cloak", 2], "cloak")[0]) > tris(Armour.piece(["cloak", 1], "cloak")[0]), "the Wayfarer's cloak has a fur collar that the Traveller's leaves out")
	check(Armour.spec(["plate", 1]) > 0.0 and Armour.spec(["hide", 1]) == 0.0, "plate is glossy, leather is not")
	# --- class change: armour stays
	wear(SETS["hide"])
	await wait(0.3)
	var before := worn()
	for cls in ["mage", "archer", "swordsman"]:
		p.stats.set_class(cls)
		p.equip_class()
		await wait(0.3)
		check(worn() == before and p.eq.get_id("body") == "hide_jerkin_light", "class change to %s keeps the armour on" % cls)
	wear(SETS["steel"] + ["wayfarer_cloak"])
	await wait(0.3)
	before = worn()
	for cls in ["mage", "swordsman"]:
		p.stats.set_class(cls)
		p.equip_class()
		await wait(0.3)
		check(worn() == before and p.eq.get_id("cloak") == "wayfarer_cloak", "class change to %s keeps the plate and the cloak on" % cls)
	# --- save and load
	wear(["silk_hood_cloth", "hide_jerkin_light", "linen_gloves_cloth", "hide_boots_light", "traveller_cloak"])
	await wait(0.3)
	SaveGame.save(p)
	wear([])
	await wait(0.3)
	check(worn().is_empty() and has_surface("Tops"), "taken all off: nothing is left behind")
	check(SaveGame.load_into(p), "the test save loads")
	await wait(0.4)
	check(worn() == ["body", "cloak", "feet", "hands", "head"] and not has_surface("Tops") and not has_surface("Shoes"), "after loading the armour and the cloak show at once")
	# --- taking pieces off one by one
	for s in SLOTS + ["cloak"]:
		p.eq.slots[s] = ""
		p.refresh_gear()
		await wait(0.2)
	check(worn().is_empty() and rig.body_mi.mesh.get_surface_count() == base_surf and hair_tris() == hair0, "taking them off one by one leaves nothing behind")
	# --- the guild's gift
	for cls in ["mage", "swordsman"]:
		wear([])
		p.stats.set_class(cls)
		p.give_starter_set()
		p.refresh_gear()
		await wait(0.4)
		check(worn() == ["body", "feet", "hands", "head"], "%s: the guild's gift shows at registration" % cls)
	wear([])
	print("done, fails: ", fails)
	quit(1 if fails > 0 else 0)
