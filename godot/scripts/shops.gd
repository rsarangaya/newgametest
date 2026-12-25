extends RefCounted
# Shops as data (PLANS.md "Shops, Economy"): who sells what, what they say, and every price. The window is shopview.gd; the talking is
# interior.gd. A new town is a new rule set and new shops here: no code.
# A shop: title, keeper (who speaks), lines (greetings, in order), replies (what the keeper says after a deal), stock (fixed item ids),
# gear (which pieces of gear: `tags` any of gear.gd's tags, `max_lv` and `max_rar` as the town allows), chips (the filters on Buy) and
# `upgrade` (a smith: the window has the Upgrade tab).
# Prices (one place, below): usables buy = value, sell = 40% of value (at least 1); gear buy = 3 x value, sell = value; materials are not
# sold by shops and are bought at their full value; a class's starter piece cannot be bought and sells for 1 G; key items do not sell.

const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Classes := preload("res://scripts/classes.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Cheats := preload("res://scripts/cheats.gd")

const SELL_USABLE := 0.4              # a usable item sells for this share of its value
const GEAR_BUY := Gear.BUY_MULT       # a piece of gear costs this many times its value
const STARTER_SELL := 1               # a class's starter piece fetches this
const BUYBACK_MAX := 10               # things that can be bought back, newest first
const MAX_BUY := 99                   # most of one thing in one purchase
const ASK_RARITY := 2                 # selling this rarity or better asks first

# Aldwick is the first town: pieces of level 1 to 8, common and uncommon only. Rarer and higher pieces stay drops.
const ALDWICK := {"max_lv": 8, "max_rar": 1}

# a keeper's greetings by guild rank for Standee.lines: the shop's "lines" are the default, an optional "rank_lines" {rank letter: [lines]} add sets
static func line_set(id: String):
	var sh: Dictionary = SHOPS[id]
	if not sh.has("rank_lines"):
		return sh.lines
	var d: Dictionary = (sh.rank_lines as Dictionary).duplicate()
	d["default"] = sh.lines
	return d

const SHOPS := {
	"aldwick_goods": {
		"title": "Aldwick Goods", "keeper": "the shopkeeper",
		"lines": ["Welcome to Aldwick Goods! Potions, rations, cloth and charms.",
			"Got something to sell? I pay fair coin for anything that isn't nailed down.",
			"Mind the shelves, and mind your purse."],
		"replies": {"buy": ["A fine choice!", "Pleasure doing business.", "Thank you kindly."], "sell": ["Fair price, that.", "I'll find a buyer for it.", "Good, good."],
			"poor": ["Come back when your purse is heavier.", "Not quite enough coin, I'm afraid."], "back": ["Changed your mind? Sensible."]},
		"rank_lines": {"F": ["A new Novice! Potions are cheap, and you'll need them.", "Rank F? Buy a few potions before the slimes find you."],
			"E": ["Rank E! A real adventurer. What can I get you?", "The den-slayer! Your custom is welcome."]},
		"stock": ["potion_hp", "potion_mp", "jerky"],
		"gear": {"tags": ["cloth", "cloak", "accessory", "staff", "wand", "tome"], "max_lv": ALDWICK.max_lv, "max_rar": ALDWICK.max_rar},
		"chips": [["All", "all", 44.0], ["Usable", "usable", 66.0], ["Gear", "gear", 54.0]],
	},
	"ironhand_smithy": {
		"title": "Ironhand Smithy", "keeper": "the blacksmith",
		"lines": ["Ironhand's the name. Best steel this side of Ironcrest.",
			"Bring me monster materials and coin, and I'll make that blade sing.",
			"That weapon of yours... we'll fix it up one day."],
		"replies": {"buy": ["Treat it well and it'll treat you well.", "Good steel, that.", "Swing it true."], "sell": ["I can melt that down.", "Scrap or not, it's coin.", "Aye, I'll take it."],
			"poor": ["Steel costs coin, friend.", "Come back with more gold."], "back": ["Aye, take it back."],
			"upgrade": ["Hear that ring? That's good work.", "Better than new. Mind the edge.", "She'll hold now. Go on, test her.", "A little more steel in her. Aye."],
			"upgrade_poor": ["I need the right materials for that, and the coin.", "Not enough to work with, friend."]},
		"upgrade": true,                                  # the Upgrade tab (the numbers are in upgrades.gd)
		"stock": [],
		"gear": {"tags": ["sword", "greatsword", "axe", "battleaxe", "mace", "shield", "dagger", "whip", "bow", "shortbow", "gauntlets", "light", "medium", "heavy"],
			"max_lv": ALDWICK.max_lv, "max_rar": ALDWICK.max_rar},
		"chips": [["All", "all", 44.0], ["Weapons", "weapons", 82.0], ["Armour", "armour", 74.0], ["For my class", "class", 118.0]],
	},
}

static func ids() -> Array:
	return SHOPS.keys()

# a copy of a shop's data (the window may change its copy: a test gives it a long name)
static func get_shop(id: String) -> Dictionary:
	return (SHOPS[id] as Dictionary).duplicate(true) if SHOPS.has(id) else {}

# ---------- what is on sale ----------

# every item a shop sells: its fixed stock, then the gear its rule lets through (a starter piece is never sold), in gear.gd's order
static func stock(shop_id: String) -> Array:
	var sh: Dictionary = SHOPS.get(shop_id, {})
	var out: Array = (sh.get("stock", []) as Array).duplicate()
	var rule: Dictionary = sh.get("gear", {})
	if rule.is_empty():
		return out
	for id in Gear.all_ids():
		var d: Dictionary = Gear.info(str(id))
		if d.get("start", false) or d.get("unique", false) or int(d.lv) > int(rule.max_lv) or int(d.rar) > int(rule.max_rar):
			continue
		if (d.tags as Array).any(func(t): return (rule.tags as Array).has(t)):
			out.append(id)
	return out

static func sells(shop_id: String, id: String) -> bool:
	return stock(shop_id).has(id)

# does this piece suit the class (the mark in the list)? A class weapon, or armour no heavier than the class wears
static func suits(id: String, cls: String) -> bool:
	var d: Dictionary = Gear.info(id)
	if d.is_empty() or cls == "":
		return false
	var ci: Dictionary = Classes.info(cls)
	if d.slot == "main" or d.slot == "off":
		return cls != "wanderer" and (ci.weapons as Array).has(d.wk)
	if d.has("wt"):
		return not Classes.heavier(str(d.wt), str(ci.get("armour", "heavy")))
	return false

static func is_weapon(id: String) -> bool:
	var s := Gear.slot_of(id)
	return s == "main" or s == "off"

static func is_armour(id: String) -> bool:
	return Gear.info(id).has("wt")

# does the item pass a Buy or Sell filter chip?
static func passes(id: String, chip: String, cls: String) -> bool:
	match chip:
		"usable":
			return Items.kind(id) == "consumable"
		"gear":
			return Items.is_gear(id)
		"materials":
			return Items.kind(id) == "material"
		"weapons":
			return is_weapon(id)
		"armour":
			return is_armour(id)
		"class":
			return suits(id, cls)
	return true

# the classes that find nothing usable in a town's shops: a class weapon and a piece of armour it can wear, at level 8 or below
static func unserved(shop_ids: Array) -> Array:
	var bad: Array = []
	var all: Array = Classes.BASE.keys() + Classes.MASTERS.keys()
	for cls in all:
		if cls == "wanderer":
			continue
		var weapon := false
		var armour := false
		for sid in shop_ids:
			for id in stock(str(sid)):
				if Items.is_gear(str(id)) and suits(str(id), str(cls)):
					weapon = weapon or is_weapon(str(id))
					armour = armour or is_armour(str(id))
		if not (weapon and armour):
			bad.append(cls)
	return bad

# ---------- prices ----------

# `cheat` is the customer's (Haggler); the smith's upgrade costs do not haggle
static func buy_price(id: String, cheat := "") -> int:
	var v := maxi(Items.value(id), 1)
	if Items.is_gear(id):
		v *= GEAR_BUY
	return _haggle(v, cheat, "buy")

static func _haggle(v: int, cheat: String, key: String) -> int:
	return v if cheat == "" else maxi(roundi(v * Cheats.num(cheat, key, 1.0)), 1)

static func can_sell_kind(kind: String) -> bool:
	return kind != "key"

static func can_sell(id: String) -> bool:
	return Items.has(id) and can_sell_kind(Items.kind(id))

static func sell_price(id: String, cheat := "") -> int:
	if not can_sell(id):
		return 0
	var v := maxi(Items.value(id), 1)
	if Items.is_gear(id):
		return _haggle(STARTER_SELL if Gear.is_start(id) else v, cheat, "sell")
	if Items.kind(id) == "consumable":
		return _haggle(maxi(int(round(float(v) * SELL_USABLE)), 1), cheat, "sell")
	return _haggle(v, cheat, "sell")

# the text a bag or window shows for what an item fetches (the one place that words it)
static func sell_text(id: String, each := false, cheat := "") -> String:
	if not can_sell(id):
		return "Cannot be sold"
	return "Sells for %d G%s" % [sell_price(id, cheat), " each" if each else ""]

# the name of another shop that has something for this class (or "" if none)
static func shop_for_class(cls: String, not_id: String) -> String:
	for sid in SHOPS:
		if sid == not_id:
			continue
		for id in stock(sid):
			if Items.is_gear(id) and suits(id, cls):
				return str(SHOPS[sid].title)
	return ""

# does selling this ask first?
static func asks(id: String) -> bool:
	return Items.rarity(id) >= ASK_RARITY

# ---------- the smith's upgrades (the numbers are in upgrades.gd) ----------

# what the next level of a piece costs: {"to": the level, "gold", "mats": {item id: count}}; {} when it cannot be raised (a starter piece, or +5)
static func upgrade_cost(id: String) -> Dictionary:
	if not Items.is_gear(id) or not Gear.can_raise(id) or Gear.plus(id) >= Upgrades.MAX:
		return {}
	var n := Gear.plus(id) + 1
	var base := Gear.base_id(id)
	var group := Upgrades.group_of(Gear.info(base).tags)
	return {"to": n, "gold": Upgrades.gold(buy_price(base), n), "mats": Upgrades.mats(group, n, Items.stone_for(Gear.lv(base)))}

# why a piece cannot be raised: "start" (a class's starter piece), "max" (+5) or "" (it can)
static func upgrade_block(id: String) -> String:
	if not Gear.can_raise(id):
		return "start"
	return "max" if Gear.plus(id) >= Upgrades.MAX else ""

# every material that could still go into this piece, from its next level to +5: item id -> true
static func upgrade_uses(id: String) -> Dictionary:
	var out := {}
	if upgrade_block(id) != "":
		return out
	var base := Gear.base_id(id)
	var group := Upgrades.group_of(Gear.info(base).tags)
	for n in range(Gear.plus(id) + 1, Upgrades.MAX + 1):
		for m in Upgrades.mats(group, n, Items.stone_for(Gear.lv(base))):
			out[m] = true
	return out
