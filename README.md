# SPIRE (working title)

An original online action RPG made in **Godot 4**: up to 50 players share a
Shard, fight through a brutally hard tower floor by floor, and lose everything
if they die. Inspired by the feel of the VR-MMO anime genre, with every name,
place, screen and asset our own.

Phases done: **1 fight & die**, **2 creator, traits, Sigils and stats**,
a polish pass, a **big overhaul** (monsters, reworked combat and bow, a mage
staff, townsfolk and animals, a floor map) and now **3 the first floor boss**:
Floor 1 rebuilt twice as big from the reference layout, a bag and hotbar,
loot, a shop, and **the Hollow**, a hidden dungeon where the floor boss waits.

![Floor 1 from above: Hearthstead in the east, Greywatch Keep, Mirror Lake and the Spire Gate in the north-west](docs/screenshots/r3_overview.jpg)

![In Hearthstead: at ease with the sword on your back, loot glowing on the cobbles](docs/screenshots/r3_town.jpg)

![The Hollow: the way down to the Warden's Chamber](docs/screenshots/r3_hollow_stair.jpg)

![Fighting](docs/screenshots/02_slash.jpg)

![Character creator](docs/screenshots/creator_0.jpg)

![The character kit](docs/screenshots/kit_heads.jpg)

## Play it

1. Install **Godot 4.4 or newer** (built and tested on 4.7), standard version is fine.
2. Open Godot, click **Import**, pick this folder's `project.godot`, then press **F5**.
3. Pick a slot, build your character in the creator, then **Host a Shard**.
4. A friend on the same network (or over the internet with port `24680` UDP
   forwarded) types your IP and clicks **Join Shard**.

Dedicated server (no window):

```
godot --headless --path . -- --server --port 24680
```

## Controls

| Action | Keyboard / mouse | Controller |
|---|---|---|
| Move / walk | WASD / Ctrl | Left stick |
| Sprint | Hold Shift | L3 |
| Dodge (i-frames) | Tap Shift | B |
| Jump | Space | A |
| Light attack (5-hit combo) | Left click | X |
| Heavy / crit attack (depends on weapon) | R | Y |
| Block / parry | Hold F / tap F just before a hit | LT or LB |
| Hotbar: Arts (hold, release when the ring is full), potions, weapons | 1-8 | D-pad (1-4) |
| Bag (drag things onto the hotbar, right-click to use or equip) | I | Back |
| Talk, trade, step through a doorway | E | RB |
| Lock on | Q or middle mouse | R3 |
| The Lens (menu) | Tab | Start |
| Floor map | M | |
| Free the mouse | Esc | |

Inputs are buffered for a moment, so you can queue the next hit, a dodge or
the R attack while the current swing finishes.

## What's in the Floor 1 rebuild and phase 3

- **Floor 1 is 1.4 km across**, laid out like the reference map (layout
  only, every name our own): mountains round the rim, the walled city of
  **Hearthstead** in the east (four gates, two ring streets, a market round the
  Waystone), **Greywatch Keep** on its mound in the middle, **Mirror Lake** with
  the lake town **Merewick** in the west, the **Silverrun** springing from
  falls in the north-eastern peaks and looping round the floor, villages
  (Millbrook, Fernhill, Pinehollow, Ashford, Hunter's Rest), seven forests, the
  Stonewold Heights and **the Spire Gate** in a basin in the north-western
  peaks.
- **A more natural look**: physically lit terrain with real ground textures,
  sky and fog in proportion, matte grass and fields, forests that stay forests
  to the horizon (simple distant trees and houses keep the frame cheap), and
  leaves drifting down from the trees near you, landing and settling, with
  pollen in the light.
- **At ease**: out of a fight your weapon rides on your back (daggers at the
  small of the back) and you stand relaxed, looking around now and then. A
  swing, a block, an aimed shot or a hit brings it to hand at once; after a few
  quiet seconds you put it away again.
- **Bag and hotbar (I)**: 24 slots and an 8-slot hotbar along the bottom.
  Drag Arts, potions and weapons onto it; a weapon on the hotbar is equipped by
  pressing its key. Right-click to use, equip or (at the shop) sell. HP, stamina
  and level now sit bottom-left.
- **Loot**: monsters drop materials, Aur, potions and now and then a weapon
  of a higher rarity (common to legendary: same look, better numbers). Drops
  glow by rarity and belong to whoever made the kill for a while. Dying leaves
  your belongings on the ground for anyone to take.
- **The Provisioner** at the market stall sells potions and starter weapons
  and buys your finds (E to trade).
- **The Hollow (phase 3)**: behind the falls at the Silverrun's spring a cave
  leads under the floor: the Hall of Roots, the Crystal Gallery and the
  Warden's Chamber, each sealed by a gate that opens when the room is clear.
  The Hollow Warden waits at the end. The first party to fight it down opens
  the Spire Gate to Floor 2 for the whole Shard, and the first clear earns the
  Floorbreaker Sigil. The Hollow resets a minute after everyone has left.

![The bag and the hotbar](docs/screenshots/r3_bag.jpg)

![The floor map](docs/screenshots/r3_map.jpg)

![A birch copse outside the city walls](docs/screenshots/r3_birches.jpg)

![The Hall of Roots, the Hollow's first room](docs/screenshots/r3_hollow_hall.jpg)

![Hearthstead from Greywatch Keep](docs/screenshots/r3_city.jpg)

![Every weapon put away: sword, twin swords, greatsword, bow, staff, twin daggers](docs/screenshots/r3_at_ease.jpg)

## What's in the big overhaul (earlier layout)

- **Floor 1 is a round island floating above a sea of cloud**, laid out
  like the reference map: walled **Hearthstead** in the south-west (four
  gates, avenues, a ring street, a market round the Waystone), dirt roads out
  to **Millbrook**, **Fernhill** (windmill, wheat fields) and **Pinehollow**,
  the river from a waterfall in the **Greyback Peaks** down to **Mirror Lake**
  and over the edge, stone bridges, ponds, seven forests, the **Elder Watch
  Ruins**, the **Skyward Overlook**, the **Warden's Ring** arena and the
  **Spire Gate** tower in the north-east, with glowing pylons round the rim.
- **A new look**: a painted terrain shader (meadow tones and wildflowers,
  brown earth and rock up the peaks, snow only on the tips, worn dirt roads,
  cobbles, ploughed fields), clear water with depth colour, ripples and foam,
  CC0 trees, bushes and flowers that sway, houses assembled from a medieval
  village kit, toon lighting under a low western sun, and colour grading that
  no longer washes the distance out.
- **Life on the floor** (for looks only, nothing to fight): merchants behind
  the stalls, guards at the gates, townsfolk walking and chatting, farmers in
  the fields, villagers, cows, horses and donkeys at pasture, and deer and
  foxes that bolt when you come close.
- **Floor map (M) and a minimap**, painted from the real terrain with every
  tree and roof, place names, you and the other players. The HUD names the
  region you're in.
- **Combat**: swings stay planted (no more sliding forward on every hit),
  moves are timed so the blade lands exactly on the hit, with heavier wind-ups
  and clearer hit reactions.
- **Bow**: hold to draw and aim, release to shoot, a charged shot, Tri-Shot,
  and the Arts Piercing Arrow, Arrow Rain, Backstep Shot and Sky Lance.
- **Staff (new mage weapon)**: Arcane Bolt combo, Arcane Burst, a Fireball
  special, and the Arts Frost Nova, Healing Light, Chain Lightning and Meteor.
- **Monsters instead of people**: Tusked Boars that paw the ground and
  charge, Grey Wolf packs, Moss and Thornback Slimes, Sporecaps, and the
  floor boss, **The Hollow Warden**, a crystal-antlered stag. Every big
  attack shows a warning on the ground first.

![In town, with the minimap](docs/screenshots/game_plaza.jpg)

![The floor map](docs/screenshots/game_map.jpg)

![Fernhill](docs/screenshots/ov_fernhill.jpg)

![The Warden's Ring and the Spire Gate](docs/screenshots/ov_spire.jpg)

![Mirror Lake](docs/screenshots/game_lake.jpg)

## What's in the polish pass

- **Rigged characters and real animation**: one skinned 17-bone rig for
  every character, with hand-keyed clips for each weapon's 5-hit combo, R
  attack and 4 Arts, plus dodge, backstep, parry, stagger and death. Clips
  are warped so the blade lands exactly on each hit, layered over a
  procedural walk and run with foot IK, and cross-faded.
- **Four weapons**: One-handed Sword, Dagger, Greatsword and the new **Bow**
  (real arrows that fly, aim and pierce). Swap freely from the Lens.
- **Unique R attacks**: Crossing Edge (sword, second cut always crits),
  Fang Trio (dagger, any slice that misses flies on as an air slash),
  Earthsplitter (greatsword, the ground splits forward), Tri-Shot (bow,
  three arrows in a fan).
- **Every Art has its own motion and effect**, kept modest for starter
  moves: crescents, thrust streaks, wind rings, shadow smears, dust waves,
  ground cracks, a piercing arrow, arrow rain and a lance of light.
- **Traits are rolled, not chosen**, once per account. No weapon lock:
  an affinity means more damage and faster **weapon mastery** with that
  weapon, and every weapon levels its own mastery as you land hits.
- **Faces**: lash lines, iris gradients, softer brows and a blush; the
  chunky hair kept, with a shine band.
- **The map**: cobbled plaza with a market of striped stalls, footpaths to
  every door, flowers, bushes, barrels and crates, fenced road out to the
  town gate, wildflower meadows, a forest at the edge of the world, rolling
  hills, Blender-made mountains and a tiered Spire. Grass takes the colour of
  the ground under it.

## What's in phase 2

- **Character creator** with a live, rotatable preview: height, build, head
  and eye size, eye shape, 6 hair styles, two-tone hair, odd eyes, outfits,
  colours (swatches or a full picker), 5 presets, randomize, and saved looks.
- **Two character slots.** Each slot is one life.
- **Weapon types**, each with its own 5-hit combo, R attack and 4 Arts
  (see the polish pass above for the current four).
- **Traits** (rolled once, account-wide, survive death; change only with a
  reroll): weapon affinities, Jack of All Trades, Monster Hunter, Twin Blades,
  Twin Fangs, plus Deadeye, Born Angler and Silver Tongue for later systems.
- **Stats**: 3 points per level into STR, AGI, VIT and DEX from the Lens.
- **Sigils** (one per character, on top of the trait): Floorbreaker (first
  party to clear a floor on a Shard), Stillwater (500 perfect parries),
  Lantern Heart and Skyrend (0.5% boss drops).
- **Combat feel**: hit-stop on impact, weapon trails, new attack poses,
  jumping and air control, faster combo chaining.
- **Blender-made models**: an anime character kit (face, body, three outfits,
  six hair styles, all weapons) and a world kit (timber-framed houses, trees,
  rocks, lamps, ruins, pillars). Both are generated by the scripts in
  `tools/blender/`, so they can be rebuilt or changed at any time.

## What's in phase 1

- **Combat**: light combos, heavy strikes, dodges with ~0.25 s
  invincibility, blocking (stamina based), parrying any single-hit attack
  (multi-hit attacks flash a double ring and can't be parried), counter
  windows after a parry, stagger instead of stuns.
- **Arts** for the one-handed sword: Rising Arc, Lancer's Line, Gale Wheel
  (multi-hit) and Starfall Cleave. Hold to charge; landing hits and parries
  also charge them. Your blade glows while you charge, so opponents can read it.
- **Slash trail**: every blade hit leaves a glowing red dotted line across the
  victim along the cut, which dissolves dot by dot. Crits flash white.
- **Mobs**: Ashen Husks in the wilds and **The Hollow Warden** boss in the
  arena at the end of the road. Mob hits take 20 to 40% of your HP.
- **Permadeath**: when you die, your character is gone for good. The HUD
  shatters, you get a memorial on the **Fallen** wall, and you start a new life.
- **PvP and Brands**: PvP is on outside Hearthstead's safe zone. Hitting a Clear
  player makes you an Aggressor (amber); killing one Brands you (red).
- **HUD** in our holographic style: slanted segmented HP bar top-left,
  compass and zone status top-right, Art charge rings, banners, lock-on
  reticle, overhead names, HP bars and Brand diamonds.
- **The Lens**: Status, Equipment, Arts, Fallen wall, Settings, Leave.
- **Networking**: authoritative server for HP, damage, death and Brands;
  clients own their movement and inputs. Host from the game or run a
  dedicated headless server.

## Not yet (later phases)

Floor 1 proper,
labyrinth and server-wide floor unlocks (phase 3); fishing, markets and housing
(phase 4). Also still to come: loot bags on death, the arrest system for
Branded players, party system, and more outfits and props.

## Tests

```
# Combat and permadeath rules (headless)
godot --headless --path . --script res://tools/smoke_test.gd

# Networking: start a dedicated server, then join it and land a hit
godot --headless --path . -- --server --port 24691 &
godot --headless --path . --script res://tools/net_test_client.gd
```

The tests write to their own profile files, never your real character.

Rebuild the models after changing a Blender script (Blender 4.2+, or the
`bpy` Python module):

```
blender --background --python tools/blender/character_parts.py
blender --background --python tools/blender/character_rig.py
blender --background --python tools/blender/world_parts.py
```

Screenshots (any OS with a display; on Linux servers use `xvfb-run`). Each
script saves PNGs to `/tmp/shots/`:

```
godot --path . --rendering-driver opengl3 --resolution 1600x900 --script tools/shots/shot.gd      # gameplay tour
godot --path . --rendering-driver opengl3 --resolution 1600x900 --script tools/shots/map_shot.gd  # map views
godot --path . --rendering-driver opengl3 --script tools/shots/pose_shot.gd -- clips sword        # animation poses
godot --path . --rendering-driver opengl3 --fixed-fps 60 --script tools/shots/fx_shot.gd -- bow   # Art effects
```

`tools/shots/life_shot.gd` shoots the running game with its HUD (options for
the bag, the shop, the map, loot and the Hollow) and `tools/shots/world_shot.gd`
the floor alone from any viewpoint; see the comments at the top of each.

## Layout

```
scripts/autoload   GameData (tuning, weapons, traits, Sigils), Profile (slots, trait, Fallen wall), Net
scripts/player     Player controller, camera, combat input
scripts/mobs       Mob AI (server-side)
scripts/combat     Entity base, slash trail, weapon trail, hit effects, Art effects (vfx.gd)
scripts/world      World (spawning, combat resolver, projectiles, loot), the floor (layout,
                   terrain, settlements, wilds, houses), the Hollow (dungeon.gd), Avatar,
                   loot drops, ambience (falling leaves, motes), townsfolk and animals
scripts/ui         HUD, bag and hotbar, Lens, floor map, death screen, main menu, creator
shaders            Toon, outline, ground + grass (shared terrain colours), VFX, slash trail, UI
tools              Headless tests
tools/blender      Scripts that build the character kit, the rig and the world kit in Blender
tools/shots        Screenshot scripts
assets/models      The exported kits (glTF)
```

All balance numbers live in `scripts/autoload/game_data.gd`.
