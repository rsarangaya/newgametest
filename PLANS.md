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
| 5 | Magic and skills: full trees, elements, resistances, hotbar, status effects, magic shop, tier-2 exams, subclasses | |
| 6 | Open world: Meadowlands region, roaming packs, day/night, map reveal, signposts, Hill Giant | |
| 7 | Mounts | |
| 8 | Party | |
| 9+ | More world: regions 2-6, dungeons, bosses, story, tier-3, hidden classes | |
| last | Visual polish (last, after content): see "Visual polish" below | |

Full phase contents: DESIGN.md "Roadmap: full contents of each phase".

**Content first** (owner 2026-12-18): visual polish items are collected in the last phase and not done in between, unless something is broken.

### Visual polish (last phase, not planned yet)

- The round blob shadow that follows the player (owner dislikes it): replace with a real or softer contact shadow, or remove it.
- Plants and flowers drawn as yellow rectangles become real plant models or cards.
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

QA 2026-12-18: approved first pass (all 19 suites pass; shots read). Not verified: hand play and the web build (herb glow in web Compatibility): check in M4.3 QA. Minor issues recorded in STATUS "Known bugs".

### M4.3 Opening chapter end and the E-rank exam

Depends on M4.2. Rat cellar or bat cave (a small cave with bats and giant rats), goblin scouts (3 goblins near the road), the goblin den reveal and the E-rank exam (clear the den with an examiner watching). Points to qualify per DESIGN "Adventurer ranks". Criteria to be written when M4.2 is approved. QA also plays the M4.2 chapter by hand in the web build (tracker, herb glow, board, farmer).

### M4.4 Ranks in the game

Rank badge in the HUD and status window; rank gates on class promotion (D for tier 2, B for tier 3; `classes.gd` ADVANCED_REQ / MASTER_REQ); exam quests for promotion; NPC reactions to rank (tavern bully at F).

### M4.5 Repeatable hunts and bounties

Board quests scaled by rank, named-monster bounties, rewards balanced against Phase 3 prices.

### M4.6 NPC side quests and class quests

### M4.7 Main quest 1 and the first region gate

## Backlog (not scheduled)

- Intro: arrival and goddess questions (nudge aptitude; DESIGN "Goddess questions").

- Play-test the Phase 3 prices with the owner (shops, upgrades, church).
- More Archer, Thief and Tamer weapons below level 5.
- Player ailments (poison, burn...) for the church to cure.
- The round shield +5 overtakes the next shield (data quirk).
- Web frame rate, only if the owner still finds it slow: simpler far houses and stalls, cheaper far townspeople, outlines only nearby on Medium.
- NPC draw calls: no shadows on hair and accessory meshes, or merge NPC meshes.
- Class outfits in Blender; more townsfolk outfits (paid tier or Blender); a child model.

## Open questions for the owner

- Story premise: summoned, reincarnated or transported? (proposed: death on Earth, a goddess, a chosen cheat skill, a Demon Lord and a rival Hero party)
- Companion bonds: romance or friendship only?
- More base classes (Bard, Alchemist, Necromancer)? Class locked at registration or freely changeable?
- Party permadeath or knock-out only?
- Player look: arrive in the hoodie and change into the class outfit at registration?
