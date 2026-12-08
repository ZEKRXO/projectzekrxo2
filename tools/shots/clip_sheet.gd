extends SceneTree
## Contact sheet of clips on a real avatar: one row per clip, N frames across.
## usage: -- <out.png> <weapon> <clip1,clip2,...> <frames> [front|side]
var _f := 0
var _av
var _rows: PackedStringArray
var _frames := 8
var _sheet: Image
var _i := 0
var _wait := 0
const W := 240
const H := 300


func _process(_d: float) -> bool:
	_f += 1
	var args := OS.get_cmdline_user_args()
	if _f == 3:
		_rows = args[2].split(",")
		_frames = int(args[3])
		var side := args.size() > 4 and args[4] == "side"
		var gd = root.get_node("GameData")
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.62, 0.72, 0.84)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.85, 0.88, 0.95)
		e.ambient_light_energy = 0.5
		env.environment = e
		root.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, -35, 0)
		root.add_child(sun)
		var fl := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(8, 8)
		fl.mesh = pm
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.5, 0.6, 0.45)
		fl.material_override = fm
		root.add_child(fl)
		_av = load("res://scripts/world/avatar.gd").new()
		root.add_child(_av)
		var look: Dictionary = gd.sanitize_look(gd.LOOK_PRESETS[1])
		_av.build(look, args[1] if args[1] != "none" else "", false)
		var cam := Camera3D.new()
		root.add_child(cam)
		cam.fov = 42
		cam.current = true
		var cpos := Vector3(4.6, 1.4, 0.0) if side else Vector3(2.6, 1.8, -4.0)
		cam.look_at_from_position(cpos, Vector3(0, 0.95, 0))
		root.size = Vector2i(W, H)
		_sheet = Image.create(W * _frames, H * _rows.size(), false, Image.FORMAT_RGB8)
		_set_frame()
		return false
	if _f > 3:
		_wait += 1
		if _wait >= 3:
			var img: Image = root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			var r := _i / _frames
			var c := _i % _frames
			_sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(c * W, r * H))
			_i += 1
			if _i >= _rows.size() * _frames:
				_sheet.save_png(args[0])
				quit()
				return false
			_set_frame()
	return false


func _set_frame() -> void:
	_wait = 0
	var r := _i / _frames
	var c := _i % _frames
	var clip: String = _rows[r]
	var lib: AnimationLibrary = _av.tree.get_animation_library("h")
	var len := lib.get_animation(clip).length
	var t := len * float(c) / float(_frames - 1)
	_av.play_action(clip, [Vector2(0, t), Vector2(100, t)], false, 0.0, 0.1, true)
