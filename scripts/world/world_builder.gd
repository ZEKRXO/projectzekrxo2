class_name WorldBuilder
## Builds Floor 1 from Layout (where everything is) and Terrain (the ground):
## sky and light, the ground with its collision, the rocky underside of the
## floor and the cloud sea below it, the river, lake and waterfall, then
## hands over to Settlements (Hearthstead, the villages, bridges, ruins, the
## Spire Gate and the arena) and Wilds (forests, rocks, undergrowth).
##
## Repeated meshes are batched into one MultiMesh per mesh per 64 m chunk.
## Collision is built separately and from the same seeded placement, so the
## dedicated server builds exactly the same solid world without any visuals.

const SAFE_R := GameData.SAFE_ZONE_RADIUS
const ARENA := Vector3(262, 0, -222)          # Layout.ARENA, for the compass
const ARENA_R := Layout.ARENA_R
const CHUNK := 64.0
const OCC := 16.0

static var visual := true
static var rng := RandomNumberGenerator.new()    # placement: same on server and clients
static var vrng := RandomNumberGenerator.new()   # looks only (clients)
static var level: Node3D
## For the floor map: trees (x, z, crown radius), houses [centre, size, rot,
## roof colour], bridges [from, to].
static var map_trees := PackedVector3Array()
static var map_houses: Array = []
static var map_bridges: Array = []

static var _batches := {}        # Mesh -> {chunk: [[Transform3D, Color], ...]}
static var _opts := {}           # Mesh -> [visibility range, casts shadow]
static var _bodies := {}         # chunk -> StaticBody3D
static var _occ := {}            # cell -> [Vector3(x, z, radius)]: kept clear of trees
static var _mats := {}
static var _meshes := {}
static var _noise: NoiseTexture2D
static var _ripples: NoiseTexture2D


static func build(root: Node3D) -> void:
	var t0 := Time.get_ticks_msec()
	Terrain.ensure()
	visual = DisplayServer.get_name() != "headless"
	rng.seed = 20261209
	vrng.seed = 77
	_batches.clear()
	_opts.clear()
	_bodies.clear()
	_occ.clear()
	map_trees.clear()
	map_houses.clear()
	map_bridges.clear()
	level = Node3D.new()
	level.name = "Level"
	root.add_child(level)
	_environment()
	_ground()
	Settlements.build()
	Wilds.build()
	if visual:
		_water()
		_sky_dressing()
		_flush()
		_grass()
	print("[Floor] world built in %d ms" % (Time.get_ticks_msec() - t0))


# ------------------------------------------------------------ shared helpers

static func noise_tex() -> NoiseTexture2D:
	if _noise == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.01
		noise.fractal_octaves = 4
		_noise = NoiseTexture2D.new()
		_noise.noise = noise
		_noise.seamless = true
		_noise.width = 512
		_noise.height = 512
	return _noise


## Stone, brick or wood from the village kit's textures, projected in world
## space (1 / uv metres per tile) so plain shapes get evenly sized bricks.
static func stone(tex := "T_Brick_BaseColor", tint := Color.WHITE, uv := 0.45, emission := Color.BLACK) -> ShaderMaterial:
	var key := "%s#%s#%.3f#%s" % [tex, tint.to_html(), uv, emission.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/kit.gdshader")
	var path := "res://assets/village/%s.png" % tex
	if not ResourceLoader.exists(path):
		path = "res://assets/nature/%s.png" % tex
	m.set_shader_parameter("tex", load(path))
	m.set_shader_parameter("world_uv", uv)
	m.set_shader_parameter("albedo", tint)
	m.set_shader_parameter("emission", emission)
	_mats[key] = m
	return m


## Glowing, unlit-looking accent (runes, crystals, lamp glass).
static func glow(col: Color, energy := 1.5) -> ShaderMaterial:
	var key := "glow#%s#%.2f" % [col.to_html(), energy]
	if not _mats.has(key):
		_mats[key] = Mats.toon(col, false, 0.0, col * energy, 0.0)
	return _mats[key]


## A copy of a mesh with every surface set to one material, so it can go in
## a MultiMesh (which has no material override per instance).
static func with_mat(mesh: Mesh, mat: Material) -> Mesh:
	if mesh == null:
		return null
	var key := "%d#%d" % [mesh.get_instance_id(), mat.get_instance_id()]
	if _meshes.has(key):
		return _meshes[key]
	var m := mesh.duplicate() as Mesh
	for i in m.get_surface_count():
		m.surface_set_material(i, mat)
	_meshes[key] = m
	return m


static func xf(pos: Vector3, rot_y := 0.0, s := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot_y) * Basis.from_scale(s), pos)


## Local (x, z) of something placed at `c` turned by `rot` to world (x, z).
static func local(c: Vector2, rot: float, lx: float, lz: float) -> Vector2:
	return Vector2(c.x + lx * cos(rot) + lz * sin(rot), c.y - lx * sin(rot) + lz * cos(rot))


static func put(parent: Node3D, mesh: Mesh, mat: Material, t: Transform3D, shadow := true) -> MeshInstance3D:
	if not visual or mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.transform = t
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Queue one copy of a mesh; _flush draws every copy in its chunk at once.
## `custom` reaches the shader as INSTANCE_CUSTOM (foliage: r brightness,
## g warmth).
static func add(mesh: Mesh, t: Transform3D, range_end := 0.0, shadow := true, custom := Color(0, 0, 0, 0)) -> void:
	if not visual or mesh == null:
		return
	if not _batches.has(mesh):
		_batches[mesh] = {}
		_opts[mesh] = [range_end, shadow]
	var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
	var per: Dictionary = _batches[mesh]
	if not per.has(key):
		per[key] = []
	per[key].append([t, custom])


static func _flush() -> void:
	var root := Node3D.new()
	root.name = "Batched"
	level.add_child(root)
	for mesh in _batches:
		var opts: Array = _opts[mesh]
		var per: Dictionary = _batches[mesh]
		for key in per:
			var items: Array = per[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = items.size()
			for i in items.size():
				mm.set_instance_transform(i, items[i][0])
				mm.set_instance_custom_data(i, items[i][1])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			var r: float = opts[0]
			if r > 0.0:
				mmi.visibility_range_end = r
				mmi.visibility_range_end_margin = r * 0.1
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if not opts[1]:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)
	_batches.clear()
	_opts.clear()


static func _body(p: Vector3) -> StaticBody3D:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	if not _bodies.has(key):
		var sb := StaticBody3D.new()
		sb.name = "Solid_%d_%d" % [key.x, key.y]
		level.add_child(sb)
		_bodies[key] = sb
	return _bodies[key]


static func solid_box(size: Vector3, t: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = t
	_body(t.origin).add_child(cs)


static func solid_cyl(r: float, h: float, base: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = h
	cs.shape = c
	cs.position = base + Vector3(0, h * 0.5, 0)
	_body(base).add_child(cs)


## Keep a circle clear of trees and other placed things.
static func occupy(p: Vector2, r: float) -> void:
	var v := Vector3(p.x, p.y, r)
	for cy in range(floori((p.y - r) / OCC), floori((p.y + r) / OCC) + 1):
		for cx in range(floori((p.x - r) / OCC), floori((p.x + r) / OCC) + 1):
			var k := Vector2i(cx, cy)
			if not _occ.has(k):
				_occ[k] = []
			_occ[k].append(v)


static func is_free(p: Vector2, r: float) -> bool:
	for cy in range(floori((p.y - r) / OCC), floori((p.y + r) / OCC) + 1):
		for cx in range(floori((p.x - r) / OCC), floori((p.x + r) / OCC) + 1):
			var k := Vector2i(cx, cy)
			if not _occ.has(k):
				continue
			for v in _occ[k]:
				if Vector2(v.x, v.y).distance_to(p) < v.z + r:
					return false
	return true


# ------------------------------------------------------------ sky and ground

static func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sm.set_shader_parameter("noise_tex", noise_tex())
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Filmic with a white point of 6 stays close to linear through the mid
	# tones (white 1.0 lifts everything toward white and washes the colours
	# out); glow only on true highlights (crystals, flames, the sun).
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.tonemap_exposure = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	# Only a breath of haze: the floor is small enough to see across, and
	# thicker fog turned everything past the town milky.
	env.fog_enabled = true
	env.fog_light_color = Color(0.77, 0.86, 0.97)
	env.fog_density = 0.00016
	env.fog_aerial_perspective = 0.5
	env.fog_sky_affect = 0.0
	env.fog_height = -25.0
	env.fog_height_density = 0.012
	env.ssao_enabled = true
	env.ssao_intensity = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.04
	we.environment = env
	level.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# Low in the west-south-west: side light that models the mountains and
	# hills from the usual viewpoints, with long soft shadows.
	sun.rotation_degrees = Vector3(-40, -70, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 160.0
	level.add_child(sun)


static func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.add_child(Terrain.collision())
	level.add_child(body)
	# An invisible fence just inside the edge, so nobody walks off the floor.
	var rim := StaticBody3D.new()
	rim.name = "Rim"
	level.add_child(rim)
	var n := 120
	for i in n:
		var a := TAU * (i + 0.5) / n
		var p := Layout.C + Vector2(cos(a), sin(a)) * (Layout.R - 1.5)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 80.0, TAU * Layout.R / n + 1.0)
		cs.shape = bs
		cs.transform = Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, Terrain.at(p) + 25.0, p.y))
		rim.add_child(cs)
	if not visual:
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("noise_tex", noise_tex())
	var fc := PackedVector2Array()
	var fa := PackedFloat32Array()
	var fk := PackedFloat32Array()
	for i in Layout.FIELDS.size():
		var f: Array = Layout.FIELDS[i]
		fc.append(f[0])
		fa.append(deg_to_rad(f[2]))
		fk.append(0.0 if Settlements.WHEAT_FIELDS.has(i) else 1.0)
	mat.set_shader_parameter("field_c", fc)
	mat.set_shader_parameter("field_a", fa)
	mat.set_shader_parameter("field_kind", fk)
	mat.set_shader_parameter("town", Layout.TOWN)
	mat.set_shader_parameter("plaza_r", Layout.PLAZA_R)
	mat.set_shader_parameter("arena_c", Layout.ARENA)
	mat.set_shader_parameter("arena_r", Layout.ARENA_R)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = Terrain.build_mesh()
	mi.material_override = mat
	level.add_child(mi)
	var cliff := ShaderMaterial.new()
	cliff.shader = load("res://shaders/cliff.gdshader")
	cliff.set_shader_parameter("noise_tex", noise_tex())
	var sk := MeshInstance3D.new()
	sk.name = "Underside"
	sk.mesh = Terrain.skirt_mesh()
	sk.material_override = cliff
	level.add_child(sk)


# ------------------------------------------------------------ water

static func _water_mat(flow: float, width: float) -> ShaderMaterial:
	if _ripples == null:
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		n.fractal_octaves = 3
		_ripples = NoiseTexture2D.new()
		_ripples.noise = n
		_ripples.seamless = true
		_ripples.as_normal_map = true
		_ripples.bump_strength = 6.0
		_ripples.width = 256
		_ripples.height = 256
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("ripples", _ripples)
	m.set_shader_parameter("foam_noise", noise_tex())
	m.set_shader_parameter("flow", flow)
	m.set_shader_parameter("width", width)
	return m


static func _water() -> void:
	var water := Node3D.new()
	water.name = "Water"
	level.add_child(water)
	var still := _water_mat(0.0, 1.0)
	put(water, Terrain.water_disc(Layout.LAKE, Layout.LAKE_R, Terrain.lake_level - 0.03), still, Transform3D.IDENTITY, false)
	for i in Layout.PONDS.size():
		var pd: Array = Layout.PONDS[i]
		put(water, Terrain.water_disc(pd[0], pd[1], Terrain.pond_levels[i]), still, Transform3D.IDENTITY, false)
	# The river, up to the lake's shore.
	var end := Terrain.river_pts.size()
	for s in Terrain.river_pts.size():
		if Terrain.river_pts[s].distance_to(Layout.LAKE) < Layout.LAKE_R + 0.5:
			end = s + 1
			break
	put(water, Terrain.water_ribbon(Terrain.river_pts.slice(0, end), Terrain.river_level.slice(0, end), Terrain.river_width.slice(0, end)),
		_water_mat(1.4, 13.0), Transform3D.IDENTITY, false)
	# The stream from the lake, up to the edge of the floor, then over it.
	var pts := PackedVector2Array()
	var lv := PackedFloat32Array()
	var wd := PackedFloat32Array()
	var lip := Vector2.ZERO
	var lip_dir := Vector2.ZERO
	var src := Terrain.outflow_pts
	for s in src.size():
		var p := src[s]
		if p.distance_to(Layout.LAKE) < Layout.LAKE_R + 0.5:
			continue
		if p.distance_to(Layout.C) >= Layout.R - 0.5 and s > 0:
			var a := src[s - 1]
			var t := _circle_cross(a, p, Layout.C, Layout.R - 0.5)
			lip = a.lerp(p, t)
			lip_dir = (p - a).normalized()
			pts.append(lip)
			lv.append(Terrain.lake_level)
			wd.append(7.0)
			break
		pts.append(p)
		lv.append(Terrain.lake_level)
		wd.append(7.0)
	put(water, Terrain.water_ribbon(pts, lv, wd), _water_mat(2.2, 12.0), Transform3D.IDENTITY, false)
	if lip_dir != Vector2.ZERO:
		_waterfall(water, lip, lip_dir, Terrain.lake_level + 0.02, 11.0)


## Where the segment a..b crosses the circle (0..1 along it).
static func _circle_cross(a: Vector2, b: Vector2, c: Vector2, r: float) -> float:
	var lo := 0.0
	var hi := 1.0
	for _i in 24:
		var m := (lo + hi) * 0.5
		if a.lerp(b, m).distance_to(c) < r:
			lo = m
		else:
			hi = m
	return lo


static func _waterfall(parent: Node3D, lip: Vector2, dir: Vector2, y: float, width: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 28
	var prev: Array = []
	for k in rows + 1:
		var f := float(k) / rows
		var drop := pow(f, 1.5) * 150.0
		var out := sqrt(drop) * 1.15 + f * 6.0
		var c := lip + dir * out
		var w := width * (1.0 + f * 0.6)
		var l := Vector3(c.x - side.x * w * 0.5, y - drop, c.y - side.y * w * 0.5)
		var r := Vector3(c.x + side.x * w * 0.5, y - drop, c.y + side.y * w * 0.5)
		if k > 0:
			for v in [[prev[0], 0.0, prev[2]], [l, 0.0, drop], [prev[1], 1.0, prev[2]], [prev[1], 1.0, prev[2]], [l, 0.0, drop], [r, 1.0, drop]]:
				st.set_normal(Vector3(dir.x, 0, dir.y))
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
		prev = [l, r, drop]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/waterfall.gdshader")
	m.set_shader_parameter("noise_tex", noise_tex())
	put(parent, st.commit(), m, Transform3D.IDENTITY, false)
	# Spray where the water tips over the edge.
	var mist := CPUParticles3D.new()
	mist.position = Vector3(lip.x + dir.x * 2.0, y - 1.0, lip.y + dir.y * 2.0)
	mist.amount = 40
	mist.lifetime = 2.6
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(width * 0.45, 0.5, width * 0.45)
	mist.direction = Vector3(dir.x, -1.0, dir.y)
	mist.spread = 25.0
	mist.initial_velocity_min = 2.0
	mist.initial_velocity_max = 4.5
	mist.gravity = Vector3(0, -2.0, 0)
	mist.scale_amount_min = 2.5
	mist.scale_amount_max = 5.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.0))
	mist.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.45))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	mist.color_ramp = grad
	mist.mesh = _puff_quad(1.0)
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mist)


## A soft round billboard (mist, cloud puffs).
static func _puff_quad(size: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var key := "puff"
	if not _mats.has(key):
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 64
		gt.height = 64
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = gt
		m.vertex_color_use_as_albedo = true
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_mats[key] = m
	q.material = _mats[key]
	return q


# ------------------------------------------------------------ sky dressing

static func _sky_dressing() -> void:
	var sky := Node3D.new()
	sky.name = "SkyDressing"
	level.add_child(sky)
	var plane := PlaneMesh.new()
	plane.size = Vector2(9000, 9000)
	var sea := ShaderMaterial.new()
	sea.shader = load("res://shaders/cloud_sea.gdshader")
	sea.set_shader_parameter("noise_tex", noise_tex())
	put(sky, plane, sea, Transform3D(Basis.IDENTITY, Vector3(Layout.C.x, -110.0, Layout.C.y)), false)
	# Soft clouds drifting under the rim, and a halo round the Spire Gate's
	# upper reaches where it climbs out of sight.
	var cloud := _cloud_material()
	for i in 46:
		var a := vrng.randf() * TAU
		var r := Layout.R + vrng.randf_range(-40.0, 90.0)
		var p := Layout.C + Vector2(cos(a), sin(a)) * r
		var s := vrng.randf_range(50.0, 110.0)
		var q := QuadMesh.new()
		q.size = Vector2(s * 1.6, s * 0.8)
		put(sky, q, cloud, Transform3D(Basis.IDENTITY, Vector3(p.x, vrng.randf_range(-95.0, -30.0), p.y)), false)
	for i in 22:
		var a := vrng.randf() * TAU
		var p := Layout.TOWER + Vector2(cos(a), sin(a)) * vrng.randf_range(18.0, 44.0)
		var s := vrng.randf_range(40.0, 80.0)
		var q := QuadMesh.new()
		q.size = Vector2(s * 1.5, s * 0.75)
		put(sky, q, cloud, Transform3D(Basis.IDENTITY, Vector3(p.x, vrng.randf_range(300.0, 380.0), p.y)), false)


static func _cloud_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.95))
	g.add_point(0.55, Color(1, 1, 1, 0.6))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 128
	gt.height = 128
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = gt
	m.albedo_color = Color(0.97, 0.98, 1.0)
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


# ------------------------------------------------------------ grass

## Grass blades in 32 m chunks so far chunks drop out (the ground under them
## is painted the same colour). Blades grow wherever the ground is grass:
## not on roads, fields, sand, water or steep rock.
static func _grass() -> void:
	var t0 := Time.get_ticks_msec()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.055
	var h := 0.42
	var verts := [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(-w * 0.6, h * 0.55, 0), Vector3(w * 0.6, h * 0.55, 0), Vector3(0, h, 0)]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0.45), Vector2(1, 0.45), Vector2(0.5, 0)]
	for idx in [0, 2, 1, 1, 2, 3, 2, 4, 3]:
		st.set_uv(uvs[idx])
		st.set_normal(Vector3.UP)
		st.add_vertex(verts[idx])
	var blade := st.commit()
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/grass.gdshader")
	gm.set_shader_parameter("noise_tex", noise_tex())
	const GC := 32.0
	var chunks := {}
	var g := RandomNumberGenerator.new()
	g.seed = 99
	var n := Terrain.N
	var hs := Terrain.heights
	var paint := Terrain.paint
	var wet := Terrain.wet
	var cell := Terrain.CELL
	for j in range(1, n - 2):
		for i in range(1, n - 2):
			var k := j * n + i
			if wet[k] == 1 or wet[k + 1] == 1 or wet[k + n] == 1 or wet[k + n + 1] == 1:
				continue
			var pc: Color = paint[k]
			if pc.r > 0.3 or pc.g > 0.3 or pc.b > 0.3 or pc.a > 0.55:
				continue
			var x0 := Terrain.ORIGIN.x + i * cell
			var z0 := Terrain.ORIGIN.y + j * cell
			var mid := Vector2(x0 + cell * 0.5, z0 + cell * 0.5)
			if mid.distance_to(Layout.C) > Layout.R - 2.5 or mid.distance_to(Layout.ARENA) < Layout.ARENA_R + 1.0:
				continue
			var h00 := hs[k]
			var h10 := hs[k + 1]
			var h01 := hs[k + n]
			var h11 := hs[k + n + 1]
			var slope := maxf(absf(h10 - h00), absf(h01 - h00))
			if slope > 1.0 or h00 > 52.0:
				continue
			var near := Terrain.road_d[k] < 9.0 or mid.length() < 90.0
			var count := 6 if near else 4
			if slope > 0.6:
				count -= 2
			var key := Vector2i(floori(mid.x / GC), floori(mid.y / GC))
			if not chunks.has(key):
				chunks[key] = []
			var arr: Array = chunks[key]
			for b in count:
				var fx := g.randf()
				var fz := g.randf()
				var y := lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)
				var s := g.randf_range(0.6, 1.1)
				var basis := Basis(Vector3.UP, g.randf() * TAU).rotated(Vector3(1, 0, 0), g.randf_range(-0.2, 0.2))
				basis = basis.scaled(Vector3(s, s * g.randf_range(0.75, 1.25), s))
				arr.append(Transform3D(basis, Vector3(x0 + fx * cell, y, z0 + fz * cell)))
	var grass := Node3D.new()
	grass.name = "Grass"
	level.add_child(grass)
	var total := 0
	for key in chunks:
		var xfs: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = blade
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			var tint := g.randf_range(0.88, 1.1)
			mm.set_instance_color(i, Color(tint, tint * g.randf_range(0.96, 1.04), tint))
		total += xfs.size()
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = gm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 100.0
		mmi.visibility_range_end_margin = 10.0
		grass.add_child(mmi)
	print("[Floor] %d grass blades in %d ms" % [total, Time.get_ticks_msec() - t0])
