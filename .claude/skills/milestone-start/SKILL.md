---
name: milestone-start
description: Start the next (or a named) milestone of the Godot RPG in a fresh session - plan it, write acceptance criteria, and brief the Sonnet builder. Use when the owner says "continue", "next milestone", or names a milestone like M4.2.
---

# Start a milestone (Opus)

1. Read `STATUS.md` (whole, it is short) and `CLAUDE.md` if not already loaded. If STATUS says a milestone is built but awaiting QA, run `/milestone-qa` for it instead.
2. In `PLANS.md`, find the milestone (`$ARGUMENTS`, or the first one not done). Read only its section and the DESIGN.md sections it names (`grep -n "^##" DESIGN.md`, then that range).
3. Inspect only the files the milestone touches: grep for the hooks you need, read line ranges. Do not re-read approved work.
4. Write into its PLANS.md section, briefly: requirements, acceptance criteria (each one checkable by a test or a screenshot within this milestone; anything that needs a later milestone goes into that milestone's criteria instead), files, dependencies, regression risks and edge cases. If it is too big for one builder brief, split it into M<x>.<y>a/b.
5. Set STATUS.md "Current milestone" to "M<x> in progress (builder)". Commit the doc change; do not push.
6. Brief the `builder` agent (Agent tool, subagent_type builder, in the background). The brief carries the spec, not the conversation:
   - The milestone id and "read CLAUDE.md, STATUS.md and PLANS.md M<x>".
   - Exact requirements and acceptance criteria; files and line hooks you found; behaviour to keep unchanged.
   - Tests to add or extend, the shots script and the resolutions, and the perf check if the milestone adds scenery, NPCs or per-frame work.
   - "Run `bash tools/test.sh <new suites>` and `--quick`; report in the builder report format."
7. While it builds, stay idle (no polling). On its report, run `/milestone-qa`.
