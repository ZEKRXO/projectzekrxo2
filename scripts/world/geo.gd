class_name Geo
## Meshes built in code for the stonework the kits don't have: Hearthstead's
## curtain wall with its walkway and merlons, gateway arches, arched stone
## bridges. Faces get flat normals and front-facing winding whichever order
## their corners are given in. Textures come from world-space projection
## (kit.gdshader's world_uv), so no UVs are needed.


static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# Godot's front faces wind clockwise as seen from the front, so their
	# (b - a) x (c - a) points away from the viewer: against the normal.
	var v := [a, b, c] if (b - a).cross(c - a).dot(n) <= 0.0 else [a, c, b]
	for p in v:
		st.set_normal(n)
		st.add_vertex(p)


## A planar quad with corners in order around it.
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	tri(st, a, b, c, n)
	tri(st, a, c, d, n)


static func box(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var c := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
	var faces := [[[1, 2, 6, 5], Vector3.RIGHT], [[0, 4, 7, 3], Vector3.LEFT], [[3, 7, 6, 2], Vector3.UP],
		[[0, 1, 5, 4], Vector3.DOWN], [[4, 5, 6, 7], Vector3.BACK], [[0, 3, 2, 1], Vector3.FORWARD]]
	for f in faces:
		var idx: Array = f[0]
		var n: Vector3 = (xf.basis * (f[1] as Vector3)).normalized()
		quad(st, xf * (c[idx[0]] as Vector3), xf * (c[idx[1]] as Vector3), xf * (c[idx[2]] as Vector3), xf * (c[idx[3]] as Vector3), n)


## A stretch of curtain wall along a circle round `c`, from angle a0 to a1
## (direction (cos a, 0, sin a)), with a walkway on top and merlons on the
## outer edge. y0..y1 is its bottom (buried) and walkway height.
static func ring_wall(st: SurfaceTool, c: Vector3, r: float, a0: float, a1: float, thick: float, y0: float, y1: float) -> void:
	var ri := r - thick * 0.5
	var ro := r + thick * 0.5
	var n := maxi(int(ceil(absf(a1 - a0) * r / 2.6)), 1)
	for i in n:
		var t0 := a0 + (a1 - a0) * float(i) / n
		var t1 := a0 + (a1 - a0) * float(i + 1) / n
		var d0 := Vector3(cos(t0), 0, sin(t0))
		var d1 := Vector3(cos(t1), 0, sin(t1))
		var dm := ((d0 + d1) * 0.5).normalized()
		var p := func(d: Vector3, rad: float, y: float) -> Vector3: return Vector3(c.x + d.x * rad, y, c.z + d.z * rad)
		quad(st, p.call(d0, ro, y0), p.call(d1, ro, y0), p.call(d1, ro, y1), p.call(d0, ro, y1), dm)
		quad(st, p.call(d0, ri, y0), p.call(d1, ri, y0), p.call(d1, ri, y1), p.call(d0, ri, y1), -dm)
		quad(st, p.call(d0, ri, y1), p.call(d1, ri, y1), p.call(d1, ro, y1), p.call(d0, ro, y1), Vector3.UP)
		# A coping lip on the inner edge.
		quad(st, p.call(d0, ri - 0.25, y1 - 0.35), p.call(d1, ri - 0.25, y1 - 0.35), p.call(d1, ri, y1 - 0.35), p.call(d0, ri, y1 - 0.35), Vector3.DOWN)
		quad(st, p.call(d0, ri - 0.25, y1 - 0.35), p.call(d1, ri - 0.25, y1 - 0.35), p.call(d1, ri - 0.25, y1 + 0.15), p.call(d0, ri - 0.25, y1 + 0.15), -dm)
		quad(st, p.call(d0, ri - 0.25, y1 + 0.15), p.call(d1, ri - 0.25, y1 + 0.15), p.call(d1, ri, y1 + 0.15), p.call(d0, ri, y1 + 0.15), Vector3.UP)
		quad(st, p.call(d0, ri, y1), p.call(d1, ri, y1), p.call(d1, ri, y1 + 0.15), p.call(d0, ri, y1 + 0.15), dm)
		if i % 2 == 0:
			var tm := (t0 + t1) * 0.5
			var seg := absf(t1 - t0) * ro
			var b := Basis(Vector3.UP, -(tm + PI * 0.5))
			box(st, Transform3D(b, p.call(dm, ro - 0.38, y1 + 0.7)), Vector3(seg * 0.62, 1.4, 0.76))


## A wall block with a round-topped opening (a gateway). Centred on x,
## standing on y = 0, `depth` along z. Returns nothing; adds to `st`.
static func arch_block(st: SurfaceTool, xf: Transform3D, w: float, h: float, depth: float, open_w: float, spring: float) -> void:
	var hw := w * 0.5
	var ow := open_w * 0.5
	var dz := depth * 0.5
	var segs := 16
	# Face outline: a U-shaped polygon with the opening cut up from the bottom.
	var poly := PackedVector2Array([Vector2(-hw, 0), Vector2(-ow, 0)])
	for k in segs + 1:
		var a := PI - PI * float(k) / segs
		poly.append(Vector2(cos(a) * ow, spring + sin(a) * ow))
	poly.append_array([Vector2(ow, 0), Vector2(hw, 0), Vector2(hw, h), Vector2(-hw, h)])
	var idx := Geometry2D.triangulate_polygon(poly)
	for side: float in [-1.0, 1.0]:
		var n := (xf.basis * Vector3(0, 0, side)).normalized()
		for t in range(0, idx.size(), 3):
			var a2 := poly[idx[t]]
			var b2 := poly[idx[t + 1]]
			var c2 := poly[idx[t + 2]]
			tri(st, xf * Vector3(a2.x, a2.y, dz * side), xf * Vector3(b2.x, b2.y, dz * side), xf * Vector3(c2.x, c2.y, dz * side), n)
	# Underside of the arch and the jambs.
	for k in segs:
		var a0 := PI * float(k) / segs
		var a1 := PI * float(k + 1) / segs
		var p0 := Vector3(cos(a0) * ow, spring + sin(a0) * ow, 0)
		var p1 := Vector3(cos(a1) * ow, spring + sin(a1) * ow, 0)
		var am := (a0 + a1) * 0.5
		var n2 := (xf.basis * Vector3(-cos(am), -sin(am), 0)).normalized()
		quad(st, xf * (p0 + Vector3(0, 0, -dz)), xf * (p1 + Vector3(0, 0, -dz)), xf * (p1 + Vector3(0, 0, dz)), xf * (p0 + Vector3(0, 0, dz)), n2)
	for sx: float in [-1.0, 1.0]:
		var nj := (xf.basis * Vector3(-sx, 0, 0)).normalized()
		quad(st, xf * Vector3(sx * ow, 0, -dz), xf * Vector3(sx * ow, 0, dz), xf * Vector3(sx * ow, spring, dz), xf * Vector3(sx * ow, spring, -dz), nj)
		var no := (xf.basis * Vector3(sx, 0, 0)).normalized()
		quad(st, xf * Vector3(sx * hw, 0, -dz), xf * Vector3(sx * hw, 0, dz), xf * Vector3(sx * hw, h, dz), xf * Vector3(sx * hw, h, -dz), no)
	quad(st, xf * Vector3(-hw, h, -dz), xf * Vector3(hw, h, -dz), xf * Vector3(hw, h, dz), xf * Vector3(-hw, h, dz), (xf.basis * Vector3.UP).normalized())


## An arched stone bridge from bank `a` to bank `b` (y = road height there),
## `w` wide, rising `rise` at the crown, with low parapets. Returns the deck
## points (for collision).
static func bridge(st: SurfaceTool, a: Vector3, b: Vector3, w: float, rise: float) -> Array:
	var n := 14
	var fwd := b - a
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := Vector3(-fwd.z, 0, fwd.x)
	var hw := w * 0.5
	var pts: Array = []
	var under: Array = []
	for i in n + 1:
		var t := float(i) / n
		var p := a.lerp(b, t)
		p.y = lerpf(a.y, b.y, t) + rise * sin(PI * t)
		pts.append(p)
		var u := p
		u.y = lerpf(a.y, b.y, t) - 1.6 + (rise + 0.9) * sin(PI * t)
		under.append(u)
	for i in n:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[i + 1]
		var u0: Vector3 = under[i]
		var u1: Vector3 = under[i + 1]
		var along := (p1 - p0).normalized()
		var up := along.cross(side)
		if up.y < 0.0:
			up = -up
		quad(st, p0 - side * hw, p1 - side * hw, p1 + side * hw, p0 + side * hw, up)
		for sd: float in [-1.0, 1.0]:
			var o: Vector3 = side * hw * sd
			quad(st, p0 + o, p1 + o, u1 + o, u0 + o, side * sd)
			# Parapet.
			var basis := Basis(along, side.cross(along), side)
			var mid := (p0 + p1) * 0.5 + side * (hw - 0.18) * sd + up * 0.42
			box(st, Transform3D(basis.orthonormalized(), mid), Vector3(p0.distance_to(p1) + 0.02, 0.84, 0.36))
		var dn := (u1 - u0).normalized().cross(side)
		if dn.y > 0.0:
			dn = -dn
		quad(st, u0 - side * hw, u1 - side * hw, u1 + side * hw, u0 + side * hw, dn)
	# Posts at each end of the parapets.
	for p in [pts[0], pts[n]]:
		for sd: float in [-1.0, 1.0]:
			box(st, Transform3D(Basis(Vector3.UP, atan2(fwd.x, fwd.z)), (p as Vector3) + side * (hw - 0.18) * sd + Vector3(0, 0.55, 0)), Vector3(0.6, 1.1, 0.6))
	return pts
