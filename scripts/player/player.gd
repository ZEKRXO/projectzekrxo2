class_name Player
extends Entity
## A player character. The owning peer runs input, movement, stamina and
## animation; the server owns HP, XP, deaths and Brands.

signal feedback(kind: String, value: float, extra: String)

const HEAVY_HOLD := 0.3
const COMBO_GRACE := 0.45

var peer_id := 1
var xp := 0
var stamina := GameData.STAMINA_MAX
var speed_ratio := 0.0
var charging_slot := -1
var in_safe := true
var serial := 0

# Server-only
var combat_until := 0.0
var aggressor_until := 0.0
var _last_hit_msec := {}

# Owner-only
var art_charge := [0.0, 0.0, 0.0, 0.0]
var input_enabled := true
var action := ""                # "", attack, art, dodge, stagger
var action_t := 0.0
var action_def: Dictionary = {}
var action_key := ""
var _hits_done := 0
var combo := 0
var _combo_timer := 0.0
var _queued_light := false
var _attack_hold := 0.0
var _attack_armed := false
var _parry_t := 0.0
var _stamina_delay := 0.0
var _dodge_dir := Vector3.ZERO
var _dodge_t := 0.0
var lock_target: Entity = null
var cam_rig: Node3D
var cam_pitch: Node3D
var camera: Camera3D
var _cam_yaw := 0.0
var _cam_pitch := -0.25
var _shake := 0.0
var _was_dead := false
var _art_flash := [0.0, 0.0, 0.0, 0.0]

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func is_player() -> bool:
	return true


func is_local() -> bool:
	return peer_id == multiplayer.get_unique_id()


## Called by the spawner on every peer, before the node enters the tree.
func setup(data: Dictionary) -> void:
	peer_id = data.id
	serial = data.get("serial", 0)
	name = "P%d_%d" % [peer_id, serial]
	entity_name = data.name
	level = data.level
	xp = data.xp
	max_hp = GameData.max_hp_for_level(level)
	hp = max_hp
	position = data.pos
	net_pos = data.pos
	facing = data.get("facing", 0.0)
	collision_layer = 2
	collision_mask = 1

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	shape.shape = cap
	shape.position = Vector3(0, 0.875, 0)
	add_child(shape)

	model = Humanoid.new()
	model.name = "Model"
	add_child(model)
	model.build(GameData.palette_for_name(entity_name), "sword")
	model.rotation.y = facing
	build_overhead(2.15, true)

	# Movement and guard state: owned by this player's peer.
	var own := Net.make_sync("OwnerSync", _config([":net_pos", ":facing", ":guard", ":iframes", ":speed_ratio",
		":charging_slot", ":stamina"], [":net_pos", ":facing"]))
	add_child(own)
	# HP, XP, death and Brand: owned by the server.
	var srv := Net.make_sync("ServerSync", _config([":hp", ":max_hp", ":dead", ":brand", ":level", ":xp", ":in_safe"], []))
	add_child(srv)
	set_multiplayer_authority(peer_id, true)
	srv.set_multiplayer_authority(1)


static func _config(props: Array, always: Array) -> SceneReplicationConfig:
	var cfg := SceneReplicationConfig.new()
	for p in props:
		var path := NodePath(p)
		cfg.add_property(path)
		cfg.property_set_spawn(path, true)
		cfg.property_set_replication_mode(path,
			SceneReplicationConfig.REPLICATION_MODE_ALWAYS if p in always else SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	return cfg


func _ready() -> void:
	if is_local():
		_build_camera()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_camera() -> void:
	cam_rig = Node3D.new()
	cam_rig.name = "CamRig"
	cam_rig.top_level = true
	add_child(cam_rig)
	cam_pitch = Node3D.new()
	cam_rig.add_child(cam_pitch)
	var arm := SpringArm3D.new()
	arm.spring_length = 4.3
	arm.margin = 0.3
	arm.collision_mask = 1
	arm.position = Vector3(0.45, 0, 0)
	cam_pitch.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 68
	camera.far = 2500
	arm.add_child(camera)
	camera.current = true
	_cam_yaw = facing
	cam_rig.global_position = global_position + Vector3(0, 1.6, 0)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = Profile.settings.mouse_sensitivity
		_cam_yaw -= event.relative.x * sens
		var inv := -1.0 if Profile.settings.invert_y else 1.0
		_cam_pitch = clampf(_cam_pitch - event.relative.y * sens * inv, -1.2, 0.7)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and input_enabled and not dead:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if is_local():
		_owner_physics(delta)
	else:
		# Remote copy: glide toward the replicated state.
		global_position = global_position.lerp(net_pos, clampf(delta * 14.0, 0.0, 1.0))
		if global_position.distance_to(net_pos) > 6.0:
			global_position = net_pos
	if multiplayer.is_server():
		_server_tick()


func _process(delta: float) -> void:
	if model:
		model.rotation.y = lerp_angle(model.rotation.y, facing, clampf(delta * 18.0, 0.0, 1.0))
		model.speed_ratio = speed_ratio
		model.guard = guard != GameData.Guard.NONE and action == "" and not dead
		var glow := 0.0
		if charging_slot >= 0:
			glow = 0.4 + 0.6 * (art_charge[charging_slot] / float(GameData.ARTS[charging_slot].charge) if is_local() else 0.7)
		model.set_glow(glow, GameData.UI_ACCENT)
	if dead and not _was_dead:
		_was_dead = true
		if model:
			model.dissolve()
		Fx.death_burst(get_parent(), global_position)
	var bar := Color(0.35, 0.9, 0.55) if is_local() else Color(0.4, 0.8, 1.0)
	update_overhead(bar, true)
	if overhead and is_local():
		overhead.visible = false
	if is_local() and cam_rig:
		_update_camera(delta)
	for i in 4:
		_art_flash[i] = max(_art_flash[i] - delta, 0.0)


func _update_camera(delta: float) -> void:
	var target_pos := global_position + Vector3(0, 1.55, 0)
	cam_rig.global_position = cam_rig.global_position.lerp(target_pos, clampf(delta * 16.0, 0.0, 1.0))
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		var to := lock_target.chest_point() - cam_rig.global_position
		var want_yaw := atan2(-to.x, -to.z)
		_cam_yaw = lerp_angle(_cam_yaw, want_yaw, clampf(delta * 8.0, 0.0, 1.0))
		_cam_pitch = lerpf(_cam_pitch, clampf(-0.22 - to.y * 0.01, -0.6, 0.2), clampf(delta * 4.0, 0.0, 1.0))
	elif lock_target:
		lock_target = null
	cam_rig.rotation = Vector3(0, _cam_yaw, 0)
	cam_pitch.rotation = Vector3(_cam_pitch, 0, 0)
	_shake = max(_shake - delta * 2.5, 0.0)
	if _shake > 0.0:
		camera.h_offset = randf_range(-1, 1) * _shake * 0.12
		camera.v_offset = randf_range(-1, 1) * _shake * 0.12
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _owner_physics(delta: float) -> void:
	var can_input := input_enabled and not dead
	var move_in := Vector2.ZERO
	if can_input:
		move_in = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam_basis := Basis(Vector3.UP, _cam_yaw)
	var wish := (cam_basis * Vector3(move_in.x, 0, move_in.y))
	wish.y = 0
	if wish.length() > 1.0:
		wish = wish.normalized()

	if can_input:
		_handle_combat_input(delta, wish)
	_tick_action(delta)

	# Movement
	var vel := Vector3.ZERO
	var speed := GameData.RUN_SPEED
	var sprinting := false
	if Input.is_action_pressed("walk"):
		speed = GameData.WALK_SPEED
	elif can_input and Input.is_action_pressed("sprint") and stamina > 1.0 and wish.length() > 0.1 and action == "" \
			and charging_slot < 0 and guard == GameData.Guard.NONE:
		speed = GameData.SPRINT_SPEED
		sprinting = true
		stamina -= GameData.SPRINT_COST * delta
		_stamina_delay = 0.3
	if guard != GameData.Guard.NONE:
		speed = 2.2
	if charging_slot >= 0:
		speed *= 0.5

	match action:
		"", "stagger":
			var stagger_mult := 0.6 if action == "stagger" else 1.0
			vel = wish * speed * stagger_mult
			if wish.length() > 0.1 and lock_target == null:
				facing = lerp_angle(facing, atan2(-wish.x, -wish.z), clampf(delta * 14.0, 0.0, 1.0))
			elif lock_target and is_instance_valid(lock_target):
				_face_target(delta * 14.0)
		"attack", "art":
			var lunge_time: float = action_def.get("lunge_time", 0.16)
			if action_t < lunge_time:
				vel = forward() * float(action_def.get("lunge", 2.0))
			if lock_target and is_instance_valid(lock_target):
				_face_target(delta * 10.0)
		"dodge":
			var k := 1.0 - clampf(_dodge_t / GameData.DODGE_TIME, 0.0, 1.0)
			vel = _dodge_dir * GameData.DODGE_SPEED * (0.35 + 0.65 * k)

	velocity.x = vel.x
	velocity.z = vel.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= _gravity * delta
	if dead:
		velocity = Vector3.ZERO
	move_and_slide()
	net_pos = global_position
	var horiz := Vector2(velocity.x, velocity.z).length()
	speed_ratio = 0.0 if action == "dodge" else horiz / GameData.RUN_SPEED
	if global_position.y < -30.0:
		global_position = Vector3(0, 2, 0)

	# Stamina regen
	if _stamina_delay > 0.0:
		_stamina_delay -= delta
	elif not sprinting:
		var regen := GameData.STAMINA_REGEN * (0.4 if guard != GameData.Guard.NONE else 1.0)
		stamina = minf(stamina + regen * delta, GameData.STAMINA_MAX)
	stamina = maxf(stamina, 0.0)


func _face_target(rate: float) -> void:
	var to := lock_target.global_position - global_position
	if Vector2(to.x, to.z).length() > 0.2:
		facing = lerp_angle(facing, atan2(-to.x, -to.z), clampf(rate, 0.0, 1.0))


func _handle_combat_input(delta: float, wish: Vector3) -> void:
	var mouse_ok := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.get_connected_joypads().size() > 0

	if Input.is_action_just_pressed("lock_on"):
		_toggle_lock()

	# Dodge: available while idle, after an attack's hit lands, while charging or staggered.
	if Input.is_action_just_pressed("dodge") and stamina >= GameData.DODGE_COST * 0.5:
		var can := action == "" or action == "stagger"
		if action in ["attack", "art"] and _hits_done >= (action_def.hits as Array).size():
			can = true
		if can:
			_start_dodge(wish)
			return

	# Block and parry
	if mouse_ok and Input.is_action_just_pressed("block") and action == "" and charging_slot < 0:
		_parry_t = GameData.PARRY_WINDOW
	if _parry_t > 0.0:
		_parry_t -= delta
		guard = GameData.Guard.PARRY
	elif Input.is_action_pressed("block") and action == "" and charging_slot < 0 and stamina > 0.5:
		guard = GameData.Guard.BLOCK
	else:
		guard = GameData.Guard.NONE

	# Arts: hold 1-4 to charge, release when full.
	for i in 4:
		var act := "art_%d" % (i + 1)
		if Input.is_action_pressed(act) and action == "" and guard == GameData.Guard.NONE \
				and (charging_slot == -1 or charging_slot == i):
			charging_slot = i
			art_charge[i] = minf(art_charge[i] + delta, GameData.ARTS[i].charge)
		elif charging_slot == i and not Input.is_action_pressed(act):
			charging_slot = -1
			if art_charge[i] >= GameData.ARTS[i].charge - 0.001:
				_start_art(i)
				return

	# Light (tap) and heavy (hold) attacks.
	if mouse_ok and Input.is_action_just_pressed("attack"):
		_attack_hold = 0.0
		_attack_armed = true
	if _attack_armed:
		if Input.is_action_pressed("attack"):
			_attack_hold += delta
			if _attack_hold >= HEAVY_HOLD:
				_attack_armed = false
				if _can_attack():
					_start_attack("heavy")
		else:
			_attack_armed = false
			if _can_attack():
				_start_light()
			elif action == "attack" and _hits_done > 0:
				_queued_light = true


func _can_attack() -> bool:
	return action == "" and charging_slot < 0 and stamina > 2.0 and not dead


func _start_light() -> void:
	if _combo_timer <= 0.0:
		combo = 0
	combo = combo % 3 + 1
	_start_attack("light%d" % combo)


func _start_attack(key: String) -> void:
	var def: Dictionary = GameData.PLAYER_ATTACKS[key]
	_begin_action("attack", key, def)


func _start_art(i: int) -> void:
	var def: Dictionary = GameData.ARTS[i]
	art_charge[i] = 0.0
	_art_flash[i] = 0.6
	_begin_action("art", "art%d" % i, def)
	Fx.sparks(get_parent(), global_position + Vector3(0, 1.2, 0) + forward() * 0.5, GameData.UI_ACCENT, 24, 5.0, 0.45)


func _begin_action(kind: String, key: String, def: Dictionary) -> void:
	if lock_target and is_instance_valid(lock_target):
		var to := lock_target.global_position - global_position
		facing = atan2(-to.x, -to.z)
	else:
		var move_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if move_in.length() > 0.2:
			var w := Basis(Vector3.UP, _cam_yaw) * Vector3(move_in.x, 0, move_in.y)
			facing = atan2(-w.x, -w.z)
		else:
			facing = _cam_yaw
	action = kind
	action_key = key
	action_def = def
	action_t = 0.0
	_hits_done = 0
	_queued_light = false
	guard = GameData.Guard.NONE
	stamina -= float(def.stamina)
	_stamina_delay = GameData.STAMINA_REGEN_DELAY
	var spin := 1080.0 if def.pose == "spin" else 0.0
	var hop := 1.4 if def.pose == "leap" else 0.0
	model.play_attack(def.pose, def.hits, def.duration, spin, hop)
	rpc_play.rpc(def.pose, def.hits, def.duration, spin, hop)


func _start_dodge(wish: Vector3) -> void:
	if wish.length() > 0.1:
		_dodge_dir = wish.normalized()
		facing = atan2(-_dodge_dir.x, -_dodge_dir.z)
	else:
		_dodge_dir = Basis(Vector3.UP, facing).z   # backstep
	action = "dodge"
	action_t = 0.0
	_dodge_t = 0.0
	charging_slot = -1
	guard = GameData.Guard.NONE
	stamina -= GameData.DODGE_COST
	_stamina_delay = GameData.STAMINA_REGEN_DELAY
	if wish.length() > 0.1:
		model.play_dodge(GameData.DODGE_TIME)
		rpc_dodge.rpc(GameData.DODGE_TIME)


func _tick_action(delta: float) -> void:
	_combo_timer = max(_combo_timer - delta, 0.0)
	if action == "":
		iframes = false
		return
	action_t += delta
	match action:
		"dodge":
			_dodge_t += delta
			iframes = action_t >= GameData.DODGE_IFRAME_START and action_t <= GameData.DODGE_IFRAME_END
			if action_t >= GameData.DODGE_TIME:
				action = ""
				iframes = false
		"stagger":
			if action_t >= 0.35:
				action = ""
		"attack", "art":
			var hits: Array = action_def.hits
			while _hits_done < hits.size() and action_t >= float(hits[_hits_done]):
				_send_hit(action_key, _hits_done)
				_hits_done += 1
			if action_t >= float(action_def.duration):
				action = ""
				if action_key.begins_with("light"):
					_combo_timer = COMBO_GRACE
				if _queued_light:
					_queued_light = false
					if _can_attack():
						_start_light()


func _send_hit(key: String, idx: int) -> void:
	if multiplayer.is_server():
		srv_hit(key, idx, facing)
	else:
		srv_hit.rpc_id(1, key, idx, facing)


func _toggle_lock() -> void:
	if lock_target:
		lock_target = null
		return
	var world := get_tree().current_scene
	if world == null or not world.has_method("lock_candidates"):
		return
	var best: Entity = null
	var best_score := INF
	var cam_fwd := -camera.global_transform.basis.z
	for e in world.lock_candidates(self):
		var to: Vector3 = e.global_position - global_position
		var d := to.length()
		if d > 25.0:
			continue
		var ang := cam_fwd.angle_to(to.normalized())
		if ang > 1.0:
			continue
		var score := d * 0.15 + ang * 3.0
		if score < best_score:
			best_score = score
			best = e
	lock_target = best


# ---------------------------------------------------------------- RPCs

## Remote peers mirror this player's attack animation.
@rpc("authority", "call_remote", "reliable")
func rpc_play(pose: String, hits: Array, duration: float, spin: float, hop: float) -> void:
	if model:
		model.play_attack(pose, hits, duration, spin, hop)


@rpc("authority", "call_remote", "reliable")
func rpc_dodge(duration: float) -> void:
	if model:
		model.play_dodge(duration)


## Server: this player's swing reached a hit frame. Validate and resolve.
@rpc("any_peer", "call_remote", "reliable")
func srv_hit(key: String, idx: int, face: float) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	if dead:
		return
	var def: Dictionary
	if GameData.PLAYER_ATTACKS.has(key):
		def = GameData.PLAYER_ATTACKS[key]
	elif key.begins_with("art") and key.length() == 4:
		def = GameData.ARTS[clampi(int(key.substr(3)), 0, 3)]
	else:
		return
	if idx < 0 or idx >= (def.hits as Array).size():
		return
	# Basic rate limit: the same swing can't hit twice within its own spacing.
	var stamp := Time.get_ticks_msec()
	var k := "%s_%d" % [key, idx]
	if _last_hit_msec.has(k) and stamp - int(_last_hit_msec[k]) < 150:
		return
	_last_hit_msec[k] = stamp
	facing = face
	var world := get_tree().current_scene
	if world and world.has_method("resolve_attack"):
		world.resolve_attack(self, def)


func send_feedback(kind: String, value: float = 0.0, extra: String = "") -> void:
	if peer_id == multiplayer.get_unique_id():
		cl_feedback(kind, value, extra)
	else:
		cl_feedback.rpc_id(peer_id, kind, value, extra)


## Owner: the server tells us what happened to us.
@rpc("any_peer", "call_remote", "reliable")
func cl_feedback(kind: String, value: float, extra: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	match kind:
		"landed":
			for i in 4:
				art_charge[i] = minf(art_charge[i] + value, GameData.ARTS[i].charge)
		"parry_ok":
			for i in 4:
				art_charge[i] = minf(art_charge[i] + value, GameData.ARTS[i].charge)
			model.play_parry()
			_shake = 0.25
		"got_parried":
			_interrupt()
			_shake = 0.4
		"blocked":
			stamina = maxf(stamina - value, 0.0)
			_stamina_delay = GameData.STAMINA_REGEN_DELAY
			_shake = 0.2
		"hurt":
			_shake = clampf(value / 30.0, 0.25, 0.9)
			if extra == "stagger":
				_interrupt()
		"xp":
			Profile.record_progress(level, xp)
		"died":
			lock_target = null
			charging_slot = -1
			guard = GameData.Guard.NONE
			Profile.record_death(extra)
	feedback.emit(kind, value, extra)


## Stagger: a brief flinch that cancels the attack in progress. Never blocks
## movement or dodging.
func _interrupt() -> void:
	if action in ["attack", "art", ""]:
		action = "stagger"
		action_t = 0.0
		charging_slot = -1
		model.play_stagger()
		rpc_stagger.rpc()


@rpc("authority", "call_remote", "reliable")
func rpc_stagger() -> void:
	if model:
		model.play_stagger()


# ---------------------------------------------------------------- server

func _server_tick() -> void:
	var t := now()
	var flat := Vector2(net_pos.x, net_pos.z)
	in_safe = flat.length() < GameData.SAFE_ZONE_RADIUS
	if brand == GameData.Brand.AGGRESSOR and t > aggressor_until:
		brand = GameData.Brand.CLEAR


func art_flash(i: int) -> float:
	return _art_flash[i]
