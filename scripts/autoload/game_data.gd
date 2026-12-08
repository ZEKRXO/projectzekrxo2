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
const SAFE_ZONE_RADIUS := 20.0
const XP_PER_LEVEL := 100               # level n needs n * this

enum Guard { NONE, BLOCK, PARRY }
enum Brand { CLEAR, AGGRESSOR, BRANDED }

## Weapons. Each has a 5-hit light combo (LMB), its own R special and four
## Arts. "hits" are times (s) after start when a hit check happens. "cut" is
## the blade's path in the attacker's local space (for the slash trail).
## "scale" says which stat boosts it. The animation is the clip
## "<weapon>_<key>" in AnimClips (e.g. sword_l0, bow_sp), whose marks line up
## with these hit times.
##
## Extras: "crit_hits" (hit indexes that always crit), "backstab" (multiplier
## from behind), "air_slash" (a slice that hits nobody flies on as a
## projectile), "proj" (fires a projectile at each hit instead of a melee
## check), "fissure" (a ground shockwave after the hit), "rain" (arrows fall
## on a spot), "guard_break".
const WEAPONS := {
	"sword": {
		"name": "One-handed Sword", "scale": "dex", "item": "Iron Sword", "stance": "1h",
		"light": [
			{"name": "Slash", "damage": 10.0, "hits": [0.15], "duration": 0.36, "range": 2.4, "arc": 110.0,
				"stamina": 9.0, "poise": 10.0, "multi": false, "cut": Vector3(-1.0, -0.45, 0.0), "lunge": 2.2},
			{"name": "Return Slash", "damage": 10.0, "hits": [0.14], "duration": 0.36, "range": 2.4, "arc": 110.0,
				"stamina": 9.0, "poise": 10.0, "multi": false, "cut": Vector3(1.0, 0.45, 0.0), "lunge": 2.2},
			{"name": "Pierce", "damage": 11.0, "hits": [0.16], "duration": 0.4, "range": 2.7, "arc": 50.0,
				"stamina": 10.0, "poise": 12.0, "multi": false, "thrust": true, "cut": Vector3(0.0, 0.0, -1.0), "lunge": 3.8},
			{"name": "Rising Cut", "damage": 12.0, "hits": [0.15], "duration": 0.42, "range": 2.5, "arc": 90.0,
				"stamina": 10.0, "poise": 16.0, "multi": false, "cut": Vector3(0.2, 1.0, 0.0), "lunge": 2.2},
			{"name": "Finishing Cut", "damage": 19.0, "hits": [0.26], "duration": 0.64, "range": 2.7, "arc": 100.0,
				"stamina": 13.0, "poise": 30.0, "multi": false, "cut": Vector3(-0.25, -1.0, 0.0), "lunge": 3.8},
		],
		"special": {"name": "Crossing Edge", "desc": "Two crossing cuts. The second always crits.",
			"damage": 15.0, "hits": [0.2, 0.4], "duration": 0.78, "range": 2.7, "arc": 110.0, "crit_hits": [1],
			"stamina": 20.0, "poise": 26.0, "multi": true, "cut": Vector3(-1.0, -1.0, 0.0), "lunge": 2.8, "scale": "dex"},
		"arts": [
			{"id": "rising_arc", "name": "Rising Arc", "charge": 0.6, "desc": "A leaping upward cut that trails a crescent of light.",
				"damage": 30.0, "hits": [0.18], "duration": 0.6, "range": 2.8, "arc": 90.0, "stamina": 10.0, "poise": 35.0,
				"multi": false, "cut": Vector3(0.2, 1.0, 0.0), "lunge": 3.0},
			{"id": "lancers_line", "name": "Lancer's Line", "charge": 1.2, "desc": "Dash forward and drive the blade straight through.",
				"damage": 42.0, "hits": [0.24], "duration": 0.62, "range": 3.4, "arc": 40.0, "stamina": 14.0, "poise": 40.0,
				"multi": false, "thrust": true, "cut": Vector3(0.0, 0.0, -1.0), "lunge": 14.0, "lunge_time": 0.26},
			{"id": "gale_wheel", "name": "Gale Wheel", "charge": 1.8, "desc": "Three spinning cuts that whip up a ring of wind. Multi-hit: cannot be parried.",
				"damage": 16.0, "hits": [0.18, 0.36, 0.54], "duration": 0.8, "range": 3.0, "arc": 360.0, "stamina": 18.0, "poise": 18.0,
				"multi": true, "cut": Vector3(-1.0, 0.0, 0.0), "lunge": 1.0},
			{"id": "starfall_cleave", "name": "Starfall Cleave", "charge": 2.5, "desc": "Leap and come down like a falling star.",
				"damage": 70.0, "hits": [0.55], "duration": 1.0, "range": 3.4, "arc": 160.0, "stamina": 20.0, "poise": 80.0,
				"multi": false, "cut": Vector3(0.0, -1.0, 0.0), "lunge": 4.0, "lunge_time": 0.5},
		],
	},
	"dagger": {
		"name": "Dagger", "scale": "dex", "item": "Iron Dagger", "stance": "1h",
		"light": [
			{"name": "Flick", "damage": 7.0, "hits": [0.1], "duration": 0.26, "range": 1.9, "arc": 100.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "cut": Vector3(-1.0, -0.2, 0.0), "lunge": 2.6},
			{"name": "Flick Back", "damage": 7.0, "hits": [0.1], "duration": 0.26, "range": 1.9, "arc": 100.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "cut": Vector3(1.0, 0.2, 0.0), "lunge": 2.6},
			{"name": "Jab", "damage": 8.0, "hits": [0.1], "duration": 0.27, "range": 2.0, "arc": 50.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "thrust": true, "cut": Vector3(0.0, 0.0, -1.0), "lunge": 3.5},
			{"name": "Hook", "damage": 8.0, "hits": [0.11], "duration": 0.3, "range": 1.9, "arc": 100.0,
				"stamina": 6.0, "poise": 8.0, "multi": false, "cut": Vector3(0.3, 1.0, 0.0), "lunge": 2.6},
			{"name": "Spinning Sting", "damage": 7.0, "hits": [0.14, 0.28], "duration": 0.46, "range": 2.1, "arc": 200.0,
				"stamina": 9.0, "poise": 10.0, "multi": true, "cut": Vector3(-1.0, -0.1, 0.0), "lunge": 3.0},
		],
		"special": {"name": "Fang Trio", "desc": "Three fast slices. Any slice that hits nothing flies on as an air slash. Doubled from behind.",
			"damage": 9.0, "hits": [0.1, 0.22, 0.34], "duration": 0.62, "range": 2.0, "arc": 90.0, "backstab": 2.0,
			"air_slash": {"speed": 24.0, "range": 11.0, "radius": 0.6, "damage": 0.75},
			"stamina": 16.0, "poise": 10.0, "multi": true, "cut": Vector3(-1.0, 0.3, 0.0), "lunge": 3.0, "scale": "dex"},
		"arts": [
			{"id": "viper_rush", "name": "Viper Rush", "charge": 0.5, "desc": "Lunge in with three quick stabs. Multi-hit.",
				"damage": 9.0, "hits": [0.1, 0.2, 0.3], "duration": 0.48, "range": 2.4, "arc": 50.0, "stamina": 10.0, "poise": 12.0,
				"multi": true, "thrust": true, "cut": Vector3(0.0, 0.0, -1.0), "lunge": 9.0, "lunge_time": 0.2},
			{"id": "shade_cut", "name": "Shade Cut", "charge": 1.0, "desc": "Slip past the target in a smear of shadow, cutting as you go.",
				"damage": 28.0, "hits": [0.16], "duration": 0.45, "range": 2.4, "arc": 120.0, "stamina": 12.0, "poise": 20.0,
				"multi": false, "cut": Vector3(-1.0, 0.0, 0.0), "lunge": 16.0, "lunge_time": 0.22},
			{"id": "thousand_fangs", "name": "Thousand Fangs", "charge": 1.6, "desc": "Five strikes in a blur. Multi-hit.",
				"damage": 8.0, "hits": [0.1, 0.18, 0.26, 0.34, 0.42], "duration": 0.62, "range": 2.2, "arc": 100.0, "stamina": 16.0,
				"poise": 8.0, "multi": true, "cut": Vector3(1.0, -0.3, 0.0), "lunge": 1.5},
			{"id": "heartseeker", "name": "Heartseeker", "charge": 2.2, "desc": "One perfect thrust. Always a critical hit.",
				"damage": 48.0, "hits": [0.3], "duration": 0.7, "range": 2.6, "arc": 35.0, "stamina": 16.0, "poise": 50.0,
				"multi": false, "thrust": true, "always_crit": true, "cut": Vector3(0.0, 0.0, -1.0), "lunge": 6.0},
		],
	},
	"greatsword": {
		"name": "Greatsword", "scale": "str", "item": "Iron Greatsword", "stance": "2h",
		"light": [
			{"name": "Cleave", "damage": 18.0, "hits": [0.3], "duration": 0.66, "range": 3.1, "arc": 140.0,
				"stamina": 15.0, "poise": 28.0, "multi": false, "cut": Vector3(-1.0, -0.3, 0.0), "lunge": 2.0},
			{"name": "Back Cleave", "damage": 18.0, "hits": [0.3], "duration": 0.66, "range": 3.1, "arc": 140.0,
				"stamina": 15.0, "poise": 28.0, "multi": false, "cut": Vector3(1.0, 0.2, 0.0), "lunge": 2.0},
			{"name": "Hew", "damage": 21.0, "hits": [0.34], "duration": 0.72, "range": 3.2, "arc": 90.0,
				"stamina": 16.0, "poise": 34.0, "multi": false, "cut": Vector3(-0.1, -1.0, 0.0), "lunge": 2.2},
			{"name": "Upheaval", "damage": 21.0, "hits": [0.3], "duration": 0.7, "range": 3.1, "arc": 100.0,
				"stamina": 16.0, "poise": 34.0, "multi": false, "cut": Vector3(0.2, 1.0, 0.0), "lunge": 2.0},
			{"name": "Ruin", "damage": 30.0, "hits": [0.5], "duration": 1.0, "range": 3.3, "arc": 360.0,
				"stamina": 20.0, "poise": 60.0, "multi": false, "cut": Vector3(-1.0, 0.0, 0.0), "lunge": 2.5},
		],
		"special": {"name": "Earthsplitter", "desc": "Leap and slam the blade down. The ground splits forward in a line.",
			"damage": 44.0, "hits": [0.6], "duration": 1.15, "range": 3.4, "arc": 120.0,
			"fissure": {"speed": 16.0, "range": 8.0, "radius": 1.0, "damage": 0.6},
			"stamina": 28.0, "poise": 90.0, "multi": false, "cut": Vector3(0.0, -1.0, 0.0), "lunge": 3.0, "lunge_time": 0.5,
			"scale": "str"},
		"arts": [
			{"id": "iron_wake", "name": "Iron Wake", "charge": 0.8, "desc": "A wide sweeping cut that throws up a wave of dust.",
				"damage": 34.0, "hits": [0.32], "duration": 0.74, "range": 3.6, "arc": 220.0, "stamina": 14.0, "poise": 50.0,
				"multi": false, "cut": Vector3(-1.0, 0.0, 0.0), "lunge": 1.0},
			{"id": "bulwark_break", "name": "Bulwark Break", "charge": 1.4, "desc": "An overhead blow that cracks guards and the ground.",
				"damage": 55.0, "hits": [0.42], "duration": 0.9, "range": 3.2, "arc": 90.0, "stamina": 18.0, "poise": 90.0,
				"multi": false, "guard_break": true, "cut": Vector3(0.0, -1.0, 0.0), "lunge": 3.0},
			{"id": "tempest_reaver", "name": "Tempest Reaver", "charge": 2.0, "desc": "Spin twice with the blade out. Multi-hit.",
				"damage": 26.0, "hits": [0.3, 0.6], "duration": 1.0, "range": 3.6, "arc": 360.0, "stamina": 22.0, "poise": 40.0,
				"multi": true, "cut": Vector3(-1.0, 0.0, 0.0), "lunge": 1.0},
			{"id": "titans_fall", "name": "Titan's Fall", "charge": 2.8, "desc": "Leap high and crash down on everything around you.",
				"damage": 95.0, "hits": [0.65], "duration": 1.2, "range": 4.0, "arc": 360.0, "stamina": 24.0, "poise": 120.0,
				"multi": false, "cut": Vector3(0.0, -1.0, 0.0), "lunge": 4.0, "lunge_time": 0.55},
		],
	},
	"bow": {
		"name": "Bow", "scale": "dex", "item": "Hunting Bow", "stance": "bow", "ranged": true,
		"light": [
			{"name": "Quick Shot", "damage": 8.0, "hits": [0.16], "duration": 0.36, "range": 30.0, "arc": 0.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "cut": Vector3(0, 0, -1), "lunge": 0.0, "thrust": true,
				"proj": {"kind": "arrow", "speed": 40.0, "range": 32.0, "radius": 0.35}},
			{"name": "Quick Shot", "damage": 8.0, "hits": [0.16], "duration": 0.36, "range": 30.0, "arc": 0.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "cut": Vector3(0, 0, -1), "lunge": 0.0, "thrust": true,
				"proj": {"kind": "arrow", "speed": 40.0, "range": 32.0, "radius": 0.35}},
			{"name": "Snap Shot", "damage": 9.0, "hits": [0.14], "duration": 0.34, "range": 30.0, "arc": 0.0,
				"stamina": 6.0, "poise": 6.0, "multi": false, "cut": Vector3(0, 0, -1), "lunge": -1.5, "thrust": true,
				"proj": {"kind": "arrow", "speed": 42.0, "range": 32.0, "radius": 0.35}},
			{"name": "Twin Shot", "damage": 7.0, "hits": [0.14, 0.26], "duration": 0.44, "range": 30.0, "arc": 0.0,
				"stamina": 8.0, "poise": 6.0, "multi": true, "cut": Vector3(0, 0, -1), "lunge": 0.0, "thrust": true,
				"proj": {"kind": "arrow", "speed": 40.0, "range": 32.0, "radius": 0.35}},
			{"name": "Power Shot", "damage": 20.0, "hits": [0.42], "duration": 0.66, "range": 36.0, "arc": 0.0,
				"stamina": 12.0, "poise": 30.0, "multi": false, "cut": Vector3(0, 0, -1), "lunge": 0.0, "thrust": true,
				"proj": {"kind": "arrow_big", "speed": 52.0, "range": 40.0, "radius": 0.45, "pierce": true}},
		],
		"special": {"name": "Tri-Shot", "desc": "Three arrows in a fan. Each one crits more often.",
			"damage": 10.0, "hits": [0.34], "duration": 0.62, "range": 30.0, "arc": 0.0, "crit_bonus": 0.2,
			"stamina": 16.0, "poise": 10.0, "multi": false, "cut": Vector3(0, 0, -1), "lunge": 0.0, "thrust": true,
			"proj": {"kind": "arrow", "speed": 40.0, "range": 30.0, "radius": 0.35, "count": 3, "spread": 12.0},
			"scale": "dex"},
		"arts": [
			{"id": "piercing_arrow", "name": "Piercing Arrow", "charge": 0.7, "desc": "Drop to a knee and loose an arrow that passes through everything in a line.",
				"damage": 30.0, "hits": [0.32], "duration": 0.62, "range": 40.0, "arc": 0.0, "stamina": 10.0, "poise": 30.0,
				"multi": false, "thrust": true, "cut": Vector3(0, 0, -1), "lunge": 0.0,
				"proj": {"kind": "arrow_pierce", "speed": 56.0, "range": 42.0, "radius": 0.45, "pierce": true}},
			{"id": "arrow_rain", "name": "Arrow Rain", "charge": 1.3, "desc": "Shoot a volley skyward. Arrows rain down on the spot ahead. Multi-hit.",
				"damage": 9.0, "hits": [0.3], "duration": 0.66, "range": 10.0, "arc": 0.0, "stamina": 16.0, "poise": 6.0,
				"multi": true, "cut": Vector3(0, -1, 0), "lunge": 0.0,
				"rain": {"distance": 9.0, "radius": 3.4, "pulses": 5, "delay": 0.45, "interval": 0.22}},
			{"id": "backstep_shot", "name": "Backstep Shot", "charge": 1.8, "desc": "Flip backwards out of reach and fire a heavy arrow mid-air.",
				"damage": 38.0, "hits": [0.3], "duration": 0.62, "range": 32.0, "arc": 0.0, "stamina": 14.0, "poise": 40.0,
				"multi": false, "thrust": true, "cut": Vector3(0, 0, -1), "lunge": -11.0, "lunge_time": 0.3,
				"proj": {"kind": "arrow_big", "speed": 48.0, "range": 34.0, "radius": 0.45}},
			{"id": "sky_lance", "name": "Sky Lance", "charge": 2.6, "desc": "Draw to the limit and release a lance of light that pierces all.",
				"damage": 75.0, "hits": [0.62], "duration": 0.95, "range": 50.0, "arc": 0.0, "stamina": 20.0, "poise": 90.0,
				"multi": false, "thrust": true, "cut": Vector3(0, 0, -1), "lunge": 0.0,
				"proj": {"kind": "lance", "speed": 70.0, "range": 50.0, "radius": 0.7, "pierce": true}},
		],
	},
}

const WEAPON_ORDER := ["sword", "dagger", "greatsword", "bow"]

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
const TRAIT_ORDER := ["affinity_sword", "affinity_dagger", "affinity_greatsword", "affinity_bow", "jack",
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
}
const STAT_ORDER := ["str", "agi", "vit", "dex"]

## Mob kinds. Attacks hit 20 to 40% of a fair-level player's HP.
const MOBS := {
	"husk": {
		"name": "Ashen Husk", "hp": 170.0, "speed": 3.4, "scale": 1.05, "level": 2,
		"aggro": 14.0, "leash": 32.0, "poise": 30.0, "xp": 45, "respawn": 40.0,
		"palette": "husk",
		"attacks": {
			"slash": {
				"name": "Rending Slash", "damage": 30.0, "windup": 0.75, "hits": [0.0], "duration": 0.7,
				"range": 2.5, "arc": 100.0, "multi": false, "cut": Vector3(-1.0, -0.5, 0.0),
				"pose": "slash_rl", "weight": 3,
			},
			"flurry": {
				"name": "Ash Flurry", "damage": 11.0, "windup": 0.95, "hits": [0.0, 0.18, 0.36], "duration": 0.9,
				"range": 2.5, "arc": 100.0, "multi": true, "cut": Vector3(1.0, -0.2, 0.0),
				"pose": "flurry", "weight": 2,
			},
		},
	},
	"warden": {
		"name": "The Hollow Warden", "hp": 1500.0, "speed": 3.0, "scale": 2.1, "level": 8,
		"aggro": 26.0, "leash": 38.0, "poise": 140.0, "xp": 650, "respawn": 180.0,
		"palette": "warden", "boss": true,
		"attacks": {
			"cleave": {
				"name": "Gate Cleave", "damage": 40.0, "windup": 1.0, "hits": [0.0], "duration": 0.9,
				"range": 5.0, "arc": 150.0, "multi": false, "cut": Vector3(-1.0, -0.6, 0.0),
				"pose": "heavy", "weight": 3,
			},
			"combo": {
				"name": "Threefold Ruin", "damage": 18.0, "windup": 1.1, "hits": [0.0, 0.3, 0.6], "duration": 1.2,
				"range": 4.6, "arc": 130.0, "multi": true, "cut": Vector3(1.0, -0.4, 0.0),
				"pose": "flurry", "weight": 2,
			},
			"slam": {
				"name": "Keystone Slam", "damage": 48.0, "windup": 1.4, "hits": [0.0], "duration": 1.1,
				"range": 6.0, "arc": 360.0, "multi": false, "cut": Vector3(0.0, -1.0, 0.0),
				"pose": "overhead", "weight": 1, "aoe": true,
			},
		},
	},
}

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


## Attack keys: "l0".."l4" light combo, "sp" the R attack, "a0".."a3" Arts.
func attack_def(kind: String, key: String) -> Dictionary:
	var w := weapon(kind)
	if key == "sp":
		return w.special
	if key.length() == 2 and key[1].is_valid_int():
		var i := int(key[1])
		if key[0] == "l" and i < 5:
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
	_key("art_1", [KEY_1])
	_key("art_2", [KEY_2])
	_key("art_3", [KEY_3])
	_key("art_4", [KEY_4])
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
	_joy_button("art_1", JOY_BUTTON_DPAD_UP)
	_joy_button("art_2", JOY_BUTTON_DPAD_RIGHT)
	_joy_button("art_3", JOY_BUTTON_DPAD_DOWN)
	_joy_button("art_4", JOY_BUTTON_DPAD_LEFT)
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
const OUTFITS := ["Long Coat", "Tunic", "Light Armour", "Mage Robe"]
const BODY_TYPES := ["f", "m"]
const BODY_NAMES := ["Feminine", "Masculine"]
const SKIN_TONES := ["#ffe3d0", "#f7d2b8", "#e8b896", "#c99372", "#9c6b4e", "#6e4a36"]
const HAIR_SWATCHES := ["#2b2733", "#f0d28a", "#d9dfee", "#8e5bb8", "#c8473f", "#5a3a2a", "#3f6fb3", "#7ad0c2", "#f3a6c8", "#101012"]
const EYE_SWATCHES := ["#3f8ad9", "#c25a2e", "#5fbf72", "#9a66e6", "#d9a93a", "#d94a5b", "#5ad6e0", "#6b6b78"]
const CLOTH_SWATCHES := ["#283352", "#9e2833", "#38603f", "#e6e6ef", "#2a2a30", "#6a4a8c", "#c48a3a", "#3a7fa0"]

const LOOK_PRESETS := [
	{"name": "Swordsman", "body": "m", "height": 0.55, "build": 0.5, "head": 0.5, "eye_size": 0.5, "eye_shape": 1, "hair_style": 0,
		"hair_color": "#2b2733", "hair_color2": "#3f6fb3", "hair_gradient": false, "skin": "#ffe3d0",
		"eye_l": "#3f8ad9", "eye_r": "#3f8ad9", "outfit": 0, "outfit_color": "#283352", "trim_color": "#e6e6ef"},
	{"name": "Duelist", "body": "f", "height": 0.45, "build": 0.35, "head": 0.55, "eye_size": 0.7, "eye_shape": 0, "hair_style": 2,
		"hair_color": "#f0d28a", "hair_color2": "#f3a6c8", "hair_gradient": true, "skin": "#f7d2b8",
		"eye_l": "#c25a2e", "eye_r": "#c25a2e", "outfit": 1, "outfit_color": "#9e2833", "trim_color": "#e6e6ef"},
	{"name": "Ranger", "body": "m", "height": 0.6, "build": 0.55, "head": 0.45, "eye_size": 0.45, "eye_shape": 2, "hair_style": 5,
		"hair_color": "#d9dfee", "hair_color2": "#7ad0c2", "hair_gradient": true, "skin": "#e8b896",
		"eye_l": "#5fbf72", "eye_r": "#5fbf72", "outfit": 2, "outfit_color": "#38603f", "trim_color": "#c48a3a"},
	{"name": "Mystic", "body": "f", "height": 0.4, "build": 0.4, "head": 0.6, "eye_size": 0.8, "eye_shape": 0, "hair_style": 4,
		"hair_color": "#8e5bb8", "hair_color2": "#f3a6c8", "hair_gradient": true, "skin": "#ffe3d0",
		"eye_l": "#9a66e6", "eye_r": "#5ad6e0", "outfit": 0, "outfit_color": "#e6e6ef", "trim_color": "#6a4a8c"},
	{"name": "Vanguard", "body": "f", "height": 0.75, "build": 0.85, "head": 0.4, "eye_size": 0.35, "eye_shape": 1, "hair_style": 3,
		"hair_color": "#c8473f", "hair_color2": "#101012", "hair_gradient": false, "skin": "#c99372",
		"eye_l": "#d9a93a", "eye_r": "#d9a93a", "outfit": 2, "outfit_color": "#2a2a30", "trim_color": "#c48a3a"},
]


func default_look() -> Dictionary:
	return (LOOK_PRESETS[0] as Dictionary).duplicate()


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
		"outfit": rng.randi() % OUTFITS.size(), "outfit_color": CLOTH_SWATCHES[rng.randi() % CLOTH_SWATCHES.size()],
		"trim_color": CLOTH_SWATCHES[rng.randi() % CLOTH_SWATCHES.size()]}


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
	out.outfit = clampi(int(out.outfit), 0, OUTFITS.size() - 1)
	out.hair_gradient = bool(out.hair_gradient)
	for k in ["hair_color", "hair_color2", "skin", "eye_l", "eye_r", "outfit_color", "trim_color"]:
		var v := str(out[k])
		out[k] = v if Color.html_is_valid(v) else str(default_look()[k])
	for k in ["pants", "boots", "accent"]:
		if look.has(k) and Color.html_is_valid(str(look[k])):
			out[k] = str(look[k])
	return out


## Mobs reuse the body builder through a palette turned into a look.
func look_from_palette(key: String) -> Dictionary:
	var p: Dictionary = PALETTES[key]
	var l := default_look()
	l.skin = p.skin.to_html(false)
	l.hair_color = p.hair.to_html(false)
	l.outfit_color = p.coat.to_html(false)
	l.trim_color = p.trim.to_html(false)
	l.eye_l = p.eyes.to_html(false)
	l.eye_r = p.eyes.to_html(false)
	l.eye_shape = 1
	l.hair_style = 3
	l.build = 0.6
	l["pants"] = p.pants.to_html(false)
	l["boots"] = p.boots.to_html(false)
	l["accent"] = p.accent.to_html(false)
	return l
