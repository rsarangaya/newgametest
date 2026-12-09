extends RefCounted
# Small effects: floating damage numbers and popups (billboarded text that rises and fades).

static func popup(parent: Node, at: Vector3, text: String, col: Color, size := 1.0) -> void:
	if parent == null:
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0012 * size
	l.font_size = 44
	l.outline_size = 10
	l.modulate = col
	l.outline_modulate = Color(0.05, 0.03, 0.06)
	l.render_priority = 20
	l.outline_render_priority = 19
	parent.add_child(l)
	l.global_position = at + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", l.global_position + Vector3.UP * 0.9, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.35)
	tw.tween_callback(l.queue_free)
