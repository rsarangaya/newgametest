extends "res://scripts/standee.gd"
# The escort's client (M4.5b, escort.gd): a townsperson with hit points, a name plate and a small HP bar. It offers the monsters the same interface the Tamer's
# partner does (`take_hit(dmg, crit, from, type, push)`, `on_attacked(m)`, `stats`, `is_alive()`), so an ambusher (monster.gd `prey`) can hit it, and nothing else
# can: it is not in "monsters" or "allies", so the player's blows, arrows, spells, lock-on and the partner never reach it. No defence (all stats 0, no resists).

const Stats := preload("res://scripts/stats.gd")
const FX := preload("res://scripts/fx.gd")

signal hurt                              # its HP changed (the tracker line and the bar follow)

var stats
var fallen := false
var safe := false                        # it has arrived: nothing hurts it any more
var attacker: Node3D = null
var plate: Label3D
var bar: Node3D
var bar_fg: MeshInstance3D
const BAR_W := 1.0

# `d` is the escort objective (name, who, model, hp); `at` where it stands
func make(d: Dictionary, at: Vector3, look: Vector3) -> void:
	setup(str(d.model), at, look, 0.93)
	title = str(d.name)
	stats = Stats.new(1, {"STR": 0, "VIT": 0, "AGI": 0, "DEX": 0, "INT": 0, "MND": 0, "LUK": 0})
	stats.gear_hp = float(int(d.hp)) - (60.0 + 8.0)                    # max_hp = 60 + VIT * 12 + level * 8 + gear_hp
	stats.full()
	say.position.y = 2.95
	plate = Label3D.new()
	plate.text = "%s the %s" % [str(d.name), str(d.who).capitalize()]
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.no_depth_test = true
	plate.fixed_size = true
	plate.pixel_size = 0.0009
	plate.font_size = 40
	plate.outline_size = 10
	plate.outline_modulate = Color(0.03, 0.06, 0.1)
	plate.modulate = Color(0.75, 0.92, 1.0)
	plate.render_priority = 15
	plate.visibility_range_end = 60.0
	plate.position = Vector3(0.0, 2.5, 0.0)
	plate.add_to_group("plate")
	add_child(plate)
	bar = Node3D.new()
	bar.add_to_group("bars")                              # the bar, not the client: nothing may target it by group
	bar.position = Vector3(0.0, 2.25, 0.0)
	add_child(bar)
	for i in 3:                                                         # back, chip-less: back, red-ish green fill
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(BAR_W + (0.04 if i == 0 else 0.0), 0.1 + (0.03 if i == 0 else 0.0))
		q.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.render_priority = 10 + i
		mat.albedo_color = [Color(0.06, 0.08, 0.12), Color(0.35, 0.1, 0.1), Color(0.35, 0.85, 0.5)][i]
		q.position.z = i * 0.002
		q.material_override = mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.add_child(q)
		if i == 2:
			bar_fg = q
	_bar_set()

func bar_rect(cam: Camera3D) -> Rect2:
	var k := Screen.factor(cam) / maxf(Screen.depth(cam, bar.global_position), 0.05)
	return Screen.world_rect(cam, bar.global_position, Vector2(BAR_W + 0.04, 0.13) * k)

func hp() -> int:
	return int(ceil(stats.hp))

func hp_max() -> int:
	return int(stats.max_hp())

func is_alive() -> bool:
	return not fallen and not safe

func alive() -> bool:
	return is_alive()

func on_attacked(m: Node3D) -> void:
	attacker = m

func take_hit(dmg: float, _crit: bool, _from: Vector3, _type := "blunt", _push := 3.5, _lift := 0.0) -> void:
	if fallen or safe:
		return
	stats.hp = maxf(stats.hp - dmg, 0.0)
	FX.popup(get_parent(), global_position + Vector3.UP * 2.3, str(int(dmg)), Color(1.0, 0.35, 0.3), 1.0)
	_bar_set()
	if stats.hp <= 0.0:
		fallen = true
		velocity = Vector3.ZERO
		act("death")
	else:
		act("hit")
	hurt.emit()

# the bar's fill follows the HP (it drains from the right)
func _bar_set() -> void:
	var f := clampf(stats.hp / maxf(stats.max_hp(), 1.0), 0.0, 1.0)
	bar_fg.scale.x = maxf(f, 0.001)
	bar_fg.position.x = -(1.0 - f) * BAR_W * 0.5
	bar_fg.material_override.albedo_color = Color(0.35, 0.85, 0.5) if f > 0.4 else Color(0.9, 0.7, 0.25) if f > 0.2 else Color(0.9, 0.3, 0.25)

func _process(dt: float) -> void:
	super._process(dt)
	var cam := get_viewport().get_camera_3d()
	if cam != null and bar != null:
		var near := cam.global_position.distance_to(global_position) < 60.0
		bar.visible = near and not fallen
		if near:
			bar.global_basis = cam.global_basis                          # faces the screen
