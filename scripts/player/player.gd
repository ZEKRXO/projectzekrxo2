class_name Player
extends Entity
## A player character. The owning peer runs input, movement, stamina and
## animation; the server owns HP, XP, stats, deaths, Brands and Sigils.
##
## Controls: LMB 5-hit combo, R weapon special (heavy or crit), F block (hold)
## or parry (tap just before a hit), Space jump, tap Shift dodge / hold sprint,
## hold 1-4 to charge an Art and release when full.

signal feedback(kind: String, value: float, extra: String)

const COMBO_GRACE := 0.5
const BUFFER_TIME := 0.35

var peer_id := 1
var xp := 0
var stamina := GameData.STAMINA_MAX
var speed_ratio := 0.0
var charging_slot := -1
var in_safe := true
var serial := 0
var weapon_kind := "sword":
	set(v):
		if v == weapon_kind or not GameData.WEAPONS.has(v):
			return
		weapon_kind = v
		_on_weapon_changed()
var trait_id := ""
var mastery := {}               # weapon kind -> mastery XP (server-owned)
var look: Dictionary = {}
var stats := {"str": 0, "agi": 0, "vit": 0, "dex": 0}
var stat_points := 0
var sigil := ""
var parries := 0
var airborne := false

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
var _buffer := ""               # buffered input: "light", "special", "dodge"
var _buffer_t := 0.0
var _parry_t := 0.0
var _block_was_down := false
var _stamina_delay := 0.0
var _dodge_dir := Vector3.ZERO
var _dodge_t := 0.0
var _shift_t := 0.0
var _shift_down := false
var _hitstop := 0.0
var lock_target: Entity = null
var cam_rig: Node3D
var cam_pitch: Node3D
var camera: Camera3D
var _cam_yaw := 0.0
var _cam_pitch := -0.25
var _shake := 0.0
var _was_dead := false
var _art_flash := [0.0, 0.0, 0.0, 0.0]
var trail: WeaponTrail

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func is_player() -> bool:
	return true


func is_local() -> bool:
	return peer_id == multiplayer.get_unique_id()


func arts() -> Array:
	return GameData.arts(weapon_kind)


func stat(k: String) -> int:
	return int(stats.get(k, 0))


## Called by the spawner on every peer, before the node enters the tree.
func setup(data: Dictionary) -> void:
	peer_id = data.id
	serial = data.get("serial", 0)
	name = "P%d_%d" % [peer_id, serial]
	entity_name = data.name
	level = data.level
	xp = data.xp
	weapon_kind = data.get("weapon", "sword")
	trait_id = data.get("trait", "")
	look = GameData.sanitize_look(data.get("look", {}))
	var st: Dictionary = data.get("stats", {})
	for k in GameData.STAT_ORDER:
		stats[k] = int(st.get(k, 0))
	stat_points = int(data.get("stat_points", 0))
	sigil = data.get("sigil", "")
	parries = int(data.get("parries", 0))
	mastery = (data.get("mastery", {}) as Dictionary).duplicate()
	max_hp = GameData.max_hp_for_level(level, stat("vit"))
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
	model.build(look, weapon_kind, _dual())
	model.rotation.y = facing
	trail = WeaponTrail.new()
	trail.model = model
	add_child(trail)
	build_overhead(2.15, true)

	# Movement and guard state: owned by this player's peer.
	var own := Net.make_sync("OwnerSync", _config([":net_pos", ":facing", ":guard", ":iframes", ":speed_ratio",
		":charging_slot", ":stamina", ":airborne"], [":net_pos", ":facing"]))
	add_child(own)
	# HP, XP, stats, death, Brand and Sigil: owned by the server.
	var srv := Net.make_sync("ServerSync", _config([":hp", ":max_hp", ":dead", ":brand", ":level", ":xp", ":in_safe",
		":stats", ":stat_points", ":sigil", ":parries", ":mastery", ":weapon_kind"], []))
	add_child(srv)
	set_multiplayer_authority(peer_id, true)
	srv.set_multiplayer_authority(1)


func _dual() -> bool:
	return (trait_id == "twin_blades" and weapon_kind == "sword") or (trait_id == "twin_fangs" and weapon_kind == "dagger")


func _on_weapon_changed() -> void:
	if not is_inside_tree():
		return
	if model:
		model.set_weapon(weapon_kind, _dual())
	if is_local():
		action = ""
		charging_slot = -1
		combo = 0
		art_charge = [0.0, 0.0, 0.0, 0.0]
		_save_progress()


func mastery_level(kind := "") -> int:
	return GameData.mastery_level(int(mastery.get(kind if kind != "" else weapon_kind, 0)))


## Server: add mastery XP to the weapon in hand.
func gain_mastery(amount: int) -> void:
	var m := mastery.duplicate()
	var cap := GameData.mastery_xp_for(GameData.MASTERY_MAX)
	var gain := maxi(int(round(amount * GameData.mastery_rate(trait_id, weapon_kind))), 1)
	var before := GameData.mastery_level(int(m.get(weapon_kind, 0)))
	m[weapon_kind] = mini(int(m.get(weapon_kind, 0)) + gain, cap)
	mastery = m                        # reassign so the synchronizer sees it
	if GameData.mastery_level(int(m[weapon_kind])) > before:
		send_feedback("mastery", float(GameData.mastery_level(int(m[weapon_kind]))), weapon_kind)


func request_weapon(kind: String) -> void:
	if multiplayer.is_server():
		srv_set_weapon(kind)
	else:
		srv_set_weapon.rpc_id(1, kind)


## Server: swap to another weapon. Any weapon is allowed; traits never lock one.
@rpc("any_peer", "call_remote", "reliable")
func srv_set_weapon(kind: String) -> void:
	if not multiplayer.is_server() or dead:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	if GameData.WEAPONS.has(kind):
		weapon_kind = kind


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
		_server_tick(delta)


func _process(delta: float) -> void:
	if model:
		model.rotation.y = lerp_angle(model.rotation.y, facing, clampf(delta * 18.0, 0.0, 1.0))
		model.speed_ratio = speed_ratio
		model.airborne = airborne
		model.guard = guard != GameData.Guard.NONE and action == "" and not dead
		var glow := 0.0
		if charging_slot >= 0:
			glow = 0.4 + 0.6 * (art_charge[charging_slot] / float(arts()[charging_slot].charge) if is_local() else 0.7)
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
	cam_rig.global_position = cam_rig.global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		var to := lock_target.chest_point() - cam_rig.global_position
		var want_yaw := atan2(-to.x, -to.z)
		_cam_yaw = lerp_angle(_cam_yaw, want_yaw, clampf(delta * 7.0, 0.0, 1.0))
		_cam_pitch = lerpf(_cam_pitch, clampf(-0.22 - to.y * 0.01, -0.6, 0.2), clampf(delta * 4.0, 0.0, 1.0))
	elif lock_target:
		lock_target = null
	cam_rig.rotation = Vector3(0, _cam_yaw, 0)
	cam_pitch.rotation = Vector3(_cam_pitch, 0, 0)
	_shake = max(_shake - delta * 3.0, 0.0)
	if _shake > 0.0:
		camera.h_offset = randf_range(-1, 1) * _shake * 0.1
		camera.v_offset = randf_range(-1, 1) * _shake * 0.1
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

	if _hitstop > 0.0:
		_hitstop -= delta
		if _hitstop <= 0.0:
			model.time_scale = 1.0
	if can_input:
		_handle_combat_input(delta, wish)
	if _hitstop <= 0.0:
		_tick_action(delta)

	# Movement
	var agi_mult := 1.0 + 0.01 * stat("agi")
	var vel := Vector3.ZERO
	var speed := GameData.RUN_SPEED * agi_mult
	var sprinting := false
	if Input.is_action_pressed("walk"):
		speed = GameData.WALK_SPEED
	elif can_input and _shift_down and _shift_t > GameData.DODGE_TAP and stamina > 1.0 and wish.length() > 0.1 \
			and action == "" and charging_slot < 0 and guard == GameData.Guard.NONE:
		speed = GameData.SPRINT_SPEED * agi_mult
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
			if action_t < lunge_time and _hitstop <= 0.0:
				vel = forward() * float(action_def.get("lunge", 2.0))
			# A little steering during the wind-up makes combos feel less locked in.
			if wish.length() > 0.1 and _hits_done == 0 and lock_target == null:
				facing = lerp_angle(facing, atan2(-wish.x, -wish.z), clampf(delta * 6.0, 0.0, 1.0))
			if lock_target and is_instance_valid(lock_target):
				_face_target(delta * 10.0)
		"dodge":
			var k := 1.0 - clampf(_dodge_t / GameData.DODGE_TIME, 0.0, 1.0)
			vel = _dodge_dir * GameData.DODGE_SPEED * (1.0 + 0.008 * stat("agi")) * (0.35 + 0.65 * k)

	if airborne and action == "":
		# Less control in the air: keep some momentum.
		vel = Vector3(velocity.x, 0, velocity.z).lerp(vel, clampf(delta * 4.0, 0.0, 1.0))
	velocity.x = vel.x
	velocity.z = vel.z
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = -0.5
		if can_input and Input.is_action_just_pressed("jump") and action in ["", "stagger"] and guard == GameData.Guard.NONE:
			velocity.y = GameData.JUMP_VELOCITY
	else:
		velocity.y -= _gravity * delta * (1.0 if velocity.y > 0.0 else 1.5)
	if dead:
		velocity = Vector3.ZERO
	move_and_slide()
	airborne = not is_on_floor()
	net_pos = global_position
	var horiz := Vector2(velocity.x, velocity.z).length()
	speed_ratio = 0.0 if action == "dodge" or airborne else horiz / GameData.RUN_SPEED
	if global_position.y < -30.0:
		global_position = Vector3(0, 2, 0)

	# Stamina regen
	if _stamina_delay > 0.0:
		_stamina_delay -= delta
	elif not sprinting:
		var regen := GameData.STAMINA_REGEN * (1.0 + 0.02 * stat("agi")) * (0.4 if guard != GameData.Guard.NONE else 1.0)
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

	# Shift: tap to dodge, hold to sprint.
	if Input.is_action_just_pressed("sprint"):
		_shift_down = true
		_shift_t = 0.0
	if _shift_down:
		_shift_t += delta
		if not Input.is_action_pressed("sprint"):
			_shift_down = false
			if _shift_t <= GameData.DODGE_TAP:
				_queue("dodge")
	if Input.is_action_just_pressed("dodge"):
		_queue("dodge")

	# Block (hold F) and parry (tap F just before a hit lands).
	var block_down := Input.is_action_pressed("block")
	if block_down and not _block_was_down and action == "" and charging_slot < 0:
		_parry_t = GameData.PARRY_WINDOW + 0.004 * stat("dex")
	_block_was_down = block_down
	if _parry_t > 0.0:
		_parry_t -= delta
		guard = GameData.Guard.PARRY
	elif block_down and action == "" and charging_slot < 0 and stamina > 0.5:
		guard = GameData.Guard.BLOCK
	else:
		guard = GameData.Guard.NONE

	# Arts: hold 1-4 to charge, release when full.
	var can_air_art := not airborne or sigil == "skyrend"
	for i in 4:
		var act := "art_%d" % (i + 1)
		if Input.is_action_pressed(act) and action == "" and guard == GameData.Guard.NONE \
				and (charging_slot == -1 or charging_slot == i):
			charging_slot = i
			art_charge[i] = minf(art_charge[i] + delta, arts()[i].charge)
		elif charging_slot == i and not Input.is_action_pressed(act):
			charging_slot = -1
			if art_charge[i] >= arts()[i].charge - 0.001 and can_air_art:
				_start_art(i)
				return

	if mouse_ok and Input.is_action_just_pressed("attack"):
		_queue("light")
	if Input.is_action_just_pressed("heavy"):
		_queue("special")

	# Run the buffered input as soon as the current action allows it.
	if _buffer != "":
		_buffer_t -= delta
		if _buffer_t <= 0.0:
			_buffer = ""
		else:
			_try_buffered(wish)


func _queue(what: String) -> void:
	_buffer = what
	_buffer_t = BUFFER_TIME


func _try_buffered(wish: Vector3) -> void:
	match _buffer:
		"dodge":
			if stamina < GameData.DODGE_COST * 0.5 or airborne:
				return
			var can := action == "" or action == "stagger"
			# Dodge-cancel the recovery of an attack once its hits have landed.
			if action in ["attack", "art"] and _hits_done >= (action_def.hits as Array).size():
				can = true
			if can:
				_buffer = ""
				_start_dodge(wish)
		"light":
			if _can_attack():
				_buffer = ""
				if _combo_timer <= 0.0:
					combo = 0
				_start_attack("l%d" % combo)
				combo = (combo + 1) % 5
		"special":
			if _can_attack():
				_buffer = ""
				combo = 0
				_start_attack("sp")


func _can_attack() -> bool:
	return action == "" and charging_slot < 0 and stamina > 2.0 and not dead


func _start_attack(key: String) -> void:
	_begin_action("attack", key, GameData.attack_def(weapon_kind, key))


func _start_art(i: int) -> void:
	art_charge[i] = 0.0
	_art_flash[i] = 0.6
	var def: Dictionary = arts()[i]
	_begin_action("art", "a%d" % i, def)
	if airborne and sigil == "skyrend":
		stamina += float(def.stamina)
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
	guard = GameData.Guard.NONE
	stamina -= float(def.stamina)
	_stamina_delay = GameData.STAMINA_REGEN_DELAY
	var clip := weapon_kind + "_" + key
	model.play_attack(clip, def.hits, def.duration)
	if not GameData.weapon(weapon_kind).get("ranged", false):
		trail.start(def.duration)
	rpc_play.rpc(clip, def.hits, def.duration)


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
	var back := wish.length() <= 0.1
	model.play_dodge(GameData.DODGE_TIME, back)
	rpc_dodge.rpc(GameData.DODGE_TIME, back)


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
			if action_t >= 0.32:
				action = ""
		"attack", "art":
			var hits: Array = action_def.hits
			while _hits_done < hits.size() and action_t >= float(hits[_hits_done]):
				_send_hit(action_key, _hits_done)
				_hits_done += 1
			# Light attacks can chain as soon as the swing has followed through.
			var recover := float(action_def.duration)
			if _buffer == "light" and action_key.begins_with("l") and _hits_done >= hits.size():
				recover = minf(recover, float(hits[-1]) + 0.12)
			if action_t >= recover:
				action = ""
				if action_key.begins_with("l"):
					_combo_timer = COMBO_GRACE


func _send_hit(key: String, idx: int) -> void:
	var aim := _aim_point() if GameData.weapon(weapon_kind).get("ranged", false) else Vector3.ZERO
	if multiplayer.is_server():
		srv_hit(key, idx, facing, aim)
	else:
		srv_hit.rpc_id(1, key, idx, facing, aim)


## Where a ranged attack goes: the locked target, else whatever enemy sits
## close to the line of fire, else straight ahead at the camera's pitch.
func _aim_point() -> Vector3:
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		return lock_target.chest_point()
	var chest := global_position + Vector3(0, 1.3, 0)
	var fwd := forward()
	var world := get_tree().current_scene
	if world and world.has_method("lock_candidates"):
		var best: Entity = null
		var best_score := INF
		for e in world.lock_candidates(self):
			if e is Player and (e as Player).in_safe:
				continue
			var to: Vector3 = e.chest_point() - chest
			var d := to.length()
			if d > 38.0 or d < 0.5:
				continue
			var ang := fwd.angle_to(Vector3(to.x, 0, to.z).normalized())
			if ang > 0.26:
				continue
			var score := ang * 40.0 + d
			if score < best_score:
				best_score = score
				best = e
		if best:
			return best.chest_point()
	var pitch := clampf(_cam_pitch + 0.25, -0.4, 0.5)
	return chest + Vector3(fwd.x * cos(pitch), sin(pitch), fwd.z * cos(pitch)) * 30.0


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


func request_stat(k: String) -> void:
	if multiplayer.is_server():
		srv_add_stat(k)
	else:
		srv_add_stat.rpc_id(1, k)


# ---------------------------------------------------------------- RPCs

## Remote peers mirror this player's attack animation.
@rpc("authority", "call_remote", "reliable")
func rpc_play(clip: String, hits: Array, duration: float) -> void:
	if model:
		model.play_attack(clip, hits, duration)
		if not GameData.weapon(weapon_kind).get("ranged", false):
			trail.start(duration)


@rpc("authority", "call_remote", "reliable")
func rpc_dodge(duration: float, back: bool) -> void:
	if model:
		model.play_dodge(duration, back)


## Server: this player's swing reached a hit frame. Validate and resolve.
@rpc("any_peer", "call_remote", "reliable")
func srv_hit(key: String, idx: int, face: float, aim: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	if dead:
		return
	var def := GameData.attack_def(weapon_kind, key)
	if def.is_empty():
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
		world.resolve_attack(self, def, idx, aim)


## Server: spend a stat point.
@rpc("any_peer", "call_remote", "reliable")
func srv_add_stat(k: String) -> void:
	if not multiplayer.is_server() or dead:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != peer_id:
		return
	if stat_points <= 0 or not k in GameData.STAT_ORDER:
		return
	var st := stats.duplicate()
	st[k] = int(st[k]) + 1
	stats = st                         # reassign so the synchronizer sees the change
	stat_points -= 1
	if k == "vit":
		var old := max_hp
		max_hp = GameData.max_hp_for_level(level, stat("vit"))
		hp += max_hp - old
	send_feedback("progress")


## Server: damage multiplier for this player's attack against a target.
func damage_mult(def: Dictionary, target: Entity) -> float:
	var m := 1.0 + GameData.PLAYER_DAMAGE_PER_LEVEL * float(level - 1)
	var scale_stat: String = def.get("scale", GameData.weapon(weapon_kind).scale)
	m *= 1.0 + 0.03 * stat(scale_stat)
	var w := GameData.weapon(weapon_kind)
	match trait_id:
		"jack":
			m *= 1.06
		"monster_hunter":
			if target is Mob: m *= 1.2
		"twin_blades":
			if weapon_kind == "sword": m *= 1.12
		"twin_fangs":
			if weapon_kind == "dagger": m *= 1.12
		"deadeye":
			if w.get("ranged", false): m *= 1.12
		_:
			if trait_id == "affinity_" + weapon_kind: m *= 1.15
	m *= 1.0 + GameData.MASTERY_DAMAGE_PER_LEVEL * mastery_level()
	if sigil == "floorbreaker" and target is Mob and target.is_boss:
		m *= 1.25
	return m


func crit_chance() -> float:
	var c := GameData.CRIT_CHANCE + 0.005 * stat("dex")
	if trait_id == "deadeye" and GameData.weapon(weapon_kind).get("ranged", false):
		c += 0.1
	return c


func block_reduction() -> float:
	return minf(GameData.BLOCK_REDUCTION + 0.006 * stat("str"), 0.9)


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
				art_charge[i] = minf(art_charge[i] + value, arts()[i].charge)
			# Hit-stop: freeze the swing for a few frames so hits feel heavy.
			_hitstop = 0.065 if extra != "big" else 0.11
			model.time_scale = 0.03
			_shake = maxf(_shake, 0.18 if extra != "big" else 0.35)
		"parry_ok":
			for i in 4:
				art_charge[i] = minf(art_charge[i] + value, arts()[i].charge)
			model.play_parry()
			_shake = 0.3
			_hitstop = 0.12
			model.time_scale = 0.03
			_save_progress()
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
		"xp", "progress", "sigil", "mastery":
			_save_progress()
		"died":
			lock_target = null
			charging_slot = -1
			guard = GameData.Guard.NONE
			Profile.record_death(extra)
	feedback.emit(kind, value, extra)


## Progress arrives through the ServerSync a moment after the feedback RPC, so
## wait a beat before saving.
func _save_progress() -> void:
	await get_tree().create_timer(0.25).timeout
	if is_instance_valid(self) and not dead:
		Profile.record_progress(level, xp, stat_points, stats, sigil, parries, mastery, weapon_kind)


## Stagger: a brief flinch that cancels the attack in progress. Never blocks
## movement or dodging.
func _interrupt() -> void:
	if action in ["attack", "art", ""]:
		action = "stagger"
		action_t = 0.0
		charging_slot = -1
		model.play_stagger()
		rpc_stagger.rpc()
	model.hit_flash()


@rpc("authority", "call_remote", "reliable")
func rpc_stagger() -> void:
	if model:
		model.play_stagger()
		model.hit_flash()


# ---------------------------------------------------------------- server

func _server_tick(delta: float) -> void:
	var t := now()
	var flat := Vector2(net_pos.x, net_pos.z)
	in_safe = flat.length() < GameData.SAFE_ZONE_RADIUS
	if brand == GameData.Brand.AGGRESSOR and t > aggressor_until:
		brand = GameData.Brand.CLEAR
	# Lantern Heart: nearby players slowly regenerate.
	if sigil == "lantern_heart" and not dead:
		var world := get_tree().current_scene
		if world and world.has_method("players"):
			for p in world.players():
				if p != self and not p.dead and p.global_position.distance_to(global_position) < 10.0:
					p.hp = minf(p.hp + p.max_hp * 0.01 * delta, p.max_hp)


func art_flash(i: int) -> float:
	return _art_flash[i]
