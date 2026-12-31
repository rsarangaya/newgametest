extends CanvasLayer
# Action-RPG HUD. The centre stays clear for combat; the important things sit near the character.
#   top left: the quest tracker (empty for now); top centre: the target frame, with the system messages under it;
#   top right: a round minimap (the parchment map turning with the camera, badges at their places, a compass ring) with the gold under it;
#   M: the full-screen map (mapview.gd);
#   bottom left: the player frame (portrait, name, class, level, HP / MP / stamina, XP); bottom centre: round skill buttons with the
#   basic actions beside them; bottom right: menu buttons (Status, Bag). Hints: "E Talk to..." as a key cap, a first-run hint,
#   subtitles for moves, a big red WASTED, and a click-to-play box while the mouse is free. The controls list is in the Esc menu.
# Everything is drawn in screen pixels times `u` (the UI scale, from the window height) so it reads at 1280x720 and 1920x1080.

const P := preload("res://scripts/player.gd")
const Icons := preload("res://scripts/icons.gd")
const SaveGame := preload("res://scripts/savegame.gd")
const Magic := preload("res://scripts/magic.gd")
const CINZEL := preload("res://assets/fonts/Cinzel.ttf")
const World := preload("res://scripts/world.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
const MapView := preload("res://scripts/mapview.gd")
const BagView := preload("res://scripts/bagview.gd")
const ShopView := preload("res://scripts/shopview.gd")
const ChurchView := preload("res://scripts/churchview.gd")
const QuestView := preload("res://scripts/questview.gd")
const BoardView := preload("res://scripts/boardview.gd")
const DebugView := preload("res://scripts/debugview.gd")
const FriendView := preload("res://scripts/friendview.gd")
const Quests := preload("res://scripts/quests.gd")
const TalkView := preload("res://scripts/talkview.gd")
const Skills := preload("res://scripts/skills.gd")
const Arts := preload("res://scripts/arts.gd")
const Items := preload("res://scripts/items.gd")
const Guild := preload("res://scripts/guild.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Loot := preload("res://scripts/loot.gd")
const Tamer := preload("res://scripts/tamer.gd")
const MAP_VIEW := preload("res://shaders/map_view.gdshader")
const Settings := preload("res://scripts/settings.gd")
const Sides := preload("res://scripts/sidequests.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const TALK_TURN := 0.9                      # the talk window turns you this far aside of the talker
const Pointer := preload("res://scripts/pointer.gd")
const Screen := preload("res://scripts/screen.gd")

const GOLD := Color(1.0, 0.84, 0.48)
const RIM := Color(0.62, 0.8, 1.0)
const HINT_SECONDS := 12.5
const END_SECONDS := 5.0
const END_LINES := ["That's the tutorial.", "The world's yours: go do adventurer things."]
const REDRAW_MAX := 0.5                   # a safety net: a still canvas is drawn again at least this often, so a change the signature misses shows within half a second

var player
var playing := false
var rig
var level
var font: FontVariation
var font_money: FontVariation
var font_head: FontVariation
var root: Control
var ui: Control                           # the HUD's still parts: frames, gold, buttons, hints. Redrawn only when something it shows changes (see _refresh)
var ui_bars: Control                      # the HP / MP / stamina / XP bars and the target's bar: redrawn when a bar moves by a pixel or a number changes
var ui_act: Control                       # the skill circles and the basic actions: redrawn when one is spent, dimmed or its state changes
var ui_cd: Control                        # what runs on top of the circles: cooldown sweeps and numbers, the ready pulse. The only canvas redrawn every frame
var cv: CanvasItem                         # the canvas the drawing helpers write to (the one whose draw callback is running)
var hits_ui: Array = []
var hits_act: Array = []
var ui_sig := 0                           # what each canvas showed when it was last drawn
var bars_sig := 0
var act_sig := 0
var ui_age := 0.0                         # seconds since each was drawn: a canvas is redrawn at least every REDRAW_MAX seconds, whatever the signature says
var bars_age := 0.17
var act_age := 0.33
var cd_was := false
var map: Control                          # the round minimap (ring included); interior.gd hides it indoors
var map_view: ColorRect                   # the parchment texture through a circular shader (turned by the camera)
var map_marks: Control                    # the badges and the player's arrow
var map_ring: Control                     # the leather ring with the compass
var map_mat: ShaderMaterial
var md: Node                              # mapdraw.gd: the textures
var mapview: Control                      # the full-screen map (M)
var bagview: Control                      # the bag and Item Box window (I)
var bag_open := false
var shopview: Control                     # the shop window (talk to a shopkeeper: shopview.gd)
var churchview: Control                   # the priest's window (churchview.gd): healing and returning your stat points
var questview: Control                    # the quest log window (J: questview.gd)
var boardview: Control                    # the guild's quest board window (boardview.gd), opened like a shop window
var quest_open := false
var quest_seen := -1                      # player.quest_rev (and the UI scale) when the tracker was built
var service: Control                      # which of the two is open while shop_open
var shop_open := false                    # a shop or the priest's window is open
var debugview: Control                    # the debug panel (debugview.gd, F7 while debug mode is on)
var debug_open := false
var debug_overlay := false                # the status text on the left (switched in the panel)
var debug_mark: Label                     # "DEBUG" beside the minimap while debug mode is on
var debug_box: PanelContainer
var debug_lbl: Label
var debug_t := 0.0                        # until the overlay text is written again
var debug_was := false
var shop_closed_at := -1                  # the frame the shop window closed (the key that closed it must not talk to the keeper again: interior.gd)
var quick_rev := -1                       # inventory.box_rev when quick_box was worked out
var quick_box := false                    # the Item Box holds something usable
var fog_tex: ImageTexture
var fog_hash := 0
var fog_t := 0.0
var marks: Array = []                     # the minimap's badges as drawn: {id, world, at (in `map`), rim, name}; tests read it
var map_scale := 1.0                      # minimap pixels per metre
var map_arrow_angle := 0.0                # the player's arrow, turned from "up" on the minimap
var map_open := false
var quest_target = null                   # a tracked quest's place, a Vector2 (x, z): shown as a gold badge (set from the tracked quests, see _quest_tracker)
var map_places: Array = []
var map_den := false                     # the minimap's places include the Goblin Den (after the goblin scouts are done)
var quest_box: VBoxContainer              # top left, for the quest tracker (hidden while empty)
var sub_lbl: Label
var wasted_lbl: Label
var card: PanelContainer
var tip: PanelContainer                   # the skill tooltip
var tip_name: Label
var tip_meta: Label
var tip_desc: Label
var wasted_t := 0.0
var last_event_t := 0.0
var map_t := 0.0
var status_box: PanelContainer
var status_title: Label
var status_lines: Label
var stat_rows := {}
var skill_list: VBoxContainer             # the status window's right column: the skills, or one skill's page
var skill_view: VBoxContainer
var skill_btns := {}                      # skill id -> its row button (tests read it)
var skill_back: Button                    # the page's Back button (null on the list)
var skill_scroll: ScrollContainer         # the column scrolls when it is taller than the window
var skill_box: VBoxContainer              # ...what it scrolls
var status_left: VBoxContainer            # the sheet (the left column)
var left_scroll: ScrollContainer          # ...which scrolls only when the window has less room than it needs
var learn_ask := ""                       # the tree node a confirm line is open for
var learn_yes: Button                     # (tests)
var learn_no: Button
var node_btns := {}                       # tree node id -> its button on the skill page
var skill_tips := {}                      # hover id -> {name, kind, short}: the rows and tree nodes drawn
var points_lbl: Label                     # "Skill points: n" on the list
var skill_page := ""                      # the skill whose page is open, "" = the list
var skill_hover := ""                     # the row under the mouse
var skill_sig := 0
var tut_text := ""                        # the tutorial banner's words ("" = no tutorial step: quests.gd tutorial_step)
var end_t := 0.0                          # the tutorial's closing message: seconds it still shows
var end_rect := Rect2()                   # where it was drawn (empty when not)
var banner_rect := Rect2()                # where the banner was drawn (tests read it)
var prompt_rect := Rect2()                # and the interact prompt
var prompt_node: Node2D                   # the prompt's own canvas: moved to follow the player, redrawn only when its words change
var prompt_shown := ""                    # what that canvas was drawn with
var tip_key := 0                          # the tooltip's last search (hud.gd _beside) and its answer
var tip_at := Vector2.ZERO
var gold_rect := Rect2()                  # the purse under the minimap (or top right indoors)
var act_rect := Rect2()                   # the skill circles and the basic actions (empty while a window is open)
var lock_ui: Control
var aim_root: Node2D                      # the aiming reticle: a Node2D that is moved and turned (a Control redraws when moved or turned), its child drawn only when `on` changes
var aim_ui: Node2D
var aim_on := false
var aim_key := 0
var aim_has := false
var aim_draw := -1                        # the draw shown on the reticle: 0..20 of the way back (-1: nothing drawn)
var aim_stage := -1                       # Charged Shot's stage on it (-1: a plain draw)
var aim_rot := 0.0
var aim_shown := false                    # the aiming reticle is on screen this frame
var shot := false                          # ?shot=1: no click-to-play box or hint, for screenshots
var prompt := ""                         # "E  Talk to the receptionist": what the player can do here (shown)
const FEED_MAX := 5                       # system message boxes shown at once
var prompt_d := 0.0                       # the distance of the offer in prompt_next (0 = not measured: the first offer wins)
var prompt_next := ""                    # offered this frame by guild.gd / interior.gd (the first offer wins)
var chain_lbl: Label                      # "7 HITS": blows landed in a row
var hurt_vig: TextureRect               # red at the screen edges when hit (and a slow pulse at low health)
var chain_last := 0
var friendview: Control                   # the Relationships window (K: friendview.gd)
var friends_open := false
var talkview: Control                       # the talk window (M4.7a, talkview.gd): side-quest people and letters
var talk_open := false
var talk_release := 0                       # physics ticks until the player is let go (the closing key must do nothing else)
var talk_hp := 0.0                          # HP when it opened: a hit closes it
var modal = null                          # a window that has the mouse (guild.gd), besides the status window
var feed: VBoxContainer                   # system messages: blue isekai text boxes, top centre
var feed_items: Array = []                # [panel, seconds left, quest key or ""]
var u := 1.0                              # UI scale
var scaled := false
var map_r := 80.0                         # minimap radius (pixels)
var hint_t := 0.0                         # first-run hint, seconds left
var hint_rect := Rect2()
var hits: Array = []                      # circles the mouse can point at: {kind, id, c, r, ...} (filled while drawing)
var hover: Dictionary = {}
var slot_info: Array = []                 # per skill circle, as last drawn: {id, icon, cd, sweep, dim, locked} (tests read it)
var partner_shown := false                # the Tamer's partner frame is on screen
var partner_rect := Rect2()               # where it is (tests read it)
var rank_badge_rect := Rect2()            # the guild rank badge on the player frame (empty when not registered; tests read it)
var stat_badge_rect := Rect2()            # the unspent stat points badge on the portrait (empty when none)
const RANK_COLORS := {"F": Color(0.55, 0.45, 0.35), "E": Color(0.35, 0.7, 0.35), "D": Color(0.3, 0.55, 0.95), "C": Color(0.65, 0.4, 0.9),
	"B": Color(0.82, 0.86, 0.92), "A": Color(1.0, 0.8, 0.25), "S": Color(0.95, 0.4, 0.2)}
var target_shown := false                 # the target frame is on screen
var target_rect := Rect2()
var appraisal_text := ""                  # Appraisal+ (cheat skill): the lines under the target frame ("" without it)
var tame_pct := -1                        # Tame's chance on the monster you look at, in percent (-1: nothing to show); worked out 4 times a second
var tame_rect := Rect2()
var tame_t := 0.0
var target_name := ""
var pulses := {}                          # art id -> seconds left of the "ready" flash
var was_cd := {}
var mouse_pos := Vector2.ZERO
var disc_tex: GradientTexture2D
var sb_panel: StyleBoxFlat
var sb_bar: StyleBoxFlat
var sb_fill: StyleBoxFlat
var sb_cap: StyleBoxFlat

const BASICS := {
	"attack": {"name": "Attack", "col": Color("d9573a"), "desc": "Strike with your weapon. Keep pressing to chain a combo."},
	"shoot": {"name": "Shoot", "col": Color("d9573a"), "desc": "Hold until the ring turns gold, then release. Let go sooner and no arrow flies. No stamina."},
	"strike": {"name": "Bow strike", "col": Color("c98a3a"), "desc": "A blunt swing with the bow for enemies in your face."},
	"block": {"name": "Block", "col": Color("4f86d8"), "desc": "Hold to guard the front. Blows cost stamina; a well-timed block parries."},
	"dodge": {"name": "Dodge", "col": Color("b4bccc"), "desc": "Roll out of the way: you cannot be hit for a moment. Costs 20 stamina."},
}

func _ready() -> void:
	add_to_group("hud")                                              # popups and bubbles look the HUD up (screen.gd)
	var late := Late.new()                                           # after the camera and the speakers have moved
	late.process_priority = 1000
	late.run = _keep_text_clear
	add_child(late)
	layer = 2
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.5
	font_money = FontVariation.new()
	font_money.base_font = ThemeDB.fallback_font
	font_money.variation_embolden = 1.2
	font_money.spacing_glyph = 1
	font_head = FontVariation.new()
	font_head.base_font = CINZEL
	font_head.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	hint_t = 0.0 if SaveGame.exists() else HINT_SECONDS             # the first run (no save yet) gets a short hint
	_make_styles()
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# the minimap: the parchment texture in a round shader view, the badges on it, the leather ring on top
	map = Control.new()
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map)
	map_view = ColorRect.new()
	map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_mat = ShaderMaterial.new()
	map_mat.shader = MAP_VIEW
	map_mat.set_shader_parameter("circle", true)
	map_mat.set_shader_parameter("has_map", false)
	map_view.material = map_mat
	map.add_child(map_view)
	map_marks = Control.new()
	map_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_marks.draw.connect(_draw_marks)
	map.add_child(map_marks)
	map_ring = Control.new()
	map_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_ring.draw.connect(_draw_ring)
	map.add_child(map_ring)
	_build_debug()                                        # before the windows, so they draw over the mark
	map_places = MapDraw.places()
	map_den = false
	md = MapDraw.new()
	add_child(md)
	fog_tex = ImageTexture.create_from_image(MapDraw.fog_image(MapDraw.new_fog()))
	mapview = MapView.new()
	mapview.md = md
	mapview.hud = self
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	root.add_child(ui)
	ui_bars = Control.new()
	ui_bars.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_bars.draw.connect(_draw_bars)
	root.add_child(ui_bars)
	ui_act = Control.new()
	ui_act.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_act.draw.connect(_draw_act)
	root.add_child(ui_act)
	ui_cd = Control.new()
	ui_cd.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_cd.draw.connect(_draw_cd)
	root.add_child(ui_cd)
	prompt_node = Node2D.new()
	prompt_node.visible = false
	prompt_node.draw.connect(_draw_prompt)
	root.add_child(prompt_node)
	lock_ui = Control.new()
	lock_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	lock_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock_ui.draw.connect(_draw_lock)
	root.add_child(lock_ui)
	aim_root = Node2D.new()
	aim_root.visible = false
	root.add_child(aim_root)
	aim_ui = Node2D.new()
	aim_ui.draw.connect(_draw_aim)
	aim_root.add_child(aim_ui)
	quest_box = VBoxContainer.new()
	quest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_box.visible = false
	root.add_child(quest_box)
	sub_lbl = _label(font, 26, Color.WHITE, 7)
	wasted_lbl = _label(font_money, 96, Color("c8282d"), 14)
	wasted_lbl.text = "Ya dead idiot"
	chain_lbl = _label(font_money, 40, Color(1.0, 0.82, 0.35), 9)
	var g := Gradient.new()
	g.set_color(0, Color(0.85, 0.0, 0.0, 0.0))
	g.set_color(1, Color(0.85, 0.0, 0.05, 0.85))
	g.set_offset(0, 0.55)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.08, 1.08)
	gt.width = 256
	gt.height = 256
	hurt_vig = TextureRect.new()
	hurt_vig.texture = gt
	hurt_vig.stretch_mode = TextureRect.STRETCH_SCALE
	hurt_vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hurt_vig.modulate.a = 0.0
	root.add_child(hurt_vig)
	root.move_child(hurt_vig, 0)
	root.add_child(mapview)                           # last, so the map table covers the rest of the HUD while it is open
	bagview = BagView.new()
	bagview.hud = self
	root.add_child(bagview)
	shopview = ShopView.new()
	shopview.hud = self
	root.add_child(shopview)
	churchview = ChurchView.new()
	churchview.hud = self
	root.add_child(churchview)
	questview = QuestView.new()
	questview.hud = self
	root.add_child(questview)
	boardview = BoardView.new()
	boardview.hud = self
	root.add_child(boardview)
	debugview = DebugView.new()
	debugview.hud = self
	root.add_child(debugview)
	friendview = FriendView.new()
	friendview.hud = self
	root.add_child(friendview)
	talkview = TalkView.new()
	talkview.hud = self
	root.add_child(talkview)
	service = shopview
	feed = VBoxContainer.new()
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feed.add_theme_constant_override("separation", 6)
	var top := CanvasLayer.new()                       # above windows like the guild desk (layer 12)
	top.layer = 14
	add_child(top)
	top.add_child(feed)
	_build_tip(top)
	card = _box(Color(0, 0, 0, 0.78))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(v)
	var t1 := _label(font_money, 44, Color.WHITE, 10, v)
	t1.text = "Click to play"
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var t2 := _label(font, 18, Color("d0d0d0"), 4, v)
	t2.text = "Click to take the mouse. Esc opens the menu."
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

# ── look ───────────────────────────────────────────────────────────────────

func _make_styles() -> void:
	sb_panel = StyleBoxFlat.new()
	sb_panel.bg_color = Color(0.03, 0.05, 0.12, 0.55)
	sb_panel.border_color = Color(RIM.r, RIM.g, RIM.b, 0.32)
	sb_panel.set_border_width_all(1)
	sb_panel.set_corner_radius_all(9)
	sb_panel.shadow_color = Color(0, 0, 0, 0.35)
	sb_panel.shadow_size = 7
	sb_panel.shadow_offset = Vector2(0, 2)
	sb_bar = StyleBoxFlat.new()
	sb_bar.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	sb_bar.border_color = Color(1, 1, 1, 0.22)
	sb_bar.set_border_width_all(1)
	sb_bar.set_corner_radius_all(4)
	sb_fill = StyleBoxFlat.new()
	sb_fill.set_corner_radius_all(4)
	sb_cap = StyleBoxFlat.new()
	sb_cap.bg_color = Color(0.05, 0.07, 0.14, 0.9)
	sb_cap.border_color = Color(0.85, 0.9, 1.0, 0.7)
	sb_cap.set_border_width_all(1)
	sb_cap.border_width_bottom = 2
	sb_cap.set_corner_radius_all(4)
	var g := Gradient.new()                            # a lit disc: bright middle, darker edge, soft 1 px rim; tinted by modulate
	g.offsets = PackedFloat32Array([0.0, 0.6, 0.965, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(0.62, 0.62, 0.62, 1), Color(0.36, 0.36, 0.36, 1), Color(0.36, 0.36, 0.36, 0)])
	disc_tex = GradientTexture2D.new()
	disc_tex.gradient = g
	disc_tex.fill = GradientTexture2D.FILL_RADIAL
	disc_tex.fill_from = Vector2(0.45, 0.4)
	disc_tex.fill_to = Vector2(0.45, 1.0)
	disc_tex.width = 128
	disc_tex.height = 128

func _box(c: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	return p

func _label(f: Font, size: int, c: Color, ow: int, parent: Node = null) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", ow)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else root).add_child(l)
	return l

func _build_tip(parent: Node) -> void:
	tip = PanelContainer.new()
	var sb := sb_panel.duplicate() as StyleBoxFlat
	sb.bg_color = Color(0.03, 0.05, 0.12, 0.9)
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.5)
	sb.set_content_margin_all(10)
	tip.add_theme_stylebox_override("panel", sb)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.visible = false
	parent.add_child(tip)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.add_child(v)
	tip_name = _label(font_head, 17, GOLD, 3, v)
	tip_meta = _label(font, 13, Color(0.7, 0.86, 1.0), 2, v)
	tip_desc = _label(font, 14, Color(0.93, 0.95, 1.0), 2, v)
	tip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_desc.custom_minimum_size.x = 230.0

func _set_scale(v: float) -> void:
	if scaled and is_equal_approx(v, u):
		return
	scaled = true
	u = v
	map_r = 80.0 * u
	tip_name.add_theme_font_size_override("font_size", int(round(17.0 * u)))
	tip_meta.add_theme_font_size_override("font_size", int(round(13.0 * u)))
	tip_desc.add_theme_font_size_override("font_size", int(round(14.0 * u)))
	tip_desc.custom_minimum_size.x = 230.0 * u
	quest_box.position = Vector2(24.0, 20.0) * u

# ── per frame ──────────────────────────────────────────────────────────────

func _process(dt: float) -> void:
	if status_box == null:
		_build_status()
	prompt = prompt_next
	prompt_next = ""
	prompt_d = 0.0
	var vs := root.get_viewport_rect().size
	_set_scale(clampf(vs.y / 800.0, 0.9, 1.5))
	lock_ui.queue_redraw()
	_aim_update(dt)
	if talk_open and (player.dead_t >= 0.0 or player.stats.hp < talk_hp - 0.5):       # hurt or died: it closes cleanly
		close_talk()
	if Input.is_action_just_pressed("status") and not (modal and modal.is_open()) and not _scene() and not talk_open and not friends_open and not bag_open and not map_open and not shop_open and not quest_open and not debug_open:
		toggle_status()
	if status_box.visible:
		_update_status()
	_quest_tracker()
	_tame_update(dt)
	quest_box.visible = quest_box.get_child_count() > 0 and not ui_open()          # no window is cut by the tracker
	if quest_open and player.dead_t >= 0.0:
		toggle_quests()
	if bag_open and player.dead_t >= 0.0:
		toggle_bag()
	if shop_open and player.dead_t >= 0.0:
		close_shop()
	if friends_open and player.dead_t >= 0.0:
		toggle_friends()
	_update_map(dt, vs)
	_debug_tick(dt, vs)
	# hint, ready flashes, the mouse
	if player.tut_end:
		player.tut_end = false
		end_t = END_SECONDS
	if end_t > 0.0 and not ui_open() and not _talking():          # it waits for a window to close
		end_t = maxf(end_t - dt, 0.0)
	tut_text = _tutorial_text()
	if tut_text == "":                       # the first-run hint waits until the tutorial is done
		hint_t = maxf(hint_t - dt, 0.0)
	if shot:
		hint_t = 0.0
	var bar: Array = player.arts_bar()
	for e in bar:
		var id: String = e[0]
		if id == "":
			continue
		var cd: float = float(player.art_cd.get(id, 0.0))
		if float(was_cd.get(id, 0.0)) > 0.0 and cd <= 0.0:
			pulses[id] = 0.5
		was_cd[id] = cd
	for id in pulses.keys():
		pulses[id] -= dt
		if pulses[id] <= 0.0:
			pulses.erase(id)
	hover = {}
	var free: bool = Pointer.mode() != Input.MOUSE_MODE_CAPTURED and not (modal and modal.is_open())
	if free:
		for h in hits:
			if mouse_pos.distance_to(h.c) <= float(h.r) + 2.0:
				hover = h
				break
	_update_tip(vs)
	# subtitles for moves, and WASTED
	var ev: String = player.event_name
	var et: float = player.event_t
	if ev == "WASTED" and et > last_event_t:
		wasted_t = 2.5
	last_event_t = et
	wasted_t -= dt
	wasted_lbl.visible = wasted_t > 0.0
	if wasted_t > 0.0:
		var ws := wasted_lbl.get_minimum_size()
		wasted_lbl.position = Vector2(vs.x * 0.5 - ws.x * 0.5, vs.y * 0.42 - ws.y * 0.5)
		wasted_lbl.modulate.a = clampf(wasted_t, 0.0, 1.0)
	sub_lbl.visible = et > 0.0 and ev != "" and ev != "WASTED"
	if sub_lbl.visible:
		var bonus: int = P.BONUS.get(ev, 0)
		sub_lbl.text = ev.capitalize() + ("   +%d G" % bonus if bonus > 0 else "")
		sub_lbl.modulate.a = clampf(et / 0.3, 0.0, 1.0)
		var ss := sub_lbl.get_minimum_size()
		sub_lbl.position = Vector2(vs.x * 0.5 - ss.x * 0.5, vs.y - 150.0 * u - ss.y)
	_feed(dt, vs)
	_update_prompt(vs)
	var low: float = clampf(1.0 - player.stats.hp / maxf(player.stats.max_hp() * 0.25, 1.0), 0.0, 1.0) if player.stats.hp > 0.0 else 0.0
	hurt_vig.modulate.a = maxf(float(player.hurt_flash) * 0.9, low * (0.25 + 0.15 * sin(Time.get_ticks_msec() * 0.006)))
	# the hit counter, right of centre; it pops on every hit
	var cn: int = player.chain_n
	chain_lbl.visible = cn >= 2 and not ui_open()
	if chain_lbl.visible:
		chain_lbl.text = "%d HITS" % cn
		if cn != chain_last:
			chain_lbl.scale = Vector2.ONE * 1.35
		chain_lbl.scale = chain_lbl.scale.lerp(Vector2.ONE, 1.0 - exp(-dt * 14.0))
		chain_lbl.modulate.a = clampf(float(player.chain_t) / 0.4, 0.0, 1.0)
		chain_lbl.pivot_offset = chain_lbl.size * 0.5
		chain_lbl.position = Vector2(vs.x * 0.72, vs.y * 0.36)
	chain_last = cn
	# click to play
	card.visible = not playing and Pointer.mode() != Input.MOUSE_MODE_CAPTURED and not shot and not ui_open()
	if card.visible:
		var cs := card.get_combined_minimum_size()
		card.position = Vector2(vs.x * 0.5 - cs.x * 0.5, vs.y * 0.42 - cs.y * 0.5)
	_refresh(vs, bar, dt)

func _input(e: InputEvent) -> void:
	if _scene():                                                        # Garrick's scene: no window keys or menu buttons
		return
	if talk_open:                                                       # the talk window has the keys; a click outside its rows goes on
		if e is InputEventKey:
			get_viewport().set_input_as_handled()
			if e.pressed and not e.echo:
				talkview.key(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			if not (talkview.panel.visible and talkview.panel.get_global_rect().has_point(e.position)):
				get_viewport().set_input_as_handled()
				talkview.advance()
		return
	if end_t > 0.0 and end_t < END_SECONDS - 0.5 and not ui_open() and ((e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed)):
		end_t = 0.0                                                     # any key or click puts the closing message away (it keeps its effect)
	if e is InputEventKey and e.pressed and not e.echo and playing and visible:
		if debug_open:                                                  # the debug panel: Esc or its key closes it, no other window key works
			if e.physical_keycode == KEY_ESCAPE or e.physical_keycode == Settings.keys.get("debug", KEY_F7):
				get_viewport().set_input_as_handled()
				toggle_debug()
			return
		if Settings.debug and e.physical_keycode == Settings.keys.get("debug", KEY_F7) and not ui_open():
			get_viewport().set_input_as_handled()
			toggle_debug()
			return
		if status_box != null and status_box.visible and e.physical_keycode == KEY_ESCAPE:     # Esc goes back from a skill's page, then closes
			get_viewport().set_input_as_handled()
			if learn_ask != "":                              # Esc first answers the open question
				learn_ask = ""
				_update_status()
			elif skill_page != "":
				open_skill("")
			else:
				toggle_status()
			return
		if map_open and e.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			toggle_map()
			return
		if e.physical_keycode == Settings.keys.get("map", KEY_M) and (map_open or _can_open_map()):
			get_viewport().set_input_as_handled()
			toggle_map()
			return
		if bag_open and e.physical_keycode == KEY_ESCAPE:               # Esc answers a question in the window first, else closes it
			get_viewport().set_input_as_handled()
			if not bagview.cancel_confirm():
				toggle_bag()
			return
		if shop_open:                                                   # Esc answers a question in the window first, else closes it; so does the talk key
			if e.physical_keycode == KEY_ESCAPE or (e.is_action_pressed("interact") and service.age_open > 0.2 and not service.confirming()):
				get_viewport().set_input_as_handled()
				if not (e.physical_keycode == KEY_ESCAPE and service.cancel_confirm()):
					close_shop()
				return
		if quest_open and e.physical_keycode == KEY_ESCAPE:             # Esc answers a question in the window first, else closes it
			get_viewport().set_input_as_handled()
			if not questview.cancel_confirm():
				toggle_quests()
			return
		if friends_open and e.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			toggle_friends()
			return
		if e.physical_keycode == Settings.keys.get("friends", KEY_K) and (friends_open or (not bag_open and not map_open and _can_open_map())):
			get_viewport().set_input_as_handled()
			toggle_friends()
			return
		if e.physical_keycode == Settings.keys.get("quests", KEY_J) and (quest_open or (not bag_open and not map_open and _can_open_map())):
			get_viewport().set_input_as_handled()
			toggle_quests()
			return
		if e.physical_keycode == Settings.keys.get("bag", KEY_I) and ((bag_open and not bagview.typing()) or (not bag_open and not map_open and _can_open_map())):
			get_viewport().set_input_as_handled()
			toggle_bag()
			return
	if e is InputEventMouseMotion:
		mouse_pos = e.position
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		mouse_pos = e.position
		if Pointer.mode() == Input.MOUSE_MODE_CAPTURED or not visible or (modal and modal.is_open()):
			return
		if hint_t > 0.0 and hint_rect.has_point(e.position):         # click the first-run hint to dismiss it
			hint_t = 0.0
			get_viewport().set_input_as_handled()
			return
		if bag_open or shop_open or quest_open or debug_open or friends_open:
			if not (friends_open and hover.get("kind", "") == "menu" and hover.get("id", "") == "friends"):
				return
		if hover.get("kind", "") == "quick":
			get_viewport().set_input_as_handled()
			player.use_quick()
		elif hover.get("kind", "") == "menu":
			get_viewport().set_input_as_handled()
			if hover.id == "status":
				toggle_status()
			elif hover.id == "map":
				toggle_map()
			elif hover.id == "bag" and _can_open_map() and not map_open:
				toggle_bag()
			elif hover.id == "quests" and (quest_open or (_can_open_map() and not map_open)):
				toggle_quests()
			elif hover.id == "friends" and (friends_open or (_can_open_map() and not map_open)):
				toggle_friends()

func toggle_status() -> void:
	status_box.visible = not status_box.visible
	skill_page = ""
	skill_hover = ""
	learn_ask = ""
	if status_box.visible:
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
		_update_status()
		Quests.flag(player, "status_open")
	else:
		if playing and not Engine.has_meta("no_capture"):
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)
		Quests.flag(player, "status_closed")

func _can_open_map() -> bool:
	return not ((status_box != null and status_box.visible) or (modal != null and modal.is_open()) or bag_open or shop_open or quest_open or debug_open or friends_open or talk_open) and player.dead_t < 0.0

# the Relationships window: the same freeze and keys as the quest log (K or Esc closes it)
func toggle_friends() -> void:
	friends_open = not friends_open
	if friends_open:
		friendview.open_window()
		player.ui_lock = true
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		friendview.close_window()
		player.ui_lock = false
		if playing and not Engine.has_meta("no_capture"):
			player.click_grace = 0.3
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# the talk window: never over another window; the player is held and the mouse freed, the talker turned to you and you a little aside of them
func open_talk(id: String, who: Node3D) -> void:
	if talk_open or ui_open() or player.ui_lock or player.dead_t >= 0.0:
		return
	var h := float(Sides.PEOPLE[id].h)
	_hold_talk()
	_face_talker(id, who)
	talkview.open_page(TalkView.talk_page(player, id), id, who, h)

# one line in the talk box, where a bubble would cover what is being read; the camera turns so you hide neither it nor who speaks
func say_note(who: String, line: String, read: Vector3, speaker: Node3D) -> void:
	if talk_open or ui_open() or player.ui_lock or player.dead_t >= 0.0:
		return
	_hold_talk()
	_face_note(read, speaker)
	talkview.open_page(TalkView.note_page(who, line))

# a letter read from the bag (bagview.gd): the bag closes, the words show in the same box
func read_letter(item: String) -> void:
	if talk_open or not Items.readable(item):
		return
	if bag_open:
		toggle_bag()
	if ui_open() or player.dead_t >= 0.0 or not player.read_item(item):
		return
	_hold_talk()
	player.pitch = -0.12
	talkview.open_page(TalkView.letter_page(item))

func _hold_talk() -> void:
	talk_open = true
	talk_release = 0
	talk_hp = player.stats.hp
	player.ui_lock = true
	player.velocity = Vector3.ZERO
	player.lock_target = null
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)

# the camera looks past your shoulder: they stand left of you on screen (right when a wall or another person is in that view)
func _face_talker(id: String, who: Node3D) -> void:
	var mentor: bool = who.has_meta("mentor") or id == "grimoire"
	if mentor:
		_step_back(who)
	var to: Vector3 = who.global_position - player.global_position
	var face := atan2(-to.x, -to.z)
	var turn := -TALK_TURN
	var worst := INF
	for t in [-TALK_TURN, TALK_TURN, -1.35, 1.35, -0.5, 0.5]:
		var cost := _view_cost(face + t, who)
		if mentor:
			cost += _overlap_cost(face + t, who)
		if cost < worst:
			worst = cost
			turn = t
		if cost <= 0.0:
			break
	player.yaw = face + turn
	player.pitch = -0.12
	if who.has_method("act"):
		who.face_dir = Vector3(-to.x, 0.0, -to.z)
		who.act("talk")
		if not who.has_meta("home_face"):
			who.set_meta("home_face", Basis(Vector3.UP, who.yaw) * Vector3.FORWARD)
	elif who.get_parent().has_method("face"):
		who.get_parent().face(id, player.global_position)

# walked right up to them, the lens cuts your head off or puts you over them: talk from a step further out, when nothing is in the way
func _step_back(who: Node3D) -> void:
	var out: Vector3 = player.global_position - who.global_position
	out.y = 0.0
	if out.length() >= 1.5 or out.length() < 0.05:
		return
	var dir: Vector3 = out.normalized()
	var from: Vector3 = who.global_position + Vector3.UP
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 2.1, 1, [player.get_rid()])
	if player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		var at: Vector3 = who.global_position + dir * 1.7
		player.global_position = Vector3(at.x, player.global_position.y, at.z)

# your body and the talker's side by side on screen, not one over the other, and the talker not off the edge (class mentors)
func _overlap_cost(yaw: float, who: Node3D) -> float:
	var back := Basis(Vector3.UP, yaw) * Vector3.BACK
	var cam: Vector3 = player.global_position + Basis(Vector3.UP, yaw) * Vector3.RIGHT * 0.5 + back * minf(_camera_room(yaw) - 0.3, 3.2)    # where cam.gd puts it
	var me := _bearing(cam, -back, player.global_position)
	var them := _bearing(cam, -back, who.global_position)
	var need := 0.0                                                   # the two half widths, as angles
	for at in [player.global_position, who.global_position]:
		need += atan(0.45 / maxf(Vector2(at.x - cam.x, at.z - cam.z).length(), 0.5))
	return maxf(need - absf(them - me), 0.0) * 20.0 + maxf(absf(them) - 0.7, 0.0) * 10.0

# the thing read and the speaker both beside you on screen, not behind you and not off the edge
func _face_note(read: Vector3, speaker: Node3D) -> void:
	var to: Vector3 = read - player.global_position
	var face := atan2(-to.x, -to.z)
	var turn := 0.0
	var worst := INF
	for t in [-TALK_TURN, TALK_TURN, -1.05, 1.05, -1.2, 1.2, -0.75, 0.75]:
		var yaw: float = face + t
		var back := Basis(Vector3.UP, yaw) * Vector3.BACK
		var cam: Vector3 = player.global_position + back * _camera_room(yaw)
		var at_read := _bearing(cam, -back, read)
		var at_who := _bearing(cam, -back, speaker.global_position)
		var cost := _view_cost(yaw, speaker) + maxf(0.24 - absf(at_read), 0.0) * 20.0 + maxf(0.14 - absf(at_who), 0.0) * 10.0 \
				+ maxf(absf(at_read) - 0.6, 0.0) * 10.0 + maxf(absf(at_who) - 0.85, 0.0) * 10.0 + _stall_cost(cam, [read, player.global_position])
		if cost < worst:
			worst = cost
			turn = t
	player.yaw = face + turn
	player.pitch = -0.12

# a market stall in the lens's way (they carry no collider for _camera_room to find)
func _stall_cost(cam: Vector3, seen: Array) -> float:
	var at := Vector2(cam.x, cam.z)
	var cost := 0.0
	for s in get_tree().get_nodes_in_group("view_block"):
		var n := s as Node3D
		var p := Vector2(n.global_position.x, n.global_position.z)
		for to in seen:
			var near := Geometry2D.get_closest_point_to_segment(p, at, Vector2(to.x, to.z))
			cost += maxf(2.3 - p.distance_to(near), 0.0) * 4.0
	return cost

# the angle on screen (radians, sideways) of a point from a lens looking along `fwd`
func _bearing(cam: Vector3, fwd: Vector3, at: Vector3) -> float:
	var d := at - cam
	return Vector2(fwd.x, fwd.z).angle_to(Vector2(d.x, d.z))

# how bad a talk view is: a wall close behind, or someone else near the lens or between it and the two of you
func _view_cost(yaw: float, who: Node3D) -> float:
	var room := _camera_room(yaw)
	var cost := maxf(2.5 - room, 0.0)
	var cam: Vector3 = player.global_position + Basis(Vector3.UP, yaw) * Vector3.BACK * room
	var at := Vector2(cam.x, cam.z)
	for s in get_tree().get_nodes_in_group("standee"):
		var n := s as Node3D
		if n == who or not n.is_visible_in_tree():
			continue
		var p := Vector2(n.global_position.x, n.global_position.z)
		cost += maxf(1.8 - p.distance_to(at), 0.0) * 2.0
		for to in [who.global_position, player.global_position]:
			var near := Geometry2D.get_closest_point_to_segment(p, at, Vector2(to.x, to.z))
			cost += maxf(0.7 - p.distance_to(near), 0.0)
	for s in get_tree().get_nodes_in_group("townsfolk"):             # passers-by: where they are and where their next steps take them
		var n := s as CharacterBody3D
		if not n.is_visible_in_tree():
			continue
		var p := Vector2(n.global_position.x, n.global_position.z)
		var ahead := p + Vector2(n.velocity.x, n.velocity.z) * 3.0
		cost += maxf(3.0 - Geometry2D.get_closest_point_to_segment(at, p, ahead).distance_to(at), 0.0) * 2.0
	return cost

# free metres from the player's head back along a camera yaw
func _camera_room(yaw: float) -> float:
	var from: Vector3 = player.global_position + Vector3.UP * 1.7
	var back := Basis(Vector3.UP, yaw) * Vector3.BACK
	var q := PhysicsRayQueryParameters3D.create(from, from + back * 3.6, 1, [player.get_rid()])
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	return from.distance_to(hit.position) if not hit.is_empty() else 3.6

func close_talk() -> void:
	if not talk_open:
		return
	var who: Node3D = talkview.node
	talkview.close_window()
	talk_open = false
	shop_closed_at = Engine.get_process_frames()
	talk_release = 2
	if who != null and is_instance_valid(who) and who.has_method("act"):
		who.face_dir = who.get_meta("home_face", Vector3.ZERO)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.v_offset = 0.0
	if playing and not Engine.has_meta("no_capture") and player.dead_t < 0.0:
		player.click_grace = 0.3
		Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

func _physics_process(_dt: float) -> void:
	if talk_release > 0:
		talk_release -= 1
		if talk_release == 0 and not ui_open():
			player.ui_lock = false

# the veteran has the player (veteran.gd), or his words are up
func _scene() -> bool:
	return modal != null and modal.has_method("scene_on") and modal.scene_on()

func _talking() -> bool:
	return talk_open or (modal != null and modal.has_method("talking") and modal.talking())

# the bag and Item Box window: like the map, the mouse is freed and the player stops; I or Esc closes it
# the quest log: the same freeze and keys as the bag (J or Esc closes it)
func toggle_quests() -> void:
	quest_open = not quest_open
	if quest_open:
		questview.open_log()
		player.ui_lock = true
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		questview.close_log()
		player.ui_lock = false
		if playing and not Engine.has_meta("no_capture"):
			player.click_grace = 0.3
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# the quest box, top left: each tracked quest's title with its objectives and counts (gold once it is finished); rebuilt when the quests or the UI scale change.
# Also sets quest_target (the map badge) from the tracked quests.
func _quest_tracker() -> void:
	var sig := hash([player.quest_rev, int(u * 100.0)])
	if sig == quest_seen:
		return
	quest_seen = sig
	for c in quest_box.get_children():
		quest_box.remove_child(c)
		c.queue_free()
	var q: Dictionary = player.quests
	for id in Quests.tracked(q):
		var done: bool = Quests.ready(q, id)
		var tl := _label(font_head, int(round(17.0 * u)), GOLD if done else Color(1.0, 0.95, 0.8), 4, quest_box)
		tl.text = Quests.title(id) + ("  (ready)" if done else "")
		var os := Quests.objectives(id)
		for i in Quests.shown(q, id):
			var o: Dictionary = os[i]
			var have := Quests.progress(q, id, i)
			var g := Quests.goal(o)
			var fin: bool = have >= g
			var l := _label(font, int(round(14.0 * u)), Color(1.0, 0.85, 0.4) if fin else Color(0.9, 0.94, 1.0), 3, quest_box)
			l.text = "  %s%s" % [Quests.line_text(id, i, fin), ("   %d/%d" % [have, g]) if g > 1 else ("   done" if fin else "")]
		if Quests.live.has(id) and Quests.live[id].has("line"):                                   # what only the world knows (the escort's client and its HP)
			var ll := _label(font, int(round(14.0 * u)), Color(0.7, 0.92, 1.0), 3, quest_box)
			ll.text = "  " + str(Quests.live[id].line)
		var gap := Control.new()
		gap.custom_minimum_size.y = 6.0 * u
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		quest_box.add_child(gap)
	quest_target = Quests.target(q)

func toggle_bag() -> void:
	bag_open = not bag_open
	if bag_open:
		bagview.open_bag()
		player.ui_lock = true
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		bagview.close_bag()
		player.ui_lock = false
		if playing and not Engine.has_meta("no_capture"):
			player.click_grace = 0.3
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# a shop window (talking to a shopkeeper, interior.gd): the mouse is freed and the player stops; Esc, the talk key or the X closes it
func open_shop(shop_id: String, greeting := "") -> void:
	if shop_open or debug_open:
		return
	shop_open = true
	service = shopview
	shopview.open_shop(shop_id, greeting)
	player.ui_lock = true
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)

# the priest's window (the church, interior.gd): the same freeze and the same keys as a shop's
func open_church(greeting := "") -> void:
	if shop_open or debug_open:
		return
	shop_open = true
	service = churchview
	churchview.open_church(greeting)
	player.ui_lock = true
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)

# the guild's quest board (guild.gd): the same freeze and keys as a shop's
func open_board() -> void:
	if shop_open or ui_open():
		return
	shop_open = true
	service = boardview
	boardview.open_board()
	player.ui_lock = true
	Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)

func close_shop() -> void:
	if not shop_open:
		return
	shop_open = false
	shop_closed_at = Engine.get_process_frames()
	if service == churchview:
		churchview.close_church()
	elif service == boardview:
		boardview.close_board()
	else:
		shopview.close_shop()
	player.ui_lock = false
	if playing and not Engine.has_meta("no_capture"):
		player.click_grace = 0.3
		Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# the debug panel (F7, only while debug mode is on): the same freeze and mouse as a shop window; never over another window
func toggle_debug() -> void:
	if not debug_open:
		if not Settings.debug or not playing or ui_open() or player.ui_lock or player.dead_t >= 0.0:
			return
		debug_open = true
		debugview.open_panel()
		player.ui_lock = true
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		debug_open = false
		debugview.close_panel()
		player.ui_lock = false
		if playing and not get_tree().paused and not Engine.has_meta("no_capture"):
			player.click_grace = 0.3
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# debug mode switched off: the panel, the overlay, the mark, god mode and the tier override all go
func debug_off() -> void:
	if debug_open:
		toggle_debug()
	debug_overlay = false
	debug_was = false
	debug_mark.visible = false
	debug_box.visible = false
	player.god = false
	player.tier_override = 0

func _build_debug() -> void:
	debug_mark = _label(font_head, 16, Color(1.0, 0.55, 0.35), 5)
	debug_mark.text = "DEBUG"
	debug_mark.visible = false
	debug_box = _box(Color(0.03, 0.05, 0.12, 0.7))
	(debug_box.get_theme_stylebox("panel") as StyleBoxFlat).set_content_margin_all(8)
	debug_box.visible = false
	debug_lbl = _label(font, 13, Color(0.85, 0.95, 1.0), 3, debug_box)

func _debug_tick(dt: float, vs: Vector2) -> void:
	if not Settings.debug:
		if debug_was:
			debug_off()
		return
	debug_was = true
	if debug_open and player.dead_t >= 0.0:
		toggle_debug()
	debug_mark.visible = playing
	debug_mark.add_theme_font_size_override("font_size", int(round(16.0 * u)))
	debug_mark.reset_size()
	var ms := debug_mark.size
	debug_mark.position = Vector2(map.position.x - ms.x - 8.0 * u, 18.0 * u) if map.visible else Vector2(vs.x - 24.0 * u - ms.x, 54.0 * u)   # indoors: under the gold
	debug_box.visible = debug_overlay and playing and not ui_open()
	if not debug_box.visible:
		debug_t = 0.0
		return
	debug_t -= dt
	if debug_t > 0.0:
		return
	debug_t = 0.25                                         # a few times a second is enough, and cheap
	debug_lbl.add_theme_font_size_override("font_size", int(round(13.0 * u)))
	debug_lbl.text = _debug_text()
	debug_box.reset_size()
	var th: float = quest_box.get_combined_minimum_size().y if quest_box.visible else 0.0
	debug_box.position = Vector2(24.0 * u, 20.0 * u + th + 8.0 * u)

func _debug_text() -> String:
	var p: Vector3 = player.global_position
	var acts: Array = []
	if player.atk_t >= 0.0:
		acts.append("attack " + str(player.atk_kind))
	if not player.cast.is_empty():
		acts.append("casting")
	if player.charge_t >= 0.0:
		acts.append("charging")
	if player.roll_t > 0.0:
		acts.append("rolling")
	if player.blocking:
		acts.append("blocking")
	if player.plunging:
		acts.append("plunge")
	if player.hurt_stun > 0.0:
		acts.append("stunned")
	if player.dead_t >= 0.0:
		acts.append("dead")
	return "FPS %d\nPos %.1f, %.1f, %.1f\nState %s   anim %s\nAction %s\nui_lock %s   on floor %s\nGod %s   spell tier %s" % [
		int(Engine.get_frames_per_second()), p.x, p.y, p.z, str(player.NAMES[player.st]), str(rig.ap.current_animation) if rig and rig.ap else "-",
		", ".join(acts) if not acts.is_empty() else "none", "yes" if player.ui_lock else "no", "yes" if player.is_on_floor() else "no",
		"on" if player.godded() else "off", str(player.tier_override) if player.tier_override > 0 else "own"]

# the full map: the mouse is freed and the player stops (like the guild window); M or Esc closes it
func toggle_map() -> void:
	map_open = not map_open
	map.modulate.a = 0.0 if map_open else 1.0          # the minimap would show under the full map's compass (.visible is the interiors')
	if map_open:
		_fog_tick(true)
		mapview.open_map()
		player.ui_lock = true
		Pointer.set_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		mapview.close_map()
		player.ui_lock = false
		if playing and not Engine.has_meta("no_capture"):
			player.click_grace = 0.3
			Pointer.set_mode(Input.MOUSE_MODE_CAPTURED)

# d: how far the thing is, for offers that compete (loot, herbs): the nearer one takes the prompt; otherwise the first offer wins
func offer(text: String, d := 0.0) -> void:
	if prompt_next == "" or (d > 0.0 and prompt_d > 0.0 and d < prompt_d):
		prompt_next = text
		prompt_d = d

func ui_open() -> bool:
	return (status_box != null and status_box.visible) or (modal != null and modal.is_open()) or map_open or bag_open or shop_open or quest_open or debug_open or friends_open or talk_open

# ── what is on screen (windows, popups and bubbles keep off it; tests check it) ──

# every HUD rect drawn this frame, by name
func ui_rects() -> Dictionary:
	var out := {}
	var vs := root.get_viewport_rect().size
	if not _talking():
		out["player_frame"] = _player_frame_rect(vs)
		if partner_shown:
			out["partner_frame"] = partner_rect
		var mb := Rect2()
		for h in hits_ui:
			var cr := Rect2(h.c - Vector2.ONE * float(h.r), Vector2.ONE * float(h.r) * 2.0).grow_side(SIDE_BOTTOM, 16.0 * u)
			mb = cr if not mb.has_area() else mb.merge(cr)
		if mb.has_area():
			out["menu_buttons"] = mb
	if target_shown:
		out["target_frame"] = target_rect
	if map.visible:
		out["minimap"] = map.get_global_rect()
	out["gold"] = gold_rect
	if act_rect.has_area() and not ui_open() and not _talking():
		out["skills"] = act_rect
	if feed.is_visible_in_tree():
		for i in feed.get_child_count():
			var c := feed.get_child(i) as Control
			if c != null and not c.is_queued_for_deletion():
				out["feed_%d" % i] = c.get_global_rect()
	if quest_box.visible:
		out["tracker"] = quest_box.get_global_rect()
	if prompt_rect.has_area():
		out["prompt"] = prompt_rect
	if banner_rect.has_area():
		out["banner"] = banner_rect
	if end_rect.has_area():
		out["end"] = end_rect
	if tip.visible:
		out["tooltip"] = tip.get_global_rect()
	var w := window_rect()
	if w.has_area():
		out["window"] = w
	if talk_open and talkview.panel.visible:
		out["talk_options"] = talkview.panel.get_global_rect()
	return out

func _player_frame_rect(vs: Vector2) -> Rect2:
	var g := _frame_geo(vs)
	var pc: Vector2 = g.o + Vector2(40.0, 52.0) * u                         # the portrait disc overhangs the panel
	return (g.pr as Rect2).merge(Rect2(pc - Vector2.ONE * 40.0 * u, Vector2.ONE * 80.0 * u))

# the open window's panel (empty when none)
func window_rect() -> Rect2:
	if status_box != null and status_box.visible:
		return status_box.get_global_rect()
	var d := desk_rect()
	if d.has_area():
		return d
	if map_open:
		return mapview.panel
	if bag_open:
		return bagview.win
	if shop_open:
		return service.window_rect()
	if quest_open:
		return questview.window_rect()
	if friends_open:
		return friendview.window_rect()
	if talk_open:
		return talkview.box.get_global_rect()
	return Rect2()

# the guild desk or appraisal panel
func desk_rect() -> Rect2:
	if modal != null and modal.has_method("panel_rect"):
		return modal.panel_rect()
	return Rect2()

class Late extends Node:
	var run: Callable
	func _process(_dt: float) -> void:
		run.call()

# every frame, for the few bubbles and popups alive: the camera and the player move after they appear
func _keep_text_clear() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not visible:
		return
	var bubbles := get_tree().get_nodes_in_group("bubble").filter(func(b): return b.is_visible_in_tree() and b.get_viewport() == get_viewport())
	var popups := get_tree().get_nodes_in_group("popup")
	if bubbles.is_empty() and popups.is_empty():
		return
	var body := Screen.body_rect(cam, player, 1.9)                   # a little over the townsman's height: hair
	var boxes: Array = []
	if feed.is_visible_in_tree():
		for c in feed.get_children():
			if not c.is_queued_for_deletion():
				boxes.append((c as Control).get_global_rect())
	var taken: Array = boxes + [body]
	var under: Array = [body]                                        # what a bubble is lifted over
	for n in get_tree().get_nodes_in_group("plate"):
		var pl := n as Label3D
		if Screen.shown(pl) and pl.get_viewport() == get_viewport():
			under.append(Screen.label_rect(cam, pl))
	for b in bubbles:
		var l := b as Label3D
		Screen.place_bubble(cam, l, under, boxes)
		if l.layers != 0:
			taken.append(Screen.label_rect(cam, l))
	for p in popups:
		var t := p as Label3D
		if t.is_visible_in_tree() and t.get_viewport() == get_viewport():
			# its box and a few pixels of rise: the tween moves it after this pass
			t.layers = 1 if Screen.clear(Screen.label_rect(cam, t).grow(3.0).grow_side(SIDE_TOP, 12.0), taken) else 0

# what a world popup keeps off (screen.gd): the player, speech bubbles, and where the message boxes are or are about to be
func world_obstacles() -> Array:
	var cam := get_viewport().get_camera_3d()
	var out: Array = []
	if cam == null or not visible:
		return out
	out.append(Screen.body_rect(cam, player))
	for b in get_tree().get_nodes_in_group("bubble"):
		var l := b as Label3D
		if Screen.shown(l) and l.get_viewport() == get_viewport():
			out.append(Screen.label_rect(cam, l))
	for n in get_tree().get_nodes_in_group("plate"):                    # name plates and HP bars over heads
		var pl := n as Label3D
		if Screen.shown(pl) and pl.get_viewport() == get_viewport():
			out.append(Screen.label_rect(cam, pl))
	var owners := get_tree().get_nodes_in_group("monsters") + get_tree().get_nodes_in_group("bars").map(func(b): return b.get_parent())
	for n in owners:
		if n.bar != null and n.bar.is_visible_in_tree() and n.get_viewport() == get_viewport():
			out.append(n.bar_rect(cam))
	for p in get_tree().get_nodes_in_group("popup"):                    # numbers still rising: text keeps off text
		var t := p as Label3D
		if t.is_visible_in_tree() and t.modulate.a > 0.3 and t.get_viewport() == get_viewport():
			out.append(Screen.label_rect(cam, t))
	var held: bool = (modal != null and modal.is_open()) or (status_box != null and status_box.visible) or ui_open()
	if not held and (not feed_items.is_empty() or not player.sys_queue.is_empty()):
		var top := feed.position.y
		var bottom := top + (feed.size.y if not feed_items.is_empty() else 0.0) + (mini(player.sys_queue.size(), FEED_MAX) + 1) * 52.0 * u
		var w := maxf(feed.size.x, 460.0 * u)
		out.append(Rect2(root.get_viewport_rect().size.x * 0.5 - w * 0.5, top, w, bottom - top))
	return out

# the room a window may use: under the target frame, left of the minimap and above the player's (and partner's) frame
# (w > 0: a centred window that narrow may reach the bottom of the screen if nothing down there is under it)
func free_area(w := 0.0) -> Rect2:
	var vs := root.get_viewport_rect().size
	var x0 := 8.0
	var x1: float = map.position.x - 8.0 if map.position.x > vs.x * 0.5 else vs.x - 8.0
	var y0: float = target_rect.end.y + 8.0 if target_shown else 8.0
	var y1 := _player_frame_rect(vs).position.y - 8.0
	var pv: Dictionary = player.partner_view()
	if not pv.is_empty():
		y1 = minf(y1, _partner_geo(vs).position.y - 8.0)
	if w > 0.0:
		var span := Rect2((vs.x - w) * 0.5, y1, w, vs.y - y1)
		var low: Array = [_player_frame_rect(vs)]
		for h in hits_ui:                                                # the round buttons, bottom right
			low.append(Rect2(h.c - Vector2.ONE * float(h.r), Vector2.ONE * float(h.r) * 2.0))
		if not pv.is_empty():
			low.append(_partner_geo(vs))
		if Screen.clear(span, low):
			y1 = vs.y - 8.0
	return Rect2(x0, y0, x1 - x0, y1 - y0)

# a window of w x h (at k = 1) in the free room: its scale and top left corner, as near the screen's centre as it can be
func fit_window(w: float, h: float) -> Dictionary:
	var vs := root.get_viewport_rect().size
	var a := free_area()
	var k := minf(minf(vs.x * 0.96 / w, vs.y * 0.94 / h), minf(a.size.x / w, a.size.y / h))
	k = clampf(k, 0.7, 1.5)
	return {"k": k, "o": place_in(a, Vector2(w, h) * k, vs).floor()}

# centred on the screen, pushed just far enough to stay inside the area
func place_in(a: Rect2, sz: Vector2, vs: Vector2) -> Vector2:
	return Vector2(clampf((vs.x - sz.x) * 0.5, a.position.x, maxf(a.end.x - sz.x, a.position.x)),
		clampf((vs.y - sz.y) * 0.5, a.position.y, maxf(a.end.y - sz.y, a.position.y)))

# ── drawing helpers ────────────────────────────────────────────────────────

func _t(pos: Vector2, s: String, size: float, col: Color, f: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	var fnt: Font = f if f else font
	var fs := int(round(size))
	cv.draw_string_outline(fnt, pos, s, align, w, fs, maxi(2, int(round(size * 0.2))), Color(0, 0, 0, 0.75 * col.a))
	cv.draw_string(fnt, pos, s, align, w, fs, col)

func _tc(cx: float, y: float, s: String, size: float, col: Color, f: Font = null) -> void:        # centred on cx
	_t(Vector2(cx - 120.0 * u, y), s, size, col, f, HORIZONTAL_ALIGNMENT_CENTER, 240.0 * u)

func _panel(r: Rect2, rim := Color(0, 0, 0, 0), bg := Color(0, 0, 0, 0)) -> void:
	var sb := sb_panel
	if rim.a > 0.0 or bg.a > 0.0:
		sb = sb_panel.duplicate()
		if rim.a > 0.0:
			sb.border_color = rim
		if bg.a > 0.0:
			sb.bg_color = bg
	cv.draw_style_box(sb, r)

func _bar(r: Rect2, frac: float, col: Color, label: String, size: float) -> void:
	cv.draw_style_box(sb_bar, r)
	frac = clampf(frac, 0.0, 1.0)
	if frac > 0.0:
		var fw := maxf(r.size.x * frac, 8.0)
		sb_fill.bg_color = col.darkened(0.25)
		cv.draw_style_box(sb_fill, Rect2(r.position + Vector2(1, 1), Vector2(fw - 2.0, r.size.y - 2.0)))
		cv.draw_rect(Rect2(r.position + Vector2(3, 2), Vector2(maxf(fw - 6.0, 1.0), r.size.y * 0.36)), Color(1, 1, 1, 0.2))
	if label != "":
		_t(Vector2(r.position.x + 5.0 * u, r.position.y + r.size.y * 0.5 + size * 0.36), label, size, Color(1, 1, 1, 0.95), font, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10.0 * u)

# a small key cap: the key name in a rounded box, centred on (cx, cy)
func _cap(cx: float, cy: float, s: String, size: float, col := Color(1, 0.92, 0.7)) -> float:
	var fs := int(round(size))
	var w := maxf(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 10.0 * u, size + 8.0 * u)
	var h := size + 8.0 * u
	cv.draw_style_box(sb_cap, Rect2(cx - w * 0.5, cy - h * 0.5, w, h))
	cv.draw_string(font, Vector2(cx - w * 0.5, cy + size * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, w, fs, col)
	return w

# a lit disc tinted by `col`, with a dark rim underneath and a thin ring on top
func _disc(c: Vector2, r: float, col: Color, ring: Color, ring_w: float, alpha := 1.0) -> void:
	cv.draw_circle(c + Vector2(0, 2.0 * u), r + 1.5 * u, Color(0, 0, 0, 0.38 * alpha))
	cv.draw_circle(c, r + 0.5, Color(0.03, 0.04, 0.09, alpha))
	cv.draw_texture_rect(disc_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col.r, col.g, col.b, alpha))
	cv.draw_arc(c, r - ring_w * 0.5, 0.0, TAU, 56, ring, ring_w, true)

func _icon(c: Vector2, id: String, size: float, a := 1.0) -> void:
	var t := Icons.tex(id)
	if t == null:
		return
	var rc := Rect2(c - Vector2(size, size) * 0.5, Vector2(size, size))
	cv.draw_texture_rect(t, Rect2(rc.position + Vector2(0.8, 1.6) * u, rc.size), false, Color(0, 0, 0, 0.5 * a))
	cv.draw_texture_rect(t, rc, false, Color(1, 1, 1, a))

# the dark clock-wheel over a circle: `left` (0-1) is the part still to wait; it drains clockwise from 12 o'clock
func _sweep(c: Vector2, r: float, left: float, col: Color) -> void:
	if left <= 0.0:
		return
	var a0 := -PI * 0.5 + (1.0 - left) * TAU
	var steps := maxi(int(48.0 * left) + 2, 3)
	var pts := PackedVector2Array([c])
	for i in steps + 1:
		var a := a0 + (TAU - (1.0 - left) * TAU) * float(i) / float(steps)
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	cv.draw_colored_polygon(pts, col)
	cv.draw_line(c, c + Vector2(cos(a0), sin(a0)) * r, Color(1, 1, 1, 0.35), 1.2)

func _key(action: String) -> String:
	var S = load("res://scripts/settings.gd")
	return S.key_name(action).to_upper()

# ── the HUD canvas ─────────────────────────────────────────────────────────

func _draw_ui() -> void:
	cv = ui
	hits_ui = []
	var vs := ui.size
	if map_open:                                     # the top right and the top middle are the full map's (compass, title)
		gold_rect = Rect2()
	else:
		_draw_gold(vs)
	if not _talking():                               # the dialogue box has the bottom of the screen
		_draw_frame(vs)
		_draw_partner(vs)
	if not map_open:
		_draw_target(vs)
		_draw_tame(vs)
	if not _talking():
		_draw_menu_buttons(vs)
	if not ui_open() and not _talking():
		if tut_text == "":
			_draw_hint(vs)
		else:
			hint_rect = Rect2()
	banner_rect = Rect2()
	if tut_text != "" and not _talking() and (not ui_open() or (status_box != null and status_box.visible)):
		_draw_banner(vs)
	end_rect = Rect2()
	if end_t > 0.0 and not ui_open() and not _talking():
		_draw_end(vs)
	hits = hits_ui + hits_act

# the skill circles and the basic actions (not while a window is open)
func _draw_act() -> void:
	cv = ui_act
	hits_act = []
	if not ui_open() and not _talking():
		_draw_actions(ui_act.size)
	hits = hits_ui + hits_act

# the bars: the player's, and the target's
func _draw_bars() -> void:
	cv = ui_bars
	if _talking():
		return
	var vs := ui_bars.size
	var g := _frame_geo(vs)
	var st = player.stats
	var o: Vector2 = g.o
	var x: float = g.x
	var bw: float = g.bw
	var hpf: float = clampf(st.hp / st.max_hp(), 0.0, 1.0)
	_bar(Rect2(x, o.y + 39.0 * u, bw, 15.0 * u), hpf, Color("57b04a") if hpf > 0.3 else Color("d83a3a"), "%d / %d" % [int(ceilf(st.hp)), int(st.max_hp())], 11.5 * u)
	var hw := (bw - 5.0 * u) * 0.5
	_bar(Rect2(x, o.y + 57.0 * u, hw, 13.0 * u), st.mp / st.max_mp(), Color("3d7fe0"), "%d / %d" % [int(st.mp), int(st.max_mp())], 10.5 * u)
	_bar(Rect2(x + hw + 5.0 * u, o.y + 57.0 * u, hw, 13.0 * u), st.sp / st.max_sp(), Color("e8b820"), "%d / %d" % [int(st.sp), int(st.max_sp())], 10.5 * u)
	var xr := Rect2(x, o.y + 76.0 * u, bw, 5.0 * u)
	cv.draw_rect(xr, Color(0, 0, 0, 0.5))
	cv.draw_rect(Rect2(xr.position, Vector2(xr.size.x * clampf(float(st.xp) / float(st.xp_next()), 0.0, 1.0), xr.size.y)), Color("8fd8ff"))
	var pv: Dictionary = player.partner_view()
	if not pv.is_empty():
		var pr := _partner_geo(vs)
		var bx := pr.position.x + 46.0 * u
		var br := Rect2(bx, pr.position.y + 23.0 * u, pr.end.x - 10.0 * u - bx, 13.0 * u)
		var pf: float = clampf(float(pv.hp) / maxf(float(pv.max), 1.0), 0.0, 1.0)
		if pv.fainted:
			_bar(br, 0.0, Color("5a6a5a"), "Fainted %d s" % int(ceilf(float(pv.left))), 10.5 * u)
		else:
			_bar(br, pf, Color("57b04a") if pf > 0.3 else Color("d83a3a"), "%d / %d" % [int(ceilf(float(pv.hp))), int(pv.max)], 10.0 * u)
	var t = _target_now()
	if t != null:
		var w := 280.0 * u
		var r := Rect2(vs.x * 0.5 - w * 0.5, 14.0 * u, w, 50.0 * u)
		var hp: float = t.stats.hp
		var mx: float = t.stats.max_hp()
		_bar(Rect2(r.position.x + 12.0 * u, r.position.y + 29.0 * u, w - 24.0 * u, 13.0 * u), hp / mx, Color("d83a3a"), "%d / %d" % [int(ceilf(hp)), int(mx)], 10.5 * u)

# what each canvas needs to be drawn again for. The still ones are drawn when what they show changed (a signature of the numbers, flags and
# names they read, bars to the pixel) or REDRAW_MAX seconds passed; the cooldown layer runs while a sweep or a ready pulse does.
func _refresh(vs: Vector2, bar: Array, dt: float) -> void:
	var st = player.stats
	var open := ui_open()
	var t = _target_now()
	var base := [int(vs.x), int(vs.y), int(u * 100.0), open]
	# main canvas
	var q: String = player.quick
	var qn := 0
	var qok := false
	var qany = 0
	if q != "":
		qn = player.inv.count_all(q)
		qok = qn > 0 and Items.can_use(q, player) == ""
	else:
		qany = player.inv.box_rev
		for sl in player.inv.slots:
			if sl != null:
				qany = hash([qany, sl.id])
	var tsig = 0
	if t != null:
		tsig = [t.get_instance_id(), t.stats.level, str(t.kind), t.spec.get("big", false)]
		if player.cheat == "appraisal":
			tsig.append(int(ceilf(t.stats.hp)))
	var pv: Dictionary = player.partner_view()                        # the partner frame: what it shows (the bar is on ui_bars)
	var psig = 0
	if not pv.is_empty():
		psig = [str(pv.kind), int(pv.level), pv.fainted]
	var s1 := hash([base, int(player.money), st.cls, st.level, st.points, str(player.player_name), st.hp > 0.0, tsig, aim_shown, prompt, tame_pct,
			str(hover.get("kind", "")), str(hover.get("id", "")), player.skill_rev, tut_text, int(end_t * 20.0), status_box.visible, map_open, bag_open, quest_open, friends_open, _talking(), map.visible, md != null and md.done, hash(Settings.keys), q, qn, qok, qany, psig])
	var force: bool = player.cash_t > 0.0 or (hint_t > 0.0 and tut_text == "")
	if force:
		s1 = hash([s1, Engine.get_process_frames()])
	ui_age += dt
	if s1 != ui_sig or ui_age >= REDRAW_MAX:
		ui_sig = s1
		ui_age = 0.0
		ui.queue_redraw()
	# bars: to the pixel (a pixel of the longest bar is about 1/200)
	var hpm: float = maxf(st.max_hp(), 1.0)
	var mpm: float = maxf(st.max_mp(), 1.0)
	var spm: float = maxf(st.max_sp(), 1.0)
	var s2 := hash([base, int(ceilf(st.hp)), int(hpm), int(st.hp / hpm * 400.0), int(st.mp), int(mpm), int(st.mp / mpm * 400.0), int(st.sp), int(spm), int(st.sp / spm * 400.0),
			int(st.xp), int(st.xp_next()), _talking()])
	if t != null:
		s2 = hash([s2, t.get_instance_id(), int(ceilf(t.stats.hp)), int(t.stats.hp / maxf(t.stats.max_hp(), 1.0) * 400.0)])
	if not pv.is_empty():
		s2 = hash([s2, int(ceilf(float(pv.hp))), int(pv.max), int(float(pv.hp) / maxf(float(pv.max), 1.0) * 200.0), int(ceilf(float(pv.left)))])
	bars_age += dt
	if s2 != bars_sig or bars_age >= REDRAW_MAX:
		bars_sig = s2
		bars_age = 0.0
		ui_bars.queue_redraw()
	# the circles: their discrete states; a running cooldown or pulse is the cd layer's business
	var s3 := hash([base, st.cls, str(st.weapon_kind), hash(Settings.keys), player.atk_t >= 0.0, str(player.atk_kind), player.blocking, player.roll_t > 0.0, st.sp < 20.0, _talking()])
	var running := not pulses.is_empty()
	for e in bar:
		var id: String = e[0]
		var a: Dictionary = e[1]
		if id == "":
			s3 = hash([s3, 0])
			continue
		var cd: float = float(player.art_cd.get(id, 0.0))
		var afford: bool = st.sp >= float(a.get("sp", 0)) and st.mp >= float(a.get("mp", 0)) * st.mp_cost()
		s3 = hash([s3, id, cd > 0.0, pulses.has(id), afford, a.get("todo", false)])
		running = running or cd > 0.0
	act_age += dt
	if s3 != act_sig or act_age >= REDRAW_MAX:
		act_sig = s3
		act_age = 0.0
		ui_act.queue_redraw()
	if running or cd_was:                              # once more after the last one ends, to clear the layer
		ui_cd.queue_redraw()
	cd_was = running

# the monster the target frame shows: the lock-on, else the one the aim assist has (null when none)
func _target_now():
	if player.lock_target != null and is_instance_valid(player.lock_target) and player.lock_target.alive():
		return player.lock_target
	if aim_shown and player.aim_mon != null and is_instance_valid(player.aim_mon) and player.aim_mon.alive():
		return player.aim_mon
	return null

func _draw_gold(vs: Vector2) -> void:
	var cx := map.position.x + map.size.x * 0.5
	var y := map.position.y + map.size.y + 8.0 * u
	var s := "%d G" % int(player.money)
	var fs := int(round(20.0 * u))
	var tw := font_money.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := tw + 44.0 * u
	var r := Rect2(cx - w * 0.5, y, w, 30.0 * u)
	gold_rect = r
	if map.visible:
		_panel(r)
		var coin := Vector2(r.position.x + 15.0 * u, y + 15.0 * u)
		cv.draw_circle(coin, 7.5 * u, Color(0.55, 0.38, 0.05))
		cv.draw_circle(coin, 6.2 * u, Color(1.0, 0.82, 0.28))
		cv.draw_arc(coin, 3.4 * u, 0.0, TAU, 20, Color(0.72, 0.5, 0.08), 1.3 * u, true)
		_t(Vector2(r.position.x + 28.0 * u, y + 21.5 * u), s, 20.0 * u, Color(1.0, 0.86, 0.4), font_money)
		var ct: float = player.cash_t
		if ct > 0.0:
			_t(Vector2(r.position.x + 28.0 * u, y + 52.0 * u), "+%d G" % int(player.cash_add), 17.0 * u, Color(1.0, 0.93, 0.6, clampf(ct / 0.5, 0.0, 1.0)), font_money)
	else:
		var r2 := Rect2(vs.x - 24.0 * u - w, 18.0 * u, w, 30.0 * u)           # indoors (no map): the gold sits top right on its own
		gold_rect = r2
		_panel(r2)
		var coin := Vector2(r2.position.x + 15.0 * u, r2.position.y + 15.0 * u)
		cv.draw_circle(coin, 7.5 * u, Color(0.55, 0.38, 0.05))
		cv.draw_circle(coin, 6.2 * u, Color(1.0, 0.82, 0.28))
		_t(Vector2(r2.position.x + 28.0 * u, r2.position.y + 21.5 * u), s, 20.0 * u, Color(1.0, 0.86, 0.4), font_money)

# where the player frame sits: its corner, the left edge of its bars and their width
func _frame_geo(vs: Vector2) -> Dictionary:
	var o := Vector2(24.0 * u, vs.y - 24.0 * u - 100.0 * u)
	var pr := Rect2(o + Vector2(32.0, 10.0) * u, Vector2(298.0, 84.0) * u)
	var x := o.x + 90.0 * u
	return {"o": o, "pr": pr, "x": x, "bw": pr.end.x - 10.0 * u - x}

# bottom left: portrait, name, class and level (the bars are on ui_bars)
func _draw_frame(vs: Vector2) -> void:
	var st = player.stats
	var g := _frame_geo(vs)
	var o: Vector2 = g.o
	var pr: Rect2 = g.pr
	_panel(pr)
	var cls: String = st.cls
	var col := Icons.class_color(cls)
	var pc := o + Vector2(40.0, 52.0) * u
	_disc(pc, 38.0 * u, col, Color(GOLD.r, GOLD.g, GOLD.b, 0.9), 2.5 * u)
	_icon(pc, Icons.emblem(cls), 46.0 * u)
	rank_badge_rect = Rect2()
	stat_badge_rect = Rect2()
	if player.guild.has("rank"):                                          # registered: the guild rank, a disc at the portrait's bottom left (the stat badge is bottom right)
		var rk := str(player.guild.rank)
		var rc := pc + Vector2(-28.0, 28.0) * u
		var rcol: Color = RANK_COLORS.get(rk, RANK_COLORS.F)
		cv.draw_circle(rc, 12.0 * u, Color(0.1, 0.07, 0.02))
		cv.draw_circle(rc, 11.0 * u, GOLD)
		cv.draw_circle(rc, 8.8 * u, rcol)
		_tc(rc.x, rc.y + 5.0 * u, rk, 13.0 * u, Color(1, 1, 1) if rk != "B" and rk != "A" else Color(0.15, 0.08, 0.0), font_head)
		rank_badge_rect = Rect2(rc - Vector2(12.0, 12.0) * u, Vector2(24.0, 24.0) * u)
	if st.points > 0:                                                     # unspent stat points: a gold badge on the portrait
		var bc := pc + Vector2(28.0, 28.0) * u
		stat_badge_rect = Rect2(bc - Vector2(11.0, 11.0) * u, Vector2(22.0, 22.0) * u)
		cv.draw_circle(bc, 11.0 * u, Color(0.1, 0.07, 0.02))
		cv.draw_circle(bc, 9.5 * u, GOLD)
		_tc(bc.x, bc.y + 4.2 * u, "+%d" % mini(st.points, 99), 11.5 * u, Color(0.15, 0.08, 0.0), font)
	var x: float = g.x
	var bw: float = g.bw
	var nm: String = player.player_name if player.player_name != "" else "Adventurer"
	_t(Vector2(x, o.y + 30.0 * u), nm, 16.0 * u, Color(1, 0.95, 0.82), font_head, HORIZONTAL_ALIGNMENT_LEFT, bw * 0.6)
	var cname: String = str(st.info().get("name", ""))
	_t(Vector2(x, o.y + 30.0 * u), "Lv %d %s" % [st.level, cname], 14.0 * u, Color(0.72, 0.88, 1.0), font, HORIZONTAL_ALIGNMENT_RIGHT, bw)

# the partner frame: above the player's own (the bottom of the screen has no room below it); only for the Tamer line with a partner
func _partner_geo(vs: Vector2) -> Rect2:
	var pr: Rect2 = _frame_geo(vs).pr
	var h := 42.0 * u
	return Rect2(pr.position.x, pr.position.y - 5.0 * u - h, 236.0 * u, h)

# a paw print: one pad and four toes
func _paw(c: Vector2, r: float, col: Color) -> void:
	cv.draw_circle(c + Vector2(0, r * 0.3), r * 0.5, col)
	for k in 4:
		cv.draw_circle(c + Vector2(-0.62 + k * 0.41, -0.32 - (0.2 if k == 1 or k == 2 else 0.0)) * r, r * 0.2, col)

func _draw_partner(vs: Vector2) -> void:
	var v: Dictionary = player.partner_view()
	partner_shown = not v.is_empty()
	if v.is_empty():
		partner_rect = Rect2()
		return
	var r := _partner_geo(vs)
	partner_rect = r
	var fainted: bool = v.fainted
	_panel(r, Color(0.45, 0.85, 0.5, 0.55))
	var c := r.position + Vector2(24.0, 21.0) * u
	var col: Color = Tamer.KIND_COL.get(str(v.kind), Color("a8a8b8"))
	_disc(c, 16.0 * u, col.darkened(0.35) if fainted else col, Color(0.55, 0.95, 0.6, 0.9), 2.0 * u)
	_paw(c, 10.0 * u, Color(1, 1, 1, 0.55 if fainted else 0.92))
	_t(Vector2(r.position.x + 46.0 * u, r.position.y + 17.0 * u), Tamer.name_of(str(v.kind)), 14.0 * u, Color(0.78, 0.95, 0.8, 0.7 if fainted else 1.0), font_head, HORIZONTAL_ALIGNMENT_LEFT, r.size.x * 0.55)
	_t(Vector2(r.position.x + 46.0 * u, r.position.y + 17.0 * u), "Lv %d" % int(v.level), 13.0 * u, Color(1.0, 0.8, 0.5), font, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 56.0 * u)

# top centre: the monster you are locked on to, or the one the aim assist has (its bar is on ui_bars)
func _draw_target(vs: Vector2) -> void:
	var t = _target_now()
	target_shown = t != null
	if t == null:
		target_name = ""
		target_rect = Rect2()
		appraisal_text = ""
		return
	var w := (340.0 if t.spec.has("name") else 280.0) * u              # a named monster (Brann) has a longer name and his rank
	var r := Rect2(vs.x * 0.5 - w * 0.5, 14.0 * u, w, 50.0 * u)
	target_rect = r
	var big: bool = t.spec.get("big", false)
	_panel(r, Color(0.95, 0.42, 0.36, 0.5))
	target_name = str(t.spec.get("name", str(t.kind).capitalize()))             # a named monster (Brann) shows his name and rank
	_t(Vector2(r.position.x + 12.0 * u, r.position.y + 22.0 * u), target_name + ("  (boss)" if big else ""), 15.0 * u, Color(1, 0.93, 0.85), font_head, HORIZONTAL_ALIGNMENT_LEFT, w * 0.65)
	_t(Vector2(r.position.x + 12.0 * u, r.position.y + 22.0 * u), "Lv %d%s" % [t.stats.level, (" (Rank %s)" % t.spec.rank) if t.spec.has("rank") else ""], 14.0 * u, Color(1.0, 0.8, 0.5), font, HORIZONTAL_ALIGNMENT_RIGHT, w - 24.0 * u)
	appraisal_text = ""
	if player.cheat == "appraisal":
		_draw_appraisal(t, r)

# what a kill of this kind may leave (loot.gd's tables; the stone by its level)
func _drop_names(t) -> String:
	var out: Array = []
	for e in Loot.TABLES.get(t.kind, []):
		var id: String = Items.stone_for(t.stats.level) if e[0] == "stone" else str(e[0])
		out.append(Items.item_name(id))
	if Loot.GEAR.has(t.kind):
		out.append("a piece of gear")
	return "nothing" if out.is_empty() else ", ".join(PackedStringArray(out))

# Appraisal+: level, exact HP and the possible drops, wrapped in a panel joined under the target frame
func _draw_appraisal(t, r: Rect2) -> void:
	var lines: Array = ["Appraisal: Lv %d   HP %d / %d" % [t.stats.level, int(ceilf(t.stats.hp)), int(t.stats.max_hp())]]
	var cur := "Drops:"
	for word in _drop_names(t).split(" "):
		var next := cur + " " + word
		if font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(13.0 * u))).x > r.size.x - 24.0 * u:
			lines.append(cur)
			cur = word
		else:
			cur = next
	lines.append(cur)
	appraisal_text = "\n".join(PackedStringArray(lines))
	var a := Rect2(r.position.x, r.end.y + 3.0 * u, r.size.x, (lines.size() * 17.0 + 10.0) * u)
	_panel(a, Color(1.0, 0.84, 0.48, 0.55))
	for i in lines.size():
		_t(Vector2(a.position.x + 12.0 * u, a.position.y + (18.0 + i * 17.0) * u), lines[i], 13.0 * u, Color(1.0, 0.93, 0.75), font)
	target_rect = r.merge(a)                       # the messages and the tame chance keep clear of both

# a Tamer with Tame on the bar sees the chance on the monster locked or under the crosshair, when it could be tamed from here
func _tame_update(dt: float) -> void:
	tame_t -= dt
	if tame_t > 0.0:
		return
	tame_t = 0.25
	tame_pct = -1
	if not playing or ui_open() or player.dead_t >= 0.0 or not Tamer.line(player.stats.cls) or player.stats.proficiency() < 1.0:
		return
	if not player.arts_bar().any(func(e): return e[0] == "tame"):
		return
	var was_mon = player.aim_mon if is_instance_valid(player.aim_mon) else null    # pick_target re-aims: leave the player's aim as it was
	var was_ray: Vector3 = player.aim_ray
	var m = Tamer.pick_target(player)
	player.aim_mon = was_mon
	player.aim_ray = was_ray
	if m != null and not m.tamed and Tamer.refusal(m) == "" and m.global_position.distance_to(player.global_position) <= Tamer.TAME_RANGE + float(m.radius):
		tame_pct = roundi(Tamer.chance_for(player, m) * 100.0)

# beside the target frame (the messages are under it), else right of the crosshair (your character is to its left)
func _draw_tame(vs: Vector2) -> void:
	tame_rect = Rect2()
	if tame_pct < 0 or ui_open():
		return
	var s := "Tame %d%%" % tame_pct
	var fs := 15.0 * u
	var w := font_head.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(fs))).x + 24.0 * u
	var h := 30.0 * u
	if target_shown:
		tame_rect = Rect2(target_rect.end.x + 6.0 * u, target_rect.position.y + (target_rect.size.y - h) * 0.5, w, h)
	else:
		var c: Vector2 = player.aim_screen()
		tame_rect = Rect2(c.x + 32.0 * u, c.y - h * 0.5, w, h)
	_panel(tame_rect, Color(0.45, 0.85, 0.5, 0.55))
	_t(tame_rect.position + Vector2(12.0 * u, 20.0 * u), s, fs, Color(0.78, 0.95, 0.8), font_head)

# the arts on the bar (none for an Adventurer until a tree art is learned)
func _art_bar() -> Array:
	return player.arts_bar() if player.stats.cls != "" else []

# where the skill circles and the basic actions sit
func _act_geo(vs: Vector2, bar: Array) -> Dictionary:
	var n := bar.size()
	var r := 30.0 * u
	var gap := 9.0 * u
	var rb := 19.0 * u
	var total := 0.0
	if n > 0:
		total = n * r * 2.0 + (n - 1) * gap + maxi((n - 1) / 3, 0) * 10.0 * u
	var bow: bool = Icons.Classes.is_bow(str(player.stats.weapon_kind))        # archers: the attack circle is a shot, and V strikes with the bow
	var ids: Array = ["shoot", "strike", "block", "dodge"] if bow else ["attack", "block", "dodge"]
	var bw := ids.size() * rb * 2.0 + (ids.size() - 1) * 9.0 * u
	var x0 := vs.x * 0.5 - (total * 0.5 if n > 0 else bw * 0.5)
	return {"n": n, "r": r, "gap": gap, "cy": vs.y - 66.0 * u, "rb": rb, "total": total, "ids": ids, "x0": x0}

func _slot_c(g: Dictionary, i: int) -> Vector2:
	return Vector2(float(g.x0) + float(g.r) + i * (float(g.r) * 2.0 + float(g.gap)) + (i / 3) * 10.0 * u, float(g.cy))

# bottom centre: round skill buttons (the arts of the class line, three per class), then the basic actions
func _draw_actions(vs: Vector2) -> void:
	slot_info = []
	act_rect = Rect2()
	var bar := _art_bar()
	var g := _act_geo(vs, bar)
	var n: int = g.n
	var r: float = g.r
	var rb: float = g.rb
	var cy: float = g.cy
	var ids: Array = g.ids
	var st = player.stats
	for i in n:
		_draw_slot(_slot_c(g, i), r, bar[i][0], bar[i][1], i)
	var bx: float = (float(g.x0) + float(g.total) + 22.0 * u) if n > 0 else float(g.x0)
	var k := 0
	for id in ids:
		var b: Dictionary = BASICS[id]
		var c := Vector2(bx + rb + k * (rb * 2.0 + 9.0 * u), cy + (r - rb))
		k += 1
		var active := false
		var dim := false
		var key := ""
		match id:
			"attack":
				active = player.atk_t >= 0.0
				key = "LMB"
			"shoot":
				active = player.atk_t >= 0.0 and player.atk_kind == "shot"
				key = "LMB"
			"strike":
				active = player.atk_t >= 0.0 and player.atk_kind == "bowstrike"
				key = _key("bow_strike")
			"block":
				active = player.blocking
				key = "RMB"
			"dodge":
				active = player.roll_t > 0.0
				dim = st.sp < 20.0
				key = _key("dodge")
		var col: Color = b.col
		if dim:
			col = col.lerp(Color(0.35, 0.37, 0.42), 0.8)
		_disc(c, rb, col, Color(1, 0.9, 0.55, 0.95) if active else Color(col.r, col.g, col.b, 0.9).lightened(0.35), (2.6 if active else 1.8) * u)
		_icon(c, {"shoot": "charged_shot", "strike": "attack"}.get(id, id), rb * 1.15, 0.55 if dim else 1.0)
		_tc(c.x, c.y + rb + 13.0 * u, key, 11.0 * u, Color(0.85, 0.92, 1.0) if not dim else Color(1.0, 0.5, 0.45))
		hits_act.append({"kind": "basic", "id": id, "c": c, "r": rb})
	for hh in hits_act:                                                    # the circles with their caps above and costs under them
		var cr := Rect2(hh.c - Vector2.ONE * (float(hh.r) + 8.0 * u), Vector2.ONE * (float(hh.r) + 8.0 * u) * 2.0).grow_side(SIDE_BOTTOM, 8.0 * u)
		act_rect = cr if not act_rect.has_area() else act_rect.merge(cr)

# a circle with its cooldown or ready pulse running is finished on ui_cd, over this one: its cap, tier pip and cost go there too, on top of the sweep
func _slot_over(id: String, a: Dictionary) -> bool:
	return id != "" and not a.get("todo", false) and (float(player.art_cd.get(id, 0.0)) > 0.0 or float(pulses.get(id, 0.0)) > 0.0)

func _draw_slot(c: Vector2, r: float, id: String, a: Dictionary, i: int) -> void:
	var todo: bool = a.get("todo", false) or id == ""
	var info := {"id": id, "icon": "", "cd": 0.0, "sweep": 0.0, "dim": false, "locked": todo}
	if id == "":                                                          # an empty place in the line: a faint ring
		_disc(c, r, Color(0.2, 0.22, 0.3), Color(0.5, 0.55, 0.65, 0.25), 1.5 * u, 0.25)
		slot_info.append(info)
		return
	var iconid := str(a.get("icon", Icons.slug(id)))
	info.icon = iconid
	var cd: float = float(player.art_cd.get(id, 0.0))
	var key := _key("art%d" % (i + 1))
	if todo:                                                              # not built yet: a faint locked circle
		var lc := Icons.class_color(str(a.get("class", "")))
		_disc(c, r, lc.lerp(Color(0.25, 0.27, 0.33), 0.75), Color(0.6, 0.66, 0.78, 0.35), 1.5 * u, 0.4)
		_icon(c, iconid, r * 1.2, 0.3)
		_cap(c.x - r * 0.72, c.y - r * 0.72, key, 10.5 * u, Color(0.7, 0.75, 0.85, 0.7))
		hits_act.append({"kind": "art", "id": id, "a": a, "c": c, "r": r, "i": i})
		slot_info.append(info)
		return
	var mp_need: float = player.art_mp(a)
	var sp_need: float = float(a.sp)
	var afford: bool = player.stats.sp >= sp_need and player.stats.mp >= mp_need
	var col := Icons.art_color(id, str(a.get("class", "")))
	var ring := col.lightened(0.45)
	var ready := cd <= 0.0 and afford
	if not afford:                                                        # can't pay: dimmed and desaturated
		col = col.lerp(Color(0.34, 0.36, 0.41), 0.82)
		ring = Color(0.5, 0.53, 0.6, 0.8)
	elif cd > 0.0:
		ring = col.lerp(Color(0.3, 0.32, 0.4), 0.5)
	if ready:
		cv.draw_arc(c, r + 3.0 * u, 0.0, TAU, 56, Color(col.r, col.g, col.b, 0.3), 4.0 * u, true)      # a soft glow: ready to use
	_disc(c, r, col, ring, 2.4 * u)
	_icon(c, iconid, r * 1.22, 1.0 if afford else 0.5)
	if not _slot_over(id, a):
		_slot_top(c, r, key, a, sp_need, mp_need, afford, id)
	elif cd > 0.0:
		info.sweep = clampf(cd / float(a.cd), 0.0, 1.0)
	info.cd = cd
	info.dim = not afford
	hits_act.append({"kind": "art", "id": id, "a": a, "c": c, "r": r, "i": i})
	slot_info.append(info)

# the key cap, the tier pip and the cost under the circle
func _slot_top(c: Vector2, r: float, key: String, a: Dictionary, sp_need: float, mp_need: float, afford: bool, id := "") -> void:
	_cap(c.x - r * 0.72, c.y - r * 0.72, key, 10.5 * u)
	var tier: int = player.art_tier(id, a) if id != "" and int(a.get("tier", 0)) > 0 else int(a.get("tier", 0))
	if tier > 0:                                                          # a magic art: its tier as a small gold pip at the lower right
		var pc := c + Vector2(r * 0.72, r * 0.68)
		cv.draw_circle(pc, 7.6 * u, Color(0.04, 0.06, 0.14, 0.92))
		cv.draw_arc(pc, 7.6 * u, 0.0, TAU, 16, Color(GOLD.r, GOLD.g, GOLD.b, 0.9), 1.3 * u, true)
		_tc(pc.x, pc.y + 4.2 * u, str(tier), 11.0 * u, Color(1.0, 0.92, 0.65))
	var cost := ("%d SP" % int(sp_need)) if sp_need > 0.0 else ("%d MP" % int(round(mp_need)))
	_tc(c.x, c.y + r + 13.0 * u, cost, 11.0 * u, Color(1.0, 0.5, 0.45) if not afford else (Color(0.95, 0.85, 0.4) if sp_need > 0.0 else Color(0.6, 0.82, 1.0)))

# on top of the circles: the cooldown sweep and number, the ready pulse (only for the circles that have one running)
func _draw_cd() -> void:
	cv = ui_cd
	if ui_open():
		return
	var bar := _art_bar()
	var g := _act_geo(ui_cd.size, bar)
	var r: float = g.r
	for i in int(g.n):
		var id: String = bar[i][0]
		var a: Dictionary = bar[i][1]
		if not _slot_over(id, a):
			continue
		var c := _slot_c(g, i)
		var cd: float = float(player.art_cd.get(id, 0.0))
		var mp_need: float = player.art_mp(a)
		var sp_need: float = float(a.sp)
		var afford: bool = player.stats.sp >= sp_need and player.stats.mp >= mp_need
		if cd > 0.0:
			var f := clampf(cd / float(a.cd), 0.0, 1.0)
			_sweep(c, r - 1.0, f, Color(0.0, 0.0, 0.02, 0.66))
			_tc(c.x, c.y + 7.5 * u, ("%d" % ceili(cd)) if cd >= 1.0 else ("%.1f" % cd), 21.0 * u, Color(1, 1, 1), font_money)
			if i < slot_info.size():
				slot_info[i].cd = cd
				slot_info[i].sweep = f
		var pt: float = float(pulses.get(id, 0.0))
		if pt > 0.0:                                                          # it just became ready: a quick bright pulse
			var k := pt / 0.5
			cv.draw_circle(c, r, Color(1, 1, 1, 0.45 * k))
			cv.draw_arc(c, r + (1.0 - k) * 9.0 * u, 0.0, TAU, 56, Color(1, 0.95, 0.75, 0.9 * k), 3.0 * u, true)
		_slot_top(c, r, _key("art%d" % (i + 1)), a, sp_need, mp_need, afford, id)

# bottom right: round menu buttons with their keys
func _draw_menu_buttons(vs: Vector2) -> void:
	var r := 20.0 * u
	var cy := vs.y - 24.0 * u - 28.0 * u
	var defs := [["status", "Status", "status", true], ["map", "Map", "map", true], ["bag", "Bag", "bag", true], ["quests", "Quests", "quest", true], ["friends", "Relationships", "friends", true]]
	var x := vs.x - 24.0 * u - r
	for d in defs:
		var c := Vector2(x, cy)
		x -= r * 2.0 + 14.0 * u
		var on: bool = d[3]
		var hov: bool = hover.get("kind", "") == "menu" and hover.get("id", "") == d[0]
		var open: bool = (d[0] == "status" and status_box != null and status_box.visible) or (d[0] == "map" and map_open) or (d[0] == "bag" and bag_open) or (d[0] == "quests" and quest_open) or (d[0] == "friends" and friends_open)
		var base := Color(0.1, 0.16, 0.32) if on else Color(0.14, 0.15, 0.2)
		var ring := Color(GOLD.r, GOLD.g, GOLD.b, 0.95) if (hov or open) else (Color(0.6, 0.78, 1.0, 0.7) if on else Color(0.5, 0.52, 0.58, 0.4))
		_disc(c, r, base.lightened(0.15 if hov else 0.0), ring, 2.0 * u, 1.0 if on else 0.6)
		if d[0] == "map" or d[0] == "quests":
			if md != null and md.atlas != null:
				var cr := MapDraw.cell_rect("map" if d[0] == "map" else "quest")
				cv.draw_texture_rect_region(md.atlas, Rect2(c - Vector2(r, r) * 0.95, Vector2(r, r) * 1.9), cr)
		elif d[0] == "friends":
			_friends_glyph(c, r)
		else:
			_icon(c, d[0], r * 1.15, 1.0 if on else 0.3)
		var key: String = _key(str(d[0]))
		_tc(c.x, c.y + r + 13.0 * u, key, 11.0 * u, Color(0.85, 0.92, 1.0) if on else Color(0.55, 0.58, 0.66))
		hits_ui.append({"kind": "menu", "id": d[0], "c": c, "r": r, "on": on, "name": d[1], "key": key})
	_draw_quick(Vector2(x - 2.0 * u, cy))

# two little people (the icon set has none): heads and shoulders, one behind the other
func _friends_glyph(c: Vector2, r: float) -> void:
	for p in [[Vector2(0.26, -0.08), 0.8, Color(0.62, 0.72, 0.95)], [Vector2(-0.14, 0.06), 1.0, Color(0.96, 0.97, 1.0)]]:
		var at: Vector2 = c + (p[0] as Vector2) * r
		var s: float = r * float(p[1])
		cv.draw_circle(at + Vector2(0, -0.26) * s, 0.22 * s, p[2])
		var pts := PackedVector2Array()
		for i in 13:
			var a := PI + PI * i / 12.0
			pts.append(at + Vector2(cos(a) * 0.42, sin(a) * 0.4 + 0.46) * s)
		cv.draw_colored_polygon(pts, p[2])

# the quick-use slot, left of the menu buttons: the consumable on its key with the count (bag and Item Box together). Faint while nothing is set.
func _draw_quick(c: Vector2) -> void:
	var q: String = player.quick
	var r := 17.0 * u
	if q == "":
		if player.inv.box_rev != quick_rev:                                    # the Item Box can be huge: look in it only when it changed
			quick_rev = player.inv.box_rev
			quick_box = false
			for id in player.inv.box.keys():
				if Items.usable(id):
					quick_box = true
					break
		var any := quick_box
		for s in player.inv.slots:
			any = any or (s != null and Items.usable(s.id))
		if not any:
			return
		_disc(c, r * 0.9, Color(0.14, 0.15, 0.2), Color(0.5, 0.52, 0.58, 0.4), 1.6 * u, 0.5)
		_tc(c.x, c.y + r + 13.0 * u, _key("quick"), 11.0 * u, Color(0.55, 0.58, 0.66))
		return
	var n: int = player.inv.count_all(q)
	var ok: bool = n > 0 and Items.can_use(q, player) == ""
	var hov: bool = hover.get("kind", "") == "quick"
	var col: Color = Items.info(q).get("col", Color.WHITE)
	_disc(c, r, Color(0.1, 0.16, 0.32).lerp(col, 0.22), Color(GOLD.r, GOLD.g, GOLD.b, 0.95) if hov else Color(col.r, col.g, col.b, 0.85).lightened(0.25), 2.0 * u, 1.0 if ok else 0.6)
	Items.draw_icon(cv, q, c, r * 1.35, 1.0 if ok else 0.45)
	var bc := c + Vector2(r * 0.72, r * 0.7)                                  # the count in a small badge
	cv.draw_circle(bc, 8.0 * u, Color(0.04, 0.06, 0.14, 0.92))
	_tc(bc.x, bc.y + 4.0 * u, str(mini(n, 99)), 11.0 * u, Color(1.0, 0.92, 0.65) if n > 0 else Color(1.0, 0.5, 0.45))
	_tc(c.x, c.y + r + 13.0 * u, _key("quick"), 11.0 * u, Color(0.85, 0.92, 1.0))
	hits_ui.append({"kind": "quick", "id": q, "c": c, "r": r, "name": Items.item_name(q), "key": _key("quick"), "n": n})

# "E  Talk to the receptionist" as a key cap and text: just under the player's feet, above the banner and the skill circles,
# else beside the player (never over them). Its canvas is moved every frame and redrawn only when the words change.
func _update_prompt(vs: Vector2) -> void:
	prompt_rect = Rect2()
	if prompt != "" and not ui_open() and not _talking():
		prompt_rect = _place_prompt(vs, _prompt_size())
	prompt_node.visible = prompt_rect.has_area()
	if not prompt_node.visible:
		return
	prompt_node.position = prompt_rect.position
	var sig := "%s|%.2f" % [prompt, u]
	if sig != prompt_shown:
		prompt_shown = sig
		prompt_node.queue_redraw()

func _prompt_parts() -> Array:                          # [key, words, key cap width]
	var i := prompt.find("  ")
	var key := prompt.substr(0, i) if i > 0 and i <= 6 else ""
	var capw := 0.0
	if key != "":
		capw = maxf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(15.0 * u))).x + 14.0 * u, 26.0 * u)
	return [key, prompt.substr(i + 2) if key != "" else prompt, capw]

func _prompt_size() -> Vector2:
	var pp := _prompt_parts()
	var tw := font.get_string_size(pp[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(19.0 * u))).x
	return Vector2(tw + float(pp[2]) + 36.0 * u, 36.0 * u)

func _place_prompt(vs: Vector2, sz: Vector2) -> Rect2:
	var r := Rect2(Vector2(vs.x * 0.5 - sz.x * 0.5, vs.y - 190.0 * u), sz)
	var body := Screen.body_rect(get_viewport().get_camera_3d(), player)
	if not body.has_area():
		return r
	var gap := 8.0 * u
	var g := _act_geo(vs, _art_bar())
	var top: float = float(g.cy) - float(g.r)                              # the circles, with their key caps
	var limit: float = (top - 46.0 * u if tut_text != "" else top - 10.0 * u) - gap
	var y := body.end.y + gap
	var taken: Array = [hint_rect]
	if sub_lbl.visible:
		taken.append(sub_lbl.get_global_rect())
	for t in taken:
		if (t as Rect2).has_area() and Rect2(r.position.x, y, sz.x, sz.y).intersects(t):
			y = (t as Rect2).end.y + gap
	if y + sz.y <= limit:
		r.position.y = maxf(y, 8.0)
		return r
	# no room underneath: beside the player
	r.position.y = clampf(body.get_center().y - sz.y * 0.5, 8.0, limit - sz.y)
	r.position.x = body.end.x + gap
	if r.end.x > vs.x - 8.0:
		r.position.x = body.position.x - gap - sz.x
	return r

func _draw_prompt() -> void:
	if prompt == "":
		return
	cv = prompt_node
	var pp := _prompt_parts()
	var key: String = pp[0]
	var capw: float = pp[2]
	var r := Rect2(Vector2.ZERO, _prompt_size())
	_panel(r)
	if key != "":
		_cap(16.0 * u + capw * 0.5, 18.0 * u, key, 15.0 * u)
	_t(Vector2(22.0 * u + capw, 25.0 * u), pp[1], 19.0 * u, Color(1.0, 0.96, 0.85))

# the first-run hint: dismissed by a click while the mouse is free, or it fades after about 12 s
func _draw_hint(vs: Vector2) -> void:
	hint_rect = Rect2()
	if hint_t <= 0.0:
		return
	var a := clampf(hint_t / 1.5, 0.0, 1.0) * clampf((HINT_SECONDS - hint_t) / 0.6, 0.0, 1.0)
	var wasd := _key("fwd") + _key("left") + _key("back") + _key("right")
	var bow: bool = Icons.Classes.is_bow(str(player.stats.weapon_kind))
	var parts := ["%s move" % wasd, "Mouse look", ("Hold LMB to a full draw, release to shoot  ·  %s bow strike" % _key("bow_strike")) if bow else "LMB attack", "1-9 skills", "Esc menu & controls"]
	var lines: Array = ["  ·  ".join(parts)]
	var r := _place_hint(vs, lines)
	if not r.has_area():                                                 # too wide for the free strips: two shorter lines
		lines = ["  ·  ".join(parts.slice(0, 3)), "  ·  ".join(parts.slice(3))]
		r = _place_hint(vs, lines)
	if not r.has_area():                                                 # nowhere clear of the player: better unseen than over them
		return
	hint_rect = r
	var sb := sb_panel.duplicate() as StyleBoxFlat
	sb.bg_color = Color(0.03, 0.05, 0.12, 0.62 * a)
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.45 * a)
	sb.shadow_color.a = 0.35 * a
	cv.draw_style_box(sb, r)
	for i in lines.size():
		_t(Vector2(r.position.x + 18.0 * u, r.position.y + (24.0 + 22.0 * i) * u), lines[i], 17.0 * u, Color(0.95, 0.97, 1.0, a))
	var xc := Vector2(r.end.x - 18.0 * u, r.position.y + 18.0 * u)
	cv.draw_line(xc + Vector2(-4, -4) * u, xc + Vector2(4, 4) * u, Color(1, 1, 1, 0.55 * a), 1.6 * u, true)
	cv.draw_line(xc + Vector2(-4, 4) * u, xc + Vector2(4, -4) * u, Color(1, 1, 1, 0.55 * a), 1.6 * u, true)

# the hint's box: low down when the player is not there, else the highest free strip above their head (under the target frame and
# the messages); empty when nothing is free
func _place_hint(vs: Vector2, lines: Array) -> Rect2:
	var tw := 0.0
	for l in lines:
		tw = maxf(tw, font.get_string_size(str(l), HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(17.0 * u))).x)
	var sz := Vector2(tw + 64.0 * u, (14.0 + 22.0 * lines.size()) * u)
	var rects := ui_rects()
	rects.erase("prompt")                                                  # the prompt keeps off the hint, not the other way round
	var taken: Array = rects.values()
	var body := Screen.body_rect(get_viewport().get_camera_3d(), player, 1.9)
	if body.has_area():
		taken.append(body.grow(8.0 * u))
	var low := vs.y - 236.0 * u
	var tops: Array = [14.0 * u]
	for t in taken:
		tops.append((t as Rect2).end.y + 8.0 * u)
	tops.sort()
	for y in [low] + tops:
		var r := Rect2(Vector2(vs.x * 0.5 - sz.x * 0.5, y), sz)
		if float(y) <= low and Screen.clear(r, taken):
			return r
	return Rect2()

# the tutorial's current step in words, with the live key name
func _tutorial_text() -> String:
	var step := Quests.tutorial_step(player.quests)
	if step == "":
		return ""
	var k: String = "[%s]" % Settings.key_name("status")
	var shown: bool = status_box != null and status_box.visible
	var hall: bool = modal != null and modal.is_visible_in_tree()
	var map_k := Settings.key_name("map")
	var room := _room()
	match step:
		"buy_dagger":
			return "Ask the blacksmith: a dagger, or a bow or sword" if room == "smithy" else "Buy a weapon at Ironhand Smithy (marked on your map [%s])" % map_k
		"equip_dagger":
			return "Open your bag [%s] and equip the weapon (double-click it)" % Settings.key_name("bag")
		"buy_potion":
			return "Ask the shopkeeper for a healing potion" if room == "shop" else "Buy a healing potion at Aldwick Goods (marked on your map [%s])" % map_k
		"board_open":
			return "Check the quest board in the guild hall" if hall else "Check the quest board in the guild hall (marked on your map [%s])" % map_k
		"take_herbs":
			return "Take the Healing Herbs job from the quest board"
		"ambush":
			if not bool(Quests.live.get("tut_job", {}).get("ambush", false)):
				return "Gather healing herbs west of the fields (marked on your map [%s])" % map_k
			if not bool(Quests.live.tut_job.get("hit", false)):
				return "Left click or [%s] to attack" % Settings.key_name("attack")
			return "[%s] to roll away from its jumps, right click or [%s] to block" % [Settings.key_name("dodge"), Settings.key_name("block")]
		"potion":
			if player.stats.hp >= player.stats.max_hp() - 0.5:
				return "Keep that potion for a bad moment"
			if player.inv.count_all("potion_hp") == 0:
				return "Buy a healing potion at Aldwick Goods (marked on your map [%s])" % map_k
			if player.quick != "potion_hp":                        # the quick key holds something else of your choosing
				return "Your HP is low: use the potion from your bag [%s]" % Settings.key_name("bag")
			return "Your HP is low: press [%s] or use the potion from your bag [%s]" % [Settings.key_name("quick"), Settings.key_name("bag")]
		"guild_enter":
			return "Go to the Adventurer's Guild (marked on your map [%s])" % Settings.key_name("map")
		"register":
			return "Talk to the receptionist at the desk" if hall else "Go back to the Adventurer's Guild and register"
		"veteran":
			return "Someone wants a word with you" if hall else "Someone at the Adventurer's Guild wants a word with you"
		"status_open":
			return "Press %s to open your Status" % k
		"cheat_page":
			var what := "your cheat skill" if Cheats.has(player.cheat) else "a skill"
			return ("Click %s to inspect it" % what) if shown else ("Press %s, then click %s to inspect it" % [k, what])
	return ("Press %s or Esc to close the Status window" % k) if shown else ("Press %s to open your Status, then close it" % k)

# the building the player is in ("" outdoors)
func _room() -> String:
	var m := get_parent()
	var i = m.get("interior_node") if m != null else null
	return str(i.inside) if i != null else ""

# the tutorial's closing words: a deep-blue glass panel with a gold trim at the top centre (the message boxes wait, so it
# covers neither them, the player nor the prompt), fading out at the end
func _draw_end(vs: Vector2) -> void:
	var a := clampf(end_t / 0.8, 0.0, 1.0) * clampf((END_SECONDS - end_t) / 0.4, 0.0, 1.0)
	var fs0 := int(round(30.0 * u))
	var fs1 := int(round(21.0 * u))
	var w := maxf(font_head.get_string_size(END_LINES[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs0).x, font_head.get_string_size(END_LINES[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs1).x) + 90.0 * u
	var r := Rect2(vs.x * 0.5 - w * 0.5, target_rect.end.y + 8.0 * u if target_shown else 14.0 * u, w, 118.0 * u)
	end_rect = r
	var sb := sb_panel.duplicate() as StyleBoxFlat
	sb.bg_color = Color(0.035, 0.06, 0.15, 0.9 * a)
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.95 * a)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(8.0 * u))
	sb.shadow_color.a = 0.4 * a
	cv.draw_style_box(sb, r)
	cv.draw_rect(r.grow(-6.0 * u), Color(GOLD.r, GOLD.g, GOLD.b, 0.35 * a), false, 1.0)
	_t(Vector2(r.position.x, r.position.y + 48.0 * u), END_LINES[0], 30.0 * u, Color(1.0, 0.88, 0.55, a), font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_t(Vector2(r.position.x, r.position.y + 88.0 * u), END_LINES[1], 21.0 * u, Color(0.96, 0.96, 1.0, a), font_head, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

# a gold-trimmed box above the hotbar (under the status window while that is open); it stays until its step is done
func _draw_banner(vs: Vector2) -> void:
	var fs := int(round(19.0 * u))
	var w := font.get_string_size(tut_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 56.0 * u
	var shown: bool = status_box != null and status_box.visible
	var g := _act_geo(vs, _art_bar())
	var r := Rect2(vs.x * 0.5 - w * 0.5, vs.y - 50.0 * u if shown else float(g.cy) - float(g.r) - 46.0 * u, w, 40.0 * u)
	banner_rect = r
	var sb := sb_panel.duplicate() as StyleBoxFlat
	sb.bg_color = Color(0.035, 0.06, 0.15, 0.92)
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.95)
	sb.set_border_width_all(2)
	cv.draw_style_box(sb, r)
	_t(Vector2(r.position.x + 28.0 * u, r.position.y + 27.0 * u), tut_text, 19.0 * u, Color(1.0, 0.96, 0.85))

# the tooltip for the circle under the mouse (only while the mouse is free)
func _update_tip(vs: Vector2) -> void:
	tip.visible = false
	if status_box != null and status_box.visible and (skill_btns.has(skill_hover) or node_btns.has(skill_hover)):
		_skill_tip(vs)
		return
	if hover.is_empty():
		return
	var title := ""
	var meta := ""
	var desc := ""
	match hover.kind:
		"art":
			var a: Dictionary = hover.a
			title = str(a.get("name", hover.id))
			if a.get("todo", false):
				var cn: String = str(a.get("class", ""))
				meta = "%s  ·  locked" % str(Icons.Classes.info(cn).get("name", cn))
				desc = "Not awakened yet."
			else:
				var cost := ("%d SP" % int(a.sp)) if int(a.sp) > 0 else ("%d MP" % int(round(player.art_mp(a))))
				var at_tier: int = player.art_tier(str(hover.id), a) if int(a.get("tier", 0)) > 0 else 0
				if at_tier > 0:
					meta = "Tier %d · %s\n" % [at_tier, Magic.tier_name(at_tier)]
				var whose: String = str(Skills.SKILLS[a.skill].name) if a.get("tree", false) else str(Icons.Classes.info(str(a["class"])).get("name", ""))
				meta += "%s  ·  %s  ·  cooldown %s s" % [whose, cost, ("%.1f" % float(a.cd)).trim_suffix(".0")]
				desc = str(a.get("desc", a.get("text", "")))
		"basic":
			title = BASICS[hover.id].name
			meta = {"attack": "Left mouse button", "shoot": "Left mouse button  ·  draw fully, release to loose", "strike": "%s  ·  short range" % _key("bow_strike"), "block": "Right mouse button", "dodge": "%s  ·  20 SP" % _key("dodge")}[hover.id]
			desc = BASICS[hover.id].desc
		"menu":
			title = str(hover.name)
			meta = "Key %s" % str(hover.key)
			desc = {"status": "Your stats, class and guild card.", "map": "The Meadowlands, as far as you have walked.", "friends": "The people you know."}.get(hover.id, "Your bag (20 slots) and the Item Box, which holds anything without limit.")
		"quick":
			title = str(hover.name)
			meta = "Key %s  ·  you have %d" % [str(hover.key), int(hover.n)]
			desc = str(Items.info(str(hover.id)).get("effect", "")) + "\nSet it in the bag window with Quick slot."
	tip_name.text = title
	tip_meta.text = meta
	tip_desc.text = desc
	tip.visible = true
	tip.reset_size()
	var sz := tip.get_combined_minimum_size()
	tip.size = sz
	var p := Vector2(hover.c.x - sz.x * 0.5, hover.c.y - float(hover.r) - sz.y - 22.0 * u)
	p.x = clampf(p.x, 8.0, vs.x - sz.x - 8.0)
	p.y = maxf(p.y, 8.0)
	tip.position = p

# system messages ("Class acquired: Warrior"): blue isekai text boxes stacked at the top centre, each for ~4.5 s (under the target frame).
# "Quest updated: <title> (n/m)" for a quest already showing replaces that box's text and restarts its timer, and at most FEED_MAX boxes
# show (the one with the least time left goes first), so a fast hunt does not cover the screen.
func _feed(dt: float, vs: Vector2) -> void:
	# the guild desk and the status window are centred and reach into the strip the boxes use: the messages are taken in but kept out of sight, timers still, and show when it closes
	var held: bool = (modal != null and modal.is_open()) or (status_box != null and status_box.visible) or (end_t > 0.0 and not ui_open() and not _talking())
	feed.visible = not shop_open and not quest_open and not debug_open and not friends_open and not talk_open and not bag_open and not held  # the shop, quest, bag and debug windows own the top of the screen: messages wait (queue and timers stay) and show after it closes
	if shop_open or quest_open or debug_open or friends_open or talk_open or bag_open:
		return
	while player.sys_queue.size() > 0:
		var text: String = player.sys_queue.pop_front()
		var key := _feed_key(text)
		var merged := false
		if key != "":
			for it in feed_items:
				if it.size() > 2 and it[2] == key and is_instance_valid(it[0]):
					_feed_fit((it[0] as Control).get_child(0) as Label, "[ " + text + " ]", vs)
					it[1] = 4.5
					merged = true
					break
		if merged:
			continue
		var p := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.1, 0.26, 0.86)
		sb.border_color = Color(0.55, 0.82, 1.0, 0.95)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		sb.set_content_margin_all(10)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.shadow_color = Color(0.5, 0.8, 1.0, 0.35)
		sb.shadow_size = 8
		p.add_theme_stylebox_override("panel", sb)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var l := _label(font, 20, Color(0.85, 0.95, 1.0), 4, p)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_feed_fit(l, "[ " + text + " ]", vs)
		feed.add_child(p)
		feed_items.append([p, 4.5 + feed_items.size() * 0.6, key])
		while feed_items.size() > FEED_MAX:
			var worst := 0
			for j in feed_items.size():
				if float(feed_items[j][1]) < float(feed_items[worst][1]):
					worst = j
			(feed_items[worst][0] as Control).queue_free()
			feed_items.remove_at(worst)
	for i in range(feed_items.size() - 1, -1, -1):
		var it: Array = feed_items[i]
		it[1] -= 0.0 if held else dt
		(it[0] as Control).modulate.a = clampf(it[1] / 0.5, 0.0, 1.0)
		if it[1] <= 0.0:
			(it[0] as Control).queue_free()
			feed_items.remove_at(i)
	feed.reset_size()
	feed.position = Vector2(vs.x * 0.5 - feed.size.x * 0.5, target_rect.end.y + 8.0 * u if target_shown else 14.0 * u)

# a long message wraps, so its box stays between the quest tracker (top left) and the minimap (top right)
func _feed_fit(l: Label, text: String, vs: Vector2) -> void:
	var side := vs.x - map.global_position.x                       # the minimap's reach in from the right
	if quest_box.visible:
		side = maxf(side, quest_box.position.x + quest_box.get_combined_minimum_size().x)
	var most := maxf(vs.x - 2.0 * (side + 8.0 * u) - 44.0, 320.0)  # the feed is centred, so both sides give up the larger; 44 is the box's margins
	var wide := l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, l.get_theme_font_size("font_size")).x
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide > most else TextServer.AUTOWRAP_OFF
	l.custom_minimum_size.x = most if wide > most else 0.0
	l.text = text

# which quest a "Quest updated: <title> (n/m)" message is about ("" for every other message)
func _feed_key(text: String) -> String:
	if not text.begins_with("Quest updated: "):
		return ""
	var t := text.substr(15)
	var i := t.rfind(" (")
	return t.substr(0, i) if i > 0 and t.ends_with(")") else t

# ── minimap ────────────────────────────────────────────────────────────────

func player_world() -> Vector2:                      # where the player is on the map (indoors: the spot outside the door)
	var p: Vector3 = player.outside_spot if player.outside_spot != null else player.vis_pos()
	return Vector2(p.x, p.z)

# where the Tamer's partner is on the maps (the minimap and the full map): null when there is none, when it is leaving, or when you play
# another class (it rests then). Indoors it waits outside, at its real place, as it does on the minimap.
func partner_world() -> Variant:
	if Tamer.valid(player.partner) and not player.partner.leaving and Tamer.line(player.stats.cls):
		return Vector2(player.partner.global_position.x, player.partner.global_position.z)
	return null

func player_face() -> float:
	return rig.face if rig else player.yaw

# reveals the fog round the player (outside only) and refreshes the fog texture when the grid changed
func _fog_tick(force := false) -> void:
	if player.fog.size() != MapDraw.FOG_N * MapDraw.FOG_N:
		player.fog = MapDraw.new_fog()
	if player.outside_spot == null and player.dead_t < 0.0:
		var p := player_world()
		MapDraw.reveal(player.fog, p.x, p.y, 44.0)
	var hh: int = hash(player.fog)
	if hh != fog_hash or force:
		fog_hash = hh
		fog_tex.update(MapDraw.fog_image(player.fog))

func _update_map(dt: float, vs: Vector2) -> void:
	if level and md and not md.get_meta("started", false):
		md.set_meta("started", true)
		md.build(level)
	fog_t -= dt
	if fog_t <= 0.0:
		fog_t = 0.3
		_fog_tick()
	var ring_r := map_r * (MapDraw.RING_PX * 0.5 / MapDraw.RING_HOLE)
	var rw := ring_r - map_r
	var full := ring_r * 2.0
	map.size = Vector2(full, full)
	map.position = Vector2(vs.x - 24.0 * u - full, 18.0 * u)
	map_view.position = Vector2(rw, rw)
	map_view.size = Vector2(map_r * 2.0, map_r * 2.0)
	map_marks.size = map.size
	map_ring.size = map.size
	var me := player_world()
	var hs: float = player.hspeed()
	map_scale = lerpf(1.35, 0.8, clampf(hs / 22.0, 0.0, 1.0)) * u           # zooms out with speed, like the radar in a car
	var map_ok: bool = md != null and md.tex_hi != null and md.done
	map_mat.set_shader_parameter("has_map", map_ok)
	if map_ok:
		map_mat.set_shader_parameter("map_hi", md.tex_hi)
		map_mat.set_shader_parameter("map_lo", md.tex_lo)
	map_mat.set_shader_parameter("center_w", me)
	map_mat.set_shader_parameter("yaw", float(player.yaw))
	map_mat.set_shader_parameter("scale", map_scale)
	map_mat.set_shader_parameter("view_px", map_view.size)
	map_mat.set_shader_parameter("use_lo", map_scale < 1.9)
	if map.visible:
		_collect_marks(me)
	map_marks.queue_redraw()
	map_ring.queue_redraw()

# where a world point lands on the minimap, in the map control's own pixels (the disc's centre is the player)
func map_to_local(w: Vector2, me: Vector2) -> Vector2:
	return map.size * 0.5 + (w - me).rotated(float(player.yaw)) * map_scale

func _collect_marks(me: Vector2) -> void:
	marks.clear()
	var den: bool = MapDraw.den_known(player)                         # the Goblin Den joins the places once the scouts' map is read
	if den != map_den:
		map_den = den
		map_places = MapDraw.places(den)
		if den:
			MapDraw.reveal(player.fog, World.DEN.x, World.DEN.y, 26.0)      # the scouts' map shows where it is: the fog lifts there (the next _fog_tick draws it)
	var c := map.size * 0.5
	var lim := map_r - 11.0 * u
	for p in map_places:
		var at := map_to_local(p.pos, me)
		var off := at.distance_to(c) > lim
		if off:
			if not p.far:
				continue
			at = c + (at - c).normalized() * lim
		marks.append({"id": p.icon, "world": p.pos, "at": at, "rim": off, "name": p.name})
	for m in get_tree().get_nodes_in_group("monsters"):
		if not m.alive():
			continue
		var mp: Vector3 = m.global_position
		var w := Vector2(mp.x, mp.z)
		var near := w.distance_to(me) < 40.0
		if not (near or m.state == "chase" or m.state == "return"):
			continue
		var at := map_to_local(w, me)
		if at.distance_to(c) > lim:
			continue
		marks.append({"id": "claw_big" if m.spec.get("big", false) else "claw", "world": w, "at": at, "rim": false, "name": "monster"})
	var pw = partner_world()                                  # the partner: a green paw badge
	if pw != null:
		var pat := map_to_local(pw, me)
		if pat.distance_to(c) <= lim:
			marks.append({"id": "partner", "world": pw, "at": pat, "rim": false, "name": "partner"})
	if quest_target != null:
		var at := map_to_local(quest_target, me)
		var off := at.distance_to(c) > lim
		if off:
			at = c + (at - c).normalized() * lim
		marks.append({"id": "quest", "world": quest_target, "at": at, "rim": off, "name": "quest"})

func _draw_marks() -> void:
	if md == null or md.atlas == null or not md.done or not map.visible:
		return
	var c := map.size * 0.5
	var d := 22.0 * u
	for m in marks:
		var rim: bool = m.rim
		var dd := d * (0.74 if rim else (0.82 if m.id == "claw" or m.id == "claw_big" else 1.0))
		var cr := MapDraw.cell_rect(m.id)
		var k := dd / 36.0
		var sz := cr.size * k
		map_marks.draw_texture_rect_region(md.atlas, Rect2(m.at - sz * 0.5, sz), cr, Color(1, 1, 1, 0.62) if rim else Color.WHITE)
	# the player: an arrow in the middle pointing where the character faces
	map_arrow_angle = float(player.yaw) - player_face()
	map_marks.draw_set_transform(c, map_arrow_angle, Vector2.ONE)
	var cr2 := MapDraw.cell_rect("arrow")
	var sz2 := cr2.size * (28.0 * u / 40.0)
	map_marks.draw_texture_rect_region(md.atlas, Rect2(-sz2 * 0.5, sz2), cr2)
	map_marks.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

# the ring: the leather band baked into the atlas, a wax seal with N that turns with the camera, a brass diamond at E, S and W
func _draw_ring() -> void:
	var c := map_ring.size * 0.5
	var ring_r := map_r * (MapDraw.RING_PX * 0.5 / MapDraw.RING_HOLE)
	var rw := ring_r - map_r
	if md != null and md.atlas != null and md.done:
		map_ring.draw_texture_rect_region(md.atlas, Rect2(c - Vector2(ring_r, ring_r), Vector2(ring_r, ring_r) * 2.0), Rect2(MapDraw.RING_AT, Vector2(MapDraw.RING_PX, MapDraw.RING_PX)))
	else:
		map_ring.draw_arc(c, map_r + rw * 0.5, 0.0, TAU, 96, Color(0.27, 0.17, 0.10), rw, true)
	var yaw: float = player.yaw
	for k in 4:
		var dir := Vector2(0, -1).rotated(yaw + k * PI * 0.5)
		var pos := c + dir * (map_r + rw * 0.5)
		if md == null or md.atlas == null:
			continue
		if k == 0:
			var cr := MapDraw.cell_rect("seal")
			var sz := cr.size * (24.0 * u / 36.0)
			map_ring.draw_texture_rect_region(md.atlas, Rect2(pos - sz * 0.5, sz), cr)
			map_ring.draw_string(font_head, pos + Vector2(-20, 5.0 * u), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, int(round(14.0 * u)), Color(0.99, 0.93, 0.7))
		else:
			var cr := MapDraw.cell_rect("tick")
			var sz := cr.size * (16.0 * u / 36.0)
			map_ring.draw_texture_rect_region(md.atlas, Rect2(pos - sz * 0.5, sz), cr)

# A soft aiming reticle for classes with bolts, arrows or ground spells: at the screen centre (at the cursor when the mouse is free),
# shown in combat or while an art key is held. Warm gold when the aim assist has a monster.
func _aim_update(dt: float) -> void:
	var want := _aim_wanted()
	aim_shown = want
	if aim_root.visible != want:                         # (hiding and showing it in one frame would redraw it)
		aim_root.visible = want
	if not want:
		return
	player._aim_point()
	var c: Vector2 = player.aim_screen()
	var on: bool = player.aim_mon != null
	aim_rot += dt * (0.6 if on else 0.25)
	aim_root.position = c
	aim_root.rotation = aim_rot
	var ds: Array = player.draw_state()
	var k := int(float(ds[1]) * 20.0) if not ds.is_empty() else -1
	var stage := int(ds[2]) if ds.size() > 2 else -1
	if k >= 0:
		aim_root.rotation = 0.0                              # a drawn reticle holds still: the ring and pips read
	if on != aim_on or k != aim_draw or stage != aim_stage:
		aim_on = on
		aim_draw = k
		aim_stage = stage
		aim_ui.queue_redraw()

# the reticle shows in combat or while an art key is held, for classes with aimed arts
func _aim_wanted() -> bool:
	if not playing or ui_open() or player.dead_t >= 0.0:
		return false
	if not player.draw_state().is_empty():               # a drawn bow always has its reticle
		return true
	var key := hash([str(player.stats.cls), int(player.stats.level), int(player.tier_override), int(player.skill_rev), player.perks.size()])      # the bar changes with these only
	if key != aim_key:
		aim_key = key
		aim_has = false
		for e in player.arts_bar():
			if e[0] in P.AIMED_ARTS:
				aim_has = true
				break
	if not aim_has:
		return false
	if player.combat_t > 0.0:
		return true
	for i in range(1, 10):
		if Input.is_action_pressed("art%d" % i):
			return true
	return false

func _draw_aim() -> void:
	var c := Vector2.ZERO
	var on := aim_on
	var col := Color(1.0, 0.82, 0.38, 1.0) if on else Color(0.92, 0.97, 1.0, 0.92)
	var r := 16.0 if on else 19.5                                                    # 1.5x the first size
	var f := maxf(aim_draw, 0) / 20.0
	var full := aim_draw >= 20 and aim_stage < 0
	if aim_draw >= 0:
		r = lerpf(34.0, 12.0, f)                                                     # closes in as the string comes back
		col = Color(1.0, 0.82, 0.3, 1.0) if full else Color(0.92, 0.97, 1.0, 0.92)   # white while drawing, gold when ready
		if aim_stage > 0:
			col = Color(1.0, 0.95 - aim_stage * 0.12, 0.7 - aim_stage * 0.18)
	var dark := Color(0.05, 0.04, 0.1, 0.6)
	aim_ui.draw_arc(c, r + 3.0, 0, TAU, 32, Color(0.0, 0.0, 0.0, 0.2), 4.5)           # a faint shadow so it reads on bright sky
	for pass_i in 2:                                                                 # a thin dark outline first, then the bright arcs on it
		for q in 4:                                                                  # four short arcs round a gap (the node turns slowly)
			var a0 := q * PI * 0.5 + 0.3
			aim_ui.draw_arc(c, r, a0, a0 + PI * 0.38, 10, dark if pass_i == 0 else col, 5.0 if pass_i == 0 else 2.6)
	aim_ui.draw_circle(c, 4.2, dark)
	aim_ui.draw_circle(c, 2.6, col)
	if full:                                                                         # ready: a closed gold ring
		aim_ui.draw_arc(c, r + 6.0, 0, TAU, 40, Color(1.0, 0.8, 0.28, 0.95), 3.0)
	for i in maxi(aim_stage, 0):                                                     # Charged Shot: a ring a stage, growing
		aim_ui.draw_arc(c, r + 7.0 + i * 6.0, 0, TAU, 40, Color(0.05, 0.04, 0.1, 0.55), 5.0)
		aim_ui.draw_arc(c, r + 7.0 + i * 6.0, 0, TAU, 40, col, 2.8)

# the lock-on mark over the target
func _draw_lock() -> void:
	var t = player.lock_target
	if t == null or not is_instance_valid(t):
		return
	var cam := root.get_viewport().get_camera_3d()
	var p: Vector3 = t.global_position + Vector3.UP * float(t.spec.h) * 0.6
	if cam == null or cam.is_position_behind(p):
		return
	var c := cam.unproject_position(p)
	var r := 16.0 + sin(Time.get_ticks_msec() * 0.008) * 2.0
	lock_ui.draw_arc(c, r, 0, TAU, 24, Color(1.0, 0.85, 0.3, 0.95), 2.5)
	for k in 4:
		var a := k * PI * 0.5 + PI * 0.25
		lock_ui.draw_line(c + Vector2(cos(a), sin(a)) * (r + 3.0), c + Vector2(cos(a), sin(a)) * (r + 10.0), Color(1.0, 0.85, 0.3, 0.95), 2.5)

# every skill the status window lists: [{"id", "name", "kind", "short" (tooltip), "lines" (the page)}]. M4.6e appends its skills here.
func skill_rows(pl) -> Array:
	var bag: String = Settings.key_name("bag")
	var out: Array = [{"id": "item_box", "name": "Item Box", "kind": "Standard issue", "short": "Bottomless storage, opened with your bag (%s)." % bag,
		"lines": ["Every newcomer's Item Box: no bottom, no weight, no limit.", "Open your bag (%s) to move things in and out of it." % bag]}]
	if Cheats.has(pl.cheat):
		var c: Dictionary = Cheats.info(pl.cheat)
		var spent: bool = pl.cheat == "second_wind" and pl.cheat_used
		out.append({"id": pl.cheat, "name": c.name, "kind": "Cheat skill" + (" (spent until you rest)" if spent else ""), "short": c.effect,
			"lines": [c.effect, "Flaw: " + str(c.flaw)]})
	var ps: Dictionary = pl.stats.info().get("passive", {})
	if str(ps.get("name", "-")) != "-":
		out.append({"id": "passive", "name": ps.name, "kind": "Passive", "short": ps.text, "lines": [ps.text]})
	for id in pl.perks:                                             # class quest perks (classquests.gd)
		var pk: Dictionary = ClassQ.PERKS[id]
		out.append({"id": "perk_" + str(id), "name": pk.name, "kind": "Perk", "short": pk.text, "lines": [pk.text]})
	for e in pl.arts_bar():
		var a: Dictionary = e[1]
		if str(e[0]) == "":
			continue
		if a.get("todo", false):
			out.append({"id": e[0], "name": a.name, "kind": "Art", "short": "Not awakened yet.", "lines": ["Not awakened yet."]})
			continue
		var cost := ("%d SP" % int(a.sp)) if int(a.sp) > 0 else ("%d MP" % int(round(float(a.mp) * pl.stats.mp_cost())))
		var cd := ("%.1f" % float(a.cd)).trim_suffix(".0")
		var tier: int = pl.art_tier(str(e[0]), a) if int(a.get("tier", 0)) > 0 else 0
		var kind := ("Spell  ·  Tier %d %s" % [tier, Magic.tier_name(tier)]) if tier > 0 else "Art"
		out.append({"id": e[0], "name": a.name, "kind": kind, "short": "%s\nCost %s  ·  cooldown %s s" % [a.desc, cost, cd],
			"lines": [a.text, "Cost: %s" % cost, "Cooldown: %s s" % cd]})
	var learned := false
	for id in Skills.ORDER:
		learned = false
		for n in Skills.SKILLS[id].tree:
			learned = learned or pl.skill_nodes.has(n)
		if Skills.level(pl.skills, id) > 0 or learned:
			out.append(_skill_row(pl, id))
	out.append({"id": "sk_other", "name": "Other skills", "kind": "Skills", "short": "All eight skills, and the root of each tree.",
		"lines": ["Every skill has a small tree. Its first node is open to anyone for 1 skill point."]})
	return out

# one of the eight skills as a row: the level, XP to the next, bonus and how it grows
func _skill_row(pl, id: String) -> Dictionary:
	var sk: Dictionary = Skills.SKILLS[id]
	var lv := Skills.level(pl.skills, id)
	var next := "top level" if lv >= Skills.MAX_LV else "%d / %d XP to Lv %d" % [int(Skills.xp(pl.skills, id)), Skills.xp_at(lv + 1), lv + 1]
	var g: String = pl.skill_grade(id)                        # the crystal's grade, once read: how fast it grows
	var rate_text := ("
Grade %s: XP x%s" % [g, ("%.2f" % Skills.rate(g)).trim_suffix("0")]) if g != "" else ""
	return {"id": "sk_" + id, "name": sk.name, "kind": "Skill  ·  Lv %d" % lv + ("  ·  " + g if g != "" else ""), "skill": id,
		"short": "%s
Level %d (%s)
Bonus: %s
Grows: %s%s" % [sk.desc, lv, next, Skills.bonus_text(pl.skills, id), sk.grows, rate_text],
		"lines": [sk.desc, "Level %d  ·  %s" % [lv, next], "Bonus: %s" % Skills.bonus_text(pl.skills, id), "Grows: %s" % sk.grows]}

# opens a skill's page ("" = back to the list)
func open_skill(id: String) -> void:
	skill_page = id
	skill_hover = ""
	learn_ask = ""
	_update_status()
	if id != "" and (id == str(player.cheat) or not Cheats.has(player.cheat)):
		Quests.flag(player, "cheat_page")

func _skill_tip(vs: Vector2) -> void:
	var row: Dictionary = skill_tips.get(skill_hover, {})
	if row.is_empty():
		return
	tip_name.text = str(row.name)
	tip_meta.text = str(row.kind)
	tip_desc.text = str(row.short)
	tip.visible = true
	tip.reset_size()
	var sz := tip.get_combined_minimum_size()
	tip.size = sz
	var r: Rect2 = (_hover_button(skill_hover)).get_global_rect()
	tip.position = _beside(r, sz, vs)

# what a tooltip must not hide: the status window's buttons and the words of its labels (not their whole boxes), as far as they show
func status_texts() -> Array:
	var out: Array = []
	for n in status_box.find_children("*", "Control", true, false):
		var c := n as Control
		if not (c is Label or c is Button) or not c.is_visible_in_tree() or c.is_queued_for_deletion():
			continue
		var r := c.get_global_rect()
		if c is Label:
			var l := c as Label
			if l.text == "":
				continue
			var wrap := r.size.x if l.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
			var s := l.get_theme_font("font").get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, wrap, l.get_theme_font_size("font_size"))
			if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
				r.position.x += maxf(r.size.x - s.x, 0.0) * 0.5
			elif l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
				r.position.x += maxf(r.size.x - s.x, 0.0)
			r.size.x = minf(s.x, r.size.x) if r.size.x > 0.0 else s.x
		var up := c.get_parent()
		while up != status_box:                                        # scrolled out of sight
			if up is ScrollContainer:
				r = r.intersection((up as Control).get_global_rect())
			up = up.get_parent()
		if r.has_area():
			out.append(r)
	return out

# the free place nearest the row or tree node: inside the window where there is no text, or outside it, off the HUD either way
func _beside(r: Rect2, sz: Vector2, vs: Vector2) -> Vector2:
	var texts := status_texts()
	var key := hash([r, sz, vs, texts])
	if key == tip_key:
		return tip_at
	var win := status_box.get_global_rect()
	var hud_rects: Array = [_player_frame_rect(vs), gold_rect]
	for dict in [node_btns, skill_btns]:                                # every row and node, scrolled out of sight too
		for id in dict:
			if (dict[id] as Button).is_visible_in_tree():
				hud_rects.append((dict[id] as Button).get_global_rect())
	if map.visible:
		hud_rects.append(map.get_global_rect())
	for h in hits_ui:
		hud_rects.append(Rect2(h.c - Vector2.ONE * float(h.r), Vector2.ONE * float(h.r) * 2.0))
	var best := Vector2(clampf(r.position.x, 8.0, vs.x - sz.x - 8.0), clampf(r.end.y + 8.0, 8.0, vs.y - sz.y - 8.0))
	var best_d := INF
	var y := 8.0
	while y <= vs.y - sz.y - 8.0:
		var x := 8.0
		while x <= vs.x - sz.x - 8.0:
			var at := Rect2(Vector2(x, y), sz)
			var d := Vector2(x + sz.x * 0.5 - r.get_center().x, (y - r.position.y) * 3.0).length()      # level with the row counts most
			if d < best_d and (win.encloses(at) or not win.intersects(at)) and Screen.clear(at, texts) and Screen.clear(at, hud_rects):
				best = at.position
				best_d = d
			x += 8.0
		y += 8.0
	tip_key = key
	tip_at = best
	return best

func _hover_button(id: String) -> Button:
	return skill_btns[id] if skill_btns.has(id) else node_btns.get(id, null)

# a row or tree button reports the mouse over it
func _hoverable(b: Button, id: String) -> void:
	b.mouse_entered.connect(func(): skill_hover = id)
	b.mouse_exited.connect(func():
		if skill_hover == id:
			skill_hover = "")

func _skill_label(text: String, size: int, col: Color, f: Font = null) -> Label:
	var l := _label(f if f else font, size, col, 3, skill_view)
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 330.0
	return l

func _skill_button(text: String, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size = Vector2(330.0, 29.0)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 16)
	for s in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.22, 0.42, 0.85) if s == "normal" else Color(0.22, 0.36, 0.62, 0.95)
		sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.0 if s == "normal" else 0.9)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		b.add_theme_stylebox_override(s, sb)
	parent.add_child(b)
	return b

# the right column, rebuilt only when what it shows changes
func _update_skills() -> void:
	var st = player.stats
	var sig := hash([st.cls, player.cheat, player.cheat_used, st.mp_cost(), skill_page, Settings.key_name("bag"), player.skill_rev, player.skill_pts, learn_ask])
	if sig == skill_sig:
		return
	skill_sig = sig
	skill_btns.clear()
	node_btns.clear()
	skill_tips.clear()
	skill_back = null
	learn_yes = null
	learn_no = null
	points_lbl = null
	skill_hover = ""
	for box in [skill_list, skill_view]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var rows := skill_rows(player)
	var page := {}
	for row in rows:
		if str(row.id) == skill_page:
			page = row
	if page.is_empty() and skill_page.begins_with("sk_") and Skills.SKILLS.has(skill_page.substr(3)):
		page = _skill_row(player, skill_page.substr(3))           # an untrained skill, opened from "Other skills"
	if page.is_empty():
		skill_page = ""
	skill_list.visible = page.is_empty()
	skill_view.visible = not page.is_empty()
	if page.is_empty():
		var h := _label(font_money, 19, Color("bfe6ff"), 4, skill_list)
		h.text = "SKILLS"
		var shown_points := false
		for row in rows:
			var id := str(row.id)
			if not shown_points and (row.has("skill") or id == "sk_other"):
				shown_points = true
				points_lbl = _label(font, 16, GOLD, 3, skill_list)
				points_lbl.text = "Skill points: %d" % player.skill_pts
			var short_kind := str(row.kind).get_slice("  ·", 0).get_slice(" (", 0)
			var text := "%s   (%s)" % [row.name, short_kind]
			if row.has("skill"):
				text = "%s   %s" % [row.name, _skill_short(str(row.skill))]
			elif id == "sk_other":
				text = "Other skills..."
			var b := _list_button(text, id, row)
			b.pressed.connect(open_skill.bind(id))
		return
	_skill_label(str(page.name), 22, GOLD, font_head)
	_skill_label(str(page.kind), 14, Color(0.7, 0.86, 1.0))
	for line in page.lines:
		_skill_label(str(line), 16, Color(1.0, 0.7, 0.65) if str(line).begins_with("Flaw:") else Color(0.95, 0.96, 1.0))
	if page.has("skill"):
		_tree_page(str(page.skill))
	elif skill_page == "sk_other":
		for id in Skills.ORDER:
			var row := _skill_row(player, id)
			var b := _list_button("%s   %s" % [row.name, _skill_short(id)], str(row.id), row, skill_view)
			b.pressed.connect(open_skill.bind(str(row.id)))
	skill_back = _skill_button("<  Back", skill_view)
	skill_back.pressed.connect(open_skill.bind(""))

# "Lv 3   40 XP to go"
func _skill_short(id: String) -> String:
	var lv := Skills.level(player.skills, id)
	var g: String = player.skill_grade(id)
	var gt := "  ·  " + g if g != "" else ""
	if lv >= Skills.MAX_LV:
		return "Lv %d%s (max)" % [lv, gt]
	return "Lv %d%s   %d XP to go" % [lv, gt, maxi(ceili(Skills.xp_at(lv + 1) - Skills.xp(player.skills, id)), 0)]

func _list_button(text: String, id: String, tip_row: Dictionary, parent: Node = null) -> Button:
	var b := _skill_button(text, parent if parent != null else skill_list)
	_hoverable(b, id)
	skill_btns[id] = b
	skill_tips[id] = tip_row
	return b

# the skill's tree: each node learned, available or locked (with why), and the confirm line under the one picked
func _tree_page(skill: String) -> void:
	_skill_label("TREE      Skill points: %d" % player.skill_pts, 15, Color("bfe6ff"))
	for nid in Skills.SKILLS[skill].tree:
		var n: Dictionary = Skills.NODES[nid]
		var why := Skills.locked_reason(player.skills, player.skill_nodes, nid)
		var have: bool = player.skill_nodes.has(nid)
		var free: bool = why == "" and not have
		var state := "learned" if have else (("available" if player.skill_pts > 0 else "no point") if free else "locked")
		var b := _skill_button("%s   [%s]" % [n.name, state], skill_view)
		b.add_theme_color_override("font_color", Color(0.65, 1.0, 0.65) if have else (Color(1.0, 0.92, 0.65) if free else Color(0.6, 0.64, 0.74)))
		var req := "Requires: %s" % why.trim_prefix("needs ") if why != "" else ("Learned." if have else "Costs 1 skill point.")
		var art: Dictionary = Arts.ARTS.get(str(n.get("art", "")), {})
		var nums := ""
		if not art.is_empty():
			var cost := ("%d SP" % int(art.sp)) if int(art.sp) > 0 else ("%d MP" % int(round(player.art_mp(art))))
			nums = "\nCost %s  ·  cooldown %s s" % [cost, ("%.1f" % float(art.cd)).trim_suffix(".0")]
		skill_tips[nid] = {"name": n.name, "kind": ("Art" if not art.is_empty() else "Passive") + "  ·  " + state, "short": "%s%s\n%s" % [n.desc, nums, req]}
		node_btns[nid] = b
		_hoverable(b, nid)
		if state == "locked":
			_skill_label("      Needs %s" % why.trim_prefix("needs "), 13, Color(1.0, 0.7, 0.55))
		if free and player.skill_pts > 0:
			b.pressed.connect(func():
				learn_ask = nid
				_update_status())
		if learn_ask == nid and free and player.skill_pts > 0:
			_skill_label("Learn %s for 1 skill point?" % n.name, 15, Color(1.0, 0.95, 0.8))
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			skill_view.add_child(h)
			learn_yes = _skill_button("Yes, learn it", h)
			learn_no = _skill_button("No", h)
			learn_yes.custom_minimum_size.x = 160.0
			learn_no.custom_minimum_size.x = 100.0
			learn_yes.pressed.connect(func():
				learn_ask = ""
				player.learn_node(nid)
				_update_status())
			learn_no.pressed.connect(func():
				learn_ask = ""
				_update_status())

# the status window (Tab): an isekai-style stat sheet; spend points with the + buttons
func _build_status() -> void:
	status_box = _box(Color(0.06, 0.1, 0.2, 0.88))
	var sb := status_box.get_theme_stylebox("panel") as StyleBoxFlat
	sb.border_color = Color("7fc8ff")
	sb.set_border_width_all(2)
	var cols := HBoxContainer.new()                  # the sheet on the left, the skills on the right
	cols.add_theme_constant_override("separation", 26)
	status_box.add_child(cols)
	left_scroll = ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(left_scroll)
	var v := VBoxContainer.new()
	left_scroll.add_child(v)
	status_left = v
	skill_scroll = ScrollContainer.new()
	skill_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	skill_scroll.custom_minimum_size.x = 344.0                 # the column and its scroll bar
	cols.add_child(skill_scroll)
	skill_box = VBoxContainer.new()
	skill_box.custom_minimum_size.x = 330.0
	skill_scroll.add_child(skill_box)
	skill_list = VBoxContainer.new()
	skill_list.add_theme_constant_override("separation", 3)
	skill_box.add_child(skill_list)
	skill_view = VBoxContainer.new()
	skill_view.add_theme_constant_override("separation", 8)
	skill_box.add_child(skill_view)
	status_title = _label(font_money, 26, Color("bfe6ff"), 6, v)
	status_lines = _label(font, 17, Color.WHITE, 4, v)
	for k in ["STR", "VIT", "AGI", "DEX", "INT", "MND", "LUK"]:
		var row := HBoxContainer.new()
		v.add_child(row)
		var l := _label(font, 18, Color.WHITE, 4, row)
		l.custom_minimum_size = Vector2(170, 0)
		var b := Button.new()
		b.text = "+"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			player.stats.spend(k))
		row.add_child(b)
		stat_rows[k] = [l, b]
	status_box.visible = false

# "Rank E Apprentice    Guild points 120 / 400 to D" (at S: no "to" part)
func _rank_line(gd: Dictionary) -> String:
	var rk := str(gd.rank)
	var pts := int(gd.get("points", 0))
	var nxt: int = Quests.rank_n(rk) + 1
	var s := "Rank %s %s    Guild points %d" % [rk, Guild.RANKS.get(rk, ""), pts]
	if nxt >= 1 and nxt < Quests.RANKS.size():
		var nr: String = Quests.RANKS[nxt]
		s += " / %d to %s" % [int(Quests.RANK_POINTS[nr]), nr]
	return s

func _update_status() -> void:
	var st = player.stats
	var ci: Dictionary = st.info()
	status_title.text = "STATUS    Lv %d    %s" % [st.level, ci.get("name", "")] + (" (class Lv %d)" % st.class_level() if ci.get("tier", 0) > 0 else "")
	var gd: Dictionary = player.guild
	var card_line := (_rank_line(gd) + "\n") if gd.has("rank") else "Not registered: see the receptionist at the Adventurer's Guild\n"
	var titles = gd.get("titles", [])
	if titles is Array and not (titles as Array).is_empty():           # a title earned in play (bully.gd: Tavern Brawler)
		card_line += "Title: %s\n" % ", ".join(PackedStringArray(titles))
	if Cheats.has(player.cheat):                                     # the goddess's skill and what it does
		var ci2: Dictionary = Cheats.info(player.cheat)
		card_line += "Cheat skill: %s%s\n%s\n" % [ci2.name, " (spent until you rest)" if player.cheat == "second_wind" and player.cheat_used else "", ci2.effect]
	var gl := ""                                                    # what the gear adds, when it adds anything
	var gparts: Array = []
	for e in [["attack", st.weapon_atk], ["magic", st.gear_matk], ["defence", st.armor], ["magic defence", st.gear_mdef], ["INT", st.gear_int]]:
		if absf(float(e[1])) > 0.001:
			gparts.append("+%s %s" % [Items.Gear.num(float(e[1])), e[0]])
	if gparts.size() > 0:
		gl = "Gear: " + ", ".join(gparts) + "\n"
	var perk_line := ""
	if not player.perks.is_empty():
		var pnames: Array = player.perks.map(func(id): return ClassQ.PERKS[id].name)
		perk_line = "Perks: %s\n" % ", ".join(PackedStringArray(pnames))
	var guard: float = Icons.Classes.guard(str(st.cls))                        # the melee classes' edge
	var guard_line := "Guard: %d%% less damage taken\n" % int(round((1.0 - guard) * 100.0)) if guard < 1.0 else ""
	status_lines.text = card_line + "Passive: %s\n" % ci.get("passive", {}).get("name", "-") + guard_line + perk_line + "HP %d / %d    MP %d / %d    Stamina %d
ATK %d   M.ATK %d   DEF %d   M.DEF %d   Crit %d%%
%sXP %d / %d    Points: %d" % [st.hp, st.max_hp(), st.mp, st.max_mp(), st.max_sp(), st.patk(), st.matk(), st.pdef(), st.mdef(), int(st.crit() * 100.0), gl, st.xp, st.xp_next(), st.points]
	for k in stat_rows:
		stat_rows[k][0].text = "%s   %d" % [k, st.base[k]]
		stat_rows[k][1].disabled = st.points <= 0
	_update_skills()
	var vs := root.get_viewport_rect().size
	# the columns take what they need, no taller than the sheet (or the room), then scroll: the window keeps its size
	var room := minf(maxf(status_left.get_combined_minimum_size().y, 440.0), vs.y - (58.0 * u if tut_text != "" else 8.0) - 40.0)
	left_scroll.custom_minimum_size.y = status_left.get_combined_minimum_size().y
	skill_scroll.custom_minimum_size.y = minf(skill_box.get_combined_minimum_size().y, room)
	var cs := status_box.get_combined_minimum_size()
	# beside the player's frame if it can be, and in the free height between the HUD rects its width crosses
	var frame := _player_frame_rect(vs)
	if not player.partner_view().is_empty():
		frame = frame.merge(_partner_geo(vs))
	var x := vs.x * 0.5 - cs.x * 0.5
	var right: float = map.position.x - 4.0 if map.position.x > vs.x * 0.5 else vs.x - 4.0
	if x < frame.end.x + 4.0 and frame.end.x + 4.0 + cs.x <= right:
		x = frame.end.x + 4.0
	x = maxf(minf(x, minf(right, gold_rect.position.x - 4.0 if gold_rect.has_area() else right) - cs.x), 8.0)   # left of the minimap, so it may use the full height
	var top := 8.0
	var bottom := vs.y - (58.0 * u if tut_text != "" else 8.0)          # the tutorial banner sits under it
	var menu_top := vs.y - 76.0 * u                                     # the round buttons, bottom right
	for r in [frame, Rect2(vs.x - 400.0 * u, menu_top, 400.0 * u, vs.y - menu_top)]:
		if x < (r as Rect2).end.x and x + cs.x > (r as Rect2).position.x:
			bottom = minf(bottom, (r as Rect2).position.y - 4.0)
	for r in [target_rect, map.get_global_rect().merge(gold_rect)]:
		if (r as Rect2).has_area() and x < (r as Rect2).end.x and x + cs.x > (r as Rect2).position.x:
			top = maxf(top, (r as Rect2).end.y + 4.0)
	var over := cs.y - (bottom - top)
	if over > 0.0:
		left_scroll.custom_minimum_size.y -= over
		skill_scroll.custom_minimum_size.y = minf(skill_scroll.custom_minimum_size.y, left_scroll.custom_minimum_size.y)
		cs = status_box.get_combined_minimum_size()
	status_box.size = cs
	status_box.position = Vector2(x, clampf(vs.y * 0.45 - cs.y * 0.5, top, maxf(bottom - cs.y, top)))