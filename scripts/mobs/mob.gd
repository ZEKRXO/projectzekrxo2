class_name Mob
extends Entity
## A hostile mob. All AI runs on the server; clients only animate.
## Every attack has a readable wind-up. Multi-hit attacks flash a double ring
## because they can't be parried.

var kind := "husk"
var def: Dictionary
var spawn_pos := Vector3.ZERO
var state := "idle"
var speed_ratio := 0.0
var engaged := false
var is_boss := false

# Server-only
var target: Player = null
var _state_t := 0.0
var _attack: Dictionary = {}
var _hits_done := 0
var _poise := 0.0
var _think := 0.0
var contributors := {}           # peer_id -> damage dealt
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _was_dead := false
var slow_until := 0.0            # Stillwater slows mobs briefly


func setup(data: Dictionary) -> void:
	kind = data.kind
	def = GameData.MOBS[kind]
	name = data.node_name
	entity_name = def.name
	level = def.level
	max_hp = def.hp
	hp = max_hp
	is_boss = def.get("boss", false)
	spawn_pos = data.pos
	position = data.pos
	net_pos = data.pos
	facing = data.get("facing", 0.0)
	_poise = def.poise
	collision_layer = 4
	collision_mask = 1
	var s: float = def.scale
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38 * s
	cap.height = 1.8 * s
	shape.shape = cap
	shape.position = Vector3(0, 0.9 * s, 0)
	add_child(shape)

	model = Humanoid.new()
	model.name = "Model"
	add_child(model)
	model.build(GameData.look_from_palette(def.palette), "warden" if is_boss else "husk")
	model.scale = Vector3.ONE * s
	model.rotation.y = facing
	model.mob = true
	model.fx_tint = def_palette().accent
	_decorate()
	build_overhead(2.2 * s + 0.1, true)

	var sync := Net.make_sync("Sync", Player._config([":net_pos", ":facing", ":hp", ":dead", ":state", ":speed_ratio", ":engaged"],
		[":net_pos", ":facing"]))
	add_child(sync)
	set_multiplayer_authority(1, true)


## Mob-specific silhouette details so they read differently from players.
func _decorate() -> void:
	var glow := Mats.toon(def_palette().accent, false, 0.0, def_palette().accent * 2.0)
	if is_boss:
		var horn := Mats.toon(Color(0.85, 0.82, 0.72), true, 0.01)
		for sx in [-1.0, 1.0]:
			var h := Mats.mesh(Mats.cylinder(0.0, 0.05, 0.32), horn, Vector3(0.11 * sx, 0.34, 0.02), Vector3(-20, 0, -35 * sx))
			model.head.add_child(h)
		var crown := Mats.mesh(Mats.torus(0.16, 0.2), Mats.toon(def_palette().trim, true, 0.01), Vector3(0, 0.26, 0.02))
		model.head.add_child(crown)
		var core := Mats.mesh(Mats.sphere(0.08), glow, Vector3(0, 0.38, -0.14))
		model.chest.add_child(core)
	else:
		var hood := Mats.mesh(Mats.sphere(0.2, 12, 8), Mats.toon(def_palette().coat, true, 0.01), Vector3(0, 0.24, 0.04),
			Vector3.ZERO, Vector3(1.05, 1.0, 1.1))
		model.head.add_child(hood)
		var crack := Mats.mesh(Mats.box(Vector3(0.03, 0.22, 0.02)), glow, Vector3(0.05, 0.38, -0.14), Vector3(0, 0, 18))
		model.chest.add_child(crack)


func def_palette() -> Dictionary:
	return GameData.PALETTES[def.palette]


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_server_ai(delta)
		net_pos = global_position
	else:
		global_position = global_position.lerp(net_pos, clampf(delta * 12.0, 0.0, 1.0))
		if global_position.distance_to(net_pos) > 6.0:
			global_position = net_pos


func _process(delta: float) -> void:
	if model:
		model.rotation.y = lerp_angle(model.rotation.y, facing, clampf(delta * 12.0, 0.0, 1.0))
		model.speed_ratio = speed_ratio
		var eye_glow := 0.0
		if state == "windup":
			eye_glow = 0.6 + 0.4 * sin(now() * 30.0)
		model.set_glow(eye_glow, def_palette().accent)
	if dead and not _was_dead:
		_was_dead = true
		if model:
			model.dissolve(1.6)
		Fx.death_burst(get_parent(), global_position)
	var col := Color(1.0, 0.36, 0.3) if not is_boss else Color(0.72, 0.5, 1.0)
	update_overhead(col, false)
	if overhead and is_boss:
		overhead.visible = false


# ---------------------------------------------------------------- server AI

func _server_ai(delta: float) -> void:
	if dead:
		velocity = Vector3.ZERO
		return
	if now() < slow_until:
		delta *= 0.3
	_state_t += delta
	_think -= delta
	var vel := Vector3.ZERO
	var spd: float = def.speed

	if _think <= 0.0 and state in ["idle", "chase", "recover"]:
		_think = 0.25
		_pick_target()

	match state:
		"idle":
			engaged = false
			if target:
				_set_state("chase")
		"return":
			var to_home := spawn_pos - global_position
			to_home.y = 0
			if to_home.length() < 1.0:
				hp = max_hp
				contributors.clear()
				_set_state("idle")
			else:
				vel = to_home.normalized() * spd * 1.3
				_face_dir(to_home, delta * 8.0)
				hp = minf(hp + max_hp * 0.25 * delta, max_hp)
		"chase":
			if not _target_valid():
				target = null
				_set_state("return" if global_position.distance_to(spawn_pos) > 2.0 else "idle")
			else:
				engaged = true
				var to := target.global_position - global_position
				to.y = 0
				var dist := to.length()
				_face_dir(to, delta * 8.0)
				var reach := _min_reach()
				if dist <= reach * 0.85:
					_start_windup()
				else:
					var next := global_position + to.normalized() * spd * delta
					if Vector2(next.x, next.z).length() > GameData.SAFE_ZONE_RADIUS + 1.5:
						vel = to.normalized() * spd
		"windup":
			if _target_valid():
				var to := target.global_position - global_position
				_face_dir(to, delta * 2.6)   # turns slowly while winding up: readable and dodgeable
			if _state_t >= float(_attack.windup):
				_set_state("strike")
				_hits_done = 0
				rpc_strike.rpc(_attack.pose, _attack.hits, _attack.duration)
		"strike":
			var hits: Array = _attack.hits
			while _hits_done < hits.size() and _state_t >= float(hits[_hits_done]):
				_hits_done += 1
				var world := get_tree().current_scene
				if world and world.has_method("resolve_attack"):
					world.resolve_attack(self, _attack)
			if _state_t < 0.12:
				vel = forward() * 2.0
			if _state_t >= float(_attack.duration):
				_set_state("recover")
		"recover":
			if _state_t >= (0.9 if is_boss else 0.7):
				_set_state("chase")
		"stagger":
			if _state_t >= 0.6:
				_set_state("chase")

	velocity.x = vel.x
	velocity.z = vel.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - _gravity * delta
	move_and_slide()
	speed_ratio = Vector2(velocity.x, velocity.z).length() / GameData.RUN_SPEED


func _set_state(s: String) -> void:
	state = s
	_state_t = 0.0


func _face_dir(dir: Vector3, rate: float) -> void:
	if Vector2(dir.x, dir.z).length() > 0.05:
		facing = lerp_angle(facing, atan2(-dir.x, -dir.z), clampf(rate, 0.0, 1.0))


func _target_valid() -> bool:
	if target == null or not is_instance_valid(target) or target.dead:
		return false
	if target.in_safe:
		return false
	if global_position.distance_to(spawn_pos) > float(def.leash):
		return false
	return true


func _pick_target() -> void:
	if _target_valid() and global_position.distance_to(target.global_position) < float(def.aggro) * 1.6:
		return
	target = null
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


func _min_reach() -> float:
	var r := 99.0
	for k in def.attacks:
		r = minf(r, float(def.attacks[k].range))
	return r


func _start_windup() -> void:
	var total := 0
	for k in def.attacks:
		total += int(def.attacks[k].weight)
	var roll := randi() % total
	for k in def.attacks:
		roll -= int(def.attacks[k].weight)
		if roll < 0:
			_attack = def.attacks[k]
			break
	_set_state("windup")
	rpc_windup.rpc(_attack.pose, _attack.windup, _attack.multi)


## Called by the world when this mob is hit. Breaking poise staggers it and
## cancels its attack. Bosses have much more poise.
func take_poise(amount: float) -> void:
	_poise -= amount
	if _poise <= 0.0:
		_poise = float(def.poise)
		if state in ["windup", "strike", "chase", "recover"]:
			_set_state("stagger")
			rpc_stagger.rpc()


func on_parried() -> void:
	_set_state("stagger")
	_state_t = -0.4      # parried attacks leave the mob open a little longer
	rpc_stagger.rpc()


func add_aggro(p: Player) -> void:
	if state == "idle" or state == "return":
		target = p
		_set_state("chase")


# ---------------------------------------------------------------- client visuals

@rpc("authority", "call_local", "reliable")
func rpc_windup(pose: String, windup: float, multi: bool) -> void:
	if model:
		model.play_windup(pose, windup)
	var head_pos := global_position + Vector3(0, 1.9 * scale_factor(), 0)
	Fx.ring(get_parent(), head_pos, "multi" if multi else "glint")


@rpc("authority", "call_local", "reliable")
func rpc_strike(pose: String, hits: Array, duration: float) -> void:
	if model:
		var vis: Array = []
		for h in hits:
			vis.append(maxf(float(h), 0.07))
		model.play_attack(pose, vis, duration, true)


@rpc("authority", "call_local", "reliable")
func rpc_stagger() -> void:
	if model:
		model.play_stagger()
