# DESIGN: the game design reference

The full design of the isekai action RPG (moved out of PLANS.md on 2026-12-17; code comments that cite PLANS.md "Classes", "Economy", "Magic tiers" and so on mean the sections here). **Do not read this whole file:** grep for the heading you need (`grep -n "^##" DESIGN.md`) and read that section only. Milestones and acceptance criteria live in PLANS.md; the current state in STATUS.md.

## The game in one paragraph

You wake up in a fantasy world as an adventurer. The world is open in the *Breath of the Wild* sense (no loading screens inside a region, monsters roaming in packs, a few huge monsters you can see from far away and choose to fight or avoid), but it is split into regions that **unlock as you progress**: a barrier, a broken bridge, a sealed mountain pass or a guild rank gates each one. Each region has villages, towns and cities with NPCs, shops, an adventurer's guild and quests. You level up, spend points on stats and skills, fight with swords, axes, maces, bows and magic, recruit a party, and buy or tame monsters to ride.

## Pillars

1. **Moving through the world feels great.** Keep the Apex-style movement (sprint, slide, mantle, climb, wall kick) and its look (the slide pose follows Apex Legends: low, reclined, lead leg out, trailing hand on the ground), and add riding.
2. **The world reacts and is alive.** Monsters roam, hunt, sleep and flee. Towns have routines. Big monsters are landmarks.
3. **Progress you can see.** New regions, a status screen with numbers going up, better gear, a growing party, a guild rank badge.
4. **The isekai fantasy.** A class read by the guild's appraisal crystal and promoted through the ranks, a status window, skills with names, an adventurer's guild with ranks F to S, appraisal, an item box, a tavern to recruit companions.

## World and progression

| # | Region | Theme | Settlements | Monsters (examples) | Big monster | Unlocked by |
|---|---|---|---|---|---|---|
| 1 | Meadowlands | Green hills, farms, lakes | Aldwick (starting village), Brookhaven (town) | Slimes, wolves, goblins, giant rats | Hill Giant | Start |
| 2 | Whisperwood | Old forest, ruins, mist | Elf village of Lirien | Spiders, treants, goblin shamans, bandits | Ancient Treant | Guild rank E and main quest 1 (the barrier at the forest edge) |
| 3 | Ironcrest | Hills, mines, a walled city | Ironcrest (city: castle, market, arena) | Orcs, golems, wyverns (young) | Stone Golem King | Rank D, main quest 2 (repair the bridge) |
| 4 | Frostspire Peaks | Snow, ice caves | Mountain town of Hallow's Rest | Yetis, ice wolves, frost wraiths | Frost Wyrm | Rank C, cold-resistance gear |
| 5 | Mirefen | Swamp, poison, sunken temple | Stilt village | Lizardmen, toads, poison slimes, undead | Hydra | Rank B |
| 6 | Ember Wastes | Volcano, demon ruins | Demon outpost (neutral) | Fire elementals, demons, salamanders | Elder Dragon (final) | Rank A, main quest finale |

- **Maps (owner 2026-12-18, like Ragnarok Online):** the world is a set of maps, each loaded on its own. A region is several maps (not one map per town): for example Meadowlands South (Aldwick, farms, cave, den), Meadowlands East (hills, ruins), Brookhaven and its lake. Follow a road to a map's edge and a short loading screen brings you to the matching edge of the next map. Exits are signposted with where they lead and the level range; region gates (rank, a broken bridge, a barrier) block an exit until you qualify. Each map is about 600 m to 1 km across, sized to load in a few seconds on the web, with its own monsters, level range and look; a painted skyline hints at neighbouring regions. The world map shows the regions and their maps. The map fills in as you explore: fog clears around everywhere you have been (no watchtowers).
- **Town signposts:** every village, town and city has a signpost at its entrance with its name. Reaching it registers the settlement, and fast travel always lands there. There are no fast-travel points outside settlements.
- **More enemy variety (owner, 2026-12-23):** new species, not only recoloured or bigger ones. First new kinds come with the map expansion (PLANS.md MX.2); each later region brings its own set (table above).
- Monsters are levelled by region. Straying into a later area is possible in places but dangerous.
- Day and night: some monsters only come out at night, and shops close.


**Bestiary direction (owner, 2026-12-23: "Think stereotypical isekai monsters: hobgoblins, orcs, giants, etc.").** Classic fantasy kinds, each fighting in its own way, spread so that something new turns up every few levels:

| Levels | New kinds | How they fight |
|---|---|---|
| 1-8 | Horned rabbit, wild boar, giant spider, goblin archer | quick hops, a straight charge, webs that slow, arrows from range |
| 8-15 | **Hobgoblin** (leads goblins), goblin shaman, kobold, **orc**, dire wolf | shield and orders, heals and firebolts, packs with traps, heavy blows that break a guard, pack howl |
| 15-22 | Orc warrior and orc chief, ogre, lizardman, treant, harpy | group tactics, ground slam, spear reach, roots, dives from the air |
| 22-30 | Troll, minotaur, stone golem, wraith, young wyvern | regenerates unless burned, charge and stagger, armour that needs blunt or magic, passes through blows, breath and flight |
| Landmarks | **Hill Giant** (Meadowlands), later the big monster of each region | seen from far away, phases, breakable parts |

Variants (a tint, a size, an "elite") come on top of these and do not count as new kinds. Original designs only.

### Environment redo (owner 2026-12-11: "improve the town ... I dont like the random ramps and things that lead to nowhere. Minimap too is weird, the circle markers are not accurate and does not fit the aesthetic of the game. the whole environment needs a redo")
Today's map is the old movement test course: a flat round island, a plaza with 8 houses in a ring, straight roads that stop in the grass, and a sky deck, a stepped spire, a climbing wall, floating islands and jump pads that lead nowhere. It becomes the start of the Meadowlands, built so that everything is somewhere and every road goes somewhere.
- **Rule:** no structure without a reason. Parkour stays (climbing, mantling, sliding), but on things that belong in the world: walls, rooftops, rocks, ruins, cliffs and trees, not test props.
- **Terrain:** gentle rolling hills from a heightmap (HeightMapShape3D collider, cheap on the web). There are a river with a stone bridge, a small lake, cliffs and rocks at the edges, and the sea on one side with a beach.
- **Aldwick (the starting village):** a low stone wall or palisade with a gate, a gatehouse and the town signpost.
  - Streets wind from the gate to a market square: a fountain or well, market stalls, notice board.
  - The guild hall, Aldwick Goods, The Sleeping Slime inn and Ironhand Smithy face the square or the main street.
  - A small church on a rise.
  - Homes in clusters with gardens, fences, washing lines and barrels; lamp posts along the streets.
- **Outside the walls:** farms with fields and a windmill, pasture with fences, an orchard. Roads lead out to:
  - the forest edge (the Whisperwood border, closed by the barrier for now);
  - old ruins on a hill (the Spire Ruins, climbable, with a view);
  - a cave or dungeon mouth;
  - the coast.
- **Monster areas** sit along those roads at distances that match their levels: slimes near the fields, wolves at the forest edge, goblins at the ruins.
- **Assets:** the Quaternius **Medieval Village MegaKit** (CC0, free Standard tier, glTF; same artist and style as the village pieces and townsfolk already in use): walls, gates, modular houses, market stalls, props. Only the pieces used are imported. Plus the Kenney and Quaternius nature pieces already in the game.
- **Minimap (rebuilt, done 2026-12-12):** drawn from the real level data, so it is accurate.
  - The terrain, water, roads, walls and building footprints are rendered once into a texture, in an old-map style: parchment ground, ink outlines, painted water and soft forest tint.
  - It rotates with the camera inside the round frame, with a fantasy compass.
  - Markers are small icons, not plain circles: the guild crest, an anvil, a bag of goods, a bed for the inn, the gate, the quest target, a red claw for monsters nearby. Each is placed exactly at its world position.
  - A full-screen map on M uses the same drawing, with fog that clears where you have been (see "World and progression").
- **Performance (web):** merged meshes per area, MultiMesh for repeats (fences, crops, trees), no extra lights, distance culling, and the same fps checks as now (envshots).
- **Web budget (2026-12-16):** about 20 fps in the town square on Intel UHD at Low. The card's time follows the triangles on screen (about 25–45 ns each), so new scenery needs simple far models and no outline on Low. Measure with `tests/webbench.js` before and after.
- **Frame budget (2026-12-16, desktop, High):** the town square runs at 5.7 ms a frame. Run `tests/perfbench.gd` before and after any build that adds to the HUD, the town or the monsters, and don't let a spot get slower. HUD elements redraw only when they change (`_refresh()` in `hud.gd`). Monsters and townspeople far from the player move in fewer steps; keep that for the Tamer's beasts and party members only when they are far away.
- **Build order:**
  1. ~~Terrain, layout and roads (test course removed).~~ Done 2026-12-11.
  2. ~~Aldwick's wall, gate, square and streets with the MegaKit.~~ Done 2026-12-11.
  3. ~~Farms, river, ruins and other destinations.~~ Done 2026-12-11.
  4. ~~Minimap and full map (M).~~ Done 2026-12-12. The quest-target marker has a hook and waits for quests.
  5. ~~Monster areas placed along the roads.~~ Done 2026-12-11.
  - Left over: a frame-rate pass (the HUD's 13–23 fps cost first, then physics, monster wake range, collider resolution), less boxy stalls.

## Settlements and services

Every town has some of these, and cities have all of them:

- **Adventurer's Guild:** a quest board, rank-up exams, rewards, bounty hunts, monster material buy-back.
- **Item shop:** potions (HP, MP, stamina), antidotes, food, camping kit, return scrolls.
- **Equipment shop:** weapons and armour, which vary by town and region tier.
- **Blacksmith:** upgrades weapons and armour with materials and repairs; later, crafting.
- **Magic shop:** spell tomes, staves, accessories, enchanting.
- **Inn:** rest (heal, pass time), save, rumours.
- **Tavern:** recruit and dismiss party members, buy drinks for rumours.
- **Stable / beast tamer:** buy a horse, keep and heal tamed monsters, buy saddles.
- **Church / healer:** cure curses, revive fallen party members.
- **Bank:** store money and items (not lost on death).
- **Market stalls:** food, crafting materials, the occasional rare item.

## Systems

### Stats (the "status window")
- **Primary:** STR (physical power), VIT (HP, physical defence), AGI (speed, dodge, attack speed), DEX (crit, bows, precision), INT (magic power, MP), MND (magic defence, healing, MP regen), LUK (drops, crit).
- **Derived:** HP, MP, Stamina, physical attack, magic attack, physical defence, magic defence, crit chance and damage, move speed, carry weight.
- **Damage types:** physical slash, pierce and blunt; magical fire, ice, lightning, wind, earth, light and dark.
- **Resistances:** per damage type, as a percentage (it can be negative, which is a weakness), from race, gear, buffs and skills. Monsters have weaknesses: skeletons take extra blunt, slimes resist blunt, ice monsters fear fire.
- **Status effects:** poison, burn, freeze, shock, stun, bleed, curse, slow; buffs such as haste, barrier, regen and might.

### Classes (core system: everything else builds on it)

The class is who you are in this world: it sets your stat growth, what you fight with, what you wear, your skills and your look. It is shown at the top of the status window, on the guild card and over your head when appraised.

**Getting a class.** You arrive with no class ("Wanderer": any weapon at reduced power, no arts). The first quest in Aldwick is registering at the Adventurer's Guild: you touch the appraisal crystal, which reads your aptitudes (random per character, rolled once and kept on the card; owner 2026-12-18: play counters dropped, they always favoured the sword the player starts with) and shows every base class with an aptitude grade from S to F. You choose freely; a high grade gives a small starting bonus (+2 to that class's main stat). Registering also gives the class's starter outfit and weapon.

**Skills, the crystal and applying for a class (owner, 2026-12-18; replaces "the crystal reads class aptitudes and you pick a class at registration").** "The crystal gives you a SKILL. Magic, swordsmanship, archery should be their own skills. Player starts out as Adventurer and during the equipment buy tutorial, they just get a dagger. ... they need to complete a few other beginner quests before applying for class change."
- **Adventurer** is the starting class (the old Wanderer, renamed): no class growth, any weapon at reduced power, basic dagger attacks. The shopping tutorial gives (lets you buy) **a dagger only**.
- **Skills** are their own track, separate from classes: Swordsmanship, Archery, Magic, Faith (holy), Stealth, Beast Taming, Defence (shields and armour), Martial Arts. Each has a level (1 to 10 for now) that **grows by use** (swing a sword, cast, shoot, sneak, block...). Defaults to confirm: growth by use, Elder Scrolls style; each skill level gives a small bonus to that kind of action and unlocks a basic art at a few levels, usable by any class.
- **The crystal** at registration reads the character's aptitude grades **per skill** (random, rolled once, nudged by the goddess questions) and **awakens one skill** at level 1: the best grade (ties at random). The grades then set how fast each skill grows (S fast, F slow); a skill you have no aptitude for can still be trained, slowly.
- **Applying for a class:** at the receptionist, from **character level 5** (owner, 2026-12-23: "player starts out as adventurer, at level 5 user can apply for actual class"; replaces the default of three beginner jobs), for a class whose key skill is at a minimum level (default: level 3, tuned so that normal play has at least one key skill there by level 5; Swordsman needs Swordsmanship, Mage Magic, Archer Archery, Acolyte Faith, Thief Stealth, Tamer Beast Taming). Several classes can be open at once; the player chooses. The class then adds its growth, proficiencies, passive and class arts as now; the upgrade tree (tier 2 and 3) is unchanged.
- **Skill trees (owner, 2026-12-18: "skill tree is needed as well. that way basic magic like blast can be unlocked so player can go the mage path"):** every skill has a small tree. **Skill points** come with character levels (1 per level, on top of the stat points) and from some quests. The **root node of every tree is open to anyone** for 1 point, even for a skill the crystal did not awaken: that is how a dagger-wielding Adventurer starts a new path. Example: the Magic tree's root is **Blast**, a basic mana bolt that works with any weapon in hand (weaker without a staff or wand); casting it grows the Magic skill, so the player can reach Magic level 3 and apply to be a Mage. Other roots: Swordsmanship "Power Slash", Archery "Aimed Shot" (needs a bow), Faith "Minor Heal", Stealth "Sneak", Beast Taming "Calm Beast", Defence "Brace", Martial Arts "Palm Strike". Deeper nodes need the skill's level and the node before (passives such as +damage or cheaper MP, and new arts). The tree shows in the Skill page (locked, available, learned; hover for details). Class arts stay class arts; tree arts can be put on the art bar next to them. Phase 5 grows the trees in full; M4.6e builds the system with the root and two or three nodes per skill.
- Old saves keep their class; their skills start at a level matched to how far the class has come.
- **Beginner rework (owner, 2026-12-26: "stupidly grindy and not fun at all to try to get beast tamer lvl 5"; replaces "awakens one skill at level 1").** The crystal awakens the best of the **six class key skills** (never Defence or Martial Arts, which have no class) at **level 3** and learns its tree root free, so the key-skill requirement is met at registration and **character level 5** is the real gate (the "few beginner quests first" rule stands). Every skill grows in normal fighting: tree arts feed their own skill whatever is in hand; Taming also grows from killing beasts and fighting beside a calmed beast (Calm Beast 5 XP, 6 s cooldown); Faith gives more for Minor Heal and more again in combat; the smithy sells a cheap bow (and sword) that the shopping tutorial accepts. Each class skill's tree gets a second active art for 1 point at skill level 2 (Sweeping Cut, Pinning Shot, Arc Burst, Sacred Spark, Shadow Step, Beast Ally: a beast fights beside you for 15 s). Target: level 3 to 5 in about 20-35 early kills. Old saves: the awakened skill rises to 3, never lowered.

**Goddess questions (when the intro is built; owner 2026-12-18).** In the arrival scene the goddess asks a few questions whose answers nudge the crystal's random grades, at most one step per skill, stored on the character (`classes.gd aptitude(seed, nudges)`). The questions must not point at classes: personality and situational dilemmas ("a stranger is cornered by thugs: you...?"), never "do you like swords?".

**The class tree (decided 2026-12-10, after Ragnarok Online's jobs).** The owner asked for upgrades like "swordsman -> knight, cleric -> priest -> monk", with Ragnarok as the reference: there, a Novice takes a first job at job level 10, each first job splits into two second jobs at job level 40-50 (Acolyte -> Priest or Monk, Swordman -> Knight or Crusader...), and later rebirth and third jobs; skills carry over. Here: Wanderer -> one of **six first classes** at registration -> at **class level 20** one of **two upgrades** -> at **class level 40** that upgrade's **master class**. Names that are Ragnarok's own (Lord Knight, Champion, Stalker, Assassin Cross...) are not used; generic ones are fine (owner, 2026-12-10).

**Upgrade at class level 15** (owner, 2026-12-23: "20 is too far and makes the game too repetitive"; was 20). The master class unlocks at class level **30** (owner, 2026-12-23; was 40).

| First class (tier 1) | Upgrade (tier 2, class Lv 15) | Master (tier 3, class Lv 30) |
|---|---|---|
| Swordsman | Knight (two-handed offence) / Guardian (shield, defence) | Grand Knight / Paladin |
| Mage | Wizard (destruction) / Sage (scholar, utility) | Archmage / Elder Sage |
| Archer | Hunter (traps, hawk) / Bard (songs) | Warden / Skald |
| Acolyte | Priest (healing) / Monk (fists, ki) | Oracle / Grandmaster |
| Thief | Assassin (lethal strikes) / Rogue (tricks, plunder) | Shadow / Trickster |
| Tamer | Beast Lord (big beasts) / Summoner (spirits) | Beast King / Spirit Caller |

| First class | Main stats | Weapons (full power) | Armour | Passive | Arts |
|---|---|---|---|---|---|
| Swordsman | STR, VIT | Sword, greatsword, axe, battle axe, spear, shield | Heavy | Battle Spirit: damage rises as HP falls | Power Slash, Whirlwind, War Cry |
| Mage | INT, MND | Staff, wand, tome | Cloth | Mana Flow: faster MP regen | Fire Bolt, Ice Lance, Thunder |
| Archer | DEX, AGI | Bow, crossbow, dagger | Light | Hawk Eye: aimed shots crit more | Charged Shot, Multishot, Trap |
| Acolyte | MND, VIT | Mace, staff, shield, fists | Medium | Blessing: healing stronger, cleanses | Heal, Barrier, Holy Smite |
| Thief | AGI, LUK, DEX | Dagger, dual daggers, short bow | Light | Shadow Step: backstabs crit | Backstab, Smoke Bomb, Steal |
| Tamer | LUK, MND | Whip, short bow, dagger | Light | Beast Bond: tamed monsters fight beside you | Tame, Command, Beast Heal |

- **What an upgrade brings:** its own growth, multipliers, weapons and armour, a new passive (Knight Valor +15% attack, Guardian Bulwark cheaper blocking, Wizard Spell Mastery +15% magic, Sage Insight arts cost 20% less MP, Hunter Keen Eye and Assassin Lethal +5% crit, Bard Rhythm faster stamina, Priest Devotion +20% healing, Monk Flow, Rogue Plunder +25% gold, Beast Lord and Summoner partner passives), and three new arts. **Everything learned before is kept:** the arts of every class in the line (hotbar 3 -> 6 -> 9, keys 1-9) and their passives. A master class keeps its upgrade's weapons, gets +1 more growth in its main stat, the Mastery passive (+10% HP, attack, magic) and three more arts.
- **Arts built so far:** all six first classes (the Tamer since 2026-12-17, with its own whip moves), plus the Guardian and the Monk. The other upgrades' and masters' arts are named and show "soon" on the hotbar.
- **Promotion:** at the guild (the receptionist: "Class upgrade" on the card), once the class level is reached; the guild-rank requirement (D for the upgrade, B for the master) and a promotion exam / master trial quest come with the quest system (Phase 4).
- **Growth:** each class adds its own automatic stat growth per level on top of the 3 free points, and scales max HP, MP and stamina differently.
- **Proficiency:** class weapons hit at full power and unlock their arts; other weapons can be used at -30% damage and without arts. Armour heavier than the class allows slows movement and stamina regen.
- **Moveset:** each class has its own controls on top of the shared movement: Guardian raises a shield and parries; Archer has an aim mode (hold block to aim, attack to shoot); Mage and Acolyte cast with a hotbar; Thief can crouch-sneak for backstabs; Monk chains punches; Tamer gives its monster orders.

**Hidden classes (the isekai surprise).** Never listed until unlocked; the appraisal crystal reveals them when conditions are met: Magic Swordsman (sword skill 20 + a magic school at 10), Magus (four magic schools at 10), Dragon Knight (Knight line + tame a wyvern), Hero (main story). These are strong but have unusual requirements.

**Subclass (from tier 2).** Pick any other class you have reached level 10 in as a subclass: you get its weapon proficiencies and its tier-1 skills at 70% power, but not its passive or stat growth.

**Changing class.** At any guild, for a fee. Skill points spent in a class stay with it, so returning later restores its skills. Stat points are not refunded (a respec at the church costs money). Each class keeps its own class level, which is what tier requirements check; character level is shared.

**Ties to the other systems.** Gear has class proficiencies and class-flavoured looks; **shops sell everything, not just your class's gear**: any weapon or armour can be bought (for a future class change, a subclass, companions, or to use at reduced power), and the shop marks items your current class is proficient with (and those a companion could use); what a shop stocks depends on the town and region, not on your class; guild quests can ask for a class ("Knights wanted for escort"); party companions use the same classes, with synergy bonuses for a balanced party (front line + ranged + healer); human enemies (bandits, knights of a rival order) use the same classes and their AI follows the class; appraisal shows an enemy's class and level.

**Arts in game since 2026-12-10:** Swordsman, Guardian, Mage, Acolyte, Archer, Thief, Monk (scripts/arts.gd, keys 1-9 by class line; spells and arrows as projectiles with damage types, burn/chill/blind statuses, traps, a shadow step, punches with Flow); the rest show "soon". **Data.** `godot/scripts/classes.gd` (in place since 2026-12-09; skill trees, tier-2/3 growth and outfits still to fill in): growth per level, HP/MP/stamina multipliers, proficiencies, armour weight, passive, skill tree, tier, branch, requirements, starter kit and outfit. New classes are data, not code.

### Levelling
- XP from kills, quests, discovery and crafting. Level cap 60, smooth curve. Your current class also gains class XP (see Classes).
- Each level gives stat points (3) to spend freely, plus automatic growth from your class.
- Adventurer rank is a separate track (see below).

### Adventurer ranks (F, E, D, C, B, A, S)

Every registered adventurer has a rank on their guild card. Rank is earned, not levelled: it rises with **guild points** from completed quests, then a **rank-up exam** at the guild. It decides which quests you may take, which regions open, what the guild pays and how NPCs treat you.

| Rank | Title | Typical level | Points to qualify | Exam | Unlocks |
|---|---|---|---|---|---|
| F | Novice | 1–5 | start (registration) | none | Gathering, delivery, slime and rat hunts in Aldwick; basic guild services |
| E | Apprentice | 5–12 | 100 | Clear a goblin den with a guild examiner watching | Hunts of wolves and goblins, escort on safe roads; Whisperwood (region 2) with main quest 1 |
| D | Journeyman | 12–20 | 400 | Defeat a named monster (bounty) solo or in a party | Bounties, tier-2 class promotion exam, Ironcrest (region 3) with main quest 2; guild storage |
| C | Veteran | 20–30 | 1,200 | A dungeon clear to floor 10 | Escort of nobles, dungeon permits, Frostspire (region 4); a guild discount at shops |
| B | Elite | 30–40 | 3,000 | Win a ranked duel at the Ironcrest arena | Tier-3 master trial, Mirefen (region 5), guild-requested emergency quests (stampedes) |
| A | Hero-class | 40–50 | 7,000 | Slay a region's big monster | Ember Wastes (region 6), royal requests, the best guild rewards |
| S | Legend | 50+ | by the guild master | Story finale or a special feat | Unique quests, the S-rank card; NPCs across the world recognise you |

- Quests have a rank: you can take quests of your rank and one above (with a warning); lower-rank quests give fewer points.
- **Guild points** come from quests (more for higher-rank quests and for clean completion), bounties, stampede defence and monster materials sold to the guild.
- **Skip exams:** beating a monster well above your rank early (the isekai "new recruit is a monster" moment) offers an early exam; you still can't jump more than one rank at a time.
- The rank shows on the guild card, the status window and as a small badge in the HUD. Shopkeepers, guards and adventurers react to it (an F-rank gets laughed at in the tavern; a B-rank gets bows).
- Failing a quest costs a few points; abandoning many quests in a row can bring a warning from the receptionist, never a demotion below your exam rank.
- Companions have their own ranks too; a party's rank for quest purposes is its leader's.

### Skills
- **Weapon skills** improve with use: sword, greatsword, axe, mace and hammer, spear, dagger, bow, crossbow, staff. Use unlocks active arts, such as a sword's dash slash, a bow's charged shot or an axe's whirlwind.
- **Magic schools:** fire, ice, lightning, wind, earth, light (healing, holy), dark (curses, drain). Learned from tomes or trainers, levelled by casting.
- **Skill points** from levels unlock passive and active nodes in the **class skill tree** (see Classes) and in small trees per weapon and magic school; a class only opens the weapon and school trees it is proficient in.
- **Isekai unique skills** (rare, from story or hidden quests): Appraisal (see enemy stats and weaknesses), Item Box (a bigger inventory, kept on death), Mana Sense (shows hidden things), Language Comprehension (a story flavour).
- Hotbar of 4 active skills plus 2 spells, swapped from the skill menu.

### Magic tiers (system built 2026-12-11: magic.gd, tiers 1–6, chants, Chant Omission flag; spells above tier 2 arrive with the upgrade classes) (owner 2026-12-11: "the higher tier the magic, the more magic circles. (reference isekai anime on this) Create a tier system for magic. like maybe 6 tier max")
Isekai anime grade spells in ranks: the bigger the spell, the longer the chant and the more circles stack up around the caster and over the target. Our own version has 6 tiers. **The number of magic circles equals the tier**, so a player can read a spell's power from across the field.

| Tier | Name | Circles (where) | Cast | Power and reach | Unlocked |
|---|---|---|---|---|---|
| 1 | Initiate | 1: at the staff head | Instant to 0.3 s, can move | A single target, short reach | First caster class, Lv 1–10 |
| 2 | Adept | 2: staff head + under the feet | 0.4–0.6 s, can walk | A single target or a small area | First class, Lv 10–20 |
| 3 | Expert | 3: staff, feet, one over the target | 0.8–1.0 s, slowed | An area (about 5 m), or a chain | Upgrade class (Wizard, Sage, Priest...), class Lv 15 |
| 4 | Master | 4: + a second, larger ring at the feet; layers counter-rotate | 1.2–1.5 s, rooted | A large area (about 8 m), status effects | Upgrade class, class Lv 30 |
| 5 | Grand | 5: + a huge circle in the sky over the target | 2.0 s, rooted, chant on screen | A field-wide area (about 12 m); the sky darkens | Master class (Archmage, Elder Sage, Oracle...), class Lv 40 |
| 6 | Mythic | 6: + a vast circle across the ground, the stack rising into the sky; the screen dims, rune text streams | 3.0 s, rooted, interruptible; one per long rest or a long cooldown | Ruinous; one per master line, its signature | Master class Lv 60 plus a trial quest |

- **Chants:** tier 3 and up shows a short chant in the system-message style as the circles form (a line per circle). Being hit hard while chanting (above a poise threshold) breaks the spell and refunds half its MP. Barrier, Mana Shield and armour that adds poise protect a chant.
- **Chant Omission:** a passive skill from the upgrade classes, and a classic isekai trope. It cuts cast times by 25% (tier 1–3) and 10% (tier 4–5); it never applies to tier 6.
- **Circles:** each tier adds a ring layer with its own runes and colour by element: fire orange-red, ice pale blue, lightning violet-white, earth amber, wind green, light gold, dark purple-black. The layers draw on one after another (the cast build-up), counter-rotate, and flare on release. This uses the existing magic-circle shader (`magic_circle.gdshader`), with one more layer per tier.
- **Mapping the current spells:**
  - Mage: Fire Bolt, Ice Lance and Thunder are tiers 1–2.
  - Wizard: Blizzard and Chain Lightning are tier 3; Meteor is tier 4.
  - Sage: Earth Spike, Dispel and Mana Shield are tier 2–3.
  - Archmage and Elder Sage: Starfall and Absolute Zero are tier 5; Mana Burst, Spell Echo and Arcane Ward are tier 4; Gravity Well is tier 5.
  - Each master line gets one tier-6 signature.
  - Acolyte, Priest and Oracle holy magic and Bard songs use the same tiers.
  - Weapon arts (sword, bow, fists) are not magic tiers.
- **Data:** each art in `arts.gd` gets a `tier` (1–6). The cast time, circle count and chant come from the tier, not hand-set per spell.
- **Spell scrolls and tomes** in shops are graded by tier, so a tier-4 tome needs a tier-4-capable class.

### Combat
- Light and heavy attacks, combos, a charged attack, dodge roll with brief invulnerability, block and parry with a shield, lock-on, and stamina for dodging, sprinting and heavy attacks.
- **In since 2026-12-09 (owner: "make combat more dynamic"):** a 4-hit combo with buffered presses (mashing flows; the 4th hit launches), attack magnetism and lunge onto the enemy in front, a sprint dash slash, hold attack for a charged spin (360°), a plunge from the air with a shockwave, a slide kick that launches, air attacks that keep a launched enemy up (juggles), parry (block as the blow lands) and perfect dodge (roll as it lands: slow motion), both opening a counter (next hit crits ×1.5); hit-stop, screen shake, slash arcs, sparks, shockwave rings, knockback, a hit counter, and a red "!" tell before every monster attack. Since 2026-12-10 (later): magic circles under every spell (drawn on, turning layers, element colours), soft glows, embers, flashes and beams instead of plain shapes, jelly slimes, the wolf bites. Since 2026-12-10: a guard pose when blocking (it turns you to the nearest threat and covers the front half), a flinch with poise (one per 1.2 s), a red flash and vignette when hit, enemy health bars with a damage chip, and a hit flash on enemies. Still to come: per-class movesets and weapon arts (Phase 2), heavy attack on its own button, enemy attack patterns.
- **Casters cast from the weapon** (done 2026-12-11) (owner 2026-12-11: "for the mage, the staff should be the source of the magic. looks like player is using hand to cast"): bolts, magic circles and cast motes come from the staff's head (wand tip, tome for tome users), and the cast pose raises or points the staff. The Monk keeps fists.
- **Archers fight with the bow** (done 2026-12-11; since 2026-12-16 the string is drawn to the cheek and arrows leave from the bow) (owner 2026-12-11: "ditch the knife or dagger with archer and instead hit with the bow. lmb should be bow attack and not a skill/ability. v for melee or something"):
  - No dagger: the bow is the archer line's only weapon (Archer, Hunter, Bard and their masters).
  - LMB is a quick aimed shot, no SP, with a short draw.
  - **V** is a melee bow strike (a blunt swing with the bow) for enemies in your face; Camera view moves from V to B.
  - The skills (Charged Shot, Multishot, Trap) stay on 1-3.
- **Weapons:** one-handed sword, greatsword, katana, rapier, dagger and dual daggers, axe, battle axe, mace, war hammer, spear and halberd, bow, crossbow, staff and wand, shield, plus magic tomes as off-hand.
- **A real goblin** (done 2026-12-12, built from the townsfolk rig; archer, shaman and chief variants still to come) (owner 2026-12-11: "goblin doesnt look like a goblin"; today it uses Quaternius's green demon model). No verified CC0 animated goblin turned up, so we build our own from what is already in the game:
  - the Quaternius Universal Base Character (CC0, on the same humanoid rig as the townsfolk, so every existing clip works), scaled to about 0.75;
  - green skin, long pointed ears and a hooked nose added in Blender (`tools/blender`), and yellow eyes;
  - a ragged loincloth and leather scraps, a crude club or rusty knife;
  - a hunched walk, achieved by slowing and lowering the clip.
  - Goblin variants later: archer, shaman (a staff and a tier-1 spell), and a bigger chief.
- Monster AI: patrol, notice (by sight and sound), chase, attack patterns, flee at low HP (wolves), call for help (goblins). Big monsters have phases and breakable parts.
- Loot: materials, money, gear with rarity (common to legendary) and random bonus stats on rarer drops.

### Quests
- **Main story:** each chapter opens the next region.
- **The opening chapter is gentle** (F rank, levels 1–5), so the systems are learned one at a time, isekai style ("a newcomer's first jobs"):
  1. Wake in the meadow; reach Aldwick's signpost (movement).
  2. Register at the guild (class choice, guild card).
  3. **Herb gathering:** pick 5 healing herbs at the meadow's edge (gathering, the item box, the quest log).
  4. **Slime extermination:** clear 5 slimes threatening the farm fields (combat basics, lock-on, magic stones).
  5. **Delivery:** take potions to the farmer and learn a recipe (shops, money).
  6. **Rat cellar / bat cave:** a small cave with bats and giant rats (dodging, a first tiny "dungeon").
  7. **Goblin scouts:** drive off 3 goblins near the road (blocking and class arts), which reveals a goblin den and leads to the E-rank exam.
  Later chapters raise the stakes; the first region's big monster (Hill Giant) is optional until the end of chapter 1.
- **Guild board:** hunts (kill N), bounties (a named monster), gathering, escort, delivery and investigation. Repeatable, scaled by rank.
- **NPC side quests:** small stories with choices and rewards.
- Quest log with tracking, map markers and objective steps.

### Opening and tutorial (owner, 2026-12-18; replaces the old "wake in the meadow" start)

The plot stays a mystery for now. The opening is comedic isekai and doubles as the tutorial; each step is a quest with a HUD hint, and nothing moves on until the player does the thing it teaches.

1. **Earth (cutscene):** the player in their bedroom, gaming. A truck crashes straight through the wall. Pure absurdist comedy (the truck should not fit in the room, the timing should be deadpan).
2. **The goddess:** a white void and a goddess with standard isekai exposition. She offers a menu of cheat skills and every one has a ridiculous excuse: "out of stock", "currently broken", "under maintenance", "region-locked", "reserved for a premium hero". She gives up and rolls a **random cheat skill**. Her small talk includes the **goddess questions** (see Classes) that nudge the crystal grades without mentioning classes.
3. **Arrival:** a short camera pan over Aldwick, showing a lively town of humans and non-human races (elves, beastfolk, dwarves). The player reacts to being isekai'd and remembers "Status Window".
4. **Status and skills (quest 1):** hint "Press [Status]". The status window gets **hover tooltips on skills** (description and numbers) and **click to open a Skill page** (full details). The quest asks the player to inspect the cheat skill, then close the window.
5. **The guild:** the player decides to visit the guild. The hall is lively (adventurers drinking, arguing, browsing the board). A hint points to the reception desk. Registration: receptionist, crystal; the crystal awakens one skill. The player stays an Adventurer.
6. **First friends:** registration awakens a skill (see Classes: Skills), not a class. **No free starter gear at the desk.** A friendly veteran adventurer (or a small party) comes over, congratulates the newcomer, hands over pocket money (enough for a basic weapon, a light armour piece and a potion) and leaves. They become the first entries in the **Relationships** tab.
7. **Shopping:** hints lead to the smithy (buy and equip **a dagger**, nothing else) and to Aldwick Goods (buy a healing potion).
8. **The board:** back at the guild's big physical board, with NPCs standing around reading it. The tutorial forces one starter job: Herb Gathering.
9. **Combat and healing:** while gathering, a slime ambushes the player (a cheap shot that knocks HP down). Combat tutorial hints; after the kill, a hint to drink the potion.
10. **End:** a casual message ("That's the tutorial. The world's yours: go do adventurer things.") and free play. The rest of the opening chapter jobs stay on the board.

**Cheat skills:** a pool of modest skills, one rolled at random (the owner keeps cheat skills modest; limits to be set per skill). The unlimited **Item Box** stays a perk every isekai'd person gets ("standard issue", the goddess says), so the random cheat skill comes on top of it. Ideas for the pool: Appraisal+ (see monster stats and loot), Lucky Star (better drops, small crit chance), Polyglot (read ancient texts, talk to some monsters), Second Wind (once per rest, survive a killing blow at 1 HP), Beast Affinity (tame chance up), Haggler (better shop prices). Each has one funny flaw in its description.

**Relationships:** a tab in the menu listing NPCs the player knows: portrait or name, where they are, how they met, an affinity level (stranger, acquaintance, friend, close friend; rivals too, like the tavern bully before he is beaten) and a short note that changes with events. Quests and gifts raise affinity; choices can lower it.

**Old saves** skip the opening and the tutorial.

### Side quests (owner, 2026-12-18)

A mix of quick one-offs and multi-step chains with branching outcomes and lore. Inspiration: The Witcher 3, Baldur's Gate 3, The Elder Scrolls: quests that start small and turn out to be something else, environmental storytelling (a scene tells the story before anyone speaks), moral choices with no clean answer, and consequences that show up later (an NPC remembers, a shop closes, someone moves town). Written with isekai flavour.

- **One-offs:** a few minutes each, one twist at most. Examples for Aldwick: the baker's flour keeps vanishing (rats, then a starving kobold child: chase it off or feed it, and it later turns up as a helper); a love letter to deliver that the player can read on the way.
- **Chains:** 3-6 steps, at least one real choice with two or more outcomes, stored on the character. Example: **The Weeping Well**: villagers hear crying at night; clues in town (a missing-person notice, a locked diary, the well's history at the church) lead to a drowned girl's ghost bound to the well by a broken promise. Exorcise her (the church's way, a reward and the priest's favour) or finish her business (find what she lost, a unique accessory, and the priest is cold to you after).
- **The mystery thread:** small hints across side quests that someone else in this world came from Earth (a cafe with a "new" dish called "hamburg", a statue of a hero in sneakers). Not explained yet.

### Class quests (proposal, owner left the design to Claude, 2026-12-18)

Each first class has a short chain from about class level 5 to 14 that teaches what the class is about and ends in its **class trial** for the first upgrade (replacing the generic yeti trial for that class). The trial's last step offers a choice that slightly shapes the upgrade (a small passive or title either way). Ideas:
- **Swordsman, "The Notched Blade":** an old swordsman at the inn spars with you, then asks you to recover his sword from the goblin chief's trophies. Return it (he teaches a stance: block bonus) or keep it (a good sword, and he is disappointed).
- **Mage, "Overdue":** a library grimoire has escaped and is possessing objects around town; chase it, then seal it (a tier-2 spell early) or bargain with it (it becomes a talking spellbook accessory that comments on your fights).
- **Archer, "One Arrow":** a hunter's moving-target challenge, then tracking a wounded stag to a poachers' camp; report them (guild reward, and they hate you) or take their bribe (coin and a rare arrow type).
- **Acolyte, "The Pilgrim's Bell":** escort a pilgrim to a roadside shrine through skeletons; at the shrine she turns out to be under a necromancer's charm. Break the charm (she joins the church) or follow it to its source (a lead for a later chain).
- **Thief, "Honest Work":** a contact from the town's quiet underworld wants a deed stolen back from a crooked merchant; give it to the poor family it was taken from or to the contact (a fence for stolen goods).
- **Tamer, "The Runaway Ranch":** a farmer's escaped monsters are loose; tame them back or set them free; ends with a second partner slot (one active at a time) or a beast-bond passive.
Class quests are given by a class mentor NPC who becomes a Relationship.

### Guild board, live (owner, 2026-12-18)

The board shows the world's contracts, not just the player's: **do not filter** to what the player can take. High-rank, locked and already-taken contracts appear alongside available ones ("Rank B: Wyvern nest, Ironcrest road", "Taken by the Iron Wolves party"), each with a clear state (available, above your rank, locked, taken). Contracts are drawn at random from isekai-themed templates and change over time (after resting or each in-game day): monster hunts, wanted criminals and bandits (bounties on people), investigations (clues to find), gathering, escorts (an NPC who follows and can be hurt), deliveries. A few fixed story or tutorial jobs sit among them.

### Taming chance (owner, 2026-12-18)

Taming never has a 100% chance. The chance is worked out on each attempt from the monster's **remaining HP** (lower HP, better chance) and its **strength** (level above yours and tier: normal, elite, boss; stronger means much more likely to fail). Bosses cannot be tamed. A failed attempt costs the MP and angers the monster; the HUD shows the chance before the cast. Today's rule (always works at 35% HP or below) is replaced.

### Economy
- **First shops (done 2026-12-17):** one currency, gold (G), as the game shows now; copper and silver only if prices ever need them. Usables cost their value and sell for 40%; gear costs three times its value and sells for its value; materials sell at full value. Aldwick stocks levels 1 to 8, common and uncommon; rarer pieces stay drops. Aldwick Goods has potions, food, cloth, cloaks, accessories and magic gear (until the magic shop); Ironhand Smithy has the rest.
- **Build order for Phase 3:** 1 shops (done), 2 smith upgrades (done), 3 church (healing, respec) (done 2026-12-17: heal free to level 5 then 2 G x level; respec 50 G x level, first free).
- **Smith upgrades (done 2026-12-17):** +1 to +5 for gold and monster materials, about +6% of a piece's stats per level (rounded so every level shows a gain); no failure and no breaking. Starter pieces cannot be raised.
- Currency: copper, silver and gold (100 copper = 1 silver, 100 silver = 1 gold).
- Prices vary a little by town, and some goods are regional (furs sell well in the south).
- Sources: monster materials sold to the guild or shops, quest rewards, treasure chests, bounties.
- Sinks: gear, potions, upgrades, inn, stable fees, mounts, party wages, fast travel (small fee), respec.

### Party
- Recruit up to 3 companions at taverns, through quests or story. Each has a class from the same class system (and can be promoted), their own level, gear and skills; a balanced party gets synergy bonuses.
- Simple AI orders: follow, attack my target, defend me, hold position, use skills freely or only on command.
- Companions can be knocked out and revived. Some have personal quests.

### Mounts
- **Buy:** a horse at the stable (the basic mount, fastest on roads).
- **Tame:** weaken certain monsters and use a taming item (giant wolf, a riding lizard for swamps, a ram for mountains, a giant bird with a glide). Each has strengths by terrain.
- **Late game:** a flying mount (a young wyvern) from a quest.
- Mount stats: speed, stamina and level; they gain bond with use. Whistle to call your mount; it waits at stables when you fast travel.
- Riding: gallop with stamina, jump, mounted attacks (bow and spear are best).

### Inventory and equipment
- **Slots (done 2026-12-16):** main hand, off hand, head, body, hands, feet, cloak, two accessories; 76 pieces for levels 1 to 14, from drops and the guild. Still to come: higher levels, shops, upgrades at the smith.
- **Bag (done 2026-12-16, key I):** small, 20 slots, items stack. A quick-use slot on H.
- **Loot (done 2026-12-16):** monsters drop materials, magic stones and potions as pickups. Still to come: selling (with the shops), crafting uses, key items, a potion cooldown if needed.
- **Item Box** (done 2026-12-16) (the player's cheat skill, owner 2026-12-10: "itembox cheat skill is unlimited"): unlimited storage, its own tab in the inventory window, with "Store all". It is given to the player for now; picking a cheat skill at the start comes later.
- The armour look changes on the character (all sets and cloaks done 2026-12-16): fitted pieces made in Blender on the player's own body, shown for what is worn.

### HUD and UI (owner 2026-12-10: "remove the instructions top left, that's where the quests are going to go"; "icons for spells/skills need to be circle and have cool icons instead of square with names"; "UI in general needs to be better, more organized and more helpful")
Following common action-RPG and MMO practice: the centre stays clear for combat, the most important information sits closest to the character, and the screen carries less.
- **Top left:** the quest tracker. The controls box is removed; the controls move to a Controls page in the Esc menu, plus short hints in context ("E Talk").
- **Top right:** a round minimap with a compass, and gold under it.
- **Bottom left:** the player frame. A round portrait, name, class and level, HP/MP/stamina bars and a thin XP bar.
- **Bottom centre:** round skill buttons with an icon, a key badge and the MP/SP cost. A clock-sweep shows the cooldown, the button is dimmed when the cost can't be paid, and the ring is coloured by element. Hovering shows the name and description.
- **Bottom right:** small round menu buttons with keys: Bag (I), Status (C), Map (M), Quests (J).
- **Top centre:** a target frame (name, level, HP) when locked on or aiming. The system messages stay.

## Isekai tropes to build in

Researched from isekai anime (sources: CBR's trope articles, Kodansha's K MANGA blog, TV Tropes' "New Life in Another World Bonus", Wikipedia's Isekai entry) plus genre staples. Each trope below is turned into a game feature, with the phase it lands in.

| Trope | In the game | Phase |
|---|---|---|
| **The arrival** ("Truck-kun": a sudden death on Earth, then a goddess in a white void) | Opening: a short Earth scene ends abruptly; a goddess (or system voice) in a white room lets you pick your look and **one isekai bonus**, then drops you in a meadow outside Aldwick in your Earth clothes | 3–4 |
| **The cheat skill** (the "new life bonus": one unique ability) | Pick one at the start: Appraisal+, Item Box, Skill Copy (learn an enemy's art after surviving it), Mana Overflow (more MP), Monster Speech (talk to and tame monsters), Lucky Star (better drops). **Kept modest, not game-breaking** (owner's call): each is a flavour and convenience edge that grows slowly with use, never a win button; exact limits (cooldowns, costs, caps per level) to be decided later | 4–5 |
| **The status window and the system voice** (stat sheet pop-ups, "You have learned [Fire Bolt]!" messages) | The Tab status window (exists) plus a system message feed: level ups, skills learned, titles earned, skill evolutions, as blue isekai text boxes | 2 (feed done 2026-12-09: level ups, class, card; skills and titles later) |
| **The guild registration scene** (the receptionist, the crystal, the onlookers' reaction) | The class registration: a receptionist NPC, the appraisal crystal glows by aptitude; an S-grade makes it flare or crack, and nearby adventurers react with lines and whispers | 2 (done 2026-12-09, `guild.gd`; desk outside the hall until it has an interior) |
| **Rank F start and the rank-up** (everyone starts at the bottom; strong newcomers rise fast) | The adventurer ranks F to S (see Adventurer ranks): guild points, exams, early exams for strong newcomers | 4 |
| **Guild card** | An item showing name, class, rank, level and kill counts; shown to gate guards (higher ranks get into restricted areas) | 2–4 (card done 2026-12-09, shown by the receptionist; gate guards later) |
| **Appraisal / identify** | The Appraisal skill reads monsters (level, class, weaknesses, drops), items (hidden stats, curses) and NPCs (title, class); unidentified rare items until appraised or taken to a shop | 4–5 |
| **Item box** (endless magic inventory, food stays fresh) | Inventory with weight limit; the Item Box skill removes the limit for a set number of slots and keeps them on death | 2 |
| **The "useless" skill that is secretly broken** | Some cheat skills and hidden classes start weak and look useless (Fruitmaster-style "Gathering", "Cooking") but evolve into very strong ones at high levels | 5 |
| **Skill levels, evolution and fusion** ("[Swordsmanship] has evolved into [Sword Saint]") | Skills level by use; at max they evolve; two maxed skills can fuse into a new one (e.g. Fire Magic + Swordsmanship → Flame Blade) | 5 |
| **Titles** ("Slime Slayer", "Dragon Slayer", "Guild's Hope") | Earned from feats; each gives a small passive bonus; one title shown on the status window and to NPCs, who comment on it | 4 |
| **Monster cores / magic stones** | Monsters drop magic stones (size by monster tier) that the guild buys; also used for crafting and enchanting | 3 |
| **The tamed cute monster** (the slime, the fluffy wolf; "cute faces with monstrous strength") | A starter pet: a tamed slime that follows you, grows with you, can evolve, and fights; it is the Tamer's first partner and available to every class through a quest | 5–7 |
| **Races: elves, dwarves, beastkin** | Elf village Lirien (region 2), dwarf smiths in Ironcrest, beastkin traders and companions; race-specific shops and quests | 8+ |
| **The Demon Lord and the summoned Hero party** | A Demon Lord in the Ember Wastes; a kingdom's officially summoned "Hero" party from Earth appears as rivals or allies through the story; the hidden Hero class ties in | story |
| **Party betrayal** (the strong one kicked out by an ungrateful party) | An early story beat or side quest option: an NPC party abandons you in a dungeon, which starts a hidden-class unlock | story |
| **Modern knowledge** (Earth recipes, inventions, the famous mayonnaise) | Cooking and crafting with "Earth recipes" that NPCs have never seen: sell them to the inn and shops for big money and reputation; some unlock new shop stock in town | 3 |
| **Slow life** (the farm, the cosy home after an overworked life) | A buyable house in Aldwick (later others) with storage, a small farm plot and decor; optional, for players who want downtime | 6+ |
| **Dungeons with floors and a core** | Dungeons with numbered floors, a boss every 5 floors, a dungeon core at the bottom; the guild ranks dungeons | 8+ |
| **Monster stampede** (a wave threatens the town) | A town-defence event: guild-wide emergency quest, waves at the gate, rewards and rank points | 6 |
| **The adventurer's tavern** (the bully who picks a fight with the newcomer) | A tavern scene after registration: a rank-D bully picks a fight; winning gives a title and a friend | 3–4 |
| **Corrupt noble** (a staple, but overdone) | Use sparingly and give them motives: one noble questline with choices, not a cartoon villain | story |
| **Magic academy** | Optional: a mage academy in Ironcrest with classes, exams and rival students (good for the Mage line) | 8+ |
| **Long, joking title** | Quest and achievement names in light-novel style ("That Time I Got Chased by Twenty Slimes") | any |

**Left out on purpose:** casual slavery and slave markets, and the leering fan-service humour some series use. They are genre staples but they don't fit this game. Harem routes are replaced by companion **bonds** (affinity that unlocks personal quests and combo skills); whether bonds can become romance is an open question.

## Art direction and assets

The anime cel look stays. Humans are **VRoid** models, which suit an anime isekai. Monsters, weapons, props and buildings come from **Quaternius**, **KayKit** and **Kenney**, all CC0. Their low-poly stylised look sits well under the cel shader and outlines.

### Asset sources (free and open)

| Use | Pack | Licence | Notes |
|---|---|---|---|
| Town buildings, walls, props (downloaded 2026-12-11, for the environment redo) | [Quaternius Medieval Village MegaKit](https://quaternius.com/packs/medievalvillagemegakit.html), Standard tier (via [OpenGameArt](https://opengameart.org/content/medieval-village-megakit)) | CC0 | 176 glTF models, mostly modular building pieces (walls, floors, roofs, doors, balconies, overhangs) plus props; import only what is used |
| Spell effect textures (in use since 2026-12-10) | [Kenney Particle Pack](https://kenney.nl/assets/particle-pack) (via [Calinou/kenney-particle-pack](https://github.com/Calinou/kenney-particle-pack)) | CC0 | 24 of its 80 textures, at 256 px, in `godot/assets/vfx/` (licence file alongside) |
| Humans (player, NPCs) | VRoid sample models via [madjin/vrm-samples](https://github.com/madjin/vrm-samples) | CC0 (HairSample M/F, Shibu, Vita, Vivi, Victoria); AvatarSample A–C: pixiv terms (free in games, no credit, do not resell the files) | Already in use |
| More human races (elves, demons, goth) | [VRoid Studio CC0 models (OpenGameArt)](https://opengameart.org/content/vroid-studio-cc0-models) | CC0, released by pixiv | VRM 0.x; AvatarSample D–G, D Darkness, base male and female, hair samples. Tagged elf and demon |
| Isekai outfits | Built in Blender: tunics, leather and plate armour pieces, cloaks, robes on the VRoid bodies (tools/blender) | Ours | VRoid's free "CLCT for FANTASY" items exist inside VRoid Studio, but their licence for reuse is unclear: avoid |
| Fantasy human outfits (in use since 2026-12-09 (free tiers; tools/blender/make_townsfolk.py)) | [Quaternius Modular Character Outfits – Fantasy](https://quaternius.com/packs/modularcharacteroutfitsfantasy.html) on [Universal Base Characters](https://quaternius.com/packs/universalbasecharacters.html) | CC0 | Nov 2025: 12 outfits from 62 modular parts, 3 colour textures each, glTF; humanoid rig "compatible with the Universal Animation Library" (the clips already in use); base characters average 13k tris, 20 hairstyles, tested on Godot 4.3. Part of each kit is free (not itemised on the page; the rest is the paid source tier). Stylised, not anime: mixing it with the VRoid player needs the owner's call |
| Adventurer characters, skeleton enemies | [KayKit Adventurers](https://godotengine.org/asset-library/asset/2129), [KayKit Skeletons](https://godotengine.org/asset-library/asset/2566) | CC0 | Knight, barbarian, mage, rogue; skeletons with 90+ animations; good reference rigs and weapons |
| Monsters (50, animated) | [Quaternius Ultimate Monsters](https://quaternius.com/packs/ultimatemonsters.html) | CC0 | glTF; attack, death, walk and run animations. The exact list still needs checking after download |
| More monsters | [Quaternius Animated Monsters](https://quaternius.itch.io/lowpoly-animated-monsters) | CC0 | Dragons, skeletons, slimes (FBX/Blend, convert in Blender) |
| Animals and mount bases | [Quaternius animated animals (OpenGameArt)](https://opengameart.org/content/animated-animales-low-poly) and its farm animals (horse) | CC0 | Wolf, horse, eagle; a rider seat is added in Blender |
| Weapons | [Quaternius Medieval Weapons](https://quaternius.itch.io/lowpoly-medieval-weapons), [Low Poly RPG Pack](https://opengameart.org/content/low-poly-rpg-pack), [medieval weapon pack](https://opengameart.org/content/medieval-weapon-pack) | CC0 | **In use since 2026-12-10** (the OpenGameArt Sept 2018 version, 22 models; staff, wand, spellbook from KayKit Adventurers on GitHub): Swords, axes, hammers, bows, shields, daggers, staves, tomes; maces and spears may need modelling in Blender |
| Props | [Quaternius Fantasy Props MegaKit](https://quaternius.com/packs/fantasypropsmegakit.html) | CC0 | 200+ props: potions, chests, market stalls, weapons, furniture (free standard tier) |
| Villages and towns | [Quaternius Medieval Village MegaKit](https://quaternius.com/packs/medievalvillagemegakit.html), [Kenney Fantasy Town Kit](https://opengameart.org/content/fantasy-town-kit) | CC0 | Modular houses, walls, roofs (176 models in the free tier) |
| Cities and castles | [Kenney Castle Kit](https://www.kenney.nl/assets/castle-kit) | CC0 | Walls, towers and gates, glTF |
| Nature | [Kenney Nature Kit](https://kenney.nl/assets/nature-kit) | CC0 | 330 trees, rocks and plants |
| Animations (humans) | [Quaternius Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) and [Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) | CC0 | **Library 2 free tier in use since 2026-12-10** (sword combo, shield, knockback, chores; no bow/staff/dagger clips in the free tier). Humanoid rig, Godot-tested; melee and armed combos. Retargeted onto VRoid in Godot (SkeletonProfileHumanoid); the free tier is part of the set |
| Magic effects | [Kenney Particle Pack](https://kenney.nl/assets/particle-pack), [spell effects (OpenGameArt)](https://opengameart.org/content/spell-effects-by-starsteelgaming) | CC0 | Fire, smoke, magic, sparks and electricity sprites for Godot particles |
| Sound | ZzFX (MIT), already ported | MIT | All sound effects and menu sounds are generated with it; CC0 packs only if needed |
| UI font | [Cinzel](https://github.com/NDISCOVER/Cinzel) | SIL OFL 1.1 | Headings and buttons in the menus; licence in godot/assets/fonts/ |

Rules: only CC0 or equally free licences; keep each pack's licence text in `godot/assets/<pack>/LICENSE`; list every pack used in README.md. itch.io pages block automated browsing, so packs hosted only there are downloaded by hand or from their quaternius.com, kenney.nl or OpenGameArt mirrors.

## Technical plan

- **Animation:** retarget the Quaternius humanoid animations onto the VRoid skeleton in Godot (both are humanoid: BoneMap with SkeletonProfileHumanoid), drive them with an AnimationTree (locomotion blend space, attack state machine, upper-body layer for attacking while moving). The current procedural poses stay as a fallback and for the parkour moves until retargeted clips replace them.
- **Maps, not streaming (2026-12-18):** one map is loaded at a time (terrain, props, monsters), like entering a building today but at map scale: a road exit, a loading screen, arrival at the matching edge. Only the current map counts against the web budget. The save records the map and the position; the Tamer's partner (later the party and mounts) travels with the player; quest markers on another map point at the right exit.
- **Data:** items, monsters, skills, quests and shops are data files (JSON or Godot resources), so content can be added without code.
- **Save:** browser localStorage through Godot's user:// (IndexedDB on the web): player, inventory, quests, unlocked regions, party, mounts. One slot exists (`savegame.gd`); more slots and autosave at inns and signposts later.
- **Menus (done):** title screen, pause menu, options (rebindable keys, sound, graphics), exit; browser shortcuts blocked during play. Every new system adds its settings and save fields there.
- **UI style (all screens):** the isekai "status window" look set by the menus: deep-blue glass panels, glowing edge, gold corner trim and diamonds, Cinzel headings, gold diamond cursor, magic-circle and mana-mote accents. The HUD, status window, shops, guild, quest log and dialogue boxes follow it (the HUD keeps its GTA-style minimap layout).
- **GPU:** prefer the high-performance card (option, on by default): WebGL `powerPreference` on the web (Chromium on Windows ignores it and uses the card Windows gives the browser, so the options tell the player how to set that), Windows' per-app preference on desktop builds.
- **Audio:** everything generated with ZzFX (sound effects, menus); music later with ZzFXM or a CC0 pack.
- **Performance budget (web):** at most about 25 animated characters on screen, models of 15k triangles or fewer, 256–512 px textures, merged static scenery, adaptive resolution (already in).


## Roadmap: full contents of each phase

Each phase ends playable and deployed.

| Phase | Goal | Contents |
|---|---|---|
| 0 (done) | Foundation | Movement, cel look, water, GTA-style HUD, VRoid player and NPCs, ZzFX sounds, web build |
| 1 (done 2026-12-09) | Combat core | Stats (HP, MP, stamina), sword combat with retargeted animations, lock-on, dodge, block; first monsters (slime, wolf, goblin) with AI; damage numbers; XP and level-ups; death and respawn |
| 2 (next, see STATUS.md) | Classes and gear | **The class system core:** start as Wanderer, register at Aldwick's guild hall (the registration scene: receptionist, appraisal crystal with aptitude grades, onlookers reacting; a guild card), system-message feed for level ups and new skills, choose one of the 8 base classes; class stat growth, proficiencies and armour weight; each class's starter weapon, outfit and moveset with its first arts (sword, greatsword/axe, sword and shield, bow, staff spells, mace and heal, daggers, fists, whip and Tame); class shown on the status window and guild card; classes as a data file. Plus inventory, equipment slots and looks, loot drops |
| 3 | Money, shops and town | Currency, item shop, equipment shop (every class's gear, stock by town and region; your class's proficient items marked), blacksmith upgrades, inn and church (respec); turn the kit houses round the square into Aldwick's shops, guild hall and inn (**enterable interiors done 2026-12-09**: guild hall, Aldwick Goods, The Sleeping Slime inn with rest-and-save, Ironhand Smithy, with townspeople inside; **shops, smith upgrades and church done 2026-12-17: Phase 3 complete**) |
| 4 | Guild and quests | Quest board, ranks and exams, quest log and markers, class-specific quests, the first main quest, the first region gate; class change at the guild |
| 5 | Magic and skills | Class skill trees in full, spells and elements, resistances and weaknesses, hotbar, status effects, magic shop; tier-2 promotion exams, subclasses, hidden-class conditions |
| 6 | Open world | Meadowlands as a full region: terrain, roaming packs, day and night, the map filling in as you explore, town signposts and fast travel, Hill Giant |
| 7 | Mounts | Horse at the stable, riding controls, taming (wolf; easier for Tamers), whistle |
| 8 | Party | Tavern recruitment, companions with classes and promotions, party synergy, simple AI orders |
| 9+ | More world | Regions 2–6, cities, dungeons, bosses, story chapters, tier-3 master classes, hidden classes, flying mount |

Assets the class system needs: animation clips for bows, daggers, shields, staves and unarmed combos (Quaternius Universal Animation Library 2 and KayKit Adventurers' animations, CC0), weapon models (Quaternius Medieval Weapons, CC0), class outfits built in Blender on the VRoid bodies (tunic and leather for Ranger and Rogue, plate for Warrior and Knight, robes for Mage and Cleric, gi for Monk), and spell effects (Kenney Particle Pack).


## Open questions for the owner (full text; the short list is in PLANS.md)

- Story premise: summoned hero, reincarnated, or transported by accident? The trope list proposes a sudden death on Earth, a goddess in a white room and a chosen isekai bonus (cheat skill), with a Demon Lord and a rival summoned Hero party. Keep that?
- Companion bonds: can they become romance, or stay friendship only?
- Classes: decided (see Classes). Still open: are 8 base classes the right set (add Bard, Alchemist, Necromancer?), and should the class be locked at registration or freely changeable from the start?
- Is permadeath of party members allowed, or are they only knocked out?
- How should the player character look: the plan is to arrive in the current hoodie (the "just arrived from Earth" look) and change into the class outfit at guild registration. Keep that?
- **Fantasy look for townspeople (asked 2026-12-09, "modern clothes in this setting is weird"):** options: (a) Quaternius fantasy outfits on their base characters for NPCs (CC0, same animation rig, but stylised rather than anime), (b) keep VRoid and swap to pixiv's CC0 AvatarSample D–G (some fantasy-leaning) plus outfits built in Blender, (c) both: Quaternius for NPCs now, VRoid outfits later for the player. **Decided 2026-12-09: (a), done:** 8 fantasy townsfolk from the free tiers (peasant and ranger outfits) replace all modern NPCs; the player stays VRoid for now. More variety needs the paid source tier (12 outfits: knight, noble, mage...) or outfits made in Blender.
