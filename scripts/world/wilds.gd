class_name Wilds
## Floor 1's nature from the Stylized Nature kit: the forests from Layout
## (Northwood, Greywood, Westbrake, Southwood, Eastwood...), groves and
## lone trees across the meadows, pines up the mountain slopes, rocks and
## boulders, then (clients only) bushes, ferns, flowers, tufts and pebbles.
## Trees and big rocks get collision; the rest is decoration.



## Tree mixes: [model, weight].
const MIX := {
	"mixed": [["CommonTree_1", 3.0], ["CommonTree_2", 3.0], ["CommonTree_3", 2.0], ["CommonTree_4", 2.0], ["CommonTree_5", 2.0],
		["Pine_1", 1.0], ["Pine_3", 1.0], ["Birch_1", 0.8], ["TallThick_1", 0.8], ["TallThick_2", 0.5], ["TwistedTree_1", 0.4]],
	"pine": [["Pine_1", 2.0], ["Pine_2", 2.0], ["Pine_3", 2.0], ["Pine_4", 2.0], ["Pine_5", 1.0], ["GiantPine_1", 1.0],
		["GiantPine_2", 1.0], ["GiantPine_3", 0.6], ["CommonTree_3", 0.8]],
	"birch": [["Birch_1", 2.0], ["Birch_2", 2.0], ["Birch_3", 2.0], ["CommonTree_1", 1.0], ["CherryBlossom_1", 0.35]],
	"meadow": [["CommonTree_1", 2.0], ["CommonTree_2", 2.0], ["CommonTree_5", 2.0], ["TwistedTree_2", 0.5],
		["CherryBlossom_2", 0.35], ["Birch_2", 0.6], ["TallThick_1", 0.5], ["DeadTree_2", 0.15]],
	"mountain": [["Pine_1", 2.0], ["Pine_2", 2.0], ["Pine_4", 2.0], ["Pine_5", 1.0], ["GiantPine_1", 1.0], ["GiantPine_2", 1.0],
		["DeadTree_1", 0.25]],
}
## Per model family: [min scale, max scale, trunk radius at scale 1].
const SIZE := {
	"CommonTree": [1.25, 1.8, 0.3], "Pine": [1.35, 1.95, 0.28], "Birch": [0.85, 1.15, 0.26], "GiantPine": [0.95, 1.3, 0.5],
	"TallThick": [0.9, 1.15, 0.45], "TwistedTree": [0.7, 0.95, 0.45], "CherryBlossom": [0.62, 0.8, 0.45], "DeadTree": [1.0, 1.3, 0.3],
}
const ROCKS := ["Rock_Big_1", "Rock_Big_2", "Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3", "Rock_Medium_4"]

static var _tint_noise: FastNoiseLite


static func _noise() -> FastNoiseLite:
	if _tint_noise == null:
		_tint_noise = FastNoiseLite.new()
		_tint_noise.seed = 5
		_tint_noise.frequency = 0.012
	return _tint_noise


static func build() -> void:
	for f in Layout.FORESTS:
		_forest(f[0], f[1], f[2], f[3])
	_groves()
	_mountain_pines()
	_rocks()
	if WorldBuilder.visual:
		_undergrowth()
		_road_edges()
		_meadows()


static func _family(name: String) -> String:
	return name.get_slice("_", 0)


## One tree: batched mesh (clients), trunk collision and a clear circle.
static func tree(name: String, p: Vector2, s: float, rot: float) -> void:
	var fam := _family(name)
	var y := Terrain.at(p) - 0.2
	WorldBuilder.solid_cyl(float(SIZE[fam][2]) * s, 5.0, Vector3(p.x, y, p.y))
	WorldBuilder.occupy(p, 1.1 * s)
	WorldBuilder.map_trees.append(Vector3(p.x, p.y, (2.6 if fam != "CherryBlossom" else 4.5) * s))
	if not WorldBuilder.visual:
		return
	var n := _noise().get_noise_2d(p.x, p.y)
	var custom := Color(clampf(n * 0.12 + WorldBuilder.vrng.randf_range(-0.05, 0.05), -0.12, 0.12), clampf(n * 0.5 + 0.1, 0.0, 0.35), 0, 0)
	var xf := WorldBuilder.xf(Vector3(p.x, y, p.y), rot, Vector3.ONE * s)
	WorldBuilder.add(Kit.mesh(name), xf, NEAR_RANGE, true, custom)
	# Far away the tree becomes a simple crown, so woods and slopes stay
	# wooded right across the floor instead of ending at the draw distance.
	var far := far_tree(name)
	if far:
		WorldBuilder.add_merged(far, xf, 1800.0, false, NEAR_RANGE - 15.0)
	# Broadleaf trees shed leaves near the camera (see Ambience).
	var kind := ""
	match fam:
		"CherryBlossom":
			kind = "petal"
		"Birch":
			kind = "birch"
		"CommonTree":
			kind = "green" if fmod(absf(p.x * 0.37 + p.y * 0.71), 3.0) < 1.0 else "broad"
		"TallThick", "TwistedTree":
			kind = "broad"
	if kind != "":
		var box := Kit.mesh(name).get_aabb()
		var top := box.end.y * s
		Ambience.add_tree(p, y + 0.2, y + lerpf(top * 0.38, top, 0.55), maxf(box.size.x, box.size.z) * 0.5 * s * 0.75, kind)


## Full trees out to here, simple crowns beyond (thousands of triangles a
## tree against a hundred).
const NEAR_RANGE := 250.0

const FAR_LEAVES := {
	"CommonTree": "Leaves_NormalTree", "Pine": "Leaves_Pine", "GiantPine": "Leaves_GiantPine", "Birch": "Leaves_Birch",
	"TallThick": "Leaves_TallThick", "TwistedTree": "Leaves_TwistedTree", "CherryBlossom": "Leaves_CherryBlossom",
}
static var _far := {}
static var _far_mat: ShaderMaterial


## A low-poly stand-in for a tree model seen from far off: a cone for pines,
## a lumpy ball for broadleaf crowns, on a thin trunk, sized from the model.
static func far_tree(name: String) -> ArrayMesh:
	if _far.has(name):
		return _far[name]
	var fam := _family(name)
	if not FAR_LEAVES.has(fam):
		_far[name] = null
		return null
	var box := Kit.mesh(name).get_aabb()
	var tints: Array = Kit.LEAVES[FAR_LEAVES[fam]]
	var dark: Color = tints[0]
	var light: Color = tints[1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := maxf(box.size.x, box.size.z) * 0.5
	var top := box.end.y
	var nz := _noise()
	var seed_off := float(name.hash() % 1000)
	var bark := Color(0.2, 0.15, 0.11)
	var pine := fam.contains("Pine")
	var crown_lo := top * (0.16 if pine else 0.38)
	# Trunk: a thin square prism up into the crown.
	var tr := 0.06 * top
	var ring := [Vector3(tr, 0, 0), Vector3(0, 0, tr), Vector3(-tr, 0, 0), Vector3(0, 0, -tr)]
	for k in 4:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % 4]
		var up := Vector3(0, crown_lo + 0.5, 0)
		var n := (a + b).normalized()
		for v in [a, b, b + up, a, b + up, a + up]:
			st.set_normal(n)
			st.set_color(bark)
			st.add_vertex(v)
	var sides := 9
	if pine:
		# Two stacked cones read as a fir from afar.
		for tier in 2:
			var y0 := lerpf(crown_lo, top, 0.42 * tier)
			var y1 := top if tier == 1 else lerpf(crown_lo, top, 0.78)
			var r0 := w * (0.92 if tier == 0 else 0.62)
			for k in sides:
				var a0 := TAU * k / sides
				var a1 := TAU * (k + 1) / sides
				var p0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
				var p1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
				var apex := Vector3(0, y1, 0)
				var n0 := Vector3(cos(a0), r0 / maxf(y1 - y0, 0.1), sin(a0)).normalized()
				var n1 := Vector3(cos(a1), r0 / maxf(y1 - y0, 0.1), sin(a1)).normalized()
				var c0 := dark.lerp(light, 0.25 + 0.15 * tier)
				st.set_normal(n0); st.set_color(c0); st.add_vertex(p0)
				st.set_normal(n1); st.set_color(c0); st.add_vertex(p1)
				st.set_normal((n0 + n1).normalized() + Vector3(0, 0.6, 0)); st.set_color(light.lerp(dark, 0.2)); st.add_vertex(apex)
				# underside
				st.set_normal(Vector3.DOWN); st.set_color(dark * 0.8); st.add_vertex(p1)
				st.set_normal(Vector3.DOWN); st.set_color(dark * 0.8); st.add_vertex(p0)
				st.set_normal(Vector3.DOWN); st.set_color(dark * 0.8); st.add_vertex(Vector3(0, y0 + 0.3, 0))
	else:
		# A squashed ball with lumps, centred in the upper part of the model.
		var cy := lerpf(crown_lo, top, 0.52)
		var ry := (top - crown_lo) * 0.52
		var rings := 5
		var pts := []
		for j in rings + 1:
			var row := []
			var phi := PI * j / rings
			for k in sides + 1:
				var th := TAU * (k % sides) / sides
				var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
				var bump := 1.0 + 0.22 * nz.get_noise_3d(d.x * 90.0 + seed_off, d.y * 90.0, d.z * 90.0)
				row.append([Vector3(d.x * w * 0.95, d.y * ry, d.z * w * 0.95) * bump + Vector3(0, cy, 0), d])
			pts.append(row)
		for j in rings:
			for k in sides:
				var quad := [pts[j][k], pts[j + 1][k], pts[j + 1][k + 1], pts[j][k], pts[j + 1][k + 1], pts[j][k + 1]]
				for q in quad:
					var d: Vector3 = q[1]
					st.set_normal(d)
					st.set_color(dark.lerp(light, clampf(0.25 + 0.55 * (d.y * 0.5 + 0.5), 0.0, 1.0)))
					st.add_vertex(q[0])
	var mesh := st.commit()
	if _far_mat == null:
		_far_mat = ShaderMaterial.new()
		_far_mat.shader = load("res://shaders/far_tree.gdshader")
		_far_mat.set_shader_parameter("noise_tex", WorldBuilder.noise_tex())
	mesh.surface_set_material(0, _far_mat)
	_far[name] = mesh
	return mesh


static func _pick(mix: String) -> String:
	var list: Array = MIX[mix]
	var total := 0.0
	for e in list:
		total += float(e[1])
	var r := WorldBuilder.rng.randf() * total
	for e in list:
		r -= float(e[1])
		if r <= 0.0:
			return e[0]
	return list[0][0]


static func _scale(name: String) -> float:
	var s: Array = SIZE[_family(name)]
	return WorldBuilder.rng.randf_range(s[0], s[1])


## Somewhere a tree may grow: open dry ground, clear of roads, buildings,
## camps and the town.
static func _spot_ok(p: Vector2, r: float, slope := 0.55) -> bool:
	if p.length() < Layout.TOWN_WALL + 8.0:
		return false
	if not Terrain.open_ground(p.x, p.y, slope):
		return false
	if Terrain.road_dist(p.x, p.y) < 4.8:
		return false
	return WorldBuilder.is_free(p, r)


static func _forest(c: Vector2, radius: float, density: float, kind: String) -> void:
	var nz := FastNoiseLite.new()
	nz.seed = int(absf(c.x) * 7.0 + absf(c.y) * 13.0)
	nz.frequency = 0.035
	# A close canopy (crowns touch) with a few glades, thinning at the edge.
	var step := 4.4
	var x := c.x - radius
	while x <= c.x + radius:
		var z := c.y - radius
		while z <= c.y + radius:
			var p := Vector2(x + WorldBuilder.rng.randf_range(-1.7, 1.7), z + WorldBuilder.rng.randf_range(-1.7, 1.7))
			var keep := density * (1.0 - smoothstep(radius * 0.6, radius, p.distance_to(c)))
			keep *= smoothstep(-0.5, -0.1, nz.get_noise_2d(p.x, p.y))
			var roll := WorldBuilder.rng.randf()
			if roll < keep and _spot_ok(p, 1.5):
				var name := _pick(kind)
				tree(name, p, _scale(name), WorldBuilder.rng.randf() * TAU)
			z += step
		x += step


static func _in_forest(p: Vector2) -> bool:
	for f in Layout.FORESTS:
		if p.distance_to(f[0]) < float(f[1]) * 0.8:
			return true
	return false


static func _random_on_floor(margin: float) -> Vector2:
	var a := WorldBuilder.rng.randf() * TAU
	var r := sqrt(WorldBuilder.rng.randf()) * (Layout.R - margin)
	return Layout.C + Vector2(cos(a), sin(a)) * r


## Groves of a few trees and lone trees across the meadows.
static func _groves() -> void:
	for g in 520:
		var p := _random_on_floor(14.0)
		if _in_forest(p) or Layout.mountain_mask(p) > 0.15:
			continue
		var n := WorldBuilder.rng.randi_range(1, 4)
		for k in n:
			var q := p + Vector2(WorldBuilder.rng.randf_range(-8, 8), WorldBuilder.rng.randf_range(-8, 8))
			if _spot_ok(q, 2.6):
				var name := _pick("meadow")
				tree(name, q, _scale(name), WorldBuilder.rng.randf() * TAU)
	# A few blossom trees by the lake and the town gates.
	for k in 18:
		var a := WorldBuilder.rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a))
		var q := Layout.LAKE + dir * (Terrain.lake_radius(Layout.LAKE + dir) + WorldBuilder.rng.randf_range(8.0, 18.0))
		if _spot_ok(q, 3.0):
			tree("CherryBlossom_%d" % (1 + k % 2), q, WorldBuilder.rng.randf_range(0.62, 0.8), WorldBuilder.rng.randf() * TAU)


static func _mountain_pines() -> void:
	for i in 9000:
		var p := _random_on_floor(6.0)
		var m := Layout.mountain_mask(p)
		if m < 0.06 or m > 0.8:
			continue
		if WorldBuilder.rng.randf() > 1.0 - m:
			continue
		if Terrain.at(p) > 62.0:
			continue
		if _spot_ok(p, 2.2, 0.72):
			var name := _pick("mountain")
			tree(name, p, _scale(name), WorldBuilder.rng.randf() * TAU)


static func _rocks() -> void:
	var placed := 0
	for i in 5200:
		if placed >= 1100:
			break
		var p := _random_on_floor(6.0)
		var m := Layout.mountain_mask(p)
		# More rocks in the mountains and forests, fewer on open meadows.
		var want := 0.25 + m * 0.7 + (0.25 if _in_forest(p) else 0.0)
		if WorldBuilder.rng.randf() > want:
			continue
		if p.length() < Layout.TOWN_WALL + 10.0 or Terrain.is_wet(p.x, p.y, 2) or Terrain.road_dist(p.x, p.y) < 4.0:
			continue
		if Terrain.paint_at(p.x, p.y).b > 0.1 or Terrain.paint_at(p.x, p.y).g > 0.2:
			continue
		# Not on cliff faces, where a boulder would hang off the slope.
		if Terrain.normal_at(p.x, p.y).y < 0.66:
			continue
		var big := WorldBuilder.rng.randf() < 0.3 + m * 0.3
		var name: String = ROCKS[WorldBuilder.rng.randi() % 2] if big else ROCKS[2 + WorldBuilder.rng.randi() % 4]
		var s := WorldBuilder.rng.randf_range(0.7, 1.5) if big else WorldBuilder.rng.randf_range(0.6, 1.3)
		var r := (2.1 if big else 1.2) * s
		if not WorldBuilder.is_free(p, r):
			continue
		_rock(name, p, s, r, big)
		placed += 1
	# Boulders along the river banks.
	var n := Terrain.river_pts.size()
	for k in 160:
		var s := WorldBuilder.rng.randi_range(10, n - 10)
		var p := Terrain.river_pts[s]
		var fwd := (Terrain.river_pts[mini(s + 1, n - 1)] - Terrain.river_pts[s - 1]).normalized()
		var side := Vector2(-fwd.y, fwd.x) * (1.0 if WorldBuilder.rng.randf() < 0.5 else -1.0)
		var q := p + side * (Terrain.river_width[s] * 0.5 + WorldBuilder.rng.randf_range(1.0, 3.5))
		if Terrain.road_dist(q.x, q.y) < 4.0 or not WorldBuilder.is_free(q, 1.4):
			continue
		var sc := WorldBuilder.rng.randf_range(0.5, 1.0)
		_rock(ROCKS[2 + WorldBuilder.rng.randi() % 4], q, sc, 1.2 * sc, false)


static func _rock(name: String, p: Vector2, s: float, r: float, big: bool) -> void:
	var n := Terrain.normal_at(p.x, p.y)
	# Sink deeper on slopes so the downhill side never floats.
	var y := Terrain.at(p) - (0.35 + 2.2 * (1.0 - n.y)) * s
	var rot := WorldBuilder.rng.randf() * TAU
	WorldBuilder.solid_cyl(r * 0.85, (3.6 if big else 1.8) * s, Vector3(p.x, y, p.y))
	WorldBuilder.occupy(p, r)
	if WorldBuilder.visual:
		var tilt := Basis(Vector3.UP.cross(n).normalized(), Vector3.UP.angle_to(n) * 0.6) if n.y < 0.999 else Basis.IDENTITY
		WorldBuilder.add(Kit.mesh(name), Transform3D(tilt * Basis(Vector3.UP, rot) * Basis.from_scale(Vector3(s, s * WorldBuilder.vrng.randf_range(0.8, 1.1), s)),
			Vector3(p.x, y, p.y)), 320.0)


# ------------------------------------------------------------ decoration

static func _deco(name: String, p: Vector2, s: float, range_end: float, shadow := false, sink := 0.05) -> void:
	var n := _noise().get_noise_2d(p.x, p.y)
	WorldBuilder.add(Kit.mesh(name), WorldBuilder.xf(Vector3(p.x, Terrain.at(p) - sink, p.y), WorldBuilder.vrng.randf() * TAU, Vector3.ONE * s), range_end, shadow,
		Color(WorldBuilder.vrng.randf_range(-0.06, 0.06), clampf(n * 0.4 + 0.08, 0.0, 0.3), 0, 0))


static func _deco_ok(p: Vector2, clear := 0.6) -> bool:
	return p.length() > Layout.TOWN_WALL + 4.0 and Terrain.open_ground(p.x, p.y, 0.6) and Terrain.road_dist(p.x, p.y) > 3.2 \
		and WorldBuilder.is_free(p, clear)


## Bushes, ferns, plants and mushrooms in and around the forests.
static func _undergrowth() -> void:
	var r := WorldBuilder.vrng
	for f in Layout.FORESTS:
		var c: Vector2 = f[0]
		var radius: float = f[1]
		var count := int(radius * radius * 0.06)
		for i in count:
			var a := r.randf() * TAU
			var d := sqrt(r.randf()) * radius * 1.08
			var p := c + Vector2(cos(a), sin(a)) * d
			if not _deco_ok(p, 0.5):
				continue
			var roll := r.randf()
			if roll < 0.3:
				_deco(["Bush_Common", "Bush_Large", "Bush_Long_1", "Bush_Common_Flowers"][r.randi() % 4], p, r.randf_range(0.7, 1.2), 170.0, true)
			elif roll < 0.62:
				_deco("Fern_1", p, r.randf_range(0.8, 1.4), 90.0)
			elif roll < 0.86:
				_deco(["Plant_1", "Plant_1_Big", "Plant_2", "Plant_7"][r.randi() % 4], p, r.randf_range(0.8, 1.3), 80.0)
			else:
				_deco(["Mushroom_Common", "Mushroom_RedCap"][r.randi() % 2], p, r.randf_range(0.8, 1.6), 50.0)


## Bushes, tufts and pebbles along the roads.
static func _road_edges() -> void:
	var r := WorldBuilder.vrng
	for path in Terrain.road_paths:
		var i := 0
		while i < path.size():
			var p := path[i]
			var fwd := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var side := Vector2(-fwd.y, fwd.x) * (1.0 if r.randf() < 0.5 else -1.0)
			var q := p + side * r.randf_range(3.6, 6.5)
			if _deco_ok(q, 0.4):
				var roll := r.randf()
				if roll < 0.3:
					_deco(["Bush_Common", "Bush_Common_Flowers", "Bush_Large_Flowers"][r.randi() % 3], q, r.randf_range(0.6, 1.0), 170.0, true)
				elif roll < 0.75:
					_deco(["Grass_Wispy_Short", "Grass_Common_Tall", "Grass_Common_Short"][r.randi() % 3], q, r.randf_range(0.9, 1.4), 70.0)
				else:
					_deco(["Pebble_Round_1", "Pebble_Round_3", "Pebble_Square_2"][r.randi() % 3], p + side * r.randf_range(2.2, 3.0), r.randf_range(0.8, 1.4), 50.0)
			i += r.randi_range(2, 4)


## Patches of wildflowers and clover across the open meadows.
static func _meadows() -> void:
	var r := WorldBuilder.vrng
	var flowers := ["Flower_1_Group", "Flower_2_Group", "Flower_3_Group", "Flower_4_Group", "Flower_7_Group"]
	for g in 700:
		var a := r.randf() * TAU
		var c := Layout.C + Vector2(cos(a), sin(a)) * sqrt(r.randf()) * (Layout.R - 10.0)
		if _in_forest(c) or Layout.mountain_mask(c) > 0.2:
			continue
		var kind_a: String = flowers[r.randi() % flowers.size()]
		var kind_b: String = flowers[r.randi() % flowers.size()]
		for k in r.randi_range(5, 12):
			var p := c + Vector2(r.randf_range(-5.0, 5.0), r.randf_range(-5.0, 5.0))
			if not _deco_ok(p, 0.3):
				continue
			if r.randf() < 0.15:
				_deco("Clover_1", p, r.randf_range(0.8, 1.2), 70.0)
			else:
				_deco(kind_a if r.randf() < 0.7 else kind_b, p, r.randf_range(0.7, 1.05), 90.0)
	# Tufts round the rocks and under lone trees.
	for i in 3500:
		var a := r.randf() * TAU
		var p := Layout.C + Vector2(cos(a), sin(a)) * sqrt(r.randf()) * (Layout.R - 6.0)
		if Layout.mountain_mask(p) > 0.5 or not _deco_ok(p, 0.3):
			continue
		_deco(["Grass_Wispy_Short", "Grass_Common_Tall"][r.randi() % 2], p, r.randf_range(0.9, 1.5), 70.0)
