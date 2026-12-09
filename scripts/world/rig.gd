class_name Rig
extends RefCounted
## Poses the Blender-made skeleton (assets/models/character_rig.glb).
##
## A pose is a Dictionary:
##   bone name -> Quaternion: rotation about the bone's joint, in the
##       character's own axes as they are at rest (x = pitch, y = turn,
##       z = roll), relative to its parent. Bones whose rest points down
##       (arms, legs) use the same axes, so arm_r x = 90 raises the arm forward.
##   "root" -> Vector3: hips offset.
##   "foot_r" / "foot_l" -> Vector3: ankle target for leg IK (skeleton space).
##   "toe_r" / "toe_l" -> float: foot pitch in degrees (+ = toes up).
##   "fk_legs" -> float: 1 = use thigh/shin/foot rotations instead of IK.
##   "lgrip" -> float: pull the left hand onto the weapon grip (two-handed).
##   "ikr" -> Vector3: right hand target in chest space, weight "ikr_w".

const ORDER := ["hips", "spine", "chest", "neck", "head", "arm_r", "fore_r", "hand_r", "arm_l", "fore_l", "hand_l",
	"thigh_r", "shin_r", "foot_r", "thigh_l", "shin_l", "foot_l"]
const UPPER := ["spine", "chest", "neck", "head", "arm_r", "fore_r", "hand_r", "arm_l", "fore_l", "hand_l"]
const THIGH := 0.44
const SHIN := 0.38
const UPPER_ARM := 0.27
const FOREARM := 0.2
const GRIP_FROM_PALM := Vector3(0, 0, 0.17)    # left hand sits below the right on a two-handed grip

var sk: Skeleton3D
var idx := {}
var parent := {}
var rest_local := {}
var rest_global := {}
var _a := {}
var _b := {}
var g := {}                  # posed global transforms, skeleton space
var weapon_grip: Transform3D  # set by the Humanoid: right palm frame -> grip frame


func setup(skeleton: Skeleton3D) -> void:
	sk = skeleton
	for n in ORDER:
		var i := sk.find_bone(n)
		idx[n] = i
		rest_local[n] = sk.get_bone_rest(i)
		rest_global[n] = sk.get_bone_global_rest(i)
		var p := sk.get_bone_parent(i)
		parent[n] = sk.get_bone_name(p) if p >= 0 else ""
	for n in ORDER:
		var cp: Basis = (rest_global[parent[n]] as Transform3D).basis if parent[n] != "" else Basis()
		_a[n] = cp.inverse()
		_b[n] = cp


## Palm frame of a hand in skeleton space, axes aligned with the character at rest.
func palm(side: String) -> Transform3D:
	var n := "hand_" + side
	var off := (rest_global[n] as Transform3D).affine_inverse() * Transform3D(Basis(), Vector3(0.25 if side == "r" else -0.25, 0.89, 0))
	return (g[n] as Transform3D) * off


func apply(pose: Dictionary) -> void:
	# Hips (root)
	var hq: Quaternion = pose.get("hips", Quaternion())
	var hips_rest: Transform3D = rest_local["hips"]
	g["hips"] = Transform3D(Basis(hq) * hips_rest.basis, hips_rest.origin + (pose.get("root", Vector3.ZERO) as Vector3))
	_put("hips", g["hips"])
	for n in ["spine", "chest", "neck", "head", "arm_r", "fore_r", "hand_r", "arm_l", "fore_l", "hand_l"]:
		_fk(n, pose.get(n, Quaternion()))
	# Right hand IK (bow draw): target in chest space.
	var ikr_w: float = pose.get("ikr_w", 0.0)
	if ikr_w > 0.01:
		var target: Vector3 = (g["chest"] as Transform3D) * (pose.get("ikr", Vector3(0.1, 0.3, -0.2)) as Vector3)
		var cur := (g["hand_r"] as Transform3D).origin
		_arm_ik("r", cur.lerp(target, ikr_w), Vector3(1.0, -0.2, 0.6), pose.get("hand_r", Quaternion()))
	# Left hand onto the weapon grip (two-handed weapons).
	var lgrip: float = pose.get("lgrip", 0.0)
	if lgrip > 0.01:
		var grip := palm("r") * weapon_grip
		var cur_l := (g["hand_l"] as Transform3D).origin
		# Aim the wrist so the palm lands on the grip point.
		var wrist_target := grip.origin + Vector3(0, 0.08, 0)
		_arm_ik("l", cur_l.lerp(wrist_target, lgrip), Vector3(-1.0, -0.6, 0.4), pose.get("hand_l", Quaternion()))
	# Legs
	if float(pose.get("fk_legs", 0.0)) > 0.5:
		for n in ["thigh_r", "shin_r", "foot_r", "thigh_l", "shin_l", "foot_l"]:
			_fk(n, pose.get(n.replace("foot", "footrot"), Quaternion()))
	else:
		for side in ["r", "l"]:
			var sx := 1.0 if side == "r" else -1.0
			var foot: Vector3 = pose.get("foot_" + side, Vector3(0.11 * sx, 0.1, 0.0))
			_leg_ik(side, foot, float(pose.get("toe_" + side, 0.0)))


func _put(n: String, local: Transform3D) -> void:
	var i: int = idx[n]
	sk.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
	sk.set_bone_pose_position(i, local.origin)


func _fk(n: String, q: Quaternion) -> void:
	var rl: Transform3D = rest_local[n]
	var local := Transform3D((_a[n] as Basis) * Basis(q) * (_b[n] as Basis) * rl.basis, rl.origin)
	g[n] = (g[parent[n]] as Transform3D) * local
	_put(n, local)


## Set a bone from a desired skeleton-space rotation (rest axes mapped by r).
func _aim(n: String, r: Basis) -> void:
	var rg: Transform3D = rest_global[n]
	var pg: Transform3D = g[parent[n]]
	var want := r * rg.basis
	var local := Transform3D(pg.basis.inverse() * want, (rest_local[n] as Transform3D).origin)
	g[n] = pg * local
	_put(n, local)


## Rotation that sends rest "down" to d and rest "forward" (-Z) toward f.
static func _frame(d: Vector3, f: Vector3) -> Basis:
	var fy := (f - d * f.dot(d))
	if fy.length() < 0.001:
		fy = Vector3(0, 0, -1) - d * d.z
	fy = fy.normalized()
	var y := -d
	var z := -fy
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


static func _knee(h: Vector3, a: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := a - h
	var dist := clampf(d.length(), 0.02, l1 + l2 - 0.002)
	var dn := d.normalized() if d.length() > 0.001 else Vector3.DOWN
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	var p := hint - dn * hint.dot(dn)
	if p.length() < 0.001:
		p = Vector3(0, 0, -1)
	p = p.normalized()
	return h + dn * l1 * cos_a + p * l1 * sin_a


func _leg_ik(side: String, ankle: Vector3, toe_deg: float) -> void:
	var hips: Transform3D = g["hips"]
	var hip_pos := hips * (rest_local["thigh_" + side] as Transform3D).origin
	var sx := 1.0 if side == "r" else -1.0
	var hint := hips.basis * Vector3(0.18 * sx, 0.0, -1.0)
	var knee := _knee(hip_pos, ankle, THIGH, SHIN, hint)
	var d1 := (knee - hip_pos).normalized()
	var d2 := (ankle - knee).normalized() if (ankle - knee).length() > 0.001 else d1
	_aim("thigh_" + side, _frame(d1, hint))
	_aim("shin_" + side, _frame(d2, hint))
	# Foot: level with the ground, pointing where the knee points.
	var fwd := Vector3(hint.x, 0, hint.z)
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, -1)
	var yaw := atan2(-fwd.x, -fwd.z)
	_aim("foot_" + side, Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(toe_deg)))


func _arm_ik(side: String, wrist: Vector3, pole: Vector3, hand_q: Quaternion) -> void:
	var chest: Transform3D = g["chest"]
	var shoulder := chest * (rest_local["arm_" + side] as Transform3D).origin
	var pole_w := chest.basis * pole
	var elbow := _knee(shoulder, wrist, UPPER_ARM, FOREARM, pole_w)
	var d1 := (elbow - shoulder).normalized()
	var d2 := (wrist - elbow).normalized() if (wrist - elbow).length() > 0.001 else d1
	var toward := wrist - shoulder
	var bend := toward - d1 * toward.dot(d1)
	var away := -(pole_w - d1 * pole_w.dot(d1))
	var f_up := bend + away.normalized() * 0.05
	_aim("arm_" + side, _frame(d1, f_up))
	_aim("fore_" + side, _frame(d2, -d1 + f_up.normalized() * 0.05))
	_fk("hand_" + side, hand_q)
