class_name WeaponTrail
extends MeshInstance3D
## A soft ribbon that follows the blade while a swing is live, so attacks read
## as clean arcs that match the animation exactly. Samples are smoothed with a
## Catmull-Rom spline so fast swings stay round instead of polygonal.

const MAX_AGE := 0.15
const SUBDIV := 4

var model                        # Avatar (anything with blade_points() and time_scale)
var emitting := false
var color := Color(0.9, 0.97, 1.0)
var strength := 0.5
var _samples: Array = []         # [base, tip, age]
var _im: ImmediateMesh
var _mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_im = ImmediateMesh.new()
	mesh = _im
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_override = _mat
	global_transform = Transform3D.IDENTITY


## Colour key from the move ("", accent, gold, violet, red, green) and whether
## it is a big move (brighter, wider).
func set_style(key: String, strong: bool) -> void:
	color = Vfx.color_of(key) if key != "" else Color(0.9, 0.97, 1.0)
	strength = 1.0 if strong or key != "" else 0.5


func _process(delta: float) -> void:
	global_transform = Transform3D.IDENTITY
	var ts: float = model.time_scale if model else 1.0
	for s in _samples:
		s[2] += delta * maxf(ts, 0.15)
	while _samples.size() > 0 and _samples[0][2] > MAX_AGE:
		_samples.pop_front()
	if emitting and model and ts > 0.5:
		var pts: Array = model.blade_points()
		if pts.size() == 2:
			_samples.append([pts[0], pts[1], 0.0])
	_im.clear_surfaces()
	if _samples.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n := _samples.size()
	for i in n - 1:
		var p0: Array = _samples[maxi(i - 1, 0)]
		var p1: Array = _samples[i]
		var p2: Array = _samples[i + 1]
		var p3: Array = _samples[mini(i + 2, n - 1)]
		var steps := SUBDIV if i < n - 2 else SUBDIV + 1
		for k in steps:
			var f := float(k) / float(SUBDIV)
			var base := _cr(p0[0], p1[0], p2[0], p3[0], f)
			var tip := _cr(p0[1], p1[1], p2[1], p3[1], f)
			var age := lerpf(p1[2], p2[2], f)
			var a := clampf(1.0 - age / MAX_AGE, 0.0, 1.0)
			a = a * a * (0.45 + 0.5 * strength)
			var inner := base.lerp(tip, 0.45 - 0.15 * strength)
			_im.surface_set_color(Color(color.r, color.g, color.b, 0.0))
			_im.surface_add_vertex(inner)
			_im.surface_set_color(Color(color.r * 1.4, color.g * 1.4, color.b * 1.4, a))
			_im.surface_add_vertex(tip)
	_im.surface_end()


static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
