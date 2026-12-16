extends CharacterBody3D
# A monster: a solid capsule on the characters layer with RPG stats and a simple AI: wander near home, notice the player, chase,
# attack with a telegraphed wind-up, stagger when hit (big monsters shrug it off), die, drop XP and money. Models are Quaternius
# CC0 packs converted by tools/blender/convert_fbx.py; clips are found by keyword so any of those models works. The goblin is our own
# model (tools/blender/make_goblin.py) on the townsfolk's humanoid rig: it plays the humanoid clips of assets/anim ("rig" kinds, see
# _rig_clips) with a hunched posture laid over them every frame (in _process).

const Stats := preload("res://scripts/stats.gd")
const FX := preload("res://scripts/fx.gd")
const Character := preload("res://scripts/character.gd")
const UAL := preload("res://assets/anim/ual_standard.glb")
const UAL2 := preload("res://assets/anim/ual2_standard.glb")

# kind -> model, height (m; "model_h" if the model is taller than it stands), level, stats, walk/run speed, sight, attack range, attack power, xp, money, resistances, extras
const KINDS := {
	"slime": {"model": "slime", "h": 0.75, "lv": 1, "st": {"STR": 4, "VIT": 2}, "walk": 1.2, "run": 2.6, "sight": 7.0, "range": 1.3, "mult": 1.0,
		"xp": 12, "money": 3, "res": {"blunt": 0.5, "slash": -0.15, "fire": -0.3}, "shy": true, "hue": 0.57, "jelly": true},
	"wolf": {"model": "wolf", "h": 0.95, "lv": 3, "st": {"STR": 7, "VIT": 4, "AGI": 10}, "walk": 1.8, "run": 7.0, "sight": 16.0, "range": 1.7, "mult": 1.0,
		"xp": 26, "money": 0, "res": {"ice": 0.3, "fire": -0.3}, "lunge": true, "color": Color(0.46, 0.43, 0.47), "turn": -PI * 0.5},
	"goblin": {"model": "goblin", "h": 1.0, "model_h": 1.3, "lv": 4, "st": {"STR": 8, "VIT": 6, "DEX": 8}, "walk": 1.6, "run": 4.6, "sight": 14.0, "range": 1.5, "mult": 1.1,
		"xp": 34, "money": 9, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.3, "hunch": 1.0,
		"weapons": ["Goblin_Club", "Goblin_Knife"], "atk_speed": 1.0,                  # Sword_Attack lands its blow 0.40 s in, the strike moment below (45% of 0.9 s)
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"skeleton": {"model": "skeleton", "h": 1.8, "lv": 5, "st": {"STR": 10, "VIT": 6}, "walk": 1.4, "run": 3.8, "sight": 13.0, "range": 1.8, "mult": 1.2,
		"xp": 44, "money": 6, "res": {"pierce": 0.4, "slash": 0.15, "blunt": -0.4, "light": -0.5, "dark": 0.5}},
	"bat": {"model": "bat", "h": 0.55, "lv": 2, "st": {"STR": 5, "VIT": 2, "AGI": 12}, "walk": 2.5, "run": 5.0, "sight": 12.0, "range": 1.4, "mult": 0.8,
		"xp": 16, "money": 1, "res": {"wind": -0.4, "earth": 0.5}, "fly": 2.2},
	"yeti": {"model": "yeti", "h": 4.4, "lv": 10, "st": {"STR": 22, "VIT": 30}, "walk": 1.5, "run": 4.2, "sight": 22.0, "range": 3.4, "mult": 1.7,
		"xp": 420, "money": 140, "res": {"ice": 0.8, "fire": -0.5}, "big": true},
}

var kind := ""
var spec: Dictionary
var stats
var player
var home := Vector3.ZERO
var state := "wander"
var target := Vector3.ZERO
var wait := 0.0
var atk_cd := 0.0
var atk_t := -1.0
var atk_hit := false
var stagger := 0.0
var burn_t := 0.0                  # burning: damage every half second (Fire Bolt)
var burn_dps := 0.0
var burn_tick := 0.0
var slow_t := 0.0                  # chilled: moves at 45% (Ice Lance)
var slow_tick := 0.0
var blind_t := 0.0                 # in smoke (Smoke Bomb): cannot see the player, so no chasing or attacking
var dead_t := -1.0
var yaw := 0.0
var aggro := false
var model: Node3D
var ap: AnimationPlayer
var clips := {}
var bar: Node3D
var bar_fg: MeshInstance3D
var bar_chip: MeshInstance3D      # the light "damage taken" part that trails the red bar down
var bar_w := 0.9
var chip := 1.0
var chip_wait := 0.0
var bar_t := 0.0
var lunge := 0.0
var pivot: Node3D
var bite_tw: Tween
var jelly_t := 0.0                  # the slime's hop cycle
var radius := 0.3
var rng := RandomNumberGenerator.new()
var skel: Skeleton3D                   # rigged kinds (the goblin): the skeleton the hunch is laid over
var hunch_w := 1.0                     # 0..1: how much of the hunch is applied (faded out in death)
var hunch_idx: Array = []              # [bone index, pitch (rad, forward +)] parents first
var hips_i := -1
var hips_rest := Vector3.ZERO
var leg_drop := 0.0                    # how far the bent knees lower the hips (metres, skeleton space)

# the humanoid clips each rigged kind uses, built once per kind against its own skeleton (the pack's posture corrected for it)
static var rig_libs := {}

func setup(k: String, at: Vector3, seed: int) -> void:
	kind = k
	spec = KINDS[k]
	rng.seed = seed
	stats = Stats.new(spec.lv, spec.st)
	for t in spec.get("res", {}):
		stats.resist[t] = spec.res[t]
	home = at
	position = at
	add_to_group("monsters")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	pivot = Node3D.new()                                   # the procedural bite (kinds without an attack clip) tips this
	add_child(pivot)
	model = _jelly() if spec.has("jelly") else (load("res://assets/monsters/" + spec.model + ".glb") as PackedScene).instantiate()
	pivot.add_child(model)
	model.rotation.y = float(spec.get("turn", 0.0))       # models that face +X (the wolf) turned to face +Z like the rest
	var vary := 1.0
	if spec.has("rig"):
		vary = 1.0 + rng.randf_range(-0.08, 0.08)           # each goblin a little taller or shorter
		size_var = vary
		_rig(model)
	var aabb := _aabb(model)
	var s: float = float(spec.get("model_h", spec.h)) / maxf(aabb.size.y, 0.01) * vary     # "model_h": the standing height of a model that hunches (h is how tall it stands in play: aim, bar, capsule)
	model.scale = Vector3.ONE * s
	base_scale = model.scale
	# hit flash: an additive overlay on every mesh of the model, faded out after each hit
	flash_mat = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.albedo_color = Color(1, 1, 1, 0)
	flash_meshes = model.find_children("*", "GeometryInstance3D", true, false)    # the overlay goes on only while flashing (it costs a draw per mesh)
	model.position.y = -aabb.position.y * s
	# the body is as wide as the model (long wolves, the round yeti), so nothing walks through its silhouette
	radius = float(spec.r) if spec.has("r") else clampf(maxf(aabb.size.x, aabb.size.z) * s * 0.42, 0.25, 2.0)   # (a T-posed model is as wide as its arms: those give "r")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(spec.h if not spec.has("fly") else spec.h * 0.8, radius * 2.0)
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	ap = model.find_child("AnimationPlayer", true, false)
	if ap:
		var names := ap.get_animation_list()
		var roles := {"idle": ["Idle", "Flying"], "walk": ["Walk", "Flying", "Running"], "run": ["Run", "Running", "Walk", "Flying"],
				"attack": ["Attack", "Bite_Front", "Punch", "Headbutt"], "hit": ["Hit"], "death": ["Death"]}
		if spec.has("clips"):
			clips = spec.clips.duplicate()
			roles = {}
		for role in roles:
			for key in roles[role]:
				var found := ""
				for n in names:
					if str(n).contains(key):
						found = n
						break
				if found != "":
					clips[role] = found
					break
		for n in names:
			var a := ap.get_animation(n)
			if str(n).contains("Death") or str(n).contains("Attack") or str(n).contains("Bite") or str(n).contains("Hit"):
				a.loop_mode = Animation.LOOP_NONE
			else:
				a.loop_mode = Animation.LOOP_LINEAR
	if not spec.has("jelly"):
		_toon(model)
	set_process(spec.has("rig"))
	_make_bar()
	_anim("idle")
	target = _wander_point()

# a rigged kind (the goblin): keep one of its two meshes (the same goblin with a club, or with a knife), give it the humanoid clips, and work out its hunch
func _rig(m: Node3D) -> void:
	var keep := str(spec.weapons[0 if rng.randf() < 0.6 else 1])       # a club most of the time, else the rusty knife
	for w in spec.weapons:
		if w != keep:
			var mi := m.find_child(w, true, false)
			if mi:
				mi.get_parent().remove_child(mi)
				mi.queue_free()
	skel = m.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if skel == null:
		return
	if not rig_libs.has(kind):
		rig_libs[kind] = _rig_clips(skel, spec.clips.values())
	var a := AnimationPlayer.new()
	a.name = "AnimationPlayer"
	m.add_child(a)
	a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced in _process, then the hunch is laid over it
	a.add_animation_library("", rig_libs[kind])
	# skin shade (the vertex alpha marks skin; clothes keep their colour)
	var tints := [Vector3(1, 1, 1), Vector3(0.84, 0.95, 0.80), Vector3(1.14, 1.08, 0.82), Vector3(0.74, 0.88, 0.80), Vector3(1.06, 0.95, 1.10)]
	skin_tint = tints[rng.randi() % tints.size()]
	# the hunch: bent spine, head pushed forward (the head is turned back to look ahead), bent knees; the hips drop to keep the feet down
	for e in [["Spine", 0.17], ["Chest", 0.20], ["UpperChest", 0.18], ["Neck", 0.12], ["Head", -0.42],
			["LeftUpperLeg", 0.42], ["RightUpperLeg", 0.42], ["LeftLowerLeg", -0.74], ["RightLowerLeg", -0.74], ["LeftFoot", 0.32], ["RightFoot", 0.32]]:
		var bi := skel.find_bone(e[0])
		if bi >= 0:
			hunch_idx.append([bi, float(e[1])])
	hunch_idx.sort_custom(func(x, y): return x[0] < y[0])
	hips_i = skel.find_bone("Hips")
	hips_rest = skel.get_bone_rest(hips_i).origin
	var l1 := skel.get_bone_rest(skel.find_bone("LeftLowerLeg")).origin.length()
	var l2 := skel.get_bone_rest(skel.find_bone("LeftFoot")).origin.length()
	leg_drop = (l1 + l2) - (l1 * cos(0.42) + l2 * cos(0.42 - 0.74))
	leg_drop = maxf(leg_drop, 0.0)

var skin_tint := Vector3.ONE
var size_var := 1.0                    # this goblin's size relative to the kind's height

# the clips a rigged kind needs, from the humanoid packs, copied (the packs are shared) and corrected for this skeleton's posture
static func _rig_clips(tsk: Skeleton3D, want: Array) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for scene in [UAL, UAL2]:
		var src: Node = scene.instantiate()
		var sap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var orig: AnimationLibrary = sap.get_animation_library("")
		var part := AnimationLibrary.new()
		for an in orig.get_animation_list():
			if not want.has(an) or lib.has_animation(an):
				continue
			var a: Animation = orig.get_animation(an).duplicate(true)
			for ti in range(a.get_track_count() - 1, -1, -1):       # no root motion: the movement code moves us
				if str(a.track_get_path(ti)).ends_with(":Root"):
					a.remove_track(ti)
			part.add_animation(an, a)
		Character._posture_fix(part, src.find_child("GeneralSkeleton", true, false), tsk)
		for an in part.get_animation_list():
			lib.add_animation(an, part.get_animation(an))
		src.free()
	return lib

# every frame: advance the clip, then lay the hunch over it (a rotation about the skeleton's side axis on each bone, in skeleton space)
func _process(dt: float) -> void:
	if ap == null or not ap.active or skel == null:
		return
	for h in hunch_idx:                                         # back to rest first, so a clip without a track for a bone can't pile the hunch up
		skel.set_bone_pose_rotation(h[0], skel.get_bone_rest(h[0]).basis.get_rotation_quaternion())
	skel.set_bone_pose_position(hips_i, hips_rest)
	ap.advance(dt)
	hunch_w = move_toward(hunch_w, 1.0 if alive() else 0.0, dt * 4.0)
	var k := float(spec.get("hunch", 1.0)) * hunch_w
	if k <= 0.001:
		return
	for h in hunch_idx:
		var bi: int = h[0]
		var par := skel.get_bone_parent(bi)
		var g := skel.get_bone_global_pose(bi).basis
		var fixed := Basis(Vector3.RIGHT, float(h[1]) * k) * g
		var local := skel.get_bone_global_pose(par).basis.inverse() * fixed
		skel.set_bone_pose_rotation(bi, local.get_rotation_quaternion())
	skel.set_bone_pose_position(hips_i, skel.get_bone_pose_position(hips_i) - Vector3(0, leg_drop * k, 0))

# a slime: a translucent, wobbling jelly dome (shaders/jelly.gdshader) with a couple of bubbles inside; no face, no horns
const JELLY := preload("res://shaders/jelly.gdshader")
func _jelly() -> Node3D:
	var root := Node3D.new()
	var col := Color.from_hsv(fposmod(float(spec.get("hue", 0.4)) + rng.randf_range(-0.1, 0.1), 1.0), 0.6, 1.0)
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 0.95
	sm.radial_segments = 24
	sm.rings = 14
	body.mesh = sm
	var m := ShaderMaterial.new()
	m.shader = JELLY
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("phase", rng.randf() * TAU)
	body.material_override = m
	body.position.y = 0.22
	root.add_child(body)
	var bm := StandardMaterial3D.new()                      # bubbles floating inside
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_color = Color(1, 1, 1, 0.35)
	for i in 3:
		var b := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = rng.randf_range(0.04, 0.08)
		bs.height = bs.radius * 2.0
		bs.radial_segments = 8
		bs.rings = 4
		b.mesh = bs
		b.material_override = bm
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.position = Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.1, 0.45), rng.randf_range(-0.22, 0.22))
		root.add_child(b)
	return root

func _aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		var t: Transform3D = (mi as Node3D).transform
		var p: Node = mi.get_parent()
		while p and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		b = t * b
		box = b if first else box.merge(b)
		first = false
	return box

func _toon(n: Node) -> void:
	const Toon := preload("res://scripts/toon.gd")
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			if spec.has("vcol"):                       # colours painted in the vertices; a few shared materials differing in skin shade
				m.set_surface_override_material(s, Toon.mat(Color.WHITE, false, {"use_vcol": true, "vcol_tint": skin_tint, "width": 1.6, "rim": 0.4}))
				continue
			var src = m.mesh.surface_get_material(s)
			var col: Color = src.albedo_color if src is StandardMaterial3D else Color(0.7, 0.7, 0.7)
			var tex: Texture2D = src.albedo_texture if src is StandardMaterial3D else null
			if spec.has("hue") and col.s > 0.25:          # recolour (e.g. blue slimes that stand out from the grass)
				col = Color.from_hsv(spec.hue, maxf(col.s, 0.55), col.v)
			if spec.has("color") and tex == null:          # models with no texture or colour of their own (the wolf)
				col = spec.color
			var mat := Toon.mat(col, false, {"width": 1.6, "rim": 0.4})
			if tex:
				mat = mat.duplicate()
				mat.set_shader_parameter("use_tex", true)
				mat.set_shader_parameter("albedo_tex", tex)
			m.set_surface_override_material(s, mat)
		m.visibility_range_end = 80.0 + spec.h * 15.0         # not drawn when far away (bosses stay visible longer)
		m.visibility_range_end_margin = 5.0

func _make_bar() -> void:
	bar = Node3D.new()
	bar.position.y = spec.h + 0.35
	add_child(bar)
	bar_w = 0.9 if spec.get("big", false) == false else 2.0
	for i in 3:                                   # back, chip, red; the bar node is turned to face the camera every frame
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(bar_w + (0.04 if i == 0 else 0.0), 0.09 + (0.03 if i == 0 else 0.0))
		q.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.render_priority = 10 + i
		mat.albedo_color = [Color(0.1, 0.05, 0.08), Color(1.0, 0.85, 0.6), Color(0.85, 0.15, 0.15)][i]
		q.position.z = i * 0.002
		q.material_override = mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.add_child(q)
		if i == 1:
			bar_chip = q
		if i == 2:
			bar_fg = q
	bar.visible = false

func _anim(role: String, speed := 1.0, restart := false) -> void:
	if ap == null or not clips.has(role):
		return
	var c: String = clips[role]
	if restart or ap.current_animation != c:
		ap.play(c, 0.15)
		if restart:
			ap.seek(0.0, true)
	ap.speed_scale = speed

# an attack for models without the clip (the wolf): rear back, then snap forward at the strike (45% of the swing) and settle
func _bite() -> void:
	var dur := 0.9 if not spec.get("big", false) else 1.4
	if bite_tw:
		bite_tw.kill()
	_anim("run", 2.2, true)                                 # legs scrabbling
	bite_tw = pivot.create_tween()
	bite_tw.tween_property(pivot, "rotation:x", -0.32, dur * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bite_tw.parallel().tween_property(pivot, "position:z", -0.15, dur * 0.35)
	bite_tw.tween_property(pivot, "rotation:x", 0.22, dur * 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bite_tw.parallel().tween_property(pivot, "position:z", 0.45, dur * 0.12)
	bite_tw.tween_property(pivot, "rotation:x", 0.0, dur * 0.4).set_trans(Tween.TRANS_SINE)
	bite_tw.parallel().tween_property(pivot, "position:z", 0.0, dur * 0.4)

func _wander_point() -> Vector3:
	var a := rng.randf() * TAU
	return home + Vector3(cos(a), 0, sin(a)) * rng.randf_range(2.0, 9.0)

func alive() -> bool:
	return dead_t < 0.0

# `push`: knockback (m/s) away from `from`; `lift`: launch speed upwards (juggles). Big monsters barely move.
func take_hit(dmg: float, crit: bool, from: Vector3, type := "slash", push := 3.5, lift := 0.0) -> void:
	if not alive():
		return
	stats.hp -= dmg
	_squash(1.0 + clampf(dmg / maxf(stats.max_hp(), 1.0), 0.08, 0.3))
	var rs: float = float(stats.resist.get(type, 0.0))     # the element told: a weakness or a resistance
	if rs <= -0.25:
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.6), "WEAK!", Color(1.0, 0.6, 0.2), 1.1)
	elif rs >= 0.3:
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.6), "resist", Color(0.7, 0.7, 0.75), 0.9)
	_flash(Color(1.0, 0.8, 0.3) if crit else Color(1.0, 1.0, 1.0), 0.85 if crit else 0.7)
	var away := (global_position - from)
	away.y = 0
	var heavy: bool = spec.get("big", false)
	FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.2), str(int(dmg)) + ("!" if crit else ""), Color(1.0, 0.85, 0.2) if crit else Color.WHITE, 1.3 if crit else 1.0)
	bar_t = 6.0
	aggro = true
	state = "chase"
	if stats.hp <= 0.0:
		velocity += away.normalized() * push * (0.2 if heavy else 1.4) + Vector3.UP * (lift + 2.0 if not heavy else 0.0)   # sent flying
		_die()
		return
	if not heavy:
		stagger = 0.35 + push * 0.04 + lift * 0.08
		atk_t = -1.0
		velocity += away.normalized() * push
		if lift > 0.0 and not spec.has("fly"):
			velocity.y = lift
		_anim("hit", 1.4, true)
	elif push > 6.0:                                       # big ones flinch only at heavy blows
		velocity += away.normalized() * push * 0.15
		_anim("hit", 1.2, true)

var flash_mat: StandardMaterial3D
var flash_meshes: Array = []
var flash_tw: Tween
# light the whole body up for a moment (white, gold on a crit, blue when parried)
func _flash(col: Color, strength: float) -> void:
	if flash_mat == null:
		return
	if flash_tw:
		flash_tw.kill()
	flash_mat.albedo_color = Color(col.r, col.g, col.b, strength)
	for gi in flash_meshes:
		(gi as GeometryInstance3D).material_overlay = flash_mat
	flash_tw = create_tween()
	flash_tw.tween_property(flash_mat, "albedo_color:a", 0.0, 0.22).set_delay(0.04)
	flash_tw.tween_callback(func():
		for gi in flash_meshes:
			if is_instance_valid(gi):
				(gi as GeometryInstance3D).material_overlay = null)

# burning or chilled for a while (power: burn damage per second)
func status(kind: String, secs: float, power := 0.0) -> void:
	if not alive():
		return
	if kind == "burn":
		burn_t = maxf(burn_t, secs)
		burn_dps = maxf(burn_dps, power)
	elif kind == "slow":
		slow_t = maxf(slow_t, secs)
		slow_tick = 0.0
	elif kind == "blind":
		if blind_t <= 0.0 and state == "chase":
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.35), "?", Color(0.8, 0.8, 0.85), 1.2)
		blind_t = maxf(blind_t, secs)
		atk_t = -1.0
		if state == "chase":
			state = "wander"
			aggro = false
			wait = 1.0

# a parried attack: knocked off balance for a while
func parried(from: Vector3) -> void:
	if not alive():
		return
	atk_t = -1.0
	stagger = 1.3 if not spec.get("big", false) else 0.7
	var away := global_position - from
	away.y = 0
	velocity += away.normalized() * (5.0 if not spec.get("big", false) else 1.5)
	_flash(Color(0.5, 0.75, 1.0), 0.8)
	_squash(1.2)
	_anim("hit", 1.0, true)

var base_scale := Vector3.ONE
var squash_tw: Tween
# a quick swell on impact (reads as a hit flash without touching the materials)
func _squash(k: float) -> void:
	if model == null:
		return
	if squash_tw:
		squash_tw.kill()
	model.scale = base_scale * Vector3(k, 1.0 / k, k)
	squash_tw = model.create_tween()
	squash_tw.tween_property(model, "scale", base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _die() -> void:
	dead_t = 0.0
	stats.hp = 0.0
	collision_layer = 0
	collision_mask = 1
	bar.visible = false
	_anim("death", 1.0, true)
	if player and player.has_method("gain_xp"):
		player.gain_xp(spec.xp, spec.money, global_position + Vector3.UP * spec.h)
	var loot = player.get("loot") if player else null          # what it carried lies on the ground (loot.gd)
	if loot != null:
		loot.drop(kind, global_position, int(stats.level), rng)

const FAR_LOD := 45.0                    # beyond this a wandering monster steps every third physics tick (see _physics_process)
var far_dt := 0.0
var far_n := 0
var far_step := false

func _physics_process(dt: float) -> void:
	if not alive():
		dead_t += dt
		if spec.has("jelly"):                            # a slime melts into a puddle
			pivot.scale = pivot.scale.lerp(Vector3(1.6, 0.12, 1.6), 1.0 - exp(-dt * 4.0))
			pivot.position.y = 0.0
		elif not clips.has("death"):                     # no death clip: tip over
			model.rotation.z = lerpf(model.rotation.z, PI * 0.5, 1.0 - exp(-dt * 6.0))
		velocity.y = velocity.y - 19.0 * dt if not is_on_floor() or velocity.y > 0.0 else 0.0   # keeps the blow's momentum, then settles
		var damp := exp(-dt * (2.0 if not is_on_floor() else 7.0))
		velocity.x *= damp
		velocity.z *= damp
		move_and_slide()
		if dead_t > 4.0:
			model.position.y -= dt * 0.6
		if dead_t > 6.0:
			queue_free()
		return
	# far from the player and only wandering: one step in three, with the time of all three (at this range the motion is a pixel or two;
	# each step is a collision sweep over the ground). Anything that touches the monster (a hit, burn, chill, a chase) makes it step normally.
	far_step = false
	if state == "wander" and player != null and stagger <= 0.0 and atk_t < 0.0 and burn_t <= 0.0 and slow_t <= 0.0 and not aggro:
		if global_position.distance_squared_to(player.global_position) > FAR_LOD * FAR_LOD and is_on_floor():
			far_dt += dt
			far_n += 1
			if far_n % 3 != 0:
				return
			dt = far_dt
			far_dt = 0.0
			far_step = true
		else:
			far_dt = 0.0
	else:
		far_dt = 0.0
	atk_cd -= dt
	stagger -= dt
	if burn_t > 0.0:
		burn_t -= dt
		burn_tick -= dt
		if burn_tick <= 0.0:
			burn_tick = 0.5
			var bd := maxf(1.0, round(burn_dps * 0.5))
			stats.hp -= bd
			bar_t = 6.0
			_flash(Color(1.0, 0.5, 0.15), 0.6)
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.1), str(int(bd)), Color(1.0, 0.55, 0.2), 0.8)
			FX.burst(get_parent(), global_position + Vector3.UP * spec.h * 0.5, Color(1.0, 0.45, 0.1), 8, 2.0)
			if stats.hp <= 0.0:
				_die()
				return
	if slow_t > 0.0:
		slow_t -= dt
		slow_tick -= dt
		if slow_tick <= 0.0:
			slow_tick = 0.45
			_flash(Color(0.45, 0.75, 1.0), 0.45)
	blind_t -= dt
	bar_t -= dt
	var pp: Vector3 = player.global_position if player else global_position + Vector3(999, 0, 0)
	var to_p := pp - global_position
	to_p.y = 0
	var dist := to_p.length()
	if dist > 90.0 and state == "wander" and is_on_floor():     # far from the player: sleep (saves physics and animation)
		if ap:
			ap.active = false
		return
	if ap and not ap.active:
		ap.active = true
	var player_ok: bool = player != null and player.is_alive()
	var want := Vector3.ZERO
	var speed: float = spec.walk
	# notice the player (shy monsters only when close or when hit)
	if state != "chase" and player_ok and blind_t <= 0.0 and dist < (spec.sight * (0.45 if spec.get("shy", false) and not aggro else 1.0)):
		state = "chase"
	if state == "chase":
		if not player_ok or dist > spec.sight * 2.0 or global_position.distance_to(home) > 40.0:
			state = "return"
			aggro = false
		elif atk_t >= 0.0:
			pass
		elif dist <= spec.range and atk_cd <= 0.0 and stagger <= 0.0:
			atk_t = 0.0
			atk_hit = false
			atk_cd = 1.4 + rng.randf() * 0.8
			if clips.has("attack"):
				_anim("attack", float(spec.get("atk_speed", 1.0)), true)
			else:
				_bite()
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.35), "!", Color(1.0, 0.3, 0.2), 1.4)   # the tell: block or dodge now
			if spec.get("lunge", false):
				lunge = 0.25
		elif dist > spec.range * 0.8:
			want = to_p.normalized()
			speed = spec.run
	elif state == "return":
		var th := home - global_position
		th.y = 0
		if th.length() < 2.0:
			state = "wander"
			stats.hp = stats.max_hp()
		else:
			want = th.normalized()
			speed = spec.run * 0.7
	else:
		var tw := target - global_position
		tw.y = 0
		if wait > 0.0:
			wait -= dt
		elif tw.length() < 0.8:
			wait = rng.randf_range(1.5, 5.0)
			target = _wander_point()
		else:
			want = tw.normalized()
	# attacking: wind-up, strike at 45%, recover
	if atk_t >= 0.0:
		atk_t += dt
		if to_p.length() > 0.1:
			yaw = lerp_angle(yaw, atan2(to_p.x, to_p.z), 1.0 - exp(-dt * 8.0))
		if lunge > 0.0:
			lunge -= dt
			want = to_p.normalized() * 2.2
			speed = spec.run
		var dur := 0.9 if not spec.get("big", false) else 1.4
		if not atk_hit and atk_t > dur * 0.45:
			atk_hit = true
			if player_ok and dist < spec.range * 1.3:
				var r: Array = Stats.roll(stats, player.stats, spec.mult, "blunt")
				player.take_hit(r[0], r[1], global_position, self)
		if atk_t > dur:
			atk_t = -1.0
	if stagger > 0.0:
		want = Vector3.ZERO
	var grip := 8.0 if stagger <= 0.0 else 2.5                # staggered: the knockback slides them further
	if not is_on_floor() and not spec.has("fly"):
		grip = 0.5                                             # launched: carried by the blow
	var h := Vector3(velocity.x, 0, velocity.z).lerp(want * speed * (0.45 if slow_t > 0.0 else 1.0), 1.0 - exp(-dt * grip))
	velocity.x = h.x
	velocity.z = h.z
	if spec.has("fly"):
		var gy := home.y + float(spec.fly) + (0.0 if state != "chase" else -0.8)
		velocity.y = (gy - global_position.y) * 2.0
	else:
		velocity.y = -1.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - 19.0 * dt
	if far_step:                                             # move_and_slide covers one physics tick: stretch the velocity over the three
		var k := dt / get_physics_process_delta_time()
		velocity *= k
		move_and_slide()
		velocity /= k
	else:
		move_and_slide()
	if h.length() > 0.3 and atk_t < 0.0:
		yaw = lerp_angle(yaw, atan2(h.x, h.z), 1.0 - exp(-dt * 10.0))
	rotation.y = yaw
	if spec.has("jelly"):                                # hop along with squash and stretch; breathe when still
		var hsp := Vector2(velocity.x, velocity.z).length()
		jelly_t += dt * (2.2 + hsp * 3.2)
		var sq := 0.0
		if hsp > 0.3 and stagger <= 0.0:
			var hop := absf(sin(jelly_t))
			pivot.position.y = hop * 0.16
			sq = (hop - 0.45) * 0.25                         # stretched in the air, squashed as it lands
		else:
			pivot.position.y = lerpf(pivot.position.y, 0.0, 1.0 - exp(-dt * 10.0))
			sq = sin(jelly_t * 0.9) * 0.05
		pivot.scale = Vector3(1.0 - sq * 0.6, 1.0 + sq, 1.0 - sq * 0.6)
	if atk_t < 0.0 and stagger <= 0.0:
		var hs := h.length()
		if hs > spec.walk * 1.4:
			_anim("run", hs / spec.run * 1.2)
		elif hs > 0.3:
			_anim("walk", hs / spec.walk)
		else:
			_anim("idle")
	var vcam := get_viewport().get_camera_3d()
	bar.visible = (bar_t > 0.0 or (player and player.lock_target == self)) and (vcam == null or vcam.global_position.distance_to(bar.global_position) > 2.0)   # not in your face when knocked at the camera
	if bar.visible:
		var f := clampf(stats.hp / stats.max_hp(), 0.0, 1.0)
		if vcam:
			bar.global_basis = vcam.global_basis           # face the screen (a billboard material would ignore the scaling below)
		bar_fg.scale.x = maxf(f, 0.001)
		bar_fg.position.x = -(1.0 - f) * bar_w * 0.5     # drains from the right
		if chip < f:
			chip = f
		if chip > f:
			chip_wait -= dt
			if chip_wait <= 0.0:
				chip = move_toward(chip, f, dt * 0.8)
		else:
			chip_wait = 0.45
		bar_chip.scale.x = maxf(chip, 0.001)
		bar_chip.position.x = -(1.0 - chip) * bar_w * 0.5
