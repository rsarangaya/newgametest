# STATUS

The current state, kept short. Replace lines rather than adding a log: the history of each change is in git and in `history/STATUS-log-2026-12.md` (the full log up to 2026-12-17; grep it, never read it whole).

## Current milestone

**Quickfix: quadruped walk/run speed (owner report), then M4.3 Opening chapter end and the E-rank exam: not started.** Next: `/quickfix` (Outstanding task 1), then `/milestone-start M4.3`.

## Most recent approved milestone

M4.2 Guild board and first F-rank jobs (Opus QA approved 2026-12-18, all 19 suites pass; deployed and pushed to newgame main).

## Completed features (details: DESIGN.md and the log)

- **Movement and look:** Apex-style sprint, slide, mantle, climb, wall kick, roll; cel shading with outlines; water; terrain; Aldwick town with walls, gates, roads, church, farms; fast travel by signposts.
- **Combat:** HP/MP/stamina, sword combos, lock-on, dodge with i-frames, block and parry, hit reactions, damage numbers; slime, wolf, goblin, skeleton, yeti, bats; XP and levels; death and respawn.
- **Classes:** Wanderer start, guild registration with the appraisal crystal and guild card, 6 first classes, 12 upgrades, 12 masters (promotion at the receptionist by class level), three arts per class, magic tiers 1-6 with circles and chants, bows and staffs aimed with the mouse, the Tamer's partner and whip.
- **Gear:** bag, unlimited Item Box, loot drops, equipment slots, armour shown on the body, quick-use item.
- **Town services:** enterable guild hall, Aldwick Goods, The Sleeping Slime inn (rest and save), Ironhand Smithy, Church of the Dawn; shops (buy, sell, buy back), smith upgrades +1 to +5, church healing and stat respec.
- **UI:** title and pause menus, options with rebindable keys, save/load, HUD (skill circles, player and target frames, parchment minimap, system-message feed), full map on M, status window, quest tracker (top left, up to 3 tracked) and quest log on J (M4.1); feed merges quest updates, max 5 boxes (M4.2).
- **Quests (M4.2):** quest board window in the guild hall (`boardview.gd`), turn-in at the receptionist, opening chapter jobs Healing Herbs (8 herb plants west of the fields, regrow 60 s), Slimes in the Fields, A Delivery for the Farm (outdoor farmer, `farm.gd`); rank rule (own rank and one above).
- **Appraisal (2026-12-18):** crystal grades are random per character (`classes.gd aptitude(seed, nudges)`, seed in `guild.apt_seed`), never reroll; no play counters.
- **Platforms:** web build on GitHub Pages (Compatibility renderer, starts on Medium, or Low on integrated graphics); Windows .exe preset (`build/win/Isekai.exe`, not committed).

## Current implementation state

- Quests: `herbs` -> `slime_farm` -> `delivery` (prereq chain); objective types kill, collect, talk, reach, deliver; quests may carry a `mark` (map badge). `Quests.DEFS` is a static var (tests inject quests).
- Rank is enforced at accept (unregistered refused; one rank above allowed with a warning). Collect objectives count the bag only. Loot and herbs share the interact key: the nearer wins (`prompt_d` in loot.gd and farm.gd, read one frame late).
- Save format version 8; newer keys (`spent`, `respecs`, `quests`) are optional.

## Known bugs and limitations

- The player has no ailments, so church healing shows "None upon you" for the player.
- Archer, Thief and Tamer have only one or two weapons on sale, the first at level 5.
- The round shield +5 overtakes the next shop shield.
- UAL2 free tier has no dagger or unarmed combo clips; some classes reuse sword swings.
- The web build is 15 to 20 fps on Intel UHD integrated graphics (GPU-bound); fine on a dedicated card.
- Farmer says "Bring it to me" for plural items (quests.gd on_talk); the unregistered board window is a large empty panel (cosmetic).
- Flaky test (passes on rerun): tamertest "monsters can hurt the partner" (once in `--all`, 2026-12-17).
- Godot prints a harmless "Attempt to disconnect a nonexistent connection ... skeleton_updated" on quit.

## Performance considerations

- Web limit is the graphics card. Keep switched-on scatter MultiMeshInstance3D nodes well under 600 (above that the web build draws a blank world): `level.gd _cull_scatter()`.
- `index.html` carries a WebGL patch (SCISSOR_TEST answered by the page): a deploy must copy the page, not only the pck.
- NPCs are the biggest draw-call cost in town (about 850 of 1.2-1.4k calls).
- Budget: about 25 animated characters on screen, 15k-triangle models, merged static scenery.
- Measure with `tests/perf.gd` (counts), `tests/perfprobe.gd` (frame time), `tests/webbench.js` (in the browser).

## Outstanding tasks

1. Before M4.3 (builder): wolf gait, owner 2026-12-17 "quadlegged pets walk/run animation dont match actual speed". The wolf glb has only Idle and Walking (stride ~0.27 m, 1.71 s); a rate cap of 3.5 reduces the slide (2026-12-18) but feet still skate. Fix: a Blender-made longer-stride walk and a gallop clip for the wolf rig.
2. Ask the owner how the Phase 3 prices feel.
3. M4.3, then the Backlog in PLANS.md.

## Open with the owner

- Web "laggy": the web build now starts on Medium (Low on integrated graphics); not confirmed by the owner. Offer the Windows .exe as the main way to play.
