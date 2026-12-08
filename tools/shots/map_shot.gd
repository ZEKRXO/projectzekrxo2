extends SceneTree
## Map tour from a free camera (HUD hidden). Run under xvfb with the
## Compatibility renderer; sun shadows are turned off because llvmpipe
## over-brightens shadowed directional light.
##   xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 \
##     --resolution 1600x900 --script tools/shots/map_shot.gd
const VIEWS := [
	["map_01_town", Vector3(24, 15, 30), Vector3(0, 1, -2)],
	["map_02_market", Vector3(-4.5, 1.9, 4.0), Vector3(1.5, 1.4, 12.5)],
	["map_03_houses", Vector3(-12, 1.8, 6), Vector3(-26, 2.2, 12)],
	["map_04_gate", Vector3(-2.5, 2.1, -13), Vector3(-8.6, 2.4, -34)],
	["map_05_road", Vector3(-6, 2.2, -40), Vector3(10, 30, -400)],
	["map_06_wilds", Vector3(60, 2.4, -40), Vector3(190, 6, -70)],
	["map_07_edge", Vector3(150, 3.0, 40), Vector3(240, 8, 90)],
]
var _t0 := 0
var _started := false
var _i := -1
var _cam: Camera3D
var _next := 0

func _process(_d: float) -> bool:
	if not _started:
		_started = true
		var profile := root.get_node("Profile")
		profile.path = "user://profile_shot.json"
		profile.character = {}
		profile.fallen = []
		profile.trait_id = "twin_blades"
		profile.create_character("Kaito", root.get_node("GameData").LOOK_PRESETS[1], "sword")
		root.get_node("Net").host(24693)
		_t0 = Time.get_ticks_msec()
		return false
	var w = current_scene
	if w == null or not w.has_method("players"):
		return false
	var e := Time.get_ticks_msec() - _t0
	if _cam == null:
		if e < 1500:
			return false
		w.get_node("Level/Sun").shadow_enabled = false
		for c in w.find_children("*", "CanvasLayer", true, false):
			c.visible = false
		_cam = Camera3D.new()
		_cam.fov = 62.0
		_cam.far = 2500.0
		w.add_child(_cam)
		_cam.make_current()
		_next = e
	if e < _next:
		return false
	if _i >= 0:
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % VIEWS[_i][0])
		print("saved ", VIEWS[_i][0])
	_i += 1
	if _i >= VIEWS.size():
		quit()
		return false
	var v: Array = VIEWS[_i]
	_cam.global_position = v[1]
	_cam.look_at(v[2])
	_next = e + 1800
	return false
