extends Control
## The floor map (M) and the minimap: an illustrated top-down picture of
## Floor 1 painted from the terrain itself (hill shading, rock and snow up
## the peaks, water, roads, fields), with every tree stamped in as a crown
## and every house as a roof, so it reads like a hand-drawn map. It renders
## once on a worker thread when the world is built.

const SIZE := 1024
const SPAN := 1432.0                   # metres across the picture

static var texture: ImageTexture
static var _image: Image
static var _task := -1

var hud: Node


static func origin() -> Vector2:
	return Layout.C - Vector2(SPAN, SPAN) * 0.5


## World (x, z) to 0..1 across the picture.
static func to_uv(p: Vector2) -> Vector2:
	return (p - origin()) / SPAN


static func start_render() -> void:
	if _task != -1 or texture != null:
		return
	_task = WorkerThreadPool.add_task(_render)


## Call each frame until it returns the texture.
static func poll() -> ImageTexture:
	if texture == null and _task != -1 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		texture = ImageTexture.create_from_image(_image)
		_image = null
	return texture


static func _render() -> void:
	var t0 := Time.get_ticks_msec()
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var mpp := SPAN / SIZE
	var o := origin()
	var light := Vector3(-0.55, 0.7, -0.45).normalized()
	for py in SIZE:
		for px in SIZE:
			var w := o + Vector2(px + 0.5, py + 0.5) * mpp
			var d := w.distance_to(Layout.C)
			if d > Layout.R + 0.5:
				continue
			img.set_pixel(px, py, _ground_colour(w, light))
	# Trees as crowns lit from the north-west, houses as roofs.
	for t in WorldBuilder.map_trees:
		var c := (Vector2(t.x, t.y) - o) / mpp
		var r := maxf(t.z / mpp, 1.2)
		_disc(img, c, r, Color(0.2, 0.38, 0.22))
		_disc(img, c - Vector2(r, r) * 0.28, r * 0.62, Color(0.32, 0.52, 0.28))
	for b in WorldBuilder.map_bridges:
		_line(img, ((b[0] as Vector2) - o) / mpp, ((b[1] as Vector2) - o) / mpp, 3.0 / mpp, Color(0.86, 0.82, 0.74))
	for h in WorldBuilder.map_houses:
		_rect(img, h[0], h[1], h[2], h[3], o, mpp)
	# Hearthstead's wall, Greywatch Keep and the Spire Gate.
	_ring(img, (Layout.TOWN - o) / mpp, (Layout.TOWN_WALL - 1.4) / mpp, (Layout.TOWN_WALL + 1.4) / mpp, Color(0.9, 0.88, 0.84))
	_ring(img, (Layout.CASTLE - o) / mpp, (Layout.CASTLE_R - 1.6) / mpp, (Layout.CASTLE_R + 1.6) / mpp, Color(0.72, 0.72, 0.76))
	_disc(img, (Layout.CASTLE + Vector2(-4, -3) - o) / mpp, 8.5 / mpp, Color(0.62, 0.62, 0.68))
	_disc(img, (Layout.TOWER - o) / mpp, Layout.TOWER_R / mpp, Color(0.92, 0.94, 1.0))
	_ring(img, (Layout.TOWER - o) / mpp, (Layout.TOWER_R - 3.0) / mpp, (Layout.TOWER_R - 1.5) / mpp, Color(0.45, 0.9, 0.85))
	# A dark rim round the floor's edge.
	_ring(img, (Layout.C - o) / mpp, (Layout.R - 2.5) / mpp, (Layout.R + 0.5) / mpp, Color(0.28, 0.22, 0.18))
	_image = img
	print("[Floor] map painted in %d ms" % (Time.get_ticks_msec() - t0))


static func _ground_colour(w: Vector2, light: Vector3) -> Color:
	if Terrain.is_wet(w.x, w.y):
		var deep := smoothstep(0.0, 1.5, Terrain.lake_level - Terrain.height_at(w.x, w.y))
		return Color(0.42, 0.72, 0.9).lerp(Color(0.26, 0.5, 0.78), deep)
	var h := Terrain.height_at(w.x, w.y)
	var n := Terrain.normal_at(w.x, w.y)
	var pc := Terrain.paint_at(w.x, w.y)
	var col := Color(0.58, 0.76, 0.42).lerp(Color(0.46, 0.64, 0.38), smoothstep(8.0, 36.0, h))
	var slope := 1.0 - n.y
	col = col.lerp(Color(0.6, 0.5, 0.37), smoothstep(0.13, 0.24, slope) * smoothstep(4.0, 16.0, h) * 0.7)
	col = col.lerp(Color(0.52, 0.47, 0.42), smoothstep(0.22, 0.36, slope + smoothstep(30.0, 60.0, h) * 0.2))
	col = col.lerp(Color(0.95, 0.96, 0.99), smoothstep(90.0, 102.0, h) * (1.0 - smoothstep(0.4, 0.58, slope)))
	col = col.lerp(Color(0.92, 0.87, 0.7), smoothstep(0.3, 0.7, pc.a))
	if pc.b > 0.1:
		var stripe := int(floor((w.x + w.y) / 2.0)) % 2 == 0
		col = col.lerp(Color(0.86, 0.74, 0.44) if stripe else Color(0.74, 0.62, 0.38), smoothstep(0.2, 0.6, pc.b))
	col = col.lerp(Color(0.96, 0.91, 0.76), smoothstep(0.3, 0.7, pc.r))
	col = col.lerp(Color(0.86, 0.83, 0.77), smoothstep(0.3, 0.7, pc.g))
	var shade := clampf(n.dot(light) * 1.3, 0.6, 1.15)
	return Color(col.r * shade, col.g * shade, col.b * shade, 1.0)


static func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r - 1), int(c.y + r + 2)):
		for x in range(int(c.x - r - 1), int(c.x + r + 2)):
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d <= r and img.get_pixel(x, y).a > 0.0:
				img.set_pixel(x, y, col)


static func _ring(img: Image, c: Vector2, r0: float, r1: float, col: Color) -> void:
	for y in range(int(c.y - r1 - 1), int(c.y + r1 + 2)):
		for x in range(int(c.x - r1 - 1), int(c.x + r1 + 2)):
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d >= r0 and d <= r1 and img.get_pixel(x, y).a > 0.0:
				img.set_pixel(x, y, col)


static func _line(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var n := int(a.distance_to(b)) + 1
	for k in n + 1:
		_disc(img, a.lerp(b, float(k) / n), w * 0.5, col)


static func _rect(img: Image, c: Vector2, size: Vector2, rot: float, col: Color, o: Vector2, mpp: float) -> void:
	var pc := (c - o) / mpp
	var half := size * 0.5 / mpp
	var reach := half.length() + 1.0
	for y in range(int(pc.y - reach), int(pc.y + reach) + 1):
		for x in range(int(pc.x - reach), int(pc.x + reach) + 1):
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var d := Vector2(x + 0.5, y + 0.5) - pc
			# Into the house's own axes (inverse of WorldBuilder.local).
			var lx := d.x * cos(rot) - d.y * sin(rot)
			var lz := d.x * sin(rot) + d.y * cos(rot)
			if absf(lx) <= half.x and absf(lz) <= half.y:
				var edge := absf(lx) > half.x - 0.8 or absf(lz) > half.y - 0.8
				var ridge := absf(lx) < 0.6
				img.set_pixel(x, y, col.darkened(0.35) if edge else (col.lightened(0.15) if ridge else col))


# ------------------------------------------------------------ the overlay

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func toggle() -> void:
	visible = not visible
	queue_redraw()


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var tex := poll()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.07, 0.72))
	var d := minf(size.x, size.y) * 0.82
	var rect := Rect2((size - Vector2(d, d)) * 0.5, Vector2(d, d))
	var ctr := rect.get_center()
	var font: Font = ThemeDB.fallback_font if hud == null else hud._font()
	draw_circle(ctr, d * 0.5 + 10.0, Color(0.96, 0.97, 0.99, 0.18))
	draw_arc(ctr, d * 0.5 + 6.0, 0, TAU, 128, Color(0.96, 0.97, 0.99, 0.85), 2.5, true)
	if tex == null:
		draw_string(font, ctr - Vector2(150, 0), "Painting the map...", HORIZONTAL_ALIGNMENT_CENTER, 300, 22, Color(1, 1, 1, 0.8))
		return
	draw_texture_rect(tex, rect, false)
	var place := func(p: Vector2) -> Vector2: return rect.position + to_uv(p) * d
	for pl in Layout.PLACES:
		var kind: String = pl[3]
		var at: Vector2 = place.call((pl[1] as Vector2) + (pl[4] if pl.size() > 4 else Vector2.ZERO))
		var fs := 22 if kind == "town" else (17 if kind in ["village", "tower", "castle"] else 15)
		var col := Color(1, 1, 1, 0.95) if kind != "forest" else Color(0.9, 1.0, 0.86, 0.9)
		if kind == "forest":
			at += Vector2(0, 4)
		elif kind == "town":
			at += Vector2(0, -Layout.TOWN_WALL / SPAN * d - 12.0)
		elif kind in ["village", "ruins", "landmark"]:
			at += Vector2(0, 22)
		elif kind == "tower":
			at += Vector2(0, -Layout.TOWER_R / SPAN * d - 10.0)
		elif kind == "castle":
			at += Vector2(0, -Layout.CASTLE_R / SPAN * d - 8.0)
		var text: String = pl[0]
		draw_string_outline(font, at - Vector2(130, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 260, fs, 6, Color(0.1, 0.12, 0.14, 0.85))
		draw_string(font, at - Vector2(130, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 260, fs, col)
	var peaks: Vector2 = place.call(Layout.C + Vector2(382, -470))
	draw_string_outline(font, peaks - Vector2(130, 0), "Greyback Peaks", HORIZONTAL_ALIGNMENT_CENTER, 260, 17, 6, Color(0.1, 0.12, 0.14, 0.85))
	draw_string(font, peaks - Vector2(130, 0), "Greyback Peaks", HORIZONTAL_ALIGNMENT_CENTER, 260, 17, Color(1, 1, 1, 0.95))
	# Waystone, Spire Gate door and the players.
	_diamond(place.call(Layout.TOWN), 7.0, GameData.UI_ACCENT)
	var p: Node3D = hud.player() if hud else null
	if hud and hud.world:
		for other in hud.world.players():
			if other != p and not other.dead:
				draw_circle(place.call(Vector2(other.global_position.x, other.global_position.z)), 5.0, Color(0.4, 0.75, 1.0))
	if p:
		_arrow(place.call(Vector2(p.global_position.x, p.global_position.z)), p._cam_yaw, 11.0)
	# Title and hint below the disc, clear of the HP bar at the top (the HUD
	# hides its other panels while the map is open).
	draw_string_outline(font, Vector2(ctr.x - 200, rect.end.y + 30), "FLOOR 1  ·  VAELMOOR", HORIZONTAL_ALIGNMENT_CENTER, 400, 22, 5, Color(0.05, 0.06, 0.1, 0.7))
	draw_string(font, Vector2(ctr.x - 200, rect.end.y + 30), "FLOOR 1  ·  VAELMOOR", HORIZONTAL_ALIGNMENT_CENTER, 400, 22, Color(1, 1, 1, 0.95))
	draw_string(font, Vector2(rect.end.x + 20, rect.end.y + 30), "M  close map", HORIZONTAL_ALIGNMENT_LEFT, 200, 16, Color(1, 1, 1, 0.7))


func _diamond(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.4), c + Vector2(r, 0), c + Vector2(0, r * 1.4), c + Vector2(-r, 0)]), col)
	draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.4), c + Vector2(r, 0), c + Vector2(0, r * 1.4), c + Vector2(-r, 0), c + Vector2(0, -r * 1.4)]), Color(1, 1, 1, 0.9), 1.5)


## A heading arrow: yaw 0 looks north (-Z, up the map).
func _arrow(c: Vector2, yaw: float, r: float) -> void:
	var f := Vector2(-sin(yaw), -cos(yaw))
	var s := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([c + f * r * 1.3, c - f * r * 0.7 + s * r * 0.8, c - f * r * 0.3, c - f * r * 0.7 - s * r * 0.8])
	draw_colored_polygon(pts, Color(1.0, 0.86, 0.3))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.15, 0.1, 0.05), 2.0)
