---
name: milestone-complete
description: Close a milestone that Opus QA approved - update STATUS.md and PLANS.md, deploy the web build, commit and push, and name the next milestone. Never use before an APPROVED verdict.
---

# Complete an approved milestone (Opus)

1. Only with an APPROVED verdict from `/milestone-qa` in this session. Otherwise stop.
2. **STATUS.md** (small edits, keep it short): "Current milestone" -> the next one; "Most recent approved milestone" -> this one with its commit; move the feature into "Completed features" in one line; update "Known bugs", "Performance" and "Current implementation state" with non-blocking issues and architecture changes (new files, save keys).
3. **PLANS.md:** mark the milestone "done <date>, approved"; move unfinished follow-ups to Backlog; write the next milestone's requirements only if it is next and still empty (or leave that to `/milestone-start`).
4. Commit code and docs: `git add -A && git -c user.name=Claude -c user.email=noreply@anthropic.com commit -m "M<x>: <what>" -m "<attribution line>"` (git has no identity here). Check `git status` is clean before deploying.
5. Deploy: `bash tools/deploy_web.sh`, then `git add -A docs && git -c user.name=Claude -c user.email=noreply@anthropic.com commit -m "Deploy the <what> web build (index-<sha>.pck)"`. The script refuses to run with uncommitted changes; never deploy from a dirty tree.
6. Push: `git push newgame test2:main`.
7. Report to the owner in a few lines: what is new to try in the game, the link https://rsarangaya.github.io/newgametest/, known issues, the next milestone. Then follow CLAUDE.md "Autopilot": start a fresh session with `/milestone-start` for the next milestone (or continue here if the app refuses), without asking. Stop only for the reasons listed there.
