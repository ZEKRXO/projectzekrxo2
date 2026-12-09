class_name Mats
## Small material factory so every scene part gets the same cel-shaded look.

static var _toon: Shader
static var _outline: Shader
static var _cache := {}


static func toon(color: Color, outline := true, outline_thickness := 0.012, emission := Color(0, 0, 0), rim := 0.25) -> ShaderMaterial:
	if _toon == null:
		_toon = load("res://shaders/toon.gdshader")
		_outline = load("res://shaders/outline.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _toon
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("emission", emission)
	m.set_shader_parameter("rim_strength", rim)
	# Shadows lean cool and slightly toward the base colour, like painted anime shading.
	var tint := Color(0.58, 0.6, 0.86).lerp(color, 0.25)
	m.set_shader_parameter("shade_tint", tint)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = _outline
		o.set_shader_parameter("thickness", outline_thickness)
		o.set_shader_parameter("outline_color", color.darkened(0.82))
		m.next_pass = o
	return m


## Shared material for static props in the world (one per colour) so the
## world batches well: physically lit like the rest of the world (the cel
## look is kept for characters and creatures). `outline` and `thickness`
## are ignored.
static func prop(color: Color, _outline := true, _thickness := 0.03, rough := 0.8) -> StandardMaterial3D:
	var key := "prop_%s_%.2f" % [color.to_html(), rough]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic_specular = 0.35
		_cache[key] = m
	return _cache[key]


static func mesh(m: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	return mi


static func sphere(r: float, segs := 16, rings := 10) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = segs
	s.rings = rings
	return s


static func capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 14
	c.rings = 6
	return c


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cylinder(top: float, bottom: float, h: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	return c


static func prism(size: Vector3) -> PrismMesh:
	var p := PrismMesh.new()
	p.size = size
	return p


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 8
	return t
