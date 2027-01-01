extends "res://tests/beasttest.gd"
# Headless (PLANS.md "MX.2" stage B, item 8): the old fights for the ranged classes. The class trial's yeti and the four named bounties, an Archer and a
# Mage bot (beasttest's) at the monster's own level with starter gear, five fights each, each within LIMIT game seconds. Run: bash tools/test.sh oldfight
# OLD_CASES="archer:yeti mage:skrag" picks cases.
const OLD := ["yeti", "greyfang", "king_wobble", "skrag", "old_rattlebones"]
const LIMIT := 180.0

func _run() -> void:
	await boot()
	var pick := OS.get_environment("OLD_CASES")
	var rows := []
	for k in OLD:
		for cls in ["archer", "mage"]:
			if pick != "" and not pick.split(" ").has("%s:%s" % [cls, k]):
				continue
			var wins := 0
			var secs := 0.0
			var hp := 0.0
			var left := 0.0
			for i in FIGHTS:
				var r: Dictionary = await fight(cls, k, 100 + i * 7, LIMIT)
				wins += 1 if r.win else 0
				secs += float(r.secs) / FIGHTS
				hp += float(r.hp) / FIGHTS
				left += float(r.left) / FIGHTS
			rows.append("  %-7s %-16s Lv%-2d %d/%d wins  %5.1f s  %3.0f%% HP left  (foe %3.0f%%)" % [cls, k, Monster.KINDS[k].lv, wins, FIGHTS, secs, hp * 100.0, left * 100.0])
			print(rows.back())
			check(wins == FIGHTS, "%s beats %s %d times of %d within %.0f s" % [cls, k, wins, FIGHTS, LIMIT])
	print("\nOLD FIGHTS (the monster's own level, starter gear, %d fights each)" % FIGHTS)
	for r in rows:
		print(r)
	done()
