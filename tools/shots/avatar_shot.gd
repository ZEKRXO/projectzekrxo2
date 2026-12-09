extends SceneTree
## Avatar line-up: every look preset on alternating bodies, each frozen in a
## clip frame and wearing a different set of cosmetics, under the game's sky.
## usage: -- <out.png> <mode: lineup | faces | poses | back | stowed | stowed_front | plain | ready>
## "stowed" shows each weapon kind put away on the back, at ease; "plain"
## shows the clothes everyone wears, with no cosmetics.
var _f := 0
var _avatars: Array = []

const SETS := [
	{},
	{"outer": "coat_midnight"},
	{"outer": "cloak_moss", "shoulders": "mantle_wolf"},
	{"chest": "breastplate_steel", "shoulders": "pauldron_steel", "head": "circlet_silver"},
	{"chest": "tabard_hearth", "neck": "scarf_red", "head": "headband_black"},
	{"waist": "sash_gold", "shoulders": "mantle_hunter", "head": "circlet_warden"},
]


func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		var args := OS.get_cmdline_user_args()
		var mode: String = args[1] if args.size() > 1 else "lineup"
		var gd = root.get_node("GameData")
		var w := Node3D.new()
		root.add_child(w)
		# The game's own sky, sun and tonemapping, so bodies look as in play.
		var wb = load("res://scripts/world/world_builder.gd")
		wb.level = w
		wb._environment()
		for c in w.get_children():
			if c is DirectionalLight3D:
				c.rotation_degrees = Vector3(-34, 32, 0)   # from behind the camera, to its right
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
			look.cosmetics = {} if mode.ends_with("plain") else SETS[i]    # "plain", "stowed_plain": base outfit only
			if stowed:
				a.armed = false
			a.build(look, weapons[i] if mode == "poses" else (weapons[i] if mode != "faces" else ""), stowed and duals[i])
			var p: Array = poses[i] if mode == "poses" else ["Idle_Loop", 0.6 + i * 0.3]
			if mode != "ready":    # "ready": weapon in hand, the stance's own idle
				a.play_action(p[0], [Vector2(0, p[1]), Vector2(100, p[1])], false, 0.0, 0.1, true)
			if mode == "faces":
				a.position = Vector3((i - 2.5) * 0.62, 0, 0)
				a.rotation.y = PI + (0.35 if i % 2 else -0.3)
			else:
				a.position = Vector3((i - 2.5) * 1.25, 0, 0)
				a.rotation.y = (0.4 if mode == "back" else (0.75 if mode == "stowed" else PI - 0.45))
			_avatars.append(a)
		var focus := OS.get_environment("FOCUS")   # close-up of avatars FOCUS (e.g. "0" or "3")
		if focus != "":
			var at: Vector3 = _avatars[int(focus)].position
			cam.fov = 22
			cam.position = at + Vector3(0.0, 1.1, 4.4)
			cam.look_at(at + Vector3(0, 0.95, 0))
		elif mode == "faces":
			cam.fov = 20
			cam.position = Vector3(0, 1.62, 5.0)
			cam.look_at(Vector3(0, 1.58, 0))
		else:
			cam.fov = 30
			cam.position = Vector3(0, 1.1, 8.0)
			cam.look_at(Vector3(0, 0.92, 0))
		cam.current = true
	if _f == 40:
		var args := OS.get_cmdline_user_args()
		root.get_viewport().get_texture().get_image().save_png(args[0])
		quit()
	return false
