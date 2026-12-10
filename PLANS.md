# PLANS: an isekai open-world action RPG

Working title: **newgametest** (rename when there is a story). Godot 4.3, playable in the browser (GitHub Pages), anime cel-shaded look.

## The game in one paragraph

You wake up in a fantasy world as an adventurer. The world is open in the *Breath of the Wild* sense (no loading screens inside a region, monsters roaming in packs, a few huge monsters you can see from far away and choose to fight or avoid), but it is split into regions that **unlock as you progress**: a barrier, a broken bridge, a sealed mountain pass or a guild rank gates each one. Each region has villages, towns and cities with NPCs, shops, an adventurer's guild and quests. You level up, spend points on stats and skills, fight with swords, axes, maces, bows and magic, recruit a party, and buy or tame monsters to ride.

## Pillars

1. **Moving through the world feels great.** Keep the Apex-style movement (sprint, slide, mantle, climb, wall kick) and add riding.
2. **The world reacts and is alive.** Monsters roam, hunt, sleep and flee. Towns have routines. Big monsters are landmarks.
3. **Progress you can see.** New regions, a status screen with numbers going up, better gear, a growing party, a guild rank badge.
4. **The isekai fantasy.** A status window, skills with names, an adventurer's guild with ranks F to S, appraisal, an item box, a tavern to recruit companions.

## World and progression

| # | Region | Theme | Settlements | Monsters (examples) | Big monster | Unlocked by |
|---|---|---|---|---|---|---|
| 1 | Meadowlands | Green hills, farms, lakes | Aldwick (starting village), Brookhaven (town) | Slimes, wolves, goblins, giant rats | Hill Giant | Start |
| 2 | Whisperwood | Old forest, ruins, mist | Elf village of Lirien | Spiders, treants, goblin shamans, bandits | Ancient Treant | Guild rank E and main quest 1 (the barrier at the forest edge) |
| 3 | Ironcrest | Hills, mines, a walled city | Ironcrest (city: castle, market, arena) | Orcs, golems, wyverns (young) | Stone Golem King | Rank D, main quest 2 (repair the bridge) |
| 4 | Frostspire Peaks | Snow, ice caves | Mountain town of Hallow's Rest | Yetis, ice wolves, frost wraiths | Frost Wyrm | Rank C, cold-resistance gear |
| 5 | Mirefen | Swamp, poison, sunken temple | Stilt village | Lizardmen, toads, poison slimes, undead | Hydra | Rank B |
| 6 | Ember Wastes | Volcano, demon ruins | Demon outpost (neutral) | Fire elementals, demons, salamanders | Elder Dragon (final) | Rank A, main quest finale |

- A region is one large streamed terrain with points of interest. The map fills in as you explore: fog clears around everywhere you have been (no watchtowers).
- **Town signposts:** every village, town and city has a signpost at its entrance with its name. Reaching it registers the settlement, and fast travel always lands there. There are no fast-travel points outside settlements.
- Monsters are levelled by region. Straying into a later area is possible in places but dangerous.
- Day and night: some monsters only come out at night, and shops close.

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

### Levelling
- XP from kills, quests, discovery and crafting. Level cap 60, smooth curve.
- Each level gives stat points (3) to spend freely, plus small automatic growth.
- Guild rank is a separate track (F, E, D, C, B, A, S): it rises with quests and rank exams and gates regions and some quests.

### Skills
- **Weapon skills** improve with use: sword, greatsword, axe, mace and hammer, spear, dagger, bow, crossbow, staff. Use unlocks active arts, such as a sword's dash slash, a bow's charged shot or an axe's whirlwind.
- **Magic schools:** fire, ice, lightning, wind, earth, light (healing, holy), dark (curses, drain). Learned from tomes or trainers, levelled by casting.
- **Skill points** from levels unlock passive and active nodes in small trees per weapon and school.
- **Isekai unique skills** (rare, from story or hidden quests): Appraisal (see enemy stats and weaknesses), Item Box (a bigger inventory, kept on death), Mana Sense (shows hidden things), Language Comprehension (a story flavour).
- Hotbar of 4 active skills plus 2 spells, swapped from the skill menu.

### Combat
- Light and heavy attacks, combos, a charged attack, dodge roll with brief invulnerability, block and parry with a shield, lock-on, and stamina for dodging, sprinting and heavy attacks.
- **Weapons:** one-handed sword, greatsword, katana, rapier, dagger and dual daggers, axe, battle axe, mace, war hammer, spear and halberd, bow, crossbow, staff and wand, shield, plus magic tomes as off-hand.
- Monster AI: patrol, notice (by sight and sound), chase, attack patterns, flee at low HP (wolves), call for help (goblins). Big monsters have phases and breakable parts.
- Loot: materials, money, gear with rarity (common to legendary) and random bonus stats on rarer drops.

### Quests
- **Main story:** each chapter opens the next region.
- **Guild board:** hunts (kill N), bounties (a named monster), gathering, escort, delivery and investigation. Repeatable, scaled by rank.
- **NPC side quests:** small stories with choices and rewards.
- Quest log with tracking, map markers and objective steps.

### Economy
- Currency: copper, silver and gold (100 copper = 1 silver, 100 silver = 1 gold).
- Prices vary a little by town, and some goods are regional (furs sell well in the south).
- Sources: monster materials sold to the guild or shops, quest rewards, treasure chests, bounties.
- Sinks: gear, potions, upgrades, inn, stable fees, mounts, party wages, fast travel (small fee), respec.

### Party
- Recruit up to 3 companions at taverns, through quests or story. Each has a class (knight, ranger, cleric, mage, rogue), their own level, gear and skills.
- Simple AI orders: follow, attack my target, defend me, hold position, use skills freely or only on command.
- Companions can be knocked out and revived. Some have personal quests.

### Mounts
- **Buy:** a horse at the stable (the basic mount, fastest on roads).
- **Tame:** weaken certain monsters and use a taming item (giant wolf, a riding lizard for swamps, a ram for mountains, a giant bird with a glide). Each has strengths by terrain.
- **Late game:** a flying mount (a young wyvern) from a quest.
- Mount stats: speed, stamina and level; they gain bond with use. Whistle to call your mount; it waits at stables when you fast travel.
- Riding: gallop with stamina, jump, mounted attacks (bow and spear are best).

### Inventory and equipment
- Slots: main hand, off hand, head, body, hands, feet, cloak, two accessories.
- Weight limit; the Item Box skill extends it. The armour look changes on the character, at least tinted pieces and attached items.

## Art direction and assets

The anime cel look stays. Humans are **VRoid** models, which suit an anime isekai. Monsters, weapons, props and buildings come from **Quaternius**, **KayKit** and **Kenney**, all CC0. Their low-poly stylised look sits well under the cel shader and outlines.

### Asset sources (free and open)

| Use | Pack | Licence | Notes |
|---|---|---|---|
| Humans (player, NPCs) | VRoid sample models via [madjin/vrm-samples](https://github.com/madjin/vrm-samples) | CC0 (HairSample M/F, Shibu, Vita, Vivi, Victoria); AvatarSample A–C: pixiv terms (free in games, no credit, do not resell the files) | Already in use |
| More human races (elves, demons, goth) | [VRoid Studio CC0 models (OpenGameArt)](https://opengameart.org/content/vroid-studio-cc0-models) | CC0, released by pixiv | VRM 0.x; AvatarSample D–G, D Darkness, base male and female, hair samples. Tagged elf and demon |
| Isekai outfits | Built in Blender: tunics, leather and plate armour pieces, cloaks, robes on the VRoid bodies (tools/blender) | Ours | VRoid's free "CLCT for FANTASY" items exist inside VRoid Studio, but their licence for reuse is unclear: avoid |
| Adventurer characters, skeleton enemies | [KayKit Adventurers](https://godotengine.org/asset-library/asset/2129), [KayKit Skeletons](https://godotengine.org/asset-library/asset/2566) | CC0 | Knight, barbarian, mage, rogue; skeletons with 90+ animations; good reference rigs and weapons |
| Monsters (50, animated) | [Quaternius Ultimate Monsters](https://quaternius.com/packs/ultimatemonsters.html) | CC0 | glTF; attack, death, walk and run animations. The exact list still needs checking after download |
| More monsters | [Quaternius Animated Monsters](https://quaternius.itch.io/lowpoly-animated-monsters) | CC0 | Dragons, skeletons, slimes (FBX/Blend, convert in Blender) |
| Animals and mount bases | [Quaternius animated animals (OpenGameArt)](https://opengameart.org/content/animated-animales-low-poly) and its farm animals (horse) | CC0 | Wolf, horse, eagle; a rider seat is added in Blender |
| Weapons | [Quaternius Medieval Weapons](https://quaternius.itch.io/lowpoly-medieval-weapons), [Low Poly RPG Pack](https://opengameart.org/content/low-poly-rpg-pack), [medieval weapon pack](https://opengameart.org/content/medieval-weapon-pack) | CC0 | Swords, axes, hammers, bows, shields, daggers, staves, tomes; maces and spears may need modelling in Blender |
| Props | [Quaternius Fantasy Props MegaKit](https://quaternius.com/packs/fantasypropsmegakit.html) | CC0 | 200+ props: potions, chests, market stalls, weapons, furniture (free standard tier) |
| Villages and towns | [Quaternius Medieval Village MegaKit](https://quaternius.com/packs/medievalvillagemegakit.html), [Kenney Fantasy Town Kit](https://opengameart.org/content/fantasy-town-kit) | CC0 | Modular houses, walls, roofs (176 models in the free tier) |
| Cities and castles | [Kenney Castle Kit](https://www.kenney.nl/assets/castle-kit) | CC0 | Walls, towers and gates, glTF |
| Nature | [Kenney Nature Kit](https://kenney.nl/assets/nature-kit) | CC0 | 330 trees, rocks and plants |
| Animations (humans) | [Quaternius Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html) and [Library 2](https://quaternius.com/packs/universalanimationlibrary2.html) | CC0 | Humanoid rig, Godot-tested; melee and armed combos. Retargeted onto VRoid in Godot (SkeletonProfileHumanoid); the free tier is part of the set |
| Magic effects | [Kenney Particle Pack](https://kenney.nl/assets/particle-pack), [spell effects (OpenGameArt)](https://opengameart.org/content/spell-effects-by-starsteelgaming) | CC0 | Fire, smoke, magic, sparks and electricity sprites for Godot particles |
| Sound | ZzFX (MIT), already ported | MIT | Plus CC0 sound packs as needed (Kenney audio) |

Rules: only CC0 or equally free licences; keep each pack's licence text in `godot/assets/<pack>/LICENSE`; list every pack used in README.md. itch.io pages block automated browsing, so packs hosted only there are downloaded by hand or from their quaternius.com, kenney.nl or OpenGameArt mirrors.

## Technical plan

- **Animation:** retarget the Quaternius humanoid animations onto the VRoid skeleton in Godot (both are humanoid: BoneMap with SkeletonProfileHumanoid), drive them with an AnimationTree (locomotion blend space, attack state machine, upper-body layer for attacking while moving). The current procedural poses stay as a fallback and for the parkour moves until retargeted clips replace them.
- **World streaming:** each region is a set of terrain chunks (heightmap mesh plus props, batched like the current level) loaded around the player; far chunks use low-detail meshes; monster spawners only run near the player.
- **Data:** items, monsters, skills, quests and shops are data files (JSON or Godot resources), so content can be added without code.
- **Save:** browser localStorage through Godot's user:// (IndexedDB on the web): player, inventory, quests, unlocked regions, party, mounts.
- **Performance budget (web):** at most about 25 animated characters on screen, models of 15k triangles or fewer, 256–512 px textures, merged static scenery, adaptive resolution (already in).

## Roadmap

Each phase ends playable and deployed.

| Phase | Goal | Contents |
|---|---|---|
| 0 (done) | Foundation | Movement, cel look, water, GTA-style HUD, VRoid player and NPCs, ZzFX sounds, web build |
| 1 (done 2026-12-09) | Combat core | Stats (HP, MP, stamina), sword combat with retargeted animations, lock-on, dodge, block; first monsters (slime, wolf, goblin) with AI; damage numbers; XP and level-ups; death and respawn |
| 2 (next, see STATUS.md) | Gear and money | Inventory, equipment slots and looks, loot drops, currency, item shop, equipment shop, blacksmith upgrades; turn the kit houses round the square into Aldwick's shops, guild hall and inn (the fantasy village look is in place since 2026-12-09: Quaternius village and nature kits) |
| 3 | Guild and quests | Adventurer's guild (board, ranks, exams), quest log and markers, the first main quest, the first region gate |
| 4 | Magic and skills | Spells and elements, resistances and weaknesses, MP, skill trees, hotbar, status effects, magic shop |
| 5 | Open world | Meadowlands as a full region: terrain, roaming packs, day and night, the map filling in as you explore, town signposts and fast travel, Hill Giant |
| 6 | Mounts | Horse at the stable, riding controls, taming (wolf), whistle |
| 7 | Party | Tavern recruitment, companions with classes, simple AI orders |
| 8+ | More world | Regions 2–6, cities, dungeons, bosses, story chapters, flying mount |

## Open questions for the owner

- Story premise: summoned hero, reincarnated, or transported by accident? Is there a demon lord?
- A class choice at the start, or a free build from stats and skills only?
- Is permadeath of party members allowed, or are they only knocked out?
- How should the player character look: the current hoodie (the "just arrived from Earth" look) changing into adventurer gear early on, or start in fantasy gear?
