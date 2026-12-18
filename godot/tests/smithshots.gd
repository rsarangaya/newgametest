extends SceneTree
# Windowed: pictures of the smith's Upgrade tab and of the "+N" badge: enough and not enough materials, a worn piece, a finished +5, a
# starter piece, the question in "Sell all materials" with its warning, the badge in the bag and in the equipment tab, at 1280x720 and
# 1920x1080 and once at 800x600. Real clicks and keys at the blacksmith.
# Run: godot --path godot -s res://tests/smithshots.gd -- <dir>
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Shops := preload("res://scripts/shops.gd")
const Settings := preload("res://scripts/settings.gd")
var out := "user://smithshots"
var fails := 0
var checks := 0
var main: Node
var p
var hud
var sv
var I
var stub
var real_sfx
var made: Array = []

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
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true, false, true).timeout

func shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(n + ".png"))

func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await wait(0.08)
	key(k, false)
	await wait(0.2)

# events go in window pixels; the game's layout is in viewport units (the window is stretched), so scale the point
func wpos(pos: Vector2) -> Vector2:
	return pos * float(DisplayServer.window_get_size().y) / root.get_visible_rect().size.y

func mouse_move(pos_v: Vector2) -> void:
	var pos := wpos(pos_v)
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await wait(0.08)

func mouse_btn(pos_v: Vector2, down: bool, dbl := false) -> void:
	var pos := wpos(pos_v)
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.double_click = dbl
	Input.parse_input_event(e)
	await wait(0.08)

func click(pos: Vector2, dbl := false) -> void:
	await mouse_move(pos)
	await mouse_btn(pos, true, dbl)
	await mouse_btn(pos, false)

func clear_monsters() -> void:
	for m in get_nodes_in_group("monsters"):
		m.global_position = Vector3(500, -50, 500)
		m.set_physics_process(false)
		m.set_process(false)
		m.hide()
		m.remove_from_group("monsters")

# ---------- helpers ----------

# every item in the bag, the Item Box and worn, as id -> count
func census() -> Dictionary:
	var c := {}
	for s in p.inv.slots:
		if s != null:
			c[s.id] = int(c.get(s.id, 0)) + int(s.n)
	for id in p.inv.box:
		c[id] = int(c.get(id, 0)) + int(p.inv.box[id])
	for id in p.eq.worn():
		c[id] = int(c.get(id, 0)) + 1
	return c

func same(a: Dictionary, b: Dictionary) -> bool:
	for id in a:
		if int(a[id]) != int(b.get(id, 0)):
			return false
	for id in b:
		if int(a.get(id, 0)) != int(b[id]):
			return false
	return true

func diff(a: Dictionary, b: Dictionary) -> String:
	var t := ""
	for id in a:
		if int(a[id]) != int(b.get(id, 0)):
			t += " %s:%d/%d" % [id, int(a[id]), int(b.get(id, 0))]
	for id in b:
		if not a.has(id) and int(b[id]) != 0:
			t += " %s:0/%d" % [id, int(b[id])]
	return t

func feed_text() -> String:
	var t := ""
	for it in hud.feed_items:
		for l in (it[0] as Control).find_children("*", "Label", true, false):
			t += (l as Label).text + " | "
	for q in p.sys_queue:
		t += str(q) + " | "
	return t

func reset(cls: String, level := 1, gold := 0) -> void:
	p.stats.level = level
	p.stats.set_class(cls)
	p.eq.clear()
	p.inv.clear()
	p.stats.weapon_kind = ""
	p.equip_class()
	p.stats.full()
	p.money = gold
	p.quick = ""
	p.sys_queue.clear()

func install_stub() -> void:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar log: Array = []\nfunc play(n: String, db := 0.0, pitch := 1.0) -> void:\n\tlog.append(n)\n"
	g.reload()
	stub = Node.new()
	stub.set_script(g)
	root.add_child(stub)
	real_sfx = p.sfx
	p.sfx = stub

func heard(n: String) -> bool:
	return stub.log.has(n)

func visit(id: String) -> void:
	var b: Dictionary = {}
	for x in I.buildings:
		if x.id == id:
			b = x
	var f: Vector3 = b.face_out
	p.global_position = b.door_out + f * 1.0 + Vector3.UP * 0.2
	p.yaw = atan2(f.x, f.z)
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.0)
	await stand_by_keeper()
	await tap(Settings.keys["interact"])
	await wait(0.5)

func keeper():
	for s in I.rooms[I.inside].people:
		if s.has_meta("shop"):
			return s
	return null

func stand_by_keeper() -> void:
	var who = keeper()
	var to: Vector3 = who.global_position - p.global_position
	to.y = 0
	p.global_position = who.global_position - to.normalized() * 0.9 + Vector3.UP * 0.1
	p.yaw = atan2(-to.x, -to.z)
	p.velocity = Vector3.ZERO
	await wait(0.5)

func reopen() -> void:
	await stand_by_keeper()
	await tap(Settings.keys["interact"])
	await wait(0.4)

func leave_room() -> void:
	if hud.shop_open:
		await tap(KEY_ESCAPE)
	if I.inside == "":
		return
	var r: Dictionary = I.rooms[I.inside]
	p.global_position = r.node.to_global(r.entry) + Vector3.UP * 0.1
	p.yaw = 0.0
	await wait(0.6)
	await tap(Settings.keys["interact"])
	await wait(1.0)

func btn(id: String) -> Vector2:
	return (sv.L[id] as Rect2).get_center()

func go_tab(t: int) -> void:
	await click((sv.L["tab%d" % t] as Rect2).get_center())
	await wait(0.15)

# the middle of the Upgrade list's row with this key (scrolled into view first); then a real click on it
func row_by_key(key_: String) -> Vector2:
	sv.select_key(key_)
	sv._show_sel()
	sv._layout()
	await wait(0.15)
	for h in sv.hits:
		if h.kind == "row" and sv.list[int(h.idx)].key == key_:
			return (h.r as Rect2).get_center()
	return Vector2(-1, -1)

func pick_key(key_: String) -> bool:
	var c := await row_by_key(key_)
	if c.x < 0.0:
		return false
	await click(c)
	return sv.sel_key == key_

func entry(key_: String) -> Dictionary:
	for e in sv.list:
		if e.key == key_:
			return e
	return {}

# gold and the materials of the next level of `id`: some in the bag, some in the Item Box (so both are used)
func grant(id: String, extra_gold := 0) -> Dictionary:
	var c := Shops.upgrade_cost(id)
	p.money += int(c.gold) + extra_gold
	for m in c.mats:
		var n: int = int(c.mats[m])
		var in_bag: int = n / 2
		if in_bag > 0:
			p.inv.add(str(m), in_bag)
		p.inv.box_add(str(m), n - in_bag)
	return c


func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(out.path_join(n + ".png"))
	made.append(n + ".png")

func set_size(w: int, h: int) -> void:
	DisplayServer.window_set_size(Vector2i(w, h))
	await wait(1.5)
	sv._layout()
	await wait(0.6)

func setup_gear() -> void:
	reset("swordsman", 12, 400)
	p.eq.slots.main = "steel_sword+2"
	p.eq.slots.off = "round_shield+1"
	p.eq.slots.body = "scale_cuirass_medium+3"
	p.eq.slots.head = "hide_cap_light"
	p.eq.slots.acc1 = "vanguard_signet+5"
	p.refresh_gear()
	p.inv.add("hand_axe+5", 1)
	p.inv.add("stiletto", 1)
	p.inv.add("woodsman_axe+1", 1)
	p.inv.add("heater_shield", 1)
	p.inv.add("yew_longbow", 1)
	p.inv.add("rusty_blade", 6)
	p.inv.add("wolf_fang", 3)
	p.inv.add("potion_hp", 3)
	p.inv.box_add("grimoire+2", 1)
	p.inv.box_add("moon_ring", 1)
	p.inv.box_add("rusty_blade", 4)
	p.inv.box_add("wolf_fang", 2)
	p.money = 250

func pictures(tag: String) -> void:
	if sv.tab != 3:
		await go_tab(3)
	print("INFO  %s: tab=%d tab3=%s win=%s vp=%s" % [tag, sv.tab, str(sv.L["tab3"]), str(sv.win), str(root.get_visible_rect().size)])
	await pick_key("w|main")                                  # worn, with enough: blades 6 + 4, fangs 5, gold 250, level 4 piece +3
	check(sv.btn_state("act") == "ok", "%s: the worn steel sword +2 can be raised (%s)" % [tag, sv.act_label()])
	await snap("%s_up_enough_worn" % tag)
	await pick_key("b|4")                                     # the yew longbow in the bag: no wolf pelts, so the list of what it needs is red
	print("INFO  %s selected=%s sel_key=%s win=%s" % [tag, str(sv.selected().get("id")), sv.sel_key, str(sv.win)])
	check(sv.selected().id == "yew_longbow" and sv.btn_state("act") == "poor", "%s: the longbow lacks its materials (%s)" % [tag, str(sv.upgrade_short("yew_longbow"))])
	await snap("%s_up_short" % tag)
	await pick_key("b|0")
	check(sv.act_label() == "Finished work", "%s: the +5 axe says Finished work" % tag)
	await snap("%s_up_finished" % tag)
	await pick_key("b|3")
	check(sv.act_label() == "Not worth the steel", "%s: the starter shield" % tag)
	await snap("%s_up_starter" % tag)
	await pick_key("x|grimoire+2")
	await snap("%s_up_box_piece" % tag)
	await pick_key("w|body")
	await snap("%s_up_worn_armour" % tag)
	await go_tab(0)
	await snap("%s_buy_tab" % tag)

func _run() -> void:
	await wait(5.0)
	hud = main.hud_node
	p = main.player
	I = main.interior_node
	sv = hud.shopview
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	hud.playing = true
	hud.hint_t = 0.0
	clear_monsters()
	install_stub()
	setup_gear()
	# the bag and the equipment tab
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(sz)
		await wait(1.0)
		print("INFO  before the bag: shop_open=%s inside=%s ui_open=%s ui_lock=%s" % [str(hud.shop_open), I.inside, str(hud.ui_open()), str(p.ui_lock)])
		await tap(Settings.keys["bag"])
		await wait(0.5)
		check(hud.bag_open, "the bag opens at %dx%d" % [sz.x, sz.y])
		hud.bagview.set_tab(0)
		await wait(0.4)
		await snap("bag_%dx%d" % [sz.x, sz.y])
		hud.bagview.set_tab(1)
		await wait(0.4)
		await snap("equip_%dx%d" % [sz.x, sz.y])
		hud.bagview.set_tab(0)
		await tap(Settings.keys["bag"])
		await wait(0.3)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await wait(1.0)
	await visit("smithy")
	check(hud.shop_open and sv.tabs_n() == 4, "the smithy window is open with four tabs")
	await pictures("p1280")
	# the question with its warning
	await go_tab(1)
	await click(btn("sellall"))
	check(sv.confirming() and not (sv.confirm.warn as Array).is_empty(), "sell all with worn pieces that could use the materials: the question warns (%s)" % str(sv.confirm.get("warn")))
	await snap("p1280_sellall_warn")
	await tap(KEY_ESCAPE)
	await go_tab(3)
	await set_size(1920, 1080)
	print("INFO  after resize: shop_open=%s tab=%d list=%d first=%s sel=%s" % [str(hud.shop_open), sv.tab, sv.list.size(), str(sv.list[0].key) if sv.list.size() > 0 else "-", sv.sel_key])
	if sv.tab != 3:
		await go_tab(3)
	check(sv.tab == 3 and hud.shop_open, "p1920: the Upgrade tab is shown")
	await pictures("p1920")
	await go_tab(1)
	await click(btn("sellall"))
	await snap("p1920_sellall_warn")
	await tap(KEY_ESCAPE)
	await go_tab(3)
	await set_size(800, 600)
	if sv.tab != 3:
		await go_tab(3)
	await pick_key("w|main")
	await snap("p800_up_worn")
	var vp := root.get_visible_rect()
	var cut: Array = []
	for h in sv.hits:
		if not vp.encloses(h.r):
			cut.append(str(h.kind))
	check(vp.encloses(sv.win) and cut.is_empty() and vp.encloses(sv.L.act), "at 800x600 the window and every button are on screen")
	await set_size(1280, 720)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	print("---- %s: %d checks, %d failed; %d pictures ----" % ["ALL PASS" if fails == 0 else "FAILURES", checks, fails, made.size()])
	for m in made:
		print("  " + out + "/" + m)
	quit(fails)
