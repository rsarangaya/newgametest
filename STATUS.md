# STATUS

The current state, kept short. Replace lines rather than adding a log: the history of each change is in git and in `history/STATUS-log-2026-12.md` (the full log up to 2026-12-17; grep it, never read it whole).

## Current milestone

**M4.1 Quest engine: built, awaiting Opus QA** (commit 56aa578, not pushed, not deployed). Next session: run `/milestone-qa M4.1`. If approved, `/milestone-complete`, then `/milestone-start M4.2`.

QA started 2026-12-17, not finished. Found so far:
- Code diff reviewed (quests.gd, player.gd hooks, savegame, settings, monster, loot, guild, interior, items): no blocking issue seen. Not yet reviewed: hud.gd tracker, questview.gd, the screenshots, the `--all` run.
- [minor, test] `questtest` "items leaving the bag lower it again (checked by the timer)" is timing-sensitive: failed 3 runs in a row, then passed 4. It waits 0.7 s of real time for the player's 0.25 s timer; under load the timer may not fire. Fix: call `Quests.tick(p)` directly or wait for frames, not seconds.

## Most recent approved milestone

Phase 3, church (commit dfb7326, deployed `docs/index-35e9a68.pck`, pushed to newgame main). Approved under the old review process.

## Completed features (details: DESIGN.md and the log)

- **Movement and look:** Apex-style sprint, slide, mantle, climb, wall kick, roll; cel shading with outlines; water; terrain; Aldwick town with walls, gates, roads, church, farms; fast travel by signposts.
- **Combat:** HP/MP/stamina, sword combos, lock-on, dodge with i-frames, block and parry, hit reactions, damage numbers; slime, wolf, goblin, skeleton, yeti, bats; XP and levels; death and respawn.
- **Classes:** Wanderer start, guild registration with the appraisal crystal and guild card, 6 first classes, 12 upgrades, 12 masters (promotion at the receptionist by class level), three arts per class, magic tiers 1-6 with circles and chants, bows and staffs aimed with the mouse, the Tamer's partner and whip.
- **Gear:** bag, unlimited Item Box, loot drops, equipment slots, armour shown on the body, quick-use item.
- **Town services:** enterable guild hall, Aldwick Goods, The Sleeping Slime inn (rest and save), Ironhand Smithy, Church of the Dawn; shops (buy, sell, buy back), smith upgrades +1 to +5, church healing and stat respec.
- **UI:** title and pause menus, options with rebindable keys, save/load, HUD (skill circles, player and target frames, parchment minimap, system-message feed), full map on M, status window, quest tracker and quest log (M4.1, not yet approved).
- **Platforms:** web build on GitHub Pages (Compatibility renderer, starts on Medium, or Low on integrated graphics); Windows .exe preset (`build/win/Isekai.exe`, not committed).

## Current implementation state

- M4.1 gives the engine only: nothing in the game hands out quests until M4.2 (board). Three test quests exist (`slime_farm`, `herbs`, `first_steps`).
- Rank is stored on quests but not enforced; collect objectives count the bag only; guild points earned before registering are lost on registration.
- Save format version 8; newer keys (`spent`, `respecs`, `quests`) are optional.

## Known bugs and limitations

- The player has no ailments, so church healing shows "None upon you" for the player.
- Archer, Thief and Tamer have only one or two weapons on sale, the first at level 5.
- The round shield +5 overtakes the next shop shield.
- UAL2 free tier has no dagger or unarmed combo clips; some classes reuse sword swings.
- The web build is 15 to 20 fps on Intel UHD integrated graphics (GPU-bound); fine on a dedicated card.
- Godot prints a harmless "Attempt to disconnect a nonexistent connection ... skeleton_updated" on quit.

## Performance considerations

- Web limit is the graphics card. Keep switched-on scatter MultiMeshInstance3D nodes well under 600 (above that the web build draws a blank world): `level.gd _cull_scatter()`.
- `index.html` carries a WebGL patch (SCISSOR_TEST answered by the page): a deploy must copy the page, not only the pck.
- NPCs are the biggest draw-call cost in town (about 850 of 1.2-1.4k calls).
- Budget: about 25 animated characters on screen, 15k-triangle models, merged static scenery.
- Measure with `tests/perf.gd` (counts), `tests/perfprobe.gd` (frame time), `tests/webbench.js` (in the browser).

## Outstanding tasks

1. QA M4.1, then M4.2 (PLANS.md).
2. Ask the owner how the Phase 3 prices feel.
3. Backlog in PLANS.md.

## Open with the owner

- Web "laggy": the web build now starts on Medium (Low on integrated graphics); not confirmed by the owner. Offer the Windows .exe as the main way to play.
