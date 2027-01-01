extends Node
# The camps of the new land (MX.2 stage B; world.gd CAMPS entries with a seventh field): filled when you come within FILL_R, emptied beyond DROP_R (so
# they cost nothing from across the map), refilled by the same 20 s check as the old camps, never within NEAR of you. A camp with a "path" is a pack:
# its members walk the loop round a shared point and fight as one. Nothing is saved.

const Monster := preload("res://scripts/monster.gd")
const World := preload("res://scripts/world.gd")
const FILL_R := 170.0
const DROP_R := 200.0
const NEAR := 35.0                   # never appears this close to the player (as the old camps)
const TICK := 0.25                   # packs step at this rate; the fill and drop check every fourth
const STRAGGLE := 8.0                # seconds a pack waits for one that cannot keep up

var main: Node
var dormant := true                  # a test can keep every camp filled
var clock := 0.0                     # game seconds (paused time does not count towards a respawn)
var t := 0.0
var ticks := 0

static func is_zone(def: Array) -> bool:
	return def.size() > 6

# the level its monsters are (an elite two more): fixed for the giant, else by the distance from town
static func level_of(def: Array) -> int:
	var opt: Dictionary = def[6]
	return int(opt.get("lv", World.camp_level(def[1])))

static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE

# per drawn frame, not per physics step: a slow frame runs several steps and would spawn several
func _process(_dt: float) -> void:
	_spawn_next()

func _physics_process(dt: float) -> void:
	clock += dt
	t += dt
	if t < TICK:
		return
	t = 0.0
	ticks += 1
	for c in main.camps:
		if not is_zone(c.def):
			continue
		if c.def[6].has("path"):
			_pack(c, TICK)
		if ticks % 4 == 0:
			_watch(c)

func _state(c: Dictionary) -> void:
	if c.has("slots"):
		return
	var n: int = (c.def[6].mix as Array).size()
	var slots: Array = []
	slots.resize(n)
	var dead: Array = []
	dead.resize(n)
	dead.fill(-1.0e9)
	c["slots"] = slots
	c["dead_at"] = dead
	c["asleep"] = true
	if c.def[6].has("path"):
		var path: Array = c.def[6].path
		c["anchor"] = path[0]
		c["next"] = 1
		c["wait"] = 0.0

# where its monsters are now: the centre, or the pack's point
func _at(c: Dictionary) -> Vector2:
	return c.get("anchor", c.def[1])

# whether a slot's monster is gone (dead or tamed); a death is remembered for a camp with a long respawn
func _check_slot(c: Dictionary, i: int) -> void:
	var m = c.slots[i]
	if m == null:
		return
	if is_instance_valid(m) and m.alive() and not m.tamed:
		return
	if not (is_instance_valid(m) and m.tamed):
		c.dead_at[i] = clock
	c.slots[i] = null

func _alive(c: Dictionary) -> Array:
	var out: Array = []
	for i in c.slots.size():
		_check_slot(c, i)
		if c.slots[i] != null:
			out.append(c.slots[i])
	c.alive = out
	return out

# far away: free them; come near after that: fill at once
func _watch(c: Dictionary) -> void:
	_state(c)
	var alive := _alive(c)
	if main.interior_node.inside != "":                      # the rooms stand elsewhere: leave the street as it is
		return
	var d := flat(main.player.global_position).distance_to(_at(c))
	if dormant and d > DROP_R:
		if not c.asleep:
			for m in alive:
				_free(m)
			c.slots.fill(null)
			c.alive = []
			c.asleep = true
			c.want = false
	elif c.asleep and (d <= FILL_R or not dormant):
		c.asleep = false
		fill(c)

func _free(m: Node3D) -> void:
	var p = main.player
	if p.lock_target == m:
		p.lock_target = null
	if p.get("aim_mon") == m:
		p.aim_mon = null
	m.queue_free()

# asks for the empty places to be filled (the 20 s check of main.gd and the first fill on coming near)
func fill(c: Dictionary) -> void:
	_state(c)
	_alive(c)
	c.want = not c.asleep

# one monster a frame: a whole camp (or two) made at once would freeze the picture for a moment
func _spawn_next() -> void:
	if main.interior_node.inside != "":
		return
	for c in main.camps:
		if c.get("want", false):
			if _spawn_one(c):
				return
			c.want = false

# fills the first empty place that can be; false when there is none
func _spawn_one(c: Dictionary) -> bool:
	_alive(c)
	if flat(main.player.global_position).distance_to(_at(c)) < NEAR:
		return false
	var opt: Dictionary = c.def[6]
	for i in (opt.mix as Array).size():
		if c.slots[i] != null or clock - float(c.dead_at[i]) < float(opt.get("respawn", 0.0)):
			continue
		var q = spawn_point(c)
		if q == null:
			continue
		var m: CharacterBody3D = Monster.new()
		var elite: bool = int(opt.get("elite", -1)) == i
		var at: Vector2 = q
		var pos := Vector3(at.x, World.height(at.x, at.y) + 0.2, at.y)
		m.position = pos                               # placed before it enters the world: added at the origin and moved, the physics sweeps it across the town (12 ms)
		main.add_child(m)
		m.setup(str(opt.mix[i]), pos, randi(), elite)
		m.set_camp_level(level_of(c.def) + (2 if elite else 0))
		m.wander_r = float(opt.get("wander", 6.0))
		m.target = m._wander_point()                    # its first stroll too keeps close
		m.player = main.player
		if opt.has("path"):
			m.tether = true
			m.pack_off = at - _at(c)
		c.slots[i] = m
		_alive(c)
		return true
	return false

# a free spot in the camp's ring: on dry, gentle ground in bounds, outside the town, under open sky, and not near the player. null if none was found.
func spawn_point(c: Dictionary) -> Variant:
	var ring: Vector2 = c.def[5]
	var centre := _at(c)
	var pp := flat(main.player.global_position)
	for i in 16:
		var a := randf() * TAU
		var q: Vector2 = centre + Vector2(cos(a), sin(a)) * randf_range(ring.x, ring.y)
		if q.distance_to(pp) >= NEAR and ground_ok(main, q):
			return q
	return null

# dry, under 35 degrees, inside the playable land and outside the wall, with nothing (rock, tree, house) over it
static func ground_ok(game: Node, q: Vector2) -> bool:
	var h := World.height(q.x, q.y)
	if h < World.SEA_Y + 0.6 or World.slope(q.x, q.y) > 0.69 or not World.playable(q.x, q.y) or World.in_town(q.x, q.y):
		return false
	var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 30.0, q.y), Vector3(q.x, h - 3.0, q.y), 1)
	var hit: Dictionary = game.player.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == game.level_node.terrain_body

# a pack: one fights, all fight; else the shared point walks the loop, waiting for them, and they follow it
func _pack(c: Dictionary, dt: float) -> void:
	_state(c)
	var alive := _alive(c)
	if alive.is_empty():
		return
	var p = main.player
	var fighting: bool = alive.any(func(m): return m.state == "chase")
	if fighting:
		if p.is_alive():
			for m in alive:
				if m.state == "wander" and m.soothed_t <= 0.0 and m.blind_t <= 0.0:
					m.state = "chase"
					m.aggro = true
		return
	if alive.any(func(m): return m.state != "wander"):
		return
	var path: Array = c.def[6].path
	var to: Vector2 = path[c.next]
	var anchor: Vector2 = c.anchor
	var late: Array = alive.filter(func(m): return flat(m.global_position).distance_to(anchor + m.pack_off) > 7.0)
	if late.is_empty():
		c.wait = 0.0
		var speed := 99.0
		for m in alive:
			speed = minf(speed, float(m.spec.walk))
		anchor = anchor.move_toward(to, speed * 0.85 * dt)
		c.anchor = anchor
		if anchor.distance_to(to) < 0.5:
			c.next = (int(c.next) + 1) % path.size()
	else:
		c.wait += dt
		if c.wait > STRAGGLE:                                 # stuck on something: brought up, if you are not looking on from close
			for m in late:
				var q: Vector2 = anchor + m.pack_off
				if flat(p.global_position).distance_to(flat(m.global_position)) > 25.0 and ground_ok(main, q):
					m.global_position = Vector3(q.x, World.height(q.x, q.y) + 0.2, q.y)
			c.wait = 0.0
	for m in alive:
		var q: Vector2 = c.anchor + m.pack_off
		m.home = Vector3(q.x, World.height(q.x, q.y), q.y)
