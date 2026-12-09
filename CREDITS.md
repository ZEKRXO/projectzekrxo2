# Credits

Every third-party asset used in SPIRE, with its author and licence.

| Asset | Author | Licence | Where |
|---|---|---|---|
| Rajdhani font | Indian Type Foundry | SIL Open Font License 1.1 (`assets/fonts/OFL-Rajdhani.txt`) | `assets/fonts/` |
| Stylized Nature MegaKit (trees, bushes, flowers, grass, rocks) | Quaternius | CC0 1.0 | `assets/nature/` (copied and shrunk by `tools/import/kits.py`) |
| Medieval Village MegaKit (wall, roof, door and window modules, props) | Quaternius | CC0 1.0 | `assets/village/`, assembled into houses by `scripts/world/houses.gd` |
| Universal Base Characters (body meshes) | Quaternius | CC0 1.0 | starting point for `assets/models/avatar_*.glb` (`tools/blender/avatar.py`) |
| Universal Animation Library 1 and 2 | Quaternius | CC0 1.0 | retargeted into `assets/anim/humanoid_*.res` (`tools/import/build_anim_library.gd`) |
| Farm and wild animals (cow, bull, horse, donkey, stag, fox, wolf, pig) | Quaternius | CC0 1.0 (`assets/models/beasts/LICENSE-Quaternius.txt`) | `assets/models/beasts/`; the pig becomes the boar in `tools/blender/boar.py` |
| Ultimate Monsters (blobs, mushnub, goleling) | Quaternius | CC0 1.0 (`assets/models/beasts/LICENSE-Quaternius-Monsters.txt`) | `assets/models/beasts/blob/`, `assets/models/beasts/flying/` |
| Impact Sounds, RPG Audio (impacts, footsteps, slices) | Kenney | CC0 1.0 | the `.ogg` files in `assets/sfx/` |

Everything else (the terrain, water, sky and toon shaders, the floor layout,
the town wall, bridges, the Spire Gate and arena, swing and magic sounds made
by `tools/audio/synth_sfx.py`, UI, icons and code) was made for this project.
