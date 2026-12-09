extends SceneTree
## Beast line-up on a plain backdrop: every kind side by side, frozen on a clip.
##   gview.sh . res://tools/shots/beast_shot.gd -- <out.png> <kind,kind,...> [clip] [clip_t] [side|front]
## An entry can name its own pose: kind:clip:time (e.g. boar:Attack:0.42).

var _f := 0
var _out := ""


func _process(_d: float) -> bool:
	_f += 1
	var args := OS.get_cmdline_user_args()
	if _f == 3:
		_out = args[0]
		var kinds := args[1].split(",")
		var clip := args[2] if args.size() > 2 else ""
		var ct := float(args[3]) if args.size() > 3 else 0.3
		var view := args[4] if args.size() > 4 else "side"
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
		sun.rotation_degrees = Vector3(-50, 30, 0)
		sun.light_energy = 1.1
		root.add_child(sun)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(80, 40)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.5, 0.62, 0.42)
		ground.material_override = gm
		root.add_child(ground)
		var x := 0.0
		var widths := []
		var bs: Array = []
		var names: Array[String] = []
		for entry in kinds:
			var parts := entry.split(":")
			var k := parts[0]
			names.append(k)
			var b := Beast.new()
			root.add_child(b)
			b.build(k)
			var h: float = Beast.KINDS[k].height
			var w := maxf(h * 1.6, 1.2)
			x += w * 0.5
			b.position = Vector3(x, 0, 0)
			b.rotation.y = -PI * 0.5 if view == "side" else 0.0
			x += w * 0.5 + 0.4
			bs.append(b)
			if parts.size() >= 3:
				var t := float(parts[2])
				b.play_action(parts[1], [Vector2(0, t), Vector2(10, t)], 0.0, 0.0, true)
			elif clip != "":
				b.play_action(clip, [Vector2(0, ct), Vector2(10, ct)], 0.0, 0.0, true)
		var cam := Camera3D.new()
		cam.fov = 30
		root.add_child(cam)
		var mid := x * 0.5
		var tall := 0.0
		for k in names:
			tall = maxf(tall, float(Beast.KINDS[k].height))
		var dist := maxf(x * 1.0, tall * 3.0) + 1.0
		cam.position = Vector3(mid, tall * 0.55 + 0.6, dist) if view == "side" else Vector3(mid + 2.0, tall * 0.6, dist)
		cam.look_at(Vector3(mid, tall * 0.4, 0))
		cam.current = true
	if _f == 12:
		root.get_viewport().get_texture().get_image().save_png(_out)
		print("saved ", _out)
		return true
	return false
