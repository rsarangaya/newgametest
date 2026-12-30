extends RefCounted
# HUD icons: white silhouettes from game-icons.net in assets/icons/ (artists and licence in CREDITS.md and the Credits page), named after
# the art (power_slash.png) or the action (attack, block, dodge, status, bag). Colours: an element for the arts that have one, else the class.

const DIR := "res://assets/icons/"
const Classes := preload("res://scripts/classes.gd")
static var cache := {}

const CLASS_COL := {
	"wanderer": Color("9aa4b8"), "swordsman": Color("d9573a"), "knight": Color("c24a30"), "guardian": Color("4f86d8"),
	"mage": Color("6a7cf0"), "wizard": Color("9a5af0"), "sage": Color("3fb6a8"), "archer": Color("5fae4a"), "hunter": Color("86a040"),
	"bard": Color("e0a040"), "acolyte": Color("e8d27a"), "priest": Color("f2e6a0"), "monk": Color("e0883a"), "thief": Color("9a6ac0"),
	"assassin": Color("7a52a8"), "rogue": Color("c0609a"), "tamer": Color("58b88a"), "beast_lord": Color("c08a3a"), "summoner": Color("5ac8d8"),
}
# arts with an element (or a clear mood) of their own
const ART_COL := {
	"fire_bolt": Color("ff7a2a"), "meteor": Color("ff7a2a"), "ice_lance": Color("6fd3ff"), "blizzard": Color("6fd3ff"), "absolute_zero": Color("6fd3ff"),
	"thunder": Color("ffe05a"), "chain_lightning": Color("ffe05a"), "heal": Color("6fe08a"), "beast_heal": Color("6fe08a"), "tame": Color("7ad06a"), "command": Color("e8b040"), "purify": Color("8ae8c0"),
	"barrier": Color("ffd76a"), "holy_smite": Color("fff1a8"), "divine_light": Color("fff1a8"), "earth_spike": Color("b8925a"), "earthsplitter": Color("b8925a"),
	"starfall": Color("c8b0ff"), "smoke_bomb": Color("a8b0c0"), "venom_blade": Color("8ad04a"),
	"blast": Color("a78aff"), "minor_heal": Color("6fe08a"), "calm_beast": Color("7ad06a"), "rising_cut": Color("e07048"),
	"aimed_shot": Color("78b850"), "sneak": Color("8a78b8"), "brace": Color("5a90d8"), "palm_strike": Color("e0983a"),
	"sweeping_cut": Color("e07048"), "pinning_shot": Color("78b850"), "arc_burst": Color("a78aff"), "sacred_spark": Color("fff1a8"),
	"shadow_step": Color("8a78b8"), "beast_ally": Color("7ad06a"),
}

static func slug(n: String) -> String:
	return n.to_lower().replace(" ", "_")

static func tex(id: String) -> Texture2D:
	if not cache.has(id):
		var p := DIR + id + ".png"
		cache[id] = load(p) if ResourceLoader.exists(p) else null
	return cache[id]

# a class's colour; the master classes take their line's
static func class_color(c: String) -> Color:
	var guard := 0
	while not CLASS_COL.has(c) and guard < 4:
		c = str(Classes.info(c).get("from", "wanderer"))
		guard += 1
	return CLASS_COL.get(c, CLASS_COL.wanderer)

static func art_color(id: String, cls: String) -> Color:
	return ART_COL.get(id, class_color(cls))

# a stand-in for the portrait: the icon of the class's first art
static func emblem(cls: String) -> String:
	var names: Array = Classes.info(cls).get("arts", [])
	return slug(str(names[0])) if names.size() > 0 else "wanderer"
