extends RefCounted
# The player's items, with no UI in it: a small bag (20 slots, stacking) and the Item Box (the cheat skill: unlimited, one entry
# per item id with any count). The window is bagview.gd; drops are loot.gd; the items themselves are items.gd.
# A bag slot is null or {"id": String, "n": int}, with 1 <= n <= the item's stack size.

const Items := preload("res://scripts/items.gd")
const BAG_SLOTS := 20

var slots: Array = []
var box := {}                          # item id -> count (> 0)
var box_rev := 0                      # counts changes to the Item Box (the HUD caches what it finds in it)
var box_seen := false                  # the "Unique Skill: Item Box" message has been shown

func _init() -> void:
	slots.resize(BAG_SLOTS)

func clear() -> void:
	slots.fill(null)
	box.clear()
	box_rev += 1
	box_seen = false

# ---------- the bag ----------

func used() -> int:
	var k := 0
	for s in slots:
		if s != null:
			k += 1
	return k

func is_full() -> bool:
	return used() >= BAG_SLOTS

func first_empty() -> int:
	return slots.find(null)

# how many more of this item fit (the room left in its stacks plus the empty slots)
func room_for(id: String) -> int:
	var st := Items.stack(id)
	var room := 0
	for s in slots:
		if s == null:
			room += st
		elif s.id == id:
			room += st - int(s.n)
	return room

# puts n into the bag, topping up stacks first; returns how many did not fit
func add(id: String, n: int) -> int:
	if n <= 0 or id == "":
		return 0
	var st := Items.stack(id)
	for s in slots:
		if n > 0 and s != null and s.id == id and int(s.n) < st:
			var k := mini(st - int(s.n), n)
			s.n = int(s.n) + k
			n -= k
	for i in BAG_SLOTS:
		if n <= 0:
			break
		if slots[i] == null:
			var k := mini(st, n)
			slots[i] = {"id": id, "n": k}
			n -= k
	return n

# takes up to n out of the bag (the last stacks first); returns how many came out
func remove(id: String, n: int) -> int:
	var got := 0
	for i in range(BAG_SLOTS - 1, -1, -1):
		var s = slots[i]
		if got >= n:
			break
		if s != null and s.id == id:
			var k := mini(int(s.n), n - got)
			got += k
			s.n = int(s.n) - k
			if int(s.n) <= 0:
				slots[i] = null
	return got

func count(id: String) -> int:
	var c := 0
	for s in slots:
		if s != null and s.id == id:
			c += int(s.n)
	return c

# bag and Item Box together
func count_all(id: String) -> int:
	return count(id) + box_count(id)

# uses n of an item from wherever it is: the bag first, then the Item Box; false (and nothing taken) if there is not enough
func consume(id: String, n := 1) -> bool:
	if count_all(id) < n:
		return false
	var got := remove(id, n)
	if got < n:
		box_remove(id, n - got)
	return true

# moves the stack in slot a to slot b: into an empty slot, merged into the same item (what does not fit stays), else swapped
func move(a: int, b: int) -> bool:
	if a == b or a < 0 or b < 0 or a >= BAG_SLOTS or b >= BAG_SLOTS or slots[a] == null:
		return false
	var sa: Dictionary = slots[a]
	var sb = slots[b]
	if sb == null:
		slots[b] = sa
		slots[a] = null
	elif sb.id == sa.id:
		var k := mini(Items.stack(sa.id) - int(sb.n), int(sa.n))
		if k <= 0:
			return false
		sb.n = int(sb.n) + k
		sa.n = int(sa.n) - k
		if int(sa.n) <= 0:
			slots[a] = null
	else:
		slots[a] = sb
		slots[b] = sa
	return true

# splits n (default half, rounded down) off the stack in slot i into the first empty slot; returns its index or -1
func split(i: int, n := -1) -> int:
	if i < 0 or i >= BAG_SLOTS or slots[i] == null:
		return -1
	var s: Dictionary = slots[i]
	if n < 0:
		n = int(s.n) / 2
	var e := first_empty()
	if n < 1 or n >= int(s.n) or e < 0:
		return -1
	s.n = int(s.n) - n
	slots[e] = {"id": s.id, "n": n}
	return e

# merges stacks of the same item and orders the bag like the Item Box list; the empty slots end up last
func sort() -> void:
	var tot := {}
	for s in slots:
		if s != null:
			tot[s.id] = int(tot.get(s.id, 0)) + int(s.n)
	var ids: Array = tot.keys()
	ids.sort_custom(item_less)
	slots.fill(null)
	var i := 0
	for id in ids:
		var left: int = tot[id]
		var st := Items.stack(id)
		while left > 0 and i < BAG_SLOTS:
			var k := mini(st, left)
			slots[i] = {"id": id, "n": k}
			left -= k
			i += 1

static func item_less(a: String, b: String) -> bool:
	var ka := Items.has(a)
	var kb := Items.has(b)
	if ka != kb:
		return ka                                   # real items first, then anything unknown by id
	if not ka:
		return a < b
	return Items.less(a, b)

# ---------- the Item Box ----------

func box_count(id: String) -> int:
	return int(box.get(id, 0))

func box_add(id: String, n: int) -> void:
	if n > 0 and id != "":
		box[id] = box_count(id) + n
		box_rev += 1

func box_remove(id: String, n: int) -> int:
	var k := mini(box_count(id), n)
	if k <= 0:
		return 0
	box_rev += 1
	if box_count(id) - k <= 0:
		box.erase(id)
	else:
		box[id] = box_count(id) - k
	return k

func box_ids() -> Array:
	var ids: Array = box.keys()
	ids.sort_custom(item_less)
	return ids

func box_total() -> int:
	var t := 0
	for id in box:
		t += int(box[id])
	return t

# the stack in bag slot i (or n of it) goes into the Item Box; returns how many moved
func store(i: int, n := -1) -> int:
	if i < 0 or i >= BAG_SLOTS or slots[i] == null:
		return 0
	var s: Dictionary = slots[i]
	var k: int = int(s.n) if n < 0 else mini(n, int(s.n))
	box_add(s.id, k)
	s.n = int(s.n) - k
	if int(s.n) <= 0:
		slots[i] = null
	return k

# everything in the bag goes into the Item Box; returns how many items moved
func store_all() -> int:
	var t := 0
	for i in BAG_SLOTS:
		t += store(i)
	return t

# up to n of an Item Box entry go into the bag, as far as there is room; returns how many moved
func take(id: String, n: int) -> int:
	var k := mini(mini(n, box_count(id)), room_for(id))
	if k <= 0:
		return 0
	add(id, k)
	box_remove(id, k)
	return k

# ---------- saving ----------

func to_dict() -> Dictionary:
	var sl: Array = []
	for s in slots:
		sl.append(0 if s == null else [s.id, int(s.n)])
	var b := {}
	for id in box:
		b[id] = int(box[id])
	return {"slots": sl, "box": b, "seen": box_seen}

# loads what to_dict wrote; unknown item ids and bad counts are dropped without complaint
func from_dict(d) -> void:
	clear()
	if not (d is Dictionary):
		return
	var sl = d.get("slots", [])
	if sl is Array:
		for i in mini(sl.size(), BAG_SLOTS):
			var e = sl[i]
			if e is Array and e.size() == 2 and Items.has(str(e[0])):
				var n := clampi(int(e[1]), 0, Items.stack(str(e[0])))
				if n > 0:
					slots[i] = {"id": str(e[0]), "n": n}
	box_rev += 1
	var b = d.get("box", {})
	if b is Dictionary:
		for id in b:
			if Items.has(str(id)) and int(b[id]) > 0:
				box[str(id)] = int(b[id])
	box_seen = bool(d.get("seen", false))
