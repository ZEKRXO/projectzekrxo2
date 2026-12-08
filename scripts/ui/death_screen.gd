extends Control
## Permadeath. The HUD shatters, the screen washes out to light, and the
## character's memorial is shown. The only way forward is a new character.

var hud: Node
var _t := 0.0
var _cause := ""
var _memorial := {}
var _shards: Array = []
var _form: VBoxContainer
var _name_edit: LineEdit
var _title := ""
var _dying := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = GameData.ui_theme()
	visible = false
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 12)
	_form.visible = false
	add_child(_form)
	var l := Label.new()
	l.text = "Name your new character"
	l.add_theme_font_size_override("font_size", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form.add_child(l)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(320, 44)
	_name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.text_submitted.connect(func(_t: String): _begin_new_life())
	_form.add_child(_name_edit)
	var b := Button.new()
	b.text = "Begin a new life"
	b.custom_minimum_size = Vector2(320, 46)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(_begin_new_life)
	_form.add_child(b)
	var leave := Button.new()
	leave.text = "Leave Shard"
	leave.custom_minimum_size = Vector2(320, 40)
	leave.pressed.connect(func(): Net.leave())
	_form.add_child(leave)


func begin(cause: String) -> void:
	_cause = cause
	_memorial = Profile.fallen[0] if Profile.fallen.size() > 0 else {}
	_title = "YOU HAVE FALLEN"
	_dying = true
	_t = 0.0
	visible = true
	_form.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Shatter: break the top-left HUD and the Art bar into flying shards.
	_shards.clear()
	var rng := RandomNumberGenerator.new()
	for i in 46:
		var origin := Vector2(rng.randf_range(30, 660), rng.randf_range(26, 100))
		if i % 3 == 0:
			origin = Vector2(size.x * 0.5 + rng.randf_range(-170, 170), size.y - rng.randf_range(40, 100))
		_shards.append({
			"p": origin, "v": Vector2(rng.randf_range(-260, 260), rng.randf_range(-120, 320)),
			"r": rng.randf_range(0, TAU), "w": rng.randf_range(-6, 6), "s": rng.randf_range(8, 26),
		})


## Fresh profile (or after a death): ask for a name, then spawn.
func show_new_life(after_death: bool) -> void:
	visible = true
	_dying = after_death
	_title = "" if not after_death else _title
	_t = 4.0
	_form.visible = true
	_name_edit.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _begin_new_life() -> void:
	var n := _name_edit.text.strip_edges()
	if n.is_empty():
		_name_edit.placeholder_text = "Enter a name"
		return
	Profile.create_character(n)
	visible = false
	_form.visible = false
	_dying = false
	_name_edit.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.world.request_new_life()


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	for s in _shards:
		s.p += s.v * delta
		s.v.y += 520 * delta
		s.r += s.w * delta
	if _dying and _t > 3.2 and not _form.visible:
		_form.visible = true
		_name_edit.grab_focus()
	_form.position = Vector2(size.x * 0.5 - 160, size.y * 0.58)
	queue_redraw()


func _draw() -> void:
	var f: Font = GameData.font_bold
	var fr: Font = GameData.font_regular
	if not _dying and _title == "":
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.12, 0.55))
		draw_string(f, Vector2(0, size.y * 0.42), "WELCOME TO THE SHARD", HORIZONTAL_ALIGNMENT_CENTER, size.x, 46, Color(1, 1, 1, 0.95))
		draw_string(fr, Vector2(0, size.y * 0.42 + 40), "One life. Make it count.", HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(1, 1, 1, 0.75))
		return
	# Wash to light, then settle into a dim memorial screen.
	var white := clampf(_t / 0.9, 0.0, 1.0) * (1.0 - clampf((_t - 1.2) / 1.4, 0.0, 1.0))
	var dim := clampf((_t - 1.0) / 1.5, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.08, 0.78 * dim))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.92, 0.97, 1.0, 0.85 * white))
	for s in _shards:
		var a := clampf(1.0 - _t / 1.6, 0.0, 1.0)
		if a <= 0.0:
			continue
		var pts := PackedVector2Array()
		for k in 3:
			var ang: float = s.r + k * TAU / 3.0 + (0.4 if k == 1 else 0.0)
			pts.append(s.p + Vector2(cos(ang), sin(ang)) * s.s)
		draw_colored_polygon(pts, Color(0.96, 0.98, 1.0, 0.85 * a))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.55, 0.6, 0.7, a), 1.0)
	var ta := clampf((_t - 1.4) / 0.8, 0.0, 1.0)
	if ta <= 0.0:
		return
	var y := size.y * 0.3
	draw_string(f, Vector2(0, y), _title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 64, Color(1.0, 0.42, 0.38, ta))
	if not _memorial.is_empty():
		draw_string(f, Vector2(0, y + 56), "%s  ·  Lv %d  ·  Floor %d" % [_memorial.name, int(_memorial.level), int(_memorial.floor)],
			HORIZONTAL_ALIGNMENT_CENTER, size.x, 28, Color(1, 1, 1, ta))
	draw_string(fr, Vector2(0, y + 92), _cause, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(1, 1, 1, 0.75 * ta))
	draw_string(fr, Vector2(0, y + 130), "This character is gone for good. Their name is added to the Fallen wall.",
		HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Color(1, 1, 1, 0.6 * ta))
