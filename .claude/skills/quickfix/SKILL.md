---
name: quickfix
description: Small changes outside the milestone loop - a bug, a tweak, a balance number, a UI nudge, or a batch of play-test reports. Sizes each request (Fix, Small, or Milestone), sends the code to the Sonnet builder, has Opus review the diff, then commits, deploys and pushes. Use for "/quickfix <what>" or any owner report that is not a new feature.
---

# Quick changes (Opus reviews, Sonnet builds)

1. **Size it** and say so in one line ("Sizing: Fix"). The owner may override.
   - **Fix:** 1-2 files, no new feature (a bug, a number, a colour, a wrong text, a flaky test).
   - **Small:** a contained feature or visible change (a new item, a UI change, a balance pass), up to about 5 files.
   - **Milestone:** new systems, save-format changes, or more than about 5 files. Stop and add it to PLANS.md (Backlog, or a new milestone), then `/milestone-start` it.
   - Size up if it touches the save format, `player.gd` movement or combat, or more files than its size allows. Size up during the work too if it grows.
2. **Locate:** grep for the cause; read line ranges only. Do not read STATUS.md history, DESIGN.md, or unrelated files.
3. **Brief the builder** (a few lines: the cause, the file and line, the change, the test to run or add). Several fixes from one play session go in one brief.
4. **Review (Opus):** read the diff.
   - Fix: the builder's test lines plus `--quick` are enough; rerun only the touched suite if the report looks thin.
   - Small: rerun the touched suites here, and look at screenshots if anything on screen changed.
   - A problem goes back to the builder; review only the correction.
5. **Close:** one line in STATUS.md (Known bugs fixed, or Completed features), commit with `git -c user.name=Claude -c user.email=noreply@anthropic.com commit`, then `bash tools/deploy_web.sh` when anything in the game changed, commit `docs/`, and `git push newgame test2:main`. Batch several quick changes into one deploy where it is natural.
6. **Report** in 2-3 lines, then go back to the milestone autopilot (CLAUDE.md "Autopilot") unless the owner is mid-conversation.

The full test set still runs at every milestone's QA, which catches what a quick change let slip.
