class_name AvatarShape
extends SkeletonModifier3D
## Body sliders on top of the animation: "build" broadens or narrows the chest
## and shoulders, "head" scales the head. Uniform scales only, undone on the
## children, so nothing shears.

var build := 0.5
var head := 0.5
var _ids := {}


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var b := lerpf(0.94, 1.08, build)
	var h := lerpf(0.92, 1.1, head)
	var chest := _bone(sk, "spine_03")
	if chest >= 0:
		sk.set_bone_pose_scale(chest, Vector3.ONE * b)
		for c in ["neck_01", "clavicle_l", "clavicle_r"]:
			var i := _bone(sk, c)
			if i >= 0:
				sk.set_bone_pose_scale(i, Vector3.ONE / b)
	var hd := _bone(sk, "Head")
	if hd >= 0:
		sk.set_bone_pose_scale(hd, Vector3.ONE * h)
