extends SceneTree
## Avatar line-up: every look preset on alternating bodies, each frozen in a
## clip frame. usage: -- <out.png> <mode: lineup | faces | poses | back | stowed | stowed_front>
## "stowed" shows each weapon kind put away on the back, at ease.
var _f := 0
var _avatars: Array = []


func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		var args := OS.get_cmdline_user_args()
		var mode: String = args[1] if args.size() > 1 else "lineup"
		var gd = root.get_node("GameData")
		var w := Node3D.new()
		root.add_child(w)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.62, 0.72, 0.84)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.85, 0.88, 0.95)
		e.ambient_light_energy = 0.45
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		w.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, -35, 0)
		sun.light_energy = 1.15
		sun.shadow_enabled = true
		w.add_child(sun)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(40, 40)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.5, 0.62, 0.42)
		ground.material_override = gm
		w.add_child(ground)
		var cam := Camera3D.new()
		w.add_child(cam)
		var n := 6
		var poses := [["Idle_Loop", 0.5], ["Sword_Idle", 0.4], ["Sword_Regular_A", 0.24], ["Bow_Aim_Neutral", 0.5],
			["Spell_Simple_Shoot", 0.2], ["Jog_Fwd_Loop", 0.2]]
		var weapons := ["sword", "sword", "greatsword", "bow", "staff", "dagger"]
		var stowed := mode.begins_with("stowed")
		var duals := [false, true, false, false, false, true]
		for i in n:
			var a = load("res://scripts/world/avatar.gd").new()
			w.add_child(a)
			var look: Dictionary = gd.sanitize_look(gd.LOOK_PRESETS[i % 5])
			look["body"] = "m" if i % 2 == 1 else "f"
			look.hair_style = i
			look.outfit = i % 4
			if stowed:
				a.armed = false
			a.build(look, weapons[i] if mode == "poses" else (weapons[i] if mode != "faces" else ""), stowed and duals[i])
			var p: Array = poses[i] if mode == "poses" else ["Idle_Loop", 0.6 + i * 0.3]
			a.play_action(p[0], [Vector2(0, p[1]), Vector2(100, p[1])], false, 0.0, 0.1, true)
			if mode == "faces":
				a.position = Vector3((i - 2.5) * 0.62, 0, 0)
				a.rotation.y = PI + (0.35 if i % 2 else -0.3)
			else:
				a.position = Vector3((i - 2.5) * 1.25, 0, 0)
				a.rotation.y = (0.4 if mode == "back" else (0.75 if mode == "stowed" else PI - 0.45))
			_avatars.append(a)
		if mode == "faces":
			cam.fov = 20
			cam.position = Vector3(0, 1.62, 5.0)
			cam.look_at(Vector3(0, 1.58, 0))
		else:
			cam.fov = 34
			cam.position = Vector3(0, 1.15, 9.5)
			cam.look_at(Vector3(0, 0.95, 0))
		cam.current = true
	if _f == 40:
		var args := OS.get_cmdline_user_args()
		root.get_viewport().get_texture().get_image().save_png(args[0])
		quit()
	return false
