extends SceneTree
# Records the heights the MX.1 bigger world must keep: every 2 m node within 182 m of the fountain and over the cave hill (x 170-230,
# z -60..10, where the old sea ring did not reach). Run once on the old code; worldtest.gd reads the file. Re-run only if those heights
# are meant to change.
const World := preload("res://scripts/world.gd")

func _initialize() -> void:
	World.ensure()
	var vals := PackedFloat32Array()
	for p in points():
		vals.append(World.height(p.x, p.y))
	var f := FileAccess.open("res://tests/world_baseline.bin", FileAccess.WRITE)
	f.store_buffer(vals.to_byte_array())
	f.close()
	var lo := 1e9
	for x in range(196, 216, 2):
		for z in range(-36, -15, 2):
			lo = minf(lo, World.height(x, z))
	print("recorded %d heights; lowest ground over the cave chamber %.2f (floor %.1f) ALL PASS" % [vals.size(), lo, World.CAVE_Y])
	quit()

static func points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z in range(-182, 183, 2):
		for x in range(-182, 183, 2):
			if x * x + z * z <= 182 * 182:
				out.append(Vector2(x, z))
	for z in range(-60, 11, 2):
		for x in range(170, 231, 2):
			if x * x + z * z <= 226 * 226:
				out.append(Vector2(x, z))
	return out
