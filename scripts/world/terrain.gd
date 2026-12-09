class_name Terrain
## Floor 1's ground as a height field, built from Layout: rolling meadows
## around Hearthstead, mountains along the northern edge, flat pads for the
## city, villages, ruins and the tower, roads pressed into the ground, and
## the river, lake and ponds carved out with banks that hold their water.
## The same numbers drive the visible mesh, the collision and every spot
## where something is placed, on the server and on clients.

const CELL := 2.0
const N := 332                                   # samples per side
const ORIGIN := Vector2(-221.0, -441.0)          # world x, z of sample (0, 0): C - 331

static var heights := PackedFloat32Array()
static var paint := PackedColorArray()           # r dirt road, g paving, b farmland, a sand
static var wet := PackedByteArray()              # 1 = under water
static var river_pts := PackedVector2Array()
static var river_level := PackedFloat32Array()
static var river_width := PackedFloat32Array()
static var outflow_pts := PackedVector2Array()
static var lake_level := 0.0
static var pond_levels: Array[float] = []
static var pad_levels: Array[float] = []
static var road_paths: Array[PackedVector2Array] = []
static var road_d := PackedFloat32Array()        # distance to the nearest dirt road (up to 7 m, else 99)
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
	road_d.resize(N * N)
	road_d.fill(99.0)
	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 0.0055
	nz.fractal_octaves = 3
	var nd := FastNoiseLite.new()
	nd.seed = 23
	nd.frequency = 0.03
	nd.fractal_octaves = 2
	var nr := FastNoiseLite.new()
	nr.seed = 37
	nr.frequency = 0.0105
	nr.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	nr.fractal_octaves = 4
	for j in N:
		for i in N:
			heights[_idx(i, j)] = _natural(_pos(i, j), nz, nd, nr)

	# Flat pads for the city, villages, ruins and the tower.
	pad_levels.clear()
	for pad in Layout.PADS:
		var lvl: float = pad[3]
		if is_nan(lvl):
			lvl = at(pad[0])
		pad_levels.append(lvl)
	pad_levels[5] = pad_levels[4]          # the Spire Gate stands level with its arena
	for k in Layout.PADS.size():
		var pad: Array = Layout.PADS[k]
		_flatten(pad[0], pad[1], pad[2], pad_levels[k])

	for f in Layout.FIELDS:
		_field(f[0], f[1], deg_to_rad(f[2]))
	road_paths.clear()
	for road in Layout.ROADS:
		_road(road)
	_town_streets()
	_paving(Layout.RUINS, 17.0, 0.45)
	_lake()
	pond_levels.clear()
	for pd in Layout.PONDS:
		pond_levels.append(_pond(pd[0], pd[1]))
	_river()
	_outflow()
	print("[Floor] terrain ready in %d ms" % (Time.get_ticks_msec() - t0))


static func _natural(p: Vector2, nz: FastNoiseLite, nd: FastNoiseLite, nr: FastNoiseLite) -> float:
	var calm := smoothstep(70.0, 190.0, p.length())
	var h := nz.get_noise_2d(p.x, p.y) * 7.5 * (0.3 + 0.7 * calm) + nd.get_noise_2d(p.x, p.y) * 1.1
	var m := Layout.mountain_mask(p)
	if m > 0.0:
		var ridge := clampf(nr.get_noise_2d(p.x, p.y) * 0.5 + 0.5, 0.0, 1.0)
		h += m * m * (16.0 + 105.0 * ridge * (0.4 + 0.6 * m))
	return h + 2.0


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


static func _road(pts: Array) -> void:
	var path := Layout.smooth_path(pts, 2.0)
	road_paths.append(path)
	var prof := PackedFloat32Array()
	for p in path:
		prof.append(at(p))
	for _pass in 4:
		var sm := prof.duplicate()
		for s in prof.size():
			var acc := 0.0
			var cnt := 0
			for o in range(-5, 6):
				var q := clampi(s + o, 0, prof.size() - 1)
				acc += prof[q]
				cnt += 1
			sm[s] = acc / cnt
		prof = sm
	var near := _near_path(path, 7.0)
	for k in near:
		var d: float = near[k][0]
		road_d[k] = minf(road_d[k], d)
		var h := _profile_at(prof, near[k][1])
		heights[k] = lerpf(h, heights[k], smoothstep(2.6, 7.0, d))
		var p := _pos(k % N, k / N)
		var col := paint[k]
		var w := 1.0 - smoothstep(1.7, 2.9, d)
		if p.length() < Layout.TOWN_WALL + 3.0:
			col.g = maxf(col.g, w)
		else:
			col.r = maxf(col.r, w)
		col.b *= 1.0 - w
		paint[k] = col


## Hearthstead's cobbled streets: the plaza, four avenues from the gates and
## a ring street between the inner and outer houses.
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


## Carve a round body of water whose surface is `level`.
static func _basin(c: Vector2, r: float, level: float, depth: float) -> void:
	var rg := _range(c, r + 14.0)
	for j in range(rg.position.y, rg.end.y):
		for i in range(rg.position.x, rg.end.x):
			var d := _pos(i, j).distance_to(c)
			if d > r + 14.0:
				continue
			var k := _idx(i, j)
			var col := paint[k]
			if d < r:
				var f := d / r
				heights[k] = level - 0.45 - depth * (1.0 - f * f)
				wet[k] = 1
			else:
				var target := level + 0.3 + (d - r) * 0.07
				heights[k] = maxf(lerpf(target, heights[k], smoothstep(r, r + 14.0, d)), level + 0.15)
			col.a = maxf(col.a, 1.0 - smoothstep(r + 1.0, r + 4.5, d))
			col.b *= smoothstep(r + 2.0, r + 6.0, d)
			paint[k] = col


static func _shore_min(c: Vector2, r: float) -> float:
	var lo := INF
	for a in 32:
		var ang := TAU * a / 32.0
		lo = minf(lo, at(c + Vector2(cos(ang), sin(ang)) * r))
	return lo


static func _lake() -> void:
	lake_level = minf(_shore_min(Layout.LAKE, Layout.LAKE_R + 6.0) - 0.5, at(Layout.LAKE) - 0.3)
	_basin(Layout.LAKE, Layout.LAKE_R, lake_level, 3.0)


static func _pond(c: Vector2, r: float) -> float:
	var level := minf(_shore_min(c, r + 4.0) - 0.4, at(c) - 0.2)
	_basin(c, r, level, 1.4)
	return level


static func _river() -> void:
	var pts: Array = Layout.RIVER.duplicate()
	pts.append(Layout.LAKE)
	river_pts = Layout.smooth_path(pts, 2.0)
	var n := river_pts.size()
	river_level.resize(n)
	river_width.resize(n)
	var lo := INF
	for s in n:
		lo = minf(lo, at(river_pts[s]) - 1.3)
		river_level[s] = maxf(lo, lake_level)
		var f := float(s) / float(n - 1)
		river_width[s] = lerpf(5.0, 12.5, f) * (1.0 + 0.12 * sin(float(s) * 0.17))
	# Ease the steps so the water slopes instead of stair-stepping.
	for _pass in 3:
		for s in range(1, n - 1):
			river_level[s] = minf((river_level[s - 1] + river_level[s] * 2.0 + river_level[s + 1]) * 0.25, river_level[s - 1])
	_channel(river_pts, river_level, river_width)


static func _outflow() -> void:
	var pts: Array = [Layout.LAKE + (Layout.OUTFLOW[0] - Layout.LAKE) * 0.6]
	pts.append_array(Layout.OUTFLOW)
	var last: Vector2 = Layout.OUTFLOW[-1]
	pts.append(last + (last - Layout.OUTFLOW[-2]).normalized() * 20.0)
	outflow_pts = Layout.smooth_path(pts, 2.0)
	var lv := PackedFloat32Array()
	var wd := PackedFloat32Array()
	for s in outflow_pts.size():
		lv.append(lake_level)
		wd.append(7.0)
	_channel(outflow_pts, lv, wd)


## Cut a river bed along a path, with banks that rise above the water.
static func _channel(path: PackedVector2Array, level: PackedFloat32Array, width: PackedFloat32Array) -> void:
	var near := _near_path(path, 26.0)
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
				heights[k] = minf(h, wl - 0.5 - 1.5 * (1.0 - (d / half) * (d / half)))
			continue
		if d < half:
			var f := d / half
			heights[k] = wl - 0.5 - 1.5 * (1.0 - f * f)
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


# ---------------------------------------------------------------- meshes

## The ground mesh: the grid, with points beyond the edge pulled onto it so
## the floor ends in a clean circle. Vertex colours carry the paint.
static func build_mesh() -> ArrayMesh:
	ensure()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(N * N)
	norms.resize(N * N)
	cols.resize(N * N)
	uvs.resize(N * N)
	var keep := PackedByteArray()
	keep.resize(N * N)
	for j in N:
		for i in N:
			var p := _pos(i, j)
			var c := p - Layout.C
			var r := c.length()
			keep[_idx(i, j)] = 1 if r < Layout.R + CELL * 1.5 else 0
			if r > Layout.R:
				p = Layout.C + c / r * Layout.R
			var k := _idx(i, j)
			verts[k] = Vector3(p.x, height_at(p.x, p.y), p.y)
			norms[k] = normal_at(p.x, p.y)
			cols[k] = paint_at(p.x, p.y)
			uvs[k] = Vector2(1.0 if is_wet(p.x, p.y) else 0.0, 0.0)
	var idx := PackedInt32Array()
	for j in N - 1:
		for i in N - 1:
			var a := _idx(i, j)
			var b := a + 1
			var c2 := a + N
			var d := c2 + 1
			if keep[a] + keep[b] + keep[c2] + keep[d] == 0:
				continue
			idx.append_array([a, b, c2, b, d, c2])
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
	var segs := 240
	# [depth below the edge, inset towards the centre]
	var rows := [[0.0, 0.0], [5.0, 0.6], [16.0, 2.5], [34.0, 9.0], [58.0, 26.0], [90.0, 62.0], [130.0, 120.0], [170.0, 205.0]]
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
				st.set_uv(Vector2(float(v[1]) / segs * 160.0, rim.y - q.y))
				st.add_vertex(q)
	# Close the bottom.
	var tip := Vector3(Layout.C.x, (ring[-1][0] as Vector3).y - 40.0, Layout.C.y)
	for s in segs:
		var c: Vector3 = ring[-1][s]
		var d: Vector3 = ring[-1][s + 1]
		for q in [c, tip, d]:
			st.set_uv(Vector2(0.0, 220.0))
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


static func water_disc(c: Vector2, r: float, level: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		for v in [Vector2.ZERO, Vector2(cos(a0), sin(a0)) * (r + 2.0), Vector2(cos(a1), sin(a1)) * (r + 2.0)]:
			st.set_normal(Vector3.UP)
			st.set_uv((v as Vector2) / (r + 2.0) * 0.5 + Vector2(0.5, 0.5))
			st.add_vertex(Vector3(c.x + v.x, level + 0.02, c.y + v.y))
	return st.commit()
