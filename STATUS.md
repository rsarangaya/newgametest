# STATUS

Where the game stands. Newest first; update with every change. The long log from the ComboTest days is in `history/`.

## NEXT: Phase 3 done; Phase 4 (guild and quests) next. Resume from here.

**Phase 3 (money and shops) is done (2026-12-17).** Next: ask the owner how the prices feel, then plan Phase 4 (guild and quests) from PLANS.md.

**Queue, in order:**
1. ~~shoptest flake~~ fixed 2026-12-17: the test only. The general store's walking old lady sometimes passed closer than the keeper, so E talked to her and no shop opened. The test now moves walkers aside; 12 clean runs. Nothing in the game closes a shop by itself.
2. Phase 4 step 2: guild board and receptionist (take quests by rank, turn in, first F-rank jobs). Step 1 (engine) is done; steps are in PLANS.md "Quests".
3. More web frame rate, only if the owner still finds it slow. Not tried yet: simpler far houses and stalls, cheaper far townspeople, outlines only nearby on Medium.

**How work is split (owner, 2026-12-10):** Opus plans, manages and reviews; Sonnet builds. The main session writes a brief and hands the code to the `builder` agent (`.claude/agents/builder.md`, model sonnet), then reviews the diff, runs the tests, updates STATUS/PLANS, deploys, commits and pushes. **All building goes to Sonnet, including fixes found in review (owner, 2026-12-16):** the main session finds the cause and sends it back.

**Open with the owner (2026-12-09):** the owner reported the **web version "very laggy and buggy"**. Lag: the web build now starts on Medium (Low on integrated graphics) instead of High, see below; not measured in a visible browser yet (the app's browser pane is throttled when hidden). **Bugs reported 2026-12-10 and fixed** (see the newest entry): lean after sliding, no hit reaction, enemy health bars not moving, blocking. Ask whether anything else on the web still feels wrong. A **Windows .exe** is now an export preset (`build/win/Isekai.exe`, not committed); offer it as the main way to play.

Fantasy townspeople: done (see the newest entry). Next for them: more outfits need the paid source tier or Blender-made ones; a child model; the player is still VRoid.

The owner made the **class system** the core of the game (2026-12-09, "very important"). PLANS.md "Classes" has the design: start as Wanderer, register at Aldwick's guild (appraisal crystal, aptitude grades S–F), 8 base classes (Warrior, Knight, Ranger, Mage, Cleric, Rogue, Monk, Tamer) with stat growth, weapon proficiency, armour weight, passive, signature arts and their own moveset; tier-2 advanced classes (level 20, rank D, exam), tier-3 masters (level 40, rank B), hidden classes, subclass from tier 2, class change at the guild. The roadmap was reordered: Phase 2 = classes and gear, 3 = money and shops, 4 = guild and quests, 5 = magic and skills (full trees, promotions), 6 open world, 7 mounts, 8 party, 9+ more world.

Also decided 2026-12-09: **shops sell every class's gear** (stock depends on town and region; items your class is proficient with are marked). PLANS.md has a new **"Isekai tropes to build in"** section (researched): the arrival and goddess with a chosen cheat skill, status window and system messages, the guild registration scene and guild card, appraisal, item box, the secretly broken "useless" skill, skill evolution and fusion, titles, magic stones, a tamed slime partner, races, Demon Lord and a rival summoned Hero party, party betrayal, Earth recipes (modern knowledge), slow-life home, floor dungeons, monster stampedes, the tavern bully; slavery and fan-service humour left out on purpose. Phase 2 now includes the registration scene, guild card and system-message feed.

Suggested order for Phase 2: (1) ~~`classes` data file and class fields on `stats.gd`~~ done 2026-12-09; (2) ~~Wanderer start and the guild registration~~ done 2026-12-09 (see below; the hall still has no interior, the desk stands outside it); (3) ~~weapon models and extra animation clips~~ done 2026-12-10 (UAL2 free tier has no bow/staff/dagger clips: those classes still swing like a sword); (4) per-class movesets and first arts: **done 2026-12-10 for Swordsman, Guardian, Mage, Acolyte, Archer, Thief, Monk**; **the class tree** (6 first classes -> 12 upgrades -> 12 masters, Ragnarok-style) **done 2026-12-10** (see the newest entry); **next:** the Tamer (Tame, Command, Beast Heal: needs an ally system, a tamed monster that follows you, fights your target and has its own HP; the starter-pet slime from the hooks table can be the first one); then (5) inventory and equipment slots; (6) class outfits in Blender; play-test each class.

Also decided 2026-12-09: the **cheat skill stays modest** (limits to be decided later); the **opening chapter's quests are easy** (herbs, slimes, a delivery, bats and rats, goblin scouts); the **adventurer ranks F–S** are a full system in PLANS.md (guild points, exams, what each rank unlocks). **All sound is ZzFX** (generated in `sfx.gd`, no audio files), menus included; music later with ZzFXM or similar.

Open follow-ups from the environment pass: NPCs are now the biggest draw-call cost (~220 character surfaces × outline × 2 shadow splits ≈ 850 of the ~1.2–1.4k calls in town): turn off shadow casting on hair/accessory meshes, or merge NPC meshes; web frame rate still not measured in a visible browser.


## 2026-12-17: Phase 4 step 1, the quest engine (not deployed yet)

Built by the Sonnet builder, reviewed here. No board yet: nothing in the game hands out quests until step 2.

- **`quests.gd`** (data and rules) with 3 test quests (slime_farm, herbs with turn-in, first_steps); kill, collect, talk and reach objectives; rewards of gold, XP, guild points and items; refuses a reward that does not fit the bag. **`questview.gd`**: the J quest log (Active with Track and Abandon, Done tab). Tracker in the HUD's top-left box; `quest_target` now set from the tracked quest; a "Quests" round menu button. New item `healing_herb`.
- Save: optional `quests` key (version still 8); guild `points` default 0.
- **Known gaps for step 2:** nothing calls `complete(id)` (the board must); rank is stored but not enforced; collect counts the bag only, not the Item Box; points earned before registering are lost.
- **Tests:** `questtest` 87, `questshots`; guild, hud, menu, bag, map, class, shop all 0 fail.

## 2026-12-17: The church: healing and a stat respec (deployed `docs/index-35e9a68.pck`)

Built by the Sonnet builder, reviewed here. Phase 3 (money and shops) is now complete.

- **Church of the Dawn interior** (interior.gd `_church`): nave, 8 pews, altar with cross and candles, a big stained window and six side windows, light shafts, chandelier, font. A priest at the altar, two townsfolk praying. Boxes merged per material; about the smithy's draw calls.
- **The priest's window** (`churchview.gd`, the shop frame): **Healing** fills HP and MP, clears the partner's burn, chill and blind and stands a fainted partner up; free to level 5, then 2 G x level rounded to 5 G. **Return your blessings** gives back every stat point spent, to spend again in the Status window; 50 G x level, the first one free; asks first, shows +N per stat. Growth and the appraisal bonus stay. A chime and a blessing sound.
- **Data (`church.gd`)**; stats.gd now records points spent per stat (`spent`, `spend()`, `respec()`); the save keeps `spent` and `respecs` (version still 8). Old saves: the total is exact, the per-stat split is a best guess (above 5 minus the current class's growth), never creating points.
- The player has no ailments yet, so healing shows "None upon you" for the player.
- **Tests:** new `churchtest.gd` (141, with a fuzz of level-ups, spends, respecs and saves) and `churchshots.gd` (8). Here: church, churchshots, interior 28, hud, and shoptest 2 of 3 runs clean (see the queue). Builder ran smith, bag, equip, menu, tamer, map, guild, class: 0 fail. Browser: heal for 15 G, free respec, save and reload all correct.

## 2026-12-17: Smith upgrades; the roll stall fixed for real (deployed `docs/index-003486d.pck`)

Both built by the Sonnet builder, reviewed here.

- **Upgrades (`upgrades.gd`, the Upgrade tab at Ironhand Smithy only):** any piece from +1 to +5 for gold and monster materials; never fails, never breaks. The level is part of the id ("steel_sword+2"; `Gear.base_id/plus/with_plus`), so bags, saves (still version 8) and shops need no new format. Starter pieces show "Not worth the steel". Bag and equip slots show a "+N" badge, gold border at +5. Forge sparks and a clang.
- **Numbers:** gold for level n = n x 25% of the buy price, rounded up to 5 G (steel sword +1 to +5: 585 G). Materials by weapon/armour type; +4 and +5 add a magic stone, +5 a slime core. Expected kills: +1 about 5 to 7, +3 16 to 23, +5 43 to 56. Stats rounded to 0.1 under 17, whole above; every level shows a gain; +5 is about x1.3 the base (max x1.6). Only the round shield +5 overtakes the next shop piece. Sell value = base + 25% of the gold spent, so no money loop.
- **Roll stall (owner: "the roll bug still happens"):** the cause was the Roll clip's crouched get-up playing over the last 0.15 to 0.2 s of the travel while the body still slid at 8.5 m/s. Now, with a move key held toward the roll (within 60 degrees), the run takes over at about 0.37 s, straight into a full-stride Jog or Sprint; with no key held the get-up plays out as before. The clip timer also no longer outlasts the travel by 1 to 2 frames at low frame rates. Distance, i-frames and stamina unchanged.
- **Tests:** new `smithtest.gd` (103, with 600 random steps), `smithshots.gd`, `upgradetable.gd`, `roll2test.gd` (53 at 30 fps; builder ran 30/45/60 and an uneven clock), `roll2shots.gd`. Here all 16 suites pass with 0 fails (smith, roll2, roll, shop, bag, equip, armour, interior, guild, hud, menu, tamer, bugfixes, whip, map, class). In the browser the builder bought, sold, raised a steel sword to +2, saved and reloaded, all correct.

## 2026-12-17: The shops open (deployed `docs/index-6eccd39.pck`)

Built by the Sonnet builder in two passes, reviewed here. Talk to the shopkeeper in Aldwick Goods or the smith in Ironhand Smithy.

- **Window (`shopview.gd`):** Buy, Sell and Buy back; filters, with "For my class" at the smithy; a green check on what suits your class; the bag's own comparison with what you wear; an amount picker. Sells from the bag and the Item Box, and all materials at once. Rare things and the big sale ask first. Buy back holds the last 10 sales of the visit.
- **Data and prices (`shops.gd`, the only place):** usables cost their value and sell for 40%; gear costs three times its value and sells for its value; materials sell at full value; starter pieces sell for 1 G. A new town is new data, no code.
- **Stock:** 21 things at Aldwick Goods (potions, food, cloth, cloaks, accessories, magic gear), 33 at the smithy. Every common and uncommon piece up to level 8 is in one of the two, and every class finds a weapon and armour in town.
- **Price feel (worked out from the drop tables):** a potion is 1 to 2 kills; a weapon for your level 5 to 16 kills, from level 3. Not play-tested.
- **The bag** now shows what the shop really pays (a healing potion said 25 G, the shop pays 10).
- **Messages** wait while the shop is open and show after it closes.
- **Small things left:** Archer, Thief and Tamer have only one or two weapons on sale, the first at level 5.
- **Tests:** new `shoptest.gd` (124, with 399 random deals counted to the last coin) and `shopshots.gd`; ten suites pass here. In the browser the builder opened, scrolled and closed both shops, but a new character has no gold, so no sale was made there.

## 2026-12-17: Lighter web version; the blank world fixed (deployed `docs/index-a4f3be4.pck`)

Built by the Sonnet builder in two passes, reviewed here. Desktop High keeps its old trees.

- **Blank world:** on the web nothing but sky and HUD is drawn once about 600 scattered nodes (MultiMeshInstance3D) are switched on, even when all are out of range (594 worked, 640 failed on Intel UHD). The old build had 560, and its goblin fight on Medium came out blank once; probably the same cause, not proven. Now `_cull_scatter()` in `level.gd` switches on only what is within reach: at most 368 of 790 in the spots measured. **Keep the number of switched-on scatter nodes well under 600.**
- **Trees:** 40 m cells instead of 128 m, so simple models can start at 45 m (Low) and 60 m (Medium) without touching near trees. A third, very simple model (`*_vfar.glb`, from `make_vfar.py`) takes over from 170 and 210 m. Desktop started at High keeps the old layout (`_legacy`): the small cells made it 5 to 10% slower.
- **Gain (Intel UHD, in the browser), triangles:** Low 16% fewer in the square, 38% at the gate, 41% at the bridge, 17% in the meadow; Medium 15, 33, 36 and 19%. Frame rate: small. It moved by 1 to 4 frames in some places and not at all in others, and the card's own speed drifts 20 to 40% between minutes.
- **Costs measured on Low:** terrain, sea, sky and HUD are under 1 ms each, so they are not worth more work. On Medium the scenery outlines cost about 6 ms and shadows 4 ms.
- **Not settled:** desktop High looked 3 to 5% slower in the meadow and forest with the same triangles and draws; probably noise.
- **Tests:** new `treegrid.gd` walks a grid and proves no simple or missing tree within 40 m. whiptest now measures damage without luck; hudtest waits for the mouse hover before its second click. Nine suites pass here. Checked in the browser by the builder at Low, Medium and High, and switching between them; no long play session.

## 2026-12-17: Armour look fixes; the partner on the big map (deployed `docs/index-678869a.pck`)

Built by the Sonnet builder, reviewed here. Looks only.

- **Sleeves:** the slit under every sleeve is gone, and most ragged edges and dark armpit creases with it. Cause: `hoodie_drop` in `make_armour.py` took the underside of the sleeves for part of the hood.
- **Mail:** softer rings (`mail_amt` 0.17) that turn plain before they get about a pixel wide, so they should not shimmer.
- **Cloaks:** a little wider and deeper; the robe no longer pokes through in the pictures taken, the shoulder plates less.
- **Fur collar:** shaggier, with light tips over a dark base. **Shoes:** the thin dark lines are gone.
- **Big map:** the Tamer's partner shows as the minimap's green paw, with a legend row while you have one. Both maps use `partner_world()` in `hud.gd`.
- **Cost (builder's three alternating runs, desktop):** 5.94 ms against 5.92 ms in the square. Not measured on the web.
- **Small flaws left:** a few ragged notches under the arms in a run or a swing; a thin pale seam on the shoes; the fur is spiky from behind; the robe's sides open a little in a deep lunge; the chain set's tabard has small holes where the mail shows (older than this step).
- **Tests:** maptest has the partner (12 new checks); new `armourflaws.gd` takes before and after pictures. Nine of ten suites pass here. The tenth, whiptest, failed one check that depends on luck: the whip's measured damage against a dagger's came out at 92%, the limit itself (86, 87, 88 and 91% in four earlier runs; damage is rolled at random). Damage was not touched here. The test gets steadier with item 1.

## 2026-12-17: The Tamer, stage 2: a real whip; the bridge road; a bony skeleton (deployed `docs/index-eaf8a52.pck`)

Built by the Sonnet builder in four passes, reviewed here.

- **The whip:** two quick lashes (reach 3.6 m), then an overhead crack (4.2 m) that pulls smaller enemies 1.5 m towards you; the pull stops at walls and edges. It does about 89% of a dagger's damage per second (builder's number), which pays for the reach.
- **Three whips:** the Tamer's whip, the Thorn Whip (level 6, green) and the Stormlash (level 11, blue).
- **How it is drawn (`lash.gd`):** the handle is a model (`whip.glb`, from `make_whip.py`); the lash is 15 points drawn in code. At rest it is a rope that hangs and trails; in a lash it follows a set wave whose tip meets the target at the hit. Put away, it is a coil on the right hip.
- **The bridge road** no longer disappears: the deck lies 6 cm over the ground (`DECK_Y` in `outskirts.gd`) with a ramp at each end. The cause was the ground and the deck being at the same height.
- **The skeleton** has bone colours, darker joints and dark eye sockets (`_bone_mesh()` in `monster.gd`).
- **Learned:** a rope's clamps (body, floor, ceiling) must keep each segment's length, or the rope gets shorter for a moment. The first version failed its length check in 2 of 4 runs.
- **Cost (builder's runs, desktop):** a fight as a Tamer was level with before in three alternating runs (7.20 and 7.18 ms); not measured again after the last changes to the rope. Not measured on the web.
- **Small flaws left:** with the enemy straight ahead, your own body hides most of the lash from the normal camera; in a run the lash loops round the body for a moment.
- **Tests:** new `whiptest.gd` (76) and `whipshots.gd`; fifteen older suites pass here as well. After the last rope fix only whiptest (three times), tamertest and bugfixes were run again.

## 2026-12-17: The Tamer, stage 1: a tamed partner (deployed `docs/index-37e79ab.pck`)

Built by the Sonnet builder in two passes, reviewed here. The Tamer was the last first class without arts.

- **Tame** (1): works on a monster at 35% HP or less, up to 2 levels above you, never on the yeti. One partner at a time. With a partner already, a second press within 4 s swaps. A refusal costs nothing.
- **Command** (2): sends the partner at the target with +30% damage for 6 s; with no target it comes to heel.
- **Beast Heal** (3): 45% HP, or stands a fainted partner up with half.
- **The partner** (slime, wolf, goblin, skeleton, bat) runs beside you in view, fights what you hit or what hits you, and draws attacks. At 0 HP it faints and gets up after 30 s. It gets your XP, up to your level. It waits outside buildings, rests while you play another class, and is in the save (version 8; older saves load without one).
- **Where:** the rules are in `tamer.gd`; the partner is a `monster.gd` node with `tamed` set, in the group "allies" instead of "monsters", so nothing of yours can hit it. `player.gd` has `partner` and `partner_data`.
- **Damage it adds to a same-level Tamer (builder's numbers):** slime 22-26%, wolf 30-35%, goblin 36-42%.
- **Wolves have fur now** (`fur.gdshader`: dark back, pale belly and muzzle, eyes), wild ones too; the bat is lighter.
- **HUD:** the partner frame sits above yours, a green paw marks it on the minimap. The aim reticle no longer redraws every frame.
- **Learned:** `GeometryInstance3D.transparency` does nothing in the Compatibility renderer; scale things away instead.
- **Cost (builder's runs, desktop):** a partner adds about 0.7 ms a frame in a fight (about 10%), an extra wild wolf about 0.4 ms. Nothing for other classes. Not measured on the web.
- **Not yet:** the whip still looks like a dagger; the big map does not show the partner; the skeleton looks flat pink.
- **Tests:** new `tamertest.gd` (139), `tamershots.gd`, `wolfshots.gd`; fourteen older suites pass here as well.

## 2026-12-16: Heavier armour and cloaks on the body, stage 2 (deployed `docs/index-4aa0d6e.pck`)

Built by the Sonnet builder in four passes, reviewed here. Every armour set and cloak in `gear.gd` now shows on the character.

- **Medium:** Chain (mail shirt, hood under a round cap, blue tabard) and Scale (overlapping scales, gold trim, red tabard).
- **Heavy:** Iron (grey plate) and Steel (plate with gold trim, crest and raised visor, blue padding).
- **Cloaks:** Traveller's (green), Wayfarer's (brown with a fur collar) and the Mantle (short, pale blue). They sit on the shoulders, close with a clasp on the chest, and stream back with your speed (`cloak.gdshaderinc`, `flare` set in `character.gd`).
- **Mail is drawn by the toon shader** from a second UV map (metres on the part at rest) that `make_armour.py` writes, so it does not swim when the body bends. It fades to plain grey from 1.6 to 4 m. Only mail materials use it.
- **Learned:** a cloak gets no ink outline, because the outline shell covered the inside of the cloth.
- **Cost (builder's runs, desktop):** steel and a cloak add about 1.2% frame time in the square and 1.1% in a fight, 7 draws at most (the limit of 10 is tested in armourtest). Not measured on the web.
- **Small flaws left (most fixed on 2026-12-17, see above):** the fur collar looks like layered leather up close; the side of the linen robe can poke through a cloak; the ring pattern is a bit strong up close (`mail_amt`); ragged shirt edges at the mail's shoulder; the cloak has a hard edge where the arm passes it.
- **Tests:** armourtest 235, equiptest 131, bagtest 149, staffbowtest 35, guildtest 29, menutest 14, bugfixes 12, all pass here.

## 2026-12-16: Armour shows on the body, stage 1 (deployed `docs/index-93e87b5.pck`)

Built by the Sonnet builder in two passes; the skirt, hood, boots and seams were finished in review.

- **Four sets show on the character:** Linen and Silk (hooded robe with a split skirt, sash, gloves, shoes), Hide and Studded (jerkin with shoulder plates over a shirt, cap, bracers, tall boots). Silk and Studded are recolours with extra detail. Any mix works. Changes show at once and after loading.
- **How:** `tools/blender/make_armour.py` (shared code in `armour_lib.py`) builds each set from the player's own body into `godot/models/armour_<set>.glb`. The shirt and robe are cut from the hoodie's surface, so they bend like it and keep its painted folds. `scripts/armour.gd` holds the palettes and what each piece hides; `gear.gd` `LOOKS` says which gear uses which set; `character.gd` attaches them. `player.glb` is never written.
- **To add a set:** builders and a `SETS` entry in `make_armour.py`, export, copy the `.import` settings, an entry in `armour.gd`, a line in `LOOKS`.
- **Options > Graphics: Show headgear** (on by default). Off shows the hair; the gear still counts.
- **Learned:** vertex colours are read as sRGB here, so palettes go in unchanged. After cutting or welding in bmesh, call `index_update()` before using indexes. An inside layer must be split into the same triangles as the outside or it pokes through.
- **Cost:** under 2% more frame time with a full set (square and goblin fight, three runs each, desktop). Not measured on the web.
- **Small flaws left (most fixed on 2026-12-17, see above):** dark creases at the robe's armpits, ragged shirt edges under the shoulder plates, thin dark lines on the shoes. The robe's sides can open a little in a deep lunge.
- **Not yet:** medium and heavy armour and cloaks still change only the numbers. No sitting pose was checked.
- **Tests:** new `armourtest.gd` and `armourshots.gd`; armourtest, equiptest, menutest and bugfixes pass here; bagtest passed for the builder.

## 2026-12-16: Equipment slots and gear (deployed `docs/index-903b6b9.pck`)

Built by the Sonnet builder, reviewed here.

- **Nine slots** on an Equipment tab in the bag window (I): main hand, off hand, head, body, hands, feet, cloak, two accessories, with totals. Put gear on or take it off by dragging, double-click, right-click or the button. Tooltips compare with what you wear.
- **76 pieces** in `gear.gd`: weapons for every class kind, shields, four armour weights in two tiers, cloaks, rings and amulets, for levels 1 to 14. No random stats. The rules are in `equipment.gd`.
- **Rules:** anyone can wear anything of their level. An off-class weapon hits at 70% and stops your arts; armour too heavy for the class slows you by 10%. Bows and greatswords take both hands. Gear can't be changed in the middle of a swing, draw or cast.
- **Starter weapons are items now** and have no bonuses, so damage is as before. A class change keeps a weapon the new class can use, else puts on the class's starter. The old one goes to the bag, or the Item Box when the bag is full. The Rogue no longer carries a bow in the off hand.
- **Getting gear:** the guild gives a linen or hide set with the first class. Drops: 4-6% from ordinary monsters, 12% from goblins (weapons), 70% from the yeti, matched to the monster's level.
- **Balance, best drops against starter gear at levels 5 and 10:** about 15-30% more damage, 17-38% less taken. At level 1 the first set is worth only a few percent. Measured for the Swordsman and Mage only.
- **Save version 7** (worn gear). Older saves load with the class's starter weapon on.
- **Fixed in review:** knuckles poked through the front of the shields. New blades were added to the hand poses (they hung tip-down).
- **Not yet:** armour does not show on the body (next step); no shops to buy or sell gear.
- **Tests:** new `equiptest.gd`, `gearshots.gd`, `gearbalance.gd`, `dmgdump.gd`; all suites pass; the frame rate is unchanged.

## 2026-12-16: The archer draws the bow (deployed `docs/index-385c706.pck`)

Built by the Sonnet builder, reviewed here.

- **The draw** (`character.gd` `_bow_pose`): the archer stands side-on, holds the bow out along the aim (up and down too), pulls the string to the cheek and looks at the target. On the release the string snaps straight and quivers. Used for LMB, Charged Shot (a longer pull, held) and Multishot, also while walking. The V strike and the guard still take over the arms.
- **String and arrow:** the string follows the hand and an arrow sits on it until the release. The limbs do not bend.
- **Arrows leave from the bow** (`player.gd` `_bow_from`, `bow_dir`), aimed from there at what the crosshair or lock-on is on. They start from the chest as before when the bow is in a wall, an enemy is right in front, or in first person (no bow is shown there).
- Damage, stamina, range, cooldowns and timing are unchanged.
- **Fixed in review:** the light streak behind an arrow grows as it flies. It used to appear at full length and stick out behind the archer.
- **Cost:** 19 more draw calls while a shot is drawn. Not measured on the web.
- **Tests:** new `bowtest.gd` (slimes at 1 to 20 m, above and below; walls; interruptions; other classes), `bowshots.gd` (contact sheets) and `bowcost.gd`. All pass, with the other suites.

## 2026-12-16: Web version, 13.5 to about 20 fps (deployed `docs/index-bb2d983.pck`) (owner: "very laggy")

Built by the Sonnet builder, reviewed here. Measured in the app's browser on the laptop's **Intel UHD**, town square, Low, 1280x960, the same method for both builds (`tests/webbench.js`). 60 fps is out of reach on that chip with this scene.

**The limit is the graphics card, not the processor.** An earlier note here said the opposite. It was wrong: the first measurement counted time spent waiting for the card as processor time.

- **No more waiting for the card every frame** (the page's head include in `export_presets.cfg`): Godot asks WebGL for `SCISSOR_TEST` once a frame, and in Chrome that answer waits until the card has finished. The page now answers it itself. The biggest gain (the builder measured 12 to 19 fps). **This lives in `index.html`, so a deploy must copy the page too, not only the pck.**
- **Low:** no ink outlines on houses and scenery, far forest to 380 m. **Medium:** far forest to 520 m. High is unchanged.
- **Townspeople** (`npc.gd` `_walk`, `World.block`): they walk on the height map and ask a grid of blocked cells instead of sweeping a capsule. Physics step in the square 2.9–3.9 to 0.9–1.4 ms on desktop.
- **At most 4 catch-up physics steps a frame on the web** (`main.gd`): a very slow moment turns into slow motion instead of getting slower and slower.
- **Automatic resolution** keeps a lower 3D resolution only if it brings at least 10% more frames. Low starts at full sharpness (it was 75%).
- `?bench=1` in the page address loads a probe (`webbench.gd`); without it nothing runs.

**Taken out in review**
- Swapping trees to their simple models closer on Low and Medium, and halving the far trees: big trees next to the player vanished or became bare trunks. Tree distances count from the centre of a 128 m group.
- Shrinking the whole page canvas: it blurred the HUD for about 3 fps.

**Desktop:** no spot slower (old and new code run in turn, three times each).

**Tests:** new `npcwalk.gd` and `qshots.gd` (pictures of each preset). All 17 suites pass. `bugfixes.gd` failed about one run in six on old and new code because a hard bite broke two checks; the checks now allow for it.

## 2026-12-16: Frame-rate pass, and no more slide after the finisher (deployed `docs/index-fc81c00.pck`)

Built by the Sonnet builder, reviewed here.

**Median frame time**, before → after (desktop, 1280x720, High, vsync off; runs vary 5–10%):

| Spot | Before | After |
|---|---|---|
| Town square | 10.3 ms | 5.7 ms |
| Gate | 10.0 | 5.0 |
| Bridge | 11.6 | 4.7 |
| Meadow | 7.5 | 3.1 |
| Forest edge | 9.8 | 6.5 |
| 5-goblin fight | 12.9 | 7.9 |
| Tier-2 spell | 11.6 | 8.2 |

**These are desktop numbers.** For the web see the entry above.

- **HUD** (`hud.gd`): the skill circles, buttons and text were redrawn every frame although nothing had changed (about 4.2 ms). It is now four layers, each redrawn only when what it shows changes, and at least every 0.5 s. About 0.2 ms now. Screenshots before and after are pixel-identical (the aiming reticle was left out because it spins). **A new HUD element must add what it reads to the signature in `_refresh()`.**
- **Bag window** (`bagview.gd`): the same approach, 4.1 → 0.2 ms.
- **Townspeople** (`npc.gd`): stand still beyond 75 m, where they are already hidden; beyond 30 m they move at 30 steps a second.
- **Monsters** (`monster.gd`): beyond 45 m and only wandering, they move at 20 steps a second. A hit, burn, chill or chase puts them back to normal. Not yet checked by eye at that distance.
- **Presets:** Medium saves almost nothing in town (5.6 against 5.7 ms on High). Low saves a lot (4.3 ms, and 2.8 against 7.4 at the forest edge), because it turns shadows off.

**Finisher slide fixed** (`character.gd`): with a move key held, the player slid 0.44 s in the swing pose after the finisher. The run now takes over as soon as the swing's lockout ends. Damage, reach and combo timing are unchanged. The charged spin uses the same fix but was not traced.

**Tests**
- New: `perfbench.gd` (the table above), `hudshots.gd`, `swingslide.gd`.
- All 15 suites pass. `artstest.gd` failed at random: the goblins could kill the test mage, and every check after that failed. The test now keeps the mage alive and the archer's targets in line (4 clean runs).

## 2026-12-16: Bag, unlimited Item Box, loot drops; no more stall after a roll (deployed `docs/index-c1b61e6.pck`) (owner: "need inventory (small) itembox cheat skill is unlimited"; "after a roll the player stands still for 1/2 a second or something but still moving")

Built by the Sonnet builder (stopped Dec 12–16 by the weekly usage limit), reviewed here with two fixes of my own.

**Bag and Item Box** (I; new `scripts/inventory.gd`, `scripts/bagview.gd`)
- The bag has 20 slots with stacking: materials to 99, consumables to 20.
- The Item Box is unlimited, with search, filters and "Store all". Its first opening shows a system message.
- Drag, double-click or shift-click moves items across. Right-click uses a potion. Split, Sort, and Discard (asks first).
- I or Esc closes it; the player can't move or attack while it is open.
- **Quick-use slot** (H) on the HUD, with the count from the bag and Item Box together. The first usable pickup fills it.
- Saves are version 6. Older saves load with an empty bag. Dying keeps everything.
- Both keys can be rebound, and old settings files that already use I or H get a free key.

**Items and loot** (new `scripts/items.gd`, `scripts/loot.gd`)
- 19 items: 12 monster materials, 3 magic stones, healing potion (+40% HP), mana potion (+40% MP), dried meat (+15% HP, 40 SP). Their icons are drawn in code.
- Monsters drop glowing pickups, taken by walking over them or with E. A full bag leaves them on the ground. At most 40 at once; they last 4 minutes.
- Stone size follows monster level: up to 4 small, up to 8 medium, above that large.
- Sell values are set, but nothing can be sold until the shops exist. Potions have no cooldown.

**Roll fix** (`character.gd`, `player.gd`)
- **Cause:** the roll travels for 0.5 s, but its clip held the body for 0.92 s, so the player was already running during the get-up pose.
- The tumble now fits the 0.5 s. With a key held, the run takes over at once (417 ms before, 0 ms now) with no dip in speed. With no key, the get-up plays out.
- Distance, speed, invulnerability (0.38 s), the perfect-dodge window and the SP cost are unchanged.
- Fixed in review: a jump pressed right as the roll ends was skipped by the new hand-over.

**Also fixed in review:** E typed while the bag is open no longer talks to the receptionist (`guild.gd`).

**Performance** (town square, vsync off): 116 fps before and 115 after with the window closed, within run-to-run noise of about 10%. Ten pickups add about 20 draw calls.

**Tests**
- New: `bagtest.gd` (148 checks), `rolltest.gd` (real key events at a fixed 120 fps), `bagperf.gd`. guildtest gained the bag-open check, and maptest now reads the save version from the game.
- All pass: bagtest, rolltest, guildtest, hudtest, menutest, maptest, goblintest, combatfx, interiortest, staffbowtest, bugfixes, classtest.

## 2026-12-12: Parchment minimap and full map on M (deployed `docs/index-037d3c2.pck`) (owner: "Minimap too is weird, the circle markers are not accurate and does not fit the aesthetic of the game")

Built by the Sonnet builder, reviewed here, and checked in a browser (WebGL 2): minimap, M and a fresh game's fog all work.

**The map** (new `scripts/mapdraw.gd`, `shaders/map_ground.gdshader`, `shaders/map_view.gdshader`)
- Drawn once on the GPU from the real world data: height field, water, roads, town wall, building footprints, fields, trees, bridge, windmill, ruins, cave and barrier. It is 1536 px (3.2 px per metre), with a half-size copy for the minimap.
- All its icons are drawn in code, so there are no new credits.
- Scene load went from 570 to 707 ms. Headless runs skip the map.

**Minimap** (`hud.gd`)
- A round leather frame that turns with the camera, with a wax N.
- Icon badges sit at exact world positions. Guild, ruins, cave, forest and coast pin dimly to the rim when out of range.
- Red claws mark monsters that are chasing or within 40 m.
- `quest_target` is a hook for later; nothing sets it yet.

**Full map** (new `scripts/mapview.gd`, M or the new Map button)
- Place names, legend, compass, wheel zoom and drag. M or Esc closes it, and the player can't attack while it is open.
- Fog: a 60×60 grid of 8 m cells that clears 44 m around the player outdoors. Aldwick starts revealed.
- Saves are version 5 (`fog`). Version 4 saves load with the fog reset.
- M can be rebound. Old settings files that already use M get the map on a free key.
- Indoors the minimap stays hidden, and M shows the spot outside the door.

**Performance**
- The HUD's draw calls fell from about 330 to 86–94.
- **The frame rate did not improve** (before / after): square 111 / 108, gate 114 / 108, bridge 102 / 98, meadow 121 / 120. With the HUD off it is 121 everywhere, so the HUD's cost is not its draw calls. This is first in the frame-rate pass.

**Tests**
- New `tests/maptest.gd`, all pass: places within 1 m, map pixels against the world, badge positions at six camera angles, the arrow, claws, keys, zoom and pan, fog, saves and settings migration.
- hudtest, menutest, interiortest, staffbowtest, bugfixes and classtest pass.

**Notes**
- "Brookwater", "Whisper Lake" and "Stone Bridge" are new names made up for the map.
- The minimap is a little crowded in the market square.

## 2026-12-12: A real goblin (deployed `docs/index-a437260.pck`) (owner: "goblin doesnt look like a goblin")

Built by the Sonnet builder, reviewed here.

**Model**
- `tools/blender/make_goblin.py` builds `godot/assets/monsters/goblin.glb` (385 KB).
- The rig comes from `folk_labourer.glb` (CC0, 65 bones), with the bones moved to goblin proportions. The body is generated in Blender, our own design:
  - big head, long pointed ears, hooked nose, heavy brow, yellow slit eyes, tusks;
  - thin clawed arms, short legs;
  - ragged tunic and loincloth, leather scraps.
- The file holds two goblins, one with a spiked club and one with a rusty knife. Each is one mesh with one surface, about 5.4k triangles, coloured per vertex.
- Keep `goblin.glb.import`: the clips depend on its bone map.

**In game** (`scripts/monster.gd`)
- `_rig` and `_rig_clips` use the humanoid clips for idle, walk, run, attack, hit and death, with a hunch laid over them (bent spine, head forward, bent knees).
- The blow lands 0.40 s into the attack clip, matching the damage moment after the red "!" tell.
- Stats, XP and money are unchanged.
- New `KINDS` fields: `model_h` (1.3, the model's rest height) is separate from `h` (1.0, the hunched height used for the capsule, lock-on and health bar), and `r` is the body radius.
- Each goblin varies: size ±8%, five shared skin shades, club 60% or knife 40%.
- `toon.gdshaderinc` gains `vcol_tint`: vertex alpha marks the skin that takes the tint.

**Tests and cost**
- New `tests/goblintest.gd`, 31 checks, 0 failed.
- combatfx, aimtest, artstest, tiertest, hudtest and classtest pass. bugfixes failed one wolf-flinch check on the first run (known to be timing-flaky) and passed on the rerun.
- A camp of 5: 298 draws before and after, +42k triangles, 120 fps (capped) both times.

**Later:** goblin archer, shaman and chief variants. `greendemon.glb` is no longer used by any monster.

**Next:** the parchment minimap and full map (M), then the bag and Item Box, then the town frame-rate pass.

## 2026-12-11: Magic tiers: one circle per tier, chants, rooted big casts (deployed `docs/index-fb32e7b.pck`) (owner: "the higher tier the magic, the more magic circles ... 6 tier max")

Built by the Sonnet builder, reviewed here.

**`scripts/magic.gd` (new) holds all the tier rules.**
- Cast time and movement during the cast:

  | Tier | Name | Cast | Moving while casting | Chant | Screen dim |
  |---|---|---|---|---|---|
  | 1 | Initiate | 0.20 s | half speed | no | – |
  | 2 | Adept | 0.35 s | 35% | no | – |
  | 3 | Expert | 0.90 s | slowed (12%) | yes | – |
  | 4 | Master | 1.35 s | rooted | yes | – |
  | 5 | Grand | 2.00 s | rooted | yes | 0.5 |
  | 6 | Mythic | 3.00 s | rooted | yes | 0.75 |

- `LAYOUT` places the circles, and a tier-N spell draws the first N:
  1. the staff head (upright);
  2. the feet;
  3. over the target, 3.4 m up;
  4. a larger counter-rotating ring at the feet;
  5. a sky circle 12 m over the target (r 8);
  6. a vast ground circle on the target (r 11).
- The circles draw on one after another, so the last one completes at release, then flare.
- Tiers 5–6 dim the sun, ambient light and sky, with no extra lights. Tier 6 streams rune text.
- Element colours come from the tier rules, and so do the chants: 6 original lines each for fire, ice, lightning, light, ki and arcane.
- **Chants:** a hit of 8% of max HP or more (`POISE_FRAC`) breaks a tier-3+ chant.
  - A broken chant refunds half the MP, caps the cooldown at 1.5 s, stuns for 0.3 s and shows "Chant broken".
  - Barrier protects the chant (Mana Shield does not exist yet).
- **Chant Omission:** −25% cast time at tiers 1–3 and −10% at 4–5, never tier 6. It is data only (`stats.has_passive("chant_omission")`); no class has it yet.

**The rest of the build**
- `arts.gd` tiers: fire_bolt 1, ice_lance 1, thunder 2, heal 1, barrier 2, holy_smite 2, ki_blast 1. Weapon arts have no tier.
- `player.gd`: tiered arts go through `_begin_cast`, `_tick_cast` (one chant line per circle as system messages), `_chant_hit`, `_cancel_cast` and `_release_spell`.
  - Debug: `tier_override` (for tests), or Shift+F8 in a debug build, cycles a spell's tier 1–6. Normal play has no tier 3+ spells yet.
- `fx.gd` `FX.circle` gains `opts` (delay, grow, flare, detail, shade).
- `magic_circle.gdshader` gains `detail` (extra rune bands, star, spokes) and `shade` (a dark glass disc, so circles read on grass). It is still one shader.
- `hud.gd`: magic skill circles show a gold tier numeral, and the tooltip says "Tier 2 · Adept".
- `character.gd`: guards in `_cast_pose` for a class change mid-cast.
- **Feel change:** Heal, Barrier and Holy Smite were instant and now take 0.2–0.35 s; Thunder went from 0.25 to 0.35 s.

**Tests and performance**
- New `tests/tiertest.gd`, 38 checks, 0 failed. It covers circle counts for tiers 1–6, cast times, moving vs rooted, the chant break and refund, Barrier protection and Chant Omission.
- New `tests/tiershots.gd` takes screenshots. `artstest` waits for Barrier's cast.
- staffbowtest, aimtest, artstest, combatfx, hudtest, bugfixes and classtest pass.
- A tier-6 cast adds about 25 draws and no lights, with no visible fps drop.

**Builder rules:** the builder stopped one hung Godot task, against the rules. It was its own parse error, and the game never loaded. The save folder was checked and is untouched. `builder.md` now requires a `--check-only` parse check before tests, and reporting a hang instead of stopping it.

**Next:** the goblin model, then the parchment minimap and full map, then the bag and Item Box.

## 2026-12-11: Magic comes from the staff; archers shoot on LMB and strike with the bow on V (deployed `docs/index-550553a.pck`) (owner: "the staff should be the source of the magic"; "ditch the knife or dagger with archer ... lmb should be bow attack ... v for melee")

Built by the Sonnet builder, reviewed here.

**Casting from the weapon**
- `character.gd` finds the held weapon's head: `_head_of()` takes the +Y end of the mesh bounds (the centre, for a tome).
  - `cast_tip()` returns the head in world space for staff, wand, mace (`hammer_small`) and tome (`CAST_ELEV`), and INF otherwise.
  - `player._cast_from()` uses the tip and falls back to the hand, so the Monk keeps his fists.
- Bolts, the upright bolt circle, gather motes and the Ki flash come from the tip. Bolts aim from the tip to the reticle point. The ground circle stays at the feet.
- **Cast pose** (`_cast_pose`, two-bone arm IK `_arm_ik`, `_aim_bone`): the casting hand goes forward at shoulder height, and the staff is raised 58° toward the aim (wand 38°, mace 52°).
  - New action `cast` (`Sword_Idle` base, 0.55 s), used instead of `spell` when holding a casting weapon.

**Archers**
- `classes.gd`: Archer and Hunter have bow and crossbow, Bard has bow and shortbow. Their starter is the bow, with no dagger. Masters inherit this. Thief, Rogue and Assassin keep their daggers. Old saves get the bow through `equip_class()`.
- **LMB:** a quick aimed shot (`_start_shot` / `_loose`): 0.28 s draw, no SP, about ×1.1 damage. Holding fires about 3 per second, aimed by the reticle like spells. The melee combo is off for bow users.
- **V** (`bow_strike`, `_start_bowstrike`, `character._bow_swing`): a blunt swing with the bow. It costs 5 SP, reaches 1.9 m, pushes back and staggers, and cancels a draw.
- **Camera view moved to B** for everyone. `settings._migrate_v` moves old settings files from V to B without key clashes.
- HUD: archers get Shoot (LMB), Bow strike (V), Block and Dodge circles, with a matching first-run hint. The Controls page has the new rows.

**Tests**
- New `tests/staffbowtest.gd`, 36 checks, 0 failed. It covers:
  - the bolt starting at the staff head, more than 0.3 m from the hand;
  - reticle hits;
  - the Acolyte and Monk;
  - no daggers for the archer line, and old saves;
  - LMB costing no SP and auto-fire;
  - Charged Shot;
  - the V strike;
  - B toggling the view;
  - no key clashes;
  - the settings migration;
  - a Swordsman unchanged.
- aimtest, artstest, combatfx, hudtest, menutest, bugfixes and classtest pass; spellshots runs clean.

**Not done**
- Arrows still spawn at the chest, 0.6 m ahead, not at the bow.
- No string-pull animation; the draw reuses the aim clip.
- The torso keeps the combat stance while casting (no twist or recoil).
- The Shoot and Bow strike icons are stand-ins (charged_shot and attack).
- The staff model is short: its head is only about 0.45 m from the hand.

**Next:** magic tiers with stacked circles (PLANS "Magic tiers"), then the goblin model, the parchment minimap, and the bag and Item Box.

## 2026-12-11: Environment redo: Aldwick, terrain, roads that go somewhere (deployed `docs/index-1cd379d.pck`) (owner: "I dont like the random ramps and things that lead to nowhere ... the whole environment needs a redo")

Built by the Sonnet builder over several passes (one hung test window, one usage-limit stop), reviewed here.

**World**
- The test course is gone: sky deck, slide ramp, spire, climbing wall, floating islands, jump pads, and dead-end roads.
- New `scripts/world.gd`:
  - rolling heightmap terrain, with a `HeightMapShape3D` collider (not one big convex shape);
  - `World.height(x, z)` and `World.BASE` = (-64, 114), the open test ground;
  - a river, a lake at (118, 44), and a beach and sea to the west;
  - roads painted onto the ground;
  - the monster camps.
- Falling into the river (y below -1.6) respawns the player.

**Aldwick** (new `scripts/town.gd`; flat, radius about 72; +z is south)
- A stone wall with a south gatehouse at (0, 55) and a north gate at (0, -63), and an "ALDWICK" signpost.
- The market square (radius 16.5) has a fountain, 4 stalls and a notice board.
- The enterable buildings face the square or the main street:
  - guild (0, -22), shop (24, -1), inn (-24, 1), smithy (11, 26);
  - `interior.gd` takes their doors from `Level.SPOTS`.
- A church on a mound at (32, -42).
- Homes with gardens, fences and lamps; the townsfolk walk the new streets.

**Outside the walls** (new `scripts/outskirts.gd`)
- A stone bridge at (0, 82).
- Farms around (26, 106): 5 fields, a barn and a cottage, with a windmill at (-34, 128).
- Ruins on a hill at (158, -60).
- A cave at (187, -26).
- The forest edge at z ≈ -134, with a glowing barrier on the road.
- The coast, rocks at the map edge, and signposts at the forks.
- Monster camps along the roads: slimes by the fields, wolves at the forest, goblins at (138, -24) by the ruins, skeletons, bats and a yeti further out. None are inside the walls.

**Assets**
- MegaKit pieces made in Blender (`tools/blender/make_town.py`) go to `godot/assets/town/`: house_balcony, house_manor, house_cottage2, church, barn, tower_roof and fence_wood (about 3.0 MB with textures).
- The CC0 licence is in `LICENSE-quaternius-medieval-village.txt`.

**Performance**
- Townsfolk are not drawn beyond 70 m, houses cast no shadows, tower roofs are decimated, the iron fence is boxes, and the sea is coarser.
- Fix for the shredded trees: scenery is drawn in MultiMesh cells of 64–128 m, and visibility is measured from the cell centre. The near ranges must therefore stay above half a cell diagonal; there is a comment above `VIS` in `level.gd`.
- Grass and flower counts were raised for the bigger map.
- **Not met: the town frame-rate target.** The machine throttled during testing.
  - Back to back under the same conditions, the new town is 0–15% slower than the old one.
  - The best clean pass was 97–115 fps against 113–121 before.
  - What remains is mostly CPU and physics, such as monster camps within 90 m of the bridge, rather than triangles.
  - Next ideas: a lower-resolution collider, and waking monsters at a shorter range.
- The web pck is 40.7 MB, up 2.5 MB (+6.7%).

**Tests**
- All pass: classtest, hudtest (27), interiortest, guildtest, aimtest, artstest, combatfx, bugfixes, menutest; spellshots runs clean.
- The tests that used fixed positions now start from `World.BASE`.
- envshots has 15 views: overview, town_top, gate, out_gate, square, main_street, church, farms, bridge, ruins, ruins_top, forest_edge, cave, coast, meadow. Extra arguments pick the views.

**Not done**
- The minimap still draws the old round island under the new roads; it is rebuilt in a later step.
- The stalls look boxy.
- The ruins and cave camps sit close to those views.
- There's a small bare patch of grass just outside the wall.

**Next** (in order): the staff casts the magic and archers use the bow, then magic tiers, the goblin model, the parchment minimap and full map, and the bag and Item Box.

## 2026-12-11: One fireball with a trail, smoother movement, arrows head first (deployed `docs/index-a74c163.pck`) (owner: "Fireball should look like a ball of fire with trail, not like separate fires stuck together" (with a reference image); "make the movement smoother please ... just feels stiff"; "arrows look like are backwards")

Built by the Sonnet builder (stopped once by a usage limit, then resumed), reviewed here.
- **Fireball**
  - New `shaders/fireball.gdshader` (the head) and `shaders/fireball_trail.gdshader` (the tail).
  - The head is one camera-facing quad: a radial falloff torn by domain-warped noise, ramping white, yellow, orange, red; it pulses, and its `age` burns it out to smoke.
  - The trail is one ribbon from the ball back along the flight, facing the camera, tapering and cooling to the tail, with no hard seam.
  - `projectile.gd` `_fire_visual` is now head + tail + 6 embers + 3 smoke puffs: 4 draws, down from about 10.
  - The impact is now one fireball that swells and burns down to smoke (`SFX.fireball()`), not a cluster of flames.
  - Seen from the side it matches the reference. The tail is smoother than the reference (no yellow flecks).
- **Arrows**: `arrow.glb` has its head at +Z (0.48 m) and its fletching at the origin; the old code assumed the opposite. The instance is now turned 180° and shifted, so normal shots, Multishot and Charged Shot all fly head first.
- **Movement**
  - New `tests/movetrace.gd` records every frame at a fixed 120 fps.
  - What it found:
    - the facing snapped up to 17° in one frame;
    - starts and stops chained Idle to Walk to Jog, which popped;
    - the feet slid (Jog clip speed wrong by 36%, Sprint by 17%);
    - the body never leaned.
    - Rig and camera had no jitter.
  - Fixes in `player.gd`:
    - a push eases in over 0.1 s (`EASE_IN`, `move_t`, `move_target`);
    - jump, sprint, friction, slide and parkour are unchanged.
  - Fixes in `character.gd`:
    - facing is a critically damped spring that follows the keys (max 9.5° per frame);
    - Idle to Jog with a 0.22 s blend, and Jog to Idle with 0.25 s;
    - clip speeds corrected to Jog 5.85 and Sprint 8.65, so foot slip is about 1.0;
    - the body leans into turns (about ±4–5°), tilts forward when sprinting (−6.7°) and leans back on braking.
  - Fix in `cam.gd`: the third-person camera follows with a slight lag (snaps on big jumps and in first person).
  - Run: 125 ms → 158 ms to 95% speed (a smoother start). The body still reverses its velocity faster than it turns on a 180, a small skate kept for responsiveness.
- **Frame rate**: at the spell test spot this build raised fps from 87 idle / 66 mid-effect (the previous commit) to 107 / 90.
  - The drop since before the HUD (about 120) is the new HUD: about +130 draw calls, mostly the minimap drawn every frame.
  - The minimap is rebuilt as a pre-drawn texture in the environment redo, which should win it back. envshots: 116–121 fps.
- **Tests**: hudtest, aimtest, artstest, combatfx, bugfixes, interiortest, guildtest, menutest and classtest pass.
- **Assets for the next step**: the Quaternius **Medieval Village MegaKit** (Standard, CC0) is downloaded to the scratchpad. It came from OpenGameArt (posted by Quaternius) because itch.io's download needs a browser. It has 176 glTF models, mostly modular building pieces. Not imported yet.
- **Next**: the environment redo (PLANS "Environment redo"), then the bag and the Item Box.

## 2026-12-10: New HUD: round skill icons, player and target frames, round minimap (deployed `docs/index-690658b.pck`) (owner: "remove the instructions top left, thats where the quests are going to go"; "icons for spells/skills need to be circle and have cool icons"; "UI in general needs to be better more organized and more helpful")

Built by the Sonnet builder; a parse error that hung its test (`var free :=` in hud.gd) was fixed and the build finished in review here.
- **`hud.gd` rewritten, following common action-RPG/MMO layout:**
  - **Top left:** the controls box is gone; an empty `quest_box` is kept there for quests.
  - **Top right:** a round minimap (circle mask, ring, an N that turns with the camera), with gold under it.
  - **Bottom left:** a player frame with the class emblem, name, "Lv N Class", HP/MP/SP bars with numbers, an XP bar and a stat-points badge.
  - **Bottom centre:** round skill circles. Each has an icon on an element-coloured disc, a key badge, the cost, a clockwise cooldown sweep with seconds, dimming when it can't be paid, a pulse when ready, and faint locked circles for arts not built yet. Next to them, Attack, Block and Dodge circles.
  - **Hover tooltips** (with the mouse free) show the name, class, cost, cooldown and a one-line description (`desc` added to every built art in `arts.gd`).
  - **Bottom right:** Status (Tab) and Bag (disabled until the inventory exists) buttons.
  - **Top centre:** a target frame (name, level, HP) when locked on or aiming at a monster.
  - **"E Talk" prompts** are now key caps.
  - **A first-run hint** (only with no save) fades after about 12 s.
- **Esc menu:** a Controls page (a two-column table built from the current bindings) and a Credits page (also on the title menu). The `help` action is removed.
- **Icons:** 96 from game-icons.net (CC BY 3.0; Zeromancer's are CC0), rasterised to 128 px in `godot/assets/icons/`, with `CREDITS.md` (artist per icon) and `LICENSE-game-icons.txt`. Artists: Lorc, Delapouite, Andy Meneely, DarkZaitzev, Felbrigg, Willdabeast, Zeromancer. New `icons.gd` (loader, element and class colours) and `credits.gd`.
- **Tests:** new `tests/hudtest.gd` (24 checks, all pass). aimtest, artstest, combatfx, bugfixes, interiortest, guildtest, menutest and classtest pass.
- **Not done:** a rendered-head portrait (the class emblem stands in); the credits text needs a check against what is really in use.
- **Next:** the fireball as one ball with a trail (owner's reference image), smoother movement (owner: "feels stiff"), then the bag and the Item Box.

## 2026-12-10: Kenney's particle textures in the spells (deployed `docs/index-bb5041d.pck`) (owner: "can you find assets online that look good" -> chose Kenney)

Built by the Sonnet builder, reviewed here.
- **Assets:** the [Kenney Particle Pack](https://kenney.nl/assets/particle-pack) (CC0), downloaded from Calinou's Godot packaging.
  - 24 textures at 256 px in `godot/assets/vfx/` (980 KB with imports), plus `LICENSE-kenney-particle-pack.txt`.
  - Fire: fire, muzzle, flame. Flares: flare, star, light. Smoke and scorch: smoke, scorch. Thunder: spark. Holy and ki: magic, twirl.
- **New shader `shaders/tex_fx.gdshader`:** a tinted textured billboard (or flat on the ground) with spin and twinkle. No vertex colours, so no GL black-colour issue.
- **`fire.gdshader`:** mixes a drawn flame shape into the procedural flame (`shape`, `use_shape`, `zoom`, `spin`).
- **`cloud.gdshader`:** takes an optional drawn puff shape.
- **`spellfx.gd`:** `vfx()`, `tex_mat()`, `tex_flash()`, `tex_flat()`. Embers, smoke, mist and sparkles are textured.
- **Fire:** the impact has a drawn billow, a shock ring, a flash and a scorch mark; the bolt has drawn plumes and a hot glint.
- **Ice:** glints, drawn vapour and frost spokes.
- **Ki:** spinning swirls.
- **Thunder and holy:** got sparks, a star and a scorch mark, but they are barely changed because their flashes already wash out.
- **Results:** fire clearly better (a ragged billow and a real scorch mark); ice and ki a little. fps and draws unchanged.
- **Next:** the HUD and UI rework and the bag/Item Box (see PLANS "HUD and UI" and "Inventory and equipment"). Round skill icons need an icon set; asked the owner about game-icons.net (CC BY 3.0, needs credits).

## 2026-12-10: Elements that look like elements (deployed `docs/index-d57ceee.pck`) (owner: "fire and other elements need to look more like the elements. fireball just looks like a red orb")

Built by the Sonnet builder, reviewed here from close-ups.
- **Procedural shaders on camera-facing quads**, in `godot/shaders/`:
  - `fx_common.gdshaderinc`: noise and billboard helpers;
  - `fire`, `cloud` (smoke and mist), `sparkle`, `ice`, `frost`, `ki`;
  - `magic_circle` now pulses.
  - All are unshaded with fog off; there are no lights.
- **Fire Bolt**: a white-hot head with ragged flame plumes streaming back, flame tongues, embers and smoke.
  - On impact a fireball billows up and darkens to smoke, and small flames burn on the scorch mark for about 1.2 s.
- **Ice Lance**: three spinning crystals with a fresnel rim, glints, a cloudy inside and cracks, plus cold vapour and falling glitter.
  - On impact: 9 spikes and a frost bloom (cracks and fern spokes) on the ground.
- **Thunder**: layered violet, light-blue and white strips that crackle over 5 redraws. Forks and sparks leap around the impact, and arcs crawl over the target. It is now blue-violet, not yellow.
- **Holy**: twinkling star motes (`rise`, used by Heal, Barrier and Smite) and a golden light swell.
- **Ki**: a violet and white swirl with a hot heart and aura wisps.
- **Performance**: about +40 draw calls with 3 Fire Bolts and a Thunder alive (about 3%); fps unchanged at the 121 cap.
- **Test fix**: menutest's "Save Game writes the save" still checked `user://save.json` after the test sandbox. It now uses `SaveGame.PATH`. The earlier pass came from a placeholder file at the real path.
- **Not checked**: the web build in a browser; a fireball seen from directly behind; the thunder flash is still bright.

## 2026-12-10: Livelier spell visuals; tests sandboxed (deployed `docs/index-37d810d.pck`) (owner: "make magic more dynamic as well" ... "visuals i mean")

Built by the Sonnet builder, reviewed here. Damage, costs, cooldowns and aiming are unchanged.
- **New `scripts/spellfx.gd` (`SFX`)**: shared materials and meshes, a ground-decal manager (at most 8), and `feel()` (a capped camera shake) plus `tint()` (a soft screen tint in the spell's colour, alpha 0.12 at most, rate-limited).
- **Casting**: element motes spiral into the hand (`gather`), and the circle flares as it draws on (`FX.circle`).
- **Fire Bolt**: a pulsing orb with swirling flames, an ember trail and smoke. On hit: a flash, a ground shockwave, embers and a scorch mark that fades over 4 s.
- **Ice Lance**: a spinning faceted crystal with frost mist and glitter. On hit: ice spikes burst out, plus a frost patch.
- **Ki Blast**: a violet orb with ripple rings.
- **Arrows**: a light streak; Charged Shot's is gold and longer.
- **Thunder**: forked, flickering lightning with branches, a ground flash and a burnt spot. Chain leaps draw jagged arcs.
- **Holy Smite**: a seal, then shafts of light and a gold mark. Heal and Barrier get rising sparkles.
- **Crosshair**: 1.5x bigger, with a dark outline so it reads on grass and sky.
- **Fixed**: `FX.burst` sparks never showed (a one-shot CPUParticles3D emitted on the frame it was added); it now calls `restart()`.
- **Performance**: 121 fps idle and with 3 Fire Bolts plus a Thunder alive; draw calls unchanged; no lights, no shadows.
- **Save loss**: during this build the builder ran tests in parallel and force-killed Godot. That deleted the owner's local `save.json` and `settings.cfg`; no copy was found. The web build's save (in the browser) was not affected.
  - Fix: any run with `-s res://tests/...` now reads and writes `user://test/save.json` and `user://test/settings.cfg` (`_path()` in `savegame.gd` and `settings.gd`), so tests can't touch the real files even if killed.
  - Checked with placeholder files in the real folder, which stayed untouched through menutest, interiortest, guildtest and classtest.
  - The builder agent's rules now say: one Godot at a time, never force-kill.
- New `tests/spellshots.gd` (cast, flight, impact and after, per spell).
- bugfixes is still timing-flaky: a different check fails some runs. It passed on the third run.

## 2026-12-10: Aim spells and shots with the mouse (owner: "for combat spells can you make it so player aims with mouse? fireball and ice lance miss against small enemies because it fires straight")

Built by the Sonnet builder, reviewed here.
- `player.gd` `_aim_point()`: a ray from the camera through the screen centre (mouse captured) or the cursor (mouse free), from the player's head outward, 40 m.
  - Aim assist: it snaps to a living monster whose middle is within 0.8 m (+0.012 m per metre, + half its radius) of the ray, not behind a wall.
- `_aim_art()` runs when an aimed art is pressed (`AIMED_ARTS`: fire_bolt, ice_lance, thunder, holy_smite, charged_shot, multishot, ki_blast). It fixes the aim for 0.8 s and turns the body (not the camera) to face it.
- Bolts, Ki Blast and arrows fly from the hand toward the aim point and home on the snapped monster. Thunder and Holy Smite land on the snapped monster or the ground under the aim (up to 14 m).
- A monster under the crosshair beats the lock-on; otherwise the lock-on target is shot. Charged Shot keeps more of the downward aim when it has a target (so it hits slimes), and flies flat when it has none.
- `hud.gd` `_draw_aim()`: a soft reticle (turning arcs and a dot) that turns gold when it is on a monster. It shows for classes with aimed arts, in combat or while an art key is held, with no window open. Melee is unchanged.
- `tests/aimtest.gd`: 10 checks, among them Fire Bolt and Ice Lance hitting a slime off to the side, the right one of two goblins, and Thunder on the aimed goblin rather than the nearer one.
- Not tested: the free-cursor path (tests use the centre), and web pointer lock. The reticle is faint; it is made bigger in the next step.

## 2026-12-10: Weapons held right, closed buildings, a real door inside (deployed `docs/index-45ea9be.pck`) (owner: "the mage is holding the staff upside down. check all equipment and classes"; "single handed sword is also upside down"; "the buildings look empty from the outside... closed buildings where you cant see inside"; "inside the door to the outside looks like a window")

First step built by the Sonnet `builder` agent and reviewed here (screenshots, tests re-run).
- **Weapons** (`character.gd`: `SLOT_TURN`, `HOLD_R`, `HOLD_L`, `_fill`): the models were right, but every one was laid along the hand's +Z axis, which in the idle pose points down the arm. The staff hung head-down; swords hung tip-down along the leg, which read as upside down. Each model now has its own hold:
  - blades, axes and the mace point forward-out from the fist, with the hand on the haft;
  - the claymore's grip is above the pommel;
  - the staff is head-up, held a third of the way down;
  - the wand points forward and up; the tome lies flat;
  - the spear is upright;
  - the Assassin's off-hand dagger mirrors the main one;
  - bows are kept upright in the off hand with the string toward the archer.
  - `tests/weaponshots.gd` now shoots 24 classes (idle side and front, swing, block, hand close-ups) and makes montages.
- **Buildings from outside** (`level.gd` `kit_house`, `_house_fill`, `_door_box`, `_fill_mat`): the village houses were hollow shells with open windows and arches, so you saw the sky and the far wall through them.
  - Each house gets one dark fill mesh inside its walls and roof, and a plank front door (iron bands, handle, a thin warm line under it) merged into the same mesh.
  - Cost: one shared unshaded material, no shadows, no lights. About +10 draw calls in town, 121 fps unchanged.
  - Front doors sit at the middle of each house's +Z end: a house with an off-centre arch would show it misaligned.
- **The way out inside** (`interior.gd` `_build_room`): the pale glowing panel is gone. The door is now a closed plank door with a frame, iron bands, rivets and a handle, and a strip of warm light on the floor under it.
- New dev tests: `bldshots.gd`, `doorshots.gd`, `weaponlab.gd` / `handaxes.gd` / `wsheet.gd` (tools for tuning holds).
- Not checked: how far weapons clip into the body during swing wind-ups (the staff head dips there); the wand, spear and axes are not carried by any class yet.

## 2026-12-10: The class tree: upgrades and master classes, after Ragnarok Online (deployed `docs/index-6bc6260.pck`) (owner: "class system should have upgrades... swordsman -> knight, cleric to priest to monk... look up how ragnarok did it"; then "you can reuse names. change the ragnarok specific ones like phantom thief")

- Looked up Ragnarok's jobs (Novice -> first job at job Lv 10 -> one of two second jobs at job Lv 40-50 -> rebirth / third jobs; skills carry over). PLANS.md "Classes" has the new tree; names unique to Ragnarok are not used.
- **Six first classes** (`classes.gd BASE`, tier 1): Swordsman, Mage, Archer, Acolyte, Thief, Tamer. **Twelve upgrades** (tier 2, class Lv 20): Knight / Guardian, Wizard / Sage, Hunter / Bard, Priest / Monk, Assassin / Rogue, Beast Lord / Summoner, each with growth, multipliers, weapons, armour, gear, a passive and three arts. **Twelve masters** (`MASTERS`, tier 3, class Lv 40): Grand Knight, Paladin, Archmage, Elder Sage, Warden, Skald, Oracle, Grandmaster, Shadow, Trickster, Beast King, Spirit Caller (built from their upgrade: +1 main-stat growth, Mastery +10% HP/attack/magic, three arts). `Classes.lineage`, `next_classes`, `promote_level`.
- The old classes moved: Warrior -> Swordsman (same arts), Knight's arts -> the Guardian, Ranger -> Archer, Cleric -> Acolyte, Rogue -> Thief, the Monk is now an Acolyte upgrade. The hidden "Sage" became "Magus" (Sage is now an upgrade).
- **Everything carries over:** passives of the whole line (`stats.has_passive`: a Grandmaster has Blessing, Flow and Mastery) and arts: the hotbar shows three per class in the line (keys 1-9, actions art4-art9 added, rebindable), narrower slots with a gap between each class's three. New passives in `stats.gd`: Valor, Spell Mastery, Insight (`mp_cost`), Keen Eye, Lethal, Rhythm, Devotion, Plunder (`gold_mult`), Mastery.
- **Promotion at the guild:** the card has "Class upgrade": both paths with growth, weapons, passive, new arts and their master class; "Become Knight" once the class level is reached (locked and showing the level needed before). The system voice: "Class upgraded: Swordsman > Knight", new arts, passive. Gear changes (Knight greatsword, Assassin twin daggers...). Rank D/B and the exam quests come with Phase 4.
- Saves are version 4: older saves map Warrior/Knight -> Swordsman, Ranger -> Archer, Cleric/Monk -> Acolyte, Rogue -> Thief, keeping the higher class level of a line.
- Checks: classtest (the whole tree, lineage, inherited passives, promotion levels), guildtest (registers a Swordsman, upgrade locked at Lv 5, "Become Knight" at 20 keeps Battle Spirit and the arts, old Knight save -> Swordsman Lv 7), artstest (Guardian and Monk arts on 4-6; a Monk's bar is the Acolyte's three plus its own).

## 2026-12-10: Phase 2 step 4 (part 3): Ranger, Rogue and Monk arts (deployed `docs/index-9c8b8d6.pck`) (owner: "continue")

- **Ranger:** **Charged Shot** (1, 15 SP, 3 s): a draw pose (UAL1 Pistol_Aim, the bow in the left hand) for half a second, then a heavy arrow x3.0 at 55 m/s that **pierces** every monster in its line, +25% crit (Hawk Eye's aimed shot). **Multishot** (2, 20 SP, 6 s): five arrows in a 36° fan, x1.1 each. **Trap** (3, 10 SP, 12 s): an iron snare (ring with teeth, a faint green ring of light) at your feet; the first walking monster to step in is caught: x1.5 pierce, held 2.5 s (1 s for big ones), chilled, "CAUGHT". Two at a time, 20 s each.
- **Arrows** (`projectile.gd` kind `arrow`): the arrow model, tip first, a slight drop, a thin spark trail; pierce damage. Projectiles now test the whole step from one frame to the next against monsters (fast arrows skipped past them), and a piercing arrow stops homing after its first hit (it turned back round to the first goblin).
- **Rogue:** **Backstab** (1, 18 SP, 5 s): a shadow step (purple puffs where you leave and arrive) to just behind the target's back (stopping short of walls; 4 m ahead with no target), then a stab x3.0 that **always crits**. **Smoke Bomb** (2, 15 SP, 14 s): a grey cloud (r ~4 m) for 5 s; monsters inside are **blinded** ("?"): they lose you, cannot notice you or attack. **Steal** (3, 8 SP, 6 s): gold from the monster in front (money x2 + level x3), once per monster; 55% + 3% per LUK, "Missed!" otherwise.
- **Monk:** fists/gauntlets **punch** (UAL1 Punch_Jab / Punch_Cross, UAL2 Melee_Hook as the finisher), blunt damage, a burst of force at the knuckles instead of a blade arc. **Flow** (passive): each hit in the running chain makes the next basic attack 3% faster, up to 30%. **Rush Combo** (1, 20 SP, 6 s): six alternating punches x0.7 that hold the enemy in place, chasing it if it slides off, then a hook x1.5 that sends it flying. **Ki Blast** (2, 10 MP, 3 s): a violet ki orb x2.0 from the palms that staggers. **Counter Stance** (3, 10 SP, 7 s): like Parry Counter (the blow is turned, the answer always crits) but answered with a hook.
- Other weapons' damage types: daggers and spears pierce, maces and fists are blunt, the rest slash (skeletons resist pierce, slimes resist blunt).
- Monsters: `status("blind")` (`blind_t`). Smoke is drawn without vertex colours (on GL the fading vertex colours drew it as a black disc).
- Checks: `tests/artstest.gd` covers seven classes: 23/23 (charged shot pierces two goblins, multishot fans out, trap catches a wolf, backstab, smoke stops a wolf biting, steal, rush combo lands 6+ hits, ki blast, counter stance, punches). New `tests/smokeshots.gd -- <dir>` (the cloud over time). All other tests pass.
- Not yet: the Tamer; bows and daggers have no moveset of their own for basic attacks (the Ranger still slashes with the dagger; aiming with hold-block from PLANS is not built); no arrow ammo.

## 2026-12-10: Magic circles, softer effects, jelly slimes, the wolf faces its prey (deployed `docs/index-d9a54c4.pck`) (owner: "improve the combat animations... everything are basic shapes... for magic, would like magic circles used during cast. Look up what this looks like from isekai animes/mangas. also wolf doesn't look like it's attacking player... make the slimes look more like regular slime, no face, no horns, jelly watery looking")

- **Magic circles** (`shaders/magic_circle.gdshader`, `FX.circle`): researched the anime conventions (TV Tropes "Geometric Magic" / "Instant Runes", Clip Studio and Blender circle tutorials): a circle holding a hexagram, a band of runes, layers that turn independently, a soft glow behind every line, drawn on as the spell happens. Procedural on a quad, additive: outer double ring with a band of 36 hashed glyphs turning one way, the hexagram with small circles at its six points turning the other, inner ring with ticks, a seal in the middle, a faint disc; `grow` draws it on with a sweep, `fade` fades it. Element colours (`FX.ELEMENT`: fire, ice, lightning, light, heal, barrier, arcane). Every spell puts one at the caster's feet (it follows them); bolts also raise an upright one in front of the hand; Thunder opens one in the sky above the target, Holy Smite one on the ground under it. Spells release 0.2–0.25 s after the circle forms.
- **Softer effects** (`fx.gd`): a shared soft radial glow texture and a soft ring texture (`soft_tex`, `ring_tex`, `soft_mat`). Sparks are now glowing embers that shrink as they fly (camera-facing particles) with a **flash** of light at every impact (`FX.flash`); shockwaves are soft rings racing outwards instead of tori; light columns (Heal, Holy Smite) use `shaders/beam.gdshader` (soft at the sides, rising streaks, fading upwards) instead of a solid cylinder; lightning is a thin white-hot core inside a wide glow, with a flash where it lands; spell bolts have a soft halo and glowing trails.
- **Wolf:** its model faces +X (the others face +Z), so it stood side-on to where it was going: a per-kind `turn` (-90° for the wolf). It has no attack clip (only Idle and Walking): monsters without one now do a procedural **bite** (`_bite`: rear back, snap forward and down at the strike, legs scrabbling), on a new `pivot` node between the body and the model.
- **Slimes** (`shaders/jelly.gdshader`, `monster._jelly`): no model any more: a translucent jelly dome (clearer in the middle, brighter at the rim, a wet highlight, a flat wider base, a soft wobble), a few bubbles inside, slightly varied blues; it hops with squash and stretch, breathes when still, flashes on hits and **melts** into a puddle when it dies. No face, no horns.
- Checks: new `tests/monstershots.gd -- <dir>` (wolf mid-bite from the side, slimes idle and hopping). All tests pass; frame rate unchanged (town square 120 fps).

## 2026-12-10: Phase 2 step 4 (part 2): Mage and Cleric arts, spells, monster statuses (deployed `docs/index-a48e74e.pck`) (owner: "continue")

- **Mage:** **Fire Bolt** (1, 8 MP, 1.2 s): a fire orb with a trail (`scripts/projectile.gd`: flies at 22 m/s, homes in a little, hits the first monster in its path, stops at walls) x2.2 magic, sets it **burning** 3 s (30% of magic attack per second, ticking every 0.5 s with orange flashes). **Ice Lance** (2, 12 MP, 4 s): an ice lance x1.8 that **chills** (45% speed for 4 s, blue pulses) and staggers. **Thunder** (3, 20 MP, 8 s): a lightning bolt from the sky on the target (or 7 m ahead) x2.6 with a 0.8 s stun, leaping to two more monsters within 5 m (x1.3) (`FX.lightning`).
- **Cleric:** **Heal** (1, 14 MP, 6 s): +35% HP (x1.2 with Blessing), green pillar. **Barrier** (2, 18 MP, 18 s): absorbs damage worth 40% of max HP for 10 s, a faint blue bubble around you, "absorbed N". **Holy Smite** (3, 16 MP, 5 s): a column of light on the target (`FX.pillar`) x2.4 light damage to everything within 2.2 m.
- Spells use **magic attack** and their **element** meets the monster's resistances; monsters now pop **"WEAK!"** or **"resist"** (goblins and skeletons are weak to light, slimes and wolves to fire, the yeti to fire and resists ice). `player._hit` takes a damage type (sparks in the element's colour); `monster.status("burn"|"slow")`.
- **Art input buffer:** a press while busy (a swing, a cast, a 0.2 s flinch) is kept for 0.4 s and fires as soon as you are free (the test showed presses being dropped).
- Casting (Spell_Simple_Shoot) powers through hits like the other arts. A blow the Barrier soaks whole shows no "0".
- Projectiles check monsters before walls (at point-blank range a bolt aimed down at a goblin hit the ground first).
- Checks: `tests/artstest.gd` now covers all four classes: 13/13. All other tests pass.

## 2026-12-10: Phase 2 step 4 (part 1): Warrior and Knight arts (deployed `docs/index-f51f4f2.pck`) (owner: "continue")

- **Arts** (`scripts/arts.gd` data: name, class, slot, stamina/MP cost, cooldown, text; `player.gd _use_art`): keys **1, 2, 3** (new rebindable actions art1-3, also in the controls box). Each art spends its cost, starts its cooldown, pops its name, and runs on the attack timer (same strike, hit-stop, knockback); arts and the charged spin **power through hits** (no flinch), which the first test run showed was needed (a goblin's bite cancelled Power Slash before it landed).
  - **Warrior:** **Power Slash** (1, 22 SP, 4 s): a lunging cleave, x2.6, knockback 9, launch 3, wide arc, gold slash. **Whirlwind** (2, 30 SP, 8 s): three cuts all round over 1 s while turning (Sword_Regular_C), x1.1 each. **War Cry** (3, 12 MP, 20 s): +30% attack for 12 s (`stats.atk_buff`), red ring, roar (ZzFX `cry`), enemies within 9 m flinch and turn on you (Idle_Rail_Call clip).
  - **Knight:** **Shield Bash** (1, 15 SP, 3.5 s): short-range shove x1.2 that stuns (`monster.parried`), Shield_OneShot clip. **Parry Counter** (2, 10 SP, 6 s): 1 s braced behind the shield; a blow that lands is parried and answered at once with a guaranteed-crit x2.6 strike ("COUNTER"). **Rally** (3, 15 MP, 25 s): +40% defence (`stats.def_buff`) and 2%/s healing for 12 s, blue ring.
  - Other classes: their three arts show on the hotbar greyed with "soon"; pressing one says "not awakened yet".
- **Hotbar** (`hud.gd _draw_artbar`): bottom centre, three slots with key, name, cost (red when you can't afford it), a cooldown that drains from the top, gold edge when ready; hidden for the Wanderer and while a window is open.
- Registering at the guild announces the class arts in the system feed ("Art learned: Power Slash"...).
- Buffs reset on respawn.
- Checks: new `tests/artstest.gd -- <dir>` (windowed, real keys: every Warrior and Knight art, cooldown blocks a second press, buffs, stun, counter: 7/7). All other tests pass.

## 2026-12-10: Phase 2 step 3: real weapons in hand, Animation Library 2 (deployed `docs/index-5547748.pck`) (owner: "continue", then "do what you think is best" on the downloads)

- **Downloads** (OpenGameArt and GitHub, no bot checks; in `downloads/`, git-ignored): Quaternius **Universal Animation Library 2** free tier (`universal_animation_library_2standard.zip`, 10.3 MB, CC0), Quaternius **Medieval Weapons Pack - Sept 2018** (3.7 MB, CC0), and KayKit Adventurers' **staff, wand, spellbook** (GitHub, CC0). Licences in `godot/assets/anim/LICENSE-ual2.txt` and `godot/assets/weapons/LICENSE-*.txt`.
- **Weapons** (`tools/blender/make_weapons.py -- <downloads> godot/assets/weapons`): 27 models (swords incl. golden and claymore, axes, hammers, daggers, spear, scythe, 4 bows, arrow, 5 shields, staff, wand, spellbook), real sizes (sword ~0.95 m, shields 0.45 m, staff 1.1 m), grip at the origin and the blade along +Y. The pack's materials are Diffuse BSDF, which glTF drops (everything was white): rebuilt as principled with the same colours. 1.4 MB in all.
- **Hands** (`character.gd`): a right-hand slot and a left-hand slot (`offhand`, BoneAttachment on LeftHand) filled from the driver's `weapon_model` / `offhand_model` (swapped when they change, cel-shaded, textured copies for KayKit). A shield hangs from the hand with its face out; when blocking with one, it is held upright in front of the chest facing forward (the shield clip turns the fist palm-down, so a hand-relative shield lay flat). Shown while the weapon is drawn.
- **Class gear** (`classes.gd MODELS` kind -> model, `gear(id)`; `player.equip_class()` on start, registration and load): Wanderer plain sword; Warrior sword; Knight sword + heater shield; Ranger dagger + bow in the off hand (no bow moveset yet); Mage staff; Cleric mace (small hammer) + round shield; Rogue dagger; Monk fists; Tamer a short blade standing in for the whip. `stats.weapon_kind` follows, so proficiency is right (a Mage with a staff hits at 100%).
- **Animation Library 2** (`assets/anim/ual2_standard.glb`, same Unreal-style rig as the townsfolk: `quat_bonemap.tres`): 43 clips merged into the character clip library (each pack posture-corrected from its own mannequin: `_clip_part`). Used now: the **sword combo** Sword_Regular_A / B / C (combo hits 1–3; the finisher keeps the big Sword_Attack), **Sword_Dash_RM** for the sprint slash, **Idle_Shield** for blocking with a shield, **Hit_Knockback** when a blow takes over 15% of your HP, and NPC chores: the smith hammers with TreeChopping and now holds a hammer (Standee `weapon_model`/`combat`; clang and sparks every stroke), a guild veteran folds his arms (Idle_FoldArms), a drinker at the inn's bar (Consume, looped). Sword_Block turned out to be a quick low deflection, so the sword-only guard stays the tuned overlay. Available for later: Shield_OneShot (bash), Shield_Dash, Melee_Hook, OverhandThrow, Farm_*, Idle_Lantern, Chest_Open, Zombie_*, Slide_*, NinjaJump_*.
- Townsfolk no longer load a hidden sword (only drivers that set `weapon_model` get one).
- Checks: new `tests/weaponshots.gd -- <dir>` (each class idle / mid-swing / blocking). All tests pass (interiors 20/20 after fixing which inn person rests you, bug fixes 13/13: the block check now also accepts a parry, since a bite landing right after the press is one).

## 2026-12-10: Bug fixes: slide lean, hit reaction, enemy health bars, blocking; enemy hit flash (deployed `docs/index-bfbb6f8.pck`) (owner: "after sliding, character looks like he's leaning. No character getting hit indicator/animation. hp bar for enemies doesn't move. blocking also doesn't work")

- **Lean after sliding:** the importer drops clip tracks that never change (`remove_immutable_tracks`), so bones without a track in the standing clips kept the slide pose's spine/chest roll. `character.gd` now resets the skeleton to rest (`reset_bone_poses`) on the first clip frame after a procedural pose (`was_proc`). Measured: spine turned 26° while sliding, 0.6° after (was the full lean).
- **Enemy health bars:** the bar quads used a billboard material, which ignores node scale, so the red part never shrank. The bar node now faces the camera itself (`bar.global_basis = camera basis`), the red part drains from the right, and a light **chip** shows the damage just taken, catching up after 0.45 s.
- **Getting hit:** a flinch (Hit_Chest) that interrupts a swing that has not landed yet, 0.2 s before the next swing, and **poise**: at most one flinch per 1.2 s so a crowd cannot stun-lock you (the first version without poise got the player killed by four goblins in the combat test). Rolls, charges, plunges and spins carry on. Plus a **red flash** on the character (`hurt_flash`, every toon material tinted, `character.gd tint_mats`) and a **red vignette** at the screen edges (`hud.gd hurt_vig`, radial gradient), which also pulses slowly under 25% HP.
- **Blocking:** it worked only for blows from roughly where the camera looked, with no pose to show it, and right mouse needed pointer lock (so it did nothing on the web). Now: a **guard pose** (`character.gd GUARD` blended over the clip with `_overlay`, sword arm up and across, a jolt on each blocked blow), the character turns to the lock-on target or nearest monster within 6 m (`player._guard_dir`), the guard covers the front half, right mouse blocks without pointer lock, and a blocked blow gives sparks, "BLOCK", a small hit-stop and a step back. Parry and costs unchanged.
- **Enemy hit flash** (owner: "add hit indicator to enemies as well"): every hit lights the whole monster up (white, gold on a crit, blue when parried) and fades in 0.22 s: an additive unshaded overlay material put on all its meshes only while flashing (an overlay costs a draw per mesh). Adds to the damage number, sparks, squash and the shrinking health bar.
- Checks: new `tests/bugfixes.gd -- <dir>` (windowed, real keys: slide lean, flinch, flash, vignette, stun, guard up, bite blocked, wolf flash on and off, wolf bar and chip: 13/13). All other tests pass (combat fx 10/10 after the poise fix). Deploy kept `index-eeb64ce.pck` for cached pages.

## 2026-12-09: Fantasy townsfolk; web starts on lower graphics; Windows .exe (deployed `docs/index-eeb64ce.pck`, 35 MB: the unused VRoid NPC models are now left out of exports) (owner: picked option (a), downloaded the Quaternius zips; "check the web version. very laggy and buggy. Does this mean a godot exe will have no issues?")

- **Townsfolk** (`tools/blender/make_townsfolk.py -- <downloads> godot/models`): the free tiers give 2 outfits (Peasant, Ranger) x male/female x 2 colourways, the Superhero base bodies (only their heads are used: vertices mostly weighted to Head/neck_01; eyes and eyebrows too), 8 hair/beard/eyebrow pieces, and dark/light skin. All share one 65-bone Unreal-style rig with the head bone in the same place, so the head and hair are just re-skinned to the outfit's armature. The kit's hair texture is grey (the paid version tints it in a shader): tinted in Blender per person (black, brown, auburn, blonde, grey). Clothes decimated so each model is ~12k triangles; base-colour textures only, 1024 px (hair 512, eyes 256), JPEG in the .glb (~1–1.4 MB each). 8 people: `folk_farmer`, `folk_labourer`, `folk_baker`, `folk_weaver`, `folk_hunter` (hooded, beard), `folk_scout` (hooded), `folk_elder` (grey beard), `folk_ranger`.
- Godot: `retarget/quat_bonemap.tres` (Unreal-style names to the humanoid profile), set on each `folk_*.glb.import` (`PATH:Rig/Skeleton3D`). `character.gd` keeps one clip library per skeleton kind (`libs`, keyed by bone count): the posture fix had been computed for the first skeleton (VRoid) and shared, which made the townsfolk stand with legs wide apart. Height scale 0.93 (the models are ~1.8 m).
- Swapped in everywhere: the 10 plaza NPCs (`main.gd` NPCS: farmer, baker, labourer, elder, weaver, scout jogging, ranger, hunter...; the child is gone for now), the guild (receptionist = baker, onlookers = hunter and ranger, tables), the shop (farmer as shopkeeper, weaver browsing), the inn (elder innkeeper, patrons, a dancer, barmaid), the smithy (labourer smith, farmer apprentice). The player is still VRoid. Downloads stay in `downloads/` (git-ignored); licences in `godot/models/LICENSE-quaternius-*.txt`, README updated.
- **Web lag:** `settings.gd auto_quality()`: until the player picks a quality in Options (`quality_chosen`, saved), native starts on High, the web on Medium, or Low when the browser draws on integrated graphics (Intel UHD here). Not measured in a visible browser yet.
- **Web bug found and fixed:** right after a deploy, browsers with the cached page failed to load the game (404 on the deleted old pack). Each deploy now keeps the previous pack (see "How to build and publish").
- **Windows .exe:** new export preset "Windows Desktop" (`build/win/Isekai.exe`, one 132 MB file with the game inside; `godot --headless --path godot --export-release "Windows Desktop" build/win/Isekai.exe`). Checked: boots on the NVIDIA RTX A3000 (OpenGL 3.3, Compatibility). Godot prints "Attempt to disconnect a nonexistent connection ... skeleton_updated" on quit: harmless.
- Checks: all tests pass (movement, combat, class, NPC speeds, menu 14/14 with the real files untouched, guild 23/23, interiors 20/20, combat fx 10/10); `tests/folkshots.gd -- <dir>` (new) lines the 8 up. Perf: townsfolk are cheaper than the VRoid NPCs (town square 121 fps / 1124 draw calls vs 88–104 / 1220).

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
2. Copy `godot/build/index.*` into `docs/`, rename `index.pck` to `index-<commit>.pck`, and point `"mainPack"` (and its `fileSizes` key) in `docs/index.html` at it. **Keep the previous `index-<old>.pck` until the next deploy** (delete the one before it): GitHub Pages lets browsers cache `index.html` for up to 10 minutes, and a cached page still asks for the old pack; deleting it made the game fail to load ("Failed loading file index-<old>.pck") right after each deploy.
3. Commit and push `main`; Pages rebuilds in about a minute.

Characters: `blender --background --python tools/blender/make_player.py -- <vrm_dir> <out_dir> export godot/models` (same for `make_outfits.py`); the VRoid source files come from github.com/madjin/vrm-samples.

Checks: `godot --headless --path godot -s res://tests/movetest.gd --fixed-fps 60` (movement), `tests/combattest.gd` (kills slimes, levels up), `tests/classtest.gd` (class rules), windowed `tests/guildtest.gd -- <dir>` (guild registration with real input), `tests/interiortest.gd -- <dir>` (every door, talk, rest, leave), `tests/combatfx.gd -- <dir>` (combo, spin, plunge, slide kick, parry, perfect dodge), `tests/perf.gd` (mesh counts), `tests/sfxtest.gd` (sounds), `tests/npctest.gd` (NPC speeds); windowed: `tests/playtest.gd -- <dir>` (scripted play test with screenshots and fps), `tests/perfprobe.gd` (what costs frame time).

Debug flags in the page address: `?at=x,y,z,yaw,pitch`, `turn=1`, `rot=deg`, `shot=1`, `close=1`, `watch=n`.
