# How to launch a milestone

For the owner. Claude does not load this file every session; the rules it follows are in `CLAUDE.md` and the skills in `.claude/skills/`.

## One milestone = one fresh session

1. **Open a new session** in the Claude desktop app (Code tab) on this folder, branch `test2`. Do not continue an old session: the docs carry the state.
2. **Pick Opus** for the session (model menu, or `/model claude-opus-5-5`). The session plans and reviews; the code is written by the `builder` agent, which always runs on Sonnet (`.claude/agents/builder.md`).
3. **Type one of these:**

| You want | Type |
|---|---|
| The next milestone in PLANS.md | `/milestone-start` |
| A specific one | `/milestone-start M4.2` |
| Review a milestone that was built but not approved (STATUS.md says "awaiting Opus QA") | `/milestone-qa M4.1` |
| Close a milestone that QA approved in this session | `/milestone-complete` |
| "Just carry on" | `continue` (Claude reads STATUS.md and picks the right one of the above) |
| A bug, a tweak, a small change, or a list of things you noticed while playing | `/quickfix the herb icon floats` (Claude sizes it: Fix and Small skip the full loop) |

4. **Wait.** The session runs the whole loop without asking you:
   - **Plan (Opus):** reads STATUS.md and that milestone in PLANS.md, writes requirements and acceptance criteria into PLANS.md, briefs the builder.
   - **Build, test, optimize (Sonnet builder):** writes the code, adds tests and screenshots, runs `tools/test.sh`, checks frame cost, reports with evidence.
   - **QA (Opus):** reviews the diff, reruns the tests itself, looks at the screenshots, then says **APPROVED** or **REVISIONS REQUIRED** with a list of issues.
   - **Corrections:** issues go back to the builder; Opus re-checks only the fixes. This repeats until approved.
   - **Complete (Opus, only after APPROVED):** updates STATUS.md and PLANS.md, deploys the web build to `docs/`, commits, pushes to newgametest (`test2` to `main`). The game is live at https://rsarangaya.github.io/newgametest/ about a minute later.
5. **Read the short report** at the end: what to try in the game, known issues, the next milestone.
6. **Autopilot:** you do not need to say "continue". After each approved milestone Claude starts a fresh session for the next one by itself (or carries on in the same one if the app does not allow that). It stops only for a real decision, a milestone QA has sent back 3 times, a stuck Godot, or the end of a phase (with a short list of things to play-test). Send a message any time to interrupt; it answers you first, then carries on.

Claude stops and asks only for real decisions: a design choice not written in DESIGN.md or PLANS.md, downloading assets, anything costing money.

## If a session runs out or is closed mid-milestone

Open a fresh session and type `continue`. STATUS.md says where it stopped ("in progress (builder)", "awaiting Opus QA"...), and the work is in the git working tree or in commits that are not pushed yet.

## Adding or changing milestones

Tell Claude in plain words ("add a milestone for fishing after M4.3", "M4.5 should also have bounties on the map"). It edits PLANS.md (and DESIGN.md for design), commits, and the next `/milestone-start` picks it up. Feedback from playing ("the herb icons float") goes in the same way; Claude turns it into a fix milestone or a backlog line.

## Files

- `STATUS.md`: where things stand now (short).
- `PLANS.md`: milestones with acceptance criteria, backlog, open questions.
- `DESIGN.md`: the full game design.
- `CLAUDE.md`: how Claude works here (loaded automatically).
- `tools/test.sh`: runs test suites (`--quick`, `--all`). `tools/deploy_web.sh`: publishes the web build.
- `history/`: the old long logs.
