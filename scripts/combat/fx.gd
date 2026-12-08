class_name Fx
## Visual effects spawned on every peer when the server reports a combat event.

static var _trail_shader: Shader
static var _ring_shader: Shader


## The slash trail: a dotted glowing line across the hit character's body,
## along the path of the cut. Thrusts leave a short stab mark instead.
static func slash_trail(target: Node3D, world_point: Vector3, cut_dir: Vector3, strength: float, crit: bool, thrust: bool) -> void:
	if _trail_shader == null:
		_trail_shader = load("res://shaders/slash_trail.gdshader")
	var trail := SlashTrail.new()
	var mat := ShaderMaterial.new()
	mat.shader = _trail_shader
	mat.set_shader_parameter("crit", 1.0 if crit else 0.0)
	var q := QuadMesh.new()
	var length := lerpf(0.9, 1.7, clampf(strength, 0.0, 1.0))
	var width := lerpf(0.18, 0.34, clampf(strength, 0.0, 1.0))
	if thrust:
		length = 0.5
		width = 0.3
	q.size = Vector2(length, width)
	trail.mesh = q
	trail.material_override = mat
	trail.cut_dir = cut_dir.normalized() if cut_dir.length() > 0.01 else Vector3.RIGHT
	trail.mat = mat
	trail.local_offset = target.global_transform.affine_inverse() * world_point
	target.add_child(trail)


## Ring flash: parry (bright white ring), multi-hit warning (double red-violet
## ring), block spark (small grey), single-hit glint.
static func ring(parent: Node, pos: Vector3, kind: String) -> void:
	if _ring_shader == null:
		_ring_shader = load("res://shaders/ring_flash.gdshader")
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = _ring_shader
	var size := 1.6
	var life := 0.45
	match kind:
		"parry":
			mat.set_shader_parameter("color", Color(0.85, 0.97, 1.0))
			mat.set_shader_parameter("intensity", 3.0)
			size = 2.2
		"multi":
			mat.set_shader_parameter("color", Color(1.0, 0.25, 0.55))
			mat.set_shader_parameter("rings", 2.0)
			mat.set_shader_parameter("intensity", 2.5)
			size = 2.6
			life = 0.7
		"block":
			mat.set_shader_parameter("color", Color(0.7, 0.72, 0.76))
			mat.set_shader_parameter("intensity", 1.4)
			size = 0.8
			life = 0.25
		"glint":
			mat.set_shader_parameter("color", Color(1.0, 0.85, 0.6))
			mat.set_shader_parameter("intensity", 2.0)
			size = 1.0
			life = 0.35
		"level":
			mat.set_shader_parameter("color", Color(1.0, 0.82, 0.4))
			mat.set_shader_parameter("rings", 2.0)
			size = 3.0
			life = 0.9
	q.size = Vector2(size, size)
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)


## Little burst of sparks (blocked hits, Art release, death motes).
static func sparks(parent: Node, pos: Vector3, color: Color, amount := 14, speed := 4.0, life := 0.4, up := false) -> void:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.direction = Vector3.UP if up else Vector3.ZERO
	p.spread = 30.0 if up else 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 1.5, 0) if up else Vector3(0, -6, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = grad
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)


## Death: the character breaks into rising motes of light.
static func death_burst(parent: Node, pos: Vector3) -> void:
	sparks(parent, pos + Vector3(0, 0.4, 0), Color(0.8, 0.95, 1.0), 60, 2.5, 2.0, true)
	sparks(parent, pos + Vector3(0, 1.0, 0), Color(1.0, 1.0, 1.0), 40, 3.5, 1.6, true)
	ring(parent, pos + Vector3(0, 1.0, 0), "parry")
