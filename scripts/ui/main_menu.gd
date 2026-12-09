extends Control
## Title screen: create or continue a character, host or join a Shard, and
## read the Fallen wall.

const CreatorScript := preload("res://scripts/ui/creator.gd")

var _slot_buttons: Array[Button] = []
var _col: VBoxContainer
var _creator: Control
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _status: Label
var _char_label: Label
var _gfx_box: PanelContainer
var _time := 0.0
var _motes: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = GameData.ui_theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rng := RandomNumberGenerator.new()
	for i in 70:
		_motes.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.3, 1.0)))
	if Net.dedicated:
		return

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(110, 300)
	col.custom_minimum_size = Vector2(380, 0)
	add_child(col)

	_col = col
	_char_label = Label.new()
	_char_label.add_theme_font_size_override("font_size", 18)
	_char_label.text = "Character slots"
	col.add_child(_char_label)
	for i in Profile.SLOTS:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(380, 52)
		b.add_theme_font_size_override("font_size", 19)
		b.pressed.connect(_on_slot.bind(i))
		col.add_child(b)
		_slot_buttons.append(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	_ip_edit = LineEdit.new()
	_ip_edit.text = str(Profile.settings.last_ip)
	_ip_edit.placeholder_text = "Shard address"
	_ip_edit.custom_minimum_size = Vector2(270, 46)
	row.add_child(_ip_edit)
	_port_edit = LineEdit.new()
	_port_edit.text = str(int(Profile.settings.last_port))
	_port_edit.custom_minimum_size = Vector2(102, 46)
	row.add_child(_port_edit)

	_button(col, "Join Shard", _on_join)
	_button(col, "Host a Shard", _on_host)
	_button(col, "Graphics", _toggle_graphics)
	_button(col, "Quit", func(): get_tree().quit())

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(1, 0.8, 0.7))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.custom_minimum_size = Vector2(380, 0)
	col.add_child(_status)
	_status.text = Net.last_error
	Net.last_error = ""
	Net.status_changed.connect(func(t: String): _status.text = t)
	_refresh_character()


## The graphics options in a frosted panel beside the menu.
func _toggle_graphics() -> void:
	if _gfx_box == null:
		_gfx_box = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.96, 0.97, 0.99, 0.88)
		sb.set_corner_radius_all(14)
		sb.border_color = Color(0.62, 0.66, 0.72)
		sb.set_border_width_all(1)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 18
		sb.content_margin_bottom = 18
		_gfx_box.add_theme_stylebox_override("panel", sb)
		_gfx_box.position = Vector2(540, 240)
		var gp := GfxPanel.new()
		gp.text_color = GameData.UI_TEXT_DARK
		gp.custom_minimum_size = Vector2(420, 0)
		_gfx_box.add_child(gp)
		add_child(_gfx_box)
		return
	_gfx_box.visible = not _gfx_box.visible


func _button(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 50)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	parent.add_child(b)


func _refresh_character() -> void:
	for i in _slot_buttons.size():
		var c: Dictionary = Profile.slots[i]
		var b := _slot_buttons[i]
		if c.is_empty():
			b.text = "Slot %d  ·  Empty  ·  Create" % (i + 1)
		else:
			b.text = "%s  ·  Lv %d  ·  %s" % [c.name, int(c.level), GameData.weapon(c.weapon).name]
		b.set_pressed_no_signal(i == Profile.active_slot)


func _on_slot(i: int) -> void:
	Profile.active_slot = i
	Profile.save_profile()
	_refresh_character()
	if not Profile.has_character():
		_open_creator()


func _open_creator() -> void:
	_col.visible = false
	_creator = CreatorScript.new()
	_creator.allow_cancel = true
	add_child(_creator)
	_creator.finished.connect(_close_creator)
	_creator.cancelled.connect(_close_creator)


func _close_creator() -> void:
	if _creator:
		_creator.queue_free()
		_creator = null
	_col.visible = true
	_refresh_character()


func _ensure_character() -> bool:
	if Profile.has_character():
		return true
	_status.text = "Create a character in this slot first."
	_open_creator()
	return false


func _save_address() -> void:
	Profile.settings.last_ip = _ip_edit.text.strip_edges()
	Profile.settings.last_port = int(_port_edit.text)
	Profile.save_profile()


func _on_host() -> void:
	if not _ensure_character():
		return
	_save_address()
	Net.host(int(_port_edit.text) if _port_edit.text.is_valid_int() else Net.DEFAULT_PORT)


func _on_join() -> void:
	if not _ensure_character():
		return
	_save_address()
	var ip := _ip_edit.text.strip_edges()
	if ip.is_empty():
		ip = "127.0.0.1"
	Net.join(ip, int(_port_edit.text) if _port_edit.text.is_valid_int() else Net.DEFAULT_PORT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if _creator:
		return
	var s := size
	# Sky gradient
	var top := Color(0.2, 0.36, 0.66)
	var mid := Color(0.62, 0.76, 0.92)
	var low := Color(0.93, 0.86, 0.8)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, s.y * 0.6), Vector2(0, s.y * 0.6)]),
		PackedColorArray([top, top, mid, mid]))
	draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.6), Vector2(s.x, s.y * 0.6), s, Vector2(0, s.y)]),
		PackedColorArray([mid, mid, low, low]))
	# The Spire on the horizon
	var bx := s.x * 0.68
	var by := s.y * 0.82
	var w := 150.0
	var y := by
	var spire := Color(0.86, 0.89, 0.96, 0.95)
	for i in 9:
		var h := 70.0 - i * 4.0
		draw_colored_polygon(PackedVector2Array([Vector2(bx - w, y), Vector2(bx + w, y), Vector2(bx + w * 0.9, y - h), Vector2(bx - w * 0.9, y - h)]), spire.darkened(0.04 * (i % 2)))
		draw_rect(Rect2(bx - w * 0.92, y - h - 3, w * 1.84, 3), Color(GameData.UI_ACCENT.r, GameData.UI_ACCENT.g, GameData.UI_ACCENT.b, 0.9))
		y -= h + 3
		w *= 0.86
	draw_colored_polygon(PackedVector2Array([Vector2(bx - w, y), Vector2(bx + w, y), Vector2(bx, y - 70)]), spire)
	# Hills
	var hill := Color(0.42, 0.6, 0.42)
	var pts := PackedVector2Array([Vector2(0, s.y)])
	for i in 33:
		var x := s.x * i / 32.0
		pts.append(Vector2(x, s.y * 0.8 + sin(i * 0.7) * 18 + sin(i * 1.9) * 8))
	pts.append(s)
	draw_colored_polygon(pts, hill)
	# Floating motes
	for m in _motes:
		var px := fposmod(m.x * s.x + sin(_time * 0.3 + m.y * 9.0) * 20.0, s.x)
		var py := fposmod(m.y * s.y - _time * 18.0 * m.z, s.y)
		draw_circle(Vector2(px, py), 2.0 * m.z, Color(1, 1, 1, 0.5 * m.z))
	# Frosted left panel
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.14, 0.45)
	sb.set_corner_radius_all(18)
	draw_style_box(sb, Rect2(70, 120, 460, s.y - 200))
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	draw_string(f, Vector2(110, 210), "SPIRE", HORIZONTAL_ALIGNMENT_LEFT, -1, 92, Color(1, 1, 1))
	draw_rect(Rect2(112, 228, 120, 3), GameData.UI_ACCENT)
	draw_string(fr, Vector2(112, 262), "Phase 1 prototype  ·  fight & die", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.8))
	if Net.dedicated:
		draw_string(f, Vector2(112, 330), "Dedicated Shard running...", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1))
		return
	# Fallen wall
	var fx := s.x - 420
	draw_style_box(sb, Rect2(fx - 30, 120, 380, 360))
	draw_string(f, Vector2(fx, 170), "THE FALLEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1, 1, 1))
	draw_rect(Rect2(fx, 182, 80, 2), GameData.UI_DANGER)
	var yy := 220.0
	if Profile.fallen.is_empty():
		draw_string(fr, Vector2(fx, yy), "No one yet.", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.7))
	for e in Profile.fallen.slice(0, 6):
		draw_string(f, Vector2(fx, yy), "%s  ·  Lv %d" % [e.name, int(e.level)], HORIZONTAL_ALIGNMENT_LEFT, 320, 21, Color(1, 1, 1))
		draw_string(fr, Vector2(fx, yy + 20), str(e.cause), HORIZONTAL_ALIGNMENT_LEFT, 320, 15, Color(1, 1, 1, 0.65))
		yy += 44
