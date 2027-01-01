extends CharacterBody3D
# Apex-style movement: Source-engine ground acceleration and friction, sprint, slides with a boost that carry speed downhill,
# slide jumps, air strafing, coyote time and jump buffering, wall climbs that end in a mantle, wall kicks and jump pads.
# The body steps at 60 Hz; the camera and the character draw from a position interpolated between steps, so motion is smooth
# at any refresh rate.

const GRAV := 19.0
const JUMP_V := 6.6
const RUN := 6.2
const SPRINT := 8.8
const CROUCH_SPD := 3.4
const ACCEL := 12.0                     # ground acceleration (x speed), eased in over the first EASE_IN seconds of a push (~0.17 s to run speed)
const EASE_IN := 0.1
const FRICTION := 7.5
const STOP_SPEED := 3.0
const AIR_ACCEL := 60.0
const AIR_CAP := 1.0
const SLIDE_MIN := 6.4
const SLIDE_BOOST := 3.4
const SLIDE_DECEL := 2.4
const SLIDE_EXIT := 3.8
const SLIDE_TURN := 1.6
const MAX_H := 26.0
const STAND_H := 1.8
const CROUCH_H := 1.05
const RADIUS := 0.38
const COYOTE := 0.12
const BUFFER := 0.15
const CLIMB_TIME := 0.95
const STUCK_TIME := 1.0                 # seconds in the air without moving before the safety net lifts you out (_unstick)

enum { GROUND, AIR, SLIDE, MANTLE, CLIMB }
const NAMES := ["RUN", "AIR", "SLIDE", "MANTLE", "CLIMB"]

var st: int = AIR
var yaw := 0.0
var pitch := -0.12
var sens := 0.0024
var crouched := false
var sprint := false
var coyote := 0.0
var jump_buf := 0.0
var slide_cd := 0.0
var climb_t := 0.0
var climb_ok := true
var wall_n := Vector3.ZERO
var m_from := Vector3.ZERO
var m_to := Vector3.ZERO
var m_t := 0.0
var m_dur := 0.3
var m_exit := Vector3.ZERO
var impact := 0.0
var spawn := Vector3(0, 0.2, 10)
var prev_pos := Vector3.ZERO
var cur_pos := Vector3.ZERO
var stuck_t := 0.0                     # the safety net: how long you have hung at stuck_at
var stuck_at := Vector3.ZERO
var unstuck_n := 0                     # how often the net has fired (tests)
var wish := Vector3.ZERO
var inp := Vector2.ZERO
var crouch_amt := 0.0
var move_target := 0.0                  # the ground speed the keys ask for (0: none), read by character.gd to pick the locomotion clip
var move_t := 0.0                       # seconds the move keys have been held (the ease-in)
var event_name := ""
var event_t := 0.0
var shape: CapsuleShape3D
var col: CollisionShape3D
var land_clock := 9.0                  # seconds since the last landing, and how hard it was (for the character's squash)
var land_speed := 0.0
var sfx = null                        # sfx.gd, set by main
var step_d := 0.0
var scuff_t := 0.0
const EVENT_SOUND := {"SLIDE": "slide", "SLIDE JUMP": "jump", "MANTLE": "mantle", "CLIMB": "climb", "WALL KICK": "kick", "LAUNCH": "launch", "SPLASH": "splash", "WASTED": "dead"}
const World := preload("res://scripts/world.gd")
const Stats := preload("res://scripts/stats.gd")
const Arts := preload("res://scripts/arts.gd")
const Projectile := preload("res://scripts/projectile.gd")
const FX := preload("res://scripts/fx.gd")
const SFX := preload("res://scripts/spellfx.gd")
const Magic := preload("res://scripts/magic.gd")
const Inventory := preload("res://scripts/inventory.gd")
const Items := preload("res://scripts/items.gd")
const Gear := preload("res://scripts/gear.gd")
const Equipment := preload("res://scripts/equipment.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Settings := preload("res://scripts/settings.gd")
const Quests := preload("res://scripts/quests.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Skills := preload("res://scripts/skills.gd")
const Pointer := preload("res://scripts/pointer.gd")
var stats = Stats.new(1, {"STR": 6, "VIT": 6, "AGI": 6, "DEX": 5, "INT": 4, "MND": 4, "LUK": 4})
# how the player has played so far; the guild's appraisal crystal reads these for class aptitude (classes.gd aptitude())
var play := {"hits": 0, "kills": 0, "blocks": 0, "dodges": 0, "slides": 0, "climbs": 0, "spells": 0, "talks": 0, "distance": 0.0}
var rig: Node3D = null                 # the character model (main.gd sets it): where the staff's head is
var last_cast_from := Vector3.INF      # where the last spell bolt left from (tests)
var weapon_model := "sword_2"          # what character.gd puts in the hands (assets/weapons), from the class (equip_class)
var offhand_model := ""
var player_name := ""                  # set at the guild registration
var fog := PackedByteArray()          # the map fog (mapdraw.gd): one byte per 8 m cell, 255 where the player has been; empty until the HUD makes it
var guild := {}                        # the guild card once registered: name, rank, points, grade, registered, branch; "skill_apt"/"awakened" = the crystal's reading ("apt" = old class grades)
var ui_lock := false                   # a window (the guild desk) has the controls: no moving, jumping or fighting
var god := false                       # the debug panel's god mode: no damage, no MP or stamina cost (acts only while Settings.debug is on)
var outside_spot = null                # inside a building (interior.gd): where to stand when leaving; saves use it
var outside_yaw := 0.0
var sys_queue: Array = []              # system messages ("Class acquired: Warrior") for the HUD's feed
var inv := Inventory.new()             # the bag and the Item Box (inventory.gd); saved
var quick := ""                        # the consumable on the quick-use key (an item id)
var cheat := ""                        # the goddess's random skill (cheats.gd), "" for none; saved
var tut_end := false                    # the tutorial has just ended: the HUD shows its message (not saved)
var cheat_used := false                # Second Wind spent until the next rest or respawn; saved
var skills := {}                       # skill id -> {"lv": int, "xp": float} (skills.gd): grows by use; saved
var skill_nodes: Array = []            # learned tree nodes, in the order learned; saved
var skill_pts := 0                     # unspent skill points (1 a character level); saved
var skill_rev := 0                     # counts changes to the three (the HUD redraws on it)
var sneak_t := 0.0                     # Sneak: seconds left
var sneak_scan := 0.0                  # the stealth growth's clock: next look, seconds banked
var sneak_acc := 0.0
var brace_t := 0.0                     # Brace
var calm_target: Node3D = null         # Calm Beast: who the cast is on
var ally_target: Node3D = null         # Beast Ally: who the cast is on
var step_target: Node3D = null         # Shadow Step: who you step behind
var beast_ally: Node3D = null          # the beast fighting for you (monster.gd start_ally)
var step_t := 0.0                      # Shadow Step: the next dagger hit within this many seconds is a backstab
var chase_t := 9.0                     # seconds since a monster within 20 m was last after you (Minor Heal's "in combat")
var chase_scan := 0.0
var quests := Quests.blank()           # the quest log (quests.gd); saved
var relations := {}                    # the people met (relations.gd: id -> affinity, how met, note); saved
var perks: Array = []                  # ids from the class quests (classquests.gd PERKS); saved
var spar_wanted := false               # "Spar" picked in Corwin's talk window (spar.gd)
var range_wanted := false              # "Start a round" picked in Wren's talk window (range.gd)
var aim_mark := false                  # the crosshair is on a range target: the arrow is not flattened
var quest_rev := 0                     # counts changes to it (the HUD tracker and the quest window redraw on it)
var quest_t := 0.0                     # seconds to the next check of the places and the bag
var eq := Equipment.new()              # what is worn (equipment.gd); saved. refresh_gear() turns it into stats and the models in the hands
var loot: Node = null                  # the loot node (main.gd): drops on the ground
var hp: float:                         # proxy for the HUD and fall damage
	get: return stats.hp
	set(v): stats.hp = v
# combat (Phase 1)
var combat_t := 0.0                    # > 0: weapon drawn
var action := ""                       # asked of character.gd: attack, attack2, heavy, roll, hit, death
var action_id := 0
var atk_t := -1.0
var atk_dur := 0.55
var atk_hit_at := 0.22
var atk_mult := 1.0
var atk_hit := false
var combo := 0
var combo_t := 0.0
var roll_t := 0.0
var roll_dir := Vector3.ZERO
var roll_exit := 0.0                  # seconds after a roll in which a held key is handed the run without a dip or a restart (see _ground)
var iframe := 0.0
var blocking := false
var lock_target: Node3D = null
var dead_t := -1.0
var brawl := false                     # a non-lethal fight (bully.gd): HP never drops below 1; the blow that would have killed sets brawl_down instead
var brawl_down := false
var face_dir := Vector3.ZERO
var atk_kind := ""                     # light, finisher, dash, air, spin
var atk_push := 2.5                    # knockback and launch of the current swing
var atk_lift := 0.0
var atk_tilt := 0.0                    # the slash arc's angle
var atk_queued := false                # pressed during the swing: the next combo hit follows at once
var atk_held := 0.0                    # how long attack has been held
var aim_hold := 0.0                     # seconds an aimed art keeps its aim (set when the art is pressed)
var aim_pt := Vector3.ZERO              # where the crosshair pointed then, and the ray that found it
var aim_ray := Vector3.FORWARD
var aim_mon: Node3D = null              # the monster the aim assist snapped to (set by _aim_point)
const AIMED_ARTS := ["fire_bolt", "ice_lance", "thunder", "holy_smite", "charged_shot", "multishot", "ki_blast", "tame", "command", "blast", "aimed_shot", "calm_beast", "pinning_shot", "sacred_spark"]
var atk_target: Node3D = null          # who this swing goes for (lock-on or the one in front)
var whip_k := -1                       # the whip swing in hand: 0 right to left, 1 left to right, 2 overhead (-1: none); character.gd draws the lash by it
var whip_pt := Vector3.ZERO            # where the lash goes (the target's middle, or the crosshair's way), and the longest it may get (m from the hand)
var whip_cap := 4.0
var weapon_look := {}                  # the piece in the main hand's colours (a whip's lash and handle), and its id: character.gd refills the hand when it changes
var weapon_look_key := ""
var bow_draws := 0                     # counts draws begun and arrows loosed (character.gd pulls the string and shows the release by them)
var bow_loosed := 0
var bow_rel := 0.28                    # this draw: seconds from the press to the release, how far the string goes (1 = usual), flat arrow
var bow_full := 1.0
var bow_flat := true
var bow_live := false                  # a plain shot's draw: the aim follows the crosshair until the release
var bow_hold := false                  # the draw is held (a plain shot, Charged Shot): character.gd keeps the string back until the release
var draw_key := ""                     # the class and bow the draw began with: a change drops it
var draw_captured := false             # the draw began with the mouse captured: losing it drops the draw
var draw_cued := false                 # the "ready" cue of a full draw has played
var shot_art := ""                     # the bow art on the string (aimed_shot, pinning_shot): _strike looses it
var charge_key := ""                   # Charged Shot: the art key held, and the stage reached (0..3)
var charge_stage := 0
var charge_glow: MeshInstance3D
var recover_t := 0.0                   # after a plunge or a swing cut by a landing: no attack, no move
var air_hits_n := 0                    # air swings used since leaving the ground
var air_held := 0.0                    # seconds the fall has been held since then (never more than AIR_HANG_MAX)
var art_hang := 0.0                    # an art in the air holds the fall for this long, once per spell
var air_art_used := false
var air_press := false                 # attack went down in the air and is still held: at PLUNGE_HOLD it plunges
var air_hold_t := 0.0
var charge_t := -1.0                   # >= 0: charging a spin
var charge_k := -1
var plunging := false
var sweep_t := 0.0                     # slide kick: hits along the slide for this long
var sweep_hit: Array = []
var counter_t := 0.0                   # after a parry or perfect dodge: the next hit crits for 1.5x
var block_t := 9.0                     # seconds since block was pressed (parry window)
var chain_n := 0                       # hits landed in a row (the HUD's hit counter)
var chain_t := 0.0
var shake := 0.0                       # camera trauma, read and decayed by cam.gd
var hurt_flash := 0.0                  # 1 when hit, fades: the HUD's red vignette and the character's red flash read it
var hurt_stun := 0.0                   # after a flinch: no new attacks for this long
var knock_t := 0.0                     # thrown off your feet (a boar's charge, the giant's slam): no moving or fighting
var poise_t := 0.0                     # after a flinch: further hits hurt but do not interrupt
var cast := {}                         # a magic art being cast (_begin_cast): id, tier, t, ct, mp, elem, said, circles
var tier_override := 0                 # debug/tests: 1-6 casts every magic art at that tier (Shift+F8 cycles it in a debug build)
var chant_omission_dbg := false        # tests: act as if the Chant Omission passive were learned
var art_cd := {}                       # art id -> seconds of cooldown left
var art_hits: Array = []               # Whirlwind: times of its cuts
var art_buf := 0                       # an art pressed while busy, and how long the press is kept
var art_buf_t := 0.0
var buff_atk_t := 0.0                  # War Cry
var buff_def_t := 0.0                  # Rally
var counter_stance_t := 0.0            # Parry Counter / Counter Stance: braced
var traps: Array = []                  # Ranger: snares set, [{node, t}]
var smoke_t := 0.0                     # Rogue: Smoke Bomb cloud, seconds left, and where
var smoke_at := Vector3.ZERO
var smoke_tick := 0.0
var barrier_hp := 0.0                  # Barrier: damage it still absorbs
var barrier_t := 0.0
var bubble: MeshInstance3D
var block_flash := 0.0                 # a blow was blocked: the guard jolts (character.gd)
var stop_left := 0.0                   # hit-stop and slow motion, real seconds
var slow_left := 0.0
var last_us := 0
var click_grace := 0.0
var free_press := 0                     # mouse not captured: click vs drag
var free_drag := 0.0
var free_click := false
var combat: bool:
	get: return combat_t > 0.0
var money := 0
var respecs := 0                       # how many times the church has returned your blessings (the first is free: church.gd)
var cash_add := 0
var cash_t := 0.0
var hurt_t := 9.0
# the Tamer's partner (tamer.gd): the node when it is out in the world, and the data that is saved (it also rests there while the class is
# outside the Tamer line); what the partner fights comes from the last monster the player hit and the last one that hit the player
var partner: Node3D = null
var partner_data: Dictionary = {}
var partner_t := 0.0
var tame_target: Node3D = null         # Tame: who the cast is on
var tame_roll := Callable()            # Tame's random number in [0, 1); empty: randf (tests set their own)
var tame_swap_t := 0.0                 # seconds left to confirm letting the partner go for a new one
var cmd_target: Node3D = null          # Command: who it was sent after (null: heel)
var last_hit: Node3D = null
var last_hit_t := -99.0
var last_hurter: Node3D = null
var last_hurter_t := -99.0
const BONUS := {"SLIDE": 5, "SLIDE JUMP": 10, "MANTLE": 10, "CLIMB": 5, "WALL KICK": 25, "LAUNCH": 15}

func _ready() -> void:
	if stats.cls == "":
		stats.set_class("wanderer")              # no class until the guild registration
	equip_class()
	shape = CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = STAND_H
	col = CollisionShape3D.new()
	col.shape = shape
	col.position.y = STAND_H * 0.5
	add_child(col)
	collision_layer = 2                      # layers: 1 world, 2 player, 3 characters (NPCs, monsters)
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.4
	respawn()

func respawn() -> void:
	global_position = spawn
	velocity = Vector3.ZERO
	yaw = 0.0
	pitch = -0.12
	st = AIR
	prev_pos = spawn
	cur_pos = spawn
	if stats:
		stats.full()
	dead_t = -1.0
	cheat_used = false                         # Second Wind is back
	brawl = false
	brawl_down = false
	atk_t = -1.0
	roll_t = 0.0
	charge_t = -1.0
	plunging = false
	_halt_actions()
	sweep_t = 0.0
	buff_atk_t = 0.0
	buff_def_t = 0.0
	brace_t = 0.0
	step_t = 0.0
	chase_t = 9.0
	end_ally()
	sneak_t = 0.0
	sneak_acc = 0.0
	counter_stance_t = 0.0
	barrier_hp = 0.0
	barrier_t = 0.0
	smoke_t = 0.0
	for tr in traps:
		if is_instance_valid(tr.node):
			tr.node.queue_free()
	traps.clear()
	if stats:
		stats.atk_buff = 1.0
		stats.def_buff = 1.0
		stats.brace_buff = 1.0
	stop_left = 0.0
	slow_left = 0.0
	Engine.time_scale = 1.0
	_act("")                                   # stand back up (clears the held death pose)
	combat_t = 0.0                             # sword sheathed
	lock_target = null
	_set_crouch(false)
	if Tamer.valid(partner):                   # the partner comes along, healed
		partner.get_up(1.0)
		partner.stats.hp = partner.stats.max_hp()
		partner.warp_to_player(true)

func _unhandled_input(e: InputEvent) -> void:
	if (OS.is_debug_build() or Settings.debug) and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F8:     # dev or debug mode: cast every spell at tier 1..6
		tier_override = (tier_override + 1) % (Magic.MAX_TIER + 1)
		system("Debug: spells cast at tier %s" % (str(tier_override) if tier_override > 0 else "their own"))
	if ui_lock:
		return
	# without pointer lock, a quick left click (no drag) is an attack and a drag looks around
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and Pointer.mode() != Input.MOUSE_MODE_CAPTURED:
		if e.pressed:
			free_press = Time.get_ticks_msec()
			free_drag = 0.0
		elif free_drag < 8.0 and Time.get_ticks_msec() - free_press < 300 and click_grace <= 0.0:
			free_click = true
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
		free_drag += (e as InputEventMouseMotion).relative.length()
	var drag: bool = e is InputEventMouseMotion and Pointer.mode() != Input.MOUSE_MODE_CAPTURED and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0
	if e is InputEventMouseMotion and (Pointer.mode() == Input.MOUSE_MODE_CAPTURED or drag):
		var m := e as InputEventMouseMotion
		yaw -= m.relative.x * sens
		pitch = clampf(pitch - m.relative.y * sens, -1.45, 1.3)

func vis_pos() -> Vector3:
	return prev_pos.lerp(cur_pos, Engine.get_physics_interpolation_fraction())

func hspeed() -> float:
	return Vector2(velocity.x, velocity.z).length()

func state_name() -> String:
	if st == GROUND and crouched:
		return "CROUCH"
	if st == GROUND and sprint and hspeed() > RUN + 0.3:
		return "SPRINT"
	return NAMES[st]

func event(n: String) -> void:
	event_name = n
	event_t = 1.1
	_snd(EVENT_SOUND.get(n, ""))
	var b: int = BONUS.get(n, 0)
	if b > 0:
		_snd("cash", -8.0)                                     # cash for style, GTA stunt-bonus style
		money += b
		cash_add = (cash_add if cash_t > 0.0 else 0) + b
		cash_t = 2.0

func _physics_process(dt: float) -> void:
	prev_pos = global_position
	inp = Vector2.ZERO if ui_lock or knock_t > 0.0 else Input.get_vector("left", "right", "fwd", "back")
	knock_t -= dt
	wish = Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)
	if Input.is_action_just_pressed("jump") and not ui_lock:
		jump_buf = BUFFER
	if Input.is_action_just_pressed("sprint") and not ui_lock:
		sprint = true
	if inp.y > -0.3:
		sprint = false                       # sprint lasts while you push forward, like Apex
	if Input.is_action_just_pressed("respawn") and not ui_lock:
		respawn()
		return
	if Input.is_action_just_pressed("quick") and not ui_lock and dead_t < 0.0:
		use_quick()                                    # the potion or food on the quick-use key
	if dead_t >= 0.0:                                   # down: wait, then wake up in town
		dead_t += dt
		velocity.x *= 0.9
		velocity.z *= 0.9
		velocity.y -= GRAV * dt
		move_and_slide()
		cur_pos = global_position
		if dead_t > 3.2:
			money = int(money * 0.9)
			respawn()
		return
	_partner_tick(dt)
	_combat(dt)
	jump_buf -= dt
	land_clock += dt
	cash_t -= dt
	hurt_t += dt
	stats.regen(dt, combat_t > 0.0 or hurt_t < 4.0)
	coyote -= dt
	slide_cd -= dt
	event_t -= dt
	var ch := (Input.is_action_pressed("crouch") and not ui_lock) or sneak_t > 0.0
	var ctap := Input.is_action_just_pressed("crouch") and not ui_lock
	match st:
		GROUND: _ground(dt, ch, ctap)
		SLIDE: _slide(dt, ch)
		AIR: _air(dt, ch)
		CLIMB: _climb(dt)
		MANTLE: _mantle(dt)
	if st != MANTLE:
		var vy0 := velocity.y
		move_and_slide()
		_after_move(vy0, ch)
	_unstick(dt)
	if st != AIR:                                  # no air state carries onto the ground
		air_hits_n = 0
		air_held = 0.0
		air_art_used = false
		art_hang = 0.0
		air_press = false
	var h := Vector2(velocity.x, velocity.z)
	if h.length() > MAX_H:
		h = h.normalized() * MAX_H
		velocity.x = h.x
		velocity.z = h.y
	if st == GROUND or st == SLIDE:
		play.distance += Vector2(cur_pos.x - global_position.x, cur_pos.z - global_position.z).length() * 0.001   # km
	cur_pos = global_position
	crouch_amt = move_toward(crouch_amt, 1.0 if crouched else 0.0, dt * 7.0)
	if global_position.y < -1.6:                 # in the sea
		respawn()
		event("SPLASH")

# ── states ──────────────────────────────────────────────────────────────────

func _ground(dt: float, ch: bool, ctap: bool) -> void:
	if ctap and hspeed() > SLIDE_MIN:
		_start_slide()
		return
	if ch and not crouched:
		_set_crouch(true)
	elif not ch and crouched:
		_set_crouch(false)
	var target := CROUCH_SPD if crouched else (SPRINT if sprint else RUN)
	if blocking:
		target = CROUCH_SPD
	target *= stats.move_mult()                         # armour heavier than the class allows slows you
	if roll_t > 0.0:
		velocity.x = roll_dir.x * 8.5
		velocity.z = roll_dir.z * 8.5
		roll_exit = 0.5
		if wish.length() > 0.01:                       # what the keys ask for goes on being tracked, so the legs pick the run clip the moment the travel ends
			move_t += dt
			move_target = target * minf(wish.length(), 1.0)
		else:
			move_t = 0.0
			move_target = 0.0
		return
	if atk_t >= 0.0:
		if not cast.is_empty():
			target *= _cast_move()
		elif atk_kind == "shot" or (atk_kind == "aim" and shot_art == "aimed_shot"):
			target = minf(target, RUN * DRAW_WALK * stats.move_mult())      # walking with the string drawn, no sprint
			sprint = false
		elif _charging():
			target = 0.0                                                   # rooted while the shot charges
			jump_buf = 0.0
		else:
			target *= 0.15
	if recover_t > 0.0:                                    # getting up from a plunge or a cut swing
		target = 0.0
		jump_buf = 0.0
	if roll_exit > 0.0:
		roll_exit -= dt
		if wish.length() > 0.01 and atk_t < 0.0 and jump_buf <= 0.0:          # a jump goes through the normal path below
			# the hand-over from the roll to the run: the speed comes down (or up) to the run's by a fixed rate, with no friction pass
			# that could undershoot and no EASE_IN restart, and the heading turns to the keys
			move_t += dt
			move_target = target * minf(wish.length(), 1.0)
			var hv := Vector3(velocity.x, 0.0, velocity.z)
			var sp0 := hv.length()
			var dir := wish.normalized()
			if sp0 > 0.05:
				var mix := hv / sp0 * (1.0 - minf(1.0, 14.0 * dt)) + dir * minf(1.0, 14.0 * dt)
				if mix.length() > 0.01:
					dir = mix.normalized()
			var sp1 := move_toward(sp0, move_target, 16.0 * dt)
			velocity.x = dir.x * sp1
			velocity.z = dir.z * sp1
			if absf(sp1 - move_target) < 0.02:
				roll_exit = 0.0
			return
	_friction(dt, FRICTION)
	if wish.length() > 0.01:
		move_t += dt
		move_target = target * minf(wish.length(), 1.0)
		var ease_k := lerpf(0.45, 1.0, clampf(move_t / EASE_IN, 0.0, 1.0))     # no jolt: the push builds up over the first moments
		_accel(wish.normalized(), move_target, ACCEL * ease_k, dt)
	else:
		move_t = 0.0
		move_target = 0.0
	var hs := hspeed()
	if hs > 1.0:                                     # footsteps: stride grows with speed
		step_d += hs * dt
		var stride := 0.75 + hs * 0.13
		if step_d > stride:
			step_d = 0.0
			_snd("step", -10.0 + minf(hs, 9.0) * 0.6 - (6.0 if crouched else 0.0), randf_range(0.9, 1.12))
	if jump_buf > 0.0:
		_jump()
		return
	if wish.length() > 0.3 and is_on_wall():
		_try_mantle(wish.normalized(), 0.6)    # small steps and kerbs: step up without jumping

func _start_slide() -> void:
	_set_crouch(true)
	st = SLIDE
	play.slides += 1
	var h := Vector3(velocity.x, 0.0, velocity.z)
	if slide_cd <= 0.0 and h.length() > 0.1:
		var add := SLIDE_BOOST * clampf(1.0 - (h.length() - SPRINT) / 8.0, 0.0, 1.0)   # less boost when already fast
		velocity += h.normalized() * add
		slide_cd = 1.5
	event("SLIDE")

func _slide(dt: float, ch: bool) -> void:
	var n := get_floor_normal() if is_on_floor() else Vector3.UP
	var g := Vector3.DOWN * GRAV
	velocity += (g - n * g.dot(n)) * dt                    # gravity along the slope: downhill speeds you up
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var sp := h.length()
	var nsp := maxf(sp - (SLIDE_DECEL + sp * 0.06) * dt, 0.0)
	if sp > 0.01:
		h = h / sp * nsp
		if wish.length() > 0.1 and h.dot(wish) > -0.2:
			var ang := h.signed_angle_to(wish, Vector3.UP)
			h = h.rotated(Vector3.UP, clampf(ang, -SLIDE_TURN * dt, SLIDE_TURN * dt))
		velocity.x = h.x
		velocity.z = h.z
	if jump_buf > 0.0:
		event("SLIDE JUMP")
		_jump()
		return
	if not ch or nsp < SLIDE_EXIT:
		st = GROUND
		if not ch:
			_set_crouch(false)

func _air(dt: float, ch: bool) -> void:
	var g := GRAV
	if air_held < AIR_HANG_MAX and (art_hang > 0.0 or (atk_kind == "air" and atk_t >= 0.0 and atk_t < AIR_HOLD)):
		g *= 0.5                                             # a swing (or an art's first moments) holds the fall
		air_held += dt
	art_hang -= dt
	velocity.y -= g * dt
	if wish.length() > 0.05:
		_accel(wish.normalized(), AIR_CAP, AIR_ACCEL, dt)      # air strafing: little control, but turning into it keeps your speed
	if jump_buf > 0.0 and coyote > 0.0:
		_jump()
		return
	if wish.length() > 0.3:
		var dir := wish.normalized()
		if _try_mantle(dir, 2.45):
			return
		if climb_ok and Input.is_action_pressed("jump") and inp.y < -0.3 and velocity.y > -4.0 and _wall_ahead(dir):
			st = CLIMB
			climb_t = 0.0
			climb_ok = false
			play.climbs += 1
			event("CLIMB")

func _climb(dt: float) -> void:
	climb_t += dt
	var dir := -wall_n
	if _try_mantle(dir, 2.45):
		return
	if jump_buf > 0.0 and climb_t > 0.12:                  # kick off the wall
		jump_buf = 0.0
		velocity = wall_n * 6.5 + Vector3.UP * 6.2
		st = AIR
		event("WALL KICK")
		return
	if not _wall_ahead(dir) or climb_t > CLIMB_TIME or inp.y > -0.3 or not Input.is_action_pressed("jump"):
		st = AIR
		velocity.y = minf(velocity.y, 2.5)
		return
	velocity = dir * 1.5 + Vector3.UP * lerpf(6.4, 3.4, climb_t / CLIMB_TIME)
	scuff_t -= dt
	if scuff_t <= 0.0:
		scuff_t = 0.17
		_snd("climb", -6.0, randf_range(0.9, 1.15))

func _mantle(dt: float) -> void:
	m_t += dt / m_dur
	var t := clampf(m_t, 0.0, 1.0)
	var a := clampf(t / 0.6, 0.0, 1.0)
	var b := clampf((t - 0.4) / 0.6, 0.0, 1.0)
	b = b * b * (3.0 - 2.0 * b)
	var p := m_from.lerp(m_to, b)
	p.y = lerpf(m_from.y, m_to.y, 1.0 - (1.0 - a) * (1.0 - a))
	global_position = p
	if m_t >= 1.0:
		global_position = m_to
		velocity = m_exit
		st = GROUND
		climb_ok = true

func _after_move(vy0: float, ch: bool) -> void:
	if st == AIR or st == CLIMB:
		if is_on_floor() and vy0 <= 0.0:
			impact = maxf(impact, -vy0)
			land_clock = 0.0
			land_speed = -vy0
			climb_ok = true
			step_d = 0.0
			if -vy0 > 2.5:
				_snd("land", clampf(-14.0 + -vy0 * 1.2, -14.0, 2.0), randf_range(0.9, 1.05))
			if atk_t >= 0.0 and atk_kind == "air":            # landed mid-swing: it ends here, a moment to recover
				atk_t = -1.0
				atk_queued = false
				whip_k = -1
				recover_t = LAND_CUT
			if plunging:
				_plunge_land()
			elif -vy0 > 14.0 and not godded():    # a long fall hurts
				hp -= (-vy0 - 14.0) * 9.0
				hurt_t = 0.0
				_snd("hurt")
				if brawl and hp < 1.0:
					hp = 1.0
				if hp <= 0.0:
					_die()
					if dead_t >= 0.0:
						return
			if ch and hspeed() > SLIDE_MIN - 1.0:
				_start_slide()
			else:
				st = GROUND
	elif st == GROUND or st == SLIDE:
		if not is_on_floor():
			st = AIR
			coyote = COYOTE

# ── helpers ─────────────────────────────────────────────────────────────────

func _jump() -> void:
	jump_buf = 0.0
	coyote = 0.0
	velocity.y = JUMP_V
	if st != SLIDE:
		_snd("jump", -2.0, randf_range(0.95, 1.08))
	st = AIR
	if crouched:
		_set_crouch(false)

func launch(v: Vector3) -> void:
	velocity = Vector3(velocity.x * 0.5, 0.0, velocity.z * 0.5) + v
	st = AIR
	coyote = 0.0
	global_position.y += 0.1
	event("LAUNCH")

func is_alive() -> bool:
	return dead_t < 0.0

func _act(a: String) -> void:
	action = a
	action_id += 1

# Second Wind (the cheat skill): once per rest, a killing blow leaves 1 HP instead
func _second_wind() -> bool:
	if cheat != "second_wind" or cheat_used:
		return false
	cheat_used = true
	stats.hp = 1.0
	system("Second Wind! You cling on at 1 HP (again after a rest)")
	FX.popup(get_parent(), global_position + Vector3.UP * 2.1, "SECOND WIND", Color(0.6, 1.0, 0.7), 1.4)
	_snd("blessing", -4.0)
	return true

func _die() -> void:
	if dead_t >= 0.0 or _second_wind():
		return
	stats.hp = 0.0
	dead_t = 0.0
	atk_t = -1.0
	end_ally()
	_cancel_cast(false)
	lock_target = null
	_act("death")
	event("WASTED")

func gain_xp(n: int, coins: int, at: Vector3) -> void:
	coins = int(round(coins * stats.gold_mult()))
	money += coins
	play.kills += 1
	FX.popup(get_parent(), at, "+%d XP" % n + ("   +%d G" % coins if coins > 0 else ""), Color(0.55, 0.9, 1.0), 0.9)
	add_xp(n)

# XP from anywhere (a kill, a finished quest): the partner shares it, and a level up shows and sounds
func add_xp(n: int) -> void:
	var ups: int = stats.gain_xp(n)
	if Tamer.valid(partner):
		partner.gain_pxp(n)                                  # the partner gets the same XP while it is up, up to your level
	if ups > 0:
		skill_pts += ups
		skill_rev += 1
		event("LEVEL UP")
		_snd("levelup")
		FX.popup(get_parent(), global_position + Vector3.UP * 2.2, "LEVEL %d!" % stats.level, Color(1.0, 0.85, 0.25), 1.6)
		system("Level up! You are now level %d (+%d stat points, +%d skill point%s)" % [stats.level, 3 * ups, ups, "s" if ups > 1 else ""])

# ── skills (skills.gd: the data and rules) ──

# the crystal's grade for a skill ("" before it was read), which sets how fast it grows
func skill_grade(id: String) -> String:
	return str(skill_grades().get(id, ""))

# the eight grades: a card from before them gets them from its seed when first needed; a newcomer has none yet
func skill_grades() -> Dictionary:
	var g = guild.get("skill_apt", {})
	if g is Dictionary and not g.is_empty():
		return g
	return roll_skill_grades() if guild.has("rank") else {}

# one roll per character: the seed stays, so a re-touch, a re-read or a reload gives the same grades
func roll_skill_grades() -> Dictionary:
	var g = guild.get("skill_apt", {})
	if g is Dictionary and not g.is_empty():
		return g
	if not guild.has("apt_seed"):
		guild["apt_seed"] = randi()
	guild["skill_apt"] = Skills.aptitude(int(guild.apt_seed), guild.get("nudges", {}))      # the goddess's questions (opening.gd)
	skill_rev += 1
	return guild.skill_apt

func skill_xp(id: String, n: float) -> void:
	var up: int = Skills.add_xp(skills, id, n * Skills.rate(skill_grade(id)))
	skill_rev += 1
	if up <= 0:
		return
	var lv := Skills.level(skills, id)
	for l in range(lv - up + 1, lv + 1):
		system("%s rose to level %d" % [Skills.SKILLS[id].name, l])
	_snd("levelup", -8.0, 1.25)
	if is_inside_tree():
		FX.popup(get_parent(), global_position + Vector3.UP * 2.5, "%s %d" % [Skills.SKILLS[id].name, lv], Color(0.6, 0.95, 1.0), 1.1)

# one of the growth events (skills.gd GROWTH): the player's own actions only
func skill_grow(event_id: String) -> void:
	if Skills.GROWTH.has(event_id):
		var g: Array = Skills.GROWTH[event_id]
		skill_xp(str(g[0]), float(g[1]))

# damage multiplier from the skill level and the passives for a blow from `src` (skills.gd DAMAGE; 1 for none)
func skill_mult(src: String) -> float:
	if not Skills.DAMAGE.has(src):
		return 1.0
	var d: Array = Skills.DAMAGE[src]
	return 1.0 + Skills.bonus(skills, str(d[0])) + (node_mod(str(d[1])) if str(d[1]) != "" else 0.0)

func node_mod(key: String) -> float:
	return Skills.mod(skill_nodes, key)

# healing: Faith's level and its passives (the class's own Blessing is in stats.heal_mult)
func faith_mult() -> float:
	return 1.0 + Skills.bonus(skills, "faith") + node_mod("heal")

func skill_tame() -> float:
	return Skills.bonus(skills, "taming") + node_mod("tame")

# what a blocked blow costs in HP (Notched Stance, a class quest perk: 20% less)
func blocked_damage(dmg: float) -> float:
	return round(dmg * 0.2 * (0.8 if perks.has("notched_stance") else 1.0))

# the magic tier an art is cast at: Sealbound lifts Fire Bolt and Ice Lance to tier 2 (the debug override still wins)
func art_tier(id: String, a: Dictionary) -> int:
	var t := Magic.tier_of(a, tier_override)
	if tier_override == 0 and t == 1 and perks.has("sealbound") and id in ["fire_bolt", "ice_lance"]:
		return 2
	return t

func block_mult() -> float:
	return maxf(1.0 - Skills.bonus(skills, "defence") + node_mod("block_cost"), 0.1)

# Sneak makes monsters notice you only up close
func notice_mult() -> float:
	return float(Arts.ARTS.sneak.notice) if sneak_t > 0.0 else 1.0

# the MP an art costs you: the class's Insight and, for a spell, Mana Thrift
func art_mp(a: Dictionary) -> float:
	return float(a.get("mp", 0)) * stats.mp_cost() * (1.0 + (node_mod("spell_mp") if int(a.get("tier", 0)) > 0 else 0.0))

# Blast's power: full with a staff, wand or tome in hand, less without; Focused Blast
func blast_mult() -> float:
	var a: Dictionary = Arts.ARTS.blast
	var m: float = float(a.mult) * (1.0 if (a.focus as Array).has(stats.weapon_kind) else float(a.off_mult))
	return m * (1.0 + node_mod("blast_dmg"))

# spend a skill point on a node; "" when done, else why not
func learn_node(id: String) -> String:
	if not Skills.NODES.has(id) or skill_nodes.has(id):
		return "Already learned"
	var why := Skills.locked_reason(skills, skill_nodes, id)
	if why != "":
		return "It " + why
	if skill_pts <= 0:
		return "No skill point to spend"
	skill_pts -= 1
	skill_nodes.append(id)
	skill_rev += 1
	system("Learned: %s" % Skills.NODES[id].name)
	_snd("crystal", -6.0, 1.2)
	return ""

# the stealth growth, and Sneak's and Brace's clocks
func _tick_skills(dt: float) -> void:
	sneak_t = maxf(sneak_t - dt, 0.0)
	step_t = maxf(step_t - dt, 0.0)
	chase_t += dt
	chase_scan -= dt
	if chase_scan <= 0.0:
		chase_scan = 0.5
		if _chased():
			chase_t = 0.0
	if brace_t > 0.0:
		brace_t -= dt
		if brace_t <= 0.0:
			stats.brace_buff = 1.0
	if not crouched or st != GROUND or ui_lock:
		return
	sneak_scan -= dt
	if sneak_scan > 0.0:
		return
	sneak_scan = 0.5
	for m in _monsters_near(Skills.SNEAK_NEAR):
		if m.state != "chase" and not m.aggro:
			sneak_acc += 0.5
			break
	if sneak_acc >= Skills.SNEAK_EVERY:
		sneak_acc -= Skills.SNEAK_EVERY
		skill_grow("sneak")

# a monster after you within 20 m
func _chased() -> bool:
	return _monsters_near(20.0).any(func(m): return m.state == "chase")

# hit or chased in the last 5 s
func in_combat() -> bool:
	return hurt_t < 5.0 or chase_t < 5.0 or _chased()

# a monster died (monster.gd _die): Beast Taming from your ally's kills and, with Calm Beast, your own kills of beasts
func beast_kill(m: Node3D) -> void:
	if m.last_by == "ally":
		skill_grow("ally_kill")
	elif m.last_by == "player" and skill_nodes.has("calm_beast") and Tamer.refusal(m) == "":
		skill_grow("beast_kill")

# is a beast you allied or calmed alive within 12 m (your blows then feed Beast Taming)?
func _beside_beast() -> bool:
	if Tamer.valid(beast_ally) and beast_ally.alive() and beast_ally.global_position.distance_to(global_position) <= 12.0:
		return true
	return _monsters_near(12.0).any(func(m): return m.calmed_by_me and m.soothed_t > 0.0)

# the alliance ends (death, a building, a load): the beast goes back to being itself
func end_ally() -> void:
	if Tamer.valid(beast_ally):
		beast_ally.end_ally()
	beast_ally = null

# events the quests count (quests.gd): a monster of this kind died by your hand, something entered the bag, you talked to this person
func quest_kill(kind: String) -> void:
	Quests.on_kill(self, kind)

func quest_item(id: String, n: int) -> void:
	Quests.on_item(self, id, n)

func quest_talk(key: String) -> String:                    # what the person should say about a delivery ("" if none)
	return Quests.on_talk(self, key)

# A class was taken or changed (the guild) or an old save was loaded: the class's starter weapon goes on unless the weapon in hand
# is one of its kinds; the old one goes to the bag (or the Item Box when the bag is full). Nothing is lost or copied.
func equip_class() -> void:
	_halt_actions()
	var before := inv.box_total()
	eq.class_change(inv, stats.cls)
	if inv.box_total() > before:
		system("Your bag is full: some gear went to the Item Box")
	refresh_gear()
	partner_sync()

# stats and the hands from what is worn (the models show at once, also right after loading)
func refresh_gear() -> void:
	var t: Dictionary = eq.totals()
	stats.weapon_kind = eq.weapon_kind()
	stats.weapon_atk = float(t.atk)
	stats.armor = float(t.def)
	stats.armor_weight = str(t.weight)
	stats.gear_matk = float(t.matk)
	stats.gear_mdef = float(t.mdef)
	stats.gear_hp = float(t.hp)
	stats.gear_mp = float(t.mp)
	stats.gear_int = float(t.get("int", 0.0))
	stats.gear_crit = float(t.crit)
	stats.gear_dex = float(t.get("dex", 0.0))
	stats.gear_mnd = float(t.get("mnd", 0.0))
	var m: Array = eq.models()
	weapon_model = str(m[0])
	offhand_model = str(m[1])
	weapon_look_key = Gear.base_id(str(eq.slots.main))             # a raised piece looks like its base: the hand is not refilled for it
	weapon_look = {}
	if weapon_look_key != "":
		var gi: Dictionary = Gear.info(weapon_look_key)
		for k in ["lash", "handle"]:
			if gi.has(k):
				weapon_look[k] = gi[k]
	stats.hp = minf(stats.hp, stats.max_hp())
	stats.mp = minf(stats.mp, stats.max_mp())

# in the middle of a swing, a draw, a cast, a roll or a slide: gear stays as it is (no stray arrow, string or cast circle)
func gear_busy() -> bool:
	return atk_t >= 0.0 or charge_t >= 0.0 or plunging or roll_t > 0.0 or sweep_t > 0.0 or not cast.is_empty() or dead_t >= 0.0

# an action cut short for good (a class change or a load while the body was busy)
func _halt_actions() -> void:
	atk_t = -1.0
	charge_t = -1.0
	atk_queued = false
	bow_live = false
	bow_hold = false
	shot_art = ""
	recover_t = 0.0
	air_press = false
	art_hang = 0.0
	art_buf_t = 0.0
	_cancel_cast(false)

# wears a piece from the bag (idx) or the Item Box; "slot" when a slot is asked for (a drag onto it). Returns {"ok", "msg"}
func equip_item(id: String, src: String, idx := -1, slot := "") -> Dictionary:
	if gear_busy():
		return {"ok": false, "msg": "Not now: finish what you are doing first."}
	var r: Dictionary = eq.equip(inv, id, src, idx, stats.level, slot)
	if r.ok:
		refresh_gear()
		var n: Array = Gear.note(id, stats.cls)
		if n.size() == 2 and n[1] == "warn":
			r.msg = "%s %s" % [r.msg, n[0]]
		_snd("ui_back", -8.0, 1.4)
		Quests.advance(self)                                  # the tutorial's "equip the dagger"
	return r

func unequip_slot(slot: String, prefer := -1) -> Dictionary:
	if gear_busy():
		return {"ok": false, "msg": "Not now: finish what you are doing first."}
	var r: Dictionary = eq.unequip(inv, slot, prefer)
	if r.ok:
		refresh_gear()
		_snd("ui_back", -8.0, 1.1)
	return r

# the guild's gift with the first class: a full tier-1 set of cloth or light armour, matched to the class
func give_starter_set() -> void:
	var wt: String = str(Gear.GIFT.get(stats.cls, "light"))
	var names: Array = []
	for id in Gear.set_ids(wt, 1):
		var slot := Gear.slot_of(str(id))
		if eq.get_id(slot) == "":
			eq.slots[slot] = id
		else:
			Equipment.stow(inv, str(id))
		names.append(Gear.name_of(str(id)))
	refresh_gear()
	if names.size() > 0:
		system("Guild issue: %s" % ", ".join(names))

# the isekai "system voice": a message for the HUD's feed
func system(text: String) -> void:
	sys_queue.append(text)

# uses one of an item (from the bag first, then the Item Box). Returns "" when it was used, else why not; nothing is taken then
# (a potion at full HP is not wasted).
func use_item(id: String, from_box := false) -> String:
	if (inv.box_count(id) if from_box else inv.count_all(id)) <= 0:
		return "You have none left."
	var why := Items.can_use(id, self)
	if why != "":
		FX.popup(get_parent(), global_position + Vector3.UP * 2.1, why, Color(0.8, 0.8, 0.85), 0.8)
		return why
	if from_box:
		inv.box_remove(id, 1)
	else:
		inv.consume(id, 1)
	var txt := Items.apply(id, self)
	Quests.drank(self, id)
	var col: Color = Items.info(id).get("col", Color.WHITE)
	FX.popup(get_parent(), global_position + Vector3.UP * 2.1, "%s  %s" % [Items.item_name(id), txt], col.lightened(0.3), 1.0)
	FX.burst(get_parent(), global_position + Vector3.UP * 1.0, col, 12, 2.0)
	_snd("levelup", -8.0, 1.5)
	if quick == id and inv.count_all(id) <= 0:
		quick = ""
	return ""

# reading a letter: a quest that gave it notes it (M4.7a); the HUD shows the words
func read_item(id: String) -> bool:
	if not Items.readable(id) or inv.count_all(id) <= 0 or dead_t >= 0.0:
		return false
	Quests.read_item(self, id)
	return true

func use_quick() -> String:
	if quick == "":
		return "No item on the quick-use key."
	return use_item(quick)

func godded() -> bool:
	return god and Settings.debug

# every stamina cost goes through here, so god mode pays nothing
func _pay_sp(v: float) -> void:
	if not godded():
		stats.sp -= v

# thrown: a swing, a charge or a cast is broken off and you fly `force` m/s along `dir` for a moment with no control
func knock(dir: Vector3, force: float, secs: float) -> void:
	if dead_t >= 0.0 or godded():
		return
	atk_t = -1.0
	atk_queued = false
	charge_t = -1.0
	bow_live = false
	bow_hold = false
	_cancel_cast(false)
	hurt_stun = maxf(hurt_stun, secs)
	poise_t = 1.2
	knock_t = secs
	velocity = dir.normalized() * force + Vector3.UP * 3.0
	_act("hit_big")

func take_hit(dmg: float, crit: bool, from: Vector3, attacker: Node3D = null) -> void:
	if dead_t >= 0.0 or godded():
		return
	if attacker != null:
		last_hurter = attacker                             # the partner goes for whatever hits you
		last_hurter_t = Time.get_ticks_msec() * 0.001
	if counter_stance_t > 0.0:                         # Parry Counter: braced, the blow is turned and answered
		_counter(attacker)
		return
	if iframe > 0.0:
		if roll_t > 0.28:                                  # the blow came as the roll began: perfect dodge
			slow_left = 0.75
			counter_t = 1.8
			stats.sp = minf(stats.max_sp(), stats.sp + 15.0)
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "PERFECT DODGE", Color(0.5, 0.95, 1.0), 1.3)
			_snd("slowmo", -2.0)
		else:
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "dodge", Color(0.8, 0.8, 0.8), 0.8)
		return
	var to := from - global_position
	to.y = 0
	var fwd := _guard_dir() if blocking else Basis(Vector3.UP, yaw) * Vector3.FORWARD
	if blocking and to.normalized().dot(fwd) > -0.2 and stats.sp > 5.0:          # the guard covers the front half
		play.blocks += 1
		if block_t >= 0.25 and attacker != null and attacker.get("heavy_blow") == true:     # a heavy blow goes through a held guard
			_pay_sp(stats.sp)                                 # ...and takes all the stamina with it
			shake = maxf(shake, 0.6)
			hitstop(0.08)
			_snd("block", -1.0, 0.6)
			velocity += -to.normalized() * 4.0
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "GUARD BROKEN", Color(1.0, 0.45, 0.35), 1.3)
			knock(-to.normalized(), 3.0, 0.45)
		elif block_t < 0.25:                                 # blocked the instant it landed: parry
			counter_t = 1.8
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "PARRY", Color(1.0, 0.85, 0.3), 1.4)
			FX.burst(get_parent(), global_position + Vector3.UP * 1.2 + to.normalized() * 0.6, Color(1.0, 0.9, 0.5), 24, 5.0)
			_snd("parry", -2.0)
			hitstop(0.14)
			shake = maxf(shake, 0.45)
			if attacker and attacker.has_method("parried"):
				attacker.parried(global_position)
			skill_grow("parry")
			return
		else:
			_pay_sp(dmg * 1.5 * stats.block_cost() * block_mult())
			skill_grow("block")
			dmg = blocked_damage(dmg)
			_snd("block")
			shake = maxf(shake, 0.25)
			hitstop(0.04)
			velocity += -to.normalized() * 1.8                  # pushed back a step
			FX.burst(get_parent(), global_position + Vector3.UP * 1.2 + to.normalized() * 0.5, Color(1.0, 0.75, 0.4), 14, 4.0)
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "BLOCK", Color(0.8, 0.85, 0.95), 0.9)
			block_flash = 1.0
	else:
		_snd("hurt", -4.0)
		_chant_hit(dmg)
		# flinch: interrupts a swing that has not landed yet, then a moment before the next one; at most once every 1.2 s
		# (poise), so a crowd cannot stun-lock you. Rolls, charges, plunges and spins carry on through it.
		var armoured := atk_t >= 0.0 and atk_kind in ["spin", "power_slash", "rising_cut", "sweeping_cut", "palm", "whirlwind", "bash", "cry", "stance", "counter", "cast", "aim", "rush", "backstab"]   # arts and the spin power through; a held bowstring does not
		if poise_t <= 0.0 and roll_t <= 0.0 and charge_t < 0.0 and not plunging and not armoured and not (atk_t >= 0.0 and atk_hit):
			atk_t = -1.0
			atk_queued = false
			bow_live = false
			bow_hold = false
			hurt_stun = 0.2
			poise_t = 1.2
			_act("hit_big" if dmg > stats.max_hp() * 0.15 else "hit")      # a heavy blow knocks you back
		hurt_flash = 1.0
		velocity += -to.normalized() * 3.0
		shake = maxf(shake, 0.4)
		hitstop(0.04)
	var guard := Stats.Classes.guard(stats.cls)
	if guard < 1.0:                                       # the melee classes' edge
		dmg = maxf(1.0, round(dmg * guard))
	if barrier_hp > 0.0 and dmg > 0.0:                    # Barrier soaks the blow first
		var soak := minf(dmg, barrier_hp)
		barrier_hp -= soak
		dmg -= soak
		FX.popup(get_parent(), global_position + Vector3.UP * 1.8, "absorbed %d" % int(soak), Color(0.55, 0.8, 1.0), 0.9)
		if barrier_hp <= 0.0:
			FX.burst(get_parent(), global_position + Vector3.UP, Color(0.55, 0.8, 1.0), 24, 4.0)
			_snd("block", -2.0, 1.5)
	stats.hp -= dmg
	if brawl and stats.hp < 1.0:                          # the brawl is not lethal: knocked down at 1 HP, bully.gd ends it as a loss
		stats.hp = 1.0
		brawl_down = true
		_act("hit_big")
	hurt_t = 0.0
	combat_t = 8.0
	if dmg > 0.0:                                         # (a blow the Barrier soaked whole shows only "absorbed")
		FX.popup(get_parent(), global_position + Vector3.UP * 1.4, str(int(dmg)), Color(1.0, 0.35, 0.3), 1.0)   # at the shoulder: higher floats off screen
	if stats.hp <= 0.0:
		_die()

# ── the Tamer's partner ──

func _partner_tick(dt: float) -> void:
	tame_swap_t -= dt
	partner_t -= dt
	if partner_t > 0.0:
		return
	partner_t = 0.25
	partner_sync()

# the partner is out in the world while the class is in the Tamer line; otherwise it rests (kept in partner_data and the save) and comes back
# when a Tamer is played again. Inside a building the node waits outside (interior.gd hides it with the rest of the world).
func partner_sync() -> void:
	if partner_data.is_empty() and not Tamer.valid(partner):
		return
	if not Tamer.line(stats.cls):
		if Tamer.valid(partner):
			partner_data = Tamer.snapshot(partner)
			partner.remove_from_group("allies")
			partner.queue_free()
		partner = null
		return
	if not Tamer.valid(partner) and outside_spot == null and dead_t < 0.0 and get_parent() != null and Tamer.data_ok(partner_data):
		partner = Tamer.spawn(self, partner_data)

# what is saved: the node's state, else the resting data
func partner_snapshot() -> Dictionary:
	if Tamer.valid(partner):
		partner_data = Tamer.snapshot(partner)
	return partner_data

# for the HUD's partner frame: {} when there is none to show (no partner, or the class is outside the Tamer line)
func partner_view() -> Dictionary:
	if partner_data.is_empty() or not Tamer.line(stats.cls):
		return {}
	if Tamer.valid(partner):
		return {"kind": partner.kind, "level": int(partner.stats.level), "hp": partner.stats.hp, "max": partner.stats.max_hp(),
			"fainted": partner.fainted, "left": maxf(Tamer.FAINT_SECS - partner.faint_t, 0.0) if partner.fainted else 0.0}
	var d := partner_data
	var mx := Tamer.max_hp_of(str(d.kind), int(d.level))
	var fa := float(d.get("faint", -1.0)) >= 0.0
	return {"kind": str(d.kind), "level": int(d.level), "hp": float(d.get("hp", mx)), "max": mx, "fainted": fa,
		"left": maxf(Tamer.FAINT_SECS - float(d.get("faint", 0.0)), 0.0) if fa else 0.0}

# the partner stands beside the player again (coming out of a building)
func partner_rejoin() -> void:
	if Tamer.valid(partner):
		partner.warp_to_player(false)

func _monsters_near(r: float) -> Array:
	var out: Array = []
	for m in get_tree().get_nodes_in_group("monsters"):
		if m.alive() and m.global_position.distance_to(global_position) < r:
			out.append(m)
	return out

# attacks, dodge, block, lock-on (called every physics step before movement)
# Light attacks chain into a 4-hit combo (the 4th launches); pressing during a swing queues the next one, so mashing flows.
# Swings home in on the enemy you face (or your lock-on target) and lunge to reach it. Holding attack after a swing charges
# a spin that hits all round; attack in the air from a height plunges down with a shockwave; attack while sliding kicks
# enemies up into the air (juggle them with air attacks). Blocking just as a blow lands parries it; dodging just as it lands
# is a perfect dodge (slow motion). Both open a counter: the next hit crits for 1.5x. Hits stop time for a few frames and
# shake the camera; the harder the blow, the more.
func _combat(dt: float) -> void:
	combat_t -= dt
	aim_hold -= dt
	combo_t -= dt
	click_grace -= dt
	counter_t -= dt
	block_t += dt
	recover_t -= dt
	hurt_stun -= dt
	poise_t -= dt
	_tick_cast(dt)
	for id in art_cd:
		art_cd[id] = maxf(float(art_cd[id]) - dt, 0.0)
	if buff_atk_t > 0.0:
		buff_atk_t -= dt
		if buff_atk_t <= 0.0:
			stats.atk_buff = 1.0
	if buff_def_t > 0.0:
		buff_def_t -= dt
		stats.hp = minf(stats.max_hp(), stats.hp + stats.max_hp() * 0.02 * dt)      # Rally: steady healing
		if buff_def_t <= 0.0:
			stats.def_buff = 1.0
	counter_stance_t -= dt
	if barrier_t > 0.0:
		barrier_t -= dt
		if barrier_t <= 0.0:
			barrier_hp = 0.0
	chain_t -= dt
	if chain_t <= 0.0:
		chain_n = 0
	_tick_traps(dt)
	_tick_smoke(dt)
	_tick_skills(dt)
	var mouse_ok := Pointer.mode() == Input.MOUSE_MODE_CAPTURED and click_grace <= 0.0     # without pointer lock, left-drag looks around
	var atk_down := (Input.is_action_pressed("attack") or (mouse_ok and Input.is_action_pressed("attack_m"))) and not ui_lock
	var attack_pressed := (Input.is_action_just_pressed("attack") or (mouse_ok and Input.is_action_just_pressed("attack_m")) or free_click) and not ui_lock
	free_click = false
	var bow := _bow()
	var strike_pressed := bow and Input.is_action_just_pressed("bow_strike") and not ui_lock
	var block_held := (Input.is_action_pressed("block") or Input.is_action_pressed("block_m")) and not ui_lock    # right mouse works without pointer lock too (web)
	if (Input.is_action_just_pressed("block") or Input.is_action_just_pressed("block_m")) and not ui_lock:
		block_t = 0.0
	atk_held = atk_held + dt if atk_down else 0.0
	iframe -= dt
	if attack_pressed and not bow and st == AIR:           # a press in the air held on turns into a plunge
		air_press = true
		air_hold_t = 0.0
	if not atk_down:
		air_press = false
	face_dir = Vector3.ZERO
	if lock_target and (not is_instance_valid(lock_target) or not lock_target.alive() or lock_target.global_position.distance_to(global_position) > 28.0):
		lock_target = null
	if Input.is_action_just_pressed("lockon") and not ui_lock:
		if lock_target:
			lock_target = null
		else:
			var best = null
			var bs := 1e9
			var look := Basis(Vector3.UP, yaw) * Vector3.FORWARD
			for m in _monsters_near(24.0):
				var d: Vector3 = m.global_position - global_position
				var sc := d.length() * (2.0 - look.dot(d.normalized()))
				if sc < bs:
					bs = sc
					best = m
			lock_target = best
	if lock_target:
		var d := lock_target.global_position - global_position
		yaw = lerp_angle(yaw, atan2(-d.x, -d.z), 1.0 - exp(-dt * 6.0))
		combat_t = maxf(combat_t, 3.0)
	blocking = block_held and st == GROUND and atk_t < 0.0 and charge_t < 0.0 and roll_t <= 0.0 and stats.sp > 0.0
	if blocking:
		combat_t = maxf(combat_t, 3.0)
		face_dir = _guard_dir()                             # turn to meet the nearest threat
	# dodge roll: brief invulnerability; it also cancels the end of a swing or a charge
	if roll_t > 0.0:
		roll_t -= dt
	elif Input.is_action_just_pressed("dodge") and not ui_lock and (st == GROUND or st == SLIDE) and stats.sp >= 20.0 and recover_t <= LAND_CUT \
			and (atk_t < 0.0 or atk_hit or atk_kind == "shot" or _charging()) and not plunging:      # a drawn string is simply let down
		atk_t = -1.0
		charge_t = -1.0
		atk_queued = false
		bow_live = false
		bow_hold = false
		recover_t = 0.0
		_pay_sp(20.0)
		play.dodges += 1
		roll_dir = wish.normalized() if wish.length() > 0.2 else -(Basis(Vector3.UP, yaw) * Vector3.FORWARD)
		roll_t = 0.5
		iframe = 0.38
		st = GROUND
		_act("roll")
		_snd("jump", -6.0, 0.7)
	# arts: 1-9 (3 per class in the line); a press while busy (a swing, a cast, a flinch) is kept for 0.4 s and fires as soon as you are free
	art_buf_t -= dt
	if not ui_lock:
		for s in range(1, 10):
			if InputMap.has_action("art%d" % s) and Input.is_action_just_pressed("art%d" % s):
				art_buf = s
				art_buf_t = 0.4
	if art_buf_t > 0.0 and not ui_lock and atk_t < 0.0 and roll_t <= 0.0 and charge_t < 0.0 and not plunging and hurt_stun <= 0.0 and recover_t <= 0.0 and (st == GROUND or st == SLIDE or st == AIR):
		if st == SLIDE:
			st = GROUND
		art_buf_t = 0.0
		_use_art(art_buf)
	if sweep_t > 0.0:                                      # slide kick: anything along the slide goes up
		sweep_t -= dt
		_sweep()
	if charge_t >= 0.0:                                    # holding: charging the spin
		charge_t += dt
		combat_t = 8.0
		face_dir = _attack_dir()
		var k := int(charge_t * 8.0)
		if k != charge_k:
			charge_k = k
			var full := charge_t >= CHARGE_FULL
			FX.burst(get_parent(), global_position + Vector3.UP * 1.0, Color(1.0, 0.8, 0.3) if full else Color(0.5, 0.8, 1.0), 6 if not full else 10, 1.5)
			if full and k == int(CHARGE_FULL * 8.0):
				_snd("parry", -8.0, 1.3)
		if not atk_down or charge_t > 2.0:
			_spin(clampf(charge_t / CHARGE_FULL, 0.35, 1.0))
			charge_t = -1.0
		return
	if plunging and st != AIR and st != GROUND:
		plunging = false                                   # caught a ledge instead
	if plunging:
		return                                             # lands in _after_move
	if air_press and st == AIR:
		air_hold_t += dt
		if air_hold_t >= PLUNGE_HOLD and (atk_t < 0.0 or atk_kind == "air") and hurt_stun <= 0.0 and roll_t <= 0.0 and _can_plunge():
			_start_plunge()
			return
	if atk_t >= 0.0:
		atk_t += dt
		if atk_kind == "shot" and not atk_hit:
			_tick_draw(atk_down, strike_pressed)
			return
		if _charging():
			_tick_charge()
			return
		if atk_kind == "shot":                              # the recovery after a release; a new press is kept for it
			if attack_pressed:
				atk_queued = true
			if atk_t >= atk_dur:
				atk_t = -1.0
				bow_hold = false
				if atk_queued and bow and (st == GROUND or st == AIR) and hurt_stun <= 0.0:
					_start_shot()
				atk_queued = false
			return
		if attack_pressed and atk_t > atk_hit_at * 0.5:
			atk_queued = true
		face_dir = _attack_dir()
		if whip_k >= 0:
			_whip_aim()
		if atk_kind == "whirlwind":                     # turn through the spin, a cut at each mark
			face_dir = Basis(Vector3.UP, atk_t * TAU * 1.6) * Vector3.FORWARD
			while art_hits.size() > 0 and atk_t >= float(art_hits[0]):
				art_hits.pop_front()
				_whirl_hit()
			atk_hit = true
		if atk_kind == "rush":                          # Rush Combo: a punch at each mark, the last one sends them
			while art_hits.size() > 0 and atk_t >= float(art_hits[0]):
				art_hits.pop_front()
				_rush_hit(art_hits.is_empty())
			atk_hit = true
		if atk_kind == "stance":
			blocking = true                             # braced behind the shield
			face_dir = _guard_dir()
		if not atk_hit and atk_t >= atk_hit_at:
			atk_hit = true
			_strike()
		if atk_queued and atk_hit and atk_t >= atk_dur * 0.6 and (atk_kind == "light" or atk_kind == "air"):
			if not _airborne():
				_start_attack(false, true)                 # mashing: straight into the next hit
				return
			if air_hits_n < AIR_HITS and stats.sp >= 8.0:
				_start_attack(true, true)
				return
			atk_queued = false                             # the air hits are spent: the press is a plunge, if there is room
			if _can_plunge():
				_start_plunge()
				return
		if atk_t >= atk_dur:
			atk_t = -1.0
			combo_t = 0.5
			if atk_down and atk_held > 0.3 and st == GROUND and stats.sp >= 12.0 and not bow:
				charge_t = 0.0                             # still holding: charge
				charge_k = -1
		return
	if strike_pressed and roll_t <= 0.0 and hurt_stun <= 0.0 and (st == GROUND or st == AIR) and stats.sp >= 5.0:
		_start_bowstrike()
		return
	if attack_pressed and roll_t <= 0.0 and hurt_stun <= 0.0 and recover_t <= 0.0:
		if bow and (st == GROUND or st == AIR):
			_start_shot()                                  # archers: LMB is the bow, not the sword combo
		elif st == SLIDE and stats.sp >= 8.0:
			_start_sweep()
		elif _airborne():
			if air_hits_n < AIR_HITS and stats.sp >= 8.0:
				_start_attack(true, false)
			elif _can_plunge():
				_start_plunge()
		elif (st == GROUND or st == AIR) and stats.sp >= 8.0:
			_start_attack(false, false)

# ── arts (class skills on 1, 2, 3; data in arts.gd) ──────────────────────────────

# the hotbar: [[id, data], ...] by slot, the class line's arts and then the learned tree arts in the order learned (9 at most)
func arts_bar() -> Array:
	var out := Arts.hotbar(stats.cls)
	for n in skill_nodes:
		var art := str(Skills.NODES.get(n, {}).get("art", ""))
		if art != "" and out.size() < 9:
			out.append([art, Arts.ARTS[art]])
	return out

func _use_art(slot: int) -> void:
	var bar := arts_bar()
	if slot < 1 or slot > bar.size():
		return
	var id: String = bar[slot - 1][0]
	var a: Dictionary = bar[slot - 1][1]
	if id == "" or a.is_empty():
		return
	if a.get("todo", false):
		FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "%s: not awakened yet" % a.name, Color(0.7, 0.75, 0.85), 0.8)
		return
	if a.get("ground", false) and st == AIR:
		_refuse_art("On the ground only", "%s works on the ground only" % a.name)
		return
	if id == "sneak" and sneak_t > 0.0:                      # a second press ends it (the cooldown runs on)
		sneak_t = 0.0
		FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "Sneak off", Color(0.8, 0.75, 0.95), 0.9)
		return
	if float(art_cd.get(id, 0.0)) > 0.0:
		FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "%.0f s" % ceilf(art_cd[id]), Color(0.7, 0.75, 0.85), 0.8)
		return
	if not a.get("tree", false) and stats.proficiency() < 1.0 and stats.cls != "wanderer":        # class arts need a class weapon in hand (PLANS.md "Proficiency")
		var kinds: Array = []
		for k in stats.info().weapons:
			var kn := str(Gear.KIND_NAMES.get(k, "")).to_lower()
			if kn != "" and not kinds.has(kn):
				kinds.append(kn)
		FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "%s needs a class weapon" % a.name, Color(1.0, 0.7, 0.4), 1.2)
		system("%s needs a class weapon in hand: %s" % [a.name, ", ".join(kinds.slice(0, 4))])
		_snd("ui_back", -6.0)
		return
	if id in ["tame", "command", "beast_heal"]:                         # the Tamer's arts say no before anything is spent
		var why := Tamer.check(self, id)
		if why != "":
			FX.popup(get_parent(), global_position + Vector3.UP * 2.0, why, Color(0.85, 0.9, 0.8), 1.0)
			system(why)
			_snd("ui_back", -6.0)
			return
	if id in ["aimed_shot", "pinning_shot"] and not _bow():
		_refuse_art("%s needs a bow" % a.name, "%s needs a bow in hand: a bow, shortbow or crossbow" % a.name)
		return
	if id == "calm_beast":
		calm_target = _calm_pick()
		if calm_target == null:
			_refuse_art("No beast to calm", "No beast to calm within %d m" % int(a.range))
			return
	if id == "shadow_step":
		step_target = _step_pick()
		if step_target == null:
			_refuse_art("No target to step to", "No target within %d m" % int(a.range))
			return
	if id == "beast_ally":
		ally_target = _ally_pick()
		if ally_target == null:
			_refuse_art("No beast to call", "No beast to befriend within %d m (not a boss, person or contract target)" % int(a.range))
			return
	var mp_need: float = art_mp(a)
	if godded():
		mp_need = 0.0                                       # (also what a broken chant would refund)
	if not godded() and (stats.sp < float(a.sp) or stats.mp < mp_need):
		FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "Not enough %s" % ("MP" if stats.mp < mp_need else "stamina"), Color(0.7, 0.75, 0.85), 0.8)
		_snd("ui_back", -6.0)
		return
	_pay_sp(float(a.sp))
	stats.mp -= mp_need
	art_cd[id] = float(a.cd) * (1.0 + node_mod(id + "_cd"))
	combat_t = 8.0
	sprint = false
	atk_queued = false
	atk_target = _pick_target()
	aim_hold = 0.0
	shot_art = ""
	if st == AIR and not air_art_used and not id in BOW_ARTS and air_held < AIR_HANG_MAX:     # a blade or cast art holds the fall a moment, once
		air_art_used = true
		art_hang = ART_HANG
		velocity.y = maxf(velocity.y, 1.0)
	if id in AIMED_ARTS:                         # bolts, arrows and ground spells go where the crosshair is, not where the body faces
		_aim_art()
	if id == "calm_beast":
		atk_target = calm_target
	if id == "beast_ally":
		atk_target = ally_target
	if id == "shadow_step":
		atk_target = step_target
	if id == "tame":
		atk_target = tame_target                 # the locked one first (Tamer.check), not the lock-on-only rule above
	FX.popup(get_parent(), global_position + Vector3.UP * 2.3, a.name, Color(1.0, 0.85, 0.45), 1.0)
	var tier := art_tier(id, a)
	if tier > 0:                                 # magic: the tier sets the circles, the cast time and the chant
		_begin_cast(id, tier, mp_need)
		return
	match id:
		"power_slash":
			_art_swing("power_slash", 2.6, 0.75, 0.32, 9.0, 3.0, 1.1, "finisher", 5.0)
		"whirlwind":
			_art_swing("whirlwind", 1.1, 1.0, 0.2, 3.0, 1.5, 0.0, "whirl", 1.5)
			art_hits = [0.2, 0.5, 0.8]
		"war_cry":
			_art_swing("cry", 0.0, 0.7, 99.0, 0.0, 0.0, 0.0, "cry", 0.0)
			buff_atk_t = 12.0
			stats.atk_buff = 1.3
			FX.ring(get_parent(), global_position, Color(1.0, 0.35, 0.25), 7.0, 0.5)
			_snd("cry", -1.0)
			shake = maxf(shake, 0.5)
			for m in _monsters_near(9.0):
				m.aggro = true
				m.state = "chase"
				if not m.spec.get("big", false):
					m.stagger = maxf(m.stagger, 0.6)
					m.atk_t = -1.0
		"shield_bash":
			_art_swing("bash", 1.2, 0.55, 0.2, 6.0, 0.0, 0.0, "bash", 4.0)
		"parry_counter":
			_art_swing("stance", 0.0, 1.0, 99.0, 0.0, 0.0, 0.0, "", 0.0)
			counter_stance_t = 1.0
		"rally":
			_art_swing("cry", 0.0, 0.7, 99.0, 0.0, 0.0, 0.0, "cry", 0.0)
			buff_def_t = 12.0
			stats.def_buff = 1.4
			FX.ring(get_parent(), global_position, Color(0.45, 0.75, 1.0), 5.0, 0.5)
			_snd("parry", -4.0, 0.7)
		"charged_shot":
			_start_charge(slot)
		"aimed_shot":
			_start_art_shot(id, float(a.draw))
		"rising_cut":
			_art_swing("rising_cut", float(a.mult) * (1.0 + node_mod("rising_cut_dmg")), 0.75, 0.32, 4.0, 5.0, 1.25, "finisher", 5.0)
		"sweeping_cut":
			_art_swing("sweeping_cut", float(a.mult), 0.6, 0.22, 4.0, 0.5, 0.0, "finisher", 2.0)
		"pinning_shot":
			_start_art_shot(id, float(a.draw))
		"shadow_step":
			_shadow_step()
		"palm_strike":
			_art_swing("palm", float(a.mult), 0.5, 0.18, 4.0, 0.0, 0.0, "hook", 3.0)
		"sneak":
			sneak_t = float(a.dur) + node_mod("sneak_time")
			sneak_scan = 0.0
			_snd("swing", -10.0, 0.5)
		"brace":
			_art_swing("cry", 0.0, 0.7, 99.0, 0.0, 0.0, 0.0, "cry", 0.0)
			brace_t = float(a.dur)
			stats.brace_buff = 1.0 + float(a.def) + node_mod("brace_def")
			FX.ring(get_parent(), global_position, Color(0.55, 0.75, 1.0), 3.5, 0.4)
			_snd("parry", -5.0, 0.6)
		"multishot":
			_bow_draw(0.15, 0.85, false)
			_art_swing("aim", 0.0, 0.55, 99.0, 0.0, 0.0, 0.0, "aim", 0.0)
			_after(0.15, func():
				_act("shoot")
				var from := _bow_from(_attack_dir())
				var mid := bow_dir(from)
				for k in 5:
					_arrow(Basis(Vector3.UP, (k - 2) * deg_to_rad(9.0)) * mid, float(a.mult), atk_target if k == 2 else null, 0.0, false, 42.0, 2.5, from)
				bow_loosed += 1)
		"trap":
			_art_swing("cast", 0.0, 0.45, 99.0, 0.0, 0.0, 0.0, "interact", 0.0)
			_set_trap(global_position + _attack_dir() * 0.9)
		"backstab":
			_backstab()
		"smoke_bomb":
			_art_swing("cast", 0.0, 0.4, 99.0, 0.0, 0.0, 0.0, "throw", 0.0)
			_smoke(global_position)
		"steal":
			_art_swing("steal", 0.0, 0.4, 99.0, 0.0, 0.0, 0.0, "attack", 2.0)
			_steal()
		"rush_combo":
			_art_swing("rush", 0.0, 1.15, 99.0, 0.0, 0.0, 0.0, "", 2.0)
			art_hits = [0.05, 0.18, 0.31, 0.44, 0.57, 0.7, 0.9]
		"counter_stance":
			_art_swing("stance", 0.0, 1.0, 99.0, 0.0, 0.0, 0.0, "", 0.0)
			counter_stance_t = 1.0
			FX.ring(get_parent(), global_position, Projectile.COLORS.ki, 1.8, 0.4)
		"command":
			_art_swing("cast", 0.0, 0.4, 99.0, 0.0, 0.0, 0.0, "interact", 0.0)
			Tamer.command(self)
			skill_grow("tame")

# Aimed Shot (a quick snap: sure crit, harder from far) and Pinning Shot (slows): a short draw, loosed by _strike
func _start_art_shot(id: String, draw: float) -> void:
	_bow_draw(draw, 1.0, true)
	_art_swing("aim", 0.0, draw + 0.3, draw, 0.0, 0.0, 0.0, "aim", 0.0)
	shot_art = id
	var col: Color = PIN_TINT if id == "pinning_shot" else Color(1.0, 0.95, 0.75)
	FX.flash(get_parent(), global_position + Vector3.UP * 1.35 + _attack_dir() * 0.7, col, 0.5, draw)
	_snd("parry", -10.0, 2.0 if id == "aimed_shot" else 1.2)

func _loose_art() -> void:
	var a: Dictionary = Arts.ARTS[shot_art]
	_aim_art()
	_act("shoot")
	var from := _bow_from(_attack_dir())
	var aim := bow_dir(from)                                    # flat when nobody is picked out, mostly flat onto a low target (see bow_dir)
	if shot_art == "aimed_shot":
		var pr := _arrow(aim, float(a.mult), atk_target, 1.0, false, float(a.speed), 1.5, from)
		pr.far_bonus = float(a.far_bonus)
		pr.far_dist = float(a.far)
		FX.flash(get_parent(), from + aim * 0.4, Color(1.0, 1.0, 0.9), 1.8, 0.18)
		FX.ring(get_parent(), global_position, Color(1.0, 0.95, 0.75), 1.4, 0.2)
		_snd("parry", -4.0, 1.8)
	else:
		var slow := float(a.slow)
		var pr := _arrow(aim, float(a.mult), atk_target, 0.0, false, 55.0, 2.0, from, PIN_TINT)
		pr.on_hit = func(m): m.status("slow", slow, 0.5)
		FX.flash(get_parent(), from + aim * 0.3, PIN_TINT, 1.0, 0.15)
	shot_art = ""
	bow_loosed += 1
	shake = maxf(shake, 0.2)

# Charged Shot: the art key is held to charge (rooted), released (or full for too long) to loose
func _start_charge(slot: int) -> void:
	_bow_draw(float(Arts.ARTS.charged_shot.times[2]), 1.2, true)
	bow_hold = true
	_art_swing("charge", 0.0, 99.0, 99.0, 0.0, 0.0, 0.0, "draw", 0.0)
	charge_key = "art%d" % slot
	charge_stage = 0
	draw_key = _draw_id()
	FX.ring(get_parent(), global_position, Color(1.0, 0.9, 0.6), 1.2, 0.4)
	_snd("parry", -12.0, 1.1)

func _charging() -> bool:
	return atk_t >= 0.0 and atk_kind == "charge" and not atk_hit

func _tick_charge() -> void:
	if ui_lock or not _bow() or draw_key != _draw_id():
		_drop_draw()
		return
	combat_t = 8.0
	sprint = false
	face_dir = _attack_dir()
	_aim_art()
	var a: Dictionary = Arts.ARTS.charged_shot
	var stage := 0
	for t in a.times:
		if atk_t >= float(t):
			stage += 1
	if stage > charge_stage:                           # each stage: the ring and glow grow, the note rises
		charge_stage = stage
		var at := global_position + Vector3.UP * 1.35 + _attack_dir() * 0.7
		var col := Color(1.0, 0.95 - stage * 0.12, 0.7 - stage * 0.18)
		FX.ring(get_parent(), global_position, col, 1.2 + stage * 0.7, 0.35)
		FX.flash(get_parent(), at, col, 0.4 + stage * 0.35, 0.25)
		SFX.gather(get_parent(), at, col, 0.35 + stage * 0.15, 8 + stage * 4)
		_snd("parry", -11.0 + stage * 2.0, 1.1 + stage * 0.3)
	if atk_t >= float(a.hold) or (atk_t >= CHARGE_TAP and not Input.is_action_pressed(charge_key)):
		_loose_charged()

func _loose_charged() -> void:
	var a: Dictionary = Arts.ARTS.charged_shot
	var stage := maxi(charge_stage, 1)
	_aim_art()
	_act("shoot")
	var from := _bow_from(_attack_dir())
	var aim := bow_dir(from)
	_arrow(aim, float(a.stages[stage - 1]), atk_target, 0.0, true, 60.0, 9.0, from)
	bow_loosed += 1
	atk_hit = true
	atk_t = 0.0
	atk_dur = 0.35
	FX.flash(get_parent(), from + aim * 0.3, Color(1.0, 0.9, 0.6), 1.2 + stage * 0.4, 0.18)
	_snd("swing", -2.0, 0.6)
	shake = maxf(shake, 0.2 + stage * 0.12)

# what the HUD's reticle shows: ["shot", how far drawn] or ["charge", how far, stage]; empty when nothing is drawn
func draw_state() -> Array:
	if atk_t < 0.0 or atk_hit:
		return []
	if atk_kind == "shot":
		return ["shot", clampf(atk_t / DRAW_TIME, 0.0, 1.0)]
	if atk_kind == "charge":
		return ["charge", clampf(atk_t / float(Arts.ARTS.charged_shot.times[2]), 0.0, 1.0), charge_stage]
	return []

# an art says no before anything is spent
func _refuse_art(short: String, line: String) -> void:
	FX.popup(get_parent(), global_position + Vector3.UP * 2.0, short, Color(1.0, 0.7, 0.4), 1.1)
	system(line)
	_snd("ui_back", -6.0)

func _calmable(m: Node3D) -> bool:
	return Tamer.valid(m) and m.alive() and not m.tamed and not m.spec.has("folk") and not m.spec.get("big", false) and (not m.spec.has("name") or m.spec.get("elite", false)) \
		and m.global_position.distance_to(global_position) <= float(Arts.ARTS.calm_beast.range) + float(m.radius)

# Calm Beast's target: the locked or aimed one, else the nearest that is after you, else the nearest
func _calm_pick() -> Node3D:
	var m: Node3D = Tamer.pick_target(self)
	if m != null and _calmable(m):
		return m
	var best: Node3D = null
	var bs := 1e9
	for o in _monsters_near(float(Arts.ARTS.calm_beast.range) + 3.0):
		if _calmable(o):
			var sc: float = o.global_position.distance_to(global_position) + (0.0 if o.state == "chase" else 100.0)
			if sc < bs:
				bs = sc
				best = o
	return best

# where a spell comes from: the head of the staff (wand, mace, tome) in hand, else the hand
func _cast_from() -> Vector3:
	if rig != null and is_instance_valid(rig):
		var tip: Vector3 = rig.cast_tip()
		if tip != Vector3.INF:
			return tip
	return global_position + Vector3.UP * 1.35 + _attack_dir() * 0.6

func chant_omission() -> bool:
	return chant_omission_dbg or stats.has_passive("chant_omission")

# how much of the walking speed a casting body keeps
func _cast_move() -> float:
	return Magic.move_factor(int(cast.tier))

# the press of a magic art: pay was taken; the pose, the circles and the chant start, and the spell goes off after the tier's cast time
func _begin_cast(id: String, tier: int, mp_spent: float) -> void:
	var ct := Magic.cast_time(tier, chant_omission())
	if Arts.cast_of(id) > 0.0:
		ct = Arts.cast_of(id)                            # Tame: a slow, calm cast whatever its tier
	var el := Magic.element_of(id)
	_art_swing("cast", 0.0, ct + 0.28, 99.0, 0.0, 0.0, 0.0, "spell", 0.0)
	if id in AIMED_ARTS:
		aim_hold = ct + 0.8                              # keep facing the aim through the cast
	var point := _art_point(id)
	cast = {"id": id, "tier": tier, "t": 0.0, "ct": ct, "mp": mp_spent, "elem": el, "said": 0, "point": point}
	cast.circles = Magic.begin(self, tier, el, ct, point)
	cast.runes = Magic.runes(self, Magic.color_of(el), ct) if tier >= 6 else null

# where the circles and the flash of a magic art go: you (heal, barrier), your partner (Beast Heal), or the target / aimed spot
func _art_point(id: String) -> Vector3:
	if id == "beast_heal" and Tamer.valid(partner):
		return partner.global_position
	return global_position if id in Magic.SELF_ARTS or id == "beast_heal" else _spell_point(7.0)

func _tick_cast(dt: float) -> void:
	if cast.is_empty():
		return
	if atk_t < 0.0 or atk_kind != "cast":                # the pose was lost (a roll, a death): the spell fizzles
		_cancel_cast(false)
		return
	cast.t += dt
	Magic.track(cast.circles, self)
	var n := Magic.chant_due(int(cast.tier), float(cast.ct), float(cast.t), int(cast.said))
	while int(cast.said) < n:
		system(Magic.chant_line(str(cast.elem), int(cast.said)))
		cast.said += 1
	if cast.t >= float(cast.ct):
		var c := cast
		cast = {}
		Magic.clear_runes(c.runes)
		Magic.release(self, int(c.tier), str(c.elem), _art_point(str(c.id)))
		_release_spell(str(c.id))

# a hit lands on a caster mid-chant (tier 3 and up): a hard one breaks the spell, unless a Barrier covers the caster
func _chant_hit(dmg: float) -> void:
	if cast.is_empty() or int(cast.tier) < 3 or barrier_hp > 0.0:
		return
	if dmg < stats.max_hp() * Magic.POISE_FRAC:
		return
	_cancel_cast(true)

# the spell is gone before it was cast; broken by a blow it gives back half its MP
func _cancel_cast(broken: bool) -> void:
	if cast.is_empty():
		return
	var c := cast
	cast = {}
	Magic.shatter(self, c.circles, str(c.elem))
	Magic.clear_runes(c.runes)
	if broken:
		stats.mp = minf(stats.max_mp(), stats.mp + float(c.mp) * 0.5)
		art_cd[str(c.id)] = minf(float(art_cd.get(str(c.id), 0.0)), 1.5)
		atk_t = -1.0
		atk_queued = false
		hurt_stun = 0.3
		poise_t = 1.2
		_act("hit")
		FX.popup(get_parent(), global_position + Vector3.UP * 2.3, "Chant broken", Color(1.0, 0.5, 0.45), 1.1)
		system("Chant interrupted: the spell is lost")

# the effect of a magic art, at the end of its cast
func _release_spell(id: String) -> void:
	match id:
		"fire_bolt":
			_bolt("fire", 2.2, func(m): m.status("burn", 3.0, stats.matk() * 0.3 * Stats.Classes.power(stats.cls, "spell")))
		"ice_lance":
			_bolt("ice", 1.8, func(m):
				m.status("slow", 4.0)
				m.stagger = maxf(m.stagger, 0.3))
		"thunder":
			_thunder()
		"heal":
			_heal_self(0.35)
		"minor_heal":
			var full: bool = stats.hp >= stats.max_hp() - 0.5     # (judged before the heal)
			var fight := in_combat()
			_heal_self(float(Arts.ARTS.minor_heal.heal))
			if full:
				skill_grow("heal_full")
			else:
				skill_grow("minor_heal")
				if fight:
					skill_grow("heal_fight")
		"arc_burst":
			_arc_burst()
		"sacred_spark":
			var sp := _bolt("holy", float(Arts.ARTS.sacred_spark.mult), Callable())
			sp.src = "holy"
			sp.dtype = "light"
			sp.drain = float(Arts.ARTS.sacred_spark.drain)
		"beast_ally":
			if not Tamer.allyable(ally_target) or ally_target.global_position.distance_to(global_position) > float(Arts.ARTS.beast_ally.range) + 3.0:
				FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "It got away", Color(0.8, 0.8, 0.85), 0.9)
				stats.mp = minf(stats.max_mp(), stats.mp + art_mp(Arts.ARTS.beast_ally))
				art_cd[id] = 1.5
				return
			end_ally()                                            # one ally at a time
			beast_ally = ally_target
			beast_ally.start_ally(self, float(Arts.ARTS.beast_ally.dur))
			FX.popup(get_parent(), beast_ally.global_position + Vector3.UP * (float(beast_ally.spec.h) + 0.5), "Ally!", Color(0.6, 1.0, 0.7), 1.2)
			FX.ring(get_parent(), beast_ally.global_position, Color(0.55, 1.0, 0.65), 1.8, 0.4)
			_snd("tame", -4.0)
		"blast":
			_bolt("arcane", blast_mult(), Callable())
		"calm_beast":
			if not Tamer.valid(calm_target) or not calm_target.alive():
				return
			var fresh: bool = calm_target.soothed_t <= 0.0
			calm_target.calm(float(Arts.ARTS.calm_beast.dur) + node_mod("calm_time"))
			calm_target.calmed_by_me = true
			if fresh:
				skill_grow("calm")
			FX.popup(get_parent(), calm_target.global_position + Vector3.UP * (float(calm_target.spec.h) + 0.5), "Calmed", Color(0.6, 1.0, 0.7), 1.1)
			FX.ring(get_parent(), calm_target.global_position, Color(0.55, 1.0, 0.65), 1.8, 0.4)
			_snd("tame", -6.0)
		"barrier":
			barrier_hp = stats.max_hp() * 0.4
			barrier_t = 10.0
			FX.ring(get_parent(), global_position, Color(0.5, 0.8, 1.0), 2.5, 0.35)
			SFX.rise(get_parent(), global_position, Color(0.5, 0.8, 1.0), 10, 0.8)
			_snd("parry", -5.0, 1.4)
		"holy_smite":
			var at := _spell_point(7.0)
			SFX.smite(get_parent(), at, self)                           # the seal, shafts of light raining down, then the column
			_snd("parry", -3.0, 0.8)
			for m in _monsters_near(14.0):
				var d: Vector3 = m.global_position - at
				if Vector2(d.x, d.z).length() < 2.2 + float(m.radius) * 0.5:
					_hit(m, 2.4, 3.0, 2.0, "light", 0.0, "holy")
		"ki_blast":
			FX.flash(get_parent(), _cast_from(), Projectile.COLORS.ki, 1.0, 0.3)
			_bolt("ki", 2.0, func(m):
				m.stagger = maxf(m.stagger, 0.6))
		"tame":
			Tamer.tame(self)
		"beast_heal":
			Tamer.heal(self)
	if id != "tame" and id != "minor_heal" and id != "calm_beast":     # (these count themselves)
		skill_grow(str(Skills.CAST_EVENT.get(id, "spell")))

func _heal_self(frac: float) -> void:
	var grace := 1.2 if perks.has("pilgrims_grace") else 1.0             # (a class quest perk)
	var amount: float = round(stats.max_hp() * frac * stats.heal_mult() * faith_mult() * grace)
	stats.hp = minf(stats.max_hp(), stats.hp + amount)
	FX.popup(get_parent(), global_position + Vector3.UP * 1.6, "+%d" % int(amount), Color(0.45, 1.0, 0.55), 1.2)
	FX.pillar(get_parent(), global_position, Color(0.5, 1.0, 0.6), 0.8, 3.0)
	SFX.rise(get_parent(), global_position, Color(0.5, 1.0, 0.6), 14, 0.9)
	FX.burst(get_parent(), global_position + Vector3.UP * 1.0, Color(0.6, 1.0, 0.6), 18, 2.5)
	hurt_flash = 0.0
	_snd("levelup", -6.0, 1.3)
# Arc Burst: everything around you is struck and thrown back
func _arc_burst() -> void:
	var a: Dictionary = Arts.ARTS.arc_burst
	var r := float(a.range)
	for m in _monsters_near(r + 4.0):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) < 2.6 and Vector2(d.x, d.z).length() < r + float(m.radius) * 0.5:
			_hit(m, float(a.mult), 9.0, 2.0, "arcane", 0.0, "spell")
	var col := Color(0.65, 0.6, 1.0)
	FX.ring(get_parent(), global_position, col, r, 0.4)
	FX.burst(get_parent(), global_position + Vector3.UP * 0.8, col, 30, 7.0)
	FX.flash(get_parent(), global_position + Vector3.UP * 1.0, col, 2.0, 0.2)
	_snd("slam", -6.0, 1.5)
	shake = maxf(shake, 0.35)

# Shadow Step's target: the locked or aimed one, else the nearest in front of the camera
func _step_pick() -> Node3D:
	var reach := float(Arts.ARTS.shadow_step.range)
	var m: Node3D = Tamer.pick_target(self)
	if m != null and m.global_position.distance_to(global_position) <= reach + float(m.radius):
		return m
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var best: Node3D = null
	var bd := 1e9
	for o in _monsters_near(reach + 1.0):
		var d: Vector3 = o.global_position - global_position
		d.y = 0.0
		if d.length() > reach + float(o.radius) or fwd.dot(d.normalized()) < 0.2:
			continue
		if d.length() < bd:
			bd = d.length()
			best = o
	return best

# blink behind the target, else beside it (never into rock or under the floor); the next dagger hit within 2 s is a backstab
func _shadow_step() -> void:
	var t := step_target
	if not Tamer.valid(t) or not t.alive():
		return
	var from := global_position
	var to := _step_spot(t)
	for p in [from, to]:
		FX.burst(get_parent(), p + Vector3.UP * 1.0, Color(0.35, 0.2, 0.5), 20, 3.0)
		FX.flash(get_parent(), p + Vector3.UP * 1.0, Color(0.5, 0.3, 0.8), 1.8, 0.25)
	global_position = to
	velocity = Vector3.ZERO
	var d: Vector3 = t.global_position - global_position
	d.y = 0.0
	if d.length() > 0.05:
		face_dir = d.normalized()
		yaw = atan2(-d.x, -d.z)
	step_t = float(Arts.ARTS.shadow_step.window)
	_snd("swing", -4.0, 0.6)
	skill_grow("step")

func _step_spot(t: Node3D) -> Vector3:
	var back := -Vector3(sin(t.yaw), 0, cos(t.yaw))
	var side := Vector3(back.z, 0, -back.x)
	for off in [back, side, -side]:
		var at: Vector3 = t.global_position + off * (float(t.radius) + 0.9)
		at.y = maxf(at.y, t.global_position.y - 1.0)
		if not _ray(t.global_position + Vector3.UP * 0.9, at + Vector3.UP * 0.9).is_empty():
			continue                                       # a wall between the target and the spot
		var top := at + Vector3.UP * 1.5
		var roof := _ray(at + Vector3.UP * 0.9, top)
		if not roof.is_empty():
			top = roof.position - Vector3.UP * 0.05
		var hit := _ray(top, top + Vector3.DOWN * 4.0)
		if hit.is_empty():
			continue
		var y := _rest_y(hit)
		if absf(y - t.global_position.y) > 1.5:
			continue
		at.y = y
		if _fits(at):
			return at
	return global_position

# the beast for Beast Ally: the locked or aimed one, else a calmed one, else the nearest
func _ally_pick() -> Node3D:
	var reach := float(Arts.ARTS.beast_ally.range)
	var m: Node3D = Tamer.pick_target(self)
	if Tamer.allyable(m) and m.global_position.distance_to(global_position) <= reach + float(m.radius):
		return m
	var best: Node3D = null
	var bs := 1e9
	for o in _monsters_near(reach + 3.0):
		if not Tamer.allyable(o) or o.global_position.distance_to(global_position) > reach + float(o.radius):
			continue
		var sc: float = o.global_position.distance_to(global_position) + (0.0 if o.soothed_t > 0.0 else 100.0)
		if sc < bs:
			bs = sc
			best = o
	return best

# run `f` after `sec` seconds (a spell released once its circle has formed)
func _after(sec: float, f: Callable) -> void:
	get_tree().create_timer(sec).timeout.connect(func():
		if dead_t < 0.0:
			f.call())

# a spell bolt from the casting hand toward the art's target (or straight ahead); `effect(monster)` runs on a hit
func _bolt(kind: String, mult: float, effect: Callable) -> Node3D:
	var pr: Node3D = Projectile.new()
	get_parent().add_child(pr)
	pr.caster = self
	pr.kind = kind
	pr.mult = mult
	if not is_instance_valid(atk_target):                  # it can die and be freed between the press and the release
		atk_target = null
	pr.target = atk_target
	if effect.is_valid():
		pr.on_hit = effect
	var from := _cast_from()
	last_cast_from = from
	var aim := _aim_at(atk_target, 1.35, from)             # from the staff's head to what the crosshair is on
	pr.launch(from, aim)
	_snd("swing", -4.0, 1.6 if kind == "ice" else 1.3)
	return pr

# where a ground spell lands: on the target, else the ground under the crosshair (at most 14 m out), else `ahead` metres in front
func _spell_point(ahead: float) -> Vector3:
	if atk_target and is_instance_valid(atk_target) and atk_target.alive():
		return atk_target.global_position
	if aim_hold > 0.0:
		var d := aim_pt - global_position
		d.y = 0.0
		if d.length() > 14.0:
			d = d.normalized() * 14.0
		var xz := global_position + d
		var q := PhysicsRayQueryParameters3D.create(xz + Vector3.UP * 40.0, xz + Vector3.DOWN * 40.0, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		xz.y = hit.position.y if not hit.is_empty() else global_position.y
		return xz
	return global_position + _attack_dir() * ahead

# Thunder: strike the target (or the ground ahead), then leap to up to two more within 5 m
func _thunder() -> void:
	var at := _spell_point(7.0)
	SFX.strike(get_parent(), at, self)
	_snd("slam", -3.0, 1.6)
	shake = maxf(shake, 0.45)
	var struck: Array = []
	for m in _monsters_near(14.0):
		var d: Vector3 = m.global_position - at
		if Vector2(d.x, d.z).length() < 1.6 + float(m.radius):
			_hit(m, 2.6, 2.0, 1.0, "lightning", 0.0, "spell")
			m.stagger = maxf(m.stagger, 0.8)
			struck.append(m)
			break
	if struck.is_empty():
		return
	var from: Node3D = struck[0]
	for m in _monsters_near(30.0):
		if struck.size() >= 3:
			break
		if struck.has(m) or m.global_position.distance_to(from.global_position) > 5.0:
			continue
		SFX.arc(get_parent(), from.global_position + Vector3.UP * float(from.spec.h) * 0.5, m.global_position + Vector3.UP * float(m.spec.h) * 0.5)
		SFX.strike(get_parent(), m.global_position, self)
		_hit(m, 1.3, 1.5, 0.5, "lightning", 0.0, "spell")
		m.stagger = maxf(m.stagger, 0.5)
		struck.append(m)

# start an art that runs on the attack timer (the same strike, hit-stop and knockback as the combo)
func _art_swing(kind: String, mult: float, dur: float, hit_at: float, push: float, lift: float, tilt: float, anim: String, lunge: float) -> void:
	whip_k = -1
	atk_kind = kind
	atk_t = 0.0
	atk_hit = false
	atk_mult = mult
	atk_dur = dur
	atk_hit_at = hit_at
	atk_push = push
	atk_lift = lift
	atk_tilt = tilt
	art_hits = []
	combo = 0
	if anim == "spell" and rig != null and rig.casting_weapon():
		anim = "cast"                                          # a staff, wand, mace or tome in hand: a pose of its own (character.gd), not the empty-handed shot
	if anim != "":
		_act(anim)
	if mult > 0.0:
		_snd("swing", -3.0, 0.75)
	if lunge > 0.0:
		var dir := _attack_dir()
		velocity.x += dir.x * lunge
		velocity.z += dir.z * lunge

# Whirlwind: a cut all round at each time in art_hits
func _whirl_hit() -> void:
	for m in _monsters_near(4.5):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) < 2.6 and Vector2(d.x, d.z).length() < 2.4 + float(m.radius) * 0.5:
			_hit(m, atk_mult, atk_push, atk_lift)
	FX.slash(get_parent(), global_position + Vector3.UP * 0.95, Basis(Vector3.UP, atk_t * TAU * 1.6) * Vector3.FORWARD,
		Color(1.0, 0.75, 0.4, 0.95), 2.3, 300.0, 0.15, 0.2)
	_snd("swing", -4.0, 1.1)

# Parry Counter: the blow is parried and answered at once
func _counter(attacker: Node3D) -> void:
	counter_stance_t = 0.0
	counter_t = 1.8                                        # the answer is a guaranteed critical
	FX.popup(get_parent(), global_position + Vector3.UP * 2.0, "COUNTER", Color(1.0, 0.85, 0.3), 1.5)
	_snd("parry", -1.0)
	skill_grow("parry")
	hitstop(0.16)
	shake = maxf(shake, 0.55)
	if attacker and attacker.has_method("parried"):
		attacker.parried(global_position)
	atk_target = attacker
	_art_swing("counter", 2.6, 0.6, 0.12, 7.0, 2.5, 1.0, "hook" if _unarmed() else "finisher", 3.0)

# fists or gauntlets: punches (blunt) instead of cuts
func _unarmed() -> bool:
	return stats.weapon_kind in ["fists", "gauntlets"]

# a whip in hand: LMB lashes (its own three-hit chain, WHIP_* below, reach 3.6 m and 4.2 m)
func _whip() -> bool:
	return stats.weapon_kind == "whip"

# the damage type of the weapon in hand
func _wtype() -> String:
	if stats.weapon_kind in ["fists", "gauntlets", "mace"]:
		return "blunt"
	return "pierce" if stats.weapon_kind in ["spear", "dagger"] else "slash"

# from the chest (or `from`) toward `t`'s middle, else toward the crosshair's point, else straight ahead
func _aim_at(t: Node3D, h: float, from := Vector3.INF) -> Vector3:
	if from == Vector3.INF:
		from = global_position + Vector3.UP * h
	if t and is_instance_valid(t) and t.alive():
		return (t.global_position + Vector3.UP * float(t.spec.h) * 0.5 - from).normalized()
	if aim_hold > 0.0:
		var d := aim_pt - from
		if d.length() > 3.0:                      # a point right at your feet would point the bolt oddly: use the look direction then
			return d.normalized()
		return aim_ray
	return _attack_dir()

# the screen point the crosshair is at: the centre while the mouse is captured, else the cursor (tests always use the centre)
func aim_screen() -> Vector2:
	var vp := get_viewport()
	if Pointer.mode() == Input.MOUSE_MODE_CAPTURED or Engine.has_meta("no_capture"):
		return vp.get_visible_rect().size * 0.5
	return vp.get_mouse_position()

# What the crosshair points at: a ray from the camera through the aim point, past the player's own body, against the world.
# Sets aim_mon when it passes close to a living monster (aim assist), whose middle is then the point. Range 40 m.
func _aim_point() -> Vector3:
	aim_mon = null
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		aim_ray = _attack_dir()
		return global_position + Vector3.UP * 1.35 + aim_ray * 40.0
	var sp := aim_screen()
	var dir := cam.project_ray_normal(sp)
	var o := cam.project_ray_origin(sp)
	var head := global_position + Vector3.UP * 1.3
	o += dir * maxf((head - o).dot(dir), 0.0)         # start level with the player: nothing behind or at the body is aimed at
	aim_ray = dir
	var q := PhysicsRayQueryParameters3D.create(o, o + dir * 40.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var reach := 40.0
	var pt := o + dir * 40.0
	if not hit.is_empty():
		pt = hit.position
		reach = o.distance_to(pt)
	var best := 1e9
	for m in _monsters_near(46.0):
		var c: Vector3 = m.global_position + Vector3.UP * float(m.spec.h) * 0.5
		var t := (c - o).dot(dir)
		if t < 0.0 or t > reach + float(m.radius):      # behind the player, or hidden by a wall
			continue
		var lat := (c - (o + dir * t)).length()
		var rad := 0.8 + t * 0.012 + float(m.radius) * 0.5    # a little more forgiving the farther away
		var score := lat / rad
		if score < 1.0 and score < best:
			best = score
			aim_mon = m
	aim_mark = false
	if aim_mon:
		return aim_mon.global_position + Vector3.UP * float(aim_mon.spec.h) * 0.5
	for tg in get_tree().get_nodes_in_group("arrow_targets"):      # the range's straw men (range.gd): aim where the crosshair is, at their distance
		var c: Vector3 = (tg as Node3D).global_position + Vector3.UP * 1.2
		var t := (c - o).dot(dir)
		if t > 0.0 and t <= 40.0 and (c - (o + dir * t)).length() < 1.6:
			aim_mark = true
			return o + dir * t
	return pt

# an aimed art is pressed: fix what the crosshair points at, and turn to face it
func _aim_art() -> void:
	aim_pt = _aim_point()
	var tgt: Node3D = aim_mon
	if tgt == null and lock_target and is_instance_valid(lock_target) and lock_target.alive():
		tgt = lock_target                               # locked on and not aiming at anyone else: the lock-on wins
	atk_target = tgt
	aim_hold = 0.8                                      # the body turns through _attack_dir; the camera stays where the player put it

# an arrow from the bow toward `dir` (homing a little on `t`): pierce damage, a slight drop; `pierce` flies through them all
func _arrow(dir: Vector3, mult: float, t: Node3D, crit_bonus := 0.0, pierce := false, speed := 42.0, push := 2.5, from := Vector3.INF, tint := Color(0, 0, 0, 0)) -> Node3D:
	var pr: Node3D = Projectile.new()
	get_parent().add_child(pr)
	pr.caster = self
	pr.kind = "arrow"
	pr.mult = mult * (1.1 if perks.has("hunters_eye") else 1.0)         # (a class quest perk)
	pr.speed = speed
	pr.gravity = 2.5
	pr.push = push
	pr.pierce = pierce
	pr.life = 1.1
	pr.target = t
	pr.crit_bonus = crit_bonus
	pr.tint = tint
	pr.launch(from if from != Vector3.INF else global_position + Vector3.UP * 1.35 + Vector3(dir.x, 0, dir.z).normalized() * 0.6, dir)
	_snd("swing", -6.0, 1.9)
	return pr

# Rush Combo: one punch of the flurry (alternating fists); the last is a heavy blow that launches
func _rush_hit(last: bool) -> void:
	_act("hook" if last else ("jab" if art_hits.size() % 2 == 0 else "cross"))
	var dir := _attack_dir()
	var step := 3.0 if last else 1.2
	if atk_target and is_instance_valid(atk_target) and atk_target.alive():    # keep on them through the flurry
		var gap: float = global_position.distance_to(atk_target.global_position) - 1.1 - float(atk_target.radius)
		step = clampf(gap * 6.0, step, 8.0)
	velocity.x += dir.x * step
	velocity.z += dir.z * step
	for m in _monsters_near(5.0):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) > 2.6:
			continue
		d.y = 0
		if d.length() < 2.0 + float(m.radius) and (d.length() < 0.9 or dir.dot(d.normalized()) > 0.2):
			_hit(m, 1.5 if last else 0.7, 8.0 if last else 0.6, 3.0 if last else 0.0, "blunt", 0.0, "fist")
			if not last:
				m.stagger = maxf(m.stagger, 0.35)                # held in place through the flurry
	var side := Vector3(-dir.z, 0, dir.x) * randf_range(-0.3, 0.3)
	var at := global_position + Vector3.UP * (1.15 + randf_range(-0.15, 0.15)) + dir * 1.0 + side
	FX.flash(get_parent(), at, Color(1.0, 0.85, 0.5) if last else Color(0.9, 0.9, 1.0), 1.5 if last else 0.7, 0.1)
	_snd("swing", -6.0, randf_range(1.4, 1.7))
	if last:
		FX.ring(get_parent(), global_position, Color(1.0, 0.8, 0.45), 3.0, 0.3)
		shake = maxf(shake, 0.4)

# Trap: a snare on the ground; the first monster to step in is caught (x1.5) and held. Two at a time, 20 s each.
func _set_trap(at: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 3.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at = hit.position
	while traps.size() >= 2:
		var old: Dictionary = traps.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()
	var root := Node3D.new()
	get_parent().add_child(root)
	root.global_position = at + Vector3.UP * 0.03
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.32, 0.3, 0.28)
	metal.metallic = 0.7
	metal.roughness = 0.45
	var ring := MeshInstance3D.new()                      # the jaws: a ring with teeth
	var tm := TorusMesh.new()
	tm.inner_radius = 0.36
	tm.outer_radius = 0.42
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = metal
	root.add_child(ring)
	for k in 10:
		var tooth := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.03
		cm.height = 0.12
		cm.radial_segments = 4
		tooth.mesh = cm
		tooth.material_override = metal
		var a := k * TAU / 10.0
		tooth.position = Vector3(cos(a) * 0.36, 0.06, sin(a) * 0.36)
		tooth.rotation = Vector3(0, -a, -0.5)
		root.add_child(tooth)
	var glow := MeshInstance3D.new()                      # a faint ring of light so it can be seen in the grass
	var gq := QuadMesh.new()
	gq.size = Vector2(1.3, 1.3)
	glow.mesh = gq
	glow.material_override = FX.soft_mat(Color(0.6, 1.0, 0.5, 0.6), FX.ring_tex(), 0)
	glow.rotation = Vector3(-PI * 0.5, 0, 0)
	glow.position.y = 0.02
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	traps.append({"node": root, "t": 20.0})
	_snd("clang", -8.0, 1.4)

func _tick_traps(dt: float) -> void:
	for tr in traps.duplicate():
		tr.t -= dt
		if not is_instance_valid(tr.node) or tr.t <= 0.0:
			if is_instance_valid(tr.node):
				tr.node.queue_free()
			traps.erase(tr)
			continue
		var at: Vector3 = tr.node.global_position
		for m in get_tree().get_nodes_in_group("monsters"):
			if not m.alive() or float(m.spec.get("fly", 0.0)) > 0.0:
				continue
			var d: Vector3 = m.global_position - at
			if absf(d.y) < 1.0 and Vector2(d.x, d.z).length() < 0.7 + float(m.radius) * 0.5:
				_hit(m, 1.5, 0.0, 0.0, "pierce", 0.0, "none")
				m.stagger = maxf(m.stagger, 2.5 if not m.spec.get("big", false) else 1.0)
				m.status("slow", 4.0)
				m.velocity = Vector3.ZERO
				FX.burst(get_parent(), at + Vector3.UP * 0.3, Color(0.8, 0.8, 0.75), 14, 3.0)
				FX.ring(get_parent(), at, Color(0.6, 1.0, 0.5), 1.6, 0.25)
				FX.popup(get_parent(), m.global_position + Vector3.UP * (float(m.spec.h) + 0.5), "CAUGHT", Color(0.7, 1.0, 0.6), 1.0)
				_snd("clang", -2.0, 0.9)
				tr.node.queue_free()
				traps.erase(tr)
				break

# Backstab: step through the shadows to behind the target (or a few metres ahead) and stab; always critical
func _backstab() -> void:
	var t := atk_target
	var from := global_position
	var to := global_position + _attack_dir() * 4.0
	if t and is_instance_valid(t) and t.alive() and t.global_position.distance_to(global_position) < 9.0:
		var fwd := Vector3(sin(t.yaw), 0, cos(t.yaw))
		to = t.global_position - fwd * (float(t.radius) + 0.9)
		to.y = maxf(to.y, global_position.y - 1.0)
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.9, to + Vector3.UP * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():                                 # a wall in the way: stop short of it
		to = hit.position - (to - from).normalized() * 0.5 - Vector3.UP * 0.9
	to = _landing(from, to)
	for p in [from, to]:
		FX.burst(get_parent(), p + Vector3.UP * 1.0, Color(0.35, 0.2, 0.5), 20, 3.0)
		FX.flash(get_parent(), p + Vector3.UP * 1.0, Color(0.5, 0.3, 0.8), 1.8, 0.25)
	global_position = to
	velocity = Vector3.ZERO
	if t and is_instance_valid(t):
		var d := t.global_position - global_position
		face_dir = Vector3(d.x, 0, d.z).normalized()
	_snd("swing", -4.0, 0.6)
	_art_swing("backstab", 3.0, 0.5, 0.14, 4.0, 0.5, 0.3, "attack3", 0.0)

# Where Backstab may put you. The target's height is not the ground's (on a slope that is well under the terrain, and the capsule wedges
# there), so: the real floor under `to` by a ray (not World.height: cave floor, roofs), walked back towards `from` until the body fits.
# Too high over any floor (a bat, past an edge): arrive in the air and fall.
func _landing(from: Vector3, to: Vector3) -> Vector3:
	var n := ceili(from.distance_to(to) / 0.4)
	for k in n:
		var at := to.lerp(from, float(k) / float(n))
		var top := at + Vector3.UP * 1.5
		var roof := _ray(at + Vector3.UP * 0.9, top)
		if not roof.is_empty():
			top = roof.position - Vector3.UP * 0.05
		var hit := _ray(top, top + Vector3.DOWN * 4.0)
		if not hit.is_empty():
			var y := _rest_y(hit)
			if at.y - y < 1.5:
				at.y = y
		if _fits(at):
			return at
	return from

# the height the capsule rests at on the floor a ray hit: a little over the point on a slope, where the round foot touches to one side
func _rest_y(hit: Dictionary) -> float:
	return hit.position.y + RADIUS * (1.0 / maxf(hit.normal.y, 0.6) - 1.0) + 0.02

# room for the body with its feet at `at` (the lowest 0.25 m is left out: a slope or a kerb there is not a wall)
func _fits(at: Vector3) -> bool:
	var c := CapsuleShape3D.new()
	c.radius = RADIUS * 0.9
	c.height = shape.height - 0.25
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = c
	q.transform = Transform3D(Basis(), at + Vector3.UP * (0.25 + c.height * 0.5))
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# The safety net, whatever the cause: in the air yet going nowhere means wedged (no jump or fall hangs still), so lift out to the nearest
# free floor. Costs a distance compare a step; rays only when it fires.
func _unstick(dt: float) -> void:
	if st != AIR or ui_lock or global_position.distance_squared_to(stuck_at) > 0.04:
		stuck_t = 0.0
		stuck_at = global_position
		return
	stuck_t += dt
	if stuck_t < STUCK_TIME:
		return
	stuck_t = 0.0
	var best := Vector3.INF
	for r in [0.0, 0.6, 1.2, 2.0, 3.0]:
		for d in (1 if r == 0.0 else 8):
			var side: Vector3 = global_position + Vector3(r, 0, 0).rotated(Vector3.UP, d * TAU / 8.0)
			for up in [1.2, 2.5]:
				var hit := _ray(side + Vector3.UP * up, side + Vector3.DOWN)
				if hit.is_empty() or hit.normal.y < cos(floor_max_angle):
					continue
				var at := Vector3(side.x, _rest_y(hit), side.z)
				if at.distance_squared_to(global_position) < best.distance_squared_to(global_position) and _fits(at):
					best = at
	if best == Vector3.INF:
		return                                             # nothing free: try again in a second
	unstuck_n += 1
	global_position = best
	velocity = Vector3.ZERO
	st = GROUND
	climb_ok = true
	plunging = false

# Smoke Bomb: a cloud where monsters cannot see (they lose you and cannot attack while inside)
func _smoke(at: Vector3) -> void:
	smoke_t = 5.0
	smoke_at = at
	smoke_tick = 0.0
	var p := CPUParticles3D.new()
	p.amount = 46
	p.lifetime = 2.2
	p.preprocess = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 2.6
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.7
	p.gravity = Vector3(0, 0.15, 0)
	p.scale_amount_min = 1.6
	p.scale_amount_max = 3.0
	var grow := Curve.new()                               # puffs swell as they drift (vertex-colour fades turn black on GL)
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(0.3, 1.0))
	grow.add_point(Vector2(1, 1.25))
	p.scale_amount_curve = grow
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = FX.soft_tex()
	m.albedo_color = Color(0.62, 0.62, 0.68, 0.45)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	q.material = m
	p.mesh = q
	get_parent().add_child(p)
	p.global_position = at + Vector3.UP * 1.0
	p.emitting = true
	get_tree().create_timer(5.0).timeout.connect(func(): p.emitting = false)
	get_tree().create_timer(7.5).timeout.connect(p.queue_free)
	FX.burst(get_parent(), at + Vector3.UP * 0.5, Color(0.7, 0.7, 0.75), 16, 5.0)
	FX.ring(get_parent(), at, Color(0.8, 0.8, 0.85), 3.5, 0.35)
	_snd("slam", -6.0, 1.6)

func _tick_smoke(dt: float) -> void:
	if smoke_t <= 0.0:
		return
	smoke_t -= dt
	smoke_tick -= dt
	if smoke_tick > 0.0:
		return
	smoke_tick = 0.25
	for m in get_tree().get_nodes_in_group("monsters"):
		if m.alive() and m.global_position.distance_to(smoke_at) < 4.0 + float(m.radius):
			m.status("blind", 0.8)

# Steal: gold from the enemy in front (once each); LUK raises the odds
func _steal() -> void:
	var dir := _attack_dir()
	var best: Node3D = null
	for m in _monsters_near(4.0):
		var d: Vector3 = m.global_position - global_position
		d.y = 0
		if d.length() < 1.6 + float(m.radius) and (d.length() < 0.9 or dir.dot(d.normalized()) > 0.2):
			best = m
			break
	var above := global_position + Vector3.UP * 2.0
	if best == null:
		FX.popup(get_parent(), above, "Nothing in reach", Color(0.7, 0.75, 0.85), 0.8)
		return
	if best.has_meta("stolen"):
		FX.popup(get_parent(), above, "Nothing left to steal", Color(0.7, 0.75, 0.85), 0.8)
		return
	if randf() > 0.55 + float(stats.base.LUK) * 0.03:
		FX.popup(get_parent(), above, "Missed!", Color(0.8, 0.7, 0.6), 0.9)
		_snd("ui_back", -6.0)
		return
	best.set_meta("stolen", true)
	var g: int = int(best.spec.money) * 2 + int(best.spec.lv) * 3 + randi() % 4
	money += g
	FX.popup(get_parent(), best.global_position + Vector3.UP * (float(best.spec.h) + 0.5), "+%d G stolen" % g, Color(1.0, 0.85, 0.3), 1.2)
	FX.burst(get_parent(), best.global_position + Vector3.UP * float(best.spec.h) * 0.5, Color(1.0, 0.85, 0.3), 12, 3.0)
	_snd("crystal", -4.0, 1.3)

const CHARGE_FULL := 0.9
# ── the bow: LMB shoots, V strikes (the archer line's weapon; the combo below is for everyone else) ──

func _bow() -> bool:
	return Stats.Classes.is_bow(stats.weapon_kind)

# hold to draw fully, then release to loose: every arrow is a full draw (one power, speed and reach); letting go early only
# relaxes the string (no arrow, no cost)
const DRAW_TIME := 0.8
const BOW_MULT := 2.4                                  # damage of an arrow
const BOW_SPEED := 55.0
const BOW_LIFE := 1.1                                  # seconds in flight
const DRAW_CRIT := 0.1                                 # extra crit chance of a drawn arrow
const SHOT_RECOVER := 0.25                             # after the release, before the next draw
const DRAW_WALK := 0.6                                 # walking speed (of RUN) while drawing
const CHARGE_TAP := 0.2                                # Charged Shot: a tap still draws this long
const PIN_TINT := Color(0.35, 1.0, 0.85)
const BOW_ARTS := ["charged_shot", "aimed_shot", "pinning_shot", "multishot"]     # they hold no fall in the air

# the draw begins: no stamina, no time limit, aimed like the spells (the crosshair, with the aim assist, or the lock-on)
func _start_shot() -> void:
	atk_kind = "shot"
	atk_t = 0.0
	atk_hit = false
	atk_mult = BOW_MULT
	atk_dur = SHOT_RECOVER
	atk_hit_at = 99.0
	atk_push = 2.0
	atk_lift = 0.0
	atk_tilt = 0.0
	atk_queued = false
	combo = 0
	combat_t = 8.0
	sprint = false
	atk_target = _pick_target()
	_aim_art()
	_bow_draw(DRAW_TIME, 1.0, true)
	bow_live = true
	bow_hold = true
	shot_art = ""
	draw_cued = false
	draw_key = _draw_id()
	draw_captured = Pointer.mode() == Input.MOUSE_MODE_CAPTURED
	_act("draw")

func _draw_id() -> String:
	return "%s|%s" % [stats.cls, offhand_model]

# a held draw, one physics step: released (loosed only when full), V (the bow strike), or dropped (a window, another class or bow, the pointer lost)
func _tick_draw(down: bool, strike: bool) -> void:
	if ui_lock or not _bow() or draw_key != _draw_id() or (draw_captured and Pointer.mode() != Input.MOUSE_MODE_CAPTURED):
		_drop_draw()
		return
	if strike and stats.sp >= 5.0:                       # an enemy in your face: the draw is dropped for a swing of the bow
		bow_live = false
		bow_hold = false
		_start_bowstrike()
		return
	combat_t = 8.0
	sprint = false
	face_dir = _attack_dir()
	_aim_art()                                           # the bow follows the crosshair through the draw (the release takes it again)
	if not draw_cued and atk_t >= DRAW_TIME:
		draw_cued = true
		_snd("ui_hover", 6.0, 1.5)
	if not down:
		if atk_t >= DRAW_TIME - 0.001:
			_loose()
		else:
			_drop_draw()                                 # let go early: no arrow

# the pause menu (Esc, or the browser taking the pointer) lets the string down too: nothing looses when the game goes on
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and atk_t >= 0.0 and not atk_hit and (atk_kind == "shot" or atk_kind == "charge"):
		_drop_draw()

# let the string down: no arrow
func _drop_draw() -> void:
	atk_t = -1.0
	atk_queued = false
	bow_live = false
	bow_hold = false
	shot_art = ""

# the arrow leaves (the aim is taken again: the camera may have moved while the string was drawn)
func _loose() -> void:
	_aim_art()
	_act("shoot")
	var from := _bow_from(_attack_dir())
	var aim := bow_dir(from)
	var pr := _arrow(aim, BOW_MULT, atk_target, DRAW_CRIT, false, BOW_SPEED, atk_push, from)
	pr.life = BOW_LIFE
	bow_loosed += 1
	bow_live = false
	bow_hold = false
	atk_hit = true
	atk_t = 0.0
	atk_queued = false
	FX.flash(get_parent(), from + aim * 0.3, Color(1.0, 0.95, 0.8), 0.6, 0.1)

# a draw begins (character.gd pulls the string by these): the arrow goes `rel` s after the press, the string is pulled `full`
# times the usual way back, `flat` = the arrow flies flatter than the line to the target (as the shots always did)
func _bow_draw(rel: float, full: float, flat: bool) -> void:
	bow_hold = false
	bow_draws += 1
	bow_rel = rel
	bow_full = full
	bow_flat = flat
	bow_live = false

# which way an arrow loosed from `from` flies (and so the way the bow points): at what the shot is aimed at; Charged Shot and the plain
# shot fly flatter than that line (flat when nobody is picked out, mostly flat onto a low target); Multishot straight
func bow_dir(from: Vector3) -> Vector3:
	if not is_instance_valid(atk_target):
		atk_target = null                                  # freed since the press
	var aim := _aim_at(atk_target, 1.35, from)
	if bow_flat and not (atk_target == null and aim_mark):
		aim.y *= 0.3 if atk_target == null else 0.7
	return aim.normalized()

# where an arrow leaves the bow: the head of the arrow on the string (character.gd), or, with no bow in view (first person, a swing
# in the way), a wall or an enemy between the chest and that point, the chest as it always was
func _bow_from(dir: Vector3) -> Vector3:
	var chest := global_position + Vector3.UP * 1.35
	var old := chest + Vector3(dir.x, 0, dir.z).normalized() * 0.6
	if rig == null or not is_instance_valid(rig) or not rig.has_method("nock_tip"):
		return old
	var tip: Vector3 = rig.nock_tip()
	if tip == Vector3.INF:
		return old
	var q := PhysicsRayQueryParameters3D.create(chest, tip, 1)
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return old                                          # the bow is in a wall
	for m in _monsters_near(4.0):
		var c: Vector3 = m.global_position + Vector3.UP * float(m.spec.h) * 0.5
		var p := Geometry3D.get_closest_point_to_segment(c, chest, tip)
		if c.distance_to(p) < float(m.radius) + 0.45:
			return old                                      # someone is right there: start where the old shot did
	return tip

# a blunt swing with the bow for an enemy in your face: short reach, a shove (the hit is _strike on the attack timer)
func _start_bowstrike() -> void:
	atk_kind = "bowstrike"
	atk_t = 0.0
	atk_hit = false
	atk_mult = 1.0
	atk_dur = 0.46
	atk_hit_at = 0.17
	atk_push = 4.0
	atk_lift = 0.0
	atk_tilt = 0.4
	atk_queued = false
	combo = 0
	aim_hold = 0.0
	combat_t = 8.0
	sprint = false
	_pay_sp(5.0)
	atk_target = _pick_target()
	_act("bowhit")
	_snd("swing", -5.0, 0.85)
	var dir := _attack_dir()
	velocity.x += dir.x * 1.8
	velocity.z += dir.z * 1.8

const AIR_HITS := 3                                    # air swings per spell off the ground
const AIR_DUR := 0.36
const AIR_HOLD := 0.26                                 # the part of an air swing that holds the fall
const AIR_HANG_MAX := 0.8                              # seconds of held fall in all
const ART_HANG := 0.3
const PLUNGE_HOLD := 0.25                              # holding attack in the air this long plunges
const PLUNGE_MIN := 0.6                                # metres above the ground a plunge needs
const PLUNGE_RECOVER := 0.3
const LAND_CUT := 0.15                                 # recovery of a swing cut by the landing; a plunge can be rolled out of after PLUNGE_RECOVER - this

# off the ground for real (a dip down a slope is not: that stays a ground swing)
func _airborne() -> bool:
	return st == AIR and (velocity.y > 1.0 or _height() > 0.3)

func _can_plunge() -> bool:
	return not plunging and stats.sp >= 10.0 and _height() >= PLUNGE_MIN

const COMBO_MULT := [1.0, 1.1, 1.25, 2.0]
const COMBO_DUR := [0.42, 0.42, 0.46, 0.72]
const COMBO_HIT := [0.15, 0.15, 0.17, 0.3]
const COMBO_PUSH := [1.3, 1.3, 2.0, 8.0]          # light hits nudge (so the next one still reaches), the finisher sends them
const COMBO_LIFT := [0.0, 0.0, 0.0, 5.5]
const COMBO_TILT := [0.35, -0.4, 0.15, 1.25]
# the whip's chain of three: a quick lash right to left, one back, and a slower overhead crack. The reach is paid for: damage per second
# is about 87% of a dagger's (whiptest.gd counts both); the third hit staggers and pulls a light monster 1.5 m toward you.
const WHIP_MULT := [1.0, 1.1, 1.8]
const WHIP_DUR := [0.40, 0.40, 0.70]
const WHIP_HIT := [0.19, 0.19, 0.32]                 # the moment the lash is out at full length (and the blow lands)
const WHIP_REACH := [3.6, 3.6, 4.2]                  # from the body's middle, past the monster's own radius
const WHIP_ARC := 0.785                              # lashes 1 and 2 hit within 45 degrees each side of the aim; the third is a line
const WHIP_LINE := 0.5                               # ... 0.5 m each side (plus the monster's radius)
const WHIP_PULL := 1.5

func _start_attack(air: bool, chained: bool) -> void:
	var dash := sprint and hspeed() > RUN and st == GROUND and not chained
	var whip := _whip()
	combo = (combo + 1) % (3 if whip else 4) if (combo_t > 0.0 or chained) else 0
	atk_queued = false
	aim_hold = 0.0
	atk_t = 0.0
	atk_hit = false
	atk_target = _pick_target()
	if whip and atk_target == null:
		_aim_art()                                         # nobody close: the lash goes where the crosshair points
	if dash:
		atk_kind = "dash"
		atk_mult = 1.8
		atk_dur = 0.62
		atk_hit_at = 0.22
		atk_push = 7.0
		atk_lift = 2.5
		atk_tilt = 0.0
	elif air:
		air_hits_n += 1
		atk_kind = "air"
		atk_mult = 1.1
		atk_dur = 0.4
		atk_hit_at = 0.14
		atk_push = 2.0
		atk_lift = 4.5                                     # keeps a juggled enemy up
		atk_tilt = COMBO_TILT[combo]
		atk_dur = AIR_DUR
		if air_held < AIR_HANG_MAX:
			velocity.y = maxf(velocity.y, 1.0)             # hang in the air a moment
	elif whip:
		atk_kind = "finisher" if combo == 2 else "light"
		atk_mult = WHIP_MULT[combo]
		atk_dur = WHIP_DUR[combo]
		atk_hit_at = WHIP_HIT[combo]
		atk_push = 1.0 if combo < 2 else 0.0              # the third one pulls (_whip_strike), it does not push
		atk_lift = 0.0
		atk_tilt = 0.0
	else:
		atk_kind = "finisher" if combo == 3 else "light"
		atk_mult = COMBO_MULT[combo]
		atk_dur = COMBO_DUR[combo]
		atk_hit_at = COMBO_HIT[combo]
		atk_push = COMBO_PUSH[combo]
		atk_lift = COMBO_LIFT[combo]
		atk_tilt = COMBO_TILT[combo]
	if stats.has_passive("flow") and not dash:           # Flow: a running chain of hits speeds the next blow (up to 30%)
		var k := 1.0 - minf(0.3, chain_n * 0.03)
		atk_dur *= k
		atk_hit_at *= k
	_pay_sp(14.0 if dash else (12.0 if atk_kind == "finisher" else 7.0))
	combat_t = 8.0
	sprint = false
	whip_k = -1
	if whip:
		whip_k = 2 if atk_kind == "finisher" else (0 if dash else combo % 2)
		whip_cap = float(WHIP_REACH[whip_k]) + 0.4          # from the hand, which may be held back (the overhead): the tip still reaches a target at the edge
		_whip_aim()
	if _unarmed() and not dash:
		_act("hook" if atk_kind == "finisher" else ["jab", "cross", "jab"][combo % 3])
	elif whip and not dash:
		_act("whip%d" % (whip_k + 1))
	else:
		_act("dash" if dash else ("finisher" if atk_kind == "finisher" else ["attack", "attack2", "attack3"][combo % 3]))
	if whip:
		_snd("whip_whoosh", -4.0, randf_range(0.95, 1.1) * (0.85 if atk_kind == "finisher" else 1.0))
	else:
		_snd("swing", -5.0, randf_range(0.95, 1.15) * (0.8 if atk_kind == "finisher" else 1.0))
	if air:
		return
	var dir := _attack_dir()
	var lunge := 2.5
	if atk_target:                                         # close the gap to the target
		var gap: float = global_position.distance_to(atk_target.global_position) - 1.1 - float(atk_target.radius)
		lunge = clampf(gap * 5.0, 2.0, 10.0)
		if whip:                                           # the lash has the reach: only a target out of it is closed on
			lunge = clampf((gap + 1.1 - float(WHIP_REACH[whip_k]) + 0.4) * 5.0, 0.8, 8.0)
	if dash:
		lunge = 6.5
	velocity.x += dir.x * lunge
	velocity.z += dir.z * lunge

# the enemy a swing goes for: the lock-on target, or the best one in the direction you push (or face) within 5 m
func _pick_target() -> Node3D:
	if lock_target:
		return lock_target
	var ref := wish.normalized() if wish.length() > 0.2 else Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var best: Node3D = null
	var bs := 1e9
	for m in _monsters_near(5.0):
		var d: Vector3 = m.global_position - global_position
		d.y = 0
		var dot := ref.dot(d.normalized()) if d.length() > 0.01 else 1.0
		if dot < 0.3:
			continue
		var sc := d.length() * (2.2 - dot)
		if sc < bs:
			bs = sc
			best = m
	return best

# where the guard points: the lock-on target, else the nearest monster within 6 m, else where the camera looks
func _guard_dir() -> Vector3:
	var t: Node3D = lock_target
	if t == null:
		var bd := 6.0
		for m in _monsters_near(6.0):
			var dd: float = m.global_position.distance_to(global_position)
			if dd < bd:
				bd = dd
				t = m
	if t:
		var d := t.global_position - global_position
		d.y = 0
		if d.length() > 0.05:
			return d.normalized()
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD

func _attack_dir() -> Vector3:
	var t: Node3D = atk_target if atk_target and is_instance_valid(atk_target) and atk_target.alive() else lock_target
	if t:
		var d := t.global_position - global_position
		d.y = 0
		if d.length() > 0.05:
			return d.normalized()
	if aim_hold > 0.0:
		var d := aim_pt - global_position
		d.y = 0
		if d.length() > 0.05:
			return d.normalized()
	if wish.length() > 0.2:
		return wish.normalized()
	return Basis(Vector3.UP, yaw) * Vector3.FORWARD

func _strike() -> void:
	if atk_kind == "aim" and shot_art != "":
		_loose_art()
		return
	if whip_k >= 0 and _whip() and atk_kind in ["light", "finisher", "air", "dash"]:
		_whip_strike()
		return
	var dir := _attack_dir()
	var wide := atk_kind in ["finisher", "dash", "power_slash", "rising_cut", "counter", "backstab", "sweeping_cut"]
	var sweep := atk_kind == "sweeping_cut"
	var short := atk_kind == "bash"
	var hits := 0
	for m in _monsters_near(7.0):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) > 2.6:
			continue
		d.y = 0
		var reach := (1.5 if short or atk_kind == "palm" else (float(Arts.ARTS.sweeping_cut.range) if sweep else (2.0 if wide else (1.9 if atk_kind == "bowstrike" else 1.75)))) + float(m.radius)          # sword reach past the monster's body
		if d.length() < reach and (d.length() < 0.9 or dir.dot(d.normalized()) > (-0.1 if wide else 0.25)):
			_hit(m, atk_mult, atk_push, atk_lift, "pierce" if atk_kind == "backstab" else ("blunt" if atk_kind == "bowstrike" or atk_kind == "palm" else _wtype()), 0.0,
				"fist" if atk_kind == "palm" else "", str(Skills.ART_GROW.get(atk_kind, "")))
			if atk_kind == "bowstrike":
				m.stagger = maxf(m.stagger, 0.35)
			if atk_kind == "palm" and not m.spec.get("big", false):
				m.stagger = maxf(m.stagger, 0.9)
			if short and m.has_method("parried"):
				m.parried(global_position)                  # Shield Bash: stunned
			hits += 1
	if short:
		FX.burst(get_parent(), global_position + Vector3.UP * 1.1 + dir * 0.9, Color(0.9, 0.9, 1.0), 16, 4.0)
		_snd("block", -2.0, 0.6)
		return
	if atk_kind == "bowstrike":                            # the bow's limb: a short wooden thud, no blade arc
		FX.burst(get_parent(), global_position + Vector3.UP * 1.1 + dir * 1.0, Color(0.85, 0.65, 0.4), 12 if hits > 0 else 5, 3.0)
		FX.slash(get_parent(), global_position + Vector3.UP * 1.0, dir, Color(0.9, 0.78, 0.55, 0.9), 1.5, 130.0, atk_tilt, 0.12)
		_snd("block", -4.0, 0.9)
		return
	if (_unarmed() and not sweep) or atk_kind == "palm":     # fists: a burst of force at the knuckles, no blade arc
		var at := global_position + Vector3.UP * 1.2 + dir * 1.0
		FX.flash(get_parent(), at, Color(1.0, 0.85, 0.5) if wide else Color(0.85, 0.9, 1.0), 1.4 if wide else 0.8, 0.12)
		if wide:
			FX.ring(get_parent(), global_position, Color(1.0, 0.8, 0.45), 2.4, 0.25)
		return
	var gold := atk_kind in ["power_slash", "rising_cut", "counter", "backstab"]
	FX.slash(get_parent(), global_position + Vector3.UP * (1.0 if atk_kind != "air" else 0.9), dir, Color(1.0, 0.8, 0.35, 0.95) if gold else Color(0.75, 0.9, 1.0, 0.95),
		3.0 if sweep else (2.0 if wide else 1.75), 220.0 if sweep else (200.0 if wide else 150.0), atk_tilt)
	if hits == 0 and atk_kind == "finisher":
		shake = maxf(shake, 0.15)

# where the lash goes: the target's middle (a little short of it), else the crosshair's way at the swing's reach
func _whip_aim() -> void:
	var from := global_position + Vector3.UP * 1.25
	var t: Node3D = atk_target if atk_target and is_instance_valid(atk_target) and atk_target.alive() else lock_target
	if t and is_instance_valid(t) and t.alive():
		var c: Vector3 = t.global_position + Vector3.UP * float(t.spec.h) * 0.5
		var d := c - from
		whip_pt = c - d.normalized() * minf(float(t.radius) * 0.5, d.length() * 0.5)
		return
	var dir := _attack_dir()
	if aim_hold > 0.0 and (aim_pt - from).length() > 3.0:
		dir = (aim_pt - from).normalized()
	whip_pt = from + dir * float(WHIP_REACH[maxi(whip_k, 0)])

# is monster `m` in this lash's reach: an arc of 90 degrees out to 3.6 m (lashes 1 and 2), a narrow line out to 4.2 m (the third)
func _whip_reaches(m: Node3D, dir: Vector3, k: int) -> bool:
	var d: Vector3 = m.global_position - global_position
	if absf(d.y) > 2.6:
		return false
	d.y = 0
	var len := d.length()
	var r := float(m.radius)
	if len < 0.9:
		return true
	if len > float(WHIP_REACH[k]) + r:
		return false
	if k < 2:
		return acos(clampf(dir.dot(d) / len, -1.0, 1.0)) <= WHIP_ARC + asin(clampf(r / len, 0.0, 1.0))
	return dir.dot(d) > 0.0 and absf(dir.x * d.z - dir.z * d.x) <= WHIP_LINE + r

# the moment the lash is out at full length: everything in its arc (or line) is hit; the third hit staggers what it hits and pulls the
# light ones 1.5 m toward you (never through you); a snap flash at the tip, no blade trail
func _whip_strike() -> void:
	var dir := _attack_dir()
	var k := whip_k
	var hits := 0
	for m in _monsters_near(float(WHIP_REACH[k]) + 4.0):
		if not _whip_reaches(m, dir, k):
			continue
		_hit(m, atk_mult, atk_push, atk_lift, _wtype())
		hits += 1
		if k == 2 and m.alive() and not m.spec.get("big", false):
			m.stagger = maxf(m.stagger, 0.9)
			var d: Vector3 = global_position - m.global_position
			d.y = 0
			var dist: float = d.length()
			var gap: float = clampf(dist - (RADIUS + float(m.radius) + 0.3), 0.0, WHIP_PULL)    # stops short of you
			gap = _pull_room(m, d / maxf(dist, 0.01), gap)
			if gap > 0.05:
				m.velocity.x = d.x / dist * gap * 2.8                                     # a staggered monster slides to rest over about gap
				m.velocity.z = d.z / dist * gap * 2.8
	var tip := global_position + Vector3.UP * 1.3 + dir * float(WHIP_REACH[k])
	if rig != null and rig.has_method("lash_tip") and rig.lash_tip() != Vector3.INF:
		tip = rig.lash_tip()
	_snd("whip_crack", -2.0 if k == 2 else -9.0, randf_range(0.95, 1.1) * (1.0 if k == 2 else 1.15))
	if k == 2:
		FX.flash(get_parent(), tip, Color(1.0, 0.95, 0.75), 0.9, 0.12)
		FX.burst(get_parent(), tip, Color(1.0, 0.9, 0.6), 8, 3.0)
		shake = maxf(shake, 0.2)
	elif hits == 0:
		FX.flash(get_parent(), tip, Color(1.0, 0.95, 0.8), 0.35, 0.08)

# Lucky Star (the cheat skill): a blow that did not crit has a small extra chance to, for 1.5x. Returns [damage, crit]. Without the
# skill no random number is drawn.
func lucky_crit(dmg: float, crit: bool) -> Array:
	if cheat == "lucky" and not crit and randf() < Cheats.num(cheat, "crit", 0.0):
		return [dmg * Cheats.num(cheat, "crit_mult", 1.0), true]
	return [dmg, crit]

const RANGED_SRC := ["arrow", "spell", "holy", "none"]
const ART_BREAK := ["power_slash", "rising_cut", "sweeping_cut", "palm", "whirlwind", "bash", "cry", "rush", "backstab", "counter"]

# one blow landing on a monster: damage (a counter crits), knockback and launch, sparks, sound, hit-stop and shake
# `src` names the skill it belongs to (skills.gd DAMAGE); "" reads the weapon in hand, "none" belongs to no skill
# `grow` is the growth event a tree art's blow counts for (Skills.ART_GROW), "" for the source's own. Returns the damage dealt.
func _hit(m: Node3D, mult: float, push: float, lift: float, type := "slash", crit_bonus := 0.0, src := "", grow := "") -> float:
	var counter := counter_t > 0.0
	if src == "":
		src = "backstab" if atk_kind == "backstab" and atk_t >= 0.0 else str(Skills.WEAPON_SRC.get(stats.weapon_kind, ""))
	var stepped := step_t > 0.0 and src == "dagger"      # Shadow Step: the first dagger hit counts as a backstab
	if stepped:
		step_t = 0.0
		src = "backstab"
	var r: Array = Stats.roll(stats, m.stats, mult * (1.5 if counter else 1.0) * skill_mult(src), type)
	r[0] = maxf(1.0, r[0] * Stats.Classes.power(stats.cls, src))     # after defence: the class's share holds against armour too
	var sure := counter or stepped or (atk_kind == "backstab" and atk_t >= 0.0) or (crit_bonus > 0.0 and randf() < crit_bonus)   # counters, backstabs, aimed shots
	var crit: bool = r[1] or sure
	var dmg: float = r[0] * (1.6 if sure and not r[1] else 1.0)
	if counter:
		counter_t = 0.0
	var lc := lucky_crit(dmg, crit)
	dmg = lc[0]
	crit = lc[1]
	m.last_by = "player"
	m.set("melee_hit", not (src in RANGED_SRC))           # steel and fists stagger longer than arrows and spells (set: a test target has none)
	m.set("guard_break", src in ["spell", "holy", "arrow"] or (atk_t >= 0.0 and atk_kind in ART_BREAK))   # arts, spells and arrows knock a shield aside
	var hp_was: float = m.stats.hp
	m.take_hit(round(dmg), crit, global_position, type, push, lift)
	last_hit = m
	last_hit_t = Time.get_ticks_msec() * 0.001
	play.hits += 1
	if grow != "":
		skill_grow(grow)
	elif Skills.GROW_ON_HIT.has(src):
		skill_grow(src)
	if skill_nodes.has("calm_beast") and _beside_beast():
		skill_grow("beast_fight")
	chain_n += 1
	chain_t = 2.5
	var heavy := crit or push > 6.0
	var at: Vector3 = m.global_position + Vector3.UP * float(m.spec.h) * 0.55
	var elem := {"fire": Color(1.0, 0.5, 0.15), "ice": Color(0.55, 0.85, 1.0), "lightning": Color(1.0, 0.95, 0.5), "light": Color(1.0, 0.9, 0.55), "ki": Color(0.8, 0.6, 1.0), "arcane": Color(0.7, 0.6, 1.0)}
	FX.burst(get_parent(), at, Color(1.0, 0.8, 0.35) if crit else elem.get(type, Color(0.85, 0.95, 1.0)), 22 if heavy else 12, 5.5 if heavy else 4.0)
	_snd("hit", -2.0 if heavy else -5.0, randf_range(0.85, 1.1) * (0.8 if heavy else 1.0))
	hitstop(0.1 if heavy else 0.05)
	shake = maxf(shake, 0.5 if heavy else 0.28)
	return minf(round(dmg), maxf(hp_was, 0.0))

# Sacred Spark's draw: part of what it dealt comes back as HP
func drain_heal(amount: float) -> void:
	var v: float = round(amount)
	if v <= 0.0 or dead_t >= 0.0:
		return
	stats.hp = minf(stats.max_hp(), stats.hp + v)
	FX.popup(get_parent(), global_position + Vector3.UP * 1.6, "+%d" % int(v), Color(1.0, 0.92, 0.5), 1.1)

func _spin(power: float) -> void:
	_pay_sp(15.0)
	atk_t = 0.0
	atk_hit = true
	atk_dur = 0.55
	atk_kind = "spin"
	combo = 0
	_act("heavy")
	_snd("swing", -2.0, 0.7)
	var hits := 0
	for m in _monsters_near(4.5):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) < 2.6 and Vector2(d.x, d.z).length() < 2.6 + float(m.radius) * 0.5:
			_hit(m, 1.5 + 1.3 * power, 5.0 + 5.0 * power, 3.0 + 3.5 * power)
			hits += 1
	for k in 2:
		FX.slash(get_parent(), global_position + Vector3.UP * (0.8 + k * 0.35), Basis(Vector3.UP, k * PI) * Vector3.FORWARD,
			Color(1.0, 0.85, 0.45, 0.95) if power >= 1.0 else Color(0.7, 0.9, 1.0, 0.95), 2.6, 200.0, 0.1 - k * 0.2, 0.22)
	FX.ring(get_parent(), global_position, Color(1.0, 0.85, 0.5) if power >= 1.0 else Color(0.6, 0.85, 1.0), 3.0)
	shake = maxf(shake, 0.4 + 0.3 * power)
	if hits == 0:
		hitstop(0.04)

func _start_plunge() -> void:
	plunging = true
	atk_t = -1.0
	_pay_sp(10.0)
	velocity = Vector3(velocity.x * 0.3, -26.0, velocity.z * 0.3)
	combat_t = 8.0
	_act("heavy")
	_snd("swing", -3.0, 0.6)

func _plunge_land() -> void:
	plunging = false
	recover_t = PLUNGE_RECOVER
	velocity.x = 0.0
	velocity.z = 0.0
	var hits := 0
	for m in _monsters_near(5.5):
		var d: Vector3 = m.global_position - global_position
		if absf(d.y) < 2.5 and Vector2(d.x, d.z).length() < 3.6 + float(m.radius) * 0.5:
			_hit(m, 1.9, 7.0, 6.0)
			hits += 1
	FX.ring(get_parent(), global_position, Color(0.7, 0.85, 1.0), 4.0, 0.4)
	FX.burst(get_parent(), global_position + Vector3.UP * 0.2, Color(0.85, 0.78, 0.62), 28, 5.0)
	_snd("slam", -2.0)
	shake = maxf(shake, 0.85)
	if hits == 0:
		hitstop(0.06)

func _start_sweep() -> void:
	sweep_t = 0.38
	sweep_hit.clear()
	_pay_sp(8.0)
	combat_t = 8.0
	_snd("swing", -4.0, 1.25)
	var v := Vector3(velocity.x, 0, velocity.z)
	FX.slash(get_parent(), global_position + Vector3.UP * 0.35, v if v.length() > 0.5 else Basis(Vector3.UP, yaw) * Vector3.FORWARD,
		Color(0.8, 0.9, 1.0, 0.9), 1.5, 140.0, 0.0, 0.2)

func _sweep() -> void:
	var v := Vector3(velocity.x, 0, velocity.z)
	var ahead := global_position + (v.normalized() * 0.6 if v.length() > 0.5 else Vector3.ZERO)
	for m in _monsters_near(4.0):
		if sweep_hit.has(m):
			continue
		var d: Vector3 = m.global_position - ahead
		if absf(d.y) < 1.5 and Vector2(d.x, d.z).length() < 1.3 + float(m.radius):
			sweep_hit.append(m)
			_hit(m, 1.3, 2.0, 7.5)                          # up they go

# distance to the ground below (for the plunge)
func _height() -> float:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.1, global_position + Vector3.DOWN * 40.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return 99.0 if hit.is_empty() else global_position.y - (hit.position as Vector3).y

# freeze the action for a moment (real seconds)
func hitstop(sec: float) -> void:
	stop_left = maxf(stop_left, sec)

func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	var real := 0.0 if last_us == 0 else minf((now - last_us) / 1000000.0, 0.1)
	last_us = now
	stop_left -= real
	quest_t -= real
	if quest_t <= 0.0:
		quest_t = 0.25
		Quests.tick(self)
		Quests.clock(self, 0.25)                           # the guild board changes after 20 minutes of play (M4.5a)
	slow_left -= real
	hurt_flash = maxf(hurt_flash - real * 2.5, 0.0)
	if bubble == null:                                     # Barrier: a faint blue bubble while it holds
		bubble = MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = 0.95
		bs.height = 2.1
		bubble.mesh = bs
		bubble.material_override = FX._glow_mat(Color(0.4, 0.7, 1.0, 0.22))
		(bubble.material_override as StandardMaterial3D).vertex_color_use_as_albedo = false
		bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bubble.position = Vector3.UP * 0.95
		add_child(bubble)
	bubble.visible = barrier_hp > 0.0
	_charge_fx()
	block_flash = maxf(block_flash - real * 5.0, 0.0)
	var ts := 1.0
	if slow_left > 0.0:
		ts = 0.3
	if stop_left > 0.0:
		ts = 0.05
	if ui_lock or dead_t >= 0.0:
		ts = 1.0
	Engine.time_scale = ts

# the light gathering on the arrow while Charged Shot charges: bigger with each stage
func _charge_fx() -> void:
	var on := _charging()
	if charge_glow == null:
		if not on:
			return
		charge_glow = MeshInstance3D.new()
		charge_glow.mesh = SFX.quad(1.0)
		charge_glow.material_override = SFX.add_mat(Color(1.0, 0.8, 0.4, 0.8))
		charge_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		charge_glow.top_level = true
		add_child(charge_glow)
	charge_glow.visible = on
	if not on:
		return
	var at: Vector3 = global_position + Vector3.UP * 1.35 + _attack_dir() * 0.7
	if rig != null and is_instance_valid(rig) and rig.nock_tip() != Vector3.INF:
		at = rig.nock_tip()
	charge_glow.global_position = at
	charge_glow.scale = Vector3.ONE * (0.25 + 0.3 * charge_stage) * (1.0 + 0.08 * sin(Time.get_ticks_msec() * 0.03))

func _snd(n: String, db := 0.0, pitch := 1.0) -> void:
	if sfx and n != "":
		sfx.play(n, db, pitch)

func _friction(dt: float, f: float) -> void:
	var sp := hspeed()
	if sp < 0.01:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var drop := maxf(sp, STOP_SPEED) * f * dt
	var k := maxf(sp - drop, 0.0) / sp
	velocity.x *= k
	velocity.z *= k

func _accel(dir: Vector3, wishspeed: float, accel: float, dt: float) -> void:
	var cur := Vector3(velocity.x, 0.0, velocity.z).dot(dir)
	var add := wishspeed - cur
	if add <= 0.0:
		return
	var a := minf(accel * dt * maxf(wishspeed, 1.0), add)
	velocity.x += dir.x * a
	velocity.z += dir.z * a

func _set_crouch(on: bool) -> bool:
	if on == crouched:
		return true
	if not on and test_move(global_transform, Vector3.UP * (STAND_H - CROUCH_H + 0.05)):
		return false                                           # no room to stand up
	crouched = on
	shape.height = CROUCH_H if on else STAND_H
	col.position.y = shape.height * 0.5
	return true

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)      # world only: no mantling onto people
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _wall_ahead(dir: Vector3) -> bool:
	var o := global_position + Vector3.UP * 1.2
	var hit := _ray(o, o + dir * (RADIUS + 0.4))
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if absf(n.y) > 0.3 or n.dot(dir) > -0.5:
		return false
	wall_n = Vector3(n.x, 0.0, n.z).normalized()
	return true

func _room(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = RADIUS * 0.9
	c.height = CROUCH_H
	q.shape = c
	q.transform = Transform3D(Basis(), at + Vector3.UP * (CROUCH_H * 0.5 + 0.06))
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# a ledge ahead whose top is within reach: pull up onto it
func _try_mantle(dir: Vector3, reach: float) -> bool:
	var feet := global_position
	var hit := {}
	for hgt in [0.3, 0.9, 1.5]:
		var o: Vector3 = feet + Vector3.UP * hgt
		hit = _ray(o, o + dir * (RADIUS + 0.45))
		if not hit.is_empty():
			break
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if absf(n.y) > 0.35 or n.dot(dir) > -0.4:
		return false
	var into := -Vector3(n.x, 0.0, n.z).normalized()
	var top_from: Vector3 = hit.position + into * 0.45
	top_from.y = feet.y + reach + 0.15
	var h2 := _ray(top_from, top_from + Vector3.DOWN * (reach + 0.1))
	if h2.is_empty():
		return false
	var n2: Vector3 = h2.normal
	if n2.y < 0.75:
		return false
	var top: Vector3 = h2.position
	var rel := top.y - feet.y
	if rel < 0.12 or rel > reach:
		return false
	var target := top + Vector3.UP * 0.03
	if not _room(target):
		return false
	m_from = feet
	m_to = target
	m_t = 0.0
	m_dur = 0.08 + rel * 0.11
	m_exit = into * clampf(hspeed(), 3.5, SPRINT)
	velocity = Vector3.ZERO
	st = MANTLE
	if rel > 0.7:
		event("MANTLE")
	if crouched:
		_set_crouch(false)
	return true

# how far of `gap` a monster can be pulled along `dir` (toward you): stops short of a wall and of an edge (no ground within a step below)
func _pull_room(m: Node3D, dir: Vector3, gap: float) -> float:
	var ss := get_world_3d().direct_space_state
	var from: Vector3 = m.global_position + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (gap + float(m.radius) + 0.1), 1)
	q.exclude = [get_rid()]
	var hit := ss.intersect_ray(q)
	if not hit.is_empty():
		gap = maxf(from.distance_to(hit.position) - float(m.radius) - 0.1, 0.0)
	var f := 1.0
	while f > 0.0:                                         # the ground at the end of the slide must be about as high as here
		var at: Vector3 = m.global_position + dir * gap * f + Vector3.UP * 0.6
		var g := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 1.6, 1)
		var gh := ss.intersect_ray(g)
		var gy: float = World.height(at.x, at.z)                       # the open ground is the height field (no collider); decks and floors are colliders
		if not gh.is_empty():
			gy = maxf(gy, (gh.position as Vector3).y) if absf((gh.position as Vector3).y - m.global_position.y) < 0.5 else gy
		if absf(gy - m.global_position.y) < 0.5:
			return gap * f
		f -= 0.34
	return 0.0
