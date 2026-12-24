# STATUS

The current state, kept short. Replace lines rather than adding a log: the history of each change is in git and in `history/STATUS-log-2026-12.md` (the full log up to 2026-12-17; grep it, never read it whole).

## Current milestone

**M4.6c Guild, first friends, Relationships: in progress (builder).** Spec in PLANS.md M4.6c. Then M4.6d.

## Most recent approved milestone

M4.6e2 The crystal and applying for a class (Opus QA approved 2026-12-24 first time; all suites pass except the known whiptest pair and stucktest "backstab in the cave, bat", which fails on the base commit too).

## Completed features (details: DESIGN.md and the log)

- **Movement and look:** Apex-style sprint, slide, mantle, climb, wall kick, roll; cel shading with outlines; water; terrain; Aldwick town with walls, gates, roads, church, farms; fast travel by signposts.
- **Combat:** HP/MP/stamina, sword combos, lock-on, dodge with i-frames, block and parry, hit reactions, damage numbers; slime, wolf, goblin, skeleton, yeti, bats; XP and levels; death and respawn.
- **Classes:** Wanderer start, guild registration with the appraisal crystal and guild card, 6 first classes, 12 upgrades, 12 masters (promotion at the receptionist by class level), three arts per class, magic tiers 1-6 with circles and chants, bows and staffs aimed with the mouse, the Tamer's partner and whip.
- **Gear:** bag, unlimited Item Box, loot drops, equipment slots, armour shown on the body, quick-use item.
- **Town services:** enterable guild hall, Aldwick Goods, The Sleeping Slime inn (rest and save), Ironhand Smithy, Church of the Dawn; shops (buy, sell, buy back), smith upgrades +1 to +5, church healing and stat respec.
- **UI:** title and pause menus, options with rebindable keys, save/load, HUD (skill circles, player and target frames, parchment minimap, system-message feed), full map on M, status window, quest tracker (top left, up to 3 tracked) and quest log on J (M4.1); feed merges quest updates, max 5 boxes (M4.2).
- **Quests (M4.2):** quest board window in the guild hall (`boardview.gd`), turn-in at the receptionist, opening chapter jobs Healing Herbs (8 herb plants west of the fields, regrow 60 s), Slimes in the Fields, A Delivery for the Farm (outdoor farmer, `farm.gd`); rank rule (own rank and one above).
- **Cave and scouts (M4.3a):** the cave east of town opens when "Squeaks in the Cave" is taken (rats and bats in a 20 m chamber); "Goblin Scouts" on the east road; the scouts turn-in reveals the Goblin Den. Chapter points total 100.
- **Den and E-rank exam (M4.3b):** Goblin Den palisade at World.DEN (118,-104), north-east hills (5 den goblins, a goblin chief boss), on the map once the scouts are done; `exam_e` on the board at 100+ points; the examiner (`examiner.gd`) waits at the gate and follows inside; turn-in raises the rank F -> E (card shows it).
- **Ranks in the UI (M4.4a):** rank badge on the player frame, status line "Rank E Apprentice    Guild points 120 / 400 to D"; class upgrades need class level 15 + rank D + the class trial `trial_adv` (yeti), masters level 30 + rank B (not reachable yet: no contracts or exams past rank D); the upgrade window ticks each requirement; guild-hall, inn and Aldwick Goods NPCs speak by rank.
- **Tavern bully (M4.4b):** Brann the Boulder (rank D, `bully.gd`, monster kind `bully` on a folk model) calls out a rank F newcomer in The Sleeping Slime; talk twice -> a non-lethal brawl outside (`player.brawl` floors HP at 1; he yields at 0 HP; 20 m ring forfeit; doors shut meanwhile); a win gives the title "Tavern Brawler" (`guild.titles`, on the card and status window), 80 XP and a friend; at E+ he grumbles.
- **Live board (M4.5a):** `contracts.gd` (data) generates hunts, gathering, deliveries and named-monster bounties (Greyfang, King Wobble, Skrag One-Ear, Old Rattlebones) plus never-takeable world entries; refreshed on inn rest and every 20 min of play; the board lists every entry with a state (yours, available, above, locked with reason, taken by a party); below-rank jobs pay half points; `exam_d` (the Ashen Alpha, 400 points) gives rank D, so the trial and first class upgrade are reachable in play.
- **Escorts, wanted bandits, investigations (M4.5b):** takeable contracts. A client (`escort.gd`, `client.gd`) waits outside a gate, follows, can be hurt (falls = contract failed) and is ambushed at ranks E and D; bandit camps with leaders who yield at 0 HP (Red Jory, the Ferry Brothers); clue spots to read (`clues.gd`), two D ones end in a fight.
- **Backstab freeze fixed (2026-12-23):** Backstab lands on the real floor (it put the player under slopes, falling forever); a safety net frees a player wedged in the air for 1 s (`player.gd _landing`, `_unstick`; stucktest).
- **Taming chance (M4.5t, 2026-12-23):** Tame rolls once at the end of the cast (`tamer.gd chance()`: HP and level gap, 1 to 90%), the HUD shows the same percent; a failure costs the MP and angers the monster; people, bosses and contract targets are refused. **First upgrade at class level 15, masters at 30** (M4.5v).
- **Save export/import (M4.5ua, 2026-12-23):** Export Save / Import Save in the title and pause menus (web: download and file picker; desktop: native dialogs); `SaveGame.validate` refuses broken, newer or wrongly typed files with a reason; a question before replacing; the old save kept as `save-backup-<time>.json` (newest 5) next to the save (savetest, saveshots).
- **Debug mode (M4.5ub, 2026-12-23):** Options > "Debug mode" (settings.cfg, off by default, never in the save); F7 (rebindable `debug`) opens `debugview.gd`: level, gold, class, class level, rank, points, give item, full heal, god mode, teleport, finish/fail quest, refresh board, spawn monster, spell tier, a status overlay; "DEBUG" mark by the minimap (debugtest, debugshots).
- **Opening (M4.6a, 2026-12-23):** Start Game plays the bedroom and the truck, then the goddess void (`opening.gd`, own World3D in a SubViewport, tree paused under it): a cheat menu where every pick fails with a joke, a random cheat skill from `cheats.gd` (Appraisal+, Lucky Star, Second Wind, Beast Affinity, Haggler, Green Thumb, one effect each), three goddess questions nudging the crystal (`guild.nudges` -> `Classes.aptitude`); Esc asks to skip; Load, Import and old saves never play it (openingtest, cheattest, openingshots).
- **Arrival and status (M4.6b, 2026-12-23):** after the goddess, `arrival.gd` pans over Aldwick (6 s, own Camera3D, player held, HUD off, Esc skips) and the player reacts in 3 lines; 13 townsfolk incl. elves, beastfolk (cat, wolf) and dwarves (`races.gd`, primitive ears/tails/beards on bones); tutorial quest `tut_status` "A New Life" (objective type `flag`, `Quests.flag`, `tutorial` quests off the board and not abandonable, self-completing) with a gold hint banner; the status window has a Skills column (`hud.gd skill_rows`, for M4.6e to extend) with hover tooltips and a Skill page (Back/Esc) (arrivaltest, statuspagetest, arrivalshots).
- **Skills and trees (M4.6e1, 2026-12-24):** the Wanderer is shown as "Adventurer" (id still `wanderer`); 8 skills grow by use (`skills.gd`: XP curve, grade rates, growth events, trees); 1 skill point per character level; each tree has a root art open to anyone (Blast, Rising Cut, Aimed Shot, Minor Heal, Sneak, Calm Beast, Brace, Palm Strike) and 2 passive nodes; learned tree arts follow the class arts on the bar; the Skills column lists skills, points and "Other skills", each Skill page shows its tree with learn and confirm (skilltest, skillshots).
- **Crystal and applying (M4.6e2, 2026-12-24):** registration no longer picks a class: the crystal reads a grade for each of the 8 skills (goddess nudges mapped to skills) and awakens the best (level 1, feed "Skill awakened"); the player stays an Adventurer, rank F, no gear; at the desk "Apply for a class" lists the 6 first classes with ticked rows (character level 5, key skill level 3), Apply -> confirm -> class (key skill's grade, S/A +2), weapon, arts, full; grades show on skill rows (applytest, applyshots).
- **No sun shadows (2026-12-24, owner: "just have no sunlight"):** the sun casts no shadow at any quality (`main.gd`, `settings.gd apply_graphics`; Options note updated). The Compatibility renderer drops the sun's extra pass with it: draws in town 1268 -> about 730, frame 6.5 -> 5.5 ms on the desktop probe (web not measured); the scene is a little darker and warmer (the old Low look), and characters have no ground-contact cue. An invisible-shadow variant (`shadow_opacity 0`) would keep the old colours at about 5.9 ms.
- **Wolf gait (2026-12-18):** Blender-made Trot and Gallop clips (`tools/blender/make_wolf_gait.py`); clip rate follows ground speed, feet within 25% up to 7 m/s (gaittest).
- **Appraisal (2026-12-18):** crystal grades are random per character (`classes.gd aptitude(seed, nudges)`, seed in `guild.apt_seed`), never reroll; no play counters.
- **Platforms:** web build on GitHub Pages (Compatibility renderer, starts on Medium, or Low on integrated graphics); Windows .exe preset (`build/win/Isekai.exe`, not committed).

## Current implementation state

- Quests: `herbs` -> `slime_farm` -> `delivery` -> `cave_rats` -> `goblin_scouts` -> `exam_e` (prereq chain; quests may carry `reveal`, `min_points`, `exam`, reward `rank_up`; `can_accept`/`board` take the player points and a class context from `Quests.player_ctx`; `min_rank`, `min_class_level`, `tier`, `trial` fields); objective types kill, collect, talk, reach, deliver; quests may carry a `mark` (map badge). `Quests.DEFS` is a static var (tests inject quests).
- Rank is enforced at accept (unregistered refused; one rank above allowed with a warning). Collect objectives count the bag only. Loot and herbs share the interact key: the nearer wins (`prompt_d` in loot.gd and farm.gd, read one frame late).
- Cave: terrain has a hole at the mouth (world.gd cave_pit/cave_hole, a concave collision patch in level.gd); open state derived from quests (main.gd _sync_cave; a close waits until the player is outside). CAMPS entries: kind, centre, count, then optional floor y (null = ground), gate ("cave" / "den", main.gd `_camp_open`), spawn ring. The feed is held (hidden, timers frozen) while the guild desk is open.
- Generated contracts: `Quests.GEN` registry rebuilt from recipes in `quests.contracts` / `quests.world` (optional keys with `serial`, `refresh_t`); ids `c_<n>` / `w_<n>`; `Quests.listing()` drives the board, `board()` still returns takeable ids. Bounty and exam monsters spawn from quest state (`main.gd _sync_bounties`, def key `spawn`).
- M4.5b: objective types `escort` and `clue` (progress int is a bitmask: `Quests.mask`), `Quests.fail`, `Quests.live` (tracker line and mark, not saved); monster `prey` (ambushers), `qkind`, `yield_pays`, `hand`; wanted camps and culprits spawn from quest state (`main.gd _sync_foes`). A new monster kind needs a loot.gd table.
- Save format version 8 (export/import: `savegame.gd` validate, import_text, backups; savetest is in `--all`); newer keys (`spent`, `respecs`, `quests`, `guild.titles`, `guild.bully`, `cheat`, `cheat_used`, `guild.nudges`, `skills`, `skill_nodes`, `skill_pts`) are optional; a save without `skills` gets `level - 1` skill points and its class's key skill at `2 + class_level / 5`. Skill grades: `guild.skill_apt` (8 grades, `Skills.aptitude(seed, nudges)` via `Classes.roll_grades`; an old card rolls them from `apt_seed` on first read, `player.skill_grades()`), `guild.awakened` (skill id); old classed cards keep `guild.apt`. Apply rules: `Classes.APPLY_REQ` {level 5, skill 3}, `Skills.apply_rows/can_apply/apply_refusal`. Titles carry no bonus yet.

## Known bugs and limitations

- The player has no ailments, so church healing shows "None upon you" for the player.
- Archer, Thief and Tamer have only one or two weapons on sale, the first at level 5.
- The round shield +5 overtakes the next shop shield.
- UAL2 free tier has no dagger or unarmed combo clips; some classes reuse sword swings.
- The web build is 15 to 20 fps on Intel UHD integrated graphics (GPU-bound); fine on a dedicated card.
- Farmer says "Bring it to me" for plural items (quests.gd on_talk); the unregistered board window is a large empty panel (cosmetic).
- Flaky test (passes on rerun): chapter2test "3 goblin scouts at their camp" (wander radius vs its 8 m limit, once 2026-12-18).
- M4.5a: bounty and Ashen Alpha balance not hand-played; the exam's "alone" rule is not enforced; bounty sites can sit among trees and named monsters look small from the game camera (polish); world entries sort in data order; boardshots not re-shot after the last giver-wording fix.
- M4.5b: ambush and bandit balance not hand-played, web build not play-tested; camp monsters ignore the escort client; yielding leaders stand rather than kneel, damage numbers cover the "Look out!" bubble (polish); after a reload with one Ferry brother beaten, Cob is always the one left.
- M4.5ua: the web picker was checked live (opens with user activation, a newer-version file is refused); the web download and the native Windows dialogs were not opened; validation checks types, not meaning (unknown ids drop on load as before).
- M4.6a: web build, sounds and comedic timing not checked; the goddess is a townsperson model (folk_baker) with a primitive gown and specks at the cuffs, the dialogue box covers her lower body, the bedroom player sits off the chair back, the "Esc: skip" label looks double-outlined (visual polish); the nudges are class ids until M4.6e maps them to skills; smith upgrades are not haggled; Second Wind gives no i-frames; the status window still says Wanderer (M4.6e).
- M4.6b: web build, the pan's feel and how the races read in play not checked; race art is rough (flat dwarf beard, slab-like wolf tail, big pinkish elf ears: visual polish); at 720p the quest tracker's lines run under the status window; arrivalshots tooltip_1080 is captured before the tooltip shows; the status window repeats the cheat and passive lines above the Skills list (cheattest reads them); the feed is now held while the status window is open; distant townsfolk are posed every 2nd/4th frame (not judged by eye); Import/old-save "no arrival" has no test of its own (load path never calls `arrived()`).
- M4.6e1: web build and skill pacing not hand-played; Sneak only scales monster sight (there was no stealth mechanic), plain crouching only grows Stealth; Beast Heal and Barrier grow Faith, Ki Blast grows Magic; the 16 passive node numbers are first guesses; the hotbar and status window rebuild on every skill XP event (`skill_rev`), not only on learning (perf within noise); a tree node's tooltip covers the rows above it; tree-art order on the bar is fixed (Phase 5); tiertest "weapon arts have no tier" fails since the Tamer arts got tiers (not in `--all`).
- Flaky test (passes on rerun): stucktest "backstab pack at (174.69, -31.36), 5 m" (once, 2026-12-23); smithtest "Aldwick Goods has three tabs and no Upgrade" + "arrow keys cycle its tabs" (once, 2026-12-24).
- stucktest "backstab in the cave, bat at 205, -24" fails every run since 2026-12-24 (also on the base commit c820e57: the player is airborne after the backstab in the cave). Not caused by M4.6e2; look at the cause.
- M4.6e2: web build, sounds and level-5/skill-3 pacing not hand-played; applying as Tamer (partner) not exercised; the apply window covers the bottom-left player frame, onlooker bubbles show around the appraisal panel (polish); the player frame showed HP 138 / 137 right after applying (status 137 / 137, HUD rounding); the reading's grades already set XP rates if the player presses Esc before taking the card.
- M4.5ub: F7 not tried in the web build (browsers use F7 for caret browsing; rebindable); drop-downs and number boxes not clicked or typed in by real input; god mode costs no stamina but a dodge or attack still needs stamina on the bar to start; the item list reaches the bottom edge at 1080p (it scrolls).
- whiptest fails two checks when the screen runs at 120 Hz (lash pull 1.9 m, whip 93% of the dagger) and passes with `--max-fps 60`: attack timing depends slightly on frame rate. Give tools/test.sh `--max-fps 60` for it, and look at the cause.
- The class trial yeti needs about 42 blows from an archer, acolyte, thief or tamer of level 15 who spent no stat points (4 to 7 with points spent).
- rankshots.gd shot 3 "frame_E_points" is captured before the rank redraw (shows F); the Tamer partner frame can show HP above max (164 / 163).
- Den goblins killed before talking to the examiner still count for the exam; the den fire and skulls are simple shapes (visual polish).
- Flaky test (passes on rerun): tamertest "monsters can hurt the partner" (once in `--all`, 2026-12-17).
- wolf.glb holds a stray Icosphere (~2 units) that may inflate its bounds; the bite reuses the Gallop clip at 2.2x (not viewed).
- Cave mouth reads as a stone gatehouse, crystals are flat blue slabs, rats are the shrunken wolf (visual polish phase).
- Brann's floating HP bar becomes a big red slab right next to the camera; in the inn call-out shot he is small, half behind the player (visual polish). His balance against a real level 5-8 player is not play-tested (460 HP, punches 25-50).
- Godot prints a harmless "Attempt to disconnect a nonexistent connection ... skeleton_updated" on quit.

## Performance considerations

- Web limit is the graphics card. Keep switched-on scatter MultiMeshInstance3D nodes well under 600 (above that the web build draws a blank world): `level.gd _cull_scatter()`.
- `index.html` carries a WebGL patch (SCISSOR_TEST answered by the page): a deploy must copy the page, not only the pck.
- NPCs are the biggest draw-call cost in town (about 850 of 1.2-1.4k calls). 13 townsfolk since M4.6b (1268 draws, 5.7 ms on the probe): beyond 14 m they are posed every 2nd frame, every 4th behind the camera (`npc.gd _process`); tiny parts cast no shadow.
- Budget: about 25 animated characters on screen, 15k-triangle models, merged static scenery.
- Measure with `tests/perf.gd` (counts), `tests/perfprobe.gd` (frame time), `tests/webbench.js` (in the browser).

## Outstanding tasks

1. M4.6c, then d (the opening and tutorial).
2. Ask the owner how the Phase 3 prices feel.
3. The Backlog in PLANS.md.

## Open with the owner

- Web "laggy": the web build now starts on Medium (Low on integrated graphics); not confirmed by the owner. Offer the Windows .exe as the main way to play.
