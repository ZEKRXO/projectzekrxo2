class_name Entity
extends CharacterBody3D
## Shared base for players and mobs: HP, facing, guard state and the overhead
## name / HP bar / Brand marker.

var entity_name := ""
var level := 1
var hp := 100.0
var max_hp := 100.0
var dead := false
var facing := 0.0               # yaw in radians; the model faces -Z rotated by this
var net_pos := Vector3.ZERO     # replicated position; remote copies glide toward it
var guard := 0                  # GameData.Guard
var iframes := false
var brand := 0                  # GameData.Brand

# Server-only combat state
var opened_until := 0.0         # parried: takes counter bonus damage until then
var last_attacker_name := ""

var model = null                # the body: Avatar for people, Beast for monsters
var overhead: Node3D
var _name_label: Label3D
var _bar: MeshInstance3D
var _diamond: MeshInstance3D
var _overhead_height := 2.15


func is_player() -> bool:
	return false


func forward() -> Vector3:
	return Vector3(-sin(facing), 0, -cos(facing))


func chest_point() -> Vector3:
	return global_position + Vector3(0, 1.25 * scale_factor(), 0)


func scale_factor() -> float:
	return model.scale.x if model else 1.0


func now() -> float:
	return Time.get_ticks_msec() / 1000.0


func build_overhead(height: float, show_bar: bool) -> void:
	_overhead_height = height
	overhead = Node3D.new()
	overhead.name = "Overhead"
	overhead.position = Vector3(0, height, 0)
	add_child(overhead)
	_name_label = Label3D.new()
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font = GameData.font_bold
	_name_label.font_size = 40
	_name_label.pixel_size = 0.0045
	_name_label.outline_size = 10
	_name_label.outline_modulate = Color(0.05, 0.06, 0.1, 0.85)
	_name_label.no_depth_test = false
	_name_label.position = Vector3(0, 0.12, 0)
	overhead.add_child(_name_label)
	var shader: Shader = load("res://shaders/overhead.gdshader")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	if show_bar:
		_bar = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 0.09)
		_bar.mesh = q
		_bar.material_override = mat
		_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		overhead.add_child(_bar)
	_diamond = MeshInstance3D.new()
	var dq := QuadMesh.new()
	dq.size = Vector2(0.18, 0.18)
	_diamond.mesh = dq
	_diamond.material_override = mat
	_diamond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_diamond.position = Vector3(0, 0.36, 0)
	_diamond.set_instance_shader_parameter("mode", 1.0)
	overhead.add_child(_diamond)


func update_overhead(bar_color: Color, show_diamond: bool) -> void:
	if overhead == null:
		return
	overhead.visible = not dead
	_name_label.text = "%s  Lv %d" % [entity_name, level]
	if _bar:
		_bar.set_instance_shader_parameter("fill", clampf(hp / max(max_hp, 1.0), 0.0, 1.0))
		_bar.set_instance_shader_parameter("tint", bar_color)
	_diamond.visible = show_diamond
	if show_diamond:
		_diamond.set_instance_shader_parameter("tint", GameData.BRAND_COLORS[brand])
		_diamond.set_instance_shader_parameter("brand", float(brand))
		_name_label.modulate = GameData.BRAND_COLORS[brand]


## Hit-check helper used by the server: is `point` inside this attack's reach?
static func in_reach(origin: Vector3, fwd: Vector3, point: Vector3, reach: float, arc_deg: float, target_radius: float) -> bool:
	var d := point - origin
	if absf(d.y) > 2.5 + target_radius:
		return false
	d.y = 0
	var dist := d.length()
	if dist > reach + target_radius:
		return false
	if arc_deg >= 359.0 or dist < 0.4:
		return true
	var ang := rad_to_deg(fwd.angle_to(d.normalized()))
	# Allow a bit more angle for targets right next to you.
	return ang <= arc_deg * 0.5 + rad_to_deg(atan2(target_radius, max(dist, 0.1)))


func hit_radius() -> float:
	return 0.45 * scale_factor()
