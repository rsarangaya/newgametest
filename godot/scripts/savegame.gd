extends RefCounted
# One save slot in user://save.json (IndexedDB on the web): where the player is, level, XP, stat points, stats, HP/MP/stamina,
# money, class (with each class's level), the play counters the appraisal crystal reads, the name and the guild card. Grows with the game (inventory, quests...) — keep "version" up to date. Keys added later without a version bump ("spent", "respecs": the church) are optional: an older save loads without them.

static var PATH: String = _path("save.json")
const VERSION := 8                    # 8: the Tamer's partner; 2: class, class levels, play counters; 3: name and guild card; 4: the class tree; 5: the map fog; 6: the bag, the Item Box and the quick-use item; 7: the gear worn
const Classes := preload("res://scripts/classes.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
const Items := preload("res://scripts/items.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Stats := preload("res://scripts/stats.gd")
const Quests := preload("res://scripts/quests.gd")

static func exists() -> bool:
	return FileAccess.file_exists(PATH)

static func info() -> String:
	if not exists():
		return ""
	var d = _read()
	if d == null:
		return ""
	return "%s  Lv %d  ·  %d gold  ·  %s" % [str(d.get("class", "wanderer")).capitalize(), int(d.get("level", 1)), int(d.get("money", 0)), str(d.get("time", ""))]

static func save(player) -> bool:
	var s = player.stats
	var spot: Vector3 = player.global_position if player.outside_spot == null else player.outside_spot
	var d := {
		"version": VERSION,
		"time": Time.get_datetime_string_from_system(false, true),
		"pos": [spot.x, spot.y, spot.z],                   # inside a building: the spot outside its door
		"yaw": player.yaw if player.outside_spot == null else player.outside_yaw,
		"money": player.money,
		"level": s.level, "xp": s.xp, "points": s.points, "base": s.base, "spent": s.spent, "respecs": player.respecs,
		"hp": s.hp, "mp": s.mp, "sp": s.sp,
		"class": s.cls, "class_levels": s.class_levels, "play": player.play,
		"name": player.player_name, "guild": player.guild, "fog": MapDraw.fog_pack(player.fog),
		"bag": player.inv.to_dict(), "quick": player.quick, "equip": player.eq.to_dict(),
		"partner": player.partner_snapshot(), "quests": player.quests,
	}
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d))
	f.close()
	return true

static func _read():
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return null
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else null

static func load_into(player) -> bool:
	var d = _read()
	if d == null:
		return false
	var s = player.stats
	s.level = int(d.get("level", 1))
	s.xp = int(d.get("xp", 0))
	s.points = int(d.get("points", 0))
	var b: Dictionary = d.get("base", {})
	for k in b:
		s.base[k] = int(b[k])
	s.cls = str(d.get("class", "wanderer"))
	var cl: Dictionary = d.get("class_levels", {})
	s.class_levels = {}
	var old := int(d.get("version", 1)) < 4                # before the tree: Warrior, Knight, Ranger... were all first classes
	if old:
		s.cls = Classes.RENAMED_V3.get(s.cls, s.cls)
	for id in cl:
		var nid: String = Classes.RENAMED_V3.get(id, id) if old else id
		var e := {"lv": int(cl[id].get("lv", 1)), "xp": int(cl[id].get("xp", 0))}
		if not s.class_levels.has(nid) or int(s.class_levels[nid].lv) < e.lv:     # two old classes in one line: keep the higher
			s.class_levels[nid] = e
	if not s.class_levels.has(s.cls):
		s.class_levels[s.cls] = {"lv": 1, "xp": 0}
	var rec = d.get("spent", null)                                  # the points put into each stat (the church's respec); a save from before it has none
	s.spent = {}
	if rec is Dictionary:
		for k in Stats.PRIMARY:
			s.spent[k] = clampi(int(rec.get(k, 0)), 0, maxi(int(s.base.get(k, 5)) - 1, 0))
	else:
		s.spent = Stats.guess_spent(s.level, s.points, s.base, s.cls)    # only the total is certain: see Stats.guess_spent
	player.respecs = maxi(int(d.get("respecs", 0)), 0)
	var pl: Dictionary = d.get("play", {})
	for k in pl:
		if player.play.has(k):
			player.play[k] = pl[k]
	s.hp = minf(float(d.get("hp", s.max_hp())), s.max_hp())
	s.mp = minf(float(d.get("mp", s.max_mp())), s.max_mp())
	s.sp = minf(float(d.get("sp", s.max_sp())), s.max_sp())
	player.money = int(d.get("money", 0))
	player.player_name = str(d.get("name", ""))
	var g = d.get("guild", {})
	player.guild = g if g is Dictionary else {}
	if player.guild.has("rank") and not player.guild.has("points"):
		player.guild["points"] = 0                                    # the guild points came with the quests: an older card has none
	player.quests = Quests.sanitize(d.get("quests", null))             # an older save has no quests
	player.quest_rev += 1
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		player.global_position = Vector3(p[0], p[1] + 0.3, p[2])
		player.prev_pos = player.global_position
		player.cur_pos = player.global_position
		player.velocity = Vector3.ZERO
	player.yaw = float(d.get("yaw", 0.0))
	player.inv.from_dict(d.get("bag", {}))                          # a save from before version 6 has no bag: it starts empty
	player.quick = str(d.get("quick", ""))
	if player.quick != "" and not Items.usable(player.quick):
		player.quick = ""
	if d.has("equip") and d.equip is Dictionary:                    # version 7: what was worn comes back as it was
		player._halt_actions()
		player.eq.from_dict(d.equip)
		player.refresh_gear()
	else:                                                           # an older save: the class's starter weapon on, everything else as it was
		player.eq.clear()
		player.equip_class()
	s.hp = minf(float(d.get("hp", s.max_hp())), s.max_hp())         # the gear's HP and MP count: set again now that it is on
	s.mp = minf(float(d.get("mp", s.max_mp())), s.max_mp())
	player.fog = MapDraw.fog_unpack(str(d.get("fog", "")))          # an older save has no fog: Aldwick revealed, the rest blank
	var pd = d.get("partner", {})                                   # version 8: the Tamer's partner (an older save has none); it appears with the next sync
	if is_instance_valid(player.partner):
		player.partner.remove_from_group("allies")
		player.partner.queue_free()
	player.partner = null
	player.partner_data = pd if pd is Dictionary and Tamer.data_ok(pd) else {}
	player.partner_sync()
	return true

# A test run (godot -s res://tests/...) uses its own files under user://test/, so a test that is killed half-way
# can never touch the player's real save or settings.
static func _testing() -> bool:
	for a in OS.get_cmdline_args():
		if str(a).begins_with("res://tests/") or str(a).contains("/tests/"):
			return true
	return false

static func _path(file: String) -> String:
	if _testing():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://test"))
		return "user://test/" + file
	return "user://" + file
