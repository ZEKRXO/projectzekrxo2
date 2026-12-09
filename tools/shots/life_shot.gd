extends SceneTree
## Shots of the running game with the HUD: hosts a Shard, then for each view
## puts the player somewhere, turns the camera and saves a frame. Used for the
## townsfolk, the minimap and the floor map.
##   gview.sh . res://tools/shots/life_shot.gd -- <out_dir> <name:x,z:yaw:pitch[:opts]> ...
## yaw/pitch are the camera's (radians). opts, comma separated: "map" opens
## the floor map (M), "bag" the bag, "shop" the Provisioner's window,
## "hollow" reads x,z inside the boss dungeon, "loot" drops a few things
## around the player, "kit" fills the bag with a mix of finds, "calm" stills
## every monster (no fight in the shot), "clean" hides the help panel and
## any banner, "gfx" opens the Lens on its Settings page, "fps" shows the
## F3 frame counter, "wear=<id>+<id>" dresses the player in those cosmetics,
## "ward" opens the Lens on the Wardrobe page. PRESET=<Low|Medium|High|Ultra>
## picks the graphics preset (default High: the software renderer would
## otherwise start on Low).

var _f := 0
var _started := false
var _w
var _p
var _views: Array = []
var _i := 0
var _wait := 0
var _out := ""


func _process(_d: float) -> bool:
	_f += 1
	if OS.has_environment("SHOT_DEBUG") and _f % 2 == 0:
		print("[shot] frame %d t=%d proc=%.1fms phys=%.1fms objects=%d prims=%d draws=%d" % [_f, Time.get_ticks_msec(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	var args := OS.get_cmdline_user_args()
	if not _started:
		_started = true
		_out = args[0]
		for k in range(1, args.size()):
			_views.append(args[k])
		var profile := root.get_node("Profile")
		profile.path = "user://profile_life_shot.json"
		profile.character = {}
		profile.fallen = []
		profile.trait_id = "jack"
		profile.create_character("Aria", root.get_node("GameData").LOOK_PRESETS[1], "sword")
		root.get_node("Net").host(24694)
		var gfx := root.get_node("Gfx")
		gfx.use_preset(OS.get_environment("PRESET") if OS.has_environment("PRESET") else "High")
		return false
	_w = current_scene
	if _w == null or not _w.has_method("players") or _w.players().is_empty():
		return false
	if _p == null:
		_p = _w.players()[0]
		_f = 0
	if _f < 30:
		return false
	if _i >= _views.size():
		return true
	var parts := String(_views[_i]).split(":")
	if _wait == 0:
		var xz := parts[1].split(",")
		var x := float(xz[0])
		var z := float(xz[1])
		var opts: PackedStringArray = parts[4].split(",") if parts.size() > 4 else PackedStringArray()
		var dg = load("res://scripts/world/dungeon.gd")
		if "hollow" in opts:
			_p.global_position = dg.ORIGIN + Vector3(x, 0.3, z)
		else:
			_p.global_position = Vector3(x, Terrain.height_at(x, z) + 0.2, z)
		_p.net_pos = _p.global_position
		_p.velocity = Vector3.ZERO
		_p._cam_yaw = float(parts[2])
		_p._cam_pitch = float(parts[3])
		_p.facing = _p._cam_yaw
		if _p.cam_rig:
			_p.cam_rig.global_position = _p.global_position + Vector3(0, 1.55, 0)
		for m in _w.mobs():
			m.process_mode = Node.PROCESS_MODE_DISABLED if "calm" in opts else Node.PROCESS_MODE_INHERIT
		_w.hud.help_visible = not "clean" in opts
		if "clean" in opts:
			_w.hud._banner_t = 0.0
		# wear=<id>+<id>: the player wears these cosmetics (owned for the shot)
		for o in opts:
			if o.begins_with("wear="):
				var worn := {}
				for id in o.substr(5).split("+"):
					var slot: String = root.get_node("GameData").cosmetic_slot(id)
					if slot != "":
						worn[slot] = id
						if not id in _p.owned_cosmetics:
							_p.owned_cosmetics.append(id)
						var prof := root.get_node("Profile")
						if not id in prof.wardrobe.owned:
							prof.wardrobe.owned.append(id)
				_p.cosmetics = worn
				root.get_node("Profile").wardrobe.worn = worn
		var want_map := "map" in opts
		if _w.hud.map.visible != want_map:
			_w.hud.map.toggle()
		if "kit" in opts and _p.count_of("wolf_pelt") == 0:
			for it in [{"id": "wolf_pelt", "n": 3}, {"id": "boar_tusk", "n": 5}, {"id": "slime_gel", "n": 12},
					{"id": "bow", "n": 1, "r": 2}, {"id": "greatsword", "n": 1, "r": 4}, {"id": "dagger", "n": 1, "r": 1},
					{"id": "spore_cap", "n": 2}, {"id": "elixir", "n": 1}, {"id": "hollow_crystal", "n": 2}]:
				_p.add_item(it)
			_p.aur = 1240
			_p.push_inv()
			for e in _p.inv:
				if not e.is_empty() and e.id == "greatsword":
					_p.hotbar[6] = {"t": "item", "u": int(e.u)}
			_p.art_charge = [1.2, 0.6, 3.0, 0.0]
		if "loot" in opts:
			var f: Vector3 = _p.forward()
			var side := f.cross(Vector3.UP)
			_w.spawn_loot(_p.global_position + f * 4.0 - side * 2.0, [{"id": "boar_tusk", "n": 2}], 6, 0)
			_w.spawn_loot(_p.global_position + f * 5.5 + side * 1.5, [{"id": "sword", "n": 1, "r": 3}], 0, 0)
			_w.spawn_loot(_p.global_position + f * 8.0, [{"id": "bow", "n": 1, "r": 4}], 40, 0)
		var lens = _w.hud.lens
		if "gfx" in opts or "ward" in opts:
			lens.selected = lens.ITEMS.find("Settings" if "gfx" in opts else "Wardrobe")
			if not lens.visible:
				lens.toggle()
		elif lens.visible:
			lens.toggle()
		var gfx := root.get_node("Gfx")
		gfx.s.show_fps = "fps" in opts
		gfx.apply(false)
		var bag = _w.hud.bag
		if "bag" in opts or "shop" in opts:
			bag.open("shop" in opts)
			bag._mouse = Vector2(bag.size.x * 0.5 + 170, bag.size.y - 128 - 440 + 120)
		elif bag.is_open:
			bag.close()
	_wait += 1
	if "clean" in parts[parts.size() - 1]:
		_w.hud._banner_t = 0.0
	var settle := int(OS.get_environment("SHOT_WAIT")) if OS.has_environment("SHOT_WAIT") else 50
	if _wait >= settle:
		var out := "%s/%s.png" % [_out, parts[0]]
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		_wait = 0
		_i += 1
	return false
