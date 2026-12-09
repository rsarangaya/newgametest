# STATUS

Where the game stands. Newest first; update with every change. The long log from the ComboTest days is in `history/`.

## IN PROGRESS: Phase 1 (combat core). Resume from here.

Working rules (from the owner): after each major build, play-test as a player with real mouse and keyboard in the browser, hunt every kind of bug (visual, feature, clipping), then test performance, then move to the next step. Update this file and PLANS.md after every update; work from these files, not from chat history.

Done so far:
- Downloaded CC0 packs (from OpenGameArt; itch.io blocks automated access) to the scratchpad: Quaternius Universal Animation Library (standard, 46 clips), Cute Animated Monsters Aug 2020 (21 FBX: Alien, Alien_Tall, Bat, Bee, Cactus, Chicken, Crab, Cthulhu, Cyclops, Deer, Demon, Ghost, GreenDemon, Mushroom, Panda, Penguin, Pig, Skull, Tree, YellowDragon, Yeti), Animated Monster Pack 2018 (Bat, Dragon, Skeleton, Slime; FBX/Blend), Animal Pack Vol.2 (Cat, Dog, Eagle, Piranha, Wolf; FBX). Re-download from opengameart.org if the scratchpad is gone (wait between files, it rate-limits).
- `godot/assets/anim/ual_standard.glb` (+ LICENSE-ual.txt). Clips: A_TPose, Crouch_Fwd_Loop, Crouch_Idle_Loop, Dance_Loop, Death01, Driving_Loop, Fixing_Kneeling, Hit_Chest, Hit_Head, Idle_Loop, Idle_Talking_Loop, Idle_Torch_Loop, Interact, Jog_Fwd_Loop, Jump_Land, Jump_Loop, Jump_Start, PickUp_Table, Pistol_*, Punch_Cross, Punch_Enter, Punch_Jab, Push_Loop, Roll, Roll_RM, Sitting_*, Spell_Simple_Enter/Exit/Idle_Loop/Shoot, Sprint_Loop, Swim_Fwd_Loop, Swim_Idle_Loop, Sword_Attack, Sword_Attack_RM, Sword_Idle, Walk_Formal_Loop, Walk_Loop. No bow/axe clips (only one sword attack).
- Humanoid retarget on import: `godot/retarget/vroid_bonemap.tres` and `ual_bonemap.tres` (BoneMap to SkeletonProfileHumanoid), set in the `.import` files of ual_standard.glb (PATH:Rig/Skeleton3D) and every models/*.glb (PATH:<root>/Skeleton3D). Verified: skeletons become `%GeneralSkeleton` with profile bone names (Hips, LeftUpperArm...); clip tracks target `%GeneralSkeleton:<bone>`.
- `godot/scripts/character.gd` edited (NOT yet tested): BONES use profile names; shared clip library from UAL on an AnimationPlayer inside each model (Root tracks removed = no root motion; *_Loop and Sword_Idle looped); `_clips()` picks idle/walk/jog/sprint (speed-scaled), crouch, jump start/loop/land, and actions requested by the driver via `action` + `action_id` (attack, attack2, heavy, roll, hit, spell, death, interact, talk); slide/climb/mantle fall back to the procedural poses (AnimationPlayer.active = false).

- Clip-driven character runs without errors (headless). Note: the importer drops the _Loop suffix (Idle, Walk, Jog_Fwd, Sprint, Jump, Crouch_Fwd...) and loops those clips itself.
- Collision layers: 1 world, 2 player (mask 1|3), 3 characters (NPCs now CharacterBody3D capsules r 0.3, mask world+player+characters; monsters will use it too). Player mantle/climb rays, the room check and the camera ray test the world only; jump pads detect players and characters. NPC test and movement test unchanged.

Next steps, in order:
1. Tune clip speed scales in the browser (feet sliding): walk 1.45, jog 4.3, sprint 7.4 m/s per clip are guesses.
3. Stats on player and monsters (HP, MP, stamina, level, XP, STR/VIT/AGI/DEX/INT/MND/LUK, resistances), status window (Tab).
4. Sword combat: light combo, heavy, dodge roll (i-frames), block, lock-on; sword model on RightHand (BoneAttachment3D); damage numbers; hit reactions.
5. Monsters: convert FBX to glb in Blender (slime, wolf, goblin-like: GreenDemon/Demon, skeleton, bat; Yeti/Cyclops as a big one), wander/notice/chase/attack AI, health bars, XP and loot.
6. HUD: HP/MP/stamina bars, level and XP, lock-on reticle.
7. Play-test with real input in the browser pane (click to focus; drag-to-look fallback still to add since pointer lock fails in the pane), fix bugs, check performance, deploy to docs/.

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
