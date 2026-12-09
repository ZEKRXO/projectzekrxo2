class_name FloorLife
extends Node3D
## Everyday life on Floor 1, for looks only (each client runs its own copy
## from the same seed; nothing here is networked or can be fought):
## merchants behind the market stalls, guards at the gates, townsfolk
## strolling the streets and chatting on the plaza, farmers in the fields,
## villagers on the village roads, cows, horses and donkeys at pasture, and
## deer and foxes in the wilds that bolt when someone comes close.
## Anyone far from the camera is hidden and stops animating.

const VIEW := 90.0
const FLEE_DIST := 13.0

var world: Node
var _folk: Array = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 4242
	_market_and_guards()
	_town_walkers()
	_chatters()
	_villages()
	_animals()


# ------------------------------------------------------------ people

## dress: -1 a few random cosmetics over the clothes everyone wears, 1 a
## worker (at most a headband or scarf), 2 a town guard (tabard and pauldron).
func _person(pos: Vector2, facing: float, dress := -1, weapon := "") -> Avatar:
	var av := Avatar.new()
	add_child(av)
	var look := GameData.random_look(_rng)
	match dress:
		2:
			look.cosmetics = {"chest": "tabard_hearth", "shoulders": "pauldron_steel"}
		1:
			var pick := _rng.randi() % 4
			look.cosmetics = {"head": "headband_red"} if pick == 0 else ({"neck": "scarf_sky"} if pick == 1 else {})
		_:
			look.cosmetics = GameData.random_worn(_rng, 0.4)
	av.build(look, weapon)
	av.position = Vector3(pos.x, Terrain.at(pos), pos.y)
	av.rotation.y = facing
	return av


func _stander(pos: Vector2, facing: float, clip: String, dress := -1, weapon := "") -> void:
	var av := _person(pos, facing, dress, weapon)
	_folk.append({"node": av, "type": "stand", "clip": clip, "started": false})


## The Provisioner's name over their stall, so players can find the shop.
func _shop_sign(at: Vector2) -> void:
	var l := Label3D.new()
	l.text = "Provisioner\nDraughts  ·  Weapons  ·  Buys your finds"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font = GameData.font_bold
	l.font_size = 44
	l.pixel_size = 0.005
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.06, 0.1, 0.85)
	l.modulate = GameData.UI_GOLD
	l.position = Vector3(at.x, Terrain.at(at) + 3.1, at.y)
	l.visibility_range_end = 40.0
	add_child(l)


func _walker(route: Array, loop: bool, speed := 1.3, carry := false) -> void:
	var start := _rng.randi() % route.size()
	var av := _person(route[start], 0.0)
	_folk.append({"node": av, "type": "walk", "route": route, "seg": (start + 1) % route.size(), "loop": loop, "dir": 1,
		"speed": speed * _rng.randf_range(0.9, 1.1), "wait": _rng.randf_range(0.0, 2.0), "carry": carry, "idle": false})


static func _face(d: Vector2) -> float:
	return atan2(-d.x, -d.y)


func _market_and_guards() -> void:
	var clips := ["Counter_Idle_Loop", "Idle_Talking_Loop", "Counter_Idle_Loop", "Idle_LookAround_Loop", "Counter_Idle_Loop"]
	var k := 0
	for i in 8:
		if i % 3 == 2:
			continue
		var a := PI * 0.125 + i * PI * 0.25
		var dir := Vector2(cos(a), sin(a))
		_stander(Layout.TOWN + dir * 12.4, _face(-dir), clips[k % clips.size()])
		if i == 0:
			_shop_sign(Layout.shop_pos())
		k += 1
	# Gate guards, facing out down the road.
	for g in 4:
		var a := g * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		var lat := Vector2(-dir.y, dir.x)
		for sd in ([-1.0, 1.0] if g % 2 == 1 else [1.0]):
			_stander(Layout.TOWN + dir * (Layout.TOWN_WALL - 3.4) + lat * (Settlements.GATE_HALF - 1.0) * float(sd), _face(dir),
				"Idle_Loop", 2, "sword")
	# The Keep's gate wardens.
	for ga: float in [atan2(-86.0 - Layout.CASTLE.y, -226.0 - Layout.CASTLE.x), atan2(-140.0 - Layout.CASTLE.y, -290.0 - Layout.CASTLE.x)]:
		var dir := Vector2(cos(ga), sin(ga))
		var lat := Vector2(-dir.y, dir.x)
		for sd: float in [-1.0, 1.0]:
			_stander(Layout.CASTLE + dir * (Layout.CASTLE_R + 2.6) + lat * 3.0 * sd, _face(dir), "Idle_Loop", 2, "sword")
	var yard: Array = []
	for s2 in 12:
		var a := TAU * s2 / 12.0
		yard.append(Layout.CASTLE + Vector2(cos(a), sin(a)) * 24.0)
	_walker(yard, true, 1.1)


func _town_walkers() -> void:
	# Round the ring street, both ways.
	for w in 4:
		var route: Array = []
		var rr := (Layout.RING_R if w < 2 else Layout.RING2_R) + (1.2 if w % 2 == 0 else -1.2)
		for s in 32:
			var a := TAU * s / 32.0 * (1.0 if w % 2 == 0 else -1.0)
			route.append(Layout.TOWN + Vector2(cos(a), sin(a)) * rr)
		_walker(route, true, 1.25, w == 1)
	# Up and down the avenues.
	for g in 4:
		var a := g * PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		var lat := Vector2(-dir.y, dir.x) * 1.4
		_walker([Layout.TOWN + dir * 22.0 + lat, Layout.TOWN + dir * 45.0 + lat, Layout.TOWN + dir * 68.0 + lat, Layout.TOWN + dir * 90.0 + lat], false, 1.3, g == 2)
	# Round the plaza between the stalls and the lamps.
	for w in 2:
		var route: Array = []
		for s in 16:
			var a := TAU * s / 16.0 * (1.0 if w == 0 else -1.0)
			route.append(Layout.TOWN + Vector2(cos(a), sin(a)) * 17.6)
		_walker(route, true, 1.1)


func _chatters() -> void:
	var spots := [Vector2(17.6, 0).rotated(0.4), Vector2(17.6, 0).rotated(2.9), Vector2(Layout.RING_R - 1.0, 0).rotated(4.1), Vector2(Layout.RING2_R + 1.0, 0).rotated(1.2)]
	for s in spots:
		var c: Vector2 = Layout.TOWN + s
		var d := Vector2(cos(_rng.randf() * TAU), sin(_rng.randf() * TAU))
		_stander(c + d * 0.7, _face(-d), "Idle_Talking_Loop")
		_stander(c - d * 0.7, _face(d), ["Idle_LookAround_Loop", "Idle_FoldArms_Loop", "Yes"][_rng.randi() % 3])


func _villages() -> void:
	for v in [[Layout.MILLBROOK, 2], [Layout.FERNHILL, 2], [Layout.PINEHOLLOW, 1], [Layout.MEREWICK, 3], [Layout.ASHFORD, 2], [Layout.HUNTERS_REST, 1]]:
		var c: Vector2 = v[0]
		var pts: Array = []
		for path in Terrain.road_paths:
			for p in path:
				if p.distance_to(c) < 24.0:
					pts.append(p + Vector2(1.2, 0))
		if pts.size() >= 4:
			for k in int(v[1]):
				_walker(pts.slice(0, pts.size(), 3), false, 1.2, k == 1)
	# Farmers in the fields.
	var jobs := ["Farm_Harvest", "Farm_Watering", "Farm_PlantSeed", "Farm_Harvest"]
	for i in Layout.FIELDS.size():
		var f: Array = Layout.FIELDS[i]
		for k in 2:
			var size: Vector2 = f[1]
			var l := Vector2(_rng.randf_range(-0.35, 0.35) * size.x, _rng.randf_range(-0.35, 0.35) * size.y)
			var p: Vector2 = (f[0] as Vector2) + l.rotated(deg_to_rad(f[2]))
			_stander(p, _rng.randf() * TAU, jobs[(i + k) % jobs.size()], 1)
	# Folk resting by Mirror Lake.
	for k in 4:
		var a := [0.4, 0.62, 2.9, 3.1][k] as float
		var dir := Vector2(cos(a), sin(a))
		var p := Layout.LAKE + dir * (Terrain.lake_radius(Layout.LAKE + dir) + 3.5)
		_stander(p, _face(Layout.LAKE - p), "GroundSit_Idle_Loop")


# ------------------------------------------------------------ animals

func _animal(kind: String, home: Vector2, radius: float, wild: bool) -> void:
	var b := Beast.new()
	add_child(b)
	b.build(kind)
	var p := home + Vector2(_rng.randf_range(-radius, radius), _rng.randf_range(-radius, radius)) * 0.5
	b.position = Vector3(p.x, Terrain.at(p), p.y)
	b.rotation.y = _rng.randf() * TAU
	var kd: Dictionary = Beast.KINDS[kind]
	_folk.append({"node": b, "type": "animal", "home": home, "radius": radius, "wild": wild, "target": p,
		"walk": float(kd.get("walk_speed", 1.2)), "run": float(kd.get("run_speed", 5.0)), "wait": _rng.randf_range(0.0, 4.0),
		"flee": 0.0, "eating": false})


func _pasture(near: Vector2, kinds: Array) -> void:
	var spot := Vector2.INF
	for k in 80:
		var p := near + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-30, 30))
		if Terrain.open_ground(p.x, p.y, 0.3) and Terrain.road_dist(p.x, p.y) > 8.0 and WorldBuilder.is_free(p, 9.0):
			spot = p
			break
	if spot == Vector2.INF:
		return
	for kind in kinds:
		_animal(kind, spot, 9.0, false)


func _animals() -> void:
	_pasture(Layout.MILLBROOK + Vector2(-26, 8), ["cow", "cow", "cow", "horse"])
	_pasture(Layout.FERNHILL + Vector2(-10, 36), ["horse", "horse", "donkey", "cow", "cow"])
	_pasture(Layout.PINEHOLLOW + Vector2(18, 18), ["donkey"])
	_pasture(Layout.ASHFORD + Vector2(24, -10), ["cow", "cow", "horse"])
	_pasture(Layout.MEREWICK + Vector2(-20, 34), ["horse", "donkey", "cow"])
	var wild := [["stag", Vector2(40, -200), 30.0], ["stag", Vector2(200, -200), 26.0], ["stag", Vector2(-180, 40), 30.0],
		["stag", Vector2(190, 150), 24.0], ["stag", Vector2(-420, -300), 30.0], ["stag", Vector2(-700, -120), 26.0],
		["stag", Vector2(-330, 420), 30.0], ["stag", Vector2(-560, 300), 26.0],
		["fox", Vector2(-110, -150), 20.0], ["fox", Vector2(20, -230), 20.0], ["fox", Vector2(240, -170), 18.0],
		["fox", Vector2(80, 100), 20.0], ["fox", Vector2(-300, -420), 20.0], ["fox", Vector2(-640, 120), 20.0],
		["fox", Vector2(-200, 300), 20.0], ["fox", Vector2(-480, 30), 20.0]]
	for w in wild:
		_animal(w[0], w[1], w[2], true)


# ------------------------------------------------------------ updates

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam else Vector3.ZERO
	var people: Array = world.players() if world and world.has_method("players") else []
	var view := VIEW * Gfx.view_scale()
	for f in _folk:
		var n: Node3D = f.node
		var near := n.global_position.distance_to(cp) < view
		if n.visible != near:
			n.visible = near
			n.set_process(near)
			if n.get("tree"):
				(n.get("tree") as AnimationTree).active = near
		match String(f.type):
			"stand":
				if near and not f.started:
					f.started = true
					(n as Avatar).play_action(f.clip, [], false, 0.0, 0.2, false, true)
			"walk":
				_walk(f, delta, near)
			"animal":
				_wander(f, delta, near, people)


func _walk(f: Dictionary, delta: float, near: bool) -> void:
	var av: Avatar = f.node
	if f.wait > 0.0:
		f.wait -= delta
		av.move_local = Vector2.ZERO
		if f.wait <= 0.0 and f.idle:
			av.stop_action(0.3)
			f.idle = false
		return
	if near and f.carry and not av.is_acting():
		av.play_action("Walk_Carry_Loop", [], true, 0.2, 0.2, false, true)
	var route: Array = f.route
	var target: Vector2 = route[f.seg]
	var p := Vector2(av.position.x, av.position.z)
	var to := target - p
	var d := to.length()
	if d < 0.35:
		if f.loop:
			f.seg = (int(f.seg) + 1) % route.size()
		else:
			if int(f.seg) + int(f.dir) < 0 or int(f.seg) + int(f.dir) >= route.size():
				f.dir = -int(f.dir)
			f.seg = int(f.seg) + int(f.dir)
		if _rng.randf() < 0.18 and not f.carry:
			f.wait = _rng.randf_range(2.0, 6.0)
			if near:
				av.play_action(["Idle_LookAround_Loop", "Idle_Talking_Loop", "Yes"][_rng.randi() % 3], [], false, 0.25, 0.3, false, true)
				f.idle = true
		return
	var dir := to / d
	p += dir * minf(float(f.speed) * delta, d)
	av.position = Vector3(p.x, Terrain.at(p), p.y)
	av.rotation.y = lerp_angle(av.rotation.y, _face(dir), clampf(delta * 5.0, 0.0, 1.0))
	av.move_local = Vector2(0, f.speed)


func _wander(f: Dictionary, delta: float, near: bool, people: Array) -> void:
	var b: Beast = f.node
	var p := Vector2(b.position.x, b.position.z)
	if f.wild and f.flee <= 0.0:
		for pl in people:
			var q := Vector2(pl.global_position.x, pl.global_position.z)
			if q.distance_to(p) < FLEE_DIST:
				var away := (p - q).normalized()
				f.target = p + away * 22.0
				f.flee = 4.0
				f.wait = 0.0
				if f.eating:
					b.stop_action(0.15)
					f.eating = false
	if f.flee > 0.0:
		f.flee -= delta
	if f.wait > 0.0:
		f.wait -= delta
		b.move_speed = 0.0
		if f.wait <= 0.0 and f.eating:
			b.stop_action(0.4)
			f.eating = false
		return
	var to: Vector2 = (f.target as Vector2) - p
	var d := to.length()
	if d < 0.5 or not Layout.in_floor(f.target, 12.0) or Terrain.is_wet(f.target.x, f.target.y, 1):
		var home: Vector2 = f.home
		f.target = home + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * float(f.radius)
		f.wait = _rng.randf_range(2.0, 7.0)
		if near and _rng.randf() < 0.55 and b.has_clip("Eating"):
			b.play_action("Eating", [], 0.3, 0.4, true)
			f.eating = true
		return
	var speed: float = f.run if f.flee > 0.0 else f.walk
	var dir := to / d
	p += dir * minf(speed * delta, d)
	b.position = Vector3(p.x, Terrain.at(p), p.y)
	b.rotation.y = lerp_angle(b.rotation.y, _face(dir), clampf(delta * 4.0, 0.0, 1.0))
	b.move_speed = speed
