extends RefCounted
# What the player wears: one gear id per slot (gear.gd), and the rules of wearing it, with no UI and no player in it (player.gd
# applies the result to stats.gd and the hands; bagview.gd shows it). Items move between here and the bag or the Item Box (inventory.gd):
# nothing is ever lost and nothing is copied: an equip takes the piece out of where it was, and what it displaces goes into the freed
# bag slot, else any bag slot, else the Item Box.
# Rules: a bow (or any two-handed weapon) takes both hands (the off hand stays empty); a dagger fits the off hand, and two daggers
# make "dual_daggers"; the level needed is a hard limit; any class may wear anything (off-class weapons hit at reduced power, heavy
# armour slows: stats.gd). With nothing in the main hand you fight with fists.

const Gear := preload("res://scripts/gear.gd")
const Classes := preload("res://scripts/classes.gd")

var slots := {}                          # slot -> gear id ("" = empty)

func _init() -> void:
	clear()

func clear() -> void:
	for s in Gear.SLOTS:
		slots[s] = ""

func get_id(slot: String) -> String:
	return str(slots.get(slot, ""))

func worn() -> Array:
	var out: Array = []
	for s in Gear.SLOTS:
		if str(slots[s]) != "":
			out.append(slots[s])
	return out

func count(id: String) -> int:
	var n := 0
	for s in Gear.SLOTS:
		if slots[s] == id:
			n += 1
	return n

func two_handed() -> bool:
	return slots.main != "" and Gear.is_two(str(slots.main))

# the weapon kind that proficiency and the combat code read: the main hand's, "dual_daggers" for a dagger in each hand, "fists" for none
func weapon_kind() -> String:
	var m: String = slots.main
	if m == "":
		return "fists"
	var k := Gear.wkind(m)
	if k == "dagger" and slots.off != "" and Gear.wkind(str(slots.off)) == "dagger":
		return "dual_daggers"
	return k

# the sums of every worn piece: atk, matk, def, mdef, hp, mp, crit, and "weight": the heaviest body armour (cloth when none)
func totals() -> Dictionary:
	var t := {"atk": 0.0, "matk": 0.0, "def": 0.0, "mdef": 0.0, "hp": 0.0, "mp": 0.0, "crit": 0.0, "weight": "cloth"}
	for id in worn():
		var st: Dictionary = Gear.stats(str(id))
		for k in st:
			t[k] = float(t.get(k, 0.0)) + float(st[k])
	for s in Gear.ARMOUR_SLOTS:
		var w := Gear.weight(str(slots[s]))
		if w != "" and Classes.heavier(w, str(t.weight)):
			t.weight = w
	return t

# the models for the hands: [right, left]; a bow is held in the left hand
func models() -> Array:
	var r := ""
	var l := ""
	var m: String = slots.main
	if m != "":
		var d: Dictionary = Gear.info(m)
		if str(d.get("hand", "")) == "L":
			l = str(d.get("model", ""))
		else:
			r = str(d.get("model", ""))
	var o: String = slots.off
	if o != "" and l == "":
		l = str(Gear.info(o).get("model", ""))
	return [r, l]

# ---------- the rules ----------

# the slot a piece goes in when none is asked for: accessories the first free one; a dagger the off hand when the main hand holds one
func slot_for(id: String) -> String:
	var s := Gear.slot_of(id)
	if s == "acc":
		return "acc1" if slots.acc1 == "" or slots.acc2 != "" else "acc2"
	if s == "main" and Gear.wkind(id) == "dagger" and slots.main != "" and Gear.wkind(str(slots.main)) == "dagger" and slots.off == "" and not two_handed():
		return "off"
	return s

# "" when `id` may go in `slot` for a wearer of this level, else why not
func why_not(id: String, level: int, slot: String) -> String:
	if not Gear.has(id):
		return "That cannot be worn."
	if Gear.lv(id) > level:
		return "Needs level %d to wear: you are level %d." % [Gear.lv(id), level]
	if not Gear.fits(id, slot):
		return "The %s does not go there." % Gear.name_of(id)
	if slot == "off" and two_handed():
		return "The %s takes both hands: take it off first." % Gear.name_of(str(slots.main))
	return ""

# puts `id` in `slot` and returns what it pushed out (the old piece, and the off hand when a two-hander arrives)
func apply(id: String, slot: String) -> Array:
	var out: Array = []
	if str(slots[slot]) != "":
		out.append(slots[slot])
	slots[slot] = id
	if slot == "main" and Gear.is_two(id) and str(slots.off) != "":
		out.append(slots.off)
		slots.off = ""
	return out

# a copy of this, with `id` put on (for the tooltip's comparison)
func preview(id: String, slot := "") -> Dictionary:
	var e = get_script().new()
	e.slots = slots.duplicate()
	e.apply(id, slot if slot != "" else slot_for(id))
	return e.totals()

# where an item goes when it comes off: the bag slot `prefer` if free, else the first free slot, else the Item Box. Returns "bag" or "box".
static func stow(inv, id: String, prefer := -1) -> String:
	if prefer >= 0 and prefer < inv.BAG_SLOTS and inv.slots[prefer] == null:
		inv.slots[prefer] = {"id": id, "n": 1}
		return "bag"
	if inv.add(id, 1) == 0:
		return "bag"
	inv.box_add(id, 1)
	return "box"

# wears `id` from the bag (slot `idx`) or the Item Box. Returns {"ok", "msg"}; nothing changes when it is refused.
func equip(inv, id: String, src: String, idx: int, level: int, slot := "") -> Dictionary:
	if slot == "":
		slot = slot_for(id)
	var why := why_not(id, level, slot)
	if why != "":
		return {"ok": false, "msg": why}
	var prefer := -1
	if src == "bag":
		if idx < 0 or idx >= inv.BAG_SLOTS or inv.slots[idx] == null or inv.slots[idx].id != id:
			idx = -1
			for i in inv.BAG_SLOTS:
				if inv.slots[i] != null and inv.slots[i].id == id:
					idx = i
					break
		if idx < 0:
			return {"ok": false, "msg": "It is not in the bag."}
		inv.slots[idx] = null
		prefer = idx
	elif src == "box":
		if inv.box_remove(id, 1) < 1:
			return {"ok": false, "msg": "It is not in the Item Box."}
	var out := apply(id, slot)
	var boxed := false
	for old in out:
		boxed = stow(inv, str(old), prefer) == "box" or boxed
		prefer = -1
	var msg := "Equipped the %s." % Gear.name_of(id)
	if boxed:
		msg += " The bag is full: the old gear went to the Item Box."
	return {"ok": true, "msg": msg, "slot": slot}

# takes the piece in `slot` off, into the bag (`prefer`: a bag slot to try first) or the Item Box when the bag is full
func unequip(inv, slot: String, prefer := -1) -> Dictionary:
	var id := get_id(slot)
	if id == "":
		return {"ok": false, "msg": "Nothing is worn there."}
	slots[slot] = ""
	var where := stow(inv, id, prefer)
	return {"ok": true, "msg": "Took off the %s%s." % [Gear.name_of(id), " (the bag is full: it went to the Item Box)" if where == "box" else ""], "id": id}

# a piece for a class change: from the bag or the Item Box if one is there, else made (the first time a class asks for it)
static func _acquire(inv, id: String) -> void:
	if inv.remove(id, 1) < 1:
		inv.box_remove(id, 1)                       # none anywhere: the piece is new (only ever a class's starter piece)

# A class was taken or changed: its starter weapon goes on when the main hand holds none of its kinds (or the Wanderer's blade), and
# its starter off-hand piece when that hand is empty. The old pieces go to the bag or the Item Box. Returns the names that went on.
func class_change(inv, cls: String) -> Array:
	var put: Array = []
	var want: Array = Gear.starter(cls)
	var ci: Dictionary = Classes.info(cls) if cls != "" else {}
	var kinds: Array = ci.get("weapons", [])
	var wanderer: bool = cls == "" or cls == "wanderer"
	var m: String = slots.main
	var kind := weapon_kind()
	var keep: bool = m != "" and (wanderer or (not Gear.info(m).get("wanderer", false) and kinds.has(kind)))   # an empty hand is always filled; the Wanderer's blade makes way
	if not keep and str(want[0]) != "":
		_acquire(inv, str(want[0]))
		for old in apply(str(want[0]), "main"):
			stow(inv, str(old))
		put.append(Gear.name_of(str(want[0])))
	# an off-hand piece the class has no use for goes to the bag
	var o: String = slots.off
	if o != "" and not wanderer and not kinds.has(Gear.wkind(o)):
		slots.off = ""
		stow(inv, o)
	if slots.off == "" and str(want[1]) != "" and not two_handed() and not wanderer:
		_acquire(inv, str(want[1]))
		slots.off = want[1]
		put.append(Gear.name_of(str(want[1])))
	if not wanderer and not kinds.has(weapon_kind()) and slots.off != "" and Gear.wkind(str(slots.off)) == "dagger":
		stow(inv, str(slots.off))                   # a second dagger would make the pair "dual daggers", which this class cannot use
		slots.off = ""
	return put

# ---------- saving ----------

func to_dict() -> Dictionary:
	var d := {}
	for s in Gear.SLOTS:
		if str(slots[s]) != "":
			d[s] = slots[s]
	return d

# unknown ids, pieces in the wrong slot and an off hand under a two-hander are dropped without complaint
func from_dict(d) -> void:
	clear()
	if not (d is Dictionary):
		return
	for s in Gear.SLOTS:
		var id := str(d.get(s, ""))
		if id != "" and Gear.has(id) and Gear.fits(id, s):
			slots[s] = id
	if two_handed():
		slots.off = ""
