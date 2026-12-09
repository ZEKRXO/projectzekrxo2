extends Control
## The Lens: our holographic main menu. A vertical column of round icon buttons
## (gold when selected) with a frosted panel sliding out beside it. The game
## keeps running while it is open, so opening it in the wilds is a risk.

const ITEMS := ["Status", "Stats", "Mastery", "Wardrobe", "Arts", "Fallen", "Settings", "Leave"]

var hud: Node
var selected := 0
var _open_t := 0.0
var _hover := -1
var _settings_box: VBoxContainer
var _leave_btn: Button
var _sens: HSlider
var _invert: CheckBox
var _gfx_scroll: ScrollContainer
var _stat_buttons: Array[Button] = []
var _chips: Array = []              # wardrobe: [Rect2, cosmetic id] as last drawn
var _chip_hover := ""
var _ward_hint := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = GameData.ui_theme()
	visible = false
	_settings_box = VBoxContainer.new()
	_settings_box.add_theme_constant_override("separation", 10)
	add_child(_settings_box)
	var l := Label.new()
	l.text = "Mouse sensitivity"
	l.add_theme_color_override("font_color", GameData.UI_TEXT_DARK)
	_settings_box.add_child(l)
	_sens = HSlider.new()
	_sens.min_value = 0.0008
	_sens.max_value = 0.006
	_sens.step = 0.0001
	_sens.custom_minimum_size = Vector2(300, 24)
	_sens.value = Profile.settings.mouse_sensitivity
	_sens.value_changed.connect(func(v: float):
		Profile.settings.mouse_sensitivity = v
		Profile.save_profile())
	_settings_box.add_child(_sens)
	_invert = CheckBox.new()
	_invert.flat = true
	_invert.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_invert.text = "Invert camera Y"
	_invert.add_theme_color_override("font_color", GameData.UI_TEXT_DARK)
	_invert.button_pressed = Profile.settings.invert_y
	_invert.toggled.connect(func(on: bool):
		Profile.settings.invert_y = on
		Profile.save_profile())
	_settings_box.add_child(_invert)
	var gl := Label.new()
	gl.text = "Graphics"
	gl.add_theme_font_size_override("font_size", 20)
	gl.add_theme_color_override("font_color", GameData.UI_TEXT_DARK)
	_settings_box.add_child(gl)
	_gfx_scroll = ScrollContainer.new()
	_gfx_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_gfx_scroll.custom_minimum_size = Vector2(400, 300)
	var gp := GfxPanel.new()
	gp.text_color = GameData.UI_TEXT_DARK
	gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gfx_scroll.add_child(gp)
	_settings_box.add_child(_gfx_scroll)
	for k in GameData.STAT_ORDER:
		var b := Button.new()
		b.text = "+"
		b.custom_minimum_size = Vector2(40, 34)
		b.pressed.connect(func():
			var pl: Player = hud.player() if hud else null
			if pl:
				pl.request_stat(k))
		add_child(b)
		_stat_buttons.append(b)
	_leave_btn = Button.new()
	_leave_btn.text = "  Leave Shard  "
	_leave_btn.custom_minimum_size = Vector2(220, 44)
	_leave_btn.pressed.connect(func(): Net.leave())
	add_child(_leave_btn)


func toggle() -> void:
	visible = not visible
	_open_t = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if not visible:
		return
	_open_t = minf(_open_t + delta / 0.22, 1.0)
	var pr := _panel_rect()
	_settings_box.visible = ITEMS[selected] == "Settings"
	_settings_box.position = pr.position + Vector2(28, 90)
	_gfx_scroll.custom_minimum_size = Vector2(pr.size.x - 56, maxf(pr.size.y - 250, 120))
	_settings_box.size.x = pr.size.x - 56
	_leave_btn.visible = ITEMS[selected] == "Leave"
	_leave_btn.position = pr.position + Vector2(28, 150)
	var pl: Player = hud.player() if hud else null
	for i in _stat_buttons.size():
		var b := _stat_buttons[i]
		b.visible = ITEMS[selected] == "Stats" and pl != null and pl.stat_points > 0
		b.position = pr.position + Vector2(pr.size.x - 72, 128 + i * 66)
	queue_redraw()


func _column_center(i: int) -> Vector2:
	var cx := size.x * 0.33
	var total := ITEMS.size() * 70.0
	return Vector2(cx, size.y * 0.5 - total * 0.5 + 35 + i * 70.0)


func _panel_rect() -> Rect2:
	var ease_t := 1.0 - pow(1.0 - _open_t, 3.0)
	var x := size.x * 0.33 + 60 - 30 * (1.0 - ease_t)
	if ITEMS[selected] == "Wardrobe":
		var hw := minf(660.0, size.y - 50.0)
		return Rect2(x, size.y * 0.5 - hw * 0.5, 520, hw)
	if ITEMS[selected] == "Settings":
		# Room for the graphics options (the list scrolls on short screens).
		var h := minf(720.0, size.y - 60.0)
		return Rect2(x, size.y * 0.5 - h * 0.5, 460, h)
	return Rect2(x, size.y * 0.5 - 230, 420, 460)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _hit(event.position)
		_chip_hover = _chip_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _hit(event.position)
		if i >= 0:
			selected = i
			_open_t = 0.3
			_ward_hint = ""
		elif ITEMS[selected] == "Wardrobe":
			var id := _chip_at(event.position)
			if id != "":
				_pick_cosmetic(id)


# ---------------------------------------------------------------- wardrobe

func _chip_at(pos: Vector2) -> String:
	if ITEMS[selected] != "Wardrobe":
		return ""
	for c in _chips:
		if (c[0] as Rect2).has_point(pos):
			return c[1]
	return ""


## Wear or take off a cosmetic the account owns; buy one sold here.
func _pick_cosmetic(id: String) -> void:
	var c := GameData.cosmetic(id)
	var pl: Player = hud.player() if hud else null
	var slot := GameData.cosmetic_slot(id)
	if id in Profile.wardrobe.owned:
		var worn: Dictionary = Profile.wardrobe.worn.duplicate()
		if str(worn.get(slot, "")) == id:
			worn.erase(slot)
			_ward_hint = "Took off the %s." % c.name
		else:
			for other in worn.keys():
				if GameData.cosmetics_clash(id, str(worn[other])):
					worn.erase(other)
			worn[slot] = id
			_ward_hint = "Wearing the %s." % c.name
		if pl:
			pl.request_cosmetics(worn)
		else:
			Profile.set_worn(worn)
	elif int(c.get("price", 0)) > 0:
		if pl and pl.near_shop():
			pl.request_buy_cosmetic(id)
			_ward_hint = ""
		else:
			_ward_hint = "Sold at the Provisioner in Hearthstead for %d Aur." % int(c.price)
	else:
		var d: Array = c.get("drop", ["", 0])
		var from := "the Hollow" if str(d[0]) == "hollow" else _mob_name(str(d[0]))
		_ward_hint = "A rare find: %s." % from


func _mob_name(kind: String) -> String:
	match kind:
		"warden":
			return "the Hollow's Warden"
		"thorn_slime":
			return "thorn slimes"
		"sporecap":
			return "sporecaps"
		"wolf":
			return "wolves"
	return kind + "s"


func _draw_wardrobe(pr: Rect2, a: float) -> void:
	_chips.clear()
	var p: Player = hud.player() if hud else null
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var dark := GameData.UI_TEXT_DARK
	var x := pr.position.x + 24
	var y := pr.position.y + 92
	if p:
		draw_string(f, Vector2(pr.end.x - 150, pr.position.y + 50), "%d Aur" % p.aur, HORIZONTAL_ALIGNMENT_RIGHT, 122, 20,
			GameData.UI_GOLD.darkened(0.35))
	var worn: Dictionary = Profile.wardrobe.worn
	var owned: Array = Profile.wardrobe.owned
	var cw := (pr.size.x - 48 - 10) / 2.0
	for slot in GameData.COSMETIC_SLOTS:
		draw_string(fr, Vector2(x, y + 11), str(GameData.COSMETIC_SLOT_NAMES[slot]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 13, dark.lightened(0.35))
		y += 17
		var ids := GameData.cosmetics_for_slot(slot)
		for k in ids.size():
			var id: String = ids[k]
			var c := GameData.cosmetic(id)
			var r := Rect2(x + (k % 2) * (cw + 10), y + (k / 2) * 30, cw, 26)
			var have := id in owned
			var on := str(worn.get(slot, "")) == id
			var bg := GameData.UI_GOLD if on else (Color(1, 1, 1, 0.92) if have else Color(0.82, 0.85, 0.9, 0.5))
			if id == _chip_hover and not on:
				bg = bg.lightened(0.3)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(bg.r, bg.g, bg.b, bg.a * a)
			sb.set_corner_radius_all(13)
			sb.border_color = Color(0.6, 0.64, 0.7, 0.8 * a)
			sb.set_border_width_all(1)
			draw_style_box(sb, r)
			var cols: Dictionary = c.colors
			var e: Array = cols[cols.keys()[0]]
			var dot := r.position + Vector2(14, 13)
			draw_circle(dot, 7, Color.html(str(e[0])))
			draw_circle(dot + Vector2(3, 3), 3, Color.html(str(e[1])))
			draw_arc(dot, 7, 0, TAU, 16, Color(0.3, 0.32, 0.36, 0.6 * a), 1.0, true)
			var tc := dark if have else dark.lightened(0.3)
			draw_string(f if on else fr, r.position + Vector2(28, 18), c.name, HORIZONTAL_ALIGNMENT_LEFT, cw - 90, 15, tc)
			if not have:
				var tag := "%d Aur" % int(c.price) if int(c.get("price", 0)) > 0 else "Rare"
				draw_string(fr, Vector2(r.end.x - 62, r.position.y + 18), tag, HORIZONTAL_ALIGNMENT_RIGHT, 52, 13,
					GameData.UI_GOLD.darkened(0.4) if tag == "Rare" else dark.lightened(0.25))
			_chips.append([r, id])
		y += ceili(ids.size() / 2.0) * 30 + 6
	var hint := _ward_hint if _ward_hint != "" else \
		"Cosmetics stay in your wardrobe through death and are shared by both character slots."
	draw_multiline_string(fr, Vector2(x, pr.end.y - 34), hint, HORIZONTAL_ALIGNMENT_LEFT, pr.size.x - 48, 14, 2,
		dark.lightened(0.2))


func _hit(pos: Vector2) -> int:
	for i in ITEMS.size():
		if pos.distance_to(_column_center(i)) < 28:
			return i
	return -1


func _draw() -> void:
	var a := 1.0 - pow(1.0 - _open_t, 3.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.12, 0.25 * a))
	for i in ITEMS.size():
		var c := _column_center(i) + Vector2(-20 * (1.0 - a), 0)
		var sel := i == selected
		var fill := GameData.UI_GOLD if sel else (Color(1, 1, 1, 0.92) if i == _hover else GameData.UI_PANEL)
		draw_circle(c, 26, Color(fill.r, fill.g, fill.b, fill.a * a))
		draw_arc(c, 26, 0, TAU, 40, Color(0.55, 0.6, 0.68, a), 1.5, true)
		_icon(ITEMS[i], c, Color(GameData.UI_TEXT_DARK.r, GameData.UI_TEXT_DARK.g, GameData.UI_TEXT_DARK.b, a))
	# Arrow pointing from the selected button to the panel
	var sc := _column_center(selected)
	var pr := _panel_rect()
	draw_colored_polygon(PackedVector2Array([Vector2(pr.position.x - 12, sc.y), Vector2(pr.position.x, sc.y - 9),
		Vector2(pr.position.x, sc.y + 9)]), Color(1, 1, 1, 0.8 * a))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.97, 0.99, 0.82 * a)
	sb.set_corner_radius_all(14)
	sb.border_color = Color(0.62, 0.66, 0.72, a)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.15 * a)
	sb.shadow_size = 12
	draw_style_box(sb, pr)
	# Scan-line shimmer on open
	if _open_t < 1.0:
		var sy := pr.position.y + pr.size.y * _open_t
		draw_line(Vector2(pr.position.x + 8, sy), Vector2(pr.end.x - 8, sy), Color(GameData.UI_ACCENT.r, GameData.UI_ACCENT.g, GameData.UI_ACCENT.b, 0.8), 2.0)
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var x := pr.position.x + 28
	var y := pr.position.y + 50
	var dark := GameData.UI_TEXT_DARK
	draw_string(f, Vector2(x, y), ITEMS[selected].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, dark)
	draw_line(Vector2(x, y + 12), Vector2(pr.end.x - 28, y + 12), GameData.UI_LINE, 1.0)
	y += 52
	var p: Player = hud.player() if hud else null
	match ITEMS[selected]:
		"Status":
			if p:
				var rows := [["Name", p.entity_name], ["Level", str(p.level)],
					["HP", "%d / %d" % [ceili(p.hp), int(p.max_hp)]],
					["EXP", "%d / %d" % [p.xp, GameData.xp_to_next(p.level)]],
					["Brand", GameData.BRAND_NAMES[p.brand]], ["Weapon", GameData.weapon(p.weapon_kind).name],
					["Trait", GameData.TRAITS[p.trait_id].name if GameData.TRAITS.has(p.trait_id) else "None"],
					["Sigil", GameData.SIGILS[p.sigil].name if GameData.SIGILS.has(p.sigil) else "None"],
					["Parries", "%d" % p.parries]]
				for r in rows:
					draw_string(fr, Vector2(x, y), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, dark.lightened(0.3))
					draw_string(f, Vector2(x + 140, y), r[1], HORIZONTAL_ALIGNMENT_LEFT, 230, 20, dark)
					y += 34
		"Stats":
			if p:
				draw_string(f, Vector2(x, y), "Points to spend: %d" % p.stat_points, HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
					GameData.UI_GOLD.darkened(0.3) if p.stat_points > 0 else dark)
				y += 30
				for k in GameData.STAT_ORDER:
					var info: Dictionary = GameData.STAT_INFO[k]
					draw_string(f, Vector2(x, y + 18), info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, dark)
					draw_string(f, Vector2(x + 70, y + 18), str(p.stat(k)), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GameData.UI_ACCENT.darkened(0.4))
					draw_string(fr, Vector2(x, y + 42), info.desc, HORIZONTAL_ALIGNMENT_LEFT, 290, 14, dark.lightened(0.3))
					y += 66
				if GameData.SIGILS.has(p.sigil):
					var sg: Dictionary = GameData.SIGILS[p.sigil]
					draw_string(f, Vector2(x, y + 14), "Sigil: %s" % sg.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, GameData.UI_GOLD.darkened(0.35))
					draw_string(fr, Vector2(x, y + 34), sg.desc, HORIZONTAL_ALIGNMENT_LEFT, 360, 15, dark)
		"Mastery":
			_draw_equipment(pr, a)
		"Wardrobe":
			_draw_wardrobe(pr, a)
		"Arts":
			for i in 4:
				var art: Dictionary = p.arts()[i] if p else GameData.arts("sword")[i]
				draw_string(f, Vector2(x, y), art.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, dark)
				draw_string(fr, Vector2(x + 260, y), "%.1fs" % art.charge, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameData.UI_ACCENT.darkened(0.35))
				draw_multiline_string(fr, Vector2(x + 22, y + 22), art.desc, HORIZONTAL_ALIGNMENT_LEFT, 340, 16, 2, dark.lightened(0.25))
				y += 84
			draw_string(fr, Vector2(x, y - 6), "Put Arts on the hotbar from the bag (I). Landing hits and parries fill every Art.",
				HORIZONTAL_ALIGNMENT_LEFT, 360, 15, dark.lightened(0.3))
		"Fallen":
			draw_string(fr, Vector2(x, y), "Characters this account has lost:", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, dark.lightened(0.3))
			y += 32
			if Profile.fallen.is_empty():
				draw_string(fr, Vector2(x, y), "None yet. Keep it that way.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, dark)
			for e in Profile.fallen.slice(0, 8):
				draw_string(f, Vector2(x, y), "%s  ·  Lv %d" % [e.name, int(e.level)], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, dark)
				draw_string(fr, Vector2(x, y + 18), "%s  ·  %s" % [e.cause, e.date], HORIZONTAL_ALIGNMENT_LEFT, 360, 14, dark.lightened(0.3))
				y += 42
		"Settings":
			pass
		"Leave":
			draw_string(fr, Vector2(x, y), "Your character is saved and safe while offline.", HORIZONTAL_ALIGNMENT_LEFT, 360, 17, dark)


func _draw_equipment(pr: Rect2, a: float) -> void:
	# Weapon mastery: every weapon levels up on its own as you land hits with
	# it. Weapons themselves live in the bag (I) and are drawn from the hotbar.
	var p: Player = hud.player() if hud else null
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	var dark := GameData.UI_TEXT_DARK
	var x := pr.position.x + 28
	var y := pr.position.y + 100
	for w in GameData.WEAPON_ORDER:
		var info: Dictionary = GameData.weapon(w)
		var equipped: bool = p != null and p.weapon_kind == w
		var xp := int(p.mastery.get(w, 0)) if p else 0
		var lvl := GameData.mastery_level(xp)
		var rect := Rect2(x - 10, y - 8, pr.size.x - 36, 60)
		if equipped:
			draw_rect(rect, Color(GameData.UI_GOLD.r, GameData.UI_GOLD.g, GameData.UI_GOLD.b, 0.18 * a))
		var affinity: bool = p != null and p.trait_id == "affinity_" + w
		draw_string(f, Vector2(x, y + 16), info.item, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, dark)
		if affinity:
			draw_string(fr, Vector2(x + 150, y + 16), "Affinity", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GameData.UI_GOLD.darkened(0.35))
		draw_string(fr, Vector2(x, y + 36), "Mastery %d" % lvl, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, dark.lightened(0.3))
		# Mastery progress bar
		var lo := GameData.mastery_xp_for(lvl)
		var hi := GameData.mastery_xp_for(mini(lvl + 1, GameData.MASTERY_MAX))
		var frac := 1.0 if lvl >= GameData.MASTERY_MAX else float(xp - lo) / float(maxi(hi - lo, 1))
		var bar := Rect2(x + 80, y + 29, 150, 7)
		draw_rect(bar, Color(0.6, 0.64, 0.7, 0.35 * a))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), Color(GameData.UI_ACCENT.r, GameData.UI_ACCENT.g, GameData.UI_ACCENT.b, a))
		y += 70
	draw_string(fr, Vector2(x, y + 6), "Your weapons are in your bag (I): drag one to the hotbar to draw it with a key.",
		HORIZONTAL_ALIGNMENT_LEFT, 360, 14, dark.lightened(0.35))


func _icon(item: String, c: Vector2, col: Color) -> void:
	match item:
		"Stats":   # bars
			for k in 3:
				draw_rect(Rect2(c + Vector2(-10 + k * 8, 6 - k * 6), Vector2(5, 6 + k * 6)), col)
		"Status":   # person
			draw_circle(c + Vector2(0, -6), 6, col)
			draw_arc(c + Vector2(0, 12), 11, PI, TAU, 16, col, 3.0, true)
		"Mastery":   #: chestplate outline
			draw_polyline(PackedVector2Array([c + Vector2(-10, -10), c + Vector2(-4, -12), c + Vector2(0, -7), c + Vector2(4, -12),
				c + Vector2(10, -10), c + Vector2(8, 10), c + Vector2(-8, 10), c + Vector2(-10, -10)]), col, 2.5)
		"Arts":   #: sword
			draw_line(c + Vector2(-9, 9), c + Vector2(10, -10), col, 3.0)
			draw_line(c + Vector2(-9, 0), c + Vector2(0, 9), col, 3.0)
		"Fallen":   #: memorial stone
			draw_arc(c + Vector2(0, -2), 8, PI, TAU, 12, col, 2.5, true)
			draw_polyline(PackedVector2Array([c + Vector2(-8, -2), c + Vector2(-8, 11), c + Vector2(8, 11), c + Vector2(8, -2)]), col, 2.5)
		"Wardrobe":   #: coat hanger
			draw_arc(c + Vector2(0, -8), 3.5, PI * 1.1, TAU + PI * 0.5, 10, col, 2.5, true)
			draw_polyline(PackedVector2Array([c + Vector2(0, -4), c + Vector2(-12, 6), c + Vector2(12, 6),
				c + Vector2(0, -4)]), col, 2.5)
		"Settings":   #: gear
			draw_arc(c, 8, 0, TAU, 16, col, 3.0, true)
			for k in 6:
				var d := Vector2(cos(k * TAU / 6), sin(k * TAU / 6))
				draw_line(c + d * 9, c + d * 13, col, 3.0)
		"Leave":   #: door arrow
			draw_polyline(PackedVector2Array([c + Vector2(2, -11), c + Vector2(-9, -11), c + Vector2(-9, 11), c + Vector2(2, 11)]), col, 2.5)
			draw_line(c + Vector2(-2, 0), c + Vector2(12, 0), col, 2.5)
			draw_line(c + Vector2(12, 0), c + Vector2(7, -5), col, 2.5)
			draw_line(c + Vector2(12, 0), c + Vector2(7, 5), col, 2.5)
