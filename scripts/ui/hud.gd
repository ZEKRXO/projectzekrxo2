extends CanvasLayer
## In-game HUD in our holographic style: frosted white/silver panels, a slanted
## segmented HP bar bottom-left, compass and zone status top-right, the hotbar
## bottom-centre (see inventory.gd), what E would do, things picked up,
## banners, lock-on reticle, the Lens menu, the bag and the death sequence.

const LensMenu := preload("res://scripts/ui/lens.gd")
const FloorMap := preload("res://scripts/ui/floor_map.gd")
const DeathScreen := preload("res://scripts/ui/death_screen.gd")
const BagUI := preload("res://scripts/ui/inventory.gd")

var world: Node
var canvas: Control
var lens: Control
var death: Control
var map: Control
var bag: Control
var help_visible := true
var _toasts: Array = []          # [{"text", "color", "id", "t"}]
var _prompt := {}                # the interactable E would use now

var _hp_ghost := 1.0
var _hurt_flash := 0.0
var _banner_text := ""
# The place card: a big title when you walk into a named place.
const PLACE_KINDS := {"town": "Town  ·  Safe zone", "village": "Village", "castle": "Keep", "ruins": "Ruins",
	"tower": "The way up", "landmark": "Landmark", "water": "Lake", "forest": "Forest", "highland": "Highland",
	"mountains": "Mountains", "fields": "Open country", "dungeon": "Dungeon"}
var _place := ""
var _place_pending := ""
var _place_hold := 0.0
var _place_title := ""
var _place_sub := ""
var _place_t := 0.0
var _place_seen := {}             # name -> time it was last shown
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
	bag = BagUI.new()
	bag.hud = self
	add_child(bag)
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
			if not p.feedback.is_connected(_on_feedback):
				p.feedback.connect(_on_feedback)
		var ratio := p.hp / maxf(p.max_hp, 1.0)
		_hp_ghost = move_toward(_hp_ghost, ratio, delta * (0.35 if _hp_ghost > ratio else 5.0))
		var safe := Vector2(p.global_position.x, p.global_position.z).length() < GameData.SAFE_ZONE_RADIUS
		if safe != _last_safe:
			_last_safe = safe
			banner("Safe zone" if safe else "Leaving safe zone  ·  PvP active", 0 if safe else 3)
		_track_place(p, delta)
		p.input_enabled = not lens.visible and not death.visible and not map.visible and not bag.is_open
		_prompt = _nearest_interactable(p)
	else:
		_had_player = false
		_prompt = {}
	for t in _toasts:
		t.t = float(t.t) - delta
	_toasts = _toasts.filter(func(t): return float(t.t) > 0.0)
	canvas.queue_redraw()


## The closest thing E would use, if any is in reach.
func _nearest_interactable(p: Player) -> Dictionary:
	if world == null or not world.has_method("interactables") or p.dead:
		return {}
	var best := {}
	var bd := INF
	for it: Dictionary in world.interactables():
		var at: Vector3 = it.pos
		var d := Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() if it.get("flat", false) \
			else p.global_position.distance_to(at)
		if d < float(it.r) and d < bd:
			bd = d
			best = it
	return best


func _interact() -> void:
	var p := player()
	if p == null or _prompt.is_empty():
		return
	if _prompt.what == "shop":
		bag.toggle(true)
	else:
		p.ask("srv_interact", [str(_prompt.what)])


func toast(text: String, col: Color, id := "") -> void:
	_toasts.push_front({"text": text, "color": col, "id": id, "t": 4.0})
	if _toasts.size() > 6:
		_toasts.resize(6)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("lens") and player() and not death.visible:
		bag.close()
		lens.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory") and player() and not death.visible and not lens.visible and not map.visible:
		bag.toggle(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and player() and not death.visible and not lens.visible and not map.visible:
		if bag.is_open and bag.shop:
			bag.close()
		elif not bag.is_open:
			_interact()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("release_mouse"):
		if lens.visible:
			lens.toggle()
		elif bag.is_open:
			bag.close()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_M and player() and not death.visible:
		map.toggle()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_F1:
		help_visible = not help_visible


## Shows the place card once the player has been inside a new named place
## for a moment (no flicker along a border; not again for a minute).
func _track_place(p: Player, delta: float) -> void:
	_place_t = maxf(_place_t - delta, 0.0)
	var at := Vector2(p.global_position.x, p.global_position.z)
	var nm := Layout.region_name(at)
	var kind := Layout.region_kind(at)
	if Dungeon.contains(p.global_position):
		nm = Dungeon.room_name(p.global_position)
		nm = "The Hollow" if nm == "the Hollow" else nm
		kind = "dungeon"
	if nm == _place:
		_place_pending = ""
		return
	if nm != _place_pending:
		_place_pending = nm
		_place_hold = 0.0
		return
	_place_hold += delta
	if _place_hold < 1.2:
		return
	_place = nm
	_place_pending = ""
	if _time - float(_place_seen.get(nm, -999.0)) < 60.0:
		return
	_place_seen[nm] = _time
	_place_title = nm
	_place_sub = String(PLACE_KINDS.get(kind, "")) + ("" if kind == "town" else "  ·  Floor 1")
	_place_t = 4.5


func _draw_place(c: Control, size: Vector2) -> void:
	if _place_t <= 0.0 or _place_title == "":
		return
	var a := clampf(minf((4.5 - _place_t) * 2.0, _place_t * 1.2), 0.0, 1.0)
	var y := size.y * 0.15
	var w := 760.0
	var x := size.x * 0.5 - w * 0.5
	var glow := Color(0.0, 0.0, 0.0, 0.35 * a)
	c.draw_string(_font(), Vector2(x + 2, y + 2), _place_title, HORIZONTAL_ALIGNMENT_CENTER, w, 46, glow)
	c.draw_string(_font(), Vector2(x, y), _place_title, HORIZONTAL_ALIGNMENT_CENTER, w, 46, Color(1, 1, 1, a))
	var lw := 150.0 + 90.0 * a
	var ly := y + 16
	var cx := size.x * 0.5
	c.draw_line(Vector2(cx - lw, ly), Vector2(cx - 10, ly), Color(1, 1, 1, 0.7 * a), 1.5)
	c.draw_line(Vector2(cx + 10, ly), Vector2(cx + lw, ly), Color(1, 1, 1, 0.7 * a), 1.5)
	c.draw_colored_polygon(PackedVector2Array([Vector2(cx, ly - 5), Vector2(cx + 5, ly), Vector2(cx, ly + 5), Vector2(cx - 5, ly)]),
		Color(GameData.UI_ACCENT.r, GameData.UI_ACCENT.g, GameData.UI_ACCENT.b, a))
	c.draw_string(_font(), Vector2(x + 1, y + 45), _place_sub.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w, 17, glow)
	c.draw_string(_font(), Vector2(x, y + 44), _place_sub.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color(0.92, 0.95, 1.0, 0.9 * a))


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
		"loot":
			if extra == "full":
				toast("Your bag is full", GameData.UI_DANGER)
				return
			for part in extra.split(";"):
				var bits := part.split(":")
				if bits.size() < 3:
					continue
				if bits[0] == "aur":
					toast("+%s Aur" % bits[1], GameData.UI_GOLD, "aur")
				else:
					var it := {"id": bits[0], "n": int(bits[1]), "r": int(bits[2])}
					var n := int(bits[1])
					toast(GameData.item_name(it) + (" x%d" % n if n > 1 else ""), GameData.rarity_color(it), bits[0])
					if GameData.is_weapon_item(bits[0]) and int(bits[2]) >= 2:
						banner("%s!" % GameData.item_name(it), 2)
		"used":
			toast(GameData.item_name({"id": extra}), Color(0.75, 1.0, 0.8), extra)
		"shop":
			if extra == "poor":
				toast("Not enough Aur", GameData.UI_DANGER)
			elif extra == "full":
				toast("Your bag is full", GameData.UI_DANGER)
			elif extra.begins_with("bought:"):
				toast("Bought %s  ·  -%d Aur" % [GameData.item_name({"id": extra.substr(7)}), int(value)], GameData.UI_GOLD, extra.substr(7))
			elif extra.begins_with("sold:"):
				toast("Sold  ·  +%d Aur" % int(value), GameData.UI_GOLD, "aur")
			elif extra == "far":
				toast("Cosmetics are sold at the Provisioner in Hearthstead", GameData.UI_DANGER)
		"cosmetic":
			var how := extra.get_slice(":", 0)
			var c := GameData.cosmetic(extra.get_slice(":", 1))
			if c.is_empty():
				return
			if how == "found":
				banner("Rare find: %s" % c.name, 2)
				toast("%s  ·  added to your wardrobe" % c.name, GameData.UI_GOLD)
			else:
				toast("Bought %s  ·  -%d Aur  ·  in your wardrobe" % [c.name, int(value)], GameData.UI_GOLD)
		"gate":
			banner("The way into %s opens" % Dungeon.ROOM_NAMES[int(value) + 1], 4)
		"zone":
			banner("The Hollow", 3)
		"spire":
			banner("The way up is still being raised  ·  Floor 2 opens in a coming update", 4)


# ---------------------------------------------------------------- drawing

func _draw_hud() -> void:
	var p := player()
	var size := canvas.size
	var c := canvas
	if p and not p.dead:
		_draw_status(c, p, size)
		_draw_party(c, p)
		# The floor map covers the middle of the screen: keep only the bars.
		if not map.visible:
			_draw_compass(c, p, size)
			if not Dungeon.contains(p.global_position):
				_draw_minimap(c, p, size)
			_draw_boss(c, p, size)
			_draw_lock(c, p)
			_draw_crosshair(c, p, size)
			_draw_prompt(c, size)
			_draw_toasts(c, size)
			if help_visible:
				_draw_help(c, size)
	_draw_vignette(c, p, size)
	_draw_place(c, size)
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


func _draw_status(c: Control, p: Player, size: Vector2) -> void:
	var x := 28.0
	var base := size.y - 26.0
	# Name plate with the Brand diamond
	var plate := Rect2(x, base - 114, 236, 34)
	c.draw_style_box(_panel_box(GameData.UI_PANEL, 10), plate)
	c.draw_string(_font(), Vector2(x + 14, plate.position.y + 25), p.entity_name, HORIZONTAL_ALIGNMENT_LEFT, 170, 22, GameData.UI_TEXT_DARK)
	_draw_diamond(c, Vector2(x + 218, plate.position.y + 17), 7.5, p.brand)
	# HP bar (slanted, segmented)
	var bx := x
	var bw := 330.0
	var bh := 22.0
	var by := base - 70.0
	var skew := 10.0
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
	c.draw_string(_font(), Vector2(bx + bw - 128, by - 8), "%d / %d" % [ceili(p.hp), int(p.max_hp)],
		HORIZONTAL_ALIGNMENT_RIGHT, 128, 19, Color(1, 1, 1, 0.95))
	c.draw_string(_font(false), Vector2(bx + 4, by - 8), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))
	# Stamina
	var sy := by + bh + 6
	var st := clampf(p.stamina / GameData.STAMINA_MAX, 0.0, 1.0)
	c.draw_colored_polygon(_slant(bx, sy, bw * 0.62, 7, 3), Color(0.08, 0.1, 0.14, 0.55))
	if st > 0.0:
		c.draw_colored_polygon(_slant(bx, sy, bw * 0.62 * st, 7, 3 * minf(1.0, st * 8.0)), GameData.UI_ACCENT)
	# Level + EXP
	var ty := sy + 14
	c.draw_style_box(_panel_box(GameData.UI_PANEL, 6), Rect2(x, ty, 58, 22))
	c.draw_string(_font(), Vector2(x + 9, ty + 17), "LV %d" % p.level, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, GameData.UI_TEXT_DARK)
	c.draw_style_box(_panel_box(GameData.UI_PANEL_DARK, 6), Rect2(x + 64, ty, 160, 22))
	var need := GameData.xp_to_next(p.level)
	var xr := clampf(float(p.xp) / float(need), 0.0, 1.0)
	c.draw_rect(Rect2(x + 72, ty + 15, 144 * xr, 3), GameData.UI_GOLD)
	c.draw_string(_font(false), Vector2(x + 72, ty + 13), "EXP %d / %d" % [p.xp, need], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.9))
	Icons.coin(c, Vector2(x + 240, ty + 11), 7.0)
	c.draw_string(_font(), Vector2(x + 252, ty + 17), str(p.aur), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GameData.UI_GOLD)


## What E would do here, above the hotbar.
func _draw_prompt(c: Control, size: Vector2) -> void:
	if _prompt.is_empty() or bag.is_open:
		return
	var txt := str(_prompt.text)
	var f := _font()
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 64
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y - 160, w, 34)
	c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.6), 17), r)
	c.draw_style_box(_panel_box(GameData.UI_PANEL, 6), Rect2(r.position + Vector2(8, 5), Vector2(26, 24)))
	c.draw_string(f, r.position + Vector2(8, 24), "E", HORIZONTAL_ALIGNMENT_CENTER, 26, 18, GameData.UI_TEXT_DARK)
	c.draw_string(f, r.position + Vector2(44, 24), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.95))


## Things picked up, bought or used, stacked on the right.
func _draw_toasts(c: Control, size: Vector2) -> void:
	var y := size.y - 150.0
	for t: Dictionary in _toasts:
		var a := clampf(float(t.t) * 2.0, 0.0, 1.0)
		var w := 290.0
		var x := size.x - 28.0 - w + (1.0 - a) * 30.0
		c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.55 * a), 8), Rect2(x, y - 26, w, 32))
		var col: Color = t.color
		col.a = a
		var id := str(t.id)
		if id == "aur":
			Icons.coin(c, Vector2(x + 18, y - 10), 8.0)
		elif id != "":
			Icons.item(c, id, Vector2(x + 18, y - 10), 26.0, a)
		c.draw_string(_font(), Vector2(x + 36, y - 3), str(t.text), HORIZONTAL_ALIGNMENT_LEFT, w - 44, 17, col)
		y -= 38.0


func _draw_party(c: Control, me: Player) -> void:
	var y := 150.0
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
	_compass_marker(c, p, WorldBuilder.SPIRE, heading, x, y, w, fov, Settlements.ACCENT)
	c.draw_colored_polygon(PackedVector2Array([Vector2(x + w * 0.5 - 6, y + 34), Vector2(x + w * 0.5 + 6, y + 34), Vector2(x + w * 0.5, y + 27)]), GameData.UI_TEXT_DARK)
	# Zone status pill
	var safe := Vector2(p.global_position.x, p.global_position.z).length() < GameData.SAFE_ZONE_RADIUS
	var region := Layout.region_name(Vector2(p.global_position.x, p.global_position.z)).to_upper()
	var txt := "FLOOR 1  ·  HEARTHSTEAD  ·  SAFE" if safe else "%s  ·  PVP ACTIVE" % region
	if Dungeon.contains(p.global_position):
		safe = false
		var room := Dungeon.room_name(p.global_position)
		txt = "THE HOLLOW" if room == "the Hollow" else "THE HOLLOW  ·  %s" % room.to_upper()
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
		"1-8 hotbar: hold an Art to charge, release when full", "I bag  ·  E use  ·  Q lock on  ·  Tab Lens  ·  M map  ·  F1 hide"]
	var y := 40.0
	c.draw_style_box(_panel_box(Color(0.08, 0.1, 0.14, 0.4), 10), Rect2(18, y - 20, 430, lines.size() * 20 + 12))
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
