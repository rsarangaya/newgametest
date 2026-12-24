---
name: milestone-qa
description: Independent Opus QA of a milestone the Sonnet builder finished - diff review, rerun tests, inspect screenshots and the running game, then APPROVED or REVISIONS REQUIRED. Use after a builder report, or when STATUS.md says a milestone awaits QA.
---

# QA a milestone (Opus, independent)

The builder's report is a claim, not evidence. Check each acceptance criterion in PLANS.md yourself.

1. **Scope:** `git diff --stat <base>..HEAD` (or the working tree). Read the diff of each changed file; read surrounding code only where the diff needs it. Flag changes outside the milestone.
2. **Code:** logic errors, save compatibility (old saves load), modal/window rules, input conflicts, per-frame work and allocations in `_process`, signals connected without disconnect, nodes freed, test-safety (`user://test/`).
3. **Tests, run here:** `bash tools/test.sh <milestone suites>` then the full set as two foreground calls with `timeout: 600000` (lists in CLAUDE.md "Run and test"), so the turn never ends mid-run. One Godot at a time. A failure that passes on rerun: follow the flaky-test rule in CLAUDE.md. Grep failing logs for `FAIL|SCRIPT ERROR` only.
4. **Visual:** with `G="$(bash tools/test.sh --godot)"`, run the shots script (`"$G" --path godot --quit-after 20000 -s res://tests/<name>shots.gd -- godot/build/testlogs/<name>shots`) and Read the PNGs: clipping into geometry, floating objects, layering/z-order, UI overlap (minimap, target frame, message feed, tracker), misalignment, text overflow, 1280x720 and 1920x1080. For gameplay or world changes, also look at the running game in the browser pane (`preview_start` "godot-web" after an export) or a windowed run. Also check the builder's "Visual self-check" against the shots. **Readability defects are major, never polish** (owner, 2026-12-24). That covers:
   - UI covering a speaker or character in dialogue or a cutscene;
   - windows, tooltips, bubbles or numbers covering each other or the HUD;
   - a tooltip hiding the thing it describes;
   - a character standing inside or right behind the player;
   - text cut off.

   Send these back, or accept one as minor only if fixing it needs a later milestone. "Polish" means art quality only: models, textures, materials, effects. Anything you could not see is listed as **unverified**. A criterion this milestone cannot show (it needs a later milestone) is not a failure: mark it "deferred to M<y>" and make sure M<y>'s criteria include it.
5. **Performance:** if the milestone adds scenery, NPCs, effects or per-frame code, compare `tests/perf.gd` or `perfprobe.gd` on the base commit (`git worktree add ../base <base>`, run there, then `git worktree remove ../base`) and on HEAD. Only differences beyond run-to-run noise count.
6. **Verdict**, short, in this form:
   ```
   M<x> QA: APPROVED | REVISIONS REQUIRED
   Checked: <criteria and how>          Unverified: <what and why>
   Issues: [blocker|major|minor] <file:line> <problem> -> <fix>
   ```
7. REVISIONS REQUIRED: send the issues to the builder (SendMessage to the same builder if it is still addressable, else a new brief with the issue list only), wait, then QA **only the corrections** and their regressions. Minor issues may be accepted and recorded as known issues instead.
8. APPROVED: run `/milestone-complete`.
