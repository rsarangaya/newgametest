extends CharacterBody3D
# A monster: a solid capsule on the characters layer with RPG stats and a simple AI: wander near home, notice the player, chase,
# attack with a telegraphed wind-up, stagger when hit (big monsters shrug it off), die, drop XP and money. Models are Quaternius
# CC0 packs converted by tools/blender/convert_fbx.py; clips are found by keyword so any of those models works. The goblin is our own
# model (tools/blender/make_goblin.py) on the townsfolk's humanoid rig: it plays the humanoid clips of assets/anim ("rig" kinds, see
# _rig_clips) with a hunched posture laid over them every frame (in _process).

const Stats := preload("res://scripts/stats.gd")
const FX := preload("res://scripts/fx.gd")
const Character := preload("res://scripts/character.gd")
const Tamer := preload("res://scripts/tamer.gd")
const Icons := preload("res://scripts/icons.gd")
const World := preload("res://scripts/world.gd")
const Screen := preload("res://scripts/screen.gd")
const BAR_PX := 80.0                 # the HP bar's width on screen at 720p (times the UI scale); bosses
const BAR_PX_BIG := 110.0
const Critters := preload("res://scripts/critters.gd")
const Projectile := preload("res://scripts/projectile.gd")
const UAL := preload("res://assets/anim/ual_standard.glb")
const UAL2 := preload("res://assets/anim/ual2_standard.glb")

# kind -> model, height (m; "model_h" if the model is taller than it stands), level, stats, walk/run speed, sight, attack range, attack power, xp, money, resistances, extras
const KINDS := {
	"slime": {"model": "slime", "h": 0.75, "lv": 1, "st": {"STR": 4, "VIT": 2}, "walk": 1.2, "run": 2.6, "sight": 7.0, "range": 1.3, "mult": 1.0,
		"xp": 12, "money": 3, "res": {"blunt": 0.5, "slash": -0.15, "fire": -0.3}, "shy": true, "hue": 0.57, "jelly": true},
	"wolf": {"model": "wolf", "h": 0.95, "lv": 3, "st": {"STR": 7, "VIT": 4, "AGI": 10}, "walk": 1.8, "run": 7.0, "sight": 16.0, "range": 1.7, "mult": 1.0,
		"xp": 26, "money": 0, "res": {"ice": 0.3, "fire": -0.3}, "lunge": true, "color": Color(0.46, 0.43, 0.47), "fur": true, "turn": -PI * 0.5,
		"clips": {"idle": "WolfArmature|WolfArmature|Idle", "walk": "WolfArmature|WolfArmature|Trot", "run": "WolfArmature|WolfArmature|Gallop"},   # made in Blender (tools/blender/make_wolf_gait.py)
		"walk_v": 0.93, "run_v": 3.14, "gait_max": 2.4, "gait_up": 1.9, "gait_dn": 1.65},   # ground speed of each clip at rate 1 (m/s, measured by tests/gaittest.gd); trot to gallop switch speeds with hysteresis
	# the giant rat (M4.3a): the wolf's model at 0.55 size in a greyer, browner coat, with its clips and measured speeds scaled by the size (placeholder look)
	"rat": {"model": "wolf", "h": 0.52, "lv": 2, "st": {"STR": 5, "VIT": 3, "AGI": 9}, "walk": 1.0, "run": 3.85, "sight": 12.0, "range": 1.1, "mult": 0.9,
		"xp": 14, "money": 0, "res": {"fire": -0.4}, "lunge": true, "turn": -PI * 0.5, "fur": true,
		"fur_cols": [Color(0.24, 0.17, 0.12), Color(0.46, 0.34, 0.25), Color(0.64, 0.52, 0.42)],
		"clips": {"idle": "WolfArmature|WolfArmature|Idle", "walk": "WolfArmature|WolfArmature|Trot", "run": "WolfArmature|WolfArmature|Gallop"},
		"walk_v": 0.51, "run_v": 1.73, "gait_max": 2.4, "gait_up": 1.05, "gait_dn": 0.91},
	"goblin": {"model": "goblin", "h": 1.0, "model_h": 1.3, "lv": 4, "st": {"STR": 8, "VIT": 6, "DEX": 8}, "walk": 1.6, "run": 4.6, "sight": 14.0, "range": 1.5, "mult": 1.1,
		"xp": 34, "money": 9, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.3, "hunch": 1.0,
		"weapons": ["Goblin_Club", "Goblin_Knife"], "atk_speed": 1.0,                  # Sword_Attack lands its blow 0.40 s in, the strike moment below (45% of 0.9 s)
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	# the goblin scouts (M4.3a): the goblin's spec, a level higher in stats and a darker, olive-brown skin (a quest kind of their own)
	"goblin_scout": {"model": "goblin", "h": 1.0, "model_h": 1.3, "lv": 4, "st": {"STR": 9, "VIT": 6, "DEX": 9}, "walk": 1.6, "run": 4.8, "sight": 15.0, "range": 1.5, "mult": 1.1,
		"xp": 38, "money": 12, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.3, "hunch": 1.0, "tints": [Vector3(0.62, 0.70, 0.52), Vector3(0.70, 0.66, 0.54), Vector3(0.58, 0.66, 0.60)],
		"weapons": ["Goblin_Club", "Goblin_Knife"], "atk_speed": 1.0,
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	# the goblin den (M4.3b): its guards (the goblin's spec, a level up, a red-brown skin) and the chief (the goblin model at 1.5x: a boss, with about 4x
	# a goblin's HP, slower and heavier blows: "big" gives it the (boss) frame, the 1.4 s swing and no flinching at light hits; the Tamer cannot calm it)
	"den_goblin": {"model": "goblin", "h": 1.0, "model_h": 1.3, "lv": 5, "st": {"STR": 10, "VIT": 7, "DEX": 9}, "walk": 1.6, "run": 4.8, "sight": 15.0, "range": 1.5, "mult": 1.15,
		"xp": 46, "money": 14, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.3, "hunch": 1.0, "tints": [Vector3(0.86, 0.66, 0.54), Vector3(0.92, 0.72, 0.58), Vector3(0.78, 0.62, 0.58)],
		"weapons": ["Goblin_Club", "Goblin_Knife"], "atk_speed": 1.0,
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"goblin_chief": {"model": "goblin", "h": 1.5, "model_h": 1.95, "lv": 7, "st": {"STR": 16, "VIT": 46, "DEX": 8}, "walk": 1.4, "run": 3.9, "sight": 16.0, "range": 2.1, "mult": 1.7,
		"xp": 120, "money": 40, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.45, "hunch": 0.8, "big": true,
		"tints": [Vector3(0.66, 0.74, 0.50), Vector3(0.72, 0.70, 0.46)],
		"weapons": ["Goblin_Club", "Goblin_Knife"], "weapon_odds": 1.0, "atk_speed": 0.64,                                   # the 0.9 s swing of the goblin stretched to the 1.4 s of a big one: the blow lands at 0.63 s
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"skeleton": {"model": "skeleton", "h": 1.8, "lv": 5, "st": {"STR": 10, "VIT": 6}, "walk": 1.4, "run": 3.8, "sight": 13.0, "range": 1.8, "mult": 1.2,
		"xp": 44, "money": 6, "res": {"pierce": 0.4, "slash": 0.15, "blunt": -0.4, "light": -0.5, "dark": 0.5}, "bone": true},
	"bat": {"model": "bat", "h": 0.55, "lv": 2, "st": {"STR": 5, "VIT": 2, "AGI": 12}, "walk": 2.5, "run": 5.0, "sight": 12.0, "range": 1.4, "mult": 0.8,
		"xp": 16, "money": 1, "res": {"wind": -0.4, "earth": 0.5}, "fly": 2.2, "lift": 2.4},
	"yeti": {"model": "yeti", "h": 4.4, "lv": 10, "st": {"STR": 22, "VIT": 30}, "walk": 1.5, "run": 4.2, "sight": 22.0, "range": 3.4, "mult": 1.7,
		"xp": 420, "money": 140, "res": {"ice": 0.8, "fire": -0.5}, "big": true},
	# the named bounty monsters (M4.5a, contracts.gd BOUNTIES) and the D-rank exam's beast: a common kind's model and spec, 1.4 to 2x its size, a tint of their own, four to
	# six levels up and about 3.5x its HP (`hp_extra`: health without the defence a high VIT adds), "big" (the boss frame, the slow heavy swing, no flinching at light hits,
	# no taming), more XP and money. "name" and "rank" go on the name plate and the target frame, like Brann. They exist only while their contract is taken (main.gd _sync_bounties).
	"greyfang": {"model": "wolf", "h": 1.4, "lv": 8, "st": {"STR": 13, "VIT": 7, "AGI": 12}, "hp_extra": 254.0, "walk": 1.9, "run": 7.2, "sight": 18.0, "range": 2.2, "mult": 1.15,
		"xp": 110, "money": 45, "res": {"ice": 0.3, "fire": -0.3}, "lunge": true, "fur": true, "turn": -PI * 0.5, "big": true, "name": "Greyfang", "rank": "E",
		"fur_cols": [Color(0.5, 0.52, 0.6), Color(0.76, 0.78, 0.86), Color(0.92, 0.93, 0.97)],
		"clips": {"idle": "WolfArmature|WolfArmature|Idle", "walk": "WolfArmature|WolfArmature|Trot", "run": "WolfArmature|WolfArmature|Gallop"},
		"walk_v": 1.37, "run_v": 4.62, "gait_max": 2.4, "gait_up": 2.8, "gait_dn": 2.43},
	"ashen_alpha": {"model": "wolf", "h": 1.9, "lv": 14, "st": {"STR": 24, "VIT": 14, "AGI": 14}, "hp_extra": 560.0, "walk": 2.2, "run": 7.5, "sight": 22.0, "range": 2.8, "mult": 1.5,
		"xp": 400, "money": 120, "res": {"ice": 0.3, "fire": -0.2}, "lunge": true, "fur": true, "turn": -PI * 0.5, "big": true, "name": "The Ashen Alpha", "rank": "D",
		"fur_cols": [Color(0.16, 0.16, 0.19), Color(0.4, 0.38, 0.4), Color(0.64, 0.62, 0.62)],
		"clips": {"idle": "WolfArmature|WolfArmature|Idle", "walk": "WolfArmature|WolfArmature|Trot", "run": "WolfArmature|WolfArmature|Gallop"},
		"walk_v": 1.86, "run_v": 6.28, "gait_max": 2.2, "gait_up": 3.8, "gait_dn": 3.3},
	"king_wobble": {"model": "slime", "h": 1.2, "lv": 6, "st": {"STR": 8, "VIT": 5}, "hp_extra": 154.0, "walk": 1.3, "run": 3.0, "sight": 9.0, "range": 1.9, "mult": 1.1,
		"xp": 70, "money": 30, "res": {"blunt": 0.5, "slash": -0.15, "fire": -0.3}, "hue": 0.13, "jelly": true, "big": true, "name": "King Wobble", "rank": "E"},
	"skrag": {"model": "goblin", "h": 1.4, "model_h": 1.82, "lv": 9, "st": {"STR": 15, "VIT": 8, "DEX": 12}, "hp_extra": 346.0, "walk": 1.6, "run": 4.8, "sight": 16.0, "range": 1.9, "mult": 1.3,
		"xp": 180, "money": 60, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.42, "hunch": 0.9, "big": true, "name": "Skrag One-Ear", "rank": "E",
		"tints": [Vector3(0.74, 0.52, 0.46)], "weapons": ["Goblin_Club", "Goblin_Knife"], "weapon_odds": 1.0, "atk_speed": 0.64,
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"old_rattlebones": {"model": "skeleton", "h": 2.5, "lv": 10, "st": {"STR": 18, "VIT": 9}, "hp_extra": 354.0, "walk": 1.4, "run": 3.6, "sight": 15.0, "range": 2.4, "mult": 1.35,
		"xp": 220, "money": 60, "res": {"pierce": 0.4, "slash": 0.15, "blunt": -0.4, "light": -0.5, "dark": 0.5}, "bone": true, "bone_col": Color(0.62, 0.55, 0.78), "big": true,
		"name": "Old Rattlebones", "rank": "D"},
	# Brann the Boulder (M4.4b, bully.gd): the tavern bully, a rank D brawler. A folk model (the labourer, 1.1x) on the humanoid rig with no weapon and no hunch, fists
	# (Punch_Jab), about 3x a goblin's HP (460, the extra as `hp_extra` so his defence stays low) and a punch about 1.3x a goblin's club, far under the chief's. He never dies: at 0 HP he
	# yields ("yield": no XP, no loot, no quest_kill) and bully.gd ends the brawl. "name" and "rank" go on the name plate and the target frame.
	"bully": {"folk": "folk_labourer", "h": 1.98, "lv": 8, "st": {"STR": 9, "VIT": 8, "DEX": 8}, "hp_extra": 240.0, "walk": 1.6, "run": 4.0, "sight": 30.0, "range": 1.6, "mult": 1.0,
		"xp": 0, "money": 0, "res": {}, "rig": true, "r": 0.4, "hunch": 0.0, "yield": true, "name": "Brann the Boulder", "rank": "D", "atk_speed": 1.0,
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Punch_Jab", "hit": "Hit_Chest", "yield": "Idle_No"}},
	# the class quests (M4.8a, classquests.gd). "object": a primitive model from critters.gd, used at its own size (no rig, no clips);
	# "hop": it bounces as it moves; "bolt": it attacks from range with a projectile; "summons": [kind, n] at half HP
	"corwin": {"folk": "folk_farmer", "grey": true, "h": 1.85, "lv": 9, "st": {"STR": 13, "VIT": 10, "DEX": 12}, "hp_extra": 160.0, "walk": 1.6, "run": 4.2, "sight": 30.0, "range": 1.9, "mult": 1.1,
		"xp": 0, "money": 0, "res": {}, "rig": true, "r": 0.38, "hunch": 0.0, "yield": true, "name": "Corwin", "rank": "E", "atk_speed": 1.0, "hand": ["sword"],
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "yield": "Idle_No"}},
	"goblin_warlord": {"model": "goblin", "h": 1.8, "model_h": 2.34, "lv": 13, "st": {"STR": 22, "VIT": 58, "DEX": 10}, "walk": 1.4, "run": 3.8, "sight": 16.0, "range": 2.4, "mult": 2.0,
		"xp": 240, "money": 80, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.55, "hunch": 0.7, "big": true, "name": "Goblin Warlord", "rank": "E",
		"tints": [Vector3(0.46, 0.52, 0.34)], "weapons": ["Goblin_Club"], "weapon_odds": 1.0, "atk_speed": 0.56,
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"possessed": {"object": "possessed", "h": 0.85, "lv": 5, "st": {"STR": 8, "VIT": 7, "DEX": 8}, "walk": 1.1, "run": 3.2, "sight": 12.0, "range": 1.3, "mult": 0.8,
		"xp": 24, "money": 0, "res": {"fire": -0.4}, "r": 0.38, "hop": true, "wander": 1.6, "name": "Possessed", "rank": "F"},
	"grimoire": {"object": "grimoire", "h": 0.8, "lv": 12, "st": {"STR": 9, "INT": 14, "VIT": 14, "DEX": 12}, "hp_extra": 260.0, "walk": 1.3, "run": 3.0, "sight": 22.0, "range": 12.0, "mult": 1.0,
		"xp": 0, "money": 0, "res": {"fire": -0.3, "dark": 0.4}, "r": 0.4, "wander": 2.5, "fly": 1.2, "big": true, "yield": true, "yield_counts": true, "bolt": 13.0, "summons": ["possessed", 2],
		"name": "The Grimoire", "rank": "E"},
	# the Archer's trial (M4.8b): two poachers and Hask, who yields without pay (the quest kill counts)
	"poacher": {"folk": "folk_farmer", "folks": ["folk_farmer", "folk_labourer"], "kit": "poacher", "h": 1.78, "lv": 10, "st": {"STR": 13, "VIT": 10, "DEX": 12}, "walk": 1.7, "run": 4.9, "sight": 16.0, "range": 1.7, "mult": 1.2,
		"xp": 90, "money": 30, "res": {}, "rig": true, "r": 0.36, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["dagger", "axe_small"], "name": "Poacher", "rank": "E",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"hask": {"folk": "folk_labourer", "kit": "hask", "h": 1.9, "lv": 12, "st": {"STR": 16, "VIT": 12, "DEX": 14}, "hp_extra": 320.0, "walk": 1.7, "run": 5.0, "sight": 20.0, "range": 1.8, "mult": 1.25,
		"xp": 0, "money": 0, "res": {}, "rig": true, "r": 0.4, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["sword"], "yield": true, "yield_counts": true, "name": "Hask", "rank": "E",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "yield": "Idle_No"}},
	# Wanted bandits (M4.5b, contracts.gd WANTED): folk models on the humanoid rig, upright, a weapon from assets/weapons in the right hand (`hand`, picked by the seed).
	# A bandit is a goblin-plus fighter; they never come within the wall (`no_town`). The leaders are named, about 3x a bandit's HP (`hp_extra`) and yield at 0 HP like
	# Brann but pay out (`yield_pays`: XP, money and the quest kill, then they sink away after 3 s). Their quest kind is `qkind` (the Ferry brothers share one).
	"bandit": {"folk": "folk_hunter", "folks": ["folk_hunter", "folk_scout", "folk_labourer", "folk_ranger"], "h": 1.78, "lv": 6, "st": {"STR": 10, "VIT": 7, "DEX": 9}, "walk": 1.7, "run": 4.9, "sight": 16.0, "range": 1.7, "mult": 1.2,
		"xp": 58, "money": 22, "res": {}, "rig": true, "r": 0.36, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["dagger", "axe_small", "sword"],
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"red_jory": {"folk": "folk_hunter", "h": 1.95, "lv": 9, "st": {"STR": 14, "VIT": 10, "DEX": 11}, "hp_extra": 324.0, "walk": 1.7, "run": 5.0, "sight": 18.0, "range": 1.8, "mult": 1.3,
		"xp": 170, "money": 70, "res": {}, "rig": true, "r": 0.4, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["sword"], "yield": true, "yield_pays": true, "name": "Red Jory", "rank": "E",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01", "yield": "Idle_No"}},
	"hal_ferry": {"folk": "folk_labourer", "h": 2.0, "lv": 11, "st": {"STR": 17, "VIT": 12, "DEX": 10}, "hp_extra": 320.0, "walk": 1.6, "run": 4.8, "sight": 18.0, "range": 1.9, "mult": 1.35,
		"xp": 230, "money": 90, "res": {}, "rig": true, "r": 0.42, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["axe_small"], "yield": true, "yield_pays": true, "qkind": "ferry_brother", "name": "Hal Ferry", "rank": "D",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01", "yield": "Idle_No"}},
	"cob_ferry": {"folk": "folk_scout", "h": 1.9, "lv": 11, "st": {"STR": 14, "VIT": 12, "DEX": 14}, "hp_extra": 320.0, "walk": 1.7, "run": 5.2, "sight": 18.0, "range": 1.7, "mult": 1.3,
		"xp": 230, "money": 90, "res": {}, "rig": true, "r": 0.38, "hunch": 0.0, "atk_speed": 1.0, "no_town": true, "hand": ["dagger"], "yield": true, "yield_pays": true, "qkind": "ferry_brother", "name": "Cob Ferry", "rank": "D",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01", "yield": "Idle_No"}},
	# MX.2 stage A: the new species. Each switches its own behaviour on by these keys (old kinds have none of them): "roar"/"swing" sounds, "guard" (a shield:
	# the share a frontal blow keeps), "leads" (goblins within this are spurred on), "heavy" (a wind-up blow that breaks a block), "rage" (below this share of HP),
	# "charge" (the boar), "slam"/"boulder" (the giant), "arrow" (a bolt that is an arrow), "keep" (stands off), "melee" (the reach of a tamed one)
	"boar": {"model": "boar", "h": 1.0, "lv": 5, "st": {"STR": 9, "VIT": 7, "AGI": 8}, "hp_extra": 980.0, "walk": 1.4, "run": 5.6, "sight": 14.0, "range": 1.5, "mult": 1.75,
		"xp": 52, "money": 0, "res": {"ice": 0.2, "fire": -0.3}, "fur": true, "turn": -PI * 0.5, "r": 0.55, "eye_at": Vector3(2.55, 2.052, 0.312),
		"fur_cols": [Color(0.19, 0.12, 0.08), Color(0.36, 0.23, 0.14), Color(0.52, 0.37, 0.24)], "roar": "boar_grunt", "swing": "boar_charge",
		"charge": {"min": 6.0, "max": 14.0, "speed": 10.0, "len": 16.0, "paw": 0.6, "daze": 1.2, "cd": 6.0, "mult": 1.35},
		"clips": {"idle": "WolfArmature|WolfArmature|Idle", "walk": "WolfArmature|WolfArmature|Trot", "run": "WolfArmature|WolfArmature|Gallop"},
		"walk_v": 0.9, "run_v": 2.8, "gait_max": 3.6, "gait_up": 1.5, "gait_dn": 1.3},
	"hobgoblin": {"model": "hobgoblin", "h": 1.7, "lv": 9, "st": {"STR": 17, "VIT": 14, "DEX": 10}, "hp_extra": 970.0, "walk": 1.5, "run": 4.3, "sight": 15.0, "range": 1.9, "mult": 1.5,
		"xp": 110, "money": 34, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.42, "hunch": 0.0, "atk_speed": 1.0,
		"tints": [Vector3(1, 1, 1), Vector3(1.10, 0.95, 0.90), Vector3(0.92, 0.98, 0.92)], "weapons": ["Hob_Sword", "Hob_Mace"],
		"guard": 0.4, "leads": 12.0, "roar": "hob_bark", "swing": "hob_clang",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"goblin_archer": {"model": "goblin_archer", "h": 1.0, "model_h": 1.3, "lv": 6, "st": {"STR": 8, "VIT": 6, "DEX": 10}, "walk": 1.6, "run": 4.6, "sight": 16.0, "range": 12.0, "mult": 2.0,
		"xp": 48, "money": 14, "res": {"dark": 0.3, "light": -0.3}, "rig": true, "vcol": true, "r": 0.3, "hunch": 1.0, "atk_speed": 1.0,
		"tints": [Vector3(0.92, 0.95, 0.85), Vector3(1.05, 1.0, 0.8)], "bolt": 24.0, "arrow": true, "keep": 8.0, "melee": 1.5, "roar": "gob_yip", "swing": "bow_twang",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Idle", "hit": "Hit_Chest", "death": "Death01"}},
	"orc": {"model": "orc", "h": 2.1, "lv": 12, "st": {"STR": 20, "VIT": 26, "DEX": 8}, "hp_extra": 5630.0, "walk": 1.5, "run": 4.4, "sight": 15.0, "range": 2.2, "mult": 1.48,
		"xp": 180, "money": 55, "res": {"dark": 0.2, "light": -0.2}, "rig": true, "vcol": true, "r": 0.55, "hunch": 0.35, "atk_speed": 1.0,
		"tints": [Vector3(1, 1, 1), Vector3(0.90, 0.95, 1.05), Vector3(1.10, 1.0, 0.85)], "weapons": ["Orc_Cleaver", "Orc_Axe"],
		"heavy": {"every": 3, "windup": 0.7, "mult": 1.76}, "rage": 0.3, "roar": "orc_roar", "swing": "orc_heave",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Jog_Fwd", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
	"hill_giant": {"model": "giant", "h": 7.0, "model_h": 7.4, "lv": 14, "st": {"STR": 27, "VIT": 40}, "hp_extra": 15500.0, "walk": 1.6, "run": 3.4, "sight": 20.0, "range": 4.8, "mult": 1.37,
		# a thick hide turns edges and clubs; arrows find the eye and the soft places
		"xp": 900, "money": 260, "res": {"fire": -0.2, "earth": 0.4, "ice": 0.2, "slash": 0.3, "blunt": 0.3, "pierce": -0.8}, "big": true, "r": 2.4, "name": "Hill Giant", "rank": "D",
		"see": 500.0, "hud_clear": true, "leash": 60.0, "rig": true, "vcol": true, "hunch": 0.45, "vary": 0.0, "tints": [Vector3(1, 1, 1)], "atk_speed": 1.0,
		"walk_v": 3.6, "run_v": 3.6, "gait_min": 0.25,
		"slam": {"r": 6.0, "windup": 1.0, "cd": 7.0, "mult": 3.2}, "boulder": {"windup": 1.0, "cd": 5.0, "mult": 2.4, "min": 6.0, "max": 26.0},
		"roar": "giant_roar", "swing": "giant_slam",
		"clips": {"idle": "Idle", "walk": "Walk", "run": "Walk", "attack": "Sword_Attack", "hit": "Hit_Chest", "death": "Death01"}},
}

var kind := ""
var seed_v := 0                    # the seed it was set up with (a saved partner is made again with it: the same colour, size and weapon)
var spec: Dictionary
var stats
var player
var home := Vector3.ZERO
var state := "wander"
var target := Vector3.ZERO
var wait := 0.0
var atk_cd := 0.0
var atk_t := -1.0
var atk_hit := false
var stagger := 0.0
var burn_t := 0.0                  # burning: damage every half second (Fire Bolt)
var burn_dps := 0.0
var burn_tick := 0.0
var slow_t := 0.0                  # chilled: moves at 45% (Ice Lance)
var slow_tick := 0.0
var blind_t := 0.0                 # in smoke (Smoke Bomb): cannot see the player, so no chasing or attacking
var soothed_t := 0.0               # calmed (Calm Beast): no chasing or attacking until it runs out or a blow lands
var calmed_by_me := false          # the calm came from the player's Calm Beast (fighting beside it feeds Beast Taming)
var slow_mult := 0.45              # the speed kept while chilled (Pinning Shot: 0.5)
# Beast Ally (M4.8r): a beast that fights for the player for a while; not the Tamer's partner (`tamed`), only out of "monsters" meanwhile
var ally_t := 0.0
var ally_foe: Node3D = null
var ally_scan := 0.0
var ally_home := Vector3.ZERO
var ally_tag: Label3D
var ally_bar_col := Color.WHITE
var last_by := "player"            # who dealt the last blow: "player", "partner" or "ally" (Beast Taming's XP on death)
const ALLY_CALM := 3.0             # calm after the alliance ends
# MX.2: the new species' state (all idle for every other kind)
const GOBLINS := ["goblin", "goblin_scout", "den_goblin", "goblin_archer"]     # a hobgoblin spurs these on
const LEAD_DMG := 1.15
const LEAD_RUN := 1.1
const GUARD_OPEN := 1.6            # a broken guard stays down this long
const RAGE_SPEED := 1.25
const Boulder := preload("res://scripts/boulder.gd")
var atk_kind := ""                 # "" the plain blow; "heavy", "shot", "slam", "boulder"
var atk_dur := 0.9
var atk_strike := 0.405
var anim_at := -1.0                # a wind-up attack starts its clip this far in, so the blow lands on the strike
var tell_at := 0.0                 # next red flash of a tell
var atk_n := 0
var heavy_blow := false            # set while a block-breaking blow lands (player.gd take_hit)
var raging := false
var buff_t := 0.0                  # spurred on by a hobgoblin
var lead_t := 0.0
var spotted := false               # has barked at the player this chase
var open_t := 0.0                  # the shield is knocked aside
var guard_break := false           # set by the player for an art, a spell or an arrow about to land
var charge := ""                   # "", "paw", "run"
var charge_t := 0.0
var charge_dir := Vector3.ZERO
var charge_from := Vector3.ZERO
var charge_cd := 0.0
var daze_t := 0.0
var slam_cd := 3.0
var boulder_cd := 0.0
var ring: Node3D
var smash_w := 0.0
var stomp_w := 0.0
var guard_w := 0.0                 # weights of the pose overlays (a raised shield, a raised weapon, a drawn bow)
var raise_w := 0.0
var aim_w := 0.0
var dead_t := -1.0
var yaw := 0.0
var aggro := false
# zone camps (zonecamps.gd): how far it wanders (0: the kind's), and a pack member's place by the shared point (`home`)
var wander_r := 0.0
var tether := false
var pack_off := Vector2.ZERO
var sleep_far := 90.0               # farther than this from the player, a wandering one stands still
var model: Node3D
var ap: AnimationPlayer
var clips := {}
var gait_run := false                                  # run clip chosen (hysteresis against flicker)
var bar: Node3D
var bar_fg: MeshInstance3D
var bar_chip: MeshInstance3D      # the light "damage taken" part that trails the red bar down
var bar_w := 0.9
var chip := 1.0
var chip_wait := 0.0
var bar_t := 0.0
var lunge := 0.0
var pivot: Node3D
var bite_tw: Tween
var jelly_t := 0.0                  # the slime's hop cycle
var radius := 0.3
var rng := RandomNumberGenerator.new()
var skel: Skeleton3D                   # rigged kinds (the goblin): the skeleton the hunch is laid over
var hunch_w := 1.0                     # 0..1: how much of the hunch is applied (faded out in death)
var hunch_idx: Array = []              # [bone index, pitch (rad, forward +)] parents first
var hips_i := -1
var hips_rest := Vector3.ZERO
var leg_drop := 0.0                    # how far the bent knees lower the hips (metres, skeleton space)

# the partner (tamer.gd): a tamed monster is in the group "allies", not "monsters", so the player's blows, arrows, spells, traps, lock-on,
# steal and smoke cannot touch it; it follows the player and fights what the player fights
var tamed := false
var foe: Node3D = null                 # partner: what it is fighting
var cmd_foe: Node3D = null             # partner: what Command sent it after (kept until it is dead)
var cmd_t := 0.0                       # partner: seconds of Command's +30% damage left
var heel_hold := false                 # partner: told to heel; it stays out of fights until the player hits something again
var heel_hits := 0
var foe_tick := 0.0
var attacked_by: Node3D = null         # partner: the last monster that hit it, and when (seconds)
var attacked_t := -99.0
var calm_t := 0.0                      # partner: seconds since it last fought or was hit (it heals when calm)
var fainted := false
var faint_t := 0.0
var stuck_t := 0.0
var last_p := Vector3.ZERO
var slot_yaw := 0.0
var moving := false                    # partner: on its way to its place beside the player
var leaving := false                   # a partner let go: walking off
var mark: Sprite3D                     # Command's marker over the target
var name_lbl: Label3D
var lbl_sig := ""
# a wild monster the partner hit: it may turn on the partner (for FOE_SECS), then goes for whichever of the two is closer
var ally_hit := false
var foe_t := 0.0
# an ambusher (escort.gd) goes for `prey` (the escort's client) first; once the player hits it, for whichever of the two is nearer. Only ambushers have one.
var prey: Node3D = null
var prey_free := false
var qkind := ""                        # the quest kind its death counts as, "" = its own, "-" = none (ambushers must not count towards a wanted contract)
var contract_foe := false              # spawned for a contract to be killed (main.gd): it cannot be tamed
var cheap := false                     # the tutorial's ambusher (main.gd): its first blow that lands takes the player down to CHEAP_HP
const CHEAP_HP := 0.4
var yield_t := 0.0
const EYE_BONE := "Bone.003"                         # the wolf's head bone
const EYE_AT := Vector3(2.55, 3.1, 0.24)                # skeleton space: forward, up, and half the distance between the eyes
const FOE_SECS := 4.0

# the humanoid clips each rigged kind uses, built once per kind against its own skeleton (the pack's posture corrected for it)
static var rig_libs := {}
# model and weapon scenes kept once loaded: when the last one of a kind is freed the engine drops the file, and the next spawn reads it again
static var scenes := {}
static var born := 0                  # spreads the far monsters' one-in-three physics steps over the ticks

static func _scene(path: String) -> PackedScene:
	if not scenes.has(path):
		scenes[path] = load(path)
	return scenes[path]

# loads what a kind needs (model, clip library, weapons) ahead of its first spawn, which would otherwise stall a frame
static func warm(k: String) -> void:
	var s: Dictionary = KINDS[k]
	if s.has("jelly") or s.has("folk") or s.has("object"):
		return
	var m: Node = _scene("res://assets/monsters/" + s.model + ".glb").instantiate()
	if s.has("rig") and not rig_libs.has(k):
		var sk := m.find_child("GeneralSkeleton", true, false) as Skeleton3D
		if sk != null:
			rig_libs[k] = _rig_clips(sk, s.clips.values())
	for w in s.get("hand", []):
		var path: String = Character.WEAPON_DIR + str(w) + ".glb"
		if ResourceLoader.exists(path):
			_scene(path)
	m.free()

func setup(k: String, at: Vector3, seed: int, elite := false) -> void:
	kind = k
	seed_v = seed
	far_n = born
	born += 1
	spec = _elite_spec(k) if elite else KINDS[k]
	rng.seed = seed
	stats = Stats.new(spec.lv, spec.st)
	if spec.has("hp_extra"):                                  # health without the defence a high VIT would add (Brann)
		stats.gear_hp = float(spec.hp_extra)
		stats.full()
	for t in spec.get("res", {}):
		stats.resist[t] = spec.res[t]
	home = at
	position = at
	add_to_group("monsters")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	pivot = Node3D.new()                                   # the procedural bite (kinds without an attack clip) tips this
	add_child(pivot)
	if spec.has("folk"):                                   # a townsperson's model (res://models): its own rig and cel materials (character.gd)
		var folk := str(spec.folk)
		if spec.has("folks"):                                 # a few looks for one kind (the bandits), by the seed
			folk = str(spec.folks[posmod(seed, (spec.folks as Array).size())])
		model = _scene("res://models/" + folk + ".glb").instantiate()
	elif spec.has("object"):
		model = Critters.book() if str(spec.object) == "grimoire" else Critters.possessed(seed)
	else:
		model = _jelly() if spec.has("jelly") else _scene("res://assets/monsters/" + spec.model + ".glb").instantiate()
	pivot.add_child(model)
	model.rotation.y = float(spec.get("turn", 0.0))       # models that face +X (the wolf) turned to face +Z like the rest
	var vary := 1.0
	if spec.has("rig"):
		var spread := float(spec.get("vary", 0.08))
		vary = 1.0 + rng.randf_range(-spread, spread)       # each goblin a little taller or shorter (a boss is always the same)
		size_var = vary
		_rig(model)
	var aabb := _aabb(model)
	var object := spec.has("object")                        # built to size, its feet on the origin (the glow quad would skew the box)
	if object:
		aabb = AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, spec.h, 0.8))
	var s: float = float(spec.get("model_h", spec.h)) / maxf(aabb.size.y, 0.01) * vary     # "model_h": the standing height of a model that hunches (h is how tall it stands in play: aim, bar, capsule)
	model.scale = Vector3.ONE * s
	base_scale = model.scale
	# hit flash: an additive overlay on every mesh of the model, faded out after each hit
	flash_mat = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash_mat.albedo_color = Color(1, 1, 1, 0)
	flash_meshes = model.find_children("*", "GeometryInstance3D", true, false)    # the overlay goes on only while flashing (it costs a draw per mesh)
	if object:
		flash_meshes = [flash_meshes[0]]                       # the body only, not its glow
	model.position.y = -aabb.position.y * s
	# the body is as wide as the model (long wolves, the round yeti), so nothing walks through its silhouette
	radius = float(spec.r) if spec.has("r") else clampf(maxf(aabb.size.x, aabb.size.z) * s * 0.42, 0.25, 2.0)   # (a T-posed model is as wide as its arms: those give "r")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(spec.h if not spec.has("fly") else spec.h * 0.8, radius * 2.0)
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	ap = model.find_child("AnimationPlayer", true, false)
	if ap:
		var names := ap.get_animation_list()
		var roles := {"idle": ["Idle", "Flying"], "walk": ["Walk", "Flying", "Running"], "run": ["Run", "Running", "Walk", "Flying"],
				"attack": ["Attack", "Bite_Front", "Punch", "Headbutt"], "hit": ["Hit"], "death": ["Death"]}
		if spec.has("clips"):
			clips = spec.clips.duplicate()
			roles = {}
		for role in roles:
			for key in roles[role]:
				var found := ""
				for n in names:
					if str(n).contains(key):
						found = n
						break
				if found != "":
					clips[role] = found
					break
		for n in names:
			var a := ap.get_animation(n)
			if str(n).contains("Death") or str(n).contains("Attack") or str(n).contains("Bite") or str(n).contains("Hit") or str(n).contains("Punch"):
				a.loop_mode = Animation.LOOP_NONE
			else:
				a.loop_mode = Animation.LOOP_LINEAR
	if spec.has("folk"):
		var ch := Character.new()                                 # only for its cel materials (outline, face, hair); the monster plays the clips itself
		ch._materials(model)
		ch.free()
		if spec.has("kit"):                                      # after the sizing (a hood must not change the height) and the cel pass (which would bleach it)
			Critters.outlaw(model, str(spec.kit) == "hask")
			flash_meshes = model.find_children("*", "GeometryInstance3D", true, false)
		for gi in model.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).visibility_range_end = 80.0 + spec.h * 15.0
		_hand_weapon()
		if spec.has("grey"):
			Critters.grey_hair(model)
	elif not spec.has("jelly") and not object:
		_toon(model)
	if spec.has("fur"):
		_eyes(s)
	if spec.has("name"):
		_name_plate()
	if ap:                                                   # every kind's clips are advanced in _process (a far stroller's at a lower rate)
		ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim_n = far_n
	set_process(ap != null)
	_make_bar()
	_anim("idle")
	target = _wander_point()

# an elite (MX.2, zone camps): a bigger one of its kind with a name, which pays better and cannot be tamed
const ELITE_SIZE := 1.2
const ELITE_HP := 2.5
const ELITE_PAY := 2.5

static func _elite_spec(k: String) -> Dictionary:
	var s: Dictionary = KINDS[k].duplicate(true)
	s["elite"] = true
	s["name"] = "Elite %s" % Tamer.name_of(k).replace("_", " ")
	for key in ["h", "model_h", "r", "walk_v", "run_v"]:
		if s.has(key):
			s[key] = float(s[key]) * ELITE_SIZE
	s.range = float(s.range) * 1.1
	s.xp = int(round(float(s.xp) * ELITE_PAY))
	s.money = maxi(int(round(float(s.money) * ELITE_PAY)), 12)
	return s

# a zone camp's level (an elite's is already two over the camp's): stats grown as a partner's, and an elite's health
func set_camp_level(lv: int) -> void:
	_set_level(lv)
	var hp: float = stats.max_hp()                       # a whole number: the target frame would show "101 / 100" otherwise
	stats.gear_hp += ceilf(hp * (ELITE_HP if spec.get("elite", false) else 1.0)) - hp
	stats.full()
	if name_lbl != null and spec.get("elite", false):
		name_lbl.text = "%s  Lv %d" % [spec.name, lv]

# eyes for the wolf (its mesh has none): two small spheres on the head bone, so they turn with the head
func _eyes(scale_s: float) -> void:
	var sk := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	var bi := sk.find_bone(EYE_BONE)
	if bi < 0:
		return
	var sc := scale_s                                    # world metres per unit of the skeleton's space
	var nd: Node = sk
	while nd != null and nd != model:
		sc *= (nd as Node3D).transform.basis.get_scale().x
		nd = nd.get_parent()
	scale_s = sc
	var att := BoneAttachment3D.new()
	att.bone_name = EYE_BONE
	sk.add_child(att)
	var rest := sk.get_bone_global_rest(bi)
	var mat := StandardMaterial3D.new()                   # one mesh for all four spheres (amber eyes, dark pupils in the vertex colours): one draw
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var at: Vector3 = spec.get("eye_at", EYE_AT) * Vector3(1.0, 1.0, side)
		var out: Vector3 = rest.basis.inverse() * (at - rest.origin)
		for k in 2:
			var sp := SphereMesh.new()
			var r: float = 0.021 / scale_s * (1.0 if k == 0 else 0.55)
			sp.radius = r
			sp.height = r * 2.0
			sp.radial_segments = 8
			sp.rings = 4
			var arr := sp.get_mesh_arrays()
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var off: Vector3 = out + (rest.basis.inverse() * Vector3(0.35, 0.0, side * 0.9).normalized()) * (0.0 if k == 0 else r * 1.4)      # the pupil sits out on the front of the eye
			st.set_color(Color(0.95, 0.72, 0.2) if k == 0 else Color(0.04, 0.03, 0.03))
			for i in idx:
				st.add_vertex(vs[i] + off)
	var e := MeshInstance3D.new()
	e.mesh = st.commit()
	e.material_override = mat
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	att.add_child(e)

# a weapon model (assets/weapons) in the right hand of a rigged folk kind: the slot and the grip are the player's (character.gd), the meshes cel-shaded
func _hand_weapon() -> void:
	var hands: Array = spec.get("hand", [])
	if hands.is_empty() or skel == null or skel.find_bone("RightHand") < 0:
		return
	var w := str(hands[posmod(seed_v, hands.size())])
	if not ResourceLoader.exists(Character.WEAPON_DIR + w + ".glb"):
		return
	const Toon := preload("res://scripts/toon.gd")
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	skel.add_child(att)
	var slot := Node3D.new()
	att.add_child(slot)
	slot.position = Vector3(0.0, 0.06, 0.02)
	slot.basis = Character.SLOT_TURN
	var m: Node3D = _scene(Character.WEAPON_DIR + w + ".glb").instantiate()
	slot.add_child(m)
	var hold: Array = Character.HOLD_R.get(w, [])
	if hold.size() == 2:
		var hb := Basis(Quaternion(Vector3.UP, Character.SLOT_TURN.inverse() * (hold[0] as Vector3).normalized()))
		m.basis = hb
		m.position = -(hb * Vector3(0.0, float(hold[1]), 0.0))
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var src = mesh.surface_get_material(s)
			var col: Color = src.albedo_color if src is StandardMaterial3D else Color.WHITE
			var tex = src.albedo_texture if src is StandardMaterial3D else null
			var tm: ShaderMaterial = Toon.mat(col, true, {"width": 1.0, "spec": 0.8, "rim": 0.5})
			if tex:
				tm = tm.duplicate()
				tm.set_shader_parameter("use_tex", true)
				tm.set_shader_parameter("albedo_tex", tex)
			(mi as MeshInstance3D).set_surface_override_material(s, tm)
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).visibility_range_end = 80.0 + float(spec.h) * 15.0
		flash_meshes.append(mi)

# a rigged kind (the goblin): keep one of its two meshes (the same goblin with a club, or with a knife), give it the humanoid clips, and work out its hunch
func _rig(m: Node3D) -> void:
	var wl: Array = spec.get("weapons", [])
	var keep := str(wl[0 if rng.randf() < float(spec.get("weapon_odds", 0.6)) else 1]) if wl.size() > 1 else ""       # a club most of the time, else the rusty knife (the chief: always the club)
	for w in wl:
		if w != keep:
			var mi := m.find_child(w, true, false)
			if mi:
				mi.get_parent().remove_child(mi)
				mi.queue_free()
	skel = m.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if skel == null:
		return
	if not rig_libs.has(kind):
		rig_libs[kind] = _rig_clips(skel, spec.clips.values())
	var a := AnimationPlayer.new()
	a.name = "AnimationPlayer"
	m.add_child(a)
	a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # advanced in _process, then the hunch is laid over it
	a.add_animation_library("", rig_libs[kind])
	# skin shade (the vertex alpha marks skin; clothes keep their colour)
	var tints: Array = spec.get("tints", [Vector3(1, 1, 1), Vector3(0.84, 0.95, 0.80), Vector3(1.14, 1.08, 0.82), Vector3(0.74, 0.88, 0.80), Vector3(1.06, 0.95, 1.10)])
	skin_tint = tints[rng.randi() % tints.size()]
	# the hunch: bent spine, head pushed forward (the head is turned back to look ahead), bent knees; the hips drop to keep the feet down
	for e in [["Spine", 0.17], ["Chest", 0.20], ["UpperChest", 0.18], ["Neck", 0.12], ["Head", -0.42],
			["LeftUpperLeg", 0.42], ["RightUpperLeg", 0.42], ["LeftLowerLeg", -0.74], ["RightLowerLeg", -0.74], ["LeftFoot", 0.32], ["RightFoot", 0.32]]:
		var bi := skel.find_bone(e[0])
		if bi >= 0:
			hunch_idx.append([bi, float(e[1])])
	hunch_idx.sort_custom(func(x, y): return x[0] < y[0])
	hips_i = skel.find_bone("Hips")
	hips_rest = skel.get_bone_rest(hips_i).origin
	var l1 := skel.get_bone_rest(skel.find_bone("LeftLowerLeg")).origin.length()
	var l2 := skel.get_bone_rest(skel.find_bone("LeftFoot")).origin.length()
	leg_drop = (l1 + l2) - (l1 * cos(0.42) + l2 * cos(0.42 - 0.74))
	leg_drop = maxf(leg_drop, 0.0)

var skin_tint := Vector3.ONE
var size_var := 1.0                    # this goblin's size relative to the kind's height

# the clips a rigged kind needs, from the humanoid packs, copied (the packs are shared) and corrected for this skeleton's posture
static func _rig_clips(tsk: Skeleton3D, want: Array) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for scene in [UAL, UAL2]:
		var src: Node = scene.instantiate()
		var sap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var orig: AnimationLibrary = sap.get_animation_library("")
		var part := AnimationLibrary.new()
		for an in orig.get_animation_list():
			if not want.has(an) or lib.has_animation(an):
				continue
			var a: Animation = orig.get_animation(an).duplicate(true)
			for ti in range(a.get_track_count() - 1, -1, -1):       # no root motion: the movement code moves us
				if str(a.track_get_path(ti)).ends_with(":Root"):
					a.remove_track(ti)
			part.add_animation(an, a)
		Character._posture_fix(part, src.find_child("GeneralSkeleton", true, false), tsk)
		for an in part.get_animation_list():
			lib.add_animation(an, part.get_animation(an))
		src.free()
	return lib

# every frame: advance the clip, then lay the hunch over it (a rotation about the skeleton's side axis on each bone, in skeleton space)
func _process(dt: float) -> void:
	if ap == null or not ap.active:
		return
	anim_dt += dt
	if not spec.get("big", false) and _calm_beyond(FAR_LOD):
		anim_n += 1
		if anim_n % 3 != 0:
			return
	dt = anim_dt
	anim_dt = 0.0
	if skel == null:
		ap.advance(dt)
		return
	for h in hunch_idx:                                         # back to rest first, so a clip without a track for a bone can't pile the hunch up
		skel.set_bone_pose_rotation(h[0], skel.get_bone_rest(h[0]).basis.get_rotation_quaternion())
	skel.set_bone_pose_position(hips_i, hips_rest)
	ap.advance(dt)
	hunch_w = move_toward(hunch_w, 1.0 if alive() else 0.0, dt * 4.0)
	var k := float(spec.get("hunch", 1.0)) * hunch_w
	if k > 0.001:
		_hunch(k)
	if spec.has("guard") or spec.has("heavy") or spec.has("arrow"):
		_overlay(dt)
	if spec.has("slam"):
		_giant_pose(dt)

func _hunch(k: float) -> void:
	for h in hunch_idx:
		var bi: int = h[0]
		var par := skel.get_bone_parent(bi)
		var g := skel.get_bone_global_pose(bi).basis
		var fixed := Basis(Vector3.RIGHT, float(h[1]) * k) * g
		var local := skel.get_bone_global_pose(par).basis.inverse() * fixed
		skel.set_bone_pose_rotation(bi, local.get_rotation_quaternion())
	skel.set_bone_pose_position(hips_i, skel.get_bone_pose_position(hips_i) - Vector3(0, leg_drop * k, 0))

# MX.2: poses laid over the clip on the arms (skeleton space: front +Z, left +X), blended in and out
func _overlay(dt: float) -> void:
	guard_w = move_toward(guard_w, 1.0 if spec.has("guard") and guarding() else 0.0, dt * 6.0)
	raise_w = move_toward(raise_w, 1.0 if atk_kind == "heavy" and atk_t >= 0.0 and atk_t < atk_strike - 0.12 else 0.0, dt * 7.0)
	aim_w = move_toward(aim_w, 1.0 if atk_kind == "shot" and atk_t >= 0.0 else 0.0, dt * 6.0)
	if guard_w > 0.001:                              # the shield arm across the body, the hand set so the shield faces front
		_aim_bone("LeftUpperArm", "LeftLowerArm", Vector3(0.45, -0.8, 0.40), guard_w)
		_aim_bone("LeftLowerArm", "LeftHand", Vector3(-0.35, 0.10, 0.93), guard_w)
		_set_bone_basis("LeftHand", skel.get_bone_global_rest(skel.find_bone("LeftHand")).basis, guard_w)
	if raise_w > 0.001:                              # the heavy blow's tell: the weapon arm high over the head
		_aim_bone("RightUpperArm", "RightLowerArm", Vector3(-0.35, 0.92, -0.20), raise_w)
		_aim_bone("RightLowerArm", "RightHand", Vector3(0.10, 0.85, -0.52), raise_w)
	if aim_w > 0.001:                                # the bow held out and upright, the other hand drawn back to the chin
		_aim_bone("LeftUpperArm", "LeftLowerArm", Vector3(0.30, -0.05, 0.95), aim_w)
		_aim_bone("LeftLowerArm", "LeftHand", Vector3(-0.15, 0.05, 0.99), aim_w)
		var rest := skel.get_bone_global_rest(skel.find_bone("LeftHand")).basis
		_set_bone_basis("LeftHand", Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)) * rest, aim_w)
		var d := clampf(atk_t / maxf(atk_strike, 0.01), 0.0, 1.0) if atk_t >= 0.0 else 1.0       # the string hand starts at the bow and comes back to the chin
		_aim_bone("RightUpperArm", "RightLowerArm", Vector3(-0.35, -0.05, 0.93).slerp(Vector3(-0.93, 0.05, -0.35).normalized(), d), aim_w)
		_aim_bone("RightLowerArm", "RightHand", Vector3(0.50, 0.05, 0.86).normalized().slerp(Vector3(0.82, 0.22, 0.52).normalized(), d), aim_w)

# the giant's blows, posed over the standing clip: both arms high then down onto the ground (the slam, and a boulder hoisted and hurled), a knee
# up and down (the stomp). His bar and plate rise with his arms, or the club would be behind them
func _giant_pose(dt: float) -> void:
	var winding := atk_t >= 0.0 and atk_t < atk_strike - 0.2
	var landing := atk_t >= 0.0 and not winding and atk_t < atk_strike + 0.45
	var arms := atk_kind == "slam" or atk_kind == "boulder"
	raise_w = move_toward(raise_w, 1.0 if winding and arms else 0.0, dt * (4.0 if winding else 9.0))
	smash_w = move_toward(smash_w, 1.0 if landing and arms else 0.0, dt * (9.0 if landing else 2.5))
	stomp_w = move_toward(stomp_w, 1.0 if winding and atk_kind == "" else 0.0, dt * (4.0 if winding else 12.0))
	_bend("Spine", -0.10 * raise_w + 0.50 * smash_w)
	_bend("Chest", -0.10 * raise_w + 0.45 * smash_w)
	if smash_w > 0.001:                              # he drops into the blow: knees bend, hips down (the hunch's own bend, so the feet stay down)
		for e in [["LeftUpperLeg", -1.0], ["RightUpperLeg", -1.0], ["LeftLowerLeg", 2.0], ["RightLowerLeg", 2.0], ["LeftFoot", -1.0], ["RightFoot", -1.0]]:
			_bend(e[0], 0.55 * float(e[1]) * smash_w)
		var thigh := skel.get_bone_rest(skel.find_bone("LeftLowerLeg")).origin.length() + skel.get_bone_rest(skel.find_bone("LeftFoot")).origin.length()
		skel.set_bone_pose_position(hips_i, skel.get_bone_pose_position(hips_i) - Vector3(0.0, thigh * (1.0 - cos(0.55)) * smash_w, 0.0))
	if raise_w > 0.001:
		for s in [["Right", -1.0], ["Left", 1.0]]:
			_aim_bone(s[0] + "UpperArm", s[0] + "LowerArm", Vector3(0.42 * s[1], 0.90, 0.10), raise_w)
			_aim_bone(s[0] + "LowerArm", s[0] + "Hand", Vector3(-0.45 * s[1], 0.80, -0.40), raise_w)
	if smash_w > 0.001:
		for s in [["Right", -1.0], ["Left", 1.0]]:
			_aim_bone(s[0] + "UpperArm", s[0] + "LowerArm", Vector3(0.25 * s[1], -0.72, 0.65), smash_w)
			_aim_bone(s[0] + "LowerArm", s[0] + "Hand", Vector3(-0.22 * s[1], -0.88, 0.42), smash_w)
	if stomp_w > 0.001:
		_aim_bone("RightUpperLeg", "RightLowerLeg", Vector3(-0.20, -0.20, 0.96), stomp_w)
		_aim_bone("RightLowerLeg", "RightFoot", Vector3(0.0, -1.0, -0.05), stomp_w)

func _bend(bone: String, angle: float) -> void:
	if absf(angle) < 0.001:
		return
	var bi := skel.find_bone(bone)
	_set_local(bi, Basis(Vector3.RIGHT, angle) * skel.get_bone_global_pose(bi).basis)

# turn `bone` so that it points (towards `child`) along `dir`
func _aim_bone(bone: String, child: String, dir: Vector3, w: float) -> void:
	var bi := skel.find_bone(bone)
	var g := skel.get_bone_global_pose(bi)
	var cur := (skel.get_bone_global_pose(skel.find_bone(child)).origin - g.origin).normalized()
	var q := Quaternion().slerp(Quaternion(cur, dir.normalized()), w)
	_set_local(bi, Basis(q) * g.basis)

func _set_bone_basis(bone: String, to: Basis, w: float) -> void:
	var bi := skel.find_bone(bone)
	var g := skel.get_bone_global_pose(bi).basis.orthonormalized()
	_set_local(bi, Basis(g.get_rotation_quaternion().slerp(to.orthonormalized().get_rotation_quaternion(), w)))

func _set_local(bi: int, global_basis_to: Basis) -> void:
	var par := skel.get_bone_parent(bi)
	var local := skel.get_bone_global_pose(par).basis.inverse() * global_basis_to
	skel.set_bone_pose_rotation(bi, local.get_rotation_quaternion())

# a slime: a translucent, wobbling jelly dome (shaders/jelly.gdshader) with a couple of bubbles inside; no face, no horns
const JELLY := preload("res://shaders/jelly.gdshader")
# shared by all slimes: a mesh or material of its own is uploaded again by the first draw of each new one
static var jelly_mesh: SphereMesh = null
static var bubble_mesh: SphereMesh = null
static var bubble_mat: StandardMaterial3D = null

static func _jelly_shared() -> void:
	if jelly_mesh != null:
		return
	jelly_mesh = SphereMesh.new()
	jelly_mesh.radius = 0.55
	jelly_mesh.height = 0.95
	jelly_mesh.radial_segments = 24
	jelly_mesh.rings = 14
	bubble_mesh = SphereMesh.new()                          # of radius 1: each bubble is scaled to its size
	bubble_mesh.radius = 1.0
	bubble_mesh.height = 2.0
	bubble_mesh.radial_segments = 8
	bubble_mesh.rings = 4
	bubble_mat = StandardMaterial3D.new()
	bubble_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bubble_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bubble_mat.albedo_color = Color(1, 1, 1, 0.35)

func _jelly() -> Node3D:
	var root := Node3D.new()
	var col := Color.from_hsv(fposmod(float(spec.get("hue", 0.4)) + rng.randf_range(-0.1, 0.1), 1.0), 0.6, 1.0)
	var body := MeshInstance3D.new()
	_jelly_shared()
	body.mesh = jelly_mesh
	var m := ShaderMaterial.new()
	m.shader = JELLY
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("phase", rng.randf() * TAU)
	body.material_override = m
	body.position.y = 0.22
	root.add_child(body)
	for i in 3:                                             # bubbles floating inside
		var b := MeshInstance3D.new()
		b.mesh = bubble_mesh
		b.scale = Vector3.ONE * rng.randf_range(0.04, 0.08)
		b.material_override = bubble_mat
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.position = Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(0.1, 0.45), rng.randf_range(-0.22, 0.22))
		root.add_child(b)
	return root

func _aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		var t: Transform3D = (mi as Node3D).transform
		var p: Node = mi.get_parent()
		while p and p != n:
			if p is Node3D:
				t = (p as Node3D).transform * t
			p = p.get_parent()
		b = t * b
		box = b if first else box.merge(b)
		first = false
	return box

func _toon(n: Node) -> void:
	const Toon := preload("res://scripts/toon.gd")
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if spec.has("bone"):                            # the skeleton: bone with dark joints and sockets painted in the vertices, a warm shadow (see _bone_mesh)
			m.mesh = _bone_mesh(m.mesh)
			m.set_surface_override_material(0, Toon.mat(spec.get("bone_col", Color.WHITE), false, {"use_vcol": true, "shadow_tint": Vector3(0.34, 0.26, 0.26), "width": 1.6, "rim": 0.3, "spec": 0.0}))
			m.visibility_range_end = 80.0 + spec.h * 15.0
			m.visibility_range_end_margin = 5.0
			continue
		for s in m.mesh.get_surface_count():
			if str(m.name).ends_with("Trim"):               # the boar's snout, tusks and bristles keep their painted colours
				m.set_surface_override_material(s, Toon.mat(Color.WHITE, false, {"use_vcol": true, "width": 1.2, "rim": 0.3}))
				continue
			if spec.has("vcol"):                       # colours painted in the vertices; a few shared materials differing in skin shade
				m.set_surface_override_material(s, Toon.mat(Color.WHITE, false, {"use_vcol": true, "vcol_tint": skin_tint, "width": 1.6, "rim": 0.4}))
				continue
			if spec.has("fur"):                          # the wolf: a coat painted from the surface direction, three light bands (shaders/fur.gdshader)
				var fm: ShaderMaterial = Toon.fur()
				if spec.has("fur_cols"):                     # a coat of its own colours (the rat): a copy of the wolf's material, the outline shared
					fm = fm.duplicate()
					for kv in [["back_col", 0], ["mid_col", 1], ["belly_col", 2]]:
						fm.set_shader_parameter(kv[0], spec.fur_cols[kv[1]])
				m.set_surface_override_material(s, fm)
				continue
			var src = m.mesh.surface_get_material(s)
			var col: Color = src.albedo_color if src is StandardMaterial3D else Color(0.7, 0.7, 0.7)
			if spec.has("lift"):                         # the bat's own colours are nearly black: the cel shading's shadow made it a silhouette
				var lf: float = spec.lift
				col = Color(minf(col.r * lf, 1.0), minf(col.g * lf, 1.0), minf(col.b * lf, 1.0))
			var tex: Texture2D = src.albedo_texture if src is StandardMaterial3D else null
			if spec.has("hue") and col.s > 0.25:          # recolour (e.g. blue slimes that stand out from the grass)
				col = Color.from_hsv(spec.hue, maxf(col.s, 0.55), col.v)
			if spec.has("color") and tex == null:          # models with no texture or colour of their own (the wolf)
				col = spec.color
			var mat := Toon.mat(col, false, {"width": 1.6, "rim": 0.4})
			if tex:
				mat = mat.duplicate()
				mat.set_shader_parameter("use_tex", true)
				mat.set_shader_parameter("albedo_tex", tex)
			m.set_surface_override_material(s, mat)
		m.visibility_range_end = float(spec.get("see", 80.0 + spec.h * 15.0))   # not drawn when far away (bosses stay visible longer)
		m.visibility_range_end_margin = 5.0

func _make_bar() -> void:
	bar = Node3D.new()
	bar.position.y = spec.h + 0.35
	add_child(bar)
	bar_w = 0.9 if spec.get("big", false) == false else 2.0
	for i in 3:                                   # back, chip, red; the bar node is turned to face the camera every frame
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(bar_w + (0.04 if i == 0 else 0.0), 0.09 + (0.03 if i == 0 else 0.0))
		q.mesh = qm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.no_depth_test = true
		mat.render_priority = 10 + i
		mat.albedo_color = [Color(0.1, 0.05, 0.08), Color(1.0, 0.85, 0.6), Color(0.85, 0.15, 0.15)][i]
		q.position.z = i * 0.002
		q.material_override = mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.add_child(q)
		if i == 1:
			bar_chip = q
		if i == 2:
			bar_fg = q
	bar.visible = false

func _anim(role: String, speed := 1.0, restart := false) -> void:
	if ap == null or not clips.has(role):
		return
	var c: String = clips[role]
	if restart or ap.current_animation != c:
		ap.play(c, 0.15)
		if restart:
			ap.seek(0.0, true)
	ap.speed_scale = speed

# an attack for models without the clip (the wolf): rear back, then snap forward at the strike (45% of the swing) and settle
func _bite() -> void:
	var dur := 0.9 if not spec.get("big", false) else 1.4
	if bite_tw:
		bite_tw.kill()
	_anim("run", 2.2, true)                                 # legs scrabbling
	bite_tw = pivot.create_tween()
	bite_tw.tween_property(pivot, "rotation:x", -0.32, dur * 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bite_tw.parallel().tween_property(pivot, "position:z", -0.15, dur * 0.35)
	bite_tw.tween_property(pivot, "rotation:x", 0.22, dur * 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bite_tw.parallel().tween_property(pivot, "position:z", 0.45, dur * 0.12)
	bite_tw.tween_property(pivot, "rotation:x", 0.0, dur * 0.4).set_trans(Tween.TRANS_SINE)
	bite_tw.parallel().tween_property(pivot, "position:z", 0.0, dur * 0.4)

func _wander_point() -> Vector3:
	var a := rng.randf() * TAU
	var far := wander_r if wander_r > 0.0 else float(spec.get("wander", 9.0))                 # the possessed things in town keep close to their spot
	return home + Vector3(cos(a), 0, sin(a)) * rng.randf_range(minf(2.0, far * 0.4), far)

func alive() -> bool:
	return dead_t < 0.0 and not fainted and not yielded

func is_alive() -> bool:                       # what a wild monster asks of its target (the player has the same)
	return alive()

# a Tame that failed (tamer.gd): it comes for the player
func anger() -> void:
	aggro = true
	state = "chase"
	wait = 0.0
	blind_t = 0.0
	ally_hit = false
	bar_t = 6.0
	if prey != null:
		prey_free = true

const MELEE_STAGGER := 1.6           # a combo hit holds a monster longer than an arrow (big ones still shrug it off)
var melee_hit := false               # set by the player for the blow about to land

# `push`: knockback (m/s) away from `from`; `lift`: launch speed upwards (juggles). Big monsters barely move.
func take_hit(dmg: float, crit: bool, from: Vector3, type := "slash", push := 3.5, lift := 0.0) -> void:
	var melee := melee_hit
	melee_hit = false
	var breaks := guard_break
	guard_break = false
	if not alive():
		return
	var shielded := false
	if spec.has("guard") and guarding():
		var to_from := from - global_position
		to_from.y = 0.0
		if not breaks and Vector3(sin(yaw), 0.0, cos(yaw)).dot(to_from.normalized()) > 0.0:
			shielded = true
			dmg = maxf(1.0, round(dmg * float(spec.guard)))
			_voice("hob_clang", -8.0)
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.5), "GUARD", Color(0.75, 0.82, 0.95), 0.9)
		else:                                              # an art, a spell, an arrow or a blow from behind knocks the shield aside
			open_t = GUARD_OPEN
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.5), "OPEN!", Color(1.0, 0.75, 0.3), 1.1)
	stats.hp -= dmg
	if spec.has("rage") and not raging and stats.hp > 0.0 and stats.hp <= stats.max_hp() * float(spec.rage):
		raging = true
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.7), "ENRAGED!", Color(1.0, 0.35, 0.2), 1.4)
		_voice("orc_roar", 0.0)
	if spec.has("summons") and not summoned and stats.hp > 0.0 and stats.hp <= stats.max_hp() * 0.5:
		summoned = true
		_summon.call_deferred()                            # not while the blow that called them is being dealt
	soothed_t = 0.0                                        # a blow ends the calm
	_squash(1.0 + clampf(dmg / maxf(stats.max_hp(), 1.0), 0.08, 0.3))
	var rs: float = float(stats.resist.get(type, 0.0))     # the element told: a weakness or a resistance
	if rs <= -0.25:
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.6), "WEAK!", Color(1.0, 0.6, 0.2), 1.1)
	elif rs >= 0.3:
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.6), "resist", Color(0.7, 0.7, 0.75), 0.9)
	_flash(Color(1.0, 0.8, 0.3) if crit else Color(1.0, 1.0, 1.0), 0.85 if crit else 0.7)
	var away := (global_position - from)
	away.y = 0
	var heavy: bool = spec.get("big", false)
	var pc := Color(1.0, 0.85, 0.2) if crit else Color.WHITE
	if tamed:
		pc = Color(1.0, 0.35, 0.3)                          # a soft red, like the damage you take
	FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.2), str(int(dmg)) + ("!" if crit else ""), pc, 1.3 if crit else 1.0)
	bar_t = 4.0 if tamed else 6.0
	if prey != null:
		prey_free = true                                    # hit by the player's side: it may turn on the player (whichever is nearer)
	if not tamed and ally_t <= 0.0:
		aggro = true
		state = "chase"
	else:
		calm_t = 0.0
	if stats.hp <= 0.0:
		velocity += away.normalized() * push * (0.2 if heavy else 1.4) + Vector3.UP * (lift + 2.0 if not heavy else 0.0)   # sent flying
		_down()
		return
	if shielded:                                           # the shield takes it: no flinch, a little push
		velocity += away.normalized() * push * 0.2
	elif charge == "run":                                  # a charging boar is not stopped by a blow
		pass
	elif not heavy:
		stagger = (0.35 + push * 0.04 + lift * 0.08) * (MELEE_STAGGER if melee else 1.0)
		atk_t = -1.0
		velocity += away.normalized() * push
		if lift > 0.0 and not spec.has("fly"):
			velocity.y = lift
		_anim("hit", 1.4, true)
	elif push > 6.0:                                       # big ones flinch only at heavy blows
		velocity += away.normalized() * push * 0.15
		_anim("hit", 1.2, true)

var summoned := false
var minions: Array = []                # what it called up (the grimoire's possessed objects): they go when it does

func _summon() -> void:
	if not alive() or not is_inside_tree():
		return
	_say("To me, my lovelies!", 2.0)
	for i in int(spec.summons[1]):
		var m: CharacterBody3D = (get_script() as GDScript).new()
		m.player = player
		m.qkind = "-"                                      # they do not count toward a kill quest
		m.contract_foe = true
		var at := global_position + Vector3(cos(i * PI + 0.8), 0, sin(i * PI + 0.8)) * 2.2
		at.y = home.y
		m.setup(str(spec.summons[0]), at, seed_v + 1 + i)
		get_parent().add_child(m)
		m.anger()
		FX.burst(get_parent(), at + Vector3.UP * 0.5, Color(0.7, 0.35, 1.0), 14, 2.4)
		minions.append(m)

func _dismiss_minions() -> void:
	for m in minions:
		if is_instance_valid(m) and not m.is_queued_for_deletion():
			FX.burst(m.get_parent(), m.global_position + Vector3.UP * 0.5, Color(0.7, 0.35, 1.0), 10, 2.0)
			m.queue_free()
	minions = []
	summoned = false

func _exit_tree() -> void:
	for m in minions:
		if is_instance_valid(m):
			m.queue_free()

var flash_mat: StandardMaterial3D
var flash_meshes: Array = []
var flash_tw: Tween
# light the whole body up for a moment (white, gold on a crit, blue when parried)
func _flash(col: Color, strength: float) -> void:
	if flash_mat == null:
		return
	if flash_tw:
		flash_tw.kill()
	flash_mat.albedo_color = Color(col.r, col.g, col.b, strength)
	for gi in flash_meshes:
		(gi as GeometryInstance3D).material_overlay = flash_mat
	flash_tw = create_tween()
	flash_tw.tween_property(flash_mat, "albedo_color:a", 0.0, 0.22).set_delay(0.04)
	flash_tw.tween_callback(func():
		for gi in flash_meshes:
			if is_instance_valid(gi):
				(gi as GeometryInstance3D).material_overlay = null)

# burning or chilled for a while (power: burn damage per second)
func status(kind: String, secs: float, power := 0.0) -> void:
	if not alive():
		return
	if kind == "burn":
		burn_t = maxf(burn_t, secs)
		burn_dps = maxf(burn_dps, power)
	elif kind == "slow":
		slow_t = maxf(slow_t, secs)
		slow_tick = 0.0
		slow_mult = power if power > 0.0 else 0.45
	elif kind == "blind":
		if blind_t <= 0.0 and state == "chase":
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.35), "?", Color(0.8, 0.8, 0.85), 1.2)
		blind_t = maxf(blind_t, secs)
		atk_t = -1.0
		if state == "chase":
			state = "wander"
			aggro = false
			wait = 1.0

# Calm Beast: it gives up the chase and does not notice anyone for a while
func calm(secs: float) -> void:
	if not alive():
		return
	soothed_t = maxf(soothed_t, secs)
	atk_t = -1.0
	aggro = false
	state = "wander"
	target = global_position
	wait = 1.0

# a parried attack: knocked off balance for a while
func parried(from: Vector3) -> void:
	if not alive():
		return
	atk_t = -1.0
	stagger = 1.3 if not spec.get("big", false) else 0.7
	var away := global_position - from
	away.y = 0
	velocity += away.normalized() * (5.0 if not spec.get("big", false) else 1.5)
	_flash(Color(0.5, 0.75, 1.0), 0.8)
	_squash(1.2)
	_anim("hit", 1.0, true)

var base_scale := Vector3.ONE
var squash_tw: Tween
# a quick swell on impact (reads as a hit flash without touching the materials)
func _squash(k: float) -> void:
	if model == null:
		return
	if squash_tw:
		squash_tw.kill()
	model.scale = base_scale * Vector3(k, 1.0 / k, k)
	squash_tw = model.create_tween()
	squash_tw.tween_property(model, "scale", base_scale, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# at 0 HP: a wild monster dies, the partner faints
func _down() -> void:
	if tamed:
		_faint()
	elif spec.get("yield", false):
		_yield()
	else:
		_die()

var yielded := false                   # Brann gave in: not a target, no AI, stands with his hands up (bully.gd watches this)

# a brawler at 0 HP stands down instead of dying: out of the group of enemies and the lock-on, no XP, no loot, no quest_kill
func _yield() -> void:
	if yielded:
		return
	yielded = true
	stats.hp = 0.0
	atk_t = -1.0
	stagger = 0.0
	state = "wander"
	aggro = false
	collision_layer = 0
	collision_mask = 1
	if is_in_group("monsters"):
		remove_from_group("monsters")
	if player and player.get("lock_target") == self:
		player.lock_target = null
	if player and player.get("aim_mon") == self:
		player.aim_mon = null
	bar.visible = false
	_anim("yield", 1.0, true)
	_dismiss_minions()
	if spec.get("yield_counts", false):                    # beaten without pay (the grimoire): the quest kill counts
		var qk := _quest_kind()
		if qk != "" and player and player.has_method("quest_kill"):
			player.quest_kill(qk)
	if spec.get("yield_pays", false):                      # a wanted leader gives himself up: it counts as the kill and pays, then he is led off (_physics_process)
		_say("Enough! I yield!", 3.0)
		if player and player.has_method("gain_xp"):
			player.gain_xp(spec.xp, spec.money, global_position + Vector3.UP * spec.h)
			var qk := _quest_kind()
			if qk != "" and player.has_method("quest_kill"):
				player.quest_kill(qk)

# what a kill of this monster is called to the quests
func _quest_kind() -> String:
	if qkind == "-":
		return ""
	return qkind if qkind != "" else str(spec.get("qkind", kind))

# a line over the head for a moment (the leaders' surrender)
func _say(text: String, secs: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = 40
	l.outline_size = 12
	l.width = 560.0
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.no_depth_test = true
	l.render_priority = 12
	l.position = Vector3(0.0, float(spec.h) + 1.0, 0.0)
	l.add_to_group("bubble")
	add_child(l)
	get_tree().create_timer(secs).timeout.connect(func():
		if is_instance_valid(l):
			l.queue_free())

# the name plate over a named monster (Brann): a billboard that keeps its size on screen
func _name_plate() -> void:
	name_lbl = Label3D.new()
	name_lbl.text = "%s  Lv %d (Rank %s)" % [spec.name, int(stats.level), spec.get("rank", "?")]
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.no_depth_test = true
	name_lbl.fixed_size = true
	name_lbl.pixel_size = 0.0009
	name_lbl.font_size = 40
	name_lbl.outline_size = 10
	name_lbl.outline_modulate = Color(0.1, 0.03, 0.03)
	name_lbl.modulate = Color(1.0, 0.82, 0.62)
	name_lbl.render_priority = 15
	name_lbl.position = Vector3(0.0, float(spec.h) + 0.62, 0.0)
	if spec.get("elite", false):                        # gold, and lifted in its own pixels so the bar stays under it from afar
		name_lbl.modulate = Color(1.0, 0.82, 0.22)
		name_lbl.outline_modulate = Color(0.16, 0.09, 0.0)
		name_lbl.offset = Vector2(0.0, 46.0)              # the plate is taller than the bar gap at any distance
	if spec.get("hud_clear", false):
		name_lbl.offset = Vector2(0.0, 50.0)            # seen from afar the 0.27 m to the bar shrinks to nothing: keep the name above it
	name_lbl.visibility_range_end = 60.0               # not through the hills from across the map (it is drawn on top of everything)
	name_lbl.add_to_group("plate")                     # popups keep off it (hud.gd world_obstacles)
	add_child(name_lbl)

func _die() -> void:
	if ally_t > 0.0:                                       # an ally that dies ends the alliance cleanly
		_drop_ally_marks()
	dead_t = 0.0
	stats.hp = 0.0
	collision_layer = 0
	collision_mask = 1
	_end_attack()
	charge = ""
	daze_t = 0.0
	if spec.has("leads"):                                  # without him the goblins lose heart at once
		for m in get_tree().get_nodes_in_group("monsters"):
			if m != self and m.buff_t > 0.0:
				m.buff_t = 0.0
	bar.visible = false
	if name_lbl != null:                                  # a named monster's plate goes with it
		name_lbl.visible = false
	_anim("death", 1.0, true)
	if player and player.has_method("gain_xp"):
		player.gain_xp(spec.xp, spec.money, global_position + Vector3.UP * spec.h)
		if player.has_method("beast_kill"):
			player.beast_kill(self)
		var qk := _quest_kind()
		if qk != "" and player.has_method("quest_kill"):
			player.quest_kill(qk)
	var loot = player.get("loot") if player else null          # what it carried lies on the ground (loot.gd)
	if loot != null:
		loot.drop(kind, global_position, int(stats.level), rng, spec.get("elite", false))

const FAR_LOD := 25.0                    # beyond this a calm, wandering monster steps and is posed at a third of the rate
const BIG_LOD := 45.0                    # the same for the steps of the big ones, which show it from farther (their pose stays at full rate)
var anim_dt := 0.0
var anim_n := 0

# only strolling, nothing on it and not the partner, farther than `from`
func _calm_beyond(from: float) -> bool:
	return state == "wander" and player != null and not aggro and not tamed and ally_t <= 0.0 and stagger <= 0.0 and atk_t < 0.0 and burn_t <= 0.0 \
			and slow_t <= 0.0 and dead_t < 0.0 and global_position.distance_squared_to(player.global_position) > from * from
var far_dt := 0.0
var far_n := 0
var far_step := false

func _physics_process(dt: float) -> void:
	if fainted:
		_faint_step(dt)
		return
	if yielded:                                          # settles where he stands (gravity, knock-back dying away), no AI
		var yd := exp(-dt * 7.0)
		velocity.x *= yd
		velocity.z *= yd
		velocity.y = -1.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - 19.0 * dt
		move_and_slide()
		if spec.get("yield_pays", false):                  # a wanted leader is led off: after 3 s he sinks away
			yield_t += dt
			if yield_t > 3.0:
				model.position.y -= dt * 1.2
			if yield_t > 5.0:
				queue_free()
		return
	if dead_t >= 0.0:
		dead_t += dt
		if spec.has("jelly"):                            # a slime melts into a puddle
			pivot.scale = pivot.scale.lerp(Vector3(1.6, 0.12, 1.6), 1.0 - exp(-dt * 4.0))
			pivot.position.y = 0.0
		elif not clips.has("death"):                     # no death clip: tip over
			model.rotation.z = lerpf(model.rotation.z, PI * 0.5, 1.0 - exp(-dt * 6.0))
		velocity.y = velocity.y - 19.0 * dt if not is_on_floor() or velocity.y > 0.0 else 0.0   # keeps the blow's momentum, then settles
		var damp := exp(-dt * (2.0 if not is_on_floor() else 7.0))
		velocity.x *= damp
		velocity.z *= damp
		move_and_slide()
		if dead_t > 4.0:
			model.position.y -= dt * 0.6
		if dead_t > 6.0:
			queue_free()
		return
	# far from the player and only wandering: one step in three, with the time of all three (at this range the motion is a pixel or two;
	# each step is a collision sweep over the ground). Anything that touches the monster (a hit, burn, chill, a chase) makes it step normally.
	far_step = false
	if state == "wander" and player != null and stagger <= 0.0 and atk_t < 0.0 and burn_t <= 0.0 and slow_t <= 0.0 and not aggro:
		var lod := BIG_LOD if spec.get("big", false) else FAR_LOD
		if _calm_beyond(lod) and is_on_floor():
			far_dt += dt
			far_n += 1
			if far_n % 3 != 0:
				return
			dt = far_dt
			far_dt = 0.0
			far_step = true
		else:
			far_dt = 0.0
	else:
		far_dt = 0.0
	atk_cd -= dt
	stagger -= dt
	if burn_t > 0.0:
		burn_t -= dt
		burn_tick -= dt
		if burn_tick <= 0.0:
			burn_tick = 0.5
			var bd := maxf(1.0, round(burn_dps * 0.5))
			stats.hp -= bd
			bar_t = 6.0
			_flash(Color(1.0, 0.5, 0.15), 0.6)
			FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.1), str(int(bd)), Color(1.0, 0.55, 0.2), 0.8)
			FX.burst(get_parent(), global_position + Vector3.UP * spec.h * 0.5, Color(1.0, 0.45, 0.1), 8, 2.0)
			if stats.hp <= 0.0:
				_down()
				return
	if slow_t > 0.0:
		slow_t -= dt
		slow_tick -= dt
		if slow_tick <= 0.0:
			slow_tick = 0.45
			_flash(Color(0.45, 0.75, 1.0), 0.45)
	blind_t -= dt
	soothed_t -= dt
	bar_t -= dt
	buff_t -= dt
	open_t -= dt
	charge_cd -= dt
	slam_cd -= dt
	boulder_cd -= dt
	if atk_t < 0.0 and atk_kind != "":                        # cut short by a blow, a parry or a calm
		_end_attack()
	if spec.has("leads") and not tamed and ally_t <= 0.0:
		lead_t -= dt
		if lead_t <= 0.0:
			lead_t = 0.4
			_lead()
	if ally_t > 0.0:
		_temp_ally_step(dt)
		return
	if tamed:
		_ally_step(dt)
		return
	var tgt: Node3D = player                                  # who it is after: the player, or the partner that hit it
	if ally_hit:
		tgt = _wild_foe(dt)
	elif prey != null:
		tgt = _prey_foe()
	var pp: Vector3 = tgt.global_position if tgt else global_position + Vector3(999, 0, 0)
	var to_p := pp - global_position
	to_p.y = 0
	var dist := to_p.length()
	if dist > sleep_far and state == "wander" and (is_on_floor() or (wander_r > 0.0 and spec.has("fly"))):   # (a zone camp's bats too)     # far from the player: sleep (saves physics and animation)
		if ap:
			ap.active = false
		return
	if ap and not ap.active:
		ap.active = true
	var player_ok: bool = tgt != null and tgt.is_alive()
	var want := Vector3.ZERO
	var speed: float = spec.walk
	# notice the player (shy monsters only when close or when hit)
	var sight: float = spec.sight * (0.45 if spec.get("shy", false) and not aggro else 1.0)
	if tgt == player and tgt != null:
		sight *= tgt.notice_mult()                         # Sneak
	if state != "chase" and player_ok and blind_t <= 0.0 and soothed_t <= 0.0 and dist < sight:
		state = "chase"
	if state != "chase":
		spotted = false
		if charge != "":
			charge = ""
	elif not spotted:
		spotted = true
		_voice(str(spec.get("roar", "")))
	if daze_t > 0.0 or charge != "":
		if _charge_step(dt, tgt, to_p, player_ok):
			return
	if state == "chase":
		if not player_ok or dist > spec.sight * 2.0 or global_position.distance_to(home) > float(spec.get("leash", 40.0)) or (spec.get("no_town", false) and World.in_town(global_position.x, global_position.z, -6.0)):
			state = "return"                                  # (bandits never come within the wall)
			aggro = false
			raging = false
			atk_n = 0
		elif atk_t >= 0.0:
			pass
		elif spec.has("charge") and charge_cd <= 0.0 and stagger <= 0.0 and dist >= float(spec.charge.min) and dist <= float(spec.charge.max) and _sees(tgt):
			_start_paw(tgt)
		elif (spec.has("slam") and atk_cd <= 0.0 and stagger <= 0.0 and _giant_attack(tgt, dist)):
			pass
		elif dist <= spec.range and atk_cd <= 0.0 and stagger <= 0.0:
			_start_attack(tgt, "heavy" if spec.has("heavy") and atk_n % int(spec.heavy.every) == int(spec.heavy.every) - 1 else ("shot" if spec.has("arrow") else ""))
		elif spec.has("keep") and dist < float(spec.keep):
			want = -to_p.normalized()                        # an archer backs off
			speed = spec.run * 0.8
		elif dist > spec.range * 0.8:
			want = to_p.normalized()
			speed = spec.run
	elif state == "return":
		var th := home - global_position
		th.y = 0
		if th.length() < 2.0:
			state = "wander"
			stats.hp = stats.max_hp()
			_dismiss_minions()                             # the next fight starts from the top
		else:
			want = th.normalized()
			speed = spec.run * 0.7
	elif tether:                                           # a pack member keeps its place by the moving point
		var th := home - global_position
		th.y = 0
		if th.length() > 0.7:
			want = th.normalized() * minf(th.length() * 0.7, 1.0)
	else:
		var tw := target - global_position
		tw.y = 0
		if wait > 0.0:
			wait -= dt
		elif tw.length() < 0.8:
			wait = rng.randf_range(1.5, 5.0)
			target = _wander_point()
		else:
			want = tw.normalized()
	# attacking: wind-up, strike, recover
	if atk_t >= 0.0:
		atk_t += dt
		if to_p.length() > 0.1:
			yaw = lerp_angle(yaw, atan2(to_p.x, to_p.z), 1.0 - exp(-dt * 8.0))
		if lunge > 0.0:
			lunge -= dt
			want = to_p.normalized() * 2.2
			speed = spec.run
		if atk_kind != "" or spec.has("slam"):
			_windup_step()
		if not atk_hit and atk_t > atk_strike:
			atk_hit = true
			_strike(tgt, dist, player_ok)
		if atk_t > atk_dur:
			atk_t = -1.0
			_end_attack()
	_locomote(dt, want, speed)

# a wild monster begins a blow: its length, when it lands and what it looks like
func _start_attack(tgt: Node3D, how: String) -> void:
	atk_kind = how
	atk_t = 0.0
	atk_hit = false
	atk_cd = 1.4 + rng.randf() * 0.8
	atk_n += 1
	var big: bool = spec.get("big", false)
	atk_dur = 0.9 if not big else 1.4
	atk_strike = atk_dur * 0.45
	anim_at = -1.0
	tell_at = 0.0
	var speed_k := RAGE_SPEED if raging else 1.0
	match how:
		"heavy":
			atk_strike = float(spec.heavy.windup)
			atk_dur = atk_strike + 0.55
			anim_at = maxf(atk_strike - 0.40 / float(spec.atk_speed), 0.0)
			_voice(str(spec.swing), 0.0)
		"shot":
			atk_strike = 0.75
			atk_dur = 1.1
			atk_cd = 2.0 + rng.randf() * 0.7
		"slam":
			atk_strike = float(spec.slam.windup)
			atk_dur = atk_strike + 0.9
			slam_cd = float(spec.slam.cd)
			_voice(str(spec.roar), -2.0)
			_ground_ring(float(spec.slam.r))
		"boulder":
			atk_strike = float(spec.boulder.windup)
			atk_dur = atk_strike + 0.7
			boulder_cd = float(spec.boulder.cd)
			_voice(str(spec.roar), -4.0)
	if spec.has("slam") and how == "":                     # the stomp at its feet
		atk_strike = 0.65
		atk_dur = 1.2
	atk_dur /= speed_k
	atk_strike /= speed_k
	atk_cd /= speed_k
	if how == "heavy":
		_anim("idle")
		anim_at /= speed_k
	elif spec.has("slam"):
		_anim("idle")                                       # his blows are posed (_giant_pose)
	elif clips.has("attack"):
		_anim("attack", float(spec.get("atk_speed", 1.0)) * speed_k, true)
	else:
		_bite()
	if tgt == player:                                      # the tell: block or dodge now (not when it is after the partner)
		var strong := how == "heavy" or how == "slam" or how == "boulder"
		var at := global_position + Vector3.UP * ((3.0 if spec.has("slam") else float(spec.h)) + 0.35)
		var cam := get_viewport().get_camera_3d()
		if spec.has("slam") and cam != null:                  # a giant's mark floats beside him, not on his belly
			at += cam.global_basis.x * (radius + 1.0)
		FX.popup(get_parent(), at, "!!" if strong else "!", Color(1.0, 0.3, 0.2), 1.8 if strong else 1.4)
	if spec.get("lunge", false):
		lunge = 0.25

# the wind-up of a heavy blow, a slam or a boulder: red pulses and the delayed clip
func _windup_step() -> void:
	if (atk_kind == "heavy" or atk_kind == "slam" or atk_kind == "boulder") and not atk_hit and atk_t >= tell_at:
		tell_at = atk_t + 0.24
		_flash(Color(1.0, 0.12, 0.08), 0.75)
	if anim_at >= 0.0 and atk_t >= anim_at:
		anim_at = -1.0
		_anim("attack", float(spec.atk_speed) * (RAGE_SPEED if raging else 1.0), true)

# the tells go when an attack ends or is cut short
func _end_attack() -> void:
	atk_kind = ""
	anim_at = -1.0
	heavy_blow = false
	if ring != null and is_instance_valid(ring):
		ring.queue_free()
	ring = null

# the damage multiplier of the blow in hand
func _power() -> float:
	var k := float(spec.mult)
	match atk_kind:
		"heavy":
			k *= float(spec.heavy.mult)
		"slam":
			k = float(spec.slam.mult)
		"boulder":
			k = float(spec.boulder.mult)
	return k * (LEAD_DMG if buff_t > 0.0 else 1.0)

# the blow lands (or the shot, slam or boulder goes)
func _strike(tgt: Node3D, dist: float, player_ok: bool) -> void:
	match atk_kind:
		"slam":
			_slam()
		"boulder":
			if player_ok:
				_throw(tgt)
		_:
			if spec.has("bolt"):
				if player_ok:
					_bolt(tgt)
			elif player_ok and dist < spec.range * 1.3:
				heavy_blow = atk_kind == "heavy"
				_hit_foe(tgt, _power())
				heavy_blow = false
			if spec.has("slam"):                               # a stomp: the ground shakes
				FX.burst(get_parent(), global_position + Vector3(sin(yaw), 0.1, cos(yaw)) * radius, Color(0.6, 0.5, 0.35), 24, 5.0)
				_voice(str(spec.swing), -8.0)

# a monster's blow against the player or the partner
func _hit_foe(tgt: Node3D, mult: float) -> void:
	var r: Array = Stats.roll(stats, tgt.stats, mult, "blunt")
	if tgt == player:
		if cheap:
			_cheap_shot(r)
		else:
			player.take_hit(r[0], r[1], global_position, self)
	else:                                          # the partner: a monster's hit, and it fights back
		tgt.take_hit(r[0], r[1], global_position, "blunt", 3.5)
		tgt.on_attacked(self)

# whether the shield is up: in a fight, not swinging, not staggered and not knocked aside (the hobgoblin only)
func guarding() -> bool:
	return alive() and not tamed and ally_t <= 0.0 and state == "chase" and atk_t < 0.0 and stagger <= 0.0 and open_t <= 0.0

# the hobgoblin's goblins: those near him hit harder and run faster (refreshed several times a second, so it lapses when he goes)
func _lead() -> void:
	for m in get_tree().get_nodes_in_group("monsters"):
		if m != self and GOBLINS.has(m.kind) and m.alive() and m.global_position.distance_to(global_position) <= float(spec.leads):
			m.buff_t = 0.8

# a sound that fades with distance (the player's sound node); nothing beyond 55 m
func _voice(name: String, db := -4.0) -> void:
	if name == "" or player == null or not is_instance_valid(player) or not player.has_method("_snd"):
		return
	var d := global_position.distance_to(player.global_position)
	if d > 55.0:
		return
	player._snd(name, db - maxf(d - 5.0, 0.0) * 0.45, randf_range(0.94, 1.06))

# ---------- the boar's charge ----------

# nothing solid between it and the foe
func _sees(tgt: Node3D) -> bool:
	if not is_on_floor():
		return false
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, tgt.global_position + Vector3.UP * 0.6, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _start_paw(tgt: Node3D) -> void:
	charge = "paw"
	charge_t = 0.0
	tell_at = 0.0
	_voice(str(spec.swing), 0.0)
	if tgt == player:
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.45), "!!", Color(1.0, 0.3, 0.2), 1.6)

# stand-and-paw, the straight run, or the daze after a miss; true when this step is all done here
func _charge_step(dt: float, tgt: Node3D, to_p: Vector3, player_ok: bool) -> bool:
	var want := Vector3.ZERO
	var speed := 0.0
	if daze_t > 0.0:
		daze_t -= dt
		velocity.x *= exp(-dt * 8.0)
		velocity.z *= exp(-dt * 8.0)
		if daze_t <= 0.0:
			pivot.rotation.z = 0.0
		else:
			pivot.rotation.z = sin(daze_t * 14.0) * 0.09       # reeling
		_locomote(dt, want, speed)
		return true
	if charge == "paw":
		if stagger > 0.0:                                     # a blow while it paws breaks the charge off
			charge = ""
			charge_cd = 2.0
			pivot.position.z = 0.0
			return false
		charge_t += dt
		yaw = lerp_angle(yaw, atan2(to_p.x, to_p.z), 1.0 - exp(-dt * 10.0))
		pivot.position.z = -0.14 * absf(sin(charge_t * 10.0))   # stamping back
		if charge_t >= tell_at:
			tell_at = charge_t + 0.2
			_flash(Color(1.0, 0.25, 0.1), 0.6)
			FX.burst(get_parent(), global_position + Vector3(-sin(yaw) * 0.5, 0.15, -cos(yaw) * 0.5), Color(0.62, 0.5, 0.34), 8, 2.5)
		if charge_t >= float(spec.charge.paw):
			pivot.position.z = 0.0
			charge = "run"
			charge_t = 0.0
			charge_from = global_position
			charge_dir = to_p.normalized() if to_p.length() > 0.1 else Vector3(sin(yaw), 0.0, cos(yaw))
			yaw = atan2(charge_dir.x, charge_dir.z)
		_locomote(dt, want, speed)
		return true
	# running: straight on, no steering
	charge_t += dt
	speed = float(spec.charge.speed)
	velocity.x = charge_dir.x * speed
	velocity.z = charge_dir.z * speed
	stagger = 0.0
	if _foe_in_path(tgt, player_ok):
		_end_charge(false)
	elif Vector2(global_position.x - charge_from.x, global_position.z - charge_from.z).length() >= float(spec.charge.len) or _edge_ahead():
		_end_charge(true)
	_locomote(dt, charge_dir if charge == "run" else Vector3.ZERO, speed)
	if charge == "run":
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var other = c.get_collider()
			if other != player and other is Node and not (other as Node).is_in_group("allies") and c.get_normal().dot(charge_dir) < -0.6:
				_end_charge(true)                               # into a wall, a tree or another beast
				break
	return true

# the player or the partner run over
func _foe_in_path(tgt: Node3D, player_ok: bool) -> bool:
	var hit := false
	var list: Array = [player]
	var pt = player.get("partner") if player else null
	if pt != null and is_instance_valid(pt):
		list.append(pt)
	for e in list:
		var n: Node3D = e
		if n == null or not n.is_alive():
			continue
		var d := n.global_position - global_position
		if Vector2(d.x, d.z).length() < radius + 0.55 and absf(d.y) < 1.6:
			var was: float = n.stats.hp
			_hit_foe(n, float(spec.charge.mult) * float(spec.mult))
			if n == player and player.stats.hp < was and not player.blocking:
				player.knock(charge_dir, 9.0, 0.6)
			hit = true
	return hit

# a drop, a cliff edge or water just ahead: stop short of it
func _edge_ahead() -> bool:
	var at := global_position + charge_dir * (radius + 0.9)
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, at + Vector3.DOWN * 1.6, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit.position as Vector3).y < World.SEA_Y + 0.05

func _end_charge(missed: bool) -> void:
	charge = ""
	charge_cd = float(spec.charge.cd)
	atk_cd = 1.2
	velocity.x *= 0.2
	velocity.z *= 0.2
	if missed:
		daze_t = float(spec.charge.daze)
		FX.popup(get_parent(), global_position + Vector3.UP * (spec.h + 0.5), "Dazed!", Color(1.0, 0.85, 0.4), 1.2)

# ---------- the Hill Giant ----------

# the slam when something is in its ring, a boulder from below half health; false to fall through to the stomp or the walk
func _giant_attack(tgt: Node3D, dist: float) -> bool:
	if slam_cd <= 0.0 and dist <= float(spec.slam.r):
		_start_attack(tgt, "slam")
		return true
	var b: Dictionary = spec.boulder
	if boulder_cd <= 0.0 and stats.hp < stats.max_hp() * 0.5 and dist >= float(b.min) and dist <= float(b.max):
		_start_attack(tgt, "boulder")
		return true
	return false

# the ring on the ground where the slam will land, draped over the terrain
func _ground_ring(r: float) -> void:
	ring = Boulder.ground_ring(global_position, r)
	get_parent().add_child(ring)

func _slam() -> void:
	var r: float = float(spec.slam.r)
	_voice(str(spec.swing), 4.0)
	FX.ring(get_parent(), global_position, Color(0.85, 0.65, 0.4), r * 2.0, 0.45)
	for i in 12:
		var a := TAU * i / 12.0
		FX.burst(get_parent(), global_position + Vector3(cos(a) * r * 0.8, 0.3, sin(a) * r * 0.8), Color(0.62, 0.52, 0.36), 7, 4.0)
	var list: Array = [player]
	var pt = player.get("partner") if player else null
	if pt != null and is_instance_valid(pt):
		list.append(pt)
	for e in list:
		var n: Node3D = e
		if n == null or not n.is_alive():
			continue
		var d := n.global_position - global_position
		if Vector2(d.x, d.z).length() > r or absf(d.y) > 4.0:
			continue
		var was: float = n.stats.hp
		_hit_foe(n, _power())
		if n == player and player.stats.hp < was:
			var away := Vector3(d.x, 0.0, d.z).normalized()
			player.knock(away, 8.0, 1.2)
	if player and player.has_method("_snd") and player.global_position.distance_to(global_position) < 20.0:
		player.shake = maxf(player.shake, 0.8)

# a boulder lobbed at where the foe stands now
func _throw(tgt: Node3D) -> void:
	var b: Node3D = Boulder.new()
	b.caster = self
	b.player = player
	b.mult = _power()
	get_parent().add_child(b)
	b.launch(global_position + Vector3.UP * float(spec.h) * 0.85, tgt.global_position)

# a spell thrown at the foe (the grimoire): a real projectile, so it can be dodged, blocked or parried
func _bolt(tgt: Node3D) -> void:
	var p: Node3D = Projectile.new()
	p.caster = self
	p.foe = tgt
	p.kind = "arcane"
	p.speed = float(spec.bolt)
	p.mult = float(spec.mult) * (LEAD_DMG if buff_t > 0.0 else 1.0)
	p.life = 2.0
	if spec.has("arrow"):
		p.kind = "arrow"
		p.dtype = "pierce"
		_voice(str(spec.swing), -4.0)
	get_parent().add_child(p)
	var from := global_position + Vector3.UP * (0.75 if spec.has("arrow") else 0.45)
	p.launch(from, (tgt.global_position + Vector3.UP * 1.0 - from).normalized())

# down to about 40% of max HP, never below 1 (already lower: an ordinary blow); it stays armed until a blow really hurts
func _cheap_shot(r: Array) -> void:
	var st = player.stats
	var floor_hp: float = st.max_hp() * CHEAP_HP
	var dmg: float = st.hp - floor_hp if st.hp > floor_hp else float(r[0])
	dmg = minf(dmg, st.hp - 1.0)
	if dmg <= 0.0:
		return
	var before: float = st.hp
	player.take_hit(dmg, r[1], global_position, self)
	if st.hp < before:
		cheap = false

# the end of a physics step, for wild monsters and the partner alike: knock-back grip, gravity or flight, the move, the turn, the hop of
# a slime, the walk and run clips and the health bar
func _locomote(dt: float, want: Vector3, speed: float) -> void:
	if stagger > 0.0:
		want = Vector3.ZERO
	var grip := 8.0 if stagger <= 0.0 else 2.5                # staggered: the knockback slides them further
	if not is_on_floor() and not spec.has("fly"):
		grip = 0.5                                             # launched: carried by the blow
	var h := Vector3(velocity.x, 0, velocity.z).lerp(want * speed * (slow_mult if slow_t > 0.0 else 1.0) * (LEAD_RUN if buff_t > 0.0 else 1.0), 1.0 - exp(-dt * grip))
	velocity.x = h.x
	velocity.z = h.z
	if spec.has("fly"):
		var gy := home.y + float(spec.fly) + (0.0 if state != "chase" else -0.8)
		velocity.y = (gy - global_position.y) * 2.0
	else:
		velocity.y = -1.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - 19.0 * dt
	if state == "wander" and want == Vector3.ZERO and is_on_floor() and velocity.y <= 0.0 and stagger <= 0.0 and not tamed and h.length_squared() < 0.0025:
		velocity.x = 0.0                                     # standing about: nothing to collide with, the floor stays under it
		velocity.z = 0.0
	elif far_step:                                           # move_and_slide covers one physics tick: stretch the velocity over the three
		var k := dt / get_physics_process_delta_time()
		velocity *= k
		move_and_slide()
		velocity /= k
	else:
		move_and_slide()
	if h.length() > 0.3 and atk_t < 0.0:
		yaw = lerp_angle(yaw, atan2(h.x, h.z), 1.0 - exp(-dt * 10.0))
	rotation.y = yaw
	if spec.has("jelly") or spec.has("hop"):             # hop along with squash and stretch; breathe when still
		var hsp := Vector2(velocity.x, velocity.z).length()
		jelly_t += dt * (2.2 + hsp * 3.2)
		var sq := 0.0
		if hsp > 0.3 and stagger <= 0.0:
			var hop := absf(sin(jelly_t))
			pivot.position.y = hop * 0.16
			sq = (hop - 0.45) * 0.25                         # stretched in the air, squashed as it lands
		else:
			pivot.position.y = lerpf(pivot.position.y, 0.0, 1.0 - exp(-dt * 10.0))
			sq = sin(jelly_t * 0.9) * 0.05
		pivot.scale = Vector3(1.0 - sq * 0.6, 1.0 + sq, 1.0 - sq * 0.6)
	if atk_t < 0.0 and stagger <= 0.0:
		var hs := h.length()
		if spec.has("walk_v") and hs > 0.3:                # a measured clip: the rate follows the real ground speed so the feet do not skate
			gait_run = hs > float(spec.get("gait_dn", spec.walk * 1.2) if gait_run else spec.get("gait_up", spec.walk * 1.4))
			var cv: float = float(spec.run_v) if gait_run else float(spec.walk_v)
			_anim("run" if gait_run else "walk", clampf(hs / cv, float(spec.get("gait_min", 0.6)), float(spec.get("gait_max", 1.8))))
		elif hs > spec.walk * 1.4:
			_anim("run", hs / spec.run * 1.2)
		elif hs > 0.3:
			_anim("walk", hs / spec.walk)
		else:
			_anim("idle")
	var vcam := get_viewport().get_camera_3d()
	var showbar: bool = bar_t > 0.0 or (player != null and player.lock_target == self)
	if name_lbl != null and not tamed and spec.has("name"):       # a named monster's plate goes when the target frame shows him
		name_lbl.visible = player == null or player.lock_target != self
	if tamed:                                            # the HUD frame has its HP: the bar only in a fight or just after a hurt or a heal
		showbar = not leaving and not fainted and (bar_t > 0.0 or (Tamer.valid(foe) and foe.alive()))
	if spec.get("hud_clear", false):                      # back to its place over the head (raised with the arms) before it is fitted to the screen
		bar.position = Vector3(0.0, float(spec.h) + 0.35 + 4.6 * raise_w, 0.0)
		if name_lbl != null:
			name_lbl.position = Vector3(0.0, float(spec.h) + 0.62 + 4.6 * raise_w, 0.0)
	bar.visible = showbar and (vcam == null or Screen.depth(vcam, bar.global_position) > 0.5)   # not behind or at the camera
	var bk := _bar_scale(vcam)
	if tamed:
		_label_pose(vcam, bar.visible, bk)
	if bar.visible:
		var f := clampf(stats.hp / stats.max_hp(), 0.0, 1.0)
		if vcam:
			bar.global_basis = vcam.global_basis.scaled(Vector3.ONE * bk)   # face the screen (a billboard material would ignore the scaling below)
		bar_fg.scale.x = maxf(f, 0.001)
		bar_fg.position.x = -(1.0 - f) * bar_w * 0.5     # drains from the right
		if chip < f:
			chip = f
		if chip > f:
			chip_wait -= dt
			if chip_wait <= 0.0:
				chip = move_toward(chip, f, dt * 0.8)
		else:
			chip_wait = 0.45
		bar_chip.scale.x = maxf(chip, 0.001)
		bar_chip.position.x = -(1.0 - chip) * bar_w * 0.5
	_keep_off_player(vcam)

# the world scale that keeps the bar BAR_PX wide on screen at any distance (no slab near the camera)
func _bar_scale(vcam: Camera3D) -> float:
	if vcam == null:
		return 1.0
	var u := Screen.ui_scale(vcam.get_viewport().get_visible_rect().size)
	var px := (BAR_PX_BIG if spec.get("big", false) else BAR_PX) * u
	return px * maxf(Screen.depth(vcam, bar.global_position), 0.05) / Screen.factor(vcam) / (bar_w + 0.04)

# the bar (and a named monster's plate) is not drawn over the player; a locked target still shows in the HUD's target frame
func _keep_off_player(vcam: Camera3D) -> void:
	if vcam == null or player == null or not (bar.visible or (name_lbl != null and name_lbl.visible)):
		return
	if spec.get("elite", false):                          # an elite's plate stays off the HUD
		var h := get_tree().get_first_node_in_group("hud")
		if h != null:
			var rs: Array = h.ui_rects().values()
			if bar.visible and not Screen.clear(bar_rect(vcam), rs):
				bar.visible = false
			if name_lbl != null and name_lbl.visible and not Screen.clear(Screen.label_rect(vcam, name_lbl), rs):
				name_lbl.visible = false
	if spec.get("hud_clear", false):                      # a giant's plate is high up: it stays on the screen and off the HUD
		var hud := get_tree().get_first_node_in_group("hud")
		if hud != null:
			var panels: Array = hud.ui_rects().values()
			_fit_plate(vcam, panels)
			if bar.visible and not Screen.clear(bar_rect(vcam), panels):
				bar.visible = false
			if name_lbl != null and name_lbl.visible and not Screen.clear(Screen.label_rect(vcam, name_lbl), panels):
				name_lbl.visible = false
	var body := Screen.body_rect(vcam, player)
	if not body.has_area():
		return
	if bar.visible and bar_rect(vcam).intersects(body):
		bar.visible = false
	if name_lbl != null and name_lbl.visible and not tamed and Screen.label_rect(vcam, name_lbl).intersects(body):
		name_lbl.visible = false

# a giant's head can be far above the view: the bar and name move as one, down from the top edge and out from under
# the HUD, at the same depth so they keep their size. Not for a giant who is off to a side or behind.
func _fit_plate(vcam: Camera3D, panels: Array) -> void:
	var named := name_lbl != null and name_lbl.visible
	var mid := global_position + Vector3.UP * float(spec.h) * 0.5
	if Screen.depth(vcam, mid) < 0.5:
		return
	var vs := vcam.get_viewport().get_visible_rect().size
	var x := vcam.unproject_position(mid).x
	if x < 0.0 or x > vs.x:
		return
	var box := bar_rect(vcam) if bar.visible else Rect2()
	if named:
		var lr := Screen.label_rect(vcam, name_lbl)
		box = box.merge(lr) if box.has_area() else lr
	if not box.has_area():
		return
	var margin := 8.0 * Screen.ui_scale(vs)
	var to := box
	to.position.x = clampf(to.position.x, margin, maxf(vs.x - margin - to.size.x, margin))
	to.position.y = maxf(to.position.y, margin)
	for i in 4:                                           # the shortest way out of each panel: below it, or to a side
		for r in panels:
			var pr: Rect2 = r
			if not pr.has_area() or not to.intersects(pr):
				continue
			var best := Vector2(0.0, pr.end.y + margin - to.position.y)
			var left := pr.position.x - margin - to.end.x
			var right := pr.end.x + margin - to.position.x
			if to.position.x + left >= margin and absf(left) < best.length():
				best = Vector2(left, 0.0)
			if to.end.x + right <= vs.x - margin and absf(right) < best.length():
				best = Vector2(right, 0.0)
			to.position += best
	var shift := to.position - box.position
	if shift.length() < 0.5:
		return
	var parts: Array = [bar] if bar.visible else []
	if named:
		parts.append(name_lbl)
	for n: Node3D in parts:
		var d := Screen.depth(vcam, n.global_position)
		if d > 0.5:
			n.global_position = vcam.project_position(vcam.unproject_position(n.global_position) + shift, d)

# the bar's box on screen
func bar_rect(vcam: Camera3D) -> Rect2:
	if bar == null:
		return Rect2()
	var k := bar.global_basis.get_scale().x * Screen.factor(vcam) / maxf(Screen.depth(vcam, bar.global_position), 0.05)
	return Screen.world_rect(vcam, bar.global_position, Vector2(bar_w + 0.04, 0.12) * k)

# ---------- Beast Ally (player.gd "beast_ally") ----------

func start_ally(plr: Node3D, secs: float) -> void:
	player = plr
	ally_t = secs
	ally_home = home
	ally_foe = null
	ally_scan = 0.0
	calmed_by_me = false
	soothed_t = 0.0
	aggro = false
	ally_hit = false
	prey = null
	atk_t = -1.0
	state = "ally"
	if is_in_group("monsters"):
		remove_from_group("monsters")                      # the player's blows, arrows, spells and lock-on pass it by
	add_to_group("allies")
	if plr.get("lock_target") == self:
		plr.lock_target = null
	if plr.get("aim_mon") == self:
		plr.aim_mon = null
	collision_layer = 8                                    # like the partner: the player walks through it
	collision_mask = 1 | 4
	if bar_fg != null:
		var m := bar_fg.material_override as StandardMaterial3D
		ally_bar_col = m.albedo_color
		m.albedo_color = Color(0.3, 0.85, 0.4)
	ally_tag = Label3D.new()
	ally_tag.text = "Ally"
	ally_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ally_tag.no_depth_test = true
	ally_tag.fixed_size = true
	ally_tag.pixel_size = 0.0009
	ally_tag.font_size = 40
	ally_tag.outline_size = 10
	ally_tag.outline_modulate = Color(0.03, 0.06, 0.04)
	ally_tag.modulate = Color(0.65, 1.0, 0.7)
	ally_tag.render_priority = 15
	ally_tag.outline_render_priority = 14
	ally_tag.position.y = float(spec.h) + 0.72
	ally_tag.add_to_group("plate")                         # popups keep off it
	add_child(ally_tag)

# the tag and the green bar go; used when the alliance ends and when the ally dies
func _drop_ally_marks() -> void:
	ally_t = 0.0
	ally_foe = null
	if is_in_group("allies"):
		remove_from_group("allies")
	if ally_tag != null and is_instance_valid(ally_tag):
		ally_tag.queue_free()
	ally_tag = null
	if bar_fg != null:
		(bar_fg.material_override as StandardMaterial3D).albedo_color = ally_bar_col
	if player != null and is_instance_valid(player) and player.get("beast_ally") == self:
		player.beast_ally = null

# back to being a monster: calm for a few seconds, then itself again
func end_ally() -> void:
	if ally_t <= 0.0:
		return
	_drop_ally_marks()
	atk_t = -1.0
	stagger = 0.0
	home = ally_home
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	add_to_group("monsters")
	calm(ALLY_CALM)

# every physics step of an ally: fight the player's enemies, else stay near the player
func _temp_ally_step(dt: float) -> void:
	ally_t -= dt
	if ally_t <= 0.0 or player == null or not is_instance_valid(player) or not player.is_alive() \
			or global_position.distance_to(player.global_position) > Tamer.FAR:
		ally_t = maxf(ally_t, 0.001)
		end_ally()
		return
	bar_t = 0.5
	ally_scan -= dt
	if ally_scan <= 0.0:
		ally_scan = 0.25
		_pick_ally_foe()
	var fw: bool = Tamer.valid(ally_foe) and ally_foe.alive() and ally_foe.is_in_group("monsters")
	var to_f := Vector3.ZERO
	var df := 0.0
	var pp: Vector3 = player.global_position
	if fw:
		to_f = ally_foe.global_position - global_position
		to_f.y = 0.0
		df = to_f.length()
		home.y = ally_foe.global_position.y
	else:
		home.y = pp.y                                      # a flier keeps its height over the ground by the player
	var want := Vector3.ZERO
	var speed: float = spec.walk
	if atk_t >= 0.0:
		pass
	elif fw:
		state = "chase"
		var reach: float = float(spec.get("melee", spec.range)) + float(ally_foe.radius)
		if df <= reach and atk_cd <= 0.0 and stagger <= 0.0:
			atk_t = 0.0
			atk_hit = false
			atk_cd = 1.1 + rng.randf() * 0.5
			if clips.has("attack"):
				_anim("attack", float(spec.get("atk_speed", 1.0)), true)
			else:
				_bite()
			if spec.get("lunge", false):
				lunge = 0.25
		elif df > reach * 0.8:
			want = to_f.normalized()
			speed = spec.run
	else:
		state = "ally"
		var to_p := pp - global_position
		to_p.y = 0.0
		if to_p.length() > 3.0:
			want = to_p.normalized()
			speed = spec.run
	if atk_t >= 0.0:                                       # wind-up, strike at 45%, recover
		atk_t += dt
		if fw and df > 0.1:
			yaw = lerp_angle(yaw, atan2(to_f.x, to_f.z), 1.0 - exp(-dt * 8.0))
		if lunge > 0.0:
			lunge -= dt
			if fw:
				want = to_f.normalized() * 2.2
				speed = spec.run
		var dur := 0.9 if not spec.get("big", false) else 1.4
		if not atk_hit and atk_t > dur * 0.45:
			atk_hit = true
			if fw and df < (float(spec.get("melee", spec.range)) + float(ally_foe.radius)) * 1.3:
				var r: Array = Stats.roll(stats, ally_foe.stats, float(spec.mult), "blunt")
				var f: Node3D = ally_foe
				f.last_by = "ally"
				f.take_hit(r[0], r[1], global_position, "blunt", 3.5)
				if player.has_method("_snd"):
					player._snd("hit", -9.0, 1.15)
		if atk_t > dur:
			atk_t = -1.0
	_locomote(dt, want, speed)

# the player's enemies: the locked one first, else the nearest that is after the player, was hit by them or hit them in the last 10 s
func _pick_ally_foe() -> void:
	var now := Time.get_ticks_msec() * 0.001
	var best: Node3D = null
	var bd := 1e9
	for c in get_tree().get_nodes_in_group("monsters"):
		if c == self or not c.alive() or _spares(c) or c.global_position.distance_to(player.global_position) > Tamer.FIGHT_NEAR:
			continue
		var foe_of_player: bool = c == player.lock_target or c.state == "chase" or c.aggro \
			or (c == player.last_hit and now - float(player.last_hit_t) < 10.0) or (c == player.last_hurter and now - float(player.last_hurter_t) < 10.0)
		if not foe_of_player:
			continue
		var d: float = c.global_position.distance_to(global_position) - (100.0 if c == player.lock_target else 0.0)
		if d < bd:
			bd = d
			best = c
	ally_foe = best

# ---------- the partner (tamer.gd) ----------

# a wild monster the partner hit goes for it for FOE_SECS, then for whichever of the two is nearer
func _wild_foe(dt: float) -> Node3D:
	var pt = player.get("partner") if player else null
	if not Tamer.valid(pt) or not pt.alive():
		ally_hit = false
		return player
	if foe_t > 0.0:
		foe_t -= dt
		return pt
	if player == null:
		return pt
	return pt if global_position.distance_squared_to(pt.global_position) < global_position.distance_squared_to(player.global_position) else player

# an ambusher: the escort's client first (it falls back to the player once the client is down), the nearer of the two after the player hit it
func _prey_foe() -> Node3D:
	if not is_instance_valid(prey) or not prey.is_alive():
		prey = null
		return player
	if not prey_free or player == null:
		return prey
	return prey if global_position.distance_squared_to(prey.global_position) < global_position.distance_squared_to(player.global_position) else player

# this monster becomes the player's partner: calm, out of the group of enemies, its own level and stats; `d` is saved data (or {})
func become_partner(plr: Node3D, d: Dictionary) -> void:
	tamed = true
	player = plr
	if is_in_group("monsters"):
		remove_from_group("monsters")
	add_to_group("allies")
	if plr.get("lock_target") == self:                         # no longer a target
		plr.lock_target = null
	if plr.get("aim_mon") == self:
		plr.aim_mon = null
	collision_layer = 8                                       # the player and the enemies pass through it; it still stands on the world
	collision_mask = 1 | 4
	foe = null
	aggro = false
	ally_hit = false
	atk_t = -1.0
	stagger = 0.0
	burn_t = 0.0
	slow_t = 0.0
	blind_t = 0.0
	state = "follow"
	home = global_position
	var frac: float = stats.hp / maxf(stats.max_hp(), 1.0)       # the same share of its health once its stats are the level's own
	_set_level(int(d.get("level", int(stats.level))))
	stats.hp = frac * stats.max_hp()
	stats.xp = int(d.get("xp", 0))
	if d.has("hp"):
		stats.hp = clampf(float(d.hp), 1.0, stats.max_hp())
	(bar_fg.material_override as StandardMaterial3D).albedo_color = Color(0.3, 0.85, 0.4)
	if name_lbl == null:
		name_lbl = Label3D.new()
		name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		name_lbl.no_depth_test = true
		name_lbl.fixed_size = true
		name_lbl.pixel_size = 0.0009
		name_lbl.font_size = 40
		name_lbl.outline_size = 10
		name_lbl.outline_modulate = Color(0.03, 0.06, 0.04)
		name_lbl.render_priority = 15
		name_lbl.outline_render_priority = 14
		name_lbl.position.y = float(spec.h) + 0.72
		name_lbl.add_to_group("plate")
		add_child(name_lbl)
	_label()
	if float(d.get("faint", -1.0)) >= 0.0:
		_faint(false)
		faint_t = float(d.faint)

# the name and the bar of a partner stay together at every distance: the bar keeps its size on screen (bar_k is its world scale); the name sits just over it (or, with no bar, small, a little over the head)
func _label_pose(vcam: Camera3D, with_bar: bool, bar_k: float) -> void:
	if name_lbl == null or fainted:
		return
	var k := clampf(bar_k, 0.55, 1.6) if vcam else 1.0
	name_lbl.position.y = float(spec.h) + (0.35 + 0.27 * k if with_bar else 0.25)
	var fs := 34 if with_bar else 26
	if name_lbl.font_size != fs:
		name_lbl.font_size = fs

func _label() -> void:
	if name_lbl == null:
		return
	var s := "%s  Lv %d%s" % [Tamer.name_of(kind), int(stats.level), "  (fainted)" if fainted else ""]
	if s != lbl_sig:
		lbl_sig = s
		name_lbl.text = s
		name_lbl.modulate = Color(0.55, 0.95, 0.6) if not fainted else Color(0.6, 0.75, 0.62)
		name_lbl.position.y = float(spec.h) + 0.25 if not fainted else 0.6

# stats for a level: the kind's own, grown (tamer.gd)
func _set_level(lv: int) -> void:
	var before: float = stats.max_hp()
	var b: Dictionary = Tamer.base_stats(spec, lv)
	for k in b:
		stats.base[k] = b[k]
	stats.level = lv
	stats.hp += stats.max_hp() - before
	stats.hp = clampf(stats.hp, 0.0, stats.max_hp())

# the XP of a kill the player made (player.gd gain_xp): its level cannot pass the player's
func gain_pxp(n: int) -> void:
	if not tamed or fainted or player == null:
		return
	var cap: int = int(player.stats.level)
	if int(stats.level) >= cap:
		return
	stats.xp += n
	var ups := 0
	while int(stats.level) < cap and stats.xp >= stats.xp_next():
		stats.xp -= stats.xp_next()
		_set_level(int(stats.level) + 1)
		ups += 1
	if int(stats.level) >= cap:
		stats.xp = mini(stats.xp, stats.xp_next() - 1)
	if ups > 0:
		_label()
		FX.popup(get_parent(), global_position + Vector3.UP * (float(spec.h) + 0.9), "Lv %d!" % int(stats.level), Color(0.6, 1.0, 0.65), 1.3)
		FX.burst(get_parent(), global_position + Vector3.UP * float(spec.h) * 0.6, Color(0.6, 1.0, 0.65), 18, 3.0)
		if player.has_method("system"):
			player.system("%s grew to level %d" % [Tamer.name_of(kind), int(stats.level)])

func heal_frac(f: float) -> void:
	bar_t = 4.0
	var amount := minf(stats.max_hp() - stats.hp, round(stats.max_hp() * f))
	stats.hp += amount
	FX.popup(get_parent(), global_position + Vector3.UP * (float(spec.h) + 0.5), "+%d" % int(amount), Color(0.45, 1.0, 0.55), 1.1)

func on_attacked(m: Node3D) -> void:
	attacked_by = m
	attacked_t = Time.get_ticks_msec() * 0.001
	calm_t = 0.0

# out of HP: it lies in its death pose and gets up by itself after FAINT_SECS with 30% HP
func _faint(announce := true) -> void:
	fainted = true
	faint_t = 0.0
	stats.hp = 0.0
	foe = null
	cmd_foe = null
	cmd_t = 0.0
	heel_hold = false
	atk_t = -1.0
	_set_mark(null)
	bar.visible = false
	_anim("death", 1.0, true)
	_label()
	if announce:
		FX.popup(get_parent(), global_position + Vector3.UP * (float(spec.h) + 0.5), "Fainted", Color(0.8, 0.85, 0.8), 1.1)
		if player and player.has_method("system"):
			player.system("%s has fainted" % Tamer.name_of(kind))

func _faint_step(dt: float) -> void:
	faint_t += dt
	if spec.has("jelly"):
		pivot.scale = pivot.scale.lerp(Vector3(1.6, 0.12, 1.6), 1.0 - exp(-dt * 4.0))
		pivot.position.y = 0.0
	elif not clips.has("death"):
		model.rotation.z = lerpf(model.rotation.z, PI * 0.5, 1.0 - exp(-dt * 6.0))
	velocity.y = velocity.y - 19.0 * dt if not is_on_floor() or velocity.y > 0.0 else 0.0
	var damp := exp(-dt * (2.0 if not is_on_floor() else 7.0))
	velocity.x *= damp
	velocity.z *= damp
	move_and_slide()
	if faint_t >= Tamer.FAINT_SECS:
		get_up(Tamer.FAINT_HP)

func get_up(frac: float) -> void:
	if not fainted:
		return
	fainted = false
	faint_t = -1.0
	stats.hp = maxf(1.0, round(stats.max_hp() * frac))
	if spec.has("jelly"):
		pivot.scale = Vector3.ONE
	elif not clips.has("death"):
		model.rotation.z = 0.0
	_anim("idle", 1.0, true)
	calm_t = 0.0
	stuck_t = 0.0
	_label()
	FX.popup(get_parent(), global_position + Vector3.UP * (float(spec.h) + 0.5), "%s stands up" % Tamer.name_of(kind), Color(0.6, 1.0, 0.65), 1.0)
	FX.burst(get_parent(), global_position + Vector3.UP * float(spec.h) * 0.5, Color(0.6, 1.0, 0.65), 12, 2.5)

# Command: go for this one (the +30% and the marker last 6 s), or heel
func order_attack(t: Node3D) -> void:
	cmd_foe = t
	cmd_t = 6.0
	heel_hold = false
	foe = t
	_set_mark(t)

func order_heel() -> void:
	cmd_foe = null
	cmd_t = 0.0
	foe = null
	heel_hold = true
	heel_hits = int(player.play.hits)
	atk_t = -1.0
	_set_mark(null)

# a small golden whistle badge over the target, bobbing
func _set_mark(t: Node3D) -> void:
	if mark != null and is_instance_valid(mark):
		mark.queue_free()
	mark = null
	if t == null or not is_instance_valid(t):
		return
	var s := Sprite3D.new()
	s.texture = Icons.tex("command")
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.no_depth_test = true
	s.render_priority = 12
	s.modulate = Color(1.0, 0.78, 0.3)
	s.pixel_size = 0.006
	s.position.y = float(t.spec.h) + 1.0
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.add_child(s)
	mark = s
	var tw := s.create_tween().set_loops()
	tw.tween_property(s, "position:y", float(t.spec.h) + 1.2, 0.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(s, "position:y", float(t.spec.h) + 1.0, 0.5).set_trans(Tween.TRANS_SINE)

# brought back to the player: behind and beside, on ground that can be stood on, never in a wall
func warp_to_player(puff := true) -> void:
	if player == null:
		return
	var at := Tamer.spot_near(player, 0)
	if puff:
		FX.burst(get_parent(), global_position + Vector3.UP * 0.4, Color(0.75, 0.9, 0.8), 10, 2.0)
	global_position = at
	velocity = Vector3.ZERO
	stuck_t = 0.0
	foe = null
	moving = false
	last_p = at
	slot_yaw = float(player.yaw)
	yaw = float(player.yaw) + PI
	rotation.y = yaw
	if puff:
		FX.burst(get_parent(), at + Vector3.UP * 0.4, Color(0.75, 0.9, 0.8), 12, 2.5)
		FX.ring(get_parent(), at, Color(0.7, 0.95, 0.75), 1.3, 0.3)

# a partner let go (another was tamed): it turns away, walks off and fades
var leave_t := 0.0
var leave_puffed := false
const LEAVE_WALK := 2.5
const LEAVE_SHRINK := 0.3
func walk_off() -> void:
	leaving = true
	if is_in_group("allies"):
		remove_from_group("allies")
	foe = null
	cmd_foe = null
	_set_mark(null)
	atk_t = -1.0
	if name_lbl:
		name_lbl.visible = false
	var away := Vector3.ZERO
	if player:
		away = global_position - player.global_position
		away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(1, 0, 0)
	target = away.normalized()
	if fainted:                                              # let go while down: it gets up first
		fainted = false
		stats.hp = 1.0

func _leave_step(dt: float) -> void:
	leave_t += dt
	_locomote(dt, target, float(spec.walk))
	# (GeometryInstance3D.transparency does nothing in the Compatibility renderer: it walks off, then shrinks into a puff)
	if leave_t > LEAVE_WALK:
		var k := clampf(1.0 - (leave_t - LEAVE_WALK) / LEAVE_SHRINK, 0.0, 1.0)
		scale = Vector3.ONE * maxf(k, 0.02)
		if not leave_puffed:
			leave_puffed = true
			FX.burst(get_parent(), global_position + Vector3.UP * 0.5, Color(0.75, 0.9, 0.8), 10, 2.2)
			FX.ring(get_parent(), global_position, Color(0.7, 0.95, 0.75), 1.0, 0.3)
		if k <= 0.02:
			queue_free()

# every physics step of the partner (the timers, burn and chill ran before this)
func _ally_step(dt: float) -> void:
	if leaving:
		_leave_step(dt)
		return
	if player == null or not is_instance_valid(player):
		_locomote(dt, Vector3.ZERO, 0.0)
		return
	var pp: Vector3 = player.global_position
	var to_pl := pp - global_position
	to_pl.y = 0.0
	var dpl := to_pl.length()
	calm_t += dt
	if calm_t > 3.0 and stats.hp < stats.max_hp():                  # out of combat: full again in about 40 s
		stats.hp = minf(stats.max_hp(), stats.hp + stats.max_hp() / 40.0 * dt)
	if dpl > Tamer.FAR or global_position.y < World.SEA_Y - 1.2 or global_position.y < pp.y - 25.0 or stuck_t >= 3.0:
		warp_to_player(true)
		return
	foe_tick -= dt
	if foe_tick <= 0.0:
		foe_tick = 0.25
		_choose_foe(dpl)
	if cmd_t > 0.0:
		cmd_t -= dt
		if cmd_t <= 0.0:
			_set_mark(null)
	var want := Vector3.ZERO
	var speed: float = spec.walk
	var fw: bool = Tamer.valid(foe) and foe.alive()
	var to_f := Vector3.ZERO
	var df := 0.0
	if fw:
		to_f = foe.global_position - global_position
		to_f.y = 0.0
		df = to_f.length()
		calm_t = 0.0
		home.y = foe.global_position.y
	else:
		home.y = pp.y                                              # a flier keeps its height over the ground by the player
	if atk_t >= 0.0:
		pass
	elif fw:
		state = "chase"
		var reach: float = float(spec.get("melee", spec.range)) + float(foe.radius)
		if df <= reach and atk_cd <= 0.0 and stagger <= 0.0:
			atk_t = 0.0
			atk_hit = false
			atk_cd = 1.1 + rng.randf() * 0.5
			if clips.has("attack"):
				_anim("attack", float(spec.get("atk_speed", 1.0)), true)
			else:
				_bite()
			if spec.get("lunge", false):
				lunge = 0.25
		elif df > reach * 0.8:
			want = to_f.normalized()
			speed = spec.run
	else:
		state = "heel" if heel_hold else "follow"
		slot_yaw = lerp_angle(slot_yaw, float(player.yaw), 1.0 - exp(-dt * 1.5))
		var fwd := Basis(Vector3.UP, slot_yaw) * Vector3.FORWARD
		var right := Basis(Vector3.UP, slot_yaw) * Vector3.RIGHT
		var side: float = Tamer.FOLLOW_SIDE + maxf(radius - 0.5, 0.0) * 1.5      # wide kinds stand further out
		var hv := Vector3(player.velocity.x, 0.0, player.velocity.z)
		var slot := pp + hv * Tamer.FOLLOW_LEAD + right * side + fwd * Tamer.FOLLOW_AHEAD     # where you will be, so it runs beside you in view
		var ts := slot - global_position
		ts.y = 0.0
		var ds := ts.length()
		var pf := Basis(Vector3.UP, float(player.yaw)) * Vector3.FORWARD
		var in_front: bool = dpl < 5.0 and pf.dot(-to_pl) > 0.93       # ahead of the player is the middle of the screen
		if moving:
			if ds < 0.45 and not in_front and dpl > 1.0:
				moving = false
		elif ds > 1.7 or dpl > 4.5 or in_front or dpl < 1.0:
			moving = true
		if moving:
			want = ts.normalized() if ds > 0.05 else Vector3.ZERO
			speed = clampf(ds * 3.0, float(spec.walk) * 0.8, maxf(float(spec.run), minf(float(player.hspeed()) * 1.15, 7.4)))   # keeps up with a run, may lag in a sprint
		elif atk_t < 0.0:
			yaw = lerp_angle(yaw, float(player.yaw) + PI, 1.0 - exp(-dt * 3.0))
	if atk_t >= 0.0:                                                # attacking: wind-up, strike at 45%, recover
		atk_t += dt
		if fw and df > 0.1:
			yaw = lerp_angle(yaw, atan2(to_f.x, to_f.z), 1.0 - exp(-dt * 8.0))
		if lunge > 0.0:
			lunge -= dt
			if fw:
				want = to_f.normalized() * 2.2
				speed = spec.run
		var dur := 0.9 if not spec.get("big", false) else 1.4
		if not atk_hit and atk_t > dur * 0.45:
			atk_hit = true
			if fw and df < (float(spec.get("melee", spec.range)) + float(foe.radius)) * 1.3:
				_ally_strike()
		if atk_t > dur:
			atk_t = -1.0
	var moved := (global_position - last_p).length()
	last_p = global_position
	if want.length() > 0.1 and dpl > 4.0 and stagger <= 0.0 and atk_t < 0.0 and moved < speed * dt * 0.15:
		stuck_t += dt                                               # trying to get to you and going nowhere
	else:
		stuck_t = maxf(stuck_t - dt * 2.0, 0.0)
	_locomote(dt, want, speed)

# Brann (yield without pay) is never fought by the partner; the wanted leaders are
func _spares(c) -> bool:
	return bool(c.spec.get("yield", false)) and not bool(c.spec.get("yield_pays", false))

# what to fight: what Command named, else what the player hit or what hit the player or it (within 14 m of the player), kept until it dies
# or the player is more than 18 m away
func _choose_foe(dpl: float) -> void:
	if Tamer.valid(cmd_foe) and cmd_foe.alive() and dpl <= Tamer.FAR and not _spares(cmd_foe):
		foe = cmd_foe
		return
	if cmd_foe != null:
		cmd_foe = null
		_set_mark(null)
	if heel_hold:
		if int(player.play.hits) > heel_hits:
			heel_hold = false
		else:
			foe = null
			return
	if Tamer.valid(foe) and foe.alive() and dpl <= Tamer.FIGHT_FAR:
		return
	foe = null
	if dpl > Tamer.FIGHT_NEAR:
		return
	var now := Time.get_ticks_msec() * 0.001
	var bt := -1.0
	var ppos: Vector3 = player.global_position
	for e in [[player.last_hit, player.last_hit_t], [player.last_hurter, player.last_hurter_t], [attacked_by, attacked_t]]:
		var c = e[0]
		if Tamer.valid(c) and c.alive() and not c.tamed and not c.ally_t > 0.0 and not _spares(c) and now - float(e[1]) < 10.0 and float(e[1]) > bt and c.global_position.distance_to(ppos) <= Tamer.FIGHT_NEAR:
			foe = c
			bt = float(e[1])

# the blow of the partner lands on its foe
func _ally_strike() -> void:
	var k := Tamer.PARTNER_DMG
	if cmd_t > 0.0:
		k *= 1.3
	if player.stats.has_passive("pack_leader"):
		k *= 1.2
	var r: Array = Stats.roll(stats, foe.stats, float(spec.mult) * k, "blunt")
	var f: Node3D = foe
	f.last_by = "partner"
	f.take_hit(r[0], r[1], global_position, "blunt", 3.5)
	if is_instance_valid(f) and f.alive():
		f.ally_hit = true
		f.foe_t = FOE_SECS
	if player.has_method("_snd"):
		player._snd("hit", -9.0, 1.15)

# the skeleton's mesh with colours in its vertices: warm bone, darker where two bones share a vertex (the joints: neck, shoulders, elbows,
# hips, knees: the skin weights say where), darker still in the eye sockets and under the cheekbones. One shared mesh for all skeletons.
static var bone_mesh: ArrayMesh = null
static func _bone_mesh(src: Mesh) -> Mesh:
	if bone_mesh != null:
		return bone_mesh
	var arr: Array = src.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var w = arr[Mesh.ARRAY_WEIGHTS]
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var top := src.get_aabb().end.y
	var bot := src.get_aabb().position.y
	var cols := PackedColorArray()
	cols.resize(v.size())
	var per: int = (w as PackedFloat32Array).size() / maxi(v.size(), 1) if w != null else 0
	var bone := Color("e3d3b0")
	var joint := Color(0.33, 0.25, 0.19)
	var socket := Color(0.07, 0.05, 0.05)
	for i in v.size():
		var mx := 1.0
		if per > 0:
			mx = 0.0
			for k in per:
				mx = maxf(mx, (w as PackedFloat32Array)[i * per + k])
		var c := bone.lerp(joint, clampf((1.0 - mx) * 3.2, 0.0, 1.0))
		c = c.darkened(clampf(0.22 - nrm[i].y * 0.4, 0.0, 0.5))     # painted light and shade: undersides dark, tops pale
		for eye in [Vector3(-0.3, 4.58, 0.62), Vector3(0.3, 4.58, 0.62), Vector3(0.0, 4.22, 0.64)]:   # the sockets and the nose, in the head's own space
			var r: float = 0.22 if eye.y > 4.4 else 0.1
			c = c.lerp(socket, smoothstep(r, r * 0.45, v[i].distance_to(eye)))
		if v[i].z > 0.2 and v[i].y > 3.84 and v[i].y < 3.94 and absf(v[i].x) < 0.45:               # the gap between jaw and cheek
			c = c.lerp(socket, 0.85)
		cols[i] = Color(c.r, c.g, c.b, 0.0)
	arr[Mesh.ARRAY_COLOR] = cols
	var nm := ArrayMesh.new()
	nm.add_surface_from_arrays(src.surface_get_primitive_type(0), arr)
	bone_mesh = nm
	return nm
