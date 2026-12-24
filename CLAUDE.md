# CLAUDE.md

Isekai open-world action RPG in **Godot 4.3** (GDScript, Compatibility renderer), played in the browser from GitHub Pages and as a Windows .exe. Anime cel-shaded look, Apex-style movement, class system at the core.

## Where things are

- `STATUS.md`: the current state (milestone, known bugs, performance). Read first, every session.
- `PLANS.md`: milestones with requirements and acceptance criteria. Read the current milestone's section only.
- `DESIGN.md`: the full game design. Never read whole: `grep -n "^##" DESIGN.md`, then read the one section a milestone names. Code comments citing `PLANS.md "<Section>"` mean DESIGN.md.
- `history/`: old logs. Grep only, never read whole.
- `godot/scripts/`: all game code. `godot/tests/`: test suites (`*test.gd`) and screenshot scripts (`*shots.gd`). `godot/models`, `godot/assets`, `godot/shaders`.
- `tools/blender/`: Blender scripts that build models. `tools/test.sh`, `tools/deploy_web.sh`: see below.
- `docs/`: the deployed web build (GitHub Pages). Only `tools/deploy_web.sh` touches it.

Script map (grep inside a file before reading it; most are 300 to 2,000 lines):
- Core: `main.gd` (scene setup, input actions), `player.gd` (movement, combat, arts, state), `character.gd` (animation), `cam.gd`, `stats.gd` (stats, XP, class growth), `savegame.gd` (save format, VERSION), `settings.gd`.
- World: `world.gd`, `level.gd` (terrain, scatter culling), `town.gd`, `outskirts.gd`, `interior.gd` (building interiors), `props.gd`, `npc.gd`, `standee.gd` (NPCs that stand and act).
- Combat: `monster.gd`, `projectile.gd`, `arts.gd` (class arts data), `magic.gd` (tiers), `spellfx.gd`, `fx.gd`, `lash.gd`/`tamer.gd` (Tamer).
- Data (pure, no nodes): `classes.gd`, `items.gd`, `gear.gd`, `armour.gd`, `loot.gd`, `shops.gd`, `upgrades.gd`, `church.gd`, `quests.gd`.
- UI: `hud.gd` (HUD, window toggles and their modal rules), `menu.gd`, windows `bagview.gd`, `shopview.gd`, `churchview.gd`, `questview.gd`, `mapview.gd`/`mapdraw.gd`, `guild.gd` (guild hall and registration), `icons.gd`.
- Sound: `sfx.gd` + `zzfx.gd` (all sound generated, no audio files).

## Conventions

- Tabs; short comments that say why. Small helpers. Match the file around you.
- Content is data: new quests, items, shops, classes go in the data scripts, not in code paths.
- New windows copy the shopview/churchview pattern: freeze the player, free the mouse, Esc or the talk key closes, Esc first answers an open question, never open over another window (hud.gd).
- UI style: deep-blue glass panels, gold trim, Cinzel headings (DESIGN.md "Technical plan").
- Save: add optional keys and load old saves without them; bump `savegame.gd` VERSION only for a real format change.
- `var x := <Variant expression>` is a parse error in Godot 4.3: write the type.
- Some files are CRLF: keep each file's line endings.
- Sound is ZzFX only. Assets are CC0 or compatible, credited in README.md and `credits.gd`; downloads need the owner's go-ahead.

## Constraints

- **Web performance is GPU-bound** (Intel UHD about 15-20 fps). Keep switched-on scatter MultiMeshInstance3D nodes well under 600 (more draws a blank world on the web). About 25 animated characters on screen, 15k-triangle models.
- `docs/index.html` carries a WebGL patch (from `export_presets.cfg`); deploys copy the page, not only the pck.
- **Test safety (a test run once wiped the owner's save):** one Godot at a time, in the foreground, always `--quit-after`, never force-kill or TaskStop Godot. Tests run with `-s res://tests/...` use `user://test/` (`_path()` in savegame.gd and settings.gd); never point a test at the real save.
- Do not change working mechanics without a requirement in PLANS.md.

## Run and test

- `bash tools/test.sh <names>`: runs suites one at a time, prints one line each (PASS/FAIL, time, summary). Logs and screenshots are in `godot/build/testlogs/`. On a failure, grep the log for `FAIL|SCRIPT ERROR`; do not read whole logs.
- `bash tools/test.sh --quick` (class, hud, menu, guild, quest, bag; about 4 min) and `--all` (18 suites, about 15 min).
- **Long runs without losing the turn:** a Bash call can wait at most 10 minutes, so run the full set as two foreground calls with `timeout: 600000`: `bash tools/test.sh class hud menu guild quest bag map shop church` and `bash tools/test.sh smith equip armour interior tamer whip roll roll2 bugfixes`. Do not end the turn while a test runs in the background.
- **Flaky tests:** a failure that passes on a rerun is run a third time. In a suite the milestone did not touch, record it in STATUS.md "Known bugs" (suite and check) and go on. In the milestone's own tests or code, it is a REVISIONS issue: tests wait on frames or events, never on fixed real time.
- Godot path: `G="$(bash tools/test.sh --godot)"` (override with the `GODOT` env var). Parse-check after an edit: `"$G" --headless --path godot --check-only -s res://scripts/<file>.gd`.
- Screenshots: run the feature's `tests/<name>shots.gd -- <dir>`; look at the PNGs with Read.
- Performance: `tests/perf.gd` (counts), `tests/perfprobe.gd` (frame time), `tests/webbench.js` in the browser pane (`.claude/launch.json` "godot-web").
- Deploy (after approval only): `bash tools/deploy_web.sh`, commit `docs/`, push.

## Milestone workflow

Roles: **Opus** (the main session) plans, reviews and approves; **Sonnet** (the `builder` agent, `.claude/agents/builder.md`) implements, tests and optimizes, including every fix found in review. The main session never edits game code, tests or tool scripts; it diagnoses and sends the cause back to the builder.

1. **Plan** (`/milestone-start`): read STATUS.md and the milestone in PLANS.md, inspect only the files it touches, write requirements, acceptance criteria and regression risks into PLANS.md, then brief the builder.
2. **Build, test, optimize** (builder): implement to the brief, run the named tests plus `--quick`, take screenshots, check frame cost, report with evidence.
3. **QA** (`/milestone-qa`, Opus): independent. Review the git diff, rerun the tests yourself, look at the screenshots and the running game, and check visual defects (clipping, floating, layering, overlap, alignment, other resolutions). UI covering characters, other UI or text is a defect to fix now, not polish (owner, 2026-12-24); "polish" is art quality only. Report **APPROVED** or **REVISIONS REQUIRED** (issues with severity and the fix). Anything not checked is written down as unverified, never as passed.
4. **Corrections**: send the findings to the builder (SendMessage to the same builder when it still has context), then QA only the corrections.
5. **Complete** (`/milestone-complete`, only after APPROVED): update STATUS.md, mark the milestone done in PLANS.md, deploy, commit, push, name the next milestone.

Never push or deploy work that has not been reviewed. Ask the owner only for real decisions (design choices, downloads, money); requirements already written in the docs are not questions.

**Sizing:** not everything needs the full loop. Say the size in one line before starting.
- **Fix** (1-2 files, no new feature) and **Small** (a contained feature or visible change, up to about 5 files): `/quickfix`. The builder changes and tests; Opus reviews the diff and the touched suites; commit, deploy, push.
- **Milestone** (new systems, save-format changes, more than about 5 files): the full loop above.
- Size up when a change touches the save format, `player.gd` movement or combat, or grows past its size.

## Autopilot (owner, 2026-12-17: "i dont need to tell you to continue you just do it")

After `/milestone-complete`, carry straight on to the next milestone without being asked:
1. Start a fresh session for it (start_session, initiation "user_asked" under this standing instruction, context "fresh", use_worktree false, prompt `/milestone-start`, background: "Autopilot: next milestone from PLANS.md, see CLAUDE.md"). Then end this session's turn with the short report.
2. If the app refuses to start a session, try once more; if it still fails, stand by (report and wait). Never run the next milestone in the same session (owner, 2026-12-18).
3. Owner messages come first: answer them, then resume. Play-test reports go through `/quickfix` between milestones.

Stop and ask the owner only when: a real decision is needed (design not in DESIGN.md, downloads, money); QA has sent the same milestone back 3 times; a Godot run hangs; or a phase in the Roadmap is finished (give a short play-test list, then go on to the next phase unless the owner says otherwise).

## Context economy

- One milestone per session (quick changes may share one). Start fresh; load STATUS.md, the milestone section of PLANS.md and the files it touches, nothing else.
- Use `git diff`/`git diff --stat` to focus reviews; grep before reading; read line ranges of big files.
- Keep STATUS.md short: replace lines, do not append logs. Small edits to docs, not rewrites.
- Short replies and short reports; no repeating finished analysis.

## Git

- Work on `test2`; publish with `git push newgame test2:main` (repo rsarangaya/newgametest, Pages from `/docs`). `origin` is the old ComboTest repo: do not push there.
- Git has no identity on this machine: always commit with `git -c user.name=Claude -c user.email=noreply@anthropic.com commit ...` (the author of every commit here), or the commit fails. Commit before `tools/deploy_web.sh`: it names the pack after HEAD and refuses to run with uncommitted changes.
- One commit for the milestone code with its STATUS/PLANS update; a separate "Deploy ... web build (index-<commit>.pck)" commit for `docs/`.
