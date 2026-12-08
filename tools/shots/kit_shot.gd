extends SceneTree
# usage: -- mode   (heads | bodies | weapons)
var _f := 0
var _mode := "heads"
func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		_mode = OS.get_cmdline_user_args()[0]
		var gd = root.get_node("GameData")
		var w := Node3D.new()
		root.add_child(w)
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.62, 0.7, 0.82)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.85, 0.88, 0.95)
		e.ambient_light_energy = 0.35
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		w.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, -30, 0)
		sun.light_energy = 1.1
		w.add_child(sun)
		var cam := Camera3D.new()
		w.add_child(cam)
		var n := 6
		for i in n:
			var h = load("res://scripts/world/humanoid.gd").new()
			w.add_child(h)
			var look = gd.sanitize_look(gd.LOOK_PRESETS[i % 5])
			look.hair_style = i
			look.outfit = i % 3
			if i == 4: look.hair_gradient = true
			var kinds = ["sword", "dagger", "greatsword", "sword", "husk", "warden"]
			h.build(look, kinds[i] if _mode == "weapons" else "sword", i == 3)
			if _mode == "heads":
				h.position = Vector3((i - 2.5) * 0.55, 0, 0)
				h.rotation.y = PI + (0.5 if i % 2 else -0.4)
			else:
				h.position = Vector3((i - 2.5) * 1.1, 0, 0)
				h.rotation.y = (0.5 if _mode == "back" else PI - 0.5)
		if _mode == "heads":
			cam.fov = 22
			cam.position = Vector3(0, 1.62, 4.6)
			cam.look_at(Vector3(0, 1.56, 0))
		else:
			cam.fov = 35
			cam.position = Vector3(0, 1.1, 8.5)
			cam.look_at(Vector3(0, 0.95, 0))
		cam.current = true
	if _f == 30:
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/kit_%s.png" % _mode)
		quit()
	return false
