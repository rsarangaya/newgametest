extends RefCounted
# The livelier guild hall (M4.6c): the extra people as data, the arguers' lines and the seated adventurers' remarks.
# interior.gd builds the room and calls build() once and tick() while the player is inside.

# at / look: hall-local (x, z); none stands on the door, the desk, the board spot or the crystal
const PEOPLE := [
	{"model": "folk_scout", "race": "elf", "at": Vector2(-5.5, 0.3), "look": Vector2(-4.3, 0.4), "clip": "Idle_Talking", "title": "the elf with the maps", "argue": 0,
		"lines": {"default": ["The north road is quickest. I've walked it.", "Never trust a dwarf's map. Or a man's."],
			"F": ["Novice, tell him the north road is quickest.", "Stay on the roads until you're sure of yourself."],
			"E": ["An Apprentice? Then you know the north road is quickest.", "You've seen the den. Good."]}},
	{"model": "folk_labourer", "race": "", "at": Vector2(-4.3, 0.4), "look": Vector2(-5.5, 0.3), "clip": "Idle_Talking", "title": "the stubborn mercenary", "argue": 1,
		"lines": {"default": ["East through the meadow. Fewer wolves.", "I've argued with that elf for three days."],
			"F": ["Don't take sides, kid. You'll only regret it.", "Meadow path. Fewer teeth."],
			"E": ["You've been out there. Tell her the meadow's safer.", "Rank E and still alive: a good sign."]}},
	{"model": "folk_weaver", "race": "cat", "at": Vector2(4.3, 4.2), "look": Vector2(3.8, 4.9), "clip": "Idle", "reads": true, "title": "the woman reading the board",
		"lines": {"default": ["Herbs, rats, goblins... the board never empties.", "Read the fine print before you sign."],
			"F": ["Start with the herbs. Nobody dies picking herbs.", "Take one job at a time, Novice."],
			"E": ["The goblin jobs pay better. You can manage them now.", "Keep an eye on the exam notices."]}},
	{"model": "folk_baker", "race": "wolf", "at": Vector2(2.4, 4.5), "look": Vector2(3.0, 4.9), "clip": "Idle", "reads": true, "title": "the courier checking the board",
		"lines": {"default": ["I only take what's on my way. Saves boots.", "Nothing for a courier today."],
			"F": ["Herbs are easy coin. Go on, take it.", "New card? Read the rank letter first."],
			"E": ["E rank already? The good ones are yours.", "Deliveries pay, if you like walking."]}},
	{"model": "folk_farmer", "race": "dwarf", "at": Vector2(6.0, 0.8), "look": Vector2(2.0, 0.0), "clip": "Consume", "title": "the dwarf by the barrel",
		"lines": {"default": ["Good ale. Bad company. Best hall in Aldwick.", "Ironhand's steel is honest. So is his price."],
			"F": ["Buy a helmet before you buy ale, lad or lass.", "Slimes! Ha. Start with slimes."],
			"E": ["E rank. That earns you a mug. Not mine.", "Get a second blade. You'll thank me."]}},
]
const BARREL := Vector2(6.75, 1.5)          # beside the dwarf

const ARGUE := [["The north road. Always.", "The meadow. Ask the wolves."], ["You got lost twice last week.", "Once. The second was a shortcut."],
	["Elves walk in circles for centuries.", "And mercenaries walk into walls."], ["Fine, we flip a coin.", "Your coin has two heads."]]
const NEAR := 12.0

static func build(interior: Node, r: Dictionary) -> void:
	var talkers := [null, null]
	for d in PEOPLE:
		var at := Vector3(d.at.x, 0, d.at.y)
		var s: Node3D = interior._person(r, d.model, at, Vector3(d.look.x, 0, d.look.y), d.clip, d.title, d.lines, true, 0.93, d.race)
		if d.has("reads"):
			interior.guild.beside.append(s)
		if d.has("argue"):
			talkers[int(d.argue)] = s
	interior._barrel(r, Vector3(BARREL.x, 0, BARREL.y))
	var seated: Array = []
	for p in r.people:
		if p.loop_clip == "Sitting_Talking":
			seated.append(p)
	r["chatter"] = {"talkers": talkers, "seated": seated, "argue_t": 3.0, "turn": 0, "seat_t": 8.0, "seat_i": 0}

# one bubble at a time: they are a fixed size on screen and would run into each other
static func _quiet(c: Dictionary) -> bool:
	return (c.talkers as Array).all(func(s): return s.say_t <= 0.0) and (c.seated as Array).all(func(s): return s.say_t <= 0.0)

static func tick(r: Dictionary, player: Node3D, dt: float) -> void:
	var c: Dictionary = r.chatter
	var rank := str(player.guild.get("rank", ""))
	c.argue_t -= dt
	if c.argue_t <= 0.0:
		c.argue_t = randf_range(6.0, 9.0)
		var a: Node3D = c.talkers[0]
		if player.global_position.distance_to(a.global_position) < NEAR:
			var turn: int = c.turn
			var who: Node3D = c.talkers[turn % 2]
			if _quiet(c):
				who.speak(ARGUE[(turn / 2) % ARGUE.size()][turn % 2], 4.0)
				c.turn = turn + 1
	c.seat_t -= dt
	if c.seat_t <= 0.0:
		c.seat_t = randf_range(9.0, 14.0)
		var s: Node3D = c.seated[int(c.seat_i) % c.seated.size()]
		c.seat_i = int(c.seat_i) + 1
		if player.global_position.distance_to(s.global_position) < NEAR:
			var ls: Array = s.lines_for(rank)
			if not ls.is_empty() and _quiet(c):
				s.speak(ls[int(c.seat_i) % ls.size()], 4.0)
