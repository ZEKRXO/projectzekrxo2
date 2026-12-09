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
const SPIRE := Vector3(-620, 0, -520)         # Layout.TOWER, for the compass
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
static var _merged := {}         # [chunk, material, range end, range begin, shadow] -> [[Mesh, surface, Transform3D], ...]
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
	_merged.clear()
	_opts.clear()
	_bodies.clear()
	_occ.clear()
	map_trees.clear()
	Ambience.clear()
	map_houses.clear()
	map_bridges.clear()
	level = Node3D.new()
	level.name = "Level"
	root.add_child(level)
	_environment()
	_ground()
	Settlements.build()
	Wilds.build()
	Dungeon.build(level, visual)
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
static func add(mesh: Mesh, t: Transform3D, range_end := 0.0, shadow := true, custom := Color(0, 0, 0, 0),
		range_begin := 0.0) -> void:
	if not visual or mesh == null:
		return
	if not _batches.has(mesh):
		_batches[mesh] = {}
		_opts[mesh] = [range_end, shadow, range_begin]
	var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
	var per: Dictionary = _batches[mesh]
	if not per.has(key):
		per[key] = []
	per[key].append([t, custom])


## Like add(), but the mesh is baked into one combined mesh per 64 m chunk
## and material instead of being instanced: one draw for every house (or far
## crown) of a kind in a chunk, where instancing costs a draw per mesh kind,
## per surface, per chunk. For many different meshes that share materials
## (houses, far tree crowns, plinths). No per-instance data.
static func add_merged(mesh: Mesh, t: Transform3D, range_end := 0.0, shadow := true, range_begin := 0.0) -> void:
	if not visual or mesh == null:
		return
	var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
	for si in mesh.get_surface_count():
		var mat := mesh.surface_get_material(si)
		var gk := [key, mat, range_end, range_begin, shadow]
		if not _merged.has(gk):
			_merged[gk] = []
		_merged[gk].append([mesh, si, t])


static func _flush_merged(root: Node3D) -> void:
	for gk in _merged:
		var st := SurfaceTool.new()
		for e in _merged[gk]:
			st.append_from(e[0], e[1], e[2])
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, gk[1])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var r: float = gk[2]
		if r > 0.0:
			mi.visibility_range_end = r
			mi.visibility_range_end_margin = r * 0.1
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		var rb: float = gk[3]
		if rb > 0.0:
			mi.visibility_range_begin = rb
			mi.visibility_range_begin_margin = 36.0
		if not gk[4]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_merged.clear()


static func _flush() -> void:
	var root := Node3D.new()
	root.name = "Batched"
	level.add_child(root)
	_flush_merged(root)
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
			var rb: float = opts[2]
			if rb > 0.0:
				mmi.visibility_range_begin = rb
				mmi.visibility_range_begin_margin = 36.0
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

## The sky's material (clouds drift through its `drift` uniform).
static var sky_material: ShaderMaterial


static func _environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/sky.gdshader")
	sm.set_shader_parameter("cloud_noise", _noise_image_tex(31, 0.0065, 5, 512))
	sm.set_shader_parameter("detail_noise", _noise_image_tex(57, 0.02, 3, 256))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX: a filmic response that rolls bright light off gently and keeps
	# colours believable instead of neon.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.tonemap_agx_contrast = 1.18
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Aerial perspective: far hills and mountains fade into the sky's blue,
	# warmer toward the sun.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.68, 0.78, 0.92)
	env.fog_density = 0.00042
	env.fog_aerial_perspective = 0.85
	env.fog_sky_affect = 0.0
	env.fog_sun_scatter = 0.12
	env.fog_height = -40.0
	env.fog_height_density = 0.006
	env.ssao_enabled = true
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.8
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.12
	env.ssil_enabled = true
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.7
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.02
	we.environment = env
	level.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	# Mid-morning sun from the south-west: long enough shadows to model the
	# hills and mountains, high enough to light the valleys.
	sun.rotation_degrees = Vector3(-34, -58, 0)
	sun.light_color = Color(1.0, 0.93, 0.83)
	sun.light_energy = 2.15
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 240.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_blend_splits = true
	level.add_child(sun)


## A tiling noise texture made right away (not in a thread), for the sky.
static func _noise_image_tex(seed: int, freq: float, octaves: int, size: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	var img := n.get_seamless_image(size, size)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)



static func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.add_child(Terrain.collision())
	level.add_child(body)
	# An invisible fence just inside the edge, so nobody walks off the floor.
	var rim := StaticBody3D.new()
	rim.name = "Rim"
	level.add_child(rim)
	var n := 240
	for i in n:
		var a := TAU * (i + 0.5) / n
		var p := Layout.C + Vector2(cos(a), sin(a)) * (Layout.R - 1.5)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.0, 120.0, TAU * Layout.R / n + 1.0)
		cs.shape = bs
		cs.transform = Transform3D(Basis(Vector3.UP, -a), Vector3(p.x, Terrain.at(p) + 40.0, p.y))
		rim.add_child(cs)
	if not visual:
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("noise_tex", noise_tex())
	mat.set_shader_parameter("albedo_arr", ground_array("albedo"))
	mat.set_shader_parameter("normal_arr", ground_array("normal"))
	var fc := PackedVector2Array()
	var fa := PackedFloat32Array()
	var fk := PackedFloat32Array()
	for f: Array in Layout.FIELDS:
		fc.append(f[0])
		fa.append(deg_to_rad(f[2]))
		fk.append(float(f[3]))
	while fc.size() < 8:
		fc.append(Vector2(1e5, 1e5))
		fa.append(0.0)
		fk.append(0.0)
	mat.set_shader_parameter("field_c", fc)
	mat.set_shader_parameter("field_a", fa)
	mat.set_shader_parameter("field_kind", fk)
	mat.set_shader_parameter("field_count", Layout.FIELDS.size())
	mat.set_shader_parameter("town", Layout.TOWN)
	mat.set_shader_parameter("plaza_r", Layout.PLAZA_R)
	mat.set_shader_parameter("town_wall", Layout.TOWN_WALL)
	var ground := Node3D.new()
	ground.name = "Terrain"
	level.add_child(ground)
	Terrain.build_chunks(ground, mat)
	var cliff := ShaderMaterial.new()
	cliff.shader = load("res://shaders/cliff.gdshader")
	cliff.set_shader_parameter("noise_tex", noise_tex())
	var sk := MeshInstance3D.new()
	sk.name = "Underside"
	sk.mesh = Terrain.skirt_mesh()
	sk.material_override = cliff
	level.add_child(sk)


const GROUND_LAYERS := ["grass", "dirt", "rock", "sand", "forest", "cobble", "snow"]
static var _arrays := {}


## The ground materials as one texture array (albedo or normal), layer
## order as GROUND_LAYERS.
static func ground_array(kind: String) -> Texture2DArray:
	if _arrays.has(kind):
		return _arrays[kind]
	var imgs: Array[Image] = []
	var fmt := -1
	for layer: String in GROUND_LAYERS:
		var ext := "jpg" if kind == "albedo" else "png"
		var tex := load("res://assets/textures/ground_%s_%s.%s" % [layer, kind, ext]) as Texture2D
		var img := tex.get_image()
		imgs.append(img)
		if fmt == -1:
			fmt = img.get_format()
		elif img.get_format() != fmt:
			fmt = -2
	# Mixed formats (or no mipmaps): fall back to plain RGBA8 with mipmaps.
	var plain := fmt == -2
	for img in imgs:
		if not img.has_mipmaps():
			plain = true
	if plain:
		for i in imgs.size():
			var img := imgs[i]
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			if kind == "normal":
				# Store the normal as RG like the VRAM-compressed path.
				pass
			img.generate_mipmaps()
	var arr := Texture2DArray.new()
	arr.create_from_images(imgs)
	_arrays[kind] = arr
	return arr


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
	put(water, Terrain.lake_mesh(), still, Transform3D.IDENTITY, false)
	for i in Layout.PONDS.size():
		var pd: Array = Layout.PONDS[i]
		put(water, Terrain.water_disc(pd[0], pd[1], Terrain.pond_levels[i]), still, Transform3D.IDENTITY, false)
	put(water, Terrain.water_disc(Layout.SPRING, 10.0, Terrain.spring_level), still, Transform3D.IDENTITY, false)
	# The river, from the spring to the eastern rim, then over it.
	var pts := PackedVector2Array()
	var lv := PackedFloat32Array()
	var wd := PackedFloat32Array()
	var lip := Vector2.ZERO
	var lip_dir := Vector2.ZERO
	var lip_w := 12.0
	var src := Terrain.river_pts
	for s in src.size():
		var p := src[s]
		if p.distance_to(Layout.C) >= Layout.R - 0.5 and s > 0:
			var a := src[s - 1]
			var t := _circle_cross(a, p, Layout.C, Layout.R - 0.5)
			lip = a.lerp(p, t)
			lip_dir = (p - a).normalized()
			lip_w = Terrain.river_width[s - 1]
			pts.append(lip)
			lv.append(Terrain.river_level[s - 1])
			wd.append(lip_w)
			break
		pts.append(p)
		lv.append(Terrain.river_level[s])
		wd.append(Terrain.river_width[s])
	put(water, Terrain.water_ribbon(pts, lv, wd), _water_mat(1.6, 14.0), Transform3D.IDENTITY, false)
	if lip_dir != Vector2.ZERO:
		_waterfall(water, lip, lip_dir, lv[lv.size() - 1] + 0.02, lip_w + 2.0)
	# The falls at the spring: a sheet down the cliff into the pool.
	var down := (Layout.RIVER[1] - Layout.RIVER[0]).normalized()
	var top := Layout.SPRING - down * 8.7
	_falls(water, top, down, Terrain.at(top) + 0.4, Terrain.spring_level, 5.0)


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


## A ribbon of water falling down a cliff face into a pool: `top` is the lip
## (on the cliff top), `dir` points away from the cliff.
static func _falls(parent: Node3D, top: Vector2, dir: Vector2, y_top: float, y_bottom: float, width: float) -> void:
	var side := Vector2(-dir.y, dir.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 16
	var drop_total := y_top - y_bottom
	var prev: Array = []
	for k in rows + 1:
		var f := float(k) / rows
		var drop := f * drop_total
		var out := sqrt(f) * 2.2 + 0.8
		var c := top + dir * out
		var w := width * (1.0 + f * 0.35)
		var l := Vector3(c.x - side.x * w * 0.5, y_top - drop, c.y - side.y * w * 0.5)
		var r := Vector3(c.x + side.x * w * 0.5, y_top - drop, c.y + side.y * w * 0.5)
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
	var mist := CPUParticles3D.new()
	var foot := top + dir * 3.4
	mist.position = Vector3(foot.x, y_bottom + 0.6, foot.y)
	mist.amount = 24
	mist.lifetime = 2.0
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(width * 0.4, 0.3, width * 0.4)
	mist.direction = Vector3(dir.x, 1.0, dir.y)
	mist.spread = 40.0
	mist.initial_velocity_min = 0.6
	mist.initial_velocity_max = 1.6
	mist.gravity = Vector3(0, 0.15, 0)
	mist.scale_amount_min = 1.5
	mist.scale_amount_max = 3.0
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.35))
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
	plane.size = Vector2(16000, 16000)
	var sea := ShaderMaterial.new()
	sea.shader = load("res://shaders/cloud_sea.gdshader")
	sea.set_shader_parameter("noise_tex", noise_tex())
	put(sky, plane, sea, Transform3D(Basis.IDENTITY, Vector3(Layout.C.x, -170.0, Layout.C.y)), false)
	# Soft clouds drifting under the rim, and a halo round the Spire Gate's
	# upper reaches where it climbs out of sight.
	var cloud := _cloud_material()
	for i in 90:
		var a := vrng.randf() * TAU
		var r := Layout.R + vrng.randf_range(-60.0, 160.0)
		var p := Layout.C + Vector2(cos(a), sin(a)) * r
		var s := vrng.randf_range(70.0, 160.0)
		var q := QuadMesh.new()
		q.size = Vector2(s * 1.6, s * 0.8)
		put(sky, q, cloud, Transform3D(Basis.IDENTITY, Vector3(p.x, vrng.randf_range(-150.0, -50.0), p.y)), false)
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

## Grass clumps round the camera, streamed in 16 m chunks (see GrassField).
static func _grass() -> void:
	var g := GrassField.new()
	g.name = "Grass"
	level.add_child(g)
