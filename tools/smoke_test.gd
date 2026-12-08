extends SceneTree
## Headless smoke test: godot --headless --path . --script res://tools/smoke_test.gd
## Hosts a Shard, spawns a character, fights an Ashen Husk to the death, then
## lets one kill the player and checks that permadeath wiped the character.

var _frame := 0
var _step := 0
var _world: Node
var _fails := 0
var _started := false
var _t3 := 0


func _initialize() -> void:
	print("[smoke] starting")


func _start() -> void:
	var profile := root.get_node("Profile")
	profile.path = "user://profile_smoke_test.json"   # never touch the real profile
	profile.character = {}
	profile.fallen = []
	profile.create_character("Tester")
	root.get_node("Net").host(24690)


func _check(cond: bool, what: String) -> void:
	if cond:
		print("[smoke] ok   ", what)
	else:
		_fails += 1
		print("[smoke] FAIL ", what)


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
				_step = 1
		1:
			var p = _world.players()[0]
			var husk = null
			for m in _world.mobs():
				if m.kind == "husk":
					husk = m
					break
			# Put the player outside town, facing the husk, and swing until it dies.
			p.global_position = husk.global_position + Vector3(0, 0, 1.6)
			p.net_pos = p.global_position
			p.facing = 0.0
			p.in_safe = false
			var hp0: float = husk.hp
			var swings := 0
			while not husk.dead and swings < 60:
				_world.resolve_attack(p, root.get_node("GameData").PLAYER_ATTACKS["heavy"])
				swings += 1
			_check(husk.hp < hp0, "player damages husk")
			_check(husk.dead, "husk dies after %d heavy hits" % swings)
			_check(p.xp > 0 or p.level > 1, "xp awarded (%d)" % p.xp)
			# Parry: a single-hit mob attack against a parrying player does nothing.
			var husk2 = null
			for m in _world.mobs():
				if m.kind == "husk" and not m.dead:
					husk2 = m
					break
			p.global_position = husk2.global_position + husk2.forward() * 1.5
			p.facing = husk2.facing + PI
			p.guard = 2
			var hpb: float = p.hp
			var atks: Dictionary = husk2.def.attacks
			_world.resolve_attack(husk2, atks["slash"])
			_check(is_equal_approx(p.hp, hpb), "parry negates a single hit")
			_world.resolve_attack(husk2, atks["flurry"])
			_check(p.hp < hpb, "multi-hit attacks can't be parried")
			p.guard = 1
			var hpc: float = p.hp
			_world.resolve_attack(husk2, atks["slash"])
			_check(p.hp < hpc and p.hp > hpc - 30.0 * 0.5, "block reduces damage")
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
