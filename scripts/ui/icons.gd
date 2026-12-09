class_name Icons
## Small line-art icons drawn with canvas calls (our own simple shapes), for
## items, weapons and Arts. Every function draws centred on `c`, fitting a
## box about `s` pixels across.


static func item(ci: CanvasItem, id: String, c: Vector2, s: float, alpha := 1.0) -> void:
	var d := GameData.item_def(id)
	if d.is_empty():
		return
	var col: Color = d.get("color", Color(0.85, 0.87, 0.9))
	col.a *= alpha
	var ink := Color(0.13, 0.15, 0.2, alpha)
	var k := s / 48.0
	match str(d.icon):
		"potion":
			_potion(ci, c, k, col, ink, alpha)
		"fang":
			var pts := PackedVector2Array()
			for i in 13:
				var t := float(i) / 12.0
				var a := lerpf(-0.2, 1.35, t)
				pts.append(c + Vector2(-8 + cos(a) * 14.0, -14 + sin(a) * 26.0) * k + Vector2(6, 2) * k)
			var outer := pts.duplicate()
			for i in range(12, -1, -1):
				var t := float(i) / 12.0
				var a := lerpf(-0.2, 1.35, t)
				var w := (1.0 - t) * 7.0 + 0.6
				outer.append(c + Vector2(-8 + cos(a) * (14.0 - w), -14 + sin(a) * (26.0 - w)) * k + Vector2(6, 2) * k)
			ci.draw_colored_polygon(outer, col)
			outer.append(outer[0])
			ci.draw_polyline(outer, ink, 1.5, true)
		"hide":
			var pts := PackedVector2Array([Vector2(-14, -16), Vector2(-4, -12), Vector2(4, -12), Vector2(14, -16), Vector2(12, -4),
				Vector2(17, 6), Vector2(9, 9), Vector2(10, 17), Vector2(0, 13), Vector2(-10, 17), Vector2(-9, 9), Vector2(-17, 6),
				Vector2(-12, -4)])
			for i in pts.size():
				pts[i] = c + pts[i] * k
			ci.draw_colored_polygon(pts, col)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.5, true)
			ci.draw_line(c + Vector2(-5, -6) * k, c + Vector2(4, 6) * k, Color(ink, 0.35 * alpha), 1.2)
		"gel":
			var pts := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				var r := 15.0 + 2.5 * sin(a * 3.0)
				pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.78 + 3.0) * k)
			ci.draw_colored_polygon(pts, col)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.5, true)
			ci.draw_circle(c + Vector2(-5, -3) * k, 3.5 * k, Color(1, 1, 1, 0.7 * alpha))
		"spine":
			var pts := PackedVector2Array([Vector2(-3, 18), Vector2(3, 18), Vector2(4, 2), Vector2(1, -18), Vector2(-4, 2)])
			for i in pts.size():
				pts[i] = c + pts[i].rotated(0.45) * k
			ci.draw_colored_polygon(pts, col)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.5, true)
			for b in 3:
				var o := c + Vector2(0, 8 - b * 7).rotated(0.45) * k
				ci.draw_line(o, o + Vector2(6, -4).rotated(0.45) * k, ink, 1.5)
		"cap":
			var dome := PackedVector2Array()
			for i in 17:
				var a := PI + PI * i / 16.0
				dome.append(c + Vector2(cos(a) * 17.0, sin(a) * 13.0 + 1.0) * k)
			ci.draw_colored_polygon(dome, col)
			ci.draw_rect(Rect2(c + Vector2(-4, 1) * k, Vector2(8, 14) * k), Color(0.93, 0.88, 0.78, alpha))
			for sp: Vector2 in [Vector2(-8, -5), Vector2(2, -9), Vector2(9, -3)]:
				ci.draw_circle(c + sp * k, 2.2 * k, Color(1, 1, 1, 0.85 * alpha))
			dome.append(dome[0])
			ci.draw_polyline(dome, ink, 1.5, true)
		"crystal":
			var pts := PackedVector2Array([Vector2(0, -19), Vector2(10, -6), Vector2(6, 18), Vector2(-6, 18), Vector2(-10, -6)])
			for i in pts.size():
				pts[i] = c + pts[i] * k
			ci.draw_colored_polygon(pts, col)
			ci.draw_line(c + Vector2(0, -19) * k, c + Vector2(0, 18) * k, Color(1, 1, 1, 0.5 * alpha), 1.5)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.5, true)
		_:
			weapon(ci, str(d.icon), c, s, Color(0.86, 0.88, 0.92, alpha), ink)


static func _potion(ci: CanvasItem, c: Vector2, k: float, col: Color, ink: Color, alpha: float) -> void:
	# Round bulb from the right of the neck, under and round to its left,
	# then up the neck and back down.
	var body := PackedVector2Array()
	for i in 21:
		var a := deg_to_rad(-60.0 + 300.0 * i / 20.0)
		body.append(c + Vector2(cos(a) * 13.0, 6.0 + sin(a) * 12.0) * k)
	body.append(c + Vector2(-4, -6) * k)
	body.append(c + Vector2(-4, -14) * k)
	body.append(c + Vector2(4, -14) * k)
	body.append(c + Vector2(4, -6) * k)
	ci.draw_colored_polygon(body, Color(0.92, 0.95, 1.0, 0.55 * alpha))
	var liquid := PackedVector2Array()
	for i in 13:
		var a := PI * i / 12.0
		liquid.append(c + Vector2(cos(a) * 11.5, 7.0 + sin(a) * 10.5) * k)
	ci.draw_colored_polygon(liquid, col)
	ci.draw_rect(Rect2(c + Vector2(-5, -19) * k, Vector2(10, 5) * k), Color(0.55, 0.38, 0.24, alpha))
	body.append(body[0])
	ci.draw_polyline(body, ink, 1.5, true)
	ci.draw_circle(c + Vector2(-5, 3) * k, 2.4 * k, Color(1, 1, 1, 0.75 * alpha))


## Weapon silhouettes: sword, dagger, greatsword, bow, staff.
static func weapon(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color, ink: Color) -> void:
	var k := s / 48.0
	var rot := -PI * 0.25
	var tr := func(v: Vector2) -> Vector2: return c + v.rotated(rot) * k
	match kind:
		"sword", "dagger", "greatsword":
			var blade := 30.0 if kind == "sword" else (17.0 if kind == "dagger" else 34.0)
			var w := 3.2 if kind == "sword" else (3.0 if kind == "dagger" else 5.2)
			var base := 6.0 if kind != "dagger" else 2.0
			var tip_y := -base - blade
			var pts := PackedVector2Array([tr.call(Vector2(-w, -base)), tr.call(Vector2(w, -base)), tr.call(Vector2(w, tip_y + 6)),
				tr.call(Vector2(0, tip_y)), tr.call(Vector2(-w, tip_y + 6))])
			ci.draw_colored_polygon(pts, col)
			pts.append(pts[0])
			ci.draw_polyline(pts, ink, 1.5, true)
			var gw := 9.0 if kind != "greatsword" else 12.0
			ci.draw_line(tr.call(Vector2(-gw, -base)), tr.call(Vector2(gw, -base)), Color(0.75, 0.6, 0.3, col.a), 4.0 * k + 1.0)
			ci.draw_line(tr.call(Vector2(0, -base)), tr.call(Vector2(0, -base + (11.0 if kind != "greatsword" else 15.0))),
				Color(0.42, 0.28, 0.18, col.a), 4.0 * k + 1.0)
			ci.draw_circle(tr.call(Vector2(0, -base + (12.5 if kind != "greatsword" else 16.5))), 2.6 * k + 0.5, Color(0.75, 0.6, 0.3, col.a))
		"bow":
			var arc := PackedVector2Array()
			for i in 17:
				var a := -1.15 + 2.3 * i / 16.0
				arc.append(c + Vector2(-6 + cos(a) * 16.0, sin(a) * 19.0) * k)
			ci.draw_polyline(arc, Color(0.52, 0.34, 0.2, col.a), 4.0 * k + 1.0, true)
			ci.draw_line(arc[0], arc[arc.size() - 1], Color(0.95, 0.95, 0.9, col.a), 1.2, true)
			ci.draw_line(c + Vector2(-8, 0) * k, c + Vector2(18, 0) * k, Color(0.6, 0.45, 0.3, col.a), 2.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(22, 0) * k, c + Vector2(16, -3.5) * k, c + Vector2(16, 3.5) * k]), col)
		"staff":
			ci.draw_line(tr.call(Vector2(0, 20)), tr.call(Vector2(0, -12)), Color(0.5, 0.34, 0.22, col.a), 4.0 * k + 1.0)
			ci.draw_circle(tr.call(Vector2(0, -17)), 6.5 * k, Color(0.45, 0.85, 1.0, col.a))
			ci.draw_arc(tr.call(Vector2(0, -17)), 8.5 * k, 0, TAU, 16, Color(0.75, 0.6, 0.3, col.a), 1.6, true)
			ci.draw_circle(tr.call(Vector2(-2, -19)), 2.0 * k, Color(1, 1, 1, 0.8 * col.a))


## The four Art slots' icons.
static func art(ci: CanvasItem, i: int, ctr: Vector2, col: Color) -> void:
	match i:
		0:   # rising arc + arrow
			ci.draw_arc(ctr + Vector2(-4, 8), 14, -PI * 0.9, -PI * 0.1, 16, col, 3.0, true)
			ci.draw_line(ctr + Vector2(9, -2), ctr + Vector2(12, -12), col, 3.0)
		1:   # thrust arrow
			ci.draw_line(ctr + Vector2(-14, 8), ctr + Vector2(12, -8), col, 3.0)
			ci.draw_colored_polygon(PackedVector2Array([ctr + Vector2(15, -10), ctr + Vector2(5, -9), ctr + Vector2(11, -1)]), col)
		2:   # spiral ring
			ci.draw_arc(ctr, 12, 0, TAU * 0.8, 20, col, 3.0, true)
			ci.draw_arc(ctr, 5, PI, PI + TAU * 0.7, 12, col, 2.0, true)
		3:   # star over a downward line
			ci.draw_line(ctr + Vector2(0, -4), ctr + Vector2(0, 14), col, 3.0)
			var pts := PackedVector2Array()
			for k in 10:
				var a := -PI / 2 + k * PI / 5
				var rr := 8.0 if k % 2 == 0 else 3.5
				pts.append(ctr + Vector2(0, -8) + Vector2(cos(a), sin(a)) * rr)
			ci.draw_colored_polygon(pts, col)


## A coin for Aur.
static func coin(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, Color(0.98, 0.78, 0.3))
	ci.draw_arc(c, r, 0, TAU, 20, Color(0.55, 0.38, 0.1), 1.5, true)
	ci.draw_arc(c, r * 0.62, 0, TAU, 16, Color(0.75, 0.55, 0.18), 1.2, true)
