class_name GfxPanel
extends VBoxContainer
## The graphics options (see the Gfx autoload) as rows of labels and controls:
## used on the Lens' Settings page and from the main menu. A preset sets every
## option at once; changing one option on its own makes the preset "Custom".

const LABEL_W := 136.0

var text_color := Color(0.12, 0.14, 0.2)
var _presets: Array[Button] = []
var _controls := {}                 # option key -> control
var _labels := {}                   # slider key -> [value label, formatter]
var _busy := false
var _pending := {}                  # slider key -> value waiting to be applied
var _pending_t := 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	_build()
	Gfx.changed.connect(_refresh)
	_refresh()


func _build() -> void:
	# The presets get a full-width row of their own under a small heading.
	var ql := Label.new()
	ql.text = "Quality"
	ql.add_theme_font_size_override("font_size", 16)
	ql.add_theme_color_override("font_color", text_color)
	add_child(ql)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	for p in Gfx.PRESETS:
		var b := Button.new()
		b.text = p
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): Gfx.use_preset(p))
		hb.add_child(b)
		_presets.append(b)
	add_child(hb)
	_slider("View distance", "view", 0.5, 2.0, 0.05, func(v: float) -> String: return "%d%%" % roundi(v * 100.0))
	_slider("Grass distance", "grass", 30.0, 220.0, 5.0, func(v: float) -> String: return "%d m" % roundi(v))
	_option("Shadows", "shadows", Gfx.SHADOW_NAMES)
	_slider("Resolution", "scale", 0.5, 1.0, 0.05, func(v: float) -> String: return "%d%%" % roundi(v * 100.0))
	_option("Anti-aliasing", "aa", Gfx.AA_NAMES)
	_check("Ambient occlusion", "ssao")
	_check("Bounce light", "ssil")
	_check("VSync", "vsync")
	_option("Frame cap", "fps_cap", Gfx.FPS_CAP_NAMES)
	_check("Show frame rate (F3)", "show_fps")
	var hint := Label.new()
	hint.text = "On an older CPU, view distance and shadows cost the most. On a weaker graphics card, resolution, ambient occlusion and bounce light do."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(300, 0)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", text_color.lightened(0.35))
	add_child(hint)


func _row(label: String, control: Control) -> void:
	var hb := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(LABEL_W, 0)
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", text_color)
	hb.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(control)
	add_child(hb)


func _slider(label: String, key: String, lo: float, hi: float, step: float, fmt: Callable) -> void:
	var hb := HBoxContainer.new()
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.custom_minimum_size = Vector2(130, 24)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.focus_mode = Control.FOCUS_NONE
	var val := Label.new()
	val.custom_minimum_size = Vector2(54, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", 15)
	val.add_theme_color_override("font_color", text_color)
	sl.value_changed.connect(func(v: float):
		val.text = fmt.call(v)
		if not _busy:
			_pending[key] = v
			_pending_t = 0.3)
	hb.add_child(sl)
	hb.add_child(val)
	_row(label, hb)
	_controls[key] = sl
	_labels[key] = [val, fmt]


func _option(label: String, key: String, names: Array) -> void:
	var ob := OptionButton.new()
	for n in names:
		ob.add_item(n)
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_font_size_override("font_size", 15)
	ob.item_selected.connect(func(i: int):
		if not _busy:
			Gfx.set_option(key, i))
	_row(label, ob)
	_controls[key] = ob


func _check(label: String, key: String) -> void:
	# A plain tick box (the theme's button plate would fill the whole row).
	var cb := CheckBox.new()
	cb.flat = true
	cb.focus_mode = Control.FOCUS_NONE
	cb.toggled.connect(func(on: bool):
		if not _busy:
			Gfx.set_option(key, on))
	_row(label, cb)
	cb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_controls[key] = cb


## Sliders apply a moment after they stop moving (view distance touches
## thousands of objects).
func _process(delta: float) -> void:
	if _pending.is_empty():
		return
	_pending_t -= delta
	if _pending_t > 0.0:
		return
	var p := _pending.duplicate()
	_pending.clear()
	for k in p:
		Gfx.s[k] = p[k]
	Gfx.set_option(p.keys()[0], p[p.keys()[0]])


func _refresh() -> void:
	_busy = true
	for i in _presets.size():
		_presets[i].button_pressed = Gfx.PRESETS[i] == str(Gfx.s.preset)
	for k in _controls:
		var c: Control = _controls[k]
		if c is HSlider:
			(c as HSlider).value = float(Gfx.s[k])
			var lf: Array = _labels[k]
			(lf[0] as Label).text = (lf[1] as Callable).call(float(Gfx.s[k]))
		elif c is OptionButton:
			(c as OptionButton).select(int(Gfx.s[k]))
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(Gfx.s[k])
	_busy = false
