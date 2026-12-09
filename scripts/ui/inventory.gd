extends Control
## The bag window (I) and the hotbar (always on screen, bottom centre).
##
## Hotbar: eight round slots on keys 1-8 holding Arts (hold to charge,
## release when full), weapons (press to draw that weapon) and draughts
## (press to drink). Arrange it by dragging: from the bag, from the Arts row,
## or between slots; drag a slot off the bar to clear it.
##
## Bag: the weapon in hand, Aur, the four Arts of that weapon and 24 slots.
## Drag to move or stack, right-click to equip or drink, drag out of the
## window to drop on the ground. At the Provisioner's stall the window shows
## the shop: click to buy, right-click your things to sell them.

const SLOT := 60.0
const GAP := 8.0
const COLS := 6
const ROWS := 4
const HOT_R := 27.0
const HOT_GAP := 66.0
const WIN := Vector2(800, 440)

var hud: Node
var is_open := false
var shop := false
var _drag := {}                 # {"from": "inv"/"hot"/"art", "index": int}
var _drag_pos := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _mouse := Vector2.ZERO
var _time := 0.0
var _open_t := 0.0
var _flash := {}                # hotbar slot -> time left of a press flash


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func player() -> Player:
	return hud.player() if hud else null


func open(shop_mode := false) -> void:
	is_open = true
	shop = shop_mode
	_open_t = 0.0
	_drag = {}
	mouse_filter = Control.MOUSE_FILTER_STOP
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not is_open:
		return
	is_open = false
	shop = false
	_drag = {}
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle(shop_mode := false) -> void:
	if is_open and shop == shop_mode:
		close()
	else:
		open(shop_mode)


func flash_slot(s: int) -> void:
	_flash[s] = 0.25


func _process(delta: float) -> void:
	_time += delta
	_open_t = minf(_open_t + delta / 0.18, 1.0)
	for k in _flash.keys():
		_flash[k] = float(_flash[k]) - delta
		if float(_flash[k]) <= 0.0:
			_flash.erase(k)
	var p := player()
	if p and not is_open and p.input_enabled:
		for sl in GameData.HOTBAR_SIZE:
			if Input.is_action_just_pressed("hot_%d" % (sl + 1)):
				flash_slot(sl)
	if is_open and (p == null or p.dead):
		close()
	if is_open and shop and p and not p.near_shop():
		close()
	queue_redraw()


# ---------------------------------------------------------------- layout

func _win() -> Rect2:
	return Rect2(Vector2(size.x * 0.5 - WIN.x * 0.5, size.y - 128.0 - WIN.y), WIN)


func _grid_origin() -> Vector2:
	var w := _win()
	return w.position + Vector2(w.size.x - 24.0 - (COLS * SLOT + (COLS - 1) * GAP), 74.0)


func _slot_rect(i: int) -> Rect2:
	var o := _grid_origin()
	return Rect2(o + Vector2((i % COLS) * (SLOT + GAP), (i / COLS) * (SLOT + GAP)), Vector2(SLOT, SLOT))


func _hot_center(s: int) -> Vector2:
	return Vector2(size.x * 0.5 + (s - (GameData.HOTBAR_SIZE - 1) * 0.5) * HOT_GAP, size.y - 64.0)


func _art_center(i: int) -> Vector2:
	var w := _win()
	return w.position + Vector2(52.0 + i * 64.0, w.size.y - 66.0)


func _shop_row(i: int) -> Rect2:
	var w := _win()
	return Rect2(w.position + Vector2(20, 74 + i * 46), Vector2(300, 40))


func _equip_rect() -> Rect2:
	var w := _win()
	return Rect2(w.position + Vector2(20, 74), Vector2(300, 112))


## What is under the mouse: {"area": "inv"/"hot"/"art"/"shop"/"equip", "index"}.
func _hit(pos: Vector2) -> Dictionary:
	for s in GameData.HOTBAR_SIZE:
		if pos.distance_to(_hot_center(s)) <= HOT_R + 4.0:
			return {"area": "hot", "index": s}
	if not is_open:
		return {}
	for i in GameData.INV_SIZE:
		if _slot_rect(i).has_point(pos):
			return {"area": "inv", "index": i}
	if shop:
		for i in GameData.SHOP_STOCK.size():
			if _shop_row(i).has_point(pos):
				return {"area": "shop", "index": i}
	else:
		for i in 4:
			if pos.distance_to(_art_center(i)) <= 26.0:
				return {"area": "art", "index": i}
		if _equip_rect().has_point(pos):
			return {"area": "equip", "index": 0}
	if _win().has_point(pos):
		return {"area": "window", "index": -1}
	return {}


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	var p := player()
	if p == null:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if not _drag.is_empty():
			_drag_pos = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if event.pressed:
			var h := _hit(event.position)
			_press_pos = event.position
			match str(h.get("area", "")):
				"inv":
					if not (p.inv[int(h.index)] as Dictionary).is_empty():
						_drag = {"from": "inv", "index": int(h.index)}
				"hot":
					if not (p.hotbar[int(h.index)] as Dictionary).is_empty():
						_drag = {"from": "hot", "index": int(h.index)}
				"art":
					_drag = {"from": "art", "index": int(h.index)}
				"shop":
					p.ask("srv_buy", [str(GameData.SHOP_STOCK[int(h.index)])])
			_drag_pos = event.position
		elif not _drag.is_empty():
			_drop(event.position)
			_drag = {}
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var h := _hit(event.position)
		match str(h.get("area", "")):
			"inv":
				_use_slot(int(h.index))
			"hot":
				p.hotbar[int(h.index)] = {}
				p.save_hotbar()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("release_mouse"):
		close()
		get_viewport().set_input_as_handled()


func _use_slot(i: int) -> void:
	var p := player()
	var e: Dictionary = p.inv[i]
	if e.is_empty():
		return
	if shop:
		if int(e.u) != p.weapon_uid:
			p.ask("srv_sell", [i])
		return
	var d := GameData.item_def(str(e.id))
	match str(d.get("kind", "")):
		"weapon":
			if int(e.u) != p.weapon_uid and p.action == "":
				p.ask("srv_equip", [int(e.u)])
		"use":
			p.ask("srv_use", [str(e.id)])


func _drop(pos: Vector2) -> void:
	var p := player()
	var h := _hit(pos)
	var area := str(h.get("area", ""))
	var from := str(_drag.from)
	var idx := int(_drag.index)
	if pos.distance_to(_press_pos) < 4.0:
		return   # a click, not a drag
	match area:
		"hot":
			var s := int(h.index)
			match from:
				"inv":
					var e: Dictionary = p.inv[idx]
					var entry := _hot_entry(e)
					if not entry.is_empty():
						p.hotbar[s] = entry
				"hot":
					var tmp: Dictionary = p.hotbar[s]
					p.hotbar[s] = p.hotbar[idx]
					p.hotbar[idx] = tmp
				"art":
					p.hotbar[s] = {"t": "art", "i": idx}
			p.save_hotbar()
		"inv":
			if from == "inv" and int(h.index) != idx:
				p.ask("srv_move", [idx, int(h.index)])
		"window", "equip", "art", "shop":
			if from == "hot":
				p.hotbar[idx] = {}
				p.save_hotbar()
			elif from == "inv" and area == "equip":
				_use_slot(idx)
		_:
			# Outside everything: off the hotbar clears it, out of the bag drops it.
			if from == "hot":
				p.hotbar[idx] = {}
				p.save_hotbar()
			elif from == "inv" and is_open and not shop:
				var e: Dictionary = p.inv[idx]
				if not e.is_empty() and int(e.u) != p.weapon_uid:
					p.ask("srv_drop", [idx])


## What a bag item becomes on the hotbar: weapons by their own id,
## draughts by kind (so a new stack fills the same slot).
func _hot_entry(e: Dictionary) -> Dictionary:
	if e.is_empty():
		return {}
	var d := GameData.item_def(str(e.id))
	match str(d.get("kind", "")):
		"weapon":
			return {"t": "item", "u": int(e.u)}
		"use":
			return {"t": "item", "id": str(e.id)}
	return {}


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var p := player()
	if p == null or p.dead or (hud and hud.map and hud.map.visible):
		return
	if is_open:
		_draw_window(p)
	_draw_hotbar(p)
	if is_open:
		var h := _hit(_mouse)
		if _drag.is_empty() and not h.is_empty():
			_draw_tooltip(p, h)
		if not _drag.is_empty() and _drag_pos.distance_to(_press_pos) >= 4.0:
			_draw_drag(p)


func _panel(r: Rect2, col: Color, radius := 12) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(1, 1, 1, 0.5) if col.v > 0.5 else Color(1, 1, 1, 0.18)
	sb.set_border_width_all(1)
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _draw_window(p: Player) -> void:
	var a := 1.0 - pow(1.0 - _open_t, 3.0)
	var w := _win()
	w.position.y += (1.0 - a) * 18.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.97, 0.99, 0.86 * a)
	sb.set_corner_radius_all(16)
	sb.border_color = Color(0.62, 0.66, 0.72, a)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.18 * a)
	sb.shadow_size = 14
	draw_style_box(sb, w)
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var dark := GameData.UI_TEXT_DARK
	draw_string(f, w.position + Vector2(24, 44), "PROVISIONER" if shop else "BAG", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, dark)
	draw_line(w.position + Vector2(24, 56), w.position + Vector2(w.size.x - 24, 56), GameData.UI_LINE, 1.0)
	# Aur, top right.
	var aur_txt := "%d Aur" % p.aur
	var tw := f.get_string_size(aur_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	Icons.coin(self, w.position + Vector2(w.size.x - 40 - tw, 36), 9.0)
	draw_string(f, w.position + Vector2(w.size.x - 26 - tw, 44), aur_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GameData.UI_GOLD.darkened(0.35))
	if shop:
		_draw_shop(p)
	else:
		_draw_equipped(p)
		_draw_arts_row(p)
	# The bag grid.
	for i in GameData.INV_SIZE:
		var r := _slot_rect(i)
		var e: Dictionary = p.inv[i] if i < p.inv.size() else {}
		var hover := r.has_point(_mouse)
		_panel(r, Color(0.84, 0.87, 0.91, 0.7) if not hover else Color(1, 1, 1, 0.95), 8)
		if e.is_empty():
			continue
		if not _drag.is_empty() and _drag.from == "inv" and int(_drag.index) == i and _drag_pos.distance_to(_press_pos) >= 4.0:
			continue
		_draw_item_in(r, e, p)
	var hint := "Drag to the hotbar  ·  right-click to use  ·  drag out to drop" if not shop \
		else "Click to buy  ·  right-click your things to sell them"
	draw_string(fr, Vector2(_grid_origin().x, w.end.y - 18), hint, HORIZONTAL_ALIGNMENT_LEFT, COLS * (SLOT + GAP), 14, dark.lightened(0.3))


func _draw_item_in(r: Rect2, e: Dictionary, p: Player) -> void:
	var col := GameData.rarity_color(e)
	if GameData.is_weapon_item(str(e.id)):
		draw_rect(Rect2(r.position + Vector2(4, r.size.y - 6), Vector2(r.size.x - 8, 3)), col)
		if int(e.u) == p.weapon_uid:
			draw_rect(Rect2(r.position, r.size), Color(GameData.UI_GOLD.r, GameData.UI_GOLD.g, GameData.UI_GOLD.b, 0.9), false, 2.5)
			draw_string(GameData.font_bold, r.position + Vector2(5, 15), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GameData.UI_GOLD.darkened(0.4))
	Icons.item(self, str(e.id), r.get_center(), r.size.x * 0.78)
	if int(e.get("n", 1)) > 1:
		var t := str(int(e.n))
		draw_string(GameData.font_bold, r.position + Vector2(r.size.x - 6 - 30, r.size.y - 8), t, HORIZONTAL_ALIGNMENT_RIGHT, 30, 16,
			GameData.UI_TEXT_DARK)


func _draw_equipped(p: Player) -> void:
	var r := _equip_rect()
	_panel(r, Color(0.08, 0.1, 0.14, 0.62), 12)
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var wi := p.find_uid(p.weapon_uid)
	var e: Dictionary = p.inv[wi] if wi >= 0 else {"id": p.weapon_kind, "n": 1, "r": p.weapon_r}
	var col := GameData.rarity_color(e)
	draw_circle(r.position + Vector2(56, 56), 40, Color(1, 1, 1, 0.12))
	draw_arc(r.position + Vector2(56, 56), 40, 0, TAU, 40, col, 2.0, true)
	Icons.weapon(self, str(e.id), r.position + Vector2(56, 56), 64.0, Color(0.9, 0.92, 0.96), Color(0.05, 0.06, 0.1))
	draw_string(fr, r.position + Vector2(112, 26), "IN HAND", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.6))
	draw_string(f, r.position + Vector2(112, 50), GameData.item_name(e), HORIZONTAL_ALIGNMENT_LEFT, 180, 20, col)
	var rr: Dictionary = GameData.RARITY[clampi(int(e.get("r", 0)), 0, GameData.RARITY.size() - 1)]
	var lines := ["%s  ·  Mastery %d" % [GameData.weapon(str(e.id)).name, p.mastery_level(str(e.id))]]
	if float(rr.dmg) > 1.0:
		lines.append("Damage +%d%%" % int(round((float(rr.dmg) - 1.0) * 100.0)) + ("  ·  Crit +%d%%" % int(round(float(rr.crit) * 100.0)) if float(rr.crit) > 0.0 else ""))
	var y := 72.0
	for l in lines:
		draw_string(fr, r.position + Vector2(112, y), l, HORIZONTAL_ALIGNMENT_LEFT, 180, 14, Color(1, 1, 1, 0.85))
		y += 18.0


func _draw_arts_row(p: Player) -> void:
	var w := _win()
	draw_string(GameData.font_regular, w.position + Vector2(24, w.size.y - 108), "ARTS  ·  drag onto the hotbar", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 14, GameData.UI_TEXT_DARK.lightened(0.3))
	for i in 4:
		var c := _art_center(i)
		var hover := c.distance_to(_mouse) <= 26.0
		draw_circle(c, 24, Color(1, 1, 1, 0.95) if hover else GameData.UI_PANEL)
		draw_arc(c, 24, 0, TAU, 32, GameData.UI_LINE, 1.5, true)
		Icons.art(self, i, c, GameData.UI_TEXT_DARK)


func _draw_shop(p: Player) -> void:
	var f: Font = GameData.font_bold
	for i in GameData.SHOP_STOCK.size():
		var id: String = GameData.SHOP_STOCK[i]
		var d := GameData.item_def(id)
		var r := _shop_row(i)
		var hover := r.has_point(_mouse)
		var afford := p.aur >= int(d.price)
		_panel(r, Color(1, 1, 1, 0.95) if hover else Color(0.84, 0.87, 0.91, 0.7), 8)
		Icons.item(self, id, r.position + Vector2(22, 20), 34.0, 1.0 if afford else 0.45)
		draw_string(f, r.position + Vector2(48, 27), d.name, HORIZONTAL_ALIGNMENT_LEFT, 170, 17,
			GameData.UI_TEXT_DARK if afford else GameData.UI_TEXT_DARK.lightened(0.45))
		var price := "%d" % int(d.price)
		Icons.coin(self, r.position + Vector2(r.size.x - 62, 20), 7.0)
		draw_string(f, r.position + Vector2(r.size.x - 50, 27), price, HORIZONTAL_ALIGNMENT_LEFT, 44, 17,
			GameData.UI_GOLD.darkened(0.35) if afford else GameData.UI_DANGER)


func _draw_hotbar(p: Player) -> void:
	var n := GameData.HOTBAR_SIZE
	var c0 := _hot_center(0)
	var c1 := _hot_center(n - 1)
	_panel(Rect2(c0.x - HOT_R - 16, c0.y - HOT_R - 12, c1.x - c0.x + HOT_R * 2 + 32, HOT_R * 2 + 42), Color(0.08, 0.1, 0.14, 0.45), 30)
	var f: Font = GameData.font_bold
	for s in n:
		var c := _hot_center(s)
		var e: Dictionary = p.hotbar[s] if s < p.hotbar.size() else {}
		var dragged: bool = not _drag.is_empty() and _drag.from == "hot" and int(_drag.index) == s and _drag_pos.distance_to(_press_pos) >= 4.0
		var hover := is_open and c.distance_to(_mouse) <= HOT_R + 4.0
		var base := GameData.UI_PANEL if not hover else Color(1, 1, 1, 0.95)
		var label := ""
		var dim := false
		match str(e.get("t", "")):
			"art":
				var i := int(e.i)
				var art: Dictionary = p.arts()[i]
				var need: float = art.charge
				var ch: float = p.art_charge[i] / need
				var full := ch >= 0.999
				var charging := p.charging_slot == i and p._charge_key == s
				if charging:
					base = Color(1, 1, 1, 0.95)
				draw_circle(c, HOT_R, base)
				var ring_col := GameData.UI_GOLD if full else GameData.UI_ACCENT
				if ch > 0.0:
					draw_arc(c, HOT_R + 5, -PI / 2, -PI / 2 + TAU * clampf(ch, 0.0, 1.0), 48, ring_col, 4.0, true)
				if full:
					var pulse := 0.5 + 0.5 * sin(_time * 6.0 + s)
					draw_arc(c, HOT_R + 10 + pulse * 3, 0, TAU, 48, Color(ring_col.r, ring_col.g, ring_col.b, 0.35 * pulse), 2.0, true)
				var flash := p.art_flash(i)
				if flash > 0.0:
					draw_circle(c, HOT_R + 14 * (1.0 - flash / 0.6), Color(1, 1, 1, flash))
				if not dragged:
					Icons.art(self, i, c, GameData.UI_TEXT_DARK)
				label = art.name
			"item":
				draw_circle(c, HOT_R, base)
				var id := ""
				var count := 0
				var it := {}
				if e.has("u"):
					var wi := p.find_uid(int(e.u))
					if wi >= 0:
						it = p.inv[wi]
						id = str(it.id)
				else:
					id = str(e.get("id", ""))
					count = p.count_of(id)
					it = {"id": id, "n": count, "r": 0}
					dim = count <= 0
				if id != "" and not dragged:
					var equipped: bool = e.has("u") and int(e.u) == p.weapon_uid
					if GameData.is_weapon_item(id):
						draw_arc(c, HOT_R - 3, 0, TAU, 40, GameData.rarity_color(it), 2.5, true)
					if equipped:
						draw_arc(c, HOT_R + 4, 0, TAU, 40, GameData.UI_GOLD, 3.0, true)
					Icons.item(self, id, c, HOT_R * 1.5, 0.4 if dim else 1.0)
					if not e.has("u"):
						draw_string(f, c + Vector2(HOT_R - 26, HOT_R - 2), str(count), HORIZONTAL_ALIGNMENT_RIGHT, 24, 15,
							GameData.UI_TEXT_DARK if count > 0 else GameData.UI_DANGER)
					label = GameData.item_name(it) if not dim else ""
			_:
				draw_circle(c, HOT_R, Color(base.r, base.g, base.b, base.a * 0.45))
		draw_arc(c, HOT_R, 0, TAU, 48, GameData.UI_LINE, 1.5, true)
		if _flash.has(s):
			draw_circle(c, HOT_R, Color(1, 1, 1, float(_flash[s]) * 2.0))
		draw_string(f, Vector2(c.x - HOT_R - 2, c.y - HOT_R + 12), str(s + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			GameData.UI_TEXT_DARK)
		if label != "":
			var lines := _label_lines(GameData.font_regular, label, 12, HOT_GAP - 6)
			for li in lines.size():
				draw_string(GameData.font_regular, Vector2(c.x - HOT_GAP * 0.5, c.y + HOT_R + 14 + li * 12), lines[li],
					HORIZONTAL_ALIGNMENT_CENTER, HOT_GAP, 12, Color(1, 1, 1, 0.8))


## A label in one line if it fits under its slot, else two (split at the
## space nearest the middle), each cut short with an ellipsis if need be.
static func _label_lines(f: Font, text: String, size: int, max_w: float) -> PackedStringArray:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w or not text.contains(" "):
		return PackedStringArray([_ellipsis(f, text, size, max_w)])
	var best := -1
	for i in text.length():
		if text[i] == " " and (best < 0 or absi(i - text.length() / 2) < absi(best - text.length() / 2)):
			best = i
	return PackedStringArray([_ellipsis(f, text.left(best), size, max_w), _ellipsis(f, text.substr(best + 1), size, max_w)])


static func _ellipsis(f: Font, text: String, size: int, max_w: float) -> String:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
		return text
	var t := text
	while t.length() > 1 and f.get_string_size(t + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_w:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "…"


func _draw_drag(p: Player) -> void:
	var c := _drag_pos
	match str(_drag.from):
		"inv":
			var e: Dictionary = p.inv[int(_drag.index)]
			if not e.is_empty():
				draw_circle(c, 30, Color(1, 1, 1, 0.75))
				Icons.item(self, str(e.id), c, 46.0)
		"hot":
			var e: Dictionary = p.hotbar[int(_drag.index)]
			draw_circle(c, 30, Color(1, 1, 1, 0.75))
			if str(e.get("t", "")) == "art":
				Icons.art(self, int(e.i), c, GameData.UI_TEXT_DARK)
			elif e.has("u"):
				var wi := p.find_uid(int(e.u))
				if wi >= 0:
					Icons.item(self, str(p.inv[wi].id), c, 46.0)
			elif e.has("id"):
				Icons.item(self, str(e.id), c, 46.0)
		"art":
			draw_circle(c, 26, Color(1, 1, 1, 0.8))
			Icons.art(self, int(_drag.index), c, GameData.UI_TEXT_DARK)


func _draw_tooltip(p: Player, h: Dictionary) -> void:
	var title := ""
	var col := GameData.UI_TEXT_DARK
	var lines: Array = []
	match str(h.area):
		"inv":
			var e: Dictionary = p.inv[int(h.index)]
			if e.is_empty():
				return
			_item_lines(p, e, lines)
			title = GameData.item_name(e)
			col = GameData.rarity_color(e).darkened(0.35) if GameData.is_weapon_item(str(e.id)) else GameData.UI_TEXT_DARK
			if shop:
				if int(e.u) == p.weapon_uid:
					lines.append("In hand: can't be sold")
				else:
					lines.append("Right-click: sell for %d Aur" % (GameData.sell_price(e) * int(e.n)))
		"shop":
			var id: String = GameData.SHOP_STOCK[int(h.index)]
			var e := {"id": id, "n": 1, "r": 0}
			_item_lines(p, e, lines)
			title = GameData.item_name(e)
			lines.append("Click: buy for %d Aur" % int(GameData.item_def(id).price))
		"art":
			var art: Dictionary = p.arts()[int(h.index)]
			title = art.name
			lines.append("Charge %.1f s: hold its hotbar key, release when full" % float(art.charge))
			lines.append(str(art.get("desc", "")))
		"hot":
			var e: Dictionary = p.hotbar[int(h.index)]
			if str(e.get("t", "")) == "art":
				var art: Dictionary = p.arts()[int(e.i)]
				title = art.name
				lines.append(str(art.get("desc", "")))
			elif e.has("u"):
				var wi := p.find_uid(int(e.u))
				if wi < 0:
					return
				title = GameData.item_name(p.inv[wi])
				col = GameData.rarity_color(p.inv[wi]).darkened(0.35)
				lines.append("Press %d to draw it" % (int(h.index) + 1))
			elif e.has("id"):
				title = GameData.item_name({"id": e.id})
				lines.append("Press %d to drink (%d left)" % [int(h.index) + 1, p.count_of(str(e.id))])
			else:
				return
			lines.append("Right-click to clear the slot")
		_:
			return
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var wdt := 300.0
	var hgt := 40.0 + lines.size() * 19.0
	var pos := _mouse + Vector2(18, 18)
	if pos.x + wdt > size.x - 8:
		pos.x = _mouse.x - wdt - 18
	if pos.y + hgt > size.y - 8:
		pos.y = _mouse.y - hgt - 18
	_panel(Rect2(pos, Vector2(wdt, hgt)), Color(0.98, 0.98, 1.0, 0.97), 10)
	draw_string(f, pos + Vector2(14, 26), title, HORIZONTAL_ALIGNMENT_LEFT, wdt - 28, 19, col)
	var y := 46.0
	for l in lines:
		draw_string(fr, pos + Vector2(14, y), str(l), HORIZONTAL_ALIGNMENT_LEFT, wdt - 28, 14, GameData.UI_TEXT_DARK.lightened(0.15))
		y += 19.0


func _item_lines(p: Player, e: Dictionary, lines: Array) -> void:
	var d := GameData.item_def(str(e.id))
	match str(d.get("kind", "")):
		"weapon":
			var rr: Dictionary = GameData.RARITY[clampi(int(e.get("r", 0)), 0, GameData.RARITY.size() - 1)]
			lines.append("%s  ·  %s" % [rr.name, GameData.weapon(str(e.id)).name])
			if float(rr.dmg) > 1.0:
				lines.append("Damage +%d%%" % int(round((float(rr.dmg) - 1.0) * 100.0)))
			if float(rr.crit) > 0.0:
				lines.append("Crit chance +%d%%" % int(round(float(rr.crit) * 100.0)))
			lines.append("Mastery %d" % p.mastery_level(str(e.id)))
			if not shop:
				lines.append("In hand" if int(e.get("u", -1)) == p.weapon_uid else "Right-click to draw it")
		"use":
			lines.append(str(d.get("desc", "")))
			if not shop:
				lines.append("Right-click to drink")
		"mat":
			lines.append(str(d.get("desc", "")))
			lines.append("Sells for %d Aur each" % GameData.sell_price(e))
