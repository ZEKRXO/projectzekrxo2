# SPIRE (working title)

An original online action RPG made in **Godot 4**: up to 50 players share a
Shard, fight through a brutally hard tower floor by floor, and lose everything
if they die. Inspired by the feel of the VR-MMO anime genre, with every name,
place, screen and asset our own.

Phases done: **1 fight & die** and **2 creator, traits, Sigils and stats**.

![Fighting an Ashen Husk](docs/screenshots/02_slash.jpg)

![Character creator](docs/screenshots/creator_0.jpg)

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
| Arts (charged skills) | Hold 1-4, release when the ring is full | D-pad |
| Lock on | Q or middle mouse | R3 |
| The Lens (menu) | Tab | Start |
| Free the mouse | Esc | |

Inputs are buffered for a moment, so you can queue the next hit, a dodge or
the R attack while the current swing finishes.

## What's in phase 2

- **Character creator** with a live, rotatable preview: height, build, head
  and eye size, eye shape, 6 hair styles, two-tone hair, odd eyes, outfits,
  colours (swatches or a full picker), 5 presets, randomize, and saved looks.
- **Two character slots.** Each slot is one life.
- **Three weapon types**, each with its own 5-hit combo, R attack and 4 Arts:
  One-handed Sword (Heavy Strike), Dagger (Vital Stab: always crits, double
  damage from behind) and Greatsword (Earthsplitter; Bulwark Break smashes guards).
- **Traits** (picked once, account-wide, survive death; change only with a
  reroll): weapon affinities, Jack of All Trades, Monster Hunter, Twin Blades,
  Twin Fangs, plus Deadeye, Born Angler and Silver Tongue for later systems.
- **Stats**: 3 points per level into STR, AGI, VIT and DEX from the Lens.
- **Sigils** (one per character, on top of the trait): Floorbreaker (first
  party to clear a floor on a Shard), Stillwater (500 perfect parries),
  Lantern Heart and Skyrend (0.5% boss drops).
- **Combat feel**: hit-stop on impact, weapon trails, new attack poses,
  jumping and air control, faster combo chaining.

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
Branded players, party system, and real models and animations (the current
characters are styled placeholders built from shapes, to be replaced with
Blender-made models).

## Tests

```
# Combat and permadeath rules (headless)
godot --headless --path . --script res://tools/smoke_test.gd

# Networking: start a dedicated server, then join it and land a hit
godot --headless --path . -- --server --port 24691 &
godot --headless --path . --script res://tools/net_test_client.gd
```

The tests write to their own profile files, never your real character.

## Layout

```
scripts/autoload   GameData (tuning, weapons, traits, Sigils), Profile (slots, trait, Fallen wall), Net
scripts/player     Player controller, camera, combat input
scripts/mobs       Mob AI (server-side)
scripts/combat     Entity base, slash trail, weapon trail, effects
scripts/world      World (spawning + combat resolver), map builder, placeholder body
scripts/ui         HUD, Lens, death screen, main menu, character creator
shaders            Toon, outline, ground, grass, slash trail, rings, overhead UI
tools              Headless tests
```

All balance numbers live in `scripts/autoload/game_data.gd`.
