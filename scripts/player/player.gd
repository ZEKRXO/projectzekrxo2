class_name Player
extends Entity
## A player character. The owning peer runs input, movement, stamina and the
## action state machine; the server owns HP, XP, stats, deaths, Brands and
## Sigils. Every peer plays an attack from the same timeline (Moves), so a
## swing looks the same everywhere and its impact frame lands on the hit.
##
## Controls: LMB combo (bow: hold to draw, release to loose; staff: cast),
## R weapon special, F block (hold) or parry (tap just before a hit), Space
## jump, tap Shift dodge / hold sprint, Q / MMB lock on. The hotbar (1-8)
## holds Arts (hold to charge, release when full), weapons (press to draw)
## and draughts (press to drink).

signal feedback(kind: String, value: float, extra: String)
signal bag_changed

const COMBO_GRACE := 0.7        # after a combo hit ends, the next click still continues it
const BUFFER_TIME := 0.4
const STAGGER_TIME := 0.4
const DRAW_TIME := 0.3          # bow: nock and draw before an arrow can fly
const AIM_HOLD := 1.4           # bow / staff stay raised this long after a shot
const RELAX_AFTER := 6.0        # seconds without fighting before the weapon goes back on the back
const SOFT_RANGE := 5.5         # melee turns toward an enemy this close
const DODGE_KINDS := {
	# clip, warp knots, travel (m), duration, i-frames
	"roll": {"clip": "Roll", "knots": [Vector2(0, 0.06), Vector2(0.36, 0.8), Vector2(0.56, 1.18)], "dist": 4.6,
		"time": 0.5, "if": Vector2(0.03, 0.3)},
	"back": {"clip": "BackFlip", "knots": [Vector2(0, 0.08), Vector2(0.42, 0.95), Vector2(0.6, 1.32)], "dist": -3.6,
		"time": 0.54, "if": Vector2(0.03, 0.3)},
	"left": {"clip": "Dodge_Left", "knots": [Vector2(0, 0.0), Vector2(0.3, 0.55), Vector2(0.48, 0.95)], "dist": 3.6,
		"time": 0.44, "if": Vector2(0.03, 0.26)},
	"right": {"clip": "Dodge_Right", "knots": [Vector2(0, 0.0), Vector2(0.3, 0.55), Vector2(0.48, 0.95)], "dist": 3.6,
		"time": 0.44, "if": Vector2(0.03, 0.26)},
}
const HURT_CLIPS := ["Hit_Chest", "Hit_Head", "Hit_Shoulder_L", "Hit_Shoulder_R"]

var peer_id := 1
var xp := 0
var stamina := GameData.STAMINA_MAX
var charging_slot := -1
var _charge_key := -1           # owner: the hotbar slot whose Art is charging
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
## Cosmetics worn (slot -> id), server-owned and synced: everyone sees them.
var cosmetics := {}:
	set(v):
		if v == cosmetics:
			return
		cosmetics = v
		look["cosmetics"] = (v as Dictionary).duplicate()
		if model:
			model.set_cosmetics(v)
var owned_cosmetics: Array = []  # server and owner: the account's wardrobe
var stats := {"str": 0, "agi": 0, "vit": 0, "dex": 0, "int": 0}
var stat_points := 0
var sigil := ""
var parries := 0
# The bag (GameData.INV_SIZE slots of {} or {"id", "n", "r", "u"}), the purse
# and the weapon in hand (by item id "u"). The server's copy is the truth; the
# owner gets a copy after every change. Other peers never see it.
var inv: Array = []
var aur := 0
var weapon_uid := 0
var weapon_r := 0               # rarity of the weapon in hand
var hotbar: Array = []          # owner only: GameData.HOTBAR_SIZE entries
var _next_uid := 1              # server
var _heal_left := 0.0           # server: HP still to come from a draught
var _heal_rate := 0.0
var _use_ready := 0.0           # server: next time a consumable can be used
var airborne := false
var aiming := 0.0               # bow drawn / staff raised, 0..1 (replicated)
var aim_pitch := 0.0            # radians, + up (replicated)

# Server-only
var combat_until := 0.0
var aggressor_until := 0.0
var _last_hit_msec := {}

# Owner-only
var art_charge := [0.0, 0.0, 0.0, 0.0]
var input_enabled := true
var action := ""                # "", attack, art, dodge, stagger, draw
var action_t := 0.0
var action_def: Dictionary = {}
var action_key := ""
var _tl: Dictionary = {}        # Moves timeline of the attack in progress
var _hits_done := 0
var _hopped := false
var _power := 0.0               # bow charge of the shot in flight, 0..1
var combo := 0
var _combo_timer := 0.0
var _buffer := ""               # buffered input: "light", "special", "dodge"
var _buffer_t := 0.0
var _parry_t := 0.0
var _block_was_down := false
var _stamina_delay := 0.0
var _dodge: Dictionary = {}
var _dodge_dir := Vector3.ZERO
var _shift_t := 0.0
var _shift_down := false
var _hitstop := 0.0
var _draw_t := -1.0             # bow: time since the draw began (-1: not drawing)
var _draw_released := false
var _aim_left := 0.0            # bow / staff stay raised while > 0
var lock_target: Entity = null
var cam_rig: Node3D
var cam_pitch: Node3D
var cam_arm: SpringArm3D
var camera: Camera3D
var _cam_yaw := 0.0
var _cam_pitch := -0.25
var _cam_zoom := 0.0
var _shake := 0.0
var _was_dead := false
var _art_flash := [0.0, 0.0, 0.0, 0.0]
var trail: WeaponTrail

# Every peer: the attack being shown, and the remote copy's motion estimate
var _vis: Dictionary = {}
var _calm_t := 99.0             # seconds since this player last looked like fighting
var _seen_hp := -1.0
var _remote_vel := Vector3.ZERO
var _last_pos := Vector3.ZERO

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func is_player() -> bool:
	return true


func is_local() -> bool:
	return peer_id == multiplayer.get_unique_id()


func arts() -> Array:
	return GameData.arts(weapon_kind)


func stat(k: String) -> int:
	return int(stats.get(k, 0))


func wdef() -> Dictionary:
	return GameData.weapon(weapon_kind)


func is_ranged() -> bool:
	return bool(wdef().get("ranged", false))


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
	owned_cosmetics = GameData.sanitize_owned(data.get("owned", []))
	cosmetics = look.cosmetics
	var st: Dictionary = data.get("stats", {})
	for k in GameData.STAT_ORDER:
		stats[k] = int(st.get(k, 0))
	stat_points = int(data.get("stat_points", 0))
	sigil = data.get("sigil", "")
	parries = int(data.get("parries", 0))
	mastery = (data.get("mastery", {}) as Dictionary).duplicate()
	var san: Array = GameData.sanitize_inv(data.get("inv", []))
	inv = san[0]
	_next_uid = san[1]
	aur = maxi(int(data.get("aur", 0)), 0)
	weapon_uid = int(data.get("wuid", 0))
	var wi := find_uid(weapon_uid)
	weapon_r = int(inv[wi].r) if wi >= 0 else 0
	max_hp = GameData.max_hp_for_level(level, stat("vit"))
	hp = max_hp
	position = data.pos
	net_pos = data.pos
	_last_pos = data.pos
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

	var av := Avatar.new()
	av.name = "Model"
	av.armed = false
	av.fidget = true
	add_child(av)
	av.build(look, weapon_kind, _dual())
	av.rotation.y = facing
	model = av
	trail = WeaponTrail.new()
	trail.model = av
	add_child(trail)
	build_overhead(2.1, true)

	# Movement, guard and aim: owned by this player's peer.
	var own := Net.make_sync("OwnerSync", _config([":net_pos", ":facing", ":guard", ":iframes", ":aiming", ":aim_pitch",
		":charging_slot", ":stamina", ":airborne"], [":net_pos", ":facing"]))
	add_child(own)
	# HP, XP, stats, death, Brand and Sigil: owned by the server.
	var srv := Net.make_sync("ServerSync", _config([":hp", ":max_hp", ":dead", ":brand", ":level", ":xp", ":in_safe",
		":stats", ":stat_points", ":sigil", ":parries", ":mastery", ":weapon_kind", ":cosmetics"], []))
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
	_vis = {}
	if is_local():
		action = ""
		charging_slot = -1
		combo = 0
		_draw_t = -1.0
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


## Server (and tests): put a weapon of this kind in hand, from the bag if
## there is one. Clients equip through srv_equip with an item they own.
func srv_set_weapon(kind: String) -> void:
	if not multiplayer.is_server() or dead or not GameData.WEAPONS.has(kind):
		return
	for i in inv.size():
		var e: Dictionary = inv[i]
		if not e.is_empty() and e.id == kind:
			_equip_slot(i)
			return
	weapon_kind = kind
	weapon_r = 0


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
		hotbar = Profile.load_hotbar(weapon_uid)


func _build_camera() -> void:
	cam_rig = Node3D.new()
	cam_rig.name = "CamRig"
	cam_rig.top_level = true
	add_child(cam_rig)
	cam_pitch = Node3D.new()
	cam_rig.add_child(cam_pitch)
	cam_arm = SpringArm3D.new()
	cam_arm.spring_length = 4.3
	cam_arm.margin = 0.3
	cam_arm.collision_mask = 1
	cam_arm.position = Vector3(0.45, 0, 0)
	cam_pitch.add_child(cam_arm)
	camera = Camera3D.new()
	camera.fov = 68
	camera.far = 2500
	cam_arm.add_child(camera)
	camera.current = true
	_cam_yaw = facing
	cam_rig.global_position = global_position + Vector3(0, 1.6, 0)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if not is_local() or camera == null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = Profile.settings.mouse_sensitivity * (1.0 - 0.35 * _cam_zoom)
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
		# Remote copy: glide toward the replicated state (a dedicated Shard
		# has nobody watching, so it simply follows).
		if Net.dedicated:
			global_position = net_pos
		else:
			global_position = global_position.lerp(net_pos, clampf(delta * 14.0, 0.0, 1.0))
			if global_position.distance_to(net_pos) > 6.0:
				global_position = net_pos
	if multiplayer.is_server():
		_server_tick(delta)


func _process(delta: float) -> void:
	if model:
		model.rotation.y = lerp_angle(model.rotation.y, facing, clampf(delta * 20.0, 0.0, 1.0))
		_feed_model(delta)
		_vis_tick(delta * model.time_scale)
	if dead and not _was_dead:
		_was_dead = true
		_vis = {}
		if model:
			model.play_action(["Death01", "Death02"][randi() % 2], [], false, 0.1, 0.0, true)
			model.expression = "dead"
			model.dissolve(1.6, 1.1)
		Fx.death_burst(get_parent(), global_position)
	var bar := Color(0.35, 0.9, 0.55) if is_local() else Color(0.4, 0.8, 1.0)
	update_overhead(bar, true)
	if overhead and is_local():
		overhead.visible = false
	if is_local() and cam_rig:
		_update_camera(delta)
	for i in 4:
		_art_flash[i] = max(_art_flash[i] - delta, 0.0)


## Per-frame state for the body: ground motion in its frame, guard, aim, glow.
func _feed_model(delta: float) -> void:
	var vel := velocity
	if not is_local():
		var est := (global_position - _last_pos) / maxf(delta, 0.001)
		_remote_vel = _remote_vel.lerp(est, clampf(delta * 10.0, 0.0, 1.0))
		vel = _remote_vel
	_last_pos = global_position
	var local := Basis(Vector3.UP, model.rotation.y).inverse() * Vector3(vel.x, 0, vel.z)
	model.move_local = Vector2(local.x, -local.z)
	model.airborne = airborne
	model.guard = guard != GameData.Guard.NONE and not dead and _vis.is_empty()
	model.aim = aiming
	model.aim_pitch = aim_pitch
	var glow := 0.0
	if charging_slot >= 0:
		glow = 0.4 + 0.6 * (art_charge[charging_slot] / float(arts()[charging_slot].charge) if is_local() else 0.7)
	model.set_glow(glow, GameData.UI_ACCENT)
	if model.expression != "dead" and not dead:
		model.expression = "fight" if (action in ["attack", "art"] or charging_slot >= 0 or guard != GameData.Guard.NONE) else ""
	# At ease out of a fight (weapon on the back, relaxed idle). Every peer
	# judges this from what it sees, so nothing extra goes over the network.
	var fighting: bool = not _vis.is_empty() or model.guard or aiming > 0.05 or charging_slot >= 0 or hp < _seen_hp
	if is_local() and action in ["attack", "art", "draw"]:
		fighting = true
	_seen_hp = hp
	_calm_t = 0.0 if fighting else _calm_t + delta
	model.set_armed(_calm_t < RELAX_AFTER or (model.armed and model.is_acting()))


func _update_camera(delta: float) -> void:
	var target_pos := global_position + Vector3(0, 1.55, 0)
	cam_rig.global_position = cam_rig.global_position.lerp(target_pos, clampf(delta * 14.0, 0.0, 1.0))
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead and aiming < 0.5:
		var to := lock_target.chest_point() - cam_rig.global_position
		var want_yaw := atan2(-to.x, -to.z)
		_cam_yaw = lerp_angle(_cam_yaw, want_yaw, clampf(delta * 7.0, 0.0, 1.0))
		_cam_pitch = lerpf(_cam_pitch, clampf(-0.22 - to.y * 0.01, -0.6, 0.2), clampf(delta * 4.0, 0.0, 1.0))
	elif lock_target and (not is_instance_valid(lock_target) or lock_target.dead):
		lock_target = null
	# Aiming a bow or a spell pulls the camera in over the shoulder.
	var zoom_to := 1.0 if (_draw_t >= 0.0 or (aiming > 0.5 and wdef().get("ranged", false))) else 0.0
	_cam_zoom = move_toward(_cam_zoom, zoom_to, delta * 5.0)
	var z := _cam_zoom * _cam_zoom * (3.0 - 2.0 * _cam_zoom)
	cam_arm.spring_length = lerpf(4.3, 2.4, z)
	cam_arm.position = Vector3(lerpf(0.45, 0.72, z), lerpf(0.0, 0.12, z), 0)
	camera.fov = lerpf(68.0, 54.0, z)
	cam_rig.rotation = Vector3(0, _cam_yaw, 0)
	cam_pitch.rotation = Vector3(_cam_pitch, 0, 0)
	_shake = max(_shake - delta * 3.0, 0.0)
	if _shake > 0.0:
		camera.h_offset = randf_range(-1, 1) * _shake * 0.1
		camera.v_offset = randf_range(-1, 1) * _shake * 0.1
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func is_aiming_view() -> bool:
	return _cam_zoom > 0.5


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
		_tick_action(delta, wish)

	# Aim: the bow or staff stays raised a moment after each shot.
	var aim_moves: bool = action in ["attack", "art"] and action_def.get("aim", false)
	if _draw_t >= 0.0 or aim_moves:
		_aim_left = AIM_HOLD
	_aim_left = maxf(_aim_left - delta, 0.0)
	var want_aim := 1.0 if (_aim_left > 0.0 and is_ranged() and action != "dodge") else 0.0
	aiming = move_toward(aiming, want_aim, delta * 6.0)
	aim_pitch = clampf(-(_cam_pitch + 0.18) * 1.1, -0.7, 0.7)

	# Movement
	var agi_mult := 1.0 + 0.01 * stat("agi")
	var vel := Vector3.ZERO
	var speed := GameData.RUN_SPEED * agi_mult
	var sprinting := false
	if Input.is_action_pressed("walk"):
		speed = GameData.WALK_SPEED
	elif can_input and _shift_down and _shift_t > GameData.DODGE_TAP and stamina > 1.0 and wish.length() > 0.1 \
			and action == "" and charging_slot < 0 and guard == GameData.Guard.NONE and aiming < 0.5:
		speed = GameData.SPRINT_SPEED * agi_mult
		sprinting = true
		stamina -= GameData.SPRINT_COST * delta
		_stamina_delay = 0.3
	if guard != GameData.Guard.NONE:
		speed = 2.2
	if charging_slot >= 0:
		speed *= 0.5
	if aiming > 0.5:
		speed = minf(speed, 3.4)

	match action:
		"", "stagger", "draw":
			vel = wish * speed * (0.55 if action == "stagger" else 1.0)
			if aiming > 0.5 or action == "draw":
				# Aiming: strafe and face where the camera looks.
				facing = lerp_angle(facing, _cam_yaw, clampf(delta * 16.0, 0.0, 1.0))
			elif lock_target and is_instance_valid(lock_target):
				_face_target(delta * 14.0)
			elif wish.length() > 0.1:
				facing = lerp_angle(facing, atan2(-wish.x, -wish.z), clampf(delta * 14.0, 0.0, 1.0))
		"attack", "art":
			# Planted: no drifting forward. Only moves that say so dash.
			var d: Dictionary = action_def.get("dash", {})
			if not d.is_empty() and action_t >= float(d.t0) and action_t <= float(d.t1) and _hitstop <= 0.0:
				vel = forward() * float(d.dist) / maxf(float(d.t1) - float(d.t0), 0.05)
			elif action_def.get("upper", false):
				vel = wish * speed * 0.6
			if action_def.get("aim", false) or (action_def.get("upper", false) and is_ranged()):
				facing = lerp_angle(facing, _cam_yaw, clampf(delta * 16.0, 0.0, 1.0))
			elif _tl.has("hits") and not (_tl.hits as Array).is_empty() and action_t < float(_tl.hits[0]) - 0.06:
				# Turn toward the foe (or the stick) during the wind-up only.
				if lock_target and is_instance_valid(lock_target):
					_face_target(delta * 12.0)
				elif wish.length() > 0.1:
					facing = lerp_angle(facing, atan2(-wish.x, -wish.z), clampf(delta * 5.0, 0.0, 1.0))
		"dodge":
			var k := clampf(action_t / float(_dodge.time), 0.0, 1.0)
			# Fast out, easing at the end.
			var spd := absf(float(_dodge.dist)) / float(_dodge.time) * 1.6 * (1.0 - k * 0.75) * (1.0 + 0.006 * stat("agi"))
			vel = _dodge_dir * spd

	if airborne and action in ["", "draw"]:
		# Less control in the air: keep some momentum.
		vel = Vector3(velocity.x, 0, velocity.z).lerp(vel, clampf(delta * 4.0, 0.0, 1.0))
	velocity.x = vel.x
	velocity.z = vel.z
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = -0.5
		if can_input and Input.is_action_just_pressed("jump") and action in ["", "stagger", "draw"] \
				and guard == GameData.Guard.NONE:
			velocity.y = GameData.JUMP_VELOCITY
	else:
		velocity.y -= _gravity * delta * (1.0 if velocity.y > 0.0 else 1.5)
	if dead:
		velocity = Vector3.ZERO
	move_and_slide()
	airborne = not is_on_floor()
	net_pos = global_position
	if global_position.y < -30.0 and global_position.y > Dungeon.ORIGIN.y + 200.0:
		global_position = Vector3(0, 2, 0)          # fell off the floor
	elif global_position.y < Dungeon.ORIGIN.y - 40.0:
		global_position = Dungeon.ORIGIN + Vector3(0, 1, 0)
	# A recovery pose clears as soon as you move.
	if action == "" and model.is_acting() and (wish.length() > 0.1 or airborne):
		_anim("s")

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
	var free := action == "" and charging_slot < 0 and _draw_t < 0.0
	var block_down := Input.is_action_pressed("block")
	if block_down and not _block_was_down and free:
		_parry_t = GameData.PARRY_WINDOW + 0.004 * stat("dex")
	_block_was_down = block_down
	if _parry_t > 0.0:
		_parry_t -= delta
		guard = GameData.Guard.PARRY
	elif block_down and free and stamina > 0.5:
		guard = GameData.Guard.BLOCK
	else:
		guard = GameData.Guard.NONE

	# Hotbar 1-8: an Art charges while its key is held and fires when the key
	# is let go at full charge; a weapon is drawn; a draught is drunk.
	var can_air_art := not airborne or sigil == "skyrend"
	for s in hotbar.size():
		var e: Dictionary = hotbar[s]
		if e.is_empty():
			continue
		var act := "hot_%d" % (s + 1)
		if str(e.get("t", "")) == "art":
			var i := int(e.get("i", -1))
			if i < 0 or i > 3:
				continue
			if Input.is_action_pressed(act) and _can_charge() and guard == GameData.Guard.NONE \
					and (charging_slot == -1 or (charging_slot == i and _charge_key == s)):
				charging_slot = i
				_charge_key = s
				art_charge[i] = minf(art_charge[i] + delta, arts()[i].charge)
			elif charging_slot == i and _charge_key == s and not Input.is_action_pressed(act):
				charging_slot = -1
				_charge_key = -1
				if art_charge[i] >= arts()[i].charge - 0.001 and can_air_art and _can_attack(true):
					_start_art(i)
					return
		elif Input.is_action_just_pressed(act):
			use_hotbar(s)

	# Bow: hold to draw, release to loose.
	if weapon_kind == "bow":
		_bow_input(delta, mouse_ok)
	elif mouse_ok and Input.is_action_just_pressed("attack"):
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


func _bow_input(delta: float, mouse_ok: bool) -> void:
	var press := mouse_ok and Input.is_action_just_pressed("attack")
	if press and _draw_t < 0.0 and _can_attack(true) and charging_slot < 0:
		_draw_t = 0.0
		_draw_released = false
		action = "draw"
		action_t = 0.0
		guard = GameData.Guard.NONE
		_anim("n")
		return
	if _draw_t < 0.0:
		return
	_draw_t += delta
	if not Input.is_action_pressed("attack"):
		_draw_released = true
	if _draw_released and _draw_t >= DRAW_TIME:
		var ch: Dictionary = wdef().charged
		var power := clampf((_draw_t - DRAW_TIME) / float(ch.charge), 0.0, 1.0)
		_draw_t = -1.0
		action = ""
		_power = power
		_start_attack("ch" if power > 0.2 else "l0")
	elif _draw_t >= DRAW_TIME and _draw_t - delta < DRAW_TIME:
		_anim("z")   # fully drawn: hand over to the aim pose


## Bow draw progress for the HUD: -1 when not drawing, else 0..1 (1 = full).
func draw_progress() -> float:
	if _draw_t < 0.0:
		return -1.0
	if _draw_t < DRAW_TIME:
		return 0.0
	return clampf((_draw_t - DRAW_TIME) / float(wdef().charged.charge), 0.0, 1.0)


func _cancel_draw() -> void:
	if _draw_t >= 0.0:
		_draw_t = -1.0
		if action == "draw":
			action = ""
		_anim("s")


func _queue(what: String) -> void:
	_buffer = what
	_buffer_t = BUFFER_TIME


## Can a light or special attack start now? Combos chain once the current
## swing has followed through.
func _can_attack(art := false) -> bool:
	if dead or stamina <= 2.0 or (charging_slot >= 0 and not art):
		return false
	if action == "":
		return true
	if action in ["attack", "art"] and not _tl.is_empty():
		return action_t >= float(_tl.chain)
	return false


func _can_charge() -> bool:
	return action == "" or (action == "attack" and action_t >= float(_tl.get("chain", 0.0)))


func _try_buffered(wish: Vector3) -> void:
	match _buffer:
		"dodge":
			if stamina < GameData.DODGE_COST * 0.5 or airborne:
				return
			var can := action in ["", "stagger", "draw"]
			# Light attacks can be dodged out of at any time, heavier moves once their hits land.
			if action == "attack" and (action_key.begins_with("l") or _hits_done >= (_tl.hits as Array).size()):
				can = true
			if action == "art" and _hits_done >= (_tl.hits as Array).size():
				can = true
			if can:
				_buffer = ""
				_start_dodge(wish)
		"light":
			if weapon_kind == "bow":
				_buffer = ""
				return
			if _can_attack():
				_buffer = ""
				var n: int = (wdef().light as Array).size()
				if _combo_timer <= 0.0 and action == "":
					combo = 0
				_start_attack("l%d" % (combo % n))
				combo = (combo + 1) % n
		"special":
			if _can_attack():
				_buffer = ""
				_cancel_draw()
				combo = 0
				_start_attack("sp")


func _start_attack(key: String) -> void:
	_begin_action("attack", key)


func _start_art(i: int) -> void:
	art_charge[i] = 0.0
	_art_flash[i] = 0.6
	_cancel_draw()
	_begin_action("art", "a%d" % i)
	var def: Dictionary = arts()[i]
	if airborne and sigil == "skyrend":
		stamina += float(def.stamina)


func _begin_action(kind: String, key: String) -> void:
	var def := GameData.attack_def(weapon_kind, key)
	if def.is_empty():
		return
	_face_for_attack(def)
	action = kind
	action_key = key
	action_def = def
	action_t = 0.0
	_tl = Moves.timeline(weapon_kind, key)
	_hits_done = 0
	_hopped = false
	guard = GameData.Guard.NONE
	stamina -= float(def.stamina)
	_stamina_delay = GameData.STAMINA_REGEN_DELAY
	if key != "ch":
		_power = 0.0
	_anim("a:" + key)


## Point the body for a new move: aimed moves face the camera; melee turns to
## the locked target, else the nearest foe near where you're heading.
func _face_for_attack(def: Dictionary) -> void:
	if is_ranged() and (def.get("aim", false) or def.get("upper", false) or def.has("proj") or def.has("zap")):
		facing = _cam_yaw
		return
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead:
		var to := lock_target.global_position - global_position
		facing = atan2(-to.x, -to.z)
		return
	var move_in := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := -Basis(Vector3.UP, _cam_yaw).z
	if move_in.length() > 0.2:
		dir = Basis(Vector3.UP, _cam_yaw) * Vector3(move_in.x, 0, move_in.y)
	elif action in ["attack", "art"] or _combo_timer > 0.0:
		dir = forward()   # mid-combo with no input: keep the line
	var foe := _soft_target(dir.normalized())
	if foe:
		var to := foe.global_position - global_position
		facing = atan2(-to.x, -to.z)
	else:
		facing = atan2(-dir.x, -dir.z)


func _soft_target(dir: Vector3) -> Entity:
	var world := get_tree().current_scene
	if world == null or not world.has_method("lock_candidates"):
		return null
	var best: Entity = null
	var best_score := INF
	for e in world.lock_candidates(self):
		if e is Player and ((e as Player).in_safe or in_safe):
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > SOFT_RANGE + e.hit_radius():
			continue
		var ang := dir.angle_to(to.normalized()) if d > 0.1 else 0.0
		if ang > 1.4:
			continue
		var score := d + ang * 2.5
		if score < best_score:
			best_score = score
			best = e
	return best


func _start_dodge(wish: Vector3) -> void:
	_cancel_draw()
	var kind := "roll"
	if wish.length() <= 0.1:
		kind = "back"
		_dodge_dir = forward() * -1.0
	elif lock_target and is_instance_valid(lock_target):
		# Locked on: sidestep around the target, flip away, or roll toward it.
		var to := lock_target.global_position - global_position
		to.y = 0.0
		var fwd := to.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var w := wish.normalized()
		facing = atan2(-fwd.x, -fwd.z)
		if w.dot(fwd) < -0.6:
			kind = "back"
		elif absf(w.dot(right)) > 0.55:
			kind = "right" if w.dot(right) > 0.0 else "left"
		_dodge_dir = w
	else:
		_dodge_dir = wish.normalized()
		facing = atan2(-_dodge_dir.x, -_dodge_dir.z)
	_dodge = DODGE_KINDS[kind]
	action = "dodge"
	action_t = 0.0
	charging_slot = -1
	guard = GameData.Guard.NONE
	stamina -= GameData.DODGE_COST
	_stamina_delay = GameData.STAMINA_REGEN_DELAY
	_anim("d:" + kind)


func _tick_action(delta: float, wish: Vector3) -> void:
	_combo_timer = max(_combo_timer - delta, 0.0)
	if action == "":
		iframes = false
		return
	action_t += delta
	match action:
		"draw":
			iframes = false
		"dodge":
			var f: Vector2 = _dodge["if"]
			iframes = action_t >= f.x and action_t <= f.y
			if action_t >= float(_dodge.time):
				action = ""
				iframes = false
		"stagger":
			iframes = false
			if action_t >= STAGGER_TIME:
				action = ""
		"attack", "art":
			var hits: Array = _tl.hits
			while _hits_done < hits.size() and action_t >= float(hits[_hits_done]):
				_send_hit(action_key, _hits_done)
				_hits_done += 1
			var ifr: Variant = action_def.get("iframes")
			iframes = ifr is Vector2 and action_t >= (ifr as Vector2).x and action_t <= (ifr as Vector2).y
			var hop: Dictionary = action_def.get("hop", {})
			if not hop.is_empty() and not _hopped and action_t >= float(hop.t):
				_hopped = true
				velocity.y = float(hop.v)
			# Movement cancels the follow-through once the hits are out.
			if action_t >= float(_tl.cancel) and wish.length() > 0.2 and _hits_done >= hits.size() \
					and not action_def.get("upper", false):
				_end_attack(false)
			elif action_t >= float(_tl.end):
				_end_attack(true)


func _end_attack(natural: bool) -> void:
	var was := action_key
	var def := action_def
	action = ""
	iframes = false
	if was.begins_with("l"):
		_combo_timer = COMBO_GRACE
	if not natural:
		_anim("s")
	elif def.has("rec"):
		_anim("r:" + was)


func _send_hit(key: String, idx: int) -> void:
	var aim := Vector3.ZERO
	if is_ranged() or action_def.has("rain") or action_def.has("meteor"):
		aim = _aim_point(action_def.has("rain") or action_def.has("meteor"))
	if multiplayer.is_server():
		srv_hit(key, idx, facing, aim, _power, global_position)
	else:
		srv_hit.rpc_id(1, key, idx, facing, aim, _power, global_position)


## Where a shot or spell goes: the locked target, else what sits under the
## crosshair (with a little help toward a foe close to the line), else far
## ahead along the camera. ground: area spells want a spot on the ground.
func _aim_point(ground := false) -> Vector3:
	if lock_target and is_instance_valid(lock_target) and not lock_target.dead and not ground:
		return lock_target.chest_point()
	if camera == null:
		return global_position + forward() * 20.0 + Vector3(0, 1.3, 0)
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 90.0, 1 | 4 | 2)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var point := from + dir * 60.0
	if not hit.is_empty() and (hit.position as Vector3).distance_to(from) > 2.5:
		point = hit.position
	if ground:
		return point
	# Aim assist: a foe close to the line of fire.
	var world := get_tree().current_scene
	if world and world.has_method("lock_candidates") and (hit.is_empty() or not hit.collider is Entity):
		var best: Entity = null
		var best_ang := 0.06
		for e in world.lock_candidates(self):
			if e is Player and ((e as Player).in_safe or in_safe):
				continue
			var to: Vector3 = e.chest_point() - from
			if to.length() > 45.0:
				continue
			var ang := dir.angle_to(to.normalized())
			if ang < best_ang:
				best_ang = ang
				best = e
		if best:
			return best.chest_point()
	return point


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


# ---------------------------------------------------------------- animation (every peer)

## The owner decides what the body does and tells every peer.
## Codes: a:<key> attack, r:<key> its recovery, s stop, n bow draw, z drawn,
## d:<kind> dodge, h:<clip> flinch, k stagger, p parry.
func _anim(code: String) -> void:
	_play_anim(code)
	rpc_anim.rpc(code)


@rpc("authority", "call_remote", "reliable")
func rpc_anim(code: String) -> void:
	_play_anim(code)


func _play_anim(code: String) -> void:
	if model == null or dead:
		return
	var head := code.get_slice(":", 0)
	var arg := code.get_slice(":", 1) if code.contains(":") else ""
	match head:
		"a":
			_vis_start(arg)
		"r":
			_vis = {}
			var def := GameData.attack_def(weapon_kind, arg)
			var clip := str(def.get("rec", ""))
			if clip == "":
				return
			var from := float(def.get("rec_from", 0.0))
			var length: float = model.clip_length(clip)
			if length > from + 0.05:
				model.play_action(clip, [Vector2(0, from), Vector2(length - from, length)], false, 0.1, 0.3)
		"s":
			_vis = {}
			model.stop_action(0.18)
		"n":
			_vis = {}
			Sfx.play("bow_draw", global_position + Vector3(0, 1.4, 0), -4.0)
			model.set_armed(true)
			_calm_t = 0.0
			# Reach the arrow onto the string and draw.
			model.play_action("Bow_Notch", [Vector2(0, 0.42), Vector2(DRAW_TIME, 1.1)], true, 0.08, 0.15, true)
		"z":
			model.stop_action(0.12)
		"d":
			_vis = {}
			var d: Dictionary = DODGE_KINDS.get(arg, DODGE_KINDS["roll"])
			model.play_action(str(d.clip), d.knots, false, 0.06, 0.16)
			Sfx.play("dodge", global_position + Vector3(0, 0.8, 0), -3.0)
			if trail:
				trail.emitting = false
		"h":
			if not model.is_acting():
				model.play_action(arg, [], true, 0.05, 0.15)
		"k":
			_vis = {}
			model.play_action("Hit_Stomach", [Vector2(0, 0.0), Vector2(0.36, 0.5), Vector2(0.5, 0.67)], false, 0.05, 0.2)
			model.expression = "hurt"
		"p":
			_vis = {}
			model.set_armed(true)
			_calm_t = 0.0
			model.play_action("Sword_Block", [Vector2(0, 0.0), Vector2(0.1, 0.42), Vector2(0.34, 0.8)], true, 0.04, 0.2)
			Sfx.play("parry", global_position + Vector3(0, 1.3, 0) + forward() * 0.5)


## Start showing an attack: clip segments, effects and the blade trail all
## follow the move's timeline from here.
func _vis_start(key: String) -> void:
	var def := GameData.attack_def(weapon_kind, key)
	var tl := Moves.timeline(weapon_kind, key)
	if tl.is_empty():
		_vis = {}
		return
	_vis = {"key": key, "def": def, "tl": tl, "t": 0.0, "seg": 0, "fx": 0, "snd": 0}
	model.set_armed(true)
	_calm_t = 0.0
	model.cast_hand = str(def.get("hand", ""))
	if trail:
		trail.set_style(str(def.get("trail_color", "")), def.has("charge") or key == "sp")
	_vis_tick(0.0)


func _vis_tick(dt: float) -> void:
	if _vis.is_empty() or model == null:
		if trail:
			trail.emitting = false
		return
	_vis.t = float(_vis.t) + dt
	var t: float = _vis.t
	var tl: Dictionary = _vis.tl
	var segs: Array = tl.segs
	while int(_vis.seg) < segs.size() and t >= float(segs[_vis.seg].t0):
		var s: Dictionary = segs[_vis.seg]
		var first := int(_vis.seg) == 0
		model.play_action(str(s.clip), s.knots, bool(s.upper), 0.1 if first else 0.07, 0.22)
		_vis.seg = int(_vis.seg) + 1
	var fx: Array = (_vis.def as Dictionary).get("fx", [])
	while int(_vis.fx) < fx.size() and t >= float(fx[_vis.fx][0]):
		var f: Array = fx[_vis.fx]
		Vfx.play(str(f[1]), model, f[2])
		_vis.fx = int(_vis.fx) + 1
	# A whoosh just before each melee impact, a release sound on each shot.
	var hits: Array = tl.hits
	var lead := 0.0 if is_ranged() else 0.1
	while int(_vis.snd) < hits.size() and t >= float(hits[_vis.snd]) - lead:
		_move_sound(_vis.def)
		_vis.snd = int(_vis.snd) + 1
	if trail:
		var tr: Vector2 = tl.trail
		trail.emitting = not is_ranged() and t >= tr.x and t <= tr.y
	if t > float(tl.end) + 0.3:
		_vis = {}


func _move_sound(def: Dictionary) -> void:
	var at := global_position + Vector3(0, 1.2, 0)
	var big := def.has("charge")
	match weapon_kind:
		"bow":
			Sfx.play("bow_release", at, 2.0 if big else 0.0, 0.85 if big else 1.0)
		"staff":
			var snd := "bolt"
			if def.has("nova"):
				snd = "frost"
			elif def.has("heal"):
				snd = "heal"
			elif def.has("zap"):
				snd = "lightning"
			elif def.has("meteor"):
				snd = "cast"
			elif def.has("proj") and str(def.proj.kind) == "fireball":
				snd = "fire_cast"
			Sfx.play(snd, at)
		"dagger":
			Sfx.play("swing_fast", at, -2.0, 0.9 if big else 1.0)
		"greatsword":
			Sfx.play("swing_heavy", at, 0.0, 0.9 if big else 1.0)
		_:
			Sfx.play("swing", at, -1.0, 0.9 if big else 1.0)


# ---------------------------------------------------------------- RPCs

## Server: this player's move reached hit idx. Validate and resolve.
@rpc("any_peer", "call_remote", "reliable")
func srv_hit(key: String, idx: int, face: float, aim: Vector3, power: float, pos: Vector3) -> void:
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
	var tl := Moves.timeline(weapon_kind, key)
	if idx < 0 or idx >= (tl.hits as Array).size():
		return
	# Basic rate limit: the same move can't hit twice within its own spacing.
	var stamp := Time.get_ticks_msec()
	var k := "%s_%d" % [key, idx]
	if _last_hit_msec.has(k) and stamp - int(_last_hit_msec[k]) < 120:
		return
	_last_hit_msec[k] = stamp
	# Strike from where the owner stood when it swung. Its movement updates
	# travel on another channel and can arrive after this request.
	if not is_local():
		net_pos = pos
		global_position = pos
	facing = face
	var atk := def
	if key == "ch":
		# A drawn bow: damage, speed and (at full draw) piercing grow with the charge.
		var p := clampf(power, 0.0, 1.0)
		atk = def.duplicate(true)
		atk["_mult"] = lerpf(1.0, float(def.charge_mult), p)
		atk.proj["speed"] = lerpf(48.0, float(def.proj.speed), p)
		atk.proj["pierce"] = p >= 0.99 and def.proj.get("pierce_full", false)
		atk["poise"] = lerpf(8.0, float(def.poise), p)
	var world := get_tree().current_scene
	if world and world.has_method("resolve_attack"):
		world.resolve_attack(self, atk, idx, aim)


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
	m *= float(GameData.RARITY[clampi(weapon_r, 0, GameData.RARITY.size() - 1)].dmg)
	if sigil == "floorbreaker" and target is Mob and target.is_boss:
		m *= 1.25
	return m


func crit_chance() -> float:
	var c := GameData.CRIT_CHANCE + 0.005 * stat("dex") + float(GameData.RARITY[clampi(weapon_r, 0, GameData.RARITY.size() - 1)].crit)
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
			if not is_ranged():
				var big := extra == "big"
				_hitstop = 0.075 if not big else 0.12
				model.time_scale = 0.04
				_shake = maxf(_shake, 0.16 if not big else 0.32)
		"parry_ok":
			for i in 4:
				art_charge[i] = minf(art_charge[i] + value, arts()[i].charge)
			_anim("p")
			_shake = 0.3
			_hitstop = 0.12
			model.time_scale = 0.04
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
			elif action == "":
				_anim("h:" + HURT_CLIPS[randi() % HURT_CLIPS.size()])
		"xp", "progress", "sigil", "mastery":
			_save_progress()
		"teleport":
			pass
		"died":
			lock_target = null
			charging_slot = -1
			_draw_t = -1.0
			guard = GameData.Guard.NONE
			Profile.record_death(extra)
	feedback.emit(kind, value, extra)


## Progress arrives through the ServerSync a moment after the feedback RPC, so
## wait a beat before saving.
func _save_progress() -> void:
	await get_tree().create_timer(0.25).timeout
	if is_instance_valid(self) and not dead:
		Profile.record_progress(level, xp, stat_points, stats, sigil, parries, mastery, weapon_kind)


## Stagger: a brief flinch that cancels the move in progress. Never blocks
## dodging, and you can still walk.
func _interrupt() -> void:
	if action in ["attack", "art", "", "draw"]:
		_draw_t = -1.0
		action = "stagger"
		action_t = 0.0
		charging_slot = -1
		_anim("k")
	model.hit_flash()


# ---------------------------------------------------------------- server

func _server_tick(delta: float) -> void:
	var t := now()
	if _heal_left > 0.0 and not dead:
		var h := minf(_heal_rate * delta, _heal_left)
		_heal_left -= h
		hp = minf(hp + h, max_hp)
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


# ---------------------------------------------------------------- bag

func find_uid(u: int) -> int:
	if u <= 0:
		return -1
	for i in inv.size():
		var e: Dictionary = inv[i]
		if not e.is_empty() and int(e.u) == u:
			return i
	return -1


func count_of(id: String) -> int:
	var n := 0
	for e: Dictionary in inv:
		if not e.is_empty() and e.id == id:
			n += int(e.n)
	return n


func free_slots() -> int:
	var n := 0
	for e: Dictionary in inv:
		if e.is_empty():
			n += 1
	return n


## Owner: press a hotbar slot that holds an item.
func use_hotbar(s: int) -> void:
	if s < 0 or s >= hotbar.size() or dead:
		return
	var e: Dictionary = hotbar[s]
	if str(e.get("t", "")) != "item":
		return
	if e.has("u"):
		var i := find_uid(int(e.u))
		if i >= 0 and GameData.is_weapon_item(str(inv[i].id)) and int(e.u) != weapon_uid and action == "" and charging_slot < 0:
			ask("srv_equip", [int(e.u)])
	elif e.has("id") and count_of(str(e.id)) > 0:
		ask("srv_use", [str(e.id)])


## Owner: call a server function (directly when we are the server).
func ask(method: String, args: Array = []) -> void:
	if multiplayer.is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, StringName(method)] + args)


## Owner: the hotbar was changed by the UI.
func save_hotbar() -> void:
	Profile.record_hotbar(hotbar)


## Owner: forget hotbar items that are gone for good (weapons sold or
## dropped). Draughts stay so the slot fills again when you buy more.
func _prune_hotbar() -> void:
	if hotbar.is_empty():
		return
	var changed := false
	for s in hotbar.size():
		var e: Dictionary = hotbar[s]
		if str(e.get("t", "")) == "item" and e.has("u") and find_uid(int(e.u)) < 0:
			hotbar[s] = {}
			changed = true
	if changed:
		save_hotbar()


## Server: put an item in the bag, topping up stacks first. Returns how many
## did not fit.
func add_item(it: Dictionary) -> int:
	var id := str(it.get("id", ""))
	if not GameData.ITEMS.has(id):
		return 0
	var left := maxi(int(it.get("n", 1)), 1)
	if GameData.is_weapon_item(id):
		for i in inv.size():
			if (inv[i] as Dictionary).is_empty():
				inv[i] = {"id": id, "n": 1, "r": clampi(int(it.get("r", 0)), 0, GameData.RARITY.size() - 1), "u": _next_uid}
				_next_uid += 1
				return 0
		return 1
	for e: Dictionary in inv:
		if left > 0 and not e.is_empty() and e.id == id and int(e.n) < GameData.STACK_MAX:
			var put := mini(GameData.STACK_MAX - int(e.n), left)
			e.n = int(e.n) + put
			left -= put
	for i in inv.size():
		if left <= 0:
			break
		if (inv[i] as Dictionary).is_empty():
			var put := mini(GameData.STACK_MAX, left)
			inv[i] = {"id": id, "n": put, "r": 0, "u": _next_uid}
			_next_uid += 1
			left -= put
	return left


## Server: send the owner its bag.
func push_inv() -> void:
	if not multiplayer.is_server():
		return
	if peer_id == multiplayer.get_unique_id():
		cl_inv(inv, aur, weapon_uid)
	elif peer_id in multiplayer.get_peers():
		cl_inv.rpc_id(peer_id, inv, aur, weapon_uid)


@rpc("any_peer", "call_remote", "reliable")
func cl_inv(new_inv: Array, new_aur: int, wuid: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if not multiplayer.is_server():
		inv = GameData.sanitize_inv(new_inv)[0]
		aur = new_aur
		weapon_uid = wuid
	var wi := find_uid(weapon_uid)
	weapon_r = int(inv[wi].r) if wi >= 0 else 0
	if is_local():
		_prune_hotbar()
		Profile.record_bag(inv, aur, weapon_uid)
	bag_changed.emit()


## Server: put this copy where its owner last said it stands. The owner's
## position and a request (a swing, a drop) can land in the same network
## poll, before the copy has glided there, so actions catch up first.
func _catch_up() -> void:
	if multiplayer.is_server() and not is_local():
		global_position = net_pos


func _from_owner() -> bool:
	var sender := multiplayer.get_remote_sender_id()
	return multiplayer.is_server() and (sender == 0 or sender == peer_id)


func _equip_slot(i: int) -> void:
	var e: Dictionary = inv[i]
	weapon_uid = int(e.u)
	weapon_r = int(e.r)
	weapon_kind = str(e.id)
	push_inv()


@rpc("any_peer", "call_remote", "reliable")
func srv_equip(u: int) -> void:
	if not _from_owner() or dead:
		return
	var i := find_uid(u)
	if i >= 0 and GameData.is_weapon_item(str(inv[i].id)):
		_equip_slot(i)


@rpc("any_peer", "call_remote", "reliable")
func srv_use(id: String) -> void:
	if not _from_owner() or dead:
		return
	var d := GameData.item_def(id)
	if str(d.get("kind", "")) != "use" or now() < _use_ready:
		return
	# Drink from the smallest stack so bag slots free up.
	var best := -1
	for i in inv.size():
		var e: Dictionary = inv[i]
		if not e.is_empty() and e.id == id and (best < 0 or int(e.n) < int(inv[best].n)):
			best = i
	if best < 0:
		return
	var e: Dictionary = inv[best]
	e.n = int(e.n) - 1
	if int(e.n) <= 0:
		inv[best] = {}
	_use_ready = now() + 1.0
	_heal_left = max_hp * float(d.get("heal", 0.0))
	_heal_rate = _heal_left / maxf(float(d.get("time", 1.0)), 0.1)
	push_inv()
	send_feedback("used", 0.0, id)
	var world := get_tree().current_scene
	if world and world.has_method("fx_heal"):
		world._all(&"fx_heal", global_position)


## Server: swap two bag slots, or merge two stacks of the same thing.
@rpc("any_peer", "call_remote", "reliable")
func srv_move(a: int, b: int) -> void:
	if not _from_owner() or a == b or a < 0 or b < 0 or a >= inv.size() or b >= inv.size():
		return
	var ea: Dictionary = inv[a]
	var eb: Dictionary = inv[b]
	if not ea.is_empty() and not eb.is_empty() and ea.id == eb.id and not GameData.is_weapon_item(str(ea.id)):
		var put := mini(GameData.STACK_MAX - int(eb.n), int(ea.n))
		eb.n = int(eb.n) + put
		ea.n = int(ea.n) - put
		if int(ea.n) <= 0:
			inv[a] = {}
	else:
		inv[a] = eb
		inv[b] = ea
	push_inv()


## Server: drop a stack at your feet for anyone to pick up.
@rpc("any_peer", "call_remote", "reliable")
func srv_drop(a: int) -> void:
	if not _from_owner() or dead or a < 0 or a >= inv.size():
		return
	var e: Dictionary = inv[a]
	if e.is_empty() or int(e.u) == weapon_uid:
		return
	inv[a] = {}
	push_inv()
	_catch_up()
	var world := get_tree().current_scene
	if world and world.has_method("spawn_loot"):
		# Anyone can take it, but not you again until you have walked away.
		var l = world.spawn_loot(global_position + forward() * 1.2, [{"id": e.id, "n": e.n, "r": e.r}], 0, 0, "", 0.0, 600.0)
		if l:
			l.block_peer = peer_id


func near_shop() -> bool:
	_catch_up()
	return Vector2(global_position.x, global_position.z).distance_to(Layout.shop_pos()) < GameData.SHOP_RANGE + 1.5


@rpc("any_peer", "call_remote", "reliable")
func srv_buy(id: String) -> void:
	if not _from_owner() or dead or not id in GameData.SHOP_STOCK or not near_shop():
		return
	var price := int(GameData.item_def(id).price)
	if aur < price:
		send_feedback("shop", 0.0, "poor")
		return
	if add_item({"id": id, "n": 1, "r": 0}) > 0:
		send_feedback("shop", 0.0, "full")
		return
	aur -= price
	push_inv()
	send_feedback("shop", float(price), "bought:" + id)


@rpc("any_peer", "call_remote", "reliable")
func srv_sell(a: int) -> void:
	if not _from_owner() or dead or not near_shop() or a < 0 or a >= inv.size():
		return
	var e: Dictionary = inv[a]
	if e.is_empty() or int(e.u) == weapon_uid:
		return
	var gain := GameData.sell_price(e) * int(e.n)
	inv[a] = {}
	aur += gain
	push_inv()
	send_feedback("shop", float(gain), "sold:" + str(e.id))


# ---------------------------------------------------------------- wardrobe

## Owner: wear this set of cosmetics (slot -> id). The account remembers it.
func request_cosmetics(worn: Dictionary) -> void:
	var clean := GameData.sanitize_worn(worn, Profile.wardrobe.owned)
	Profile.set_worn(clean)
	if multiplayer.is_server():
		srv_set_cosmetics(clean)
	else:
		srv_set_cosmetics.rpc_id(1, clean)


@rpc("any_peer", "call_remote", "reliable")
func srv_set_cosmetics(worn: Dictionary) -> void:
	if not _from_owner():
		return
	cosmetics = GameData.sanitize_worn(worn, owned_cosmetics)


## Owner: buy a cosmetic at the Provisioner.
func request_buy_cosmetic(id: String) -> void:
	if multiplayer.is_server():
		srv_buy_cosmetic(id)
	else:
		srv_buy_cosmetic.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func srv_buy_cosmetic(id: String) -> void:
	if not _from_owner() or dead or id in owned_cosmetics:
		return
	var price := int(GameData.cosmetic(id).get("price", 0))
	if price <= 0:
		return
	if not near_shop():
		send_feedback("shop", 0.0, "far")
		return
	if aur < price:
		send_feedback("shop", 0.0, "poor")
		return
	aur -= price
	push_inv()
	unlock_cosmetic(id, "bought")


## Server: a cosmetic joins this player's wardrobe (bought, or a rare find).
func unlock_cosmetic(id: String, how: String) -> void:
	if not multiplayer.is_server() or not GameData.COSMETICS.has(id) or id in owned_cosmetics:
		return
	owned_cosmetics.append(id)
	if peer_id == multiplayer.get_unique_id():
		cl_unlock_cosmetic(id, how)
	elif peer_id in multiplayer.get_peers():
		cl_unlock_cosmetic.rpc_id(peer_id, id, how)


@rpc("any_peer", "call_remote", "reliable")
func cl_unlock_cosmetic(id: String, how: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	if not id in owned_cosmetics:
		owned_cosmetics.append(id)
	if is_local():
		Profile.unlock_cosmetic(id)
		feedback.emit("cosmetic", float(GameData.cosmetic(id).get("price", 0)), how + ":" + id)


## Owner asks to use something in the world (a cave mouth, a portal...).
@rpc("any_peer", "call_remote", "reliable")
func srv_interact(what: String) -> void:
	if not _from_owner() or dead:
		return
	_catch_up()
	var world := get_tree().current_scene
	if world and world.has_method("on_interact"):
		world.on_interact(self, what)


## Server: move this player somewhere else (the owner moves itself).
func teleport(pos: Vector3, face: float) -> void:
	if not multiplayer.is_server():
		return
	if peer_id == multiplayer.get_unique_id():
		cl_teleport(pos, face)
	else:
		global_position = pos
		net_pos = pos
		if peer_id in multiplayer.get_peers():
			cl_teleport.rpc_id(peer_id, pos, face)


@rpc("any_peer", "call_remote", "reliable")
func cl_teleport(pos: Vector3, face: float) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	global_position = pos
	net_pos = pos
	velocity = Vector3.ZERO
	facing = face
	_cam_yaw = face
	lock_target = null
	if cam_rig:
		cam_rig.global_position = pos + Vector3(0, 1.55, 0)
	feedback.emit("teleport", 0.0, "")
