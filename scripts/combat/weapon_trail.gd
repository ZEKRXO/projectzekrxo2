class_name WeaponTrail
extends MeshInstance3D
## A soft ribbon that follows the blade during swings, so attacks read as
## clean arcs instead of a stick waving around.

const MAX_AGE := 0.16

var model: Humanoid
var color := Color(0.85, 0.97, 1.0)
var _samples: Array = []      # [base, tip, age]
var _active := 0.0
var _im: ImmediateMesh


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_im = ImmediateMesh.new()
	mesh = _im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	material_override = m
	global_transform = Transform3D.IDENTITY


func start(duration: float) -> void:
	_active = duration


func _process(delta: float) -> void:
	global_transform = Transform3D.IDENTITY
	for s in _samples:
		s[2] += delta
	while _samples.size() > 0 and _samples[0][2] > MAX_AGE:
		_samples.pop_front()
	if _active > 0.0 and model and model.time_scale > 0.5:
		_active -= delta
		var pts := model.blade_points()
		if pts.size() == 2:
			_samples.append([pts[0], pts[1], 0.0])
	elif _active > 0.0:
		_active -= delta
	_im.clear_surfaces()
	if _samples.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s in _samples:
		var a := clampf(1.0 - s[2] / MAX_AGE, 0.0, 1.0)
		var c := Color(color.r, color.g, color.b, a * 0.55)
		_im.surface_set_color(Color(c.r, c.g, c.b, 0.0))
		_im.surface_add_vertex(s[0].lerp(s[1], 0.35))
		_im.surface_set_color(c)
		_im.surface_add_vertex(s[1])
	_im.surface_end()
