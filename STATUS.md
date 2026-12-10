# STATUS

Where the game stands. Newest first; update with every change. The long log from the ComboTest days is in `history/`.

## NEXT: Phase 2 (classes and gear). Resume from here.

The owner made the **class system** the core of the game (2026-12-09, "very important"). PLANS.md "Classes" has the design: start as Wanderer, register at Aldwick's guild (appraisal crystal, aptitude grades S–F), 8 base classes (Warrior, Knight, Ranger, Mage, Cleric, Rogue, Monk, Tamer) with stat growth, weapon proficiency, armour weight, passive, signature arts and their own moveset; tier-2 advanced classes (level 20, rank D, exam), tier-3 masters (level 40, rank B), hidden classes, subclass from tier 2, class change at the guild. The roadmap was reordered: Phase 2 = classes and gear, 3 = money and shops, 4 = guild and quests, 5 = magic and skills (full trees, promotions), 6 open world, 7 mounts, 8 party, 9+ more world.

Also decided 2026-12-09: **shops sell every class's gear** (stock depends on town and region; items your class is proficient with are marked). PLANS.md has a new **"Isekai tropes to build in"** section (researched): the arrival and goddess with a chosen cheat skill, status window and system messages, the guild registration scene and guild card, appraisal, item box, the secretly broken "useless" skill, skill evolution and fusion, titles, magic stones, a tamed slime partner, races, Demon Lord and a rival summoned Hero party, party betrayal, Earth recipes (modern knowledge), slow-life home, floor dungeons, monster stampedes, the tavern bully; slavery and fan-service humour left out on purpose. Phase 2 now includes the registration scene, guild card and system-message feed.

Suggested order for Phase 2: (1) ~~`classes` data file and class fields on `stats.gd`~~ done 2026-12-09; (2) ~~Wanderer start and the guild registration~~ done 2026-12-09 (see below; the hall still has no interior, the desk stands outside it); (3) **next:** download weapon models and extra animation clips (Quaternius Medieval Weapons, Universal Animation Library 2 / KayKit Adventurers animations) and retarget; (4) per-class movesets and first arts, one class at a time (Warrior and Knight first, since sword combat exists); (5) inventory and equipment slots; (6) class outfits in Blender; play-test each class.

Also decided 2026-12-09: the **cheat skill stays modest** (limits to be decided later); the **opening chapter's quests are easy** (herbs, slimes, a delivery, bats and rats, goblin scouts); the **adventurer ranks F–S** are a full system in PLANS.md (guild points, exams, what each rank unlocks). **All sound is ZzFX** (generated in `sfx.gd`, no audio files), menus included; music later with ZzFXM or similar.

Open follow-ups from the environment pass: NPCs are now the biggest draw-call cost (~220 character surfaces × outline × 2 shadow splits ≈ 850 of the ~1.2–1.4k calls in town): turn off shadow casting on hair/accessory meshes, or merge NPC meshes; the open fields are still flat (rolling hills planned for Phase 6); the parkour slopes (grass wedges) are still plain primitives; web frame rate still not measured in a visible browser.

## 2026-12-09: Money is gold; fantasy character models researched (deployed `docs/index-94bdf96.pck`) (owner: "look for character models that are more fantasy... also change $ to gold")

- **Gold:** the HUD shows "15 G" in gold (was "$15" in white), bonuses "+10 G", kill popups "+12 XP   +3 G", the inn "5 gold a night", the title's Load line "... · 15 gold". `player.money` keeps its name.
- **Fantasy models: researched, nothing downloaded yet** (downloads need the owner's go-ahead). Best fit: Quaternius **Modular Character Outfits – Fantasy** (CC0, Nov 2025, 12 outfits / 62 parts, glTF, humanoid rig compatible with the Universal Animation Library we already use) on **Universal Base Characters** (CC0, Aug 2025, 6 bodies, 20 hairstyles, ~13k tris, tested on Godot 4.3); part of each kit is free (not itemised). Stylised, not anime. Alternatives: pixiv's CC0 VRoid AvatarSample D–G (OpenGameArt; tagged elf/demon but mostly modern clothes), Quaternius LowPoly RPG Characters (CC0, older, low-poly), 100Avatars (CC0 VRM, low-poly, mostly not fantasy). Options and the open question are in PLANS.md ("Open questions") and the asset table.
- Checks: interior and combat-fx tests pass (money shown as gold).

## 2026-12-09: Enterable buildings with people inside; dynamic combat (deployed `docs/index-54833cd.pck`) (owner: "make all the buildings that are interactable buildings that you can enter... npcs inside and stuff. also make combat more dynamic, bland at the moment")

- **Interiors** (`scripts/interior.gd`, after ComboTest's `src/interior.js` + `game.js enterBuilding/leaveBuilding`): four plaza houses get a front door (plank door, frame, handle), a hanging sign with the name and a lantern: **Adventurer's Guild** (house_hall, 300°), **Aldwick Goods** (house_shop, 150°), **The Sleeping Slime** inn (house_long, 210°), **Ironhand Smithy** (house_timber, 30°). At a door "E  Enter <name>": fade to black, the outside world is hidden and frozen (every main child except player, rig, camera and interiors: level, sun, NPCs, monsters; monsters respawned while inside are caught too), the minimap hides, a system message names the place, and the player stands inside the door. "E  Leave" at the inner door puts you back in front of the building. Rooms are built once at start at x 600+, y 80 (hidden, processing off), each a timber-and-plaster shell (plank floor, stone footing, beams, posts, daylight windows, warm omni lights; textures from `assets/village/tex/`, triplanar).
  - Guild hall: the whole guild desk (`guild.gd`: sign, counter, receptionist, crystal, quest board, two onlookers) now stands at the back of the hall (`guild.setup(..., anchor, towards)`, `top_level` because its props use world coordinates); banners, a red runner, a chandelier, a weapon rack, and two tables of adventurers chatting (Sitting_Talking) with tips ("Wolves hunt in packs", "Slimes shrug off blunt hits").
  - Aldwick Goods: counter with potions and scales, open shelving of potions, bread and sacks on three walls, barrels, crates, a rug; the shopkeeper (talks: the supply wagon's late) and an old lady browsing the shelves (walks a route, elderly gait).
  - The Sleeping Slime: a bar with bottles and stools, the innkeeper (**E: rest for 5 coins: full HP/MP and the game is saved**, with a fade), a flickering fireplace, three tables (patrons chatting), a girl dancing by the fire, the barmaid walking between the tables.
  - Ironhand Smithy: brick forge with glowing coals and a hood (flickering light), anvil, racks of blades, workbench, quench barrel; the blacksmith hammers every 1.6 s (swing, sparks, `clang`), the apprentice works the bellows (Push loop).
  - People: `scripts/standee.gd` (moved out of guild.gd): a character.gd driver that stands, holds a looping clip (`loop_clip`: Sitting_Talking, Dance, Push...; new hook in character.gd `_clips`), or walks a route stopping at each point; speech bubbles; `title` + `lines` = "E  Talk to the innkeeper" cycles its lines. No shadows, hidden past 40 m.
  - Prompts: `hud.offer(text)` each frame (the first offer wins) instead of guild.gd writing `hud.prompt`. Saving inside saves the spot outside the door (`player.outside_spot`). Respawning while inside gives the world back. New ZzFX: `door`, `clang`.
  - Not yet: buying (shop UI and stock, Phase 3), smith upgrades, opening hours, a church; the seated `Sitting_Idle` clip sits too high for the stools, so everyone seated uses Sitting_Talking; the shopkeeper model is the office worker until shop outfits exist.
- **Combat** (`player.gd _combat` and helpers, `monster.gd`, `cam.gd`, `fx.gd`, `hud.gd`):
  - **4-hit combo** (×1.0/1.1/1.25/2.0; the 4th is a heavy finisher that knocks back 8 m/s and launches 5.5 m/s). Pressing during a swing **queues** the next hit, which starts at 60% of the swing, so mashing flows. **Magnetism:** each swing picks the enemy in the direction you push (or face) within 5 m (or the lock-on target) and **lunges** to reach it (speed from the gap). Light hits only nudge (1.3–2 m/s) so the next one still reaches.
  - **Charged spin:** keep holding attack after a swing: charges (blue sparks, gold and a chime when full at 0.9 s), release for a 360° spin (up to ×2.8, knockback 10, launch 6.5) with a double arc and a ring. **Plunge:** attack in the air more than 1.8 m up: slam down at 26 m/s, shockwave (radius 3.6, ×1.9, launch 6), ring, dust, `slam`; no fall damage. **Slide kick:** attack while sliding: for 0.38 s everything along the slide is launched (7.5 m/s). **Air attacks** (×1.1, lift 4.5, a small hop) keep launched enemies up. Dodge now cancels the end of a swing or a charge.
  - **Parry:** block within 0.25 s of the blow landing: no damage, "PARRY", the attacker staggers 1.3 s (`monster.parried()`). **Perfect dodge:** roll within the first 0.22 s before the blow lands: 0.75 s of slow motion (time ×0.3), "PERFECT DODGE", +15 stamina. Both open a **counter** for 1.8 s: the next hit crits for ×1.5.
  - **Feel:** hit-stop (time ×0.05 for 0.05 s, 0.1 s on heavy/crit hits, 0.14 s on a parry; `player._process` drives `Engine.time_scale` in real time; pausing resets it), **screen shake** (`player.shake` trauma, decayed in cam.gd), crescent **slash arcs** per swing tilted per combo step (`FX.slash`), **spark bursts** on hits (`FX.burst`), **shockwave rings** (`FX.ring`), a **hit counter** ("7 HITS", pops per hit, 2.5 s window), new sounds `swing`, `hit`, `slam`, `parry`, `slowmo`.
  - **Monsters:** `take_hit(..., push, lift)`: knockback and launch (big ones only flinch at push > 6), a squash-and-stretch pop on every hit, longer stagger on harder hits, staggered/launched enemies slide and fly (less grip), killing blows send them flying; a red **"!"** pops over a monster as it starts an attack (the cue to parry or dodge); health bars hide when knocked right into the camera.
- Checks: new `tests/interiortest.gd` (windowed, real keys: each door's prompt, enter, world hidden, talk, rest at the inn costs 5 and heals, leave prompt, back outside: 20/20) and `tests/combatfx.gd` (windowed, real keys against tough spawned goblins and a wolf: mash = 4 hits and a launch, held spin hits 4 of 4 round you, plunge hits both with no fall damage, slide kick launches, parry, perfect dodge, time scale back to 1: 10/10). `guildtest` updated (enters the hall first): 23/23. Movement, combat (now clears all 5 slimes), class tests pass; `menutest` 14/14, the real save and settings byte-identical before and after.
- Perf: the guild's characters now only exist inside the hall; town views within noise of no-interiors runs (town square 88–104 vs 96–111 fps, +50 draw calls for the doors and signs).

## 2026-12-09: Phase 2 step 2: guild registration, guild card, system messages (deployed `docs/index-bd0afa0.pck`)

- `scripts/guild.gd` (added by `main.gd`): the **Adventurer's Guild desk** in front of the guild hall (house_hall at 300° round the plaza, NE of the fountain; the hall itself is solid, no interior): counter, "ADVENTURER'S GUILD" sign on posts, a quest board ("QUESTS (soon)"), the **appraisal crystal** (a six-sided gem on a pedestal that turns, bobs and glows), the receptionist (shop-clerk VRoid) and two adventurers loitering (police officer and skater models until class outfits exist). All have colliders. A newcomer walking up gets "A fresh face. Here to register?" from an onlooker.
- **Registration** (walk up, prompt "E  Talk to the receptionist", new rebindable action `interact` = E): welcome -> name for the card (LineEdit, default "Traveller") -> "Touch the crystal": the camera stays, the player turns to the crystal, it cycles colours for 3 s (ZzFX `crystal`), then settles on the best grade's colour; **A flares** (sparks, `flare` sound), **S flares and cracks** (bright crack lines); the onlookers react above their heads by grade ("An S?! At registration?", "Hah, it barely lit up.") -> the **appraisal window**: all 8 base classes with their grade (coloured S gold ... F red), details of the picked one on the right (role, main stats, growth, multipliers, weapons, armour, passive, first arts, tier-2 branches, the +2 bonus) -> "Choose X" -> confirm -> `set_class(id, grade)`, HP/MP/stamina refilled, **guild card** (rank F; name, class and class level, aptitude, rank title, level, guild points, monsters defeated, registration date) and system messages. Talking to her again shows the card. Esc closes the window without pausing. While the window or the reading is up, `player.ui_lock` stops moving, jumping, fighting, camera drag, and the mouse is free; `hud.ui_open()` keeps main.gd from pausing or recapturing the mouse.
- **System-message feed** (`player.system(text)` -> `hud.gd _feed`): blue isekai boxes "[ Class acquired: Knight ]" stacked on the right under the cash, above windows (own CanvasLayer 14), ~4.5 s each. Level ups post "Level up! You are now level N (+3 stat points)".
- Status window: a guild line ("Guild rank F  Aria", or "Not registered: see the receptionist..."). Controls box lists Talk / use. Save format v3: `name` and `guild` (with the crystal's grades in `guild.apt`).
- Not yet: the class's starter weapon and outfit (the receptionist says the gear "is still being prepared"; steps 3 and 6), so every class still swings the sword (a Mage hits at 70% with it); class change (Phase 4); the guild hall interior; aptitude thresholds still give mostly S or F (a seasoned sword fighter rated Warrior S, Knight S, Monk B, the rest D–F).
- **Perf:** the three guild characters cost ~15 fps natively when in view (town square 92 vs 110 fps without them; other views within noise). Done to keep it there: two onlookers not three, no shadow casting and hidden past 40 m, animation frozen when the player is over 30 m away, the crystal's light only on during a reading (in the Compatibility renderer a light redraws everything it touches). Same root cause as the NPC follow-up above (VRoid characters ≈ 60 draw calls each).
- **Test fix:** `tests/menutest.gd` used to delete the real `user://save.json` and `settings.cfg` and leave Move forward rebound to K; it now backs both up and puts them back. (Earlier runs had left fwd=K in this PC's desktop settings; reset to W. The web build keeps its own settings in the browser, so it was not affected.)
- Checks: new `tests/guildtest.gd` (windowed, real keys and clicks: walk up, prompt, E, controls locked, Register, type "Aria", Continue, touch the crystal, S flare, onlookers react, pick Knight, register, feed, Close, card again, Esc, status window, save/load round trip with the real save backed up) 22/22 pass. `classtest` pass, movement and combat tests unchanged, `menutest` 14/14 with the user's files byte-identical before and after.

## 2026-12-09: Phase 2 step 1: class data and class stats (deployed `docs/index-6a84291.pck`)

- `scripts/classes.gd`: the class data (no code per class). Wanderer (tier 0) plus the 8 base classes, each with role, main stats, growth per level (3 points: Warrior +2 STR +1 VIT, Knight +2 VIT +1 STR, Ranger +2 DEX +1 AGI, Mage +2 INT +1 MND, Cleric +2 MND +1 VIT, Rogue +1 AGI/LUK/DEX, Monk +2 AGI +1 STR, Tamer +2 LUK +1 MND), HP/MP/stamina multipliers (Knight 1.35 HP, Mage 1.5 MP, Monk 1.25 stamina...), weapon kinds, heaviest armour, passive, signature arts, the two tier-2 branches, starter kit, and aptitude weights. Also the 16 advanced classes (with their master class names), tier requirements, and the hidden classes with their conditions.
- `Classes.aptitude(stats, play)`: the appraisal crystal's grades S–F per base class, from the stat lean (main stats above the average) plus play counters on a log scale (hits, kills, blocks, dodges, slides, climbs, spells, talks, km walked). Thresholds in `grade()`; tune once the registration scene exists.
- `stats.gd`: `cls` and `class_levels` (each class keeps its own level and XP; the current class gains the same XP as the character); `set_class(id, grade)` (S/A grade: +2 to the first main stat; growth already gained and stat points stay); growth added on level up; HP/MP/stamina multipliers; `proficiency()` (class weapons 100%, others 70%, Wanderer 85% with anything; applied in the damage roll); armour weight (`over_armoured()`, `move_mult()` 0.9, stamina regen ×0.7); stat passives wired: Battle Spirit (up to +30% ATK as HP falls), Guardian (blocking stamina ×0.6, used in `player.gd`), Hawk Eye (+5% crit), Shadow Step (+3% crit), Mana Flow (MP regen ×1.6), Blessing (`heal_mult()` 1.2, for when healing exists). Monsters have no class, so none of it applies to them. Not yet wired: Flow, Beast Bond, taunts, backstab, drops (need movesets and systems from later steps); `move_mult()` is not used by the player yet (no armour items).
- Player: starts as **Wanderer** with a sword (`weapon_kind`), so sword damage is 85% until registering; `player.play` counts what the crystal reads. Status window shows the class (and class level) and passive. Save format v2 adds class, class levels and play counters (v1 saves load as Wanderer); the title's Load line shows the class.
- Checks: new `tests/classtest.gd` (headless, 33 checks pass: growth, multipliers, proficiency, armour, passives, class levels kept across class changes, aptitude, branch links). Combat test kills slimes and levels up as Wanderer; movement test unchanged; `menutest.gd` 14/14 (save/load with the new format).

## 2026-12-09: Slide: trailing hand planted on the ground (deployed) (owner: "make it look like his hand is touching the ground... no one slides like that")

- The left hand hovered by the hip. Now (`character.gd` POSES "slide") the left arm reaches straight down beside and slightly behind the hip (upperarm.L x -1.05, spread 0.3, forearm nearly straight) with the wrist bent back so the palm lies flat, fingers pointing back. The upper body leans onto that hand (hips/spine/chest roll 0.15/0.45/0.35) and the neck and head roll back (-0.4/-0.3) to keep the face level.
- Axis notes found while tuning: on this arm -x swings it back; because the torso is reclined, swinging it further back *raises* the hand, so the lean does most of the lowering. Positive roll on spine/chest leans toward the left hand.
- `tests/slideshots.gd` now also prints the left hand, left shin and hips height above the lead ankle (wrist ends at ankle level, ~8 cm). Movement test unchanged. Deployed `docs/index-e5475f6.pck`.

## 2026-12-09: Apex-style slide pose (deployed) (owner: "slide looks wonky, make it more like Apex Legends")

- Before: the lead leg kicked up above the hips, the hips hovered, the trailing leg trailed diagonally and the right arm was flung up by the face (a kick, not a slide).
- Now (`character.gd` POSES "slide"): hips about 40 cm off the ground and the body reclined ~45° (hips pitch 0.75 rad), lead (right) leg almost straight along the ground with toes up, trailing (left) leg folded with its shin flat behind (hurdler), neck and head pitched forward so the face stays level, right hand forward at shoulder height (weapon-ready), left hand low by the hip, a slight twist toward the lead leg. Rule of thumb in the comment: a leg's world angle = hips pitch + thigh angle (from straight down).
- `tests/slideshots.gd -- <dir>` (windowed): holds a slide and shoots it from the side (both), front three-quarter and behind with its own camera. Movement test unchanged. Deployed `docs/index-ba6c0fc.pck`.
- Possible polish later: a short entry/exit blend (drop into the slide, push back up), dust particles under the planted hand, a slight camera roll.

## 2026-12-09: GPU preference option (deployed)

- Options > Graphics > **Prefer high-performance graphics card** (on by default, saved as `high_gpu`), with "Drawing with: <card>" (the real WebGL renderer on the web, the Godot adapter name on desktop).
- Web: the head include's `powerPreference: 'high-performance'` request now honours the option (localStorage `isekai_gpu`). **Finding:** Chromium-based browsers on Windows ignore a page's powerPreference: the whole browser draws on the card Windows assigns it. This PC has an Intel UHD and an NVIDIA RTX A3000 Laptop GPU; the browser uses the Intel one, native Godot uses the NVIDIA one. So when the web build sees integrated graphics, the Graphics tab tells the player to set their browser to High performance in Windows Settings > System > Display > Graphics.
- Desktop (Windows) builds: besides Godot's own NvOptimus/AmdPowerXpress exports, `settings.gd apply_gpu_preference()` writes Windows' per-app GPU preference for the game's exe (HKCU\Software\Microsoft\DirectX\UserGpuPreferences, `GpuPreference=2;`), from the next launch; turning the option off removes it. Skipped when running from the editor.
- Deployed `docs/index-630c37d.pck`. Menu test 14/14.

## 2026-12-09: isekai-style menus, high-performance GPU (deployed)

- **Menu look** (owner: "fit the isekai aesthetic"): status-window panels (deep-blue glass, glowing blue edge, gold corner brackets, diamonds top and bottom, inner hairline), gold Cinzel title with a warm glow, "~ a tale of another world ~", gold dividers, an RPG-style gold diamond cursor on the hovered/focused choice, gold-edged hover, mana-blue sliders; behind every menu a slowly turning **magic circle** (rings, a band of runes, a hexagram with circles at its points, turning squares) and drifting blue and gold **mana motes**, with a vignette; windows fade in. Font: Cinzel (SIL Open Font License, `godot/assets/fonts/`, licence alongside).
- **High-performance GPU:** the web export's head include wraps `getContext` so Godot's WebGL2 context asks for `powerPreference: 'high-performance'` (checked in the browser: the context reports it). Godot's Windows build already exports the NVIDIA Optimus / AMD PowerXpress flags. A browser can still be pinned to the power-saving GPU by Windows (Settings > System > Display > Graphics); the game can't override that.
- The controls box hides when the pause menu opens. Menu test 14/14. Deployed `docs/index-035577a.pck`.

## 2026-12-09: start menu, options, save/load, shortcut guard (deployed)

- **Title screen** (`scripts/menu.gd`): Start Game, Load Game (greyed out without a save; shows level, coins and date), Options, Exit; a camera circles Aldwick behind it. The game is paused under every menu.
- **Pause menu** (Esc, or when the browser releases the pointer): Resume, Save Game, Load Game, Options, Quit to Title, Exit Game. New game and load after play reload the scene (`Engine` meta "boot").
- **Options**: Controls (every action rebindable: click, press a key; a clash swaps keys; mouse sensitivity; reset), Sound (master, effects, mute; an "Effects" bus), Graphics (Low/Medium/High: shadows, MSAA, grass; fullscreen; automatic resolution). Saved in `user://settings.cfg` (`scripts/settings.gd`). The HUD's controls box shows the current keys.
- **Save/load** (`scripts/savegame.gd`): one slot, `user://save.json` (IndexedDB on the web): position, level, XP, points, stats, HP/MP/stamina, money. Extend it as systems are added.
- **Exit** really closes: the desktop build quits; on the web it calls `window.close()` (works when a script opened the tab, as in the app's preview) and otherwise stops the game and leaves a "game is closed" note.
- **Browser shortcuts** are blocked during play and allowed in menus (a capture-phase keydown guard: Ctrl/Alt/Meta combos, Tab, F1/F3/F5/F6/F7/F10/F12, Backspace, Space). Browsers never let a page block Ctrl+W, Ctrl+T or Ctrl+N in a normal window, so leaving mid-game asks "Leave site?" first; in fullscreen, the Keyboard Lock API (Chrome, Edge) catches those too.
- Menu sounds are ZzFX (`ui_hover`, `ui_confirm`, `ui_back`).
- Checks: `tests/menutest.gd` (windowed, real clicks and keys) 14/14 pass: boot to title, rebind and walk with the new key, Esc pause, save, resume, quit to title, load restores the spot. In the web build: the guard blocks Ctrl+B, Ctrl+S and Tab only while playing, Esc pauses, Save works, Exit closed the tab. Movement and combat tests pass (headless and the test windows skip the title). Deployed `docs/index-78385af.pck`.

## 2026-12-09: heads looking at the ground fixed (owner: "the head is facing the wrong direction")

- The clip pack's mannequin rests with a different spine posture from VRoid, so its spine rotations copied across hunched our characters forward; and its clips tip the head well down (Idle ~28°), fine on a faceless mannequin but an anime face stares at the ground.
- `character.gd _posture_fix`: when the shared clip library is built, every key of the spine and limb bones becomes K(parent)^-1 * key * K(bone), where K turns the VRoid rest segment onto the mannequin's, so posed segments match the mannequin's (checked: hips exact, upper chest within 4°).
- `character.gd _level_head`: the AnimationPlayer is advanced manually; after each frame of a locomotion clip the neck (35%) and head (75%) are turned back toward level. Attacks, hits and death keep the clip's head.
- `tests/sidebyside.gd` renders the mannequin and the player playing the same clip; `tests/headshots.gd` prints head and hips directions with front shots; `tests/postureprobe*.gd` check the correction. Tests pass. Deployed `docs/index-83fb201.pck`.

## 2026-12-09: deformed, weird-moving characters fixed (owner: "all the human characters are deformed and move weird")

- Cause: the VRoid models faced -Z, but Godot's humanoid retargeting (overwrite axis) assumes +Z (the character's left arm toward +X). Every retargeted clip flipped the arms (`tests/armprobe.gd`: the left upper arm pointed up on the player where the source clip points it down; `tests/hierprobe.gd` showed the left arm chain running toward -X). The earlier "fix silhouette" rest fixer on the models only hid it: arms sank into a ballooning hoodie.
- Fix: `tools/blender/vroid_export.py` turns the armature 180° before export (the importer bakes it into the rest), `character.gd` turns the model node back (`model.rotation.y = PI`), and the procedural poses (slide, climb, mantle, arms-down reference) use the mirrored skeleton axes. The rest fixer stays only on `ual_standard.glb`. Player and all 10 NPCs re-exported.
- The player's body skin under the hoodie and trousers is deleted at build time (`make_player.py`; neck and hands kept): the collarbones poked through the cloth.
- `tests/charshots.gd -- <dir>` (windowed): close-ups of idle (front and side), walk, sprint, run, slide, attack and NPCs. Movement, combat and NPC tests pass. Deployed `docs/index-09cd5ed.pck`.

## 2026-12-09: environment rework, deployed (owner: "doesn't fit the aesthetic and vibe")

- Fixed the striped house textures: `make_village.py` emptied and refilled the joined mesh's material list, which reset every face to the first material (one surface, wood trim on everything). It now points each piece at the shared base materials before the join. `tests/inspect_kit.gd` lists a model's surfaces and materials.
- Grass tufts smaller (0.35–0.7) and greener; most bushes recoloured green (`BushGreen`, the kit's bush leaves are autumn red; 20% stay red as accents); warmer cobbles.
- Fewer tree models (3 broadleaf + 2 pine) and 128 m cells for trees, rocks and bushes (64 m for grass and flowers).
- Kit textures capped at 512 px on import: web package 24 MB (was 32 MB with 1024 px, 17 MB before the kits).
- Native: 107–121 fps at all six `envshots` viewpoints. Movement, combat and NPC tests pass. Deployed `docs/index-a34a071.pck`.

How the environment is built:
- CC0 kits downloaded to the scratchpad (`assets/village/mvm`, `assets/nature/snm`) from OpenGameArt: Quaternius Medieval Village MegaKit and Stylized Nature MegaKit (standard). Re-download if the scratchpad is gone.
- `tools/blender/make_village.py` assembles 7 whole houses (cottage, small, timber, plaster2, long, hall, shop) and 3 props from the modular pieces into `godot/assets/village/*.glb` (no images); colour textures are in `assets/village/tex/`. `tools/blender/make_nature.py` exports trees (with `_far` low-poly copies), bushes, grass, flowers, rocks and pebbles to `godot/assets/nature/` (textures in `tex/`, import size limit 512).
- `scripts/props.gd` gives kit meshes shared cel materials by material name (leaves/grass/flowers are cut-outs; "Blossom" = pink cherry leaves via `tex_gray`).
- `level.gd`: kit houses round the square (+5 along the roads, wagon, crates, fences) with wall-box and roof-prism collision; cobbled square and stone fountain (`use_tri` world-mapped texture); dirt roads; sky deck, spire, climbing wall and arches in stone blocks; trees in groves (cherry near town) with trunk collision; 280 bushes, 70 rocks (convex collision), ~20k grass tufts, meadow flowers, pebbles; all batched as MultiMeshes per cell (128 m trees/rocks/bushes, 64 m grass/flowers) with visibility ranges. Grass ground uses soft patches (`pattern_soft`).
- Checks: `tests/envshots.gd -- <dir>` (windowed) shoots 6 viewpoints and prints fps, draw calls and triangles.

## Phase 2 notes

Working rules (from the owner): after each major build, play-test as a player with real mouse and keyboard, hunt every kind of bug (visual, feature, clipping), then test performance, then move to the next step. Update this file and PLANS.md after every update; work from these files, not from chat history.

How to play-test: `tests/playtest.gd` (windowed, not headless) is a scripted player that sends real key and mouse events, visits every camp, fights, blocks, dodges, dies, opens the status window, saves screenshots and prints fps, draw calls and triangles per phase:
`godot --path godot -s res://tests/playtest.gd -- <screenshot dir>`. Use it rather than the desktop app's browser pane: the pane is throttled to ~1–3 fps whenever the app window is not in view, so timing there is meaningless (it is fine for a quick "does the web build load" check). `tests/perfprobe.gd` switches parts off one by one to find what costs frame time; `tests/physprobe.gd` times move tests; `tests/tricount.gd` counts triangles by owner; `tests/inspect_mats.gd` lists monster materials.

Phase 2 plan (see PLANS.md): inventory and item box, equipment slots (weapon, armour, accessory) that change stats and looks, loot drops from monsters, coins as the currency (rename $ to coins in the HUD), item shop and equipment shop with simple buy/sell UI, blacksmith upgrades, real weapon models (CC0: Quaternius / Kenney fantasy weapons) replacing the box sword, and Aldwick rebuilt as a fantasy village in place of the plaza.

Known issues left from Phase 1 (small): the sword is a placeholder box and points down/back while running; only one sword attack clip exists (combo reuses Sword_Attack/Punch_Cross); slimes are shy and drift away, which makes chasing them slow; the yeti (Lv10) hits for ~100, a deliberate "come back later" boss; web frame rate not yet measured in a visible browser (native: 89–118 fps).

## 2026-12-09: Phase 1 done (combat core), play-tested and optimised

Play test (scripted player in a native window, real key/mouse events, 21 screenshots) found and fixed:
- **5 fps → 89–118 fps.** The ground's collider was one 232 m convex prism, and the beach and sea bed were huge convex/cylinder shapes too; every move test of a character standing on them cost ~0.4 ms, and with 23 monsters and 10 NPCs plus physics catch-up steps the frame took 170 ms. The ground is now a flat triangle fan (`level.gd`, wound to face up) and every cylinder of radius 12 m or more uses a triangle-mesh shape. Movement test unchanged.
- Monsters more than 90 m away sleep (no AI, no animation), and their meshes stop drawing past 80 m (+15 m per metre of height).
- Wolf, goblin and yeti rendered white: the FBX files don't carry their textures. `tools/blender/convert_fbx.py` now links `<pack>/Textures/<Model>_Texture.png`; goblin, yeti, cyclops and mushroom re-converted. The wolf has no texture at all, so it gets a grey fur colour in code (`"color"` in KINDS).
- Slimes were green on green grass: now blue (`"hue"` in KINDS). Monsters show as red dots on the minimap (bigger for bosses).
- Long or round monsters (wolf, yeti) overlapped the player: the collision capsule is now sized from the model's width; sword reach is measured past the monster's body.
- After respawn the player stayed lying in the death pose; respawn now clears held actions and sheathes the sword.
- Player damage numbers floated far above the head: now at the shoulder.
- Without pointer lock (some browsers, embedded pages) mouse clicks never attacked and the "Click to play" card never went away: a quick click now attacks and a drag looks around; the card hides after the first click and comes back when the pointer is released.
- Arms raised during clips: fixed with the importer's rest fixer (`retarget/rest_fixer/fix_silhouette/enable` in every model's `.import`).
- Deployed: `docs/index-4fe6b82.pck`.

Phase 1 build log:
- Downloaded CC0 packs (from OpenGameArt; itch.io blocks automated access) to the scratchpad: Quaternius Universal Animation Library (standard, 46 clips), Cute Animated Monsters Aug 2020 (21 FBX: Alien, Alien_Tall, Bat, Bee, Cactus, Chicken, Crab, Cthulhu, Cyclops, Deer, Demon, Ghost, GreenDemon, Mushroom, Panda, Penguin, Pig, Skull, Tree, YellowDragon, Yeti), Animated Monster Pack 2018 (Bat, Dragon, Skeleton, Slime; FBX/Blend), Animal Pack Vol.2 (Cat, Dog, Eagle, Piranha, Wolf; FBX). Re-download from opengameart.org if the scratchpad is gone (wait between files, it rate-limits).
- `godot/assets/anim/ual_standard.glb` (+ LICENSE-ual.txt). Clips: A_TPose, Crouch_Fwd_Loop, Crouch_Idle_Loop, Dance_Loop, Death01, Driving_Loop, Fixing_Kneeling, Hit_Chest, Hit_Head, Idle_Loop, Idle_Talking_Loop, Idle_Torch_Loop, Interact, Jog_Fwd_Loop, Jump_Land, Jump_Loop, Jump_Start, PickUp_Table, Pistol_*, Punch_Cross, Punch_Enter, Punch_Jab, Push_Loop, Roll, Roll_RM, Sitting_*, Spell_Simple_Enter/Exit/Idle_Loop/Shoot, Sprint_Loop, Swim_Fwd_Loop, Swim_Idle_Loop, Sword_Attack, Sword_Attack_RM, Sword_Idle, Walk_Formal_Loop, Walk_Loop. No bow/axe clips (only one sword attack).
- Humanoid retarget on import: `godot/retarget/vroid_bonemap.tres` and `ual_bonemap.tres` (BoneMap to SkeletonProfileHumanoid), set in the `.import` files of ual_standard.glb (PATH:Rig/Skeleton3D) and every models/*.glb (PATH:<root>/Skeleton3D). Verified: skeletons become `%GeneralSkeleton` with profile bone names (Hips, LeftUpperArm...); clip tracks target `%GeneralSkeleton:<bone>`.
- `godot/scripts/character.gd`: BONES use profile names; shared clip library from UAL on an AnimationPlayer inside each model (Root tracks removed = no root motion; *_Loop and Sword_Idle looped); `_clips()` picks idle/walk/jog/sprint (speed-scaled), crouch, jump start/loop/land, and actions requested by the driver via `action` + `action_id` (attack, attack2, heavy, roll, hit, spell, death, interact, talk); slide/climb/mantle fall back to the procedural poses (AnimationPlayer.active = false).

- Clip-driven character runs without errors (headless). Note: the importer drops the _Loop suffix (Idle, Walk, Jog_Fwd, Sprint, Jump, Crouch_Fwd...) and loops those clips itself.
- Collision layers: 1 world, 2 player (mask 1|3), 3 characters (NPCs now CharacterBody3D capsules r 0.3, mask world+player+characters; monsters will use it too). Player mantle/climb rays, the room check and the camera ray test the world only; jump pads detect players and characters. NPC test and movement test unchanged.

- Combat core built (headless-verified with tests/combattest.gd: 5 slimes killed in 16 s, XP/coins gained, level 2 reached, slimes deal damage):
  - `scripts/stats.gd`: STR/VIT/AGI/DEX/INT/MND/LUK, level/XP (30*lv^1.55), 3 points per level, HP/MP/stamina, ATK/M.ATK/DEF/M.DEF/crit, resistances per damage type, damage roll, regen.
  - `scripts/player.gd` _combat(): LMB/F attack (3-hit combo, sprint = dash slash), RMB/G block (80% less damage, costs stamina), R dodge roll (i-frames 0.38 s), Q lock-on (nearest in view, camera follows), take_hit, death (Death01, "Ya dead idiot", respawn after 3.2 s, lose 10% money), gain_xp with level-up popup and sound. Respawn moved to F9. LMB drag looks around when the pointer is not locked.
  - `scripts/monster.gd`: kinds slime, wolf, goblin (greendemon), skeleton, bat (flies), yeti (big, 4.4 m, Lv10); wander/notice/chase/attack (hit at 45% of the swing)/stagger/return-and-heal/death; clips found by keyword; health bars; models scaled to height; resistances and weaknesses per kind. Models in `godot/assets/monsters/*.glb` (converted by `tools/blender/convert_fbx.py`).
  - `scripts/main.gd` CAMPS: slimes (70,-70) and (-40,95), wolves (-110,-95), goblins (110,60), skeletons (-30,-140), bats (85,-25), yeti (0,150); refilled every 20 s when the player is 35 m+ away.
  - `scripts/fx.gd` floating numbers; `character.gd` faces the attack/lock direction, shows a placeholder box sword on RightHand while the weapon is drawn, Sword_Idle in combat; HUD: HP/MP/stamina bars, level + XP bar above the minimap, lock-on mark; Tab status window with + buttons for points.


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
| Animation | Retargeted Quaternius clips (idle, walk, jog, sprint, crouch, jumps, sword, hits, death) with posture correction and head levelling; procedural poses for the parkour moves: Apex-style slide (low, reclined, lead leg out, trailing leg tucked), climb, mantle | `godot/scripts/character.gd` |
| NPCs | 10 VRoid NPCs in outfits (police, office worker, elderly, child, student, jogger, shop clerk, skater) wandering the plaza and paths | `godot/scripts/npc.gd`, `tools/blender/make_outfits.py` |
| Level | A test island: plaza, fountain, houses, sky deck and ramps, spire, climbing wall, floating islands, castle and mountains as backdrop; merged into chunked meshes | `godot/scripts/level.gd` |
| Water | Gerstner-wave ocean ported from ComboTest (ripples, sky reflection, glint, shore foam) | `godot/shaders/water.gdshader` |
| HUD | GTA-style: rotating minimap with blips, health/armour/special bars, cash, help box, subtitles, "Ya dead idiot" | `godot/scripts/hud.gd` |
| Sound | ZzFX port, 12 generated effects | `godot/scripts/zzfx.gd`, `sfx.gd` |
| Performance | ~106 meshes for the level, 2 shadow splits, adaptive resolution, NPC models about 15k triangles | |

**Placeholders, to be replaced by the plan:** the island and plaza (becomes Aldwick and the Meadowlands), the modern NPC outfits (become fantasy townsfolk), the cash bonuses for stunts (become the real economy), the GTA HUD's armour bar (becomes MP or stamina).

**Known issues:** NPCs do not react to the player.

## How to build and publish

1. `godot --headless --path godot --export-release "Web" build/index.html` (Godot 4.3, single-threaded web export).
2. Copy `godot/build/index.*` into `docs/`, rename `index.pck` to `index-<commit>.pck`, and point `"mainPack"` (and its `fileSizes` key) in `docs/index.html` at it.
3. Commit and push `main`; Pages rebuilds in about a minute.

Characters: `blender --background --python tools/blender/make_player.py -- <vrm_dir> <out_dir> export godot/models` (same for `make_outfits.py`); the VRoid source files come from github.com/madjin/vrm-samples.

Checks: `godot --headless --path godot -s res://tests/movetest.gd --fixed-fps 60` (movement), `tests/combattest.gd` (kills slimes, levels up), `tests/classtest.gd` (class rules), windowed `tests/guildtest.gd -- <dir>` (guild registration with real input), `tests/interiortest.gd -- <dir>` (every door, talk, rest, leave), `tests/combatfx.gd -- <dir>` (combo, spin, plunge, slide kick, parry, perfect dodge), `tests/perf.gd` (mesh counts), `tests/sfxtest.gd` (sounds), `tests/npctest.gd` (NPC speeds); windowed: `tests/playtest.gd -- <dir>` (scripted play test with screenshots and fps), `tests/perfprobe.gd` (what costs frame time).

Debug flags in the page address: `?at=x,y,z,yaw,pitch`, `turn=1`, `rot=deg`, `shot=1`, `close=1`, `watch=n`.
