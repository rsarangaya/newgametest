extends RefCounted
# The Tamer's partner (classes.gd "tamer"): the rules of Tame, Command and Beast Heal, the partner's growth, and bringing it into and out of
# the world. The partner itself is a monster.gd node with `tamed` set (it lives in the group "allies", so nothing the player swings,
# shoots or casts can touch it); player.gd keeps `partner` (the node) and `partner_data` (what is saved, also while it rests).

const Classes := preload("res://scripts/classes.gd")
const FX := preload("res://scripts/fx.gd")
const SFX := preload("res://scripts/spellfx.gd")
const World := preload("res://scripts/world.gd")
const Stats := preload("res://scripts/stats.gd")
const Arts := preload("res://scripts/arts.gd")
const Cheats := preload("res://scripts/cheats.gd")

const TAME_RANGE := 7.0              # m from you to the monster Tame is cast on
# the chance (DESIGN.md "Taming chance"): HP shapes it, levels scale it, it is never certain
const CHANCE_FULL := 0.05            # a monster of your level at full HP
const CHANCE_EMPTY := 0.85           # ...and with almost none left
const CHANCE_CURVE := 1.3            # above 1: the last part of its HP counts for the most
const CHANCE_ABOVE := 0.85           # times this for each level it is above you
const CHANCE_BELOW := 0.02           # plus this for each level below, up to CHANCE_BELOW_MAX levels
const CHANCE_BELOW_MAX := 5
const CHANCE_ELITE := 0.5
const CHANCE_MIN := 0.01
const CHANCE_MAX := 0.9
const COMMAND_RANGE := 25.0
const PARTNER_DMG := 1.4             # the partner's share of a tamer's damage: the tamer's own blows are taxed (classes.gd power)
const HEAL_FRAC := 0.45              # Beast Heal
const REVIVE_HEAL := 0.5             # Beast Heal on a fainted partner: it stands up with this much
const GROW := 0.05                   # each stat grows by this share of the kind's base per level above the kind's own
const FOLLOW_SIDE := 2.4             # m to your right, level with you (the camera is over your right shoulder: behind you it would be against the lens)
const FOLLOW_AHEAD := 0.2            # and a little ahead; while you run it aims at where you will be (velocity x FOLLOW_LEAD)
const FOLLOW_LEAD := 0.3
const FAR := 30.0                    # farther than this and it is brought back to you
const FIGHT_NEAR := 14.0             # it joins a fight within this of you
const FIGHT_FAR := 18.0              # and leaves it when you are farther than this from it
const FAINT_SECS := 30.0
const FAINT_HP := 0.3
const KIND_COL := {"slime": Color("5aa8f0"), "wolf": Color("a8a8b8"), "rat": Color("b89a8a"), "goblin": Color("7ac060"), "goblin_scout": Color("6a9a50"), "den_goblin": Color("a8704e"), "goblin_chief": Color("708a40"), "skeleton": Color("e0dcc8"), "bat": Color("a070d0"), "yeti": Color("a8d8f0"), "boar": Color("b07a50"), "hobgoblin": Color("c08a3a"), "goblin_archer": Color("8ac070"), "orc": Color("80a878"), "hill_giant": Color("a89070")}

static func line(cls: String) -> bool:
	return "tamer" in Classes.lineage(cls)

# the base stats of a kind at a level: its own at its own level, `GROW` more of each per level above (a level-8 slime is still worth keeping)
static func base_stats(spec: Dictionary, level: int) -> Dictionary:
	var out := {}
	var k: float = 1.0 + GROW * float(level - int(spec.lv))
	for s in spec.st:
		out[s] = maxf(snappedf(float(spec.st[s]) * k, 0.1), 1.0)
	return out

# the most HP a partner of this kind and level has (for the HUD while the node is away)
static func max_hp_of(kind: String, level: int) -> float:
	var Monster = load("res://scripts/monster.gd")
	var spec: Dictionary = Monster.KINDS[kind]
	return Stats.new(level, base_stats(spec, level)).max_hp()

static func valid(n) -> bool:
	return n != null and is_instance_valid(n) and not n.is_queued_for_deletion()

# what the partner is called on the HUD and in messages
static func name_of(kind: String) -> String:
	return kind.capitalize()

# the chance of one Tame, in whole percents (what the HUD shows is exactly what is rolled). `level_gap`: its level minus yours.
static func chance(hp_frac: float, level_gap: int, elite: bool) -> float:
	var c := CHANCE_FULL + (CHANCE_EMPTY - CHANCE_FULL) * pow(1.0 - clampf(hp_frac, 0.0, 1.0), CHANCE_CURVE)
	if level_gap > 0:
		c *= pow(CHANCE_ABOVE, level_gap)
	else:
		c += CHANCE_BELOW * mini(-level_gap, CHANCE_BELOW_MAX)
	if elite:
		c *= CHANCE_ELITE
	return clampf(snappedf(c, 0.01), CHANCE_MIN, CHANCE_MAX)

static func chance_for(p, m) -> float:
	var c := chance(m.stats.hp / maxf(m.stats.max_hp(), 1.0), int(m.stats.level) - p.stats.level, bool(m.spec.get("elite", false)))
	return minf(c + Cheats.num(p.cheat, "tame", 0.0) + p.skill_tame(), CHANCE_MAX)       # Beast Affinity (cheat skill), Beast Taming

# one roll against a chance, with the player's random source
static func roll_ok(p, c: float) -> bool:
	return (float(p.tame_roll.call()) if p.tame_roll.is_valid() else randf()) < c

# why this monster can never be tamed ("" when it can): people (quests count their kills), bosses, named and contract targets (a tamed one
# would make its contract impossible)
static func refusal(m) -> String:
	if m.spec.has("folk"):
		return "You cannot tame a person"
	if m.spec.get("big", false) or m.spec.has("name") or m.contract_foe:
		return "Too strong to tame"
	return ""

# ---------- the arts' own checks (before anything is spent): "" when the art may go ahead ----------

# may Beast Ally take it? A wild beast, alive, not already a friend, not a person, boss, named or contract target
static func allyable(m) -> bool:
	return valid(m) and m.alive() and not m.tamed and m.ally_t <= 0.0 and refusal(m) == "" and not m.spec.get("yield", false)

# the target of Tame or Command: the locked one, else the one the crosshair is on (aim assist), else null
static func pick_target(p) -> Node3D:
	p._aim_point()
	if valid(p.lock_target) and p.lock_target.alive():
		return p.lock_target
	if valid(p.aim_mon) and p.aim_mon.alive():
		return p.aim_mon
	return null

static func check(p, id: String) -> String:
	match id:
		"tame":
			var m := pick_target(p)
			if m == null:
				return "Aim at a monster to tame"
			if m.global_position.distance_to(p.global_position) > TAME_RANGE + float(m.radius):
				return "Too far away"
			var no := refusal(m)
			if no != "":
				return no
			p.tame_target = m
			if valid(p.partner) or not p.partner_data.is_empty():
				if p.tame_swap_t <= 0.0:                      # the first press only asks; the second, within 4 s, lets go
					p.tame_swap_t = 4.0
					return "Press again to let %s go and tame this one" % name_of(str(p.partner_data.get("kind", "")))
				p.tame_swap_t = 0.0
			return ""
		"command":
			if p.partner_data.is_empty():
				return "No partner yet"
			if valid(p.partner) and p.partner.fainted:
				return "%s has fainted" % name_of(p.partner.kind)
			p.cmd_target = null
			var m := pick_target(p)
			if m != null and m.global_position.distance_to(p.global_position) <= COMMAND_RANGE:
				p.cmd_target = m
			return ""
		"beast_heal":
			if p.partner_data.is_empty():
				return "No partner yet"
			if not valid(p.partner):
				return "Your partner is not here"
			var pm = p.partner
			if not pm.fainted and pm.stats.hp >= pm.stats.max_hp() - 0.5:
				return "%s is at full health" % name_of(pm.kind)
			return ""
	return ""

# ---------- the arts ----------

# the cast of Tame ends: one roll on the HP it has now; calm and yours, or angry
static func tame(p) -> void:
	var m = p.tame_target
	p.tame_target = null
	if not valid(m) or not m.alive() or m.tamed or refusal(m) != "" or m.global_position.distance_to(p.global_position) > TAME_RANGE + 3.0:
		FX.popup(p.get_parent(), p.global_position + Vector3.UP * 2.0, "It got away", Color(0.8, 0.8, 0.85), 0.9)
		p.stats.mp = minf(p.stats.max_mp(), p.stats.mp + p.art_mp(Arts.ARTS.tame))      # it broke off: the MP comes back
		return
	p.skill_grow("tame")                                  # an attempt, whatever comes of it
	if not roll_ok(p, chance_for(p, m)):                  # the MP is spent and the partner you have stays
		FX.popup(p.get_parent(), m.global_position + Vector3.UP * (float(m.spec.h) + 0.5), "It broke free!", Color(1.0, 0.55, 0.4), 1.2)
		m.anger()
		p._snd("ui_back", -4.0)
		return
	if valid(p.partner):
		release(p)
	p.partner_data = {}
	var host: Node = p.get_parent()
	var at: Vector3 = m.global_position
	m.become_partner(p, {})
	m.stats.hp = minf(m.stats.max_hp(), m.stats.hp + m.stats.max_hp() * 0.5)
	p.partner = m
	p.partner_data = snapshot(m)
	p.system("%s is now your partner" % name_of(m.kind))
	var col := Color(0.55, 1.0, 0.6)
	FX.popup(host, at + Vector3.UP * (float(m.spec.h) + 0.5), "Tamed!", col, 1.3)
	SFX.rise(host, at, col, 16, 1.0)
	FX.burst(host, at + Vector3.UP * float(m.spec.h) * 0.6, col, 22, 3.0)
	FX.pillar(host, at, col, 0.7, 2.6)
	FX.ring(host, at, col, 2.2, 0.4)
	p._snd("tame", -2.0)

# a partner is let go (a new one was tamed): it walks off, fades and is gone
static func release(p) -> void:
	var old = p.partner
	p.partner = null
	p.partner_data = {}
	if valid(old):
		old.walk_off()

static func command(p) -> void:
	var m = p.partner
	if not valid(m):
		return
	var t = p.cmd_target
	p.cmd_target = null
	if valid(t) and t.alive():
		m.order_attack(t)
		FX.popup(p.get_parent(), m.global_position + Vector3.UP * (float(m.spec.h) + 0.4), "Attack!", Color(1.0, 0.8, 0.35), 1.1)
	else:
		m.order_heel()
		FX.popup(p.get_parent(), m.global_position + Vector3.UP * (float(m.spec.h) + 0.4), "Heel", Color(0.7, 0.9, 0.75), 1.0)
	p._snd("swing", -6.0, 1.9)

static func heal(p) -> void:
	var m = p.partner
	if not valid(m):
		return
	var col := Color(0.5, 1.0, 0.6)
	var host: Node = p.get_parent()
	if m.fainted:
		m.get_up(REVIVE_HEAL)
	else:
		m.heal_frac(HEAL_FRAC * p.faith_mult())
	FX.pillar(host, m.global_position, col, 0.8, 3.0)
	SFX.rise(host, m.global_position, col, 14, 0.9)
	FX.burst(host, m.global_position + Vector3.UP * float(m.spec.h) * 0.6, col, 14, 2.5)
	p._snd("levelup", -6.0, 1.3)

# ---------- the partner in the world ----------

static func snapshot(m) -> Dictionary:
	return {"kind": m.kind, "level": int(m.stats.level), "xp": int(m.stats.xp), "hp": float(m.stats.hp), "seed": int(m.seed_v),
		"faint": float(m.faint_t) if m.fainted else -1.0}

static func data_ok(d) -> bool:
	if not (d is Dictionary) or d.is_empty():
		return false
	var Monster = load("res://scripts/monster.gd")
	return str(d.get("kind", "")) in Monster.KINDS

# a node for saved data, next to the player; null when the data is not a partner
static func spawn(p, d: Dictionary) -> Node3D:
	if not data_ok(d):
		return null
	var Monster = load("res://scripts/monster.gd")
	var m: Node3D = Monster.new()
	p.get_parent().add_child(m)
	m.setup(str(d.kind), p.global_position, int(d.get("seed", 1)))
	m.become_partner(p, d)
	m.warp_to_player(false)
	return m

# a spot behind and beside the player that can be stood on and is not through a wall; the player's own spot when none is
static func spot_near(p, slot := 0) -> Vector3:
	var fwd := Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, p.yaw) * Vector3.RIGHT
	var offs := [right * 1.2 - fwd * 2.0, -right * 1.2 - fwd * 2.0, -fwd * 2.4, right * 2.0, -right * 2.0, -fwd * 1.0]
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var chest: Vector3 = p.global_position + Vector3.UP * 0.9
	for k in offs.size():
		var o: Vector3 = offs[(k + slot) % offs.size()]
		var c: Vector3 = p.global_position + o
		var wall := PhysicsRayQueryParameters3D.create(chest, c + Vector3.UP * 0.9, 1)
		if not space.intersect_ray(wall).is_empty():
			continue
		var down := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 3.0, c + Vector3.DOWN * 6.0, 1)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		var at: Vector3 = hit.position
		if hit.normal.y < 0.7 or at.y < World.SEA_Y + 0.1 or absf(at.y - p.global_position.y) > 3.5:
			continue
		return at + Vector3.UP * 0.05
	return p.global_position
