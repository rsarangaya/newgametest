extends Control
# The shop window (talk to the shopkeeper or the blacksmith): Buy, Sell and Buy back tabs on the left (a scrolling list with the icon,
# name and price of each thing, filter chips), the details of the selected one on the right (for gear the same comparison with what you
# wear as the bag's tooltip: bagview.gd gear_rows), the amount, and one big button. Money is always on show. What is on sale, what the
# keeper says and every price are in shops.gd; this only shows it and does the exchange. hud.gd owns it: it opens and closes it, freezes
# the player and frees the mouse (like the bag); Esc, the talk key and the X close it. Drawn here in screen pixels times k, like the bag,
# and only when something changed. Tests read `list`, `hits` and `L` and call the act_* functions.
# At a smith (shops.gd `upgrade`) there is a fourth tab, Upgrade: any piece you wear or carry goes from +1 to +5 for gold and monster
# materials (upgrades.gd has the numbers, shops.gd upgrade_cost the glue). It never fails; gold and materials are taken first (the bag
# before the Item Box), all or nothing, and a worn piece stays worn with your stats updated at once.
# The exchange is exact: a purchase is all or nothing (gold is checked first, what does not fit the bag goes to the Item Box), a sale takes
# the items out before it pays, nothing is lost or copied. The things sold in this visit can be bought back at the price they fetched.

const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Settings := preload("res://scripts/settings.gd")
const Shops := preload("res://scripts/shops.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Quests := preload("res://scripts/quests.gd")

const W := 940.0                          # the window's size at k = 1
const H := 612.0
const ROW_H := 50.0
const ROW_GAP := 4.0
const LIST_W := 486.0
const LIST_H := 402.0                     # the list's height (a shorter one on the Sell tab: the "Sell all materials" button is under it)
const LIST_H_SELL := 360.0
const BRASS := Color(0.84, 0.68, 0.34)
const GOLD := Color(1.0, 0.84, 0.48)
const COIN := Color(1.0, 0.82, 0.28)
const TABS := ["BUY", "SELL", "BUY BACK", "UPGRADE"]
const SELL_CHIPS := [["All", "all", 44.0], ["Usable", "usable", 66.0], ["Materials", "materials", 88.0], ["Gear", "gear", 54.0]]
const FAR_AWAY := 12.0                    # the player further from where he stood than this was moved out of the room: the window closes

var hud                                   # for the player and the fonts
var is_open := false
var age_open := 0.0                       # seconds since it opened (the press of the talk key that opened it must not close it)
var shop_id := ""
var shop: Dictionary = {}                 # a copy of the shop's data (shops.gd)
var say_line := ""                        # what the keeper says now
var k := 1.0
var win := Rect2()
var L := {}                               # the layout: named rects in screen pixels
var hits: Array = []                      # {r, kind, idx, id}: row, tab, chip, btn, sbar, yes, no
var hover: Dictionary = {}
var tab := 0                              # 0 Buy, 1 Sell, 2 Buy back, 3 Upgrade (a smith only)
var filt := [0, 0, 0, 0]                     # the chip chosen on each tab
var scroll := 0.0                         # in pixels at k = 1
var sel_key := ""                         # key of the selected entry
var amount := 1
var list: Array = []                      # entries: {key, id, src ("shop", "bag", "box", "back"; on Upgrade also "worn", with its slot), n (how many to be had), price (each; on Upgrade the gold of the next level)}
var buyback: Array = []                   # what was sold in this visit, newest first: {id, n, price (each)}
var confirm: Dictionary = {}              # a question waiting for yes or no: {kind: "sell" | "all", ...}
var msg := ""
var msg_t := 0.0
var mouse := Vector2.ZERO
var sbar_drag := false
var anchor := Vector3.ZERO                # where the player stood when it opened
var say_n := 0                            # which reply the keeper gives next
var listc: Control                        # the list (clips what scrolls out of it)
var over: Control                         # the question on top

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	listc = Control.new()
	listc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	listc.clip_contents = true
	listc.draw.connect(_draw_list)
	add_child(listc)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)

# ---------- opening ----------

func open_shop(id: String, greeting := "") -> void:
	shop_id = id
	shop = Shops.get_shop(id)
	say_line = greeting if greeting != "" else str((shop.get("lines", [""]) as Array)[0])
	is_open = true
	visible = true
	set_process(true)
	age_open = 0.0
	tab = 0
	filt = [0, 0, 0, 0]
	scroll = 0.0
	sel_key = ""
	amount = 1
	buyback = []
	confirm = {}
	msg = ""
	msg_t = 0.0
	hover = {}
	sbar_drag = false
	anchor = hud.player.global_position
	_layout()
	layout_sig = 0
	win_sig = 0
	over_sig = 0
	age = 0.0

func close_shop() -> void:
	is_open = false
	visible = false
	set_process(false)
	confirm = {}
	buyback = []
	sbar_drag = false

# how many tabs this shop has: Buy, Sell and Buy back, and Upgrade at a smith
func tabs_n() -> int:
	return 4 if bool(shop.get("upgrade", false)) else 3

func confirming() -> bool:
	return not confirm.is_empty()

# Esc with a question on the screen answers "no" instead of closing the window; true when it did
func cancel_confirm() -> bool:
	if confirm.is_empty():
		return false
	confirm = {}
	return true

func _inv():
	return hud.player.inv

func _money() -> int:
	return int(hud.player.money)

func say(t: String) -> void:
	msg = t
	msg_t = 4.5

func _snd(n: String) -> void:
	hud.player._snd(n, -4.0)

# the keeper answers a deal with the next line of that kind
func _reply(kind: String) -> void:
	var rs: Array = (shop.get("replies", {}) as Dictionary).get(kind, [])
	if rs.is_empty():
		return
	say_line = str(rs[say_n % rs.size()])
	say_n += 1

# ---------- the guided shopping (M4.6d) ----------

# the weapons the tutorial's first buy accepts, the default (a dagger) first
const FIRST_WEAPONS := ["dagger", "bow", "sword"]

# what the tutorial sends you here for: "weapon" at the smithy, "potion" at Aldwick Goods, "" when the shop is as usual. The potion also
# when the last step is waiting and you have none to drink.
func guide() -> String:
	var pl = hud.player
	var step := Quests.tutorial_step(pl.quests)
	if shop_id == "ironhand_smithy" and step == "buy_dagger":
		return "weapon"
	if shop_id == "aldwick_goods" and (step == "buy_potion" or (step == "potion" and pl.inv.count_all("potion_hp") == 0 and pl.stats.hp < pl.stats.max_hp() - 0.5)):
		return "potion"
	return ""

# the guided thing's price: what you have when that is less than it costs, so the tutorial can never stick
func _guided_price(id: String) -> int:
	return mini(Shops.buy_price(id, hud.player.cheat), _money())

# true while the guided price is that short one
func short() -> bool:
	return guide() != "" and not list.is_empty() and _money() < Shops.buy_price(str(list[0].id), hud.player.cheat)

func guide_note() -> String:
	var g := guide()
	if g == "":
		return ""
	if short():
		return "Short? Pay what you can, newcomer."
	return "Garrick said a dagger; a bow or sword suits some skills." if g == "weapon" else "Garrick said a potion, too."

# ---------- the list ----------

func _chips() -> Array:
	if guide() != "":
		return []
	if tab == 0:
		return shop.get("chips", [])
	return SELL_CHIPS if tab == 1 else []

func _chip_id() -> String:
	var ch: Array = _chips()
	return str(ch[filt[tab]][1]) if filt[tab] < ch.size() else "all"

func _build_list() -> void:
	var inv = _inv()
	var cls: String = hud.player.stats.cls
	var chip := _chip_id()
	var old_i := -1                                              # where the selection was, so a sold-out row hands it to the next one
	for i in list.size():
		if list[i].key == sel_key:
			old_i = i
	list = []
	var g := guide()
	if tab == 0 and g != "":
		var want: Array = ["potion_hp"]
		if g == "weapon":
			want = Shops.stock(shop_id).filter(func(x): return FIRST_WEAPONS.has(Gear.wkind(str(x))) and Gear.lv(str(x)) <= hud.player.stats.level)
			want.sort_custom(func(x, y): return FIRST_WEAPONS.find(Gear.wkind(str(x))) < FIRST_WEAPONS.find(Gear.wkind(str(y))))
		for id in want:
			list.append({"key": "shop|" + str(id), "id": str(id), "src": "shop", "n": 0, "price": _guided_price(str(id))})
	elif tab == 0:
		for id in Shops.stock(shop_id):
			if Shops.passes(str(id), chip, cls):
				list.append({"key": "shop|" + str(id), "id": str(id), "src": "shop", "n": 0, "price": Shops.buy_price(str(id), hud.player.cheat)})
	elif tab == 1:
		var seen := {}
		for s in inv.slots:
			if s != null and not seen.has(s.id):
				seen[s.id] = true
				_add_sell("bag", str(s.id), inv.count(str(s.id)), chip)
		for id in inv.box_ids():
			_add_sell("box", str(id), inv.box_count(str(id)), chip)
		list.sort_custom(func(a, b) -> bool:
			if a.id != b.id:
				return Inventory.item_less(a.id, b.id)
			return a.src < b.src)
	elif tab == 2:
		for b in buyback:
			list.append({"key": "back|%s|%d" % [b.id, int(b.price)], "id": str(b.id), "src": "back", "n": int(b.n), "price": int(b.price)})
	else:
		_build_upgrades()
	scroll = clampf(scroll, 0.0, max_scroll())
	if selected().is_empty():
		sel_key = str(list[clampi(maxi(old_i, 0), 0, list.size() - 1)].key) if list.size() > 0 else ""
		amount = 1
		_show_sel()
	amount = clampi(amount, 1, max_amount())

# the Upgrade list: what you wear, then the bag, then the Item Box (any gear, starter pieces too: they show dim)
func _build_upgrades() -> void:
	var inv = _inv()
	for sl in Gear.SLOTS:
		var id: String = hud.player.eq.get_id(sl)
		if id != "":
			_add_up("w|" + sl, "worn", id, 1, {"slot": sl})
	for i in inv.slots.size():
		if inv.slots[i] != null and Items.is_gear(str(inv.slots[i].id)):
			_add_up("b|%d" % i, "bag", str(inv.slots[i].id), 1, {"idx": i})
	for id in inv.box_ids():
		if Items.is_gear(str(id)):
			_add_up("x|" + str(id), "box", str(id), inv.box_count(str(id)), {})

func _add_up(key: String, src: String, id: String, n: int, extra: Dictionary) -> void:
	var e := {"key": key, "id": id, "src": src, "n": n, "price": int(Shops.upgrade_cost(id).get("gold", 0))}
	e.merge(extra)
	list.append(e)

func _add_sell(src: String, id: String, n: int, chip: String) -> void:
	if n > 0 and Shops.can_sell(id) and Shops.passes(id, chip, hud.player.stats.cls):
		list.append({"key": "%s|%s" % [src, id], "id": id, "src": src, "n": n, "price": Shops.sell_price(id, hud.player.cheat)})

func selected() -> Dictionary:
	for e in list:
		if e.key == sel_key:
			return e
	return {}

func select_key(key: String) -> void:
	if sel_key != key:
		sel_key = key
		amount = 1

func select_id(id: String, src := "") -> bool:
	for e in list:
		if e.id == id and (src == "" or e.src == src):
			select_key(str(e.key))
			_show_sel()
			return true
	return false

func set_tab(t: int) -> void:
	if guide() != "" and posmod(t, tabs_n()) != 0:        # only buying while the tutorial is showing you round
		say(guide_note())
		_snd("refused")
		return
	tab = posmod(t, tabs_n())
	scroll = 0.0
	sel_key = ""
	amount = 1
	confirm = {}
	_layout()

func set_filter(i: int) -> void:
	filt[tab] = i
	scroll = 0.0
	sel_key = ""
	_layout()

func row_rect(j: int) -> Rect2:
	return Rect2(L.list.position + Vector2(0.0, (j * (ROW_H + ROW_GAP) - scroll) * k), Vector2(LIST_W, ROW_H) * k)

func list_h() -> float:
	return LIST_H_SELL if tab == 1 else LIST_H

func max_scroll() -> float:
	return maxf(0.0, list.size() * (ROW_H + ROW_GAP) - ROW_GAP - list_h())

# scrolls so the selected row is in view
func _show_sel() -> void:
	for j in list.size():
		if list[j].key == sel_key:
			var top: float = j * (ROW_H + ROW_GAP)
			if top < scroll:
				scroll = top
			elif top + ROW_H > scroll + list_h():
				scroll = top + ROW_H - list_h()
	scroll = clampf(scroll, 0.0, max_scroll())

func _step_sel(d: int) -> void:
	if list.is_empty():
		return
	var j := 0
	for i in list.size():
		if list[i].key == sel_key:
			j = i
	j = clampi(j + d, 0, list.size() - 1)
	select_key(str(list[j].key))
	_show_sel()

# ---------- amounts ----------

# the most of the selected entry one go may take: what you can pay for (at most MAX_BUY) when buying, what you hold when selling
func max_amount() -> int:
	var e := selected()
	if e.is_empty() or tab == 3:
		return 1
	if e.src == "shop":
		if Items.stack(e.id) <= 1 or short():
			return 1
		return clampi(_money() / maxi(int(e.price), 1), 1, Shops.MAX_BUY)
	if e.src == "back":
		return clampi(mini(int(e.n), _money() / maxi(int(e.price), 1)), 1, maxi(int(e.n), 1))
	return maxi(int(e.n), 1)

func set_amount(n: int) -> void:
	amount = clampi(n, 1, max_amount())

# ---------- the exchange ----------

# pays `unit` for each of n and puts them in the bag, what does not fit in the Item Box. {"ok", "msg"}; nothing changes when refused.
func buy(id: String, n: int, unit: int) -> Dictionary:
	var pl = hud.player
	var cost: int = unit * n
	var g := guide()
	if n < 1 or unit < (0 if g != "" else 1):
		return {"ok": false, "msg": "Nothing to buy."}
	if pl.money < cost:
		_reply("poor")
		_snd("refused")
		return {"ok": false, "msg": "You need %d more gold." % (cost - int(pl.money))}
	pl.money -= cost
	var left: int = _inv().add(id, n)
	var text := "Bought %s for %d G." % [_what(id, n), cost]
	if left > 0:
		_inv().box_add(id, left)
		pl.system("The bag is full: %d %s went to the Item Box" % [left, Items.item_name(id)])
		text += " The bag is full: %d went to the Item Box." % left
	_snd("buy")
	_reply("buy")
	if g == "weapon" and FIRST_WEAPONS.has(Gear.wkind(id)):
		say_line = "Put it on: open your bag [%s]." % Settings.key_name("bag").to_upper()
	elif g == "potion" and id == "potion_hp" and pl.quick == "":
		pl.quick = id
		pl.system("Healing potion is on the quick-use key (%s)" % Settings.key_name("quick").to_upper())
	Quests.advance(pl)
	return {"ok": true, "msg": text, "cost": cost, "boxed": left}

func _what(id: String, n: int) -> String:
	return ("%d %s" % [n, Items.item_name(id)]) if n > 1 else Items.item_name(id)

# sells up to n of an item from the bag or the Item Box for what the keeper pays; it can be bought back until the window closes
func sell(src: String, id: String, n: int) -> Dictionary:
	var pl = hud.player
	var inv = _inv()
	if not Shops.can_sell(id):
		_snd("refused")
		return {"ok": false, "msg": "The %s cannot be sold." % Items.item_name(id).to_lower()}
	var have: int = inv.count(id) if src == "bag" else inv.box_count(id)
	n = mini(n, have)
	if n < 1:
		_snd("refused")
		return {"ok": false, "msg": "You have none to sell."}
	var unit := Shops.sell_price(id, pl.cheat)
	var got: int = inv.remove(id, n) if src == "bag" else inv.box_remove(id, n)
	if got < 1:
		return {"ok": false, "msg": "You have none to sell."}
	pl.money += unit * got
	if pl.quick == id and inv.count_all(id) <= 0:
		pl.quick = ""
	_remember(id, got, unit)
	_snd("sell")
	_reply("sell")
	return {"ok": true, "msg": "Sold %s for %d G." % [_what(id, got), unit * got], "gold": unit * got, "n": got}

func _remember(id: String, n: int, unit: int) -> void:
	for i in buyback.size():
		if buyback[i].id == id and int(buyback[i].price) == unit:
			var b: Dictionary = buyback[i]
			buyback.remove_at(i)
			b.n = int(b.n) + n
			buyback.push_front(b)
			return
	buyback.push_front({"id": id, "n": n, "price": unit})
	while buyback.size() > Shops.BUYBACK_MAX:
		buyback.pop_back()

func take_back(id: String, n: int, unit: int) -> Dictionary:
	for i in buyback.size():
		var b: Dictionary = buyback[i]
		if b.id == id and int(b.price) == unit:
			n = mini(n, int(b.n))
			var r := buy(id, n, unit)
			if r.ok:
				b.n = int(b.n) - n
				if int(b.n) <= 0:
					buyback.remove_at(i)
				_reply("back")
			return r
	return {"ok": false, "msg": "That is not for sale any more."}

# ---------- the smith's upgrade ----------

# is the piece an entry names still where it says?
func _holds(e: Dictionary) -> bool:
	var inv = _inv()
	match str(e.src):
		"worn":
			return hud.player.eq.get_id(str(e.slot)) == str(e.id)
		"bag":
			var sl = inv.slots[int(e.idx)] if int(e.idx) < inv.slots.size() else null
			return sl != null and str(sl.id) == str(e.id)
		"box":
			return inv.box_count(str(e.id)) >= 1
	return false

# what is missing for the next level of a piece: [] when nothing; else lines like "20 more gold", "3 more Rusty blade"
func upgrade_short(id: String) -> Array:
	var c := Shops.upgrade_cost(id)
	var out: Array = []
	if c.is_empty():
		return out
	if _money() < int(c.gold):
		out.append("%s more gold" % _fmt(int(c.gold) - _money()))
	for m in c.mats:
		var lack: int = int(c.mats[m]) - _inv().count_all(str(m))
		if lack > 0:
			out.append("%d more %s" % [lack, Items.item_name(str(m)).to_lower()])
	return out

# one level up for the piece an entry names: the gold and materials go first (the bag before the Item Box; nothing is taken unless all
# of it is there), then the piece changes id where it lies. A worn piece stays worn and your stats follow at once.
func upgrade(e: Dictionary) -> Dictionary:
	var pl = hud.player
	var inv = _inv()
	var id := str(e.get("id", ""))
	var block := Shops.upgrade_block(id) if Items.is_gear(id) else "start"
	if block == "start":
		_snd("refused")
		return {"ok": false, "msg": "Not worth the steel: a starter piece cannot be raised."}
	if block == "max":
		_snd("refused")
		return {"ok": false, "msg": "That is finished work: +%d is as far as steel goes." % Upgrades.MAX}
	if not _holds(e):
		_snd("refused")
		return {"ok": false, "msg": "You do not have that piece any more."}
	var c := Shops.upgrade_cost(id)
	var short := upgrade_short(id)
	if not short.is_empty():
		_reply("upgrade_poor")
		_snd("refused")
		return {"ok": false, "msg": "You need %s." % ", ".join(short)}
	pl.money -= int(c.gold)
	for m in c.mats:
		inv.consume(str(m), int(c.mats[m]))
	var nid := Gear.with_plus(id, int(c.to))
	match str(e.src):
		"worn":
			pl.eq.slots[str(e.slot)] = nid
			pl.refresh_gear()
		"bag":
			inv.slots[int(e.idx)] = {"id": nid, "n": 1}
		"box":
			inv.box_remove(id, 1)
			inv.box_add(nid, 1)
			sel_key = "x|" + nid
	_snd("buy")
	_flourish()
	_reply("upgrade")
	pl.system("Upgraded: %s" % Items.item_name(nid))
	return {"ok": true, "msg": "Raised to %s for %s G." % [Items.item_name(nid), _fmt(int(c.gold))], "id": nid, "gold": int(c.gold)}

# the forge sparks and the anvil rings (interior.gd does the room's part)
func _flourish() -> void:
	var m = hud.get_parent()
	var inter = m.get("interior_node") if m != null else null
	if inter != null and inter.has_method("forge_strike"):
		inter.forge_strike()
	else:
		_snd("clang")

func act_upgrade() -> Dictionary:
	var e := selected()
	if e.is_empty():
		return {"ok": false, "msg": ""}
	var r := upgrade(e)
	say(str(r.msg))
	_layout()
	_show_sel()
	return r

# what the big button does: buy, sell or buy back the picked amount (`one`: just one, as double-click and Enter do)
func act_main(one := false) -> Dictionary:
	var e := selected()
	if e.is_empty():
		return {"ok": false, "msg": ""}
	if tab == 3:
		return act_upgrade()
	var n := 1 if one else amount
	var r := {}
	if e.src == "shop":
		r = buy(str(e.id), n, int(e.price))
	elif e.src == "back":
		r = take_back(str(e.id), n, int(e.price))
	else:
		n = mini(n, int(e.n))
		if Shops.asks(str(e.id)):                                     # a good piece asks first
			confirm = {"kind": "sell", "src": e.src, "id": e.id, "n": n}
			_layout()
			return {"ok": false, "msg": "", "asked": true}
		r = sell(str(e.src), str(e.id), n)
	say(str(r.msg))
	_layout()
	return r

func act_buy_one() -> Dictionary:
	return act_main(true)

# every material in the bag and the Item Box: [[src, id, n], ...]
func materials() -> Array:
	var inv = _inv()
	var out: Array = []
	var seen := {}
	for s in inv.slots:
		if s != null and Items.kind(s.id) == "material" and not seen.has(s.id):
			seen[s.id] = true
			out.append(["bag", str(s.id), inv.count(str(s.id))])
	for id in inv.box_ids():
		if Items.kind(id) == "material":
			out.append(["box", str(id), inv.box_count(str(id))])
	return out

func materials_gold() -> int:
	var t := 0
	for m in materials():
		t += int(m[2]) * Shops.sell_price(str(m[1]), hud.player.cheat)
	return t

# the pieces you wear that could still use some of the materials a "sell all" would sell: their names (none: nothing to warn about)
func worn_need_names() -> Array:
	var have := {}
	for m in materials():
		have[str(m[1])] = true
	var names: Array = []
	for sl in Gear.SLOTS:
		var id: String = hud.player.eq.get_id(sl)
		if id == "":
			continue
		for m in Shops.upgrade_uses(id):
			if have.has(m):
				names.append(Items.item_name(id))
				break
	return names

func act_sell_all() -> void:
	if materials().is_empty():
		_snd("refused")
		say("You have no materials to sell.")
		return
	var items := 0
	for m in materials():
		items += int(m[2])
	confirm = {"kind": "all", "kinds": materials().size(), "items": items, "gold": materials_gold(), "warn": worn_need_names()}
	_layout()

func confirm_yes() -> void:
	if confirm.is_empty():
		return
	var c := confirm
	confirm = {}
	if c.kind == "sell":
		var r := sell(str(c.src), str(c.id), int(c.n))
		say(str(r.msg))
	else:
		var gold := 0
		var items := 0
		for m in materials():
			var r := sell(str(m[0]), str(m[1]), int(m[2]))
			if r.ok:
				gold += int(r.gold)
				items += int(r.n)
		say("Sold %d materials for %d G." % [items, gold])
	_layout()

func confirm_no() -> void:
	confirm = {}
	_layout()

# the panel on screen (empty when closed)
func window_rect() -> Rect2:
	return win if is_open else Rect2()

# ---------- layout (rects and hit areas) ----------

func _layout() -> void:
	if not is_open:
		return
	var vs := get_viewport_rect().size
	position = Vector2.ZERO
	size = vs
	var fit: Dictionary = hud.fit_window(W, H)          # clear of the player frame and the minimap
	k = fit.k
	hud.bagview.k = k                                      # its slot drawing is used here; the bag sets its own scale again when it opens
	var o: Vector2 = fit.o
	win = Rect2(o, Vector2(W, H) * k)
	L.close = Rect2(o + Vector2(W - 44.0, 8.0) * k, Vector2(30.0, 30.0) * k)
	L.say = Rect2(o + Vector2(16.0, 54.0) * k, Vector2(W - 32.0, 34.0) * k)
	L.left = Rect2(o + Vector2(16.0, 96.0) * k, Vector2(520.0, 490.0) * k)
	L.right = Rect2(o + Vector2(548.0, 96.0) * k, Vector2(376.0, 490.0) * k)
	var tn := tabs_n()
	var tw := 158.0 if tn == 3 else 119.0
	for i in tn:
		L["tab%d" % i] = Rect2(L.left.position + Vector2(10.0 + i * (tw + 8.0), 8.0) * k, Vector2(tw, 30.0) * k)
	L.list = Rect2(L.left.position + Vector2(10.0, 80.0) * k, Vector2(LIST_W, list_h()) * k)
	L.sbar = Rect2(L.left.position + Vector2(502.0, 80.0) * k, Vector2(10.0, list_h()) * k)
	L.sellall = Rect2(L.left.position + Vector2(10.0, 446.0) * k, Vector2(500.0, 34.0) * k)
	var rp: Vector2 = L.right.position
	L.icon = Rect2(rp + Vector2(16.0, 14.0) * k, Vector2(70.0, 70.0) * k)
	L.amt_minus = Rect2(rp + Vector2(92.0, 396.0) * k, Vector2(30.0, 28.0) * k)
	L.amt_val = Rect2(rp + Vector2(126.0, 396.0) * k, Vector2(54.0, 28.0) * k)
	L.amt_plus = Rect2(rp + Vector2(184.0, 396.0) * k, Vector2(30.0, 28.0) * k)
	L.amt_max = Rect2(rp + Vector2(218.0, 396.0) * k, Vector2(62.0, 28.0) * k)
	L.act = Rect2(rp + Vector2(16.0, 434.0) * k, Vector2(344.0, 42.0) * k)
	listc.position = L.list.position
	listc.size = L.list.size
	_build_list()
	hits = []
	for j in list.size():
		var c := row_rect(j).intersection(L.list)
		if c.size.x > 4.0 and c.size.y > 4.0:
			hits.append({"r": c, "kind": "row", "idx": j, "id": list[j].key})
	hits.append({"r": L.sbar.grow_individual(8.0 * k, 0, 4.0 * k, 0), "kind": "sbar", "idx": 0, "id": ""})
	for i in tn:
		hits.append({"r": L["tab%d" % i], "kind": "tab", "idx": i, "id": ""})
	var cx: float = L.left.position.x + 10.0 * k
	var ch: Array = _chips()
	for i in ch.size():
		var r := Rect2(cx, L.left.position.y + 46.0 * k, float(ch[i][2]) * k, 26.0 * k)
		L["chip%d" % i] = r
		hits.append({"r": r, "kind": "chip", "idx": i, "id": ""})
		cx += (float(ch[i][2]) + 6.0) * k
	for b in (["act", "close"] if tab == 3 else ["act", "amt_minus", "amt_plus", "amt_max", "close"]) + (["sellall"] if tab == 1 else []):
		hits.append({"r": L[b], "kind": "btn", "idx": 0, "id": b})
	if not confirm.is_empty():                       # a question on the screen: only its two buttons answer
		hits = []
		var extra := 24.0 if not (confirm.get("warn", []) as Array).is_empty() else 0.0       # one more line when a worn piece could use the materials
		var cr := Rect2(win.get_center() - Vector2(210.0, 80.0 + extra * 0.5) * k, Vector2(420.0, 160.0 + extra) * k)
		L.confirm = cr
		L.c_yes = Rect2(cr.position + Vector2(50.0, 108.0 + extra) * k, Vector2(130.0, 36.0) * k)
		L.c_no = Rect2(cr.position + Vector2(240.0, 108.0 + extra) * k, Vector2(130.0, 36.0) * k)
		hits.append({"r": L.c_yes, "kind": "yes", "idx": 0, "id": ""})
		hits.append({"r": L.c_no, "kind": "no", "idx": 0, "id": ""})

func hit_at(p: Vector2) -> Dictionary:
	for i in range(hits.size() - 1, -1, -1):
		if (hits[i].r as Rect2).has_point(p):
			return hits[i]
	return {}

# the middle of an entry's row on screen (a test clicks there); (-1, -1) when it is not in the list or scrolled out
func row_center(id: String, src := "") -> Vector2:
	for h in hits:
		if h.kind == "row" and list[int(h.idx)].id == id and (src == "" or list[int(h.idx)].src == src):
			return (h.r as Rect2).get_center()
	return Vector2(-1, -1)

# "ok" (a live button), "poor" (the price is more than you have: dim, says how much is missing) or "off"
func btn_state(id: String) -> String:
	var e := selected()
	match id:
		"act":
			if e.is_empty():
				return "off"
			if tab == 3:
				if Shops.upgrade_block(str(e.id)) != "":
					return "off"
				return "ok" if upgrade_short(str(e.id)).is_empty() else "poor"
			if e.src == "shop" or e.src == "back":
				return "poor" if _money() < int(e.price) * amount else "ok"
			return "ok"
		"amt_minus":
			return "ok" if amount > 1 else "off"
		"amt_plus", "amt_max":
			return "ok" if amount < max_amount() else "off"
		"sellall":
			return "ok" if not materials().is_empty() else "off"
	return "ok"

# the rows of the selected piece's comparison with what you wear: the bag's own tooltip rows (bagview.gd), without its price line
func detail_rows() -> Array:
	var e := selected()
	if e.is_empty() or not Items.is_gear(str(e.id)):
		return []
	return hud.bagview.gear_rows(str(e.id), false, false, 340.0)

# what the big button says: the deal, or how much gold is missing
func act_label() -> String:
	var e := selected()
	if e.is_empty():
		return ""
	if tab == 3:
		match Shops.upgrade_block(str(e.id)):
			"start":
				return "Not worth the steel"
			"max":
				return "Finished work"
		return "Upgrade to +%d" % (Gear.plus(str(e.id)) + 1)
	var total: int = int(e.price) * amount
	if e.src == "shop" or e.src == "back":
		if _money() < total:
			return "Need %s more G" % _fmt(total - _money())
		return "%s for %s G" % ["Buy" if e.src == "shop" else "Buy back", _fmt(total)]
	return "Sell%s for %s G" % [(" %d" % amount) if amount > 1 else "", _fmt(total)]

func _press_btn(id: String) -> void:
	if id == "close":
		hud.close_shop()
		return
	var st := btn_state(id)
	match id:
		"act":
			if st == "off":
				return
			act_main()                                  # too poor: buy() refuses with a sound and a line
		"amt_minus":
			set_amount(amount - 1)
		"amt_plus":
			set_amount(amount + 1)
		"amt_max":
			set_amount(max_amount())
		"sellall":
			act_sell_all()

# ---------- input ----------

# The window is laid out and drawn again only when something it shows changed: a signature of the layout inputs and of the contents
# (the highlight under the mouse is part of it). A safety net draws it anyway every REDRAW_MAX seconds.
const REDRAW_MAX := 0.25
var layout_sig := 0
var win_sig := 0
var over_sig := 0
var age := 0.0

func _process(dt: float) -> void:
	if not is_open:
		return
	msg_t = maxf(msg_t - dt, 0.0)
	age += dt
	age_open += dt
	var pl = hud.player
	if pl.global_position.distance_to(anchor) > FAR_AWAY:         # moved out of the room (a respawn, a test): the shop is left behind
		hud.close_shop()
		return
	var inv = _inv()
	var late: bool = age >= REDRAW_MAX
	var inv_sig: int = inv.box_rev
	for sl in inv.slots:
		inv_sig = hash([inv_sig, 0 if sl == null else sl.id, 0 if sl == null else sl.n])
	var ls := hash([get_viewport_rect().size, tab, filt[tab], scroll, inv_sig, buyback.size(), buyback.hash(), confirm.is_empty(), pl.quest_rev, pl.stats.level, pl.stats.cls, shop_id, hash(pl.eq.to_dict()) if tab == 3 else 0])
	if ls != layout_sig:
		layout_sig = ls
		_layout()
	var ws := hash([ls, str(hover.get("kind", "")), int(hover.get("idx", 0)), sel_key, amount, int(pl.money), msg, int(minf(msg_t, 0.6) * 30.0) if msg_t > 0.0 else -1,
			say_line, shop.get("title", ""), shop.get("keeper", ""), sbar_drag, hash(pl.eq.to_dict()), str(pl.quick)])
	if ws != win_sig:
		win_sig = ws
		queue_redraw()
		listc.queue_redraw()
	var os := hash([ws, confirm.hash()])
	if os != over_sig:
		over_sig = os
		over.queue_redraw()
	if late:
		age = 0.0
		_layout()
		queue_redraw()
		listc.queue_redraw()
		over.queue_redraw()

func invalidate() -> void:                      # a test changed the shop's copy of its data
	layout_sig = 0
	win_sig = 0
	over_sig = 0

func _input(e: InputEvent) -> void:
	if not is_open or not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_KP_ENTER:          # not Space: that is the jump key
		get_viewport().set_input_as_handled()
		if not confirm.is_empty():
			confirm_yes()
		else:
			act_main(true)
	elif e.is_action_pressed("ui_up") or e.is_action_pressed("ui_down"):
		get_viewport().set_input_as_handled()
		if confirm.is_empty():
			_step_sel(-1 if e.is_action_pressed("ui_up") else 1)
	elif e.is_action_pressed("ui_left") or e.is_action_pressed("ui_right"):
		get_viewport().set_input_as_handled()
		if confirm.is_empty():
			set_tab(tab + (-1 if e.is_action_pressed("ui_left") else 1))

func _gui_input(e: InputEvent) -> void:
	if not is_open:
		return
	if e is InputEventMouseMotion:
		mouse = (e as InputEventMouseMotion).position
		hover = hit_at(mouse)
		if sbar_drag:
			_scroll_to(mouse.y)
		accept_event()
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		mouse = b.position
		hover = hit_at(mouse)
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed and confirm.is_empty() and (L.left as Rect2).has_point(mouse):
				scroll = clampf(scroll + (ROW_H + ROW_GAP) * (-1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0), 0.0, max_scroll())
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_left_down(b)
			else:
				sbar_drag = false
		accept_event()

func _left_down(b: InputEventMouseButton) -> void:
	var h := hit_at(b.position)
	match h.get("kind", ""):
		"yes":
			confirm_yes()
		"no":
			confirm_no()
		"btn":
			_press_btn(str(h.id))
		"chip":
			set_filter(int(h.idx))
		"tab":
			set_tab(int(h.idx))
		"sbar":
			sbar_drag = true
			_scroll_to(b.position.y)
		"row":
			select_key(str(h.id))
			if b.double_click and tab != 3:                       # a quick way: one at a time (not for an upgrade: that spends a lot at once)
				act_main(true)

func _scroll_to(y: float) -> void:
	var f := clampf((y - L.sbar.position.y) / L.sbar.size.y, 0.0, 1.0)
	scroll = f * max_scroll()

# ---------- drawing ----------

func _t(c: CanvasItem, pos: Vector2, s: String, fs: float, col: Color, f: Font = null, al := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var fnt: Font = f if f else hud.font
	var sz := int(round(fs * k))
	c.draw_string_outline(fnt, pos, s, al, w, sz, 3, Color(0, 0, 0, 0.7 * col.a))
	c.draw_string(fnt, pos, s, al, w, sz, col)

var _sb := StyleBoxFlat.new()             # one style box, set again for each panel (drawing reads it at once), so a frame makes none

func _box(c: CanvasItem, r: Rect2, fill: Color, border: Color, bw := 1.5, round_it := 4.0) -> void:
	var sb := _sb
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(int(maxf(bw * k, 1.0)))
	sb.set_corner_radius_all(int(round_it * k))
	c.draw_style_box(sb, r)

func _width(s: String, fs: float, f: Font) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(fs * k))).x

# the text cut short with "..." so it fits `w` pixels
func _fit(s: String, fs: float, w: float, f: Font) -> String:
	if _width(s, fs, f) <= w:
		return s
	while s.length() > 1 and _width(s + "...", fs, f) > w:
		s = s.substr(0, s.length() - 1)
	return s.strip_edges() + "..."

func _coin(c: CanvasItem, at: Vector2, r: float) -> void:
	c.draw_circle(at, r * 1.25, Color(0.55, 0.38, 0.05))
	c.draw_circle(at, r, COIN)

func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _frame_sel(c: CanvasItem, r: Rect2) -> void:
	_box(c, r.grow(1.5 * k), Color(1, 0.84, 0.4, 0.1), GOLD, 2.6, 4.0)

# a labelled button in the bag's style; "poor" is dim but answers (with a refusal); "off" does not
func _button(c: CanvasItem, r: Rect2, label: String, id: String, st: String, tone := Color(0.12, 0.17, 0.34), fs := 14.0) -> void:
	var on := st == "ok"
	var hov: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == id and st != "off"
	var fill := tone.lightened(0.18 if hov else 0.0) if on else Color(0.1, 0.11, 0.16)
	_box(c, r, fill, (GOLD if hov else Color(0.72, 0.58, 0.3)) if on else (Color(0.5, 0.3, 0.3) if st == "poor" else Color(0.3, 0.32, 0.4)), 1.6)
	var col := Color(1.0, 0.93, 0.74) if on else (Color(0.85, 0.6, 0.55) if st == "poor" else Color(0.5, 0.52, 0.6))
	_t(c, r.position + Vector2(0, r.size.y * 0.5 + (fs * 0.36) * k), label, fs, col, hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

var draws := 0                            # how many times the window and its list were drawn (a test counts them)

func _draw() -> void:
	draws += 1
	var vs := size
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.0, 0.0, 0.02, 0.55))
	var pl = hud.player
	# the window: a deep blue board in a brass frame with corner studs
	_box(self, Rect2(win.position + Vector2(0, 6.0 * k), win.size), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), 0, 6.0)
	_box(self, win, Color(0.04, 0.06, 0.13, 0.98), BRASS, 3.0, 6.0)
	_box(self, win.grow(-6.0 * k), Color(0, 0, 0, 0), Color(0.36, 0.28, 0.14, 0.9), 1.0, 4.0)
	for p in [win.position + Vector2(12, 12) * k, win.position + Vector2(win.size.x - 12.0 * k, 12.0 * k), win.position + Vector2(12.0 * k, win.size.y - 12.0 * k), win.end - Vector2(12, 12) * k]:
		draw_circle(p, 3.2 * k, BRASS)
	# the title band: the shop's name, your money, the X
	draw_rect(Rect2(win.position + Vector2(6, 6) * k, Vector2(win.size.x - 12.0 * k, 40.0 * k)), Color(0.08, 0.11, 0.24))
	draw_line(win.position + Vector2(6.0, 46.0) * k, win.position + Vector2(win.size.x / k - 6.0, 46.0) * k, Color(0.72, 0.58, 0.3, 0.9), 1.6 * k)
	var money := "%s G" % _fmt(int(pl.money))
	var mw: float = _width(money, 18.0, hud.font_money)
	var mx: float = L.close.position.x - 22.0 * k - mw
	_t(self, win.position + Vector2(26.0, 35.0) * k, _fit(str(shop.get("title", "Shop")).to_upper(), 22.0, mx - win.position.x - 80.0 * k, hud.font_head), 22.0, Color(1.0, 0.92, 0.7), hud.font_head)
	_coin(self, Vector2(mx - 14.0 * k, win.position.y + 26.0 * k), 6.2 * k)
	_t(self, Vector2(mx, win.position.y + 33.0 * k), money, 18.0, Color(1.0, 0.86, 0.4), hud.font_money)
	var chv: bool = hover.get("kind", "") == "btn" and hover.get("id", "") == "close"
	_box(self, L.close, Color(0.35, 0.1, 0.12) if chv else Color(0.16, 0.12, 0.2), GOLD if chv else Color(0.72, 0.58, 0.3), 1.6)
	var cc: Vector2 = L.close.get_center()
	draw_line(cc + Vector2(-6, -6) * k, cc + Vector2(6, 6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	draw_line(cc + Vector2(-6, 6) * k, cc + Vector2(6, -6) * k, Color(1, 0.92, 0.75), 2.0 * k, true)
	# the keeper's line
	_box(self, L.say, Color(0.06, 0.08, 0.17, 0.95), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var who := str(shop.get("keeper", "")).to_upper()
	var wx: float = L.say.position.x + 14.0 * k
	var by: float = L.say.position.y + L.say.size.y * 0.5 + 5.0 * k
	var who_fit := _fit(who, 13.0, 190.0 * k, hud.font_head)
	_t(self, Vector2(wx, by), who_fit, 13.0, GOLD, hud.font_head)
	var tx: float = wx + _width(who_fit, 13.0, hud.font_head) + 14.0 * k
	_t(self, Vector2(tx, by), _fit("\"%s\"" % say_line, 15.0, L.say.end.x - 14.0 * k - tx, hud.font), 15.0, Color(0.95, 0.93, 0.85), hud.font)
	# the left panel: tabs, filter chips, the list's frame
	_box(self, L.left, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	for i in tabs_n():
		var tr: Rect2 = L["tab%d" % i]
		var on := tab == i
		var thov: bool = hover.get("kind", "") == "tab" and int(hover.idx) == i
		var shut: bool = i != 0 and guide() != ""
		thov = thov and not shut
		_box(self, tr, Color(0.2, 0.26, 0.5) if on else (Color(0.12, 0.16, 0.3) if thov else Color(0.07, 0.09, 0.18)), GOLD if on else Color(0.55, 0.45, 0.24, 0.8), 1.6, 4.0)
		var label: String = TABS[i] if i != 2 or buyback.is_empty() else "BUY BACK (%d)" % buyback.size()
		_t(self, tr.position + Vector2(0, tr.size.y * 0.5 + 6.0 * k), label, 16.0 if tabs_n() == 3 else 14.0, Color(1.0, 0.92, 0.7) if on else (Color(0.38, 0.4, 0.5) if shut else Color(0.62, 0.68, 0.82)), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x)
	var chips: Array = _chips()
	if guide() != "":
		_t(self, L.left.position + Vector2(14.0, 64.0) * k, guide_note(), 15.0, GOLD, hud.font)
	elif tab == 2:
		_t(self, L.left.position + Vector2(14.0, 64.0) * k, "Sold in this visit: buy it back at the price it fetched.", 13.0, Color(0.7, 0.78, 0.92), hud.font)
	elif tab == 3:
		_t(self, L.left.position + Vector2(14.0, 64.0) * k, "Raise any piece from +1 to +5 with gold and monster materials. It never fails.", 13.0, Color(0.7, 0.78, 0.92), hud.font)
	for i in chips.size():
		var r: Rect2 = L["chip%d" % i]
		var on: bool = filt[tab] == i
		var hv: bool = hover.get("kind", "") == "chip" and int(hover.idx) == i
		_box(self, r, Color(0.2, 0.26, 0.5) if on else (Color(0.12, 0.16, 0.3) if hv else Color(0.07, 0.09, 0.18)), GOLD if on else Color(0.55, 0.45, 0.24, 0.8), 1.4, 4.0)
		_t(self, r.position + Vector2(0, r.size.y * 0.5 + 5.0 * k), str(chips[i][0]), 13.0, Color(1.0, 0.93, 0.74) if on else Color(0.78, 0.82, 0.92), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	# the scroll bar
	draw_rect(L.sbar, Color(0.02, 0.03, 0.07, 0.9))
	var ms := max_scroll()
	if ms > 0.0:
		var total: float = list.size() * (ROW_H + ROW_GAP) - ROW_GAP
		var th: float = maxf(L.sbar.size.y * list_h() / total, 24.0 * k)
		var ty: float = L.sbar.position.y + (L.sbar.size.y - th) * scroll / ms
		_box(self, Rect2(L.sbar.position.x, ty, L.sbar.size.x, th), Color(0.72, 0.58, 0.3), Color(0.35, 0.28, 0.14), 1.0, 3.0)
	if tab == 1:
		var mats_gold := materials_gold()
		var st := btn_state("sellall")
		_button(self, L.sellall, ("Sell all materials  (%s G)" % _fmt(mats_gold)) if st == "ok" else "No materials to sell", "sellall", st, Color(0.12, 0.17, 0.34), 14.0)
	if tab == 3:
		_draw_upgrade_detail()
	else:
		_draw_detail()
	var hint := ""
	if msg_t > 0.0 and msg != "":
		_t(self, Vector2(win.position.x, win.end.y - 9.0 * k), _fit(msg, 14.0, win.size.x - 40.0 * k, hud.font), 14.0, Color(1.0, 0.95, 0.75, clampf(msg_t / 0.6, 0.0, 1.0)), hud.font, HORIZONTAL_ALIGNMENT_CENTER, win.size.x)
		return
	hint = hint_text()
	_t(self, Vector2(win.position.x, win.end.y - 9.0 * k), hint, 12.0, Color(0.78, 0.7, 0.5), hud.font, HORIZONTAL_ALIGNMENT_CENTER, win.size.x)

# the line of keys at the bottom (the talk key is the player's own binding)
func hint_text() -> String:
	if tab == 3:
		return "Enter: upgrade     Arrows: choose and change tab     Esc or %s: leave     Materials come from the bag first, then the Item Box" % Settings.key_name("interact").to_upper()
	var t := "Enter or double-click: %s one     Arrows: choose and change tab     Esc or %s: leave" % ["sell" if tab == 1 else "buy", Settings.key_name("interact").to_upper()]
	if tab == 1:
		t += "     Worn gear and key items cannot be sold"
	return t

# one line under a row's name: what it is, where it is (Sell), and the level it needs, each only if there is room
func _sub(c: CanvasItem, x: float, y: float, w: float, e: Dictionary) -> void:
	var id: String = e.id
	var gear := Items.is_gear(id)
	var txt := Gear.type_text(id).replace("  ·  ", ", ") if gear else str(Items.KIND_NAMES[Items.kind(id)])
	if not gear and Items.usable(id):
		var u: Dictionary = Items.info(id).use
		var parts: Array = []
		if u.has("hp_pct"):
			parts.append("%d%% HP" % int(round(float(u.hp_pct) * 100.0)))
		if u.has("mp_pct"):
			parts.append("%d%% MP" % int(round(float(u.mp_pct) * 100.0)))
		if u.has("sp"):
			parts.append("%d stamina" % int(u.sp))
		txt = "Restores " + ", ".join(parts)
	var x0 := x
	var part := _fit(txt, 12.5, w * 0.62, hud.font)
	_t(c, Vector2(x, y), part, 12.5, Color(0.66, 0.74, 0.92), hud.font)
	x += _width(part, 12.5, hud.font) + 10.0 * k
	if e.src == "bag" or e.src == "box" or e.src == "worn":
		var tag := "BAG" if e.src == "bag" else ("ITEM BOX" if e.src == "box" else "WORN")
		var tw := _width(tag, 11.0, hud.font_head) + 12.0 * k
		var tone: int = 0 if e.src == "bag" else (1 if e.src == "box" else 2)
		if x + tw < x0 + w:
			_box(c, Rect2(x - 1.0 * k, y - 12.0 * k, tw, 16.0 * k), [Color(0.12, 0.16, 0.34), Color(0.26, 0.14, 0.4), Color(0.12, 0.3, 0.18)][tone], [Color(0.45, 0.55, 0.85, 0.8), Color(0.7, 0.5, 0.95, 0.8), Color(0.45, 0.85, 0.55, 0.85)][tone], 1.0, 3.0)
			_t(c, Vector2(x + 5.0 * k, y - 0.5 * k), tag, 11.0, [Color(0.82, 0.9, 1.0), Color(0.9, 0.8, 1.0), Color(0.8, 1.0, 0.85)][tone], hud.font_head)
			x += tw + 8.0 * k
	if gear and Gear.lv(id) > hud.player.stats.level:
		var need := "Needs level %d" % Gear.lv(id)
		if x + _width(need, 12.5, hud.font) < x0 + w:
			_t(c, Vector2(x, y), need, 12.5, Color(1.0, 0.4, 0.4), hud.font)

# the class mark: a small gold badge with a tick on the corner of the icon
func _mark(c: CanvasItem, at: Vector2) -> void:
	c.draw_circle(at, 8.0 * k, Color(0.05, 0.04, 0.02))
	c.draw_circle(at, 6.6 * k, Color(0.4, 0.82, 0.45))
	c.draw_polyline(PackedVector2Array([at + Vector2(-3.4, 0.2) * k, at + Vector2(-1.0, 2.8) * k, at + Vector2(3.6, -2.6) * k]), Color(0.04, 0.12, 0.05), 2.0 * k, true)

func _suits(id: String) -> bool:
	return Items.is_gear(id) and Shops.suits(id, hud.player.stats.cls)

func _mark_text(id: String) -> String:
	return "Class weapon" if Shops.is_weapon(id) else "Fits your class"

# the list, in its own clipped control (coordinates are local to it)
func _draw_list() -> void:
	if not is_open:
		return
	var off: Vector2 = -L.list.position
	if list.is_empty():
		var lines: Array = ["Nothing here fits that filter."]
		if tab == 0 and _chip_id() == "class":
			var other := Shops.shop_for_class(hud.player.stats.cls, shop_id)
			lines = ["Nothing here suits your class.", "Try %s." % other if other != "" else "Nothing in town suits it yet."]
		if tab == 1:
			lines = ["You have nothing the keeper will buy.", "Worn gear and key items cannot be sold."] if _filter_all() else ["Nothing in your bag or Item Box matches."]
		elif tab == 2:
			lines = ["Nothing sold yet.", "What you sell is kept here until you leave."]
		elif tab == 3:
			lines = ["You wear and carry no gear.", "Bring me a weapon or armour and coin."]
		var y := 60.0 * k
		for ln in lines:
			_t(listc, Vector2(0, y), str(ln), 15.0, Color(0.6, 0.68, 0.85), hud.font, HORIZONTAL_ALIGNMENT_CENTER, L.list.size.x)
			y += 24.0 * k
		return
	for j in list.size():
		var r := row_rect(j)
		if r.end.y < L.list.position.y or r.position.y > L.list.end.y:
			continue
		if tab == 3:
			_row_up(listc, Rect2(r.position + off, r.size), list[j], j)
		else:
			_row(listc, Rect2(r.position + off, r.size), list[j], j)

func _filter_all() -> bool:
	return filt[tab] == 0

func _row(c: CanvasItem, r: Rect2, e: Dictionary, j: int) -> void:
	var id: String = e.id
	var on: bool = e.key == sel_key
	var hov: bool = hover.get("kind", "") == "row" and int(hover.idx) == j
	_box(c, r, Color(0.09, 0.12, 0.24, 0.95) if (on or hov) else Color(0.045, 0.06, 0.13, 0.9), GOLD if on else Color(0.3, 0.26, 0.2, 0.9), 2.0 if on else 1.0, 4.0)
	var sr := Rect2(r.position + Vector2(4.0, 3.0) * k, Vector2(44.0, 44.0) * k)
	hud.bagview._slot(c, sr, id, int(e.n) if e.src != "shop" else 0, false, false)
	var suits := _suits(id)
	if suits:
		_mark(c, sr.position + Vector2(3.0, 3.0) * k)
	var pw := 112.0 * k                                          # the price column
	var tx: float = r.position.x + 56.0 * k
	var tw: float = r.size.x - 56.0 * k - pw - 6.0 * k
	_t(c, Vector2(tx, r.position.y + 21.0 * k), _fit(Items.item_name(id), 15.0, tw, hud.font), 15.0, Items.rarity_col(id), hud.font)
	_sub(c, tx, r.position.y + 39.0 * k, tw, e)
	var poor: bool = (e.src == "shop" or e.src == "back") and _money() < int(e.price)
	var ptxt := "%s G" % _fmt(int(e.price))
	var px: float = r.end.x - 12.0 * k
	_t(c, Vector2(px - 100.0 * k, r.position.y + 21.0 * k), ptxt, 16.0, Color(1.0, 0.5, 0.45) if poor else Color(1.0, 0.86, 0.4), hud.font_money, HORIZONTAL_ALIGNMENT_RIGHT, 100.0 * k)
	_coin(c, Vector2(px - 100.0 * k - 9.0 * k + (100.0 * k - _width(ptxt, 16.0, hud.font_money)), r.position.y + 16.0 * k), 5.0 * k)
	if suits:
		_t(c, Vector2(px - 110.0 * k, r.position.y + 39.0 * k), _mark_text(id), 12.0, Color(0.5, 0.9, 0.55), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 110.0 * k)
	elif e.src != "shop" and int(e.n) > 1:
		_t(c, Vector2(px - 110.0 * k, r.position.y + 39.0 * k), "each", 12.0, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 110.0 * k)

# the right-hand panel: the selected thing, its price, the amount and the big button
func _draw_detail() -> void:
	var d: Rect2 = L.right
	_box(self, d, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var e := selected()
	if e.is_empty():
		_box(self, L.icon, Color(0.03, 0.04, 0.09, 0.95), Color(0.3, 0.36, 0.52, 0.55), 1.0, 3.0)
		_t(self, d.position + Vector2(104.0, 44.0) * k, "Nothing selected", 20.0, Color(0.75, 0.8, 0.95), hud.font_head)
		_t(self, d.position + Vector2(104.0, 68.0) * k, "Pick something from the list.", 14.0, Color(0.62, 0.7, 0.88), hud.font)
		return
	var id: String = e.id
	var pl = hud.player
	var gear := Items.is_gear(id)
	hud.bagview._slot(self, L.icon, id, 0, false, false)
	if _suits(id):
		_mark(self, L.icon.position + Vector2(5.0, 5.0) * k)
	var tx: float = d.position.x + 104.0 * k
	var tw: float = d.size.x - 118.0 * k
	_t(self, Vector2(tx, d.position.y + 36.0 * k), _fit(Items.item_name(id), 20.0, tw, hud.font_head), 20.0, Items.rarity_col(id), hud.font_head)
	var rows: Array = detail_rows()
	if gear:
		_t(self, Vector2(tx, d.position.y + 56.0 * k), _fit(str(rows[1].t), 13.0, tw, hud.font), 13.0, Color(0.7, 0.86, 1.0), hud.font)
	else:
		_t(self, Vector2(tx, d.position.y + 56.0 * k), _fit("%s  ·  %s" % [Items.RARITY_NAMES[Items.rarity(id)], Items.KIND_NAMES[Items.kind(id)]], 13.0, tw, hud.font), 13.0, Color(0.7, 0.86, 1.0), hud.font)
	var plabel := "Costs" if e.src == "shop" else ("Sold for" if e.src == "back" else "Pays")
	var ptxt := "%s G" % _fmt(int(e.price))
	_t(self, Vector2(tx, d.position.y + 80.0 * k), plabel, 13.0, Color(0.62, 0.7, 0.85), hud.font)
	var lx: float = tx + _width(plabel, 13.0, hud.font) + 16.0 * k
	_coin(self, Vector2(lx, d.position.y + 75.0 * k), 5.0 * k)
	_t(self, Vector2(lx + 12.0 * k, d.position.y + 81.0 * k), ptxt, 18.0, Color(1.0, 0.86, 0.4), hud.font_money)
	if (e.src != "shop" and int(e.n) > 1) or (e.src == "shop" and Items.stack(id) > 1):
		_t(self, Vector2(lx + 18.0 * k + _width(ptxt, 18.0, hud.font_money), d.position.y + 81.0 * k), "each", 13.0, Color(0.62, 0.7, 0.85), hud.font)
	var y := d.position.y + 108.0 * k
	for ln in _wrap(str(Items.info(id).desc), 14.0, d.size.x - 32.0 * k, hud.font).slice(0, 3):
		_t(self, Vector2(d.position.x + 16.0 * k, y + 12.0 * k), str(ln), 14.0, Color(0.92, 0.94, 1.0), hud.font)
		y += 18.0 * k
	y += 4.0 * k
	var limit: float = d.position.y + 376.0 * k
	if gear:
		for i in range(2, rows.size()):
			var r: Dictionary = rows[i]
			var fs: float = float(r.get("fs", 14.0))
			y += (fs + 1.0) * k + float(r.get("gap", 0.0)) * k
			if y > limit:
				break
			_t(self, Vector2(d.position.x + 16.0 * k, y), str(r.t), fs, r.col, hud.font)
			if r.has("r"):
				_t(self, Vector2(d.position.x + 16.0 * k, y), str(r.r), fs, r.rc, hud.font, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
			y += 4.0 * k
	else:
		var eff := str(Items.info(id).get("effect", ""))
		if eff != "":
			_t(self, Vector2(d.position.x + 16.0 * k, y + 14.0 * k), eff, 14.0, Color(0.55, 0.95, 0.6), hud.font)
			y += 22.0 * k
	y += 8.0 * k
	for ex in _extras(id, e):                                      # what the numbers mean for you, and what it fetches
		if y + 16.0 * k > limit:
			break
		for ln in _wrap(str(ex[0]), 13.0, d.size.x - 32.0 * k, hud.font):
			_t(self, Vector2(d.position.x + 16.0 * k, y + 12.0 * k), str(ln), 13.0, ex[1], hud.font)
			y += 17.0 * k
	# what you hold, and where a purchase would go
	var inv = _inv()
	var have: int = inv.count(id)
	var inbox: int = inv.box_count(id)
	var worn := ""
	if gear:
		for s in Gear.SLOTS:
			if pl.eq.get_id(s) == id:
				worn = ", worn"
	var holding := "You have %d" % (have + inbox) + ((" (bag %d, Item Box %d)" % [have, inbox]) if (have > 0 and inbox > 0) else "") + worn
	var oy: float = d.position.y + 388.0 * k
	_t(self, Vector2(d.position.x + 16.0 * k, oy), holding, 13.0, Color(0.7, 0.78, 0.92), hud.font)
	if e.src != "bag" and e.src != "box" and inv.room_for(id) < amount:
		_t(self, Vector2(d.position.x + 16.0 * k, oy), "Bag full: goes to the Item Box", 12.5, Color(1.0, 0.7, 0.4), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
	# the amount
	var stackable: bool = max_amount() > 1 or amount > 1
	if stackable:
		_t(self, Vector2(d.position.x + 16.0 * k, L.amt_val.position.y + 19.0 * k), "Amount", 13.0, Color(0.62, 0.7, 0.85), hud.font)
		_button(self, L.amt_minus, "-", "amt_minus", btn_state("amt_minus"), Color(0.12, 0.17, 0.34), 16.0)
		_box(self, L.amt_val, Color(0.02, 0.03, 0.07), Color(0.55, 0.45, 0.24, 0.9), 1.4, 3.0)
		_t(self, L.amt_val.position + Vector2(0, L.amt_val.size.y * 0.5 + 6.0 * k), str(amount), 16.0, Color.WHITE, hud.font_money, HORIZONTAL_ALIGNMENT_CENTER, L.amt_val.size.x)
		_button(self, L.amt_plus, "+", "amt_plus", btn_state("amt_plus"), Color(0.12, 0.17, 0.34), 16.0)
		_button(self, L.amt_max, "Max", "amt_max", btn_state("amt_max"), Color(0.12, 0.17, 0.34), 13.0)
	# the button
	_button(self, L.act, act_label(), "act", btn_state("act"), Color(0.16, 0.3, 0.2) if (e.src != "shop" and e.src != "back") else Color(0.14, 0.22, 0.42), 17.0)

# one row of the Upgrade list: the piece with its +N, where it is, and what the next level costs in gold
func _row_up(c: CanvasItem, r: Rect2, e: Dictionary, j: int) -> void:
	var id: String = e.id
	var on: bool = e.key == sel_key
	var hov: bool = hover.get("kind", "") == "row" and int(hover.idx) == j
	var block := Shops.upgrade_block(id)
	_box(c, r, Color(0.09, 0.12, 0.24, 0.95) if (on or hov) else Color(0.045, 0.06, 0.13, 0.9), GOLD if on else Color(0.3, 0.26, 0.2, 0.9), 2.0 if on else 1.0, 4.0)
	var sr := Rect2(r.position + Vector2(4.0, 3.0) * k, Vector2(44.0, 44.0) * k)
	hud.bagview._slot(c, sr, id, int(e.n) if e.src == "box" else 0, false, false)
	var pw := 112.0 * k
	var tx: float = r.position.x + 56.0 * k
	var tw: float = r.size.x - 56.0 * k - pw - 6.0 * k
	var dim := 0.5 if block == "start" else 1.0
	var nc := Items.rarity_col(id)
	nc.a = dim
	_t(c, Vector2(tx, r.position.y + 21.0 * k), _fit(Items.item_name(id), 15.0, tw, hud.font), 15.0, nc, hud.font)
	_sub(c, tx, r.position.y + 39.0 * k, tw, e)
	var px: float = r.end.x - 12.0 * k
	if block == "":
		var cost := Shops.upgrade_cost(id)
		var poor: bool = _money() < int(cost.gold)
		var ptxt := "%s G" % _fmt(int(cost.gold))
		_t(c, Vector2(px - 100.0 * k, r.position.y + 21.0 * k), ptxt, 16.0, Color(1.0, 0.5, 0.45) if poor else Color(1.0, 0.86, 0.4), hud.font_money, HORIZONTAL_ALIGNMENT_RIGHT, 100.0 * k)
		_coin(c, Vector2(px - 100.0 * k - 9.0 * k + (100.0 * k - _width(ptxt, 16.0, hud.font_money)), r.position.y + 16.0 * k), 5.0 * k)
		_t(c, Vector2(px - 110.0 * k, r.position.y + 39.0 * k), "to +%d" % int(cost.to), 12.0, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 110.0 * k)
	elif block == "max":
		_t(c, Vector2(px - 110.0 * k, r.position.y + 21.0 * k), "Finished work", 13.0, Color(1.0, 0.78, 0.35), hud.font_head, HORIZONTAL_ALIGNMENT_RIGHT, 110.0 * k)
	else:
		_t(c, Vector2(px - 150.0 * k, r.position.y + 21.0 * k), "Not worth the steel", 12.5, Color(0.55, 0.6, 0.72), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 150.0 * k)
	if block == "start":
		c.draw_rect(r, Color(0.01, 0.015, 0.04, 0.42))

# the right-hand panel of the Upgrade tab: the piece now and after, what it costs (have / need), and the button
func _draw_upgrade_detail() -> void:
	var d: Rect2 = L.right
	_box(self, d, Color(0.03, 0.045, 0.1, 0.9), Color(0.45, 0.36, 0.18, 0.85), 1.4)
	var e := selected()
	if e.is_empty():
		_box(self, L.icon, Color(0.03, 0.04, 0.09, 0.95), Color(0.3, 0.36, 0.52, 0.55), 1.0, 3.0)
		_t(self, d.position + Vector2(104.0, 44.0) * k, "Nothing selected", 20.0, Color(0.75, 0.8, 0.95), hud.font_head)
		_t(self, d.position + Vector2(104.0, 68.0) * k, "Pick a piece from the list.", 14.0, Color(0.62, 0.7, 0.88), hud.font)
		return
	var id: String = e.id
	var inv = _inv()
	hud.bagview._slot(self, L.icon, id, 0, false, false)
	var tx: float = d.position.x + 104.0 * k
	var tw: float = d.size.x - 118.0 * k
	_t(self, Vector2(tx, d.position.y + 36.0 * k), _fit(Items.item_name(id), 20.0, tw, hud.font_head), 20.0, Items.rarity_col(id), hud.font_head)
	var where := "Worn" if e.src == "worn" else ("In the bag" if e.src == "bag" else "In the Item Box")
	_t(self, Vector2(tx, d.position.y + 56.0 * k), _fit("%s  ·  %s" % [Gear.type_text(id).replace("  ·  ", ", "), where], 13.0, tw, hud.font), 13.0, Color(0.7, 0.86, 1.0), hud.font)
	var block := Shops.upgrade_block(id)
	var cost := Shops.upgrade_cost(id)
	var lvl_txt := "+%d" % Gear.plus(id) if Gear.plus(id) > 0 else "plain"
	var note := "Level %s  ·  needs level %d" % [lvl_txt, Gear.lv(id)]
	_t(self, Vector2(tx, d.position.y + 78.0 * k), _fit(note, 13.0, tw, hud.font), 13.0, Color(0.62, 0.7, 0.85), hud.font)
	var x0: float = d.position.x + 16.0 * k
	var xr: float = d.end.x - 16.0 * k
	var y: float = d.position.y + 112.0 * k
	# the stats: now and after
	var after: Dictionary = Gear.stats(Gear.with_plus(id, Gear.plus(id) + 1)) if block == "" else {}
	var now: Dictionary = Gear.stats(id)
	_t(self, Vector2(x0, y), "STATS", 12.0, GOLD, hud.font_head)
	_t(self, Vector2(x0, y), "Now", 12.0, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 196.0 * k)
	if block == "":
		_t(self, Vector2(x0, y), "After", 12.0, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 270.0 * k)
	y += 20.0 * k
	var any := false
	for key in Gear.STATS:
		if not now.has(key) and not after.has(key):
			continue
		any = true
		var mul := 100.0 if key == "crit" else 1.0
		var a := float(now.get(key, 0.0)) * mul
		var b := float(after.get(key, 0.0)) * mul
		_t(self, Vector2(x0, y), str(Gear.STAT_NAMES[key]), 14.0, Color(0.78, 0.84, 0.95), hud.font)
		_t(self, Vector2(x0, y), "%s%s" % [Gear.num(a), "%" if key == "crit" else ""], 14.0, Color.WHITE, hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 196.0 * k)
		if block == "":
			_t(self, Vector2(x0, y), "%s%s" % [Gear.num(b), "%" if key == "crit" else ""], 14.0, Color.WHITE, hud.font, HORIZONTAL_ALIGNMENT_RIGHT, 270.0 * k)
			if b - a > 0.0001:
				_t(self, Vector2(x0, y), "+%s" % Gear.num(b - a), 13.0, Color(0.45, 1.0, 0.5), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
		y += 20.0 * k
	if not any:
		_t(self, Vector2(x0, y), "No bonuses: standard issue.", 13.0, Color(0.62, 0.7, 0.85), hud.font)
		y += 20.0 * k
	y += 8.0 * k
	draw_line(Vector2(x0, y - 12.0 * k), Vector2(xr, y - 12.0 * k), Color(0.45, 0.36, 0.18, 0.7), 1.2 * k)
	if block == "start":
		_t(self, Vector2(x0, y + 4.0 * k), "Not worth the steel.", 15.0, Color(0.8, 0.72, 0.5), hud.font_head)
		_t(self, Vector2(x0, y + 26.0 * k), "A class's starter piece cannot be raised.", 13.0, Color(0.62, 0.7, 0.85), hud.font)
	elif block == "max":
		_t(self, Vector2(x0, y + 4.0 * k), "Finished work.", 16.0, Color(1.0, 0.78, 0.35), hud.font_head)
		_t(self, Vector2(x0, y + 26.0 * k), "+%d is as far as steel goes." % Upgrades.MAX, 13.0, Color(0.62, 0.7, 0.85), hud.font)
	else:
		_t(self, Vector2(x0, y), "COST OF +%d" % int(cost.to), 12.0, GOLD, hud.font_head)
		_t(self, Vector2(x0, y), "have / need", 12.0, Color(0.62, 0.7, 0.85), hud.font, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
		y += 24.0 * k
		var gold_short: bool = _money() < int(cost.gold)
		_coin(self, Vector2(x0 + 9.0 * k, y - 5.0 * k), 5.0 * k)
		_t(self, Vector2(x0 + 24.0 * k, y), "Gold", 14.0, Color(0.85, 0.88, 0.98), hud.font)
		_t(self, Vector2(x0, y), "%s / %s" % [_fmt(_money()), _fmt(int(cost.gold))], 14.0, Color(1.0, 0.5, 0.45) if gold_short else Color(0.55, 0.95, 0.6), hud.font_money, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
		y += 24.0 * k
		for m in cost.mats:
			var have: int = inv.count_all(str(m))
			var need: int = int(cost.mats[m])
			Items.draw_icon(self, str(m), Vector2(x0 + 9.0 * k, y - 5.0 * k), 22.0 * k)
			_t(self, Vector2(x0 + 24.0 * k, y), _fit(Items.item_name(str(m)), 14.0, 190.0 * k, hud.font), 14.0, Color(0.85, 0.88, 0.98), hud.font)
			_t(self, Vector2(x0, y), "%d / %d" % [have, need], 14.0, Color(1.0, 0.5, 0.45) if have < need else Color(0.55, 0.95, 0.6), hud.font_money, HORIZONTAL_ALIGNMENT_RIGHT, d.size.x - 32.0 * k)
			y += 24.0 * k
	_button(self, L.act, act_label(), "act", btn_state("act"), Color(0.16, 0.3, 0.2), 17.0)

# the lines under the details: [[text, colour], ...]
func _extras(id: String, e: Dictionary) -> Array:
	var out: Array = []
	var st = hud.player.stats
	var u: Dictionary = Items.info(id).get("use", {})
	if u.has("hp_pct"):
		out.append(["About +%d HP for you (your max is %d)." % [int(round(st.max_hp() * float(u.hp_pct))), int(round(st.max_hp()))], Color(0.55, 0.95, 0.6)])
	if u.has("mp_pct"):
		out.append(["About +%d MP for you (your max is %d)." % [int(round(st.max_mp() * float(u.mp_pct))), int(round(st.max_mp()))], Color(0.55, 0.85, 1.0)])
	if Items.stack(id) > 1:
		out.append(["Carries up to %d in one bag slot." % Items.stack(id), Color(0.62, 0.7, 0.85)])
	if e.src == "shop":
		out.append(["Sold back here it fetches %d G." % Shops.sell_price(id, hud.player.cheat), Color(0.8, 0.72, 0.5)])
	elif e.src == "bag" or e.src == "box":
		if Items.is_gear(id) and Gear.is_start(id):
			out.append(["A class's starter piece: the shop gives only %d G for it." % Shops.STARTER_SELL, Color(0.8, 0.72, 0.5)])
		elif Items.kind(id) == "consumable":
			out.append(["The shop pays %d%% of its value for usable things." % int(round(Shops.SELL_USABLE * 100.0)), Color(0.8, 0.72, 0.5)])
		elif Items.kind(id) == "material":
			out.append(["The shop pays the full value for materials.", Color(0.8, 0.72, 0.5)])
		if Shops.asks(id):
			out.append(["A good one: the shop asks before it takes it.", Color(0.8, 0.72, 0.5)])
	return out

func _wrap(s: String, fs: float, w: float, f: Font) -> Array:
	var lines: Array = []
	var cur := ""
	for word in s.split(" "):
		var t: String = word if cur == "" else cur + " " + word
		if cur != "" and _width(t, fs, f) > w:
			lines.append(cur)
			cur = word
		else:
			cur = t
	if cur != "":
		lines.append(cur)
	return lines

# the question on top
func _draw_over() -> void:
	if not is_open or confirm.is_empty():
		return
	var c := over
	c.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var r: Rect2 = L.confirm
	_box(c, r, Color(0.05, 0.07, 0.15, 0.99), BRASS, 2.6, 6.0)
	var title := "Sell it?"
	var l1 := ""
	var l2 := ""
	var col := Color(0.95, 0.95, 1.0)
	if confirm.kind == "sell":
		var id := str(confirm.id)
		var g: int = Shops.sell_price(id, hud.player.cheat) * int(confirm.n)
		title = "Sell this %s piece?" % str(Items.RARITY_NAMES[Items.rarity(id)]).to_lower() if Items.is_gear(id) else "Sell this %s item?" % str(Items.RARITY_NAMES[Items.rarity(id)]).to_lower()
		l1 = _fit("%s" % _what(id, int(confirm.n)), 16.0, r.size.x - 40.0 * k, hud.font)
		l2 = "for %s G. You can buy it back until you leave." % _fmt(g)
		col = Items.rarity_col(id)
	else:
		title = "Sell all materials?"
		l1 = "%d kinds, %d items" % [int(confirm.kinds), int(confirm.items)]
		l2 = "for %s G. You can buy back the last %d things." % [_fmt(int(confirm.gold)), Shops.BUYBACK_MAX]
		var wn: Array = confirm.get("warn", [])
		if not wn.is_empty():
			var who: String = str(wn[0]) if wn.size() == 1 else ("%s and %d more" % [wn[0], wn.size() - 1])
			var wl: String = "Your worn %s could still use these." % who          # the longest that fits, on one line
			if _width(wl, 13.5, hud.font) > r.size.x - 30.0 * k:
				wl = "Worn pieces could still use these."
			_t(c, r.position + Vector2(0, 108.0 * k), _fit(wl, 13.5, r.size.x - 30.0 * k, hud.font), 13.5, Color(1.0, 0.72, 0.4), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(c, r.position + Vector2(0, 34.0 * k), title, 20.0, Color(1.0, 0.92, 0.7), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(c, r.position + Vector2(0, 64.0 * k), l1, 16.0, col, hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(c, r.position + Vector2(0, 86.0 * k), _fit(l2, 13.0, r.size.x - 30.0 * k, hud.font), 13.0, Color(0.75, 0.8, 0.95), hud.font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	for pair in [["c_yes", "Sell", Color(0.14, 0.3, 0.2), "yes"], ["c_no", "Keep it", Color(0.12, 0.17, 0.34), "no"]]:
		var br: Rect2 = L[pair[0]]
		var hv: bool = hover.get("kind", "") == pair[3]
		_box(c, br, (pair[2] as Color).lightened(0.18 if hv else 0.0), GOLD if hv else Color(0.72, 0.58, 0.3), 1.6)
		_t(c, br.position + Vector2(0, br.size.y * 0.5 + 5.0 * k), str(pair[1]), 14.0, Color(1.0, 0.93, 0.74), hud.font_head, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)
