class_name WorldBuilder
## Builds the phase 1 map from code: sky and light, Hearthstead's plaza, the
## wilds, the Hollow Warden's arena and the Spire on the horizon. Placeholder
## geometry until the Blender-made kit replaces it; layout and collision stay.

const SAFE_R := GameData.SAFE_ZONE_RADIUS
const ARENA := Vector3(0, 0, -120)
const ARENA_R := 22.0


static func build(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208
	var level := Node3D.new()
	level.name = "Level"
	root.add_child(level)
	_environment(level)
	_ground(level)
	_town(level, rng)
	_arena(level, rng)
	_nature(level, rng)
	_horizon(level, rng)
	_bounds(level)
	if DisplayServer.get_name() != "headless":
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
	var noise := FastNoiseLite.new()
	noise.frequency = 0.01
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.seamless = true
	tex.width = 512
	tex.height = 512
	mat.set_shader_parameter("noise_tex", tex)
	mat.set_shader_parameter("plaza_radius", 15.0)
	mat.set_shader_parameter("arena_center", Vector2(ARENA.x, ARENA.z))
	mat.set_shader_parameter("arena_radius", ARENA_R)
	var mi := Mats.mesh(plane, mat)
	mi.name = "Ground"
	level.add_child(mi)
	_static_box(level, Vector3(900, 2, 900), Vector3(0, -1, 0))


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
	var count := 11
	for i in count:
		var ang := deg_to_rad(40.0 + (280.0 / float(count - 1)) * i) + rng.randf_range(-0.05, 0.05)
		# angle measured from north (-Z), clockwise
		var r := rng.randf_range(27.0, 31.0)
		var pos := Vector3(sin(ang) * r, 0, -cos(ang) * r)
		var w := rng.randf_range(5.0, 7.0)
		var d := rng.randf_range(5.0, 6.5)
		var h := rng.randf_range(3.6, 5.0)
		var house := Node3D.new()
		house.position = pos
		house.rotation.y = -ang + PI
		town.add_child(house)
		var wc: Color = wall_cols[i % wall_cols.size()]
		var rc: Color = roof_cols[i % roof_cols.size()]
		house.add_child(Mats.mesh(Mats.box(Vector3(w, h, d)), Mats.prop(wc), Vector3(0, h * 0.5, 0)))
		house.add_child(Mats.mesh(Mats.box(Vector3(w + 0.2, 0.4, d + 0.2)), Mats.prop(Color(0.45, 0.36, 0.3)), Vector3(0, 0.2, 0)))
		house.add_child(Mats.mesh(Mats.prism(Vector3(w + 1.0, 2.4, d + 0.8)), Mats.prop(rc), Vector3(0, h + 1.2, 0)))
		house.add_child(Mats.mesh(Mats.box(Vector3(1.2, 2.1, 0.2)), Mats.prop(Color(0.4, 0.28, 0.2)), Vector3(0, 1.05, -d * 0.5 - 0.05)))
		var win := Mats.toon(Color(1.0, 0.85, 0.55), false, 0.0, Color(1.0, 0.72, 0.35) * 0.8)
		for sx in [-1.0, 1.0]:
			house.add_child(Mats.mesh(Mats.box(Vector3(0.9, 0.9, 0.1)), win, Vector3(sx * w * 0.3, h * 0.6, -d * 0.5 - 0.05)))
		house.add_child(Mats.mesh(Mats.box(Vector3(0.7, 1.6, 0.7)), Mats.prop(Color(0.6, 0.58, 0.56)), Vector3(w * 0.3, h + 1.6, d * 0.15)))
		_static_box(town, Vector3(w, h, d), pos + Vector3(0, h * 0.5, 0), house.rotation.y)

	# Market stalls inside the plaza edge.
	var cloth := [Color(0.9, 0.42, 0.36), Color(0.36, 0.62, 0.86), Color(0.96, 0.78, 0.36), Color(0.5, 0.75, 0.5)]
	for i in 4:
		var ang := deg_to_rad(110.0 + i * 45.0)
		var pos := Vector3(sin(ang) * 12.5, 0, -cos(ang) * 12.5)
		var st := Node3D.new()
		st.position = pos
		st.rotation.y = -ang + PI
		town.add_child(st)
		var wood := Mats.prop(Color(0.55, 0.4, 0.28))
		st.add_child(Mats.mesh(Mats.box(Vector3(2.6, 0.9, 1.2)), wood, Vector3(0, 0.45, 0)))
		for sx in [-1.2, 1.2]:
			for sz in [-0.55, 0.55]:
				st.add_child(Mats.mesh(Mats.cylinder(0.05, 0.05, 2.4, 6), wood, Vector3(sx, 1.2, sz)))
		st.add_child(Mats.mesh(Mats.prism(Vector3(3.0, 0.6, 1.6)), Mats.prop(cloth[i]), Vector3(0, 2.6, 0)))
		for k in 3:
			st.add_child(Mats.mesh(Mats.sphere(0.16, 8, 6), Mats.prop(cloth[(i + k + 1) % 4], true, 0.01),
				Vector3(-0.7 + k * 0.7, 1.05, 0)))
		_static_box(town, Vector3(2.6, 1.0, 1.2), pos + Vector3(0, 0.5, 0), st.rotation.y)

	# Lamp posts along the plaza edge.
	for i in 6:
		var ang := deg_to_rad(30.0 + i * 60.0)
		var pos := Vector3(sin(ang) * 16.5, 0, -cos(ang) * 16.5)
		var iron := Mats.prop(Color(0.22, 0.22, 0.26))
		town.add_child(Mats.mesh(Mats.cylinder(0.08, 0.12, 3.2, 8), iron, pos + Vector3(0, 1.6, 0)))
		var lamp_mat := Mats.toon(Color(1.0, 0.86, 0.6), false, 0.0, Color(1.0, 0.75, 0.4) * 1.4)
		town.add_child(Mats.mesh(Mats.sphere(0.22, 10, 8), lamp_mat, pos + Vector3(0, 3.3, 0)))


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
		arena.add_child(Mats.mesh(Mats.box(Vector3(1.6, h, 1.6)), stone, p + Vector3(0, h * 0.5, 0), Vector3(0, rad_to_deg(ang), rng.randf_range(-4, 4))))
		arena.add_child(Mats.mesh(Mats.box(Vector3(2.0, 0.5, 2.0)), dark, p + Vector3(0, 0.25, 0), Vector3(0, rad_to_deg(ang), 0)))
		_static_box(arena, Vector3(1.6, h, 1.6), p + Vector3(0, h * 0.5, 0), ang)
	# Gate arch on the south side (toward town).
	var gate_z := ARENA_R + 0.5
	for sx in [-3.2, 3.2]:
		arena.add_child(Mats.mesh(Mats.box(Vector3(1.4, 8.0, 1.4)), stone, Vector3(sx, 4.0, gate_z)))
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


static func _tree(parent: Node3D, pos: Vector3, s: float, leaf: Color) -> void:
	var t := Node3D.new()
	t.position = pos
	t.scale = Vector3.ONE * s
	t.rotation.y = pos.x * 0.37
	parent.add_child(t)
	var bark := Mats.prop(Color(0.42, 0.3, 0.22), true, 0.03)
	t.add_child(Mats.mesh(Mats.cylinder(0.22, 0.36, 3.4, 8), bark, Vector3(0, 1.7, 0)))
	var lm := Mats.prop(leaf, true, 0.05)
	var lm2 := Mats.prop(leaf.lightened(0.12), true, 0.05)
	t.add_child(Mats.mesh(Mats.sphere(1.7, 10, 7), lm, Vector3(0, 4.1, 0), Vector3.ZERO, Vector3(1, 0.85, 1)))
	t.add_child(Mats.mesh(Mats.sphere(1.25, 10, 7), lm2, Vector3(0.9, 4.9, 0.3)))
	t.add_child(Mats.mesh(Mats.sphere(1.15, 10, 7), lm2, Vector3(-0.8, 4.7, -0.5)))
	t.add_child(Mats.mesh(Mats.sphere(1.0, 10, 7), lm, Vector3(0.1, 5.6, -0.1)))
	_static_cyl(parent, 0.35 * s, 3.0 * s, pos)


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
		var rock := Mats.mesh(Mats.sphere(1.0, 7, 4), rock_mats[i % 2], p + Vector3(0, s * 0.3, 0),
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
	var ruin := Mats.prop(Color(0.7, 0.68, 0.64))
	var ruins := [Vector3(-24, 0, -50), Vector3(26, 0, -64), Vector3(-30, 0, -96), Vector3(30, 0, -100), Vector3(-50, 0, -55)]
	for r in ruins:
		var rot := rng.randf_range(0, PI)
		for k in 3:
			var h := rng.randf_range(1.2, 3.6)
			var off := Vector3(cos(rot), 0, sin(rot)) * (k - 1) * 2.2
			wild.add_child(Mats.mesh(Mats.box(Vector3(2.0, h, 0.8)), ruin, r + off + Vector3(0, h * 0.5, 0), Vector3(0, -rad_to_deg(rot), 0)))
			_static_box(wild, Vector3(2.0, h, 0.8), r + off + Vector3(0, h * 0.5, 0), -rot)


static func _horizon(level: Node3D, rng: RandomNumberGenerator) -> void:
	var far := Node3D.new()
	far.name = "Horizon"
	level.add_child(far)
	# The Spire: a colossal tower rising beyond the wilds.
	var spire_stone := Mats.toon(Color(0.82, 0.84, 0.9), false, 0.0, Color(0, 0, 0), 0.4)
	var spire_glow := Mats.toon(GameData.UI_ACCENT, false, 0.0, GameData.UI_ACCENT * 1.2)
	var base := Vector3(60, 0, -720)
	var y := 0.0
	var r := 70.0
	for i in 9:
		var h := 110.0 - i * 6.0
		far.add_child(Mats.mesh(Mats.cylinder(r * 0.9, r, h, 24), spire_stone, base + Vector3(0, y + h * 0.5, 0)))
		far.add_child(Mats.mesh(Mats.cylinder(r * 0.93, r * 0.93, 2.5, 24), spire_glow, base + Vector3(0, y + h + 1.2, 0)))
		y += h + 2.5
		r *= 0.86
	far.add_child(Mats.mesh(Mats.cylinder(0.0, r, 90.0, 24), spire_stone, base + Vector3(0, y + 45.0, 0)))
	# Mountains ringing the lowlands.
	var rock := Mats.toon(Color(0.52, 0.58, 0.7), false, 0.0, Color(0, 0, 0), 0.2)
	var snow := Mats.toon(Color(0.95, 0.97, 1.0), false)
	for i in 26:
		var ang := TAU * i / 26.0 + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(420, 560)
		var p := Vector3(sin(ang) * dist, 0, cos(ang) * dist)
		if p.distance_to(base) < 180.0:
			continue
		var h := rng.randf_range(110, 220)
		var w := rng.randf_range(90, 150)
		far.add_child(Mats.mesh(Mats.cylinder(0.0, w, h, 7), rock, p + Vector3(0, h * 0.5 - 5.0, 0), Vector3(0, rng.randf_range(0, 360), 0)))
		far.add_child(Mats.mesh(Mats.cylinder(0.0, w * 0.32, h * 0.32, 7), snow, p + Vector3(0, h - 5.0 - h * 0.16 + 0.5, 0)))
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


static func _grass(level: Node3D, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.07
	var h := 0.55
	var verts := [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(-w * 0.6, h * 0.55, 0), Vector3(w * 0.6, h * 0.55, 0), Vector3(0, h, 0)]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0.45), Vector2(1, 0.45), Vector2(0.5, 0)]
	for idx in [0, 2, 1, 1, 2, 3, 2, 4, 3]:
		st.set_uv(uvs[idx])
		st.set_normal(Vector3.UP)
		st.add_vertex(verts[idx])
	var blade := st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade
	var count := 42000
	mm.instance_count = count
	var n := 0
	var tries := 0
	while n < count and tries < count * 3:
		tries += 1
		var p := Vector3(rng.randf_range(-110, 110), 0, rng.randf_range(-150, 70))
		var rr := Vector2(p.x, p.z).length()
		if rr < 16.0:
			continue
		if Vector2(p.x - ARENA.x, p.z - ARENA.z).length() < ARENA_R + 0.5:
			continue
		if p.z < -14.0 and p.z > ARENA.z + ARENA_R - 2.0 and absf(p.x - sin(p.z * 0.035) * 9.0) < 3.4:
			continue
		var s := rng.randf_range(0.7, 1.5)
		var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		mm.set_instance_transform(n, Transform3D(basis, p))
		var tint := rng.randf_range(0.85, 1.1)
		mm.set_instance_color(n, Color(tint, tint * rng.randf_range(0.95, 1.05), tint))
		n += 1
	mm.visible_instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/grass.gdshader")
	mmi.material_override = gm
	mmi.visibility_range_end = 0.0
	level.add_child(mmi)
