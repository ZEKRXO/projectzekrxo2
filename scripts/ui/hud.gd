extends CanvasLayer
## In-game HUD in our holographic style: frosted white/silver panels, a slanted
## segmented HP bar top-left, compass and zone status top-right, Art slots with
## charge rings bottom-centre, banners, lock-on reticle, the Lens menu and the
## death sequence.

const LensMenu := preload("res://scripts/ui/lens.gd")
const FloorMap := preload("res://scripts/ui/floor_map.gd")
const DeathScreen := preload("res://scripts/ui/death_screen.gd")

var world: Node
var canvas: Control
var lens: Control
var death: Control
var map: Control
var help_visible := true

var _hp_ghost := 1.0
var _hurt_flash := 0.0
var _banner_text := ""
var _banner_style := 0
var _banner_t := 0.0
var _last_safe := true
var _had_player := false
var _time := 0.0


func _ready() -> void:
	layer = 10
	canvas = Control.new()
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_hud)
	add_child(canvas)
	lens = LensMenu.new()
	lens.hud = self
	add_child(lens)
	map = FloorMap.new()
	map.hud = self
	add_child(map)
	FloorMap.start_render()
	death = DeathScreen.new()
	death.hud = self
	add_child(death)
	if not Profile.has_character():
		death.show_new_life(false)
	if Net.last_error != "":
		Net.last_error = ""


func player() -> Player:
	return world.local_player if world else null


func _process(delta: float) -> void:
	_time += delta
	_hurt_flash = max(_hurt_flash - delta * 1.8, 0.0)
	_banner_t = max(_banner_t - delta, 0.0)
	var p := player()
	if p:
		if not _had_player:
			_had_player = true
			_last_safe = true
			banner("Hearthstead  ·  Floor 1", 0)
			if not p.feedback.is_connected(_on_feedback):
				p.feedback.connect(_on_feedback)
		var ratio := p.hp / maxf(p.max_hp, 1.0)
		_hp_ghost = move_toward(_hp_ghost, ratio, delta * (0.35 if _hp_ghost > ratio else 5.0))
		var safe := Vector2(p.global_position.x, p.global_position.z).length() < GameData.SAFE_ZONE_RADIUS
		if safe != _last_safe:
			_last_safe = safe
			banner("Entered Hearthstead  ·  Safe zone" if safe else "Leaving safe zone  ·  PvP active", 0 if safe else 3)
		p.input_enabled = not lens.visible and not death.visible and not map.visible
	else:
		_had_player = false
	canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("lens") and player() and not death.visible:
		lens.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("release_mouse"):
		if lens.visible:
			lens.toggle()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M and player() and not death.visible:
		map.toggle()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_F1:
		help_visible = not help_visible


func banner(text: String, style: int) -> void:
	_banner_text = text
	_banner_style = style
	_banner_t = 3.0


func on_hit_event(target: Node, _point: Vector3) -> void:
	if target == player():
		_hurt_flash = 1.0


func _on_feedback(kind: String, value: float, extra: String) -> void:
	match kind:
		"died":
			lens.visible = false
			death.begin(extra)
		"xp":
			if extra == "level":
				banner("Level up  ·  Lv %d" % player().level, 2)
		"mastery":
			banner("%s mastery %d" % [GameData.weapon(extra).name, int(value)], 2)
		"parry_ok":
			banner("Parry", 4)
		"got_parried":
			banner("Parried!", 3)


# ---------------------------------------------------------------- drawing

func _draw_hud() -> void:
	var p := player()
	var size := canvas.size
	var c := canvas
	if p and not p.dead:
		_draw_status(c, p)
		_draw_party(c, p)
		# The floor map covers the middle of the screen: keep only the bars.
		if not map.visible:
			_draw_compass(c, p, size)
			_draw_minimap(c, p, size)
			_draw_arts(c, p, size)
			_draw_boss(c, p, size)
			_draw_lock(c, p)
			_draw_crosshair(c, p, size)
			if help_visible:
				_draw_help(c, size)
	_draw_vignette(c, p, size)
	_draw_banner(c, size)


## Bow and staff: a crosshair while aiming; the bow's draw fills a ring
## around it and flashes when the shot is fully charged.
func _draw_crosshair(c: Control, p: Player, size: Vector2) -> void:
	if not p.is_ranged() or p.aiming < 0.2:
		return
	var center := size * 0.5
	var a := clampf(p.aiming, 0.0, 1.0)
	var col := Color(1, 1, 1, 0.85 * a)
	var gap := 7.0
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		c.draw_line(center + d * gap, center + d * (gap + 9.0), Color(0.05, 0.06, 0.1, 0.5 * a), 4.0)
		c.draw_line(center + d * gap, center + d * (gap + 9.0), col, 2.0)
	c.draw_circle(center, 1.8, col)
	var dp := p.draw_progress()
	if dp >= 0.0:
		var full := dp >= 0.999
		var ring_col := GameData.UI_GOLD if full else GameData.UI_ACCENT
		c.draw_arc(center, 22.0, 0.0, TAU, 48, Color(0, 0, 0, 0.35 * a), 4.0)
		if dp > 0.0:
			c.draw_arc(center, 22.0, -PI * 0.5, -PI * 0.5 + TAU * dp, 48, ring_col, 3.0)
		if full:
			var pulse := 0.5 + 0.5 * sin(_time * 14.0)
			c.draw_arc(center, 27.0 + pulse * 2.0, 0.0, TAU, 48, Color(ring_col.r, ring_col.g, ring_col.b, 0.5 * pulse), 2.0)


func _font(bold := true) -> Font:
	return GameData.font_bold if bold else GameData.font_regular


func _slant(x: float, y: float, w: float, h: float, skew: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x + skew, y), Vector2(x + w + skew, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _draw_status(c: Control, p: Player) -> void:
	var x := 28.0
	var y := 26.0
	# Name plate
	var plate := Rect2(x, y, 200, 44)
	c.draw_style_box(_panel_box(GameData.UI_PANEL, 10), plate)
	c.draw_string(_font(), Vector2(x + 16, y + 30), p.entity_name, HORIZONTAL_ALIGNMENT_LEFT, 150, 24, GameData.UI_TEXT_DARK)
	_draw_diamond(c, Vector2(x + 182, y + 22), 8.0, p.brand)
	# HP bar (slanted, segmented)
	var bx := x + 212
	var bw := 420.0
	var bh := 24.0
	var by := y + 6
	var skew := 12.0
	c.draw_colored_polygon(_slant(bx - 4, by - 4, bw + 8, bh + 8, skew), Color(1, 1, 1, 0.55))
	c.draw_colored_polygon(_slant(bx, by, bw, bh, skew), Color(0.08, 0.1, 0.14, 0.7))
	var ratio := clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
	if _hp_ghost > ratio:
		c.draw_colored_polygon(_slant(bx, by, bw * _hp_ghost, bh, skew * minf(1.0, _hp_ghost * 8.0)), Color(1, 1, 1, 0.75))
	var hp_col := Color(0.46, 0.92, 0.52)
	if ratio < 0.5:
		hp_col = Color(0.98, 0.82, 0.3)
	if ratio < 0.25:
		hp_col = GameData.UI_DANGER.lerp(Color(1, 0.7, 0.6), 0.5 + 0.5 * sin(_time * 12.0))
	if ratio > 0.0:
		c.draw_colored_polygon(_slant(bx, by, bw * ratio, bh, skew * minf(1.0, ratio * 8.0)), hp_col)
		c.draw_colored_polygon(_slant(bx, by, bw * ratio, bh * 0.35, skew * 0.35 * minf(1.0, ratio * 8.0)), Color(1, 1, 1, 0.25))
	for i in range(1, 10):
		var sx := bx + bw * i / 10.0
		c.draw_line(Vector2(sx + skew, by), Vector2(sx, by + bh), Color(0.05, 0.06, 0.1, 0.45), 2.0)
	c.draw_polyline(_closed(_slant(bx, by, bw, bh, skew)), GameData.UI_LINE, 1.5)
	c.draw_string(_font(), Vector2(bx + bw - 120, by + bh + 22), "%d / %d" % [ceili(p.hp), int(p.max_hp)],
		HORIZONTAL_ALIGNMENT_RIGHT, 120, 20, Color(1, 1, 1, 0.95))
	# Stamina
	var sy := by + bh + 8
	var st := clampf(p.stamina / GameData.STAMINA_MAX, 0.0, 1.0)
	c.draw_colored_polygon(_slant(bx, sy, bw * 0.62, 7, 3), Color(0.08, 0.1, 0.14, 0.55))
	if st > 0.0:
		c.draw_colored_polygon(_slant(bx, sy, bw * 0.62 * st, 7, 3 * minf(1.0, st * 8.0)), GameData.UI_ACCENT)
	# Level + EXP tabs
	var ty := y + 50
	c.draw_style_box(_panel_box(GameData.UI_PANEL, 6), Rect2(x, ty, 62, 24))
	c.draw_string(_font(), Vector2(x + 10, ty + 18), "LV %d" % p.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameData.UI_TEXT_DARK)
	c.draw_style_box(_panel_box(GameData.UI_PANEL_DARK, 6), Rect2(x + 68, ty, 132, 24))
	var need := GameData.xp_to_next(p.level)
	var xr := clampf(float(p.xp) / float(need), 0.0, 1.0)
	c.draw_rect(Rect2(x + 76, ty + 16, 116 * xr, 3), GameData.UI_GOLD)
	c.draw_string(_font(false), Vector2(x + 76, ty + 14), "EXP %d / %d" % [p.xp, need], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.9))


func _draw_party(c: Control, me: Player) -> void:
	var y := 116.0
	for p in world.players():
		if p == me or p.dead:
			continue
		var x := 34.0
		c.draw_style_box(_panel_box(Color(0.96, 0.97, 0.99, 0.55), 6), Rect2(x, y, 250, 30))
		_draw_diamond(c, Vector2(x + 14, y + 15), 6.0, p.brand)
		c.draw_string(_font(), Vector2(x + 26, y + 21), "%s  Lv %d" % [p.entity_name, p.level], HORIZONTAL_ALIGNMENT_LEFT, 120, 17, GameData.UI_TEXT_DARK)
		var r := clampf(p.hp / maxf(p.max_hp, 1.0), 0.0, 1.0)
		c.draw_colored_polygon(_slant(x + 140, y + 10, 100, 10, 4), Color(0.08, 0.1, 0.14, 0.6))
		if r > 0.0:
			c.draw_colored_polygon(_slant(x + 140, y + 10, 100 * r, 10, 4 * minf(1.0, r * 8.0)), Color(0.4, 0.8, 1.0))
		y += 36
		if y > 340:
			break


func _draw_compass(c: Control, p: Player, size: Vector2) -> void:
	var w := 380.0
	var x := size.x - w - 28
	var y := 26.0
	c.draw_style_box(_panel_box(Color(0.96, 0.97, 0.99, 0.5), 8), Rect2(x, y, w, 34))
	var yaw := p._cam_yaw
	var heading := fposmod(-rad_to_deg(yaw), 360.0)   # 0 = north (-Z), clockwise
	var labels := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	var fov := 160.0
	for deg in range(0, 360, 15):
		var rel := wrapf(float(deg) - heading, -180.0, 180.0)
		if absf(rel) > fov * 0.5:
			continue
		var px := x + w * 0.5 + rel / fov * w
		var a := 1.0 - absf(rel) / (fov * 0.5)
		if labels.has(deg):
			var t: String = labels[deg]
			var col := GameData.UI_TEXT_DARK if t != "N" else GameData.UI_DANGER
			col.a = a
			c.draw_string(_font(), Vector2(px - 20, y + 25), t, HORIZONTAL_ALIGNMENT_CENTER, 40, 20 if t.length() == 1 else 15, col)
		else:
			c.draw_line(Vector2(px, y + 10), Vector2(px, y + 22), Color(0.2, 0.24, 0.3, a * 0.6), 1.5)
	# Waystone and arena markers on the strip
	_compass_marker(c, p, Vector3.ZERO, heading, x, y, w, fov, GameData.UI_ACCENT)
	_compass_marker(c, p, WorldBuilder.ARENA, heading, x, y, w, fov, Settlements.ACCENT)
	c.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.5 - 6, y + 34), Vector2(x + w * 0.5 + 6, y + 34), Vector2(x + w * 0.5, y + 27)]), GameData.UI_TEXT_DARK)
	# Zone status pill
	var safe := Vector2(p.global_position.x, p.global_position.z).length() < GameData.SAFE_ZONE_RADIUS
	var region := Layout.region_name(Vector2(p.global_position.x, p.global_position.z)).to_upper()
	var txt := "FLOOR 1  ·  HEARTHSTEAD  ·  SAFE" if safe else "%s  ·  PVP ACTIVE" % region
	var col := GameData.UI_ACCENT if safe else GameData.UI_DANGER
	var pill := Rect2(size.x - 28 - 300, y + 42, 300, 26)
	c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.55), 13), pill)
	c.draw_circle(Vector2(pill.position.x + 16, pill.position.y + 13), 5, col)
	c.draw_string(_font(), Vector2(pill.position.x + 28, pill.position.y + 19), txt, HORIZONTAL_ALIGNMENT_LEFT, 268, 16, Color(1, 1, 1, 0.95))


## A round minimap under the compass: the floor map around you, north up,
## with your heading, party members and the Waystone.
func _draw_minimap(c: Control, p: Player, size: Vector2) -> void:
	var tex := FloorMap.poll()
	if tex == null:
		return
	var r := 92.0
	var ctr := Vector2(size.x - 28 - r - 8, 26 + 34 + 42 + 26 + 16 + r)
	var view := 110.0                       # metres from centre to edge
	var me := Vector2(p.global_position.x, p.global_position.z)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for k in 48:
		var a := TAU * k / 48.0
		var d := Vector2(cos(a), sin(a))
		pts.append(ctr + d * r)
		uvs.append(FloorMap.to_uv(me + d * view))
		cols.append(Color.WHITE)
	c.draw_circle(ctr, r + 5.0, Color(0.96, 0.97, 0.99, 0.55))
	c.draw_circle(ctr, r + 1.0, Color(0.1, 0.12, 0.16, 0.9))
	c.draw_polygon(pts, cols, uvs, tex)
	c.draw_arc(ctr, r + 2.5, 0, TAU, 64, Color(1, 1, 1, 0.9), 2.0, true)
	var to_px := func(w: Vector2) -> Vector2: return ctr + (w - me) / view * r
	var ws: Vector2 = to_px.call(Layout.TOWN)
	if ws.distance_to(ctr) < r - 6.0:
		c.draw_colored_polygon(PackedVector2Array([ws + Vector2(0, -7), ws + Vector2(5, 0), ws + Vector2(0, 7), ws + Vector2(-5, 0)]), GameData.UI_ACCENT)
	if world:
		for other in world.players():
			if other != p and not other.dead:
				var op: Vector2 = to_px.call(Vector2(other.global_position.x, other.global_position.z))
				if op.distance_to(ctr) < r - 4.0:
					c.draw_circle(op, 4.0, Color(0.4, 0.75, 1.0))
		for m in world.mobs():
			if m.dead:
				continue
			var mp: Vector2 = to_px.call(Vector2(m.global_position.x, m.global_position.z))
			if mp.distance_to(ctr) < r - 4.0:
				c.draw_circle(mp, 5.0 if m.is_boss else 2.6, Color(0.95, 0.3, 0.25, 0.9))
	var yaw := p._cam_yaw
	var f := Vector2(-sin(yaw), -cos(yaw))
	var sd := Vector2(-f.y, f.x)
	var arrow := PackedVector2Array([ctr + f * 10.0, ctr - f * 6.0 + sd * 6.5, ctr - f * 2.5, ctr - f * 6.0 - sd * 6.5])
	c.draw_colored_polygon(arrow, Color(1.0, 0.86, 0.3))
	arrow.append(arrow[0])
	c.draw_polyline(arrow, Color(0.15, 0.1, 0.05), 1.5)
	c.draw_string(_font(), ctr + Vector2(-8, -r + 18), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 15, GameData.UI_DANGER)
	c.draw_string(_font(false), ctr + Vector2(-r, r + 22), "M  map", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 14, Color(1, 1, 1, 0.75))


func _compass_marker(c: Control, p: Player, target: Vector3, heading: float, x: float, y: float, w: float, fov: float, col: Color) -> void:
	var to := target - p.global_position
	if Vector2(to.x, to.z).length() < 3.0:
		return
	var bearing := fposmod(rad_to_deg(atan2(to.x, -to.z)), 360.0)
	var rel := wrapf(bearing - heading, -180.0, 180.0)
	rel = clampf(rel, -fov * 0.5, fov * 0.5)
	var px := x + w * 0.5 + rel / fov * w
	c.draw_colored_polygon(PackedVector2Array([Vector2(px, y + 2), Vector2(px + 5, y + 8), Vector2(px, y + 14), Vector2(px - 5, y + 8)]), col)


func _draw_arts(c: Control, p: Player, size: Vector2) -> void:
	var r := 30.0
	var gap := 86.0
	var cx := size.x * 0.5 - gap * 1.5
	var cy := size.y - 70.0
	c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.45), 30), Rect2(cx - r - 18, cy - r - 12, gap * 3 + r * 2 + 36, r * 2 + 44))
	for i in 4:
		var art: Dictionary = p.arts()[i]
		var center := Vector2(cx + gap * i, cy)
		var need: float = art.charge
		var ch: float = p.art_charge[i] / need
		var full := ch >= 0.999
		var charging := p.charging_slot == i
		var base := GameData.UI_PANEL
		if charging:
			base = Color(1, 1, 1, 0.92)
		c.draw_circle(center, r, base)
		c.draw_arc(center, r, 0, TAU, 48, GameData.UI_LINE, 1.5, true)
		var ring_col := GameData.UI_GOLD if full else GameData.UI_ACCENT
		if ch > 0.0:
			c.draw_arc(center, r + 5, -PI / 2, -PI / 2 + TAU * clampf(ch, 0.0, 1.0), 48, ring_col, 4.0, true)
		if full:
			var pulse := 0.5 + 0.5 * sin(_time * 6.0 + i)
			c.draw_arc(center, r + 10 + pulse * 3, 0, TAU, 48, Color(ring_col.r, ring_col.g, ring_col.b, 0.35 * pulse), 2.0, true)
		var flash := p.art_flash(i)
		if flash > 0.0:
			c.draw_circle(center, r + 14 * (1.0 - flash / 0.6), Color(1, 1, 1, flash))
		_draw_art_icon(c, i, center, GameData.UI_TEXT_DARK)
		c.draw_string(_font(), Vector2(center.x - r - 2, center.y - r + 12), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
			GameData.UI_TEXT_DARK if not charging else GameData.UI_ACCENT.darkened(0.3))
		c.draw_string(_font(), Vector2(center.x - 60, center.y + r + 26), art.name, HORIZONTAL_ALIGNMENT_CENTER, 120, 14,
			Color(1, 1, 1, 1.0 if full or charging else 0.75))


## Small line-art icons for each Art (our own simple shapes).
func _draw_art_icon(c: Control, i: int, ctr: Vector2, col: Color) -> void:
	match i:
		0:   # Rising Arc: upward arc + arrow
			c.draw_arc(ctr + Vector2(-4, 8), 14, -PI * 0.9, -PI * 0.1, 16, col, 3.0, true)
			c.draw_line(ctr + Vector2(9, -2), ctr + Vector2(12, -12), col, 3.0)
		1:   # Lancer's Line: thrust arrow
			c.draw_line(ctr + Vector2(-14, 8), ctr + Vector2(12, -8), col, 3.0)
			c.draw_colored_polygon(PackedVector2Array([ctr + Vector2(15, -10), ctr + Vector2(5, -9), ctr + Vector2(11, -1)]), col)
		2:   # Gale Wheel: spiral ring
			c.draw_arc(ctr, 12, 0, TAU * 0.8, 20, col, 3.0, true)
			c.draw_arc(ctr, 5, PI, PI + TAU * 0.7, 12, col, 2.0, true)
		3:   # Starfall Cleave: star over a downward line
			c.draw_line(ctr + Vector2(0, -4), ctr + Vector2(0, 14), col, 3.0)
			var pts := PackedVector2Array()
			for k in 10:
				var a := -PI / 2 + k * PI / 5
				var rr := 8.0 if k % 2 == 0 else 3.5
				pts.append(ctr + Vector2(0, -8) + Vector2(cos(a), sin(a)) * rr)
			c.draw_colored_polygon(pts, col)


func _draw_boss(c: Control, p: Player, size: Vector2) -> void:
	for m in world.mobs():
		if not m.is_boss or m.dead or not m.engaged:
			continue
		if m.global_position.distance_to(p.global_position) > 45.0:
			continue
		var w := 560.0
		var x := size.x * 0.5 - w * 0.5
		var y := 150.0
		c.draw_string(_font(), Vector2(x, y - 8), m.entity_name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color(1, 1, 1, 0.95))
		c.draw_colored_polygon(_slant(x, y, w, 12, 6), Color(0.08, 0.1, 0.14, 0.7))
		var r := clampf(m.hp / maxf(m.max_hp, 1.0), 0.0, 1.0)
		if r > 0.0:
			c.draw_colored_polygon(_slant(x, y, w * r, 12, 6 * minf(1.0, r * 8.0)), Color(0.66, 0.46, 1.0))
		c.draw_polyline(_closed(_slant(x, y, w, 12, 6)), Color(1, 1, 1, 0.6), 1.0)
		return


func _draw_lock(c: Control, p: Player) -> void:
	if p.lock_target == null or not is_instance_valid(p.lock_target) or p.camera == null:
		return
	var pos := p.lock_target.chest_point()
	if p.camera.is_position_behind(pos):
		return
	var sp := p.camera.unproject_position(pos)
	var s := 18.0 + 3.0 * sin(_time * 5.0)
	var col := Color(1, 1, 1, 0.9)
	for k in 4:
		var a := _time * 1.5 + k * PI / 2
		var d := Vector2(cos(a), sin(a))
		var n := Vector2(-d.y, d.x)
		var tip := sp + d * s
		c.draw_colored_polygon(PackedVector2Array([tip, tip + d * 9 + n * 5, tip + d * 9 - n * 5]), col)


func _draw_help(c: Control, size: Vector2) -> void:
	var lmb := "LMB combo"
	var p := player()
	if p and p.weapon_kind == "bow":
		lmb = "LMB tap to shoot, hold to draw"
	elif p and p.weapon_kind == "staff":
		lmb = "LMB cast"
	var lines := ["WASD move  ·  Space jump  ·  Shift tap dodge, hold sprint", lmb + "  ·  R special  ·  F block, tap to parry",
		"Hold 1-4 charge Art, release when full  ·  Q / MMB lock on", "Tab the Lens  ·  M map  ·  Esc free mouse  ·  F1 hide help"]
	var y := size.y - 24.0 - lines.size() * 20
	c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.45), 10), Rect2(18, y - 20, 470, lines.size() * 20 + 12))
	for l in lines:
		c.draw_string(_font(false), Vector2(28, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))
		y += 20


func _draw_vignette(c: Control, p: Player, size: Vector2) -> void:
	var low := 0.0
	if p and not p.dead:
		var r := p.hp / maxf(p.max_hp, 1.0)
		if r < 0.3:
			low = (0.3 - r) / 0.3 * (0.6 + 0.4 * sin(_time * 5.0))
	var a := clampf(_hurt_flash * 0.45 + low * 0.35, 0.0, 0.8)
	if a <= 0.01:
		return
	var col := Color(0.9, 0.05, 0.05, a)
	var clear := Color(0.9, 0.05, 0.05, 0.0)
	var edge := minf(size.x, size.y) * 0.22
	_grad_rect(c, Rect2(0, 0, size.x, edge), col, clear, true)
	_grad_rect(c, Rect2(0, size.y - edge, size.x, edge), clear, col, true)
	_grad_rect(c, Rect2(0, 0, edge, size.y), col, clear, false)
	_grad_rect(c, Rect2(size.x - edge, 0, edge, size.y), clear, col, false)


func _grad_rect(c: Control, r: Rect2, a: Color, b: Color, vertical: bool) -> void:
	var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
	var cols: PackedColorArray
	if vertical:
		cols = PackedColorArray([a, a, b, b])
	else:
		cols = PackedColorArray([a, b, b, a])
	c.draw_polygon(pts, cols)


func _draw_banner(c: Control, size: Vector2) -> void:
	if _banner_t <= 0.0 or _banner_text == "":
		return
	var a := clampf(minf(_banner_t, 3.0 - _banner_t) * 3.0, 0.0, 1.0)
	var col := Color(1, 1, 1, a)
	match _banner_style:
		1: col = Color(1.0, 0.45, 0.4, a)
		2: col = Color(GameData.UI_GOLD.r, GameData.UI_GOLD.g, GameData.UI_GOLD.b, a)
		3: col = Color(1.0, 0.55, 0.45, a)
		4: col = Color(0.85, 0.97, 1.0, a)
	var y := size.y * 0.26
	var w := 640.0
	var x := size.x * 0.5 - w * 0.5
	c.draw_style_box(_panel_box(Color(0.05, 0.07, 0.12, 0.45 * a), 8), Rect2(x + 40, y - 36, w - 80, 62))
	c.draw_line(Vector2(x + 60, y - 30), Vector2(x + w - 60, y - 30), Color(col.r, col.g, col.b, a * 0.6), 1.5)
	c.draw_string(_font(), Vector2(x, y + 4), _banner_text, HORIZONTAL_ALIGNMENT_CENTER, w, 34, col)
	c.draw_line(Vector2(x + 60, y + 18), Vector2(x + w - 60, y + 18), Color(col.r, col.g, col.b, a * 0.6), 1.5)


func _draw_diamond(c: Control, ctr: Vector2, r: float, brand: int) -> void:
	var col: Color = GameData.BRAND_COLORS[brand]
	var outline := Color(0.15, 0.17, 0.22)
	var pts := PackedVector2Array([ctr + Vector2(0, -r), ctr + Vector2(r, 0), ctr + Vector2(0, r), ctr + Vector2(-r, 0)])
	c.draw_colored_polygon(pts, col)
	c.draw_polyline(_closed(pts), outline, 1.5)
	if brand == GameData.Brand.AGGRESSOR:
		c.draw_line(ctr + Vector2(r * 0.2, -r * 0.8), ctr + Vector2(r * 0.8, -r * 0.2), outline, 2.0)
	elif brand == GameData.Brand.BRANDED:
		c.draw_line(ctr + Vector2(0, -r), ctr + Vector2(0, r), outline, 2.0)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


func _panel_box(col: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(1, 1, 1, 0.5) if col.v > 0.5 else Color(1, 1, 1, 0.18)
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	return sb
