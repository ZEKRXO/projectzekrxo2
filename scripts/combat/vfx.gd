class_name Vfx
## Attack, Art and spell effects. A move lists effects at times on its
## timeline ("fx" in GameData.WEAPONS) and the player shows them as the move
## reaches them. Projectiles, rain, meteors and the ground fissure are started
## by the World when the server reports them.
## Starter moves stay modest: quick arcs, thin beams, small bursts.
##
## Positions in params are in the character's frame: x right, y up, -z ahead.

const ARC_CENTER := Vector3(0, 1.15, -0.1)

static var _ribbon_shader: Shader
static var _ring_shader: Shader
static var _soft_tex: Texture2D


static func play(fx_name: String, h: Node3D, params: Dictionary) -> void:
	if Net.dedicated or h == null or not h.is_inside_tree():
		return
	var key := str(params.get("color", ""))
	var col: Color = color_of(key) if key != "" or not h.has_method("fx_color") else h.fx_color(key)
	match fx_name:
		"arc":
			arc(h, params.get("from", Vector3(0.9, 0.8, 0)), params.get("to", Vector3(-0.9, -0.8, 0)),
				float(params.get("width", 1.0)), col, params.has("color"))
		"thrust":
			thrust(h, float(params.get("length", 1.5)), col, params.has("color"))
		"cross":
			cross(h, col)
		"crescent":
			crescent(h, col)
		"dust":
			dust(h, params.get("small", false))
		"streak":
			streak(h, float(params.get("length", 3.0)), col)
		"wind_ring":
			wind_ring(h, 0.9 if params.get("small", false) else (2.0 if params.get("big", false) else 1.4), col)
		"streak_up":
			streak_up(h, col)
		"star_impact":
			star_impact(h, col)
		"shadow":
			shadow(h)
		"fangs":
			fangs(h, col)
		"gather":
			gather(h, col, params.get("small", false))
		"pierce_ring":
			pierce_ring(h, col)
		"slam":
			slam(h, col, params.get("big", false))
		"dust_wave":
			dust_wave(h)
		"crack":
			crack(h, col)
		"muzzle":
			muzzle(h, col, params.get("big", false), params.get("up", false))
		"nova":
			nova(_root(h), h.global_position, float(params.get("radius", 5.5)), col)
		"heal":
			heal(h, col)


const COLORS := {"gold": Color(1.0, 0.8, 0.38), "violet": Color(0.72, 0.5, 1.0), "green": Color(0.45, 1.0, 0.6),
	"red": Color(1.0, 0.36, 0.3), "white": Color(0.88, 0.97, 1.0), "accent": Color(0.5, 0.92, 0.86),
	"ice": Color(0.6, 0.88, 1.0), "lightning": Color(0.7, 0.8, 1.0), "fire": Color(1.0, 0.55, 0.2)}


static func color_of(key: String) -> Color:
	return COLORS.get(key, COLORS["white"])


# ---------------------------------------------------------------- building blocks

static func _root(h: Node) -> Node:
	var scene := h.get_tree().current_scene
	return scene if scene else h.get_parent()


## Character frame without scale, and its scale.
static func _frame(h: Node3D) -> Transform3D:
	var t := h.global_transform
	return Transform3D(t.basis.orthonormalized(), t.origin)


static func _scale(h: Node3D) -> float:
	return h.global_transform.basis.x.length()


static func _ribbon_mat(color: Color, intensity: float, edge: float) -> ShaderMaterial:
	if _ribbon_shader == null:
		_ribbon_shader = load("res://shaders/vfx_ribbon.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _ribbon_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("head", 0.0)
	return m


## Strip mesh between two point lists (outer edge uv.y = 1, inner = 0).
static func _strip(outer: PackedVector3Array, inner: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := outer.size()
	for i in n - 1:
		var u0 := float(i) / float(n - 1)
		var u1 := float(i + 1) / float(n - 1)
		var quad := [[outer[i], Vector2(u0, 1)], [inner[i], Vector2(u0, 0)], [outer[i + 1], Vector2(u1, 1)],
			[inner[i], Vector2(u0, 0)], [inner[i + 1], Vector2(u1, 0)], [outer[i + 1], Vector2(u1, 1)]]
		for v in quad:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	return st.commit()


## Sweep a ribbon in, hold briefly, fade out, free.
static func _sweep(mi: MeshInstance3D, mat: ShaderMaterial, sweep: float, life: float, tail := 0.8) -> void:
	mat.set_shader_parameter("tail", tail)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("head", v), 0.0, 1.0, sweep)
	# Then the tail wipes forward while everything fades.
	tw.tween_method(func(v: float):
		mat.set_shader_parameter("head", 1.0 + tail * v * 0.8)
		mat.set_shader_parameter("fade", v * v), 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)


static func _add_mesh(parent: Node, mesh: Mesh, mat: Material, xf: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = xf
	return mi


## Crossed quads along -z (a beam that reads from every side), length 1.
static func _beam_mesh(width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in [Vector3(width * 0.5, 0, 0), Vector3(0, width * 0.5, 0)]:
		var pts := [[Vector3.ZERO - axis, Vector2(0, 0)], [Vector3.ZERO + axis, Vector2(0, 1)],
			[Vector3(0, 0, -1) + axis, Vector2(1, 1)], [Vector3(0, 0, -1) - axis, Vector2(1, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(pts[i][1])
			st.add_vertex(pts[i][0])
	return st.commit()


static func ring(parent: Node, xf: Transform3D, size: float, color: Color, life: float, width := 0.07, intensity := 2.0, fill := 0.12) -> MeshInstance3D:
	if _ring_shader == null:
		_ring_shader = load("res://shaders/vfx_ring.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _ring_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("fill", fill)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := _add_mesh(parent, q, m, xf)
	if life > 0.0:
		var tw := mi.create_tween()
		tw.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.0, 1.0, life)
		tw.tween_callback(mi.queue_free)
	return mi


## Flat on the ground at pos.
static func ground_ring(parent: Node, pos: Vector3, radius: float, color: Color, life: float, width := 0.06) -> MeshInstance3D:
	var xf := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), pos + Vector3(0, 0.05, 0))
	return ring(parent, xf, radius * 2.0, color, life, width, 1.6, 0.1)


static func _soft() -> Texture2D:
	if _soft_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		_soft_tex = t
	return _soft_tex


## Soft round puffs: dust (mixed) or light motes (additive).
static func puffs(parent: Node, pos: Vector3, color: Color, amount: int, speed: float, life: float, size: float,
		additive := false, spread_flat := true, gravity := Vector3(0, 0.6, 0)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.9
	p.direction = Vector3(0, 0.25, 0) if spread_flat else Vector3.UP
	p.spread = 90.0 if spread_flat else 35.0
	p.flatness = 0.7 if spread_flat else 0.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 1.2
	p.damping_max = speed * 1.8
	p.gravity = gravity
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.4))
	p.scale_amount_curve = curve
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = _soft()
	m.vertex_color_use_as_albedo = true
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, color.a))
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = grad
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	return p


# ---------------------------------------------------------------- melee effects

## Crescent slash arc in front of the body. strong = an Art (brighter, coloured).
static func arc(h: Node3D, from: Vector3, to: Vector3, width: float, color: Color, strong: bool) -> void:
	var s := _scale(h)
	var n := 22
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	var bulge := 0.75 + 0.25 * width
	var thick := (0.34 if strong else 0.22) * width
	for i in n:
		var t := float(i) / float(n - 1)
		var fwd := Vector3(0, 0, -bulge * sin(PI * t))
		var p := ARC_CENTER + from.lerp(to, t) + fwd
		var c := ARC_CENTER + fwd * 0.35
		var inward := (c - p).normalized() if (c - p).length() > 0.01 else Vector3.DOWN
		var w := thick * sin(PI * t) + 0.02
		outer.append(p * s)
		inner.append((p + inward * w) * s)
	var mat := _ribbon_mat(color, 2.8 if strong else 1.5, 1.0)
	var mi := _add_mesh(_root(h), _strip(outer, inner), mat, _frame(h))
	_sweep(mi, mat, 0.07, 0.24 if strong else 0.15)


## A thin beam straight ahead (stabs and lunges).
static func thrust(h: Node3D, length: float, color: Color, strong: bool) -> void:
	var s := _scale(h)
	var f := _frame(h)
	var start := f * (Vector3(0.12, 1.2, -0.4) * s)
	var xf := Transform3D(f.basis.scaled(Vector3(1, 1, length * s)), start)
	var mat := _ribbon_mat(color, 2.4 if strong else 1.3, 0.0)
	var mi := _add_mesh(_root(h), _beam_mesh(0.18 if strong else 0.1), mat, xf)
	_sweep(mi, mat, 0.06, 0.16, 0.6)
	if strong:
		ring(_root(h), Transform3D(f.basis, f * (Vector3(0.12, 1.2, -0.4 - length) * s)), 0.7, color, 0.25)


## Crossing Edge: the two cuts leave an X that flashes and fades.
static func cross(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	for d in [Vector2(1, 1), Vector2(-1, 1)]:
		var a := Vector3(0.75 * d.x, 0.75, 0) * s
		var b := Vector3(-0.75 * d.x, -0.75, 0) * s
		var mid := Vector3(0, 1.15, -1.0) * s
		var xf := Transform3D(f.basis, f * mid)
		var outer := PackedVector3Array()
		var inner := PackedVector3Array()
		var side := Vector3(d.y, d.x, 0).normalized() * 0.07 * s
		for i in 12:
			var t := float(i) / 11.0
			var p := a.lerp(b, t)
			outer.append(p + side)
			inner.append(p - side)
		var mat := _ribbon_mat(color, 3.0, 0.0)
		var mi := _add_mesh(_root(h), _strip(outer, inner), mat, xf)
		_sweep(mi, mat, 0.03, 0.32, 1.2)
	ring(_root(h), Transform3D(f.basis, f * (Vector3(0, 1.15, -1.0) * s)), 1.4, color, 0.3, 0.05)


## Rising Arc: a tall crescent that keeps climbing as it fades.
static func crescent(h: Node3D, color: Color) -> void:
	var s := _scale(h)
	var n := 20
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for i in n:
		var t := float(i) / float(n - 1)
		var ang := lerpf(-1.25, 1.25, t)
		var p := Vector3(0.1, cos(ang) * 0.2 + sin(ang) * 1.1, -0.7 - cos(ang) * 0.55)
		var w := 0.42 * sin(PI * t) + 0.02
		outer.append(p * s)
		inner.append((p + Vector3(0, -sin(ang) * 0.3, 0.9).normalized() * w) * s)
	var mat := _ribbon_mat(color, 2.6, 1.0)
	var f := _frame(h)
	var mi := _add_mesh(_root(h), _strip(outer, inner), mat, Transform3D(f.basis, f.origin + Vector3(0, 1.1 * s, 0)))
	_sweep(mi, mat, 0.08, 0.35)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", mi.global_position + Vector3(0, 1.4, 0) * s - f.basis.z * 0.6, 0.45) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## Dust kicked up at the feet.
static func dust(h: Node3D, small: bool) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var pos := f * (Vector3(0, 0.08, -0.3) * s)
	puffs(_root(h), pos, Color(0.72, 0.66, 0.56, 0.55), 6 if small else 12, 3.0 if small else 4.5, 0.55, 0.45 * s)
	if not small:
		ground_ring(_root(h), f.origin + -f.basis.z * 0.3 * s, 1.6 * s, Color(0.85, 0.8, 0.7), 0.35, 0.05)


## Speed lines left behind by a dash.
static func streak(h: Node3D, length: float, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 6:
		var off := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.3, 1.7), 0) * s
		# Beam points -z; aim it backwards from the body.
		var b := f.basis.rotated(f.basis.y.normalized(), PI)
		var xf := Transform3D(b.scaled(Vector3(1, 1, length * rng.randf_range(0.6, 1.0) * s)), f * off)
		var mat := _ribbon_mat(color, 1.4, 0.0)
		var mi := _add_mesh(_root(h), _beam_mesh(0.035), mat, xf)
		_sweep(mi, mat, 0.12, 0.25, 1.0)


## Spinning cuts whip up a ring of wind that follows the character.
static func wind_ring(h: Node3D, radius: float, color: Color) -> void:
	var s := _scale(h)
	var n := 32
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for i in n:
		var t := float(i) / float(n - 1)
		var ang := t * TAU * 0.85
		var dir := Vector3(sin(ang), 0, cos(ang))
		var y := 0.95 + 0.12 * sin(t * PI)
		outer.append((dir * radius + Vector3(0, y, 0)) * s)
		inner.append((dir * (radius - 0.42 * sin(PI * t) - 0.03) + Vector3(0, y + 0.1, 0)) * s)
	var mat := _ribbon_mat(color, 2.4, 1.0)
	var holder := Node3D.new()
	var parent := h.get_parent() if h.get_parent() is Node3D else _root(h)
	parent.add_child(holder)
	holder.global_position = h.global_position
	var mi := MeshInstance3D.new()
	mi.mesh = _strip(outer, inner)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	mat.set_shader_parameter("tail", 0.9)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(v: float): mat.set_shader_parameter("head", v), 0.0, 1.0, 0.14)
	tw.tween_property(mi, "rotation:y", -TAU * 0.6, 0.4)
	tw.tween_method(func(v: float):
		mat.set_shader_parameter("head", 1.0 + 0.9 * v * 0.8)
		mat.set_shader_parameter("fade", v * v), 0.0, 1.0, 0.24).set_delay(0.14)
	tw.chain().tween_callback(holder.queue_free)


## A thin pillar of light as the character springs upward.
static func streak_up(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var b := Basis(Vector3.RIGHT, PI * 0.5)    # beam -z -> up
	var xf := Transform3D(b.scaled(Vector3(1, 1, 3.2 * s)), f.origin + Vector3(0, 0.1, 0))
	var mat := _ribbon_mat(color, 1.8, 0.0)
	var mi := _add_mesh(_root(h), _beam_mesh(0.3 * s), mat, xf)
	_sweep(mi, mat, 0.12, 0.3, 1.0)
	puffs(_root(h), f.origin + Vector3(0, 0.1, 0), Color(0.75, 0.7, 0.6, 0.5), 8, 3.0, 0.5, 0.4 * s)


## Starfall: a bright burst and shockwave where the blade lands.
static func star_impact(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var hit := f * (Vector3(0, 0.05, -1.4) * s)
	ground_ring(_root(h), hit, 3.2 * s, color, 0.5, 0.05)
	ground_ring(_root(h), hit, 1.8 * s, Color.WHITE, 0.35, 0.08)
	Fx.ring(_root(h), hit + Vector3(0, 0.6, 0), "level")
	Fx.sparks(_root(h), hit + Vector3(0, 0.3, 0), color, 26, 7.0, 0.5, true)
	puffs(_root(h), hit, Color(0.75, 0.7, 0.6, 0.5), 12, 5.0, 0.6, 0.5 * s)


## Shade Cut: a smear of shadow left where the dash began.
static func shadow(h: Node3D) -> void:
	var f := _frame(h)
	var s := _scale(h)
	puffs(_root(h), f.origin + Vector3(0, 0.9, 0) * s, Color(0.16, 0.1, 0.24, 0.75), 16, 2.2, 0.6, 0.6 * s, false, true,
		Vector3(0, 0.4, 0))
	puffs(_root(h), f.origin + Vector3(0, 0.9, 0) * s, Color(0.55, 0.35, 0.9, 0.5), 10, 3.0, 0.4, 0.25 * s, true)


## Thousand Fangs: short slash marks flicker in front.
static func fangs(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 3:
		var ang := rng.randf_range(-1.2, 1.2)
		var c := Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.9, 1.5), -0.95) * s
		var d := Vector3(cos(ang), sin(ang), 0) * 0.45 * s
		var side := Vector3(-sin(ang), cos(ang), 0) * 0.04 * s
		var outer := PackedVector3Array()
		var inner := PackedVector3Array()
		for j in 8:
			var t := float(j) / 7.0
			var p := c - d + d * 2.0 * t + Vector3(0, 0, -0.12 * sin(PI * t)) * s
			outer.append(p + side)
			inner.append(p - side)
		var mat := _ribbon_mat(color, 2.4, 0.0)
		var mi := _add_mesh(_root(h), _strip(outer, inner), mat, f)
		_sweep(mi, mat, 0.04 + 0.02 * i, 0.12, 0.7)


## Motes of light drawn into the weapon hand (charging a big move).
static func gather(h: Node3D, color: Color, small: bool) -> void:
	var target: Node3D = null
	if h.has_method("fx_anchor"):
		target = h.fx_anchor()
	elif "palm_r" in h:
		target = h.palm_l if h.bow else h.palm_r
	if target == null:
		return
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.one_shot = true
	p.emitting = true
	p.amount = 12 if small else 22
	p.lifetime = 0.35
	p.explosiveness = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = 0.7 if small else 1.0
	p.gravity = Vector3.ZERO
	p.radial_accel_min = -14.0
	p.radial_accel_max = -10.0
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _soft()
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(color.r, color.g, color.b, 0.0))
	grad.set_color(1, Color(color.r * 1.5, color.g * 1.5, color.b * 1.5, 1.0))
	p.color_ramp = grad
	target.add_child(p)
	p.finished.connect(p.queue_free)


## Heartseeker: a ring bursts outward where the thrust lands.
static func pierce_ring(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var at := f * (Vector3(0.1, 1.2, -1.9) * s)
	ring(_root(h), Transform3D(f.basis, at), 1.3 * s, color, 0.3, 0.08, 2.6, 0.0)
	ring(_root(h), Transform3D(f.basis, at - f.basis.z * 0.4 * s), 0.8 * s, Color.WHITE, 0.22, 0.1, 2.0, 0.0)
	Fx.sparks(_root(h), at, color, 14, 5.0, 0.3)


## Ground slam: shockwave, dust and a few chunks of earth.
static func slam(h: Node3D, color: Color, big: bool) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var hit := f * (Vector3(0, 0.05, -1.2 if not big else 0.0) * s)
	var r := (4.6 if big else 3.0) * s
	ground_ring(_root(h), hit, r, color, 0.5, 0.05)
	ground_ring(_root(h), hit, r * 0.6, Color(0.95, 0.9, 0.8), 0.4, 0.06)
	puffs(_root(h), hit, Color(0.7, 0.64, 0.54, 0.6), 16 if big else 10, 6.0 if big else 4.5, 0.7, 0.6 * s)
	_rocks(_root(h), hit, 8 if big else 5, s)


static func _rocks(parent: Node, at: Vector3, count: int, s: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var mat := Mats.prop(Color(0.5, 0.45, 0.4), true, 0.01)
	for i in count:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		var sz := rng.randf_range(0.08, 0.18) * s
		b.size = Vector3(sz, sz * 0.8, sz * 1.1)
		mi.mesh = b
		mi.material_override = mat
		parent.add_child(mi)
		var ang := rng.randf() * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		mi.global_position = at + dir * 0.3 * s
		mi.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		var land := at + dir * rng.randf_range(0.8, 1.8) * s
		var peak := rng.randf_range(0.5, 1.1) * s
		var dur := rng.randf_range(0.45, 0.6)
		var start := mi.global_position
		var tw := mi.create_tween()
		tw.tween_method(func(k: float):
			if is_instance_valid(mi):
				mi.global_position = start.lerp(land, k) + Vector3(0, peak * 4.0 * k * (1.0 - k), 0)
				mi.rotation.x += 0.2, 0.0, 1.0, dur)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.4).set_delay(0.5)
		tw.tween_callback(mi.queue_free)


## Iron Wake: dust rolls out along the sweep, right to left.
static func dust_wave(h: Node3D) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var root := _root(h)
	for i in 6:
		var t := float(i) / 5.0
		var ang := lerpf(1.4, -1.4, t)
		var pos := f * (Vector3(sin(ang) * 2.2, 0.08, -cos(ang) * 2.2) * s)
		var tw := root.create_tween()
		tw.tween_interval(0.025 * i)
		tw.tween_callback(func(): puffs(root, pos, Color(0.72, 0.66, 0.56, 0.55), 5, 3.0, 0.6, 0.55 * s))
	ground_ring(root, f.origin, 4.6 * s, Color(0.95, 0.9, 0.8), 0.35, 0.03)


## Bulwark Break: the ground cracks where the blow lands.
static func crack(h: Node3D, color: Color) -> void:
	var f := _frame(h)
	var s := _scale(h)
	var hit := f * (Vector3(0, 0.04, -1.3) * s)
	var root := _root(h)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.12, 0.1, 0.09)
	dark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.global_position = hit
	for i in 7:
		var ang := float(i) / 7.0 * TAU + rng.randf_range(-0.3, 0.3)
		var len := rng.randf_range(0.6, 1.3) * s
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.05 * s, 0.01, len)
		mi.mesh = b
		mi.material_override = dark
		holder.add_child(mi)
		mi.rotation.y = ang
		mi.position = Vector3(sin(ang), 0, cos(ang)) * len * 0.5
	var tw := holder.create_tween()
	tw.tween_interval(0.9)
	tw.tween_method(func(a: float): dark.albedo_color.a = a, 1.0, 0.0, 0.6)
	tw.tween_callback(holder.queue_free)
	ground_ring(root, hit, 2.4 * s, color, 0.4, 0.06)
	puffs(root, hit, Color(0.7, 0.64, 0.54, 0.55), 10, 4.0, 0.6, 0.5 * s)


# ---------------------------------------------------------------- projectiles (World)

## Visual for a projectile flying along -z of its node.
static func projectile(kind: String, color: Color) -> Node3D:
	var root := Node3D.new()
	match kind:
		"arrow", "arrow_big", "arrow_pierce":
			var big := kind != "arrow"
			var shaft := Mats.toon(Color(0.62, 0.48, 0.32), true, 0.004)
			var a := MeshInstance3D.new()
			if Parts.has("w_arrow"):
				a.mesh = Parts.get_mesh("w_arrow")
				a.material_override = shaft
				a.rotation_degrees = Vector3(-90, 0, 0)
				a.position = Vector3(0, 0, 0.4)
				if big:
					a.scale = Vector3.ONE * 1.25
			else:
				a.mesh = Mats.cylinder(0.01, 0.01, 0.8)
				a.material_override = shaft
				a.rotation_degrees = Vector3(-90, 0, 0)
			root.add_child(a)
			var tm := _ribbon_mat(color if big else Color(0.9, 0.95, 1.0), 1.6 if big else 0.9, 0.0)
			tm.set_shader_parameter("head", 1.8)
			tm.set_shader_parameter("tail", 1.0)
			var trail := MeshInstance3D.new()
			trail.mesh = _beam_mesh(0.07 if big else 0.035)
			trail.material_override = tm
			trail.rotation_degrees = Vector3(0, 180, 0)
			trail.scale = Vector3(1, 1, 2.2 if big else 1.4)
			trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(trail)
			if kind == "arrow_pierce":
				var r := ring(root, Transform3D(), 0.5, color, 0.0, 0.12, 2.0, 0.0)
				r.position = Vector3(0, 0, -0.1)
		"lance":
			var m := _ribbon_mat(color, 3.0, 0.0)
			m.set_shader_parameter("head", 1.6)
			m.set_shader_parameter("tail", 1.4)
			var beam := MeshInstance3D.new()
			beam.mesh = _beam_mesh(0.28)
			beam.material_override = m
			beam.rotation_degrees = Vector3(0, 180, 0)
			beam.scale = Vector3(1, 1, 3.0)
			root.add_child(beam)
			var core := MeshInstance3D.new()
			core.mesh = _beam_mesh(0.1)
			core.material_override = _ribbon_mat(Color.WHITE, 3.0, 0.0)
			(core.material_override as ShaderMaterial).set_shader_parameter("head", 1.6)
			core.rotation_degrees = Vector3(0, 180, 0)
			core.scale = Vector3(1, 1, 1.6)
			root.add_child(core)
		"air_slash":
			var n := 16
			var outer := PackedVector3Array()
			var inner := PackedVector3Array()
			for i in n:
				var t := float(i) / float(n - 1)
				var ang := lerpf(-1.1, 1.1, t)
				var p := Vector3(sin(ang) * 0.75, 0, -cos(ang) * 0.3)
				outer.append(p)
				inner.append(p + Vector3(0, 0, 0.12 + 0.16 * sin(PI * t)))
			var m := _ribbon_mat(color, 2.6, 1.0)
			m.set_shader_parameter("head", 1.8)
			var mi := MeshInstance3D.new()
			mi.mesh = _strip(outer, inner)
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
		"bolt", "fireball":
			var fire := kind == "fireball"
			var core := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.22 if fire else 0.13
			sph.height = sph.radius * 2.0
			sph.radial_segments = 12
			sph.rings = 6
			core.mesh = sph
			var cm := StandardMaterial3D.new()
			cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cm.albedo_color = Color(1.0, 0.95, 0.85) if fire else color.lerp(Color.WHITE, 0.6)
			core.material_override = cm
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(core)
			var halo := ring(root, Transform3D(), 0.9 if fire else 0.55, color, 0.0, 0.5, 2.4, 0.5)
			(halo.material_override as ShaderMaterial).set_shader_parameter("billboard", 1.0)
			(halo.material_override as ShaderMaterial).set_shader_parameter("hold", 1.0)
			var tm := _ribbon_mat(color, 2.2, 0.0)
			tm.set_shader_parameter("head", 1.8)
			tm.set_shader_parameter("tail", 1.0)
			var tail := MeshInstance3D.new()
			tail.mesh = _beam_mesh(0.34 if fire else 0.16)
			tail.material_override = tm
			tail.rotation_degrees = Vector3(0, 180, 0)
			tail.scale = Vector3(1, 1, 1.6 if fire else 1.1)
			tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(tail)
			var embers := puffs(root, Vector3.ZERO, Color(color.r, color.g, color.b, 0.8), 24, 0.6, 0.35,
				0.18 if fire else 0.09, true, false, Vector3.ZERO)
			embers.one_shot = false
			embers.local_coords = false
			embers.explosiveness = 0.0
			embers.finished.disconnect(embers.queue_free)
		"fissure":
			pass    # the World leaves cracks and spikes along its path
	return root


## A spike of earth that pops up and sinks (fissure path).
static func spike(parent: Node, pos: Vector3, color: Color, s := 1.0) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = 0.22 * s
	c.height = 0.8 * s
	c.radial_segments = 5
	mi.mesh = c
	mi.material_override = Mats.prop(Color(0.48, 0.42, 0.37), true, 0.01)
	parent.add_child(mi)
	mi.global_position = pos + Vector3(0, -0.4 * s, 0)
	mi.rotation = Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(-0.25, 0.25))
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position:y", pos.y + 0.25 * s, 0.08).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.35)
	tw.tween_property(mi, "global_position:y", pos.y - 0.5 * s, 0.4).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	puffs(parent, pos, Color(0.7, 0.64, 0.54, 0.5), 3, 2.0, 0.5, 0.4 * s)
	ground_ring(parent, pos, 0.9 * s, color, 0.3, 0.08)


## Arrow Rain: a marker on the ground, then arrows streak down on each pulse.
static func rain(parent: Node, pos: Vector3, radius: float, pulses: int, delay: float, interval: float, color: Color) -> void:
	var marker := ground_ring(parent, pos, radius, color, 0.0, 0.03)
	var mm := marker.material_override as ShaderMaterial
	mm.set_shader_parameter("hold", 1.0)
	mm.set_shader_parameter("fill", 0.18)
	var total := delay + interval * pulses + 0.3
	var tw := marker.create_tween()
	tw.tween_method(func(v: float): mm.set_shader_parameter("intensity", v), 0.0, 1.4, 0.15)
	tw.tween_interval(total - 0.45)
	tw.tween_method(func(v: float): mm.set_shader_parameter("intensity", v), 1.4, 0.0, 0.3)
	tw.tween_callback(marker.queue_free)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var beam := _beam_mesh(0.05)
	for p in pulses:
		for i in 6:
			var a := rng.randf() * TAU
			var d := sqrt(rng.randf()) * radius
			var at := pos + Vector3(cos(a) * d, 0.05, sin(a) * d)
			var start_t := delay + interval * p + rng.randf_range(0.0, interval)
			var m := _ribbon_mat(color, 1.6, 0.0)
			m.set_shader_parameter("head", 1.8)
			var mi := MeshInstance3D.new()
			mi.mesh = beam
			mi.material_override = m
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			parent.add_child(mi)
			# Beam -z points down; it falls 6 m in 0.12 s.
			mi.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(1, 1, 1.4)), at + Vector3(0, 6.0, 0))
			var t2 := mi.create_tween()
			t2.tween_interval(start_t)
			t2.tween_callback(func(): mi.visible = true)
			t2.tween_property(mi, "global_position:y", at.y + 1.4, 0.12)
			t2.tween_callback(func(): Fx.sparks(parent, at, color, 4, 2.0, 0.2))
			t2.tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, 0.15)
			t2.tween_callback(mi.queue_free)


# ---------------------------------------------------------------- spells and shots

## A flash where a shot or spell leaves the weapon: ring and motes.
static func muzzle(h: Node3D, color: Color, big: bool, up: bool) -> void:
	var at: Vector3 = h.muzzle() if h.has_method("muzzle") else h.global_position + Vector3(0, 1.3, 0)
	var f := _frame(h)
	var dir := (Vector3.UP if up else -f.basis.z).normalized()
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.FORWARD)
	ring(_root(h), Transform3D(b, at + dir * 0.15), 0.9 if big else 0.55, color, 0.22, 0.1, 2.6, 0.0)
	if big:
		ring(_root(h), Transform3D(b, at + dir * 0.45), 0.6, Color.WHITE, 0.18, 0.12, 2.2, 0.0)
	puffs(_root(h), at, Color(color.r, color.g, color.b, 0.9), 8 if big else 5, 3.0, 0.3, 0.16, true, false, Vector3.ZERO)


## Frost Nova: a ring of ice races outward along the ground, shards pop up.
static func nova(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	ground_ring(parent, pos, radius, color, 0.45, 0.09)
	ground_ring(parent, pos, radius * 0.7, Color.WHITE, 0.35, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r * 0.9 + 0.1, color.g * 0.9 + 0.1, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = color * 0.6
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 14:
		var ang := float(i) / 14.0 * TAU + rng.randf_range(-0.15, 0.15)
		var d := rng.randf_range(0.55, 0.95) * radius
		var at := pos + Vector3(cos(ang) * d, 0.0, sin(ang) * d)
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = rng.randf_range(0.12, 0.22)
		c.height = rng.randf_range(0.6, 1.1)
		c.radial_segments = 4
		mi.mesh = c
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mi.global_position = at - Vector3(0, 0.6, 0)
		mi.rotation = Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))
		var tw := mi.create_tween()
		tw.tween_interval(d / radius * 0.16)
		tw.tween_property(mi, "global_position:y", at.y + 0.15, 0.08).set_ease(Tween.EASE_OUT)
		tw.tween_interval(0.5)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.35).set_ease(Tween.EASE_IN)
		tw.tween_callback(mi.queue_free)
	puffs(parent, pos + Vector3(0, 0.2, 0), Color(0.85, 0.95, 1.0, 0.6), 18, 7.0, 0.6, 0.5)


## Healing Light: motes rise around the caster inside a soft ring.
static func heal(h: Node3D, color: Color) -> void:
	heal_at(_root(h), h.global_position, color)


static func heal_at(parent: Node, pos: Vector3, color: Color) -> void:
	ground_ring(parent, pos, 1.3, color, 0.8, 0.05)
	puffs(parent, pos + Vector3(0, 0.3, 0), Color(color.r, color.g, color.b, 0.9), 16, 1.2, 1.1, 0.12, true, false,
		Vector3(0, 2.2, 0))


## Fireball and meteor blast: flash, fire ring, smoke and embers.
static func explosion(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	ground_ring(parent, pos, radius, color, 0.45, 0.1)
	var flash := ring(parent, Transform3D(Basis(), pos + Vector3(0, 0.6, 0)), radius * 1.1, Color(1.0, 0.85, 0.6), 0.25,
		0.5, 3.0, 0.6)
	(flash.material_override as ShaderMaterial).set_shader_parameter("billboard", 1.0)
	puffs(parent, pos + Vector3(0, 0.4, 0), Color(1.0, 0.55, 0.2, 0.9), 22, radius * 2.2, 0.45, 0.7, true, false,
		Vector3(0, 1.5, 0))
	puffs(parent, pos + Vector3(0, 0.5, 0), Color(0.3, 0.27, 0.26, 0.6), 14, radius * 1.4, 1.1, 1.1, false, false,
		Vector3(0, 1.2, 0))
	Fx.sparks(parent, pos + Vector3(0, 0.5, 0), Color(1.0, 0.7, 0.3), 24, 9.0, 0.6, true)


## Lightning between two points: a jagged bright line that flickers out.
static func lightning(parent: Node, a: Vector3, b: Vector3, color: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var pts := PackedVector3Array()
	var n := 10
	var dir := b - a
	var side := dir.cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	for i in n + 1:
		var t := float(i) / float(n)
		var jitter := Vector3.ZERO if i == 0 or i == n else (side * rng.randf_range(-0.35, 0.35) + up * rng.randf_range(-0.35, 0.35))
		pts.append(a.lerp(b, t) + jitter)
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r * 1.6, color.g * 1.6, color.b * 1.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D.IDENTITY
	for w in [0.09, 0.03]:
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var p: Vector3 = pts[i]
			im.surface_add_vertex(p - up * w)
			im.surface_add_vertex(p + up * w)
		im.surface_end()
		im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var p: Vector3 = pts[i]
			im.surface_add_vertex(p - side * w)
			im.surface_add_vertex(p + side * w)
		im.surface_end()
	var tw := mi.create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(func(): mi.visible = false)
	tw.tween_interval(0.04)
	tw.tween_callback(func(): mi.visible = true)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.2)
	tw.tween_callback(mi.queue_free)
	Fx.sparks(parent, b, color, 8, 4.0, 0.25)


## Meteor: a marker on the ground, then a burning star falls onto it.
static func meteor(parent: Node, pos: Vector3, radius: float, delay: float, color: Color) -> void:
	var marker := ground_ring(parent, pos, radius, color, 0.0, 0.04)
	var mm := marker.material_override as ShaderMaterial
	mm.set_shader_parameter("hold", 1.0)
	mm.set_shader_parameter("fill", 0.22)
	var tw := marker.create_tween()
	tw.tween_method(func(v: float): mm.set_shader_parameter("intensity", v), 0.0, 1.8, delay)
	tw.tween_callback(marker.queue_free)
	var star := projectile("fireball", color)
	star.scale = Vector3.ONE * 2.2
	star.visible = false
	parent.add_child(star)
	var from := pos + Vector3(-6.0, 18.0, -4.0)
	star.global_transform = Transform3D(Basis.looking_at((pos - from).normalized(), Vector3.UP), from)
	var t2 := star.create_tween()
	t2.tween_interval(maxf(delay - 0.35, 0.0))
	t2.tween_callback(func(): star.visible = true)
	t2.tween_property(star, "global_position", pos, 0.35).set_ease(Tween.EASE_IN)
	t2.tween_callback(func():
		explosion(parent, pos, radius, color)
		Sfx.play("explosion", pos, 4.0))
	t2.tween_callback(star.queue_free)


static func rocks_at(parent: Node, at: Vector3, count: int, s: float) -> void:
	_rocks(parent, at, count, s)


# ---------------------------------------------------------------- telegraphs
# Monster wind-ups draw where they will land: a disc, a ring with a safe
# centre, or a lane. They are decals, so they hug slopes and steps. The rim
# shows at once; the fill grows until the moment of impact, then flashes.

static var _danger_tex := {}


static func _danger(shape: String, inner := 0.0) -> Texture2D:
	var key := "%s%.2f" % [shape, inner]
	if _danger_tex.has(key):
		return _danger_tex[key]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (float(x) + 0.5) / float(n) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(n) * 2.0 - 1.0
			var a := 0.0
			match shape:
				"disc":
					var d := Vector2(u, v).length()
					a = (1.0 - smoothstep(0.9, 1.0, d)) * (0.55 + 0.45 * d * d)
				"rim":
					var d := Vector2(u, v).length()
					a = smoothstep(0.86, 0.93, d) * (1.0 - smoothstep(0.96, 1.0, d))
					if inner > 0.0:
						a = maxf(a, smoothstep(inner - 0.05, inner, d) * (1.0 - smoothstep(inner + 0.02, inner + 0.07, d)))
				"band":
					var d := Vector2(u, v).length()
					a = smoothstep(inner, inner + 0.04, d) * (1.0 - smoothstep(0.94, 1.0, d)) * (0.6 + 0.4 * d)
				"lane":
					var e := absf(u)
					a = (1.0 - smoothstep(0.86, 1.0, e)) * (0.55 + 0.45 * e * e)
				"lane_rim":
					var e := absf(u)
					a = smoothstep(0.82, 0.9, e) * (1.0 - smoothstep(0.95, 1.0, e))
					var tip := absf(v)
					a = maxf(a, smoothstep(0.93, 0.97, tip) * (1.0 - smoothstep(0.985, 1.0, tip)))
			var ca := clampf(a, 0.0, 1.0)
			img.set_pixel(x, y, Color(ca, ca, ca, ca))   # premultiplied: no glow outside the shape
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_danger_tex[key] = tex
	return tex


static func _decal(parent: Node, tex: Texture2D, color: Color, size: Vector3, xf: Transform3D, glow := 1.2) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	d.texture_emission = tex
	d.emission_energy = glow
	d.modulate = color
	d.size = size
	d.upper_fade = 0.4
	d.lower_fade = 0.4
	d.cull_mask = 1
	parent.add_child(d)
	d.global_transform = xf
	return d


static func _fade_out(d: Decal, delay: float, flash := true) -> void:
	var tw := d.create_tween()
	tw.tween_interval(delay)
	if flash:
		tw.tween_property(d, "emission_energy", 3.0, 0.05)
	tw.tween_property(d, "modulate:a", 0.0, 0.3)
	tw.tween_callback(d.queue_free)


## Filled disc of `radius` that fills in over `life` seconds.
static func danger_circle(parent: Node, pos: Vector3, radius: float, life: float, color: Color) -> void:
	var xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.2, 0))
	var c := Color(color.r, color.g, color.b, 0.85)
	var rim := _decal(parent, _danger("rim"), c, Vector3(radius * 2.0, 2.0, radius * 2.0), xf)
	var fill := _decal(parent, _danger("disc"), Color(color.r, color.g, color.b, 0.45), Vector3(0.2, 2.0, 0.2), xf, 0.8)
	var tw := fill.create_tween()
	tw.tween_property(fill, "size", Vector3(radius * 2.0, 2.0, radius * 2.0), maxf(life, 0.05)).set_ease(Tween.EASE_IN)
	_fade_out(rim, life)
	_fade_out(fill, life)


## Ring between inner and outer radius (the centre is safe).
static func danger_ring(parent: Node, pos: Vector3, inner: float, outer: float, life: float, color: Color) -> void:
	var xf := Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.2, 0))
	var k := clampf(inner / maxf(outer, 0.01), 0.0, 0.95)
	var size := Vector3(outer * 2.0, 2.4, outer * 2.0)
	var rim := _decal(parent, _danger("rim", snappedf(k, 0.05)), Color(color.r, color.g, color.b, 0.85), size, xf)
	var band := _decal(parent, _danger("band", snappedf(k, 0.05)), Color(color.r, color.g, color.b, 0.0), size, xf, 0.8)
	var tw := band.create_tween()
	tw.tween_property(band, "modulate:a", 0.5, maxf(life, 0.05)).set_ease(Tween.EASE_IN)
	_fade_out(rim, life)
	_fade_out(band, life)


## A lane from `from` along `dir`: where a charge will run.
static func danger_lane(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, life: float, color: Color) -> void:
	if dir.length() < 0.01:
		return
	var b := Basis.looking_at(dir, Vector3.UP)
	var xf := Transform3D(b, from + dir * length * 0.5 + Vector3(0, 0.2, 0))
	var rim := _decal(parent, _danger("lane_rim"), Color(color.r, color.g, color.b, 0.85), Vector3(width, 2.4, length), xf)
	var fill := _decal(parent, _danger("lane"), Color(color.r, color.g, color.b, 0.45), Vector3(width, 2.4, 0.1),
		Transform3D(b, from + Vector3(0, 0.2, 0)), 0.8)
	var tw := fill.create_tween()
	tw.tween_method(func(k: float):
		if is_instance_valid(fill):
			fill.size = Vector3(width, 2.4, maxf(length * k, 0.1))
			fill.global_position = from + dir * length * k * 0.5 + Vector3(0, 0.2, 0), 0.0, 1.0, maxf(life, 0.05))
	_fade_out(rim, life, false)
	_fade_out(fill, life, false)
