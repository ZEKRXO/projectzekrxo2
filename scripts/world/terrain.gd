class_name Terrain
## Floor 1's ground as a height field, built from Layout: rolling lowlands
## round Hearthstead, mountain ranges round most of the rim with valleys
## where the river and the roads run, flat pads for the city, the Keep's
## mound, villages, ruins and the Spire Gate's basin, roads pressed into the
## ground, the river with its spring under a cliff, Mirror Lake and ponds
## carved out with banks that hold their water. The same numbers drive the
## visible mesh, the collision and every spot where something is placed, on
## the server and on clients.

const CELL := 2.0
const N := 702                                   # samples per side
const ORIGIN := Vector2(-1031.0, -721.0)         # world x, z of sample (0, 0): C - 701
const CCELL := 8.0                               # coarse grid for distance fields
const CN := 178
const CHUNK_CELLS := 32                          # 64 m mesh chunks

static var heights := PackedFloat32Array()
static var paint := PackedColorArray()           # r dirt road, g paving, b farmland, a sand
static var wet := PackedByteArray()              # 1 = under water
static var forest := PackedByteArray()           # leaf litter under the woods (0..255)
static var normals := PackedVector3Array()
static var river_pts := PackedVector2Array()
static var river_level := PackedFloat32Array()
static var river_width := PackedFloat32Array()
static var lake_level := 0.0
static var lake_shape := PackedFloat32Array()    # shore radius per degree
static var spring_level := 0.0
static var pond_levels: Array[float] = []
static var pad_levels: Array[float] = []
static var road_paths: Array[PackedVector2Array] = []
static var road_d := PackedFloat32Array()        # distance to the nearest dirt road (up to 7 m, else 99)
static var bridges: Array = []                   # [point, road direction]
static var _river_cd := PackedFloat32Array()     # coarse distance to the river
static var _road_cd := PackedFloat32Array()      # coarse distance to a road
static var _done := false


static func ensure() -> void:
	if _done:
		return
	_done = true
	_generate()


# ---------------------------------------------------------------- queries

static func height_at(x: float, z: float) -> float:
	ensure()
	var fx := clampf((x - ORIGIN.x) / CELL, 0.0, N - 1.001)
	var fz := clampf((z - ORIGIN.y) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * N + i
	var a := lerpf(heights[k], heights[k + 1], tx)
	var b := lerpf(heights[k + N], heights[k + N + 1], tx)
	return lerpf(a, b, tz)


static func at(p: Vector2) -> float:
	return height_at(p.x, p.y)


static func normal_at(x: float, z: float) -> Vector3:
	var hx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var hz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return Vector3(-hx, 2.0, -hz).normalized()


static func paint_at(x: float, z: float) -> Color:
	ensure()
	var i := clampi(int(round((x - ORIGIN.x) / CELL)), 0, N - 1)
	var j := clampi(int(round((z - ORIGIN.y) / CELL)), 0, N - 1)
	return paint[j * N + i]


static func forest_at(x: float, z: float) -> float:
	ensure()
	var i := clampi(int(round((x - ORIGIN.x) / CELL)), 0, N - 1)
	var j := clampi(int(round((z - ORIGIN.y) / CELL)), 0, N - 1)
	return forest[j * N + i] / 255.0


static func is_wet(x: float, z: float, margin := 0) -> bool:
	ensure()
	var i0 := int(round((x - ORIGIN.x) / CELL))
	var j0 := int(round((z - ORIGIN.y) / CELL))
	for j in range(j0 - margin, j0 + margin + 1):
		for i in range(i0 - margin, i0 + margin + 1):
			if i >= 0 and j >= 0 and i < N and j < N and wet[j * N + i] == 1:
				return true
	return false


## Distance to the nearest dirt road, if within 7 m (else 99).
static func road_dist(x: float, z: float) -> float:
	ensure()
	var i := clampi(int(round((x - ORIGIN.x) / CELL)), 0, N - 1)
	var j := clampi(int(round((z - ORIGIN.y) / CELL)), 0, N - 1)
	return road_d[j * N + i]


## Rough distance to the river (8 m grid), anywhere on the floor.
static func river_dist(p: Vector2) -> float:
	return _coarse(_river_cd, p)


## Water level of the river at its point nearest to `p`.
static func river_level_near(p: Vector2) -> float:
	ensure()
	var best := 0
	var bd := INF
	for s in river_pts.size():
		var d := river_pts[s].distance_squared_to(p)
		if d < bd:
			bd = d
			best = s
	return river_level[best]


## Free ground for trees, rocks and grass: on the floor, dry, off roads and
## fields, not too steep.
static func open_ground(x: float, z: float, max_slope := 0.55) -> bool:
	if not Layout.in_floor(Vector2(x, z), 4.0) or is_wet(x, z, 1):
		return false
	var p := paint_at(x, z)
	if p.r > 0.15 or p.g > 0.15 or p.b > 0.2:
		return false
	return normal_at(x, z).y > 1.0 - max_slope


## The lake's shore radius in the direction of `p`.
static func lake_radius(p: Vector2) -> float:
	var a := rad_to_deg(atan2(p.y - Layout.LAKE.y, p.x - Layout.LAKE.x))
	var i := int(floor(fposmod(a, 360.0)))
	var t := fposmod(a, 360.0) - i
	return lerpf(lake_shape[i % 360], lake_shape[(i + 1) % 360], t)


# ---------------------------------------------------------------- generation

static func _idx(i: int, j: int) -> int:
	return j * N + i


static func _pos(i: int, j: int) -> Vector2:
	return Vector2(ORIGIN.x + i * CELL, ORIGIN.y + j * CELL)


## Grid index range covering a box around a point.
static func _range(c: Vector2, r: float) -> Rect2i:
	var i0 := clampi(int(floor((c.x - r - ORIGIN.x) / CELL)), 0, N - 1)
	var j0 := clampi(int(floor((c.y - r - ORIGIN.y) / CELL)), 0, N - 1)
	var i1 := clampi(int(ceil((c.x + r - ORIGIN.x) / CELL)), 0, N - 1)
	var j1 := clampi(int(ceil((c.y + r - ORIGIN.y) / CELL)), 0, N - 1)
	return Rect2i(i0, j0, i1 - i0 + 1, j1 - j0 + 1)


static func _generate() -> void:
	var t0 := Time.get_ticks_msec()
	heights.resize(N * N)
	paint.resize(N * N)
	paint.fill(Color(0, 0, 0, 0))
	wet.resize(N * N)
	wet.fill(0)
	forest.resize(N * N)
	forest.fill(0)
	road_d.resize(N * N)
	road_d.fill(99.0)

	# Paths first: the land is shaped round them (valleys for the river and
	# passes for the roads through the mountains).
	river_pts = Layout.smooth_path(Layout.RIVER, 2.0)
	road_paths.clear()
	for road in Layout.ROADS:
		road_paths.append(Layout.smooth_path(road, 2.0))
	_river_cd = _distance_field([river_pts])
	_road_cd = _distance_field(road_paths)

	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 0.0045
	nz.fractal_octaves = 3
	var nd := FastNoiseLite.new()
	nd.seed = 23
	nd.frequency = 0.03
	nd.fractal_octaves = 2
	var nr := FastNoiseLite.new()
	nr.seed = 37
	nr.frequency = 0.0075
	nr.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	nr.fractal_octaves = 5
	for j in N:
		for i in N:
			heights[_idx(i, j)] = _natural(_pos(i, j), nz, nd, nr)

	# Flat pads for the city, the Keep's mound, villages, ruins and the tower.
	pad_levels.clear()
	for k in Layout.PADS.size():
		var pad: Array = Layout.PADS[k]
		var lvl: float = pad[3]
		if is_nan(lvl):
			lvl = at(pad[0])
		if k == Layout.PAD_CASTLE:
			lvl += Layout.CASTLE_RAISE
		pad_levels.append(lvl)
	for k in Layout.PADS.size():
		var pad: Array = Layout.PADS[k]
		_flatten(pad[0], pad[1], pad[2], pad_levels[k])

	for f in Layout.FIELDS:
		_field(f[0], f[1], deg_to_rad(f[2]))
	for k in road_paths.size():
		_road(road_paths[k])
	_town_streets()
	_castle_yard()
	_paving(Layout.RUINS, 19.0, 0.45)
	_lake()
	pond_levels.clear()
	for pd in Layout.PONDS:
		pond_levels.append(_pond(pd[0], pd[1]))
	_spring()
	_river()
	bridges.clear()
	for path in road_paths:
		for hit in Layout.crossings(path, river_pts):
			bridges.append(hit)
	_forest_floor()
	_normals()
	print("[Floor] terrain ready in %d ms" % (Time.get_ticks_msec() - t0))


static func _natural(p: Vector2, nz: FastNoiseLite, nd: FastNoiseLite, nr: FastNoiseLite) -> float:
	var calm := smoothstep(60.0, 200.0, p.length())
	var h := nz.get_noise_2d(p.x, p.y) * 9.0 * (0.25 + 0.75 * calm) + nd.get_noise_2d(p.x, p.y) * 1.1
	var dr := _coarse(_river_cd, p)
	var m := Layout.mountain_mask(p)
	if m > 0.0:
		m *= smoothstep(22.0, 110.0, dr) * smoothstep(12.0, 70.0, _coarse(_road_cd, p))
		if m > 0.0:
			var ridge := clampf(nr.get_noise_2d(p.x, p.y) * 0.5 + 0.5, 0.0, 1.0)
			h += m * m * (18.0 + 118.0 * ridge * (0.4 + 0.6 * m))
	# A broad valley along the river.
	h -= (1.0 - smoothstep(0.0, 70.0, dr)) * 2.5
	return h + 2.0


# ---------------------------------------------------------------- coarse distance

## Distance (m) from every coarse cell to the nearest point of the paths:
## seeded exactly near the paths, spread by a two-pass chamfer.
static func _distance_field(paths: Array) -> PackedFloat32Array:
	var d := PackedFloat32Array()
	d.resize(CN * CN)
	d.fill(1e6)
	for path: PackedVector2Array in paths:
		for p in path:
			var ci := int(floor((p.x - ORIGIN.x) / CCELL))
			var cj := int(floor((p.y - ORIGIN.y) / CCELL))
			for dj in range(-1, 3):
				for di in range(-1, 3):
					var i := ci + di
					var j := cj + dj
					if i < 0 or j < 0 or i >= CN or j >= CN:
						continue
					var c := Vector2(ORIGIN.x + i * CCELL, ORIGIN.y + j * CCELL)
					var k := j * CN + i
					d[k] = minf(d[k], c.distance_to(p))
	var s1 := CCELL
	var s2 := CCELL * 1.4142
	for j in CN:
		for i in CN:
			var k := j * CN + i
			var v := d[k]
			if i > 0:
				v = minf(v, d[k - 1] + s1)
			if j > 0:
				v = minf(v, d[k - CN] + s1)
				if i > 0:
					v = minf(v, d[k - CN - 1] + s2)
				if i < CN - 1:
					v = minf(v, d[k - CN + 1] + s2)
			d[k] = v
	for j in range(CN - 1, -1, -1):
		for i in range(CN - 1, -1, -1):
			var k := j * CN + i
			var v := d[k]
			if i < CN - 1:
				v = minf(v, d[k + 1] + s1)
			if j < CN - 1:
				v = minf(v, d[k + CN] + s1)
				if i < CN - 1:
					v = minf(v, d[k + CN + 1] + s2)
				if i > 0:
					v = minf(v, d[k + CN - 1] + s2)
			d[k] = v
	return d


static func _coarse(field: PackedFloat32Array, p: Vector2) -> float:
	var fx := clampf((p.x - ORIGIN.x) / CCELL, 0.0, CN - 1.001)
	var fz := clampf((p.y - ORIGIN.y) / CCELL, 0.0, CN - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var k := j * CN + i
	return lerpf(lerpf(field[k], field[k + 1], tx), lerpf(field[k + CN], field[k + CN + 1], tx), tz)


# ---------------------------------------------------------------- shaping

static func _flatten(c: Vector2, inner: float, outer: float, lvl: float) -> void:
	var rg := _range(c, outer)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var d := _pos(i, j).distance_to(c)
			if d < outer:
				var k := _idx(i, j)
				heights[k] = lerpf(lvl, heights[k], smoothstep(inner, outer, d))


static func _field(c: Vector2, size: Vector2, ang: float) -> void:
	var rg := _range(c, size.length() * 0.5 + 2.0)
	var level := at(c)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var l := (_pos(i, j) - c).rotated(-ang)
			var e := maxf(absf(l.x) - size.x * 0.5, absf(l.y) - size.y * 0.5)
			if e < 2.0:
				var k := _idx(i, j)
				var w := 1.0 - smoothstep(-1.5, 2.0, e)
				var col := paint[k]
				col.b = maxf(col.b, w)
				paint[k] = col
				heights[k] = lerpf(heights[k], level + (heights[k] - level) * 0.3, w)


## For every grid point within `reach` of a path: [distance, path index t].
static func _near_path(path: PackedVector2Array, reach: float) -> Dictionary:
	var best := {}
	for s in path.size() - 1:
		var a := path[s]
		var b := path[s + 1]
		var ab := b - a
		var len2 := maxf(ab.length_squared(), 1e-6)
		var rg := _range((a + b) * 0.5, ab.length() * 0.5 + reach)
		for j in range(rg.position.y, rg.end.y):
			for i in range(rg.position.x, rg.end.x):
				var p := _pos(i, j)
				var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				if d > reach:
					continue
				var k := _idx(i, j)
				if not best.has(k) or d < float(best[k][0]):
					best[k] = [d, float(s) + t]
	return best


static func _profile_at(prof: PackedFloat32Array, t: float) -> float:
	var s := clampi(int(t), 0, prof.size() - 1)
	var s2 := mini(s + 1, prof.size() - 1)
	return lerpf(prof[s], prof[s2], t - s)


static func _road(path: PackedVector2Array) -> void:
	var prof := PackedFloat32Array()
	for p in path:
		prof.append(at(p))
	for _pass in 5:
		var sm := prof.duplicate()
		for s in prof.size():
			var acc := 0.0
			var cnt := 0
			for o in range(-6, 7):
				var q := clampi(s + o, 0, prof.size() - 1)
				acc += prof[q]
				cnt += 1
			sm[s] = acc / cnt
		prof = sm
	var near := _near_path(path, 8.0)
	for k in near:
		var d: float = near[k][0]
		road_d[k] = minf(road_d[k], d)
		var h := _profile_at(prof, near[k][1])
		heights[k] = lerpf(h, heights[k], smoothstep(2.8, 8.0, d))
		var p := _pos(k % N, k / N)
		var col := paint[k]
		var w := 1.0 - smoothstep(1.8, 3.0, d)
		if p.length() < Layout.TOWN_WALL + 3.0:
			col.g = maxf(col.g, w)
		else:
			col.r = maxf(col.r, w)
		col.b *= 1.0 - w
		paint[k] = col


## Hearthstead's cobbled streets: the plaza, four avenues from the gates and
## two ring streets.
static func _town_streets() -> void:
	var rg := _range(Layout.TOWN, Layout.TOWN_WALL + 4.0)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var p := _pos(i, j) - Layout.TOWN
			var r := p.length()
			if r > Layout.TOWN_WALL + 4.0:
				continue
			var w := 1.0 - smoothstep(Layout.PLAZA_R - 0.6, Layout.PLAZA_R + 0.6, r)
			var lat := minf(absf(p.x), absf(p.y))
			w = maxf(w, 1.0 - smoothstep(Layout.AVENUE_HW - 0.6, Layout.AVENUE_HW + 0.6, lat))
			w = maxf(w, 1.0 - smoothstep(Layout.RING_HW - 0.6, Layout.RING_HW + 0.6, absf(r - Layout.RING_R)))
			w = maxf(w, 1.0 - smoothstep(Layout.RING2_HW - 0.6, Layout.RING2_HW + 0.6, absf(r - Layout.RING2_R)))
			# A walk inside the wall.
			w = maxf(w, 1.0 - smoothstep(2.6, 3.4, absf(r - (Layout.TOWN_WALL - 5.0))))
			var k := _idx(i, j)
			var col := paint[k]
			col.g = maxf(col.g, w)
			col.r *= 1.0 - w
			paint[k] = col


## The Keep's courtyard: paved inside the curtain wall.
static func _castle_yard() -> void:
	var rg := _range(Layout.CASTLE, Layout.CASTLE_R + 4.0)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var d := _pos(i, j).distance_to(Layout.CASTLE)
			var w := 1.0 - smoothstep(Layout.CASTLE_R - 3.0, Layout.CASTLE_R + 1.0, d)
			if w <= 0.0:
				continue
			var k := _idx(i, j)
			var col := paint[k]
			col.g = maxf(col.g, w)
			col.r *= 1.0 - w
			paint[k] = col


## Broken old flagstones, gaps grown over with grass.
static func _paving(c: Vector2, r: float, keep: float) -> void:
	var nz := FastNoiseLite.new()
	nz.seed = 71
	nz.frequency = 0.12
	var rg := _range(c, r + 2.0)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var p := _pos(i, j)
			var d := p.distance_to(c)
			if d > r + 2.0:
				continue
			var n := nz.get_noise_2d(p.x, p.y) * 0.5 + 0.5
			var w := (1.0 - smoothstep(r * 0.55, r + 2.0, d)) * smoothstep(1.0 - keep - 0.1, 1.0 - keep + 0.1, n + 0.25 * (1.0 - d / r))
			var k := _idx(i, j)
			var col := paint[k]
			col.g = maxf(col.g, clampf(w, 0.0, 1.0))
			paint[k] = col


## Carve a body of water whose surface is `level`; `shape` gives the shore
## radius per degree (or empty for a circle of radius r).
static func _basin(c: Vector2, r: float, level: float, depth: float, shape := PackedFloat32Array()) -> void:
	var reach := r * (1.3 if shape.size() > 0 else 1.0) + 14.0
	var rg := _range(c, reach)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var q := _pos(i, j)
			var d := q.distance_to(c)
			var rr := r
			if shape.size() > 0:
				var a := fposmod(rad_to_deg(atan2(q.y - c.y, q.x - c.x)), 360.0)
				var ia := int(a)
				rr = lerpf(shape[ia % 360], shape[(ia + 1) % 360], a - ia)
			if d > rr + 14.0:
				continue
			var k := _idx(i, j)
			var col := paint[k]
			if d < rr:
				var f := d / rr
				heights[k] = minf(heights[k], level - 0.45 - depth * (1.0 - f * f))
				wet[k] = 1
			else:
				var target := level + 0.3 + (d - rr) * 0.07
				heights[k] = maxf(lerpf(target, heights[k], smoothstep(rr, rr + 14.0, d)), level + 0.15)
			col.a = maxf(col.a, 1.0 - smoothstep(rr + 1.0, rr + 4.5, d))
			col.b *= smoothstep(rr + 2.0, rr + 6.0, d)
			col.r *= smoothstep(rr - 0.5, rr + 1.5, d)
			paint[k] = col


static func _shore_min(c: Vector2, r: float) -> float:
	var lo := INF
	for a in 32:
		var ang := TAU * a / 32.0
		lo = minf(lo, at(c + Vector2(cos(ang), sin(ang)) * r))
	return lo


static func _lake() -> void:
	lake_shape.resize(360)
	for a in 360:
		var t := deg_to_rad(a)
		lake_shape[a] = Layout.LAKE_R * (1.0 + 0.13 * sin(2.0 * t + 1.1) + 0.08 * sin(3.0 * t + 0.4) + 0.05 * sin(5.0 * t + 2.0))
	var lo := INF
	for a in range(0, 360, 10):
		var t := deg_to_rad(a)
		lo = minf(lo, at(Layout.LAKE + Vector2(cos(t), sin(t)) * (lake_shape[a] + 8.0)))
	lake_level = minf(lo - 0.5, at(Layout.LAKE) - 0.3)
	_basin(Layout.LAKE, Layout.LAKE_R, lake_level, 4.0, lake_shape)


static func _pond(c: Vector2, r: float) -> float:
	var level := minf(_shore_min(c, r + 4.0) - 0.4, at(c) - 0.2)
	_basin(c, r, level, 1.4)
	return level


## The spring: a pool at the foot of a cliff, where the Silverrun starts.
## The cliff rises behind it (away from the river), with the falls on it.
static func _spring() -> void:
	var c := Layout.SPRING
	var down := (Layout.RIVER[1] - Layout.RIVER[0]).normalized()
	spring_level = at(c) - 1.0
	_basin(c, 10.0, spring_level, 2.2)
	var rg := _range(c, 72.0)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var q := _pos(i, j) - c
			var back := -q.dot(down)                 # metres behind the pool
			var side := absf(q.dot(Vector2(-down.y, down.x)))
			if back < 6.0 or side > 62.0:
				continue
			var k := _idx(i, j)
			var lift := spring_level + 26.0 * smoothstep(6.0, 8.5, back) * (1.0 - smoothstep(32.0, 62.0, side))
			if lift > heights[k]:
				heights[k] = lift
				if lift > spring_level + 0.3:
					wet[k] = 0


static func _river() -> void:
	var n := river_pts.size()
	river_level.resize(n)
	river_width.resize(n)
	var lo := spring_level
	for s in n:
		if s > 4:
			lo = minf(lo, at(river_pts[s]) - 1.4)
		river_level[s] = lo
		var f := float(s) / float(n - 1)
		river_width[s] = lerpf(6.0, 15.0, sqrt(f)) * (1.0 + 0.12 * sin(float(s) * 0.17))
	# Ease the steps so the water slopes instead of stair-stepping.
	for _pass in 4:
		for s in range(1, n - 1):
			river_level[s] = minf((river_level[s - 1] + river_level[s] * 2.0 + river_level[s + 1]) * 0.25, river_level[s - 1])
	_channel(river_pts, river_level, river_width)


## Cut a river bed along a path, with banks that rise above the water.
static func _channel(path: PackedVector2Array, level: PackedFloat32Array, width: PackedFloat32Array) -> void:
	var near := _near_path(path, 30.0)
	for k in near:
		var d: float = near[k][0]
		var t: float = near[k][1]
		var wl := _profile_at(level, t)
		var half := _profile_at(width, t) * 0.5
		var h := heights[k]
		var col := paint[k]
		if wet[k] == 1:
			# Already under a lake or pond: deepen at most, never raise banks.
			if d < half:
				heights[k] = minf(h, wl - 0.5 - 1.8 * (1.0 - (d / half) * (d / half)))
			continue
		if d < half:
			var f := d / half
			heights[k] = wl - 0.5 - 1.8 * (1.0 - f * f)
			wet[k] = 1
		else:
			var bank := 5.0 + 0.7 * maxf(h - wl, 0.0)
			if d < half + bank:
				var target := wl + 0.3 + (d - half) * 0.1
				heights[k] = maxf(lerpf(target, h, smoothstep(half, half + bank, d)), wl + 0.15)
			col.a = maxf(col.a, 1.0 - smoothstep(half + 0.5, half + 3.0, d))
		col.r *= smoothstep(half - 1.0, half + 1.5, d)
		col.b *= smoothstep(half + 1.0, half + 4.0, d)
		paint[k] = col


## Leaf litter under the woods, a little wider than the trees.
static func _forest_floor() -> void:
	var nz := FastNoiseLite.new()
	nz.seed = 91
	nz.frequency = 0.04
	for f in Layout.FORESTS:
		var c: Vector2 = f[0]
		var r: float = f[1]
		var rg := _range(c, r * 1.1)
		for j in range(rg.position.y, rg.end.y):
			for i in range(rg.position.x, rg.end.x):
				var p := _pos(i, j)
				var d := p.distance_to(c)
				var v := (1.0 - smoothstep(r * 0.6, r * 1.05, d + nz.get_noise_2d(p.x, p.y) * r * 0.18)) * float(f[2])
				if v <= 0.0:
					continue
				var k := _idx(i, j)
				forest[k] = maxi(forest[k], int(clampf(v, 0.0, 1.0) * 255.0))


static func _normals() -> void:
	normals.resize(N * N)
	for j in N:
		for i in N:
			var k := _idx(i, j)
			var hx := heights[k + 1] - heights[k - 1] if i > 0 and i < N - 1 else 0.0
			var hz := heights[k + N] - heights[k - N] if j > 0 and j < N - 1 else 0.0
			normals[k] = Vector3(-hx, 2.0 * CELL, -hz).normalized()


# ---------------------------------------------------------------- meshes

## The ground as 64 m chunks, each in four levels of detail switched by
## distance; skirts hide the seams between chunks of different detail.
## Points beyond the edge are pulled onto it so the floor ends in a clean
## circle. Vertex colours carry the paint; UV.x = under water, UV.y = leaf
## litter.
static func build_chunks(parent: Node3D, mat: Material) -> int:
	ensure()
	var lods := [[1, 0.0, 240.0], [2, 240.0, 520.0], [4, 520.0, 1000.0], [8, 1000.0, 0.0]]
	var nch := int(ceil(float(N - 1) / CHUNK_CELLS))
	var count := 0
	for cj in nch:
		for ci in nch:
			var i0 := ci * CHUNK_CELLS
			var j0 := cj * CHUNK_CELLS
			var i1 := mini(i0 + CHUNK_CELLS, N - 1)
			var j1 := mini(j0 + CHUNK_CELLS, N - 1)
			var centre := (_pos(i0, j0) + _pos(i1, j1)) * 0.5
			if centre.distance_to(Layout.C) > Layout.R + CHUNK_CELLS * CELL * 0.75:
				continue
			for lod: Array in lods:
				var mesh := _chunk_mesh(i0, j0, i1, j1, int(lod[0]), centre)
				if mesh == null:
					continue
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.material_override = mat
				mi.position = Vector3(centre.x, 0.0, centre.y)
				mi.visibility_range_begin = lod[1]
				mi.visibility_range_end = lod[2]
				# No margins: with fading off a margin is hysteresis, and two
				# neighbouring levels can both stay hidden after a jump of
				# the camera (a hole in the ground) until it moves again.
				mi.visibility_range_begin_margin = 0.0
				mi.visibility_range_end_margin = 0.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				parent.add_child(mi)
				count += 1
	return count


static func _chunk_mesh(i0: int, j0: int, i1: int, j1: int, step: int, centre: Vector2) -> ArrayMesh:
	var cols_i: Array[int] = []
	var i := i0
	while i < i1:
		cols_i.append(i)
		i += step
	cols_i.append(i1)
	var rows_j: Array[int] = []
	var j := j0
	while j < j1:
		rows_j.append(j)
		j += step
	rows_j.append(j1)
	var w := cols_i.size()
	var h := rows_j.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var keep := PackedByteArray()
	verts.resize(w * h)
	norms.resize(w * h)
	cols.resize(w * h)
	uvs.resize(w * h)
	keep.resize(w * h)
	var any := false
	var edge := Layout.R + CELL * 1.5 * step
	for b in h:
		for a in w:
			var gi := cols_i[a]
			var gj := rows_j[b]
			var k := _idx(gi, gj)
			var p := _pos(gi, gj)
			var c := p - Layout.C
			var r := c.length()
			var v := b * w + a
			keep[v] = 1 if r < edge else 0
			if keep[v] == 1:
				any = true
			if r > Layout.R:
				p = Layout.C + c / r * Layout.R
				verts[v] = Vector3(p.x - centre.x, height_at(p.x, p.y), p.y - centre.y)
				norms[v] = normal_at(p.x, p.y)
				cols[v] = paint_at(p.x, p.y)
			else:
				verts[v] = Vector3(p.x - centre.x, heights[k], p.y - centre.y)
				norms[v] = normals[k]
				cols[v] = paint[k]
			uvs[v] = Vector2(1.0 if wet[k] == 1 else 0.0, forest[k] / 255.0)
	if not any:
		return null
	var idx := PackedInt32Array()
	for b in h - 1:
		for a in w - 1:
			var v0 := b * w + a
			var v1 := v0 + 1
			var v2 := v0 + w
			var v3 := v2 + 1
			if keep[v0] + keep[v1] + keep[v2] + keep[v3] == 0:
				continue
			idx.append_array([v0, v1, v2, v1, v3, v2])
	# Skirts round the four sides, both windings.
	var drop := 1.5 + 2.6 * step
	var sides: Array = []
	var top: Array[int] = []
	var bottom: Array[int] = []
	var left: Array[int] = []
	var right: Array[int] = []
	for a in w:
		top.append(a)
		bottom.append((h - 1) * w + a)
	for b in h:
		left.append(b * w)
		right.append(b * w + w - 1)
	sides = [top, bottom, left, right]
	for side: Array[int] in sides:
		var base := verts.size()
		for v in side:
			verts.append(verts[v] - Vector3(0.0, drop, 0.0))
			norms.append(norms[v])
			cols.append(cols[v])
			uvs.append(uvs[v])
		for s in side.size() - 1:
			var a0 := side[s]
			var a1 := side[s + 1]
			if keep[a0] + keep[a1] == 0:
				continue
			var b0 := base + s
			var b1 := base + s + 1
			idx.append_array([a0, a1, b0, a1, b1, b0, a0, b0, a1, a1, b0, b1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Collision for the ground (uniformly scaled by CELL).
static func collision() -> CollisionShape3D:
	ensure()
	var hm := HeightMapShape3D.new()
	hm.map_width = N
	hm.map_depth = N
	var data := PackedFloat32Array()
	data.resize(N * N)
	for k in N * N:
		data[k] = heights[k] / CELL
	hm.map_data = data
	var cs := CollisionShape3D.new()
	cs.shape = hm
	cs.scale = Vector3.ONE * CELL
	var half := (N - 1) * CELL * 0.5
	cs.position = Vector3(ORIGIN.x + half, 0.0, ORIGIN.y + half)
	return cs


## The underside of the floor: rock that drops from the edge and tapers in
## like the root of a floating island, down into the cloud sea. UV.y is the
## depth below the edge (for strata), UV.x runs around the rim.
static func skirt_mesh() -> ArrayMesh:
	ensure()
	var segs := 480
	# [depth below the edge, inset towards the centre]
	var rows := [[0.0, 0.0], [6.0, 0.8], [20.0, 3.0], [44.0, 12.0], [76.0, 34.0], [120.0, 84.0], [175.0, 170.0], [235.0, 300.0], [300.0, 470.0]]
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.05
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array = []
	for r in rows.size():
		var row: Array = []
		for s in segs + 1:
			var a := TAU * float(s % segs) / segs
			var dir := Vector2(cos(a), sin(a))
			var top := Layout.C + dir * Layout.R
			var y0 := minf(height_at(top.x, top.y), 6.0) if r > 1 else height_at(top.x, top.y)
			var depth: float = rows[r][0]
			var inset: float = rows[r][1]
			if r > 0:
				var n := noise.get_noise_2d(float(s) * 4.0, float(r) * 9.0)
				inset += n * (2.0 + depth * 0.12)
				depth += noise.get_noise_2d(float(s) * 2.0 + 50.0, float(r) * 5.0) * depth * 0.18
			var p := Layout.C + dir * (Layout.R - inset)
			row.append(Vector3(p.x, y0 - depth, p.y))
		ring.append(row)
	for r in rows.size() - 1:
		for s in segs:
			var a: Vector3 = ring[r][s]
			var b: Vector3 = ring[r][s + 1]
			var c: Vector3 = ring[r + 1][s]
			var d: Vector3 = ring[r + 1][s + 1]
			for v in [[a, s], [c, s], [b, s + 1], [b, s + 1], [c, s], [d, s + 1]]:
				var q: Vector3 = v[0]
				var rim: Vector3 = ring[0][v[1]]
				st.set_uv(Vector2(float(v[1]) / segs * 320.0, rim.y - q.y))
				st.add_vertex(q)
	# Close the bottom.
	var tip := Vector3(Layout.C.x, (ring[-1][0] as Vector3).y - 60.0, Layout.C.y)
	for s in segs:
		var c: Vector3 = ring[-1][s]
		var d: Vector3 = ring[-1][s + 1]
		for q in [c, tip, d]:
			st.set_uv(Vector2(0.0, 360.0))
			st.add_vertex(q)
	st.generate_normals()
	return st.commit()


## A ribbon of water along a path (river or stream), a little wider than the
## channel so its edges tuck under the banks. UV.y runs down the stream.
static func water_ribbon(path: PackedVector2Array, level: PackedFloat32Array, width: PackedFloat32Array, extra := 2.5) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_d := 0.0
	for s in path.size():
		var p := path[s]
		var fwd := (path[mini(s + 1, path.size() - 1)] - path[maxi(s - 1, 0)]).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		var half := width[s] * 0.5 + extra
		var y := level[s] + 0.02
		var l := Vector3(p.x - side.x * half, y, p.y - side.y * half)
		var r := Vector3(p.x + side.x * half, y, p.y + side.y * half)
		if s > 0:
			dist += path[s].distance_to(path[s - 1])
			for v in [[prev_l, 0.0, prev_d], [l, 0.0, dist], [prev_r, 1.0, prev_d], [prev_r, 1.0, prev_d], [l, 0.0, dist], [r, 1.0, dist]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v[1], v[2]))
				st.add_vertex(v[0])
		prev_l = l
		prev_r = r
		prev_d = dist
	return st.commit()


## Mirror Lake's surface, following its wandering shore (a little past it).
static func lake_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Layout.LAKE
	var y := lake_level - 0.01
	for a in 360:
		var r0 := lake_shape[a] + 3.0
		var r1 := lake_shape[(a + 1) % 360] + 3.0
		var t0 := deg_to_rad(a)
		var t1 := deg_to_rad(a + 1)
		for v in [Vector2.ZERO, Vector2(cos(t0), sin(t0)) * r0, Vector2(cos(t1), sin(t1)) * r1]:
			st.set_normal(Vector3.UP)
			st.set_uv((v as Vector2) / 140.0 * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(Vector3(c.x + v.x, y, c.y + v.y))
	return st.commit()


static func water_disc(c: Vector2, r: float, level: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 64
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		for v in [Vector2.ZERO, Vector2(cos(a0), sin(a0)) * (r + 2.0), Vector2(cos(a1), sin(a1)) * (r + 2.0)]:
			st.set_normal(Vector3.UP)
			st.set_uv((v as Vector2) / (r + 2.0) * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(Vector3(c.x + v.x, level + 0.02, c.y + v.y))
	return st.commit()
