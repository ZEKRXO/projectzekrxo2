extends SceneTree
## Scripted screenshot tour (compat renderer under xvfb; sun shadows off because
## llvmpipe over-brightens shadowed directional light).
var _started := false
var _t0 := 0
var _step := 0
var _p
var _husk
var _flashed := false

func _snap(n: String) -> void:
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % n)
	print("saved ", n)

func _process(_d: float) -> bool:
	var e := Time.get_ticks_msec() - _t0
	if not _started:
		_started = true
		var profile := root.get_node("Profile")
		profile.path = "user://profile_shot.json"
		profile.character = {}
		profile.fallen = []
		profile.trait_id = "twin_blades"
		profile.create_character("Kaito", root.get_node("GameData").LOOK_PRESETS[1], "sword")
		root.get_node("Net").host(24692)
		_t0 = Time.get_ticks_msec()
		return false
	var w = current_scene
	if w == null or not w.has_method("players"):
		return false
	if _step == 0 and e > 1500:
		w.get_node("Level/Sun").shadow_enabled = false
		_p = w.players()[0]
		_p.global_position = Vector3(3, 0.1, 6)
		_p.facing = 0.3
		_p._cam_yaw = 0.25
		_p._cam_pitch = -0.18
		_step = 1
	elif _step == 1 and e > 4500:
		_snap("01_town")
		# Wilds: next to a husk
		for m in w.mobs():
			if m.kind == "husk":
				_husk = m
				break
		_husk.global_position = Vector3(-14, 0.1, -40)
		_husk.spawn_pos = _husk.global_position
		_husk.facing = PI
		_p.global_position = _husk.global_position + Vector3(0.4, 0, 2.0)
		_p.net_pos = _p.global_position
		_p.facing = 0.0
		_p._cam_yaw = -0.5
		_p._cam_pitch = -0.2
		_p.lock_target = _husk
		_step = 2
	elif _step == 2 and e > 6500:
		_p._start_attack("l0")
		_step = 3
	elif _step == 3 and _husk.hp < _husk.max_hp and e > 6700:
		_snap("02_slash")
		_step = 4
	elif _step == 4 and e > 7000:
		_p.art_charge = [0.6, 0.7, 0.4, 2.5]
		_p.charging_slot = 1
		_step = 5
	elif _step == 5 and e > 7600:
		_snap("03_charging")
		_p.charging_slot = -1
		_p.lock_target = null
		w.hud.lens.toggle()
		_step = 6
	elif _step == 6 and e > 8400:
		_snap("04_lens")
		w.hud.lens.selected = 1
		_step = 7
	elif _step == 7 and e > 8900:
		_snap("05_lens_equipment")
		w.hud.lens.toggle()
		# Boss arena
		_p.global_position = Vector3(3, 0.1, -105)
		_p.net_pos = _p.global_position
		_p.facing = 0.0
		_p._cam_yaw = 0.0
		_p._cam_pitch = -0.12
		_p.in_safe = false
		_step = 8
	elif _step == 8 and e > 11000 and not _flashed:
		_flashed = true
		for m in w.mobs():
			if m.is_boss:
				m.rpc_windup("flurry", 1.2, true)
	elif _step == 8 and e > 12500:
		_snap("06_boss")
		# Die to the boss
		var boss
		for m in w.mobs():
			if m.is_boss: boss = m
		while not _p.dead:
			w._apply_hit(boss, _p, boss.def.attacks["cleave"])
		_step = 9
	elif _step == 9 and e > 13300:
		_snap("07_dying")
		_step = 10
	elif _step == 10 and w.hud.death._form.visible:
		_snap("08_fallen")
		var d = w.hud.death
		print("form vis=", d._form.visible, " pos=", d._form.position, " size=", d._form.size, " death size=", d.size, " t=", d._t, " dying=", d._dying, " visible_in_tree=", d._form.is_visible_in_tree())
		quit()
	return false
