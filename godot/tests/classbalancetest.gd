extends "res://tests/archbase.gd"
# Headless, real keys (PLANS.md "MX.1b"): every first class (and the Monk) measured the same way. Level 10, the same stats, a frozen dummy
# with no defence, 20 game seconds per mode: plain attack, then a rotation (arts off cooldown, SP / MP spent as in play). Prints each class
# as a share of the Swordsman's 4-hit combo, checks the bands, the melee guard and stagger, and what the trial yeti and the bounties take.
# Run: bash tools/test.sh classbalance
const Arts := preload("res://scripts/arts.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Classes := preload("res://scripts/classes.gd")
const Monster := preload("res://scripts/monster.gd")

const SECS := 20.0
# the arts each rotation presses, best first (heals, barriers, traps and no-damage arts are left out)
const ROTATION := {
	"swordsman": ["war_cry", "whirlwind", "power_slash"],
	"monk": ["rush_combo", "ki_blast", "holy_smite"],
	"thief": ["backstab"],
	"archer": ["charged_shot", "multishot"],
	"mage": ["thunder", "ice_lance", "fire_bolt"],
	"acolyte": ["holy_smite"],
	"tamer": [],
}
var burned := 0.0                        # Fire Bolt's burn: the frozen dummy never ticks it, so the test does
var burn_on: Node3D = null

func _process(_dt: float) -> bool:
	return false

func _initialize() -> void:
	super()
	physics_frame.connect(func():
		if burn_on != null and is_instance_valid(burn_on) and burn_on.burn_t > 0.0:
			var dt := root.get_physics_process_delta_time()
			burned += burn_on.burn_dps * dt
			burn_on.burn_t -= dt)

# one plain attack as a player mashes it
func plain(mode: String) -> void:
	match mode:
		"full":
			key(KEY_F, true)
			await until(func() -> bool: return p.atk_t >= 0.8 and p.atk_kind == "shot")
			key(KEY_F, false)
			await until(func() -> bool: return p.atk_t < 0.0)
		_:
			await tap(KEY_F, 3)
			await frames(2)

# the slot (0-based) of the next art of the rotation that is off cooldown and paid for, -1 for none
func ready_art(ids: Array) -> int:
	var bar: Array = p.arts_bar()
	for id in ids:
		for i in bar.size():
			if bar[i][0] == id:
				var a: Dictionary = bar[i][1]
				if float(p.art_cd.get(id, 0.0)) <= 0.0 and p.stats.sp >= float(a.sp) and p.stats.mp >= p.art_mp(a):
					return i
	return -1

func use(slot: int) -> void:
	var id: String = p.arts_bar()[slot][0]
	var k: Key = (KEY_1 + slot) as Key
	if id == "charged_shot":
		key(k, true)
		await frames(3)                      # the press must land first: charge_stage still reads the last shot's
		await until(func() -> bool: return p.atk_kind == "charge" and p.charge_stage >= 3)
		key(k, false)
	else:
		await tap(k, 2)
	await until(func() -> bool: return p.atk_t < 0.0 and p.cast.is_empty(), 6.0)

var avg_blow := 0.0                         # the last measure()'s average blow, crits taken out

# damage per second of game time on a dummy. `mode` is how the plain attack is pressed; `rot` lists arts to use when ready ("" mode: arts only)
func measure(cls: String, mode: String, rot: Array, secs := SECS, weapon := "") -> float:
	await ready_up(cls)
	if cls == "wanderer":                         # measured last: drop the skill levels the other classes' arrows and swings built up
		p.skills = {}
		p.skill_nodes = []
	if weapon != "":                              # the Adventurer picks up another weapon; Blast is learned
		p.eq.slots.main = weapon
		p.refresh_gear()
		if "blast" in rot:
			p.skill_nodes = ["blast"]
		await frames(10)
	var m := dummy("goblin", ahead(2.0))
	burn_on = m
	burned = 0.0
	await frames(5)
	p.lock_target = m
	await frames(30)
	p.stats.full()
	p.stats.set("mp", p.stats.max_mp())
	seed(4321)
	m.got.clear()
	var t0 := clock
	while clock - t0 < secs:
		var slot := -1
		if not rot.is_empty() and p.atk_t < 0.0 and p.cast.is_empty() and p.recover_t <= 0.0 and p.hurt_stun <= 0.0:
			slot = ready_art(rot)
		await physics_frame                  # every turn yields: a loop with no frame can never be ended by --quit-after
		if slot >= 0:
			await use(slot)
		elif mode == "" or (not rot.is_empty() and ready_art(rot) >= 0):
			await frames(2)                       # let the swing in hand end, so the art can go
		else:
			await plain(mode)
	var took := clock - t0
	await game_wait(1.0)                                 # the last arrow or bolt lands
	burn_on = null
	var out := (total(m) + burned) / took
	avg_blow = 0.0                                   # the average blow with its crit taken out: what gear and class give, without the dice
	for g in m.got:
		avg_blow += float(g[0]) / (1.6 if g[1] else 1.0)
	avg_blow /= maxf(1.0, m.got.size())
	print("  %-9s %-9s %6.0f damage in %4.1f s = %5.1f dps (%d blows, burn %.0f) [wall %d s]" % [cls, mode if rot.is_empty() else "rotation", total(m) + burned, took, out, m.got.size(), burned, Time.get_ticks_msec() / 1000])
	m.queue_free()
	await frames(3)
	return out

# the partner alone: the tamer stands, commands it when Command is ready, and only the partner's blows land
func partner_dps() -> float:
	await ready_up("tamer")
	var m := dummy("goblin", ahead(3.0))
	await frames(5)
	p.partner_data = {"kind": "wolf", "level": 10, "seed": 3}
	p.partner = Tamer.spawn(p, p.partner_data)
	p.lock_target = m
	await frames(60)
	seed(4321)
	m.got.clear()
	var t0 := clock
	while clock - t0 < SECS:
		var slot := ready_art(["command"]) if p.atk_t < 0.0 else -1
		if slot >= 0:
			await use(slot)
		else:
			await frames(4)
	var took := clock - t0
	var out := total(m) / took
	print("  tamer     partner   %6.0f damage in %4.1f s = %5.1f dps (%d blows)" % [total(m), took, out, m.got.size()])
	if Tamer.valid(p.partner):
		p.partner.queue_free()
	p.partner = null
	p.partner_data = {}
	m.queue_free()
	await frames(3)
	return out

# the mean damage of one blow of power `mult` against a monster with its own defence and resistances (the game's own _hit)
func blow(m: Node3D, mult: float, type: String, src: String, n := 200) -> float:
	var sk: Dictionary = p.skills.duplicate(true)
	var s := 0.0
	seed(99)
	for i in n:
		m.stats.hp = 1.0e7
		var before: int = m.got.size()
		p._hit(m, mult, 0.0, 0.0, type, 0.0, src)
		s += float(m.got[before][0])
	p.skills = sk
	return s / n

# a target with its real stats (only its HP raised)
func real_dummy(kind: String) -> Array:
	var m := dummy(kind, ahead(3.0))
	var ref := Monster.new()
	main.add_child(ref)
	ref.setup(kind, ahead(40.0), 5)
	m.stats.base = ref.stats.base.duplicate()
	m.stats.resist = ref.stats.resist.duplicate()
	var hp: float = ref.stats.max_hp()
	ref.queue_free()
	return [m, hp]

# the plain blow of each class against a real goblin, and what the trial yeti and the bounties take an archer and a mage
func bosses() -> void:
	print("\nOne plain blow on a real goblin (defence and resistances), level 10:")
	for c in ["swordsman", "monk", "thief", "archer", "mage", "acolyte", "tamer"]:
		await ready_up(c)
		var r := real_dummy("goblin")
		var v := 0.0
		if c == "archer":
			v = blow(r[0], p.BOW_MULT, "pierce", "arrow")
		elif c == "mage":
			v = blow(r[0], float(Arts.ARTS.fire_bolt.get("mult", 2.2)), "fire", "spell")
		else:
			v = blow(r[0], 1.0, "slash" if c != "monk" and c != "acolyte" else "blunt", "")
		print("  %-9s %5.1f (%s)" % [c, v, "full draw" if c == "archer" else ("Fire Bolt" if c == "mage" else "combo hit 1")])
		r[0].queue_free()
		await frames(2)
	print("\nTrial yeti and bounties (blows / seconds; archer: full draws, 1.05 s each; mage: Fire Bolts, 1.2 s each):")
	for e in [["yeti", 10], ["greyfang", 8], ["king_wobble", 6], ["skrag", 9], ["old_rattlebones", 10]]:
		var line := "  %-16s Lv%-2d " % [e[0], e[1]]
		for c in ["archer", "mage"]:
			await ready_up(c, int(e[1]))
			var r := real_dummy(str(e[0]))
			var v: float = blow(r[0], p.BOW_MULT, "pierce", "arrow") if c == "archer" else blow(r[0], float(Arts.ARTS.fire_bolt.get("mult", 2.2)), "fire", "spell")
			var n := ceili(float(r[1]) / v)
			line += "| %s %3d blows %4.0f s (%.0f HP, %.1f a blow) " % [c, n, n * (1.05 if c == "archer" else 1.2), r[1], v]
			r[0].queue_free()
			await frames(2)
		print(line)

# the same monster blow, the same pdef: how much HP each class loses
func guard_loss(cls: String) -> float:
	await ready_up(cls)
	p.stats.armor = 0.0
	p.stats.base.VIT = 10
	p.stats.full()
	p.iframe = 0.0
	p.poise_t = 0.0
	var hp0: float = p.stats.hp
	p.take_hit(40.0, false, p.global_position + Vector3(0, 0, -2))
	return hp0 - p.stats.hp

# the stagger a goblin takes from a blow of `cls`: its first combo hit, or a full-draw arrow
func stagger_of(cls: String) -> float:
	await ready_up(cls)
	var m := dummy("goblin", ahead(2.0))
	await frames(5)
	p.lock_target = m
	await frames(20)
	var t := 0.0
	if cls == "archer":
		key(KEY_F, true)
		await until(func() -> bool: return p.atk_t >= 0.85)
		key(KEY_F, false)
	else:
		await tap(KEY_F, 3)
	await until(func() -> bool: return m.got.size() > 0)
	t = m.stagger
	await until(func() -> bool: return p.atk_t < 0.0)
	m.queue_free()
	await frames(3)
	return t

func _run() -> void:
	await boot()
	var t := {}                                  # class -> {"plain": dps, "rot": dps}
	t["swordsman"] = {"plain": await measure("swordsman", "combo", []), "rot": await measure("swordsman", "combo", ROTATION.swordsman)}
	for c in ["monk", "thief", "acolyte", "tamer"]:
		t[c] = {"plain": await measure(c, "combo", []), "rot": await measure(c, "combo", ROTATION[c])}
	t["archer"] = {"plain": await measure("archer", "full", [])}
	var archer_blow := avg_blow
	t.archer["rot"] = await measure("archer", "full", ROTATION.archer)
	t["mage"] = {"plain": await measure("mage", "combo", []), "rot": await measure("mage", "", ROTATION.mage), "long": await measure("mage", "", ROTATION.mage, 60.0)}
	var part: float = await partner_dps()
	# the Adventurer: its sword, its bow, and the tree art Blast with a staff in hand
	var adv_sword: float = await measure("wanderer", "combo", [])
	var adv_bow: float = await measure("wanderer", "full", [], SECS, "wooden_bow")                   # the Archer's starter bow too
	var adv_blow := avg_blow
	var adv_blast: float = await measure("wanderer", "", ["blast"], SECS, "oak_staff")
	var sword: float = t.swordsman.plain
	var pct := func(v: float) -> float: return v / sword * 100.0
	print("\nCLASS BALANCE (% of the Swordsman's 4-hit combo, %.1f dps)" % sword)
	print("class      plain        rotation")
	for c in ["swordsman", "monk", "thief", "archer", "mage", "acolyte", "tamer"]:
		var r: Dictionary = t[c]
		print("%-9s %5.0f%% %5.1f  %5.0f%% %5.1f" % [c, pct.call(r.plain), r.plain, pct.call(r.rot), r.rot])
	print("adventurer    sword %.0f%% %.1f, bow %.0f%% %.1f, Blast %.0f%% %.1f" % [pct.call(adv_sword), adv_sword, pct.call(adv_bow), adv_bow, pct.call(adv_blast), adv_blast])
	print("mage 60 s     %5.0f%% %5.1f (MP running dry, then regen)" % [pct.call(t.mage.long), t.mage.long])
	print("tamer partner %5.0f%% %5.1f (wolf Lv10, Command)" % [pct.call(part), part])
	print("")
	var band := func(name: String, v: float, lo: float, hi: float) -> void:
		var x: float = pct.call(v)
		check(x >= lo and x <= hi, "%s is %.0f-%.0f%% of the sword combo (%.0f%%)" % [name, lo, hi, x])
	band.call("Monk combo", t.monk.plain, 85, 105)
	band.call("Thief sustained", t.thief.plain, 75, 95)
	check(t.thief.rot > t.thief.plain, "Thief's backstabs lift it above its sustained rate (%.0f%% > %.0f%%)" % [pct.call(t.thief.rot), pct.call(t.thief.plain)])
	band.call("Archer full draws", t.archer.plain, 35, 45)
	check(adv_sword < sword, "Adventurer's sword is below the Swordsman's (%.0f%%)" % pct.call(adv_sword))
	check(adv_blow <= archer_blow * 0.9, "Adventurer's arrow is at most 90%% of the Archer's with the same bow (%.1f against %.1f, crits out: %.0f%%)" % [adv_blow, archer_blow, adv_blow / maxf(1.0, archer_blow) * 100.0])
	check(adv_blast <= t.mage.rot, "Adventurer's Blast is at or below the Mage (%.0f%% <= %.0f%%)" % [pct.call(adv_blast), pct.call(t.mage.rot)])
	band.call("Archer rotation", t.archer.rot, 50, 65)
	band.call("Mage sustained (20 s of spells)", t.mage.rot, 45, 65)
	check(t.mage.long < t.mage.rot, "Mage is limited by MP (%.0f%% over 60 s)" % pct.call(t.mage.long))
	band.call("Acolyte rotation", t.acolyte.rot, 38, 52)
	band.call("Acolyte plain", t.acolyte.plain, 25, 52)
	band.call("Tamer own", t.tamer.rot, 32, 48)
	band.call("Tamer partner", part, 22, 38)
	# ---- the melee edge ----
	var base_loss: float = await guard_loss("archer")
	for c in ["swordsman", "monk", "knight", "guardian", "grandmaster"]:
		var loss: float = await guard_loss(c)
		var less: float = (1.0 - loss / base_loss) * 100.0
		check(less >= 9.5 and less <= 15.5, "%s takes 10-15%% less than an Archer (%.0f against %.0f, %.0f%% less)" % [c, loss, base_loss, less])
	var arrow: float = await stagger_of("archer")
	for c in ["swordsman", "monk", "thief", "tamer", "acolyte"]:
		var s: float = await stagger_of(c)
		check(s >= arrow * 1.3, "%s's hit staggers a goblin %.2f s, a full-draw arrow %.2f s (x%.2f)" % [c, s, arrow, s / arrow])
	await bosses()
	done()
