extends SceneTree
## Kit line-up on a plain backdrop: houses (every type) and nature parts.
##   gview.sh . res://tools/shots/kit_shot.gd -- <out.png> houses|trees|<part,part,...> [yaw] [pitch]

var _f := 0


func _process(_d: float) -> bool:
	_f += 1
	var args := OS.get_cmdline_user_args()
	if _f == 3:
		var what := args[1]
		var yaw := float(args[2]) if args.size() > 2 else 30.0
		var pitch := float(args[3]) if args.size() > 3 else -18.0
		var env := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_COLOR
		e.background_color = Color(0.62, 0.74, 0.88)
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.8, 0.85, 0.95)
		e.ambient_light_energy = 0.45
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.environment = e
		root.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-46, -35, 0)
		sun.light_energy = 1.1
		sun.shadow_enabled = true
		root.add_child(sun)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(200, 200)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.45, 0.6, 0.36)
		ground.material_override = gm
		root.add_child(ground)
		var items: Array = []
		if what == "houses":
			var roofs := ["red", "slate", "moss", "umber", "plum", "red"]
			var walls := ["cream", "rose", "sky", "honey", "cream", "sky"]
			var i := 0
			for t in Houses.TYPES:
				var mi := MeshInstance3D.new()
				mi.mesh = Houses.get_mesh(t, roofs[i], walls[i])
				items.append([mi, Houses.footprint(t).x + 3.0])
				i += 1
		else:
			var names: Array = ["CommonTree_1", "CommonTree_3", "Pine_2", "Birch_1", "CherryBlossom_1", "TwistedTree_1", "GiantPine_1",
				"Bush_Common_Flowers", "Bush_Large", "Rock_Big_1", "Rock_Medium_2", "Fern_1", "Flower_3_Group", "Grass_Wheat"] \
				if what == "trees" else Array(what.split(","))
			for n in names:
				var mi := MeshInstance3D.new()
				mi.mesh = Kit.mesh(n)
				items.append([mi, maxf(mi.mesh.get_aabb().size.x, 1.0) + 1.0])
		var x := 0.0
		var tall := 0.0
		for it in items:
			var mi: MeshInstance3D = it[0]
			x += float(it[1]) * 0.5
			mi.position = Vector3(x, 0, 0)
			x += float(it[1]) * 0.5
			root.add_child(mi)
			tall = maxf(tall, mi.mesh.get_aabb().end.y)
		var cam := Camera3D.new()
		cam.fov = 35
		root.add_child(cam)
		var mid := Vector3(x * 0.5, tall * 0.4, 0)
		var dist := maxf(x * 0.9, tall * 2.5) + 4.0
		var dir := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0)) * Vector3(0, 0, 1)
		cam.position = mid + dir * dist
		cam.look_at(mid)
		cam.current = true
	if _f == 14:
		root.get_viewport().get_texture().get_image().save_png(args[0])
		print("saved ", args[0])
		return true
	return false
