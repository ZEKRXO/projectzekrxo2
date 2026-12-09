extends SceneTree
## Frame-cost probe. Hosts a Shard, stands the player somewhere, then measures
## the frame with parts of the game switched off one at a time, so the cost of
## each part shows up as the difference from the full frame.
##   godot [--headless] --path . -s res://tools/perf_probe.gd -- x,z,yaw,pitch [frames] [phases]
## phases (comma separated, default all): base, no_mobs, no_life, no_ambience,
## no_hud, no_grass, no_shadows, no_postfx, near, no_players, base

var _f := 0
var _started := false
var _w
var _p
var _phase := -1
var _phases: Array = ["base", "no_mobs", "no_life", "no_ambience", "no_hud", "no_grass",
	"no_shadows", "no_postfx", "near", "no_players", "base"]
var _frames := 120
var _settle := 30
var _n := 0
var _acc := {}
var _last_us := 0
var _spot := Vector4(0, 0, 0, -0.2)
var _saved := {}
var t_first := 0
var t_last := 0
var p_first := 0
var p_acc := 0


## Brackets the node work of a frame: one runs first, one last.
class Mark extends Node:
	var probe
	var first := true

	func _process(_d: float) -> void:
		if first:
			probe.t_first = Time.get_ticks_usec()
		else:
			probe.t_last = Time.get_ticks_usec()

	func _physics_process(_d: float) -> void:
		if first:
			probe.p_first = Time.get_ticks_usec()
		else:
			probe.p_acc += Time.get_ticks_usec() - probe.p_first


func _process(_d: float) -> bool:
	_f += 1
	var args := OS.get_cmdline_user_args()
	if not _started:
		_started = true
		if args.size() > 0:
			var s := String(args[0]).split(",")
			_spot = Vector4(float(s[0]), float(s[1]), float(s[2]), float(s[3]) if s.size() > 3 else -0.2)
		if args.size() > 1:
			_frames = int(args[1])
		if args.size() > 2 and args[2] != "all":
			_phases = Array(String(args[2]).split(","))
		if args.size() > 3:
			_settle = int(args[3])
		var profile := root.get_node("Profile")
		profile.path = "user://profile_perf_probe.json"
		profile.character = {}
		profile.fallen = []
		profile.trait_id = "jack"
		profile.create_character("Aria", root.get_node("GameData").LOOK_PRESETS[1], "sword")
		root.get_node("Net").host(24697)
		return false
	_w = current_scene
	if _w == null or not _w.has_method("players") or _w.players().is_empty():
		return false
	if _p == null:
		_p = _w.players()[0]
		_place()
		_f = 0
		var gfx := root.get_node_or_null("Gfx")
		if gfx and gfx.has_method("use_preset"):
			gfx.use_preset(OS.get_environment("PRESET") if OS.has_environment("PRESET") else "High")
		for k in 2:
			var mk := Mark.new()
			mk.probe = self
			mk.first = k == 0
			mk.process_priority = -1000000 if k == 0 else 1000000
			mk.process_physics_priority = -1000000 if k == 0 else 1000000
			root.add_child(mk)
		_census()
		if OS.has_environment("DRAW_CENSUS"):
			_draw_census()
		return false
	if _f < 60:
		return false
	var now := Time.get_ticks_usec()
	if _phase < 0:
		_next_phase()
		_last_us = now
		return false
	var dt := (now - _last_us) / 1000.0
	_last_us = now
	_n += 1
	if _n <= _settle:
		return false
	_sample(dt)
	if _n >= _settle + _frames:
		_report()
		if _phase + 1 >= _phases.size():
			print("[perf] done")
			return true
		_next_phase()
	return false


func _place() -> void:
	var x := _spot.x
	var z := _spot.y
	_p.global_position = Vector3(x, Terrain.height_at(x, z) + 0.2, z)
	_p.net_pos = _p.global_position
	_p.velocity = Vector3.ZERO
	_p._cam_yaw = _spot.z
	_p._cam_pitch = _spot.w
	_p.facing = _spot.z
	if _p.cam_rig:
		_p.cam_rig.global_position = _p.global_position + Vector3(0, 1.55, 0)


func _census() -> void:
	var counts := {}
	var stack: Array = [root]
	var total := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		total += 1
		var c := n.get_class()
		if n.get_script():
			var gn := (n.get_script() as Script).get_global_name()
			if gn != &"":
				c = String(gn)
		counts[c] = int(counts.get(c, 0)) + 1
		for ch in n.get_children():
			stack.append(ch)
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return counts[a] > counts[b])
	var line := "[perf] nodes %d :" % total
	for k in keys.slice(0, 40):
		line += " %s=%d" % [k, counts[k]]
	print(line)
	print("[perf] mobs %d players %d" % [_w.mobs().size(), _w.players().size()])


## Batched scenery the camera would draw from here (range and frustum),
## grouped by mesh, with the number of surfaces (draw calls) each costs.
func _draw_census() -> void:
	var cam := root.get_viewport().get_camera_3d()
	var cp := cam.global_position
	var groups := {}
	var total := 0
	var shadow_total := 0
	for gi in _find_all("GeometryInstance3D"):
		var mesh: Mesh = null
		var count := 1
		if gi is MultiMeshInstance3D:
			if gi.multimesh == null:
				continue
			mesh = gi.multimesh.mesh
			count = gi.multimesh.instance_count
		elif gi is MeshInstance3D:
			mesh = gi.mesh
		if mesh == null or not gi.is_visible_in_tree():
			continue
		var g := gi as GeometryInstance3D
		var aabb := g.get_aabb()
		var c := g.global_transform * aabb.get_center()
		var d := c.distance_to(cp)
		if g.visibility_range_end > 0.0 and d > g.visibility_range_end:
			continue
		if d < g.visibility_range_begin:
			continue
		var surf := mesh.get_surface_count()
		var kind := "MM" if g is MultiMeshInstance3D else "MI"
		var nm := mesh.resource_name if mesh.resource_name != "" else ("merged" if g.get_parent().name == "Batched" and kind == "MI" else str(mesh.get_rid().get_id() % 100000))
		var key := "%s %s|end%d|beg%d" % [kind, nm, int(g.visibility_range_end), int(g.visibility_range_begin)]
		if not groups.has(key):
			groups[key] = [0, 0, surf]
		groups[key][0] += 1
		groups[key][1] += count
		total += surf
		if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and d < 260.0:
			shadow_total += surf
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return groups[a][0] * groups[a][2] > groups[b][0] * groups[b][2])
	print("[draws] in range: %d surface draws, shadow casters < 260 m: %d" % [total, shadow_total])
	for k in keys.slice(0, 30):
		print("[draws]   %5d mmis x %d surf  (%6d inst)  %s" % [groups[k][0], groups[k][2], groups[k][1], k])


func _find_all(cls: String) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_class(cls) or (n.get_script() and (n.get_script() as Script).get_global_name() == StringName(cls)):
			out.append(n)
		for ch in n.get_children():
			stack.append(ch)
	return out


func _next_phase() -> void:
	_restore()
	_phase += 1
	_n = 0
	_acc = {"dt": 0.0, "dt_max": 0.0, "proc": 0.0, "phys": 0.0, "setup": 0.0, "rcpu": 0.0, "rgpu": 0.0,
		"draws": 0.0, "objs": 0.0, "prims": 0.0, "sh_draws": 0.0, "sh_objs": 0.0, "sh_prims": 0.0, "n": 0}
	var ph: String = _phases[_phase]
	var vp := root.get_viewport()
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	match ph:
		"no_mobs":
			for m in _w.mobs():
				_save(m, "process_mode", Node.PROCESS_MODE_DISABLED)
		"no_mob_phys":
			for m in _w.mobs():
				_save(m, "physics_process", false)
		"no_mob_slide":
			for m in _w.mobs():
				_save(m, "slide_off", true)
		"no_mob_proc":
			for m in _w.mobs():
				_save(m, "process", false)
				if m.model:
					_save(m.model, "process_mode", Node.PROCESS_MODE_DISABLED)
		"no_mob_sync":
			for m in _w.mobs():
				var sy = m.get_node_or_null("Sync")
				if sy:
					_save(sy, "process_mode", Node.PROCESS_MODE_DISABLED)
		"no_life":
			for n in _find_all("FloorLife"):
				_save(n, "process_mode", Node.PROCESS_MODE_DISABLED)
				_save(n, "visible", false)
		"no_ambience":
			for n in _find_all("Ambience"):
				_save(n, "process_mode", Node.PROCESS_MODE_DISABLED)
				_save(n, "visible", false)
		"no_hud":
			if _w.hud:
				_save(_w.hud, "process_mode", Node.PROCESS_MODE_DISABLED)
				_save(_w.hud, "visible", false)
		"no_grass":
			for n in _find_all("GrassField"):
				_save(n, "visible", false)
		"no_shadows":
			for n in _find_all("DirectionalLight3D"):
				_save(n, "shadow_enabled", false)
			for n in _find_all("OmniLight3D"):
				_save(n, "shadow_enabled", false)
		"no_postfx":
			for n in _find_all("WorldEnvironment"):
				var env: Environment = n.environment
				for prop in ["ssao_enabled", "ssil_enabled", "glow_enabled", "volumetric_fog_enabled", "sdfgi_enabled", "ssr_enabled"]:
					_save(env, prop, false)
			_save(vp, "msaa_3d", Viewport.MSAA_DISABLED)
			_save(vp, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)
		"near":
			var cam := vp.get_camera_3d()
			if cam:
				_save(cam, "far", 300.0)
		"no_players":
			for p in _w.players():
				_save(p, "process_mode", Node.PROCESS_MODE_DISABLED)
	print("[perf] phase %s" % ph)


func _save(obj: Object, prop: String, val) -> void:
	if prop == "physics_process":
		_saved[[obj, prop]] = obj.is_physics_processing()
		obj.set_physics_process(val)
		return
	if prop == "process":
		_saved[[obj, prop]] = obj.is_processing()
		obj.set_process(val)
		return
	_saved[[obj, prop]] = obj.get(prop)
	obj.set(prop, val)


func _restore() -> void:
	for k in _saved:
		if is_instance_valid(k[0]):
			if k[1] == "physics_process":
				k[0].set_physics_process(_saved[k])
			elif k[1] == "process":
				k[0].set_process(_saved[k])
			else:
				k[0].set(k[1], _saved[k])
	_saved.clear()


func _sample(dt: float) -> void:
	var vp := root.get_viewport().get_viewport_rid()
	_acc.n += 1
	_acc.dt += dt
	_acc.dt_max = maxf(_acc.dt_max, dt)
	_acc.proc += (t_last - t_first) / 1000.0
	_acc.phys += p_acc / 1000.0
	p_acc = 0
	_acc.setup += RenderingServer.get_frame_setup_time_cpu()
	_acc.rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_acc.rgpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var sh := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	_acc.draws += RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_acc.objs += RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	_acc.prims += RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	_acc.sh_draws += RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_acc.sh_objs += RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)
	_acc.sh_prims += RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)


func _report() -> void:
	var n := maxf(1.0, float(_acc.n))
	print("[perf] %-11s frame %6.1f ms (max %6.1f)  proc %5.1f  phys %5.1f  rs_setup %5.1f  r_cpu %5.1f  r_gpu %6.1f | draws %5d objs %5d prims %6.2fM | shadow draws %5d objs %5d prims %6.2fM" % [
		_phases[_phase], _acc.dt / n, _acc.dt_max, _acc.proc / n, _acc.phys / n, _acc.setup / n, _acc.rcpu / n, _acc.rgpu / n,
		int(_acc.draws / n), int(_acc.objs / n), _acc.prims / n / 1e6, int(_acc.sh_draws / n), int(_acc.sh_objs / n), _acc.sh_prims / n / 1e6])
