extends RefCounted
# Screen-space boxes of things in the 3D world, so the HUD, popups, bars and bubbles can keep off each other (PLANS.md "M4.6f
# Overlap pass"). All in viewport (canvas) pixels, the same as Camera3D.unproject_position and Control.get_global_rect.

const BODY_H := 1.8               # a townsman-sized character, metres
const BODY_W := 0.45              # box width as a part of its height on screen

# the HUD's scale for a viewport this tall (hud.gd u)
static func ui_scale(vs: Vector2) -> float:
	return clampf(vs.y / 800.0, 0.9, 1.5)

# screen pixels per metre at depth 1: a size at depth d is size * factor / d
static func factor(cam: Camera3D) -> float:
	return cam.get_viewport().get_visible_rect().size.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)

static func depth(cam: Camera3D, at: Vector3) -> float:
	return -cam.global_transform.basis.z.dot(at - cam.global_position)

# the box of a character standing at `node` (feet at its origin, head h up); empty when behind the camera
static func body_rect(cam: Camera3D, node: Node3D, h := BODY_H) -> Rect2:
	if cam == null or node == null:
		return Rect2()
	var feet := node.global_position
	var head := feet + Vector3.UP * h
	if cam.is_position_behind(feet) or cam.is_position_behind(head):
		return Rect2()
	var a := cam.unproject_position(feet)
	var b := cam.unproject_position(head)
	var hh := absf(a.y - b.y)
	return Rect2((a.x + b.x) * 0.5 - hh * BODY_W * 0.5, minf(a.y, b.y), hh * BODY_W, hh)

# a box of `size_px` centred on where `at` shows; empty when behind the camera
static func world_rect(cam: Camera3D, at: Vector3, size_px: Vector2) -> Rect2:
	if cam == null or cam.is_position_behind(at):
		return Rect2()
	return Rect2(cam.unproject_position(at) - size_px * 0.5, size_px)

# the size on screen of a fixed_size Label3D (speech bubbles, plates, popups)
static func label_size(cam: Camera3D, l: Label3D) -> Vector2:
	var f: Font = l.font if l.font != null else ThemeDB.fallback_font
	var w := l.width if l.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var s := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, w, l.font_size) + Vector2.ONE * l.outline_size
	return s * l.pixel_size * factor(cam)

static func label_rect(cam: Camera3D, l: Label3D) -> Rect2:
	if cam == null or l.text == "" or not l.is_inside_tree():
		return Rect2()
	var r := world_rect(cam, l.global_position, label_size(cam, l))
	r.position += Vector2(l.offset.x, -l.offset.y) * l.pixel_size * factor(cam)      # offset is in the label's own pixels, up is +
	return r

# on screen at all: hud.gd hides a bubble or popup by clearing its layers, which leaves its owner's `visible` alone
static func shown(l: Label3D) -> bool:
	return l.is_visible_in_tree() and l.layers != 0

# a bubble grows upwards from its spot (long lines wrap), is raised clear of the player and of name plates, and hides when there
# is no room up there (`boxes`: the message boxes)
static func place_bubble(cam: Camera3D, l: Label3D, under: Array, boxes: Array) -> void:
	var k := l.pixel_size * factor(cam)
	var one := (l.font_size * 1.4 + l.outline_size) * k
	l.offset = Vector2(0.0, maxf(label_size(cam, l).y - one, 0.0) * 0.5 / k)
	l.layers = 1
	var r := label_rect(cam, l)
	var up := r
	for turn in under.size():                                   # one lift may run it into the next one up
		for x in under:
			if (x as Rect2).has_area() and up.intersects(x):
				up.position.y = (x as Rect2).position.y - up.size.y - 6.0
	if up.position.y == r.position.y:
		return
	if up.position.y >= 4.0 and clear(up, boxes):
		l.offset.y += (r.position.y - up.position.y) / k
	else:
		l.layers = 0

# r touches none of the rects (empty ones do not count)
static func clear(r: Rect2, rects: Array) -> bool:
	for x in rects:
		if (x as Rect2).has_area() and r.intersects(x):
			return false
	return true

# where a popup of this size spawned at `at` (rising `rise` metres) should go instead: moved sideways along the camera's right
# until its whole sweep is clear of the obstacles and on screen. Spawn-time only; `at` itself when already clear or no place is.
static func nudge(cam: Camera3D, at: Vector3, size_px: Vector2, rise: float, obstacles: Array) -> Vector3:
	var a := world_rect(cam, at, size_px)
	var b := world_rect(cam, at + Vector3.UP * rise, size_px)
	if not a.has_area() or not b.has_area():
		return at
	var sweep := a.merge(b)
	if clear(sweep, obstacles):
		return at
	var vw := cam.get_viewport().get_visible_rect().size.x
	var lean := 1.0 if sweep.get_center().x >= vw * 0.5 else -1.0      # try the side it already leans to first
	for i in range(1, 80):
		for s in [lean, -lean]:
			var dx: float = i * 10.0 * s
			var m := Rect2(sweep.position + Vector2(dx, 0.0), sweep.size)
			if m.position.x >= 4.0 and m.end.x <= vw - 4.0 and clear(m, obstacles):
				return at + cam.global_transform.basis.x * (dx * depth(cam, at) / factor(cam))
	return at

# what popups must keep off (the HUD knows: the player, speech bubbles, message boxes); empty without a HUD
static func obstacles(tree: SceneTree) -> Array:
	var hud := tree.get_first_node_in_group("hud")
	return hud.world_obstacles() if hud != null else []

# while the guild desk panel is up a speech bubble shows only if it is whole on screen and clear of the panel
static func under_window(l: Label3D) -> bool:
	var hud := l.get_tree().get_first_node_in_group("hud")
	if hud == null:
		return false
	var w: Rect2 = hud.desk_rect()
	if not w.has_area():
		return false
	var r := label_rect(l.get_viewport().get_camera_3d(), l)
	return not l.get_viewport().get_visible_rect().encloses(r) or r.intersects(w)
