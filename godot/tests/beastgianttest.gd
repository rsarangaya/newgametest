extends "res://tests/beasttest.gd"
# Headless: the Hill Giant against Swordsman, Archer and Mage, two fights each (about 7 min). The bots and checks are beasttest.gd's.

func which() -> String:
	return "ranged"

func picked() -> String:
	return "swordsman:hill_giant archer:hill_giant mage:hill_giant"
