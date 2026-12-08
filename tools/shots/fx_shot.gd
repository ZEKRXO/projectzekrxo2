extends SceneTree
# usage: -- weapon [keys...]  plays clips so each is just past its main hit at capture time
var _f := 0
var _hs: Array = []
var _t0 := 0.0
var _plan: Array = []
var _shot := false
func _process(d: float) -> bool:
	_f += 1
	var now := _f / 60.0
	if _f == 3:
		var args := OS.get_cmdline_user_args()
		var weapon := args[0]
		var keys: Array = ["sp", "a0", "a1", "a2", "a3"]
		if args.size() > 1: keys = args.slice(1)
		var gd = root.get_node("GameData")
		var w := Node3D.new()
		root.add_child(w)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.36, 0.42, 0.52)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.85, 0.88, 0.95)
		e.ambient_light_energy = 0.35
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		w.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, -30, 0)
		sun.light_energy = 1.0
		w.add_child(sun)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new(); pm.size = Vector2(60, 20)
		ground.mesh = pm
		var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.38, 0.46, 0.34)
		ground.material_override = gm
		w.add_child(ground)
		var n := keys.size()
		for i in n:
			var h = load("res://scripts/world/humanoid.gd").new()
			w.add_child(h)
			var look = gd.sanitize_look(gd.LOOK_PRESETS[i % 5])
			h.build(look, weapon, false)
			h.position = Vector3((i - (n - 1) * 0.5) * 3.6, 0, 0)
			h.rotation.y = -0.6 if not args.has("side") else -0.9
			var clip := weapon + "_" + str(keys[i])
			var c = Anim.get_clip(clip)
			var m: float = c.marks[-1] if c.marks.size() > 0 else c.len * 0.5
			if args.has("first"): m = c.marks[0]
			_plan.append([h, clip, c.marks, c.len, 1.2 - (m + 0.05)])
			_hs.append(h)
		var cam := Camera3D.new()
		w.add_child(cam)
		cam.fov = 34
		var wid := n * 3.6
		cam.position = Vector3(0, 3.4, wid / (2.0 * 0.75) + 1.0)
		cam.look_at(Vector3(0, 1.0, 0))
		cam.current = true
		_t0 = now + 0.3
	if _t0 > 0.0:
		for p in _plan:
			if p[4] != null and now >= _t0 + p[4]:
				p[0].play_attack(p[1], p[2], p[3])
				p[4] = null
		if not _shot and now >= _t0 + 1.2:
			_shot = true
			var args := OS.get_cmdline_user_args()
			root.get_viewport().get_texture().get_image().save_png("/tmp/shots/fx_%s.png" % "_".join(args))
			quit()
	return false
