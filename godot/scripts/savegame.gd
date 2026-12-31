extends RefCounted
# One save slot in user://save.json (IndexedDB on the web): where the player is, level, XP, stat points, stats, HP/MP/stamina,
# money, class (with each class's level), the play counters the appraisal crystal reads, the name and the guild card. Grows with the game (inventory, quests...) — keep "version" up to date. Keys added later without a version bump ("spent", "respecs": the church; "skills", "skill_nodes", "skill_pts": M4.6e1) are optional: an older save loads without them.

static var PATH: String = _path("save.json")
const VERSION := 9                    # 9: the bigger world (a 128 x 128 fog grid); 8: the Tamer's partner; 2: class, class levels, play counters; 3: name and guild card; 4: the class tree; 5: the map fog; 6: the bag, the Item Box and the quick-use item; 7: the gear worn
const Classes := preload("res://scripts/classes.gd")
const MapDraw := preload("res://scripts/mapdraw.gd")
const Items := preload("res://scripts/items.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Stats := preload("res://scripts/stats.gd")
const Quests := preload("res://scripts/quests.gd")
const Relations := preload("res://scripts/relations.gd")
const ClassQ := preload("res://scripts/classquests.gd")
const Cheats := preload("res://scripts/cheats.gd")
const Skills := preload("res://scripts/skills.gd")
const World := preload("res://scripts/world.gd")

static func exists() -> bool:
	return FileAccess.file_exists(PATH)

static func info() -> String:
	if not exists():
		return ""
	var d = _read()
	if d == null:
		return ""
	var cls := str(d.get("class", "wanderer"))
	if int(d.get("version", 1)) < 4:
		cls = Classes.RENAMED_V3.get(cls, cls)
	return "%s  Lv %d  ·  %d gold  ·  %s" % [Classes.info(cls).name, int(d.get("level", 1)), int(d.get("money", 0)), str(d.get("time", ""))]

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
		"cheat": player.cheat, "cheat_used": player.cheat_used, "relations": player.relations,
		"perks": player.perks,
		"skills": player.skills, "skill_nodes": player.skill_nodes, "skill_pts": player.skill_pts,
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
	if d.has("skills"):
		player.skills = Skills.clean_skills(d.skills)
		player.skill_nodes = Skills.clean_nodes(d.get("skill_nodes", []))
		player.skill_pts = maxi(int(d.get("skill_pts", 0)), 0)
	else:                                                           # a save from before skills: a point for each level gained, and the class's key skill
		player.skills = {}
		player.skill_nodes = []
		player.skill_pts = maxi(s.level - 1, 0)
		var line: Array = Classes.lineage(s.cls)
		var key := Skills.key_skill(str(line[0])) if not line.is_empty() else ""
		if key != "":
			Skills.set_level(player.skills, key, mini(Skills.MAX_LV, 2 + int(s.class_levels[s.cls].lv) / 5))
	player.skill_rev += 1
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
	var ch := str(d.get("cheat", ""))                               # an older save has no cheat skill (nor an unknown one)
	player.cheat = ch if Cheats.has(ch) else ""
	player.cheat_used = bool(d.get("cheat_used", false))
	player.player_name = str(d.get("name", ""))
	var g = d.get("guild", {})
	player.guild = g if g is Dictionary else {}
	if player.guild.has("rank") and not player.guild.has("points"):
		player.guild["points"] = 0                                    # the guild points came with the quests: an older card has none
	player.quests = Quests.sanitize(d.get("quests", null))             # an older save has no quests
	player.relations = Relations.sanitize(d.relations) if d.has("relations") else Relations.derive(player.guild)
	player.perks = ClassQ.clean_perks(d.get("perks", []))           # an older save has none
	player.quest_rev += 1
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		player.global_position = settle(Vector3(p[0], p[1], p[2]), int(d.get("version", 1))) + Vector3.UP * 0.3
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
	# M4.8r: a registered Adventurer whose crystal woke a class skill has it at level 3 with its root learned (never lowered, no point spent)
	if player.guild.has("rank") and s.cls == "wanderer":
		Skills.awaken(player.skills, player.skill_nodes, str(player.guild.get("awakened", "")))
	player.fog = MapDraw.fog_unpack(str(d.get("fog", "")))          # an older save has no fog: Aldwick revealed, the rest blank
	player.end_ally()
	var pd = d.get("partner", {})                                   # version 8: the Tamer's partner (an older save has none); it appears with the next sync
	if is_instance_valid(player.partner):
		player.partner.remove_from_group("allies")
		player.partner.queue_free()
	player.partner = null
	player.partner_data = pd if pd is Dictionary and Tamer.data_ok(pd) else {}
	player.partner_sync()
	Quests.grant_guild_step(player)                                 # a save from before the guild step, unregistered (M4.6c)
	return true

# where a saved position goes in the world as it is now (MX.1: the old sea and ring of hills are land): lifted onto the ground when it is under
# it; in the sea or outside the walls, the South Gate
static func settle(at: Vector3, ver := VERSION) -> Vector3:
	World.ensure()
	var g := World.height(at.x, at.z)
	var moved_land := ver < 9 and Vector2(at.x, at.z).length() > 182.0 and at.x > -160.0          # the old ring of hills: that ground is new (the west coast is not)
	if at.y < g - 0.3 or (moved_land and at.y > g + 1.5):
		at.y = g
	if not World.playable(at.x, at.z) or at.y < -1.0:
		var x := World.GATE_S.x
		var z := World.GATE_S.y - 4.0
		return Vector3(x, World.height(x, z), z)
	return at

# ---------- export and import (M4.5ua): the save on disk as a JSON file the player can keep ----------

const MAX_BYTES := 2 * 1024 * 1024
const MAX_DEPTH := 64                    # a real save nests 6 deep; far deeper text could overflow the parser
const KEEP_BACKUPS := 5
const NEWER := "This save is from a newer version of the game"
const DAMAGED := "The save file is damaged (%s)"
static var backup_dir: String = PATH.get_base_dir()     # a var so a test can make the backup fail

# the save on disk as readable JSON; "" when there is none or it cannot be read
static func export_text() -> String:
	var d = _read()
	return "" if d == null else JSON.stringify(d, "\t")

static func export_name() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "isekai-save-%04d-%02d-%02d-%02d%02d.json" % [t.year, t.month, t.day, t.hour, t.minute]

# "" when the text is a save this game can load, else a short reason. Nothing is touched.
static func validate(text: String) -> String:
	return str(_parse(text)[0])

# validates, backs up the current save and puts the new one in its place; "" or why not (the current save is then untouched)
static func import_text(text: String) -> String:
	var r := _parse(text)
	if r[0] != "":
		return r[0]
	if exists() and not _backup():
		return "Could not back up your current save: nothing was changed"
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return "Could not write the save"
	f.store_string(JSON.stringify(r[1]))
	f.close()
	return ""

# the backups in backup_dir, oldest first (the names sort by time)
static func backups() -> Array:
	var out: Array = []
	for n in DirAccess.get_files_at(backup_dir):
		if n.begins_with("save-backup-") and n.ends_with(".json"):
			out.append(backup_dir.path_join(n))
	out.sort()
	return out

static func _backup() -> bool:
	var bytes := FileAccess.get_file_as_bytes(PATH)
	if bytes.is_empty() and FileAccess.get_open_error() != OK:
		return false
	var now := Time.get_unix_time_from_system()
	var stamp := Time.get_datetime_string_from_unix_time(int(now)).replace("-", "").replace(":", "").replace("T", "-")
	var file := ""
	var n := 0
	while file == "" or FileAccess.file_exists(file):
		file = backup_dir.path_join("save-backup-%s-%03d-%02d.json" % [stamp, int(fmod(now, 1.0) * 1000.0), n])
		n += 1
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(bytes)
	f.close()
	if FileAccess.get_file_as_bytes(file) != bytes:
		DirAccess.remove_absolute(file)
		return false
	var old := backups()
	old.erase(file)                                   # never the one just made, even if the clock went back
	while old.size() > KEEP_BACKUPS - 1:
		DirAccess.remove_absolute(old.pop_front())
	return true

# [reason, data]: data is the parsed save when the reason is ""
static func _parse(text: String) -> Array:
	if text.length() > MAX_BYTES or text.to_utf8_buffer().size() > MAX_BYTES:
		return ["The file is too large", null]
	text = text.trim_prefix("\ufeff")                   # an editor may add a byte order mark
	if _too_deep(text):
		return ["This is not a save file", null]
	var json := JSON.new()                               # parse() reports a failure quietly, parse_string() logs it
	if json.parse(text) != OK or not (json.data is Dictionary):
		return ["This is not a save file", null]
	var d: Dictionary = json.data
	var v = d.get("version", null)
	if not _whole_number(v) or v < 1:
		return ["This is not a save file", null]
	if v > VERSION:
		return [NEWER, null]
	var bad := _check(d, int(v))
	return [DAMAGED % bad if bad != "" else "", d]

static func _too_deep(text: String) -> bool:
	var depth := 0
	var quoted := false
	var i := 0
	var n := text.length()
	while i < n:
		var c := text.unicode_at(i)
		if quoted:
			if c == 92:                                   # a backslash: skip what it escapes
				i += 1
			elif c == 34:
				quoted = false
		elif c == 34:
			quoted = true
		elif c == 91 or c == 123:
			depth += 1
			if depth > MAX_DEPTH:
				return true
		elif c == 93 or c == 125:
			depth -= 1
		i += 1
	return false

# every known key has the type save() writes and load_into() expects; returns the first that does not
static func _check(d: Dictionary, ver: int) -> String:
	if not d.has("level"):
		return "level"
	for k in ["level", "xp", "points", "money", "hp", "mp", "sp", "yaw", "respecs", "skill_pts"]:
		if d.has(k) and not _number(d[k]):
			return k
	if not _whole_number(d.level) or d.level < 1 or d.level > 999:
		return "level"
	if d.has("money") and (d.money < 0 or d.money > 1e9):
		return "money"
	for k in ["class", "name", "fog", "quick", "time", "cheat"]:
		if d.has(k) and not (d[k] is String):
			return k
	if d.has("cheat_used") and not (d.cheat_used is bool):
		return "cheat_used"
	if d.has("skill_pts") and (not _whole_number(d.skill_pts) or d.skill_pts < 0 or d.skill_pts > 9999):
		return "skill_pts"
	if d.has("skills"):
		if not (d.skills is Dictionary):
			return "skills"
		for e in d.skills.values():
			if not (e is Dictionary and _all_numbers(e)):
				return "skills"
	if d.has("skill_nodes"):
		if not (d.skill_nodes is Array):
			return "skill_nodes"
		for n in d.skill_nodes:
			if not (n is String):
				return "skill_nodes"
	if d.has("class"):
		var cls: String = d["class"]
		if ver < 4:
			cls = Classes.RENAMED_V3.get(cls, cls)
		if not (Classes.BASE.has(cls) or Classes.MASTERS.has(cls)):
			return "class"
	if d.has("pos"):
		var p = d.pos
		if not (p is Array and p.size() == 3 and _number(p[0]) and _number(p[1]) and _number(p[2])):
			return "pos"
	for k in ["base", "class_levels", "play", "guild", "bag", "equip", "partner", "spent"]:
		if d.has(k) and not (d[k] is Dictionary):
			return k
	for k in ["base", "play", "spent"]:
		if not _all_numbers(d.get(k, {})):
			return k
	for e in d.get("class_levels", {}).values():
		if not (e is Dictionary and _all_numbers(e)):
			return "class_levels"
	if not _guild_ok(d.get("guild", {})):
		return "guild"
	if not _bag_ok(d.get("bag", {})):
		return "bag"
	for id in d.get("equip", {}).values():
		if not (id is String):
			return "equip"
	var pt: Dictionary = d.get("partner", {})
	if pt.has("kind") and not (pt.kind is String):
		return "partner"
	for k in ["level", "xp", "hp", "seed", "faint"]:
		if pt.has(k) and not _number(pt[k]):
			return "partner"
	var q = d.get("quests", null)
	if q != null and not _quests_ok(q):
		return "quests"
	if d.has("relations") and not _relations_ok(d.relations):
		return "relations"
	if d.has("perks") and not (d.perks is Array and (d.perks as Array).all(func(p): return p is String)):
		return "perks"
	return ""

static func _relations_ok(r) -> bool:
	if not (r is Dictionary):
		return false
	for e in r.values():
		if not (e is Dictionary and _whole_number(e.get("aff", 0)) and int(e.get("aff", 0)) >= -1 and int(e.get("aff", 0)) <= 3):
			return false
		if not (e.get("met", "") is String and e.get("note", "") is String and _number(e.get("n", 0))):
			return false
	return true

static func _number(v) -> bool:
	return (v is float or v is int) and is_finite(v)

static func _whole_number(v) -> bool:
	return _number(v) and float(v) == floorf(float(v))

static func _all_numbers(d: Dictionary) -> bool:
	for v in d.values():
		if not _number(v):
			return false
	return true

# the card: the keys the game reads (guild.gd, quests.gd, bully.gd, hud.gd)
static func _guild_ok(g: Dictionary) -> bool:
	for k in ["name", "rank", "grade", "registered", "branch", "bully", "awakened"]:
		if g.has(k) and not (g[k] is String):
			return false
	for k in ["points", "apt_seed"]:
		if g.has(k) and not _number(g[k]):
			return false
	if g.has("nudges") and not (g.nudges is Dictionary and _all_numbers(g.nudges)):
		return false
	for k in ["apt", "skill_apt"]:
		if g.has(k):
			if not (g[k] is Dictionary):
				return false
			for v in g[k].values():
				if not (v is String):
					return false
	if g.has("titles"):
		if not (g.titles is Array):
			return false
		for v in g.titles:
			if not (v is String):
				return false
	return true

static func _bag_ok(b: Dictionary) -> bool:
	var slots = b.get("slots", [])
	var box = b.get("box", {})
	if not (slots is Array and box is Dictionary and _all_numbers(box)):
		return false
	for e in slots:
		if e is Array and e.size() == 2 and not _number(e[1]):
			return false
	return not b.has("seen") or b.seen is bool or _number(b.seen)

# Quests.sanitize() drops what it does not know, but converts what it does: those values must be convertible
static func _quests_ok(q) -> bool:
	if not (q is Dictionary):
		return false
	for k in ["serial", "refresh_t"]:
		if q.has(k) and not _number(q[k]):
			return false
	for k in ["contracts", "world", "active", "done", "choices"]:
		if q.has(k) and not (q[k] is Dictionary):
			return false
	if not _all_numbers(q.get("done", {})):
		return false
	for k in ["contracts", "world"]:                       # recipes: ints and strings (contracts.gd)
		for rec in q.get(k, {}).values():
			if not (rec is Dictionary):
				return false
			for v in rec.values():
				if not (v is String or v is bool or _number(v)):
					return false
	for a in q.get("active", {}).values():
		if not (a is Dictionary):
			return false
		var p = a.get("progress", [])
		if not (p is Array):
			return false
		for v in p:
			if not _number(v):
				return false
		var tr = a.get("track", true)
		if not (tr is bool or _number(tr)):
			return false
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
