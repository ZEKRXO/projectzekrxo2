class_name Dungeon
## The Hollow: Floor 1's secret boss dungeon, reached through the archway
## behind the falls at the Silverrun's spring. It is built far below the
## floor (out of sight of the world) and entered by stepping through the
## archway, which carries you down.
##
## Arrival cave -> passage -> the Hall of Roots (wolves and sporecaps) ->
## sealed gate -> passage -> the Crystal Gallery (slimes, wolves, boars) ->
## sealed gate -> the long stair hall -> the Warden's chamber, a round hall
## where the Hollow Warden waits. A gate opens once every monster of the
## room before it is dead. When the Warden falls a way back to the surface
## opens in the chamber, and the first clear on a Shard opens the Spire's
## gate for everyone (see World).
##
## Collision is built on every peer (the server needs it for monsters);
## looks only on clients. Local coordinates: x east, z north is negative,
## floor at y = 0.

const ORIGIN := Vector3(2600, -800, 0)
const ARRIVE := Vector3(0, 0.3, 1.5)
const EXIT := Vector3(0, 0, 4.6)                 # the way back up, in the arrival cave
const BOSS_C := Vector3(0, 0, -128)
const BOSS_R := 24.0
const BOSS_EXIT := Vector3(0, 0, -149)           # opens when the Warden falls
const GATE_Z := [-46.0, -88.0]
const GATE_HALF := [2.5, 3.0]
const ROOM_NAMES := ["the Hall of Roots", "the Crystal Gallery", "the Warden's Chamber"]

## [kind, local position, room]. Room 0 opens gate 0, room 1 gate 1; room 2
## is the boss.
const SPAWNS := [
	["wolf", Vector3(-6, 0, -33), 0], ["wolf", Vector3(6, 0, -35), 0],
	["sporecap", Vector3(-8, 0, -42), 0], ["sporecap", Vector3(8, 0, -27), 0],
	["slime", Vector3(-1.2, 0, -54), 1], ["slime", Vector3(1.2, 0, -57), 1],
	["thorn_slime", Vector3(-8, 0, -70), 1], ["thorn_slime", Vector3(8, 0, -80), 1],
	["wolf", Vector3(0, 0, -76), 1], ["boar", Vector3(-9, 0, -83), 1], ["boar", Vector3(9, 0, -68), 1],
	["warden", BOSS_C, 2],
]

## Rectangular rooms and passages: [x0, x1, z0, z1, height, openings]
## where openings are [side, centre x/z, half width] on the walls.
const ROOMS := [
	[-7.0, 7.0, -6.0, 6.0, 6.0, [["n", 0.0, 2.5]]],                               # arrival cave
	[-2.5, 2.5, -22.0, -6.0, 4.5, [["n", 0.0, 2.5], ["s", 0.0, 2.5]]],            # first passage
	[-12.0, 12.0, -46.0, -22.0, 9.0, [["s", 0.0, 2.5], ["n", 0.0, 2.5]]],         # Hall of Roots
	[-2.5, 2.5, -62.0, -46.0, 4.5, [["n", 0.0, 2.5], ["s", 0.0, 2.5]]],           # second passage
	[-14.0, 14.0, -88.0, -62.0, 10.0, [["s", 0.0, 2.5], ["n", 0.0, 3.0]]],        # Crystal Gallery
	[-3.0, 3.0, -104.0, -88.0, 7.0, [["n", 0.0, 3.0], ["s", 0.0, 3.0]]],          # stair hall
]

static var gates: Array = []          # Node3D per gate (bars + veil + body)
static var boss_exit_node: Node3D     # the way out of the boss chamber (shown once the Warden falls)
static var _mats := {}


static func contains(p: Vector3) -> bool:
	return p.y < ORIGIN.y + 120.0 and p.y > ORIGIN.y - 60.0


## Which room a point is in (-1 outside them), for the HUD.
static func room_name(p: Vector3) -> String:
	var l := p - ORIGIN
	if Vector2(l.x - BOSS_C.x, l.z - BOSS_C.z).length() < BOSS_R + 1.0:
		return ROOM_NAMES[2]
	if l.z < -62.0 and l.z > -88.0:
		return ROOM_NAMES[1]
	if l.z < -22.0 and l.z > -46.0:
		return ROOM_NAMES[0]
	return "the Hollow"


static func build(parent: Node3D, visual: bool) -> void:
	gates.clear()
	var root := Node3D.new()
	root.name = "Hollow"
	root.position = ORIGIN
	parent.add_child(root)
	var body := StaticBody3D.new()
	body.name = "Rock"
	root.add_child(body)
	for r: Array in ROOMS:
		_room(root, body, r, visual)
	_boss_chamber(root, body, visual)
	# The Hall of Roots' four pillars.
	for p: Vector3 in [Vector3(-6, 0, -28), Vector3(6, 0, -28), Vector3(-6, 0, -40), Vector3(6, 0, -40)]:
		_box(root, body, Vector3(1.6, 9.0, 1.6), p + Vector3(0, 4.5, 0), "trim", visual)
	for g in 2:
		gates.append(_gate(root, g, visual))
	if visual:
		_dress(root)
	boss_exit_node = _portal(root, BOSS_EXIT, visual, false)
	_portal(root, EXIT, visual, true)


# ---------------------------------------------------------------- materials

static func _mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	match kind:
		"wall", "ceiling":
			m.albedo_texture = load("res://assets/textures/ground_rock_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/textures/ground_rock_normal.png")
			m.albedo_color = Color(0.62, 0.6, 0.58) if kind == "wall" else Color(0.4, 0.39, 0.38)
			m.uv1_scale = Vector3(0.22, 0.22, 0.22)
			m.roughness = 0.92
		"floor":
			m.albedo_texture = load("res://assets/textures/ground_cobble_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/textures/ground_cobble_normal.png")
			m.albedo_color = Color(0.6, 0.58, 0.55)
			m.uv1_scale = Vector3(0.24, 0.24, 0.24)
			m.roughness = 0.85
		"trim":
			m.albedo_texture = load("res://assets/textures/ground_rock_albedo.jpg")
			m.normal_enabled = true
			m.normal_texture = load("res://assets/textures/ground_rock_normal.png")
			m.albedo_color = Color(0.5, 0.49, 0.5)
			m.uv1_scale = Vector3(0.5, 0.5, 0.5)
			m.roughness = 0.8
		"iron":
			m.albedo_color = Color(0.16, 0.16, 0.18)
			m.metallic = 0.85
			m.roughness = 0.45
		"wood":
			m.albedo_color = Color(0.3, 0.2, 0.13)
			m.roughness = 0.9
		"flame":
			m.albedo_color = Color(1.0, 0.6, 0.25)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.55, 0.2)
			m.emission_energy_multiplier = 6.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"veil":
			m.albedo_color = Color(0.4, 0.95, 0.9, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true
			m.emission = Color(0.3, 0.9, 0.85)
			m.emission_energy_multiplier = 2.5
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"crystal", "crystal_teal":
			var col := Color(0.62, 0.45, 1.0) if kind == "crystal" else Color(0.35, 1.0, 0.9)
			m.albedo_color = col * 0.6
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 2.2
			m.roughness = 0.15
			m.metallic_specular = 0.8
		"rune":
			m.albedo_color = Color(0.35, 1.0, 0.9)
			m.emission_enabled = true
			m.emission = Color(0.35, 1.0, 0.9)
			m.emission_energy_multiplier = 3.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if kind in ["wall", "ceiling", "floor", "trim"]:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[kind] = m
	return m


static func _box(root: Node3D, body: StaticBody3D, size: Vector3, at: Vector3, kind: String, visual: bool, solid := true) -> void:
	if solid and body:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = at
		body.add_child(cs)
	if visual:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = _mat(kind)
		mi.position = at
		root.add_child(mi)


# ---------------------------------------------------------------- rooms

## A room: floor, ceiling and four walls with openings cut in them.
static func _room(root: Node3D, body: StaticBody3D, r: Array, visual: bool) -> void:
	var x0: float = r[0]
	var x1: float = r[1]
	var z0: float = r[2]
	var z1: float = r[3]
	var h: float = r[4]
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w := x1 - x0
	var d := z1 - z0
	# Floors and ceilings stop at the room's ends (where passages join) so
	# neighbouring slabs never overlap and flicker.
	_box(root, body, Vector3(w + 2.0, 1.0, d), Vector3(cx, -0.5, cz), "floor", visual)
	_box(root, body, Vector3(w + 2.0, 1.0, d), Vector3(cx, h + 0.5, cz), "ceiling", visual)
	var holes: Array = r[5]
	for side in ["n", "s", "e", "w"]:
		var along_x: bool = side in ["n", "s"]
		var lo := x0 if along_x else z0
		var hi := x1 if along_x else z1
		var fixed: float = (z0 if side == "n" else z1) if along_x else (x1 if side == "e" else x0)
		var cuts: Array = []
		for o: Array in holes:
			if o[0] == side:
				cuts.append([float(o[1]) - float(o[2]), float(o[1]) + float(o[2])])
		cuts.sort_custom(func(a, b): return a[0] < b[0])
		var start := lo - 1.0
		for cut: Array in cuts:
			_wall_piece(root, body, along_x, fixed, start, float(cut[0]), h, visual)
			# Lintel over the opening.
			var lw := float(cut[1]) - float(cut[0])
			var lh := 4.2 if h > 5.0 else h
			if h > lh + 0.1:
				var mid := (float(cut[0]) + float(cut[1])) * 0.5
				var lsize := Vector3(lw, h - lh, 1.0) if along_x else Vector3(1.0, h - lh, lw)
				var lat := Vector3(mid, lh + (h - lh) * 0.5, fixed) if along_x else Vector3(fixed, lh + (h - lh) * 0.5, mid)
				_box(root, body, lsize, lat, "wall", visual)
			start = float(cut[1])
		_wall_piece(root, body, along_x, fixed, start, hi + 1.0, h, visual)


static func _wall_piece(root: Node3D, body: StaticBody3D, along_x: bool, fixed: float, a: float, b: float, h: float, visual: bool) -> void:
	if b - a < 0.05:
		return
	var mid := (a + b) * 0.5
	if along_x:
		_box(root, body, Vector3(b - a, h, 1.0), Vector3(mid, h * 0.5, fixed), "wall", visual)
	else:
		_box(root, body, Vector3(1.0, h, b - a), Vector3(fixed, h * 0.5, mid), "wall", visual)


## The Warden's chamber: a round hall with a ring of pillars and a domed
## crystal roof.
static func _boss_chamber(root: Node3D, body: StaticBody3D, visual: bool) -> void:
	var c := BOSS_C
	var h := 16.0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = BOSS_R + 1.5
	cyl.height = 1.0
	cs.shape = cyl
	cs.position = c + Vector3(0, -0.51, 0)
	body.add_child(cs)
	var cs2 := CollisionShape3D.new()
	cs2.shape = cyl
	cs2.position = c + Vector3(0, h + 0.5, 0)
	body.add_child(cs2)
	if visual:
		for y: float in [-0.5, h + 0.5]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = BOSS_R + 1.5
			cm.bottom_radius = BOSS_R + 1.5
			cm.height = 1.0
			cm.radial_segments = 48
			mi.mesh = cm
			mi.material_override = _mat("floor" if y < 0.0 else "ceiling")
			mi.position = c + Vector3(0, y - 0.01, 0)
			root.add_child(mi)
	var n := 24
	var seg := TAU * (BOSS_R + 0.6) / n + 0.4
	for k in n:
		var a := TAU * (k + 0.5) / n
		var dir := Vector3(sin(a), 0, cos(a))      # k at the entrance (+z) is skipped
		if dir.z > 0.97:
			continue
		var at := c + dir * (BOSS_R + 0.6) + Vector3(0, h * 0.5, 0)
		var basis := Basis(Vector3.UP, a)
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(seg, h, 1.2)
		shape.shape = bs
		shape.transform = Transform3D(basis, at)
		body.add_child(shape)
		if visual:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(seg, h, 1.2)
			mi.mesh = bm
			mi.material_override = _mat("wall")
			mi.transform = Transform3D(basis, at)
			root.add_child(mi)
	# The lintel over the way in.
	_box(root, body, Vector3(6.6, h - 7.0, 1.2), c + Vector3(0, 7.0 + (h - 7.0) * 0.5, BOSS_R + 0.6), "wall", visual)
	# A ring of pillars.
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		var at := c + Vector3(sin(a), 0, cos(a)) * (BOSS_R - 5.0)
		var pc := CollisionShape3D.new()
		var pcyl := CylinderShape3D.new()
		pcyl.radius = 1.1
		pcyl.height = h
		pc.shape = pcyl
		pc.position = at + Vector3(0, h * 0.5, 0)
		body.add_child(pc)
		if visual:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.95
			cm.bottom_radius = 1.15
			cm.height = h
			cm.radial_segments = 12
			mi.mesh = cm
			mi.material_override = _mat("trim")
			mi.position = at + Vector3(0, h * 0.5, 0)
			root.add_child(mi)


# ---------------------------------------------------------------- gates

static func _gate(root: Node3D, g: int, visual: bool) -> Node3D:
	var z: float = GATE_Z[g]
	var hw: float = GATE_HALF[g]
	var gate := Node3D.new()
	gate.name = "Gate%d" % g
	gate.position = Vector3(0, 0, z)
	root.add_child(gate)
	var body := StaticBody3D.new()
	body.name = "Body"
	gate.add_child(body)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(hw * 2.0, 4.2, 0.8)
	cs.shape = bs
	cs.position = Vector3(0, 2.1, 0)
	body.add_child(cs)
	if visual:
		var bars := Node3D.new()
		bars.name = "Bars"
		gate.add_child(bars)
		var n := int(hw * 2.0 / 0.42)
		for k in n + 1:
			var x := -hw + 0.21 + k * (hw * 2.0 - 0.42) / float(maxi(n, 1))
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.05
			cm.bottom_radius = 0.06
			cm.height = 4.2
			cm.radial_segments = 6
			mi.mesh = cm
			mi.material_override = _mat("iron")
			mi.position = Vector3(x, 2.1, 0)
			bars.add_child(mi)
		for y: float in [0.9, 2.4, 3.8]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(hw * 2.0, 0.12, 0.14)
			mi.mesh = bm
			mi.material_override = _mat("iron")
			mi.position = Vector3(0, y, 0)
			bars.add_child(mi)
		var veil := MeshInstance3D.new()
		veil.name = "Veil"
		var q := QuadMesh.new()
		q.size = Vector2(hw * 2.0, 4.2)
		veil.mesh = q
		veil.material_override = _mat("veil")
		veil.position = Vector3(0, 2.1, 0.12)
		veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(veil)
		var light := OmniLight3D.new()
		light.name = "Glow"
		light.light_color = Color(0.35, 1.0, 0.9)
		light.light_energy = 1.2
		light.omni_range = 6.0
		light.position = Vector3(0, 2.2, 0.8)
		gate.add_child(light)
	return gate


## Open or close a gate. Animated on clients when `animate`.
static func set_gate(g: int, open: bool, animate := true) -> void:
	if g < 0 or g >= gates.size():
		return
	var gate: Node3D = gates[g]
	if not is_instance_valid(gate):
		return
	var cs := gate.get_node("Body").get_child(0) as CollisionShape3D
	cs.set_deferred("disabled", open)
	var bars := gate.get_node_or_null("Bars") as Node3D
	var veil := gate.get_node_or_null("Veil") as Node3D
	var glow := gate.get_node_or_null("Glow") as Node3D
	if veil:
		veil.visible = not open
	if glow:
		glow.visible = not open
	if bars:
		var to := Vector3(0, -4.3 if open else 0.0, 0)
		if animate and gate.is_inside_tree():
			var tw := gate.create_tween()
			tw.tween_property(bars, "position", to, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		else:
			bars.position = to


# ---------------------------------------------------------------- portals

## A ring of light set in the floor: the way back to the surface.
static func _portal(root: Node3D, at: Vector3, visual: bool, shown: bool) -> Node3D:
	var p := Node3D.new()
	p.name = "Portal"
	p.position = at
	p.visible = shown
	root.add_child(p)
	if not visual:
		return p
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.35
	tm.rings = 32
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = _mat("rune")
	ring.position = Vector3(0, 0.05, 0)
	p.add_child(ring)
	var col := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.15
	cyl.height = 3.2
	cyl.cap_top = false
	cyl.cap_bottom = false
	col.mesh = cyl
	col.material_override = _mat("veil")
	col.position = Vector3(0, 1.6, 0)
	col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(col)
	var light := OmniLight3D.new()
	light.light_color = Color(0.35, 1.0, 0.9)
	light.light_energy = 2.0
	light.omni_range = 9.0
	light.position = Vector3(0, 1.6, 0)
	p.add_child(light)
	return p


# ---------------------------------------------------------------- dressing

## Torches, roots, crystals and braziers (clients only).
static func _dress(root: Node3D) -> void:
	var flick := Flicker.new()
	flick.name = "Flicker"
	root.add_child(flick)
	# Torches on the walls of the passages and halls: [position, facing dir].
	var torches := [
		[Vector3(-6.4, 2.6, -2.0), Vector3(1, 0, 0)], [Vector3(6.4, 2.6, -2.0), Vector3(-1, 0, 0)],
		[Vector3(-1.95, 2.4, -10.0), Vector3(1, 0, 0)], [Vector3(1.95, 2.4, -18.0), Vector3(-1, 0, 0)],
		[Vector3(-11.4, 3.0, -28.0), Vector3(1, 0, 0)], [Vector3(11.4, 3.0, -28.0), Vector3(-1, 0, 0)],
		[Vector3(-11.4, 3.0, -40.0), Vector3(1, 0, 0)], [Vector3(11.4, 3.0, -40.0), Vector3(-1, 0, 0)],
		[Vector3(-1.95, 2.4, -50.0), Vector3(1, 0, 0)], [Vector3(1.95, 2.4, -58.0), Vector3(-1, 0, 0)],
		[Vector3(-2.45, 2.8, -92.0), Vector3(1, 0, 0)], [Vector3(2.45, 2.8, -92.0), Vector3(-1, 0, 0)],
		[Vector3(-2.45, 2.8, -100.0), Vector3(1, 0, 0)], [Vector3(2.45, 2.8, -100.0), Vector3(-1, 0, 0)],
	]
	for t: Array in torches:
		_torch(root, t[0], t[1], flick)
	# Roots hanging from the Hall of Roots' ceiling.
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var root_mat := StandardMaterial3D.new()
	root_mat.albedo_color = Color(0.26, 0.2, 0.15)
	root_mat.roughness = 0.95
	for k in 26:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var len := rng.randf_range(1.5, 5.0)
		cm.top_radius = rng.randf_range(0.08, 0.2)
		cm.bottom_radius = 0.02
		cm.height = len
		cm.radial_segments = 5
		mi.mesh = cm
		mi.material_override = root_mat
		mi.position = Vector3(rng.randf_range(-11, 11), 9.0 - len * 0.5, rng.randf_range(-45, -23))
		mi.rotation = Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		root.add_child(mi)
	# Crystal clusters along the Gallery's walls, and in the chamber.
	var clusters := [[Vector3(-12.5, 0, -66), "crystal_teal"], [Vector3(12.5, 0, -71), "crystal"], [Vector3(-12.5, 0, -78), "crystal"],
		[Vector3(12.5, 0, -84), "crystal_teal"], [Vector3(-6, 0, -86.5), "crystal"], [Vector3(6, 0, -63.5), "crystal_teal"]]
	for cl: Array in clusters:
		_crystals(root, cl[0], cl[1], rng, 1.0)
	for k in 8:
		var a := TAU * k / 8.0
		var at := BOSS_C + Vector3(sin(a), 0, cos(a)) * (BOSS_R - 1.6)
		if absf(wrapf(a, -PI, PI)) < 0.3:
			continue
		_crystals(root, at, "crystal" if k % 2 == 0 else "crystal_teal", rng, 1.4)
	# Braziers between the chamber's pillars.
	for k in 8:
		var a := TAU * k / 8.0
		var at := BOSS_C + Vector3(sin(a), 0, cos(a)) * (BOSS_R - 9.0)
		_brazier(root, at, flick)
	# A cold light high in the dome.
	var dome := OmniLight3D.new()
	dome.light_color = Color(0.55, 0.65, 1.0)
	dome.light_energy = 1.4
	dome.omni_range = 34.0
	dome.position = BOSS_C + Vector3(0, 13.0, 0)
	dome.shadow_enabled = true
	root.add_child(dome)


static func _torch(root: Node3D, at: Vector3, dir: Vector3, flick: Flicker) -> void:
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.04
	cm.height = 0.7
	cm.radial_segments = 6
	stick.mesh = cm
	stick.material_override = _mat("wood")
	stick.position = at
	stick.rotation = Vector3(dir.z * 0.5, 0, -dir.x * 0.5)
	root.add_child(stick)
	var flame := _flame(Vector2(0.34, 0.6))
	flame.position = at + Vector3(0, 0.3, 0) + dir * 0.16
	root.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.32)
	light.light_energy = 3.0
	light.omni_range = 11.0
	light.omni_attenuation = 1.4
	light.position = at + Vector3(0, 0.55, 0) + dir * 0.4
	root.add_child(light)
	flick.add(light, flame)


static var _flame_mat: ShaderMaterial


## A living flame (shaders/flame.gdshader) with its base at the node.
static func _flame(size: Vector2) -> MeshInstance3D:
	if _flame_mat == null:
		_flame_mat = ShaderMaterial.new()
		_flame_mat.shader = load("res://shaders/flame.gdshader")
	var q := QuadMesh.new()
	q.size = size
	q.center_offset = Vector3(0, size.y * 0.5, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _flame_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = size.y
	return mi


static func _brazier(root: Node3D, at: Vector3, flick: Flicker) -> void:
	var bowl := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.25
	cm.height = 0.5
	cm.radial_segments = 10
	bowl.mesh = cm
	bowl.material_override = _mat("iron")
	bowl.position = at + Vector3(0, 1.0, 0)
	root.add_child(bowl)
	var leg := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.08
	lm.bottom_radius = 0.16
	lm.height = 0.8
	leg.mesh = lm
	leg.material_override = _mat("iron")
	leg.position = at + Vector3(0, 0.4, 0)
	root.add_child(leg)
	var flame := _flame(Vector2(1.05, 1.5))
	flame.position = at + Vector3(0, 1.12, 0)
	root.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.28)
	light.light_energy = 3.0
	light.omni_range = 12.0
	light.position = at + Vector3(0, 2.0, 0)
	root.add_child(light)
	flick.add(light, flame)


static func _crystals(root: Node3D, at: Vector3, kind: String, rng: RandomNumberGenerator, s: float) -> void:
	for k in 5:
		var mi := MeshInstance3D.new()
		var pm := PrismMesh.new()
		var hgt := rng.randf_range(0.8, 2.4) * s
		pm.size = Vector3(rng.randf_range(0.3, 0.6) * s, hgt, rng.randf_range(0.3, 0.6) * s)
		mi.mesh = pm
		mi.material_override = _mat(kind)
		mi.position = at + Vector3(rng.randf_range(-0.8, 0.8), hgt * 0.45, rng.randf_range(-0.8, 0.8)) * Vector3(s, 1, s)
		mi.rotation = Vector3(rng.randf_range(-0.35, 0.35), rng.randf() * TAU, rng.randf_range(-0.35, 0.35))
		root.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = (_mat(kind) as StandardMaterial3D).emission
	light.light_energy = 1.6
	light.omni_range = 7.0 * s
	light.position = at + Vector3(0, 1.4, 0)
	root.add_child(light)


## Torch and brazier flames flicker.
class Flicker extends Node:
	var lights: Array = []
	var flames: Array = []
	var base: Array = []
	var t := 0.0

	func add(l: OmniLight3D, f: Node3D) -> void:
		lights.append(l)
		flames.append(f)
		base.append(l.light_energy)

	func _process(delta: float) -> void:
		t += delta
		for i in lights.size():
			var ph := float(i) * 1.7
			var k := 0.82 + 0.1 * sin(t * 9.0 + ph) + 0.08 * sin(t * 23.0 + ph * 2.3)
			(lights[i] as OmniLight3D).light_energy = float(base[i]) * k
			(flames[i] as Node3D).scale = Vector3(1.0, 0.85 + 0.3 * k, 1.0)
