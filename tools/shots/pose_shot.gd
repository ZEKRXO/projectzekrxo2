extends SceneTree
# usage: -- mode [weapon]   modes: stances | clips | windup | run | general
var _f := 0
var _hs: Array = []
var _mode := ""
var _weapon := "sword"
func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		var args := OS.get_cmdline_user_args()
		_mode = args[0]
		if args.size() > 1: _weapon = args[1]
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
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new(); pm.size = Vector2(40, 10)
		ground.mesh = pm
		var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.45, 0.55, 0.4)
		ground.material_override = gm
		w.add_child(ground)
		var cam := Camera3D.new()
		w.add_child(cam)
		var items: Array = []   # [clip, ct, label] or [speed, phase] etc
		if _mode == "clips" or _mode == "windup":
			for k in ["l0", "l1", "l2", "l3", "l4", "sp", "a0", "a1", "a2", "a3"]:
				var c = Anim.get_clip(_weapon + "_" + k)
				var m: float = c.marks[0] if c.marks.size() > 0 else c.len * 0.5
				var t := m
				if _mode == "windup":
					t = 0.0
					for tr in c.tracks.values():
						for key in tr:
							if float(key[0]) < m - 0.001 and float(key[0]) > t: t = float(key[0])
				items.append([_weapon + "_" + k, t])
		elif _mode == "strip":
			var c = Anim.get_clip(_weapon)
			for j in 8:
				items.append([_weapon, c.len * j / 7.0])
		elif _mode == "general":
			for k in [["stagger", 0.07], ["dodge", 0.07], ["dodge", 0.15], ["dodge", 0.23], ["backstep", 0.08], ["death", 1.0], ["parry_1h", 0.05], ["parry_2h", 0.05], ["parry_bow", 0.05], ["mob_slam", 0.35]]:
				items.append(k)
		elif _mode == "stances":
			for st in ["sword", "greatsword", "bow", "dagger"]:
				items.append(["idle:" + st, 0.0])
				items.append(["guard:" + st, 0.0])
			items.append(["charge:sword", 0.0]); items.append(["charge:bow", 0.0])
		elif _mode == "run":
			for sp in [0.5, 1.0, 1.33]:
				for ph in [0.0, 0.25]:
					items.append(["run", sp, ph])
			items.append(["air", 0.0]); items.append(["run_gs", 1.0, 0.1]); items.append(["run_bow", 1.0, 0.1]); items.append(["run_dual", 1.0, 0.6])
		var n := items.size()
		for i in n:
			var h = load("res://scripts/world/humanoid.gd").new()
			w.add_child(h)
			var look = gd.sanitize_look(gd.LOOK_PRESETS[i % 5])
			look.outfit = i % 3
			var it: Array = items[i]
			var wk := _weapon
			var dual := false
			if str(it[0]).contains(":"): wk = str(it[0]).split(":")[1]
			if it[0] == "run_gs": wk = "greatsword"
			if it[0] == "run_bow": wk = "bow"
			if it[0] == "run_dual": dual = true
			if str(it[0]).begins_with("parry_2h"): wk = "greatsword"
			if str(it[0]).begins_with("parry_bow"): wk = "bow"
			if _mode == "strip":
				wk = _weapon.split("_")[0]
				if wk == "mob": wk = "husk"
				look = gd.sanitize_look(gd.LOOK_PRESETS[0])
				look.outfit = 1
			h.build(look, wk, dual)
			h.position = Vector3((i - (n - 1) * 0.5) * 1.25, 0, 0)
			h.rotation.y = PI - 0.75 if _mode != "strip" else PI - 1.2
			var name := str(it[0])
			if name.begins_with("guard"): h.guard = true
			elif name.begins_with("charge"): h.charging = 1.0
			elif name.begins_with("run"):
				h.speed_ratio = it[1]
				h._speed = it[1]
				h._phase = it[2]
			elif name == "air": h.airborne = true
			elif not name.begins_with("idle"):
				var c = Anim.get_clip(name)
				h._clip = c
				h._clip_name = name
				h._hits = []
				h._act_len = c.len
				h._act_t = it[1]
				h._start_ct = 0.0
				h._lock_t = 99.0
				h._fx_i = 999
				h._hold_end = true
				h.time_scale = 0.0
			_hs.append(h)
		cam.fov = 30
		var wid := n * 1.25 + 0.4
		cam.position = Vector3(0, 1.25, wid / (2.0 * 0.69))
		cam.look_at(Vector3(0, 1.0, 0))
		cam.current = true
	if _f > 3 and _f < 40:
		for h in _hs:
			if h.speed_ratio > 0: 
				h._move = Vector3(0, 0, -1)
				h._speed = h.speed_ratio
	if _f == 40:
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/pose_%s_%s.png" % [_mode, _weapon])
		quit()
	return false
