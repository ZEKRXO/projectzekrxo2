extends Control
## Character creator: shape and colour an anime-style body live, pick a
## starting weapon, see the account's rolled trait (rolled the first time,
## never picked), save looks that survive permadeath, then begin. Used from
## the title screen and after a death.

signal finished
signal cancelled

var look: Dictionary
var weapon := "sword"
var trait_pick := ""
var allow_cancel := true

var _preview_root: Node3D
var _model: Avatar
var _body_label: Label
var _yaw := PI - 0.35
var _dragging := false
var _name_edit: LineEdit
var _status: Label
var _sliders := {}
var _cycle_labels := {}
var _weapon_buttons := {}
var _trait_name: Label
var _trait_desc: Label
var _roll_t := 0.0          # > 0 while the trait reveal is spinning
var _roll_tick := 0.0
var _grad_check: CheckBox
var _saved_box: HFlowContainer
var _pickers := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = GameData.ui_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	look = GameData.default_look()
	look.erase("name")
	# The trait is rolled the first time an account makes a character, and saved
	# at once so reopening the creator can't reroll it.
	var fresh := Profile.trait_id == ""
	trait_pick = Profile.ensure_trait()
	_roll_t = 1.6 if fresh else 0.0
	_build_preview()
	_build_panel()
	_refresh_all()


# ---------------------------------------------------------------- 3D preview

func _build_preview() -> void:
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(vp)
	_preview_root = Node3D.new()
	vp.add_child(_preview_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.45, 0.7)
	sm.sky_horizon_color = Color(0.7, 0.78, 0.88)
	sm.ground_horizon_color = Color(0.7, 0.78, 0.88)
	sm.ground_bottom_color = Color(0.4, 0.45, 0.55)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.92)
	env.ambient_light_energy = 0.32
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	_preview_root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.96, 0.9)
	_preview_root.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 150, 0)
	rim.light_energy = 0.5
	rim.light_color = Color(0.7, 0.85, 1.0)
	_preview_root.add_child(rim)
	var disc := Mats.mesh(Mats.cylinder(1.2, 1.25, 0.08, 48), Mats.toon(Color(0.72, 0.77, 0.86), true, 0.01), Vector3(0, -0.04, 0))
	_preview_root.add_child(disc)
	var ring := Mats.mesh(Mats.torus(1.22, 1.3), Mats.toon(GameData.UI_ACCENT, false, 0.0, GameData.UI_ACCENT * 0.8), Vector3(0, 0.0, 0))
	_preview_root.add_child(ring)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(-1.1, 1.2, 6.2)
	_preview_root.add_child(cam)
	cam.look_at(Vector3(-1.1, 0.95, 0))
	cam.current = true
	_model = Avatar.new()
	_preview_root.add_child(_model)


func _rebuild_model() -> void:
	var dual := (trait_pick == "twin_blades" and weapon == "sword") or (trait_pick == "twin_fangs" and weapon == "dagger")
	_model.build(look, weapon, dual)


func _show_trait(t: String, final: bool) -> void:
	if _trait_name == null:
		return
	var info: Dictionary = GameData.TRAITS.get(t, {})
	_trait_name.text = info.get("name", "?")
	_trait_desc.text = info.get("desc", "") if final else "Rolling..."
	_trait_name.modulate = Color(1, 1, 1, 1.0 if final else 0.6)


func _process(delta: float) -> void:
	if _roll_t > 0.0:
		_roll_t -= delta
		_roll_tick -= delta
		if _roll_t <= 0.0:
			_show_trait(trait_pick, true)
			_rebuild_model()
		elif _roll_tick <= 0.0:
			# Spin through names, slowing down before it lands.
			_roll_tick = lerpf(0.22, 0.05, clampf(_roll_t / 1.6, 0.0, 1.0))
			_show_trait(GameData.TRAIT_ORDER[randi() % GameData.TRAIT_ORDER.size()], false)
	if not _dragging:
		_yaw += delta * 0.25
	if _model:
		_model.rotation.y = _yaw
		_model.position = Vector3(0.0, 0, 0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_yaw += event.relative.x * 0.01


# ---------------------------------------------------------------- panel

func _build_panel() -> void:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.13, 0.72)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_bottom = 1.0
	panel.offset_left = 40
	panel.offset_top = 40
	panel.offset_right = 600
	panel.offset_bottom = -40
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	_header(col, "CREATE YOUR CHARACTER", 30)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (one life only)"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(0, 44)
	col.add_child(_name_edit)

	_header(col, "Presets", 18)
	var presets := HFlowContainer.new()
	col.add_child(presets)
	for pr in GameData.LOOK_PRESETS:
		_small_button(presets, pr.name, func():
			look = GameData.sanitize_look(pr)
			_refresh_all())
	_small_button(presets, "Randomize", func():
		look = GameData.random_look()
		_refresh_all())

	_header(col, "Body", 18)
	_body_cycle(col)
	for k in [["height", "Height"], ["build", "Build"], ["head", "Head size"], ["eye_size", "Eye size"]]:
		_slider(col, k[0], k[1])
	_cycle(col, "eye_shape", "Eye shape", GameData.EYE_SHAPES)
	_cycle(col, "hair_style", "Hair", GameData.HAIR_STYLES)
	_cycle(col, "outfit", "Outfit", GameData.OUTFITS)

	_header(col, "Colours", 18)
	_swatches(col, "skin", "Skin", GameData.SKIN_TONES)
	_swatches(col, "hair_color", "Hair", GameData.HAIR_SWATCHES)
	_grad_check = CheckBox.new()
	_grad_check.text = "Two-tone hair (tips colour below)"
	_grad_check.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	_grad_check.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	_grad_check.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	_grad_check.toggled.connect(func(on: bool):
		look.hair_gradient = on
		_rebuild_model())
	col.add_child(_grad_check)
	_swatches(col, "hair_color2", "Hair tips", GameData.HAIR_SWATCHES)
	_swatches(col, "eye_l", "Left eye", GameData.EYE_SWATCHES)
	_swatches(col, "eye_r", "Right eye", GameData.EYE_SWATCHES)
	_swatches(col, "outfit_color", "Outfit", GameData.CLOTH_SWATCHES)
	_swatches(col, "trim_color", "Trim", GameData.CLOTH_SWATCHES)

	_header(col, "Starting weapon", 18)
	var wrow := HBoxContainer.new()
	col.add_child(wrow)
	for w in GameData.WEAPON_ORDER:
		var b := _small_button(wrow, GameData.WEAPONS[w].name, func():
			weapon = w
			_refresh_all())
		b.toggle_mode = true
		_weapon_buttons[w] = b

	var wnote := Label.new()
	wnote.text = "You can swap weapons any time from the Lens."
	wnote.add_theme_font_size_override("font_size", 14)
	wnote.add_theme_color_override("font_color", Color(0.8, 0.85, 0.92))
	col.add_child(wnote)

	_header(col, "Your trait (rolled at random)", 18)
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(1, 1, 1, 0.08)
	csb.border_color = GameData.UI_GOLD
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(10)
	csb.content_margin_left = 14
	csb.content_margin_right = 14
	csb.content_margin_top = 8
	csb.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", csb)
	col.add_child(card)
	var cv := VBoxContainer.new()
	card.add_child(cv)
	_trait_name = Label.new()
	_trait_name.add_theme_font_size_override("font_size", 24)
	_trait_name.add_theme_color_override("font_color", GameData.UI_GOLD)
	cv.add_child(_trait_name)
	_trait_desc = Label.new()
	_trait_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	_trait_desc.add_theme_font_size_override("font_size", 15)
	cv.add_child(_trait_desc)
	var tnote := Label.new()
	tnote.text = "It belongs to your account: both slots share it and it stays after death. Bosses and some NPCs can reroll it."
	tnote.autowrap_mode = TextServer.AUTOWRAP_WORD
	tnote.add_theme_font_size_override("font_size", 13)
	tnote.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
	cv.add_child(tnote)
	_show_trait(trait_pick, _roll_t <= 0.0)

	_header(col, "Saved looks (kept after death)", 18)
	var srow := HBoxContainer.new()
	col.add_child(srow)
	_small_button(srow, "Save this look", func():
		var n := _name_edit.text.strip_edges()
		Profile.save_look(look, n if n != "" else "Look %d" % (Profile.saved_looks.size() + 1))
		_refresh_saved())
	_saved_box = HFlowContainer.new()
	col.add_child(_saved_box)

	_status = Label.new()
	_status.add_theme_color_override("font_color", Color(1, 0.8, 0.7))
	col.add_child(_status)

	# Bottom-right actions
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.anchor_left = 1.0
	actions.anchor_right = 1.0
	actions.anchor_top = 1.0
	actions.anchor_bottom = 1.0
	actions.offset_left = -330
	actions.offset_right = -40
	actions.offset_top = -140
	actions.offset_bottom = -40
	add_child(actions)
	var begin := Button.new()
	begin.text = "Begin"
	begin.custom_minimum_size = Vector2(290, 52)
	begin.add_theme_font_size_override("font_size", 24)
	begin.pressed.connect(_on_begin)
	actions.add_child(begin)
	if allow_cancel:
		var back := Button.new()
		back.text = "Back"
		back.custom_minimum_size = Vector2(290, 40)
		back.pressed.connect(func(): cancelled.emit())
		actions.add_child(back)


func _header(parent: Control, text: String, font_size: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", GameData.font_bold)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color(1, 1, 1) if font_size > 20 else GameData.UI_ACCENT)
	parent.add_child(l)


func _small_button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 16)
	b.custom_minimum_size = Vector2(0, 34)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _slider(parent: Control, key: String, label: String) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(110, 0)
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 26)
	s.value_changed.connect(func(v: float):
		look[key] = v
		_rebuild_model())
	row.add_child(s)
	_sliders[key] = s


## Body type: a feminine or masculine base body (look.body is "f" or "m").
func _body_cycle(parent: Control) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = "Body type"
	l.custom_minimum_size = Vector2(110, 0)
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	var v := Label.new()
	var flip := func():
		look["body"] = "m" if str(look.get("body", "f")) == "f" else "f"
		_refresh_all()
	_small_button(row, "<", flip)
	v.custom_minimum_size = Vector2(170, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_theme_font_size_override("font_size", 17)
	row.add_child(v)
	_small_button(row, ">", flip)
	_body_label = v


func _cycle(parent: Control, key: String, label: String, options: Array) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(110, 0)
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	_small_button(row, "<", func():
		look[key] = posmod(int(look[key]) - 1, options.size())
		_refresh_all())
	var v := Label.new()
	v.custom_minimum_size = Vector2(170, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_theme_font_size_override("font_size", 17)
	row.add_child(v)
	_cycle_labels[key] = [v, options]
	_small_button(row, ">", func():
		look[key] = posmod(int(look[key]) + 1, options.size())
		_refresh_all())


func _swatches(parent: Control, key: String, label: String, colors: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(110, 0)
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	for hex in colors:
		var b := Button.new()
		b.custom_minimum_size = Vector2(26, 26)
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.html(hex)
			sb.set_corner_radius_all(13)
			sb.border_color = Color(1, 1, 1, 0.9 if st != "normal" else 0.35)
			sb.set_border_width_all(2)
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func():
			look[key] = hex
			_refresh_pickers()
			_rebuild_model())
		row.add_child(b)
	# Any colour at all
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(34, 26)
	picker.edit_alpha = false
	picker.color_changed.connect(func(c: Color):
		look[key] = "#" + c.to_html(false)
		_rebuild_model())
	row.add_child(picker)
	_pickers[key] = picker


func _refresh_pickers() -> void:
	for k in _pickers:
		_pickers[k].color = Color.html(str(look[k]))


func _refresh_saved() -> void:
	for c in _saved_box.get_children():
		c.queue_free()
	for l in Profile.saved_looks:
		_small_button(_saved_box, str(l.get("name", "Look")), func():
			look = GameData.sanitize_look(l)
			_refresh_all())


func _refresh_all() -> void:
	for k in _sliders:
		_sliders[k].set_value_no_signal(float(look[k]))
	for k in _cycle_labels:
		var lab: Label = _cycle_labels[k][0]
		var opts: Array = _cycle_labels[k][1]
		lab.text = opts[int(look[k])]
	_grad_check.set_pressed_no_signal(bool(look.hair_gradient))
	if _body_label:
		_body_label.text = GameData.BODY_NAMES[GameData.BODY_TYPES.find(str(look.get("body", "f")))]
	for w in _weapon_buttons:
		_weapon_buttons[w].set_pressed_no_signal(w == weapon)
	_refresh_pickers()
	_refresh_saved()
	_rebuild_model()


func _on_begin() -> void:
	var n := _name_edit.text.strip_edges()
	if n.is_empty():
		_status.text = "Give your character a name."
		_name_edit.grab_focus()
		return
	Profile.create_character(n, look, weapon)
	finished.emit()
