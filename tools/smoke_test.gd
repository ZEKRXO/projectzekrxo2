extends SceneTree
## Headless smoke test: godot --headless --path . --script res://tools/smoke_test.gd
## Hosts a Shard, spawns a character, fights a Tusked Boar to the death, lets
## the monster AI attack, then lets a boar kill the player and checks that
## permadeath wiped the character.

var _frame := 0
var _step := 0
var _world: Node
var _fails := 0
var _started := false
var _t3 := 0
var _rain_husk: Node = null
var _rain_hp := 0.0
var _after_specials := false
var _p_saved: Node = null
var _ai_t0 := 0
var _ai_hp := 0.0
var _ai_max := 0.0
var _ai_seen := {}


func _initialize() -> void:
	print("[smoke] starting")


func _start() -> void:
	var profile := root.get_node("Profile")
	profile.path = "user://profile_smoke_test.json"   # never touch the real profile
	profile.character = {}
	profile.fallen = []
	profile.trait_id = "monster_hunter"
	profile.create_character("Tester", {}, "sword")
	root.get_node("Net").host(24690)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("[smoke] ok   ", what)
	else:
		_fails += 1
		print("[smoke] FAIL ", what)


func _live_husk(kind := "boar") -> Node:
	for m in _world.mobs():
		if m.kind == kind and not m.dead:
			return m
	return null


func _fly(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_world._step_projectiles(0.02)
		t += 0.02


func _ranged_and_specials(p) -> void:
	var gd := root.get_node("GameData")
	# Crossing Edge: the second cut always crits.
	var h = _live_husk()
	p.global_position = h.global_position + Vector3(0, 0, 1.6)
	p.facing = 0.0
	var sp: Dictionary = gd.attack_def("sword", "sp")
	var before: float = h.hp
	var opened: bool = Time.get_ticks_msec() / 1000.0 < h.opened_until
	_world._apply_hit(p, h, sp, 1)
	var want: float = float(sp.damage) * p.damage_mult(sp, h) * (gd.COUNTER_BONUS if opened else gd.CRIT_MULT)
	_check(absf((before - h.hp) - want) < 0.5 or h.dead, "Crossing Edge's second cut always crits")
	# Any weapon can be picked up, whatever the trait.
	p.srv_set_weapon("bow")
	_check(p.weapon_kind == "bow", "swapped to the bow")
	# Bow: an arrow flies and hits the husk ahead.
	h = _live_husk()
	p.global_position = h.global_position + Vector3(0, 0, 9.0)
	p.facing = 0.0
	before = h.hp
	_world.resolve_attack(p, gd.attack_def("bow", "l0"), 0, h.chest_point())
	_check(_world._projectiles.size() == 1, "bow shot launches an arrow")
	_fly(0.6)
	_check(h.hp < before or h.dead, "arrow hits a boar 9 m away")
	_check(_world._projectiles.is_empty(), "arrow is gone after hitting")
	_world.resolve_attack(p, gd.attack_def("bow", "sp"), 0, Vector3.ZERO)
	_check(_world._projectiles.size() == 3, "Tri-Shot looses three arrows")
	_fly(1.2)
	# Dagger: Fang Trio slices that miss fly on as air slashes.
	p.srv_set_weapon("dagger")
	var terrain = load("res://scripts/world/terrain.gd")
	p.global_position = Vector3(40, terrain.height_at(40.0, 90.0) + 0.3, 90)
	p.facing = PI * 0.5
	var n: int = _world.resolve_attack(p, gd.attack_def("dagger", "sp"), 0)
	_check(n == 0 and _world._projectiles.size() == 1 and _world._projectiles[0].kind == "air_slash",
		"Fang Trio slice that misses becomes an air slash")
	_fly(1.0)
	# Greatsword: Earthsplitter sends a fissure forward.
	p.srv_set_weapon("greatsword")
	_world.resolve_attack(p, gd.attack_def("greatsword", "sp"), 0)
	_check(_world._projectiles.size() == 1 and _world._projectiles[0].kind == "fissure", "Earthsplitter splits the ground forward")
	_fly(1.0)
	# Arrow Rain: checked a moment later (step 5).
	p.srv_set_weapon("bow")
	_rain_husk = _live_husk()
	p.global_position = _rain_husk.global_position + Vector3(0, 0, 8.0)
	p.facing = 0.0
	_rain_hp = _rain_husk.hp
	_world.resolve_attack(p, gd.attack_def("bow", "a1"), 0, _rain_husk.chest_point())
	_check(_world._rains.size() == 1, "Arrow Rain marks a zone")
	p.srv_set_weapon("sword")
	_t3 = Time.get_ticks_msec()
	_step = 5


func _parry_and_death(p) -> void:
	# Parry: a single-hit mob attack against a parrying player does nothing.
	var husk2 = _live_husk("boar")
	p.global_position = husk2.global_position + husk2.forward() * 1.5
	p.facing = husk2.facing + PI
	p.guard = 2
	var hpb: float = p.hp
	var atks: Dictionary = husk2.def.attacks
	atks = atks.duplicate()
	atks["slash"] = atks["gore"]
	atks["flurry"] = root.get_node("GameData").MOBS["wolf"].attacks["frenzy"]
	_world.resolve_attack(husk2, atks["slash"])
	_check(is_equal_approx(p.hp, hpb), "parry negates a single hit")
	_world.resolve_attack(husk2, atks["flurry"])
	_check(p.hp < hpb, "multi-hit attacks can't be parried")
	p.guard = 1
	var hpc: float = p.hp
	_world.resolve_attack(husk2, atks["slash"])
	_check(p.hp < hpc and p.hp > hpc - float(atks["slash"].damage) * 0.5, "block reduces damage")
	p.guard = 0
	p.iframes = true
	var hpd: float = p.hp
	_world.resolve_attack(husk2, atks["slash"])
	_check(is_equal_approx(p.hp, hpd), "dodge i-frames avoid damage")
	p.iframes = false
	# Safe zone protects from mobs
	p.in_safe = true
	_world.resolve_attack(husk2, atks["slash"])
	_check(is_equal_approx(p.hp, hpd), "safe zone protects")
	p.in_safe = false
	var hits := 0
	while not p.dead and hits < 40:
		_world.resolve_attack(husk2, atks["slash"])
		hits += 1
	_check(p.dead, "player dies after %d hits" % hits)
	_step = 2
	_frame = 0


func _process(_delta: float) -> bool:
	_frame += 1
	if not _started:
		_started = true
		_start()
	_world = current_scene
	if _world == null or not _world.has_method("players"):
		return false
	match _step:
		0:
			if _frame > 10:
				var ps: Array = _world.players()
				_check(ps.size() == 1, "player spawned")
				_check(_world.mobs().size() >= 9, "mobs spawned (%d)" % _world.mobs().size())
				var kinds := {}
				for m in _world.mobs():
					kinds[m.kind] = true
				_check(kinds.size() >= 6, "monster kinds out in the world: %s" % ", ".join(kinds.keys()))
				_step = 7
		1:
			if _after_specials:
				_parry_and_death(_world.players()[0])
				return false
			var p = _world.players()[0]
			var husk = _live_husk("boar")
			# Put the player outside town, facing the husk, and swing until it dies.
			p.global_position = husk.global_position + Vector3(0, 0, 1.6)
			p.net_pos = p.global_position
			p.facing = 0.0
			p.in_safe = false
			var hp0: float = husk.hp
			var swings := 0
			while not husk.dead and swings < 60:
				_world.resolve_attack(p, root.get_node("GameData").attack_def("sword", "sp"))
				swings += 1
			_check(husk.hp < hp0, "player damages a boar")
			_check(husk.dead, "boar dies after %d heavy hits" % swings)
			_check(p.xp > 0 or p.level > 1, "xp awarded (%d)" % p.xp)
			var gd := root.get_node("GameData")
			var moves_s: Script = load("res://scripts/combat/moves.gd")
			var mob_s: Script = load("res://scripts/mobs/mob.gd")
			for w in gd.WEAPON_ORDER:
				var ok := true
				var keys := ["sp", "a0", "a1", "a2", "a3"]
				for i in (gd.WEAPONS[w].light as Array).size():
					keys.append("l%d" % i)
				for k in keys:
					ok = ok and not gd.attack_def(w, k).is_empty() and not moves_s.timeline(w, k).is_empty()
				_check(ok, "%s has a combo, R attack and 4 Arts with timelines" % w)
			var mob_ok := true
			for mk in gd.MOBS:
				for ak in gd.MOBS[mk].attacks:
					var tl: Dictionary = mob_s.timeline(mk, ak)
					var a: Dictionary = gd.MOBS[mk].attacks[ak]
					mob_ok = mob_ok and float(tl.end) > 0.3 and (not (tl.hits as Array).is_empty() or a.has("charge"))
			_check(mob_ok, "every monster attack has a wind-up and a hit (or a charge)")
			_check(p.trait_id == "monster_hunter" and p.damage_mult({}, husk) > 1.19, "trait boosts damage vs mobs")
			# Stat points: level up and spend one on VIT
			_world._give_xp(p, 200)
			_check(p.level >= 2 and p.stat_points >= 3, "level up grants stat points (%d)" % p.stat_points)
			var hp_before: float = p.max_hp
			p.srv_add_stat("vit")
			_check(p.stat("vit") == 1 and p.max_hp > hp_before, "VIT raises max HP")
			# Floorbreaker for the first Warden clear on this Shard
			_world.shard_state_path = "user://shard_state_smoke_test.json"
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_world.shard_state_path))
			var boss = null
			for m in _world.mobs():
				if m.is_boss:
					boss = m
			boss.contributors[p.peer_id] = 1.0
			_world._kill(boss, p)
			_check(p.sigil == "floorbreaker", "first boss clear awards Floorbreaker")
			_check(int(p.mastery.get("sword", 0)) > 0, "sword hits build sword mastery (%d xp)" % int(p.mastery.get("sword", 0)))
			_ranged_and_specials(p)

		7:
			# Walk into a wolf den and let the AI do its thing for a few seconds.
			var p = _world.players()[0]
			var wolf = _live_husk("wolf")
			if _ai_t0 == 0:
				_ai_t0 = Time.get_ticks_msec()
				_ai_max = p.max_hp
				p.max_hp = 5000.0
				p.hp = 5000.0
				_ai_hp = p.hp
				p.global_position = wolf.global_position + wolf.forward() * 3.0 + Vector3(0, 0.3, 0)
				p.net_pos = p.global_position
			else:
				for m in _world.mobs():
					if m.state in ["attack", "charge", "circle"]:
						_ai_seen[m.kind + ":" + m.state] = true
				if Time.get_ticks_msec() - _ai_t0 > 4500:
					_check(p.hp < _ai_hp, "wolves attack a player in their den (%d damage)" % int(_ai_hp - p.hp))
					_check(_ai_seen.size() > 0, "monster AI states seen: %s" % ", ".join(_ai_seen.keys()))
					p.max_hp = _ai_max
					p.hp = _ai_max
					p.global_position = Vector3(0, 2.3, 4)
					p.net_pos = p.global_position
					_step = 1
		5:
			# Arrow Rain pulses land over the next second or so.
			if Time.get_ticks_msec() - _t3 > 1800:
				_check(_rain_husk.hp < _rain_hp, "arrow rain hits what stands under it")
				_step = 1
				_after_specials = true
		2:
			if _frame > 5:
				var profile := root.get_node("Profile")
				_check(not profile.has_character(), "permadeath wiped the character")
				_check(profile.fallen.size() == 1 and profile.fallen[0].name == "Tester", "memorial added to Fallen wall")
				_step = 3
				_t3 = Time.get_ticks_msec()
		3:
			if Time.get_ticks_msec() - _t3 > 4500:
				_check(_world.players().size() == 0, "dead player removed from the world")
				print("[smoke] done, %d failure(s)" % _fails)
				quit(1 if _fails > 0 else 0)
	return false
