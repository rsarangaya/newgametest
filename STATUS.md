# STATUS

Where the game stands. Newest first; update with every change. The long log from the ComboTest days is in `history/`.

## 2026-12-09: fast travel by town signposts

- PLANS.md: no watchtowers or waystones. Each settlement has a signpost at its entrance; reaching it registers the settlement and fast travel lands there. The map fills in as you explore.

## 2026-12-09: plan for the isekai open-world RPG

- **PLANS.md** written: the game is now an isekai open-world action RPG. It covers regions that unlock with progress, towns and shops, the guild, quests, economy, levelling, stats and resistances, skills, magic, party, mounts and weapons, plus the art direction, a vetted list of free (CC0) asset packs and a phased roadmap.
- Old STATUS and PLANS moved to `history/`.

## What exists (phase 0, the foundation)

Live at https://rsarangaya.github.io/newgametest/ (GitHub Pages from `main` `/docs`).

| Area | State | Where |
|---|---|---|
| Movement | Apex-style: sprint, slide with boost, slide jump, air strafing, coyote time, jump buffer, wall climb, mantle, wall kick, jump pads | `godot/scripts/player.gd` |
| Camera | Over the shoulder, wall collision, speed FOV, landing dip, first-person toggle (V) | `godot/scripts/cam.gd` |
| Look | Cel shading with violet shadows and rim light, ink outlines, anime sky, screen pass with speed lines | `godot/shaders/` |
| Player | VRoid: AvatarSample C's face and hair in HairSample Male's hoodie outfit, blinking | `godot/models/player.glb`, `tools/blender/make_player.py` |
| Animation | Procedural poses on the VRoid skeleton: run (hip sway, counter-rotation, foot roll), slide, jump/fall, climb, mantle, landing squash | `godot/scripts/character.gd` |
| NPCs | 10 VRoid NPCs in outfits (police, office worker, elderly, child, student, jogger, shop clerk, skater) wandering the plaza and paths | `godot/scripts/npc.gd`, `tools/blender/make_outfits.py` |
| Level | A test island: plaza, fountain, houses, sky deck and ramps, spire, climbing wall, floating islands, castle and mountains as backdrop; merged into chunked meshes | `godot/scripts/level.gd` |
| Water | Gerstner-wave ocean ported from ComboTest (ripples, sky reflection, glint, shore foam) | `godot/shaders/water.gdshader` |
| HUD | GTA-style: rotating minimap with blips, health/armour/special bars, cash, help box, subtitles, "Ya dead idiot" | `godot/scripts/hud.gd` |
| Sound | ZzFX port, 12 generated effects | `godot/scripts/zzfx.gd`, `sfx.gd` |
| Performance | ~106 meshes for the level, 2 shadow splits, adaptive resolution, NPC models about 15k triangles | |

**Placeholders, to be replaced by the plan:** the island and plaza (becomes Aldwick and the Meadowlands), the modern NPC outfits (become fantasy townsfolk), the cash bonuses for stunts (become the real economy), the GTA HUD's armour bar (becomes MP or stamina).

**Known issues:** NPCs are not solid; NPCs do not react to the player; mouse look has not been tried in the preview pane (it works with pointer lock in a normal browser).

## How to build and publish

1. `godot --headless --path godot --export-release "Web" build/index.html` (Godot 4.3, single-threaded web export).
2. Copy `godot/build/index.*` into `docs/`, rename `index.pck` to `index-<commit>.pck`, and point `"mainPack"` (and its `fileSizes` key) in `docs/index.html` at it.
3. Commit and push `main`; Pages rebuilds in about a minute.

Characters: `blender --background --python tools/blender/make_player.py -- <vrm_dir> <out_dir> export godot/models` (same for `make_outfits.py`); the VRoid source files come from github.com/madjin/vrm-samples.

Checks: `godot --headless --path godot -s res://tests/movetest.gd --fixed-fps 60` (movement), `tests/perf.gd` (mesh counts), `tests/sfxtest.gd` (sounds), `tests/npctest.gd` (NPC speeds).

Debug flags in the page address: `?at=x,y,z,yaw,pitch`, `turn=1`, `rot=deg`, `shot=1`, `close=1`, `watch=n`.
