extends RefCounted
# Gear as data: weapons, shields, armour, cloaks and accessories. Items.info / has / name / stack... look here too (items.gd), so gear
# lives in the bag and the Item Box like everything else, one piece per slot (it never stacks). A piece is the same as any other piece
# with its id: no random stats. Fields: name, desc, slot (main, off, head, body, hands, feet, cloak, acc), wk (weapon kind, as in
# classes.gd: a class's `weapons` list), wt (armour weight: cloth, light, medium, heavy), two (takes both hands), hand ("L": a bow is
# held in the left hand), model (assets/weapons), lv (level needed, a hard limit), rar, value, stats, glyph (drawn icon) and col.
# stats: atk (physical attack), matk, def (physical defence), mdef, hp, mp, crit (a fraction: 0.02 = +2%).
# The class starter weapons carry no stats (the same damage as before gear existed); better pieces come from drops (loot.gd).
# The rules of wearing are in equipment.gd; the panel is in bagview.gd.
# A piece the smith has raised carries its level in its id: "steel_sword+2" (+1 to +5; the plain id is +0). info() builds it from the
# base piece (name, stats and value change, everything else is the base's), so bags, worn gear, buy back and saves need no new format.
# all_ids(), pool() and every list of gear give base pieces only. The numbers are in upgrades.gd.

const Classes := preload("res://scripts/classes.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const BUY_MULT := 3                      # a piece costs this many times its value in a shop (shops.gd GEAR_BUY is this)

const SLOTS := ["main", "off", "head", "body", "hands", "feet", "cloak", "acc1", "acc2"]
const SLOT_NAMES := {"main": "Main hand", "off": "Off hand", "head": "Head", "body": "Body", "hands": "Hands", "feet": "Feet", "cloak": "Cloak", "acc1": "Accessory", "acc2": "Accessory"}
const ARMOUR_SLOTS := ["head", "body", "hands", "feet"]
const STATS := ["atk", "matk", "def", "mdef", "hp", "mp", "crit", "int", "dex", "mnd"]
const STAT_NAMES := {"atk": "Attack", "matk": "Magic", "def": "Defence", "mdef": "Magic defence", "hp": "HP", "mp": "MP", "crit": "Crit chance", "int": "INT", "dex": "DEX", "mnd": "MND"}
const KIND_NAMES := {"sword": "Sword", "greatsword": "Greatsword", "axe": "Axe", "battleaxe": "Battle axe", "mace": "Mace", "shield": "Shield",
	"dagger": "Dagger", "whip": "Whip", "bow": "Bow", "shortbow": "Shortbow", "staff": "Staff", "wand": "Wand", "tome": "Tome", "gauntlets": "Fist wraps"}
const WEIGHT_NAMES := {"cloth": "Cloth", "light": "Light armour", "medium": "Medium armour", "heavy": "Heavy armour"}
const WEIGHT_TXT := {"cloth": "cloth", "light": "light armour", "medium": "medium armour", "heavy": "heavy armour"}

# the class's starter item for each weapon kind (classes.gd `starter`); the Wanderer's is its own
const KIND_START := {"sword": "iron_sword", "greatsword": "claymore", "staff": "oak_staff", "bow": "wooden_bow", "mace": "wooden_mace", "buckler": "wooden_buckler",
	"shield": "heater_shield", "dagger": "iron_dagger", "dual_daggers": "iron_dagger", "whip": "tamer_whip", "tome": "apprentice_tome", "shortbow": "shortbow",
	"gauntlets": "cloth_wraps"}
const WANDERER_SWORD := "wanderer_sword"
# the guild's gift with the first class: a full tier-1 set (cloth or light) matched to the class
const GIFT := {"swordsman": "light", "mage": "cloth", "archer": "light", "acolyte": "cloth", "thief": "light", "tamer": "light"}

# which sets show on the character (armour.gd has the models): set name -> [look set, tier]. Sets not listed here wear nothing visible yet.
# A new set = its models in godot/models/armour_<look>.glb (tools/blender/make_armour.py), a line in armour.gd's SETS, and a line here.
const LOOKS := {"Linen": ["linen", 1], "Silk": ["linen", 2], "Hide": ["hide", 1], "Studded": ["hide", 2], "Chain": ["chain", 1], "Scale": ["chain", 2], "Iron": ["plate", 1], "Steel": ["plate", 2]}

const OUT := Color(0.04, 0.03, 0.06, 0.9)
const IRON := Color(0.74, 0.78, 0.85)
const STEEL := Color(0.84, 0.9, 0.98)
const GOLD := Color(0.96, 0.8, 0.35)
const WOOD := Color(0.66, 0.47, 0.28)
const ARCANE := Color(0.62, 0.52, 0.96)

static var DB := {}
static var order: Array = []
static var RAISED := {}                  # id with a "+N" -> its info, built when first asked for

static func _db() -> Dictionary:
	if DB.is_empty():
		_build()
	return DB

# ---------- the data ----------

# a weapon, shield or off-hand piece; `o` adds fields (two, hand, tags...)
static func _w(id: String, nm: String, slot: String, wk: String, model: String, lvl: int, rar: int, st: Dictionary, glyph: String, col: Color, desc: String, o := {}) -> void:
	var d := {"name": nm, "desc": desc, "slot": slot, "wk": wk, "model": model, "lv": lvl, "rar": rar, "stats": st, "glyph": glyph, "col": col, "tags": ["weapon", wk]}
	for k in o:
		d[k] = o[k]
	_add(id, d)

static func _add(id: String, d: Dictionary) -> void:
	d["kind"] = "gear"
	d["stack"] = 1
	if not d.has("value"):
		d["value"] = int(round(4.0 + pow(float(d.lv), 1.6) * 3.0 * (1.0 + float(d.rar) * 0.7)))
	DB[id] = d
	order.append(id)

static func _build() -> void:
	# ---- swords ----
	_w("wanderer_sword", "Traveller's sword", "main", "sword", "sword_2", 1, 0, {}, "sword", IRON, "The plain blade you woke up with. It has seen little use.", {"start": true, "wanderer": true})
	_w("training_sword", "Training sword", "main", "sword", "sword", 1, 0, {"atk": 3}, "sword", IRON, "A dulled sword for practice. Anyone can hold one.")
	_w("iron_sword", "Iron sword", "main", "sword", "sword", 1, 0, {}, "sword", IRON, "A plain iron sword, standard issue for new swordsmen.", {"start": true})
	_w("steel_sword", "Steel sword", "main", "sword", "sword_2", 4, 1, {"atk": 12}, "sword", STEEL, "A well-balanced steel blade with a keen edge.")
	_w("knight_sword", "Knight's sword", "main", "sword", "sword_big", 9, 2, {"atk": 24}, "sword", Color(0.7, 0.82, 1.0), "A broad blade carried by knights of the old order.")
	_w("gilded_sword", "Gilded sword", "main", "sword", "sword_golden", 14, 3, {"atk": 36}, "sword", GOLD, "A golden sword that never seems to dull.")
	# ---- two-handed ----
	_w("claymore", "Claymore", "main", "greatsword", "claymore", 1, 0, {}, "greatsword", IRON, "A huge two-handed blade. It takes both hands.", {"start": true, "two": true})
	_w("war_claymore", "War claymore", "main", "greatsword", "claymore", 9, 2, {"atk": 30}, "greatsword", STEEL, "A heavy war blade that cleaves through armour. It takes both hands.", {"two": true})
	_w("hand_axe", "Hand axe", "main", "axe", "axe_small", 3, 1, {"atk": 8}, "axe", IRON, "A short axe for chopping wood and things that move.")
	_w("woodsman_axe", "Woodsman's axe", "main", "axe", "axe", 8, 1, {"atk": 20}, "axe", STEEL, "A broad felling axe with a long haft.")
	_w("double_axe", "Double-bit axe", "main", "battleaxe", "axe_double", 12, 2, {"atk": 38}, "baxe", STEEL, "A war axe with a blade on each side. It takes both hands.", {"two": true})
	# ---- maces ----
	_w("wooden_mace", "Wooden mace", "main", "mace", "hammer_small", 1, 0, {}, "mace", WOOD, "A knobbed wooden club that clerics start with.", {"start": true})
	_w("iron_mace", "Iron mace", "main", "mace", "hammer_small", 5, 1, {"atk": 9, "mp": 5}, "mace", IRON, "A flanged iron mace, blessed by a travelling priest.")
	_w("warhammer", "Warhammer", "main", "mace", "hammer_double", 10, 2, {"atk": 21, "mp": 10, "mdef": 2}, "hammer", STEEL, "A heavy hammer that rings like a bell when it lands.")
	# ---- daggers and the whip ----
	_w("iron_dagger", "Iron dagger", "main", "dagger", "dagger", 1, 0, {}, "dagger", IRON, "A plain iron knife. A dagger in each hand makes a pair.", {"start": true})
	_w("hunting_knife", "Hunting knife", "main", "dagger", "dagger", 1, 0, {"atk": 3}, "dagger", IRON, "A short, sturdy knife for skinning and for trouble. Anyone can hold one.")
	_w("stiletto", "Stiletto", "main", "dagger", "dagger_2", 5, 1, {"atk": 8, "crit": 0.02}, "dagger", STEEL, "A thin blade that slips between ribs and plates.")
	_w("venom_fang", "Venom fang", "main", "dagger", "dagger_2", 11, 2, {"atk": 16, "crit": 0.04}, "dagger", Color(0.6, 0.95, 0.65), "A green-tinged dagger. Its edge never quite dries.")
	# a whip: model "whip" (the handle; the lash is drawn in code), `lash` and `handle` are the colours of the lash and the leather of the handle
	_w("tamer_whip", "Tamer's whip", "main", "whip", "whip", 1, 0, {}, "whip", WOOD, "A supple leather whip. The beasts know its crack.", {"start": true, "lash": Color(0.55, 0.36, 0.2), "handle": Color(0.42, 0.27, 0.15)})
	_w("thorn_whip", "Thorn whip", "main", "whip", "whip", 6, 1, {"atk": 7, "crit": 0.01}, "whip", Color(0.45, 0.6, 0.3), "A braided green lash set with thorns. It bites on the way back.", {"lash": Color(0.4, 0.55, 0.26), "handle": Color(0.3, 0.22, 0.13)})
	_w("stormlash", "Stormlash", "main", "whip", "whip", 11, 2, {"atk": 14, "crit": 0.02}, "whip", Color(0.55, 0.75, 1.0), "A blue-silver cord that cracks like thunder. The beasts do not wait to be told.", {"lash": Color(0.5, 0.72, 1.0), "handle": Color(0.2, 0.24, 0.36)})
	# ---- bows (both hands, held in the left) ----
	_w("wooden_bow", "Wooden bow", "main", "bow", "bow_wooden", 1, 0, {}, "bow", WOOD, "A simple bow of seasoned wood. It takes both hands.", {"start": true, "two": true, "hand": "L"})
	_w("yew_longbow", "Yew longbow", "main", "bow", "bow_wooden2", 5, 1, {"atk": 12}, "bow", Color(0.78, 0.6, 0.34), "A tall yew bow with a long, steady pull. It takes both hands.", {"two": true, "hand": "L"})
	_w("golden_bow", "Golden bow", "main", "bow", "bow_golden", 12, 3, {"atk": 30, "crit": 0.02}, "bow", GOLD, "A gilded bow strung with spun gold. It takes both hands.", {"two": true, "hand": "L"})
	_w("hunting_bow", "Hunting bow", "main", "bow", "bow_wooden", 1, 0, {"atk": 3}, "bow", WOOD, "A plain bow for hunting rabbits. Anyone can hold one. It takes both hands.", {"two": true, "hand": "L"})
	_w("shortbow", "Shortbow", "main", "shortbow", "bow_wooden2", 1, 0, {}, "shortbow", WOOD, "A short, quick bow for riders and rogues. It takes both hands.", {"start": true, "two": true, "hand": "L"})
	_w("gilded_shortbow", "Gilded shortbow", "main", "shortbow", "bow_golden", 10, 2, {"atk": 20, "crit": 0.02}, "shortbow", GOLD, "A short bow with golden limbs. It takes both hands.", {"two": true, "hand": "L"})
	# ---- casting ----
	_w("oak_staff", "Oak staff", "main", "staff", "staff", 1, 0, {}, "staff", WOOD, "A plain oak staff with a crystal in its head.", {"start": true})
	_w("sorcerer_staff", "Sorcerer's staff", "main", "staff", "staff", 6, 1, {"matk": 10, "mp": 10}, "staff", ARCANE, "A staff of dark wood that hums when spells are near.")
	_w("archmage_staff", "Archmage's staff", "main", "staff", "staff", 12, 3, {"matk": 20, "mp": 25}, "staff", Color(0.55, 0.9, 1.0), "A staff crowned with a star-bright gem.")
	_w("birch_wand", "Birch wand", "main", "wand", "wand", 3, 1, {"matk": 5}, "wand", Color(0.9, 0.84, 0.7), "A slim wand for quick, small spells.")
	_w("crystal_wand", "Crystal wand", "main", "wand", "wand", 9, 2, {"matk": 15, "crit": 0.02}, "wand", Color(0.6, 0.92, 1.0), "A wand tipped with a sliver of clear crystal.")
	_w("apprentice_tome", "Apprentice tome", "main", "tome", "spellbook", 1, 0, {}, "tome", Color(0.55, 0.4, 0.85), "A scuffed spellbook with a few good pages.", {"start": true})
	_w("grimoire", "Grimoire", "main", "tome", "spellbook", 6, 1, {"matk": 9, "mdef": 2}, "tome", Color(0.7, 0.35, 0.8), "A thick book of tested spells with a strap.")
	_w("arcane_codex", "Arcane codex", "main", "tome", "spellbook", 13, 3, {"matk": 18, "mdef": 5, "mp": 15}, "tome", Color(0.35, 0.6, 1.0), "A codex whose pages glow when opened.")
	# ---- fists ----
	_w("cloth_wraps", "Cloth wraps", "main", "gauntlets", "", 1, 0, {}, "wraps", Color(0.9, 0.86, 0.74), "Plain bandages round the knuckles.", {"start": true})
	_w("leather_wraps", "Leather wraps", "main", "gauntlets", "", 4, 1, {"atk": 9}, "wraps", Color(0.72, 0.5, 0.32), "Thick leather straps that spare the knuckles.")
	_w("iron_knuckles", "Iron knuckles", "main", "gauntlets", "", 9, 2, {"atk": 19, "crit": 0.02}, "wraps", IRON, "Wraps stitched with iron studs.")
	# ---- shields ----
	_w("wooden_buckler", "Wooden buckler", "off", "shield", "shield_round", 1, 0, {}, "shield_r", WOOD, "A small round shield of planks.", {"start": true})
	_w("heater_shield", "Heater shield", "off", "shield", "shield_heater", 1, 0, {}, "shield_h", IRON, "A plain heater shield, standard issue for guards.", {"start": true})
	_w("round_shield", "Iron round shield", "off", "shield", "shield_round_2", 5, 1, {"def": 3, "mdef": 1}, "shield_r", IRON, "A round shield rimmed with iron.")
	_w("reinforced_shield", "Reinforced heater", "off", "shield", "shield_heater_2", 9, 2, {"def": 3.5, "mdef": 2}, "shield_h", STEEL, "A heater shield with a steel face and a thick boss.")
	_w("celtic_shield", "Celtic shield", "off", "shield", "shield_celtic_golden", 14, 3, {"def": 5, "mdef": 4, "hp": 20}, "shield_r", GOLD, "A round shield worked with golden knotwork.")
	# ---- armour: four weights, two tiers (head, body, hands, feet) ----
	_armour("cloth", "Linen", 1, 0, Color(0.88, 0.84, 0.72), ["hood", "robe", "gloves", "sandals"], "Plain stitched cloth, soft and light. Mages and healers start in it.",
		[0.5, 1, 0, 0.5], [1, 2, 1, 1], {"mp": [0, 5, 0, 0]})
	_armour("cloth", "Silk", 5, 1, Color(0.7, 0.58, 0.95), ["hood", "robe", "gloves", "slippers"], "Fine silk woven with threads of mana.",
		[1, 2.5, 1, 1.5], [2, 4, 2, 2], {"mp": [5, 10, 2, 3], "matk": [1, 2, 1, 0], "hp": [3, 6, 2, 3]})
	_armour("light", "Hide", 1, 0, Color(0.7, 0.52, 0.34), ["cap", "jerkin", "gloves", "boots"], "Cured hide, supple enough to run in.",
		[0.5, 1.5, 0.5, 0.5], [0.5, 1, 0.5, 0.5], {})
	_armour("light", "Studded", 5, 1, Color(0.58, 0.42, 0.28), ["cap", "jerkin", "gloves", "boots"], "Leather riveted with small iron studs.",
		[1.5, 3, 1, 1.5], [1, 2, 1, 1], {"hp": [0, 5, 0, 5], "crit": [0, 0, 0.01, 0.01]})
	_armour("medium", "Chain", 1, 0, Color(0.7, 0.73, 0.8), ["coif", "hauberk", "gloves", "boots"], "Riveted rings of iron over a padded shirt.",
		[1, 2, 0.5, 1], [0.5, 1, 0.5, 0.5], {})
	_armour("medium", "Scale", 5, 1, Color(0.56, 0.68, 0.74), ["helm", "cuirass", "gauntlets", "greaves"], "Overlapping scales of hardened metal.",
		[2, 3.5, 1.5, 2], [1, 2, 1, 1], {"hp": [3, 5, 0, 3], "atk": [0, 0, 1, 0]})
	_armour("heavy", "Iron", 1, 0, Color(0.6, 0.64, 0.72), ["helm", "cuirass", "gauntlets", "greaves"], "Heavy iron plates. Slow to wear, hard to hurt.",
		[1, 2, 1, 1], [0.5, 0.5, 0, 0.5], {"hp": [0, 5, 0, 0]})
	_armour("heavy", "Steel", 5, 1, Color(0.8, 0.86, 0.95), ["greathelm", "plate", "gauntlets", "sabatons"], "Polished steel plate of a veteran's kit.",
		[2.5, 4.5, 1.5, 2.5], [1, 1.5, 0.5, 1], {"hp": [3, 6, 0, 3], "atk": [0, 0, 1, 0]})
	# ---- cloaks and accessories ----
	_add("traveller_cloak", {"name": "Traveller's cloak", "desc": "A hooded cloak that keeps off the rain.", "slot": "cloak", "lv": 2, "rar": 0, "stats": {"def": 0.5, "mdef": 1}, "glyph": "cloak", "col": Color(0.5, 0.62, 0.5), "tags": ["cloak"], "look": ["cloak", 1]})
	_add("wayfarer_cloak", {"name": "Wayfarer's cloak", "desc": "A thick wool cloak lined with fur.", "slot": "cloak", "lv": 8, "rar": 1, "stats": {"def": 1, "mdef": 2, "hp": 10}, "glyph": "cloak", "col": Color(0.55, 0.45, 0.35), "tags": ["cloak"], "look": ["cloak", 2]})
	_add("wind_mantle", {"name": "Wind mantle", "desc": "A light mantle that seems to move without a breeze.", "slot": "cloak", "lv": 13, "rar": 2, "stats": {"def": 2, "mdef": 4, "hp": 20, "crit": 0.01}, "glyph": "cloak", "col": Color(0.55, 0.85, 0.95), "tags": ["cloak"], "look": ["mantle", 1]})
	_add("might_ring", {"name": "Copper ring of Might", "desc": "A copper band that makes the fist tighter.", "slot": "acc", "lv": 3, "rar": 1, "stats": {"atk": 2}, "glyph": "ring", "col": Color(0.9, 0.45, 0.3), "tags": ["accessory"]})
	_add("moon_ring", {"name": "Moonstone ring", "desc": "A pale stone that holds a little moonlight.", "slot": "acc", "lv": 5, "rar": 1, "stats": {"matk": 3, "mp": 8}, "glyph": "ring", "col": Color(0.7, 0.8, 1.0), "tags": ["accessory"]})
	_add("vigor_ring", {"name": "Garnet ring of Vigor", "desc": "A dark red stone that is always warm.", "slot": "acc", "lv": 8, "rar": 1, "stats": {"mdef": 1, "hp": 25}, "glyph": "ring", "col": Color(0.85, 0.2, 0.3), "tags": ["accessory"]})
	_add("vanguard_signet", {"name": "Vanguard signet", "desc": "A signet ring worn by the first through the gate.", "slot": "acc", "lv": 11, "rar": 2, "stats": {"atk": 4, "crit": 0.01}, "glyph": "ring", "col": Color(1.0, 0.82, 0.3), "tags": ["accessory"]})
	_add("bone_charm", {"name": "Bone charm", "desc": "A tooth on a cord. Good luck, they say.", "slot": "acc", "lv": 4, "rar": 1, "stats": {"crit": 0.02}, "glyph": "amulet", "col": Color(0.94, 0.9, 0.78), "tags": ["accessory"]})
	_add("jade_amulet", {"name": "Jade amulet", "desc": "A cool green stone that calms the mind.", "slot": "acc", "lv": 8, "rar": 1, "stats": {"mdef": 3, "hp": 15}, "glyph": "amulet", "col": Color(0.4, 0.85, 0.6), "tags": ["accessory"]})
	_add("sun_pendant", {"name": "Sunstone pendant", "desc": "A warm stone that glows at noon.", "slot": "acc", "lv": 12, "rar": 2, "stats": {"matk": 4, "crit": 0.02, "mp": 12}, "glyph": "amulet", "col": Color(1.0, 0.7, 0.25), "tags": ["accessory"]})
	# M4.7b: Mira's keepsake, a quest reward only ("unique": never dropped or sold in a shop)
	_add("miras_locket", {"name": "Mira's locket", "desc": "A locket tied with a faded ribbon. Mira wanted someone to keep it.", "slot": "acc", "lv": 1, "rar": 2, "stats": {"mdef": 1, "mp": 10}, "glyph": "amulet", "col": Color(0.75, 0.85, 1.0), "tags": ["accessory"], "unique": true})
	# M4.8a: the class quests' keep and bargain rewards (unique too)
	_w("notched_blade", "Notched blade", "main", "sword", "sword", 10, 2, {"atk": 27, "crit": 0.02}, "sword", STEEL, "Corwin's old sword. The notch in its edge has a story.", {"unique": true})
	_add("talking_grimoire", {"name": "Talking grimoire", "desc": "A book that would not stay on its shelf. It has opinions.", "slot": "acc", "lv": 1, "rar": 2, "stats": {"int": 2, "mp": 10}, "glyph": "tome", "col": Color(0.7, 0.45, 0.95), "tags": ["accessory"], "unique": true})
	# M4.8b: the Archer's and Acolyte's keepsakes
	_add("barbed_quiver", {"name": "Barbed quiver", "desc": "A poacher's quiver of rare barbed arrows. They bite deeper and do not come out.", "slot": "acc", "lv": 1, "rar": 2, "stats": {"dex": 2, "crit": 0.03}, "glyph": "amulet", "col": Color(0.8, 0.45, 0.3), "tags": ["accessory"], "unique": true})
	_add("pilgrims_bell", {"name": "Pilgrim's bell", "desc": "A small bronze bell from the shrine road. Its note steadies the heart.", "slot": "acc", "lv": 1, "rar": 2, "stats": {"mnd": 2, "hp": 15}, "glyph": "amulet", "col": Color(0.95, 0.78, 0.35), "tags": ["accessory"], "unique": true})

# a four-piece armour set: names, then the defence, magic defence and extra stats of [head, body, hands, feet]
static func _armour(wt: String, set_name: String, lvl: int, rar: int, col: Color, pieces: Array, desc: String, def_: Array, mdef: Array, extra: Dictionary) -> void:
	var slots := ["head", "body", "hands", "feet"]
	var pn := {"hood": "Hood", "robe": "Robe", "gloves": "Gloves", "sandals": "Shoes", "slippers": "Slippers", "cap": "Cap", "jerkin": "Jerkin", "boots": "Boots", "coif": "Coif",
		"hauberk": "Hauberk", "helm": "Helm", "cuirass": "Cuirass", "gauntlets": "Gauntlets", "greaves": "Greaves", "greathelm": "Greathelm", "plate": "Plate", "sabatons": "Sabatons"}
	for i in 4:
		var st := {}
		if float(def_[i]) > 0.0:
			st["def"] = float(def_[i])
		if float(mdef[i]) > 0.0:
			st["mdef"] = float(mdef[i])
		for k in extra:
			if float(extra[k][i]) > 0.0:
				st[k] = float(extra[k][i])
		var id := "%s_%s_%s" % [set_name.to_lower(), pieces[i], wt]
		_add(id, {"name": "%s %s" % [set_name, str(pn[pieces[i]]).to_lower()], "desc": "%s Part of the %s set." % [desc, set_name], "slot": slots[i], "wt": wt, "lv": lvl, "rar": rar, "stats": st,
			"glyph": ["head", "body", "hands", "feet"][i], "col": col, "set": set_name, "tags": ["armour", wt]})
		if LOOKS.has(set_name):
			DB[id]["look"] = LOOKS[set_name]

# ---------- lookups (items.gd asks these for any id) ----------

# [base id, level] of an id: a raised piece is "<base>+<1 to 5>" in exactly that form; anything else is [id, 0]
static func _split(id: String) -> Array:
	var i := id.rfind("+")
	if i > 0 and id.length() - i == 2:
		var n := id.substr(i + 1)
		if n in ["1", "2", "3", "4", "5"]:
			return [id.substr(0, i), int(n)]
	return [id, 0]

# the plain id of a raised piece (an id that is not one comes back as it was)
static func base_id(id: String) -> String:
	return str(_split(id)[0])

# the level of a raised piece: 0 for a plain one
static func plus(id: String) -> int:
	return int(_split(id)[1])

static func with_plus(id: String, n: int) -> String:
	var b := base_id(id)
	return b if n <= 0 else "%s+%d" % [b, mini(n, Upgrades.MAX)]

# is this a plain piece that the smith can raise (not a starter piece)?
static func _raisable(base: String) -> bool:
	var d: Dictionary = _db().get(base, {})
	return not d.is_empty() and not d.get("start", false)

# can the smith raise this piece (plain or already raised)? not a starter piece, not an unknown id
static func can_raise(id: String) -> bool:
	return _raisable(base_id(id))

static func has(id: String) -> bool:
	if _db().has(id):
		return true
	var sp := _split(id)
	return int(sp[1]) > 0 and _raisable(str(sp[0]))

static func info(id: String) -> Dictionary:
	var d: Dictionary = _db().get(id, {})
	if not d.is_empty():
		return d
	if RAISED.has(id):
		return RAISED[id]
	var sp := _split(id)
	if int(sp[1]) > 0 and _raisable(str(sp[0])):
		var b: Dictionary = DB[sp[0]]
		var r := b.duplicate(true)
		r["name"] = "%s +%d" % [b.name, int(sp[1])]
		r["stats"] = Upgrades.stats(b.stats, int(sp[1]), str(b.slot))
		r["value"] = Upgrades.value(int(b.value), int(b.value) * BUY_MULT, int(sp[1]))
		r["plus"] = int(sp[1])
		r["base"] = str(sp[0])
		RAISED[id] = r
		return r
	return {}

static func all_ids() -> Array:
	_db()
	return order

static func name_of(id: String) -> String:
	return str(info(id).get("name", id))

static func slot_of(id: String) -> String:
	return str(info(id).get("slot", ""))

static func wkind(id: String) -> String:
	return str(info(id).get("wk", ""))

static func weight(id: String) -> String:
	return str(info(id).get("wt", ""))

static func lv(id: String) -> int:
	return int(info(id).get("lv", 1))

static func is_two(id: String) -> bool:
	return bool(info(id).get("two", false))

static func is_start(id: String) -> bool:
	return bool(info(id).get("start", false))

static func stats(id: String) -> Dictionary:
	return info(id).get("stats", {})

static func stat(id: String, key: String) -> float:
	return float(stats(id).get(key, 0.0))

# does this piece go in that slot? (accessories fit either accessory slot; a dagger fits the off hand too)
static func fits(id: String, slot: String) -> bool:
	var s := slot_of(id)
	if s == "acc":
		return slot == "acc1" or slot == "acc2"
	if s == slot:
		return true
	return slot == "off" and wkind(id) == "dagger" and s == "main"

# what the first line of a tooltip says under the name: "Sword  ·  Main hand"
static func type_text(id: String) -> String:
	var d := info(id)
	var s := str(d.get("slot", ""))
	if s == "main" or s == "off":
		var k: String = KIND_NAMES.get(d.get("wk", ""), "")
		var hands := "both hands" if is_two(id) else ("off hand" if s == "off" else "one hand")
		return "%s  ·  %s" % [k, hands]
	if s == "acc":
		return "Accessory"
	if d.has("wt"):
		return "%s  ·  %s" % [WEIGHT_NAMES[d.wt], str(SLOT_NAMES.get(s, s))]
	return str(SLOT_NAMES.get(s, s))

static func num(v: float) -> String:
	return "%d" % int(round(v)) if absf(v - round(v)) < 0.01 else "%.1f" % v

# "+12 Attack", "+2% Crit chance"
static func stat_text(key: String, v: float) -> String:
	var sign := "+" if v >= 0.0 else "-"
	if key == "crit":
		return "%s%s%% %s" % [sign, num(absf(v) * 100.0), STAT_NAMES[key]]
	return "%s%s %s" % [sign, num(absf(v)), STAT_NAMES[key]]

# a note on how this piece suits a class: [text, tone] with tone "ok", "warn" or "info"; [] when there is nothing to say
static func note(id: String, cls: String) -> Array:
	var d := info(id)
	if d.is_empty() or cls == "":
		return []
	var ci: Dictionary = Classes.info(cls)
	var cname: String = str(ci.get("name", cls))
	if d.slot == "main":
		if cls == "wanderer":
			return ["An Adventurer uses any weapon at 85% power, with no class arts.", "info"]
		if (ci.weapons as Array).has(d.wk):
			return ["Class weapon: full power, your arts work.", "ok"]
		return ["Not a %s weapon: it hits at 70%% power and your arts will not work." % cname, "warn"]
	if d.has("wt") and Classes.heavier(str(d.wt), str(ci.get("armour", "heavy"))):
		return ["Too heavy for a %s (up to %s): you move 10%% slower and tire faster." % [cname, WEIGHT_TXT[str(ci.get("armour", "heavy"))]], "warn"]
	if d.slot == "off" and cls != "wanderer" and d.wk == "shield" and not (ci.weapons as Array).has("shield"):
		return ["Not a %s's kind of shield, but it still guards." % cname, "info"]
	return []

# the pieces a monster may drop: tags (any of them), level window, never a starter piece
static func pool(tags: Array, level: int) -> Array:
	var out: Array = []
	for id in all_ids():
		var d: Dictionary = DB[id]
		if d.get("start", false) or d.get("unique", false) or int(d.lv) > level + 2 or int(d.lv) < level - 7:
			continue
		if tags.is_empty() or (d.tags as Array).any(func(t): return tags.has(t)):
			out.append(id)
	return out

# [main id, off id] for a class's starter weapons ("" for none)
static func starter(cls: String) -> Array:
	if cls == "" or cls == "wanderer":
		return [WANDERER_SWORD, ""]
	var st: Dictionary = Classes.info(cls).get("starter", {})
	var m: String = str(KIND_START.get(str(st.get("weapon", "sword")), ""))
	var o: String = str(KIND_START.get(str(st.get("offhand", "")), ""))
	if st.get("weapon", "") == "dual_daggers":
		o = "iron_dagger"
	if o != "" and (is_two(o) or slot_of(o) == "main" and wkind(o) != "dagger"):
		o = ""                                                   # a bow cannot go in the off hand (the Rogue's old shortbow)
	return [m, o]

# the tier-1 set of a weight, as [head, body, hands, feet] ids
static func set_ids(wt: String, lvl: int = 1) -> Array:
	var out: Array = []
	for slot in ARMOUR_SLOTS:
		for id in all_ids():
			var d: Dictionary = DB[id]
			if d.get("wt", "") == wt and d.slot == slot and int(d.lv) == lvl:
				out.append(id)
				break
	return out

# ---------- icons ----------

static func _poly(c: CanvasItem, pts: Array, at: Vector2, h: float, col: Color, rot := 0.0, line := 0.06) -> void:
	var p := PackedVector2Array()
	for q in pts:
		p.append(at + (q as Vector2).rotated(rot) * h)
	c.draw_colored_polygon(p, col)
	p.append(p[0])
	c.draw_polyline(p, OUT, maxf(line * h, 1.2), true)

static func _dot(c: CanvasItem, at: Vector2, h: float, v: Vector2, r: float, col: Color, rot := 0.0) -> void:
	var p := at + v.rotated(rot) * h
	c.draw_circle(p, r * h + maxf(r * h * 0.12, 1.0), OUT)
	c.draw_circle(p, r * h, col)

static func _ln(c: CanvasItem, at: Vector2, h: float, a: Vector2, b: Vector2, col: Color, w: float, rot := 0.0) -> void:
	c.draw_line(at + a.rotated(rot) * h, at + b.rotated(rot) * h, col, maxf(w * h, 1.0), true)

static func _rect(x0: float, y0: float, x1: float, y1: float) -> Array:
	return [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]

# `wt` varies the armour glyphs by weight
static func draw_glyph(c: CanvasItem, glyph: String, wt: String, col: Color, at: Vector2, size: float, alpha := 1.0) -> void:
	var h := size * 0.46
	col.a = alpha
	var lite := col.lightened(0.4)
	var dark := col.darkened(0.4)
	lite.a = alpha
	dark.a = alpha
	var wood := WOOD
	wood.a = alpha
	var gold := GOLD
	gold.a = alpha
	var leather := Color(0.45, 0.3, 0.2, alpha)
	var r := 0.785                                              # blades lean to the upper right
	match glyph:
		"sword":
			_poly(c, [Vector2(0, -1.0), Vector2(0.17, -0.78), Vector2(0.15, 0.2), Vector2(-0.15, 0.2), Vector2(-0.17, -0.78)], at, h, col, r)
			_ln(c, at, h, Vector2(0, -0.78), Vector2(0, 0.1), dark, 0.06, r)
			_poly(c, _rect(-0.45, 0.2, 0.45, 0.34), at, h, gold, r)
			_poly(c, _rect(-0.07, 0.34, 0.07, 0.78), at, h, leather, r, 0.0)
			_dot(c, at, h, Vector2(0, 0.86), 0.12, gold, r)
		"greatsword":
			_poly(c, [Vector2(0, -1.08), Vector2(0.25, -0.82), Vector2(0.21, 0.1), Vector2(-0.21, 0.1), Vector2(-0.25, -0.82)], at, h, col, r)
			_ln(c, at, h, Vector2(0, -0.85), Vector2(0, 0.0), dark, 0.07, r)
			_poly(c, _rect(-0.58, 0.1, 0.58, 0.24), at, h, gold, r)
			_poly(c, _rect(-0.08, 0.24, 0.08, 0.84), at, h, leather, r, 0.0)
			_dot(c, at, h, Vector2(0, 0.92), 0.13, gold, r)
		"dagger":
			_poly(c, [Vector2(0, -0.78), Vector2(0.14, -0.55), Vector2(0.12, 0.1), Vector2(-0.12, 0.1), Vector2(-0.14, -0.55)], at, h, col, r)
			_ln(c, at, h, Vector2(0, -0.55), Vector2(0, 0.05), dark, 0.05, r)
			_poly(c, _rect(-0.3, 0.1, 0.3, 0.22), at, h, gold, r)
			_poly(c, _rect(-0.06, 0.22, 0.06, 0.62), at, h, leather, r, 0.0)
			_dot(c, at, h, Vector2(0, 0.68), 0.09, gold, r)
		"axe", "baxe":
			_poly(c, _rect(-0.07, -0.95, 0.07, 0.95), at, h, wood, 0.5)
			_poly(c, [Vector2(0.07, -0.92), Vector2(0.78, -1.02), Vector2(0.95, -0.55), Vector2(0.78, -0.08), Vector2(0.07, -0.22)], at, h, col, 0.5)
			_ln(c, at, h, Vector2(0.78, -0.95), Vector2(0.88, -0.1), lite, 0.06, 0.5)
			if glyph == "baxe":
				_poly(c, [Vector2(-0.07, -0.92), Vector2(-0.78, -1.02), Vector2(-0.95, -0.55), Vector2(-0.78, -0.08), Vector2(-0.07, -0.22)], at, h, col, 0.5)
				_ln(c, at, h, Vector2(-0.78, -0.95), Vector2(-0.88, -0.1), lite, 0.06, 0.5)
		"mace":
			_poly(c, _rect(-0.07, -0.25, 0.07, 0.95), at, h, wood, 0.6)
			for k in 8:
				var a := k * TAU / 8.0
				var d := Vector2(cos(a), sin(a))
				_poly(c, [Vector2(0, -0.6) + d * 0.62, Vector2(0, -0.6) + d.rotated(0.4) * 0.34, Vector2(0, -0.6) + d.rotated(-0.4) * 0.34], at, h, dark, 0.6, 0.05)
			_dot(c, at, h, Vector2(0, -0.6).rotated(0.0), 0.38, col, 0.6)
			_dot(c, at, h, Vector2(-0.1, -0.7), 0.1, lite, 0.6)
		"hammer":
			_poly(c, _rect(-0.07, -0.4, 0.07, 0.95), at, h, wood, 0.6)
			_poly(c, _rect(-0.55, -1.0, 0.55, -0.4), at, h, col, 0.6)
			_ln(c, at, h, Vector2(-0.45, -0.9), Vector2(0.45, -0.9), lite, 0.07, 0.6)
			_poly(c, _rect(-0.55, -0.55, 0.55, -0.45), at, h, dark, 0.6, 0.04)
		"shield_h":
			_poly(c, [Vector2(-0.72, -0.88), Vector2(0.72, -0.88), Vector2(0.74, 0.08), Vector2(0, 1.0), Vector2(-0.74, 0.08)], at, h, col)
			_poly(c, [Vector2(-0.5, -0.68), Vector2(0.5, -0.68), Vector2(0.52, 0.02), Vector2(0, 0.74), Vector2(-0.52, 0.02)], at, h, dark, 0.0, 0.04)
			_ln(c, at, h, Vector2(0, -0.66), Vector2(0, 0.7), lite, 0.07)
			_ln(c, at, h, Vector2(-0.5, -0.2), Vector2(0.5, -0.2), lite, 0.07)
			_dot(c, at, h, Vector2(0, -0.2), 0.16, gold)
		"shield_r":
			_dot(c, at, h, Vector2.ZERO, 0.88, col)
			c.draw_arc(at, h * 0.62, 0.0, TAU, 28, dark, maxf(h * 0.12, 1.2), true)
			_dot(c, at, h, Vector2.ZERO, 0.24, gold)
			_dot(c, at, h, Vector2(-0.07, -0.08), 0.08, lite)
		"whip":                                               # the lash in the piece's colour, a braided handle with a pommel
			var pts := PackedVector2Array()
			for k in 16:
				var t := k / 15.0
				pts.append(at + Vector2(-0.3 + t * 1.2, 0.42 - t * 1.35 + sin(t * 8.0) * 0.2 * sin(t * PI)) * h)
			c.draw_polyline(pts, OUT, maxf(h * 0.2, 2.0), true)
			c.draw_polyline(pts, col, maxf(h * 0.12, 1.3), true)
			c.draw_polyline(pts.slice(11), lite, maxf(h * 0.07, 1.0), true)
			_ln(c, at, h, Vector2(-0.62, 0.84), Vector2(-0.28, 0.44), OUT, 0.3)
			_ln(c, at, h, Vector2(-0.62, 0.84), Vector2(-0.28, 0.44), leather, 0.2)
			_ln(c, at, h, Vector2(-0.5, 0.7), Vector2(-0.42, 0.6), dark, 0.22)
			_dot(c, at, h, Vector2(-0.7, 0.93), 0.13, gold)
		"bow", "shortbow":
			var s := 1.0 if glyph == "bow" else 0.78
			var limb := PackedVector2Array()
			for k in 13:
				var t := -1.0 + k / 6.0
				limb.append(at + Vector2(0.55 * (1.0 - t * t) - 0.35, t * 0.98 * s).rotated(0.25) * h)
			c.draw_polyline(limb, OUT, maxf(h * 0.24, 2.0), true)
			c.draw_polyline(limb, col, maxf(h * 0.14, 1.4), true)
			_ln(c, at, h, Vector2(-0.35, -0.98 * s), Vector2(-0.35, 0.98 * s), Color(0.95, 0.95, 0.9, alpha), 0.04, 0.25)
		"staff":
			_poly(c, _rect(-0.07, -0.55, 0.07, 0.95), at, h, wood, r)
			_ln(c, at, h, Vector2(-0.26, -0.82), Vector2(-0.1, -0.5), dark, 0.09, r)
			_ln(c, at, h, Vector2(0.26, -0.82), Vector2(0.1, -0.5), dark, 0.09, r)
			_dot(c, at, h, Vector2(0, -0.82), 0.27, Color(0.62, 0.85, 1.0, alpha), r)
			_dot(c, at, h, Vector2(-0.08, -0.9), 0.08, Color(1, 1, 1, alpha), r)
		"wand":
			_poly(c, _rect(-0.05, -0.45, 0.05, 0.9), at, h, wood, r)
			_poly(c, [Vector2(0, -1.0), Vector2(0.12, -0.7), Vector2(0.38, -0.65), Vector2(0.15, -0.5), Vector2(0.2, -0.22), Vector2(0, -0.4), Vector2(-0.2, -0.22), Vector2(-0.15, -0.5), Vector2(-0.38, -0.65), Vector2(-0.12, -0.7)], at, h, lite, r, 0.04)
		"tome":
			_poly(c, _rect(-0.62, -0.88, 0.58, 0.88), at, h, col)
			_poly(c, _rect(-0.62, -0.88, -0.42, 0.88), at, h, dark, 0.0, 0.04)
			_poly(c, _rect(0.58, -0.8, 0.68, 0.8), at, h, Color(0.95, 0.92, 0.82, alpha), 0.0, 0.04)
			_dot(c, at, h, Vector2(0.08, -0.05), 0.22, gold)
			_ln(c, at, h, Vector2(-0.2, 0.5), Vector2(0.36, 0.5), gold, 0.05)
			_ln(c, at, h, Vector2(-0.2, -0.6), Vector2(0.36, -0.6), gold, 0.05)
		"wraps":
			_poly(c, [Vector2(-0.55, -0.45), Vector2(0.55, -0.45), Vector2(0.65, 0.35), Vector2(0.5, 0.9), Vector2(-0.5, 0.9), Vector2(-0.65, 0.35)], at, h, col)
			for k in 4:
				_ln(c, at, h, Vector2(-0.6, -0.1 + k * 0.28), Vector2(0.6, 0.05 + k * 0.28), dark, 0.07)
			for k in 4:
				_dot(c, at, h, Vector2(-0.4 + k * 0.27, -0.55), 0.16, lite)
		"head":
			match wt:
				"cloth":
					_poly(c, [Vector2(0, -1.0), Vector2(0.55, -0.45), Vector2(0.72, 0.5), Vector2(0.4, 0.85), Vector2(-0.4, 0.85), Vector2(-0.72, 0.5), Vector2(-0.55, -0.45)], at, h, col)
					_poly(c, [Vector2(-0.3, -0.15), Vector2(0.3, -0.15), Vector2(0.34, 0.45), Vector2(0.0, 0.62), Vector2(-0.34, 0.45)], at, h, dark, 0.0, 0.04)
				"light":
					_poly(c, [Vector2(-0.72, 0.25), Vector2(-0.66, -0.35), Vector2(-0.3, -0.8), Vector2(0.3, -0.8), Vector2(0.66, -0.35), Vector2(0.72, 0.25)], at, h, col)
					_poly(c, _rect(-0.92, 0.25, 0.92, 0.5), at, h, dark)
					_ln(c, at, h, Vector2(-0.4, -0.55), Vector2(0.4, -0.55), lite, 0.07)
				"medium":
					_poly(c, [Vector2(-0.74, 0.75), Vector2(-0.74, -0.2), Vector2(-0.4, -0.8), Vector2(0.4, -0.8), Vector2(0.74, -0.2), Vector2(0.74, 0.75)], at, h, col)
					_poly(c, _rect(-0.14, -0.1, 0.14, 0.7), at, h, lite, 0.0, 0.04)
					_poly(c, [Vector2(-0.6, 0.0), Vector2(-0.18, 0.0), Vector2(-0.18, 0.45), Vector2(-0.6, 0.45)], at, h, dark, 0.0, 0.04)
					_poly(c, [Vector2(0.6, 0.0), Vector2(0.18, 0.0), Vector2(0.18, 0.45), Vector2(0.6, 0.45)], at, h, dark, 0.0, 0.04)
				_:
					_poly(c, [Vector2(0, -1.05), Vector2(0.18, -0.85), Vector2(0.06, -0.7), Vector2(-0.06, -0.7), Vector2(-0.18, -0.85)], at, h, Color(0.8, 0.25, 0.25, alpha))
					_poly(c, [Vector2(-0.64, -0.78), Vector2(0.64, -0.78), Vector2(0.72, 0.85), Vector2(-0.72, 0.85)], at, h, col)
					_poly(c, _rect(-0.52, -0.15, 0.52, 0.02), at, h, OUT, 0.0, 0.02)
					_ln(c, at, h, Vector2(0, 0.02), Vector2(0, 0.8), dark, 0.06)
					_ln(c, at, h, Vector2(-0.45, -0.62), Vector2(0.45, -0.62), lite, 0.07)
		"body":
			match wt:
				"cloth":
					_poly(c, [Vector2(-0.36, -0.92), Vector2(-0.12, -0.92), Vector2(0, -0.7), Vector2(0.12, -0.92), Vector2(0.36, -0.92), Vector2(0.85, -0.3), Vector2(0.72, 0.95), Vector2(-0.72, 0.95), Vector2(-0.85, -0.3)], at, h, col)
					_poly(c, _rect(-0.62, 0.05, 0.62, 0.2), at, h, dark, 0.0, 0.04)
					_ln(c, at, h, Vector2(0, 0.2), Vector2(0, 0.9), dark, 0.05)
				"light":
					_poly(c, [Vector2(-0.52, -0.92), Vector2(-0.2, -0.92), Vector2(0, -0.55), Vector2(0.2, -0.92), Vector2(0.52, -0.92), Vector2(0.8, -0.3), Vector2(0.6, 0.85), Vector2(-0.6, 0.85), Vector2(-0.8, -0.3)], at, h, col)
					for k in 4:
						_ln(c, at, h, Vector2(-0.3, -0.2 + k * 0.28), Vector2(0.3, -0.2 + k * 0.28), dark, 0.05)
					_ln(c, at, h, Vector2(0, -0.5), Vector2(0, 0.8), dark, 0.05)
				"medium":
					_poly(c, [Vector2(-0.5, -0.92), Vector2(0.5, -0.92), Vector2(0.95, -0.5), Vector2(0.85, -0.1), Vector2(0.62, -0.2), Vector2(0.62, 0.9), Vector2(-0.62, 0.9), Vector2(-0.62, -0.2), Vector2(-0.85, -0.1), Vector2(-0.95, -0.5)], at, h, col)
					for k in 3:
						for j in 4:
							_dot(c, at, h, Vector2(-0.36 + j * 0.24, -0.3 + k * 0.3), 0.06, lite)
				_:
					_poly(c, [Vector2(-0.58, -0.82), Vector2(0.58, -0.82), Vector2(0.64, 0.3), Vector2(0.38, 0.92), Vector2(-0.38, 0.92), Vector2(-0.64, 0.3)], at, h, col)
					_dot(c, at, h, Vector2(-0.78, -0.72), 0.3, col)
					_dot(c, at, h, Vector2(0.78, -0.72), 0.3, col)
					_ln(c, at, h, Vector2(0, -0.78), Vector2(0, 0.85), dark, 0.07)
					_ln(c, at, h, Vector2(-0.5, -0.2), Vector2(0.5, -0.2), lite, 0.07)
					_ln(c, at, h, Vector2(-0.45, 0.4), Vector2(0.45, 0.4), dark, 0.06)
		"hands":
			var heavy := wt == "heavy" or wt == "medium"
			_poly(c, _rect(-0.45, -0.1, 0.45, 0.55), at, h, col)
			for k in 4:
				_poly(c, _rect(-0.45 + k * 0.23, -0.85 + (0.12 if k == 0 or k == 3 else 0.0), -0.27 + k * 0.23, -0.05), at, h, col, 0.0, 0.05)
			_poly(c, [Vector2(-0.45, 0.05), Vector2(-0.9, -0.32), Vector2(-0.72, -0.52), Vector2(-0.36, -0.2)], at, h, col)
			_poly(c, _rect(-0.55, 0.55, 0.55, 0.95), at, h, dark if heavy else lite)
			if heavy:
				_dot(c, at, h, Vector2(-0.3, 0.75), 0.07, lite)
				_dot(c, at, h, Vector2(0.3, 0.75), 0.07, lite)
		"feet":
			_poly(c, [Vector2(-0.4, -0.9), Vector2(0.22, -0.9), Vector2(0.22, 0.12), Vector2(0.88, 0.42), Vector2(0.88, 0.88), Vector2(-0.4, 0.88)], at, h, col)
			_poly(c, _rect(-0.46, -0.9, 0.28, -0.62), at, h, lite if wt == "light" or wt == "cloth" else dark, 0.0, 0.05)
			_ln(c, at, h, Vector2(-0.4, 0.78), Vector2(0.88, 0.78), dark, 0.1)
		"cloak":
			_poly(c, [Vector2(-0.55, -0.92), Vector2(0.55, -0.92), Vector2(0.92, 0.2), Vector2(0.78, 0.95), Vector2(0.0, 0.78), Vector2(-0.78, 0.95), Vector2(-0.92, 0.2)], at, h, col)
			for k in 3:
				_ln(c, at, h, Vector2(-0.3 + k * 0.3, -0.5), Vector2(-0.45 + k * 0.45, 0.7), dark, 0.05)
			_dot(c, at, h, Vector2(0, -0.78), 0.14, gold)
		"ring":
			c.draw_arc(at + Vector2(0, 0.2) * h, h * 0.5, 0.0, TAU, 28, OUT, maxf(h * 0.3, 2.4), true)
			c.draw_arc(at + Vector2(0, 0.2) * h, h * 0.5, 0.0, TAU, 28, gold, maxf(h * 0.18, 1.6), true)
			_poly(c, [Vector2(0, -0.85), Vector2(0.25, -0.58), Vector2(0, -0.28), Vector2(-0.25, -0.58)], at, h, col)
			_ln(c, at, h, Vector2(-0.1, -0.7), Vector2(0.0, -0.55), lite, 0.06)
		"amulet":
			var ch := PackedVector2Array([at + Vector2(-0.75, -0.9) * h, at + Vector2(-0.3, -0.2) * h, at + Vector2(0, 0.0) * h, at + Vector2(0.3, -0.2) * h, at + Vector2(0.75, -0.9) * h])
			c.draw_polyline(ch, OUT, maxf(h * 0.14, 1.8), true)
			c.draw_polyline(ch, gold, maxf(h * 0.07, 1.0), true)
			_poly(c, [Vector2(0, -0.05), Vector2(0.38, 0.38), Vector2(0, 0.95), Vector2(-0.38, 0.38)], at, h, col)
			_ln(c, at, h, Vector2(-0.15, 0.25), Vector2(0.0, 0.1), lite, 0.07)
		_:
			_dot(c, at, h, Vector2.ZERO, 0.6, col)

static func draw_icon(c: CanvasItem, id: String, at: Vector2, size: float, alpha := 1.0) -> void:
	var d := info(id)
	if d.is_empty():
		return
	draw_glyph(c, str(d.glyph), str(d.get("wt", "")), d.col, at, size, alpha)

# the dim shape in an empty slot
static func draw_slot_icon(c: CanvasItem, slot: String, at: Vector2, size: float, alpha := 0.3) -> void:
	var g := {"main": "sword", "off": "shield_h", "head": "head", "body": "body", "hands": "hands", "feet": "feet", "cloak": "cloak", "acc1": "ring", "acc2": "amulet"}
	draw_glyph(c, str(g.get(slot, "ring")), "light", Color(0.55, 0.65, 0.85), at, size * 0.8, alpha)
