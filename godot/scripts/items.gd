extends RefCounted
# Items as data: id -> name, description, kind (material / consumable / key), rarity, stack size, sell value, an icon glyph and a colour.
# The icons are drawn here with a few polygons (draw_icon), so there are no art files to credit. Consumables have a "use" effect
# (apply / can_use): fractions of max HP and MP, and stamina. Monster drop tables are in loot.gd.

const Gear := preload("res://scripts/gear.gd")      # weapons and armour live in gear.gd; every lookup below finds them too
const KINDS := ["consumable", "material", "gear", "key"]
const KIND_NAMES := {"consumable": "Consumable", "material": "Material", "gear": "Gear", "key": "Key item"}
const RARITY := ["common", "uncommon", "rare", "epic"]
const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Epic"]
const RARITY_COL := [Color("c9d1de"), Color("63d36b"), Color("5aa6ff"), Color("c07cff")]

# glyph: the drawn shape (draw_icon); gs: its size (stones grow with their tier); rar: 0..3
const DB := {
	"slime_jelly": {"name": "Slime jelly", "desc": "Cool, wobbly goo from a slime. Alchemists boil it into salves.", "kind": "material", "rar": 0, "stack": 99, "value": 3, "glyph": "blob", "col": Color("5cc4ff")},
	"slime_core": {"name": "Slime core", "desc": "The hard little pearl a slime keeps at its centre. It still pulses faintly.", "kind": "material", "rar": 2, "stack": 99, "value": 40, "glyph": "core", "col": Color("54e0d0")},
	"wolf_pelt": {"name": "Wolf pelt", "desc": "A thick grey hide, warm and hard-wearing. Tanners always want more.", "kind": "material", "rar": 0, "stack": 99, "value": 8, "glyph": "pelt", "col": Color("9a9298")},
	"wolf_fang": {"name": "Wolf fang", "desc": "A long, sharp fang. Sold to smiths for hilts and charms.", "kind": "material", "rar": 1, "stack": 99, "value": 14, "glyph": "fang", "col": Color("efe7d2")},
	"rat_tail": {"name": "Rat tail", "desc": "A long, bald tail. The guild pays a copper for every ten.", "kind": "material", "rar": 0, "stack": 99, "value": 3, "glyph": "scrap", "col": Color("b89a8a")},
	"rat_fang": {"name": "Rat fang", "desc": "A yellow incisor, chisel-sharp. It chews through anything.", "kind": "material", "rar": 0, "stack": 99, "value": 6, "glyph": "fang", "col": Color("e0d2a8")},
	"goblin_ear": {"name": "Goblin ear", "desc": "A pointed green ear. The guild pays a bounty for these.", "kind": "material", "rar": 0, "stack": 99, "value": 6, "glyph": "ear", "col": Color("86c04c")},
	"club_scrap": {"name": "Crude club scrap", "desc": "A splintered piece of a goblin's club, studded with a bent nail.", "kind": "material", "rar": 0, "stack": 99, "value": 4, "glyph": "scrap", "col": Color("a67a4a")},
	"rusty_blade": {"name": "Rusty blade", "desc": "A chipped goblin knife. Good for nothing but scrap iron.", "kind": "material", "rar": 0, "stack": 99, "value": 5, "glyph": "blade", "col": Color("a9b4c2")},
	"old_bone": {"name": "Old bone", "desc": "A yellowed bone that was walking about a moment ago.", "kind": "material", "rar": 0, "stack": 99, "value": 4, "glyph": "bone", "col": Color("e8dcb8")},
	"skull_shard": {"name": "Skull shard", "desc": "A piece of skull that still holds a cold glimmer of dark magic.", "kind": "material", "rar": 1, "stack": 99, "value": 16, "glyph": "skull", "col": Color("d8d4c8")},
	"bat_wing": {"name": "Bat wing", "desc": "A leathery wing, light and almost see-through. Used in potions.", "kind": "material", "rar": 0, "stack": 99, "value": 5, "glyph": "wing", "col": Color("9c78b4")},
	"yeti_fur": {"name": "Yeti fur", "desc": "Long white fur that never feels cold. Tailors pay well for it.", "kind": "material", "rar": 2, "stack": 99, "value": 70, "glyph": "fur", "col": Color("e4f2ff")},
	"frost_core": {"name": "Frost core", "desc": "A fist of everlasting ice that hummed inside the yeti's chest.", "kind": "material", "rar": 3, "stack": 99, "value": 260, "glyph": "core", "col": Color("8fdcff")},
	# MX.2: what the new species leave
	"boar_hide": {"name": "Boar hide", "desc": "Thick bristly leather. Saddlers and armourers pay well for it.", "kind": "material", "rar": 0, "stack": 99, "value": 14, "glyph": "pelt", "col": Color("8a5a3a")},
	"boar_tusk": {"name": "Boar tusk", "desc": "A curved yellow tusk, still sharp. Carvers make knife grips of them.", "kind": "material", "rar": 1, "stack": 99, "value": 20, "glyph": "fang", "col": Color("e8d9b0")},
	"hob_badge": {"name": "Hobgoblin badge", "desc": "A crude iron badge of rank. The guild pays for proof that a leader is down.", "kind": "material", "rar": 1, "stack": 99, "value": 34, "glyph": "core", "col": Color("a8a0a0")},
	"orc_tusk": {"name": "Orc tusk", "desc": "A great tusk from an orc's jaw. A trophy, and hard as iron.", "kind": "material", "rar": 1, "stack": 99, "value": 45, "glyph": "fang", "col": Color("d8cf9a")},
	"orc_hide": {"name": "Orc hide", "desc": "Grey-green skin, tough enough to turn a blade.", "kind": "material", "rar": 1, "stack": 99, "value": 38, "glyph": "pelt", "col": Color("7a8a6a")},
	"giant_horn": {"name": "Giant's horn", "desc": "A horn as long as your arm, broken off the Hill Giant.", "kind": "material", "rar": 2, "stack": 99, "value": 150, "glyph": "fang", "col": Color("b8a060")},
	"giant_eye": {"name": "Giant's eye", "desc": "A great dark orb that still seems to watch. Alchemists would give much for it.", "kind": "material", "rar": 3, "stack": 99, "value": 400, "glyph": "core", "col": Color("6a4ac0")},
	"stone_small": {"name": "Small magic stone", "desc": "A chip of crystallised mana. Weak monsters carry them.", "kind": "material", "rar": 0, "stack": 99, "value": 10, "glyph": "gem", "gs": 0.62, "col": Color("7aa6ff")},
	"stone_medium": {"name": "Medium magic stone", "desc": "A clear stone full of mana. Mages use these to power spells.", "kind": "material", "rar": 1, "stack": 99, "value": 35, "glyph": "gem", "gs": 0.8, "col": Color("8f7cff")},
	"stone_large": {"name": "Large magic stone", "desc": "A heavy stone that glows with deep mana. Strong monsters carry them.", "kind": "material", "rar": 2, "stack": 99, "value": 120, "glyph": "gem", "gs": 1.0, "col": Color("d07cff")},
	"potion_hp": {"name": "Healing potion", "desc": "A red tonic that closes wounds quickly.", "kind": "consumable", "rar": 0, "stack": 20, "value": 25, "glyph": "potion", "col": Color("e8454f"),
		"use": {"hp_pct": 0.4}, "effect": "Restores 40% of your max HP."},
	"potion_mp": {"name": "Mana potion", "desc": "A blue draught that clears the head and refills the mana.", "kind": "consumable", "rar": 0, "stack": 20, "value": 30, "glyph": "potion", "col": Color("4a8cf0"),
		"use": {"mp_pct": 0.4}, "effect": "Restores 40% of your max MP."},
	"healing_herb": {"name": "Healing herb", "desc": "A soft green herb that grows at the meadow's edge. Chewed raw, it eases a wound a little.", "kind": "consumable", "rar": 0, "stack": 20, "value": 8, "glyph": "leaf", "col": Color("5fae4e"),
		"use": {"hp_pct": 0.1}, "effect": "Restores 10% of your max HP."},
	"jerky": {"name": "Dried meat", "desc": "Salted, chewy and filling. A good snack on the road.", "kind": "consumable", "rar": 0, "stack": 20, "value": 6, "glyph": "meat", "col": Color("c0603c"),
		"use": {"hp_pct": 0.15, "sp": 40.0}, "effect": "Restores 15% of your max HP and 40 stamina."},
	# M4.7a: Lina's letter. A key item (not sold or thrown away); "read": the words the bag's Read button shows
	"love_letter": {"name": "Sealed letter", "desc": "Lina's letter, for Tomas at Ironhand Smithy. The wax seal is a little loose.", "kind": "key", "rar": 0, "stack": 1, "value": 0,
		"glyph": "letter", "col": Color("efe3c4"), "read": [
			"Tomas, meet me at The Sleeping Slime on the eighth evening, for the cook's new dish, the one he calls hamburg.",
			"He says a traveller from very far away taught it to him. Don't let your master keep you late. - L."]},
	# M4.7b: The Weeping Well
	"holy_water": {"name": "Holy water", "desc": "Blessed by Father Anselm. Take it to Mira at the old well.", "kind": "key", "rar": 1, "stack": 1, "value": 0,
		"glyph": "potion", "col": Color("9fd4ff")},
	"lost_locket": {"name": "Lost locket", "desc": "A little locket on a faded ribbon, found in the reeds by the river. It is Mira's.", "kind": "key", "rar": 1, "stack": 1, "value": 0,
		"glyph": "amulet", "col": Color("d9c9a0")},
	# M4.8a: Corwin's sword while its fate is undecided (a key item: not sold or thrown away); "keep" turns it into the gear notched_blade
	"notched_relic": {"name": "Notched blade", "desc": "An old sword with a notch in its edge, taken back from the goblins' trophy rack. Corwin will want to see it.", "kind": "key", "rar": 1, "stack": 1, "value": 0,
		"glyph": "sword", "col": Color("c8d4e8")},
	# M4.8b: the lead the cairn gives when you follow the pilgrim's charm; kept for a later chain
	"black_letter": {"name": "Black-sealed letter", "desc": "A letter found under a cairn, sealed in black wax. Unsigned.", "kind": "key", "rar": 2, "stack": 1, "value": 0,
		"glyph": "letter", "col": Color("9a86b8"), "head": "A black-sealed letter", "read": [
			"'The pilgrims' road will do. Those who sleep poorly are the easiest to wake.'",
			"'Send the girl with the charm to the cairn. When I have enough of them, the church will not be able to lay them down again.'"]},
}

static func has(id: String) -> bool:
	return DB.has(id) or Gear.has(id)

static func info(id: String) -> Dictionary:
	if DB.has(id):
		return DB[id]
	return Gear.info(id)

static func item_name(id: String) -> String:
	return str(info(id).get("name", id))

static func stack(id: String) -> int:
	return int(info(id).get("stack", 99))

static func value(id: String) -> int:
	return int(info(id).get("value", 0))

static func kind(id: String) -> String:
	return str(info(id).get("kind", "material"))

static func is_gear(id: String) -> bool:
	return Gear.has(id)

static func rarity(id: String) -> int:
	return clampi(int(info(id).get("rar", 0)), 0, 3)

static func rarity_col(id: String) -> Color:
	return RARITY_COL[rarity(id)]

static func readable(id: String) -> bool:
	return DB.get(id, {}).has("read")

static func usable(id: String) -> bool:
	return DB.get(id, {}).has("use")

# the magic stone a monster of this level carries
static func stone_for(level: int) -> String:
	return "stone_small" if level <= 4 else ("stone_medium" if level <= 8 else "stone_large")

# sort order for lists: consumables first, then materials, key items last; then by rarity (best first) and name
static func less(a: String, b: String) -> bool:
	var ka := KINDS.find(kind(a))
	var kb := KINDS.find(kind(b))
	if ka != kb:
		return ka < kb
	if rarity(a) != rarity(b):
		return rarity(a) > rarity(b)
	return item_name(a) < item_name(b)

# ---------- use ----------

# "" when the item can be used right now, else why not ("Your HP is already full.")
static func can_use(id: String, player) -> String:
	var u: Dictionary = DB.get(id, {}).get("use", {})
	if u.is_empty():
		return "That cannot be used."
	if player.dead_t >= 0.0:
		return "You cannot use that now."
	var st = player.stats
	var wanted := false
	if u.has("hp_pct") and st.hp < st.max_hp() - 0.5:
		wanted = true
	if u.has("mp_pct") and st.mp < st.max_mp() - 0.5:
		wanted = true
	if u.has("sp") and st.sp < st.max_sp() - 0.5:
		wanted = true
	if wanted:
		return ""
	if u.has("hp_pct") and u.has("sp"):
		return "You are not hungry or hurt."
	return "Your HP is already full." if u.has("hp_pct") else "Your MP is already full."

# the effect itself (the caller has checked can_use and takes the item away); returns a short text for the popup
static func apply(id: String, player) -> String:
	var u: Dictionary = DB.get(id, {}).get("use", {})
	var st = player.stats
	var parts: Array = []
	if u.has("hp_pct"):
		var h: float = minf(st.max_hp() - st.hp, round(st.max_hp() * float(u.hp_pct)))
		st.hp += h
		if h > 0.0:
			parts.append("+%d HP" % int(h))
	if u.has("mp_pct"):
		var m: float = minf(st.max_mp() - st.mp, round(st.max_mp() * float(u.mp_pct)))
		st.mp += m
		if m > 0.0:
			parts.append("+%d MP" % int(m))
	if u.has("sp"):
		var s: float = minf(st.max_sp() - st.sp, float(u.sp))
		st.sp += s
		if s > 0.0:
			parts.append("+%d SP" % int(s))
	return "  ".join(parts)

# ---------- icons ----------
# Drawn in a square of `size` pixels centred on `at`, on any CanvasItem (the bag window, the HUD).

const OUT := Color(0.04, 0.03, 0.06, 0.9)

static func _poly(c: CanvasItem, pts: Array, at: Vector2, h: float, col: Color, line := 0.06) -> void:
	var p := PackedVector2Array()
	for q in pts:
		p.append(at + (q as Vector2) * h)
	c.draw_colored_polygon(p, col)
	p.append(p[0])
	c.draw_polyline(p, OUT, maxf(line * h, 1.2), true)

static func _circ(c: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	c.draw_circle(at, r + maxf(r * 0.1, 1.0), OUT)
	c.draw_circle(at, r, col)

static func draw_icon(c: CanvasItem, id: String, at: Vector2, size: float, alpha := 1.0) -> void:
	if Gear.has(id):
		Gear.draw_icon(c, id, at, size, alpha)
		return
	var d: Dictionary = DB.get(id, {})
	if d.is_empty():
		return
	var col: Color = d.col
	col.a = alpha
	var h := size * 0.46
	var lite := col.lightened(0.4)
	var dark := col.darkened(0.35)
	lite.a = alpha
	dark.a = alpha
	match str(d.glyph):
		"letter":
			var env := [Vector2(-0.95, -0.6), Vector2(0.95, -0.6), Vector2(0.95, 0.65), Vector2(-0.95, 0.65)]
			_poly(c, env, at, h, col)
			c.draw_line(at + Vector2(-0.95, -0.6) * h, at + Vector2(0.0, 0.12) * h, dark, maxf(h * 0.08, 1.0), true)
			c.draw_line(at + Vector2(0.95, -0.6) * h, at + Vector2(0.0, 0.12) * h, dark, maxf(h * 0.08, 1.0), true)
			c.draw_circle(at + Vector2(0.0, 0.14) * h, h * 0.2, Color(0.78, 0.18, 0.2, alpha))
		"blob":
			_poly(c, [Vector2(0, -1), Vector2(0.3, -0.5), Vector2(0.78, -0.05), Vector2(0.85, 0.45), Vector2(0.5, 0.88), Vector2(-0.5, 0.88), Vector2(-0.85, 0.45), Vector2(-0.78, -0.05), Vector2(-0.3, -0.5)], at, h, col)
			c.draw_circle(at + Vector2(-0.3, 0.1) * h, h * 0.16, lite)
			c.draw_circle(at + Vector2(0.18, 0.42) * h, h * 0.08, lite)
		"core":
			_circ(c, at, h * 0.82, col)
			c.draw_arc(at, h * 0.5, 0.0, TAU, 20, dark, maxf(h * 0.12, 1.2), true)
			c.draw_circle(at + Vector2(-0.28, -0.3) * h, h * 0.2, lite)
		"pelt":
			_poly(c, [Vector2(-0.8, -0.6), Vector2(-0.3, -0.72), Vector2(0.3, -0.72), Vector2(0.8, -0.6), Vector2(0.62, -0.15), Vector2(0.88, 0.3), Vector2(0.5, 0.78), Vector2(0.15, 0.55), Vector2(-0.15, 0.8), Vector2(-0.55, 0.72), Vector2(-0.88, 0.3), Vector2(-0.62, -0.15)], at, h, col)
			for k in 3:
				c.draw_line(at + Vector2(-0.35 + k * 0.35, -0.4) * h, at + Vector2(-0.4 + k * 0.35, 0.25) * h, dark, maxf(h * 0.07, 1.0), true)
		"fang":
			_poly(c, [Vector2(-0.5, -0.9), Vector2(0.5, -0.9), Vector2(0.38, -0.2), Vector2(0.08, 0.95), Vector2(-0.32, -0.2)], at, h, col)
			c.draw_line(at + Vector2(-0.12, -0.7) * h, at + Vector2(0.0, 0.2) * h, dark, maxf(h * 0.07, 1.0), true)
		"ear":
			_poly(c, [Vector2(-0.8, 0.25), Vector2(-0.25, -0.3), Vector2(0.95, -0.8), Vector2(0.55, 0.15), Vector2(0.15, 0.75), Vector2(-0.45, 0.72)], at, h, col)
			_poly(c, [Vector2(-0.35, 0.2), Vector2(0.1, -0.1), Vector2(0.55, -0.45), Vector2(0.25, 0.2), Vector2(-0.05, 0.5)], at, h, dark, 0.0)
		"scrap":
			_poly(c, [Vector2(-0.92, 0.4), Vector2(-0.5, 0.62), Vector2(0.75, -0.4), Vector2(0.92, -0.85), Vector2(0.35, -0.8), Vector2(-0.75, 0.05)], at, h, col)
			c.draw_line(at + Vector2(-0.3, 0.1) * h, at + Vector2(0.45, -0.5) * h, dark, maxf(h * 0.07, 1.0), true)
			c.draw_circle(at + Vector2(0.15, 0.15) * h, h * 0.1, Color(0.75, 0.75, 0.8, alpha))
		"blade":
			_poly(c, [Vector2(0.05, 0.1), Vector2(0.35, 0.4), Vector2(0.95, -0.85), Vector2(0.8, -0.95), Vector2(-0.4, -0.2)], at, h, col)           # a short chipped knife: the blade...
			c.draw_line(at + Vector2(0.45, -0.45) * h, at + Vector2(0.15, 0.05) * h, dark, maxf(h * 0.06, 1.0), true)
			c.draw_circle(at + Vector2(0.55, -0.55) * h, h * 0.09, Color(0.72, 0.42, 0.26, alpha))                                                   # rust
			c.draw_line(at + Vector2(-0.12, 0.38) * h, at + Vector2(0.5, 0.0) * h, OUT, h * 0.2, true)                                              # ...the guard...
			c.draw_line(at + Vector2(-0.1, 0.36) * h, at + Vector2(0.48, 0.02) * h, Color(0.55, 0.38, 0.22, alpha), h * 0.12, true)
			c.draw_line(at + Vector2(-0.1, 0.36) * h, at + Vector2(-0.75, 0.85) * h, OUT, h * 0.3, true)                                            # ...and the grip
			c.draw_line(at + Vector2(-0.1, 0.36) * h, at + Vector2(-0.75, 0.85) * h, Color(0.45, 0.3, 0.2, alpha), h * 0.2, true)
		"bone":
			var a := at + Vector2(-0.62, 0.62) * h
			var b := at + Vector2(0.62, -0.62) * h
			c.draw_line(a, b, OUT, h * 0.34, true)
			c.draw_line(a, b, col, h * 0.22, true)
			for e in [a, b]:
				for s in [Vector2(0.17, 0.17), Vector2(-0.17, -0.17)]:      # the two knobs at each end, across the shaft
					_circ(c, e + s * h, h * 0.2, col)
		"skull":
			_circ(c, at + Vector2(0, -0.12) * h, h * 0.68, col)
			_poly(c, [Vector2(-0.38, 0.25), Vector2(0.38, 0.25), Vector2(0.32, 0.82), Vector2(-0.32, 0.82)], at, h, col)
			c.draw_circle(at + Vector2(-0.26, -0.15) * h, h * 0.17, OUT)
			c.draw_circle(at + Vector2(0.26, -0.15) * h, h * 0.17, OUT)
			c.draw_line(at + Vector2(-0.12, 0.45) * h, at + Vector2(-0.12, 0.8) * h, dark, maxf(h * 0.06, 1.0))
			c.draw_line(at + Vector2(0.12, 0.45) * h, at + Vector2(0.12, 0.8) * h, dark, maxf(h * 0.06, 1.0))
		"wing":
			_poly(c, [Vector2(-0.95, -0.55), Vector2(-0.5, -0.2), Vector2(-0.38, -0.85), Vector2(0.0, -0.25), Vector2(0.38, -0.85), Vector2(0.5, -0.2), Vector2(0.95, -0.55), Vector2(0.62, 0.65), Vector2(0.0, 0.32), Vector2(-0.62, 0.65)], at, h, col)
			c.draw_line(at + Vector2(0, -0.2) * h, at + Vector2(0, 0.3) * h, dark, maxf(h * 0.07, 1.0))
		"fur":
			_poly(c, [Vector2(-0.85, 0.85), Vector2(-0.75, -0.2), Vector2(-0.42, 0.3), Vector2(-0.32, -0.85), Vector2(0.0, 0.1), Vector2(0.3, -0.92), Vector2(0.46, 0.2), Vector2(0.85, -0.35), Vector2(0.78, 0.85)], at, h, col)
			c.draw_line(at + Vector2(-0.3, 0.6) * h, at + Vector2(-0.28, -0.2) * h, dark, maxf(h * 0.06, 1.0), true)
			c.draw_line(at + Vector2(0.3, 0.6) * h, at + Vector2(0.3, -0.1) * h, dark, maxf(h * 0.06, 1.0), true)
		"gem":
			var g: float = float(d.get("gs", 1.0))
			var pts: Array = [Vector2(0, -0.92), Vector2(0.68, -0.32), Vector2(0.68, 0.32), Vector2(0, 0.92), Vector2(-0.68, 0.32), Vector2(-0.68, -0.32)]
			var sc: Array = []
			for q in pts:
				sc.append((q as Vector2) * g)
			_poly(c, sc, at, h, col)
			c.draw_line(at + Vector2(-0.68, -0.32) * g * h, at + Vector2(0.68, -0.32) * g * h, dark, maxf(h * 0.06, 1.0))
			c.draw_line(at + Vector2(0, -0.92) * g * h, at + Vector2(-0.2, -0.32) * g * h, lite, maxf(h * 0.07, 1.0))
			c.draw_line(at + Vector2(-0.2, -0.32) * g * h, at + Vector2(0, 0.92) * g * h, dark, maxf(h * 0.05, 1.0))
			c.draw_line(at + Vector2(0.2, -0.32) * g * h, at + Vector2(0, 0.92) * g * h, dark, maxf(h * 0.05, 1.0))
			c.draw_circle(at + Vector2(-0.34, -0.55) * g * h, h * 0.07 * g, lite)
		"potion":
			var glass := Color(0.82, 0.9, 1.0, 0.85 * alpha)
			_poly(c, [Vector2(-0.2, -0.95), Vector2(0.2, -0.95), Vector2(0.2, -0.4), Vector2(-0.2, -0.4)], at, h, Color(0.7, 0.5, 0.3, alpha))
			_circ(c, at + Vector2(0, 0.28) * h, h * 0.66, glass)
			c.draw_circle(at + Vector2(0, 0.34) * h, h * 0.52, col)
			c.draw_circle(at + Vector2(-0.2, 0.14) * h, h * 0.12, lite)
			_poly(c, [Vector2(-0.3, -0.68), Vector2(0.3, -0.68), Vector2(0.3, -0.5), Vector2(-0.3, -0.5)], at, h, Color(0.82, 0.9, 1.0, 0.9 * alpha))
		"leaf":
			c.draw_line(at + Vector2(0.0, 0.95) * h, at + Vector2(0.05, 0.1) * h, OUT, h * 0.22, true)
			c.draw_line(at + Vector2(0.0, 0.95) * h, at + Vector2(0.05, 0.1) * h, dark, h * 0.11, true)
			_poly(c, [Vector2(0.05, -0.95), Vector2(0.62, -0.5), Vector2(0.7, 0.05), Vector2(0.05, 0.25), Vector2(-0.55, 0.0), Vector2(-0.6, -0.5)], at, h, col)
			c.draw_line(at + Vector2(0.05, -0.8) * h, at + Vector2(0.05, 0.2) * h, dark, maxf(h * 0.07, 1.0), true)
			c.draw_circle(at + Vector2(-0.3, -0.4) * h, h * 0.1, lite)
		"meat":
			c.draw_line(at + Vector2(0.1, 0.1) * h, at + Vector2(0.78, 0.78) * h, OUT, h * 0.32, true)
			c.draw_line(at + Vector2(0.1, 0.1) * h, at + Vector2(0.78, 0.78) * h, Color(0.93, 0.88, 0.75, alpha), h * 0.2, true)
			_circ(c, at + Vector2(0.86, 0.62) * h, h * 0.16, Color(0.93, 0.88, 0.75, alpha))
			_circ(c, at + Vector2(0.62, 0.86) * h, h * 0.16, Color(0.93, 0.88, 0.75, alpha))
			_circ(c, at + Vector2(-0.22, -0.22) * h, h * 0.66, col)
			c.draw_circle(at + Vector2(-0.4, -0.42) * h, h * 0.16, lite)
		_:
			_circ(c, at, h * 0.6, col)
