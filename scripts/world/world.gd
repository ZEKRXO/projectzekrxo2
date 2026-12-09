extends Node3D
## The Shard's world for phase 1: Hearthstead's plaza (safe zone), the wilds
## to the north with Ashen Husks, and the Hollow Warden's arena at the end of
## the path. Also the server's combat resolver.

const HUD_SCRIPT := preload("res://scripts/ui/hud.gd")
const ARENA_CENTER := Vector3(0, 0, -120)

var entities: Node3D
var spawner: MultiplayerSpawner
var hud: CanvasLayer
var local_player: Player = null
var intro_cam: Camera3D
var _mob_serial := 0
var _player_serial := {}


func _ready() -> void:
	name = "World"
	WorldBuilder.build(self)
	entities = Node3D.new()
	entities.name = "Entities"
	add_child(entities)
	spawner = MultiplayerSpawner.new()
	spawner.name = "Spawner"
	add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(entities)
	spawner.spawn_function = _spawn_entity

	intro_cam = Camera3D.new()
	intro_cam.position = Vector3(18, 9, 24)
	intro_cam.far = 2500
	add_child(intro_cam)
	intro_cam.look_at(Vector3(0, 2, -20))
	intro_cam.current = true

	if not Net.dedicated and DisplayServer.get_name() != "headless":
		hud = HUD_SCRIPT.new()
		hud.world = self
		add_child(hud)

	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_on_peer_left)
		_spawn_all_mobs()
		if not Net.dedicated:
			_request_spawn_local()
	else:
		srv_client_ready.rpc_id(1)
		_request_spawn_local()


@rpc("any_peer", "call_remote", "reliable")
func srv_client_ready() -> void:
	if multiplayer.is_server():
		Net.ready_peers[multiplayer.get_remote_sender_id()] = true


func _request_spawn_local() -> void:
	if not Profile.has_character():
		return   # the HUD shows character creation; it calls request_new_life()
	var c := Profile.character
	var info := {"name": c.name, "level": c.level, "xp": c.xp, "look": c.look, "weapon": c.weapon,
		"stats": c.stats, "stat_points": c.stat_points, "sigil": c.sigil, "parries": c.parries,
		"trait": Profile.ensure_trait(), "mastery": c.get("mastery", {})}
	if multiplayer.is_server():
		srv_spawn_player(info)
	else:
		srv_spawn_player.rpc_id(1, info)


## Called by the HUD after the player creates a new character.
func request_new_life() -> void:
	_request_spawn_local()


func _process(delta: float) -> void:
	_step_client_proj(delta)
	if local_player == null or not is_instance_valid(local_player):
		local_player = null
		for p in players():
			if p.is_local() and not p.dead:
				local_player = p
				break
		if local_player == null and intro_cam:
			intro_cam.current = true


# ---------------------------------------------------------------- spawning

func _spawn_entity(data: Dictionary) -> Node:
	if data.t == "player":
		var p := Player.new()
		p.setup(data)
		return p
	var m := Mob.new()
	m.setup(data)
	return m


@rpc("any_peer", "call_remote", "reliable")
func srv_spawn_player(info: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	# One living character per connection.
	for p in players():
		if p.peer_id == id and not p.dead:
			return
	# Phase 2 still trusts the client's save; later phases keep characters on the server.
	var char_name := str(info.get("name", "")).strip_edges().substr(0, 16)
	if char_name.is_empty():
		char_name = "Wanderer"
	var lvl := clampi(int(info.get("level", 1)), 1, 100)
	var st_in: Dictionary = info.get("stats", {}) if typeof(info.get("stats")) == TYPE_DICTIONARY else {}
	var st := {}
	var spent := 0
	for k in GameData.STAT_ORDER:
		st[k] = clampi(int(st_in.get(k, 0)), 0, 300)
		spent += st[k]
	var budget := GameData.STAT_POINTS_PER_LEVEL * (lvl - 1)
	if spent > budget:
		st = {"str": 0, "agi": 0, "vit": 0, "dex": 0, "int": 0}
		spent = 0
	var weapon := str(info.get("weapon", "sword"))
	if not GameData.WEAPONS.has(weapon):
		weapon = "sword"
	var trait_id := str(info.get("trait", ""))
	if not GameData.TRAITS.has(trait_id):
		trait_id = ""
	var sigil := str(info.get("sigil", ""))
	if not GameData.SIGILS.has(sigil):
		sigil = ""
	var mastery := {}
	var m_in: Dictionary = info.get("mastery", {}) if typeof(info.get("mastery")) == TYPE_DICTIONARY else {}
	for k in GameData.WEAPON_ORDER:
		mastery[k] = clampi(int(m_in.get(k, 0)), 0, GameData.mastery_xp_for(GameData.MASTERY_MAX))
	_player_serial[id] = int(_player_serial.get(id, 0)) + 1
	var ang := randf() * TAU
	var pos := Vector3(cos(ang), 0, sin(ang)) * randf_range(4.0, 7.0) + Vector3(0, 0.2, 0)
	var look_in: Dictionary = info.get("look", {}) if typeof(info.get("look")) == TYPE_DICTIONARY else {}
	spawner.spawn({"t": "player", "id": id, "serial": _player_serial[id], "name": char_name,
		"level": lvl, "xp": maxi(int(info.get("xp", 0)), 0), "pos": pos, "facing": 0.0,
		"look": GameData.sanitize_look(look_in), "weapon": weapon, "trait": trait_id, "sigil": sigil,
		"stats": st, "stat_points": budget - spent, "parries": maxi(int(info.get("parries", 0)), 0), "mastery": mastery})
	print("[Shard] %s (Lv %d, %s) entered as peer %d" % [char_name, lvl, weapon, id])


func _on_peer_left(id: int) -> void:
	Net.ready_peers.erase(id)
	for p in players():
		if p.peer_id == id:
			p.queue_free()


## Monster camps of Floor 1: [kind, centre, count].
const CAMPS := [
	["boar", Vector3(-16, 0, -36), 2], ["boar", Vector3(18, 0, -46), 2], ["boar", Vector3(-40, 0, -28), 1],
	["boar", Vector3(42, 0, -34), 1],
	["slime", Vector3(-30, 0, -56), 3], ["sporecap", Vector3(30, 0, -64), 2],
	["wolf", Vector3(-12, 0, -78), 3], ["wolf", Vector3(36, 0, -86), 2],
	["thorn_slime", Vector3(-38, 0, -88), 2],
]


func _spawn_all_mobs() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var camps: Array = CAMPS
	for c in camps:
		for i in int(c[2]):
			var off := Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-3.5, 3.5))
			_spawn_mob(str(c[0]), (c[1] as Vector3) + off + Vector3(0, 0.3, 0))
	_spawn_mob("warden", ARENA_CENTER + Vector3(0, 0.3, -6))


func _spawn_mob(kind: String, pos: Vector3) -> void:
	_mob_serial += 1
	spawner.spawn({"t": "mob", "kind": kind, "node_name": "M%d" % _mob_serial, "pos": pos,
		"facing": 0.0 if GameData.MOBS[kind].get("boss", false) else randf() * TAU})


func players() -> Array[Player]:
	var out: Array[Player] = []
	if entities == null:
		return out
	for c in entities.get_children():
		if c is Player and not c.is_queued_for_deletion():
			out.append(c)
	return out


func mobs() -> Array[Mob]:
	var out: Array[Mob] = []
	for c in entities.get_children():
		if c is Mob and not c.is_queued_for_deletion():
			out.append(c)
	return out


func lock_candidates(me: Player) -> Array:
	var out: Array = []
	for c in entities.get_children():
		if c != me and c is Entity and not c.dead:
			out.append(c)
	return out


# ---------------------------------------------------------------- combat (server)

## Server: an attack reached hit idx. Melee hits everything in reach; ranged
## attacks launch projectiles or arrow rain toward aim (a world point, or ZERO
## for straight ahead). Returns how many targets a melee hit struck.
func resolve_attack(attacker: Entity, atk: Dictionary, idx := 0, aim := Vector3.ZERO) -> int:
	if atk.has("proj"):
		_fire(attacker, atk, idx, aim)
		return 0
	if atk.has("rain"):
		_start_rain(attacker, atk, aim)
		return 0
	if atk.has("meteor"):
		_start_meteor(attacker, atk, aim)
		return 0
	if atk.has("zap"):
		_chain_lightning(attacker, atk, aim)
		return 0
	if atk.has("heal"):
		_heal_around(attacker, atk)
		return 0
	if atk.has("nova"):
		_all(&"fx_nova", attacker.global_position, float(atk.nova.radius))
	var origin := attacker.global_position
	var fwd := attacker.forward()
	if atk.get("behind", false):
		fwd = -fwd
	origin += fwd * float(atk.get("offset", 0.0))
	var reach := float(atk.range)
	var ring_min := float(atk.get("ring_min", 0.0))
	var count := 0
	for c in entities.get_children():
		var t := c as Entity
		if t == null or t == attacker or t.dead or t.is_queued_for_deletion():
			continue
		if attacker is Mob and t is Mob:
			continue
		if not Entity.in_reach(origin, fwd, t.global_position, reach, float(atk.arc), t.hit_radius()):
			continue
		if ring_min > 0.0 and Vector2(t.global_position.x - origin.x, t.global_position.z - origin.z).length() < ring_min - t.hit_radius():
			continue
		_apply_hit(attacker, t, atk, idx)
		count += 1
	var s := attacker.scale_factor()
	# Fang Trio: a slice that cuts only air flies on as an air slash.
	if count == 0 and atk.has("air_slash"):
		var a: Dictionary = atk.air_slash
		var roll: float = [0.5, -0.5, 1.4][idx % 3]
		_spawn_proj(attacker, atk, "air_slash", origin + Vector3(0, 1.15 * s, 0) + fwd * 0.6, fwd, float(a.speed),
			float(a.range), float(a.radius), false, float(a.damage), idx, "violet", roll)
	# Earthsplitter: the ground splits forward in a line.
	if atk.has("fissure"):
		var f: Dictionary = atk.fissure
		_spawn_proj(attacker, atk, "fissure", origin + Vector3(0, 0.5, 0) + fwd * 1.2 * s, fwd, float(f.speed),
			float(f.range), float(f.radius), true, float(f.damage), idx, "gold")
	return count


## Server: one blow from attacker lands on t (charges and other hits that
## are not a swing in front of the attacker).
func hit_entity(attacker: Entity, t: Entity, atk: Dictionary) -> void:
	if t.dead or t.is_queued_for_deletion():
		return
	_apply_hit(attacker, t, atk)


func _pvp_allowed(a: Player, t: Player) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var t_protected := t.in_safe and t.combat_until < now and t.brand != GameData.Brand.BRANDED
	var a_protected := a.in_safe and a.combat_until < now
	return not t_protected and not a_protected


## src: where the blow came from (a projectile's position), for front, back
## and parry checks. Defaults to the attacker.
func _apply_hit(attacker: Entity, t: Entity, atk: Dictionary, idx := 0, src := Vector3.INF) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var dmg := float(atk.damage) * float(atk.get("_mult", 1.0))
	var from := attacker.global_position if src == Vector3.INF else src
	if attacker is Player:
		dmg *= attacker.damage_mult(atk, t)
	var cut_world: Vector3 = Basis(Vector3.UP, attacker.facing) * (atk.cut as Vector3)
	var to_src := from - t.global_position
	to_src.y = 0.0
	var hit_point := t.chest_point() + to_src.normalized() * 0.25 * t.scale_factor()
	var thrust: bool = atk.get("thrust", false)

	if t is Player:
		var tp := t as Player
		if tp.iframes:
			return
		if attacker is Player:
			if not _pvp_allowed(attacker, tp):
				return
		elif tp.in_safe:
			return
		var to_att := to_src
		var front := tp.forward().dot(to_att.normalized()) > 0.15
		if tp.guard == GameData.Guard.PARRY and front and not atk.get("multi", false) and not atk.get("unparryable", false):
			_all(&"fx_ring", tp.chest_point() + tp.forward() * 0.4, "parry")
			tp.parries += 1
			tp.send_feedback("parry_ok", GameData.ART_CHARGE_PER_PARRY)
			if tp.parries >= GameData.STILLWATER_PARRIES and tp.sigil == "":
				_award_sigil(tp, "stillwater")
			if tp.sigil == "stillwater":
				for m in mobs():
					if m.global_position.distance_to(tp.global_position) < 8.0:
						m.slow_until = now + 1.0
			attacker.opened_until = now + GameData.COUNTER_WINDOW
			if attacker is Mob:
				attacker.on_parried()
			elif attacker is Player:
				attacker.send_feedback("got_parried")
			return
		if tp.guard != GameData.Guard.NONE and front and tp.stamina > 1.0 and not atk.get("guard_break", false):
			var full := dmg
			dmg *= 1.0 - tp.block_reduction()
			_all(&"fx_ring", tp.chest_point() + tp.forward() * 0.45, "block")
			tp.send_feedback("blocked", full * GameData.BLOCK_STAMINA_PER_DAMAGE)
			if attacker is Player:
				attacker.send_feedback("landed", GameData.ART_CHARGE_PER_HIT * 0.5)
			_damage(attacker, tp, dmg)
			return

	var crit := false
	if attacker is Player:
		crit = atk.get("always_crit", false) or idx in atk.get("crit_hits", []) \
			or randf() < attacker.crit_chance() + float(atk.get("crit_bonus", 0.0))
		# Backstab: some dagger moves hit much harder from behind.
		var behind := t.forward().dot(to_src.normalized()) < -0.3
		if behind and atk.has("backstab"):
			dmg *= float(atk.backstab)
	if now < t.opened_until:
		dmg *= GameData.COUNTER_BONUS
		crit = true
	elif crit:
		dmg *= GameData.CRIT_MULT
	var strength := clampf(dmg / 45.0, 0.0, 1.0)
	_all(&"fx_hit", String(t.name), hit_point, cut_world, strength, crit, thrust)

	if attacker is Player:
		attacker.send_feedback("landed", GameData.ART_CHARGE_PER_HIT, "big" if float(atk.get("poise", 0)) >= 40.0 or crit else "")
		attacker.gain_mastery(GameData.MASTERY_XP_ART if atk.has("charge") else GameData.MASTERY_XP_HIT)
	if t is Mob:
		var m := t as Mob
		if atk.has("nova"):
			m.slow_until = now + float(atk.nova.slow)
		m.take_poise(float(atk.poise))
		if attacker is Player:
			m.contributors[attacker.peer_id] = float(m.contributors.get(attacker.peer_id, 0.0)) + dmg
			m.add_aggro(attacker)
	elif t is Player:
		var stagger := attacker is Mob or float(atk.get("poise", 0.0)) >= 20.0
		t.send_feedback("hurt", dmg, "stagger" if stagger else "")
	_damage(attacker, t, dmg)


func _damage(attacker: Entity, t: Entity, dmg: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if attacker is Player and t is Player:
		var a := attacker as Player
		var tp := t as Player
		a.combat_until = now + GameData.COMBAT_TIME
		tp.combat_until = now + GameData.COMBAT_TIME
		# First strike on a Clear player makes you an Aggressor. Self-defence never does.
		if tp.brand == GameData.Brand.CLEAR and a.brand != GameData.Brand.BRANDED:
			a.brand = GameData.Brand.AGGRESSOR
			a.aggressor_until = now + GameData.AGGRESSOR_TIME
		elif a.brand == GameData.Brand.AGGRESSOR:
			a.aggressor_until = now + GameData.AGGRESSOR_TIME
	t.last_attacker_name = attacker.entity_name
	t.hp = maxf(t.hp - dmg, 0.0)
	if t.hp <= 0.0:
		_kill(t, attacker)


func _kill(t: Entity, killer: Entity) -> void:
	t.dead = true
	t.hp = 0.0
	if t is Player:
		var tp := t as Player
		if killer is Player and tp.brand == GameData.Brand.CLEAR:
			killer.brand = GameData.Brand.BRANDED   # killing a Clear player brands you
		var cause := killer.entity_name
		if killer is Mob:
			cause = "Slain by %s" % killer.entity_name
		else:
			cause = "Slain by %s (player)" % killer.entity_name
		tp.send_feedback("died", 0.0, cause)
		_all(&"fx_banner", "%s has fallen" % tp.entity_name, 1)
		print("[Shard] %s died: %s" % [tp.entity_name, cause])
		get_tree().create_timer(3.5).timeout.connect(func():
			if is_instance_valid(tp):
				tp.queue_free())
	elif t is Mob:
		var m := t as Mob
		var xp: int = m.def.xp
		for pid in m.contributors:
			for p in players():
				if p.peer_id == pid and not p.dead:
					_give_xp(p, xp)
					p.gain_mastery(GameData.MASTERY_XP_KILL * (5 if m.is_boss else 1))
		if m.is_boss:
			_all(&"fx_banner", "%s defeated" % m.entity_name, 2)
			_boss_sigils(m, killer)
		var kind := m.kind
		var home := m.spawn_pos
		var respawn: float = m.def.respawn
		get_tree().create_timer(2.5).timeout.connect(func():
			if is_instance_valid(m):
				m.queue_free())
		get_tree().create_timer(respawn).timeout.connect(func(): _spawn_mob(kind, home))


func _give_xp(p: Player, amount: int) -> void:
	p.xp += amount
	var leveled := false
	while p.xp >= GameData.xp_to_next(p.level):
		p.xp -= GameData.xp_to_next(p.level)
		p.level += 1
		p.stat_points += GameData.STAT_POINTS_PER_LEVEL
		leveled = true
	if leveled:
		p.max_hp = GameData.max_hp_for_level(p.level, p.stat("vit"))
		p.hp = p.max_hp
		_all(&"fx_ring", p.global_position + Vector3(0, 1.0, 0), "level")
	p.send_feedback("xp", float(amount), "level" if leveled else "")


# ---------------------------------------------------------------- projectiles (server)

var _projectiles: Array = []
var _rains: Array = []
var _proj_serial := 0
var _client_proj := {}           # id -> visual state, on every peer


func _fire(attacker: Entity, atk: Dictionary, idx: int, aim: Vector3) -> void:
	var p: Dictionary = atk.proj
	var s := attacker.scale_factor()
	var origin := attacker.global_position + Vector3(0, 1.38 * s, 0) + attacker.forward() * 0.5
	match str(atk.get("hand", "")):
		"l":
			origin += attacker.forward().cross(Vector3.UP) * -0.28
		"staff":
			origin += Vector3(0, 0.25, 0) + attacker.forward() * 0.3
	var dir := attacker.forward()
	if aim != Vector3.ZERO:
		var to := aim - origin
		if to.length() > 1.0:
			dir = to.normalized()
	# Never aim far up or down, nor behind.
	var flat := Vector3(dir.x, 0, dir.z)
	if flat.length() < 0.3 or flat.normalized().dot(attacker.forward()) < 0.5:
		flat = attacker.forward()
		dir = flat
	dir.y = clampf(dir.y, -0.6, 0.6)
	dir = dir.normalized()
	var count := int(p.get("count", 1))
	var spread := float(p.get("spread", 0.0))
	var color := "accent" if atk.has("charge") else ("gold" if count > 1 or p.kind == "lance" else "white")
	match str(p.kind):
		"bolt":
			color = "violet"
		"fireball":
			color = "fire"
	for i in count:
		var yaw := deg_to_rad(spread * (float(i) - float(count - 1) * 0.5))
		_spawn_proj(attacker, atk, str(p.kind), origin, dir.rotated(Vector3.UP, yaw), float(p.speed), float(p.range),
			float(p.radius), p.get("pierce", false), 1.0, idx, color)


func _spawn_proj(owner: Entity, atk: Dictionary, kind: String, origin: Vector3, dir: Vector3, speed: float, travel: float,
		radius: float, pierce: bool, mult: float, idx: int, color: String, roll := 0.0) -> void:
	_proj_serial += 1
	var a := atk.duplicate()
	a["_mult"] = mult
	if kind == "air_slash":
		a.erase("backstab")
	var p: Dictionary = atk.get("proj", {})
	_projectiles.append({"id": _proj_serial, "owner": owner, "atk": a, "pos": origin, "dir": dir, "speed": speed,
		"left": travel, "radius": radius, "pierce": pierce, "hit": {}, "idx": idx, "kind": kind,
		"home": float(p.get("home", 0.0)) if kind in ["bolt"] else 0.0, "blast": float(p.get("blast", 0.0)) if kind == "fireball" else 0.0})
	_all(&"fx_proj", {"id": _proj_serial, "kind": kind, "pos": origin, "dir": dir, "speed": speed, "range": travel,
		"color": color, "roll": roll})


func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_step_projectiles(delta)
		_step_rains(delta)


func _step_projectiles(delta: float) -> void:
	if _projectiles.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for pr in _projectiles.duplicate():
		var owner: Entity = pr.owner if is_instance_valid(pr.owner) else null
		var step := minf(float(pr.speed) * delta, float(pr.left))
		if float(pr.home) > 0.0 and owner:
			pr.dir = _home_dir(owner, pr.pos, pr.dir, float(pr.home) * delta)
		var a: Vector3 = pr.pos
		var b: Vector3 = a + (pr.dir as Vector3) * step
		var end := owner == null
		var hit_any := false
		if pr.kind != "fissure" and not end:
			var q := PhysicsRayQueryParameters3D.create(a, b, 1)
			var wall := space.intersect_ray(q)
			if not wall.is_empty():
				b = wall.position
				end = true
		if owner:
			for c in entities.get_children():
				var t := c as Entity
				if t == null or t == owner or t.dead or t.is_queued_for_deletion() or pr.hit.has(t.name):
					continue
				if owner is Mob and t is Mob:
					continue
				var s := t.scale_factor()
				var pts := Geometry3D.get_closest_points_between_segments(a, b,
					t.global_position + Vector3(0, 0.25 * s, 0), t.global_position + Vector3(0, 1.6 * s, 0))
				if pts[0].distance_to(pts[1]) <= float(pr.radius) + t.hit_radius():
					pr.hit[t.name] = true
					hit_any = true
					_apply_hit(owner, t, pr.atk, int(pr.idx), a)
					if not pr.pierce:
						b = pts[0]
						end = true
						break
		pr.pos = b
		pr.left = float(pr.left) - step
		if pr.left <= 0.001:
			end = true
		if end:
			_projectiles.erase(pr)
			_all(&"fx_proj_end", int(pr.id), b, hit_any)
			if float(pr.blast) > 0.0 and owner:
				_blast(owner, pr.atk, b, float(pr.blast), pr.hit)


func _start_rain(attacker: Entity, atk: Dictionary, aim: Vector3) -> void:
	var r: Dictionary = atk.rain
	var at := _ground_spot(attacker, aim, float(r.distance), float(r.get("max", 18.0)))
	var t := Time.get_ticks_msec() / 1000.0
	_rains.append({"owner": attacker, "atk": atk, "pos": at, "radius": float(r.radius), "left": int(r.pulses),
		"next": t + float(r.delay), "interval": float(r.interval)})
	_all(&"fx_rain", at, float(r.radius), int(r.pulses), float(r.delay), float(r.interval))


func _step_rains(_delta: float) -> void:
	if _rains.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	for rn in _rains.duplicate():
		if not is_instance_valid(rn.owner):
			_rains.erase(rn)
			continue
		if now < float(rn.next):
			continue
		rn.next = float(rn.next) + float(rn.interval)
		rn.left = int(rn.left) - 1
		var owner: Entity = rn.owner
		for c in entities.get_children():
			var t := c as Entity
			if t == null or t == owner or t.dead or t.is_queued_for_deletion():
				continue
			if owner is Mob and t is Mob:
				continue
			var d := Vector2(t.global_position.x - rn.pos.x, t.global_position.z - rn.pos.z).length()
			if d <= float(rn.radius) + t.hit_radius() and absf(t.global_position.y - rn.pos.y) < 3.0:
				_apply_hit(owner, t, rn.atk, 0, (rn.pos as Vector3) + Vector3(0, 6, 0))
		if int(rn.left) <= 0:
			_rains.erase(rn)


## Bolts curve gently toward the closest foe ahead of them.
func _home_dir(owner: Entity, pos: Vector3, dir: Vector3, turn: float) -> Vector3:
	var best: Entity = null
	var best_d := 14.0
	for c in entities.get_children():
		var t := c as Entity
		if t == null or t == owner or t.dead or (owner is Mob and t is Mob) or not _hostile(owner, t):
			continue
		var to := t.chest_point() - pos
		var d := to.length()
		if d < best_d and dir.angle_to(to) < 0.6:
			best_d = d
			best = t
	if best == null:
		return dir
	var want := (best.chest_point() - pos).normalized()
	return dir.slerp(want, clampf(turn, 0.0, 1.0)).normalized()


## Can owner's spells hurt t? Players only hurt players where PvP is allowed.
func _hostile(owner: Entity, t: Entity) -> bool:
	if owner is Player and t is Player:
		return _pvp_allowed(owner, t)
	return not (owner is Mob and t is Mob)


## Fireball: everything near the burst takes the hit (scaled down at the edge).
func _blast(owner: Entity, atk: Dictionary, at: Vector3, radius: float, already: Dictionary) -> void:
	_all(&"fx_explode", at, radius)
	for c in entities.get_children():
		var t := c as Entity
		if t == null or t == owner or t.dead or already.has(t.name) or not _hostile(owner, t):
			continue
		var d := t.global_position.distance_to(at)
		if d <= radius + t.hit_radius():
			var a := atk.duplicate()
			a["_mult"] = float(atk.get("_mult", 1.0)) * lerpf(1.0, 0.6, clampf(d / radius, 0.0, 1.0))
			_apply_hit(owner, t, a, 0, at)


func _start_meteor(attacker: Entity, atk: Dictionary, aim: Vector3) -> void:
	var m: Dictionary = atk.meteor
	var at := _ground_spot(attacker, aim, float(m.distance), float(m.max))
	_all(&"fx_meteor", at, float(m.radius), float(m.delay))
	var owner_ref: WeakRef = weakref(attacker)
	get_tree().create_timer(float(m.delay)).timeout.connect(func():
		var o: Entity = owner_ref.get_ref()
		if o == null:
			return
		for c in entities.get_children():
			var t := c as Entity
			if t == null or t == o or t.dead or not _hostile(o, t):
				continue
			var d := Vector2(t.global_position.x - at.x, t.global_position.z - at.z).length()
			if d <= float(m.radius) + t.hit_radius() and absf(t.global_position.y - at.y) < 3.0:
				_apply_hit(o, t, atk, 0, at + Vector3(0, 4, 0)))


## A spot on the ground where the player aimed, within reach and ahead.
func _ground_spot(attacker: Entity, aim: Vector3, distance: float, max_dist: float) -> Vector3:
	var at := attacker.global_position + attacker.forward() * distance
	if aim != Vector3.ZERO:
		var flat := Vector3(aim.x - attacker.global_position.x, 0, aim.z - attacker.global_position.z)
		if flat.length() > max_dist:
			flat = flat.normalized() * max_dist
		if flat.length() > 1.5:
			at = attacker.global_position + flat
	at.y = attacker.global_position.y
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 6, 0), at + Vector3(0, -12, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		at = hit.position
	return at


## Chain Lightning: strikes the foe under the aim, then leaps to the next.
func _chain_lightning(attacker: Entity, atk: Dictionary, aim: Vector3) -> void:
	var ch: Dictionary = atk.zap
	var from := attacker.global_position + Vector3(0, 1.4, 0) + attacker.forward() * 0.5
	var first: Entity = null
	var best := INF
	var dir := (aim - from).normalized() if aim != Vector3.ZERO else attacker.forward()
	for c in entities.get_children():
		var t := c as Entity
		if t == null or t == attacker or t.dead or not _hostile(attacker, t):
			continue
		var to := t.chest_point() - from
		if to.length() > float(ch.range):
			continue
		var ang := dir.angle_to(to.normalized())
		if ang > 0.35:
			continue
		var score := ang * 30.0 + to.length()
		if score < best:
			best = score
			first = t
	var points := PackedVector3Array([from])
	if first == null:
		points.append(from + dir * minf(float(ch.range), 12.0))
		_all(&"fx_lightning", points)
		return
	var hit := {}
	var cur := first
	var mult := 1.0
	for j in int(ch.jumps) + 1:
		hit[cur.name] = true
		points.append(cur.chest_point())
		var a := atk.duplicate()
		a["_mult"] = mult
		_apply_hit(attacker, cur, a, 0, points[points.size() - 2])
		mult *= float(ch.falloff)
		var next: Entity = null
		var nd := float(ch.jump_range)
		for c in entities.get_children():
			var t := c as Entity
			if t == null or t == attacker or t.dead or hit.has(t.name) or not _hostile(attacker, t):
				continue
			var d := t.global_position.distance_to(cur.global_position)
			if d < nd:
				nd = d
				next = t
		if next == null:
			break
		cur = next
	_all(&"fx_lightning", points)


## Healing Light: the caster and every player near them.
func _heal_around(caster: Entity, atk: Dictionary) -> void:
	var h: Dictionary = atk.heal
	var power := 1.0
	if caster is Player:
		power = 1.0 + 0.03 * caster.stat("int")
	for p in players():
		if p.dead or p.global_position.distance_to(caster.global_position) > float(h.radius):
			continue
		if p != caster and caster is Player and (p.brand == GameData.Brand.BRANDED) != (caster.brand == GameData.Brand.BRANDED):
			continue
		p.hp = minf(p.hp + p.max_hp * float(h.amount) * power, p.max_hp)
		_all(&"fx_heal", p.global_position)


# ---------------------------------------------------------------- Sigils (server)

var shard_state_path := "user://shard_state.json"


func _shard_state() -> Dictionary:
	if FileAccess.file_exists(shard_state_path):
		var d = JSON.parse_string(FileAccess.open(shard_state_path, FileAccess.READ).get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			return d
	return {}


func _boss_sigils(boss: Mob, killer: Entity) -> void:
	# Floorbreaker: everyone who fought in the first clear of this floor on this Shard.
	var state := _shard_state()
	if not state.get("floor1_cleared", false):
		state["floor1_cleared"] = true
		state["floor1_first_clear"] = Time.get_datetime_string_from_system()
		var f := FileAccess.open(shard_state_path, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(state))
		for pid in boss.contributors:
			for p in players():
				if p.peer_id == pid and not p.dead and p.sigil == "":
					_award_sigil(p, "floorbreaker")
	# Rare drop for whoever landed the killing blow.
	if killer is Player and killer.sigil == "" and randf() < GameData.SIGIL_BOSS_DROP:
		_award_sigil(killer, ["lantern_heart", "skyrend"][randi() % 2])


func _award_sigil(p: Player, id: String) -> void:
	if p.sigil != "" or not GameData.SIGILS.has(id):
		return
	p.sigil = id
	p.send_feedback("sigil", 0.0, id)
	_all(&"fx_ring", p.global_position + Vector3(0, 1.0, 0), "level")
	_all(&"fx_banner", "%s awakened a Sigil: %s" % [p.entity_name, GameData.SIGILS[id].name], 2)
	print("[Shard] %s earned Sigil %s" % [p.entity_name, id])


# ---------------------------------------------------------------- effects (all peers)

## Send an effect to every loaded peer (and run it here unless dedicated).
func _all(method: StringName, a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null,
		e: Variant = null, f: Variant = null) -> void:
	var args: Array = [a, b, c, d, e, f]
	var argc: int = get_method_argument_count(method)
	args.resize(argc)
	for pid in Net.ready_peers:
		callv("rpc_id", [pid, method] + args)
	if not Net.dedicated:
		callv(method, args)

@rpc("authority", "call_remote", "unreliable")
func fx_hit(target_name: String, point: Vector3, cut: Vector3, strength: float, crit: bool, thrust: bool) -> void:
	if Net.dedicated:
		return
	var t := entities.get_node_or_null(NodePath(target_name)) as Node3D
	if t == null:
		return
	Fx.slash_trail(t, point, cut, strength, crit, thrust)
	if t is Entity and t.model:
		t.model.hit_flash()
		if t.model.has_method("hit_pause"):
			t.model.hit_pause(0.05 + 0.06 * strength)
	Sfx.play("hit_big" if strength > 0.6 or crit else "hit", point, 0.0)
	if not thrust:
		Sfx.play("slice", point, -6.0)
	Fx.sparks(entities, point, Color(1.0, 0.45, 0.25), 10, 3.5, 0.3)
	if hud:
		hud.on_hit_event(t, point)


@rpc("authority", "call_remote", "unreliable")
func fx_ring(pos: Vector3, kind: String) -> void:
	if Net.dedicated:
		return
	Fx.ring(entities, pos, kind)
	if kind == "block":
		Sfx.play("block", pos)
		Fx.sparks(entities, pos, Color(0.8, 0.82, 0.86), 12, 3.0, 0.3)


@rpc("authority", "call_remote", "reliable")
func fx_banner(text: String, style: int) -> void:
	if hud:
		hud.banner(text, style)


@rpc("authority", "call_remote", "reliable")
func fx_proj(info: Dictionary) -> void:
	if Net.dedicated:
		return
	var col := _fx_color(str(info.get("color", "white")))
	var node := Vfx.projectile(str(info.kind), col)
	entities.add_child(node)
	var dir: Vector3 = info.dir
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	node.global_transform = Transform3D(Basis.looking_at(dir, up).rotated(dir, float(info.get("roll", 0.0))), info.pos)
	_client_proj[int(info.id)] = {"node": node, "pos": info.pos, "dir": dir, "speed": float(info.speed),
		"left": float(info.range), "kind": str(info.kind), "color": col, "spike": 0.0}
	if info.kind == "fissure":
		Vfx.spike(entities, Vector3(info.pos.x, info.pos.y - 0.5, info.pos.z), col)


@rpc("authority", "call_remote", "reliable")
func fx_proj_end(id: int, pos: Vector3, hit: bool) -> void:
	if Net.dedicated:
		return
	var p: Dictionary = _client_proj.get(id, {})
	_client_proj.erase(id)
	if p.is_empty():
		return
	if is_instance_valid(p.node):
		p.node.queue_free()
	if not hit and p.kind != "fissure":
		Fx.sparks(entities, pos, p.color, 6, 2.5, 0.25)


@rpc("authority", "call_remote", "unreliable")
func fx_explode(pos: Vector3, radius: float) -> void:
	if Net.dedicated:
		return
	Vfx.explosion(entities, pos, radius, Vfx.color_of("fire"))
	Sfx.play("explosion", pos, 2.0)


@rpc("authority", "call_remote", "unreliable")
func fx_nova(pos: Vector3, radius: float) -> void:
	if Net.dedicated:
		return
	Vfx.nova(entities, pos, radius, Vfx.color_of("ice"))


@rpc("authority", "call_remote", "unreliable")
func fx_heal(pos: Vector3) -> void:
	if Net.dedicated:
		return
	Vfx.heal_at(entities, pos, Vfx.color_of("green"))


@rpc("authority", "call_remote", "unreliable")
func fx_lightning(points: PackedVector3Array) -> void:
	if Net.dedicated:
		return
	for i in range(1, points.size()):
		Vfx.lightning(entities, points[i - 1], points[i], Vfx.color_of("lightning"))
	Sfx.play("lightning", points[points.size() - 1], 2.0)


@rpc("authority", "call_remote", "reliable")
func fx_meteor(pos: Vector3, radius: float, delay: float) -> void:
	if Net.dedicated:
		return
	Vfx.meteor(entities, pos, radius, delay, Vfx.color_of("fire"))


@rpc("authority", "call_remote", "reliable")
func fx_rain(pos: Vector3, radius: float, pulses: int, delay: float, interval: float) -> void:
	if Net.dedicated:
		return
	Vfx.rain(entities, pos, radius, pulses, delay, interval, _fx_color("accent"))


func _fx_color(key: String) -> Color:
	match key:
		"gold":
			return Color(1.0, 0.8, 0.38)
		"violet":
			return Color(0.72, 0.5, 1.0)
		"accent":
			return GameData.UI_ACCENT
		"fire":
			return Vfx.color_of("fire")
	return Color(0.9, 0.95, 1.0)


## Move projectile visuals between the server's start and end events.
func _step_client_proj(delta: float) -> void:
	for id in _client_proj.keys():
		var p: Dictionary = _client_proj[id]
		if not is_instance_valid(p.node):
			_client_proj.erase(id)
			continue
		var step := minf(float(p.speed) * delta, maxf(float(p.left), 0.0))
		p.pos = (p.pos as Vector3) + (p.dir as Vector3) * step
		p.left = float(p.left) - step
		p.node.global_position = p.pos
		if p.kind == "fissure":
			p.spike = float(p.spike) + step
			if p.spike >= 0.75:
				p.spike = 0.0
				Vfx.spike(entities, (p.pos as Vector3) - Vector3(0, 0.5, 0), p.color)
		if float(p.left) <= 0.0:
			# Waiting for the server's end event; give up if it never comes.
			p["idle"] = float(p.get("idle", 0.0)) + delta
			if float(p.idle) > 0.8:
				p.node.queue_free()
				_client_proj.erase(id)
