extends SceneTree
## Shots of the running game with the HUD: hosts a Shard, then for each view
## puts the player somewhere, turns the camera and saves a frame. Used for the
## townsfolk, the minimap and the floor map.
##   gview.sh . res://tools/shots/life_shot.gd -- <out_dir> <name:x,z:yaw:pitch[:map]> ...
## yaw/pitch are the camera's (radians); "map" opens the floor map (M).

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
		_p.global_position = Vector3(x, Terrain.height_at(x, z) + 0.2, z)
		_p.net_pos = _p.global_position
		_p.velocity = Vector3.ZERO
		_p._cam_yaw = float(parts[2])
		_p._cam_pitch = float(parts[3])
		_p.facing = _p._cam_yaw
		var want_map := parts.size() > 4 and parts[4] == "map"
		if _w.hud.map.visible != want_map:
			_w.hud.map.toggle()
	_wait += 1
	if _wait >= 50:
		var out := "%s/%s.png" % [_out, parts[0]]
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		_wait = 0
		_i += 1
	return false
