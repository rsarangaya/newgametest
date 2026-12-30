extends Node3D
# A VRoid character (.glb from tools/blender) brought to life: animation clips from the Quaternius Universal Animation Library
# (retargeted to Godot's humanoid profile on import) for idle, walking, running, jumping, rolling, sword, spell, hits and death, and
# procedural poses for the parkour moves the library lacks (slide, climb, mantle). Also: cel-shaded materials with outlines, blinking, and poses
# blended per bone from whatever drives it (the player, or an NPC). The driver exposes: velocity, st (the player's movement states),
# crouch_amt, inp, yaw, m_from/m_to (mantle), wall_n (climb), impact, and vis_pos().
#
# Angles follow the old rig: x swings forward (+) and back, z spreads outward (+, mirrored per side), y twists. They are applied about
# the model's own axes in a "reference" pose (the T-pose with the arms brought down), so an elbow bends forward whatever the bone's
# own orientation in the file.

const Toon := preload("res://scripts/toon.gd")
const P := preload("res://scripts/player.gd")
const TOON_CUT := preload("res://shaders/toon_cutout.gdshader")
const TOON_CLOAK := preload("res://shaders/cloak.gdshader")
const TOON_BLEND := preload("res://shaders/toon_blend.gdshader")
const Armour := preload("res://scripts/armour.gd")
const Gear := preload("res://scripts/gear.gd")
const Settings := preload("res://scripts/settings.gd")
const World := preload("res://scripts/world.gd")
const Lash := preload("res://scripts/lash.gd")

const UAL := preload("res://assets/anim/ual_standard.glb")
const UAL2 := preload("res://assets/anim/ual2_standard.glb")      # Library 2 (free tier): sword combo, block, shield, knockback, chores
# clips that play on a loop while an NPC holds them (loop_clip), though the pack made them one-shots
const LOOPED := ["Sword_Idle", "Consume", "Farm_Harvest", "Farm_PlantSeed", "Farm_Watering", "Idle_Lantern", "Yes"]
# actions a driver can ask for: clip, playback speed, fraction of the clip that must play before movement animation resumes
const ACTIONS := {
	"attack": ["Sword_Regular_A", 1.05, 0.95], "attack2": ["Sword_Regular_B", 1.25, 0.95], "attack3": ["Sword_Regular_C", 2.2, 0.42],
	"finisher": ["Sword_Attack", 1.05, 0.8], "heavy": ["Sword_Attack", 1.05, 0.8], "dash": ["Sword_Dash_RM", 2.4, 0.95],
	"bash": ["Shield_OneShot", 1.3, 0.9], "hit_big": ["Hit_Knockback", 1.2, 0.8], "drink": ["Consume", 1.2, 0.95],
	"whirl": ["Sword_Regular_C", 2.0, 0.5], "cry": ["Idle_Rail_Call", 1.6, 0.55],
	"roll": ["Roll", 2.5, 0.85], "hit": ["Hit_Chest", 1.4, 0.6], "spell": ["Spell_Simple_Shoot", 1.3, 0.8],
	"aim": ["Pistol_Aim_Neutral", 1.0, 0.9], "draw": ["Pistol_Aim_Neutral", 2.0, 0.9], "cast": ["Sword_Idle", 1.0, 0.33], "bowhit": ["Sword_Idle", 1.0, 0.27], "shoot": ["Pistol_Shoot", 1.4, 0.7], "throw": ["Spell_Simple_Shoot", 1.6, 0.7],
	"whip1": ["Sword_Regular_A", 1.15, 0.9], "whip2": ["Sword_Regular_B", 1.35, 0.9], "whip3": ["Sword_Attack", 1.3, 0.8],
	"jab": ["Punch_Jab", 1.6, 0.75], "cross": ["Punch_Cross", 1.6, 0.75], "hook": ["Melee_Hook", 1.3, 0.8],
	"death": ["Death01", 1.0, 99.0], "interact": ["Interact", 1.2, 0.8], "talk": ["Idle_Talking", 1.0, 0.0],
}
static var libs := {}           # skeleton kind (bone count) -> clip library with the posture fix for that kind of body
var lib: AnimationLibrary = null

const JOG_V := 5.85                 # measured with tests/movetrace.gd: the planted foot moves back at the ground speed at these
const SPRINT_V := 8.65
const ARM_DOWN := 1.35            # radians from the file's T-pose down to hanging arms

const BONES := {                   # Godot's humanoid profile names (the models are retargeted on import, see godot/retarget/)
	"hips": "Hips", "spine": "Spine", "chest": "Chest", "upper": "UpperChest", "neck": "Neck", "head": "Head",
	"shoulder.L": "LeftShoulder", "shoulder.R": "RightShoulder", "upperarm.L": "LeftUpperArm", "upperarm.R": "RightUpperArm",
	"forearm.L": "LeftLowerArm", "forearm.R": "RightLowerArm", "hand.L": "LeftHand", "hand.R": "RightHand",
	"thigh.L": "LeftUpperLeg", "thigh.R": "RightUpperLeg", "shin.L": "LeftLowerLeg", "shin.R": "RightLowerLeg", "foot.L": "LeftFoot", "foot.R": "RightFoot",
}

# key poses, also previewed in Blender (tools/blender/make_characters.py): bone -> Vector3(x, z, y); "_drop" lowers the hips
const POSES := {
	# Apex-style slide: hips ~40 cm off the ground, body reclined ~45°, lead (right) leg almost straight along the ground with the
	# toes up, trailing (left) leg folded with its shin flat behind (hurdler), head kept level and looking ahead, right hand up
	# in front as if holding a weapon, left hand planted flat on the ground beside and behind the hip (wrist bent back), the upper
	# body leaning onto it (spine/chest roll, countered at the neck and head). World leg angle = hips + thigh (from straight down).
	"slide": {"hips": Vector3(0.75, 0.15, 0.2), "spine": Vector3(0.05, 0.45, 0), "chest": Vector3(0.0, 0.35, -0.15), "neck": Vector3(-0.35, -0.4, 0),
		"head": Vector3(-0.4, -0.3, -0.05),
		"thigh.R": Vector3(0.45, 0.04, 0), "shin.R": Vector3(-0.12, 0, 0), "foot.R": Vector3(-0.3, 0, 0),
		"thigh.L": Vector3(-0.15, -0.3, 0), "shin.L": Vector3(-2.1, 0, 0), "foot.L": Vector3(0.35, 0, 0),
		"upperarm.R": Vector3(0.4, -0.08, 0), "forearm.R": Vector3(0.4, 0.0, 0), "hand.R": Vector3(0.1, 0, 0),
		"upperarm.L": Vector3(-1.05, 0.3, 0), "forearm.L": Vector3(0.05, 0, 0), "hand.L": Vector3(0.8, 0, 0), "_drop": 0.6},
	"jump": {"spine": Vector3(-0.1, 0, 0), "head": Vector3(0.1, 0, 0), "thigh.R": Vector3(1.3, 0, 0), "shin.R": Vector3(-1.9, 0, 0),
		"thigh.L": Vector3(0.25, 0, 0), "shin.L": Vector3(-0.7, 0, 0), "upperarm.R": Vector3(-0.4, 0.5, 0), "forearm.R": Vector3(0.6, 0, 0),
		"upperarm.L": Vector3(1.6, 0.3, 0), "forearm.L": Vector3(0.5, 0, 0)},
	"fall": {"spine": Vector3(0.1, 0, 0), "thigh.R": Vector3(0.5, 0.1, 0), "shin.R": Vector3(-0.8, 0, 0), "thigh.L": Vector3(0.05, -0.1, 0),
		"shin.L": Vector3(-0.4, 0, 0), "upperarm.R": Vector3(0.3, 1.1, 0), "forearm.R": Vector3(0.6, 0, 0), "upperarm.L": Vector3(0.3, 1.1, 0), "forearm.L": Vector3(0.6, 0, 0)},
	"mantle": {"hips": Vector3(-0.35, 0, 0), "spine": Vector3(-0.2, 0, 0), "head": Vector3(0.45, 0, 0), "upperarm.R": Vector3(0.55, 0.15, 0),
		"forearm.R": Vector3(-0.15, 0, 0), "upperarm.L": Vector3(0.55, 0.15, 0), "forearm.L": Vector3(-0.15, 0, 0), "thigh.R": Vector3(1.9, 0.15, 0),
		"shin.R": Vector3(-2.2, 0, 0), "foot.R": Vector3(0.4, 0, 0), "thigh.L": Vector3(0.2, -0.05, 0), "shin.L": Vector3(-0.5, 0, 0), "_drop": 0.05},
}

var driver                         # player.gd or npc.gd
var gait := "normal"               # normal / elderly / child / jog
var skel: Skeleton3D
var face_mi: MeshInstance3D
var blink_idx := -1
var tint_mats: Array = []           # [ShaderMaterial, its albedo]: flashed red when the driver is hurt (driver.hurt_flash)
var tinted := 0.0
var guard := 0.0                    # 0..1: the blocking stance blended over the clip
# the guard: both hands up in front of the chest, blade across the body (same angle convention as POSES)
const GUARD := {"upperarm.R": Vector3(1.35, 0.55, 0.45), "forearm.R": Vector3(1.9, 0, 0), "hand.R": Vector3(0.9, 0.5, 0),
	"upperarm.L": Vector3(1.0, 0.3, -0.2), "forearm.L": Vector3(1.7, 0, 0), "hand.L": Vector3(0.2, 0, 0)}
var idx := {}                      # key -> bone index
var ref_local := {}                # bone index -> Quaternion: rest with the arms down
var ref_inv := {}                  # bone index -> Basis: inverse of the reference global orientation
var hips_rest := Vector3.ZERO
var cur := {}                      # key -> Vector3 current angles (smoothed)
var hips_y := 0.0
var face := 0.0
var started := false
var phase := 0.0
var t := 0.0
var blink_t := 2.0
var land := 0.0
var speed_ref := 8.8
var ap: AnimationPlayer
var last_aid := -1
var action_left := 0.0
var holding := false
var roll_tail := false              # the roll's travel is over but the get-up is still playing (no key held): it plays out, a key breaks into the run
var post_roll := false              # the next locomotion clip fades in quickly (the hand-over from a roll)
var cur_act := ""                   # the action whose clip is playing (see ACTIONS)
# swings whose clip outlasts the driver's lockout (the finisher and the spin: 1.17 s of clip against 0.72 s / 0.55 s)
const ROLL_RUN_AT := 0.2                  # action_left of a roll (0.5 s) at which a held key hands over to the run clip: 0.3 s in
const SWINGS := ["finisher", "heavy", "attack", "attack2", "attack3", "dash", "whip1", "whip2", "whip3"]
var air_t := 0.0
var was_air := false
var was_proc := false               # last frame was a procedural pose (slide, climb, mantle)
var land_t := 9.0
var turn_rate := 0.0
var face_goal := 0.0                # where the body is turning to (the yaw spring's target)
var face_vel := 0.0                 # the yaw spring's angular speed, rad/s
var loco := ""                      # the locomotion clip in use (kept while coasting to a stop, so no Walk/Idle chain)
var lean_roll := 0.0                # body lean (rad): into turns, forward when accelerating or sprinting, back when braking
var lean_pitch := 0.0
var acc_f := 0.0                    # smoothed acceleration along the facing, m/s^2
var prev_hs := 0.0
var last_blend := 0.0               # the crossfade (s) of the latest clip change, for tests/movetrace.gd

func setup(scene: PackedScene, height_scale := 1.0) -> void:
	top_level = true
	var model := scene.instantiate()
	add_child(model)
	model.scale = Vector3.ONE * height_scale
	model.rotation.y = PI          # the .glb faces +Z (what humanoid retargeting needs); the game's forward is -Z
	skel = _find(model, "Skeleton3D") as Skeleton3D
	for k in BONES:
		var i := skel.find_bone(BONES[k])
		if i >= 0:
			idx[k] = i
	# reference pose: rest, with the upper arms turned down from the T-pose
	var ref_glob := {}
	for i in skel.get_bone_count():
		var q := skel.get_bone_rest(i).basis.get_rotation_quaternion()
		var par := skel.get_bone_parent(i)
		var pg: Basis = ref_glob[par] if par >= 0 else Basis()
		var g_rest := pg * Basis(q)
		for side in ["L", "R"]:
			if idx.get("upperarm." + side, -2) == i:
				var s := -1.0 if side == "L" else 1.0
				var ax := (g_rest.inverse() * Vector3(0, 0, -1)).normalized()     # the character's back (skeleton faces +Z)
				q = q * Quaternion(ax, -ARM_DOWN * s)
		ref_local[i] = q
		ref_glob[i] = pg * Basis(q)
		ref_inv[i] = (ref_glob[i] as Basis).inverse()
	if idx.has("hips"):
		hips_rest = skel.get_bone_rest(idx["hips"]).origin
	_materials(model)
	_animations(model)
	_sword()

# the shared, retargeted clip library on an AnimationPlayer inside the model (so %GeneralSkeleton resolves)
func _animations(model: Node) -> void:
	var kind := str(skel.get_bone_count())      # VRoid bodies and the Quaternius townsfolk rig differ: each gets its own corrected copy
	if not libs.has(kind):
		lib = AnimationLibrary.new()
		for scene in [UAL, UAL2]:                  # each pack corrected for its own mannequin, then merged
			var part := _clip_part(scene, skel)
			for an in part.get_animation_list():
				if not lib.has_animation(an):
					lib.add_animation(an, part.get_animation(an))
		libs[kind] = lib
	lib = libs[kind]
	ap = AnimationPlayer.new()
	model.add_child(ap)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced in _process, then the head is levelled
	ap.add_animation_library("", lib)
	ap.play("Idle")

# one pack's clips, copied, without root motion, the NPC chores looped, posture-corrected from its mannequin onto `tsk`
static func _clip_part(scene: PackedScene, tsk: Skeleton3D) -> AnimationLibrary:
	var src: Node = scene.instantiate()
	var sap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	var orig: AnimationLibrary = sap.get_animation_library("")
	var part := AnimationLibrary.new()
	for an in orig.get_animation_list():
		var a: Animation = orig.get_animation(an).duplicate(true)
		if LOOPED.has(an):                            # the importer loops the *_Loop clips (and drops the suffix); these too
			a.loop_mode = Animation.LOOP_LINEAR
		for ti in range(a.get_track_count() - 1, -1, -1):       # no root motion: the movement code moves us
			if str(a.track_get_path(ti)).ends_with(":Root"):
				a.remove_track(ti)
		part.add_animation(an, a)
	_posture_fix(part, src.find_child("GeneralSkeleton", true, false), tsk)
	src.free()
	return part

# The pack's clips tip the head well down (Idle ~28°): fine on its faceless mannequin, but an anime face then stares at the
# ground. After each clip frame, turn the neck and head back toward level (in skeleton space the character faces +Z).
func _level_head() -> void:
	for b in [["Neck", 0.35], ["Head", 0.75]]:
		var i := skel.find_bone(b[0])
		var par := skel.get_bone_parent(i)
		if i < 0 or par < 0:
			continue
		var g := skel.get_bone_global_pose(i).basis
		var up := g.y.normalized()
		var pitch := atan2(up.z, up.y)                 # > 0: tipped forward
		var fixed := Basis(Vector3.RIGHT, -pitch * float(b[1])) * g
		var local := skel.get_bone_global_pose(par).basis.inverse() * fixed
		skel.set_bone_pose_rotation(i, local.get_rotation_quaternion())

# The clip pack's mannequin rests with its spine and neck at different angles from a VRoid body, so copying its spine
# rotations straight across hunched our characters forward and pointed their heads at the ground. For each spine bone,
# K turns the VRoid rest segment (bone to child) onto the mannequin's; every key becomes K(parent)^-1 * key * K(bone),
# which makes the posed spine match the mannequin's while bones off the spine (arms, legs) keep the clip's world rotation.
const POSTURE := [["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Neck", "Head"],
	["LeftShoulder", "LeftUpperArm"], ["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"],
	["RightShoulder", "RightUpperArm"], ["RightUpperArm", "RightLowerArm"], ["RightLowerArm", "RightHand"],
	["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"], ["LeftFoot", "LeftToes"],
	["RightUpperLeg", "RightLowerLeg"], ["RightLowerLeg", "RightFoot"], ["RightFoot", "RightToes"]]

static func _posture_fix(clips: AnimationLibrary, ssk: Skeleton3D, tsk: Skeleton3D) -> void:
	if ssk == null or tsk == null:
		return
	var K := {}
	for pr in POSTURE:
		var sb := ssk.find_bone(pr[0])
		var sc := ssk.find_bone(pr[1])
		var tb := tsk.find_bone(pr[0])
		var tc := tsk.find_bone(pr[1])
		if sb < 0 or sc < 0 or tb < 0 or tc < 0:
			continue
		var ds := (ssk.get_bone_global_rest(sc).origin - ssk.get_bone_global_rest(sb).origin).normalized()
		var dt := (tsk.get_bone_global_rest(tc).origin - tsk.get_bone_global_rest(tb).origin).normalized()
		var r := tsk.get_bone_global_rest(tb).basis.get_rotation_quaternion()
		K[pr[0]] = r.inverse() * Quaternion(dt, ds) * r
	if K.has("Neck"):
		K["Head"] = K["Neck"]                 # the head carries on from the neck
	for n in clips.get_animation_list():
		var a := clips.get_animation(n)
		for ti in a.get_track_count():
			if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := str(a.track_get_path(ti)).get_slice(":", 1)
			var bi := tsk.find_bone(bone)
			if bi < 0:
				continue
			var par := tsk.get_bone_parent(bi)
			var kp: Quaternion = K.get(tsk.get_bone_name(par), Quaternion.IDENTITY) if par >= 0 else Quaternion.IDENTITY
			var kb: Quaternion = K.get(bone, Quaternion.IDENTITY)
			if kp == Quaternion.IDENTITY and kb == Quaternion.IDENTITY:
				continue
			for k in a.track_get_key_count(ti):
				var q: Quaternion = a.track_get_key_value(ti, k)
				a.track_set_key_value(ti, k, kp.inverse() * q * kb)

var sword: Node3D                 # right-hand weapon slot (shown while the weapon is drawn)
var offhand: Node3D               # left-hand slot: shield, bow or book
var weapon_now := "-"
var offhand_now := "-"
const SHIELD_TURN := PI         # turns the raised shield so its face (not its straps) faces forward (checked on screen)
const WEAPON_DIR := "res://assets/weapons/"

# weapon slots in both hands; the models (assets/weapons/*.glb, +Y along the shaft) come from the driver's
# weapon_model / offhand_model and are swapped when they change (see _gear)
func _sword() -> void:
	if skel.find_bone("RightHand") < 0:
		return
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	skel.add_child(att)
	sword = Node3D.new()
	att.add_child(sword)
	sword.position = Vector3(0.0, 0.06, 0.02)
	sword.basis = SLOT_TURN                           # blade out of the fist (tuned by eye); HOLD refines it per model
	sword.visible = false
	var latt := BoneAttachment3D.new()
	latt.bone_name = "LeftHand"
	skel.add_child(latt)
	offhand = Node3D.new()
	latt.add_child(offhand)
	offhand.visible = false


# How each model sits in the fist. The slot turns the model's +Y onto the hand's +Z (down the arm in the idle pose), which left
# staffs hanging head-down and blades crossing the legs. HOLD maps a model to [what its +Y becomes in hand space (a direction, or
# a whole Basis for flat things like the tome), the grip point along the model's +Y]. The directions were solved from the idle
# pose's hand axes (tests/handaxes.gd) for: blades forward and a little up (ready, never tip-down), a staff upright with its head above the hand and the
# fist a third of the way down, a wand forward and up, a spear upright. Models not listed keep the plain slot turn.
const SLOT_TURN := Basis(Vector3(1, 0, 0), PI * 0.5)   # the slot's own turn: model +Y onto hand +Z
const HOLD_R := {
	"sword": [Vector3(0.839, -0.494, 0.229), 0.0], "sword_2": [Vector3(0.839, -0.494, 0.229), 0.0],
	"dagger": [Vector3(0.839, -0.494, 0.229), 0.0], "dagger_2": [Vector3(0.839, -0.494, 0.229), 0.0],
	"whip": [Vector3(0.839, -0.494, 0.229), 0.0],                # the handle forward and a little up; the lash hangs from its tip (lash.gd)
	"claymore": [Vector3(0.77, -0.634, 0.069), 0.12],           # the grip is a hand above the pommel
	"axe_small": [Vector3(0.839, -0.494, 0.229), -0.05], "axe_double": [Vector3(0.839, -0.494, 0.229), -0.15],
	"hammer_small": [Vector3(0.839, -0.494, 0.229), 0.05],
	"sword_big": [Vector3(0.839, -0.494, 0.229), 0.0], "sword_golden": [Vector3(0.839, -0.494, 0.229), 0.0],
	"axe": [Vector3(0.839, -0.494, 0.229), -0.1], "hammer_double": [Vector3(0.839, -0.494, 0.229), 0.0],
	"spear": [Vector3(0.387, -0.721, -0.574), 0.2],
	"staff": [Vector3(0.483, -0.66, -0.575), 0.27],
	"wand": [Vector3(0.768, -0.638, 0.058), 0.0],
	"spellbook": [Basis(Vector3(0.658, 0.589, -0.47), Vector3(0.745, -0.602, 0.288), Vector3(-0.114, -0.539, -0.834)), 0.0],
}
const HOLD_L := {                       # the off hand: only blades need it (the left hand's axes are not a mirror of the right's)
	"dagger": [Vector3(-0.23, 0.502, -0.834), 0.0], "dagger_2": [Vector3(-0.23, 0.502, -0.834), 0.0],
}

# load the hand models the driver asks for (only when they change)
func _gear() -> void:
	if sword == null:
		return
	var w = driver.get("weapon_model")
	var o = driver.get("offhand_model")
	var ws: String = str(w) if w != null else ""          # townsfolk carry nothing unless given something
	var os_: String = str(o) if o != null else ""
	var lk := str(driver.get("weapon_look_key")) if driver.get("weapon_look_key") != null else ""     # the piece (a whip's colours)
	if ws != weapon_now or lk != look_now:
		weapon_now = ws
		look_now = lk
		_fill(sword, ws)
	if os_ != offhand_now:
		offhand_now = os_
		_fill(offhand, os_)
		var shield := os_.begins_with("shield")      # a shield faces out, held clear of the knuckles; a bow or book is held upright
		offhand.position = Vector3(-0.07, 0.0, 0.0) if shield else Vector3(0.0, 0.05, 0.02)
		# shield: its height along the upright fist (hand +Z), across the hand, its face (not the straps) outwards
		offhand.basis = Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)) if shield else SLOT_TURN

func _fill(slot: Node3D, model: String) -> void:
	for c in slot.get_children():
		c.queue_free()
	if slot == sword:
		sword_model = null
	if model == "" or not ResourceLoader.exists(WEAPON_DIR + model + ".glb"):
		return
	var m: Node3D = (load(WEAPON_DIR + model + ".glb") as PackedScene).instantiate()
	slot.add_child(m)
	var hold: Array = (HOLD_R if slot == sword else HOLD_L).get(model, [])
	if hold.size() == 2:
		var hb: Basis
		if hold[0] is Basis:
			hb = SLOT_TURN.inverse() * (hold[0] as Basis)        # whole orientation, given in hand space
		else:
			hb = Basis(Quaternion(Vector3.UP, SLOT_TURN.inverse() * (hold[0] as Vector3).normalized()))
		m.basis = hb
		m.position = -(hb * Vector3(0.0, float(hold[1]), 0.0))
	if slot == sword:
		sword_model = m
		m.set_meta("hold", [m.basis, m.position, float(hold[1]) if hold.size() == 2 else 0.0])
		tip_local = _head_of(m, model)
		if model == "whip":
			_lash_make()
			lash.set_colors(_whip_look("lash", Color(0.55, 0.36, 0.2)))
			if coil != null:
				coil.mesh = Lash.coil_mesh(lash.base_col, _whip_look("handle", Color(0.42, 0.27, 0.15)))
	for mi in m.find_children("*", "MeshInstance3D", true, false):    # cel-shade like everything else
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var src = mesh.surface_get_material(s)
			var col: Color = src.albedo_color if src is StandardMaterial3D else Color.WHITE
			var tex = src.albedo_texture if src is StandardMaterial3D else null
			if model == "whip" and slot == sword:
				col = _whip_colour(str(src.resource_name), col)
			var mo := {"width": 1.0, "spec": 0.8, "rim": 0.5}
			if model == "whip" and slot == sword and str(src.resource_name) in ["wrap", "strap", "metal"]:
				mo["outline"] = false                       # the small parts: no ink pass (fewer draws)
			var tm: ShaderMaterial = Toon.mat(col, model != "whip", mo)
			if tex:
				tm = tm.duplicate()                       # Toon.mat is shared (cached): textured copies get their own
				tm.set_shader_parameter("use_tex", true)
				tm.set_shader_parameter("albedo_tex", tex)
			(mi as MeshInstance3D).set_surface_override_material(s, tm)
		if model == "whip" and slot == sword:
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # a handle in the hand: no shadow draws

# ── the whip: the handle is a model (whip.glb), the lash is drawn each frame by lash.gd from the handle's tip ─────────
# The driver (player.gd) says when a lash is thrown: whip_k (0 right to left, 1 left to right, 2 overhead; -1 none) with the swing's
# atk_t / atk_hit_at / atk_dur, the point it goes for (whip_pt) and the longest it may get (whip_cap). Sheathed, a small coil sits on
# the right hip instead. In first person the whole character is hidden (cam.gd), lash and coil with it.
const COIL_AT := Vector3(-0.27, -0.04, 0.0)         # the sheathed coil, in the hips bone's space
const WHIP_SWINGS := ["light", "finisher", "air", "dash"]
var lash = null
var coil: MeshInstance3D = null
var look_now := ""

func _lash_make() -> void:
	if lash != null:
		return
	lash = Lash.new()
	lash.setup(self)
	if skel.find_bone("Hips") >= 0:
		var hatt := BoneAttachment3D.new()
		hatt.bone_name = "Hips"
		skel.add_child(hatt)
		coil = MeshInstance3D.new()
		coil.material_override = Toon.mat(Color.WHITE, false, {"use_vcol": true, "rim": 0.25, "width": 1.0})
		coil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		coil.position = COIL_AT
		coil.visible = false
		hatt.add_child(coil)

func _whip_look(key: String, def: Color) -> Color:
	var wl = driver.get("weapon_look")
	if wl is Dictionary and (wl as Dictionary).has(key):
		return (wl as Dictionary)[key]
	return def

# the handle model's materials ("leather", "wrap", "strap", "metal"): the gear piece's handle colour, darker where it is wrapped
func _whip_colour(mat_name: String, col: Color) -> Color:
	var hc := _whip_look("handle", Color(0.42, 0.27, 0.15))
	match mat_name:
		"leather":
			return hc
		"wrap":
			return hc.darkened(0.45)
		"strap":
			return hc.darkened(0.3)
	return col

# where the lash ends now (world), INF when no lash is out
func lash_tip() -> Vector3:
	if lash == null or lash.hidden:
		return Vector3.INF
	return lash.tip()

func _floor_at(x: float, z: float) -> float:
	# the floor under the feet; the height field only where it is a little above them (uphill) - on a deck, steps or in a room it is not the floor
	var f := global_position.y - 0.02
	if driver.get("outside_spot") == null:
		f = maxf(f, minf(World.height(x, z), global_position.y + 0.5))
	return f

func _lash(dt: float) -> void:
	if lash == null:
		return
	var has: bool = weapon_now == "whip" and sword_model != null and is_instance_valid(sword_model) and is_visible_in_tree()
	var out: bool = has and sword.visible
	if coil != null:
		coil.visible = has and not sword.visible
	if out == lash.hidden:
		lash.show_it(out)
	if not out:
		return
	var m := sword_model
	var hb: Transform3D = skel.get_bone_global_pose(idx["hand.R"])          # the slot rides the bone a frame late: use the bone's pose now
	var rt: Transform3D = skel.global_transform * hb * sword.transform * m.transform
	var st := {}
	var wk = driver.get("whip_k")
	if wk != null and int(wk) >= 0 and float(driver.get("atk_t")) >= 0.0 and str(driver.get("atk_kind")) in WHIP_SWINGS:
		st = {"t": float(driver.get("atk_t")), "kind": int(wk), "hit_at": float(driver.get("atk_hit_at")), "dur": float(driver.get("atk_dur")),
			"pt": driver.get("whip_pt"), "cap": float(driver.get("whip_cap")), "fwd": -global_basis.z}
	lash.step(dt, rt * tip_local, rt.basis.y.normalized(), _floor_at, global_position, st)

# A casting weapon's source of magic. The head of the model in the right hand (its +Y end: staff top, wand tip, mace head; the
# middle of the tome), found from the meshes' bounds in the model's own space, so every model needs no hand-placed marker.
const CAST_ELEV := {"staff": 58.0, "wand": 38.0, "hammer_small": 52.0, "spellbook": 0.0}   # weapon model -> degrees above level it is raised to when casting (0: only the arm)
var sword_model: Node3D = null                    # what _fill put in the right hand
var tip_local := Vector3.ZERO                     # the head of that model, in its own space
var cast_w := 0.0                                 # 0..1: the cast pose blended over the clip
var cast_dirty := false                           # the model is out of its hold (restored when the pose ends)
# the cast pose, as hand places relative to each shoulder in the body's frame (x right, y up, z back) and the direction each elbow
# bends toward: the casting hand out in front at shoulder height, the free hand held out to the side, ready
const CAST_HAND_R := Vector3(-0.1, -0.02, -0.48)
const CAST_HAND_L := Vector3(0.3, -0.2, -0.3)

static func _head_of(m: Node3D, model: String) -> Vector3:
	var box := AABB()
	var first := true
	var inv := m.global_transform.affine_inverse()
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	if first:
		return Vector3.ZERO
	var c := box.get_center()
	return c if model == "spellbook" else Vector3(c.x, box.end.y, c.z)

# the head of the casting weapon in the world, or Vector3.INF when nothing that casts is held (the caller then uses the hand)
func casting_weapon() -> bool:
	return sword_model != null and is_instance_valid(sword_model) and CAST_ELEV.has(weapon_now)

func cast_tip() -> Vector3:
	if not casting_weapon():
		return Vector3.INF
	return sword_model.global_transform * tip_local

# While a spell is cast with a casting weapon: the casting arm comes up in front and the weapon is raised toward where the spell
# goes, so the head (where the magic comes from) sits ahead of the face rather than at the hip.
func _cast_pose(dt: float) -> void:
	var on: bool = driver.get("atk_kind") == "cast" and float(driver.get("atk_t")) >= 0.0 and casting_weapon() and sword.visible
	cast_w = move_toward(cast_w, 1.0 if on else 0.0, dt * (14.0 if on else 7.0))
	if cast_w <= 0.0:
		if cast_dirty and sword_model != null and is_instance_valid(sword_model):
			var h: Array = sword_model.get_meta("hold", [])
			if h.size() == 3:
				sword_model.basis = h[0]
				sword_model.position = h[1]
		cast_dirty = false
		return
	cast_dirty = true
	var rb := global_basis.orthonormalized()
	var sh_r := skel.global_transform * skel.get_bone_global_pose(idx["upperarm.R"]).origin
	var sh_l := skel.global_transform * skel.get_bone_global_pose(idx["upperarm.L"]).origin
	_arm_ik("R", sh_r + rb * CAST_HAND_R, rb * Vector3(0.5, -1.0, 0.25), cast_w)
	_arm_ik("L", sh_l + rb * CAST_HAND_L, rb * Vector3(-0.5, -1.0, 0.2), cast_w)
	var elev := deg_to_rad(float(CAST_ELEV.get(weapon_now, 0.0)))
	var m := sword_model
	if m == null or not is_instance_valid(m):                  # the class changed under a long cast: the staff is gone
		return
	var h: Array = m.get_meta("hold", [])
	if elev <= 0.0 or h.size() != 3:
		return
	# the model's +Y toward `fwd` raised by elev, turned the shortest way from how the hand holds it, gripped where it was
	var fwd := Vector3(-sin(face), 0, -cos(face))
	var want := fwd * cos(elev) + Vector3.UP * sin(elev)
	var sc := m.global_basis.get_scale()
	var held: Basis = sword.global_basis.orthonormalized() * (h[0] as Basis).orthonormalized()
	var turned := Basis(Quaternion(held.y.normalized(), want)) * held
	var b := Basis(held.get_rotation_quaternion().slerp(turned.get_rotation_quaternion(), cast_w))
	var grip := skel.global_transform * (skel.get_bone_global_pose(idx["hand.R"]) * sword.position)    # the fist (the slot rides the bone, a frame late)
	m.global_basis = b.scaled(sc)
	m.global_position = grip - b * Vector3(0.0, float(h[2]) * sc.x, 0.0)

# The bow strike: the bow in the left hand is wound up out to the left, swung across the body and forward at the hit, and brought
# back; the right hand stays at the chest. Returns the tilt to turn the upright bow by (its top leans back, then through to the front).
var bow_w := 0.0
const BOW_GUARD := Vector3(0.25, -0.35, -0.3)       # the left hand, from the left shoulder in the body's frame (x right, y up, z back)
const BOW_WIND := Vector3(0.38, 0.02, 0.1)
const BOW_HIT := Vector3(-0.32, -0.12, -0.58)
func _bow_swing() -> Basis:
	var dt := get_process_delta_time()
	var on: bool = driver.get("atk_kind") == "bowstrike" and float(driver.get("atk_t")) >= 0.0
	bow_w = move_toward(bow_w, 1.0 if on else 0.0, dt * (16.0 if on else 8.0))
	if bow_w <= 0.0:
		return Basis()
	var dur := maxf(float(driver.get("atk_dur")), 0.01)
	var s := clampf(float(driver.get("atk_t")) / dur, 0.0, 1.0)
	var hit := float(driver.get("atk_hit_at")) / dur
	var wind := hit * 0.6
	var through := hit + 0.1
	var pos: Vector3
	var tilt: float
	if s < wind:                                       # wind up
		var e := smoothstep(0.0, 1.0, s / wind)
		pos = BOW_GUARD.lerp(BOW_WIND, e)
		tilt = lerpf(0.15, -0.8, e)
	elif s < through:                                  # across and through
		var e := smoothstep(0.0, 1.0, (s - wind) / (through - wind))
		pos = BOW_WIND.lerp(BOW_HIT, e)
		tilt = lerpf(-0.8, 1.0, e)
	else:                                              # recover
		var e := smoothstep(0.0, 1.0, clampf((s - through) / 0.3, 0.0, 1.0))
		pos = BOW_HIT.lerp(BOW_GUARD, e)
		tilt = lerpf(1.0, 0.15, e)
	var rb := global_basis.orthonormalized()
	var sh_l := skel.global_transform * skel.get_bone_global_pose(idx["upperarm.L"]).origin
	var sh_r := skel.global_transform * skel.get_bone_global_pose(idx["upperarm.R"]).origin
	_arm_ik("L", sh_l + rb * pos, rb * Vector3(-0.5, -1.0, 0.3), bow_w)
	_arm_ik("R", sh_r + rb * Vector3(-0.15, -0.3, -0.2), rb * Vector3(0.5, -1.0, 0.2), bow_w)
	return Basis(Basis(Vector3.UP, face).x, -tilt * bow_w)

# ── the draw: a bow used as one ─────────────────────────────────────────────────────────────────────────────────────
# For the archer line (the driver keeps bow_draws, bow_loosed, bow_rel, bow_full and answers bow_dir, player.gd): while a shot or an art
# that fires an arrow runs, the left arm holds the bow out along the aim, the right hand takes the string and pulls it back to the
# cheek (elbow high), the body stands a little side-on and the head looks along the aim. The string is a thin ribbon from the top
# limb tip to the hand (or to its straight rest place) to the bottom tip, drawn in place of the model's own string; an arrow sits on
# it while it is drawn. On the release the hand springs back and the string snaps straight and quivers. Nothing here for anyone else.
const ARROW := preload("res://assets/weapons/arrow.glb")
const ARROW_LEN := 1.5                 # as projectile.gd: the arrow stretched along its shaft
const DRAW_SIDE := 1.0                 # rad: how far the body turns side-on to the aim
const DRAW_PULL := 0.46                # m the hand goes back from the string's rest place at a full draw
const HAND_LEN := 0.03                 # m from the wrist to the fingers that hold the string
const STRING_W := 0.0045               # m, half the ribbon's width
const BOW_SLOT_POS := Vector3(0.0, 0.05, 0.02)    # where _gear puts the slot in the hand
var dw := 0.0                          # 0..1: the draw pose blended over the clip
var dpull := 0.0                       # the string's pull now (1 = a full draw)
var drel := 9.0                        # seconds since the release (9: long ago); < 0 while a draw is on
var d_seen := 0
var l_seen := 0
var aim_v := Vector3.ZERO              # the way the bow points (world)
var grip_w := Vector3.ZERO             # the bow's grip (world)
var arm_len := 0.6
var bow_m: Node3D = null               # the bow model the parts below belong to
var str_mi: MeshInstance3D = null
var str_im: ImmediateMesh = null
var str_top := Vector3.ZERO            # the limb tips the string ends on, and where it runs, in the model's space
var str_bot := Vector3.ZERO
var str_x := 0.0
var str_mid_l := Vector3.ZERO          # where the string's middle is now, in the model's space
var str_still := false                 # the string is drawn straight and has not moved since
var nock: Node3D = null                # the arrow on the string
var nock_tip_w := Vector3.INF          # its head (world), INF when no arrow is on the string
var bow_moved := false                 # the slot is placed by hand (not by the bone)
var head_dirty := false

# where an arrow leaves the bow: the head of the arrow on the string
func nock_tip() -> Vector3:
	return nock_tip_w

# the string's top tip, middle and bottom tip (world), and the string hand (tests/bowtest.gd); empty without a bow of ours
func string_points() -> PackedVector3Array:
	if bow_m == null or not is_instance_valid(bow_m) or str_mi == null:
		return PackedVector3Array()
	var g := bow_m.global_transform
	return PackedVector3Array([g * str_top, g * str_mid_l, g * str_bot])

func string_hand() -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(idx["hand.R"]).origin

func _bow_make(m: Node3D) -> void:
	bow_m = m
	d_seen = int(driver.get("bow_draws"))
	l_seen = int(driver.get("bow_loosed"))
	drel = 9.0
	dpull = 0.0
	str_still = false
	var mi: MeshInstance3D = null
	for c in m.find_children("*", "MeshInstance3D", true, false):
		mi = c as MeshInstance3D
		break
	var si := -1
	var full_y := 0.0
	if mi != null and mi.mesh != null:
		var mesh: Mesh = mi.mesh
		for sf in mesh.get_surface_count():                      # the string is the thin, tall surface
			var v: PackedVector3Array = mesh.surface_get_arrays(sf)[Mesh.ARRAY_VERTEX]
			var bb := AABB(v[0], Vector3.ZERO)
			for pt in v:
				bb = bb.expand(pt)
			full_y = maxf(full_y, bb.size.y)
			if bb.size.x < 0.02 and bb.size.y > 0.5 and bb.size.y > full_y * 0.85:
				si = sf
				str_x = bb.get_center().x
				str_top = Vector3(str_x, bb.end.y, bb.get_center().z)
				str_bot = Vector3(str_x, bb.position.y, bb.get_center().z)
		if si >= 0:
			var nm := ArrayMesh.new()                             # the same bow without its own string
			for sf in mesh.get_surface_count():
				if sf != si:
					nm.add_surface_from_arrays(mesh.surface_get_primitive_type(sf), mesh.surface_get_arrays(sf))
					nm.surface_set_material(nm.get_surface_count() - 1, mesh.surface_get_material(sf))
			mi.mesh = nm
	if si < 0:
		return                                                    # an unknown bow model: it keeps its own string and no draw
	str_im = ImmediateMesh.new()
	str_mi = MeshInstance3D.new()
	str_mi.mesh = str_im
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(0.93, 0.9, 0.8)
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	str_mi.material_override = sm
	str_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(str_mi)
	nock = Node3D.new()
	nock.top_level = true
	nock.visible = false
	var ar: Node3D = ARROW.instantiate()
	ar.scale.z = ARROW_LEN
	nock.add_child(ar)
	for a in ar.find_children("*", "MeshInstance3D", true, false):
		(a as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(nock)
	var p0 := skel.get_bone_global_pose(idx["upperarm.L"]).origin
	var p1 := skel.get_bone_global_pose(idx["forearm.L"]).origin
	var p2 := skel.get_bone_global_pose(idx["hand.L"]).origin
	arm_len = (p0.distance_to(p1) + p1.distance_to(p2)) * skel.global_transform.basis.get_scale().x

# the class changed (or the bow was taken away): the bow comes back as the model has it
func _bow_drop() -> void:
	bow_m = null
	str_mi = null
	str_im = null
	nock = null
	nock_tip_w = Vector3.INF
	dw = 0.0
	dpull = 0.0
	offhand_now = "-"                                              # _gear loads the model again
	if bow_moved:
		offhand.position = BOW_SLOT_POS
		bow_moved = false

# turn bone `b` about a world axis by `ang`
func _turn_bone(b: int, axis: Vector3, ang: float) -> void:
	var par := skel.get_bone_parent(b)
	if par < 0:
		return
	var gb := skel.get_bone_global_pose(b)
	var pb := skel.get_bone_global_pose(par).basis.orthonormalized()
	var ax := (skel.global_transform.basis.inverse() * axis).normalized()
	var ng := Basis(ax, ang) * gb.basis.orthonormalized()
	skel.set_bone_pose_rotation(b, (pb.inverse() * ng).get_rotation_quaternion())

func _bow_pose(dt: float) -> void:
	var m := offhand.get_child(0) as Node3D
	var archer: bool = driver.get("bow_draws") != null and driver.has_method("_bow") and driver._bow()
	if archer and bow_m != m:
		_bow_make(m)
	elif not archer and bow_m != null:
		_bow_drop()
	var bsc := offhand.global_basis.get_scale()
	var old := (_bow_swing() * Basis(Vector3.UP, face + PI) * Basis(Vector3.RIGHT, 0.15) * Basis(Vector3.UP, PI * 0.5)).orthonormalized()
	if not archer or str_mi == null or not is_instance_valid(str_mi):
		offhand.global_basis = old.scaled(bsc)
		return
	if bow_moved:
		offhand.position = BOW_SLOT_POS
		bow_moved = false
	var kind := str(driver.get("atk_kind"))
	var at := float(driver.get("atk_t"))
	var on: bool = is_visible_in_tree() and at >= 0.0 and (kind == "shot" or kind == "aim" or kind == "charge")
	var held: bool = driver.get("bow_hold") == true                # a held draw: the pull follows the hold until the release
	dw = move_toward(dw, 1.0 if on else 0.0, dt * (14.0 if on else 6.0))
	var draws := int(driver.get("bow_draws"))
	var loosed := int(driver.get("bow_loosed"))
	if loosed != l_seen:
		l_seen = loosed
		drel = 0.0                                                 # the arrow is gone: the hand springs back, the string snaps
	if draws != d_seen:
		d_seen = draws
		drel = -1.0                                                # a new draw
	if drel >= 0.0:
		drel = minf(drel + dt, 9.0)
	if dw <= 0.001 and dpull <= 0.001 and (drel >= 0.6 or (drel < 0.0 and not on)):
		# at rest: the bow as it was held, the string straight (drawn once)
		offhand.global_basis = old.scaled(bsc)
		nock.visible = false
		nock_tip_w = Vector3.INF
		if head_dirty:
			head_dirty = false
			for k in ["neck", "head"]:
				skel.set_bone_pose_rotation(idx[k], ref_local[idx[k]])
		if not str_still:
			str_still = true
			_string_draw(Vector3(str_x, 0, 0))
		return
	str_still = false
	var bw := dw * (1.0 - bow_w) * (1.0 - guard)                   # the V strike and the guard have the arms first
	# how far the string is pulled: from the press to the release, then nothing
	var rel := maxf(float(driver.get("bow_rel")), 0.05)
	var full := float(driver.get("bow_full"))
	var tgt := 0.0
	if on and drel < 0.0:
		var sn := minf(at / rel, 1.0)
		tgt = full * (lerpf(0.25, 1.0, smoothstep(0.0, 1.0, sn)) if held else smoothstep(0.1, 0.9, sn)) * smoothstep(0.5, 0.95, dw)
		if full > 1.0 and sn > 0.7 or held and sn >= 1.0:
			tgt += sin(t * 45.0) * 0.012 * smoothstep(0.7, 1.0, sn)       # a held draw trembles
	elif drel < 0.0 and dpull > 0.05:
		drel = 0.0                                                 # cut short (a death, a swing): the string lets go
	dpull = tgt
	var rb := global_basis.orthonormalized()
	var skt := skel.global_transform
	var shL := skt * skel.get_bone_global_pose(idx["upperarm.L"]).origin
	var shR := skt * skel.get_bone_global_pose(idx["upperarm.R"]).origin
	# the aim
	var a: Vector3 = driver.bow_dir(grip_w if grip_w != Vector3.ZERO else shL)
	if a.length() < 0.5:
		a = aim_v if aim_v != Vector3.ZERO else -rb.z
	if aim_v == Vector3.ZERO or dw < 0.05:
		aim_v = a
	elif a.dot(aim_v) < 0.999:
		aim_v = aim_v.slerp(a, 1.0 - exp(-dt * 30.0))
	var bx := -aim_v                                                # the string side faces the archer
	var by := Vector3.UP - bx * bx.dot(Vector3.UP)
	by = by.normalized() if by.length() > 0.05 else rb.y
	var drawn := Basis(bx, by, bx.cross(by))
	var bas := Basis(old.get_rotation_quaternion().slerp(drawn.get_rotation_quaternion(), bw)).scaled(bsc)
	offhand.global_basis = bas
	if bw > 0.001:
		# the arms
		_arm_ik("L", shL + aim_v * (arm_len * 0.97) + Vector3.UP * 0.02, rb * Vector3(-0.4, -1.0, 0.25), bw)
		var wl := skt * skel.get_bone_global_pose(idx["hand.L"]).origin
		var el := skt * skel.get_bone_global_pose(idx["forearm.L"]).origin
		var gp := wl + (wl - el).normalized() * 0.045
		var slot := offhand.global_position
		var sx := bsc.x
		grip_w = slot.lerp(gp, bw)
		offhand.global_position = grip_w
		bow_moved = true
		var rest_mid := grip_w + bx * (str_x * sx)
		var recoil := 0.0
		if drel >= 0.0 and drel < 0.6:
			recoil = 0.16 * (1.0 - exp(-drel * 40.0)) * exp(-drel * 9.0)
		var anchor := rest_mid + bx * (DRAW_PULL * dpull + recoil)
		var u := (anchor - shR).normalized()
		_arm_ik("R", anchor - u * HAND_LEN, aim_v.cross(Vector3.UP).normalized() * 1.0 + Vector3.UP * 0.25 - aim_v * 0.2, bw)
		var wr := skt * skel.get_bone_global_pose(idx["hand.R"]).origin
		var er := skt * skel.get_bone_global_pose(idx["forearm.R"]).origin
		var hand_pt := wr + (wr - er).normalized() * HAND_LEN
		# the head follows the aim
		var yaw_a := atan2(-aim_v.x, -aim_v.z)
		for hk in [["neck", 0.4], ["head", 0.8]]:
			var hb: Basis = skt.basis * skel.get_bone_global_pose(idx[hk[0]]).basis
			var dy := clampf(angle_difference(atan2(-hb.z.x, -hb.z.z), yaw_a), -1.2, 1.2)
			_turn_bone(idx[hk[0]], Vector3.UP, dy * float(hk[1]) * bw)
		head_dirty = true
		# the string and the arrow on it
		var T := m.global_transform.affine_inverse()
		var mid := Vector3(str_x, 0, 0)
		mid = mid.lerp(T * hand_pt, smoothstep(0.0, 0.15, dpull))
		if drel >= 0.0 and drel < 0.5:
			mid.x += 0.05 / sx * exp(-drel * 14.0) * cos(drel * 75.0)       # the snap and a short quiver
		_string_draw(mid)
		var show := on and drel < 0.0 and bw > 0.5
		nock.visible = show
		if show:
			var nend := m.global_transform * mid
			var dirn := (grip_w + aim_v * 0.06 - nend).normalized()
			nock.global_transform = Transform3D(Basis.looking_at(-dirn, Vector3.UP), nend)
			nock_tip_w = nend + dirn * (0.47 * ARROW_LEN)
		else:
			nock_tip_w = Vector3.INF
	else:
		nock.visible = false
		nock_tip_w = Vector3.INF
		_string_draw(Vector3(str_x, 0, 0))

# the string as two crossed ribbons per half (so it shows from any side), from the top tip through `mid` to the bottom tip (the model's space)
func _string_draw(mid: Vector3) -> void:
	var th := STRING_W / maxf(offhand.global_basis.get_scale().x, 0.01)
	str_mid_l = mid
	str_im.clear_surfaces()
	str_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_ribbon(str_top, mid, th)
	_ribbon(mid, str_bot, th)
	str_im.surface_end()

func _ribbon(a: Vector3, b: Vector3, th: float) -> void:
	var ox := Vector3(th, 0, 0)
	var oz := Vector3(0, 0, th)
	for o in [ox, oz]:
		str_im.surface_add_vertex(a - o)
		str_im.surface_add_vertex(a + o)
		str_im.surface_add_vertex(b + o)
		str_im.surface_add_vertex(a - o)
		str_im.surface_add_vertex(b + o)
		str_im.surface_add_vertex(b - o)

# Two-bone arm IK: the hand to `hand` (world) with the elbow bent toward `pole` (a world direction), blended in by `w`
func _arm_ik(side: String, hand: Vector3, pole: Vector3, w: float) -> void:
	var iu: int = idx["upperarm." + side]
	var il: int = idx["forearm." + side]
	var ih: int = idx["hand." + side]
	var to_sk := skel.global_transform.affine_inverse()
	var target: Vector3 = to_sk * hand
	var pole_s: Vector3 = (to_sk.basis * pole).normalized()
	var p0 := skel.get_bone_global_pose(iu).origin
	var p1 := skel.get_bone_global_pose(il).origin
	var p2 := skel.get_bone_global_pose(ih).origin
	var l1 := p0.distance_to(p1)
	var l2 := p1.distance_to(p2)
	var t := target - p0
	var dist := clampf(t.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var u := t.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var hgt := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pl := (pole_s - u * pole_s.dot(u)).normalized()
	_aim_bone(iu, il, p0 + u * a + pl * hgt, w)
	_aim_bone(il, ih, p0 + u * dist, w)

# turn bone `b` so the line to its child `c` points at `to` (skeleton space), blended by `w`
func _aim_bone(b: int, c: int, to: Vector3, w: float) -> void:
	var gb := skel.get_bone_global_pose(b)
	var cur := (skel.get_bone_global_pose(c).origin - gb.origin).normalized()
	var want := (to - gb.origin).normalized()
	if cur.dot(want) > 0.99999:
		return
	var par := skel.get_bone_parent(b)
	var pb := skel.get_bone_global_pose(par).basis.orthonormalized() if par >= 0 else Basis()
	var ng := Basis(Quaternion(cur, want)) * gb.basis.orthonormalized()
	skel.set_bone_pose_rotation(b, skel.get_bone_pose_rotation(b).slerp((pb.inverse() * ng).get_rotation_quaternion(), w))

func _play(clip: String, blend: float, speed: float) -> void:
	if ap.current_animation != clip:
		ap.play(clip, blend)
		last_blend = blend
	ap.speed_scale = speed

# pick the clip for this frame; returns false when a procedural pose should drive the skeleton instead
func _clips(dt: float, stn: int, v: Vector3, hs: float) -> bool:
	var aid = driver.get("action_id")
	if aid != null and int(aid) != last_aid:
		last_aid = int(aid)
		var act: String = str(driver.get("action"))
		holding = false                         # any new request (even "", e.g. on respawn) ends a held pose like death
		action_left = 0.0
		roll_tail = act == "roll"
		post_roll = act == "roll"
		cur_act = act
		if ACTIONS.has(act):
			var A: Array = ACTIONS[act]
			ap.active = true
			ap.play(A[0], 0.08)
			ap.seek(0.0, true)
			ap.speed_scale = A[1]
			action_left = lib.get_animation(A[0]).length / A[1] * A[2]
			holding = act == "death"
	if action_left > 0.0 and not holding and cur_act == "roll" and driver.get("roll_t") != null and float(driver.get("roll_t")) <= 0.0:
		action_left = 0.0                                      # the travel is over: the clip's own clock (started a frame later, run by the render dt) must not hold the legs; roll_tail plays the get-up out if no key is held
	if action_left > 0.0 and action_left <= ROLL_RUN_AT and not holding and cur_act == "roll" and stn == P.GROUND and driver.get("wish") is Vector3 and driver.get("roll_dir") is Vector3 \
			and (driver.get("wish") as Vector3).length() > 0.1 and (driver.get("wish") as Vector3).normalized().dot(driver.get("roll_dir") as Vector3) > 0.5:
		action_left = 0.0                                      # the tumble is done (right side up, ~0.3 s in) and the keys push the way the roll goes: the legs run for the rest of the travel, not a crouched slide
	if action_left > 0.0 and not holding and cur_act in SWINGS and stn == P.GROUND and float(driver.get("atk_t")) < 0.0 and float(driver.get("roll_t")) <= 0.0 \
			and float(driver.get("hurt_stun")) <= 0.0 and driver.get("plunging") != true and driver.get("wish") is Vector3 and (driver.get("wish") as Vector3).length() > 0.1:
		action_left = 0.0                                      # the lockout is over and a move key is held: the legs take over from the swing, as after a roll
	if holding or action_left > 0.0:
		action_left -= dt
		return true
	if roll_tail:
		var w = driver.get("wish")
		if stn != P.GROUND or (w is Vector3 and (w as Vector3).length() > 0.1) or ap.current_animation != "Roll" or not ap.is_playing():
			roll_tail = false
		else:
			return true
	var lc = driver.get("loop_clip")                    # people with a job: Sitting_Idle, Idle_Talking, Fixing_Kneeling... (interior.gd)
	if lc != null and str(lc) != "" and hs < 0.3:
		_play(str(lc), 0.3, 1.0)
		return true
	if stn == P.SLIDE or stn == P.CLIMB or stn == P.MANTLE:
		return false
	var crouch: float = driver.crouch_amt
	if stn == P.AIR:
		air_t += dt
		post_roll = false
		_play("Jump_Start" if (air_t < 0.25 and v.y > 1.0) else "Jump", 0.12, 1.2)
		was_air = true
		return true
	if was_air:
		was_air = false
		air_t = 0.0
		land_t = 0.0
	land_t += dt
	if land_t < 0.18:
		_play("Jump_Land", 0.06, 1.6)
		return true
	if driver.get("blocking") == true and lib.has_animation("Idle_Shield") and str(driver.get("offhand_model")).begins_with("shield"):
		_play("Idle_Shield", 0.12, 1.0)                   # shield up (UAL2); a sword-only guard is the GUARD overlay
		return true
	var combat = driver.get("combat")
	# The clip follows the speed the keys ask for (the player's move_target), not the speed so far: a start goes Idle -> Jog at once
	# instead of passing through Walk, and a stop keeps the stride until it is nearly still instead of stepping down through
	# Walk to Idle. Drivers without move_target (townsfolk) go by their speed as before.
	var tgt = driver.get("move_target")
	var ref := hs
	var keep := false
	if tgt != null:
		if float(tgt) > 0.1:
			ref = float(tgt)
		elif hs >= 0.35 and loco != "":
			keep = true
	if crouch > 0.5:
		loco = ""
		_play("Crouch_Fwd" if hs > 0.5 else "Crouch_Idle", 0.2, maxf(hs / 1.6, 0.7))
	elif not keep and ref < 0.35:
		loco = ""
		post_roll = false
		_play("Sword_Idle" if combat else "Idle", 0.25, 1.0)
	else:
		if not keep:
			loco = "Walk_Formal" if (ref < 2.7 and gait == "elderly") else ("Walk" if ref < 2.7 else ("Jog_Fwd" if ref < 6.9 else "Sprint"))
		var nominal := 1.0 if gait == "elderly" else 1.45     # ground speed (m/s) at which each clip's feet match the floor
		var fl := 0.0
		match loco:
			"Jog_Fwd":
				nominal = JOG_V
				fl = 2.4
			"Sprint":
				nominal = SPRINT_V
				fl = 4.0
		var bl := 0.22 if loco != "Sprint" else 0.25
		if post_roll:
			bl = 0.1                                           # up from the roll's tumble or get-up: a short fade
			if ap.current_animation == loco or ap.current_animation != "Roll":
				post_roll = false
		_play(loco, bl, maxf(hs, fl) / nominal)
	return true

func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null

# cel shading for every surface: the model's own texture, cut-out or see-through where the file says so, an outline on the main shapes
func _materials(root: Node) -> void:
	var stack: Array = [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		var is_face := mi.name.begins_with("Face")
		if is_face:
			face_mi = mi
			blink_idx = mi.find_blend_shape_by_name("blink")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.name.begins_with("Body"):
			body_mi = mi
		elif mi.name.begins_with("Hair"):
			hair_mi = mi
		for s in mi.mesh.get_surface_count():
			var src = mi.mesh.surface_get_material(s)
			var tex: Texture2D = null
			var col := Color.WHITE
			var mode := 0
			var name := ""
			if src is StandardMaterial3D:
				tex = src.albedo_texture
				col = src.albedo_color
				mode = src.transparency
				name = src.resource_name
			var m := ShaderMaterial.new()
			var see_through := mode == BaseMaterial3D.TRANSPARENCY_ALPHA or mode == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			m.shader = TOON_BLEND if see_through else (TOON_CUT if mode != 0 else Toon.TOON)
			m.set_shader_parameter("albedo", col)
			tint_mats.append([m, col])
			m.set_shader_parameter("use_tex", tex != null)
			if tex:
				m.set_shader_parameter("albedo_tex", tex)
			if tex and name.contains("Tops") and mi == body_mi:
				tops_tex = tex
			var skin := name.contains("SKIN")
			var eye := name.contains("EYE") or name.contains("FACE")
			if eye or (is_face and skin):
				m.set_shader_parameter("shadow_tint", Vector3(0.93, 0.86, 0.88))      # anime faces stay clean: barely any shadow
				m.set_shader_parameter("rim", 0.0)
			elif skin:
				m.set_shader_parameter("shadow_tint", Vector3(0.86, 0.72, 0.76))
				m.set_shader_parameter("rim", 0.3)
			else:
				m.set_shader_parameter("rim", 0.4)
			if not see_through and not eye:
				var o := ShaderMaterial.new()
				o.shader = Toon.OUTLINE
				o.set_shader_parameter("width_px", 1.4)
				m.next_pass = o
			mi.set_surface_override_material(s, m)
			if mi == body_mi:
				body_mats.append(m)
			elif mi == hair_mi:
				hair_mats.append(m)

# ---------- armour ----------
# What the player wears in head, body, hands and feet shows on the character: each piece is a mesh skinned to this skeleton
# (armour.gd), the body surfaces it replaces are left out of the body mesh, and a head piece makes the hair behave (hair_mi).
var body_mi: MeshInstance3D
var hair_mi: MeshInstance3D
var hair_mats: Array = []            # the hair's own cel materials, by surface
var body_full: Mesh                  # the body as imported; body_variants has it without the surfaces armour replaces (by what is hidden)
var body_variants := {}
var tops_tex: Texture2D              # the hoodie's texture: light and dark folds that the armour borrows
var body_mats: Array = []            # the body's own cel materials, by surface of the full mesh
var worn_key := "-"
var worn_nodes: Array = []
var armour_mats: Array = []
var cloak_mats: Array = []           # the cloak's materials (its swing is set on all of them)
var cloak_flare := 0.0
const WORN_SLOTS := ["head", "body", "hands", "feet", "cloak"]      # Gear.ARMOUR_SLOTS and the cloak, which has no body surface to hide

func _armour() -> void:
	var eq = driver.get("eq")
	if eq == null or body_mi == null:
		return
	var key := str(Settings.show_headgear)
	for s in WORN_SLOTS:
		key += "|" + Gear.base_id(str(eq.get_id(s)))                  # a raised piece looks like its base
	if key == worn_key:
		return
	worn_key = key
	for n in worn_nodes:
		skel.remove_child(n)
		n.free()
	worn_nodes.clear()
	armour_mats.clear()
	cloak_mats.clear()
	var hide: Array = []
	var hair := ""
	for s in WORN_SLOTS:
		var id := str(eq.get_id(s))
		if id == "" or (s == "head" and not Settings.show_headgear):
			continue
		var look: Array = Gear.info(id).get("look", [])
		if not Armour.has_look(look):
			continue
		var pc: Array = Armour.piece(look, s)
		if pc.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Armour_" + s
		mi.mesh = pc[0]
		mi.skin = pc[1]
		# a full set costs 8 draw calls at most: only the body piece casts a shadow, and the gloves have no outline pass
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if s == "body" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cloak: bool = s == "cloak"
		var m := ShaderMaterial.new()
		m.shader = Toon.TOON
		m.set_shader_parameter("use_vcol", true)
		m.set_shader_parameter("rim", 0.4)
		if Armour.shade(look) != Vector3.ZERO:
			m.set_shader_parameter("shadow_tint", Armour.shade(look))
		if Armour.mail_col(look) != Vector3.ZERO:       # rows of rings drawn by the shader on the mail's colour
			m.set_shader_parameter("mail_col", Armour.mail_col(look))
			m.set_shader_parameter("mail_size", Armour.mail_size(look))
			m.set_shader_parameter("mail_scale", 1.0 if int(look[1]) >= 2 else 0.0)
			m.set_shader_parameter("mail_amt", 0.17)
		if Armour.spec(look) > 0.0:                   # plate: a hard highlight gives the steel its two tones
			m.set_shader_parameter("spec", Armour.spec(look))
			m.set_shader_parameter("spec_size", 0.93)
		if tops_tex != null:                          # the folds, seams and cuffs of the hoodie's texture as light and dark under the palette colours
			m.shader = TOON_CLOAK if cloak else TOON_CUT      # the texture's alpha cuts the ribbed cuff and hem teeth away, as on the hoodie
			m.set_shader_parameter("use_tex", true)
			m.set_shader_parameter("albedo_tex", tops_tex)
			m.set_shader_parameter("tex_gray", 1.0)
			m.set_shader_parameter("tex_gain", 1.0)
		if s != "hands" and not cloak:               # a cloak has no outline pass: its ink hull showed over the inside of the cloth
			var o := ShaderMaterial.new()
			o.shader = Toon.OUTLINE
			o.set_shader_parameter("width_px", 1.4)
			m.next_pass = o
		mi.set_surface_override_material(0, m)
		if mi.mesh.get_surface_count() > 1:                   # the lining: the same cloth, no outline pass
			var m2 := m.duplicate() as ShaderMaterial
			m2.next_pass = null
			m2.set_shader_parameter("shadow_tint", Vector3(0.86, 0.82, 0.92))     # the inside is in shade, but it stays cloth
			for si in range(1, mi.mesh.get_surface_count()):
				mi.set_surface_override_material(si, m2)
			armour_mats.append(m2)
			if cloak:
				cloak_mats.append(m2)
		armour_mats.append(m)
		if cloak:
			cloak_mats.append(m)
		skel.add_child(mi)
		worn_nodes.append(mi)
		hide.append_array(Armour.hides(look, s))
		if hair == "":
			hair = Armour.hair_mode(look, s)
	_body_shows(hide)
	_hair_under(hair)
	tinted = -1.0                                  # the next frame sets the hurt tint on the new pieces

# Under a cap or a hood the crown of the hair would poke through it: the triangles wholly above the cap's rim are left out
# (the fringe and the hair at the sides and back hang below the rim, so they stay).
const HAIR_CROWN := 1.70
var hair_full: Mesh
var hair_capped: Mesh
func _hair_under(mode: String) -> void:
	if hair_mi == null:
		return
	if hair_full == null:
		hair_full = hair_mi.mesh
	if mode == "":
		if hair_mi.mesh != hair_full:
			hair_mi.mesh = hair_full
			for s in hair_full.get_surface_count():
				hair_mi.set_surface_override_material(s, hair_mats[s])
		return
	if hair_capped == null:
		var m := ArrayMesh.new()
		for s in hair_full.get_surface_count():
			var a := hair_full.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var keep := PackedInt32Array()
			for i in range(0, ix.size(), 3):
				if vs[ix[i]].y > HAIR_CROWN and vs[ix[i + 1]].y > HAIR_CROWN and vs[ix[i + 2]].y > HAIR_CROWN:
					continue
				keep.append(ix[i])
				keep.append(ix[i + 1])
				keep.append(ix[i + 2])
			a[Mesh.ARRAY_INDEX] = keep
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		hair_capped = m
	hair_mi.mesh = hair_capped
	for s in hair_full.get_surface_count():
		hair_mi.set_surface_override_material(s, hair_mats[s])

func _tint_armour() -> void:
	var t := Vector3.ONE.lerp(Vector3(1.0, 0.25, 0.2), maxf(tinted, 0.0) * 0.7)
	for m in armour_mats:
		(m as ShaderMaterial).set_shader_parameter("vcol_tint", t)

# the body mesh without the surfaces whose material name holds one of the keywords
func _body_shows(hide: Array) -> void:
	if body_full == null:
		body_full = body_mi.mesh
	hide.sort()
	var key := ",".join(hide)
	if key == "":
		body_mi.mesh = body_full
		for s in body_full.get_surface_count():
			body_mi.set_surface_override_material(s, body_mats[s])
		return
	if not body_variants.has(key):
		var m := ArrayMesh.new()
		var mats: Array = []
		for s in body_full.get_surface_count():
			var sm := body_full.surface_get_material(s)
			var nm := str(sm.resource_name) if sm else ""
			var gone := false
			var cut := INF                                 # "Bottoms>0.96": the surface stays, without the triangles above that height
			for k in hide:
				var parts := str(k).split(">")
				if nm.contains(parts[0]):
					if parts.size() > 1:
						cut = minf(cut, float(parts[1]))
					else:
						gone = true
			if not gone:
				var arr := body_full.surface_get_arrays(s)
				if cut < INF:
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
					var keep := PackedInt32Array()
					for i in range(0, ix.size(), 3):
						if vs[ix[i]].y + vs[ix[i + 1]].y + vs[ix[i + 2]].y < cut * 3.0:
							keep.append(ix[i])
							keep.append(ix[i + 1])
							keep.append(ix[i + 2])
					arr[Mesh.ARRAY_INDEX] = keep
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				mats.append(body_mats[s])
		body_variants[key] = [m, mats]
	var v: Array = body_variants[key]
	body_mi.mesh = v[0]
	for s in (v[1] as Array).size():
		body_mi.set_surface_override_material(s, v[1][s])

func _process(dt: float) -> void:
	if skel == null or driver == null:
		return
	t += dt
	global_position = driver.vis_pos()
	var v: Vector3 = driver.velocity
	var hs := Vector2(v.x, v.z).length()
	var stn: int = driver.st
	if not started:
		started = true
		face = driver.yaw
		face_goal = face
	# facing
	var want := INF                                            # INF: nothing asks for a new facing
	var fast := false                                          # attacks and dodges turn the body sharply: the sprung turn is for walking
	if stn == P.MANTLE:
		var d: Vector3 = driver.m_to - driver.m_from
		if Vector2(d.x, d.z).length() > 0.05:
			want = atan2(-d.x, -d.z)
	elif stn == P.CLIMB:
		var wn: Vector3 = driver.wall_n
		want = atan2(wn.x, wn.z)
	elif driver.get("face_dir") is Vector3 and (driver.get("face_dir") as Vector3).length() > 0.1:
		var fd: Vector3 = driver.get("face_dir")
		want = atan2(-fd.x, -fd.z)
		fast = true
		if dw > 0.01:                                          # drawing a bow: side-on to the aim, less so while moving (the legs run the other way)
			want -= DRAW_SIDE * dw * (1.0 - 0.6 * clampf(hs / 4.0, 0.0, 1.0))
	elif stn == P.GROUND and driver.get("wish") is Vector3 and (driver.get("wish") as Vector3).length() > 0.1 and float(driver.get("roll_t")) <= 0.0:
		var wv: Vector3 = driver.get("wish")                   # turn toward where the keys point, not where the body has got to
		want = atan2(-wv.x, -wv.z)
	elif hs > 0.5:
		want = atan2(-v.x, -v.z)
	if want == INF:
		if absf(face_vel) < 0.05:
			face_goal = face                                   # at rest: take the facing as it is (a test or a cutscene may set `face`)
	else:
		face_goal = want
	var w := 24.0 if (fast or action_left > 0.0) else 17.0     # the yaw is a critically damped spring: eases out of rest, no jump
	var f0 := face
	var sub := maxi(1, ceili(dt / 0.006))
	var h := dt / sub
	for i in sub:
		var d := angle_difference(face, face_goal)
		face_vel += (w * w * d - 2.0 * w * face_vel) * h
		face = wrapf(face + face_vel * h, -PI, PI)
	face_vel = clampf(face_vel, -22.0, 22.0)
	turn_rate = lerpf(turn_rate, angle_difference(f0, face) / maxf(dt, 0.001), 1.0 - exp(-dt * 8.0))
	var turn := clampf(turn_rate * 0.06, -0.18, 0.18)          # lean into the turn by how fast we turn, a little
	# body lean: into turns (roll), forward with speed and when pushing off, back when braking (the settle on a stop)
	var lean_on := 1.0 if (stn == P.GROUND and action_left <= 0.0 and not holding and float(driver.crouch_amt) < 0.3) else 0.0
	acc_f = lerpf(acc_f, (hs - prev_hs) / maxf(dt, 0.001), 1.0 - exp(-dt * 6.0))
	prev_hs = hs
	var sp_k := clampf(hs / 6.0, 0.0, 1.0)
	var want_roll := clampf(turn_rate * 0.018, -0.1, 0.1) * sp_k * lean_on
	var want_pitch := (-0.025 * sp_k - 0.06 * clampf((hs - 6.5) / 2.3, 0.0, 1.0) - clampf(acc_f * 0.0025, -0.07, 0.07) * (1.0 if hs > 0.3 or absf(acc_f) > 4.0 else 0.0)) * lean_on
	lean_roll = lerpf(lean_roll, want_roll, 1.0 - exp(-dt * 9.0))
	lean_pitch = lerpf(lean_pitch, want_pitch, 1.0 - exp(-dt * 9.0))
	basis = Basis(Vector3.UP, face) * Basis(Vector3.RIGHT, lean_pitch) * Basis(Vector3.BACK, lean_roll)
	# landing squash
	var lc = driver.get("land_clock")
	if lc != null and float(lc) < dt * 1.5 and float(driver.get("land_speed")) > 2.5:
		land = minf(1.0, float(driver.get("land_speed")) / 12.0)
	land = maxf(land - dt * 4.0, 0.0)
	# blink every few seconds
	blink_t -= dt
	if blink_idx >= 0 and face_mi:
		var b := 0.0
		if blink_t < 0.12:
			b = sin(clampf(blink_t / 0.12, 0.0, 1.0) * PI)
		if blink_t <= 0.0:
			blink_t = randf_range(2.0, 5.0)
		face_mi.set_blend_shape_value(blink_idx, b)
	_armour()
	if not cloak_mats.is_empty():                  # the cloak swings out with the speed (cloak.gdshaderinc)
		cloak_flare = lerpf(cloak_flare, clampf(hs / 7.5, 0.0, 1.0), 1.0 - exp(-dt * 5.0))
		for cm in cloak_mats:
			(cm as ShaderMaterial).set_shader_parameter("flare", cloak_flare)
	if sword:
		_gear()
		sword.visible = bool(driver.get("combat")) if driver.get("combat") != null else false
		offhand.visible = sword.visible
	var hf = driver.get("hurt_flash")                 # hit: a red flash that fades
	var want_tint: float = clampf(float(hf) * 1.4, 0.0, 1.0) if hf != null else 0.0
	if absf(want_tint - tinted) > 0.01 or (want_tint == 0.0 and tinted != 0.0):
		tinted = want_tint
		for tm in tint_mats:
			(tm[0] as ShaderMaterial).set_shader_parameter("albedo", (tm[1] as Color).lerp(Color(1.0, 0.25, 0.2), tinted * 0.7))
		_tint_armour()
	if _clips(dt, stn, v, hs):
		if was_proc:
			# back from a procedural pose: the importer drops clip tracks that never change, so bones without a track would keep
			# the pose's angles (the slide's lean); start the clips from rest, like a character that never slid
			skel.reset_bone_poses()
			cur.clear()
			was_proc = false
		ap.active = true
		ap.advance(dt)
		if not holding and action_left <= 0.0:           # locomotion only: attacks, hits and death keep their own head
			_level_head()
		var blk = driver.get("blocking")
		guard = move_toward(guard, 1.0 if (blk == true and action_left <= 0.0) else 0.0, dt * 9.0)
		if blk == true and offhand_now.begins_with("shield") and offhand.get_child_count() > 0:
			# raised shield: the clip turns the fist palm-down, so hold the shield upright in front of the chest, facing forward,
			# anchored at the left hand
			var sc := offhand.global_basis.get_scale()
			offhand.global_basis = (Basis(Vector3.UP, face + SHIELD_TURN) * Basis(Vector3.RIGHT, -0.12)).scaled(sc)
			offhand.global_position = (offhand.get_parent() as Node3D).global_position + offhand.global_basis.z.normalized() * 0.12      # clear of the knuckles
		elif offhand_now.begins_with("shield"):
			offhand.basis = Basis(Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0))
			offhand.position = Vector3(-0.07, 0.0, 0.0)
		if offhand_now.begins_with("bow") and offhand.get_child_count() > 0:
			# a bow is held by its middle with the limbs upright (the clip would lay it along the arm); its string side (+X) faces
			# the archer, its belly forward, the top leaning a little forward
			_bow_pose(dt)
		_cast_pose(dt)
		if guard > 0.01 and not offhand_now.begins_with("shield"):    # sword-only guard (Sword_Block is a quick low deflection, not a held guard)
			var jolt := float(driver.get("block_flash")) if driver.get("block_flash") != null else 0.0
			_overlay(GUARD, guard, Vector3(-0.35 * jolt, 0, 0))
		_lash(dt)
		return
	was_proc = true
	ap.active = false
	var pose := _pose(dt, stn, v, hs, turn)
	var k := 1.0 - exp(-dt * 15.0)
	for key in idx:
		var tgt: Vector3 = pose.get(key, Vector3.ZERO)
		cur[key] = (cur.get(key, Vector3.ZERO) as Vector3).lerp(tgt, k)
	hips_y = lerpf(hips_y, pose.get("_y", 0.0), k)
	_apply()
	_lash(dt)

# target angles for this frame
func _pose(dt: float, stn: int, v: Vector3, hs: float, turn: float) -> Dictionary:
	var o := {}
	var crouch: float = driver.crouch_amt
	match stn:
		P.GROUND:
			var cadence := 1.0
			var stride := 1.0
			var hunch := 0.0
			match gait:
				"elderly":
					cadence = 0.8
					stride = 0.6
					hunch = 0.3
				"child":
					cadence = 1.35
					stride = 0.85
				"jog":
					cadence = 1.05
			var amp := clampf(hs / speed_ref, 0.0, 1.25)
			phase += dt * (hs / maxf(0.55 + hs * 0.11, 0.3)) * 1.6 * cadence
			var s := sin(phase)
			var c := cos(phase)
			var moving := clampf(hs / 0.8, 0.0, 1.0)
			var sw := (0.28 + 0.72 * amp) * moving * stride
			for side in ["L", "R"]:
				var sg := 1.0 if side == "L" else -1.0
				var ph := s * sg
				var fwd := c * sg                                          # > 0 while this leg swings forward
				o["thigh." + side] = Vector3(ph * 0.9 * sw + 0.05 * amp + crouch * 0.95, 0, 0)
				o["shin." + side] = Vector3(-(0.12 + maxf(0.0, fwd) * (0.55 + 1.15 * amp)) * moving - crouch * 1.7, 0, 0)
				o["foot." + side] = Vector3((maxf(0.0, -fwd) * 0.45 * amp - minf(ph, 0.0) * 0.2) * moving + crouch * 0.6, 0, 0)
				o["upperarm." + side] = Vector3(-ph * (0.35 + 0.75 * amp) * moving * stride, 0.1 + 0.06 * amp + 0.06 * (1.0 - moving), 0)
				o["forearm." + side] = Vector3(0.25 + (0.3 + 1.15 * amp) * moving, 0, 0)
				o["hand." + side] = Vector3(0.15, 0.05, 0)
			var lean := -(0.04 + 0.2 * amp) * moving - crouch * 0.35 - hunch
			o["hips"] = Vector3(0, c * 0.03 * moving, s * 0.13 * amp)        # sway and twist with the stride
			o["spine"] = Vector3(lean * 0.5, 0, 0)
			o["chest"] = Vector3(lean * 0.5 + sin(t * 2.1) * 0.012 * (1.0 - moving), -turn * moving, -s * 0.22 * amp)   # shoulders counter the hips; lean into turns
			o["neck"] = Vector3(-lean * 0.35 + hunch * 0.5, 0, s * 0.06 * amp)
			o["head"] = Vector3(-lean * 0.25 + hunch * 0.3, 0, s * 0.05 * amp)
			o["_y"] = -absf(c) * 0.045 * amp * moving - 0.015 * amp - crouch * 0.36 - land * 0.12
		P.SLIDE:
			o = _from(POSES["slide"])
		P.AIR:
			var up := clampf(v.y / 6.0, -1.0, 1.0)
			var a := _from(POSES["jump"])
			var b := _from(POSES["fall"])
			o = _blend(b, a, clampf(up * 0.5 + 0.5, 0.0, 1.0))
		P.CLIMB:
			phase += dt * 9.0
			var s2 := sin(phase)
			o["upperarm.L"] = Vector3(2.6 + s2 * 0.45, 0.12, 0)
			o["upperarm.R"] = Vector3(2.6 - s2 * 0.45, 0.12, 0)
			o["forearm.L"] = Vector3(0.6 - s2 * 0.3, 0, 0)
			o["forearm.R"] = Vector3(0.6 + s2 * 0.3, 0, 0)
			o["thigh.L"] = Vector3(0.9 + s2 * 0.55, 0, 0)
			o["thigh.R"] = Vector3(0.9 - s2 * 0.55, 0, 0)
			o["shin.L"] = Vector3(-1.2 - s2 * 0.3, 0, 0)
			o["shin.R"] = Vector3(-1.2 + s2 * 0.3, 0, 0)
			o["head"] = Vector3(-0.3, 0, 0)
		P.MANTLE:
			o = _from(POSES["mantle"])
	return o

func _from(p: Dictionary) -> Dictionary:
	var o := {}
	for key in p:
		if key == "_drop":
			o["_y"] = -float(p[key])
		else:
			o[key] = p[key]
	return o

func _blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var o := {}
	for key in a:
		o[key] = a[key]
	for key in b:
		if key == "_y":
			o[key] = lerpf(float(a.get(key, 0.0)), float(b[key]), w)
		else:
			o[key] = (a.get(key, Vector3.ZERO) as Vector3).lerp(b[key], w)
	for key in a:
		if not b.has(key) and key != "_y":
			o[key] = (a[key] as Vector3).lerp(Vector3.ZERO, w)
	return o

# blend some bones toward procedural angles on top of the clip pose (weight w); `add` nudges every bone's angles (a jolt)
func _overlay(pose: Dictionary, w: float, add := Vector3.ZERO) -> void:
	for key in pose:
		if not idx.has(key):
			continue
		var i: int = idx[key]
		var a: Vector3 = pose[key] + add
		var side := 1.0 if key.ends_with(".R") else (-1.0 if key.ends_with(".L") else 0.0)
		var z := a.y * side if side != 0.0 else a.y
		var inv: Basis = ref_inv[i]
		var q: Quaternion = ref_local[i]
		var qy := Quaternion((inv * Vector3.UP).normalized(), a.z)
		var qx := Quaternion((inv * Vector3.LEFT).normalized(), a.x)
		var qz := Quaternion((inv * Vector3.FORWARD).normalized(), z)
		var target := q * qy * qx * qz
		skel.set_bone_pose_rotation(i, skel.get_bone_pose_rotation(i).slerp(target, w))

func _apply() -> void:
	for i in ref_local:                              # bones the procedural pose does not drive sit in the reference pose
		if not idx.values().has(i):
			skel.set_bone_pose_rotation(i, ref_local[i])
	for key in idx:
		var i: int = idx[key]
		var a: Vector3 = cur.get(key, Vector3.ZERO)
		var side := 0.0
		if key.ends_with(".R"):
			side = 1.0
		elif key.ends_with(".L"):
			side = -1.0
		var z := a.y * side if side != 0.0 else a.y
		var inv: Basis = ref_inv[i]
		var q: Quaternion = ref_local[i]
		var qy := Quaternion((inv * Vector3.UP).normalized(), a.z)
		# the skeleton faces +Z (see setup): the character's right is skeleton -X and its back is skeleton -Z
		var qx := Quaternion((inv * Vector3.LEFT).normalized(), a.x)
		var qz := Quaternion((inv * Vector3.FORWARD).normalized(), z)
		skel.set_bone_pose_rotation(i, q * qy * qx * qz)
	if idx.has("hips"):
		skel.set_bone_pose_position(idx["hips"], hips_rest + Vector3(0, hips_y, 0))
