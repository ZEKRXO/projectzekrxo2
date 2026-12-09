extends Node
## Shared tuning data for combat, mobs and the world.
## Every number here is a placeholder to tune in playtests.

const PLAYER_BASE_HP := 120.0
const PLAYER_HP_PER_LEVEL := 12.0
const PLAYER_DAMAGE_PER_LEVEL := 0.05   # +5% damage per level
const STAMINA_MAX := 100.0
const STAMINA_REGEN := 28.0             # per second
const STAMINA_REGEN_DELAY := 0.6
const WALK_SPEED := 3.2
const RUN_SPEED := 6.0
const SPRINT_SPEED := 8.0
const SPRINT_COST := 14.0               # stamina per second
const DODGE_SPEED := 10.5
const DODGE_TIME := 0.38
const DODGE_IFRAME_START := 0.03
const DODGE_IFRAME_END := 0.28          # about 0.25 s of invincibility
const DODGE_COST := 22.0
const DODGE_TAP := 0.22               # tap Shift to dodge, hold to sprint
const JUMP_VELOCITY := 5.6
const PARRY_WINDOW := 0.2
const BLOCK_REDUCTION := 0.75           # blocked hits deal 25%
const BLOCK_STAMINA_PER_DAMAGE := 0.9
const COUNTER_WINDOW := 1.2             # after being parried, take bonus damage
const COUNTER_BONUS := 1.5
const CRIT_CHANCE := 0.1
const CRIT_MULT := 1.5
const ART_CHARGE_PER_HIT := 0.18        # seconds of charge added to every Art per landed hit
const ART_CHARGE_PER_PARRY := 0.6
const AGGRESSOR_TIME := 600.0           # 10 minutes
const COMBAT_TIME := 30.0               # PvP blocks safe-zone protection for 30 s
const SAFE_ZONE_RADIUS := 102.0       # inside Hearthstead's walls
const XP_PER_LEVEL := 100               # level n needs n * this

enum Guard { NONE, BLOCK, PARRY }
enum Brand { CLEAR, AGGRESSOR, BRANDED }

## Weapons. Melee weapons have a light combo (LMB), their own R special and
## four Arts; the bow and the staff fire and cast instead. Every move plays a
## real animation clip, time-warped by Moves so its impact frame lands on the
## hit: "ic" is the impact time in the clip, "wind" the game time to reach it
## and "follow" the follow-through after it (see Moves for the rest). Nothing
## lunges: normal attacks are planted, only Arts that say so dash ("dash").
##
## Gameplay keys: "damage" per hit, "range"/"arc" of the hit check, "poise"
## (staggers mobs), "multi" (multi-hit moves can't be parried), "cut" (the
## blade's path in attacker space, for the hit trail), "scale" (the stat
## that boosts it). Extras: "crit_hits", "always_crit", "backstab",
## "air_slash" (a slice that hits nobody flies on), "proj" (fires instead of
## a melee check), "fissure", "rain", "nova", "heal", "zap", "meteor",
## "guard_break". Visuals: "fx" [[time, Vfx name, params]], "trail_color".
const WEAPONS := {
	"sword": {
		"name": "One-handed Sword", "scale": "dex", "item": "Iron Sword", "stance": "1h",
		"light": [
			{"name": "Slash", "clip": "Sword_Regular_A", "ic": 0.23, "wind": 0.3, "follow": 0.22, "ce": 0.43,
				"rec": "Sword_Regular_A_Rec", "damage": 11.0, "range": 2.6, "arc": 120.0, "stamina": 9.0, "poise": 10.0,
				"multi": false, "cut": Vector3(-1.0, -0.25, 0.0)},
			{"name": "Return Cut", "clip": "Sword_Regular_B", "ic": 0.24, "wind": 0.3, "follow": 0.26, "ce": 0.53,
				"rec": "Sword_Regular_B_Rec", "damage": 11.0, "range": 2.6, "arc": 110.0, "stamina": 9.0, "poise": 10.0,
				"multi": false, "cut": Vector3(0.7, -1.0, 0.0)},
			{"name": "Rising Cut", "clip": "Sword_UpperCut", "ic": 0.24, "swing": 0.1, "wind": 0.32, "follow": 0.36, "ce": 0.7,
				"damage": 12.0, "range": 2.6, "arc": 90.0, "stamina": 10.0, "poise": 14.0,
				"multi": false, "cut": Vector3(0.2, 1.0, 0.0)},
			{"name": "Falling Cut", "clip": "Sword_Aerial_B", "ic": 0.31, "wind": 0.34, "follow": 0.26, "ce": 0.57,
				"damage": 13.0, "range": 2.6, "arc": 100.0, "stamina": 10.0, "poise": 16.0,
				"multi": false, "cut": Vector3(-0.6, -1.0, 0.0)},
			{"name": "Whirlwind", "clip": "Sword_Regular_C", "ic": 0.64, "wind": 0.6, "follow": 0.42, "ce": 1.15,
				"rec": "Sword_Regular_C", "rec_from": 1.15, "damage": 22.0, "range": 2.8, "arc": 150.0, "stamina": 14.0,
				"poise": 32.0, "multi": false, "cut": Vector3(-1.0, -0.4, 0.0), "fx": [[0.6, "dust", {"small": true}]]},
		],
		"special": {"name": "Crossing Edge", "desc": "A heavy downward cut, then a rising one across it. The second always crits.",
			"clip": "Sword_Attack", "knots": [Vector2(0, 0), Vector2(0.36, 0.3), Vector2(0.44, 0.38), Vector2(0.66, 0.62),
				Vector2(0.8, 0.85), Vector2(1.06, 1.2)], "hg": [0.44, 0.8], "rec": "Sword_Attack", "rec_from": 1.2,
			"damage": 16.0, "range": 2.8, "arc": 110.0, "crit_hits": [1], "stamina": 20.0, "poise": 26.0, "multi": true,
			"cut": Vector3(-1.0, -1.0, 0.0), "scale": "dex", "trail_color": "gold", "fx": [[0.82, "cross", {"color": "gold"}]]},
		"arts": [
			{"id": "rising_arc", "name": "Rising Arc", "charge": 0.6, "desc": "Drop low, then spring up with a cut that trails a crescent of light.",
				"clip": "Melee_Uppercut", "ic": 0.25, "swing": 0.1, "wind": 0.38, "follow": 0.42, "ce": 0.8,
				"hop": {"t": 0.3, "v": 4.6}, "damage": 30.0, "range": 2.8, "arc": 90.0, "stamina": 10.0, "poise": 35.0,
				"multi": false, "cut": Vector3(0.2, 1.0, 0.0), "trail_color": "accent",
				"fx": [[0.1, "dust", {"small": true}], [0.36, "crescent", {"color": "accent"}]]},
			{"id": "lancers_line", "name": "Lancer's Line", "charge": 1.2, "desc": "Dash forward and drive the blade straight through.",
				"clip": "Sword_Dash", "ic": 0.32, "swing": 0.06, "wind": 0.42, "follow": 0.4, "ce": 0.95,
				"rec": "Sword_Dash", "rec_from": 0.95, "dash": {"dist": 6.5, "t0": 0.14, "t1": 0.42},
				"damage": 42.0, "range": 3.4, "arc": 45.0, "stamina": 14.0, "poise": 40.0, "multi": false, "thrust": true,
				"cut": Vector3(0.0, 0.0, -1.0), "trail_color": "accent",
				"fx": [[0.14, "streak", {"length": 4.0, "color": "accent"}], [0.4, "thrust", {"length": 2.6, "color": "accent"}]]},
			{"id": "gale_wheel", "name": "Gale Wheel", "charge": 1.8, "desc": "Three spinning cuts that whip up a ring of wind. Multi-hit: cannot be parried.",
				"clip": "Sword_Light_C", "ic": 0.45, "hc": [0.14, 0.3, 0.45], "swing": 0.06, "wind": 0.56, "follow": 0.36, "ce": 0.87,
				"damage": 15.0, "range": 3.0, "arc": 360.0, "stamina": 18.0, "poise": 18.0, "multi": true,
				"cut": Vector3(-1.0, 0.0, 0.0), "trail_color": "accent",
				"fx": [[0.16, "wind_ring", {"color": "accent"}], [0.36, "wind_ring", {"color": "accent"}], [0.56, "wind_ring", {"color": "accent", "big": true}]]},
			{"id": "starfall_cleave", "name": "Starfall Cleave", "charge": 2.5, "desc": "Leap forward and come down like a falling star.",
				"clip": "Sword_Heavy_D", "ic": 0.6, "swing": 0.1, "wind": 0.78, "follow": 0.5, "ce": 1.3,
				"rec": "Sword_Heavy_D", "rec_from": 1.3, "hop": {"t": 0.2, "v": 5.2}, "dash": {"dist": 3.5, "t0": 0.2, "t1": 0.7},
				"damage": 70.0, "range": 3.4, "arc": 160.0, "stamina": 20.0, "poise": 80.0, "multi": false,
				"cut": Vector3(0.0, -1.0, 0.0), "trail_color": "gold",
				"fx": [[0.2, "streak_up", {"color": "gold"}], [0.78, "star_impact", {"color": "gold"}]]},
		],
	},
	"dagger": {
		"name": "Dagger", "scale": "dex", "item": "Iron Dagger", "stance": "1h",
		"light": [
			{"name": "Flick", "clip": "Sword_Light_A", "ic": 0.2, "wind": 0.2, "follow": 0.15, "ce": 0.37,
				"rec": "Sword_Light_A_Rec", "damage": 7.0, "range": 2.0, "arc": 110.0, "stamina": 6.0, "poise": 6.0,
				"multi": false, "cut": Vector3(-1.0, -0.3, 0.0)},
			{"name": "Flick Back", "clip": "Sword_Light_B", "ic": 0.24, "wind": 0.21, "follow": 0.16, "ce": 0.43,
				"rec": "Sword_Light_B_Rec", "damage": 7.0, "range": 2.0, "arc": 110.0, "stamina": 6.0, "poise": 6.0,
				"multi": false, "cut": Vector3(1.0, 0.2, 0.0)},
			{"name": "Hook", "clip": "Melee_Hook", "ic": 0.25, "wind": 0.22, "follow": 0.18, "ce": 0.47,
				"damage": 8.0, "range": 2.0, "arc": 100.0, "stamina": 6.0, "poise": 8.0,
				"multi": false, "cut": Vector3(-1.0, 0.1, 0.0)},
			{"name": "Rising Sting", "clip": "Sword_Aerial_A", "ic": 0.23, "wind": 0.22, "follow": 0.16, "ce": 0.4,
				"rec": "Sword_Aerial_A_Rec", "damage": 8.0, "range": 2.0, "arc": 110.0, "stamina": 6.0, "poise": 8.0,
				"multi": false, "cut": Vector3(0.8, 0.8, 0.0)},
			{"name": "Piercing Jab", "clip": "Punch_Cross", "ic": 0.2, "wind": 0.26, "follow": 0.28, "ce": 0.6,
				"rec": "Punch_Cross", "rec_from": 0.6, "damage": 13.0, "range": 2.3, "arc": 50.0, "stamina": 8.0, "poise": 14.0,
				"multi": false, "thrust": true, "cut": Vector3(0.0, 0.0, -1.0)},
		],
		"special": {"name": "Fang Trio", "desc": "Three fast slices. Any slice that hits nothing flies on as an air slash. Doubled from behind.",
			"seq": [{"clip": "Sword_Light_A", "ic": 0.2, "wind": 0.14, "follow": 0.04, "ce": 0.25},
				{"clip": "Sword_Light_B", "ic": 0.24, "cs": 0.08, "wind": 0.12, "follow": 0.05, "ce": 0.3},
				{"clip": "Sword_Aerial_A", "ic": 0.23, "cs": 0.08, "wind": 0.12, "follow": 0.16, "ce": 0.4}],
			"rec": "Sword_Aerial_A_Rec", "damage": 9.0, "range": 2.0, "arc": 100.0, "backstab": 2.0,
			"air_slash": {"speed": 24.0, "range": 11.0, "radius": 0.6, "damage": 0.75},
			"stamina": 16.0, "poise": 10.0, "multi": true, "cut": Vector3(-1.0, 0.3, 0.0), "scale": "dex", "trail_color": "violet"},
		"arts": [
			{"id": "viper_rush", "name": "Viper Rush", "charge": 0.5, "desc": "Dart in with three quick stabs. Multi-hit.",
				"seq": [{"clip": "Sword_Light_D", "cs": 0.05, "ic": 0.25, "wind": 0.16, "follow": 0.03, "ce": 0.3},
					{"clip": "Sword_Light_D", "cs": 0.12, "ic": 0.25, "wind": 0.1, "follow": 0.03, "ce": 0.3},
					{"clip": "Sword_Light_D", "cs": 0.12, "ic": 0.25, "wind": 0.1, "follow": 0.3, "ce": 0.7}],
				"dash": {"dist": 4.5, "t0": 0.02, "t1": 0.18},
				"damage": 9.0, "range": 2.4, "arc": 50.0, "stamina": 10.0, "poise": 12.0, "multi": true, "thrust": true,
				"cut": Vector3(0.0, 0.0, -1.0), "trail_color": "green",
				"fx": [[0.02, "streak", {"length": 3.0, "color": "green"}], [0.16, "thrust", {"length": 1.4, "color": "green"}],
					[0.29, "thrust", {"length": 1.4, "color": "green"}], [0.42, "thrust", {"length": 1.6, "color": "green"}]]},
			{"id": "shade_cut", "name": "Shade Cut", "charge": 1.0, "desc": "Slip past the target in a smear of shadow, cutting as you go.",
				"clip": "Sword_Light_B", "ic": 0.24, "wind": 0.24, "follow": 0.22, "ce": 0.43, "rec": "Sword_Light_B_Rec",
				"dash": {"dist": 7.0, "t0": 0.06, "t1": 0.3},
				"damage": 28.0, "range": 2.6, "arc": 140.0, "stamina": 12.0, "poise": 20.0, "multi": false,
				"cut": Vector3(-1.0, 0.0, 0.0), "trail_color": "violet",
				"fx": [[0.04, "shadow", {}], [0.3, "shadow", {}]]},
			{"id": "thousand_fangs", "name": "Thousand Fangs", "charge": 1.6, "desc": "Five strikes in a blur. Multi-hit.",
				"seq": [{"clip": "Sword_Light_A", "ic": 0.2, "wind": 0.12, "follow": 0.03, "ce": 0.24},
					{"clip": "Sword_Light_B", "cs": 0.1, "ic": 0.24, "wind": 0.09, "follow": 0.03, "ce": 0.28},
					{"clip": "Sword_Light_A", "cs": 0.08, "ic": 0.2, "wind": 0.09, "follow": 0.03, "ce": 0.24},
					{"clip": "Sword_Light_B", "cs": 0.1, "ic": 0.24, "wind": 0.09, "follow": 0.03, "ce": 0.28},
					{"clip": "Melee_Hook", "cs": 0.1, "ic": 0.25, "wind": 0.11, "follow": 0.2, "ce": 0.47}],
				"damage": 8.0, "range": 2.2, "arc": 110.0, "stamina": 16.0, "poise": 8.0, "multi": true,
				"cut": Vector3(1.0, -0.3, 0.0), "trail_color": "red",
				"fx": [[0.1, "fangs", {"color": "red"}], [0.3, "fangs", {"color": "red"}], [0.5, "fangs", {"color": "red"}]]},
			{"id": "heartseeker", "name": "Heartseeker", "charge": 2.2, "desc": "One perfect thrust. Always a critical hit.",
				"clip": "Sword_Light_D", "ic": 0.25, "swing": 0.1, "wind": 0.46, "follow": 0.42, "ce": 0.95,
				"rec": "Sword_Light_D", "rec_from": 0.95, "damage": 48.0, "range": 2.7, "arc": 40.0, "stamina": 16.0,
				"poise": 50.0, "multi": false, "thrust": true, "always_crit": true, "cut": Vector3(0.0, 0.0, -1.0),
				"trail_color": "red", "fx": [[0.08, "gather", {"color": "red"}], [0.44, "thrust", {"length": 2.2, "color": "red"}],
					[0.46, "pierce_ring", {"color": "red"}]]},
		],
	},
	"greatsword": {
		"name": "Greatsword", "scale": "str", "item": "Iron Greatsword", "stance": "2h",
		"light": [
			{"name": "Cleave", "clip": "Sword_Heavy_A", "ic": 0.48, "swing": 0.12, "wind": 0.56, "follow": 0.3, "ce": 0.73,
				"rec": "Sword_Heavy_A_Rec", "damage": 19.0, "range": 3.2, "arc": 150.0, "stamina": 15.0, "poise": 30.0,
				"multi": false, "cut": Vector3(-1.0, -0.3, 0.0)},
			{"name": "Hew", "clip": "Sword_Heavy_B", "ic": 0.39, "swing": 0.1, "wind": 0.5, "follow": 0.22, "ce": 0.5,
				"rec": "Sword_Heavy_B_Rec", "damage": 21.0, "range": 3.2, "arc": 90.0, "stamina": 16.0, "poise": 34.0,
				"multi": false, "cut": Vector3(-0.1, -1.0, 0.0), "fx": [[0.5, "dust", {"small": true}]]},
			{"name": "Sweep", "clip": "Sword_Heavy_C", "ic": 0.52, "swing": 0.1, "wind": 0.56, "follow": 0.26, "ce": 0.7,
				"rec": "Sword_Heavy_C_Rec", "damage": 21.0, "range": 3.2, "arc": 150.0, "stamina": 16.0, "poise": 34.0,
				"multi": false, "cut": Vector3(1.0, 0.1, 0.0)},
			{"name": "Ruin", "clip": "Sword_Attack_Standing", "ic": 0.42, "swing": 0.1, "wind": 0.62, "follow": 0.5, "ce": 1.0,
				"rec": "Sword_Attack_Standing", "rec_from": 1.0, "damage": 32.0, "range": 3.3, "arc": 120.0, "stamina": 20.0,
				"poise": 60.0, "multi": false, "cut": Vector3(-0.4, -1.0, 0.0), "fx": [[0.62, "dust", {}]]},
		],
		"special": {"name": "Earthsplitter", "desc": "Heave the blade up and slam it down. The ground splits forward in a line.",
			"clip": "Sword_GroundPound", "ic": 0.31, "swing": 0.1, "wind": 0.66, "follow": 0.42, "ce": 0.8,
			"rec": "Sword_GroundPound", "rec_from": 0.8, "damage": 44.0, "range": 3.4, "arc": 120.0,
			"fissure": {"speed": 16.0, "range": 8.0, "radius": 1.0, "damage": 0.6},
			"stamina": 28.0, "poise": 90.0, "multi": false, "cut": Vector3(0.0, -1.0, 0.0), "scale": "str",
			"trail_color": "gold", "fx": [[0.66, "slam", {"color": "gold"}]]},
		"arts": [
			{"id": "iron_wake", "name": "Iron Wake", "charge": 0.8, "desc": "A full turn with the blade out that throws up a wave of dust.",
				"clip": "Sword_Regular_C", "ic": 0.64, "wind": 0.66, "follow": 0.42, "ce": 1.15, "rec": "Sword_Regular_C",
				"rec_from": 1.15, "damage": 34.0, "range": 3.6, "arc": 240.0, "stamina": 14.0, "poise": 50.0,
				"multi": false, "cut": Vector3(-1.0, 0.0, 0.0), "trail_color": "accent",
				"fx": [[0.66, "dust_wave", {}], [0.68, "wind_ring", {"color": "accent", "big": true}]]},
			{"id": "bulwark_break", "name": "Bulwark Break", "charge": 1.4, "desc": "A shoulder charge that smashes through guards.",
				"clip": "Shield_Dash", "knots": [Vector2(0, 0), Vector2(0.14, 0.04), Vector2(0.34, 0.3), Vector2(0.8, 1.1)],
				"hg": [0.32], "dash": {"dist": 4.0, "t0": 0.12, "t1": 0.34},
				"damage": 50.0, "range": 2.6, "arc": 100.0, "stamina": 18.0, "poise": 90.0, "multi": false, "guard_break": true,
				"cut": Vector3(0.0, -0.3, -1.0), "trail_color": "accent",
				"fx": [[0.12, "streak", {"length": 3.0, "color": "accent"}], [0.32, "crack", {"color": "accent"}]]},
			{"id": "tempest_reaver", "name": "Tempest Reaver", "charge": 2.0, "desc": "Two great sweeps that drag a storm around you. Multi-hit.",
				"seq": [{"clip": "Sword_Heavy_C", "ic": 0.52, "swing": 0.1, "wind": 0.4, "follow": 0.1, "ce": 0.62},
					{"clip": "Sword_Heavy_A", "cs": 0.2, "ic": 0.48, "swing": 0.12, "wind": 0.34, "follow": 0.3, "ce": 0.73}],
				"rec": "Sword_Heavy_A_Rec", "damage": 26.0, "range": 3.6, "arc": 360.0, "stamina": 22.0, "poise": 40.0,
				"multi": true, "cut": Vector3(-1.0, 0.0, 0.0), "trail_color": "accent",
				"fx": [[0.4, "wind_ring", {"color": "accent", "big": true}], [0.84, "wind_ring", {"color": "accent", "big": true}]]},
			{"id": "titans_fall", "name": "Titan's Fall", "charge": 2.8, "desc": "Leap high and crash down on everything around you.",
				"clip": "Sword_Heavy_D", "ic": 0.6, "swing": 0.1, "wind": 0.86, "follow": 0.55, "ce": 1.4,
				"rec": "Sword_Heavy_D", "rec_from": 1.4, "hop": {"t": 0.24, "v": 6.2},
				"damage": 95.0, "range": 4.2, "arc": 360.0, "stamina": 24.0, "poise": 120.0, "multi": false,
				"cut": Vector3(0.0, -1.0, 0.0), "trail_color": "gold",
				"fx": [[0.24, "streak_up", {"color": "gold"}], [0.86, "slam", {"color": "gold", "big": true}], [0.88, "crack", {"color": "gold"}]]},
		],
	},
	"bow": {
		"name": "Bow", "scale": "dex", "item": "Hunting Bow", "stance": "bow", "ranged": true,
		# Tap LMB for a quick shot, hold to draw (up to "charge" s) and release.
		"light": [
			{"name": "Quick Shot", "clip": "Bow_Shoot", "knots": [Vector2(0, 0.3), Vector2(0.3, 0.67)], "hg": [0.0],
				"upper": true, "end": 0.32, "chain": 0.26, "damage": 9.0, "range": 34.0, "arc": 0.0, "stamina": 5.0,
				"poise": 6.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"proj": {"kind": "arrow", "speed": 46.0, "range": 36.0, "radius": 0.3}},
		],
		"charged": {"name": "Charged Shot", "clip": "Bow_Shoot", "knots": [Vector2(0, 0.3), Vector2(0.34, 0.67)], "hg": [0.0],
			"upper": true, "end": 0.36, "chain": 0.3, "charge": 0.85, "damage": 9.0, "charge_mult": 2.6, "range": 46.0,
			"arc": 0.0, "stamina": 8.0, "poise": 30.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
			"proj": {"kind": "arrow_big", "speed": 70.0, "range": 48.0, "radius": 0.35, "pierce_full": true}},
		"special": {"name": "Tri-Shot", "desc": "Three arrows in a fan. Each one crits more often.",
			"clip": "Bow_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.2, 0.3), Vector2(0.5, 0.67)], "hg": [0.2],
			"upper": true, "aim": true, "damage": 10.0, "range": 32.0, "arc": 0.0, "crit_bonus": 0.2,
			"stamina": 16.0, "poise": 10.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
			"proj": {"kind": "arrow", "speed": 46.0, "range": 34.0, "radius": 0.3, "count": 3, "spread": 11.0},
			"scale": "dex", "fx": [[0.2, "muzzle", {"color": "gold"}]]},
		"arts": [
			{"id": "piercing_arrow", "name": "Piercing Arrow", "charge": 0.7, "desc": "Loose an arrow that passes through everything in a line.",
				"clip": "Bow_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.3, 0.3), Vector2(0.6, 0.67)], "hg": [0.3],
				"upper": true, "aim": true, "damage": 30.0, "range": 44.0, "arc": 0.0, "stamina": 10.0, "poise": 30.0,
				"multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"proj": {"kind": "arrow_pierce", "speed": 64.0, "range": 46.0, "radius": 0.4, "pierce": true},
				"fx": [[0.05, "gather", {"color": "accent", "small": true}], [0.3, "muzzle", {"color": "accent"}]]},
			{"id": "arrow_rain", "name": "Arrow Rain", "charge": 1.3, "desc": "Shoot a volley skyward. Arrows rain down where you aim. Multi-hit.",
				"clip": "Bow_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.32, 0.3), Vector2(0.62, 0.67)], "hg": [0.32],
				"upper": true, "aim": true, "aim_pitch": 0.9, "damage": 9.0, "range": 18.0, "arc": 0.0, "stamina": 16.0,
				"poise": 6.0, "multi": true, "cut": Vector3(0, -1, 0),
				"rain": {"distance": 10.0, "max": 20.0, "radius": 3.6, "pulses": 6, "delay": 0.5, "interval": 0.2},
				"fx": [[0.32, "muzzle", {"color": "accent", "up": true}]]},
			{"id": "backstep_shot", "name": "Backstep Shot", "charge": 1.8, "desc": "Flip backwards out of reach and fire a heavy arrow mid-air.",
				"clip": "BackFlip", "knots": [Vector2(0, 0), Vector2(0.42, 0.62), Vector2(0.62, 0.95), Vector2(0.86, 1.4)],
				"hg": [0.4], "dash": {"dist": -5.0, "t0": 0.05, "t1": 0.55}, "hop": {"t": 0.08, "v": 4.0}, "iframes": Vector2(0.05, 0.4),
				"damage": 38.0, "range": 34.0, "arc": 0.0, "stamina": 14.0, "poise": 40.0, "multi": false, "thrust": true,
				"cut": Vector3(0, 0, -1), "proj": {"kind": "arrow_big", "speed": 56.0, "range": 36.0, "radius": 0.4},
				"fx": [[0.4, "muzzle", {"color": "accent"}]]},
			{"id": "sky_lance", "name": "Sky Lance", "charge": 2.6, "desc": "Draw to the limit and release a lance of light that pierces all.",
				"clip": "Bow_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.62, 0.3), Vector2(0.95, 0.67)], "hg": [0.62],
				"upper": true, "aim": true, "damage": 75.0, "range": 54.0, "arc": 0.0, "stamina": 20.0, "poise": 90.0,
				"multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"proj": {"kind": "lance", "speed": 80.0, "range": 56.0, "radius": 0.7, "pierce": true},
				"fx": [[0.05, "gather", {"color": "gold"}], [0.62, "muzzle", {"color": "gold", "big": true}]]},
		],
	},
	"staff": {
		"name": "Staff", "scale": "int", "item": "Apprentice Staff", "stance": "staff", "ranged": true, "caster": true,
		# Spells cost stamina like everything else. Bolts fly from the free hand.
		"light": [
			{"name": "Arcane Bolt", "clip": "Spell_Simple_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.18, 0.12), Vector2(0.42, 0.5)],
				"hg": [0.18], "upper": true, "end": 0.44, "chain": 0.34, "hand": "l", "damage": 10.0, "range": 30.0, "arc": 0.0,
				"stamina": 6.0, "poise": 8.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"proj": {"kind": "bolt", "speed": 30.0, "range": 30.0, "radius": 0.4, "home": 0.9}, "fx": [[0.16, "muzzle", {"color": "violet"}]]},
			{"name": "Arcane Bolt", "clip": "Spell_Simple_Shoot", "knots": [Vector2(0, 0.0), Vector2(0.18, 0.12), Vector2(0.42, 0.5)],
				"hg": [0.18], "upper": true, "end": 0.44, "chain": 0.34, "hand": "l", "damage": 10.0, "range": 30.0, "arc": 0.0,
				"stamina": 6.0, "poise": 8.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"proj": {"kind": "bolt", "speed": 30.0, "range": 30.0, "radius": 0.4, "home": 0.9}, "fx": [[0.16, "muzzle", {"color": "violet"}]]},
			{"name": "Arcane Burst", "clip": "Spell_Double_Shoot_Loop", "knots": [Vector2(0, 0.0), Vector2(0.12, 0.1), Vector2(0.24, 0.27),
				Vector2(0.36, 0.1), Vector2(0.48, 0.27), Vector2(0.7, 0.27)], "hg": [0.12, 0.36], "upper": true, "end": 0.72,
				"hand": "both", "damage": 8.0, "range": 30.0, "arc": 0.0, "stamina": 9.0, "poise": 10.0, "multi": true, "thrust": true,
				"cut": Vector3(0, 0, -1), "proj": {"kind": "bolt", "speed": 32.0, "range": 30.0, "radius": 0.4, "home": 0.9, "count": 2, "spread": 8.0},
				"fx": [[0.1, "muzzle", {"color": "violet"}], [0.34, "muzzle", {"color": "violet"}]]},
		],
		"special": {"name": "Fireball", "desc": "Hurl a ball of fire from the staff. It bursts on impact and burns everything near.",
			"clip": "OverhandThrow", "ic": 0.37, "swing": 0.1, "wind": 0.5, "follow": 0.4, "ce": 0.9, "hand": "staff",
			"damage": 30.0, "range": 32.0, "arc": 0.0, "stamina": 18.0, "poise": 30.0, "multi": false, "thrust": true,
			"cut": Vector3(0, 0, -1), "scale": "int", "trail_color": "red",
			"proj": {"kind": "fireball", "speed": 24.0, "range": 32.0, "radius": 0.5, "blast": 3.2},
			"fx": [[0.05, "gather", {"color": "red", "small": true}], [0.5, "muzzle", {"color": "red", "big": true}]]},
		"arts": [
			{"id": "frost_nova", "name": "Frost Nova", "charge": 0.8, "desc": "A ring of frost bursts out around you and slows everything it touches.",
				"clip": "Spell_Double_Enter", "knots": [Vector2(0, 0), Vector2(0.3, 0.45), Vector2(0.62, 0.63)], "hg": [0.3],
				"damage": 22.0, "range": 5.5, "arc": 360.0, "stamina": 14.0, "poise": 30.0, "multi": false,
				"cut": Vector3(-1, 0, 0), "nova": {"radius": 5.5, "slow": 2.0},
				"fx": [[0.3, "nova", {"color": "ice"}]]},
			{"id": "healing_light", "name": "Healing Light", "charge": 1.4, "desc": "Heal yourself and every ally near you.",
				"clip": "Spell_Simple_Enter", "knots": [Vector2(0, 0), Vector2(0.35, 0.53), Vector2(0.75, 0.53)], "hg": [0.35],
				"damage": 0.0, "range": 8.0, "arc": 360.0, "stamina": 16.0, "poise": 0.0, "multi": false,
				"cut": Vector3(0, 1, 0), "heal": {"radius": 8.0, "amount": 0.22},
				"fx": [[0.0, "gather", {"color": "green"}], [0.35, "heal", {"color": "green"}]]},
			{"id": "chain_lightning", "name": "Chain Lightning", "charge": 1.9, "desc": "A bolt that leaps from foe to foe, up to four times.",
				"clip": "Spell_Double_Shoot_Loop", "knots": [Vector2(0, 0.0), Vector2(0.2, 0.1), Vector2(0.32, 0.27), Vector2(0.6, 0.27)],
				"hg": [0.2], "upper": true, "aim": true, "hand": "both", "damage": 26.0, "range": 22.0, "arc": 0.0,
				"stamina": 18.0, "poise": 30.0, "multi": false, "thrust": true, "cut": Vector3(0, 0, -1),
				"zap": {"range": 22.0, "jumps": 3, "jump_range": 7.0, "falloff": 0.8},
				"fx": [[0.18, "muzzle", {"color": "lightning", "big": true}]]},
			{"id": "meteor", "name": "Meteor", "charge": 2.8, "desc": "Call a burning star down where you aim.",
				"clip": "Spell_Double_Enter", "knots": [Vector2(0, 0), Vector2(0.5, 0.63), Vector2(1.0, 0.63)], "hg": [0.5],
				"aim": true, "damage": 85.0, "range": 24.0, "arc": 0.0, "stamina": 24.0, "poise": 120.0, "multi": false,
				"cut": Vector3(0, -1, 0), "meteor": {"distance": 10.0, "max": 24.0, "radius": 4.6, "delay": 0.9},
				"fx": [[0.0, "gather", {"color": "red"}], [0.5, "muzzle", {"color": "red", "up": true, "big": true}]]},
		],
	},
}

const WEAPON_ORDER := ["sword", "dagger", "greatsword", "bow", "staff"]

## Traits are rolled at random when an account makes its first character
## (never picked), belong to the account, survive death and change only with a
## reroll. No trait locks a weapon: every weapon stays usable, an affinity just
## makes its weapon hit harder and level faster. "weight" sets roll odds.
const TRAITS := {
	"affinity_sword": {"name": "Sword Affinity", "weight": 14,
		"desc": "Swords deal 15% more damage and gain mastery 50% faster."},
	"affinity_dagger": {"name": "Dagger Affinity", "weight": 14,
		"desc": "Daggers deal 15% more damage and gain mastery 50% faster."},
	"affinity_greatsword": {"name": "Greatsword Affinity", "weight": 14,
		"desc": "Greatswords deal 15% more damage and gain mastery 50% faster."},
	"affinity_bow": {"name": "Bow Affinity", "weight": 14,
		"desc": "Bows deal 15% more damage and gain mastery 50% faster."},
	"affinity_staff": {"name": "Staff Affinity", "weight": 14,
		"desc": "Spells deal 15% more damage and staves gain mastery 50% faster."},
	"jack": {"name": "Jack of All Trades", "weight": 10,
		"desc": "Every weapon deals 6% more damage and gains mastery 20% faster."},
	"monster_hunter": {"name": "Monster Hunter", "weight": 10,
		"desc": "20% more damage to mobs and bosses, none against players."},
	"twin_blades": {"name": "Twin Blades", "weight": 4,
		"desc": "With a sword you wield a second one: sword hits deal 12% more. Other weapons work as normal."},
	"twin_fangs": {"name": "Twin Fangs", "weight": 4,
		"desc": "With a dagger you wield a second one: dagger hits deal 12% more. Other weapons work as normal."},
	"deadeye": {"name": "Deadeye", "weight": 4,
		"desc": "Ranged weapons deal 12% more damage and crit 10% more often. Guns, later, become truly strong."},
	"born_angler": {"name": "Born Angler", "weight": 6,
		"desc": "Better fishing and gathering. (Life skills arrive in phase 4.)"},
	"silver_tongue": {"name": "Silver Tongue", "weight": 6,
		"desc": "Better shop prices. (Markets arrive in phase 4.)"},
}
const TRAIT_ORDER := ["affinity_sword", "affinity_dagger", "affinity_greatsword", "affinity_bow", "affinity_staff", "jack",
	"monster_hunter", "twin_blades", "twin_fangs", "deadeye", "born_angler", "silver_tongue"]

## Weapon mastery: every weapon levels up separately as you land hits with it.
## Each mastery level adds 1% damage with that weapon.
const MASTERY_MAX := 20
const MASTERY_XP_HIT := 1
const MASTERY_XP_ART := 3
const MASTERY_XP_KILL := 12
const MASTERY_DAMAGE_PER_LEVEL := 0.01


## Total mastery XP needed to reach a level.
func mastery_xp_for(lvl: int) -> int:
	return 25 * lvl * lvl


func mastery_level(xp: int) -> int:
	return mini(int(floor(sqrt(float(xp) / 25.0))), MASTERY_MAX)


func mastery_rate(trait_id: String, kind: String) -> float:
	if trait_id == "affinity_" + kind:
		return 1.5
	if trait_id == "jack":
		return 1.2
	return 1.0


## Random trait by weight. Used once per account (and by rerolls).
func roll_trait(rng: RandomNumberGenerator = null) -> String:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var total := 0
	for t in TRAIT_ORDER:
		total += int(TRAITS[t].weight)
	var r := rng.randi_range(1, total)
	for t in TRAIT_ORDER:
		r -= int(TRAITS[t].weight)
		if r <= 0:
			return t
	return TRAIT_ORDER[0]


## Sigils: extremely rare, one per character, lost on death.
const SIGILS := {
	"floorbreaker": {"name": "Floorbreaker", "desc": "+25% damage to bosses.", "how": "Be part of the first party on a Shard to clear a floor."},
	"stillwater": {"name": "Stillwater", "desc": "A perfect parry slows nearby enemies for 1 second.", "how": "Land 500 perfect parries with one character."},
	"lantern_heart": {"name": "Lantern Heart", "desc": "Players near you regenerate 1% HP per second.", "how": "A rare boss drop."},
	"skyrend": {"name": "Skyrend", "desc": "Arts can be released mid-air and cost no stamina there.", "how": "A rare boss drop."},
}
const SIGIL_BOSS_DROP := 0.005
const STILLWATER_PARRIES := 500

## Stats: each level grants STAT_POINTS_PER_LEVEL to spend freely.
const STAT_POINTS_PER_LEVEL := 3
const STAT_INFO := {
	"str": {"name": "STR", "desc": "Heavy weapon and R-attack damage, block strength."},
	"agi": {"name": "AGI", "desc": "Move speed, dodge distance, stamina regen."},
	"vit": {"name": "VIT", "desc": "Max HP."},
	"dex": {"name": "DEX", "desc": "Light weapon damage, crit chance, parry window."},
	"int": {"name": "INT", "desc": "Spell damage and healing."},
}
const STAT_ORDER := ["str", "agi", "vit", "dex", "int"]

## Mob kinds. Attacks hit 20 to 40% of a fair-level player's HP.
## Monsters of Floor 1. Each has a body (Beast kind), a temper and attacks.
## An attack's timing uses the same keys as weapon moves (see Moves): "clip",
## "ic" (clip time of the impact), "wind" (game time of the wind-up, which is
## the telegraph), "follow", "cs"/"ce", or explicit "knots" + "hg".
## Extras: "lunge" {dist, t0, t1} steps forward; "leap" {t0, t1, max} jumps
## onto the target; "charge" {speed, dist, radius, damage} runs a line after
## the wind-up; "aoe" hits all round (radius = range, "offset" forward);
## "ring_min" leaves a safe centre; "behind" hits behind; "multi" or
## "unparryable" can't be parried (double ring); "min_range"/"max_range"/
## "cooldown"/"weight" drive the choice; "telegraph" draws on the ground.
const MOBS := {
	"boar": {
		"name": "Tusked Boar", "body": "boar", "hp": 150.0, "level": 2, "speed": 3.4, "walk": 1.2,
		"aggro": 10.0, "leash": 30.0, "poise": 28.0, "xp": 40, "respawn": 35.0,
		"radius": 0.6, "height": 1.05, "turn": 2.6, "recover": 0.55, "sound": "boar",
		"accent": Color(1.0, 0.45, 0.2),
		"attacks": {
			"gore": {"name": "Gore", "clip": "Attack", "ic": 0.42, "wind": 0.62, "follow": 0.42, "ce": 0.92,
				"damage": 22.0, "range": 2.1, "arc": 80.0, "cut": Vector3(0.3, 1.0, 0.0), "max_range": 2.3,
				"lunge": {"dist": 1.3, "t0": 0.48, "t1": 0.7}, "weight": 3},
			"charge": {"name": "Charge", "clip": "Paw", "knots": [Vector2(0.0, 0.0), Vector2(1.05, 1.0)], "hg": [],
				"charge": {"speed": 10.5, "dist": 13.0, "radius": 0.85, "damage": 30.0, "clip": "Charge"},
				"cut": Vector3(0.0, 1.0, 0.0), "min_range": 4.0, "max_range": 11.0, "cooldown": 7.0,
				"telegraph": "lane", "weight": 3},
		},
	},
	"wolf": {
		"name": "Grey Wolf", "body": "wolf", "hp": 120.0, "level": 3, "speed": 5.2, "walk": 1.4,
		"aggro": 14.0, "leash": 34.0, "poise": 22.0, "xp": 50, "respawn": 40.0,
		"radius": 0.5, "height": 0.95, "turn": 4.0, "recover": 0.4, "pack": true, "circle": true, "sound": "wolf",
		"accent": Color(1.0, 0.75, 0.3),
		"attacks": {
			"bite": {"name": "Bite", "clip": "Attack", "ic": 0.38, "wind": 0.46, "follow": 0.3, "ce": 0.6,
				"damage": 15.0, "range": 1.9, "arc": 70.0, "cut": Vector3(1.0, 0.2, 0.0), "max_range": 2.2,
				"lunge": {"dist": 1.4, "t0": 0.26, "t1": 0.46}, "weight": 4},
			"pounce": {"name": "Pounce", "clip": "Gallop_Jump",
				"knots": [Vector2(0.0, 0.08), Vector2(0.55, 0.4), Vector2(0.95, 0.8), Vector2(1.15, 0.93)], "hg": [0.95],
				"leap": {"t0": 0.55, "t1": 0.95, "max": 7.5}, "damage": 22.0, "range": 1.8, "arc": 140.0,
				"cut": Vector3(0.0, -1.0, 0.0), "min_range": 3.5, "max_range": 7.5, "cooldown": 5.0, "weight": 3},
			"frenzy": {"name": "Frenzy", "multi": true, "seq": [
					{"clip": "Attack", "ic": 0.38, "wind": 0.72, "follow": 0.05, "ce": 0.42},
					{"clip": "Attack", "cs": 0.2, "ic": 0.38, "wind": 0.16, "follow": 0.3, "ce": 0.62}],
				"damage": 10.0, "range": 1.9, "arc": 70.0, "cut": Vector3(-1.0, 0.1, 0.0), "max_range": 2.0,
				"lunge": {"dist": 1.6, "t0": 0.5, "t1": 0.95}, "cooldown": 7.0, "weight": 2},
		},
	},
	"slime": {
		"name": "Moss Slime", "body": "slime", "hp": 80.0, "level": 1, "speed": 2.4, "walk": 1.4,
		"aggro": 9.0, "leash": 24.0, "poise": 14.0, "xp": 22, "respawn": 25.0,
		"radius": 0.45, "height": 0.85, "turn": 3.0, "recover": 0.6,
		"accent": Color(0.6, 1.0, 0.4),
		"attacks": {
			"bite": {"name": "Gulp", "clip": "Bite_Front", "ic": 0.2, "wind": 0.55, "follow": 0.25,
				"damage": 12.0, "range": 1.5, "arc": 80.0, "cut": Vector3(1.0, 0.0, 0.0), "max_range": 1.7,
				"lunge": {"dist": 0.8, "t0": 0.35, "t1": 0.55}, "weight": 3},
			"slam": {"name": "Body Slam", "clip": "Jump",
				"knots": [Vector2(0.0, 0.0), Vector2(0.6, 0.14), Vector2(1.1, 0.36), Vector2(1.3, 0.43)], "hg": [1.1],
				"leap": {"t0": 0.6, "t1": 1.1, "max": 5.0}, "aoe": true, "damage": 18.0, "range": 1.9, "arc": 360.0,
				"cut": Vector3(0.0, -1.0, 0.0), "min_range": 2.4, "max_range": 5.0, "cooldown": 5.0,
				"telegraph": "circle", "fx": "slam", "weight": 2},
		},
	},
	"thorn_slime": {
		"name": "Thornback Slime", "body": "spiky_slime", "hp": 140.0, "level": 3, "speed": 2.2, "walk": 1.3,
		"aggro": 10.0, "leash": 26.0, "poise": 26.0, "xp": 45, "respawn": 30.0,
		"radius": 0.55, "height": 1.0, "turn": 2.6, "recover": 0.7,
		"accent": Color(0.85, 1.0, 0.45),
		"attacks": {
			"bite": {"name": "Gulp", "clip": "Bite_Front", "ic": 0.2, "wind": 0.55, "follow": 0.25,
				"damage": 15.0, "range": 1.6, "arc": 80.0, "cut": Vector3(1.0, 0.0, 0.0), "max_range": 1.8,
				"lunge": {"dist": 0.8, "t0": 0.35, "t1": 0.55}, "weight": 3},
			"spines": {"name": "Spine Burst", "clip": "HitRecieve",
				"knots": [Vector2(0.0, 0.0), Vector2(0.95, 0.12), Vector2(1.05, 0.3)], "hg": [1.0],
				"aoe": true, "damage": 20.0, "range": 2.8, "arc": 360.0, "cut": Vector3(0.0, 1.0, 0.0),
				"max_range": 2.6, "cooldown": 6.0, "telegraph": "circle", "fx": "spines", "weight": 2},
		},
	},
	"sporecap": {
		"name": "Sporecap", "body": "sporecap", "hp": 110.0, "level": 2, "speed": 2.0, "walk": 1.1,
		"aggro": 9.0, "leash": 24.0, "poise": 20.0, "xp": 35, "respawn": 30.0,
		"radius": 0.5, "height": 1.1, "turn": 2.6, "recover": 0.7,
		"accent": Color(0.85, 0.55, 1.0),
		"attacks": {
			"headbutt": {"name": "Headbutt", "clip": "Bite_Front", "ic": 0.2, "wind": 0.6, "follow": 0.25,
				"damage": 13.0, "range": 1.6, "arc": 80.0, "cut": Vector3(0.0, -1.0, 0.0), "max_range": 1.8,
				"lunge": {"dist": 0.9, "t0": 0.4, "t1": 0.6}, "weight": 3},
			"spores": {"name": "Spore Cloud", "clip": "Jump", "multi": true,
				"knots": [Vector2(0.0, 0.0), Vector2(0.9, 0.14), Vector2(1.2, 0.43)], "hg": [1.0, 1.45],
				"end": 1.6, "aoe": true, "damage": 9.0, "range": 3.0, "arc": 360.0, "cut": Vector3(0.0, 1.0, 0.0),
				"max_range": 2.8, "cooldown": 7.0, "telegraph": "circle", "fx": "spores", "weight": 2},
		},
	},
	"warden": {
		"name": "The Hollow Warden", "body": "warden", "hp": 1800.0, "level": 8, "speed": 3.6, "walk": 2.6,
		"aggro": 24.0, "leash": 40.0, "poise": 150.0, "xp": 650, "respawn": 180.0, "boss": true,
		"radius": 1.4, "height": 4.4, "turn": 1.8, "recover": 0.8, "sound": "golem",
		"accent": Color(0.35, 1.0, 0.9),
		"attacks": {
			"gore": {"name": "Antler Gore", "clip": "Attack_Headbutt", "ic": 0.36, "wind": 0.9, "follow": 0.45,
				"damage": 36.0, "range": 4.4, "arc": 90.0, "cut": Vector3(0.0, 1.0, 0.0), "max_range": 4.6,
				"lunge": {"dist": 1.5, "t0": 0.7, "t1": 0.95}, "weight": 3},
			"kick": {"name": "Hind Kick", "clip": "Attack_Kick", "ic": 0.4, "wind": 0.7, "follow": 0.4,
				"damage": 40.0, "range": 4.2, "arc": 140.0, "behind": true, "cut": Vector3(0.0, 1.0, 0.0),
				"max_range": 4.4, "weight": 0},
			"stomp": {"name": "Crashing Hooves", "clip": "Jump_toIdle", "ic": 0.95, "wind": 1.35, "follow": 0.55, "ce": 1.5,
				"unparryable": true, "aoe": true, "offset": 1.6, "damage": 44.0, "range": 6.2, "arc": 360.0,
				"cut": Vector3(0.0, -1.0, 0.0), "max_range": 5.5, "cooldown": 6.0, "telegraph": "circle", "fx": "slam_big",
				"weight": 2},
			"charge": {"name": "Stampede", "clip": "Idle_Headlow", "knots": [Vector2(0.0, 0.0), Vector2(1.2, 1.2)], "hg": [],
				"charge": {"speed": 13.0, "dist": 22.0, "radius": 1.5, "damage": 42.0, "clip": "Gallop"},
				"cut": Vector3(0.0, 1.0, 0.0), "min_range": 7.0, "max_range": 20.0, "cooldown": 9.0,
				"telegraph": "lane", "weight": 2},
			"crystals": {"name": "Crystal Bloom", "clip": "Gallop_Jump", "unparryable": true, "phase": 2,
				"knots": [Vector2(0.0, 0.0), Vector2(1.1, 0.62), Vector2(1.4, 1.0), Vector2(1.75, 1.4)], "hg": [1.4],
				"aoe": true, "ring_min": 3.2, "damage": 34.0, "range": 9.0, "arc": 360.0, "cut": Vector3(0.0, 1.0, 0.0),
				"max_range": 9.0, "cooldown": 11.0, "telegraph": "ring", "fx": "crystals", "weight": 3},
		},
	},
}

## ---------------------------------------------------------------- items
## Everything a character carries lives in a 24-slot bag; one weapon from it
## is in hand. The hotbar (8 slots, keys 1-8) holds Arts, weapons (pressing
## the key draws that weapon) and consumables. All of it drops on death.

const INV_SIZE := 24
const HOTBAR_SIZE := 8
const STACK_MAX := 99
const START_AUR := 25

## Rarity tiers: the same look, better numbers.
const RARITY := [
	{"name": "Common", "color": Color(0.86, 0.88, 0.91), "dmg": 1.0, "crit": 0.0, "value": 1.0},
	{"name": "Uncommon", "color": Color(0.42, 0.9, 0.46), "dmg": 1.08, "crit": 0.0, "value": 2.5},
	{"name": "Rare", "color": Color(0.36, 0.64, 1.0), "dmg": 1.16, "crit": 0.03, "value": 6.0},
	{"name": "Epic", "color": Color(0.76, 0.46, 1.0), "dmg": 1.26, "crit": 0.05, "value": 15.0},
	{"name": "Legendary", "color": Color(1.0, 0.72, 0.24), "dmg": 1.4, "crit": 0.08, "value": 40.0},
]
const RARITY_WEIGHTS := [70.0, 22.0, 6.5, 1.3, 0.2]

## kind: "weapon" (one per slot, rolls a rarity), "use" (drink or eat) or
## "mat" (materials to sell now and craft with later). price = shop price;
## things sell back for half.
const ITEMS := {
	"potion": {"name": "Healing Draught", "kind": "use", "heal": 0.4, "time": 3.0, "price": 30, "icon": "potion",
		"color": Color(0.95, 0.32, 0.34), "desc": "Restores 40% of your HP over 3 seconds."},
	"elixir": {"name": "Greater Draught", "kind": "use", "heal": 0.75, "time": 3.0, "price": 90, "icon": "potion",
		"color": Color(1.0, 0.62, 0.22), "desc": "Restores 75% of your HP over 3 seconds."},
	"boar_tusk": {"name": "Boar Tusk", "kind": "mat", "price": 10, "icon": "fang", "color": Color(0.96, 0.92, 0.8),
		"desc": "Curved ivory from a Tusked Boar. Carvers pay well for it."},
	"boar_hide": {"name": "Boar Hide", "kind": "mat", "price": 8, "icon": "hide", "color": Color(0.58, 0.4, 0.27),
		"desc": "Thick bristly hide, good for leather."},
	"wolf_pelt": {"name": "Wolf Pelt", "kind": "mat", "price": 12, "icon": "hide", "color": Color(0.62, 0.62, 0.66),
		"desc": "A warm grey pelt."},
	"wolf_fang": {"name": "Wolf Fang", "kind": "mat", "price": 11, "icon": "fang", "color": Color(0.94, 0.94, 0.9),
		"desc": "A long, sharp canine."},
	"slime_gel": {"name": "Slime Gel", "kind": "mat", "price": 5, "icon": "gel", "color": Color(0.46, 0.86, 0.42),
		"desc": "Sticky green gel. Alchemists use it in draughts."},
	"thorn_spine": {"name": "Thorn Spine", "kind": "mat", "price": 12, "icon": "spine", "color": Color(0.56, 0.78, 0.32),
		"desc": "A barbed spine from a Thornback Slime."},
	"spore_cap": {"name": "Spore Cap", "kind": "mat", "price": 9, "icon": "cap", "color": Color(0.88, 0.36, 0.3),
		"desc": "A Sporecap's crown. Do not breathe in."},
	"hollow_crystal": {"name": "Hollow Crystal", "kind": "mat", "price": 150, "icon": "crystal", "color": Color(0.38, 1.0, 0.9),
		"desc": "A shard of the Warden's antlers, still humming."},
	"sword": {"name": "Iron Sword", "kind": "weapon", "weapon": "sword", "price": 140, "icon": "sword"},
	"dagger": {"name": "Iron Dagger", "kind": "weapon", "weapon": "dagger", "price": 120, "icon": "dagger"},
	"greatsword": {"name": "Iron Greatsword", "kind": "weapon", "weapon": "greatsword", "price": 180, "icon": "greatsword"},
	"bow": {"name": "Hunting Bow", "kind": "weapon", "weapon": "bow", "price": 150, "icon": "bow"},
	"staff": {"name": "Apprentice Staff", "kind": "weapon", "weapon": "staff", "price": 160, "icon": "staff"},
}

## What monsters drop: Aur range, [item, chance, min, max] rolls, the chance
## of a weapon and how lucky its rarity roll is (1 = normal odds).
const LOOT := {
	"boar": {"aur": [3, 8], "items": [["boar_tusk", 0.6, 1, 2], ["boar_hide", 0.5, 1, 1], ["potion", 0.07, 1, 1]], "weapon": 0.04},
	"wolf": {"aur": [4, 10], "items": [["wolf_pelt", 0.55, 1, 1], ["wolf_fang", 0.5, 1, 2], ["potion", 0.08, 1, 1]], "weapon": 0.05},
	"slime": {"aur": [2, 5], "items": [["slime_gel", 0.75, 1, 3], ["potion", 0.05, 1, 1]], "weapon": 0.02},
	"thorn_slime": {"aur": [4, 9], "items": [["slime_gel", 0.6, 1, 2], ["thorn_spine", 0.55, 1, 2], ["potion", 0.07, 1, 1]],
		"weapon": 0.04},
	"sporecap": {"aur": [3, 7], "items": [["spore_cap", 0.65, 1, 2], ["potion", 0.08, 1, 1]], "weapon": 0.03},
	"warden": {"aur": [260, 420], "items": [["hollow_crystal", 1.0, 2, 4], ["elixir", 1.0, 2, 3], ["potion", 1.0, 3, 5]],
		"weapon": 1.0, "weapon_rolls": 2, "luck": 3.0},
}
## Monsters in the boss dungeon drop more, and better.
const DUNGEON_LOOT_MULT := 1.6
const DUNGEON_LUCK := 1.6

## The Provisioner's stall in Hearthstead's market.
const SHOP_STOCK := ["potion", "elixir", "sword", "dagger", "greatsword", "bow", "staff"]
const SHOP_RANGE := 4.5


func item_def(id: String) -> Dictionary:
	return ITEMS.get(id, {})


func is_weapon_item(id: String) -> bool:
	return str(item_def(id).get("kind", "")) == "weapon"


func item_name(it: Dictionary) -> String:
	var d := item_def(str(it.get("id", "")))
	if d.is_empty():
		return "?"
	if d.kind == "weapon":
		var r := clampi(int(it.get("r", 0)), 0, RARITY.size() - 1)
		return d.name if r == 0 else "%s %s" % [RARITY[r].name, d.name]
	return d.name


func rarity_color(it: Dictionary) -> Color:
	if is_weapon_item(str(it.get("id", ""))):
		return RARITY[clampi(int(it.get("r", 0)), 0, RARITY.size() - 1)].color
	return Color(0.9, 0.92, 0.95)


## What the Provisioner pays for one of these.
func sell_price(it: Dictionary) -> int:
	var d := item_def(str(it.get("id", "")))
	if d.is_empty():
		return 0
	var v := float(d.price) * 0.5
	if d.kind == "weapon":
		v *= float(RARITY[clampi(int(it.get("r", 0)), 0, RARITY.size() - 1)].value)
	return maxi(int(round(v)), 1)


## A weapon rarity, 0..4; luck > 1 shifts the odds toward the rare end.
func roll_rarity(rng: RandomNumberGenerator, luck := 1.0) -> int:
	var w: Array = []
	var total := 0.0
	for i in RARITY_WEIGHTS.size():
		var x: float = RARITY_WEIGHTS[i] * pow(luck, i)
		w.append(x)
		total += x
	var r := rng.randf() * total
	for i in w.size():
		r -= w[i]
		if r <= 0.0:
			return i
	return 0


## Roll a monster's drop: {"aur": int, "items": [{"id", "n", "r"}...]}.
func roll_loot(mob_kind: String, rng: RandomNumberGenerator, dungeon := false) -> Dictionary:
	var t: Dictionary = LOOT.get(mob_kind, {})
	var out := {"aur": 0, "items": []}
	if t.is_empty():
		return out
	var mult := DUNGEON_LOOT_MULT if dungeon else 1.0
	var a: Array = t.aur
	out.aur = int(round(rng.randi_range(int(a[0]), int(a[1])) * mult))
	for roll: Array in t.items:
		if rng.randf() < minf(float(roll[1]) * mult, 1.0):
			out.items.append({"id": roll[0], "n": rng.randi_range(int(roll[2]), int(roll[3])), "r": 0})
	var luck := float(t.get("luck", 1.0)) * (DUNGEON_LUCK if dungeon else 1.0)
	for i in int(t.get("weapon_rolls", 1)):
		if rng.randf() < minf(float(t.get("weapon", 0.0)) * mult, 1.0):
			out.items.append({"id": WEAPON_ORDER[rng.randi() % WEAPON_ORDER.size()], "n": 1, "r": roll_rarity(rng, luck)})
	return out


## A new character's bag: the chosen weapon, three draughts. Hotbar: the four
## Arts, the weapon and the draughts.
func starting_kit(weapon_kind: String) -> Dictionary:
	var inv: Array = []
	inv.resize(INV_SIZE)
	for i in INV_SIZE:
		inv[i] = {}
	inv[0] = {"id": weapon_kind, "n": 1, "r": 0, "u": 1}
	inv[1] = {"id": "potion", "n": 3, "r": 0, "u": 2}
	return {"inv": inv, "aur": START_AUR, "weapon_uid": 1, "hotbar": default_hotbar(1)}


func default_hotbar(weapon_uid: int) -> Array:
	return [{"t": "art", "i": 0}, {"t": "art", "i": 1}, {"t": "art", "i": 2}, {"t": "art", "i": 3},
		{"t": "item", "u": weapon_uid}, {"t": "item", "id": "potion"}, {}, {}]


## Clean up a bag from a save or the network: known items only, sane
## counts, unique ids. Returns [inv, next_uid].
func sanitize_inv(raw: Variant) -> Array:
	var inv: Array = []
	inv.resize(INV_SIZE)
	var used := {}
	var next := 1
	var src: Array = raw if typeof(raw) == TYPE_ARRAY else []
	for i in INV_SIZE:
		inv[i] = {}
		if i >= src.size() or typeof(src[i]) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = src[i]
		var id := str(e.get("id", ""))
		if not ITEMS.has(id):
			continue
		var weapon := is_weapon_item(id)
		var n := 1 if weapon else clampi(int(e.get("n", 1)), 1, STACK_MAX)
		var r := clampi(int(e.get("r", 0)), 0, RARITY.size() - 1) if weapon else 0
		var u := int(e.get("u", 0))
		inv[i] = {"id": id, "n": n, "r": r, "u": u}
		if u > 0 and not used.has(u):
			used[u] = true
			next = maxi(next, u + 1)
	# Give fresh ids to items without one or sharing one.
	var seen := {}
	for i in INV_SIZE:
		var e: Dictionary = inv[i]
		if e.is_empty():
			continue
		if int(e.u) <= 0 or seen.has(int(e.u)):
			e.u = next
			next += 1
		seen[int(e.u)] = true
	return [inv, next]


const PALETTES := {
	"player_a": {"skin": Color(1.0, 0.86, 0.76), "hair": Color(0.18, 0.16, 0.22), "coat": Color(0.16, 0.2, 0.32),
		"trim": Color(0.92, 0.94, 0.97), "pants": Color(0.12, 0.12, 0.16), "boots": Color(0.32, 0.22, 0.16),
		"accent": Color(0.42, 0.88, 0.82), "eyes": Color(0.25, 0.55, 0.85)},
	"player_b": {"skin": Color(0.98, 0.84, 0.74), "hair": Color(0.93, 0.78, 0.52), "coat": Color(0.62, 0.16, 0.2),
		"trim": Color(0.95, 0.92, 0.85), "pants": Color(0.16, 0.13, 0.12), "boots": Color(0.26, 0.18, 0.14),
		"accent": Color(0.98, 0.78, 0.36), "eyes": Color(0.75, 0.35, 0.2)},
	"player_c": {"skin": Color(0.88, 0.7, 0.58), "hair": Color(0.82, 0.86, 0.95), "coat": Color(0.22, 0.38, 0.26),
		"trim": Color(0.9, 0.95, 0.9), "pants": Color(0.14, 0.16, 0.14), "boots": Color(0.3, 0.24, 0.2),
		"accent": Color(0.62, 0.92, 0.5), "eyes": Color(0.4, 0.75, 0.45)},
	"player_d": {"skin": Color(1.0, 0.88, 0.8), "hair": Color(0.55, 0.32, 0.72), "coat": Color(0.9, 0.9, 0.94),
		"trim": Color(0.3, 0.34, 0.5), "pants": Color(0.2, 0.2, 0.28), "boots": Color(0.2, 0.2, 0.26),
		"accent": Color(0.75, 0.55, 0.98), "eyes": Color(0.6, 0.4, 0.9)},
	"husk": {"skin": Color(0.36, 0.34, 0.36), "hair": Color(0.12, 0.11, 0.12), "coat": Color(0.24, 0.22, 0.24),
		"trim": Color(0.5, 0.2, 0.16), "pants": Color(0.18, 0.17, 0.18), "boots": Color(0.14, 0.13, 0.14),
		"accent": Color(1.0, 0.35, 0.2), "eyes": Color(1.0, 0.3, 0.15)},
	"warden": {"skin": Color(0.45, 0.43, 0.48), "hair": Color(0.1, 0.1, 0.12), "coat": Color(0.3, 0.3, 0.36),
		"trim": Color(0.72, 0.6, 0.32), "pants": Color(0.2, 0.2, 0.24), "boots": Color(0.16, 0.16, 0.2),
		"accent": Color(0.55, 0.4, 1.0), "eyes": Color(0.7, 0.5, 1.0)},
}

const BRAND_COLORS := [Color(0.95, 0.97, 1.0), Color(1.0, 0.72, 0.2), Color(1.0, 0.22, 0.2)]
const BRAND_NAMES := ["Clear", "Aggressor", "Branded"]

const UI_PANEL := Color(0.96, 0.97, 0.99, 0.78)
const UI_PANEL_DARK := Color(0.08, 0.1, 0.14, 0.55)
const UI_LINE := Color(0.62, 0.66, 0.72, 0.9)
const UI_ACCENT := Color(0.42, 0.88, 0.82)
const UI_GOLD := Color(1.0, 0.8, 0.36)
const UI_DANGER := Color(1.0, 0.3, 0.26)
const UI_TEXT_DARK := Color(0.16, 0.18, 0.24)

var font_regular: Font
var font_bold: Font


func _ready() -> void:
	font_regular = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	font_bold = load("res://assets/fonts/Rajdhani-Bold.ttf")
	_setup_input()


func max_hp_for_level(level: int, vit := 0) -> float:
	return PLAYER_BASE_HP + PLAYER_HP_PER_LEVEL * float(level - 1) + 8.0 * float(vit)


func weapon(kind: String) -> Dictionary:
	return WEAPONS.get(kind, WEAPONS["sword"])


func arts(kind: String) -> Array:
	return weapon(kind).arts


## Attack keys: "l0".."l4" light combo, "sp" the R attack, "a0".."a3" Arts,
## "ch" the bow's drawn shot.
func attack_def(kind: String, key: String) -> Dictionary:
	var w := weapon(kind)
	if key == "sp":
		return w.special
	if key == "ch":
		return w.get("charged", {})
	if key.length() == 2 and key[1].is_valid_int():
		var i := int(key[1])
		if key[0] == "l" and i < (w.light as Array).size():
			return w.light[i]
		if key[0] == "a" and i < 4:
			return w.arts[i]
	return {}


func xp_to_next(level: int) -> int:
	return XP_PER_LEVEL * level


func palette_for_name(n: String) -> String:
	var keys := ["player_a", "player_b", "player_c", "player_d"]
	return keys[absi(n.hash()) % keys.size()]


func _setup_input() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("jump", [KEY_SPACE])
	_key("heavy", [KEY_R])
	_key("block", [KEY_F])
	_key("sprint", [KEY_SHIFT])
	_key("walk", [KEY_CTRL])
	var hot_keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]
	for i in HOTBAR_SIZE:
		_key("hot_%d" % (i + 1), [hot_keys[i]])
	_key("interact", [KEY_E])
	_key("inventory", [KEY_I])
	_key("lock_on", [KEY_Q])
	_key("lens", [KEY_TAB])
	_key("release_mouse", [KEY_ESCAPE])
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("lock_on", MOUSE_BUTTON_MIDDLE)
	# Controller
	_joy_button("dodge", JOY_BUTTON_B)
	_joy_button("jump", JOY_BUTTON_A)
	_joy_button("heavy", JOY_BUTTON_Y)
	_joy_button("attack", JOY_BUTTON_X)
	_joy_button("lock_on", JOY_BUTTON_RIGHT_STICK)
	_joy_button("lens", JOY_BUTTON_START)
	_joy_button("sprint", JOY_BUTTON_LEFT_STICK)
	_joy_button("hot_1", JOY_BUTTON_DPAD_UP)
	_joy_button("hot_2", JOY_BUTTON_DPAD_RIGHT)
	_joy_button("hot_3", JOY_BUTTON_DPAD_DOWN)
	_joy_button("hot_4", JOY_BUTTON_DPAD_LEFT)
	_joy_button("interact", JOY_BUTTON_RIGHT_SHOULDER)
	_joy_button("inventory", JOY_BUTTON_BACK)
	_joy_axis("block", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_joy_button("block", JOY_BUTTON_LEFT_SHOULDER)
	_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _key(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _joy_button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _joy_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


var _theme: Theme

## Frosted white/silver theme for buttons, fields and labels.
func ui_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font_regular
	t.default_font_size = 20
	var normal := _box(Color(0.96, 0.97, 0.99, 0.82), Color(0.62, 0.66, 0.72), 1)
	var hover := _box(Color(1, 1, 1, 0.95), UI_GOLD, 2)
	var pressed := _box(UI_GOLD.lightened(0.3), UI_GOLD, 2)
	var focus := _box(Color(0, 0, 0, 0), UI_ACCENT, 2)
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb: StyleBox = {"normal": normal, "hover": hover, "pressed": pressed, "focus": focus,
			"disabled": _box(Color(0.8, 0.82, 0.86, 0.5), Color(0.6, 0.62, 0.66), 1)}[k]
		t.set_stylebox(k, "Button", sb)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", UI_TEXT_DARK)
	t.set_font("font", "Button", font_bold)
	t.set_stylebox("normal", "LineEdit", _box(Color(0.96, 0.97, 0.99, 0.9), Color(0.62, 0.66, 0.72), 1))
	t.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0), UI_ACCENT, 2))
	t.set_color("font_color", "LineEdit", UI_TEXT_DARK)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.4, 0.44, 0.5, 0.7))
	t.set_color("caret_color", "LineEdit", UI_TEXT_DARK)
	t.set_color("font_color", "Label", Color(1, 1, 1, 0.95))
	t.set_color("font_color", "CheckBox", UI_TEXT_DARK)
	t.set_color("font_hover_color", "CheckBox", UI_TEXT_DARK)
	t.set_color("font_pressed_color", "CheckBox", UI_TEXT_DARK)
	_theme = t
	return t


func _box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.anti_aliasing = true
	return sb


# ---------------------------------------------------------------- character looks

const HAIR_STYLES := ["Short Spikes", "Long Straight", "High Ponytail", "Bob", "Twin Tails", "Swept Back"]
const EYE_SHAPES := ["Round", "Sharp", "Soft"]
const BODY_TYPES := ["f", "m"]
const BODY_NAMES := ["Feminine", "Masculine"]
const SKIN_TONES := ["#ffe3d0", "#f7d2b8", "#e8b896", "#c99372", "#9c6b4e", "#6e4a36"]
const HAIR_SWATCHES := ["#2b2733", "#f0d28a", "#d9dfee", "#8e5bb8", "#c8473f", "#5a3a2a", "#3f6fb3", "#7ad0c2", "#f3a6c8", "#101012"]
const EYE_SWATCHES := ["#3f8ad9", "#c25a2e", "#5fbf72", "#9a66e6", "#d9a93a", "#d94a5b", "#5ad6e0", "#6b6b78"]

const LOOK_PRESETS := [
	{"name": "Swordsman", "body": "m", "height": 0.55, "build": 0.5, "head": 0.5, "eye_size": 0.5, "eye_shape": 1, "hair_style": 0,
		"hair_color": "#2b2733", "hair_color2": "#3f6fb3", "hair_gradient": false, "skin": "#ffe3d0",
		"eye_l": "#3f8ad9", "eye_r": "#3f8ad9"},
	{"name": "Duelist", "body": "f", "height": 0.45, "build": 0.35, "head": 0.55, "eye_size": 0.7, "eye_shape": 0, "hair_style": 2,
		"hair_color": "#f0d28a", "hair_color2": "#f3a6c8", "hair_gradient": true, "skin": "#f7d2b8",
		"eye_l": "#c25a2e", "eye_r": "#c25a2e"},
	{"name": "Ranger", "body": "m", "height": 0.6, "build": 0.55, "head": 0.45, "eye_size": 0.45, "eye_shape": 2, "hair_style": 5,
		"hair_color": "#d9dfee", "hair_color2": "#7ad0c2", "hair_gradient": true, "skin": "#e8b896",
		"eye_l": "#5fbf72", "eye_r": "#5fbf72"},
	{"name": "Mystic", "body": "f", "height": 0.4, "build": 0.4, "head": 0.6, "eye_size": 0.8, "eye_shape": 0, "hair_style": 4,
		"hair_color": "#8e5bb8", "hair_color2": "#f3a6c8", "hair_gradient": true, "skin": "#ffe3d0",
		"eye_l": "#9a66e6", "eye_r": "#5ad6e0"},
	{"name": "Vanguard", "body": "f", "height": 0.75, "build": 0.85, "head": 0.4, "eye_size": 0.35, "eye_shape": 1, "hair_style": 3,
		"hair_color": "#c8473f", "hair_color2": "#101012", "hair_gradient": false, "skin": "#c99372",
		"eye_l": "#d9a93a", "eye_r": "#d9a93a"},
]


func default_look() -> Dictionary:
	var l := (LOOK_PRESETS[0] as Dictionary).duplicate()
	l["cosmetics"] = {}
	return l


func random_look(rng: RandomNumberGenerator = null) -> Dictionary:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var hair: String = HAIR_SWATCHES[rng.randi() % HAIR_SWATCHES.size()]
	var eye: String = EYE_SWATCHES[rng.randi() % EYE_SWATCHES.size()]
	return {"body": "m" if rng.randf() < 0.5 else "f", "height": rng.randf(), "build": rng.randf(), "head": rng.randf(), "eye_size": rng.randf(),
		"eye_shape": rng.randi() % EYE_SHAPES.size(), "hair_style": rng.randi() % HAIR_STYLES.size(),
		"hair_color": hair, "hair_color2": HAIR_SWATCHES[rng.randi() % HAIR_SWATCHES.size()],
		"hair_gradient": rng.randf() < 0.35, "skin": SKIN_TONES[rng.randi() % SKIN_TONES.size()],
		"eye_l": eye, "eye_r": eye if rng.randf() > 0.1 else EYE_SWATCHES[rng.randi() % EYE_SWATCHES.size()],
		"cosmetics": {}}


# ---------------------------------------------------------------- clothes and the wardrobe

## Garment piece ids, in the order tools/blender/outfit.py writes them into the
## avatar models' vertex colour. Append only: never reorder.
const GARMENT_PIECES := ["tunic", "skirt", "collar", "jerkin", "belt", "buckle", "pouch", "baldric", "pants", "boots",
	"soles", "bracers", "gloves", "rivets", "cuffs",
	"coat", "coat_trim", "cloak", "hood", "mantle", "scarf", "pauldron", "breastplate", "tabard",
	"circlet", "headband", "sash", "straps", "studs"]

## What a garment is made of (shaders/avatar.gdshader).
const MAT_CLOTH := 0
const MAT_LEATHER := 1
const MAT_METAL := 2
const MAT_FUR := 3
const MAT_RUBBER := 4
const MAT_GEM := 5

## Everyone wears the same clothes: piece -> [colour, trim colour, material,
## trim material]. Looks come from cosmetics worn over them.
const BASE_OUTFIT := {
	"tunic": ["#5a7397", "#465c7c", MAT_CLOTH, MAT_CLOTH],
	"skirt": ["#5a7397", "#465c7c", MAT_CLOTH, MAT_CLOTH],
	"collar": ["#4b6283", "#3c5070", MAT_CLOTH, MAT_CLOTH],
	"jerkin": ["#8a6141", "#5e412c", MAT_LEATHER, MAT_LEATHER],
	"belt": ["#4f3726", "#3d2a1d", MAT_LEATHER, MAT_LEATHER],
	"buckle": ["#bdbab1", "#bdbab1", MAT_METAL, MAT_METAL],
	"pouch": ["#7a5537", "#62442c", MAT_LEATHER, MAT_LEATHER],
	"baldric": ["#563c29", "#b0aca2", MAT_LEATHER, MAT_METAL],
	"pants": ["#62646f", "#4f515a", MAT_CLOTH, MAT_CLOTH],
	"boots": ["#6b4b35", "#523927", MAT_LEATHER, MAT_LEATHER],
	"soles": ["#2b2520", "#2b2520", MAT_RUBBER, MAT_RUBBER],
	"bracers": ["#7b5439", "#563b28", MAT_LEATHER, MAT_LEATHER],
	"gloves": ["#463830", "#463830", MAT_LEATHER, MAT_LEATHER],
	"rivets": ["#c8c3b6", "#c8c3b6", MAT_METAL, MAT_METAL],
	"cuffs": ["#6b4b35", "#523927", MAT_LEATHER, MAT_LEATHER],
	"straps": ["#4a3426", "#4a3426", MAT_LEATHER, MAT_LEATHER],
	"studs": ["#c8c3b6", "#c8c3b6", MAT_METAL, MAT_METAL],
}

## Wardrobe slots: one cosmetic in each.
const COSMETIC_SLOTS := ["outer", "shoulders", "neck", "chest", "waist", "head"]
const COSMETIC_SLOT_NAMES := {"outer": "Outerwear", "shoulders": "Shoulders", "neck": "Neck", "chest": "Chest",
	"waist": "Waist", "head": "Head"}

## Cosmetic models (cos_<mesh> in the avatar files): their slot, the base
## pieces they cover, and the other models they can't be worn with.
const COSMETIC_MESHES := {
	"coat": {"slot": "outer", "hides": ["skirt", "baldric"], "clashes": ["breastplate", "tabard", "sash", "scarf"]},
	"cloak": {"slot": "outer", "hides": [], "clashes": []},
	"mantle": {"slot": "shoulders", "hides": [], "clashes": ["scarf"]},
	"pauldron": {"slot": "shoulders", "hides": [], "clashes": []},
	"scarf": {"slot": "neck", "hides": ["collar"], "clashes": ["coat", "mantle"]},
	"breastplate": {"slot": "chest", "hides": ["baldric", "rivets"], "clashes": ["coat"]},
	"tabard": {"slot": "chest", "hides": ["baldric", "skirt"], "clashes": ["coat"]},
	"sash": {"slot": "waist", "hides": ["belt", "buckle"], "clashes": ["coat"]},
	"circlet": {"slot": "head", "hides": [], "clashes": []},
	"headband": {"slot": "head", "hides": [], "clashes": []},
}

## Cosmetics, kept in the account's wardrobe: they survive death and carry to
## both character slots. price > 0: sold at the Provisioner in Hearthstead.
## drop: [monster, chance] found as a rare drop (the finder unlocks it).
## colors: piece -> [colour, trim colour, material, trim material].
const COSMETICS := {
	"coat_midnight": {"name": "Midnight Longcoat", "mesh": "coat", "price": 900,
		"colors": {"coat": ["#283149", "#c9a65e", MAT_CLOTH, MAT_CLOTH]}},
	"coat_crimson": {"name": "Crimson Longcoat", "mesh": "coat", "price": 900,
		"colors": {"coat": ["#7e232a", "#dccba2", MAT_CLOTH, MAT_CLOTH]}},
	"coat_ivory": {"name": "Ivory Longcoat", "mesh": "coat", "price": 900,
		"colors": {"coat": ["#d6d0c2", "#36476a", MAT_CLOTH, MAT_CLOTH]}},
	"coat_shade": {"name": "Shadeweave Coat", "mesh": "coat", "drop": ["warden", 0.15],
		"colors": {"coat": ["#1d1d24", "#7a6fc0", MAT_CLOTH, MAT_CLOTH]}},
	"cloak_moss": {"name": "Wayfarer's Cloak", "mesh": "cloak", "price": 650,
		"colors": {"cloak": ["#4e5f41", "#6e5940", MAT_CLOTH, MAT_LEATHER], "hood": ["#4e5f41", "#6e5940", MAT_CLOTH, MAT_CLOTH]}},
	"cloak_dusk": {"name": "Dusk Cloak", "mesh": "cloak", "price": 650,
		"colors": {"cloak": ["#3b3358", "#9a8cc4", MAT_CLOTH, MAT_CLOTH], "hood": ["#3b3358", "#9a8cc4", MAT_CLOTH, MAT_CLOTH]}},
	"cloak_ember": {"name": "Ember Cloak", "mesh": "cloak", "drop": ["sporecap", 0.006],
		"colors": {"cloak": ["#7a2f19", "#d8a24f", MAT_CLOTH, MAT_CLOTH], "hood": ["#7a2f19", "#d8a24f", MAT_CLOTH, MAT_CLOTH]}},
	"mantle_hunter": {"name": "Hunter's Mantle", "mesh": "mantle", "price": 520,
		"colors": {"mantle": ["#665b45", "#87705a", MAT_LEATHER, MAT_FUR], "pauldron": ["#b0a790", "#b0a790", MAT_METAL, MAT_METAL]}},
	"mantle_wolf": {"name": "Wolfskin Mantle", "mesh": "mantle", "drop": ["wolf", 0.006],
		"colors": {"mantle": ["#6c5541", "#c4bdb1", MAT_LEATHER, MAT_FUR], "pauldron": ["#c9c2ae", "#c9c2ae", MAT_METAL, MAT_METAL]}},
	"pauldron_steel": {"name": "Steel Pauldron", "mesh": "pauldron", "price": 320,
		"colors": {"pauldron": ["#c3c5c8", "#b5975a", MAT_METAL, MAT_METAL]}},
	"scarf_red": {"name": "Red Scarf", "mesh": "scarf", "price": 90,
		"colors": {"scarf": ["#8e2024", "#8e2024", MAT_CLOTH, MAT_CLOTH]}},
	"scarf_sky": {"name": "Sky Scarf", "mesh": "scarf", "price": 90,
		"colors": {"scarf": ["#4f7ea6", "#4f7ea6", MAT_CLOTH, MAT_CLOTH]}},
	"scarf_briar": {"name": "Briar Scarf", "mesh": "scarf", "drop": ["thorn_slime", 0.008],
		"colors": {"scarf": ["#4c6a2b", "#4c6a2b", MAT_CLOTH, MAT_CLOTH]}},
	"breastplate_steel": {"name": "Steel Breastplate", "mesh": "breastplate", "price": 680,
		"colors": {"breastplate": ["#c1c3c6", "#3f2b1e", MAT_METAL, MAT_LEATHER]}},
	"breastplate_bronze": {"name": "Hollow Bronze Plate", "mesh": "breastplate", "drop": ["hollow", 0.01],
		"colors": {"breastplate": ["#b5844c", "#2b2019", MAT_METAL, MAT_LEATHER]}},
	"tabard_hearth": {"name": "Hearthstead Tabard", "mesh": "tabard", "price": 450,
		"colors": {"tabard": ["#7b2026", "#d2ae62", MAT_CLOTH, MAT_CLOTH]}},
	"tabard_azure": {"name": "Azure Tabard", "mesh": "tabard", "price": 450,
		"colors": {"tabard": ["#283f6a", "#e6e1d6", MAT_CLOTH, MAT_CLOTH]}},
	"sash_violet": {"name": "Violet Sash", "mesh": "sash", "price": 110,
		"colors": {"sash": ["#5a2f6c", "#5a2f6c", MAT_CLOTH, MAT_CLOTH]}},
	"sash_gold": {"name": "Saffron Sash", "mesh": "sash", "price": 110,
		"colors": {"sash": ["#b7862f", "#b7862f", MAT_CLOTH, MAT_CLOTH]}},
	"circlet_silver": {"name": "Silver Circlet", "mesh": "circlet", "price": 380,
		"colors": {"circlet": ["#d2d4d8", "#3fb1da", MAT_METAL, MAT_GEM]}},
	"circlet_warden": {"name": "Warden's Circlet", "mesh": "circlet", "drop": ["warden", 0.35],
		"colors": {"circlet": ["#d6b05a", "#7b4fff", MAT_METAL, MAT_GEM]}},
	"headband_red": {"name": "Red Headband", "mesh": "headband", "price": 60,
		"colors": {"headband": ["#9b2327", "#9b2327", MAT_CLOTH, MAT_CLOTH]}},
	"headband_black": {"name": "Black Headband", "mesh": "headband", "price": 60,
		"colors": {"headband": ["#222226", "#222226", MAT_CLOTH, MAT_CLOTH]}},
}


func cosmetic(id: String) -> Dictionary:
	return COSMETICS.get(id, {})


func cosmetic_slot(id: String) -> String:
	var c := cosmetic(id)
	return "" if c.is_empty() else str(COSMETIC_MESHES[c.mesh].slot)


## Cosmetics in a wardrobe slot, in catalogue order.
func cosmetics_for_slot(slot: String) -> Array:
	var out := []
	for id in COSMETICS:
		if cosmetic_slot(id) == slot:
			out.append(id)
	return out


## Whether two cosmetics can't be worn together (same slot, or models that clip).
func cosmetics_clash(a: String, b: String) -> bool:
	var ca := cosmetic(a)
	var cb := cosmetic(b)
	if ca.is_empty() or cb.is_empty() or a == b:
		return false
	if cosmetic_slot(a) == cosmetic_slot(b):
		return true
	return str(cb.mesh) in COSMETIC_MESHES[ca.mesh].clashes or str(ca.mesh) in COSMETIC_MESHES[cb.mesh].clashes


## A worn set (slot -> id) cleaned up: real cosmetics in their own slots, and
## nothing that clashes with something worn before it.
func sanitize_worn(raw: Variant, owned: Variant = null) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for slot in COSMETIC_SLOTS:
		var id := str((raw as Dictionary).get(slot, ""))
		if cosmetic_slot(id) != slot:
			continue
		if owned != null and not id in owned:
			continue
		var ok := true
		for other in out.values():
			if cosmetics_clash(id, other):
				ok = false
		if ok:
			out[slot] = id
	return out


## A list of cosmetic ids cleaned up (unknown ids and repeats dropped).
func sanitize_owned(raw: Variant) -> Array:
	var out := []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for id in raw:
		if COSMETICS.has(str(id)) and not str(id) in out:
			out.append(str(id))
	return out


## Town folk: a few random cosmetics (each slot by chance, no clashes).
func random_worn(rng: RandomNumberGenerator, chance := 0.45) -> Dictionary:
	var raw := {}
	for slot in COSMETIC_SLOTS:
		var ids := cosmetics_for_slot(slot)
		if not ids.is_empty() and rng.randf() < chance:
			raw[slot] = ids[rng.randi() % ids.size()]
	return sanitize_worn(raw)


## Rare cosmetic finds for a monster kind ("hollow": anything in the boss dungeon).
func cosmetic_drops(mob_kind: String, dungeon: bool, rng: RandomNumberGenerator) -> Array:
	var out := []
	for id in COSMETICS:
		var d: Array = COSMETICS[id].get("drop", [])
		if d.is_empty():
			continue
		if (str(d[0]) == mob_kind or (str(d[0]) == "hollow" and dungeon)) and rng.randf() < float(d[1]):
			out.append(id)
	return out


## Fill any missing keys (older saves, network data) from the default look.
func sanitize_look(look: Dictionary) -> Dictionary:
	var out := default_look()
	out.erase("name")
	for k in out.keys():
		if look.has(k):
			out[k] = look[k]
	for k in ["height", "build", "head", "eye_size"]:
		out[k] = clampf(float(out[k]), 0.0, 1.0)
	out.body = "m" if str(out.body) == "m" else "f"
	out.eye_shape = clampi(int(out.eye_shape), 0, EYE_SHAPES.size() - 1)
	out.hair_style = clampi(int(out.hair_style), 0, HAIR_STYLES.size() - 1)
	out.hair_gradient = bool(out.hair_gradient)
	for k in ["hair_color", "hair_color2", "skin", "eye_l", "eye_r"]:
		var v := str(out[k])
		out[k] = v if Color.html_is_valid(v) else str(default_look()[k])
	out.cosmetics = sanitize_worn(look.get("cosmetics", {}))
	return out


