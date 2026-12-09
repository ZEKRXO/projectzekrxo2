extends SceneTree
## Combat contact sheet: hosts a Shard, puts a player with a weapon next to a
## frozen mob, runs a scripted input sequence and grabs frames at a fixed step
## from a side camera, so a combo can be judged frame by frame.
##   gview.sh . res://tools/shots/combat_shot.gd -- <out.png> <weapon> <script> <frames> <step_s> [side|back|front] [mob kind] [mob distance]
## script: comma list of time:command, commands: light, special, art0..art3,
## dodge, draw (hold the bow), release, block, unblock, and m=<attack> to make
## the mob (facing the player) start one of its attacks.
##   e.g. "0:light,0.45:light,0.9:light"   (use --fixed-fps 60 for exact timing)

const CELL := Vector2i(480, 400)

var _f := 0
var _t := 0.0
var _started := false
var _ready := false
var _p
var _mob
var _cam: Camera3D
var _cmds: Array = []
var _frames := 12
var _step := 0.1
var _next_shot := 0.0
var _shots: Array[Image] = []
var _view := "side"
var _out := ""
var _mob_kind := ""
var _mob_dist := 2.4


func _process(delta: float) -> bool:
	_f += 1
	var args := OS.get_cmdline_user_args()
	if not _started:
		_started = true
		_out = args[0]
		var weapon := args[1]
		for part in args[2].split(","):
			if part.strip_edges() == "":
				continue
			_cmds.append([float(part.get_slice(":", 0)), part.get_slice(":", 1)])
		_frames = int(args[3])
		_step = float(args[4])
		_view = args[5] if args.size() > 5 else "side"
		_mob_kind = args[6] if args.size() > 6 else ""
		_mob_dist = float(args[7]) if args.size() > 7 else 2.4
		var profile := root.get_node("Profile")
		profile.path = "user://profile_combat_shot.json"
		profile.character = {}
		profile.fallen = []
		profile.trait_id = "jack"
		var gd := root.get_node("GameData")
		profile.create_character("Aria", gd.LOOK_PRESETS[1], weapon)
		root.get_node("Net").host(24693)
		return false
	var w = current_scene
	if w == null or not w.has_method("players") or w.players().is_empty():
		return false
	if not _ready:
		if _f < 40:
			return false
		_ready = true
		var sun = w.get_node_or_null("Level/Sun")
		if sun:
			sun.shadow_enabled = false
		# Grass is the slowest thing to render on a software GPU.
		var grass = w.get_node_or_null("Level/Grass")
		if grass:
			grass.visible = false
		_p = w.players()[0]
		for m in w.mobs():
			if (_mob_kind == "" and not m.is_boss) or m.kind == _mob_kind:
				_mob = m
				break
		var base := Vector3(30, 0, -60)
		var gy := _ground(w, base)
		base.y = gy
		_mob.global_position = base + Vector3(0, 0.1, -_mob_dist)
		_mob.spawn_pos = _mob.global_position
		_mob.facing = PI if _mob_kind != "" else 0.0
		_mob.rotation = Vector3.ZERO
		_mob.set_physics_process(false)
		_mob.hp = 99999.0
		_mob.max_hp = 99999.0
		_p.global_position = base + Vector3(0, 0.1, 0)
		_p.net_pos = _p.global_position
		_p.facing = 0.0
		_p._cam_yaw = 0.0
		_p.in_safe = false
		_cam = Camera3D.new()
		_cam.fov = 40
		w.add_child(_cam)
		var center := base + Vector3(0, 1.0, -1.0)
		match _view:
			"back":
				_cam.global_position = center + Vector3(1.8, 1.6, 6.0)
			"front":
				_cam.global_position = center + Vector3(-1.5, 1.2, -7.0)
			_:
				_cam.global_position = center + Vector3(7.5, 1.0, -0.5)
		_cam.look_at(center)
		_cam.current = true
		_t = -0.6     # settle first
		return false
	_t += delta
	# Keep the player's own camera from stealing the view.
	_cam.current = true
	for c in _cmds:
		if c[0] >= 0.0 and _t >= float(c[0]):
			_run(str(c[1]))
			c[0] = -1.0
	if _t >= 0.0 and _t >= _next_shot and _shots.size() < _frames:
		_next_shot += _step
		var img := root.get_viewport().get_texture().get_image()
		var sz := img.get_size()
		var cw := mini(sz.x, int(sz.y * float(CELL.x) / float(CELL.y)))
		img = img.get_region(Rect2i((sz.x - cw) / 2, 0, cw, sz.y))
		img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		_shots.append(img)
	if _shots.size() >= _frames:
		_save()
		return true
	return false


func _run(cmd: String) -> void:
	if cmd.begins_with("m="):
		_mob.set_physics_process(true)
		_mob.target = _p
		_mob._begin_attack(cmd.substr(2))
		return
	match cmd:
		"light":
			_p._queue("light")
		"special":
			_p._queue("special")
		"dodge":
			_p._queue("dodge")
		"draw":
			Input.action_press("attack")
			_p._bow_input(0.0, true)
		"release":
			Input.action_release("attack")
		"block":
			Input.action_press("block")
		"unblock":
			Input.action_release("block")
		_:
			if cmd.begins_with("art"):
				var i := int(cmd.substr(3))
				_p.art_charge[i] = float(_p.arts()[i].charge)
				_p._start_art(i)


func _ground(w: Node, at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 50, 0), at + Vector3(0, -50, 0), 1)
	var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if not hit.is_empty() else 0.0


func _save() -> void:
	var cols := mini(_frames, 6)
	var rows := int(ceil(float(_frames) / float(cols)))
	var sheet := Image.create(CELL.x * cols, CELL.y * rows, false, Image.FORMAT_RGBA8)
	for i in _shots.size():
		var img := _shots[i]
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i((i % cols) * CELL.x, (i / cols) * CELL.y))
	sheet.save_png(_out)
	print("saved ", _out)
