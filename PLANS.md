# PLANS: milestones

The roadmap as milestones with acceptance criteria. The game's design (classes, ranks, quests, economy, magic, world, art, tech) is in **DESIGN.md**: read only the section a milestone names. The current state is in **STATUS.md**. Code comments that cite `PLANS.md "<Section>"` mean that section of DESIGN.md.

**Rules:** a milestone is marked done only after its tests pass and Opus QA returns APPROVED (see CLAUDE.md "Milestone workflow"). Keep each milestone small enough for one builder brief (one session). Add follow-ups to "Backlog", not to a finished milestone.

## Roadmap

| Phase | Goal | State |
|---|---|---|
| 0 | Foundation: movement, cel look, water, HUD, web build | done |
| 1 | Combat core: stats, combos, lock-on, dodge, block, slime/wolf/goblin, XP | done 2026-12-09 |
| 2 | Classes and gear: Wanderer, guild registration, class tree, arts, Tamer, bag, equipment, armour on the body | done 2026-12-17 |
| 3 | Money, shops and town: shops, smith upgrades, church, interiors | done 2026-12-17 |
| **4** | **Guild and quests** (milestones below) | **in progress** |
| **4X** | **Map expansion** (owner 2026-12-18: "map too small ... more things to do/fight"; right after Phase 4, before magic): a bigger Meadowlands, more areas, camps and monsters, no streaming yet | |
| 5 | Magic and skills: full trees, elements, resistances, hotbar, status effects, magic shop, tier-2 exams, subclasses | |
| 6 | Region maps (owner 2026-12-18, Ragnarok Online style): the map system (map changes at road exits with a loading screen; the save keeps the map; partner and later party and mounts come along; a world map of regions), then more maps of the Meadowlands: Brookhaven, the Hill Giant's area; roaming packs, day/night | |
| 7 | Mounts | |
| 8 | Party | |
| 9+ | More world: regions 2-6 as maps of their own (several maps per region, not one per town), dungeons, bosses, story, tier-3, hidden classes | |
| last | Visual polish (last, after content): see "Visual polish" below | |

Full phase contents: DESIGN.md "Roadmap: full contents of each phase".

**Content first** (owner 2026-12-18): visual polish items are collected in the last phase and not done in between, unless something is broken.

### Visual polish (last phase, not planned yet)

- The round blob shadow that follows the player (owner dislikes it): replace with a real or softer contact shadow, or remove it.
- Plants and flowers drawn as yellow rectangles become real plant models or cards.
- Giant rats use the wolf model scaled down (M4.3a placeholder).
- The cave mouth (a stone gatehouse block, not a natural opening) and the flat blue crystal slabs in the chamber.
- Anything else that looks placeholder.

## Phase 4: Guild and quests

Design: DESIGN.md "Quests", "Adventurer ranks (F, E, D, C, B, A, S)", "Classes" (promotion).

### M4.1 Quest engine: done 2026-12-17, approved

Files: `quests.gd` (data, rules), `questview.gd` (J window), player.gd, hud.gd, savegame.gd, monster.gd, loot.gd, guild.gd, interior.gd.

Acceptance criteria:
- Quests are data; objectives kill (monster kind), collect (item), talk (NPC), reach (place); rewards gold, XP, guild points, items, each paid exactly once.
- HUD tracker top left (up to 3 quests); `hud.quest_target` drives the map marker; J opens the log (Active with Track/Abandon, Done), with the same modal rules as the other windows.
- Saves and old saves load (version stays 8).
- Tests: questtest 0 fail; quick regression set 0 fail; questshots readable at 1280x720 and 1920x1080 with no overlap with the minimap, target frame or message feed.

QA 2026-12-17: fixed the questtest timer flake and a 4th tracked quest hidden from the tracker (now refused with a message). Not verified: the tracker in the real game (nothing gives quests until M4.2), so M4.2 QA checks it.

### M4.2 Guild board and first F-rank jobs: done 2026-12-18, approved

Depends on M4.1. Files: guild.gd (board at line ~77, receptionist `talk()`), quests.gd, questview.gd, items.gd, level.gd or outskirts.gd (herb spots).

Requirements:
- The quest board in the guild hall opens a board window (style of shopview/churchview) listing the quests of your rank and one above (warning on the higher one). Unregistered players are sent to the receptionist.
- The receptionist turns in finished quests (calls `Quests.complete`), with the system message and a sound.
- First jobs from DESIGN "Quests" opening chapter 3 to 5: herb gathering (5 healing herbs at the meadow's edge: herb pickups in the world that respawn), slime extermination (5 slimes near the farm fields), delivery (take potions to the farmer: a talk objective plus a turn-in item).
- Remove the step-1 test quests or turn them into these.
- Message feed: one "Quest updated" box per kill or pickup stacks with no cap; merge updates for the same quest (or cap the feed) so a fast hunt does not cover the screen.
- Guild points show on the guild card.

Acceptance criteria:
- A new character can register, take each job at the board, finish it in the world and turn it in for the stated reward, with real key input in a test.
- Herb spots are visible, reachable, not inside rocks or floating (QA checks screenshots), and respawn.
- No new frame-time cost in town above noise (perf check before and after).
- questtest and guildtest extended; quick regression set 0 fail.

Plan (Opus, 2026-12-17). Size: Milestone (new window, new world objects, an outdoor NPC, quest rules).
- **Quests (quests.gd):** replace the 3 test quests. Keep the ids `herbs` and `slime_farm` (old saves keep them); drop `first_steps` (sanitize already drops unknown ids). The chapter in order, each one's `prereq` the one before:
  1. `herbs` "Healing Herbs" F, repeatable: collect 5 `healing_herb`, turn_in; 40 g, 40 XP, 5 pts.
  2. `slime_farm` "Slimes in the Fields" F, prereq herbs: kill 5 slime (camp at world.gd CAMPS (56,153)); 60 g, 80 XP, 10 pts, 2 potion_hp.
  3. `delivery` "A Delivery for the Farm" F, prereq slime_farm: new objective type `deliver` {item potion_hp, n 3, npc "farmer"}: talking to the farmer with 3 potions in the bag takes them and marks it done; without them the farmer says what is missing and nothing is taken. 120 g (more than the potions cost at Aldwick Goods), 60 XP, 10 pts. obj_text "Bring 3 Healing potions to the farmer". Recipe part of DESIGN step 5: not in this milestone (no crafting yet).
  - Rank rule in `can_accept`: a quest more than one rank above the player's guild rank is refused; exactly one above is allowed (the board warns). Unregistered: refused ("Register at the guild first").
- **Board window (new `boardview.gd`, opened from hud.gd like shop/church):** the 3D board in guild.gd (line ~77, now "QUESTS (soon)") becomes "QUEST BOARD" and is used with the talk key when near (same `_near`-style check as the receptionist). Lists quests of rank F and E whose prereq is done and that are not active (non-repeatable done ones hidden); each row: title, rank, giver, desc, objectives, reward, Accept button (one-above rank: a red warning line). Active ones show "Taken". Unregistered: the window says "Register with the receptionist first" and lists nothing. Modal rules as CLAUDE.md (freeze, free mouse, Esc / talk key close, never over another window).
- **Turn-in (guild.gd `talk()`):** when registered and any active quest is ready, the receptionist pays each ready one through `Quests.complete` (or says why not, e.g. bag full) with a sound (sfx, e.g. the shop's coin sound) and her line, then shows the card as now. The welcome line no longer says "Quests open up once ..." but points at the board.
- **Herb spots (outskirts.gd or a small new script):** about 8 herb plants at the meadow's edge near World.BASE/the west fields (out of keep_clear rects, on World.height, not in rocks or water), each a small green plant mesh with no light, picked with the interact key (offer text like loot.gd line 226), gives 1 healing_herb (+ quest_item), hides and regrows after 60 s (not saved: all regrow on load). Shared mesh/material; nothing per-frame when far.
- **Farmer (outdoors):** a Standee ("folk_farmer", title "the farmer") by the farmhouse at about (-5, 104) (outskirts.gd _farms), with 2-3 lines; the talk key near him calls `player.quest_talk("farmer")` and the deliver check, like interior.gd `_talk`. No walking path.
- **Feed (hud.gd `_feed`, line ~1267):** a "Quest updated: <title> (n/m)" message replaces the text of a box already showing for the same quest and resets its timer; the feed shows at most 5 boxes (oldest go first).
- **Guild card:** already shows guild points (guild.gd `_card`); keep it and check it updates after a turn-in.
- Tests: questtest (deliver objective, prereq chain, rank rule, feed merge), guildtest (board opens, unregistered refusal, accept, turn-in pays once, card points); a new chapter run in one test with real key input (register, board, herbs, slimes, buy potions, farmer, turn-ins). Shots: `questshots.gd` extended (board window, herb spots near and far, the farmer, feed during a hunt) at 1280x720 and 1920x1080.
- Regression risks: guild talk flow (registration, class upgrade) unchanged; modal rules with the new window; old saves with `first_steps` load; loot interact key and herb interact must not fight (nearest wins); scatter count unchanged; feed changes must keep non-quest messages as they are.
- Not verifiable here: the tracker during real play beyond the test run (QA plays it in the running game).

QA 2026-12-18: approved first pass (all 19 suites pass; shots read). Web build smoke-checked in M4.3a QA (loads, old save, town renders); a full hand play of the chapter in the browser is still not done. Minor issues recorded in STATUS "Known bugs".

### M4.3 Opening chapter end and the E-rank exam

Depends on M4.2. Rat cellar or bat cave (a small cave with bats and giant rats), goblin scouts (3 goblins near the road), the goblin den reveal and the E-rank exam (clear the den with an examiner watching). Points to qualify per DESIGN "Adventurer ranks". QA also plays the M4.2 chapter by hand in the web build (tracker, herb glow, board, farmer).

Split (Opus, 2026-12-18): **M4.3a** the bat cave and the goblin scouts (chapter steps 6-7, ending with the den reveal); **M4.3b** the goblin den, the examiner and the E-rank exam. Guild points of the whole chapter add up to exactly 100 (E): herbs 5, slimes 10, delivery 10, cave 30, scouts 45 (herbs repeatable as a buffer).

#### M4.3a Bat cave and goblin scouts: done 2026-12-18, approved

Files: quests.gd (DEFS), outskirts.gd `_cave()` (line ~287, the boarded "CLOSED" mouth at World.CAVE (187,-26) in the cliff), world.gd (CAMPS), monster.gd (KINDS: a new "rat"), main.gd `_fill_camp` (spawn height), guild.gd `_turn_in` (the reveal line).

Requirements:
- **The cave opens** once `cave_rats` is accepted or done (derived from quest state: no new save key; boarded and "CLOSED" before). Behind the mouth, one rock chamber about 20 x 20 m with walls and a roof, dim, at most 2 lights (Compatibility redraws every lit object), merged static geometry. Reachable on foot; the player cannot fall out or climb onto the roof from inside; camera does not end up outside the rock (clamp or a cave-only camera distance if needed).
- **Giant rat:** a new monster kind "rat" (lv 2, small, bites like the wolf, weak to fire). Model: the wolf model scaled small (about 0.55) and recoloured brown-grey, using the M4.2 Trot/Gallop clips and the measured walk_v/run_v scaled by the size; add it to PLANS "Visual polish" as a placeholder look. Camps inside the cave: 4 rats and 3 bats, spawned on the cave floor (not World.height if the floor differs) and respawning like other camps (never in sight).
- **Quests** (rank F, prereq chain continues after `delivery`):
  - `cave_rats` "Squeaks in the Cave": defeat 4 Rats and 3 Bats; 80 G, 120 XP, 30 points; giver "Aldwick watch"; mark at the cave.
  - `goblin_scouts` "Goblin Scouts": defeat 3 goblin scouts near the east road; 100 G, 150 XP, 45 points; mark at their camp. Scouts are a new camp of 3 goblins (kind "goblin_scout": the goblin spec, lv 4, a different tint) on the road between the town's east side and the ruins, at least 35 m from the town wall and from other camps. Only scouts count (not the ruins goblins).
  - Turning in `goblin_scouts`: the receptionist adds the reveal line (the scouts carried a crude map: a goblin den in the hills; the guild will set an exam) and the system feed says "New place: Goblin Den" (the den itself is M4.3b; until then the map shows nothing new).
- Keep: the M4.2 chain, the board's rank rule, existing camps and their counts.

Acceptance criteria:
- With real key input in a test (extend chaptertest or a new chapter2test): from a save with `delivery` done, take `cave_rats` at the board, walk through the opened mouth, kill 4 rats and 3 bats, turn in; take `goblin_scouts`, kill 3 scouts, turn in; guild points end at 100 from a fresh chapter run, reveal line shown.
- Before `cave_rats` is taken the mouth is closed (collider and "CLOSED" sign); after, open, and stays open after reload.
- Shots at 1280x720 and 1920x1080: the open mouth from outside, the chamber with rats and bats, a rat close up, the scouts' camp on the road. Nothing floats, clips through rock, or is pitch black.
- Perf: town draw calls unchanged; at the cave mouth, frame time and draw calls before/after within noise plus the new monsters.
- questtest, guildtest extended; quick set 0 fail.

#### M4.3b Goblin den and the E-rank exam: done 2026-12-18, approved

Plan (Opus, 2026-12-18). Size: Milestone (a new place, two monster kinds, an NPC that follows the player, a quest rule, rank promotion).

Files: world.gd (DEN, CAMPS, maybe a small terrain bump), outskirts.gd (a new `_den()` like `_ruins()`), monster.gd (KINDS `den_goblin`, `goblin_chief`), main.gd (camp gating, the examiner), quests.gd (`exam_e`, `min_points`, a `rank_up` reward), boardview.gd (points passed to the board, exam row), guild.gd (`_turn_in` promotion line), mapdraw.gd/hud.gd (Goblin Den place after the reveal), a new `examiner.gd` (or examiner code in a small script; Standee-based).

Requirements:
- **The den** at World.DEN, in the north-east hills (start from about (118, -104); pick a spot that is open ground, not in the forest or water, at least 40 m from every other camp, the ruins and the cave, reachable on foot from the ruins road; a gentle hill bump in world.gd height is fine if it changes nothing else). A palisade ring (radius about 14 m, sharpened log posts, one gate gap facing the ruins road), 3 hide tents, a campfire (emissive, no light), crates/bones; merged static geometry like `_ruins()`, keep_clear rect, a `map_circles` hill if a bump is added. Built always (cheap static scenery); nothing floats or sinks on the slope.
- **Monsters:** `den_goblin` (goblin spec, lv 5, a third tint) and `goblin_chief` (goblin model about 1.5x, lv 7, `big: true` so the HUD shows "(boss)" and the Tamer cannot tame it, about 4x a goblin's HP, slower heavier blows, xp ~120, money ~40). Den camps: 5 den_goblin + 1 chief (chief near the biggest tent). They fill only once `goblin_scouts` is done (derived from quests like the cave; no new save key). The cave gating in main.gd `_fill_camp` currently means "4th value = cave": make the gate explicit (e.g. a gate key per camp) without changing the cave's behaviour.
- **Quest `exam_e` "E-rank Exam: The Goblin Den"** (giver "The guild", rank "F", prereq `goblin_scouts`, not repeatable, new field `min_points: 100`, `exam: "E"`, mark at the den). Objectives: talk to the examiner; defeat 5 den goblins; defeat the goblin chief. Reward: 150 G, 200 XP, 20 points, `rank_up: "E"`. `can_accept` and `board` take the player's points: below `min_points` the board does not list it (and accept refuses with "You need 100 guild points for the exam."). The board shows it as a rank-up exam (a gold "Rank-up exam" line instead of the one-above warning).
- **The examiner** (Standee, a folk model not used by a nearby NPC, title "the examiner"): appears while `exam_e` is active, waiting at the den gate; talking to her completes the talk objective and starts the watch ("Show me what you can do. I'll stay out of your way."). Then she follows the player inside and around the den (stays about 6-9 m away, at World.height, never inside the palisade posts or a tent, walks or jogs with the character's clips, stops at the den area's edge, about 30 m from the den centre). Monsters ignore her and she cannot be hit or targeted. Comments in her speech bubble and the system feed, once each: first den kill, the chief engaged, the player under 30% HP, the chief down ("That's the exam. Report to the guild."). No failure state: dying only sends the player to respawn; kills already counted stay. She leaves when the quest is no longer active.
- **Promotion:** turning in `exam_e` at the receptionist sets `player.guild.rank` to "E", her line congratulates the player on rank E, the feed says "Rank up: E", and the card shows "Rank: E Apprentice". Rank is in the guild dict already: no save format change; it stays after save and reload. E unlocks the one-above rule for D quests (none exist yet). The HUD badge stays M4.4.
- **Map:** after `goblin_scouts` is done the map and minimap show a "Goblin Den" place (badge and label); before, nothing. The exam's mark points at the den.
- Keep: the M4.2/M4.3a chain and points (100 at the end of scouts), the cave gate, existing camps and counts, the board's rank rule for other quests, guild registration and class upgrade talk.

Acceptance criteria:
- With real key input in a test (new `chapter3test`, or extend chapter2test): from a save with `goblin_scouts` done and 100 points, the board lists the exam; take it, walk to the den, talk to the examiner, kill 5 den goblins and the chief (test helpers may deal the damage, as earlier chapter tests do), turn in: rank E, card text shows E, feed shows "Rank up: E"; save and load keep E. With 95 points the board does not list it.
- Before `goblin_scouts` is done: no den monsters, no map place; after: both. The examiner exists only while the exam is active, and follows the player within the den area (positions checked in the test).
- questtest: `min_points` rule, `rank_up` reward, board with points. guildtest: turn-in promotion line and card.
- Shots at 1280x720 and 1920x1080 (`denshots.gd`): the den from the gate, the inside with goblins, the chief close up with the "(boss)" frame, the examiner following, the map with "Goblin Den", the board with the exam row, the card showing E. Nothing floats, sinks, or clips through the palisade.
- Perf: town draw calls unchanged (perf.gd); at the den, frame time and draw calls before/after within noise plus the new monsters and scenery; scatter MultiMesh count unchanged or lower.
- questtest, guildtest, chapter2test pass; `--quick` 0 fail.

Regression risks and edge cases: camp gating refactor (the cave camps must still fill only while open); `can_accept`/`board` signature change (every caller: boardview.gd, quests.gd accept, tests); old saves (no `exam_e`, rank F) load; a player who drops the exam mid-way (examiner leaves, den keeps its goblins); the chief's size against the camp spawn radius and the palisade; the Tamer partner attacking den goblins (fine) but never the examiner; the examiner's follow on slopes and while the player sprints or rolls; the receptionist's turn-in when the exam and another job are ready together.

Not verifiable here: a full hand play of the chapter in the web build (QA does it at M4.3b QA if time allows).

QA 2026-12-18: revisions once (feed over the turn-in text, cone fire, floating skulls), then approved; all suites pass. Not done: a hand play in the web build.

### M4.4 Ranks in the game

Rank badge in the HUD and status window; rank gates on class promotion (D for tier 2, B for tier 3; `classes.gd` ADVANCED_REQ / MASTER_REQ); exam quests for promotion; NPC reactions to rank (tavern bully at F).

Split (Opus, 2026-12-18): M4.4a rank in the UI, promotion gates and the class trial; M4.4b the tavern bully (planned in its own session).

#### M4.4a Rank badge, promotion gates and the class trial: done 2026-12-18, approved

Plan (Opus, 2026-12-18). Size: Milestone (a promotion rule change, new quest rules, HUD, NPC lines across several files).

Files: classes.gd (ADVANCED_REQ / MASTER_REQ get `rank` and `trial`; one helper for the first unmet requirement), guild.gd (talk() "ready" lines, `_upgrades()` requirement rows), quests.gd (`trial_adv`; `min_rank`, `min_class_level`, `tier` in `can_accept`/`board`), boardview.gd (pass the new context, "Class trial" line), hud.gd (`_draw_frame` badge, `_update_status` rank line), standee.gd (rank-dependent lines), interior.gd and shops.gd (line sets by rank).

Requirements:
- **HUD badge:** registered players get a small rank badge on the player frame (gold-rimmed shield or disc with the letter; colour per rank: F grey-brown, E green, D blue, C purple, B silver, A gold, S red-gold), placed so it overlaps neither the stat-points badge, the name, the level text nor the partner frame. Unregistered: no badge. Drawn in the existing `_draw_frame` canvas pass (no new nodes per frame).
- **Status window:** the rank line reads "Rank E Apprentice    Guild points 120 / 400 to D" (points to qualify from DESIGN "Adventurer ranks"; at S no "to" part; unregistered keeps today's line).
- **Promotion gates:** tier 1 -> 2 needs class level 20, guild rank D or higher and the class trial `trial_adv` done; tier 2 -> 3 needs class level 40 and rank B (its master trial comes with later content: no quest now). Data in classes.gd (`ADVANCED_REQ := {"level": 20, "rank": "D", "trial": "trial_adv"}`, `MASTER_REQ := {"level": 40, "rank": "B"}`); one helper returns "" or the first unmet requirement as a sentence. Classes already promoted in old saves stay.
- **Upgrade window:** lists each requirement with a tick or a cross (class level, rank, trial); the "Become ..." buttons only when all are met. The receptionist's "high enough for an upgrade" lines (talk() and after a turn-in) only when all are met; when only the class level is met she says what is missing ("...but an upgrade needs rank D." / "...first pass the class trial on the board.").
- **Class trial `trial_adv` "Class Trial: Proof of Strength"** (giver "The guild", rank "D", not repeatable; new fields `min_rank: "D"` (hard: below it the board hides it and accept refuses "The trial is for rank D adventurers."), `min_class_level: 20`, `tier: 1` (current class must be tier 1, else hidden/refused)). Objective: defeat the yeti in the southern meadow (kind `yeti`, n 1; mark at its camp (-60,168)). Reward: 300 G, 400 XP, 30 points, no rank_up. The board shows a gold "Class trial: pass it to unlock your class upgrade." line (like the exam line). The turn-in line says the upgrade is now open.
- **NPC reactions to rank:** a Standee `lines` may be a Dictionary keyed by rank letter with a "default" entry (an Array works as today); `talk()` picks the player's rank set (unregistered = "default"). Rank sets (F, E, default at least) for: the guild-hall table adventurers and the ranger, the inn drinker and inn table patrons, and the Aldwick Goods keeper. Short lines that tease an F ("Another fresh Novice? Mind the slimes.") and respect an E. Keepers reading `Shops.SHOPS.*.lines` get an optional `rank_lines` dict read the same way.
- Keep: the E exam and chapter chain, the one-above rule for other quests, rank_up, card text, registration, the upgrade flow once requirements are met, every Standee with Array lines.

Acceptance criteria:
- classtest (extend): rank F + class level 20 -> refused with the rank reason, no "Become" button; rank D + level 20 + trial not done -> refused with the trial reason; all three -> promotion as today. Tier 2 -> 3 refused below B, allowed at B and level 40.
- questtest (extend): `min_rank`, `min_class_level`, `tier` in `can_accept` and `board` (each refusal reason; hidden on the board); `trial_adv` accept, yeti kill, turn-in opens the upgrade.
- guildtest (extend): receptionist lines for "level met, rank missing" and "all met"; upgrade window rows with ticks/crosses (node names checkable).
- npctest or interiortest (extend): a dict-lines Standee speaks the F set at rank F and the E set at rank E; an Array-lines Standee unchanged.
- hudtest (extend): badge drawn only when registered (a testable flag or rect), status text contains "Rank E Apprentice" and "/ 400 to D".
- Shots (`rankshots.gd`) at 1280x720 and 1920x1080: the player frame with the badge at F and at E (with and without the stat-points badge, and with the Tamer partner frame), the status window, the upgrade window blocked and ready, the board with the trial row, an NPC bubble at F. No overlap or clipping.
- Perf: HUD frame cost unchanged within noise (perfprobe in town).
- classtest, questtest, guildtest, hudtest, interiortest pass; `--quick` 0 fail.

Regression risks and edge cases: `can_accept`/`board` signature growth (every caller: boardview, quests.gd accept, tests; a small context dict is fine instead of more positional args); old saves at class level 20+ in a tier-1 class lose the immediate upgrade (intended: rank D comes with M4.5 bounties and the D exam); tier 2/3 players untouched; Wanderer (tier 0) has no upgrade; the trial taken then the class changed (tier checked at accept only); rank lines when unregistered; both badges at 1280x720 and with UI scale.

Not verifiable here: reaching rank D in play (needs M4.5 points and the D exam), so the trial in play waits for that (tests inject rank D).

QA 2026-12-18: approved first time; 19 suites pass. Deferred to M4.5: reaching rank D and the trial in play.

#### M4.4b The tavern bully: done 2026-12-18, approved

At rank F after registration a rank-D bully in The Sleeping Slime picks a fight (DESIGN "Isekai tropes": the adventurer's tavern); a non-lethal brawl outside the inn; winning gives a title (optional `guild.titles`, shown on the card) and makes him a friend with new lines; at E or above he only grumbles. Likely uses monster.gd's humanoid rig path with a folk model.

Plan (Opus, 2026-12-18). Size: Milestone (a new encounter system, a non-lethal rule in player.gd combat, a new save key).

Files: new `bully.gd` (the encounter: state, challenge, brawl, outcome; made in main.gd like examiner.gd), interior.gd (`_inn`: the bully Standee at the bar near the door, meta "bully"; `_talk` hands him to bully.gd), monster.gd (kind `bully`: a folk model on the humanoid rig path, fists, no loot, yields instead of dying), player.gd (a `brawl` flag: HP never below 1, the would-be death ends the brawl as a loss), guild.gd (`_card`: "Titles:" line when any), hud.gd (status window: the title under the rank line), savegame.gd (nothing new: `guild.titles` and `guild.bully` ride in the guild dict; optional keys, no VERSION bump), tests.

Requirements:
- **The bully:** "Brann the Boulder", rank D, a big folk model (folk_labourer or folk_hunter at about 1.1x) standing at the bar end nearest the door. State in `player.guild.bully`: missing = not met, "won" = friend. Lines by state and rank (Standee dict lines): unregistered "Not even on the guild's books? Then you're nobody. Move along."; rank E or above and not won: grumbles only ("Hmph. Rank E already. Don't let it go to your head."), never challenges; won: friendly lines ("Ha! The one who knocked me flat. Drinks are on me... next time.", "Need someone thrown out of a dungeon? Call Brann.").
- **The challenge (rank F, registered, not won):** entering the inn, he calls out once per visit (speech bubble + feed: "Brann the Boulder (Rank D): Oi, Novice! ..."). Talking to him: taunt and "Step outside. Talk to me again if you've got the guts." Talking again within 15 s starts the brawl; otherwise the offer lapses (talk twice again). Walking away is always allowed; he challenges again on the next visit.
- **The brawl:** fade out; the player leaves the inn and stands outside its door (the usual outside spot); Brann (a monster.gd `bully` node) stands about 5 m away in the street facing the player; the inn's patron with the toast line watches as a spectator outside (optional, at most 2 Standees, removed after). Name over his head and target frame "Brann the Boulder  Lv 8 (Rank D)". Fists: punch clips from the humanoid pack (Punch_Jab / Punch_Cross or the pack's equivalent), no weapon mesh. Tuning: beatable by a level 5-8 first-class character with care (about 3x a goblin's HP, hits like a goblin chief at most); he never uses the "big" boss frame rules unless that reads better. The player fights with everything they have (weapons, arts, magic: kept simple). The Tamer's partner stays at heel and never targets him; nobody else joins. Ring: if the player goes more than 20 m from the brawl centre for 3 s, the brawl ends as a forfeit ("You ran from the fight.").
- **Non-lethal:** while the brawl runs, `player.take_hit` floors HP at 1; the hit that would have killed ends the brawl as a loss (player knocked down, no "WASTED", no respawn, no money or XP loss). Brann at 0 HP yields instead of dying (kneels or the hit clip and stands still, no death clip, no XP from the monster path, no loot, no `quest_kill`), says "Enough! Enough... you win."
- **Win:** `guild.bully = "won"`, title "Tavern Brawler" appended to `guild.titles` (an Array; created when missing), feed: "Title earned: Tavern Brawler" (the blue system box), 80 XP once. After a short beat (2 s) fade, Brann is back in the inn as a friend; the spectators gone. The guild card shows "Titles:  Tavern Brawler" (line only when the list is non-empty); the status window shows "Title: Tavern Brawler" under the rank line. Title bonuses are not in this milestone (DESIGN "Titles" bonuses come with a later titles pass).
- **Loss / forfeit:** after a 2 s beat, fade; Brann goes back in the inn (nothing saved); HP stays as it ended (1 on a knock-down, at least 1); he mocks the player next time and challenges again on the next visit at rank F. Feed: "Brann the Boulder: Come back when you've grown some muscle, Novice."
- **Edge cases:** the brawl cannot start while another window is open; saving from the pause menu during a brawl saves the player as normal (the brawl is not saved; a load has no brawl); dying is impossible during the brawl, so no respawn path runs; promoted to E (impossible mid-brawl) is not handled; the bully monster is removed on any end; the inn's other people, the rest at the innkeeper and the rank lines (M4.4a) unchanged; nothing runs per frame outside a brawl but a cheap check.
- Keep: interior enter/leave, the inn rest, every Standee line set, monster kinds and their deaths, player death and respawn outside a brawl, the guild card layout otherwise, save VERSION 8.

Acceptance criteria:
- New `bullytest.gd` (added to `--all` in tools/test.sh): (1) registered rank F: entering the inn makes Brann call out once; two talks start the brawl: player outside the inn, a `bully` monster within 4-7 m; one talk then 16 s does not; (2) rank E: talk gives a grumble, no brawl; unregistered: no brawl; won: friendly line, no brawl; (3) loss: a hit for more than the player's HP leaves HP 1, the player alive (`is_alive()`), no respawn, the brawl over, no title, the bully monster freed; (4) win: Brann's HP to 0 -> he yields (node not in the dying state, no loot dropped, `player.play.kills` unchanged), `guild.titles` has "Tavern Brawler", `guild.bully` "won", +80 XP, brawl over, monster freed, Brann friendly in the inn; (5) forfeit: player 25 m away for 3+ s ends the brawl; (6) a Tamer partner does not attack Brann; (7) save and reload keep `titles` and `bully`; an old save without them loads.
- guildtest (extend): the card text has "Titles:" only when titles exist. hudtest (extend): status text has "Title: Tavern Brawler" when set, nothing when not.
- Shots (`bullyshots.gd`) at 1280x720 and 1920x1080: Brann's call-out bubble in the inn, the brawl outside (his name plate and target frame, both fighters, the spectators), his yield, the guild card with the title, the status window. Nothing clipped or overlapping; Brann's feet on the street; his model fits the door street (no wall clipping).
- Perf: the inn's draw calls rise by at most one person (about 18); no per-frame cost outside the brawl (perf.gd counts in the inn before and after).
- bullytest, interiortest, guildtest, hudtest, combattest, tamertest pass; `--quick` 0 fail.

Regression risks: the non-lethal floor leaking out of the brawl (cleared on every end path, including leaving via a load or the title menu); the bully in the "monsters" group being picked up by quests, the partner, lock-on stale refs after it is freed, loot; outside spot computing when the brawl starts from inside (use interior.leave() or its same path so the world is shown again and the partner rejoins); the rig path assuming goblin weapon meshes (`spec.weapons`) and the goblin hunch (Brann stands upright).

Not verifiable here: balance against a real level 5-8 character in play (the test sets stats; QA notes the feel from a scripted fight).

QA 2026-12-18: approved after one revision (doors shut during the brawl; neutral lines); 20 suites pass. Polish: Brann's HP bar near the camera. Title bonuses moved to the Backlog.

### M4.5 Live guild board, bounties and the D-rank exam

Design: DESIGN.md "Guild board, live", "Adventurer ranks". Requirements: the board shows every contract, not only takeable ones: available, above your rank, locked and taken-by-others, each with a clear state; contracts drawn at random from templates (hunts, wanted criminals and bandits, investigations, gathering, escorts, deliveries) and refreshed after rest or each in-game day; fixed story and tutorial jobs stay. Named-monster bounties and the D-rank exam (a named monster, 400 points), so rank D, the class trial and the first class upgrade are reachable in play (check end to end). Rewards balanced against Phase 3 prices. Escort needs an NPC that follows and can be hurt; bandits need a humanoid enemy (the goblin rig or townsfolk with weapons). Split a/b if too big.

Split (Opus, 2026-12-18): **M4.5a** the live board, generated hunts/gathering/deliveries, named-monster bounties and the D-rank exam (rank D reachable end to end); **M4.5b** escorts, wanted bandits and investigations (the new NPC behaviours). In M4.5a the escort, bandit and investigation kinds appear on the board only as other parties' or locked contracts.

#### M4.5a Live board, bounties and the D-rank exam: done 2026-12-18, approved

Plan (Opus, 2026-12-18). Size: Milestone (a contract generator, new save keys, a board rework, named monsters, rank D).

Files: quests.gd (generated contracts: registry, `listing()`, points rule, refresh), new `contracts.gd` (data only: templates, names, parties, bounty monsters, sites; pure functions from a seed), boardview.gd (all states), monster.gd (KINDS for the named bounty monsters and the D-exam beast), main.gd (spawn a bounty's monster while its contract is active, like `_sync_den`), interior.gd `_rest` (refresh), savegame.gd (optional keys), mapdraw.gd/hud.gd only if marks need it, tests.

Requirements:
- **Contracts are data:** `contracts.gd` holds templates and a pure `generate(seed, rank, ctx) -> Array` of contract defs in the `Quests.DEFS` shape (title, giver, rank, desc, objectives, reward, mark), plus `world` entries. Generated ids are unique (`c_<serial>`). `Quests.has/def` find generated contracts as well as DEFS (a registry rebuilt from `pl.quests.contracts` on load and on refresh); `sanitize` keeps active generated contracts (register before sanitizing). Save the compact recipe (template id, params, seed) or plain JSON-safe values (no Vector2 in the save); a load rebuilds identical defs.
- **Templates (playable in M4.5a):** hunt (kill N of a kind whose camp is open: F slime/rat/bat, E wolf/goblin/skeleton/bat, D yeti), gathering (collect and turn in drop materials or herbs: healing_herb, slime_jelly, wolf_pelt, goblin_ear, bat_wing, old_bone, rat_tail), delivery (buy a shop item, deliver to an NPC that already has a talk key, at least the farmer), bounty (a named monster, rank E or D). Isekai flavour in titles and text ("The miller's cabbages", "Wanted: Greyfang"), giver names varied. Rats only while the cave is open; den goblins never.
- **Named bounty monsters:** 3-4 KINDS built from existing specs with "name" (plate and target frame like Brann), about 1.3-1.6x size, a tint, lv +4-6 over the base, about 3-4x its HP, `big: true`, more XP and money (e.g. "Greyfang" wolf alpha, "King Wobble" slime, "Old Rattlebones" skeleton, "Skrag One-Ear" goblin). Each bounty picks a site from a fixed list in contracts.gd (open ground, at least 35 m from the town wall, camps, the den and the cave; reachable on foot); the monster spawns there only while the contract is active (derived from quest state, no extra save key), never respawns after its kill, and is removed when the contract ends or is abandoned. The contract's mark points at the site.
- **World contracts:** each refresh adds 4-6 entries that are never takeable: other parties' contracts at E-D ("Taken by the Iron Wolves"; party names in contracts.gd) and high-rank contracts at C-S ("Rank B: Wyvern nest, Ironcrest road"), drawn from all kinds including escort, wanted bandits and investigation.
- **Refresh:** a new set of takeable contracts (4-6, ranks around the player's: own rank and one above, at most one below) and world entries on (a) a rest at the inn, (b) 20 minutes of play since the last refresh (no clock exists yet: an "in-game day" is 20 min of play time, saved as a counter), (c) the first board open with no contracts (old saves). Active contracts stay until done or abandoned; finished or abandoned generated contracts are pruned from the registry and from `done` at the next refresh. Feed: "The guild board has new contracts." Fixed story and exam jobs are never replaced.
- **The board shows everything** (DESIGN "Guild board, live"): every entry has a state tag with its own colour: Available, Above your rank (takeable with today's warning), Locked (with the reason from `can_accept`, e.g. "Needs 400 guild points", "Rank C and above"), Taken by <party>, Yours (taken by you). Finished one-off jobs are hidden. Sorted: yours, available, above rank, locked, others'. A new `Quests.listing(q, rank, points, ctx) -> Array` of {id, state, why} drives it; `board()` keeps returning the takeable ids (callers unchanged). Accept only on Available / Above-rank; locked and others' pages show the reason instead of the button. Unregistered: today's message.
- **Points rule:** a contract below the player's rank gives half its points (rounded down, at least 1) (DESIGN: lower-rank quests give fewer points). Story jobs follow the same rule.
- **D-rank exam `exam_d` "D-rank Exam: The Ashen Alpha"** (fixed, giver "The guild", rank "E", prereq `exam_e`, `min_points: 400`, `exam: "D"`, not repeatable): defeat a unique named beast at a fixed lair (a huge wolf, about 2x, lv 14, "big", the "(boss)" frame; or another existing model that reads as a named monster), alone (the Tamer's partner may help). Spawns only while the exam is active; reward 300 G, 400 XP, 40 points, `rank_up: "D"`. Board line "Rank-up exam" as for E. Turn-in: the receptionist congratulates on rank D and mentions the class trial; card shows "Rank: D Journeyman".
- **Balance (Phase 3 prices: a level 8 common weapon about 260 G to buy):** F contracts 30-70 G, 5-10 points; E 80-180 G, 15-30 points; E/D bounties 200-400 G, 40-60 points. From rank E with 120 points, about 10-14 contracts reach 400. XP comparable to the chapter jobs scaled by rank.
- Keep: the opening chapter, exam_e, trial_adv and their rules; `board()` and `can_accept` behaviour for existing callers; the receptionist turn-in flow; save VERSION 8 (optional keys `quests.contracts`, `quests.serial`, `quests.refresh_t` or the like).

Acceptance criteria:
- New `contracttest.gd` (add to `--all`): `generate` is deterministic per seed, ids unique, every def valid (objective kinds exist in monster KINDS, items in items.gd, NPC keys known, ranks valid, sites at least 35 m from camps/town/den/cave and on open ground (not water, World.height sane)); 200 seeds produce no invalid def; rewards inside the balance bands; refresh replaces unaccepted contracts and keeps active ones; rest at the inn and 20 min of play each refresh; half points below rank; save and load rebuild identical contracts with an active one's progress; an old save without the keys loads and gets a board.
- questtest (extend): `listing` states and reasons for each kind of entry (available, above rank, locked by rank, by points, by prereq, others', yours; finished one-offs hidden); `board()` unchanged for the existing cases.
- End to end (new `chapter4test.gd` or in contracttest, with real accept/turn-in calls and test helpers dealing damage): rank E with 120 points takes and finishes generated contracts (a hunt, a gathering, a bounty whose named monster spawns at its site and is gone after) until 400 points, `exam_d` appears, the Ashen Alpha killed, turn-in gives rank D; with class level 20 (set by the test) `trial_adv` appears, the yeti, turn-in, and the class upgrade window offers "Become ..." and promotion succeeds.
- Shots (`boardshots.gd`) at 1280x720 and 1920x1080: the board with all five states visible, a locked page with its reason, an others' page, a bounty page; a named bounty monster with its plate in the field; the Ashen Alpha with the boss frame; the card at D. Text fits, no overlap.
- Perf: town draw calls unchanged (perf.gd); a bounty monster adds one monster's cost only while active; no per-frame work beyond a cheap check (the refresh timer).
- contracttest, questtest, guildtest, chapter3test, classtest pass; `--quick` 0 fail.

Regression risks and edge cases: `sanitize` dropping generated contracts (load order); `done` growing with generated ids; a hunt for a gated camp (cave closed); a bounty taken then the game reloaded (the monster respawns at its site, once); abandoning a bounty mid-fight (monster removed, lock-on and target frame cleared); the bounty monster killed by the partner (still counts); two bounties for the same named kind at once (generator avoids duplicates); tracker and map marks for generated contracts; the board list length at 1280x720 (scrolls); quest ids in other code assuming DEFS (questview, tracker, guild turn-in).

QA 2026-12-18: approved first time; 23 suites pass. Not checked: balance in hand play, frame time with a bounty on screen, the web build.

#### M4.5b Escorts, wanted bandits and investigations: done 2026-12-23, approved

Design: DESIGN "Guild board, live": escorts (an NPC who follows and can be hurt), wanted criminals and bandits (bounties on people), investigations (clues to find). These three kinds move from "others' only" to takeable contracts.

Plan (Opus, 2026-12-18). Size: Milestone (new objective types, a quest failure path, a hurtable follower NPC, a humanoid armed enemy, new monster targeting). No save format change (recipes only; VERSION 8).

Files: contracts.gd (data: ESCORTS, WANTED, CLUES templates, routes, hideouts, clue spots; `_recipe`/`build`/`key_of`/`generate` take the new kinds), quests.gd (objective types `escort` and `clue`, `fail()`, obj_text, `target` for escort/clue marks), new `escort.gd` (the client: a Standee follower with HP, made from quest state like examiner.gd), new `clues.gd` (clue spots: sparkle, prompt, read), monster.gd (bandit KINDS on folk models with a weapon in the right hand; `prey` targeting; surrender), main.gd (spawn wanted camps from quest state like `_sync_bounties`; add escort and clue nodes), hud.gd/mapdraw.gd only if marks need it, tests.

Requirements:
- **Escort** (`t: "escort"`, ranks F, E, D): the client waits at a start spot just outside a town gate (World.GATE_S / GATE_N, 6-10 m out, on the road) while the contract is active and the escort not done; talk to start ("Lead on. I will keep close."). The client then follows the player 3-5 m behind (walk, jog when more than 8 m behind; stops and says "Not so fast!" when the player is over 25 m ahead; never leaves the ground or enters water), to a destination 80-170 m away along open ground (data: the farm, the southern fields, the lakeside hills, the ruins road, the western meadow; each validated like bounty sites). Arriving with the client within 6 m of the destination completes the objective; the client says thanks and stays until the turn-in at the receptionist (then gone). Client model: a folk model (merchant: folk_elder/folk_weaver/folk_baker by data), name plate with the client's name and a small HP bar over the head, and an HP line in the tracker ("Escort: Mira (HP 80/120)").
- **The client can be hurt**: HP by rank (F 120, E 220, D 320, no defence). An escort's ambushes: F none; E one, D two, at 35% and 70% of the route distance: 2-3 wolves or goblins (E) or 3 bandits (D) spawn 14-18 m ahead and to the side of the client, out of the player's view if possible, and go for the **client** first (monster `prey`); a monster the player hits turns on whichever of the two is nearer (the partner rule in `_wild_foe`). Monsters hit the client through the same interface the partner offers (`take_hit(dmg, crit, from, type, push)`, `on_attacked(m)`, `stats`, `is_alive()`/`alive()`). The client is not in "monsters" or "allies": the player's blows, arrows, spells, AoE, lock-on and the partner never touch it. Ambushers that are alive when the contract ends or fails are removed. Camp monsters do not chase the client (limitation, written down).
- **Failure**: the client at 0 HP falls ("The merchant has fallen..."); the contract fails: new `Quests.fail(pl, id, why)` removes it from `active`, feed "Contract failed: <title>", no reward, no points, nothing in `done` that blocks the board (generated: pruned at the next refresh as abandoned). The player dying mid-escort: the client runs back to the start spot and the escort must be begun again (progress of the escort objective back to 0; no failure). A reload during an escort: the client is at the start spot again, same rule. Abandon works as today and removes the client.
- **Wanted bandits** (`t: "wanted"`, ranks E, D; bounty reward bands): new monster KINDS on folk models with the humanoid rig, upright (hunch 0), a weapon mesh from assets/weapons attached to the RightHand bone (dagger / axe_small / sword by seed): `bandit` (lv 6, a goblin-plus fighter, tints/models varied: folk_hunter, folk_scout, folk_labourer, folk_ranger; sword-swing clip) and the named leaders from data: "Red Jory" (E, lv 9, about 3x a bandit's HP), "The Ferry Brothers" (D: two named leaders "Hal Ferry" and "Cob Ferry", lv 11 each, the objective counts 2). A wanted contract places a hideout from a fixed list in contracts.gd (open ground, 35 m clear of town, camps, den, cave and bounty sites; validated like SITES): the leader(s) plus 3 (E) / 4 (D) bandits, spawned while the contract is active and its leader objective not done (derived from quest state like `_sync_bounties`, nothing saved), never respawning after the job is done, removed when it ends or is dropped. Objectives: "Bring in <leader>" (kill objective on the leader kind; label the name) and "Defeat bandits (0/3)". Leaders **surrender** at 0 HP (the bully's `yield` path generalised: kneel/Idle_No clip, line "Enough! I yield!", count as the quest kill, give their XP and money, then are led off: fade after 3 s); ordinary bandits die and drop loot like goblins (money, a dagger sometimes is not needed: money only is fine). Bandits never attack townsfolk and never come within the town wall.
- **Investigation** (`t: "investigate"`, ranks F, E, D): new objective type `clue` {"type": "clue", "spots": [Vector2...], "texts": [...], "n"}: the contract's mark points at an area (data: 3-5 areas, each with 5-6 candidate spots; the seed picks n = 3 (F, E) or 4 (D)); each spot shows a small sparkle (cheap: one sprite or GPUParticles off when far) only while the objective is unmet and the player is within 30 m; the interact key within 2.5 m reads it (feed and a speech-style line: "Torn wool on a thorn bush, and drag marks towards the river."), counts once, and the sparkle goes. Progress n/total; when all are found the quest is ready ("Report to the guild"), turn-in at the receptionist as usual. The interact prompt shares the key with loot/herbs/examiner (nearest wins, `prompt_d`). D investigations may end in a fight: data flag `culprit`: finding the last clue spawns 2-3 bandits (or a named monster kind already in KINDS) at the area that go for the player; the quest is then ready only after they are defeated (a kill objective appended in the def). Progress of found spots is the objective's progress count plus which spots: store found spots as a bitmask in the progress int (n <= 6) so the save needs no new key.
- **Generator**: `generate` draws these kinds as well (types list grows; still 4-6 takeable, no two of one key); `key_of` covers them ("escort:<route>", "wanted:<leader>", "investigate:<area>"); all from data, recipes ints/strings only; `build` is deterministic. OTHERS/HIGH world entries stay as they are. Fixed story and exam jobs untouched.
- **Rewards** (Phase 3 bands): escorts and investigations use the rank band (F/E/D); wanted uses bounty_E / bounty_D. Points below rank: half (existing rule).
- **Map and tracker**: escort mark = the client while waiting, then the destination; investigation mark = the area (the tracker line shows clues n/total); wanted mark = the hideout. Existing `mark`/`target` code reused; add only what is needed.
- Keep: everything in M4.5a (listing states, refresh, bounties, exam_d), the receptionist turn-in, the Tamer partner rules (a monster with `prey` that the partner hits still follows the partner rule), `board()`/`can_accept` for existing callers, save VERSION 8.

Acceptance criteria:
- contracttest (extend): 200 seeds give valid escort, wanted and investigate defs (routes, hideouts and clue spots on open ground, not water, slope sane, 35 m from town/camps/den/cave; route destinations 80-170 m from the start; models and weapon files exist; leader kinds in KINDS; rewards in the bands); every kind appears takeable within 50 seeds at its ranks; save/load rebuilds identical defs, and clue progress (bitmask) survives a save and load.
- New `escorttest.gd` (add to `--all`), with real accept/turn-in calls and test helpers that move the player: (1) an F escort followed to its destination completes and pays at the receptionist; (2) an E escort: the ambush spawns at its fraction of the route, ambushers attack the client (client HP drops without the player being hit), hitting one makes it turn to the nearer target; (3) the client at 0 HP fails the contract (not active, "Contract failed" in the feed, no gold/points, ambushers removed); (4) player death resets the client to the start, progress 0, not failed; (5) a save and load mid-escort puts the client at the start; (6) the player's sword, an AoE spell and the partner do not damage the client; (7) a wanted contract: the hideout spawns leader + bandits, bandits die, the leader surrenders at 0 HP (not dead, counts), turn-in pays bounty money and points, the camp is gone and does not come back after a reload; abandoning mid-fight removes them and clears lock-on; (8) an investigation: reading spots in any order counts each once, the bitmask, ready after the last, turn-in; a D `culprit` investigation spawns its culprits at the last clue and is ready only after they fall.
- questtest: `fail()` and the new objective texts; listing unchanged for existing cases.
- Shots (new `escortshots.gd` or extend `boardshots.gd`) at 1280x720 and 1920x1080: the client waiting at the gate with name plate and bar; the client following on the road; an ambush on the client; a bandit with a visible weapon and a surrendering leader with plate; a clue sparkle with its prompt and the read line; the board with an escort, a wanted and an investigation page; the tracker with the escort HP line and clue count. Text fits, no overlap.
- Perf: town draw calls unchanged with no such contract taken (perf.gd); a wanted camp costs at most 5 characters while active; clue sparkles are off beyond 30 m; no per-frame work when no such contract is active beyond a `quest_rev` compare.
- contracttest, escorttest, questtest, guildtest, chapter3test, bullytest, tamertest pass; `--quick` 0 fail.

Regression risks and edge cases: `prey` leaking into normal monsters (only ambushers have it); `_wild_foe` and the partner rule; the bully's `yield` path when generalised (Brann must still end the brawl without a quest kill); a rigged folk kind that has no "weapons" list and the weapon attachment on a model the monster scales (attach before scaling, check size); the client inside a building's footprint or the town wall's collision (start spots outside the gates); the client stuck behind a rock (teleport to 4 m behind the player if stuck 6 s out of the player's sight); escort taken while indoors (spawn waits for the street, like `bounty_wait`); two escorts at once (generator: one escort at a time is takeable while one is active, `busy`); clue spots under scatter trees or on water; the interact key fighting loot/herbs/examiner; ambushers spawned inside rocks (use World.height and an open-ground check); failure while the player has the quest log or the board open.

Not verifiable here: how escorts and bandits feel in hand play (balance of the ambushes against a real E/D player); written down by QA from scripted fights.

QA 2026-12-23: approved after one revision (Tame refused on people; a tamed ambusher is no longer freed; the partner fights wanted leaders). Draws and frame time equal to the base. Not checked: hand-play balance, the web build in play.

### M4.5t Taming chance: done 2026-12-23, approved

Design: DESIGN.md "Taming chance". Replace "always works at 35% HP or below" (`tamer.gd` TAME_HP, TAME_LEVELS) with a chance from remaining HP and strength (level gap, elite, boss = never), never 100%; show the chance before the cast; a failure costs MP and angers the monster. Tests: the chance curve at sample HP and levels, never 1.0, bosses refused, a fuzz of attempts.

### M4.5v First upgrade at class level 15, masters at 30 (owner 2026-12-23): done 2026-12-23, approved

"lvl 15 is the next class upgrade. 20 is too far and makes the game too repetitive." `classes.gd` ADVANCED_REQ level 15 and `quests.gd` `trial_adv` min_class_level 15; every text and test that says 20. Rank D and the class trial stay required. Master classes unlock at class level 30 (was 40; rank B stays): MASTER_REQ and every text and test that says 40. Check: at class level 15 the trial shows on the board, is winnable, and the upgrade window opens; at 14 both say 15 is needed.

### M4.5u Save export/import and debug mode (owner 2026-12-23: "export save and import JSON", "debug mode")

Sized as two Small builds, each with its own QA: **M4.5ua** (export/import), then **M4.5ub** (debug mode).

#### M4.5ua Save export and import (JSON): done 2026-12-23, approved

Files: `savegame.gd` (validate, export text, backup, import), `menu.gd` (buttons, confirm question, file pickers), new `tests/savetest.gd` and `tests/saveshots.gd`. No save-format change (VERSION stays 8).
Requirements:
- **Export:** "Export Save" in the title menu (greyed without a save) exports the save on disk; in the pause menu it saves the game first, then exports. The file is the save as tab-indented JSON named `isekai-save-<YYYY-MM-DD-HHMM>.json`. Web: a browser download (`JavaScriptBridge.download_buffer`, `application/json`). Desktop: a native save dialog (`FileDialog`, `use_native_dialog`, filesystem access, filter `*.json`). Toast "Save exported" or the reason it failed.
- **Import:** "Import Save" in both menus. Web: a hidden `<input type=file accept=.json>` opened inside the button handler (user activation), read with FileReader, text back through a JavaScriptBridge callback. Desktop: native open dialog. The text goes through `SaveGame.validate(text) -> String` ("" = fine, else a short reason for the toast); a refused file changes nothing on disk or in the game.
- **Validation:** at most 2 MB; parses to a Dictionary; `version` a whole number 1..VERSION (above: "This save is from a newer version of the game"); `level` present; every known key, when present, has the type `save()`/`load_into()` expect (numbers: level, xp, points, money, hp, mp, sp, yaw, respecs; `pos` an Array of 3 finite numbers; Dictionaries: base, class_levels (each value a Dictionary), play, guild, bag, equip, partner, spent, quests (null allowed where load_into accepts it); Strings: class, name, fog, quick, time); `class` a known class id (after `Classes.RENAMED_V3` for version < 4); level 1..999; money 0..1e9. Anything else is refused, never a script error.
- **Question:** on a valid file with a current save present, a confirm question in the menu style: "Replace your current save with this one? Your current save is kept as a backup." Yes / No; Esc answers No first. With no current save, no question.
- **Backup:** before replacing, copy the current save to `save-backup-<timestamp>.json` in the folder of `SaveGame.PATH` (so `user://test/` in tests); keep the newest 5. If the backup cannot be written, stop with a message; the save is untouched.
- **Load:** write the validated data to PATH and load it the way Load Game does (`main.start_game(true)`); old versions load as today.
Acceptance criteria (`savetest`, all files under `user://test/`; the real `user://save.json` is never opened: assert its mtime/size are unchanged when it exists):
1. Save a character with level, class and class levels, money, bag, equipment, quests, guild rank and points, a partner; export the text; import into a fresh game: all of them match.
2. Refused, save bytes unchanged, no SCRIPT ERROR: empty text, "not json", a JSON array, `{"foo":1}`, version VERSION+1, version as the string "8", version 0, an unknown class, level -3, money "lots", pos [1,2], pos with NaN, base as a list, a class_levels value that is a number, a 3 MB text. Fuzz: each top-level key of a real save set to a number, a string, an array and null: validate refuses it or load_into handles it without an error.
3. A version 3 and a version 7 save (built the way older tests build them) pass validation and load as today.
4. An import makes one backup equal to the old save bytes; the sixth leaves 5 backups (oldest gone); a backup that cannot be written stops the import with the save untouched.
5. The question: No and Esc leave the save unchanged, Yes replaces it; no question without a save. Both buttons exist in title and pause menus; Export is greyed on the title screen without a save.
6. `saveshots`: title and pause menus with the new buttons, the question, a refused-file toast, at 1280x720 and 1920x1080; nothing overlaps or clips (the pause panel gains two buttons: check it still fits at 720p).
Regression risks: menu height at 720p; Esc order in `menu.gd _input` (question first); loading from the pause menu; the web picker needs the click's user activation. Unverified until deploy: the browser download and picker (QA checks them in the browser pane after the deploy).

#### M4.5ub Debug mode: done 2026-12-23, approved

Size: Small (about 7 files, no save-format change; VERSION stays 8). Files: `settings.gd` (`debug` flag in settings.cfg, not the save), `menu.gd` (Options switch), new `debugview.gd` (churchview window pattern), `hud.gd` (key, window rules, "DEBUG" mark, overlay), `player.gd` (god mode hooks; F8 tier cycle also when debug is on), `main.gd` (spawn/teleport helpers if needed), new `tests/debugtest.gd`, `tests/debugshots.gd`; `tools/test.sh` lists debugtest in `--all`.
Requirements:
- **Switch:** Options gets a "Debug mode" checkbox with a one-line note ("Cheats and a status overlay for testing. Off for normal play."). Off by default; kept in settings.cfg; a missing key loads as off.
- **Off = no change:** while off, no debug key, panel, overlay, mark or effect; turning it off clears god mode and the tier override. F8 keeps cycling the spell tier in a debug build as today, and also works when debug mode is on.
- **Key:** F7, rebindable action `debug` ("Debug panel") in `Settings.ACTIONS` (F9 is already Respawn). Old settings files get the default; check no `_migrate_*` clashes with F7.
- **Mark:** a small "DEBUG" label on the HUD (top right near the minimap, never over the player frame, tracker or feed), only while on and playing.
- **Panel (`debugview.gd`):** F7 opens it only when no other window is open (`hud.ui_open()` false, alive, playing); shop-style freeze (`player.ui_lock`, mouse visible); Esc or F7 closes it; it counts in `ui_open()` and no other window opens over it (status, bag, map, quests, shops, board, guild desk). Deep-blue glass, gold trim, Cinzel heading. Controls:
  - Set level (1..99, through stats so derived stats update), gold, class (any id in `classes.gd`, through the normal class-change path), class level, guild rank (F..S; registers the card first if needed) and guild points.
  - Give item: id (list or field from `items.gd`) and count; an unknown id gives a message and nothing.
  - Full heal (HP, MP, stamina, the partner too).
  - God mode: no damage (`take_hit`, fall damage, any other player `stats.hp -=` path), no MP or stamina cost.
  - Teleport to a named place: town square, each town gate, guild hall door, inn door, cave mouth, goblin den gate, each bandit camp (from the data that places them); lands on the floor (ray down / terrain height), outside walls and props; resets `prev_pos`/`cur_pos` like `main.gd _debug_at`.
  - Finish or fail an active quest (through `Quests.complete` / `Quests.fail`, so rewards and the feed work as normal).
  - Refresh the board (`Quests.refresh`).
  - Spawn a monster kind (kinds with a loot.gd table) at a level, about 4 m ahead on the floor, through the normal monster setup.
  - Spell tier override 0-6 (`player.tier_override`).
  - Overlay toggle: fps, position, player state (animation, `ui_lock`, current action / locks, `is_on_floor()`); a small text panel at the left edge below the quest tracker, refreshed a few times a second.
- Changes made in debug mode save normally (nothing about debug goes into the save).
Acceptance criteria (`debugtest`, settings and save under `user://test/`):
1. Debug off: the debug action opens nothing, no mark, the panel's open path is refused; switching off clears god mode and the tier override.
2. Debug on: the mark shows; F7 opens the panel, Esc closes it; player frozen and mouse free while open; it does not open over the bag, map, quests, status, a shop or the board, and none of those open over it.
3. Each action: level and gold set; class and class level change; rank and points set (card shows the rank); an item lands in the bag with its count; HP, MP, stamina full; god mode: `take_hit` and a fall leave HP unchanged and an art costs no MP or stamina (with it off they do); each teleport puts the player within 1 m of the floor there and on the floor within a few frames; one active quest completes, another fails; the board serial changes; a monster of the chosen kind and level spawns about 4 m ahead; tier override set.
4. The switch survives `save_file` / `load_file` and defaults off with no key.
5. `debugshots`: the panel, the mark and the overlay, and the Options screen with the new row, at 1280x720 and 1920x1080; nothing overlaps or clips.
Regression risks: Options height at 720p; Esc order in hud.gd `_input` (question first, then the window); F7 clashing with a saved binding; god mode leaking into play when off; teleport into a wall or under terrain; `ui_open()` callers (feed, chain label, tame HUD) now also see the debug window.

### M4.6 The opening and tutorial (owner 2026-12-18)

Design: DESIGN.md "Opening and tutorial", "Class quests" (goddess questions). New characters only; old saves skip it. Split:
- **M4.6a Earth and the goddess:** bedroom cutscene with the truck (comedic timing), the goddess void, the cheat-skill menu where every option fails with a joke, the random cheat skill from a pool (data file, modest effects, one implemented per skill), the goddess questions feeding `aptitude(seed, nudges)`. Skippable cutscenes. Needs a bedroom, a truck and a goddess model (see Open questions).
- **M4.6b Arrival, status and skills:** the town pan with non-human townsfolk (see Open questions), the arrival reaction, quest 1 with the Status hint; skill hover tooltips and a click-to-open Skill page in the status window; inspect the cheat skill and close.
- **M4.6c Guild, first friends, Relationships:** a lively guild hall (more NPCs, idle actions), the desk hint, registration awakening a skill (M4.6e), no class yet, no free starter gear; the veteran adventurer (or party) scene with pocket money; a Relationships tab in the menu (NPC, where, how met, affinity, note; save keys).
- **M4.6d Shopping, board, ambush, end:** guided buying and equipping of a dagger only at the smithy, a potion at Aldwick Goods, the board with NPCs browsing, the forced Herb Gathering job, the slime ambush with combat hints, the potion hint, the tutorial-end message. The existing opening-chapter jobs follow on the board.
Criteria for each: a new character plays it through with real key input in a test; every hint appears and clears at the right moment; no step can be skipped into a stuck state (closing a window early, walking away, dying); screenshots at 1280x720 and 1920x1080.

#### M4.6a Earth and the goddess: done 2026-12-23, approved

Size: Milestone (new system, new save keys, about 10 files). VERSION stays 8 (optional keys only).
Files: new `opening.gd` (the cutscene director and its two sets), new `cheats.gd` (data: the pool, pure), `main.gd` (Start Game runs the opening, then `_begin`), `player.gd` (`cheat`, `cheat_used`; Second Wind, Lucky Star crit), `savegame.gd` (save/load/validate the new keys), `guild.gd` `_touch` (pass the nudges to `Classes.aptitude`), `shops.gd` (Haggler), `loot.gd` (Lucky Star), `tamer.gd` (Beast Affinity), `farm.gd` (Green Thumb), `hud.gd` (Appraisal+ target line; status window cheat line), `interior.gd _rest` (Second Wind refills), `debugview.gd` (set the cheat skill), `menutest.gd` (Start Game now plays the opening), new `tests/openingtest.gd`, `tests/cheattest.gd`, `tests/openingshots.gd`; `tools/test.sh` adds the two suites to `--all`.
Requirements:
- **When:** only "Start Game" (a new character, `start_game(false)` / boot "new") plays the opening; Load Game, Import Save and old saves never do. Headless/test boots that skip the title also skip it (existing suites unchanged), unless a test asks for it (meta `opening`).
- **Isolation:** the sets live in a full-screen SubViewport with its own World3D (own camera, light, Environment); the main world's 3D drawing is off meanwhile and back on after. The player is frozen, the HUD hidden, the pause menu and every window key blocked; no saving during the opening. Mouse free for the choices.
- **Earth (bedroom):** a small room built from primitives (bed, desk, glowing monitor, poster, window, door), the player model at the desk, idle. Deadpan beats: a game-sound blip or two, a pause, a faint horn (ZzFX), a beat of silence, a line ("...huh?"), then a truck far too big for the room bursts through the wall (wall chunks fly, camera shake, crash sound), hard cut to white. Truck from primitives (cab, grille, headlights, wheels), cel-shaded like the rest.
- **The goddess void:** white void (soft ground glow, a few floating motes), the goddess = a female folk model (folk_baker/weaver/ranger) with a white-and-gold material override, a gold halo ring, slow float; dialogue boxes in the game's glass-panel style (name plate, text that types out, advance with Space/Enter/E/click). Standard isekai exposition (truck, "it happens a lot"), the Item Box as "standard issue".
- **Cheat menu:** a list of at least 5 grand cheat skills (data in `cheats.gd`, e.g. Infinite Mana, Sword Saint, Time Stop, Harem Charm, Max Luck); picking any shows its excuse ("out of stock", "currently broken", "under maintenance", "region-locked", "reserved for a premium hero"), grants nothing, and greys that option; after the player has tried 3 (or presses "Just give me anything"), she gives up and rolls one cheat at random from the pool, with a reveal card (name, effect, the funny flaw).
- **Goddess questions:** 3 small-talk questions, 3 answers each, personality or situational ("a stranger is cornered by thugs: you...?"), never naming a class, weapon or magic. Each answer adds +1 (and at most one -1) to base class ids in `player.guild["nudges"]` (each value clamped to -1..1). `guild._touch` passes `guild.nudges` to `Classes.aptitude(seed, nudges)`. (M4.6e maps class ids to skills; keep the data in `cheats.gd`/`opening.gd` easy to remap.)
- **Skip:** Esc during the opening asks "Skip the opening?" (Yes/No; Esc again = No). Yes: no nudges for unanswered questions, the cheat still rolled and shown on one card, then the landing. A click/Space during a typing line completes the line first.
- **Landing:** fade in at the current new-game spawn with control, HUD and mouse capture as `_begin` gives today; a feed line names the cheat skill.
- **Cheat pool (`cheats.gd`, modest, one effect each, numbers in the data):** Appraisal+ (the target frame shows level, exact HP and the monster's possible drops), Lucky Star (loot drop chances x1.25, 5% crit chance for 1.5x), Second Wind (once per rest: a killing blow leaves 1 HP, feed line; refilled by inn rest and by respawn), Beast Affinity (tame chance +10 points, the 90% cap kept), Haggler (buy prices x0.9, sell x1.1, rounded, never below 1), Green Thumb (25% chance a picked herb gives 2). Each has a one-line flaw that is flavour only. Polyglot waits until there are texts to read.
- **State:** `player.cheat` (id, "" = none), `player.cheat_used` (bool); saved as optional keys, validated as String/bool; old saves load with none. The status window shows "Cheat skill: <name>" with its effect line (M4.6b adds the tooltip and Skill page). Debug panel can set the cheat skill.
Acceptance criteria:
1. `openingtest`, real key/mouse input through `Input.parse_input_event`, `user://test/`: Start Game from the title plays bedroom -> truck -> void; each cheat option tried shows its excuse and grants nothing; after 3 tries the roll gives a cheat from the pool; 3 questions answered give the expected `guild.nudges`; the landing leaves the player in control in town, HUD visible, no window open, mouse captured; the opening never runs on Load Game or with a loaded old save.
2. Skip: Esc then No continues where it was; Esc then Yes lands with a cheat set and nudges only from questions already answered; Esc pressed on every beat never leaves a stuck state (player frozen with no opening, or 3D off).
3. Nudges: a fixed seed with nudges {mage: 1} gives the mage grade one step better than without (or A/S already); the crystal in `guild._touch` uses the stored nudges.
4. `cheattest`: each of the 6 effects measured with and without the cheat (price, drop chance multiplier and crit rate over many rolls with a fixed RNG, Second Wind once then refilled by rest, tame chance +10 capped at 90, herb count, Appraisal line text on the target frame).
5. Save: cheat and cheat_used survive save/load and export/import; savetest's fuzz still passes with the new keys; a version 7 save loads with no cheat.
6. `openingshots` at 1280x720 and 1920x1080: the bedroom, the truck bursting in, the goddess with a dialogue box, the cheat menu with a greyed option and an excuse, a question, the reveal card, the skip question, the landing; no clipping, overlap or text running out of its box.
7. `menutest` and `--quick` pass; the full set has no new failures. Frame cost of the opening under the town's on the perf probe.
Regression risks: menutest's Start Game check; `_begin` order (mouse capture, HUD `playing`); Esc routing (`menu.gd`, hud.gd) while the opening owns it; main-world 3D left off after a skip; RNG streams in loot tests (only multiply when the cheat is set); Haggler in buy-back prices; tests that build a player without the new keys.
Unverified until play-test: comedic timing, how the goddess model reads.

#### M4.6b Arrival, status and skills: done 2026-12-23, approved

Size: Milestone (a new scene director, NPC races, a status-window rework, a tutorial quest; about 10 files). VERSION stays 8 (no new save keys: the tutorial quest lives in `player.quests` like any quest).
Files: new `arrival.gd` (the pan and the reaction), new `races.gd` (non-human looks from primitives, pure builders), `opening.gd` `_land` (hands over to the arrival instead of calling `main._begin`), `main.gd` (NPCS gains races and 3 people; `arrival` var; `pause()` and window keys blocked while it runs), `npc.gd` (optional race), `quests.gd` (objective type `flag`, `tutorial` quests off the board and not abandonable, `Quests.flag(pl, key)`), `hud.gd` (Skills section with hover tooltips and the Skill page in the status window; the tutorial hint banner), `questview.gd` (no Abandon for tutorial quests), `debugview.gd` only if needed, `openingtest.gd`/`menutest.gd` (the landing now passes the arrival), new `tests/arrivaltest.gd`, `tests/statuspagetest.gd`, `tests/arrivalshots.gd`; `tools/test.sh` adds both suites to `--all`.
Requirements:
- **Non-human townsfolk (`races.gd`, built in Godot from primitives on BoneAttachment3D, cel-shaded and outlined like opening.gd `_box`; Blender stays an option for the polish phase):** elf (long pointed ears, slightly slimmer), beastfolk (cat or wolf ears on the head and a tail on the hips, fur colour), dwarf (big beard and brows, height x0.78, width x1.15). Each look is at most 2 extra MeshInstance3D per NPC (ears merged into one mesh), shared materials, same visibility range as the body. NPCS: 3 of the 10 existing people get a race and 3 new people are added (13 in all, at least 2 elves, 2 beastfolk, 2 dwarves); the new ones walk like the others.
- **The pan (`arrival.gd`, after the opening's flash):** a temporary Camera3D in the main world flies about 6 s over Aldwick (high over the walls, down over the plaza where the townsfolk walk, ending behind the player at the new-game spawn, eased), at least 2 non-human people in shot near the plaza (steer them there for the pan if needed). The world runs (NPCs move), the player is held (`player.ui_lock`), HUD hidden, no window key, no pause menu, no save. Then the rig camera is current again.
- **The reaction:** a dialogue box in the opening's glass style, name plate "You", 3 typed lines (shock at being isekai'd, noticing the elves/beastfolk/dwarves, then remembering "...Status Window!"); Space/Enter/E/click completes a typing line, then advances. Words as data (in `cheats.gd` LINES or a const in arrival.gd).
- **Skip:** Esc during the pan or the reaction skips straight to the end (no question). A skipped opening (its "Skip the opening?" Yes) skips the pan and the reaction too. Either way the end is the same: `main._begin()` (control, HUD, mouse capture), the cheat feed line, then quest 1 accepted.
- **Quest 1 "A New Life" (`tut_status`, `tutorial: true`, rank F, not on the board or in `listing`, cannot be abandoned, no reward but 10 XP):** given at the end of the arrival, tracked. Objectives of a new type `{"type": "flag", "key", "text"}` done by `Quests.flag(pl, key)`, which marks the first unfinished flag objective only when its key matches (in order): "Open your Status window" (`status_open`), "Inspect your cheat skill" (`cheat_page`: its Skill page opened), "Close the Status window" (`status_closed`, after the page). It completes itself when the last one is done (feed "Quest complete"); no turn-in. A player without a cheat (debug cleared it) gets the second step done by opening any skill page.
- **Tutorial hint banner (hud.gd):** while `tut_status` is active, a gold-trimmed banner above the hotbar shows the current step with the live key name ("Press [Tab] to open your Status", "Click your cheat skill to inspect it", "Press [Tab] or Esc to close the Status window"); it stays (no fade) until its step is done; it never covers the status window; the first-run controls hint waits until the quest is done. Derived from quest state, so a save loaded mid-tutorial shows the right step.
- **Skills in the status window:** a "Skills" section of rows built from one function (`skill_rows(player)` -> [{id, name, kind, short, lines}], so M4.6e appends its skills there): Item Box (standard issue), the cheat skill (if any), the class passive, the class's arts (from arts.gd, with their real MP/cooldown/power numbers). Hover a row: a tooltip with the short description and numbers (the HUD tooltip style). Click a row: the **Skill page** opens inside the status window (name, kind, full description, numbers, the cheat's flaw, a Back button); Back or Esc returns to the list; a second Esc or the status key closes the window. The stat + buttons keep working. Fits on screen at 1280x720 (scroll or two columns if needed).
- Load Game, Import Save and old saves never play the arrival or give `tut_status`; tests that skip the title skip it too unless they ask (meta `opening`).
Acceptance criteria:
1. `arrivaltest` (real key/mouse input via `Input.parse_input_event`, `user://test/`): Start Game -> opening (fast path or skip) -> the pan runs (camera moves, player held, HUD hidden, Esc does not open the pause menu) -> the reaction lines advance by key -> control returns (HUD, mouse captured, no window) and `tut_status` is active and tracked with the hint "Press [Tab]...". Tab opens the status window (step 1), clicking the cheat skill row opens its page (step 2), Esc goes back, Tab closes (step 3); the quest completes with 10 XP and the hint goes. Steps done out of order do not count (closing before inspecting leaves step 2 open; reopening works).
2. Skip paths: Esc during the pan and during the reaction each end in the same state as criterion 1's control return; the opening's skip Yes lands with no pan; none leaves the player held, the HUD hidden or the rig camera not current.
3. `tut_status` never appears on the board or in `listing`, cannot be abandoned (questview has no Abandon for it; `Quests.abandon` refuses); save mid-quest and load: the same step and hint; Load Game never plays the arrival.
4. `statuspagetest`: the skill rows for a mage and a fighter list Item Box, the passive and their three arts with numbers that match arts.gd/classes.gd; hovering a row shows its tooltip; clicking opens the page with the flaw for the cheat; Back and Esc return; Esc again closes; stat + still spends a point.
5. 13 townsfolk walk in town, including 2+ each of elf, beastfolk, dwarf; their attachments follow the head/hips while walking (check positions over frames in the test).
6. `arrivalshots` at 1280x720 and 1920x1080: a pan frame with non-humans, a close-up of each race, the reaction box, the hint banner, the status window with Skills, a tooltip, the Skill page of the cheat skill; no clipping, overlap or text outside its box.
7. `openingtest`, `menutest`, `npctest`, `questtest`, `hudtest` and `--quick` pass; the full set has no new failures. perf.gd: switched-on scatter MultiMeshes unchanged, draw calls in town reported before/after (13 NPCs, under the 25-character budget); perfprobe frame time in town within 10% of before.
Regression risks: the landing order in openingtest/menutest; Esc routing while the arrival owns it (menu.gd pause, hud window keys); the rig camera not current after a skip; `listing`/`board` and contracttest counts if the tutorial quest leaks; questtest's quest counts; the status window's size at 720p; NPC count and draw calls; tests that open the status window by key.
Unverified until play-test: how the races read from the game camera, the pan's feel.

### M4.6e Skills and applying for a class (owner 2026-12-18)

Design: DESIGN.md "Classes": "Skills, the crystal and applying for a class". Adventurer start (Wanderer renamed); skills (Swordsmanship, Archery, Magic, Faith, Stealth, Beast Taming, Defence, Martial Arts) with levels that grow by use; the crystal awakens one skill from per-skill grades; class application at the receptionist from **character level 5** (owner 2026-12-23; replaces "three beginner jobs") with the key skill at level 3; the skills on the status window and Skill page; **skill trees** with skill points (1 per character level), roots open to anyone for 1 point (Magic: Blast, usable with any weapon, so an Adventurer can grow Magic and apply to be a Mage), and two or three nodes per skill (full trees in Phase 5). Criteria include: a new Adventurer with a dagger learns Blast, casts it until Magic level 3, reaches level 5 and becomes a Mage; below level 5 the receptionist says what is missing, played with real keys in a test. Build this before M4.6c/d, which use it (order: a, b, e, c, d). Old saves keep their class. Split if too big (skills data and growth, then the crystal and application).

### M4.7 Side quests

Design: DESIGN.md "Side quests". The quest engine gains branching (choices stored on the character, outcomes that change NPC lines, shops or later quests) and clue/investigation objectives if M4.5 did not add them. Content: two one-offs and The Weeping Well chain in Aldwick, plus the first mystery-thread hints. Criteria: each branch played through in a test; choices persist through save and load; Relationships update.

### M4.8 Class quests

Design: DESIGN.md "Class quests". Six chains (one per first class) with a mentor NPC each, ending in a class-specific trial that replaces the generic yeti trial for that class, and a final choice that gives a small passive or title. Split by class pairs if too big.

### M4.9 Main quest 1 and the first region gate

The plot stays a mystery (owner 2026-12-18): a short main quest that opens the road to Whisperwood (rank E) without explaining the big story. Plan when M4.8 is done.

## Phase 4X: Map expansion (after Phase 4, before Phase 5)

Owner, 2026-12-18: "map too small ... doesnt need the full map additions, just expansion so theres more things to do/fight". Not Phase 6: no chunk streaming, no second town, no day/night. Just more world to explore and fight in, around Aldwick. Design: DESIGN.md "World and progression" (region 1, Meadowlands). The world is split into region maps later (Phase 6, Ragnarok Online style: follow a road to its exit, a loading screen, the next map); this expansion makes the current map, which becomes the first Meadowlands map, big enough on its own (owner: "keep expanding the map anyways. currently too small regardless"). Leave room at the map edges for road exits to later maps.

Target (default, the owner may change it): the world grows from 480 x 480 m (`world.gd` HALF 240) to about 1 x 1 km, about four times the area, still one loaded level. Aldwick stays where it is.

### MX.1 Bigger world and terrain
Grow the terrain, sea edge, map and fog to the new size; new zones around the town (farmland and a lake to the south, forest edge to the west, rocky hills to the north-east past the den, coast to the east) with roads joining them. Criteria: no seams, holes or floating props at the old edge; minimap and full map match the world; web frame rate in town and in each new zone no worse than today beyond noise on Medium and Low; switched-on scatter MultiMeshes stay well under 600 (more draws a blank world on the web); old saves load and keep their position.

### MX.2 Things to fight
Owner, 2026-12-23: "need more variety too of enemies". **At least 4 new species** (new model and behaviour, not a tint), picked from DESIGN.md "Bestiary direction": the level 1-8 and 8-15 rows (hobgoblins and orcs first), and the Hill Giant as the zone landmark if it fits. Free CC0 models need the owner's go-ahead before a download; otherwise build them in Blender. Each new kind gets loot, a Tamer entry, board hunts and a sound.
Monster camps and roaming packs in the new zones, levelled by distance from town (about 1-4 near Aldwick up to 10-12 at the far edges): slimes, wolves, goblins, giant rats, bats and skeletons in new mixes, a few tougher "elite" variants, and respawns. Criteria: a fresh level-1 character can walk the roads safely near town; each zone has at least 2 camps; no monster spawns in water, in rock or inside buildings; draw calls and frame time checked with many monsters alive.

### MX.3 Things to do
Points of interest: ruins, a second small cave, treasure chests, herb and ore spots, a lookout with a view; new map icons. Board quests (M4.5 hunts and bounties) pick targets in the new zones. Criteria: every point of interest reachable on foot and marked on the map once found; chests and gather spots save their state.

- **Levels 15 to 30 must stay interesting (owner, 2026-12-23: masters at 30 "as long as there are enough quests/monster varieties to keep it interesting").** Check at the end of Phase 4X, and before masters can be reached in play: at least two new monster kinds per 5 levels, contracts of ranks C and B with their own monsters, and the C and B rank exams. Today the board's takeable contracts stop at rank D and no exam leads past D, so rank B, and with it the master class, cannot be reached yet.

## Backlog (not scheduled)


- Attack timing depends slightly on frame rate (whiptest at 120 Hz); `tools/test.sh` should run it with `--max-fps 60`.
- Play-test the Phase 3 prices with the owner (shops, upgrades, church).
- More Archer, Thief and Tamer weapons below level 5.
- Player ailments (poison, burn...) for the church to cure.
- Title bonuses (DESIGN "Titles": a small passive per title; Tavern Brawler has none yet).
- The round shield +5 overtakes the next shield (data quirk).
- Web frame rate, only if the owner still finds it slow: simpler far houses and stalls, cheaper far townspeople, outlines only nearby on Medium.
- NPC draw calls: no shadows on hair and accessory meshes, or merge NPC meshes.
- Class outfits in Blender; more townsfolk outfits (paid tier or Blender); a child model.

## Open questions for the owner

- **Models for the opening (decided 2026-12-18: build in Blender from our kits, no downloads):** a bedroom, a truck, a goddess, and non-human townsfolk (elves, beastfolk, dwarves). Default: build them in Blender from the kits we already have (ears, tails and beards on the Quaternius bodies, a simple truck and room), no downloads. Better-looking free models would need your go-ahead to download.

- Story premise: decided 2026-12-18: reincarnated (truck, goddess, a random cheat skill); the big plot stays a mystery for now.
- Companion bonds: romance or friendship only?
- More base classes (Bard, Alchemist, Necromancer)? Class locked at registration or freely changeable?
- Party permadeath or knock-out only?
- Player look: arrive in the hoodie and change into the class outfit at registration?
