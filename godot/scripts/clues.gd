extends Node3D
# The clue spots of an investigation (M4.5b, contracts.gd AREAS, quests.gd objective "clue"): made from the quest state, nothing saved. Every spot of a taken investigation
# that has not been read shows a small sparkle while the player is within SHOW_R of it; the interact key within READ_R reads it (the feed and a line over the spot),
# counts it once (Quests.read_clue sets the spot's bit in the objective's progress) and the sparkle goes. Prompt: shares the interact key with loot.gd and farm.gd
# (nearest wins, `prompt_d`). Nothing runs per frame while no investigation is taken but one integer compare.

const Quests := preload("res://scripts/quests.gd")
const World := preload("res://scripts/world.gd")
const Settings := preload("res://scripts/settings.gd")

const SHOW_R := 30.0                     # sparkles are off beyond this
const READ_R := 2.5
const LINE_SECS := 7.0

var player
var hud
var loot: Node
var prompt_d := INF
var rev := -1
var spots: Array = []                    # {"id", "oi", "k", "at": Vector3, "text", "node": Sprite3D}
var say: Label3D
var say_t := 0.0
var vis_t := 0.0
var t := 0.0
static var tex: ImageTexture = null

# a small four-point star, white-gold, soft at the edge
static func _star() -> ImageTexture:
	if tex != null:
		return tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var dx := (x - 15.5) / 15.5
			var dy := (y - 15.5) / 15.5
			var r := sqrt(dx * dx + dy * dy)
			var core := pow(maxf(0.0, 1.0 - r * 2.2), 2.0)
			var arms := maxf(0.0, 1.0 - minf(absf(dx), absf(dy)) * 9.0) * maxf(0.0, 1.0 - r)
			img.set_pixel(x, y, Color(1.0, 0.93, 0.6, clampf(core + arms * 0.9, 0.0, 1.0)))
	tex = ImageTexture.create_from_image(img)
	return tex

func _ready() -> void:
	say = Label3D.new()
	say.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	say.fixed_size = true
	say.pixel_size = 0.0011
	say.font_size = 40
	say.outline_size = 12
	say.width = 560.0
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.no_depth_test = true
	say.render_priority = 10
	say.modulate = Color(1.0, 0.96, 0.8)
	say.visible = false
	say.add_to_group("bubble")
	add_child(say)

# the spots still unread of every taken investigation
func _sync() -> void:
	for s in spots:
		(s.node as Node).queue_free()
	spots.clear()
	for id in player.quests.active:
		var os := Quests.objectives(str(id))
		for i in os.size():
			if str(os[i].type) != "clue" or (Quests.is_side(str(id)) and Quests.current(player.quests, str(id)) != i):
				continue                                             # a side quest's later spots stay hidden until their step
			var m := Quests.mask(player.quests, str(id), i)
			var sp: Array = os[i].spots
			for k in sp.size():
				if m & (1 << k) != 0:
					continue
				var p: Vector2 = sp[k]
				var n := Sprite3D.new()
				n.texture = _star()
				n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				n.shaded = false
				n.transparent = true
				n.pixel_size = 0.032
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.visible = false
				add_child(n)
				var at := Vector3(p.x, World.height(p.x, p.y), p.y)
				n.global_position = at + Vector3.UP * 0.8
				var verbs: Array = os[i].get("verbs", [])                # what the key does at this spot (else it is searched)
				spots.append({"id": str(id), "oi": i, "k": k, "at": at, "text": str(os[i].texts[k]), "node": n,
					"verb": str(verbs[k]) if k < verbs.size() else "Search the ground",
					"quiet": bool(os[i].get("quiet", false))})       # "quiet": the message feed alone says it (no words over the spot)
	vis_t = 0.0

func _process(dt: float) -> void:
	if player == null:
		return
	if player.quest_rev != rev:
		rev = player.quest_rev
		_sync()
	if say_t > 0.0:
		say_t -= dt
		say.modulate.a = clampf(say_t, 0.0, 1.0)
		if say_t <= 0.0:
			say.visible = false
	prompt_d = INF
	if spots.is_empty():
		return
	t += dt
	var pp: Vector3 = player.global_position
	vis_t -= dt
	var show := vis_t <= 0.0
	if show:
		vis_t = 0.25
	var best := -1
	var best_d := READ_R
	for i in spots.size():
		var s: Dictionary = spots[i]
		var d := Vector2(s.at.x - pp.x, s.at.z - pp.z).length()
		var n: Sprite3D = s.node
		if show:
			n.visible = d < SHOW_R and player.outside_spot == null
		if n.visible:
			var k := 1.0 + 0.22 * sin(t * 4.5 + i * 1.7)
			n.scale = Vector3.ONE * k
			n.position.y = s.at.y + 0.8 + 0.06 * sin(t * 2.0 + i)
		if d < best_d and absf(s.at.y + 0.5 - pp.y) < 3.0:
			best_d = d
			best = i
	if best < 0 or player.dead_t >= 0.0 or player.ui_lock or player.outside_spot != null:
		return
	prompt_d = best_d
	if loot != null and float(loot.prompt_d) <= best_d:
		return
	if loot != null and loot.farm != null and float(loot.farm.prompt_d) <= best_d:
		return
	if loot != null:
		for o in loot.also:                                        # a person nearer than the spot (sidefolk.gd)
			if o != self and float(o.prompt_d) < best_d:
				return
	if hud != null:
		hud.offer("%s  %s" % [Settings.key_name("interact").to_upper(), str(spots[best].verb)], best_d)
	if Input.is_action_just_pressed("interact") and not (hud != null and (hud.ui_open() or hud.shop_closed_at == Engine.get_process_frames())):
		read(best)

# reads spot i of the list: counted once, the line over the spot and in the feed
func read(i: int) -> bool:
	var s: Dictionary = spots[i]
	if not Quests.read_clue(player, str(s.id), int(s.oi), int(s.k)):
		return false
	player.system("Clue: %s" % str(s.text))
	if bool(s.quiet):
		return true
	say.text = str(s.text)
	say.global_position = s.at + Vector3.UP * 1.6
	say.modulate.a = 1.0
	say.visible = true
	say_t = LINE_SECS
	return true                                                      # (read_clue changed quest_rev: the spots are made again, without this one)
