extends SceneTree
# Windowed: writes what every class does with its starter weapons (kind, models, attack, defence, HP, crit, proficiency, damage rolls with a
# fixed seed) to a text file, one line per class. Run it in a copy of git HEAD and in the working tree and compare the files: with
# starter gear on, they must be the same (equipment slots must not change a class's damage).
# Run: godot --path godot -s res://tests/dmgdump.gd -- <out file>
const Stats := preload("res://scripts/stats.gd")
const Classes := preload("res://scripts/classes.gd")
var out := "user://dmgdump.txt"
var main: Node

func _initialize() -> void:
	Engine.set_meta("no_capture", true)
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	DisplayServer.window_set_size(Vector2i(640, 360))
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	_run()

func _run() -> void:
	await create_timer(5.0, true, false, true).timeout
	var p = main.player
	var ids: Array = ["wanderer"]
	for id in Classes.BASE:
		if id != "wanderer":
			ids.append(id)
	for id in Classes.MASTERS:
		ids.append(id)
	var lines: PackedStringArray = []
	var foe = Stats.new(5, {"STR": 10, "VIT": 6})
	for id in ids:
		if p.get("eq") != null:                                   # the working tree: start each class from empty hands, an empty bag
			p.eq.clear()
			p.inv.clear()
		p.stats.base = {"STR": 9, "VIT": 7, "AGI": 6, "DEX": 8, "INT": 7, "MND": 6, "LUK": 5}
		p.stats.level = 7
		p.stats.set_class("wanderer")
		p.stats.weapon_kind = ""
		p.equip_class()
		p.stats.set_class(id)
		p.equip_class()
		p.stats.atk_buff = 1.0
		p.stats.full()
		var st = p.stats
		var rolls := []
		seed(1234)
		for mult in [1.0, 2.6]:
			for t in ["slash", "pierce", "blunt", "fire", "light"]:
				var r: Array = Stats.roll(st, foe, mult, t)
				rolls.append("%d%s" % [int(r[0]), "!" if r[1] else ""])
		lines.append("%s kind=%s wmodel=%s omodel=%s patk=%.3f matk=%.3f pdef=%.3f mdef=%.3f hp=%.3f mp=%.3f sp=%.3f crit=%.4f prof=%.2f wtype=%s unarmed=%s bow=%s over=%s move=%.2f rolls=%s" % [
			id, st.weapon_kind, p.weapon_model, p.offhand_model, st.patk(), st.matk(), st.pdef(), st.mdef(), st.max_hp(), st.max_mp(), st.max_sp(), st.crit(),
			st.proficiency(), p._wtype(), str(p._unarmed()), str(p._bow()), str(st.over_armoured()), st.move_mult(), ",".join(rolls)])
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("dmgdump: wrote %d classes to %s" % [ids.size(), out])
	quit(0)
