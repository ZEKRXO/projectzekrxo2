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
var _bag_t := 0
var _bag_phase := 0
var _hp_low := 0.0
var _aur0 := 0


func _initialize() -> void:
	print("[smoke] starting")


func _start() -> void:
	var profile := root.get_node("Profile")
	profile.path = "user://profile_smoke_test.json"   # never touch the real profile
	profile.character = {}
	profile.fallen = []
	profile.trait_id = "monster_hunter"
	profile.wardrobe = {"owned": [], "worn": {}}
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
				_at_ease(ps[0])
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
					_step = 8
		8:
			_bag_and_hollow(_world.players()[0])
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
				_check("scarf_red" in profile.wardrobe.owned, "the wardrobe survives death")
				var bag_left := false
				for c in _world.entities.get_children():
					if _is_loot(c) and c.tier == 9:
						bag_left = true
				_check(bag_left, "a fallen character leaves their belongings on the ground")
				_step = 3
				_t3 = Time.get_ticks_msec()
		3:
			if Time.get_ticks_msec() - _t3 > 4500:
				_check(_world.players().size() == 0, "dead player removed from the world")
				print("[smoke] done, %d failure(s)" % _fails)
				quit(1 if _fails > 0 else 0)
	return false


## Out of a fight the weapon rides on the back; a swing brings it to hand,
## and a quiet spell puts it away again.
func _at_ease(p) -> void:
	var m = p.model
	_check(not m.armed and m._weapon_r.get_parent().name == "Back", "out of a fight the sword rides on the back")
	p._play_anim("a:l0")
	_check(m.armed and m._weapon_r.get_parent().name == "HandR", "a swing draws it at once")
	p._vis = {}
	m.stop_action(0.0)
	m._update_actions(1.0)
	p._calm_t = 100.0
	p._feed_model(0.02)
	m._update_ease(0.7)
	_check(not m.armed and m._weapon_r.get_parent().name == "Back", "a quiet spell puts it away again")


# Classes are looked up at run time: this script compiles before the
# autoloads exist, and those classes use them.
func _is_loot(c: Node) -> bool:
	return c.get_script() == load("res://scripts/world/loot_drop.gd")


func _loot_near(at: Vector3, r := 3.0) -> Node:
	for c in _world.entities.get_children():
		if _is_loot(c) and not c.is_queued_for_deletion() and c.global_position.distance_to(at) < r:
			return c
	return null


func _slot_of(p, id: String) -> int:
	for i in p.inv.size():
		if not p.inv[i].is_empty() and p.inv[i].id == id:
			return i
	return -1


## Bag, loot, draughts, the shop, dropping things and the Hollow's first gate.
func _bag_and_hollow(p) -> void:
	var gd := root.get_node("GameData")
	var dg = load("res://scripts/world/dungeon.gd")
	var st = load("res://scripts/world/settlements.gd")
	var now := Time.get_ticks_msec()
	match _bag_phase:
		0:
			_check(p.count_of("potion") == 3 and p.aur == gd.START_AUR, "new character starts with 3 draughts and %d Aur" % gd.START_AUR)
			var wi: int = p.find_uid(p.weapon_uid)
			_check(wi >= 0 and p.inv[wi].id == "sword", "the starting sword is in the bag and in hand")
			var boar = _live_husk("boar")
			var at: Vector3 = boar.global_position
			boar.contributors[p.peer_id] = 1.0
			_world._kill(boar, p)
			var drop = _loot_near(at)
			_check(drop != null and drop.owner_peer == p.peer_id, "a slain boar drops loot for its killer")
			_aur0 = p.aur
			if drop:
				p.global_position = drop.global_position
				p.net_pos = p.global_position
			_bag_t = now
			_bag_phase = 1
		1:
			if now - _bag_t < 500:
				return
			_check(p.aur > _aur0, "walking over the drop picks it up (%d -> %d Aur)" % [_aur0, p.aur])
			# A draught heals over a few seconds.
			p.hp = p.max_hp * 0.3
			_hp_low = p.hp
			# (The boar may have dropped a draught of its own, so count from here.)
			var pots: int = p.count_of("potion")
			p.srv_use("potion")
			_check(p.count_of("potion") == pots - 1, "drinking uses up a draught")
			# The shop: buy, equip, sell.
			var sp: Vector2 = load("res://scripts/world/layout.gd").shop_pos()
			p.global_position = Vector3(sp.x - 1.5, 2.3, sp.y)
			p.net_pos = p.global_position
			p.aur = 500
			p.srv_buy("bow")
			var bi := _slot_of(p, "bow")
			_check(bi >= 0 and p.aur == 500 - int(gd.ITEMS["bow"].price), "the Provisioner sells a bow")
			if bi >= 0:
				p.srv_equip(int(p.inv[bi].u))
			_check(p.weapon_kind == "bow", "a bow from the bag can be drawn")
			p.srv_sell(bi)
			_check(_slot_of(p, "bow") == 0 or p.weapon_kind == "bow", "the weapon in hand can't be sold")
			var si := _slot_of(p, "sword")
			p.srv_equip(int(p.inv[si].u))
			var before: int = p.aur
			p.srv_sell(_slot_of(p, "bow"))
			_check(_slot_of(p, "bow") < 0 and p.aur > before, "selling a bow pays out (%d Aur)" % (p.aur - before))
			# The wardrobe: a cosmetic bought here is the account's; only owned
			# ones can be worn, and pieces that clash don't go on together.
			var prof := root.get_node("Profile")
			var aur0: int = p.aur
			p.srv_buy_cosmetic("scarf_red")
			_check("scarf_red" in p.owned_cosmetics and "scarf_red" in prof.wardrobe.owned
				and p.aur == aur0 - int(gd.COSMETICS["scarf_red"].price), "the Provisioner sells a scarf into the wardrobe")
			p.request_cosmetics({"neck": "scarf_red", "outer": "coat_midnight"})
			_check(p.cosmetics == {"neck": "scarf_red"} and prof.wardrobe.worn == {"neck": "scarf_red"},
				"only cosmetics you own can be worn")
			_check(p.model.parts["cos_scarf"].visible and not p.model.parts["cos_coat"].visible, "the scarf shows on the body")
			p.owned_cosmetics.append("coat_midnight")
			p.srv_set_cosmetics({"neck": "scarf_red", "outer": "coat_midnight"})
			_check(p.cosmetics == {"outer": "coat_midnight"}, "a long coat and a scarf don't go on together")
			p.srv_set_cosmetics({"neck": "scarf_red"})
			# Dropping: lands at your feet, not picked straight back up.
			var pi := _slot_of(p, "potion")
			p.srv_drop(pi)
			_check(p.count_of("potion") == 0 and _loot_near(p.global_position) != null, "a dropped stack lies on the ground")
			_bag_t = now
			_bag_phase = 2
		2:
			if now - _bag_t < 3400:
				return
			_check(p.hp > _hp_low + p.max_hp * 0.3, "the draught healed (%d -> %d)" % [int(_hp_low), int(p.hp)])
			_check(p.count_of("potion") == 0, "your own drop isn't picked straight back up")
			# Into the Hollow through the archway behind the falls.
			p.global_position = st.dungeon_door
			p.net_pos = p.global_position
			_world.on_interact(p, "hollow")
			_check(dg.contains(p.global_position), "the archway leads into the Hollow")
			_check(not _world.gates_open[0], "the Hall of Roots' gate starts sealed")
			var n := 0
			for m in _world.mobs():
				if m.room == 0 and not m.dead:
					m.contributors[p.peer_id] = 1.0
					_world._kill(m, p)
					n += 1
			_check(n == 4, "the Hall of Roots holds 4 monsters (%d)" % n)
			_bag_t = now
			_bag_phase = 3
		3:
			if now - _bag_t < 800:
				return
			_check(_world.gates_open[0] and not _world.gates_open[1], "clearing the hall opens its gate, and only that one")
			var boss_here := false
			for m in _world.mobs():
				if m.is_boss and m.room == 2 and dg.contains(m.global_position):
					boss_here = true
			_check(boss_here, "the Warden waits in the Hollow, not the open floor")
			p.global_position = dg.ORIGIN + dg.EXIT
			p.net_pos = p.global_position
			_world.on_interact(p, "hollow_exit")
			_check(not dg.contains(p.global_position) and p.global_position.distance_to(st.dungeon_door) < 8.0,
				"the way back leads out by the spring")
			p.hp = p.max_hp
			p.global_position = Vector3(0, 2.3, 4)
			p.net_pos = p.global_position
			_step = 1
