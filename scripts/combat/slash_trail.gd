class_name SlashTrail
extends MeshInstance3D
## One slash trail. Sticks to the hit character, keeps the cut's direction and
## turns to face the camera so it always reads clearly. Holds about 0.3 s, then
## dissolves over about 0.7 s.

const LIFETIME := 1.0

var cut_dir := Vector3.RIGHT     # world-space direction of the cut
var mat: ShaderMaterial
var local_offset := Vector3.ZERO
var _t := 0.0


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	_orient()


func _process(delta: float) -> void:
	_t += delta
	if mat:
		mat.set_shader_parameter("progress", clampf(_t / LIFETIME, 0.0, 1.0))
	if _t >= LIFETIME:
		queue_free()
		return
	_orient()


func _orient() -> void:
	var parent := get_parent() as Node3D
	var pos := global_position
	if parent:
		pos = parent.global_transform * local_offset
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		global_position = pos
		return
	var to_cam := (cam.global_position - pos).normalized()
	var x := cut_dir - to_cam * cut_dir.dot(to_cam)
	if x.length() < 0.05:
		x = cam.global_transform.basis.x
	x = x.normalized()
	var z := to_cam
	var y := z.cross(x).normalized()
	global_transform = Transform3D(Basis(x, y, z), pos + to_cam * 0.15)
