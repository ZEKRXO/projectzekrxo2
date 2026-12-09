extends Node
## Graphics settings: four quality presets and the options behind them
## (resolution scale, shadows, ambient occlusion, bounce light, anti-aliasing,
## view distance, grass distance, frame cap, vsync), applied to the running
## game at once and kept in user://graphics.cfg. F3 shows the frame rate.
##
## The cost of a frame on an older CPU is mostly the number of things drawn
## (view distance and shadows); on a weaker GPU it is resolution, ambient
## occlusion, bounce light and anti-aliasing.

signal changed

const PATH := "user://graphics.cfg"
const PRESETS := ["Low", "Medium", "High", "Ultra"]
const SHADOW_NAMES := ["Off", "Low", "Medium", "High", "Ultra"]
const AA_NAMES := ["Off", "FXAA", "MSAA 2x", "MSAA 4x", "TAA"]
const FPS_CAPS := [30, 60, 120, 144, 0]
const FPS_CAP_NAMES := ["30", "60", "120", "144", "No cap"]
const PRESET_VALUES := {
	"Low": {"scale": 0.75, "shadows": 1, "ssao": false, "ssil": false, "aa": 1, "view": 0.7, "grass": 40.0},
	"Medium": {"scale": 1.0, "shadows": 2, "ssao": true, "ssil": false, "aa": 1, "view": 0.85, "grass": 64.0},
	"High": {"scale": 1.0, "shadows": 3, "ssao": true, "ssil": true, "aa": 2, "view": 1.0, "grass": 100.0},
	"Ultra": {"scale": 1.0, "shadows": 4, "ssao": true, "ssil": true, "aa": 3, "view": 1.6, "grass": 180.0},
}
## Per shadow level: atlas size, soft-filter quality, cascades, distance (m).
const SHADOW_LEVELS := [
	[1024, 0, 1, 0.0],
	[2048, 1, 2, 90.0],
	[2048, 2, 2, 150.0],
	[4096, 2, 4, 240.0],
	[4096, 3, 4, 400.0],
]

var s := {"preset": "High", "scale": 1.0, "shadows": 3, "ssao": true, "ssil": true, "aa": 2, "view": 1.0,
	"grass": 100.0, "vsync": true, "fps_cap": 4, "show_fps": false}

var _fps_layer: CanvasLayer
var _fps_label: Label
var _fps_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	if not _load():
		_pick_default()
	_build_fps()
	apply.call_deferred(false)


## How far scenery, townsfolk and monsters are drawn, as a factor of the
## default distances (0.5 .. 2).
func view_scale() -> float:
	return float(s.view)


func grass_distance() -> float:
	return float(s.grass)


## Set one option (any change outside a preset makes it "Custom").
func set_option(key: String, value) -> void:
	s[key] = value
	if key in ["scale", "shadows", "ssao", "ssil", "aa", "view", "grass"]:
		s.preset = "Custom"
	apply()


func use_preset(name: String) -> void:
	if not PRESET_VALUES.has(name):
		return
	for k in PRESET_VALUES[name]:
		s[k] = PRESET_VALUES[name][k]
	s.preset = name
	apply()


## A first guess from the hardware: integrated or software GPUs start Low,
## CPUs with few threads Medium, everything else High.
func _pick_default() -> void:
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var preset := "High"
	if "intel" in gpu or "llvmpipe" in gpu or "software" in gpu:
		preset = "Low"
	elif OS.get_processor_count() <= 4:
		preset = "Medium"
	for k in PRESET_VALUES[preset]:
		s[k] = PRESET_VALUES[preset][k]
	s.preset = preset


func apply(save := true) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_tree().root
	var sc := clampf(float(s.scale), 0.5, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if sc < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = sc
	var aa := int(s.aa)
	vp.use_taa = aa == 4
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X,
		Viewport.MSAA_DISABLED][clampi(aa, 0, 4)]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if aa in [1, 2, 3] else Viewport.SCREEN_SPACE_AA_DISABLED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(s.vsync) else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_CAPS[clampi(int(s.fps_cap), 0, FPS_CAPS.size() - 1)]
	var sl: Array = SHADOW_LEVELS[clampi(int(s.shadows), 0, 4)]
	RenderingServer.directional_shadow_atlas_set_size(int(sl[0]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(sl[1]))
	RenderingServer.positional_soft_shadow_filter_set_quality(int(sl[1]))
	apply_world()
	if _fps_layer:
		_fps_layer.visible = bool(s.show_fps)
	if save:
		_save()
	changed.emit()


## Push the world-side options (sun shadows, ambient occlusion, bounce light,
## view and grass distance) into the current floor, if one is built.
func apply_world() -> void:
	var level: Node3D = WorldBuilder.level
	if level == null or not is_instance_valid(level) or not level.is_inside_tree():
		return
	var sl: Array = SHADOW_LEVELS[clampi(int(s.shadows), 0, 4)]
	var sun := level.get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.shadow_enabled = int(s.shadows) > 0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(sl[2]) == 4 \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = float(sl[3])
		if int(sl[2]) == 2:
			sun.directional_shadow_split_1 = 0.25
		else:
			sun.directional_shadow_split_1 = 0.07 if float(sl[3]) < 300.0 else 0.05
			sun.directional_shadow_split_2 = 0.2 if float(sl[3]) < 300.0 else 0.14
			sun.directional_shadow_split_3 = 0.5 if float(sl[3]) < 300.0 else 0.4
	for c in level.get_children():
		if c is WorldEnvironment and (c as WorldEnvironment).environment:
			var env := (c as WorldEnvironment).environment
			env.ssao_enabled = bool(s.ssao)
			env.ssil_enabled = bool(s.ssil)
	var vs := clampf(float(s.view), 0.5, 2.0)
	var batched := level.get_node_or_null("Batched")
	if batched:
		for c in batched.get_children():
			var g := c as GeometryInstance3D
			if g == null:
				continue
			if not g.has_meta("r0"):
				g.set_meta("r0", Vector3(g.visibility_range_begin, g.visibility_range_end, g.visibility_range_begin_margin))
			var r0: Vector3 = g.get_meta("r0")
			if r0.y > 0.0:
				var e := minf(r0.y * vs, 3200.0)
				g.visibility_range_end = e
				g.visibility_range_end_margin = e * 0.1
			if r0.x > 0.0:
				g.visibility_range_begin = r0.x * vs
	var grass := level.get_node_or_null("Grass")
	if grass and grass.has_method("set_radius"):
		grass.set_radius(float(s.grass))


# ---------------------------------------------------------------- frame rate

func _build_fps() -> void:
	_fps_layer = CanvasLayer.new()
	_fps_layer.layer = 120
	_fps_layer.visible = bool(s.show_fps)
	add_child(_fps_layer)
	_fps_label = Label.new()
	_fps_label.position = Vector2(12, 8)
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_fps_label.add_theme_constant_override("outline_size", 5)
	_fps_layer.add_child(_fps_label)


func _process(delta: float) -> void:
	if _fps_layer == null or not _fps_layer.visible:
		return
	_fps_t -= delta
	if _fps_t > 0.0:
		return
	_fps_t = 0.25
	var fps := Engine.get_frames_per_second()
	_fps_label.text = "%d fps  ·  %.1f ms\n%d draws  ·  %s preset" % [fps, 1000.0 / maxf(fps, 1.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), str(s.preset)]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F3:
		s.show_fps = not bool(s.show_fps)
		_fps_layer.visible = bool(s.show_fps)
		_save()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- saving

func _save() -> void:
	var cf := ConfigFile.new()
	for k in s:
		cf.set_value("graphics", k, s[k])
	cf.save(PATH)


func _load() -> bool:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return false
	for k in s:
		if cf.has_section_key("graphics", k):
			s[k] = cf.get_value("graphics", k)
	return true
