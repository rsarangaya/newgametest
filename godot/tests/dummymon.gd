extends "res://scripts/monster.gd"
# A target for the combat tests: it records every blow it takes (tests/archbase.gd).
var got: Array = []                     # [damage, crit, push]

func take_hit(dmg: float, crit: bool, from: Vector3, type := "slash", push := 3.5, lift := 0.0) -> void:
	got.append([dmg, crit, push])
	super(dmg, crit, from, type, push, lift)
