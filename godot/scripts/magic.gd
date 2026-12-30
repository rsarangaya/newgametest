extends RefCounted
const FX := preload("res://scripts/fx.gd")
const SFX := preload("res://scripts/spellfx.gd")
# Magic tiers (PLANS.md "Magic tiers"): the number of magic circles equals the tier, and the cast time, where the circles go, whether
# you can move and the chant all come from the tier, not from the spell. Arts carry a `tier` (arts.gd); weapon arts have none.
# player.gd begins a cast (begin), ticks it (track, chant_lines), and releases or breaks it.

const TIERS := {
	1: {"name": "Initiate", "cast": 0.2, "move": 0.5, "chant": false, "dim": 0.0},
	2: {"name": "Adept", "cast": 0.35, "move": 0.35, "chant": false, "dim": 0.0},
	3: {"name": "Expert", "cast": 0.9, "move": 0.12, "chant": true, "dim": 0.0},       # slowed
	4: {"name": "Master", "cast": 1.35, "move": 0.0, "chant": true, "dim": 0.0},       # rooted
	5: {"name": "Grand", "cast": 2.0, "move": 0.0, "chant": true, "dim": 0.5},
	6: {"name": "Mythic", "cast": 3.0, "move": 0.0, "chant": true, "dim": 0.75},
}
# circle k of a cast is LAYOUT[k]; a tier-n spell draws the first n. where: staff = upright at the staff head; feet = flat, follows the
# caster; target = flat above the target (or the aim point), `up` m up; ground = flat on the ground at the target. Negative spin
# turns the other way (the layers counter-rotate); detail adds rune rings in the shader (0..2).
const LAYOUT := [
	{"where": "staff", "r": 0.42, "spin": 2.5, "detail": 0, "shade": 0.0},
	{"where": "feet", "r": 1.15, "spin": 1.0, "detail": 0, "shade": 0.35},
	{"where": "target", "r": 2.6, "spin": -1.4, "detail": 1, "shade": 0.5, "up": 3.4},
	{"where": "feet", "r": 3.2, "spin": -0.8, "detail": 1, "shade": 0.5},
	{"where": "target", "r": 8.0, "spin": 0.6, "detail": 2, "shade": 0.55, "up": 12.0},
	{"where": "ground", "r": 11.0, "spin": -0.5, "detail": 2, "shade": 0.55},
]
const POISE_FRAC := 0.08                # a hit of at least this share of max HP breaks a chant (tier 3 and up)
const MAX_TIER := 6
const SELF_ARTS := ["heal", "barrier", "minor_heal", "arc_burst"]  # cast on yourself: the upper circles go over the caster

const COLORS := {
	"fire": Color(1.0, 0.27, 0.05), "ice": Color(0.55, 0.82, 1.0), "lightning": Color(0.72, 0.6, 1.0), "light": Color(1.0, 0.84, 0.4),
	"heal": Color(0.45, 1.0, 0.6), "barrier": Color(0.45, 0.7, 1.0), "ki": Color(0.55, 1.0, 0.85), "arcane": Color(0.7, 0.55, 1.0),
}
# the element of each magic art (colour and chant)
const ELEMENTS := {"fire_bolt": "fire", "ice_lance": "ice", "thunder": "lightning", "heal": "heal", "barrier": "barrier",
	"holy_smite": "light", "ki_blast": "ki", "tame": "heal", "beast_heal": "heal",
	"blast": "arcane", "minor_heal": "heal", "calm_beast": "heal", "arc_burst": "arcane", "sacred_spark": "light", "beast_ally": "heal"}

# a line per circle (tier 3 and up), original words: the first line is the first circle, and so on
const CHANTS := {
	"fire": ["Ember of the first forge, answer my hand.", "Cinder and coal, rise beneath my feet.", "Crown of flame, hang over my foe.",
		"Let the ash-sea turn to a red tide.", "Sky of embers, open and fall.", "Burn the world to its bones: Sovereign Pyre!"],
	"ice": ["Still water, hold your breath.", "Frost, bloom beneath my feet.", "Pale crown, settle over my foe.",
		"Let the winter tide lock the ground.", "Sky of glass, bear down.", "Stop the world's heart: Absolute Winter!"],
	"lightning": ["Spark between two clouds, find me.", "Static, climb my staff.", "Violet crown, gather over my foe.",
		"Let the whole storm bow to one wire.", "Heaven's drum, strike the sky.", "Sever the night: Judgement of a Thousand Skies!"],
	"light": ["Small star, show the way.", "Dawn, rise beneath my feet.", "Golden crown, shine over the lost.",
		"Let the hall of light unfold.", "Open, sky, and let them see.", "Sun of mercy, fall: Radiant Verdict!"],
	"ki": ["Breath in, breath out.", "Root me to the earth.", "Meet me at the crown of the sky.",
		"Let the spirit ring turn.", "Heaven and earth, one palm.", "Break the sky: Palm of the Ten Thousand Fists!"],
	"arcane": ["Hear me, old runes.", "Circle, wake beneath my feet.", "Seal, hang above the foe.",
		"Let the ring turn against the ring.", "Sky, take my name.", "Unmake the field: Arcane Dominion!"],
}

static func tier_name(t: int) -> String:
	return str(TIERS.get(clampi(t, 1, MAX_TIER), {}).get("name", ""))

# the tier of an art (0: a weapon art), or the debug override for a magic art
static func tier_of(a: Dictionary, override := 0) -> int:
	var t: int = int(a.get("tier", 0))
	if t > 0 and override > 0:
		return clampi(override, 1, MAX_TIER)
	return t

# seconds from the press to the release. Chant Omission cuts it by 25% (tiers 1-3) or 10% (4-5), never tier 6.
static func cast_time(tier: int, omission := false) -> float:
	var t: float = float(TIERS[clampi(tier, 1, MAX_TIER)].cast)
	if omission:
		t *= 0.75 if tier <= 3 else (0.9 if tier <= 5 else 1.0)
	return t

# how much of the walking speed a caster keeps (0: rooted)
static func move_factor(tier: int) -> float:
	return float(TIERS[clampi(tier, 1, MAX_TIER)].move)

static func element_of(id: String) -> String:
	return str(ELEMENTS.get(id, "arcane"))

static func color_of(element: String) -> Color:
	return COLORS.get(element, COLORS.arcane)

static func chant_line(element: String, k: int) -> String:
	var lines: Array = CHANTS.get(element, CHANTS.arcane)
	return str(lines[clampi(k, 0, lines.size() - 1)])

# when circle k of an n-circle cast starts drawing on (they follow one another; the last one completes at the release)
static func start_of(k: int, n: int, ct: float) -> float:
	return 0.0 if n <= 1 else (ct - grow_time(ct)) * float(k) / float(n - 1)

static func grow_time(ct: float) -> float:
	return clampf(ct * 0.3, 0.2, 0.6)

# ---------- the cast ----------

# draw the circles of a cast by `p` (the player), over `ct` s: [MeshInstance3D]. `point` is where the target circles go.
static func begin(p: Node3D, tier: int, element: String, ct: float, point: Vector3) -> Array:
	var col := color_of(element)
	var out: Array = []
	var par: Node = p.get_parent()
	var gt := grow_time(ct)
	for k in tier:
		var L: Dictionary = LAYOUT[k]
		var d := start_of(k, tier, ct)
		var opts := {"delay": d, "grow": gt, "flare": true, "detail": int(L.detail), "shade": float(L.shade)}
		var hold := maxf(ct - d - gt, 0.0)
		var mi: MeshInstance3D = null
		match str(L.where):
			"staff":
				var dir: Vector3 = p._attack_dir()
				mi = FX.circle(par, FX.upright(p._cast_from() + dir * 0.18, dir), float(L.r), col, hold, float(L.spin), null, opts)
			"feet":
				mi = FX.circle(par, FX.flat(Vector3.UP * 0.07 * (1 + k % 2)), float(L.r), col, hold, float(L.spin), p, opts)
			"target":
				mi = FX.circle(par, FX.flat(point + Vector3.UP * float(L.up)), float(L.r), col, hold, float(L.spin), null, opts)
			"ground":
				mi = FX.circle(par, FX.flat(point + Vector3.UP * 0.12), float(L.r), col, hold, float(L.spin), null, opts)
		if mi:
			mi.set_meta("where", str(L.where))
			out.append(mi)
	# motes spiral into the staff head while the first circle forms
	SFX.gather(par, p._cast_from(), col, minf(maxf(ct, 0.2), 1.0))
	if tier >= 5:
		_dim(p, float(TIERS[tier].dim), ct * 0.8)
	return out

# keep the staff-head circle on the staff as it is raised (circles are tracked every frame while a cast runs)
static func track(circles: Array, p: Node3D) -> void:
	for mi in circles:
		if is_instance_valid(mi) and str(mi.get_meta("where", "")) == "staff":
			mi.global_position = p._cast_from() + p._attack_dir() * 0.18

# the chant lines whose circle has started drawing by time `t` and not yet been said (`said` of them so far)
static func chant_due(tier: int, ct: float, t: float, said: int) -> int:
	if not bool(TIERS[tier].chant):
		return said
	var n := said
	while n < tier and t >= start_of(n, tier, ct):
		n += 1
	return n

# the spell goes off: the circles flare (they were set to), a burst of light, the dim lifts
static func release(p: Node3D, tier: int, element: String, point: Vector3) -> void:
	var col := color_of(element)
	var par: Node = p.get_parent()
	FX.flash(par, point + Vector3.UP * 0.6, col, 1.5 + tier * 0.8, 0.3)
	if tier >= 2:
		FX.ring(par, p.global_position, col, 2.0 + tier * 1.2, 0.4)
	if tier >= 4:
		FX.ring(par, point, col, 3.0 + tier * 1.6, 0.6)
		FX.pillar(par, point, col, 1.0 + tier * 0.4, 6.0 + tier * 2.5)
	if tier >= 5:
		_dim(p, 0.0, 0.7)
	p.shake = maxf(p.shake, 0.1 * tier)

# the chant is broken: the circles shatter and the dim lifts
static func shatter(p: Node3D, circles: Array, element: String) -> void:
	var col := color_of(element)
	for mi in circles:
		if is_instance_valid(mi):
			FX.burst(p.get_parent(), mi.global_position, col, 10, 3.0)
			mi.queue_free()
	_dim(p, 0.0, 0.3)

# ---------- the sky darkens (tier 5-6): the sun and the ambient light dip, then come back ----------

static var _dim_tw: Tween
static var _dim_base := {}

static func _dim(p: Node3D, amount: float, secs: float) -> void:
	var main: Node = p.get_parent()
	var sun: DirectionalLight3D = main.get("sun")
	if sun == null or not is_instance_valid(sun):
		return
	var we: WorldEnvironment = null
	for c in main.get_children():
		if c is WorldEnvironment:
			we = c
			break
	if _dim_tw and _dim_tw.is_valid():
		_dim_tw.kill()
	if _dim_base.is_empty():
		_dim_base = {"sun": sun.light_energy, "amb": we.environment.ambient_light_energy if we else 0.0,
			"bg": we.environment.background_energy_multiplier if we else 1.0}
	var k := 1.0 - amount
	_dim_tw = sun.create_tween()
	_dim_tw.tween_property(sun, "light_energy", float(_dim_base.sun) * k, secs)
	if we:
		_dim_tw.parallel().tween_property(we.environment, "ambient_light_energy", float(_dim_base.amb) * k, secs)
		_dim_tw.parallel().tween_property(we.environment, "background_energy_multiplier", float(_dim_base.bg) * (1.0 - amount * 0.85), secs)
	if amount <= 0.0:
		_dim_tw.tween_callback(func(): _dim_base = {})

# ---------- tier 6: streams of rune text over the screen (not in a headless run) ----------

static func runes(p: Node3D, col: Color, secs: float) -> Node:
	if DisplayServer.get_name() == "headless":
		return null
	var cl := CanvasLayer.new()
	cl.layer = 4
	p.get_parent().add_child(cl)
	var glyphs := "ᚠᚢᚦᚨᚱᚲᚷᚹᚺᚾᛁᛃᛇᛈᛉᛊᛏᛒᛖᛗᛚᛜᛞᛟ"
	var font := ThemeDB.fallback_font
	if font == null or not font.has_char(0x16A0):
		glyphs = "+=<>/|\\~*#%&0123456789ABCDEF"
	var vs := p.get_viewport().get_visible_rect().size
	var cols := 14
	for i in cols:
		var l := Label.new()
		var s := ""
		for j in 12:
			s += glyphs[randi() % glyphs.length()] + "\n"
		l.text = s
		l.add_theme_font_size_override("font_size", int(vs.y * 0.028))
		l.add_theme_color_override("font_color", col.lightened(0.45))
		l.add_theme_color_override("font_outline_color", Color(col.r * 0.4, col.g * 0.3, col.b * 0.3, 0.9))
		l.add_theme_constant_override("outline_size", 3)
		l.position = Vector2(vs.x * (float(i) + 0.5) / float(cols), vs.y * 1.05)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.modulate.a = 0.0
		cl.add_child(l)
		var tw := l.create_tween()
		tw.tween_interval(randf() * secs * 0.5)
		tw.tween_property(l, "modulate:a", randf_range(0.35, 0.7), 0.4)
		tw.parallel().tween_property(l, "position:y", -vs.y * 0.45, secs * randf_range(0.8, 1.1))
	return cl

static func clear_runes(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	for l in n.get_children():
		var tw: Tween = l.create_tween()
		tw.tween_property(l, "modulate:a", 0.0, 0.4)
	n.get_tree().create_timer(0.5).timeout.connect(func(): if is_instance_valid(n): n.queue_free())
