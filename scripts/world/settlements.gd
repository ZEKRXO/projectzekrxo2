class_name Settlements
## Everything built by hand on Floor 1: Hearthstead (curtain wall with four
## gatehouses and wall towers, four rings of houses round the market plaza
## and its Waystone, lamps along the avenues), Greywatch Keep on its mound,
## the lake town of Merewick with its jetty, the villages of Millbrook,
## Fernhill, Pinehollow, Ashford and Hunter's Rest with their fields, wells
## and windmills, stone bridges wherever a road crosses the Silverrun, the
## Elder Watch ruins, the Spire Gate, the hidden cave behind the falls at
## the river's spring, the overlook pavilion and the pylons round the rim.
## Placement uses WorldBuilder.rng (seeded), so the server and every client
## build the same solid world.



const GATE_HALF := 4.0              # half the gateway's width
const GATE_TOWER_R := 3.4
const WALL_H := 7.0
const ACCENT := Color(0.45, 1.0, 0.9)

const ROOF_MAP := {"red": Color(0.78, 0.36, 0.28), "slate": Color(0.4, 0.48, 0.62), "moss": Color(0.45, 0.55, 0.36),
	"umber": Color(0.6, 0.4, 0.3), "plum": Color(0.56, 0.4, 0.54)}
const TOWN_STYLES := [["red", "cream"], ["slate", "cream"], ["red", "honey"], ["umber", "cream"], ["moss", "rose"],
	["plum", "sky"], ["slate", "honey"], ["red", "sky"], ["umber", "rose"]]


static var spire_door: Node3D            # the sealed door (hidden once Floor 1 is cleared)
static var spire_portal: Node3D          # the open way up (shown once cleared)
static var spire_gate_pos := Vector3.ZERO  # in front of the Spire's great gate
static var dungeon_door := Vector3.ZERO  # the hidden way into the boss dungeon
static var dungeon_face := Vector2.ZERO  # which way the cave mouth looks


static func build() -> void:
	_town()
	_castle()
	_villages()
	_fields()
	_bridges()
	_ruins()
	_spire_gate()
	_spring_cave()
	_overlook()
	_pylons()
	for camp in Layout.CAMPS:
		WorldBuilder.occupy(camp[1], 7.0)


# ------------------------------------------------------------ houses

## A kit house standing on a stone plinth that hides any slope under it.
## Front (door) faces `rot` (local +Z).
static func house(type: String, c: Vector2, rot: float, roof: String, wall: String) -> void:
	var fp := Houses.footprint(type)
	var lo := INF
	var hi := -INF
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var q := WorldBuilder.local(c, rot, fp.x * sx, fp.y * sz)
			var h := Terrain.at(q)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var base := hi + 0.12
	var body_h := Houses.height(type)
	WorldBuilder.solid_box(Vector3(fp.x + 0.2, body_h, fp.y + 0.2), Transform3D(Basis(Vector3.UP, rot), Vector3(c.x, base + body_h * 0.5 - 0.4, c.y)))
	WorldBuilder.occupy(c, fp.length() * 0.5 + 0.6)
	WorldBuilder.map_houses.append([c, fp, rot, ROOF_MAP.get(roof, Color(0.75, 0.35, 0.28))])
	if not WorldBuilder.visual:
		return
	# The kit house up close, a plain block with a gabled roof far off.
	var at := Transform3D(Basis(Vector3.UP, rot), Vector3(c.x, base, c.y))
	WorldBuilder.add_merged(Houses.get_mesh(type, roof, wall), at, Houses.NEAR_RANGE)
	WorldBuilder.add_merged(Houses.far_mesh(type, roof, wall), at, 2400.0, false, Houses.NEAR_RANGE - 20.0)
	var ph := base - lo + 0.7
	WorldBuilder.add(_plinth(), WorldBuilder.xf(Vector3(c.x, base - ph * 0.5, c.y), rot, Vector3(fp.x + 0.4, ph, fp.y + 0.4)), 1200.0)
	# A little life round the door: bushes at the corners, flowers, crates.
	for sx: float in [-1.0, 1.0]:
		if WorldBuilder.vrng.randf() < 0.75:
			var b := WorldBuilder.local(c, rot, sx * (fp.x * 0.5 + 0.1), fp.y * 0.5 + 0.55)
			WorldBuilder.add(Kit.mesh("Bush_Common" if WorldBuilder.vrng.randf() < 0.6 else "Bush_Common_Flowers"),
				WorldBuilder.xf(Vector3(b.x, Terrain.at(b) - 0.1, b.y), WorldBuilder.vrng.randf() * TAU, Vector3.ONE * WorldBuilder.vrng.randf_range(0.5, 0.7)), 120.0)
	if WorldBuilder.vrng.randf() < 0.6:
		var f := WorldBuilder.local(c, rot, (1.0 if WorldBuilder.vrng.randf() < 0.5 else -1.0) * 1.35, fp.y * 0.5 + 0.7)
		WorldBuilder.add(Kit.mesh(["Flower_3_Group", "Flower_4_Group", "Flower_1_Group"][WorldBuilder.vrng.randi() % 3]),
			WorldBuilder.xf(Vector3(f.x, Terrain.at(f), f.y), WorldBuilder.vrng.randf() * TAU, Vector3.ONE * 0.55), 90.0, false)
	if WorldBuilder.vrng.randf() < 0.55:
		var sd := 1.0 if WorldBuilder.vrng.randf() < 0.5 else -1.0
		var cpos := WorldBuilder.local(c, rot, sd * (fp.x * 0.5 + 0.75), WorldBuilder.vrng.randf_range(-fp.y * 0.3, fp.y * 0.3))
		var cy := Terrain.at(cpos)
		var cr := WorldBuilder.vrng.randf() * TAU
		WorldBuilder.add(Kit.mesh("Prop_Crate"), WorldBuilder.xf(Vector3(cpos.x, cy, cpos.y), cr, Vector3.ONE * 0.85), 120.0)
		if WorldBuilder.vrng.randf() < 0.5:
			WorldBuilder.add(Kit.mesh("Prop_Crate"), WorldBuilder.xf(Vector3(cpos.x, cy + 0.9, cpos.y), cr + 0.4, Vector3.ONE * 0.7), 120.0)


static func _plinth() -> Mesh:
	var b := BoxMesh.new()
	b.material = WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.86, 0.84, 0.8), 0.6)
	return _cached("plinth", b)


static var _cache := {}


static func _cached(key: String, m: Mesh) -> Mesh:
	if not _cache.has(key):
		_cache[key] = m
	return _cache[key]


## Houses along an arc round the town centre, fronts on radius `r_front`
## facing the centre (or outward), between angles a0 and a1 (clear of the
## avenues).
static func _house_arc(r_front: float, a0: float, a1: float, pool: Array, forced: Array, outward := false) -> void:
	var clear := Layout.AVENUE_HW + 1.7
	var s := r_front * a0 + clear
	var s_end := r_front * a1 - clear
	var queue := forced.duplicate()
	while true:
		var type: String = queue.pop_front() if not queue.is_empty() else pool[WorldBuilder.rng.randi() % pool.size()]
		var fp := Houses.footprint(type)
		if s + fp.x > s_end:
			if s + 4.0 <= s_end:
				type = "cottage"
				fp = Houses.footprint(type)
			else:
				break
		var a := (s + fp.x * 0.5) / r_front
		var dir := Vector2(cos(a), sin(a))
		var c := Layout.TOWN + dir * (r_front + fp.y * 0.5 * (-1.0 if outward else 1.0))
		var style: Array = TOWN_STYLES[WorldBuilder.rng.randi() % TOWN_STYLES.size()]
		house(type, c, atan2(dir.x, dir.y) if outward else atan2(-dir.x, -dir.y), style[0], style[1])
		s += fp.x + WorldBuilder.rng.randf_range(1.3, 2.8)


# ------------------------------------------------------------ Hearthstead

static func _town() -> void:
	var town := Node3D.new()
	town.name = "Hearthstead"
	WorldBuilder.level.add_child(town)
	var y := Layout.TOWN_LEVEL
	WorldBuilder.occupy(Layout.TOWN, Layout.PLAZA_R + 0.5)
	_waystone(town, Vector3(Layout.TOWN.x, y, Layout.TOWN.y))
	_town_wall(town, y)
	var inner := ["townhouse", "house", "townhouse", "manor", "house"]
	var mid := ["house", "townhouse", "manor", "house", "longhouse", "townhouse"]
	var outer := ["house", "cottage", "townhouse", "longhouse", "house", "manor", "cottage"]
	var specials := {3: ["hall"], 1: ["manor"], 0: ["hall"]}
	for q in 4:
		var a0 := q * PI * 0.5
		_house_arc(Layout.PLAZA_R + 4.5, a0, a0 + PI * 0.5, inner, specials.get(q, []))
		_house_arc(Layout.RING_R + Layout.RING_HW + 1.6, a0, a0 + PI * 0.5, mid, [])
		_house_arc(Layout.RING2_R - Layout.RING2_HW - 1.6, a0, a0 + PI * 0.5, mid, [], true)
		_house_arc(Layout.RING2_R + Layout.RING2_HW + 1.6, a0, a0 + PI * 0.5, outer, [])
	_market(y)
	_arcade(y)
	_town_lamps(y)
	_town_trees()


static func _waystone(parent: Node3D, at: Vector3) -> void:
	WorldBuilder.solid_cyl(2.6, 1.0, at)
	if not WorldBuilder.visual:
		return
	var stone := WorldBuilder.stone("T_Brick_BaseColor", Color(0.92, 0.92, 0.95), 0.7)
	WorldBuilder.put(parent, Mats.cylinder(2.4, 2.8, 0.5, 16), stone, WorldBuilder.xf(at + Vector3(0, 0.25, 0)))
	WorldBuilder.put(parent, Mats.cylinder(1.6, 1.9, 0.5, 16), stone, WorldBuilder.xf(at + Vector3(0, 0.75, 0)))
	var crystal_mat := Mats.toon(GameData.UI_ACCENT, true, 0.02, GameData.UI_ACCENT * 0.9, 0.6)
	var crystal := WorldBuilder.put(parent, Mats.sphere(0.8, 4, 2), crystal_mat, WorldBuilder.xf(at + Vector3(0, 3.2, 0), 0.0, Vector3(1, 2, 1)))
	crystal.name = "Waystone"
	var spin := crystal.create_tween().set_loops()
	spin.tween_property(crystal, "rotation:y", TAU, 8.0).from(0.0)
	var bob := crystal.create_tween().set_loops()
	bob.tween_property(crystal, "position:y", at.y + 3.5, 2.0).set_trans(Tween.TRANS_SINE)
	bob.tween_property(crystal, "position:y", at.y + 3.0, 2.0).set_trans(Tween.TRANS_SINE)
	var light := OmniLight3D.new()
	light.light_color = GameData.UI_ACCENT
	light.light_energy = 2.0
	light.omni_range = 9.0
	light.position = at + Vector3(0, 3.2, 0)
	parent.add_child(light)


static func _town_wall(town: Node3D, y: float) -> void:
	var r := Layout.TOWN_WALL
	var brick := WorldBuilder.stone("T_Brick_BaseColor", Color(0.96, 0.94, 0.9), 0.45)
	var tower_off := GATE_HALF + GATE_TOWER_R + 0.3
	var da := asin(tower_off / r)
	var gates := [0.0, PI * 0.5, PI, PI * 1.5]       # east, south, west, north
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for g in 4:
		var a0: float = gates[g] + da
		var a1: float = gates[(g + 1) % 4] - da + (TAU if g == 3 else 0.0)
		Geo.ring_wall(st, Vector3(Layout.TOWN.x, 0, Layout.TOWN.y), r, a0, a1, 2.4, y - 1.5, y + WALL_H)
		var n := int(ceil((a1 - a0) * r / 4.0))
		for i in n:
			var t := a0 + (a1 - a0) * (i + 0.5) / n
			var seg := (a1 - a0) * r / n + 0.3
			WorldBuilder.solid_box(Vector3(2.4, WALL_H + 3.0, seg), Transform3D(Basis(Vector3.UP, -t),
				Vector3(Layout.TOWN.x + cos(t) * r, y + WALL_H * 0.5 + 0.5, Layout.TOWN.y + sin(t) * r)))
		# Smaller towers along the wall between two gates.
		for k in 3:
			var mid := lerpf(a0, a1, (k + 1) / 4.0)
			_tower(town, Vector3(Layout.TOWN.x + cos(mid) * r, y, Layout.TOWN.y + sin(mid) * r), 2.9, 10.0, brick)
	for g in 4:
		var ga: float = gates[g]
		var dir := Vector2(cos(ga), sin(ga))
		var lat := Vector2(-dir.y, dir.x)
		for sd: float in [-1.0, 1.0]:
			var p := Layout.TOWN + dir * r + lat * tower_off * sd
			_tower(town, Vector3(p.x, y, p.y), GATE_TOWER_R, 12.0, brick)
		var gate_xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(Layout.TOWN.x + dir.x * r, y, Layout.TOWN.y + dir.y * r))
		Geo.arch_block(st, gate_xf, tower_off * 2.0, WALL_H + 2.6, 3.2, GATE_HALF * 2.0, 4.8)
		if WorldBuilder.visual:
			_gate_dressing(town, gate_xf, g == 2 or g == 3)
	WorldBuilder.put(town, st.commit(), brick, Transform3D.IDENTITY)


static func _tower(parent: Node3D, base: Vector3, r: float, h: float, brick: Material) -> void:
	WorldBuilder.solid_cyl(r, h + 1.0, base)
	WorldBuilder.occupy(Vector2(base.x, base.z), r + 1.0)
	if not WorldBuilder.visual:
		return
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(r, r * 1.08, h + 1.5, 20), brick), WorldBuilder.xf(base + Vector3(0, (h + 1.5) * 0.5 - 1.5, 0)))
	var trim := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.82, 0.8, 0.78), 0.6)
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(r * 1.13, r * 1.13, 0.7, 20), trim), WorldBuilder.xf(base + Vector3(0, h - 0.2, 0)))
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(r * 1.12, r * 1.16, 1.2, 20), trim), WorldBuilder.xf(base + Vector3(0, -0.2, 0)))
	var roof := Kit.mesh("Roof_Tower_RoundTiles")
	var s := r * 1.2 / 2.8
	WorldBuilder.add(roof, WorldBuilder.xf(base + Vector3(0, h + 0.1, 0), base.x * 0.1, Vector3(s, s * 0.95, s)))
	var dark := WorldBuilder.glow(Color(0.16, 0.14, 0.2), 0.0)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		var p := base + Vector3(cos(a) * (r + 0.02), h * 0.62, sin(a) * (r + 0.02))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(0.3, 1.3, 0.3)), dark), WorldBuilder.xf(p, -a))


static func _gate_dressing(town: Node3D, gate_xf: Transform3D, main: bool) -> void:
	# Banners either side of the arch on the outer face, and the town's name
	# over the main (north) gate.
	var cloth := Mats.prop(Color(0.2, 0.32, 0.62), true, 0.01)
	var gold := Mats.prop(Color(0.95, 0.78, 0.36), true, 0.01)
	for sx: float in [-1.0, 1.0]:
		var p := gate_xf * Vector3(sx * (GATE_HALF + 1.9), WALL_H - 0.6, 1.66)
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(1.4, 3.6, 0.06)), cloth), Transform3D(gate_xf.basis, p))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(1.5, 0.22, 0.1)), gold), Transform3D(gate_xf.basis, p + Vector3(0, 1.75, 0)))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.prism(Vector3(1.4, 0.6, 0.06)), cloth), Transform3D(gate_xf.basis * Basis(Vector3.RIGHT, PI), p - Vector3(0, 2.1, 0)))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.sphere(0.32, 8, 6), gold), Transform3D(gate_xf.basis, p + Vector3(0, 0.3, 0.06)))
	if main:
		for face: float in [-1.0, 1.0]:
			var label := Label3D.new()
			label.text = "Hearthstead"
			label.font_size = 96
			label.pixel_size = 0.012
			label.modulate = Color(0.98, 0.94, 0.82)
			label.outline_modulate = Color(0.22, 0.16, 0.12)
			label.outline_size = 14
			label.transform = Transform3D(gate_xf.basis * Basis(Vector3.UP, 0.0 if face > 0.0 else PI), gate_xf * Vector3(0, WALL_H + 1.3, 1.62 * face))
			town.add_child(label)


## A ring of stone arches round the plaza, open where the four avenues come
## in: the market's frame, and the first thing you see down every street.
const ARCADE_R := 22.0
const ARCADE_BAY := 4.4           # column to column (about)
const ARCADE_SPRING := 3.4        # where the arches start
const ARCADE_TOP := 6.0
const ARCADE_DEPTH := 0.7
const ARCADE_COL_R := 0.3


static func _arcade(y: float) -> void:
	var gap := asin((Layout.AVENUE_HW + 1.8) / ARCADE_R)   # half-angle left open at each avenue
	var stone := WorldBuilder.stone("T_Brick_BaseColor", Color(0.97, 0.94, 0.88), 0.7)
	var base := WorldBuilder.with_mat(Mats.box(Vector3(0.95, 0.42, 0.95)), stone)
	var shaft := WorldBuilder.with_mat(Mats.cylinder(ARCADE_COL_R * 0.86, ARCADE_COL_R, ARCADE_SPRING - 0.42 - 0.32, 14), stone)
	var capital := WorldBuilder.with_mat(Mats.cylinder(0.46, ARCADE_COL_R * 0.92, 0.32, 14), stone)
	for q in 4:
		var a0 := q * PI * 0.5 + gap
		var a1 := (q + 1) * PI * 0.5 - gap
		var n := maxi(1, roundi((a1 - a0) * ARCADE_R / ARCADE_BAY))
		var step := (a1 - a0) / n
		var chord := 2.0 * ARCADE_R * sin(step * 0.5)
		var bay := WorldBuilder.with_mat(_arch_bay(chord), stone)
		var cornice := WorldBuilder.with_mat(Mats.box(Vector3(chord + 0.06, 0.34, ARCADE_DEPTH + 0.3)), stone)
		for k in n + 1:
			var a := a0 + k * step
			var c := Layout.TOWN + Vector2(cos(a), sin(a)) * ARCADE_R
			var at := Vector3(c.x, y, c.y)
			WorldBuilder.solid_cyl(ARCADE_COL_R + 0.12, ARCADE_SPRING, at)
			WorldBuilder.add(base, WorldBuilder.xf(at + Vector3(0, 0.21, 0)), 420.0)
			WorldBuilder.add(shaft, WorldBuilder.xf(at + Vector3(0, 0.42 + (ARCADE_SPRING - 0.74) * 0.5, 0)), 420.0)
			WorldBuilder.add(capital, WorldBuilder.xf(at + Vector3(0, ARCADE_SPRING - 0.16, 0)), 420.0)
			if k == n:
				break
			# The bay between this column and the next: x along the ring, z out.
			var am := a + step * 0.5
			var mid := Layout.TOWN + Vector2(cos(am), sin(am)) * ARCADE_R * cos(step * 0.5)
			var t := WorldBuilder.xf(Vector3(mid.x, y, mid.y), atan2(cos(am), sin(am)))
			WorldBuilder.add(bay, t, 420.0)
			WorldBuilder.add(cornice, t * Transform3D(Basis(), Vector3(0, ARCADE_TOP + 0.17, 0)), 420.0)


static var _bays := {}


## One bay of the arcade: a wall `span` wide from the springing line to the
## top, with a round arch through it, `ARCADE_DEPTH` thick. Local x runs along
## the wall, z through it; y = 0 is the ground.
static func _arch_bay(span: float) -> Mesh:
	var key := snappedf(span, 0.001)
	if _bays.has(key):
		return _bays[key]
	var h := span * 0.5
	var r := h - ARCADE_COL_R * 1.15            # the opening's half-width
	var top := ARCADE_TOP - ARCADE_SPRING
	var d := ARCADE_DEPTH * 0.5
	# Angles round the arch, with the wall's top corners on the list so the
	# outline meets them exactly.
	var corner := atan2(top, h)
	var angs: Array[float] = []
	var segs := 18
	for i in segs + 1:
		angs.append(PI - PI * i / segs)
	for ca: float in [PI - corner, corner]:
		if not ca in angs:
			angs.append(ca)
	angs.sort()
	angs.reverse()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var arc: Array[Vector2] = []
	var rim: Array[Vector2] = []
	for th in angs:
		var dir := Vector2(cos(th), sin(th))
		arc.append(Vector2(0, ARCADE_SPRING) + dir * r)
		var t := INF
		if absf(dir.x) > 1e-5:
			t = h / absf(dir.x)
		if dir.y > 1e-5:
			t = minf(t, top / dir.y)
		rim.append(Vector2(0, ARCADE_SPRING) + dir * t)
	for i in angs.size() - 1:
		for side: float in [1.0, -1.0]:
			var z := d * side
			var nz := Vector3(0, 0, side)
			_quad(st, Vector3(arc[i].x, arc[i].y, z), Vector3(rim[i].x, rim[i].y, z),
				Vector3(rim[i + 1].x, rim[i + 1].y, z), Vector3(arc[i + 1].x, arc[i + 1].y, z), nz)
		# the arch's underside, facing into the opening
		var n := -Vector3(cos((angs[i] + angs[i + 1]) * 0.5), sin((angs[i] + angs[i + 1]) * 0.5), 0)
		_quad(st, Vector3(arc[i].x, arc[i].y, d), Vector3(arc[i + 1].x, arc[i + 1].y, d),
			Vector3(arc[i + 1].x, arc[i + 1].y, -d), Vector3(arc[i].x, arc[i].y, -d), n)
	# ends (seen where the ring opens for an avenue) and the strip above each capital
	for sx: float in [-1.0, 1.0]:
		_quad(st, Vector3(sx * h, ARCADE_SPRING, d), Vector3(sx * h, ARCADE_TOP, d), Vector3(sx * h, ARCADE_TOP, -d),
			Vector3(sx * h, ARCADE_SPRING, -d), Vector3(sx, 0, 0))
		_quad(st, Vector3(sx * h, ARCADE_SPRING, d), Vector3(sx * r, ARCADE_SPRING, d), Vector3(sx * r, ARCADE_SPRING, -d),
			Vector3(sx * h, ARCADE_SPRING, -d), Vector3(0, -1, 0))
	var m := st.commit()
	_bays[key] = m
	return m


## Two triangles facing n (Godot draws clockwise faces as the front).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, e: Vector3, n: Vector3) -> void:
	for tri in [[a, b, c], [a, c, e]]:
		var p0: Vector3 = tri[0]
		var p1: Vector3 = tri[1]
		var p2: Vector3 = tri[2]
		if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
			var sw := p1
			p1 = p2
			p2 = sw
		for p in [p0, p1, p2]:
			st.set_normal(n)
			st.add_vertex(p)


## Striped market stalls in a ring round the Waystone, between the avenues.
static func _market(y: float) -> void:
	var awnings := [[Color(0.84, 0.34, 0.3), Color(0.97, 0.92, 0.83)], [Color(0.3, 0.52, 0.8), Color(0.95, 0.93, 0.88)],
		[Color(0.95, 0.74, 0.3), Color(0.98, 0.95, 0.86)], [Color(0.38, 0.64, 0.42), Color(0.96, 0.93, 0.84)],
		[Color(0.62, 0.42, 0.72), Color(0.97, 0.92, 0.9)]]
	for i in 8:
		var a := PI * 0.125 + i * PI * 0.25
		var dir := Vector2(cos(a), sin(a))
		var c := Layout.TOWN + dir * 14.0
		var rot := atan2(-dir.x, -dir.y)
		WorldBuilder.solid_box(Vector3(2.75, 1.0, 1.25), Transform3D(Basis(Vector3.UP, rot), Vector3(c.x, y + 0.5, c.y)))
		if not WorldBuilder.visual:
			continue
		var t := WorldBuilder.xf(Vector3(c.x, y, c.y), rot + PI)
		WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("stall_frame"), Mats.prop(Color(0.5, 0.36, 0.25))), t)
		WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("stall_canopy_a"), Mats.prop(awnings[i % 5][0], true, 0.015)), t)
		WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("stall_canopy_b"), Mats.prop(awnings[i % 5][1], true, 0.015)), t)
		_stall_goods(t, i)
		var side := WorldBuilder.local(c, rot, 1.95 if i % 2 == 0 else -1.95, -0.3)
		WorldBuilder.add(Kit.mesh("Prop_Crate"), WorldBuilder.xf(Vector3(side.x, y, side.y), WorldBuilder.vrng.randf() * TAU, Vector3.ONE * 0.8), 120.0)
		WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("barrel"), Mats.prop(Color(0.55, 0.37, 0.24))),
			WorldBuilder.xf(Vector3(side.x, y, side.y) + Vector3(0.2, 0, 0.9).rotated(Vector3.UP, rot), 0.0), 120.0)


## Three shallow trays of produce on a stall's counter, a different mix on
## every stall.
static var _tray: Mesh
static var _fruit: Mesh
const PRODUCE := [Color(0.72, 0.13, 0.1), Color(0.93, 0.5, 0.1), Color(0.46, 0.64, 0.22), Color(0.86, 0.74, 0.32),
	Color(0.4, 0.16, 0.36), Color(0.8, 0.58, 0.36), Color(0.58, 0.72, 0.3)]


static func _stall_goods(t: Transform3D, stall: int) -> void:
	if _tray == null:
		var b := BoxMesh.new()
		b.size = Vector3(0.62, 0.1, 0.42)
		_tray = WorldBuilder.with_mat(b, Mats.prop(Color(0.46, 0.32, 0.2), true, 0.0, 0.9))
		var sp := SphereMesh.new()
		sp.radius = 0.07
		sp.height = 0.13
		sp.radial_segments = 10
		sp.rings = 6
		_fruit = sp
	for k in 3:
		var x := (k - 1) * 0.72
		WorldBuilder.add(_tray, t * Transform3D(Basis.IDENTITY, Vector3(x, 1.01, 0.0)), 120.0)
		var col: Color = PRODUCE[(stall * 3 + k * 2) % PRODUCE.size()]
		var mesh := WorldBuilder.with_mat(_fruit, Mats.prop(col, true, 0.0, 0.55))
		for row in 3:
			for c in 4:
				var p := Vector3(x - 0.2 + c * 0.135 + WorldBuilder.vrng.randf_range(-0.02, 0.02), 1.1,
					-0.13 + row * 0.13 + WorldBuilder.vrng.randf_range(-0.02, 0.02))
				WorldBuilder.add(mesh, t * Transform3D(Basis(Vector3.UP, WorldBuilder.vrng.randf() * TAU), p), 90.0, false)
		# A second layer heaped in the middle.
		for c in 3:
			var p2 := Vector3(x - 0.135 + c * 0.135, 1.2, WorldBuilder.vrng.randf_range(-0.05, 0.05))
			WorldBuilder.add(mesh, t * Transform3D(Basis.IDENTITY, p2), 90.0, false)


static func _town_lamps(y: float) -> void:
	if not WorldBuilder.visual:
		return
	var iron := WorldBuilder.with_mat(Parts.get_mesh("lamp_iron"), Mats.prop(Color(0.22, 0.22, 0.26), true, 0.015))
	var lit := WorldBuilder.with_mat(Parts.get_mesh("lamp_glow"), Mats.toon(Color(1.0, 0.86, 0.6), false, 0.0, Color(1.0, 0.75, 0.4) * 1.4))
	var spots: Array = []
	for g in 4:
		var a := g * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		var lat := Vector2(-dir.y, dir.x)
		var d := Layout.PLAZA_R + 3.0
		while d < Layout.TOWN_WALL - 9.0:
			if absf(d - Layout.RING_R) > Layout.RING_HW + 1.0 and absf(d - Layout.RING2_R) > Layout.RING2_HW + 1.0:
				for sd: float in [-1.0, 1.0]:
					spots.append([Layout.TOWN + dir * d + lat * (Layout.AVENUE_HW + 0.6) * sd, -sd * lat])
			d += 10.5
	for i in 8:
		var a := i * PI * 0.25
		var dir := Vector2(cos(a), sin(a))
		var lat := Vector2(-dir.y, dir.x)
		for sd: float in [-1.0, 1.0]:
			spots.append([Layout.TOWN + dir * (Layout.PLAZA_R + 0.6) + lat * 4.6 * sd, -dir])
	for s in spots:
		var p: Vector2 = s[0]
		var face: Vector2 = s[1]
		var t := WorldBuilder.xf(Vector3(p.x, y, p.y), atan2(face.x, face.y) - PI * 0.5)
		WorldBuilder.add(iron, t, 200.0)
		WorldBuilder.add(lit, t, 200.0, false)


static func _town_trees() -> void:
	var bands := [[Layout.PLAZA_R + 12.0, Layout.RING_R - Layout.RING_HW - 1.5],
		[Layout.RING_R + Layout.RING_HW + 10.0, Layout.RING2_R - Layout.RING2_HW - 10.0],
		[Layout.RING2_R + Layout.RING2_HW + 10.0, Layout.TOWN_WALL - 9.0]]
	var placed := 0
	for tries in 600:
		if placed >= 70:
			break
		var a := WorldBuilder.rng.randf() * TAU
		var band: Array = bands[WorldBuilder.rng.randi() % bands.size()]
		var r := WorldBuilder.rng.randf_range(band[0], band[1])
		var p := Layout.TOWN + Vector2(cos(a), sin(a)) * r
		var pc := Terrain.paint_at(p.x, p.y)
		if pc.g > 0.05 or not WorldBuilder.is_free(p, 2.4):
			continue
		var name: String = ["CommonTree_1", "CommonTree_2", "CommonTree_5", "CherryBlossom_2", "CommonTree_3"][WorldBuilder.rng.randi() % 5]
		var s := WorldBuilder.rng.randf_range(0.55, 0.7) if name.begins_with("Cherry") else WorldBuilder.rng.randf_range(0.95, 1.25)
		Wilds.tree(name, p, s, WorldBuilder.rng.randf() * TAU)
		placed += 1


# ------------------------------------------------------------ Greywatch Keep

## The Keep on its mound in the middle of the floor: a ring of curtain wall
## with round towers and two gatehouses (south-east to the city, north-west
## to the north road), a paved yard, and the great square keep.
static func _castle() -> void:
	var c := Layout.CASTLE
	var y := Terrain.pad_levels[Layout.PAD_CASTLE]
	var r := Layout.CASTLE_R
	var castle := Node3D.new()
	castle.name = "GreywatchKeep"
	WorldBuilder.level.add_child(castle)
	var brick := WorldBuilder.stone("T_Brick_BaseColor", Color(0.74, 0.74, 0.76), 0.42)
	var dark := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.66, 0.66, 0.7), 0.5)
	var gates: Array[float] = [atan2(-86.0 - c.y, -226.0 - c.x), atan2(-140.0 - c.y, -290.0 - c.x)]
	var half := 3.6
	var tower_off := half + 3.0 + 0.3
	var da := asin(tower_off / r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g0 := gates[0]
	var g1 := gates[1]
	if g1 < g0:
		g1 += TAU
	var arcs := [[g0 + da, g1 - da], [g1 + da, g0 + TAU - da]]
	for arc: Array in arcs:
		var a0: float = arc[0]
		var a1: float = arc[1]
		Geo.ring_wall(st, Vector3(c.x, 0, c.y), r, a0, a1, 3.0, y - 2.0, y + 9.0)
		var n := int(ceil((a1 - a0) * r / 4.0))
		for i in n:
			var t := a0 + (a1 - a0) * (i + 0.5) / n
			var seg := (a1 - a0) * r / n + 0.3
			WorldBuilder.solid_box(Vector3(3.0, 13.0, seg), Transform3D(Basis(Vector3.UP, -t),
				Vector3(c.x + cos(t) * r, y + 4.5, c.y + sin(t) * r)))
		for k in 3:
			var t := lerpf(a0, a1, (k + 1) / 4.0)
			_tower(castle, Vector3(c.x + cos(t) * r, y, c.y + sin(t) * r), 3.6, 14.0, brick)
	for ga in gates:
		var dir := Vector2(cos(ga), sin(ga))
		var lat := Vector2(-dir.y, dir.x)
		for sd: float in [-1.0, 1.0]:
			var p := c + dir * r + lat * tower_off * sd
			_tower(castle, Vector3(p.x, y, p.y), 3.0, 15.0, brick)
		var gate_xf := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(c.x + dir.x * r, y, c.y + dir.y * r))
		Geo.arch_block(st, gate_xf, tower_off * 2.0, 12.0, 3.6, half * 2.0, 5.4)
	WorldBuilder.put(castle, st.commit(), brick, Transform3D.IDENTITY)
	# The keep: a great square tower with a corner turret, crenellated.
	var kc := c + Vector2(-4.0, -3.0)
	var keep_h := 26.0
	WorldBuilder.solid_box(Vector3(17.0, keep_h + 2.0, 17.0), Transform3D(Basis.IDENTITY, Vector3(kc.x, y + keep_h * 0.5, kc.y)))
	WorldBuilder.occupy(kc, 13.0)
	WorldBuilder.occupy(c, r + 4.0)
	if WorldBuilder.visual:
		var ks := SurfaceTool.new()
		ks.begin(Mesh.PRIMITIVE_TRIANGLES)
		Geo.box(ks, Transform3D(Basis.IDENTITY, Vector3(kc.x, y + keep_h * 0.5 - 1.0, kc.y)), Vector3(17.0, keep_h + 2.0, 17.0))
		Geo.box(ks, Transform3D(Basis.IDENTITY, Vector3(kc.x, y + 1.0, kc.y)), Vector3(18.6, 3.0, 18.6))
		Geo.box(ks, Transform3D(Basis.IDENTITY, Vector3(kc.x, y + keep_h + 0.4, kc.y)), Vector3(18.0, 0.8, 18.0))
		for k in 24:
			var side := k / 6
			var f := (k % 6) / 5.0 - 0.5
			var off := [Vector2(f * 16.0, -8.6), Vector2(8.6, f * 16.0), Vector2(-f * 16.0, 8.6), Vector2(-8.6, -f * 16.0)][side] as Vector2
			Geo.box(ks, Transform3D(Basis.IDENTITY, Vector3(kc.x + off.x, y + keep_h + 1.5, kc.y + off.y)), Vector3(1.4, 1.6, 1.4))
		# Arrow slits.
		WorldBuilder.put(castle, ks.commit(), dark, Transform3D.IDENTITY)
		var slit := WorldBuilder.glow(Color(0.08, 0.07, 0.09), 0.0)
		for side in 4:
			var a := side * PI * 0.5
			for row in 3:
				for col in 3:
					var lx := (col - 1) * 5.0
					var p := kc + Vector2(cos(a), sin(a)) * 8.53 + Vector2(-sin(a), cos(a)) * lx
					WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(0.12, 2.0, 0.6)), slit),
						WorldBuilder.xf(Vector3(p.x, y + 8.0 + row * 6.0, p.y), -a), 500.0, false)
		var turret := kc + Vector2(8.0, -8.0)
		_tower(castle, Vector3(turret.x, y, turret.y), 3.2, keep_h + 7.0, dark)
		# Banners on the gatehouses.
		var cloth := Mats.prop(Color(0.28, 0.3, 0.36))
		var gold := Mats.prop(Color(0.85, 0.7, 0.35))
		for ga in gates:
			var dir := Vector2(cos(ga), sin(ga))
			var gx := Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(c.x + dir.x * (r + 1.9), y, c.y + dir.y * (r + 1.9)))
			for sx: float in [-1.0, 1.0]:
				var bp := gx * Vector3(sx * (half + 1.7), 9.0, 0.0)
				WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(1.6, 4.4, 0.06)), cloth), Transform3D(gx.basis, bp))
				WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(1.7, 0.22, 0.1)), gold), Transform3D(gx.basis, bp + Vector3(0, 2.15, 0)))
	# Barracks and a well in the yard.
	var yard := [[c + Vector2(14.0, 10.0), 0.9], [c + Vector2(-16.0, 12.0), -0.7]]
	for b: Array in yard:
		var p: Vector2 = b[0]
		house("longhouse", p, float(b[1]), "slate", "cream")
	_well(c + Vector2(10.0, -12.0))


# ------------------------------------------------------------ villages

static func _villages() -> void:
	_village(Layout.MILLBROOK, 27.0, 10, ["cottage", "house", "longhouse", "cottage", "house"],
		[["red", "cream"], ["umber", "honey"], ["moss", "cream"], ["red", "honey"]])
	_village(Layout.FERNHILL, 33.0, 12, ["cottage", "house", "longhouse", "house", "manor", "cottage"],
		[["red", "honey"], ["umber", "cream"], ["red", "cream"], ["slate", "honey"], ["plum", "cream"]])
	_village(Layout.PINEHOLLOW, 22.0, 7, ["cottage", "longhouse", "cottage"],
		[["moss", "cream"], ["umber", "cream"], ["slate", "cream"]])
	_village(Layout.ASHFORD, 23.0, 8, ["cottage", "house", "longhouse", "cottage"],
		[["red", "cream"], ["umber", "rose"], ["moss", "honey"]])
	_village(Layout.MEREWICK, 34.0, 15, ["house", "cottage", "townhouse", "longhouse", "house", "manor"],
		[["slate", "cream"], ["slate", "sky"], ["red", "cream"], ["umber", "honey"], ["slate", "honey"]])
	_village(Layout.HUNTERS_REST, 14.0, 4, ["cottage", "longhouse"], [["moss", "cream"], ["umber", "cream"]])
	_windmill(_free_spot(Layout.FERNHILL + Vector2(14, -40), 18.0, 5.0))
	_windmill(_free_spot(Layout.ASHFORD + Vector2(-22, 26), 18.0, 5.0))
	_well(Layout.MILLBROOK)
	_well(Layout.FERNHILL)
	_well(Layout.MEREWICK)
	_well(Layout.ASHFORD)
	_jetty(Layout.MEREWICK)



static func _road_points_near(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for path in Terrain.road_paths:
		for p in path:
			if p.distance_to(c) < r:
				out.append(p)
	return out


static func _nearest(pts: PackedVector2Array, p: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	var bd := INF
	for q in pts:
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## Ground under a footprint (plus a margin) is free: no road, field, water,
## house, nor too steep.
static func footprint_clear(c: Vector2, rot: float, size: Vector2, margin: float) -> bool:
	if not WorldBuilder.is_free(c, size.length() * 0.5 + 0.5):
		return false
	var lo := INF
	var hi := -INF
	var hx := size.x * 0.5 + margin
	var hz := size.y * 0.5 + margin
	var x := -hx
	while x <= hx + 0.01:
		var z := -hz
		while z <= hz + 0.01:
			var q := WorldBuilder.local(c, rot, x, z)
			var pc := Terrain.paint_at(q.x, q.y)
			if pc.r > 0.08 or pc.g > 0.08 or pc.b > 0.08 or Terrain.is_wet(q.x, q.y, 1) or not Layout.in_floor(q, 8.0):
				return false
			var h := Terrain.at(q)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			z += 1.5
		x += 1.5
	return hi - lo < 1.4


static func _village(c: Vector2, radius: float, count: int, pool: Array, styles: Array) -> void:
	var roads := _road_points_near(c, radius + 24.0)
	var placed := 0
	for tries in 500:
		if placed >= count:
			break
		var type: String = pool[WorldBuilder.rng.randi() % pool.size()]
		var fp := Houses.footprint(type)
		var a := WorldBuilder.rng.randf() * TAU
		var r := WorldBuilder.rng.randf_range(radius * 0.25, radius)
		var p := c + Vector2(cos(a), sin(a)) * r
		var target := c
		var rp := _nearest(roads, p)
		if rp.distance_to(p) < 15.0:
			target = rp
		var dir := (target - p).normalized()
		if dir == Vector2.ZERO:
			continue
		var rot := atan2(dir.x, dir.y)
		if not footprint_clear(p, rot, fp, 1.6):
			continue
		var style: Array = styles[WorldBuilder.rng.randi() % styles.size()]
		house(type, p, rot, style[0], style[1])
		placed += 1


## Merewick's jetty: planks on posts from the shore out over Mirror Lake.
static func _jetty(town: Vector2) -> void:
	var dir := (Layout.LAKE - town).normalized()
	var shore := town
	for k in 200:
		shore = town + dir * k
		if Terrain.is_wet(shore.x, shore.y):
			break
	var a := shore - dir * 4.0
	var b := shore + dir * 18.0
	var y := Terrain.lake_level + 0.7
	var mid := (a + b) * 0.5
	var rot := atan2(dir.x, dir.y)
	var length := a.distance_to(b)
	WorldBuilder.solid_box(Vector3(2.6, 0.3, length), Transform3D(Basis(Vector3.UP, rot), Vector3(mid.x, y, mid.y)))
	WorldBuilder.occupy(mid, length * 0.5)
	if not WorldBuilder.visual:
		return
	var wood := WorldBuilder.stone("T_WoodTrim_BaseColor", Color(0.72, 0.62, 0.52), 0.8)
	var plank_n := int(length / 0.62)
	for k in plank_n:
		var p := a + dir * (k + 0.5) * (length / plank_n)
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(2.6, 0.12, 0.56)), wood), WorldBuilder.xf(Vector3(p.x, y + 0.09, p.y), rot + WorldBuilder.vrng.randf_range(-0.02, 0.02)), 220.0)
	for k in int(length / 3.0) + 1:
		var p := a + dir * k * 3.0
		for sd: float in [-1.0, 1.0]:
			var q := p + Vector2(-dir.y, dir.x) * 1.15 * sd
			WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(0.13, 0.15, 3.2, 8), wood), WorldBuilder.xf(Vector3(q.x, y - 1.4, q.y)), 220.0)


## The nearest free spot to `want` within `search` metres.
static func _free_spot(want: Vector2, search: float, r: float) -> Vector2:
	for k in 200:
		var p := want + Vector2(WorldBuilder.rng.randf_range(-search, search), WorldBuilder.rng.randf_range(-search, search)) * (float(k) / 200.0 + 0.2)
		if footprint_clear(p, 0.0, Vector2(r * 2.0, r * 2.0), 1.0):
			return p
	return Vector2.INF


static func _well(c: Vector2) -> void:
	var p := Vector2.INF
	for k in 60:
		var q := c + Vector2(WorldBuilder.rng.randf_range(-9, 9), WorldBuilder.rng.randf_range(-9, 9))
		if footprint_clear(q, 0.0, Vector2(2.6, 2.6), 1.2):
			p = q
			break
	if p == Vector2.INF:
		return
	var y := Terrain.at(p)
	WorldBuilder.solid_cyl(1.25, 1.1, Vector3(p.x, y, p.y))
	WorldBuilder.occupy(p, 2.2)
	if not WorldBuilder.visual:
		return
	var stone := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.9, 0.88, 0.84), 0.9)
	var wood := WorldBuilder.stone("T_WoodTrim_BaseColor", Color(0.9, 0.85, 0.8), 0.7)
	var base := Vector3(p.x, y, p.y)
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(1.2, 1.3, 1.0, 16), stone), WorldBuilder.xf(base + Vector3(0, 0.45, 0)))
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(0.98, 0.98, 0.04, 16), WorldBuilder.glow(Color(0.16, 0.3, 0.42), 0.15)), WorldBuilder.xf(base + Vector3(0, 0.9, 0)))
	for sx: float in [-1.0, 1.0]:
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(0.16, 2.2, 0.16)), wood), WorldBuilder.xf(base + Vector3(sx * 1.05, 1.5, 0)))
	WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(2.3, 0.12, 0.12)), wood), WorldBuilder.xf(base + Vector3(0, 2.25, 0)))
	var tiles := WorldBuilder.stone("T_RoundTiles_BaseColor", Color(1, 1, 1), 0.8)
	WorldBuilder.add(WorldBuilder.with_mat(Mats.prism(Vector3(1.6, 0.8, 2.8)), tiles), WorldBuilder.xf(base + Vector3(0, 2.75, 0), PI * 0.5))


static func _windmill(p: Vector2) -> void:
	if p == Vector2.INF:
		return
	var y := Terrain.at(p) - 0.2
	var base := Vector3(p.x, y, p.y)
	WorldBuilder.solid_cyl(2.8, 10.0, base)
	WorldBuilder.occupy(p, 5.0)
	if not WorldBuilder.visual:
		return
	var plaster := WorldBuilder.stone("T_Plaster_BaseColor", Color(1.0, 0.97, 0.92), 0.4)
	var trim := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.86, 0.84, 0.8), 0.6)
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(2.0, 2.8, 10.0, 18), plaster), WorldBuilder.xf(base + Vector3(0, 5.0, 0)))
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(2.95, 3.0, 1.0, 18), trim), WorldBuilder.xf(base + Vector3(0, 0.4, 0)))
	WorldBuilder.add(Kit.mesh("Roof_Tower_RoundTiles"), WorldBuilder.xf(base + Vector3(0, 9.9, 0), 0.0, Vector3.ONE * 0.85))
	# Face the sails toward the town; turn them slowly.
	var face := (Layout.TOWN - p).normalized()
	var hub := Node3D.new()
	hub.name = "WindmillSails"
	hub.position = base + Vector3(face.x * 2.55, 8.6, face.y * 2.55)
	hub.rotation.y = atan2(face.x, face.y)
	WorldBuilder.level.add_child(hub)
	var spin := Node3D.new()
	hub.add_child(spin)
	var wood := WorldBuilder.stone("T_WoodTrim_BaseColor", Color(0.8, 0.7, 0.62), 0.9)
	var cloth := Mats.prop(Color(0.96, 0.93, 0.86), true, 0.01)
	WorldBuilder.put(hub, Mats.cylinder(0.35, 0.35, 0.8, 10), wood, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	for k in 4:
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / 4.0
		spin.add_child(arm)
		WorldBuilder.put(arm, Mats.box(Vector3(0.22, 6.6, 0.12)), wood, Transform3D(Basis.IDENTITY, Vector3(0, 3.4, 0.25)))
		WorldBuilder.put(arm, Mats.box(Vector3(1.35, 5.0, 0.05)), cloth, Transform3D(Basis.IDENTITY, Vector3(0.75, 3.9, 0.3)))
	var tw := spin.create_tween().set_loops()
	tw.tween_property(spin, "rotation:z", -TAU, 14.0).from(0.0)


# ------------------------------------------------------------ fields

static func _fields() -> void:
	for i in Layout.FIELDS.size():
		var f: Array = Layout.FIELDS[i]
		var c: Vector2 = f[0]
		var size: Vector2 = f[1]
		var ang := deg_to_rad(f[2])
		_field_fence(c, size, ang)
		if WorldBuilder.visual and int(f[3]) == 0:
			_wheat(c, size, ang)


static func _field_fence(c: Vector2, size: Vector2, ang: float) -> void:
	var hx := size.x * 0.5 + 1.2
	var hz := size.y * 0.5 + 1.2
	var corners := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	# Leave a gate in the side facing the nearest road.
	var roads := _road_points_near(c, size.length() + 30.0)
	var near := _nearest(roads, c)
	var gate_side := -1
	var best := INF
	for e in 4:
		var m: Vector2 = c + ((corners[e] as Vector2) + (corners[(e + 1) % 4] as Vector2)).rotated(ang) * 0.5
		var d := m.distance_to(near)
		if d < best:
			best = d
			gate_side = e
	var fence := Kit.mesh("Prop_WoodenFence_Single") if WorldBuilder.visual else null
	for e in 4:
		var a: Vector2 = c + (corners[e] as Vector2).rotated(ang)
		var b: Vector2 = c + (corners[(e + 1) % 4] as Vector2).rotated(ang)
		var length := a.distance_to(b)
		var n := int(round(length / 2.05))
		var d := (b - a) / n
		for k in n:
			var p0 := a + d * k
			var p1 := p0 + d
			var mid := (p0 + p1) * 0.5
			if e == gate_side and absf(k + 0.5 - n * 0.5) < 1.2:
				continue
			if Terrain.road_dist(mid.x, mid.y) < 3.0 or Terrain.is_wet(mid.x, mid.y, 1):
				continue
			var dir := d.normalized()
			var rot := atan2(-dir.y, dir.x)
			var y := Terrain.at(mid)
			WorldBuilder.solid_box(Vector3(d.length(), 1.1, 0.25), Transform3D(Basis(Vector3.UP, rot), Vector3(mid.x, y + 0.5, mid.y)))
			if fence:
				var h0 := Terrain.at(p0)
				var h1 := Terrain.at(p1)
				var tilt := atan2(h1 - h0, d.length())
				WorldBuilder.add(fence, Transform3D(Basis(Vector3.UP, rot) * Basis(Vector3.BACK, tilt), Vector3(mid.x, y - 0.03, mid.y)), 150.0)


static func _wheat(c: Vector2, size: Vector2, ang: float) -> void:
	var wheat := Kit.mesh("Grass_Wheat")
	var z := -size.y * 0.5 + 0.7
	while z < size.y * 0.5 - 0.5:
		var x := -size.x * 0.5 + 0.6
		while x < size.x * 0.5 - 0.5:
			var q := c + Vector2(x + WorldBuilder.vrng.randf_range(-0.25, 0.25), z + WorldBuilder.vrng.randf_range(-0.2, 0.2)).rotated(ang)
			if Terrain.paint_at(q.x, q.y).b > 0.5:
				WorldBuilder.add(wheat, WorldBuilder.xf(Vector3(q.x, Terrain.at(q) - 0.05, q.y), WorldBuilder.vrng.randf() * TAU, Vector3.ONE * WorldBuilder.vrng.randf_range(1.05, 1.35)), 100.0, false,
					Color(WorldBuilder.vrng.randf_range(-0.06, 0.06), WorldBuilder.vrng.randf_range(0.0, 0.3), 0, 0))
			x += 1.25
		z += 1.3


# ------------------------------------------------------------ bridges

static func _bridges() -> void:
	for b: Array in Terrain.bridges:
		_bridge(b[0])


static func _bridge(at: Vector2) -> void:
	var path := PackedVector2Array()
	var idx := -1
	var bd := INF
	for rp in Terrain.road_paths:
		for i in rp.size():
			var d := rp[i].distance_to(at)
			if d < bd:
				bd = d
				path = rp
				idx = i
	if idx < 0:
		return
	# Walk along the road each way until the ground is dry and above the water.
	var water := Terrain.river_level_near(at)
	var ends: Array = []
	for step: int in [-1, 1]:
		var i := idx
		while i > 0 and i < path.size() - 1:
			var p := path[i]
			if not Terrain.is_wet(p.x, p.y, 1) and Terrain.at(p) > water + 0.45:
				break
			i += step
		i = clampi(i + step, 0, path.size() - 1)
		ends.append(path[i])
	var a2: Vector2 = ends[0]
	var b2: Vector2 = ends[1]
	var dir := (b2 - a2).normalized()
	a2 -= dir * 0.5
	b2 += dir * 0.5
	var a := Vector3(a2.x, Terrain.at(a2) - 0.06, a2.y)
	var b := Vector3(b2.x, Terrain.at(b2) - 0.06, b2.y)
	var rise := clampf(water + 2.6 - maxf(a.y, b.y), 1.0, 3.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := Geo.bridge(st, a, b, 4.8, rise)
	WorldBuilder.put(WorldBuilder.level, st.commit(), WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.92, 0.9, 0.86), 0.55), Transform3D.IDENTITY)
	var side := Vector3(-dir.y, 0, dir.x)
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var along := (p1 - p0).normalized()
		var up := side.cross(along)
		var basis := Basis(along, up, side).orthonormalized()
		var mid := (p0 + p1) * 0.5
		var length := p0.distance_to(p1) + 0.05
		WorldBuilder.solid_box(Vector3(length, 0.6, 4.8), Transform3D(basis, mid - up * 0.3))
		for sd: float in [-1.0, 1.0]:
			WorldBuilder.solid_box(Vector3(length, 1.3, 0.36), Transform3D(basis, mid + side * 2.22 * sd + up * 0.6))
	WorldBuilder.occupy(at, a2.distance_to(b2) * 0.5 + 2.0)
	WorldBuilder.map_bridges.append([a2, b2])


# ------------------------------------------------------------ ruins

static func _ruins() -> void:
	var c := Layout.RUINS
	var y := Terrain.pad_levels[7]
	var stone := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.84, 0.84, 0.82), 0.5)
	var pillar := WorldBuilder.with_mat(Parts.get_mesh("pillar"), stone) if WorldBuilder.visual else null
	# A broken ring of pillars round an old dais.
	for i in 12:
		var a := TAU * i / 12.0
		var p := c + Vector2(cos(a), sin(a)) * 12.5
		var roll := WorldBuilder.rng.randf()
		var py := Terrain.at(p)
		if roll < 0.2:
			# Fallen: lying on its side, pointing away from the centre.
			var dir := Vector2(cos(a + WorldBuilder.rng.randf_range(-0.5, 0.5)), sin(a + WorldBuilder.rng.randf_range(-0.5, 0.5)))
			var mid := p + dir * 3.6
			var rot := atan2(-dir.y, dir.x)
			WorldBuilder.solid_box(Vector3(7.6, 1.6, 1.8), Transform3D(Basis(Vector3.UP, rot), Vector3(mid.x, Terrain.at(mid) + 0.7, mid.y)))
			if pillar:
				WorldBuilder.add(pillar, Transform3D(Basis(Vector3.UP, rot) * Basis(Vector3.BACK, -PI * 0.5) * Basis.from_scale(Vector3(0.9, 0.95, 0.9)),
					Vector3(p.x, Terrain.at(mid) + 0.8, p.y)), 300.0)
			continue
		var h := 1.0 if roll > 0.55 else WorldBuilder.rng.randf_range(0.25, 0.6)
		var spin := WorldBuilder.rng.randf() * TAU
		WorldBuilder.solid_cyl(1.0, 8.0 * h, Vector3(p.x, py, p.y))
		WorldBuilder.occupy(p, 1.6)
		if pillar:
			WorldBuilder.add(pillar, WorldBuilder.xf(Vector3(p.x, py - 0.2, p.y), spin, Vector3(1.0, h, 1.0)), 300.0)
	# Walls: three broken arcs further out.
	for arc in 3:
		var a0 := TAU * arc / 3.0 + 0.4
		for k in 5:
			var a := a0 + k * 0.105
			var p := c + Vector2(cos(a), sin(a)) * 19.0
			var v := WorldBuilder.rng.randi() % 3
			var h: float = [1.4, 2.4, 3.4][v]
			var rot := -a + PI * 0.5
			var py := Terrain.at(p)
			WorldBuilder.solid_box(Vector3(2.0, h, 0.9), Transform3D(Basis(Vector3.UP, rot), Vector3(p.x, py + h * 0.5, p.y)))
			WorldBuilder.occupy(p, 1.4)
			if WorldBuilder.visual:
				WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("ruin_wall_%d" % v), stone), WorldBuilder.xf(Vector3(p.x, py - 0.05, p.y), rot), 300.0)
				WorldBuilder.add(WorldBuilder.with_mat(Parts.get_mesh("ruin_wall_%d_moss" % v), Mats.prop(Color(0.42, 0.58, 0.3), true, 0.02)),
					WorldBuilder.xf(Vector3(p.x, py - 0.05, p.y), rot), 200.0)
	# A standing archway to the north and the dais with a dim old crystal.
	var arch_p := c + Vector2(0, -19.0)
	var ay := Terrain.at(arch_p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.arch_block(st, Transform3D(Basis.IDENTITY, Vector3(arch_p.x, ay - 0.3, arch_p.y)), 8.0, 7.5, 1.6, 4.4, 3.2)
	WorldBuilder.put(WorldBuilder.level, st.commit(), stone, Transform3D.IDENTITY)
	for sx: float in [-1.0, 1.0]:
		WorldBuilder.solid_box(Vector3(1.8, 7.5, 1.6), Transform3D(Basis.IDENTITY, Vector3(arch_p.x + sx * 3.1, ay + 3.4, arch_p.y)))
	WorldBuilder.solid_cyl(4.2, 1.0, Vector3(c.x, y - 0.3, c.y))
	WorldBuilder.occupy(c, 5.0)
	if WorldBuilder.visual:
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(4.2, 4.5, 0.9, 24), stone), WorldBuilder.xf(Vector3(c.x, y + 0.1, c.y)))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(2.8, 3.0, 0.6, 24), stone), WorldBuilder.xf(Vector3(c.x, y + 0.8, c.y)))
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(0.0, 0.9, 3.2, 4), WorldBuilder.glow(Color(0.55, 0.7, 1.0), 0.5)),
			WorldBuilder.xf(Vector3(c.x, y + 2.7, c.y), 0.3), 300.0)


# ------------------------------------------------------------ the Spire Gate

static func _spire_gate() -> void:
	var c := Layout.TOWER
	var y := Terrain.pad_levels[6]
	var base := Vector3(c.x, y, c.y)
	WorldBuilder.solid_cyl(Layout.TOWER_R + 0.5, 220.0, base - Vector3(0, 2, 0))
	WorldBuilder.solid_cyl(Layout.TOWER_R + 4.5, 1.6, base - Vector3(0, 0.6, 0))
	WorldBuilder.occupy(c, Layout.TOWER_R + 10.0)
	var face := (Vector2(-638, -470) - c).normalized()     # toward the road up from the crossing
	var face_rot := atan2(face.x, face.y)
	var gate_c := c + face * (Layout.TOWER_R - 0.5)
	var gate_xf := Transform3D(Basis(Vector3.UP, face_rot), Vector3(gate_c.x, y, gate_c.y))
	for sx: float in [-1.0, 1.0]:
		WorldBuilder.solid_box(Vector3(4.0, 26.0, 9.0), gate_xf * Transform3D(Basis.IDENTITY, Vector3(sx * 7.0, 13.0, 0)))
	spire_gate_pos = gate_xf * Vector3(0, 0, 3.0)
	if not WorldBuilder.visual:
		return
	var tower := Node3D.new()
	tower.name = "SpireGate"
	WorldBuilder.level.add_child(tower)
	var pale := WorldBuilder.stone("T_Brick_BaseColor", Color(0.93, 0.95, 1.0), 0.1)
	var trim := WorldBuilder.stone("T_Brick_BaseColor", Color(0.78, 0.82, 0.92), 0.25)
	var rune := WorldBuilder.glow(ACCENT, 1.8)
	WorldBuilder.put(tower, Mats.cylinder(Layout.TOWER_R + 4.5, Layout.TOWER_R + 5.0, 2.4, 64), trim, WorldBuilder.xf(base + Vector3(0, -0.6, 0)))
	WorldBuilder.put(tower, Mats.cylinder(Layout.TOWER_R + 2.5, Layout.TOWER_R + 3.0, 2.4, 64), trim, WorldBuilder.xf(base + Vector3(0, 0.6, 0)))
	var sections := [[26.0, 24.8, 96.0], [24.2, 23.0, 120.0], [22.4, 21.0, 150.0], [20.4, 18.6, 200.0]]
	var yy := y
	for i in sections.size():
		var s: Array = sections[i]
		WorldBuilder.put(tower, Mats.cylinder(s[1], s[0], s[2], 64), pale, WorldBuilder.xf(base + Vector3(0, yy - y + float(s[2]) * 0.5, 0)))
		yy += float(s[2])
		WorldBuilder.put(tower, Mats.cylinder(float(s[1]) + 1.4, float(s[1]) + 1.0, 2.2, 64), trim, WorldBuilder.xf(Vector3(c.x, yy + 0.6, c.y)))
		WorldBuilder.put(tower, Mats.cylinder(float(s[1]) + 0.12, float(s[1]) + 0.12, 0.55, 64), rune, WorldBuilder.xf(Vector3(c.x, yy - 1.4, c.y)), false)
		yy += 1.6
		# Ribs, and rows of glowing slit windows.
		var ribs := 16 - i * 2
		for k in ribs:
			var a := TAU * (k + 0.5) / ribs + i * 0.2
			if i == 0 and absf(wrapf(a - atan2(face.y, face.x), -PI, PI)) < 0.35:
				continue
			var rr := float(s[0]) - 0.2
			WorldBuilder.put(tower, Mats.box(Vector3(2.0, float(s[2]) - 4.0, 2.4)), trim,
				Transform3D(Basis(Vector3.UP, -a), Vector3(c.x + cos(a) * rr, yy - float(s[2]) * 0.5 - 1.6, c.y + sin(a) * rr)))
		for row in int(float(s[2]) / 24.0):
			var wy := yy - float(s[2]) + 18.0 + row * 24.0
			for k in ribs:
				var a := TAU * k / ribs + i * 0.2
				var rr := lerpf(float(s[0]), float(s[1]), (wy - (yy - float(s[2]))) / float(s[2])) + 0.05
				WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(0.7, 3.2, 0.3)), rune), Transform3D(Basis(Vector3.UP, -a + PI * 0.5),
					Vector3(c.x + cos(a) * rr, wy, c.y + sin(a) * rr)), 0.0, false)
	# The great gate: an arch facing the road, sealed by a door seamed with
	# light until the floor's boss falls; then the door is gone and the way
	# up glows.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.arch_block(st, gate_xf, 18.0, 25.0, 9.0, 10.0, 11.0)
	WorldBuilder.put(tower, st.commit(), pale, Transform3D.IDENTITY)
	var door := Mats.toon(Color(0.2, 0.22, 0.3), false, 0.0, Color(0.03, 0.06, 0.08), 0.1)
	var door_xf := gate_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.2))
	spire_door = Node3D.new()
	spire_door.name = "SpireDoor"
	tower.add_child(spire_door)
	WorldBuilder.put(spire_door, Mats.box(Vector3(10.2, 16.2, 0.6)), door, door_xf * Transform3D(Basis.IDENTITY, Vector3(0, 8.1, 0)))
	for k in 5:
		var gy := 2.0 + k * 3.0
		WorldBuilder.put(spire_door, Mats.box(Vector3(8.6 - k * 0.5, 0.16, 0.2)), rune, door_xf * Transform3D(Basis.IDENTITY, Vector3(0, gy, 0.35)), false)
	WorldBuilder.put(spire_door, Mats.box(Vector3(0.18, 15.0, 0.2)), rune, door_xf * Transform3D(Basis.IDENTITY, Vector3(0, 8.0, 0.36)), false)
	spire_portal = Node3D.new()
	spire_portal.name = "SpirePortal"
	spire_portal.visible = false
	tower.add_child(spire_portal)
	var veil := Mats.toon(ACCENT, false, 0.0, ACCENT * 1.6, 0.0)
	WorldBuilder.put(spire_portal, Mats.box(Vector3(9.6, 15.6, 0.2)), veil, door_xf * Transform3D(Basis.IDENTITY, Vector3(0, 8.1, -0.2)), false)
	var pl := OmniLight3D.new()
	pl.light_color = ACCENT
	pl.light_energy = 4.0
	pl.omni_range = 26.0
	pl.transform = door_xf * Transform3D(Basis.IDENTITY, Vector3(0, 7.0, 5.0))
	spire_portal.add_child(pl)
	var light := OmniLight3D.new()
	light.light_color = ACCENT
	light.light_energy = 2.5
	light.omni_range = 18.0
	light.transform = door_xf * Transform3D(Basis.IDENTITY, Vector3(0, 6.0, 4.0))
	tower.add_child(light)


# ------------------------------------------------------------ the hidden cave

## Behind the falls at the Silverrun's spring, a carved archway sunk into the
## cliff: the way into the floor's boss dungeon. Nothing points to it.
static func _spring_cave() -> void:
	var down := (Layout.RIVER[1] - Layout.RIVER[0]).normalized()
	var side := Vector2(-down.y, down.x)
	var at := Layout.SPRING - down * 5.0 + side * 9.0
	var y := Terrain.at(at + down * 2.0) - 0.2
	var rot := atan2(down.x, down.y)
	var xf := Transform3D(Basis(Vector3.UP, rot), Vector3(at.x, y, at.y))
	dungeon_door = xf * Vector3(0, 0, 1.2)
	dungeon_face = down
	for sx: float in [-1.0, 1.0]:
		WorldBuilder.solid_box(Vector3(1.6, 7.0, 2.4), xf * Transform3D(Basis.IDENTITY, Vector3(sx * 2.9, 3.5, 0)))
	WorldBuilder.solid_box(Vector3(4.4, 7.0, 0.6), xf * Transform3D(Basis.IDENTITY, Vector3(0, 3.5, -2.2)))
	WorldBuilder.occupy(at, 5.0)
	if not WorldBuilder.visual:
		return
	var stone := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.62, 0.64, 0.62), 0.55)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Geo.arch_block(st, xf, 7.4, 7.2, 2.4, 4.2, 3.6)
	WorldBuilder.put(WorldBuilder.level, st.commit(), stone, Transform3D.IDENTITY)
	# The dark beyond, and a faint cold glow deep inside.
	var void_mat := StandardMaterial3D.new()
	void_mat.albedo_color = Color(0.01, 0.012, 0.016)
	void_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	WorldBuilder.put(WorldBuilder.level, Mats.box(Vector3(4.4, 6.0, 0.2)), void_mat, xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.9, -1.0)), false)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.45, 0.7, 1.0)
	glow.light_energy = 0.8
	glow.omni_range = 6.0
	glow.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0.6))
	WorldBuilder.level.add_child(glow)


# ------------------------------------------------------------ overlook and rim

static func _overlook() -> void:
	var c := Layout.OVERLOOK + Vector2(0, 6)
	var y := Terrain.at(c)
	var base := Vector3(c.x, y, c.y)
	WorldBuilder.occupy(c, 6.0)
	WorldBuilder.solid_cyl(4.0, 0.45, base - Vector3(0, 0.1, 0))
	for k in 6:
		var a := TAU * k / 6.0
		WorldBuilder.solid_cyl(0.2, 3.2, base + Vector3(cos(a) * 3.3, 0, sin(a) * 3.3))
	if not WorldBuilder.visual:
		return
	var stone := WorldBuilder.stone("T_UnevenBrick_BaseColor", Color(0.9, 0.88, 0.84), 0.7)
	var wood := WorldBuilder.stone("T_WoodTrim_BaseColor", Color(0.82, 0.72, 0.64), 0.8)
	WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(4.0, 4.2, 0.6, 24), stone), WorldBuilder.xf(base + Vector3(0, 0.1, 0)))
	for k in 6:
		var a := TAU * k / 6.0
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(0.17, 0.2, 3.3, 8), wood), WorldBuilder.xf(base + Vector3(cos(a) * 3.3, 2.0, sin(a) * 3.3)))
	WorldBuilder.add(Kit.mesh("Roof_Tower_RoundTiles"), WorldBuilder.xf(base + Vector3(0, 3.55, 0), 0.0, Vector3(1.55, 0.7, 1.55)))
	for k in 2:
		var a := PI * 0.5 + (k - 0.5) * 1.2
		WorldBuilder.add(WorldBuilder.with_mat(Mats.box(Vector3(1.8, 0.12, 0.5)), wood), WorldBuilder.xf(base + Vector3(cos(a) * 2.2, 0.85, sin(a) * 2.2), -a + PI * 0.5))


## Stone pylons round the rim, each holding a floating crystal: they mark
## where the floor ends.
static func _pylons() -> void:
	var n := 40
	for i in n:
		var a := TAU * (i + 0.5) / n
		var p := Layout.C + Vector2(cos(a), sin(a)) * (Layout.R - 4.5)
		if Terrain.is_wet(p.x, p.y, 4) or Layout.mountain_mask(p) > 0.3:
			continue
		if p.distance_to(Layout.TOWER) < Layout.TOWER_R + 12.0:
			continue
		var y := minf(Terrain.at(p), Terrain.at(p + Vector2(cos(a), sin(a)) * 1.5)) - 0.3
		var base := Vector3(p.x, y, p.y)
		WorldBuilder.solid_box(Vector3(3.0, 24.0, 3.0), Transform3D(Basis(Vector3.UP, -a), base + Vector3(0, 12, 0)))
		WorldBuilder.occupy(p, 3.0)
		if not WorldBuilder.visual:
			continue
		var stone := WorldBuilder.stone("T_Brick_BaseColor", Color(0.92, 0.94, 1.0), 0.3)
		var rot := -a + PI * 0.25
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(1.05, 1.6, 22.0, 4), stone), WorldBuilder.xf(base + Vector3(0, 11.0, 0), rot), 0.0)
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(1.9, 2.1, 1.4, 4), stone), WorldBuilder.xf(base + Vector3(0, 0.7, 0), rot), 0.0)
		WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(0.0, 1.2, 3.0, 4), stone), WorldBuilder.xf(base + Vector3(0, 23.5, 0), rot), 0.0)
		for k in 2:
			var by := 6.0 + k * 9.0
			var br := lerpf(1.6, 1.05, by / 22.0) + 0.06
			WorldBuilder.add(WorldBuilder.with_mat(Mats.cylinder(br, br, 0.4, 4), WorldBuilder.glow(ACCENT, 1.4)), WorldBuilder.xf(base + Vector3(0, by, 0), rot), 0.0, false)
		var crystal := WorldBuilder.put(WorldBuilder.level, Mats.sphere(0.9, 4, 2), WorldBuilder.glow(ACCENT, 1.6), WorldBuilder.xf(base + Vector3(0, 28.0, 0), 0.0, Vector3(1, 1.9, 1)), false)
		var bob := crystal.create_tween().set_loops()
		bob.tween_property(crystal, "position:y", y + 29.0, 2.4 + i * 0.07).set_trans(Tween.TRANS_SINE)
		bob.tween_property(crystal, "position:y", y + 28.0, 2.4 + i * 0.07).set_trans(Tween.TRANS_SINE)
