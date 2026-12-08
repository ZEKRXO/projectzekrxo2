# SPIRE (working title)

An original online action RPG made in **Godot 4**: up to 50 players share a
Shard, fight through a brutally hard tower floor by floor, and lose everything
if they die. Inspired by the feel of the VR-MMO anime genre, with every name,
place, screen and asset our own.

This is **Phase 1: fight & die**.

![Fighting an Ashen Husk](docs/screenshots/02_slash.jpg)

## Play it

1. Install **Godot 4.4 or newer** (built and tested on 4.7), standard version is fine.
2. Open Godot, click **Import**, pick this folder's `project.godot`, then press **F5**.
3. Name your character, then **Host a Shard**.
4. A friend on the same network (or over the internet with port `24680` UDP
   forwarded) types your IP and clicks **Join Shard**.

Dedicated server (no window):

```
godot --headless --path . -- --server --port 24680
```

## Controls

| Action | Keyboard / mouse | Controller |
|---|---|---|
| Move / sprint / walk | WASD / Shift / Ctrl | Left stick / L3 |
| Light attack (3-hit combo) | Left click | X |
| Heavy attack | Hold left click | |
| Dodge (roll, i-frames) | Space | B |
| Block / parry | Hold right click / tap right click just before a hit | LT |
| Arts (charged sword skills) | Hold 1-4, release when the ring is full | D-pad |
| Lock on | Q or middle mouse | R3 |
| The Lens (menu) | Tab | Start |
| Free the mouse | Esc | |

## What's in phase 1

- **Combat**: light combos, heavy strikes, dodge rolls with ~0.25 s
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

Character creator, traits, Sigils and stat points (phase 2); Floor 1 proper,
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
scripts/autoload   GameData (tuning), Profile (character + Fallen wall), Net
scripts/player     Player controller, camera, combat input
scripts/mobs       Mob AI (server-side)
scripts/combat     Entity base, slash trail, effects
scripts/world      World (spawning + combat resolver), map builder, placeholder body
scripts/ui         HUD, Lens, death screen, main menu
shaders            Toon, outline, ground, grass, slash trail, rings, overhead UI
tools              Headless tests
```

All balance numbers live in `scripts/autoload/game_data.gd`.
