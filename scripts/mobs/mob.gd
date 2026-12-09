class_name Mob
extends Entity
## A monster: boars, wolves, slimes, sporecaps and the Floor 1 boss. All AI
## runs on the server; clients animate from the synced ground speed and the
## attack names the server sends, playing the same timeline (see Moves), so a
## bite lands on screen exactly when the server resolves it.
##
## Every attack has a readable wind-up: the body's rim glows in the monster's
## colour, a glint (parryable) or a double ring (can't be parried) flashes
## over its head, and area attacks draw where they will land.

const TURN_CHASE := 8.0
## Server: a monster with nobody within this distance rests (no AI, no
## physics) until someone comes near. Its spot and state stay as they were.
const WAKE_DIST := 150.0
## Client: monsters farther than this from the camera (times the view
## distance setting) are hidden and stop animating.
const VIS_FAR := 120.0

static var _tl_cache := {}

var kind := ""
var def: Dictionary
var spawn_pos := Vector3.ZERO
var state := "idle"
var move_speed := 0.0            # ground speed in m/s (synced; drives the walk/run blend)
var engaged := false
var is_boss := false
var room := -1                   # the boss dungeon's room this monster guards (-1: the open floor)
var slot := -1                   # its entry in Dungeon.SPAWNS (server)
var phase := 1                   # bosses enter phase 2 at half health

# Server-only
var target: Player = null
var contributors := {}           # peer_id -> damage dealt
var slow_until := 0.0            # frost and Stillwater slow mobs briefly
var _state_t := 0.0
var _atk_key := ""
var _atk: Dictionary = {}
var _tl: Dictionary = {}
var _hits_done := 0
var _poise := 0.0
var _think := 0.0
var _cool := {}                  # attack key -> time it can be used again
var _wander_to := Vector3.INF
var _wander_t := 0.0
var _circle_len := 0.0
var _circle_dir := 1.0
var _lane_dir := Vector3.ZERO
var _charge_left := 0.0
var _charge_hit := {}
var _leap_to := Vector3.INF
var _leap_from := Vector3.ZERO
var _spot := Vector3.ZERO
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

var _dormant := false
var _wake_check := 2.0           # the first seconds always run, so everyone settles onto the ground

# Client visuals
var _far := false
var _far_check := 0.0
var _was_dead := false
var _vis_key := ""
var _vis_t := 0.0
var _vis_seg := -1
var _vis_hits := 0
var _vis_glow_until := 0.0
var _dust_t := 0.0


## The timeline of a mob attack (cached; the same on every peer).
static func timeline(mob_kind: String, key: String) -> Dictionary:
	var ck := mob_kind + "/" + key
	if not _tl_cache.has(ck):
		_tl_cache[ck] = Moves.build(GameData.MOBS[mob_kind].attacks[key])
	return _tl_cache[ck]


func setup(data: Dictionary) -> void:
	kind = data.kind
	def = GameData.MOBS[kind]
	name = data.node_name
	entity_name = def.name
	level = def.level
	max_hp = def.hp
	hp = max_hp
	is_boss = def.get("boss", false)
	room = int(data.get("room", -1))
	slot = int(data.get("slot", -1))
	spawn_pos = data.pos
	position = data.pos
	net_pos = data.pos
	facing = data.get("facing", 0.0)
	_poise = def.poise
	collision_layer = 4
	collision_mask = 1
	var r: float = def.radius
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = r
	cap.height = maxf(r * 2.0 + 0.1, float(def.height) * 0.85)
	shape.shape = cap
	shape.position = Vector3(0, cap.height * 0.5, 0)
	add_child(shape)

	model = Beast.new()
	model.name = "Model"
	add_child(model)
	model.build(def.body)
	model.rotation.y = facing
	build_overhead(float(def.height) + 0.4, true)

	var sync := Net.make_sync("Sync", Player._config(
		[":net_pos", ":facing", ":hp", ":dead", ":state", ":move_speed", ":engaged", ":phase"],
		[":net_pos", ":facing", ":move_speed"]))
	add_child(sync)
	set_multiplayer_authority(1, true)


func chest_point() -> Vector3:
	return global_position + Vector3(0, float(def.height) * 0.55, 0)


func head_point() -> Vector3:
	return global_position + Vector3(0, float(def.height) * 0.85, 0) + forward() * float(def.radius) * 0.9


func hit_radius() -> float:
	return float(def.radius)


func scale_factor() -> float:
	return 1.0


func accent() -> Color:
	return def.get("accent", Color(1.0, 0.4, 0.25))


func _ready() -> void:
	# A copy made for a player who joins later starts where the monster is
	# now (the spawn state is already applied), not where it first appeared.
	if not multiplayer.is_server():
		global_position = net_pos


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_wake_check -= delta
		if _wake_check <= 0.0:
			_wake_check = randf_range(0.4, 0.6)
			_dormant = state == "idle" and target == null and not dead and is_on_floor() \
				and not _anyone_within(WAKE_DIST)
		if _dormant:
			return
		_server_ai(delta)
		net_pos = global_position
	else:
		global_position = global_position.lerp(net_pos, clampf(delta * 12.0, 0.0, 1.0))
		if global_position.distance_to(net_pos) > 6.0:
			global_position = net_pos


## Is any living player within `dist` of this monster?
func _anyone_within(dist: float) -> bool:
	var world := get_tree().current_scene
	if world == null or not world.has_method("players"):
		return false
	var d2 := dist * dist
	for p: Player in world.players():
		if not p.dead and p.global_position.distance_squared_to(global_position) < d2:
			return true
	return false


## Hide far monsters and stop their animation (checked a few times a second).
func _update_far(delta: float) -> void:
	_far_check -= delta
	if _far_check > 0.0:
		return
	_far_check = randf_range(0.25, 0.35)
	var cam := get_viewport().get_camera_3d()
	var reach := VIS_FAR * Gfx.view_scale() * (2.5 if is_boss else 1.0)
	var far := cam != null and cam.global_position.distance_squared_to(global_position) > reach * reach
	if far == _far:
		return
	_far = far
	model.visible = not far
	model.set_process(not far)
	if model.tree:
		model.tree.active = not far
	if overhead:
		overhead.visible = not far and not dead


func _process(delta: float) -> void:
	if model and not Net.dedicated:
		_update_far(delta)
		if _far:
			_was_dead = dead
			return
	if model:
		model.rotation.y = lerp_angle(model.rotation.y, facing, clampf(delta * 12.0, 0.0, 1.0))
		model.move_speed = move_speed
		_vis_tick(delta)
		var glow := 0.0
		if now() < _vis_glow_until:
			glow = 0.55 + 0.45 * sin(now() * 26.0)
		elif is_boss and phase == 2:
			glow = 0.25 + 0.1 * sin(now() * 3.0)
		model.set_glow(glow, accent())
		if state == "charge" and not Net.dedicated:
			_dust_t -= delta
			if _dust_t <= 0.0:
				_dust_t = 0.07
				Vfx.puffs(get_parent(), global_position + Vector3(0, 0.15, 0), Color(0.62, 0.55, 0.45, 0.55), 2, 1.2, 0.5,
					0.3 + 0.25 * float(def.radius))
	if dead and not _was_dead:
		_was_dead = true
		_vis_key = ""
		if model:
			model.set_run_override("")
			model.play_action(model.clip_for("death"), [], 0.08, 0.2, true)
			model.dissolve(1.3, 1.1)
		if not Net.dedicated:
			var where := global_position
			var parent := get_parent()
			get_tree().create_timer(1.1).timeout.connect(func():
				if is_instance_valid(parent):
					Fx.death_burst(parent, where))
	update_overhead(Color(1.0, 0.36, 0.3), false)
	if overhead and is_boss:
		overhead.visible = false


# ---------------------------------------------------------------- server AI

func _server_ai(delta: float) -> void:
	if dead:
		velocity = Vector3.ZERO
		move_speed = 0.0
		return
	if now() < slow_until:
		delta *= 0.45
	_state_t += delta
	_think -= delta
	var vel := Vector3.ZERO
	var spd: float = def.speed

	if _think <= 0.0 and state in ["idle", "chase", "circle", "recover"]:
		_think = 0.25
		_pick_target()

	if is_boss and phase == 1 and hp < max_hp * 0.5 and state in ["chase", "recover", "circle"]:
		phase = 2
		_set_state("roar")
		rpc_roar.rpc()

	match state:
		"idle":
			engaged = false
			if target:
				_set_state("chase")
			else:
				vel = _wander(delta)
		"return":
			var to_home := spawn_pos - global_position
			to_home.y = 0
			if to_home.length() < 1.5:
				hp = max_hp
				contributors.clear()
				phase = 1
				_set_state("idle")
			else:
				vel = to_home.normalized() * spd * 1.2
				_face_dir(to_home, delta * TURN_CHASE)
				hp = minf(hp + max_hp * 0.25 * delta, max_hp)
		"chase":
			if not _target_valid():
				_lose_target()
			else:
				engaged = true
				var to := target.global_position - global_position
				to.y = 0
				var dist := to.length()
				_face_dir(to, delta * TURN_CHASE)
				var key := _choose_attack(dist, to)
				if key != "":
					_begin_attack(key)
				else:
					var stop := _melee_reach() * 0.75
					if dist > stop:
						vel = _keep_out_of_town(to.normalized() * spd)
		"circle":
			if not _target_valid():
				_lose_target()
			else:
				var to := target.global_position - global_position
				to.y = 0
				var dist := to.length()
				_face_dir(to, delta * TURN_CHASE)
				var side := Vector3(-to.z, 0, to.x).normalized() * _circle_dir
				var radial := to.normalized() * clampf((dist - 4.2) * 1.2, -2.0, 2.0)
				vel = _keep_out_of_town((side * float(def.walk) * 2.0 + radial).limit_length(spd * 0.6))
				if _state_t >= _circle_len:
					_set_state("chase")
		"attack":
			vel = _attack_tick(delta)
		"charge":
			vel = _charge_tick(delta)
		"recover":
			if _state_t >= float(def.recover) * (1.6 if _atk.has("charge") else 1.0):
				if def.get("circle", false) and randf() < 0.55 and _target_valid():
					_circle_len = randf_range(0.8, 1.8)
					_circle_dir = -1.0 if randf() < 0.5 else 1.0
					_set_state("circle")
				else:
					_set_state("chase")
		"stagger":
			if _state_t >= 0.75:
				_set_state("chase")
		"roar":
			if _state_t >= 1.6:
				_set_state("chase")

	velocity.x = vel.x
	velocity.z = vel.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	move_speed = Vector2(velocity.x, velocity.z).length()


func _set_state(s: String) -> void:
	state = s
	_state_t = 0.0


func _face_dir(dir: Vector3, rate: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.05:
		facing = lerp_angle(facing, atan2(-dir.x, -dir.z), clampf(rate, 0.0, 1.0))


## Mobs never walk into the town's safe zone.
func _keep_out_of_town(vel: Vector3) -> Vector3:
	var next := global_position + vel * 0.25
	if Vector2(next.x, next.z).length() < GameData.SAFE_ZONE_RADIUS + 2.0:
		return Vector3.ZERO
	return vel


func _wander(delta: float) -> Vector3:
	_wander_t -= delta
	if _wander_to == Vector3.INF:
		if _wander_t <= 0.0:
			_wander_t = randf_range(3.0, 8.0)
			var a := randf() * TAU
			var p := spawn_pos + Vector3(cos(a), 0, sin(a)) * randf_range(1.5, 5.0)
			if Vector2(p.x, p.z).length() > GameData.SAFE_ZONE_RADIUS + 3.0:
				_wander_to = p
		return Vector3.ZERO
	var to := _wander_to - global_position
	to.y = 0
	if to.length() < 0.4 or _wander_t <= 0.0:
		_wander_to = Vector3.INF
		_wander_t = randf_range(2.0, 6.0)
		return Vector3.ZERO
	_face_dir(to, delta * 4.0)
	return to.normalized() * float(def.walk)


func _target_valid() -> bool:
	if target == null or not is_instance_valid(target) or target.dead:
		return false
	if target.in_safe:
		return false
	if global_position.distance_to(spawn_pos) > float(def.leash):
		return false
	return true


func _lose_target() -> void:
	target = null
	engaged = false
	_set_state("return" if global_position.distance_to(spawn_pos) > 2.0 else "idle")


func _pick_target() -> void:
	if _target_valid() and global_position.distance_to(target.global_position) < float(def.aggro) * 1.8:
		return
	var had := target
	target = null
	if state == "return":
		return
	var best := INF
	var world := get_tree().current_scene
	if world == null or not world.has_method("players"):
		return
	for p: Player in world.players():
		if p.dead or p.in_safe:
			continue
		var d := global_position.distance_to(p.global_position)
		if d < float(def.aggro) and d < best and spawn_pos.distance_to(p.global_position) < float(def.leash):
			best = d
			target = p
	if target and target != had:
		_alert_pack(world)
		if def.has("sound"):
			_all_sound.rpc(str(def.sound))


## Wolves hunt together: one that spots prey calls the rest of its pack.
func _alert_pack(world: Node) -> void:
	if not def.get("pack", false) or not world.has_method("mobs"):
		return
	for m: Mob in world.mobs():
		if m != self and m.kind == kind and not m.dead and m.target == null \
				and m.global_position.distance_to(global_position) < 16.0:
			m.add_aggro(target)


func _melee_reach() -> float:
	var r := 99.0
	for k in def.attacks:
		var a: Dictionary = def.attacks[k]
		if float(a.get("min_range", 0.0)) <= 0.0 and int(a.get("weight", 1)) > 0:
			r = minf(r, float(a.get("max_range", a.get("range", 2.0))))
	return r


## Pick an attack that fits the distance, or "" to keep closing in. Far
## attacks (pounce, charge, slam) only fire some of the time, so the mob
## doesn't do the same thing every time you back off.
func _choose_attack(dist: float, to: Vector3) -> String:
	var fwd := forward()
	var ang := rad_to_deg(fwd.angle_to(to.normalized())) if to.length() > 0.05 else 0.0
	var behind := ang > 115.0
	var options: Array = []
	var total := 0
	var t := now()
	for k in def.attacks:
		var a: Dictionary = def.attacks[k]
		if int(a.get("phase", 1)) > phase or t < float(_cool.get(k, 0.0)):
			continue
		if dist > float(a.get("max_range", a.get("range", 2.0))) or dist < float(a.get("min_range", 0.0)):
			continue
		var w := int(a.get("weight", 1))
		if a.get("behind", false):
			w = 8 if behind else 0
		elif not a.get("aoe", false) and ang > 50.0:
			continue          # turn to face first
		if float(a.get("min_range", 0.0)) > 0.0 and _think < 0.2 and randf() > 0.4:
			continue
		if w <= 0:
			continue
		options.append([k, w])
		total += w
	if options.is_empty():
		return ""
	var roll := randi() % total
	for o in options:
		roll -= int(o[1])
		if roll < 0:
			return o[0]
	return options[0][0]


func _begin_attack(key: String) -> void:
	_atk_key = key
	_atk = def.attacks[key]
	_tl = timeline(kind, key)
	_hits_done = 0
	_leap_to = Vector3.INF
	_cool[key] = now() + float(_atk.get("cooldown", 0.0))
	_set_state("attack")
	var tpos := target.global_position if target else global_position + forward() * 3.0
	_spot = global_position + forward() * float(_atk.get("offset", 0.0))
	if _atk.has("leap"):
		var off := tpos - global_position
		off.y = 0
		_spot = global_position + off.limit_length(float(_atk.leap.max))
		_leap_to = _spot
	if _atk.has("charge"):
		var to := tpos - global_position
		to.y = 0
		_lane_dir = to.normalized() if to.length() > 0.1 else forward()
		_face_dir(_lane_dir, 1.0)
		_spot = global_position + _lane_dir
	rpc_act.rpc(key, _spot)


func _attack_tick(delta: float) -> Vector3:
	var a := _atk
	var t := _state_t
	var hits: Array = _tl.hits
	var first: float = hits[0] if not hits.is_empty() else float(_tl.end)
	var vel := Vector3.ZERO
	if a.has("charge"):
		_face_dir(_lane_dir, delta * 10.0)
	elif _target_valid() and t < first - 0.22 and not a.get("aoe", false):
		var to := target.global_position - global_position
		var rate := float(def.turn) * (1.0 if not a.has("leap") else 2.0)
		_face_dir(to, delta * rate)
	if a.has("lunge"):
		var l: Dictionary = a.lunge
		if t >= float(l.t0) and t < float(l.t1):
			vel = forward() * float(l.dist) / maxf(float(l.t1) - float(l.t0), 0.01)
	if a.has("leap"):
		var lp: Dictionary = a.leap
		if t >= float(lp.t0) and t < float(lp.t1):
			if _leap_from == Vector3.ZERO or t - delta < float(lp.t0):
				_leap_from = global_position
			var to := _leap_to - global_position
			to.y = 0
			var left := maxf(float(lp.t1) - t, delta)
			vel = to / left
			_face_dir(to, delta * 10.0)
		elif t >= float(lp.t1):
			_leap_from = Vector3.ZERO
	while _hits_done < hits.size() and t >= float(hits[_hits_done]):
		_hits_done += 1
		var world := get_tree().current_scene
		if world and world.has_method("resolve_attack"):
			world.resolve_attack(self, a, _hits_done - 1)
	if t >= float(_tl.end):
		if a.has("charge"):
			_set_state("charge")
			_charge_left = float(a.charge.dist)
			_charge_hit.clear()
			rpc_charge.rpc(true)
		else:
			_set_state("recover")
	return vel


## The run after a charge's wind-up: a straight line that hits everyone in
## its path once. It ends at the end of the lane, on a wall, or at the town.
func _charge_tick(delta: float) -> Vector3:
	var c: Dictionary = _atk.charge
	var spd := float(c.speed)
	_charge_left -= spd * delta
	_face_dir(_lane_dir, 1.0)
	var front := global_position + _lane_dir * float(def.radius) * 0.6
	var world := get_tree().current_scene
	if world and world.has_method("players"):
		for p: Player in world.players():
			if p.dead or _charge_hit.has(p.name):
				continue
			var d := p.global_position - front
			d.y = 0
			if d.length() < float(c.radius) + p.hit_radius():
				_charge_hit[p.name] = true
				var hit := {"name": _atk.name, "damage": c.damage, "cut": _atk.cut, "range": 1.0, "arc": 360.0,
					"multi": false, "poise": 30.0}
				world.hit_entity(self, p, hit)
	var vel := _keep_out_of_town(_lane_dir * spd)
	if _charge_left <= 0.0 or vel == Vector3.ZERO or (_state_t > 0.2 and is_on_wall()):
		_set_state("recover")
		rpc_charge.rpc(false)
		return Vector3.ZERO
	return vel


## Called by the world when this mob is hit. Breaking poise staggers it and
## cancels its attack. Bosses have much more poise.
func take_poise(amount: float) -> void:
	_poise -= amount
	if _poise <= 0.0:
		_poise = float(def.poise)
		if state in ["attack", "charge", "chase", "recover", "circle"]:
			if state == "charge":
				rpc_charge.rpc(false)
			_set_state("stagger")
			rpc_stagger.rpc()


func on_parried() -> void:
	if state == "charge":
		rpc_charge.rpc(false)
	_set_state("stagger")
	_state_t = -0.45      # a parried mob stays open a little longer
	rpc_stagger.rpc()


func add_aggro(p: Player) -> void:
	if state in ["idle", "return"] or target == null:
		target = p
		if state in ["idle", "return"]:
			_set_state("chase")


# ---------------------------------------------------------------- client visuals

@rpc("authority", "call_local", "reliable")
func rpc_act(key: String, spot: Vector3) -> void:
	if not def.attacks.has(key):
		return
	var a: Dictionary = def.attacks[key]
	var tl := timeline(kind, key)
	_vis_key = key
	_vis_t = 0.0
	_vis_seg = -1
	_vis_hits = 0
	var hits: Array = tl.hits
	var first: float = hits[0] if not hits.is_empty() else float(tl.end)
	_vis_glow_until = now() + first
	if Net.dedicated or model == null:
		return
	model.set_run_override("")
	var unparry: bool = a.get("multi", false) or a.get("unparryable", false)
	Fx.ring(get_parent(), head_point(), "multi" if unparry else "glint")
	var col := accent()
	match str(a.get("telegraph", "")):
		"circle":
			Vfx.danger_circle(get_parent(), spot, float(a.range), first, col)
		"ring":
			Vfx.danger_ring(get_parent(), global_position, float(a.get("ring_min", 0.0)), float(a.range), first, col)
		"lane":
			var dir := spot - global_position
			dir.y = 0
			var c: Dictionary = a.charge
			Vfx.danger_lane(get_parent(), global_position, dir.normalized(), float(c.dist), float(c.radius) * 2.0,
				float(tl.end) + 0.25, col)
	if def.has("sound") and randf() < 0.6:
		Sfx.play(str(def.sound), head_point(), -4.0, randf_range(0.9, 1.1))


func _vis_tick(delta: float) -> void:
	if _vis_key == "" or dead:
		return
	_vis_t += delta * (0.45 if now() < slow_until else 1.0)
	var tl := timeline(kind, _vis_key)
	var segs: Array = tl.segs
	while _vis_seg + 1 < segs.size() and _vis_t >= float(segs[_vis_seg + 1].t0):
		_vis_seg += 1
		var seg: Dictionary = segs[_vis_seg]
		model.play_action(seg.clip, seg.knots, 0.1 if _vis_seg == 0 else 0.05, 0.25)
	var hits: Array = tl.hits
	while _vis_hits < hits.size() and _vis_t >= float(hits[_vis_hits]):
		_vis_hits += 1
		_hit_fx(def.attacks[_vis_key])
	if _vis_t >= float(tl.end) + 0.3:
		_vis_key = ""


## What an attack looks and sounds like when it lands.
func _hit_fx(a: Dictionary) -> void:
	if Net.dedicated:
		return
	var parent := get_parent()
	var pos := global_position
	var col := accent()
	match str(a.get("fx", "")):
		"slam":
			Vfx.ground_ring(parent, pos, float(a.range), Color(0.75, 0.68, 0.55), 0.35, 0.1)
			Vfx.puffs(parent, pos + Vector3(0, 0.1, 0), Color(0.6, 0.55, 0.45, 0.6), 10, 2.5, 0.6, 0.5)
			Sfx.play("thud", pos, -2.0)
		"slam_big":
			var c := pos + forward() * float(a.get("offset", 0.0))
			Vfx.ground_ring(parent, c, float(a.range), col, 0.5, 0.14)
			Vfx.puffs(parent, c + Vector3(0, 0.2, 0), Color(0.62, 0.57, 0.5, 0.65), 22, 5.0, 0.9, 1.1)
			Vfx.rocks_at(parent, c, 10, 1.4)
			Sfx.play("slam", c, 2.0)
		"spines":
			for i in 10:
				var ang := TAU * float(i) / 10.0
				Vfx.spike(parent, pos + Vector3(cos(ang), 0, sin(ang)) * float(a.range) * 0.6, col, 0.8)
			Sfx.play("slam", pos, -6.0, 1.4)
		"spores":
			Vfx.puffs(parent, pos + Vector3(0, 0.6, 0), Color(col.r, col.g, col.b, 0.55), 16, 2.4, 1.3, 0.9)
			Sfx.play("frost", pos, -8.0, 0.6)
		"crystals":
			for ring in 2:
				var n := 12 + ring * 6
				for i in n:
					var ang := TAU * (float(i) + 0.5 * ring) / float(n)
					var rad := lerpf(float(a.get("ring_min", 0.0)) + 0.8, float(a.range) - 0.6, float(ring))
					Vfx.spike(parent, pos + Vector3(cos(ang), 0, sin(ang)) * rad, col, 1.4)
			Sfx.play("slam", pos, 0.0, 0.8)
		_:
			Sfx.play("swing_heavy" if is_boss else "swing", head_point(), -6.0, randf_range(0.8, 0.95))


@rpc("authority", "call_local", "reliable")
func rpc_charge(on: bool) -> void:
	if model == null:
		return
	if on and _atk_key_valid():
		model.set_run_override(str(def.attacks[_vis_key].charge.get("clip", "")) if _vis_key != "" else "")
		Sfx.play(str(def.get("sound", "thud")), head_point(), 0.0, 0.85)
	else:
		model.set_run_override("")


func _atk_key_valid() -> bool:
	return _vis_key != "" and def.attacks.has(_vis_key) and def.attacks[_vis_key].has("charge")


@rpc("authority", "call_local", "reliable")
func rpc_stagger() -> void:
	_vis_key = ""
	_vis_glow_until = 0.0
	if model:
		model.set_run_override("")
		model.play_action(model.clip_for("hurt"), [], 0.05, 0.25)


@rpc("authority", "call_local", "reliable")
func rpc_roar() -> void:
	_vis_key = ""
	if model == null or Net.dedicated:
		return
	model.play_action(model.clip_for("roar"), Moves.span(0.0, model.clip_length(model.clip_for("roar")) * 0.7, 1.5), 0.15, 0.3)
	Fx.ring(get_parent(), head_point(), "multi")
	Vfx.ground_ring(get_parent(), global_position, 9.0, accent(), 0.8, 0.16)
	Sfx.play(str(def.get("sound", "slam")), head_point(), 4.0, 0.7)
	var world := get_tree().current_scene
	if world and world.get("hud"):
		world.hud.banner("%s is enraged" % entity_name, 1)


@rpc("authority", "call_local", "unreliable")
func _all_sound(sound: String) -> void:
	if not Net.dedicated:
		Sfx.play(sound, head_point(), -3.0, randf_range(0.9, 1.1))
