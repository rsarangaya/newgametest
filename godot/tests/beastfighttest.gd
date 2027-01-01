extends "res://tests/beasttest.gd"
# Headless: the ordinary kinds, Archer and Mage bots, five fights each (about 4 min). The bots and checks are beasttest.gd's.

func which() -> String:
	return "ranged"

func picked() -> String:
	return "archer:boar mage:boar archer:hobgoblin mage:hobgoblin mage:orc archer:goblin_archer mage:goblin_archer"
