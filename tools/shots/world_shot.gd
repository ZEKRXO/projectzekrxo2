extends SceneTree
## Views of Floor 1 without players or monsters (the world only).
##   gview.sh . res://tools/shots/world_shot.gd -- <out_dir> <name:px,py,pz:lx,ly,lz[:fov[:k=v;...]]> ...
## Heights are added to the ground under the point when prefixed with "~"
## (e.g. "~6" = 6 m above the ground there). The optional last field
## overrides Environment properties (or the sun's, as "sun.<prop>") for that
## view only, separated by ";", e.g. "tonemap_white=6;sun.light_energy=1.3".

var _views: Array = []
var _cam: Camera3D
var _f := 0
var _i := 0
var _wait := 0
var _we: WorldEnvironment
var _env0: Environment
var _sun: DirectionalLight3D
var _sun0 := {}


func _initialize() -> void:
	var root3 := Node3D.new()
	root.add_child(root3)
	var wb = load("res://scripts/world/world_builder.gd")
	wb.build(root3)
	_cam = Camera3D.new()
	_cam.far = 5000.0
	root3.add_child(_cam)
	_cam.current = true
	_we = _find(root3, "WorldEnvironment") as WorldEnvironment
	_sun = _find(root3, "DirectionalLight3D") as DirectionalLight3D
	if _we:
		_env0 = _we.environment.duplicate()
	var args := OS.get_cmdline_user_args()
	for k in range(1, args.size()):
		_views.append(args[k])


func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _overrides(spec: String) -> void:
	if _we:
		_we.environment = _env0.duplicate()
	for k in _sun0:
		_sun.set(k, _sun0[k])
	if spec.is_empty():
		return
	for kv in spec.split(";"):
		var pair := kv.split("=")
		if pair.size() != 2:
			continue
		var v = str_to_var(pair[1])
		if pair[0].begins_with("sun.") and _sun:
			var prop := pair[0].substr(4)
			if not _sun0.has(prop):
				_sun0[prop] = _sun.get(prop)
			_sun.set(prop, v)
		elif _we:
			_we.environment.set(pair[0], v)


func _num(s: String, x: float, z: float) -> float:
	if s.begins_with("~"):
		return Terrain.height_at(x, z) + float(s.substr(1))
	return float(s)


func _process(_d: float) -> bool:
	_f += 1
	if _f < 4:
		return false
	if _i >= _views.size():
		return true
	var parts := String(_views[_i]).split(":")
	if _wait == 0:
		var p := parts[1].split(",")
		var l := parts[2].split(",")
		var px := float(p[0])
		var pz := float(p[2])
		var lx := float(l[0])
		var lz := float(l[2])
		_cam.position = Vector3(px, _num(p[1], px, pz), pz)
		_cam.fov = float(parts[3]) if parts.size() > 3 else 60.0
		_cam.look_at(Vector3(lx, _num(l[1], lx, lz), lz))
		_overrides(parts[4] if parts.size() > 4 else "")
		var grass := root.find_child("Grass", true, false)
		if grass and grass.has_method("fill_now"):
			grass.fill_now(_cam.global_position)
	_wait += 1
	if _wait >= 6:
		var out := "%s/%s.png" % [OS.get_cmdline_user_args()[0], parts[0]]
		root.get_viewport().get_texture().get_image().save_png(out)
		print("saved ", out)
		_wait = 0
		_i += 1
	return false
