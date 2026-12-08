class_name AnimClips
## Hand-keyed animation clips for the rigged characters (see Anim for the
## format). Angles are degrees in the character's axes:
##   torso/spine/chest/head: x < 0 leans forward, y > 0 turns left.
##   arm_*: x raises the arm forward (90 level, 180 overhead), then y swings a
##       raised arm sideways (< 0 toward the right), z spreads it out.
##   fore_*: x bends the elbow. hand_*: x tilts the wrist; -90 lines the blade
##       up with the forearm.
##   foot_r / foot_l: ankle targets for leg IK (ankle height 0.1, -z forward).
## "fx" lists visual effects at clip times (Vfx.play names).

# Shared foot placements
const FR := Vector3(0.13, 0.1, -0.12)
const FL := Vector3(-0.13, 0.1, 0.13)
const LUNGE_R := Vector3(0.14, 0.1, -0.45)
const LUNGE_L := Vector3(-0.12, 0.1, 0.24)
const WIDE_R := Vector3(0.2, 0.1, -0.1)
const WIDE_L := Vector3(-0.19, 0.1, 0.18)
const TUCK_R := Vector3(0.12, 0.42, -0.12)
const TUCK_L := Vector3(-0.12, 0.3, 0.14)

## Weapon stances: carried pose when idle and running, guard, Art charge.
const STANCES := {
	"1h": {
		"idle": {"torso": Vector3(0, -8, 0), "head": Vector3(0, 8, 0), "arm_r": Vector3(12, 0, 10), "fore_r": Vector3(36, 0, 0),
			"hand_r": Vector3(-106, 0, -8), "arm_l": Vector3(6, 0, -9), "fore_l": Vector3(18, 0, 0), "root": Vector3(0, -0.025, 0)},
		"run": {"arm_r": Vector3(-24, 0, 14), "fore_r": Vector3(34, 0, 0), "hand_r": Vector3(-150, 0, 0)},
		"run_w": 0.75,
		"guard": {"torso": Vector3(0, -14, 0), "arm_r": Vector3(62, 32, -4), "fore_r": Vector3(42, 0, 0),
			"hand_r": Vector3(-12, 0, 78), "arm_l": Vector3(50, -18, -12), "fore_l": Vector3(70, 0, 0), "head": Vector3(0, 10, 0)},
		"charge": {"torso": Vector3(-8, -32, 0), "arm_r": Vector3(38, -72, 30), "fore_r": Vector3(28, 0, 0),
			"hand_r": Vector3(-84, 0, 0), "arm_l": Vector3(48, 22, -30), "fore_l": Vector3(40, 0, 0), "head": Vector3(0, 26, 0),
			"root": Vector3(0, -0.09, 0)},
	},
	"2h": {
		"idle": {"torso": Vector3(0, -6, 0), "head": Vector3(0, 6, 0), "arm_r": Vector3(30, 0, 16), "fore_r": Vector3(118, 0, 0),
			"hand_r": Vector3(4, 0, -14), "arm_l": Vector3(8, 0, -10), "fore_l": Vector3(22, 0, 0), "root": Vector3(0, -0.03, 0)},
		"run": {"arm_r": Vector3(34, 0, 18), "fore_r": Vector3(116, 0, 0), "hand_r": Vector3(4, 0, -14)},
		"run_w": 1.0,
		"guard": {"torso": Vector3(0, -10, 0), "arm_r": Vector3(44, 22, 0), "fore_r": Vector3(72, 0, 0), "hand_r": Vector3(-26, 0, 6),
			"lgrip": 1.0, "head": Vector3(0, 8, 0)},
		"charge": {"torso": Vector3(-10, -38, 0), "arm_r": Vector3(58, -62, 22), "fore_r": Vector3(58, 0, 0),
			"hand_r": Vector3(-44, 0, 0), "lgrip": 1.0, "head": Vector3(0, 30, 0), "root": Vector3(0, -0.12, 0)},
	},
	"bow": {
		"idle": {"torso": Vector3(0, -6, 0), "head": Vector3(0, 6, 0), "arm_l": Vector3(14, 0, -8), "fore_l": Vector3(24, 0, 0),
			"hand_l": Vector3(52, 0, 0), "arm_r": Vector3(6, 0, 8), "fore_r": Vector3(16, 0, 0), "root": Vector3(0, -0.02, 0)},
		"run": {"arm_l": Vector3(-10, 0, -10), "fore_l": Vector3(40, 0, 0), "hand_l": Vector3(60, 0, 0)},
		"run_w": 0.7,
		"guard": {"torso": Vector3(0, -20, 0), "arm_l": Vector3(70, 25, -6), "fore_l": Vector3(55, 0, 0), "hand_l": Vector3(-30, 0, 80),
			"arm_r": Vector3(40, 15, 0), "fore_r": Vector3(80, 0, 0)},
		"charge": {"torso": Vector3(-4, -68, 0), "head": Vector3(0, 62, 0), "arm_l": Vector3(94, 70, 0), "fore_l": Vector3(4, 0, 0),
			"hand_l": Vector3(0, 0, 0), "ikr": Vector3(-0.07, 0.33, 0.05), "ikr_w": 1.0, "root": Vector3(0, -0.06, 0)},
	},
}

## Bow aim base (left arm out, body side-on, head toward the target).
const AIM := {"torso": Vector3(-2, -70, 0), "head": Vector3(0, 64, 0), "arm_l": Vector3(94, 72, 0), "fore_l": Vector3(4, 0, 0),
	"hand_l": Vector3(0, 0, 0), "ikr_w": 1.0, "foot_r": Vector3(0.16, 0.1, 0.14), "foot_l": Vector3(-0.08, 0.1, -0.18),
	"root": Vector3(0, -0.06, 0)}
const NOCK := Vector3(-0.44, 0.3, -0.12)
const DRAWN := Vector3(-0.07, 0.33, 0.05)
const LOOSE := Vector3(0.06, 0.37, 0.16)

const MOB_ALIAS := {"mob_slash": "sword_l0", "mob_flurry": "dagger_sp", "mob_cleave": "greatsword_l2",
	"mob_combo": "mob_combo", "mob_slam": "mob_slam",
	# phase 1 pose names
	"slash_rl": "sword_l0", "flurry": "dagger_sp", "heavy": "greatsword_l2", "overhead": "mob_slam"}


static func _aim(extra: Dictionary) -> Dictionary:
	var d := AIM.duplicate()
	d.merge(extra, true)
	return d


static var _raw := {}


static func get_raw(clip_name: String) -> Dictionary:
	if _raw.is_empty():
		_raw = _build()
	if _raw.has(clip_name):
		return _raw[clip_name]
	if MOB_ALIAS.has(clip_name) and _raw.has(MOB_ALIAS[clip_name]):
		return _raw[MOB_ALIAS[clip_name]]
	return {}


static func _build() -> Dictionary:
	var c := {}
	# ------------------------------------------------------------ general
	c["stagger"] = {"len": 0.45, "keys": [
		[0.0, {}],
		[0.07, {"torso": Vector3(20, 12, -6), "head": Vector3(16, 0, 0), "arm_r": Vector3(-12, 0, 38), "fore_r": Vector3(30, 0, 0),
			"arm_l": Vector3(-14, 0, -40), "fore_l": Vector3(30, 0, 0), "root": Vector3(0, -0.06, 0.1),
			"foot_l": Vector3(-0.13, 0.1, 0.22)}, "snap"],
		[0.45, {"_base": true}]]}
	c["dodge"] = {"len": 0.38, "keys": [
		[0.0, {"fk_legs": 1.0}],
		[0.07, {"hips": Vector3(-80, 0, 0), "torso": Vector3(-55, 0, 0), "head": Vector3(-30, 0, 0), "root": Vector3(0, -0.24, -0.1),
			"thigh_r": Vector3(95, 0, 4), "shin_r": Vector3(-120, 0, 0), "thigh_l": Vector3(105, 0, -4), "shin_l": Vector3(-125, 0, 0),
			"arm_r": Vector3(60, 0, 20), "fore_r": Vector3(90, 0, 0), "arm_l": Vector3(60, 0, -20), "fore_l": Vector3(90, 0, 0), "fk_legs": 1.0}, "in"],
		[0.15, {"hips": Vector3(-180, 0, 0), "root": Vector3(0, -0.3, -0.2)}, "lin"],
		[0.23, {"hips": Vector3(-270, 0, 0), "root": Vector3(0, -0.3, -0.25)}, "lin"],
		[0.31, {"hips": Vector3(-350, 0, 0), "root": Vector3(0, -0.16, -0.2), "thigh_r": Vector3(60, 0, 4), "shin_r": Vector3(-80, 0, 0),
			"thigh_l": Vector3(40, 0, -4), "shin_l": Vector3(-60, 0, 0)}, "lin"],
		[0.38, {"_base": true, "fk_legs": 0.0}]]}
	c["backstep"] = {"len": 0.38, "keys": [
		[0.0, {}],
		[0.08, {"torso": Vector3(10, 0, 0), "root": Vector3(0, -0.06, 0.05), "foot_r": Vector3(0.12, 0.2, 0.05), "foot_l": Vector3(-0.12, 0.16, 0.1)}, "snap"],
		[0.26, {"torso": Vector3(4, 0, 0), "root": Vector3(0, -0.1, 0), "foot_r": FR, "foot_l": FL}],
		[0.38, {"_base": true}]]}
	c["death"] = {"len": 1.0, "keys": [
		[0.0, {}],
		[0.25, {"torso": Vector3(18, 0, 8), "head": Vector3(25, 0, 0), "arm_r": Vector3(-5, 0, 20), "fore_r": Vector3(10, 0, 0),
			"hand_r": Vector3(-30, 0, 0), "arm_l": Vector3(-5, 0, -20), "root": Vector3(0, -0.28, 0.05)}, "in"],
		[1.0, {"torso": Vector3(32, 0, 10), "head": Vector3(30, 0, 0), "root": Vector3(0, -0.42, 0.06)}]]}
	for st in ["1h", "2h", "bow"]:
		c["parry_" + st] = _parry(st)

	# ------------------------------------------------------------ sword
	c["sword_l0"] = {"len": 0.48, "marks": [0.16], "fx": [[0.13, "arc", {"from": Vector3(0.9, 1.0, 0), "to": Vector3(-0.9, -0.8, 0)}]], "keys": [
		[0.0, {}],
		[0.09, {"torso": Vector3(4, -38, 0), "arm_r": Vector3(135, -55, 8), "fore_r": Vector3(55, 0, 0), "hand_r": Vector3(-55, 0, -20),
			"arm_l": Vector3(40, 10, -25), "fore_l": Vector3(50, 0, 0), "root": Vector3(0, -0.05, 0.02), "foot_r": FR, "foot_l": FL}, "in"],
		[0.16, {"torso": Vector3(-10, 32, 0), "arm_r": Vector3(60, 62, 0), "fore_r": Vector3(8, 0, 0), "hand_r": Vector3(-95, 0, -10),
			"arm_l": Vector3(10, 0, -35), "fore_l": Vector3(30, 0, 0), "root": Vector3(0, -0.09, -0.1),
			"foot_r": Vector3(0.14, 0.1, -0.28)}, "snap"],
		[0.27, {"torso": Vector3(-12, 38, 0), "arm_r": Vector3(48, 72, 0), "fore_r": Vector3(15, 0, 0), "hand_r": Vector3(-100, 0, -10)}],
		[0.48, {"_base": true}]]}
	c["sword_l1"] = {"len": 0.48, "marks": [0.15], "fx": [[0.12, "arc", {"from": Vector3(-0.9, -0.7, 0), "to": Vector3(0.9, 0.9, 0)}]], "keys": [
		[0.0, {}],
		[0.08, {"torso": Vector3(-6, 34, 0), "arm_r": Vector3(55, 68, 0), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-110, 0, 15),
			"arm_l": Vector3(20, 0, -30), "root": Vector3(0, -0.08, -0.04), "foot_r": Vector3(0.13, 0.1, -0.18), "foot_l": FL}, "in"],
		[0.15, {"torso": Vector3(6, -30, 0), "arm_r": Vector3(130, -55, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-85, 0, 10),
			"arm_l": Vector3(30, 0, -45), "root": Vector3(0, -0.03, -0.08)}, "snap"],
		[0.26, {"torso": Vector3(8, -36, 0), "arm_r": Vector3(142, -66, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-80, 0, 10)}],
		[0.48, {"_base": true}]]}
	c["sword_l2"] = {"len": 0.5, "marks": [0.17], "fx": [[0.15, "thrust", {"length": 1.6}]], "keys": [
		[0.0, {}],
		[0.1, {"torso": Vector3(2, -38, 0), "arm_r": Vector3(-15, -5, 22), "fore_r": Vector3(105, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(60, 25, -20), "fore_l": Vector3(40, 0, 0), "root": Vector3(0, -0.1, 0.08),
			"foot_r": Vector3(0.13, 0.1, -0.08), "foot_l": Vector3(-0.12, 0.1, 0.15)}, "in"],
		[0.17, {"torso": Vector3(-14, 18, 0), "arm_r": Vector3(88, 8, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(-20, 0, -30), "fore_l": Vector3(20, 0, 0), "root": Vector3(0, -0.13, -0.22), "foot_r": Vector3(0.14, 0.1, -0.5),
			"foot_l": Vector3(-0.12, 0.1, 0.22)}, "snap"],
		[0.3, {"arm_r": Vector3(90, 6, 0)}],
		[0.5, {"_base": true}]]}
	c["sword_l3"] = {"len": 0.5, "marks": [0.17], "fx": [[0.14, "arc", {"from": Vector3(0.2, -1.0, -0.3), "to": Vector3(-0.1, 1.2, 0.2)}]], "keys": [
		[0.0, {}],
		[0.1, {"torso": Vector3(-18, -20, 0), "arm_r": Vector3(25, 30, -5), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-150, 0, 0),
			"arm_l": Vector3(30, 0, -35), "root": Vector3(0, -0.16, 0), "foot_r": Vector3(0.14, 0.1, -0.2), "foot_l": FL}, "in"],
		[0.17, {"torso": Vector3(12, 10, 0), "arm_r": Vector3(178, -15, 10), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-80, 0, 0),
			"arm_l": Vector3(20, 0, -50), "root": Vector3(0, 0.0, -0.05), "toe_l": 10.0}, "snap"],
		[0.28, {"torso": Vector3(14, 12, 0), "arm_r": Vector3(190, -18, 10)}],
		[0.5, {"_base": true}]]}
	c["sword_l4"] = {"len": 0.72, "marks": [0.28], "fx": [[0.25, "arc", {"from": Vector3(0.1, 1.6, 0.2), "to": Vector3(0.0, -1.0, -0.4), "width": 1.3}],
			[0.29, "dust", {}]], "keys": [
		[0.0, {}],
		[0.16, {"torso": Vector3(16, -12, 0), "arm_r": Vector3(195, -10, 10), "fore_r": Vector3(35, 0, 0), "hand_r": Vector3(-55, 0, 0),
			"lgrip": 0.7, "root": Vector3(0, 0.02, 0.06), "foot_r": Vector3(0.13, 0.1, -0.05), "foot_l": FL}, "in"],
		[0.28, {"torso": Vector3(-30, 8, 0), "arm_r": Vector3(60, 10, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"root": Vector3(0, -0.16, -0.22), "foot_r": Vector3(0.14, 0.1, -0.55), "foot_l": Vector3(-0.12, 0.1, 0.25)}, "snap"],
		[0.42, {"torso": Vector3(-32, 8, 0), "arm_r": Vector3(48, 10, 0), "hand_r": Vector3(-95, 0, 0)}],
		[0.72, {"_base": true}]]}
	c["sword_sp"] = {"len": 0.85, "marks": [0.2, 0.42], "fx": [
			[0.17, "arc", {"from": Vector3(0.9, 1.1, 0), "to": Vector3(-0.9, -0.9, 0), "color": "gold"}],
			[0.39, "arc", {"from": Vector3(-0.9, 1.1, 0), "to": Vector3(0.9, -0.9, 0), "color": "gold"}],
			[0.43, "cross", {}]], "keys": [
		[0.0, {}],
		[0.1, {"torso": Vector3(4, -36, 0), "arm_r": Vector3(145, -55, 8), "fore_r": Vector3(50, 0, 0), "hand_r": Vector3(-55, 0, -20),
			"arm_l": Vector3(35, 10, -25), "root": Vector3(0, -0.05, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.2, {"torso": Vector3(-12, 30, 0), "arm_r": Vector3(55, 60, 0), "fore_r": Vector3(8, 0, 0), "hand_r": Vector3(-95, 0, 0),
			"root": Vector3(0, -0.1, -0.12), "foot_r": Vector3(0.14, 0.1, -0.3)}, "snap"],
		[0.31, {"torso": Vector3(2, 28, 0), "arm_r": Vector3(150, 55, 0), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-70, 0, 20)}],
		[0.42, {"torso": Vector3(-14, -32, 0), "arm_r": Vector3(55, -62, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, -5),
			"root": Vector3(0, -0.12, -0.2), "foot_r": Vector3(0.14, 0.1, -0.42)}, "snap"],
		[0.56, {"torso": Vector3(-15, -36, 0), "arm_r": Vector3(45, -70, 0)}],
		[0.85, {"_base": true}]]}
	c["sword_a0"] = {"len": 0.65, "marks": [0.2], "hop": 0.7, "hop_span": Vector2(0.16, 0.52),
		"fx": [[0.16, "crescent", {"vertical": true}], [0.2, "dust", {}]], "keys": [
		[0.0, {}],
		[0.12, {"root": Vector3(0, -0.22, 0), "torso": Vector3(-25, -15, 0), "arm_r": Vector3(15, 25, 30), "fore_r": Vector3(20, 0, 0),
			"hand_r": Vector3(-150, 0, 0), "arm_l": Vector3(30, 0, -40), "foot_r": Vector3(0.14, 0.1, -0.15), "foot_l": FL}, "in"],
		[0.2, {"root": Vector3(0, 0.02, -0.05), "torso": Vector3(15, 15, 0), "arm_r": Vector3(185, -20, 10), "fore_r": Vector3(0, 0, 0),
			"hand_r": Vector3(-85, 0, 0), "arm_l": Vector3(120, 0, -60), "foot_r": Vector3(0.12, 0.3, -0.1), "foot_l": Vector3(-0.12, 0.22, 0.1)}, "snap"],
		[0.36, {"torso": Vector3(18, 18, 0), "arm_r": Vector3(200, -25, 10)}],
		[0.65, {"_base": true}]]}
	c["sword_a1"] = {"len": 0.65, "marks": [0.24], "fx": [[0.08, "streak", {"length": 4.0}], [0.22, "thrust", {"length": 2.6, "color": "accent"}]], "keys": [
		[0.0, {}],
		[0.08, {"torso": Vector3(-20, -40, 0), "arm_r": Vector3(-20, 0, 22), "fore_r": Vector3(110, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(40, 30, -20), "root": Vector3(0, -0.18, 0.05), "foot_r": FR, "foot_l": Vector3(-0.12, 0.1, 0.25)}, "in"],
		[0.24, {"torso": Vector3(-25, 15, 0), "arm_r": Vector3(90, 5, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(-30, 0, -25), "root": Vector3(0, -0.2, -0.3), "foot_r": Vector3(0.14, 0.1, -0.6), "foot_l": Vector3(-0.12, 0.1, 0.3)}, "snap"],
		[0.42, {}],
		[0.65, {"_base": true}]]}
	c["sword_a2"] = {"len": 0.85, "marks": [0.18, 0.36, 0.54], "spin": -1080.0, "spin_span": Vector2(0.08, 0.68),
		"fx": [[0.15, "wind_ring", {}], [0.33, "wind_ring", {}], [0.51, "wind_ring", {}]], "keys": [
		[0.0, {}],
		[0.06, {"torso": Vector3(0, -40, 0), "arm_r": Vector3(90, -60, 0), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(80, 30, -50), "root": Vector3(0, -0.1, 0), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.15, {"torso": Vector3(-5, -10, 0), "arm_r": Vector3(88, -85, 0), "fore_r": Vector3(0, 0, 0), "arm_l": Vector3(75, 10, -70)}],
		[0.7, {}],
		[0.85, {"_base": true}]]}
	c["sword_a3"] = {"len": 1.05, "marks": [0.55], "hop": 1.4, "hop_span": Vector2(0.12, 0.55),
		"fx": [[0.14, "streak_up", {}], [0.5, "arc", {"from": Vector3(0, 2.0, 0.2), "to": Vector3(0, -0.8, -0.6), "width": 1.6, "color": "gold"}],
			[0.55, "star_impact", {}]], "keys": [
		[0.0, {}],
		[0.1, {"root": Vector3(0, -0.2, 0), "torso": Vector3(-20, 0, 0), "arm_r": Vector3(30, 0, 30), "fore_r": Vector3(40, 0, 0),
			"hand_r": Vector3(-120, 0, 0), "arm_l": Vector3(30, 0, -30), "foot_r": FR, "foot_l": FL}, "in"],
		[0.3, {"torso": Vector3(18, 0, 0), "arm_r": Vector3(200, 0, 8), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-60, 0, 0), "lgrip": 0.8,
			"arm_l": Vector3(190, 0, -8), "root": Vector3(0, 0.05, 0), "foot_r": TUCK_R, "foot_l": TUCK_L}],
		[0.55, {"torso": Vector3(-35, 0, 0), "arm_r": Vector3(55, 0, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"root": Vector3(0, -0.24, -0.2), "foot_r": Vector3(0.15, 0.1, -0.4), "foot_l": Vector3(-0.13, 0.1, 0.25)}, "snap"],
		[0.75, {}],
		[1.05, {"_base": true}]]}

	# ------------------------------------------------------------ dagger
	c["dagger_l0"] = {"len": 0.34, "marks": [0.1], "fx": [[0.08, "arc", {"from": Vector3(0.7, 0.4, 0), "to": Vector3(-0.7, 0.0, 0), "width": 0.6}]], "keys": [
		[0.0, {}],
		[0.05, {"torso": Vector3(0, -30, 0), "arm_r": Vector3(100, -60, 10), "fore_r": Vector3(60, 0, 0), "hand_r": Vector3(-70, 0, -30),
			"root": Vector3(0, -0.06, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"torso": Vector3(-8, 25, 0), "arm_r": Vector3(80, 55, 0), "fore_r": Vector3(25, 0, 0), "hand_r": Vector3(-90, 0, -20),
			"root": Vector3(0, -0.08, -0.08)}, "snap"],
		[0.18, {"torso": Vector3(-8, 28, 0), "arm_r": Vector3(75, 62, 0)}],
		[0.34, {"_base": true}]]}
	c["dagger_l1"] = {"len": 0.34, "marks": [0.1], "fx": [[0.08, "arc", {"from": Vector3(-0.7, 0.0, 0), "to": Vector3(0.7, 0.4, 0), "width": 0.6}]], "keys": [
		[0.0, {}],
		[0.05, {"torso": Vector3(-4, 28, 0), "arm_r": Vector3(75, 55, 0), "fore_r": Vector3(50, 0, 0), "hand_r": Vector3(-100, 0, 20),
			"root": Vector3(0, -0.07, -0.02), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"torso": Vector3(2, -28, 0), "arm_r": Vector3(100, -62, 0), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-85, 0, 20)}, "snap"],
		[0.18, {}],
		[0.34, {"_base": true}]]}
	c["dagger_l2"] = {"len": 0.34, "marks": [0.1], "fx": [[0.09, "thrust", {"length": 1.0}]], "keys": [
		[0.0, {}],
		[0.05, {"arm_r": Vector3(-5, 0, 20), "fore_r": Vector3(110, 0, 0), "hand_r": Vector3(-90, 0, 0), "torso": Vector3(0, -25, 0),
			"root": Vector3(0, -0.08, 0.05), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"arm_r": Vector3(85, 5, 0), "fore_r": Vector3(0, 0, 0), "torso": Vector3(-12, 12, 0), "root": Vector3(0, -0.1, -0.15),
			"foot_r": Vector3(0.13, 0.1, -0.35), "arm_l": Vector3(40, 20, -20), "fore_l": Vector3(70, 0, 0)}, "snap"],
		[0.2, {}],
		[0.34, {"_base": true}]]}
	c["dagger_l3"] = {"len": 0.38, "marks": [0.11], "fx": [[0.09, "arc", {"from": Vector3(0.2, -0.6, -0.3), "to": Vector3(0.0, 0.9, 0.1), "width": 0.6}]], "keys": [
		[0.0, {}],
		[0.06, {"root": Vector3(0, -0.12, 0), "torso": Vector3(-15, -20, 0), "arm_r": Vector3(30, 20, 20), "fore_r": Vector3(40, 0, 0),
			"hand_r": Vector3(-140, 0, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.11, {"arm_r": Vector3(150, -20, 0), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-80, 0, 0), "torso": Vector3(8, 15, 0),
			"root": Vector3(0, -0.03, -0.05)}, "snap"],
		[0.2, {}],
		[0.38, {"_base": true}]]}
	c["dagger_l4"] = {"len": 0.56, "marks": [0.17, 0.33], "spin": -360.0, "spin_span": Vector2(0.05, 0.42),
		"fx": [[0.15, "wind_ring", {"small": true}]], "keys": [
		[0.0, {}],
		[0.05, {"torso": Vector3(0, -30, 0), "arm_r": Vector3(90, -70, 0), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(80, 20, -60), "foot_r": FR, "foot_l": FL}, "in"],
		[0.17, {"arm_r": Vector3(85, -85, 0), "fore_r": Vector3(5, 0, 0)}, "snap"],
		[0.33, {"arm_r": Vector3(85, -80, 0)}],
		[0.56, {"_base": true}]]}
	c["dagger_sp"] = {"len": 0.7, "marks": [0.1, 0.22, 0.34], "fx": [
			[0.08, "arc", {"from": Vector3(0.8, 0.5, 0), "to": Vector3(-0.8, -0.1, 0), "width": 0.7, "color": "violet"}],
			[0.2, "arc", {"from": Vector3(-0.8, -0.1, 0), "to": Vector3(0.8, 0.5, 0), "width": 0.7, "color": "violet"}],
			[0.32, "arc", {"from": Vector3(0.0, 1.0, 0), "to": Vector3(0.0, -0.6, -0.3), "width": 0.7, "color": "violet"}]], "keys": [
		[0.0, {}],
		[0.04, {"torso": Vector3(0, -32, 0), "arm_r": Vector3(110, -60, 0), "fore_r": Vector3(50, 0, 0), "hand_r": Vector3(-70, 0, -25),
			"root": Vector3(0, -0.08, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"torso": Vector3(-6, 25, 0), "arm_r": Vector3(70, 60, 0), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-95, 0, -20),
			"root": Vector3(0, -0.1, -0.08), "foot_r": Vector3(0.13, 0.1, -0.25)}, "snap"],
		[0.16, {"torso": Vector3(0, 20, 0), "arm_r": Vector3(75, 55, 0), "fore_r": Vector3(50, 0, 0), "hand_r": Vector3(-100, 0, 25)}],
		[0.22, {"torso": Vector3(-4, -28, 0), "arm_r": Vector3(105, -62, 0), "fore_r": Vector3(15, 0, 0), "hand_r": Vector3(-85, 0, 20)}, "snap"],
		[0.28, {"arm_r": Vector3(150, -20, 0), "fore_r": Vector3(60, 0, 0), "hand_r": Vector3(-50, 0, 0), "torso": Vector3(6, -10, 0)}],
		[0.34, {"arm_r": Vector3(50, 5, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, 0), "torso": Vector3(-20, 5, 0),
			"root": Vector3(0, -0.14, -0.15), "foot_r": Vector3(0.14, 0.1, -0.4)}, "snap"],
		[0.48, {}],
		[0.7, {"_base": true}]]}
	c["dagger_a0"] = {"len": 0.5, "marks": [0.1, 0.2, 0.3], "fx": [[0.04, "streak", {"length": 3.0, "color": "green"}],
			[0.09, "thrust", {"length": 1.0, "color": "green"}], [0.19, "thrust", {"length": 1.0, "color": "green"}],
			[0.29, "thrust", {"length": 1.2, "color": "green"}]], "keys": [
		[0.0, {}],
		[0.04, {"arm_r": Vector3(-5, 0, 20), "fore_r": Vector3(110, 0, 0), "hand_r": Vector3(-90, 0, 0), "torso": Vector3(-15, -25, 0),
			"root": Vector3(0, -0.14, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"arm_r": Vector3(88, 0, 0), "fore_r": Vector3(0, 0, 0), "torso": Vector3(-20, 10, 0), "root": Vector3(0, -0.16, -0.2),
			"foot_r": Vector3(0.14, 0.1, -0.45)}, "snap"],
		[0.15, {"arm_r": Vector3(40, 0, 15), "fore_r": Vector3(70, 0, 0)}],
		[0.2, {"arm_r": Vector3(92, 8, 0), "fore_r": Vector3(0, 0, 0)}, "snap"],
		[0.25, {"arm_r": Vector3(40, 0, 15), "fore_r": Vector3(70, 0, 0)}],
		[0.3, {"arm_r": Vector3(95, -8, 0), "fore_r": Vector3(0, 0, 0)}, "snap"],
		[0.5, {"_base": true}]]}
	c["dagger_a1"] = {"len": 0.5, "marks": [0.16], "fx": [[0.04, "shadow", {}], [0.14, "arc", {"from": Vector3(1.0, 0.0, 0), "to": Vector3(-1.0, 0.0, 0), "width": 0.9, "color": "violet"}]], "keys": [
		[0.0, {}],
		[0.06, {"root": Vector3(0, -0.28, 0), "torso": Vector3(-35, -35, 0), "arm_r": Vector3(60, -70, 30), "fore_r": Vector3(40, 0, 0),
			"hand_r": Vector3(-80, 0, -20), "arm_l": Vector3(-30, 0, -40), "foot_r": FR, "foot_l": FL}, "in"],
		[0.16, {"torso": Vector3(-35, 35, 0), "arm_r": Vector3(70, 75, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, 0),
			"root": Vector3(0, -0.3, -0.2), "foot_r": Vector3(0.15, 0.1, -0.5), "foot_l": Vector3(-0.15, 0.1, 0.35)}, "snap"],
		[0.3, {}],
		[0.5, {"_base": true}]]}
	c["dagger_a2"] = {"len": 0.65, "marks": [0.1, 0.18, 0.26, 0.34, 0.42], "fx": [[0.08, "fangs", {}], [0.24, "fangs", {}], [0.4, "fangs", {}]], "keys": [
		[0.0, {}],
		[0.04, {"torso": Vector3(0, -25, 0), "arm_r": Vector3(110, -55, 0), "fore_r": Vector3(50, 0, 0), "hand_r": Vector3(-70, 0, -20),
			"arm_l": Vector3(100, 40, 0), "fore_l": Vector3(50, 0, 0), "foot_r": FR, "foot_l": FL}, "in"],
		[0.1, {"torso": Vector3(0, 20, 0), "arm_r": Vector3(70, 55, 0), "fore_r": Vector3(15, 0, 0), "hand_r": Vector3(-95, 0, 0)}, "snap"],
		[0.18, {"torso": Vector3(0, -20, 0), "arm_r": Vector3(110, -50, 0), "fore_r": Vector3(40, 0, 0), "arm_l": Vector3(70, -50, 0),
			"fore_l": Vector3(15, 0, 0)}, "snap"],
		[0.26, {"torso": Vector3(0, 22, 0), "arm_r": Vector3(65, 60, 0), "fore_r": Vector3(10, 0, 0), "arm_l": Vector3(100, 40, 0),
			"fore_l": Vector3(50, 0, 0)}, "snap"],
		[0.34, {"torso": Vector3(0, -22, 0), "arm_r": Vector3(120, -45, 0), "fore_r": Vector3(30, 0, 0), "arm_l": Vector3(70, -55, 0),
			"fore_l": Vector3(15, 0, 0)}, "snap"],
		[0.42, {"torso": Vector3(-15, 10, 0), "arm_r": Vector3(60, 10, 0), "fore_r": Vector3(0, 0, 0), "root": Vector3(0, -0.12, -0.1)}, "snap"],
		[0.65, {"_base": true}]]}
	c["dagger_a3"] = {"len": 0.75, "marks": [0.3], "fx": [[0.12, "gather", {}], [0.29, "thrust", {"length": 2.2, "color": "red"}], [0.31, "pierce_ring", {}]], "keys": [
		[0.0, {}],
		[0.18, {"torso": Vector3(5, -45, 0), "arm_r": Vector3(-20, 0, 25), "fore_r": Vector3(120, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(70, 30, -10), "fore_l": Vector3(30, 0, 0), "root": Vector3(0, -0.16, 0.08), "foot_r": Vector3(0.13, 0.1, -0.1),
			"foot_l": FL}, "in"],
		[0.3, {"torso": Vector3(-25, 15, 0), "arm_r": Vector3(92, 5, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"arm_l": Vector3(-30, 0, -30), "root": Vector3(0, -0.22, -0.35), "foot_r": Vector3(0.15, 0.1, -0.65),
			"foot_l": Vector3(-0.13, 0.1, 0.3)}, "snap"],
		[0.5, {}],
		[0.75, {"_base": true}]]}

	# ------------------------------------------------------------ greatsword (two hands)
	c["greatsword_l0"] = {"len": 0.8, "marks": [0.3], "fx": [[0.26, "arc", {"from": Vector3(1.3, 0.3, 0), "to": Vector3(-1.3, -0.1, 0), "width": 1.4}]], "keys": [
		[0.0, {}],
		[0.18, {"torso": Vector3(0, -55, 0), "arm_r": Vector3(95, -70, 15), "fore_r": Vector3(40, 0, 0), "hand_r": Vector3(-60, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, -0.08, 0.04), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.3, {"torso": Vector3(-10, 45, 0), "arm_r": Vector3(80, 70, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-90, 0, 0),
			"root": Vector3(0, -0.12, -0.12)}, "snap"],
		[0.45, {"torso": Vector3(-12, 55, 0), "arm_r": Vector3(75, 80, 0)}],
		[0.8, {"_base": true}]]}
	c["greatsword_l1"] = {"len": 0.8, "marks": [0.3], "fx": [[0.26, "arc", {"from": Vector3(-1.3, -0.1, 0), "to": Vector3(1.3, 0.3, 0), "width": 1.4}]], "keys": [
		[0.0, {}],
		[0.18, {"torso": Vector3(0, 50, 0), "arm_r": Vector3(80, 75, 0), "fore_r": Vector3(40, 0, 0), "hand_r": Vector3(-100, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, -0.1, 0), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.3, {"torso": Vector3(-8, -48, 0), "arm_r": Vector3(95, -70, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-85, 0, 0)}, "snap"],
		[0.45, {}],
		[0.8, {"_base": true}]]}
	c["greatsword_l2"] = {"len": 0.85, "marks": [0.34], "fx": [[0.3, "arc", {"from": Vector3(0.1, 1.8, 0.3), "to": Vector3(0.0, -0.9, -0.6), "width": 1.6}], [0.35, "dust", {}]], "keys": [
		[0.0, {}],
		[0.2, {"torso": Vector3(18, -10, 0), "arm_r": Vector3(200, -10, 10), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-50, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, 0.0, 0.05), "foot_r": FR, "foot_l": FL}, "in"],
		[0.34, {"torso": Vector3(-32, 5, 0), "arm_r": Vector3(50, 5, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, 0),
			"root": Vector3(0, -0.18, -0.2), "foot_r": Vector3(0.18, 0.1, -0.45), "foot_l": WIDE_L}, "snap"],
		[0.5, {}],
		[0.85, {"_base": true}]]}
	c["greatsword_l3"] = {"len": 0.85, "marks": [0.3], "fx": [[0.26, "arc", {"from": Vector3(0.3, -0.9, -0.4), "to": Vector3(-0.2, 1.8, 0.2), "width": 1.4}]], "keys": [
		[0.0, {}],
		[0.18, {"root": Vector3(0, -0.18, 0), "torso": Vector3(-25, 25, 0), "arm_r": Vector3(20, 40, 20), "fore_r": Vector3(20, 0, 0),
			"hand_r": Vector3(-150, 0, 0), "lgrip": 1.0, "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.3, {"torso": Vector3(14, -15, 0), "arm_r": Vector3(175, -25, 10), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-85, 0, 0),
			"root": Vector3(0, 0.0, -0.08)}, "snap"],
		[0.45, {}],
		[0.85, {"_base": true}]]}
	c["greatsword_l4"] = {"len": 1.1, "marks": [0.5], "spin": -360.0, "spin_span": Vector2(0.3, 0.62),
		"fx": [[0.42, "wind_ring", {"big": true}], [0.5, "dust", {}]], "keys": [
		[0.0, {}],
		[0.25, {"torso": Vector3(0, -70, 0), "arm_r": Vector3(90, -85, 20), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-70, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, -0.14, 0.06), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.5, {"torso": Vector3(-10, 30, 0), "arm_r": Vector3(85, 40, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-90, 0, 0)}, "snap"],
		[0.7, {}],
		[1.1, {"_base": true}]]}
	c["greatsword_sp"] = {"len": 1.25, "marks": [0.6], "hop": 1.0, "hop_span": Vector2(0.15, 0.58),
		"fx": [[0.55, "arc", {"from": Vector3(0, 2.0, 0.2), "to": Vector3(0, -0.9, -0.7), "width": 1.8, "color": "gold"}], [0.6, "slam", {}]], "keys": [
		[0.0, {}],
		[0.12, {"root": Vector3(0, -0.22, 0), "torso": Vector3(-20, 0, 0), "arm_r": Vector3(40, 0, 25), "fore_r": Vector3(60, 0, 0),
			"hand_r": Vector3(-90, 0, 0), "lgrip": 1.0, "foot_r": FR, "foot_l": FL}, "in"],
		[0.35, {"torso": Vector3(20, 0, 0), "arm_r": Vector3(210, 0, 8), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-50, 0, 0),
			"foot_r": TUCK_R, "foot_l": TUCK_L, "root": Vector3(0, 0.0, 0)}],
		[0.6, {"torso": Vector3(-40, 0, 0), "arm_r": Vector3(45, 0, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-100, 0, 0),
			"root": Vector3(0, -0.3, -0.25), "foot_r": Vector3(0.18, 0.1, -0.45), "foot_l": Vector3(-0.16, 0.1, 0.3)}, "snap"],
		[0.85, {}],
		[1.25, {"_base": true}]]}
	c["greatsword_a0"] = {"len": 0.85, "marks": [0.32], "fx": [[0.28, "arc", {"from": Vector3(1.6, 0.0, 0.3), "to": Vector3(-1.6, 0.0, 0.3), "width": 1.6, "color": "accent"}],
			[0.33, "dust_wave", {}]], "keys": [
		[0.0, {}],
		[0.18, {"torso": Vector3(-10, -70, 0), "arm_r": Vector3(70, -80, 25), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-80, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, -0.18, 0.05), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.32, {"torso": Vector3(-18, 60, 0), "arm_r": Vector3(60, 85, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, 0),
			"root": Vector3(0, -0.2, -0.1)}, "snap"],
		[0.5, {}],
		[0.85, {"_base": true}]]}
	c["greatsword_a1"] = {"len": 0.95, "marks": [0.42], "fx": [[0.36, "arc", {"from": Vector3(0, 2.0, 0.3), "to": Vector3(0, -0.9, -0.7), "width": 1.6, "color": "accent"}],
			[0.43, "crack", {}]], "keys": [
		[0.0, {}],
		[0.25, {"torso": Vector3(22, -5, 0), "arm_r": Vector3(215, -5, 8), "fore_r": Vector3(35, 0, 0), "hand_r": Vector3(-45, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, 0.03, 0.08), "foot_r": FR, "foot_l": FL}, "in"],
		[0.42, {"torso": Vector3(-38, 0, 0), "arm_r": Vector3(40, 0, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-100, 0, 0),
			"root": Vector3(0, -0.26, -0.25), "foot_r": Vector3(0.18, 0.1, -0.5), "foot_l": WIDE_L}, "snap"],
		[0.6, {}],
		[0.95, {"_base": true}]]}
	c["greatsword_a2"] = {"len": 1.05, "marks": [0.3, 0.6], "spin": -720.0, "spin_span": Vector2(0.1, 0.75),
		"fx": [[0.26, "wind_ring", {"big": true}], [0.56, "wind_ring", {"big": true}]], "keys": [
		[0.0, {}],
		[0.08, {"torso": Vector3(0, -50, 0), "arm_r": Vector3(90, -75, 15), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-80, 0, 0),
			"lgrip": 1.0, "root": Vector3(0, -0.12, 0), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.2, {"torso": Vector3(-5, -20, 0), "arm_r": Vector3(88, -88, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-90, 0, 0)}],
		[0.75, {}],
		[1.05, {"_base": true}]]}
	c["greatsword_a3"] = {"len": 1.25, "marks": [0.65], "hop": 2.0, "hop_span": Vector2(0.12, 0.62),
		"fx": [[0.14, "streak_up", {}], [0.65, "slam", {"big": true}]], "keys": [
		[0.0, {}],
		[0.12, {"root": Vector3(0, -0.26, 0), "torso": Vector3(-25, 0, 0), "arm_r": Vector3(30, 0, 30), "fore_r": Vector3(70, 0, 0),
			"hand_r": Vector3(-90, 0, 0), "lgrip": 1.0, "foot_r": FR, "foot_l": FL}, "in"],
		[0.38, {"torso": Vector3(15, 0, 0), "arm_r": Vector3(190, 0, 5), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-60, 0, 0),
			"foot_r": TUCK_R, "foot_l": TUCK_L, "root": Vector3(0, 0.0, 0)}],
		[0.65, {"torso": Vector3(-45, 0, 0), "arm_r": Vector3(35, 0, 0), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-110, 0, 0),
			"root": Vector3(0, -0.34, -0.15), "foot_r": Vector3(0.2, 0.1, -0.3), "foot_l": Vector3(-0.2, 0.1, 0.3)}, "snap"],
		[0.9, {}],
		[1.25, {"_base": true}]]}

	# ------------------------------------------------------------ bow
	c["bow_l0"] = _shot(0.42, 0.16, {})
	c["bow_l1"] = _shot(0.42, 0.16, {"torso": Vector3(-4, -66, 0)})
	c["bow_l2"] = _shot(0.4, 0.14, {"root": Vector3(0, -0.04, 0.12), "foot_r": Vector3(0.16, 0.1, 0.24), "foot_l": Vector3(-0.08, 0.1, -0.06)})
	c["bow_l3"] = {"len": 0.52, "marks": [0.14, 0.26], "keys": [
		[0.0, {}],
		[0.06, _aim({"ikr": NOCK})],
		[0.12, {"ikr": DRAWN}, "snap"],
		[0.15, {"ikr": LOOSE}, "snap"],
		[0.2, {"ikr": NOCK}],
		[0.24, {"ikr": DRAWN}, "snap"],
		[0.27, {"ikr": LOOSE}, "snap"],
		[0.52, {"_base": true}]]}
	c["bow_l4"] = {"len": 0.75, "marks": [0.42], "fx": [[0.2, "gather", {"small": true}]], "keys": [
		[0.0, {}],
		[0.1, _aim({"ikr": NOCK})],
		[0.38, {"ikr": DRAWN + Vector3(0.02, 0.0, 0.05), "torso": Vector3(4, -74, 0), "root": Vector3(0, -0.1, 0.03)}, "in"],
		[0.43, {"ikr": LOOSE + Vector3(0, 0, 0.06), "torso": Vector3(8, -70, 0)}, "snap"],
		[0.75, {"_base": true}]]}
	c["bow_sp"] = {"len": 0.7, "marks": [0.34], "keys": [
		[0.0, {}],
		[0.1, _aim({"ikr": NOCK, "hand_l": Vector3(0, 0, 70)})],
		[0.3, {"ikr": DRAWN}, "in"],
		[0.35, {"ikr": LOOSE}, "snap"],
		[0.7, {"_base": true}]]}
	c["bow_a0"] = {"len": 0.66, "marks": [0.32], "fx": [[0.1, "dust", {"small": true}]], "keys": [
		[0.0, {}],
		[0.12, _aim({"ikr": NOCK, "root": Vector3(0, -0.36, 0.05), "foot_l": Vector3(-0.1, 0.1, -0.3), "foot_r": Vector3(0.13, 0.1, 0.3),
			"toe_r": 40.0})],
		[0.3, {"ikr": DRAWN}, "in"],
		[0.34, {"ikr": LOOSE}, "snap"],
		[0.5, {}],
		[0.66, {"_base": true}]]}
	c["bow_a1"] = {"len": 0.7, "marks": [0.3], "keys": [
		[0.0, {}],
		[0.1, _aim({"ikr": NOCK, "torso": Vector3(18, -70, 0), "arm_l": Vector3(140, 72, 0), "head": Vector3(-30, 64, 0)})],
		[0.28, {"ikr": DRAWN + Vector3(0, -0.06, 0.04)}, "in"],
		[0.32, {"ikr": LOOSE}, "snap"],
		[0.7, {"_base": true}]]}
	c["bow_a2"] = {"len": 0.66, "marks": [0.3], "hop": 0.9, "hop_span": Vector2(0.06, 0.5), "fx": [[0.06, "dust", {"small": true}]], "keys": [
		[0.0, {"fk_legs": 1.0}],
		[0.08, {"hips": Vector3(40, 0, 0), "torso": Vector3(-20, -40, 0), "fk_legs": 1.0, "thigh_r": Vector3(80, 0, 0),
			"shin_r": Vector3(-110, 0, 0), "thigh_l": Vector3(60, 0, 0), "shin_l": Vector3(-90, 0, 0), "arm_l": Vector3(90, 50, 0),
			"ikr": NOCK, "ikr_w": 1.0, "head": Vector3(0, 40, 0)}],
		[0.22, {"hips": Vector3(150, 0, 0), "ikr": DRAWN}, "lin"],
		[0.31, {"hips": Vector3(240, 0, 0), "ikr": LOOSE}, "lin"],
		[0.46, {"hips": Vector3(355, 0, 0), "thigh_r": Vector3(30, 0, 0), "shin_r": Vector3(-40, 0, 0),
			"thigh_l": Vector3(20, 0, 0), "shin_l": Vector3(-30, 0, 0)}, "lin"],
		[0.66, {"_base": true, "fk_legs": 0.0}]]}
	c["bow_a3"] = {"len": 1.0, "marks": [0.62], "fx": [[0.15, "gather", {}], [0.62, "dust", {}]], "keys": [
		[0.0, {}],
		[0.12, _aim({"ikr": NOCK})],
		[0.58, {"ikr": DRAWN + Vector3(0.03, 0.0, 0.07), "torso": Vector3(6, -76, 0), "root": Vector3(0, -0.12, 0.05)}, "in"],
		[0.63, {"ikr": LOOSE + Vector3(0.02, 0, 0.1), "torso": Vector3(12, -66, 0), "root": Vector3(0, -0.08, 0.14)}, "snap"],
		[1.0, {"_base": true}]]}

	# ------------------------------------------------------------ mobs
	c["mob_combo"] = {"len": 1.2, "marks": [0.3, 0.6, 0.9], "keys": [
		[0.0, {}],
		[0.2, {"torso": Vector3(0, -45, 0), "arm_r": Vector3(110, -65, 10), "fore_r": Vector3(40, 0, 0), "hand_r": Vector3(-60, 0, 0),
			"foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.3, {"torso": Vector3(-8, 40, 0), "arm_r": Vector3(70, 65, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-90, 0, 0)}, "snap"],
		[0.6, {"torso": Vector3(-6, -40, 0), "arm_r": Vector3(100, -65, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-85, 0, 0)}, "snap"],
		[0.8, {"torso": Vector3(18, -5, 0), "arm_r": Vector3(200, -10, 10), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-50, 0, 0)}],
		[0.9, {"torso": Vector3(-30, 5, 0), "arm_r": Vector3(50, 5, 0), "fore_r": Vector3(5, 0, 0), "hand_r": Vector3(-95, 0, 0),
			"root": Vector3(0, -0.16, -0.15)}, "snap"],
		[1.2, {"_base": true}]]}
	c["mob_slam"] = {"len": 1.1, "marks": [0.5], "fx": [[0.5, "slam", {}]], "keys": [
		[0.0, {}],
		[0.35, {"torso": Vector3(22, 0, 0), "arm_r": Vector3(205, 0, 10), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(-50, 0, 0),
			"arm_l": Vector3(195, 0, -10), "fore_l": Vector3(30, 0, 0), "root": Vector3(0, 0.02, 0.06), "foot_r": WIDE_R, "foot_l": WIDE_L}, "in"],
		[0.5, {"torso": Vector3(-40, 0, 0), "arm_r": Vector3(40, 0, 10), "fore_r": Vector3(0, 0, 0), "hand_r": Vector3(-100, 0, 0),
			"arm_l": Vector3(40, 0, -10), "fore_l": Vector3(0, 0, 0), "root": Vector3(0, -0.3, -0.15)}, "snap"],
		[0.75, {}],
		[1.1, {"_base": true}]]}
	return c


static func _shot(length: float, mark: float, extra: Dictionary) -> Dictionary:
	var draw_at := mark - 0.03
	return {"len": length, "marks": [mark], "keys": [
		[0.0, {}],
		[draw_at * 0.5, _aim(extra.merged({"ikr": NOCK}, true))],
		[draw_at, {"ikr": DRAWN}, "snap"],
		[mark + 0.02, {"ikr": LOOSE}, "snap"],
		[length * 0.7, {}],
		[length, {"_base": true}]]}


static func _parry(stance: String) -> Dictionary:
	if stance == "2h":
		return {"len": 0.42, "keys": [[0.0, {}],
			[0.05, {"torso": Vector3(-6, -18, 0), "arm_r": Vector3(70, 25, 0), "fore_r": Vector3(55, 0, 0), "hand_r": Vector3(-20, 0, 30), "lgrip": 1.0}, "snap"],
			[0.16, {"torso": Vector3(-4, 14, 0), "arm_r": Vector3(100, -20, 0), "fore_r": Vector3(20, 0, 0), "hand_r": Vector3(-80, 0, 0)}],
			[0.42, {"_base": true}]]}
	if stance == "bow":
		return {"len": 0.4, "keys": [[0.0, {}],
			[0.05, {"torso": Vector3(-6, -25, 0), "arm_l": Vector3(85, 30, -10), "fore_l": Vector3(40, 0, 0), "hand_l": Vector3(-20, 0, 85)}, "snap"],
			[0.16, {"torso": Vector3(-4, 10, 0), "arm_l": Vector3(95, -10, 0), "fore_l": Vector3(10, 0, 0)}],
			[0.4, {"_base": true}]]}
	return {"len": 0.4, "keys": [[0.0, {}],
		[0.05, {"torso": Vector3(0, -20, 0), "arm_r": Vector3(85, 30, -10), "fore_r": Vector3(30, 0, 0), "hand_r": Vector3(10, 0, 85)}, "snap"],
		[0.16, {"torso": Vector3(-4, 10, 0), "arm_r": Vector3(105, -25, 0), "fore_r": Vector3(10, 0, 0), "hand_r": Vector3(-90, 0, 0)}],
		[0.4, {"_base": true}]]}
