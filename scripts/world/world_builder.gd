class_name WorldBuilder
## Builds the map from code: sky and light, Hearthstead's cobbled plaza and
## market, the wilds, the Hollow Warden's arena, a forest and hills around the
## playable area and the Spire on the horizon. Meshes come from the
## Blender-made kit (tools/blender/world_parts.py) via Parts.

const SAFE_R := GameData.SAFE_ZONE_RADIUS
const ARENA := Vector3(0, 0, -120)
const ARENA_R := 22.0
const FLOWER_COLS := [Color(0.97, 0.96, 0.92), Color(1.0, 0.84, 0.32), Color(0.98, 0.58, 0.72), Color(0.72, 0.62, 0.96), Color(0.95, 0.46, 0.36)]
const LEAF_COLS := [Color(0.3, 0.55, 0.27), Color(0.4, 0.61, 0.29)]

## Filled while building: house (angle from north, distance) for footpaths,
## tree spots for undergrowth, and decoration batched into MultiMeshes.
static var _houses: Array[Vector2] = []
static var _tree_spots: Array[Vector3] = []
static var _decor := {}
static var _noise: NoiseTexture2D


static func build(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208
	var level := Node3D.new()
	level.name = "Level"
	root.add_child(level)
	_houses.clear()
	_tree_spots.clear()
	_decor.clear()
	_environment(level)
	_town(level, rng)
	_ground(level)
	_arena(level, rng)
	_nature(level, rng)
	_bounds(level)
	if DisplayServer.get_name() != "headless":
		# Purely visual (no collision), so the dedicated server skips it.
		_horizon(level, rng)
		_wild_decor(rng)
		_forest_ring(rng)
		_flush_decor(level)
		_grass(level, rng)


static func _environment(level: Node3D) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.26, 0.5, 0.88)
	sm.sky_horizon_color = Color(0.74, 0.85, 0.96)
	sm.sky_curve = 0.12
	sm.ground_horizon_color = Color(0.74, 0.85, 0.96)
	sm.ground_bottom_color = Color(0.36, 0.44, 0.5)
	sm.sun_angle_max = 25.0
	sm.sun_curve = 0.08
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.38
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.85, 0.96)
	env.fog_density = 0.001
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.25
	env.ssao_enabled = true
	env.ssao_intensity = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	we.environment = env
	level.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-46, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 140.0
	level.add_child(sun)


static func _static_box(parent: Node3D, size: Vector3, pos: Vector3, rot_y := 0.0) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


static func _static_cyl(parent: Node3D, r: float, h: float, pos: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = h
	cs.shape = c
	cs.position = Vector3(0, h * 0.5, 0)
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


static func _ground(level: Node3D) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("noise_tex", _noise_tex())
	mat.set_shader_parameter("plaza_radius", 15.0)
	mat.set_shader_parameter("arena_center", Vector2(ARENA.x, ARENA.z))
	mat.set_shader_parameter("arena_radius", ARENA_R)
	var angs := PackedFloat32Array()
	var dists := PackedFloat32Array()
	for h in _houses:
		angs.append(h.x)
		dists.append(h.y)
	angs.resize(16)
	dists.resize(16)
	mat.set_shader_parameter("house_count", _houses.size())
	mat.set_shader_parameter("house_ang", angs)
	mat.set_shader_parameter("house_r", dists)
	var mi := Mats.mesh(plane, mat)
	mi.name = "Ground"
	level.add_child(mi)
	_static_box(level, Vector3(900, 2, 900), Vector3(0, -1, 0))


## One noise texture shared by the ground and the grass, so blades match the
## colour of the ground they grow from.
static func _noise_tex() -> NoiseTexture2D:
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


static func _town(level: Node3D, rng: RandomNumberGenerator) -> void:
	var town := Node3D.new()
	town.name = "Hearthstead"
	level.add_child(town)

	# Waystone: the floating crystal at the heart of the safe zone.
	var stone := Mats.prop(Color(0.72, 0.7, 0.68))
	town.add_child(Mats.mesh(Mats.cylinder(2.4, 2.8, 0.5, 8), stone, Vector3(0, 0.25, 0)))
	town.add_child(Mats.mesh(Mats.cylinder(1.6, 1.9, 0.5, 8), stone, Vector3(0, 0.75, 0)))
	_static_cyl(town, 2.6, 1.0, Vector3.ZERO)
	var crystal_mat := Mats.toon(GameData.UI_ACCENT, true, 0.02, GameData.UI_ACCENT * 0.9, 0.6)
	var crystal := Mats.mesh(Mats.sphere(0.8, 4, 2), crystal_mat, Vector3(0, 3.2, 0), Vector3.ZERO, Vector3(1, 2.0, 1))
	crystal.name = "Waystone"
	town.add_child(crystal)
	var spin := crystal.create_tween().set_loops()
	spin.tween_property(crystal, "rotation:y", TAU, 8.0).from(0.0)
	var bob := crystal.create_tween().set_loops()
	bob.tween_property(crystal, "position:y", 3.5, 2.0).set_trans(Tween.TRANS_SINE)
	bob.tween_property(crystal, "position:y", 3.0, 2.0).set_trans(Tween.TRANS_SINE)
	var glow := OmniLight3D.new()
	glow.light_color = GameData.UI_ACCENT
	glow.light_energy = 2.0
	glow.omni_range = 9.0
	glow.position = Vector3(0, 3.2, 0)
	town.add_child(glow)

	# Safe-zone edge: a soft holographic wall.
	var wall := CylinderMesh.new()
	wall.top_radius = SAFE_R
	wall.bottom_radius = SAFE_R
	wall.height = 3.0
	wall.radial_segments = 96
	wall.cap_top = false
	wall.cap_bottom = false
	var wm := ShaderMaterial.new()
	wm.shader = load("res://shaders/safe_zone.gdshader")
	var wmi := Mats.mesh(wall, wm, Vector3(0, 1.5, 0))
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wmi.name = "SafeZoneEdge"
	town.add_child(wmi)

	# Houses around the plaza, leaving the north open for the road to the wilds.
	var wall_cols := [Color(0.95, 0.9, 0.8), Color(0.92, 0.86, 0.76), Color(0.88, 0.88, 0.9)]
	var roof_cols := [Color(0.72, 0.32, 0.26), Color(0.26, 0.4, 0.62), Color(0.42, 0.5, 0.3), Color(0.55, 0.36, 0.5)]
	var cloth_cols := [Color(0.95, 0.45, 0.55), Color(0.98, 0.82, 0.35), Color(0.7, 0.55, 0.95)]
	var count := 11
	for i in count:
		var ang := deg_to_rad(40.0 + (280.0 / float(count - 1)) * i) + rng.randf_range(-0.05, 0.05)
		# angle measured from north (-Z), clockwise
		var r := rng.randf_range(27.0, 31.0)
		var pos := Vector3(sin(ang) * r, 0, -cos(ang) * r)
		var kind: String = ["house_a", "house_b", "house_c"][i % 3]
		var dims: Vector3 = HOUSE_DIMS[kind]
		var house := Node3D.new()
		house.position = pos
		house.rotation.y = -ang + PI
		town.add_child(house)
		var wc: Color = wall_cols[i % wall_cols.size()]
		var rc: Color = roof_cols[i % roof_cols.size()]
		var pane := Mats.toon(Color(1.0, 0.85, 0.55), false, 0.0, Color(1.0, 0.72, 0.35) * 0.8)
		_kit(house, kind + "_wall", Mats.prop(wc))
		_kit(house, kind + "_timber", Mats.prop(Color(0.36, 0.25, 0.19)))
		_kit(house, kind + "_roof", Mats.prop(rc))
		_kit(house, kind + "_stone", Mats.prop(Color(0.62, 0.6, 0.6)))
		_kit(house, kind + "_door", Mats.prop(Color(0.5, 0.34, 0.22)))
		_kit(house, kind + "_glass", pane)
		_kit(house, kind + "_flowers", Mats.prop(cloth_cols[i % cloth_cols.size()], true, 0.01))
		_static_box(town, dims, pos + Vector3(0, dims.y * 0.5, 0), house.rotation.y)
		_houses.append(Vector2(ang, r))
		# Bushes hug the front corners and the back, flowers line the footpath,
		# and a barrel and crates sit beside the house.
		var hx := house.transform
		var half := dims * 0.5
		var petals: Color = FLOWER_COLS[i % FLOWER_COLS.size()]
		for sx in [-1.0, 1.0]:
			_decor_add("bush_0", _leaf(rng), hx * _xf(Vector3(sx * (half.x - 0.5), 0, -half.z - 0.75), rng.randf() * TAU, rng.randf_range(0.55, 0.75)))
			_decor_add("bush_%d" % (1 + rng.randi() % 2), _leaf(rng), hx * _xf(Vector3(sx * (half.x + 0.1), 0, half.z + 0.2), rng.randf() * TAU, rng.randf_range(0.8, 1.1)))
			for k in 2:
				_flowers(hx * _xf(Vector3(sx * (1.15 + k * 0.1), 0, -half.z - 1.1 - k * 1.6), rng.randf() * TAU, rng.randf_range(0.8, 1.0)), petals)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		_pile(house, Vector3(side * (half.x + 0.8), 0, -half.z + 1.0), rng.randf_range(-0.5, 0.5), rng)

	# A few shade trees between the houses, one of them in blossom.
	for k in 4:
		var ang := deg_to_rad([82.0, 166.0, 250.0, 306.0][k])
		var leaf: Color = [LEAF_COLS[0], Color(0.84, 0.6, 0.72), LEAF_COLS[1], LEAF_COLS[0]][k]
		_tree(town, Vector3(sin(ang) * 22.5, 0, -cos(ang) * 22.5), rng.randf_range(0.9, 1.05), leaf)

	# Flower beds and low shrubs ringing the plaza, clear of paths and lamps.
	var placed := 0
	var tries := 0
	while placed < 60 and tries < 600:
		tries += 1
		var ang := deg_to_rad(rng.randf_range(32.0, 328.0))
		var r := rng.randf_range(15.9, 19.5)
		var p := Vector3(sin(ang) * r, 0, -cos(ang) * r)
		if _on_footpath(p, 1.5) or _near_lamp(p):
			continue
		placed += 1
		if rng.randf() < 0.35:
			_decor_add("bush_0", _leaf(rng), _xf(p, rng.randf() * TAU, rng.randf_range(0.5, 0.75)))
		else:
			_flowers(_xf(p, rng.randf() * TAU, rng.randf_range(0.8, 1.1)), FLOWER_COLS[rng.randi() % FLOWER_COLS.size()])

	# Market stalls with striped awnings, facing the Waystone.
	var awnings := [[Color(0.84, 0.34, 0.3), Color(0.97, 0.92, 0.83)], [Color(0.3, 0.52, 0.8), Color(0.95, 0.93, 0.88)],
		[Color(0.95, 0.74, 0.3), Color(0.98, 0.95, 0.86)], [Color(0.38, 0.64, 0.42), Color(0.96, 0.93, 0.84)],
		[Color(0.62, 0.42, 0.72), Color(0.97, 0.92, 0.9)]]
	var produce := [Color(0.88, 0.26, 0.22), Color(0.98, 0.6, 0.2), Color(0.55, 0.78, 0.3), Color(0.56, 0.36, 0.7), Color(0.86, 0.66, 0.4)]
	var stall_wood := Mats.prop(Color(0.5, 0.36, 0.25))
	for i in 5:
		var ang := deg_to_rad(105.0 + i * 37.5)
		var st := Node3D.new()
		st.name = "Stall%d" % i
		st.position = Vector3(sin(ang) * 12.3, 0, -cos(ang) * 12.3)
		st.rotation.y = -ang + PI
		town.add_child(st)
		_kit(st, "stall_frame", stall_wood)
		_kit(st, "stall_canopy_a", Mats.prop(awnings[i][0], true, 0.015))
		_kit(st, "stall_canopy_b", Mats.prop(awnings[i][1], true, 0.015))
		_kit(st, "stall_goods", Mats.prop(produce[i], true, 0.01))
		_pile(st, Vector3(1.95 if i % 2 == 0 else -1.95, 0, 0.3), rng.randf_range(-0.4, 0.4), rng)
		_static_box(st, Vector3(2.75, 1.0, 1.25), Vector3(0, 0.5, 0))

	_town_road(town, rng)

	# Lamp posts along the plaza edge.
	for i in 6:
		var ang := deg_to_rad(30.0 + i * 60.0)
		var pos := Vector3(sin(ang) * 16.5, 0, -cos(ang) * 16.5)
		var lamp := Node3D.new()
		lamp.position = pos
		lamp.rotation.y = -ang - PI * 0.5
		town.add_child(lamp)
		_kit(lamp, "lamp_iron", Mats.prop(Color(0.22, 0.22, 0.26), true, 0.015))
		_kit(lamp, "lamp_glow", Mats.toon(Color(1.0, 0.86, 0.6), false, 0.0, Color(1.0, 0.75, 0.4) * 1.4))


static func _arena(level: Node3D, rng: RandomNumberGenerator) -> void:
	var arena := Node3D.new()
	arena.name = "WardenArena"
	arena.position = ARENA
	level.add_child(arena)
	var stone := Mats.prop(Color(0.62, 0.6, 0.66))
	var dark := Mats.prop(Color(0.42, 0.4, 0.48))
	var n := 14
	for i in n:
		var ang := TAU * i / n
		if absf(wrapf(ang - PI, -PI, PI)) < 0.35:
			continue   # opening to the south for the gate
		var p := Vector3(sin(ang) * ARENA_R, 0, cos(ang) * ARENA_R)
		var h := rng.randf_range(4.0, 9.0)
		arena.add_child(Mats.mesh(Parts.get_mesh("pillar"), stone, p, Vector3(0, rad_to_deg(ang), rng.randf_range(-3, 3)), Vector3(1, h / 8.0, 1)))
		_static_box(arena, Vector3(1.6, h, 1.6), p + Vector3(0, h * 0.5, 0), ang)
	# Gate arch on the south side (toward town).
	var gate_z := ARENA_R + 0.5
	for sx in [-3.2, 3.2]:
		arena.add_child(Mats.mesh(Parts.get_mesh("pillar"), stone, Vector3(sx, 0, gate_z), Vector3.ZERO, Vector3(0.9, 1.05, 0.9)))
		_static_box(arena, Vector3(1.4, 8.0, 1.4), Vector3(sx, 4.0, gate_z))
	arena.add_child(Mats.mesh(Mats.box(Vector3(8.4, 1.3, 1.8)), dark, Vector3(0, 8.6, gate_z)))
	var rune := Mats.toon(Color(0.7, 0.55, 1.0), false, 0.0, Color(0.55, 0.4, 1.0) * 1.6)
	arena.add_child(Mats.mesh(Mats.box(Vector3(2.0, 0.35, 0.1)), rune, Vector3(0, 8.6, gate_z - 0.92)))
	# Braziers
	for i in 4:
		var ang := TAU * i / 4.0 + PI / 4.0
		var p := Vector3(sin(ang) * 14.0, 0, cos(ang) * 14.0)
		arena.add_child(Mats.mesh(Mats.cylinder(0.5, 0.35, 1.2, 8), dark, p + Vector3(0, 0.6, 0)))
		arena.add_child(Mats.mesh(Mats.sphere(0.45, 8, 6), rune, p + Vector3(0, 1.45, 0), Vector3.ZERO, Vector3(1, 1.4, 1)))
		var l := OmniLight3D.new()
		l.light_color = Color(0.65, 0.5, 1.0)
		l.light_energy = 1.6
		l.omni_range = 10.0
		l.position = p + Vector3(0, 2.0, 0)
		arena.add_child(l)
		_static_cyl(arena, 0.5, 1.4, p)


const HOUSE_DIMS := {
	"house_a": Vector3(6.0, 4.15, 5.5),
	"house_b": Vector3(5.4, 5.35, 5.0),
	"house_c": Vector3(7.2, 4.35, 6.0),
}


static func _kit(parent: Node3D, part: String, mat: Material) -> MeshInstance3D:
	var mi := Mats.mesh(Parts.get_mesh(part), mat)
	mi.name = part
	parent.add_child(mi)
	return mi


static func _kit_at(parent: Node3D, part: String, mat: Material, pos: Vector3, rot_y := 0.0, s := 1.0) -> MeshInstance3D:
	var mi := _kit(parent, part, mat)
	mi.position = pos
	mi.rotation.y = rot_y
	mi.scale = Vector3.ONE * s
	return mi


static func _xf(pos: Vector3, rot_y: float, s: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rot_y).scaled(Vector3.ONE * s), pos)


static func _leaf(rng: RandomNumberGenerator) -> Material:
	return Mats.prop(LEAF_COLS[rng.randi() % LEAF_COLS.size()], true, 0.02)


## Queue one copy of a kit part; _flush_decor draws every copy of the same
## part and material in a single MultiMesh.
static func _decor_add(part: String, mat: Material, xf: Transform3D) -> void:
	var key := "%s#%d" % [part, mat.get_instance_id()]
	if not _decor.has(key):
		_decor[key] = [part, mat, []]
	_decor[key][2].append(xf)


static func _flowers(xf: Transform3D, petals: Color) -> void:
	_decor_add("flowers_stems", Mats.prop(Color(0.3, 0.52, 0.24), false), xf)
	_decor_add("flowers_petals", Mats.prop(petals, true, 0.008), xf)


static func _flush_decor(level: Node3D) -> void:
	var decor := Node3D.new()
	decor.name = "Decor"
	level.add_child(decor)
	for key in _decor:
		var entry: Array = _decor[key]
		var xfs: Array = entry[2]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Parts.get_mesh(entry[0])
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = String(entry[0])
		mmi.multimesh = mm
		mmi.material_override = entry[1]
		if String(entry[0]).begins_with("flowers") or String(entry[0]).ends_with("_far"):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor.add_child(mmi)
	_decor.clear()


## A barrel (sometimes two) and a crate or a small stack, with collision.
static func _pile(parent: Node3D, at: Vector3, rot: float, rng: RandomNumberGenerator) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rot
	parent.add_child(n)
	var wood := Mats.prop(Color(0.55, 0.37, 0.24))
	var hoop := Mats.prop(Color(0.26, 0.26, 0.3), true, 0.01)
	var crate := Mats.prop(Color(0.72, 0.56, 0.36))
	var barrels := [Vector3.ZERO]
	if rng.randf() < 0.4:
		barrels.append(Vector3(-0.15, 0, 0.72))
	for b in barrels:
		var spin := rng.randf() * TAU
		_kit_at(n, "barrel", wood, b, spin)
		_kit_at(n, "barrel_hoop", hoop, b, spin)
		_static_cyl(n, 0.36, 1.1, b)
	var c := Vector3(0.0, 0, -0.82)
	_kit_at(n, "crate", crate, c, rng.randf_range(-0.3, 0.3))
	var h := 0.72
	if rng.randf() < 0.5:
		_kit_at(n, "crate", crate, c + Vector3(0, 0.72, 0), rng.randf_range(-0.6, 0.6), 0.78)
		h = 1.28
	_static_box(n, Vector3(0.74, h, 0.74), c + Vector3(0, h * 0.5, 0))


static func _on_footpath(p: Vector3, half_width: float) -> bool:
	var r := Vector2(p.x, p.z).length()
	var a := atan2(p.x, -p.z)
	for h in _houses:
		if r < h.y - 2.0 and absf(wrapf(a - h.x, -PI, PI)) * r < half_width:
			return true
	return false


static func _near_lamp(p: Vector3) -> bool:
	for i in 6:
		var ang := deg_to_rad(30.0 + i * 60.0)
		if p.distance_to(Vector3(sin(ang) * 16.5, 0, -cos(ang) * 16.5)) < 1.3:
			return true
	return false


static func _road_at(z: float, side: float) -> Vector3:
	return Vector3(sin(z * 0.035) * 9.0 + side, 0, z)


## Rustic fences along the road out of town, ending at a timber gate.
static func _town_road(town: Node3D, rng: RandomNumberGenerator) -> void:
	var fence := Mats.prop(Color(0.52, 0.38, 0.26), true, 0.02)
	var gate_z := -34.5
	for side in [-4.1, 4.1]:
		var z := -16.5
		while z > gate_z + 1.0:
			var a := _road_at(z, side)
			var b := _road_at(z - 2.4, side)
			z -= 2.4
			if rng.randf() < 0.12:
				continue   # a missing section here and there
			var mid := (a + b) * 0.5
			var d := (b - a).normalized()
			var rot := atan2(-d.z, d.x)
			var f := _kit_at(town, "fence", fence, mid, rot)
			f.rotation.z = rng.randf_range(-0.05, 0.05)
			_static_box(town, Vector3(2.4, 1.2, 0.2), mid + Vector3(0, 0.6, 0), rot)
	var gate := Node3D.new()
	gate.name = "TownGate"
	gate.position = _road_at(gate_z, 0.0)
	gate.rotation.y = atan2(0.315 * cos(gate_z * 0.035), 1.0)
	town.add_child(gate)
	var timber := Mats.prop(Color(0.36, 0.25, 0.19))
	var stone := Mats.prop(Color(0.62, 0.6, 0.6))
	for sx in [-4.0, 4.0]:
		gate.add_child(Mats.mesh(Mats.box(Vector3(0.34, 4.3, 0.34)), timber, Vector3(sx, 2.15, 0)))
		gate.add_child(Mats.mesh(Mats.box(Vector3(0.7, 0.55, 0.7)), stone, Vector3(sx, 0.27, 0)))
		gate.add_child(Mats.mesh(Mats.box(Vector3(0.6, 0.3, 0.6)), timber, Vector3(sx * 0.95, 3.5, 0), Vector3(0, 0, -sx * 9.0)))
		_static_box(gate, Vector3(0.7, 4.3, 0.7), Vector3(sx, 2.15, 0))
		# Lanterns hanging under the beam.
		var lx: float = sx * 0.78
		gate.add_child(Mats.mesh(Mats.cylinder(0.01, 0.01, 0.4, 4), timber, Vector3(lx, 3.7, 0)))
		gate.add_child(Mats.mesh(Mats.box(Vector3(0.22, 0.3, 0.22)), Mats.toon(Color(1.0, 0.86, 0.6), true, 0.01, Color(1.0, 0.72, 0.38) * 1.3), Vector3(lx, 3.38, 0)))
	gate.add_child(Mats.mesh(Mats.box(Vector3(9.0, 0.34, 0.4)), timber, Vector3(0, 4.05, 0)))
	gate.add_child(Mats.mesh(Mats.box(Vector3(8.0, 0.2, 0.24)), timber, Vector3(0, 3.55, 0)))
	gate.add_child(Mats.mesh(Mats.prism(Vector3(9.6, 0.55, 1.0)), Mats.prop(Color(0.72, 0.32, 0.26)), Vector3(0, 4.5, 0)))
	# Hanging sign with the town's name.
	for sx in [-0.95, 0.95]:
		gate.add_child(Mats.mesh(Mats.cylinder(0.012, 0.012, 0.35, 4), Mats.prop(Color(0.26, 0.26, 0.3), true, 0.01), Vector3(sx, 3.3, 0)))
	gate.add_child(Mats.mesh(Mats.box(Vector3(2.6, 0.62, 0.08)), Mats.prop(Color(0.62, 0.45, 0.3)), Vector3(0, 2.84, 0)))
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "Hearthstead"
		label.font_size = 64
		label.pixel_size = 0.0042
		label.modulate = Color(0.98, 0.93, 0.8)
		label.outline_modulate = Color(0.25, 0.16, 0.1)
		label.outline_size = 10
		label.position = Vector3(0, 2.84, 0.05 * face)
		label.rotation.y = 0.0 if face > 0.0 else PI
		gate.add_child(label)


static func _tree(parent: Node3D, pos: Vector3, s: float, leaf: Color) -> void:
	var t := Node3D.new()
	t.position = pos
	t.scale = Vector3.ONE * s
	t.rotation.y = pos.x * 0.37
	parent.add_child(t)
	var kind := "tree_c" if leaf.g > 0.6 and leaf.r < 0.45 else ("tree_a" if int(absf(pos.x * 7.0 + pos.z)) % 2 == 0 else "tree_b")
	_kit(t, kind + "_trunk", Mats.prop(Color(0.42, 0.3, 0.22), true, 0.03))
	_kit(t, kind + "_leaves", Mats.prop(leaf if kind != "tree_c" else leaf.darkened(0.2), true, 0.05))
	_static_cyl(parent, 0.35 * s, 3.0 * s, pos)
	_tree_spots.append(pos)


static func _blocked(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() < 36.0:
		return true
	if Vector2(p.x - ARENA.x, p.z - ARENA.z).length() < ARENA_R + 6.0:
		return true
	# The road from town to the arena.
	if p.z < -10.0 and p.z > ARENA.z + ARENA_R:
		var road_x := sin(p.z * 0.035) * 9.0
		if absf(p.x - road_x) < 6.0:
			return true
	return false


static func _nature(level: Node3D, rng: RandomNumberGenerator) -> void:
	var wild := Node3D.new()
	wild.name = "Wilds"
	level.add_child(wild)
	var leaves := [Color(0.3, 0.55, 0.28), Color(0.38, 0.62, 0.3), Color(0.5, 0.66, 0.3), Color(0.82, 0.6, 0.72)]
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 3000:
		tries += 1
		var p := Vector3(rng.randf_range(-170, 170), 0, rng.randf_range(-170, 110))
		if _blocked(p):
			continue
		var leaf: Color = leaves[rng.randi() % 3] if rng.randf() > 0.08 else leaves[3]
		_tree(wild, p, rng.randf_range(0.8, 1.5), leaf)
		placed += 1
	# Rocks
	var rock_mats := [Mats.prop(Color(0.6, 0.6, 0.62)), Mats.prop(Color(0.52, 0.53, 0.58))]
	for i in 70:
		var p := Vector3(rng.randf_range(-160, 160), 0, rng.randf_range(-170, 100))
		if _blocked(p) and Vector2(p.x, p.z).length() > 20.0:
			if rng.randf() > 0.15:
				continue
		if Vector2(p.x, p.z).length() < 22.0:
			continue
		var s := rng.randf_range(0.6, 2.2)
		var rock := Mats.mesh(Parts.get_mesh("rock_%d" % (i % 3)), rock_mats[i % 2], p + Vector3(0, s * 0.3, 0),
			Vector3(rng.randf_range(-15, 15), rng.randf_range(0, 360), rng.randf_range(-15, 15)), Vector3(s * 1.3, s * 0.8, s))
		wild.add_child(rock)
		if s > 1.0:
			var sb := StaticBody3D.new()
			sb.position = p + Vector3(0, s * 0.3, 0)
			var cs := CollisionShape3D.new()
			var sph := SphereShape3D.new()
			sph.radius = s * 0.85
			cs.shape = sph
			sb.add_child(cs)
			wild.add_child(sb)
	# Ruined walls in the wilds: cover for fights.
	var ruin := Mats.prop(Color(0.62, 0.6, 0.57))
	var ruins := [Vector3(-24, 0, -50), Vector3(26, 0, -64), Vector3(-30, 0, -96), Vector3(30, 0, -100), Vector3(-50, 0, -55)]
	for r in ruins:
		var rot := rng.randf_range(0, PI)
		var moss := Mats.prop(Color(0.42, 0.58, 0.3), true, 0.02)
		for k in 3:
			var v := rng.randi() % 3
			var h: float = [1.4, 2.4, 3.4][v]
			var off := Vector3(cos(rot), 0, sin(rot)) * (k - 1) * 2.2
			var seg := Node3D.new()
			seg.position = r + off
			seg.rotation.y = -rot
			wild.add_child(seg)
			_kit(seg, "ruin_wall_%d" % v, ruin)
			_kit(seg, "ruin_wall_%d_moss" % v, moss)
			_static_box(wild, Vector3(2.0, h, 0.8), r + off + Vector3(0, h * 0.5, 0), -rot)


## Undergrowth and wildflower meadows in the wilds (visual only).
static func _wild_decor(rng: RandomNumberGenerator) -> void:
	# Bushes at the feet of most trees.
	for t in _tree_spots:
		if Vector2(t.x, t.z).length() < 30.0:
			continue
		for k in rng.randi_range(0, 2):
			var a := rng.randf() * TAU
			var p := t + Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.6, 3.2)
			_decor_add("bush_%d" % rng.randi_range(0, 2), _leaf(rng), _xf(p, rng.randf() * TAU, rng.randf_range(0.7, 1.15)))
	# Loose bushes, and a few along the road edges.
	for i in 140:
		var p := Vector3(rng.randf_range(-175, 175), 0, rng.randf_range(-175, 115))
		if _blocked(p):
			continue
		_decor_add("bush_%d" % rng.randi_range(0, 2), _leaf(rng), _xf(p, rng.randf() * TAU, rng.randf_range(0.6, 1.2)))
	var z := -38.0
	while z > ARENA.z + ARENA_R + 4.0:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p := _road_at(z, side * rng.randf_range(4.6, 6.5))
		_decor_add("bush_%d" % rng.randi_range(0, 1), _leaf(rng), _xf(p, rng.randf() * TAU, rng.randf_range(0.55, 0.9)))
		z -= rng.randf_range(4.0, 9.0)
	# Meadows: patches of one or two flower colours.
	for i in 45:
		var c := Vector3(rng.randf_range(-150, 150), 0, rng.randf_range(-165, 100))
		if Vector2(c.x, c.z).length() < 34.0 or Vector2(c.x - ARENA.x, c.z - ARENA.z).length() < ARENA_R + 3.0:
			continue
		var col_a: Color = FLOWER_COLS[rng.randi() % FLOWER_COLS.size()]
		var col_b: Color = FLOWER_COLS[rng.randi() % FLOWER_COLS.size()]
		for k in rng.randi_range(6, 13):
			var p := c + Vector3(rng.randf_range(-4.5, 4.5), 0, rng.randf_range(-4.5, 4.5))
			if absf(p.x - sin(p.z * 0.035) * 9.0) < 3.8 and p.z < -14.0 and p.z > ARENA.z:
				continue
			_flowers(_xf(p, rng.randf() * TAU, rng.randf_range(0.75, 1.15)), col_a if rng.randf() < 0.7 else col_b)


## A dense forest just past the invisible walls, so the world ends in trees
## instead of an empty plain. One MultiMesh per tree part.
static func _forest_ring(rng: RandomNumberGenerator) -> void:
	var trunk := Mats.prop(Color(0.4, 0.29, 0.21), true, 0.03)
	var kinds := [["tree_a", Mats.prop(Color(0.29, 0.52, 0.27), true, 0.05)],
		["tree_b", Mats.prop(Color(0.36, 0.57, 0.28), true, 0.05)],
		["tree_c", Mats.prop(Color(0.21, 0.4, 0.25), true, 0.05)]]
	var placed := 0
	var tries := 0
	while placed < 1300 and tries < 20000:
		tries += 1
		var p := Vector3(rng.randf_range(-265, 265), 0, rng.randf_range(-265, 205))
		var edge := _outside_bounds(p)
		if edge < 3.0 or edge > 80.0:
			continue
		# Thin out the deep band a little so the edge reads as a tree line.
		if rng.randf() < edge / 160.0:
			continue
		var k: Array = kinds[2] if rng.randf() < 0.45 else kinds[rng.randi() % 2]
		var s := rng.randf_range(1.2, 2.1) * (1.0 + edge / 120.0)
		var xf := _xf(p, rng.randf() * TAU, s)
		_decor_add(String(k[0]) + "_trunk", trunk, xf)
		_decor_add(String(k[0]) + "_leaves", k[1], xf)
		placed += 1


## How far a point lies outside the walled playable area (0 inside).
static func _outside_bounds(p: Vector3) -> float:
	var dx := maxf(absf(p.x) - 185.0, 0.0)
	var dz := maxf(absf(p.z + 30.0) - 155.0, 0.0)
	return Vector2(dx, dz).length()


static func _horizon(level: Node3D, rng: RandomNumberGenerator) -> void:
	var far := Node3D.new()
	far.name = "Horizon"
	level.add_child(far)
	# The Spire: a colossal tiered tower rising beyond the wilds. Faceted
	# tiers with buttress fins, a darker band and a glowing seam at each floor
	# break, and rings of light floating around the crown.
	var spire_stone := Mats.toon(Color(0.84, 0.86, 0.92), false, 0.0, Color(0, 0, 0), 0.4)
	var spire_dark := Mats.toon(Color(0.6, 0.64, 0.76), false, 0.0, Color(0, 0, 0), 0.3)
	var spire_glow := Mats.toon(GameData.UI_ACCENT, false, 0.0, GameData.UI_ACCENT * 1.2)
	var base := Vector3(60, 0, -720)
	var y := 0.0
	var r := 70.0
	for i in 9:
		var h := 110.0 - i * 6.0
		var top_r := r * 0.9
		far.add_child(Mats.mesh(Mats.cylinder(top_r, r, h, 12), spire_stone, base + Vector3(0, y + h * 0.5, 0)))
		far.add_child(Mats.mesh(Mats.cylinder(top_r * 1.04, top_r * 1.06, 7.0, 12), spire_dark, base + Vector3(0, y + h - 3.5, 0)))
		far.add_child(Mats.mesh(Mats.cylinder(top_r * 1.07, top_r * 1.07, 1.6, 24), spire_glow, base + Vector3(0, y + h + 0.6, 0)))
		# Buttress fins, offset on every other tier.
		for k in 6:
			var a := TAU * (k + 0.5 * (i % 2)) / 6.0
			var fr := (r + top_r) * 0.5
			var fin := Mats.mesh(Mats.box(Vector3(r * 0.09, h * 0.82, r * 0.22)), spire_dark,
				base + Vector3(sin(a) * fr, y + h * 0.45, cos(a) * fr), Vector3(rad_to_deg(-atan((r - top_r) / h)), rad_to_deg(a), 0))
			far.add_child(fin)
		y += h + 2.0
		r *= 0.86
	far.add_child(Mats.mesh(Mats.cylinder(0.0, r, 110.0, 12), spire_stone, base + Vector3(0, y + 55.0, 0)))
	for k in 3:
		var ring := Mats.mesh(Mats.torus(r * (1.5 + k * 0.45) - 2.0, r * (1.5 + k * 0.45)), spire_glow,
			base + Vector3(0, y - 30.0 + k * 34.0, 0), Vector3(4.0 - k * 3.0, k * 40.0, 3.0 + k * 2.0))
		far.add_child(ring)
	# Rolling hills between the forest and the mountains.
	var hill_mats := [Mats.toon(Color(0.33, 0.52, 0.31), false, 0.0, Color(0, 0, 0), 0.12),
		Mats.toon(Color(0.38, 0.56, 0.32), false, 0.0, Color(0, 0, 0), 0.12)]
	for i in 24:
		var ang := TAU * i / 24.0 + rng.randf_range(-0.06, 0.06)
		var k := i % 3
		var w: float = [60.0, 85.0, 110.0][k] * rng.randf_range(0.85, 1.15)
		var dir := Vector3(sin(ang), 0, cos(ang))
		var d := 200.0
		while _outside_bounds(dir * d) < w * 0.85 + 45.0:
			d += 5.0
		var hill := Mats.mesh(Parts.get_mesh("hill_%d" % k), hill_mats[i % 2], dir * d + Vector3(0, -2.0, 0),
			Vector3(0, rng.randf_range(0, 360), 0), Vector3(w / [60.0, 85.0, 110.0][k], rng.randf_range(0.8, 1.2), w / [60.0, 85.0, 110.0][k]))
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.add_child(hill)
	# Mountains ringing the lowlands (Blender-made, rock and snow parts).
	var rock := Mats.toon(Color(0.5, 0.55, 0.66), false, 0.0, Color(0, 0, 0), 0.2)
	var snow := Mats.toon(Color(0.95, 0.97, 1.0), false, 0.0, Color(0, 0, 0), 0.2)
	for i in 26:
		var ang := TAU * i / 26.0 + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(430, 580)
		var p := Vector3(sin(ang) * dist, 0, cos(ang) * dist)
		if p.distance_to(base) < 180.0:
			continue
		var h := rng.randf_range(120, 230)
		var w := rng.randf_range(110, 170)
		var k := rng.randi() % 3
		var rot := Vector3(0, rng.randf_range(0, 360), 0)
		var scl := Vector3(w, h, w)
		for part in [["_rock", rock], ["_snow", snow]]:
			var mi := Mats.mesh(Parts.get_mesh("mountain_%d%s" % [k, part[0]]), part[1], p + Vector3(0, -6.0, 0), rot, scl)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			far.add_child(mi)
	# Big soft anime clouds.
	var cloud := Mats.toon(Color(1, 1, 1), false, 0.0, Color(0.2, 0.22, 0.26), 0.5)
	for i in 18:
		var ang := rng.randf_range(0, TAU)
		var dist := rng.randf_range(260, 620)
		var c := Vector3(sin(ang) * dist, rng.randf_range(150, 230), cos(ang) * dist)
		for k in 5:
			var off := Vector3(rng.randf_range(-40, 40), rng.randf_range(-6, 8), rng.randf_range(-20, 20))
			var s := rng.randf_range(18, 34)
			far.add_child(Mats.mesh(Mats.sphere(1.0, 12, 8), cloud, c + off, Vector3.ZERO, Vector3(s * 1.6, s * 0.7, s)))


static func _bounds(level: Node3D) -> void:
	var b := 185.0
	_static_box(level, Vector3(2 * b, 30, 2), Vector3(0, 15, -b))
	_static_box(level, Vector3(2 * b, 30, 2), Vector3(0, 15, 125))
	_static_box(level, Vector3(2, 30, 2 * b), Vector3(-b, 15, -30))
	_static_box(level, Vector3(2, 30, 2 * b), Vector3(b, 15, -30))


## Grass blades in 32 m chunks so the camera culls what it can't see and far
## chunks drop out (the ground underneath is painted the same colour).
static func _grass(level: Node3D, rng: RandomNumberGenerator) -> void:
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
	gm.set_shader_parameter("noise_tex", _noise_tex())
	const CHUNK := 32.0
	var chunks := {}
	# Dense around town, the road and the camps; lighter out to the walls.
	var areas := [[Rect2(-70, -112, 140, 160), 75000], [Rect2(-125, -165, 250, 250), 45000],
		[Rect2(-186, -186, 372, 312), 45000]]
	for area in areas:
		var rect: Rect2 = area[0]
		for n in int(area[1]):
			var p := Vector3(rect.position.x + rng.randf() * rect.size.x, 0, rect.position.y + rng.randf() * rect.size.y)
			if not _grass_ok(p):
				continue
			var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
			if not chunks.has(key):
				chunks[key] = []
			var s := rng.randf_range(0.6, 1.1)
			var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).rotated(Vector3(1, 0, 0), rng.randf_range(-0.2, 0.2))
			basis = basis.scaled(Vector3(s, s * rng.randf_range(0.75, 1.25), s))
			chunks[key].append(Transform3D(basis, p))
	var grass := Node3D.new()
	grass.name = "Grass"
	level.add_child(grass)
	for key in chunks:
		var xfs: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = blade
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			var tint := rng.randf_range(0.88, 1.1)
			mm.set_instance_color(i, Color(tint, tint * rng.randf_range(0.96, 1.04), tint))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = gm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 95.0
		mmi.visibility_range_end_margin = 8.0
		grass.add_child(mmi)


static func _grass_ok(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() < 15.8:
		return false
	if Vector2(p.x - ARENA.x, p.z - ARENA.z).length() < ARENA_R + 0.5:
		return false
	if p.z < -14.0 and p.z > ARENA.z + ARENA_R - 2.0 and absf(p.x - sin(p.z * 0.035) * 9.0) < 3.2:
		return false
	return not _on_footpath(p, 0.8)
