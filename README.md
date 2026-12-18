# newgametest

An anime-style open-world movement game in Godot 4.3, playable in the browser: https://rsarangaya.github.io/newgametest/

- `godot/`: the Godot project (Apex-style movement, cel shading, GTA-style HUD, VRoid characters and NPCs, ZzFX sounds).
- `tools/blender/`: Blender scripts that build the player and NPC models from the VRoid sample avatars and the fantasy townsfolk from Quaternius kits and export them to `godot/models/`.
- `docs/`: the web build that GitHub Pages serves.
- `STATUS.md`: the current state; `PLANS.md`: milestones; `DESIGN.md`: the game design; `WORKFLOW.md`: how to launch a milestone; `CLAUDE.md`: how work is done here (the old full log is in `history/`).

Build and publish: `bash tools/deploy_web.sh` (does the following), or by hand: `godot --headless --path godot --export-release "Web" build/index.html`, then copy `godot/build/index.*` into `docs/`, renaming `index.pck` to `index-<commit>.pck` and pointing `"mainPack"` in `docs/index.html` at it (and its `fileSizes` key).

Character licences: HairSample Male/Female, Sendagaya Shibu, Vita, Vivi and Victoria Rubin are CC0 (pixiv); AvatarSample A, B and C are pixiv sample models free to use in games without credit (not CC0; the model files may not be resold or relabelled CC0). ZzFX is MIT (Frank Force).

Other assets: Quaternius Universal Animation Library, Medieval Village MegaKit, Stylized Nature MegaKit, Cute Animated Monsters, Animated Monster Pack and Animal Pack Vol.2 are CC0 (Quaternius, via OpenGameArt). Weapons: Quaternius Medieval Weapons Pack (Sept 2018, CC0, OpenGameArt) and the staff, wand and spellbook from KayKit Adventurers (CC0, GitHub), built by `tools/blender/make_weapons.py` into `godot/assets/weapons/`; Quaternius Universal Animation Library 2 (free tier, CC0, OpenGameArt) in `godot/assets/anim/`. The townsfolk (`godot/models/folk_*.glb`, built by `tools/blender/make_townsfolk.py`) use Quaternius Modular Character Outfits - Fantasy and Universal Base Characters, free tiers, CC0 (licences in `godot/models/LICENSE-quaternius-*.txt`; downloaded from itch.io by hand into `downloads/`, which is not committed). The Cinzel font is under the SIL Open Font License 1.1 (godot/assets/fonts/OFL-Cinzel.txt).
