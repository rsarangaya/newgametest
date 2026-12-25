extends SceneTree
# Windowed: the tavern bully (M4.4b, bully.gd). A registered rank F newcomer is called out once per visit to The Sleeping Slime; two talks within 15 s start the
# brawl outside the inn (Brann 4 to 7 m away); one talk then 16 s does not. Rank E, unregistered and a won fight: no brawl. Loss: HP floors at 1, alive, no respawn, no
# title, Brann removed. Win: he yields (no death, no XP from the monster path, no loot, no kill), title, "won", +80 XP, friendly lines. Forfeit at 25 m. The Tamer's
# partner never attacks him. Save and reload keep titles and bully; an old save loads. The player frame shows his name and rank.
# Run: godot --path godot --quit-after 36000 -s res://tests/bullytest.gd -- <dir>
const Quests := preload("res://scripts/quests.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Monster := preload("res://scripts/monster.gd")
const Tamer := preload("res://scripts/tamer.gd")
const World := preload("res://scripts/world.gd")
const Stats := preload("res://scripts/stats.gd")
var out := "user://bully"
var fails := 0
var main: Node
var p
var I
var B

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

func wait(t: float) -> void:
	await create_timer(t, true).timeout

func key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)

func tap(k: Key) -> void:
	key(k, true)
	await process_frame
	await process_frame
	key(k, false)
	await wait(0.2)

# a registered player (rank "" = not registered)
func reg(rank: String, won := false) -> void:
	p.guild = {}
	if rank != "":
		p.guild = {"name": "Aria", "rank": rank, "points": 10, "registered": "Day 1", "branch": "Aldwick"}
	if won:
		p.guild["bully"] = "won"
		p.guild["titles"] = ["Tavern Brawler"]
	B.lost = false

func brann_s() -> Node3D:
	return I.rooms["inn"].bully

# into the inn and next to Brann, facing him
func go_inn(wait_s := 1.4) -> void:
	I.enter("inn")
	await wait(wait_s)

func stand_by_brann() -> void:
	var r: Dictionary = I.rooms["inn"]
	var lp: Vector3 = r.node.to_local(brann_s().global_position)         # he may have stepped out to call you (bully.gd _step_out)
	var at: Vector3 = r.node.to_global(Vector3(lp.x + (-1.3 if lp.x > 0.0 else 1.3), 0.05, lp.z))
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-(brann_s().global_position.x - at.x), -(brann_s().global_position.z - at.z))
	await wait(0.3)

# leaves for the street (if inside) and waits for the fade
func to_street() -> void:
	if I.inside != "":
		I.leave()
		await wait(1.2)

func say_of(s: Node3D) -> String:
	return str(s.say.text)

func inn_door() -> Vector3:
	for b in I.buildings:
		if b.id == "inn":
			return b.door_out
	return Vector3.ZERO

# two E presses at Brann: the taunt, then the challenge taken
func two_talks() -> void:
	await stand_by_brann()
	await tap(KEY_E)
	await tap(KEY_E)

func finish_brawl() -> void:                                      # lets a running brawl end the clean way (forfeit by distance not used: a hit that knocks down)
	if B.fighting() and is_instance_valid(B.brann):
		p.stats.hp = 5.0
		p.take_hit(9999.0, false, B.brann.global_position, B.brann)
	await wait(4.2)

func _run() -> void:
	await wait(5.0)
	var S = load("res://scripts/settings.gd")
	S.defaults()
	S.apply_keys()
	main.hud_node.playing = true
	main.hud_node.hint_t = 0.0
	p = main.player
	I = main.interior_node
	B = main.bully_node
	for m in get_nodes_in_group("monsters"):
		m.set_physics_process(false)
		m.hide()
	p.stats.set_class("swordsman")
	p.stats.level = 6
	p.equip_class()                                               # the class's starter weapon, so the hit numbers are a real player's
	p.stats.full()
	check(B != null and not B.is_processing(), "the bully node exists and does not run per frame outside a brawl")
	var s := brann_s()
	check(s != null and s.title == "Brann the Boulder" and s.has_meta("bully"), "Brann stands in the inn (title '%s')" % s.title)
	var lp: Vector3 = I.rooms["inn"].node.to_local(s.global_position)
	check(lp.x > 3.0 and lp.z < -2.5, "...at the bar end nearest the door (%.1f, %.1f)" % [lp.x, lp.z])

	# ---------- (1) rank F: the call-out, the taunt, the brawl ----------
	reg("F")
	await go_inn(2.6)
	check(I.inside == "inn" and B.calls == 1, "rank F: walking in makes Brann call out once (calls %d)" % B.calls)
	check(say_of(s).begins_with("Oi, Novice"), "...his bubble says '%s'" % say_of(s))
	await wait(3.0)
	check(B.calls == 1, "...and not again while you stay")
	await stand_by_brann()
	check(I.rooms["inn"].bully == s, "(Brann is the nearest talker)")
	await tap(KEY_E)
	check(say_of(s).contains("Step outside") and not B.fighting() and I.inside == "inn", "first talk: the taunt ('%s'), no brawl yet" % say_of(s))
	await tap(KEY_E)
	await wait(1.2)
	check(B.fighting() and I.inside == "" and p.brawl, "second talk: the brawl starts, you are outside, brawl flag on")
	var door: Vector3 = inn_door()
	var dd: float = Vector2(p.global_position.x - door.x, p.global_position.z - door.z).length()
	check(dd < 3.0, "...you stand by the inn door (%.1f m)" % dd)
	var br = B.brann
	var d: float = p.global_position.distance_to(br.global_position) if br != null and is_instance_valid(br) else -1.0
	check(br != null and br.kind == "bully" and d >= 4.0 and d <= 7.0, "...Brann (kind bully) stands %.1f m away" % d)
	check(br != null and br.is_in_group("monsters") and br.spec.name == "Brann the Boulder" and br.stats.level == 8, "...Brann the Boulder, level %d" % int(br.stats.level))
	check(B.watchers.size() == 2, "...two spectators watch (%d)" % B.watchers.size())
	check(br.name_lbl != null and br.name_lbl.text == "Brann the Boulder  Lv 8 (Rank D)", "...his name plate '%s'" % br.name_lbl.text)
	p.lock_target = br
	await wait(0.6)
	check(main.hud_node.target_name == "Brann the Boulder", "...the target frame shows his name ('%s')" % main.hud_node.target_name)
	p.lock_target = null
	await wait(0.3)
	check(not main.hud_node.prompt.contains("Enter"), "during the brawl the door prompt is not offered ('%s')" % main.hud_node.prompt)
	await tap(KEY_E)
	I.enter("inn")
	await wait(0.8)
	check(I.inside == "" and B.state == "fight", "...and E or enter() cannot take you into the inn (inside '%s', state '%s')" % [I.inside, B.state])
	print("INFO  Brann HP %d, goblin HP %d, goblin chief HP %d; Brann punch (vs this player) %s; player hit (vs Brann) %s" % [int(br.stats.max_hp()), int(Stats.new(4, {"STR": 8, "VIT": 6, "DEX": 8}).max_hp()), int(Stats.new(7, {"STR": 16, "VIT": 46, "DEX": 8}).max_hp()), punch_range(br), hit_range(br)])
	# he charges and punches: the player loses some HP but stays up
	var hp0: float = p.stats.max_hp()
	p.stats.full()
	var lost_hp := 0.0
	var t := 0.0
	while t < 10.0 and p.stats.hp >= hp0 - 0.5:
		await wait(0.25)
		t += 0.25
	lost_hp = hp0 - p.stats.hp
	check(lost_hp > 0.0 and lost_hp < hp0 * 0.4, "he charged and landed a punch: %d of %d HP (%.0f%%) after %.1f s" % [int(lost_hp), int(hp0), lost_hp / hp0 * 100.0, t])

	# ---------- (3) loss: knocked down, not dead ----------
	var xp0: int = p.stats.xp
	var money0: int = p.money
	var kills0: int = int(p.play.kills)
	p.stats.hp = 12.0
	p.take_hit(500.0, false, br.global_position, br)
	check(p.stats.hp == 1.0 and p.is_alive() and p.dead_t < 0.0, "loss: a hit of 500 on 12 HP leaves 1 HP, alive (hp %.1f)" % p.stats.hp)
	await wait(0.3)
	check(not B.fighting() and B.state == "after", "...the brawl is over (state '%s')" % B.state)
	check(not p.guild.has("titles") and not p.guild.has("bully"), "...no title, nothing saved to the card")
	await wait(4.2)
	check(not is_instance_valid(br) or br.is_queued_for_deletion(), "...Brann is removed")
	check(B.watchers.is_empty() and not p.brawl and not p.brawl_down and B.state == "", "...the spectators and the brawl flag are gone")
	check(p.stats.hp >= 1.0 and p.stats.hp <= 3.0 and p.is_alive() and p.stats.xp == xp0 and p.money == money0 and int(p.play.kills) == kills0, "...HP stays 1, no XP, money or kill changed")
	p.stats.full()
	# the next visit: challenged again, mocked
	await go_inn(2.6)
	check(B.calls == 2 and say_of(s).begins_with("Oi, Novice! Back again"), "the next visit: he calls out again and remembers ('%s')" % say_of(s))
	await stand_by_brann()
	await tap(KEY_E)
	check(say_of(s).begins_with("Back for more"), "...and mocks on the taunt ('%s')" % say_of(s))

	# ---------- (1b) one talk and 16 s: the offer lapses ----------
	await wait(16.0)
	await tap(KEY_E)
	check(not B.fighting() and I.inside == "inn" and say_of(s).contains("Step outside"), "one talk, 16 s, one talk: no brawl, a new taunt")
	check(not p.brawl, "...and the floor is not on")

	# ---------- (5) forfeit at 25 m ----------
	await tap(KEY_E)
	await wait(1.4)
	check(B.fighting(), "(the brawl starts again)")
	var f: Vector3 = Vector3.ZERO
	for b in I.buildings:
		if b.id == "inn":
			f = b.face_out
	var centre: Vector3 = B.centre
	var far := centre + f * 25.0
	p.global_position = Vector3(far.x, World.height(far.x, far.z) + 0.6, far.z)
	p.velocity = Vector3.ZERO
	await wait(1.5)
	check(B.fighting(), "25 m away for 1.5 s: the brawl still runs")
	await wait(2.4)
	check(not B.fighting(), "25 m away for 3+ s: the brawl ends as a forfeit (state '%s')" % B.state)
	await wait(4.2)
	check(not p.brawl and B.state == "" and (B.brann == null), "...cleaned up: flag off, Brann removed")
	p.stats.full()
	# at the door the player can walk in again
	p.global_position = Vector3(door.x, door.y + 0.2, door.z) + f * 1.0
	p.velocity = Vector3.ZERO

	# ---------- (4) win ----------
	p.stats.level = 6
	p.stats.xp = 0
	p.stats.full()
	I.inside = I.inside                                           # (outside here)
	await go_inn_from_street()
	await wait(1.4)
	await two_talks()
	await wait(1.3)
	check(B.fighting(), "(a third brawl)")
	br = B.brann
	var loot_n: int = p.loot.get_child_count()
	var kills1: int = int(p.play.kills)
	var qrev: int = p.quest_rev
	var xp1: int = p.stats.xp
	var lv1: int = p.stats.level
	br.take_hit(br.stats.max_hp() + 50.0, false, p.global_position, "slash")
	await wait(0.3)
	check(br.yielded and br.dead_t < 0.0 and not br.is_in_group("monsters") and not br.alive(), "win: Brann yields at 0 HP (not dying, out of the enemies' group)")
	check(not B.fighting(), "...the brawl is over")
	var g: Dictionary = p.guild
	check(g.get("bully", "") == "won" and (g.get("titles", []) as Array) == ["Tavern Brawler"], "...guild.bully 'won', titles %s" % str(g.get("titles")))
	check(p.stats.xp - xp1 + (p.stats.level - lv1) * 1000 == 80, "...+80 XP once (xp %d -> %d)" % [xp1, p.stats.xp])
	check(int(p.play.kills) == kills1 and p.quest_rev == qrev and p.loot.get_child_count() == loot_n, "...no kill, no quest_kill, no loot")
	await wait(1.0)
	br.take_hit(50.0, false, p.global_position, "slash")
	check(br.stats.hp <= 0.0 and p.stats.xp - xp1 + (p.stats.level - lv1) * 1000 == 80, "...hits on him after that change nothing, no second XP")
	await wait(4.2)
	check(not is_instance_valid(br) or br.is_queued_for_deletion(), "...Brann removed, spectators gone (%d)" % B.watchers.size())
	check(not p.brawl and B.state == "", "...the brawl flag is off")
	# friendly in the inn
	var calls_won: int = B.calls
	await go_inn_from_street()
	await wait(2.2)
	check(B.calls == calls_won, "won: no call-out on the next visit (calls %d)" % B.calls)
	await stand_by_brann()
	await tap(KEY_E)
	check(B.WON_LINES.has(say_of(s)) and not B.fighting(), "...a friendly line ('%s'), no brawl" % say_of(s))
	await tap(KEY_E)
	check(B.WON_LINES.has(say_of(s)) and not B.fighting() and I.inside == "inn", "...and again: still friendly, still no brawl")

	# ---------- (7) save and reload ----------
	var ok: bool = SaveGame.save(p)
	p.guild = {}
	SaveGame.load_into(p)
	check(ok and p.guild.get("bully", "") == "won" and (p.guild.get("titles", []) as Array) == ["Tavern Brawler"], "save and reload keep bully and titles")
	p.guild = {"name": "Old", "rank": "F", "points": 5, "registered": "x", "branch": "Aldwick"}
	SaveGame.save(p)
	p.guild = {"zzz": 1}
	SaveGame.load_into(p)
	check(p.guild.get("rank", "") == "F" and not p.guild.has("titles") and not p.guild.has("bully") and B.challengeable(), "an old save without them loads: no title, challengeable")
	await wait(0.6)                                               # (the load moved the player out of the room: the interior closes it)

	# ---------- (2) rank E, unregistered, won ----------
	reg("E")
	await to_street()
	await go_inn(2.6)
	check(B.calls == calls_won, "rank E: no call-out (calls %d)" % B.calls)
	await stand_by_brann()
	await tap(KEY_E)
	check(say_of(s).contains("Rank E already"), "rank E: a grumble ('%s')" % say_of(s))
	await tap(KEY_E)
	check(not B.fighting() and I.inside == "inn" and not p.brawl, "rank E: talking twice never starts a brawl")
	reg("")
	await to_street()
	await go_inn(2.6)
	check(B.calls == calls_won, "unregistered: no call-out")
	await stand_by_brann()
	await tap(KEY_E)
	check(say_of(s).contains("nobody"), "unregistered: 'nobody' ('%s')" % say_of(s))
	await tap(KEY_E)
	check(not B.fighting() and I.inside == "inn", "unregistered: no brawl")
	reg("F", true)
	await to_street()
	await go_inn(2.6)
	await stand_by_brann()
	await tap(KEY_E)
	await tap(KEY_E)
	check(B.WON_LINES.has(say_of(s)) and not B.fighting() and I.inside == "inn" and B.calls == calls_won, "rank F, won: friendly, no brawl, no call-out")

	# ---------- (6) the Tamer's partner stays out of it ----------
	reg("F")
	p.stats.set_class("tamer")
	p.stats.level = 8
	p.stats.full()
	var w: Node3D = Monster.new()
	main.add_child(w)
	w.setup("wolf", p.global_position + Vector3(2, 0, 0), 5)
	w.player = p
	w.become_partner(p, {})
	p.partner = w
	p.partner_data = Tamer.snapshot(w)
	await wait(0.4)
	await two_talks()
	await wait(1.5)
	check(B.fighting() and Tamer.valid(p.partner), "(brawl with a partner)")
	br = B.brann
	check(w.global_position.distance_to(p.global_position) < 8.0, "...the partner rejoined you outside (%.1f m)" % w.global_position.distance_to(p.global_position))
	var seen := false
	var bhp: float = br.stats.hp
	for i in 16:
		p.last_hit = br                                          # the player "hit" him and he "hit" the player: what a partner reacts to
		p.last_hit_t = Time.get_ticks_msec() * 0.001
		p.last_hurter = br
		p.last_hurter_t = Time.get_ticks_msec() * 0.001
		await wait(0.25)
		if w.foe == br:
			seen = true
	check(not seen and br.stats.hp == bhp, "the partner never picks him as its foe and does not hurt him (hp %d of %d)" % [int(br.stats.hp), int(br.stats.max_hp())])
	check(w.stats.hp >= w.stats.max_hp() - 0.5 and not w.fainted, "...and he does not hurt the partner")
	await finish_brawl()
	p.partner.queue_free()
	p.partner = null
	p.partner_data = {}
	p.stats.set_class("swordsman")

	# ---------- the non-lethal floor leaves with the brawl ----------
	check(not p.brawl, "after every brawl the floor is off")
	p.stats.hp = 5.0
	p.take_hit(500.0, false, p.global_position + Vector3(1, 0, 0), null)
	check(p.dead_t >= 0.0, "outside a brawl the same hit kills (the floor does not leak)")
	p.respawn()
	p.stats.full()
	print("bullytest: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	quit(1 if fails > 0 else 0)

func go_inn_from_street() -> void:
	if I.inside == "inn":
		return
	var f := Vector3.ZERO
	for b in I.buildings:
		if b.id == "inn":
			f = b.face_out
	var dr := inn_door()
	p.global_position = dr + f * 1.0 + Vector3.UP * 0.2
	p.velocity = Vector3.ZERO
	await wait(0.4)
	I.enter("inn")
	await wait(1.4)

func punch_range(br) -> String:
	var lo := 9999.0
	var hi := 0.0
	for i in 40:
		var r: Array = Stats.roll(br.stats, p.stats, float(br.spec.mult), "blunt")
		lo = minf(lo, r[0])
		hi = maxf(hi, r[0])
	return "%d-%d (player max HP %d)" % [int(lo), int(hi), int(p.stats.max_hp())]

func hit_range(br) -> String:
	var lo := 9999.0
	var hi := 0.0
	for i in 40:
		var r: Array = Stats.roll(p.stats, br.stats, 1.0, "slash")
		lo = minf(lo, r[0])
		hi = maxf(hi, r[0])
	return "%d-%d per swing" % [int(lo), int(hi)]
