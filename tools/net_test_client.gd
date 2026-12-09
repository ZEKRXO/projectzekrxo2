extends SceneTree
## Joins a local dedicated Shard and checks replication, a networked hit and a
## wardrobe change seen through the server:
##   godot --headless --path . -- --server --port 24691   (in another terminal)
##   godot --headless --path . --script res://tools/net_test_client.gd

var _started := false
var _t0 := 0
var _phase := 0
var _mob_name := ""
var _hp0 := 0.0
var _mob_count := -1
var _count_since := 0


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		var profile := root.get_node("Profile")
		profile.path = "user://profile_net_test.json"
		profile.character = {}
		profile.create_character("NetTester")
		profile.wardrobe = {"owned": ["headband_red", "scarf_sky"], "worn": {"head": "headband_red"}}
		root.get_node("Net").join("127.0.0.1", 24691)
		_t0 = Time.get_ticks_msec()
	var w := current_scene
	var elapsed := Time.get_ticks_msec() - _t0
	if _phase == 0 and elapsed > 3000:
		# The client builds the floor too, so give it a while on a busy machine.
		var ready: bool = w != null and w.has_method("players") and w.players().filter(func(p): return p.is_local()).size() == 1 \
			and w.mobs().size() >= 9
		# Wait until the Shard has finished sending its monsters (the count holds
		# still for a moment), so the hit doesn't race a busy server.
		if ready:
			var n: int = w.mobs().size()
			if n != _mob_count:
				_mob_count = n
				_count_since = elapsed
			ready = elapsed - _count_since > 1500
		if not ready and elapsed < 25000:
			return false
		if w == null or not w.has_method("players"):
			return _done(false, "world not loaded")
		var ps: Array = w.players()
		var mine := ps.filter(func(p): return p.is_local())
		print("[net] players=%d local=%d mobs=%d (after %.1f s)" % [ps.size(), mine.size(), w.mobs().size(), elapsed / 1000.0])
		if mine.size() != 1 or w.mobs().size() < 9:
			return _done(false, "replication")
		var me = mine[0]
		var dressed: bool = me.cosmetics == {"head": "headband_red"} and me.model.parts["cos_headband"].visible
		print("[net] joined wearing %s" % str(me.cosmetics))
		if not dressed:
			return _done(false, "cosmetics worn at join")
		var boars: Array = w.mobs().filter(func(m): return m.kind == "boar")
		if boars.is_empty():
			return _done(false, "a boar to hit")
		var boar = boars[0]
		_mob_name = boar.name
		_hp0 = boar.hp
		# Teleport next to a boar, face it and send a heavy hit to the server.
		# net_pos is where the server has it (the copy may still be gliding there).
		me.global_position = boar.net_pos + Vector3(0, 0, 1.6)
		me.net_pos = me.global_position
		me.facing = 0.0
		_phase = 1
		_t0 = Time.get_ticks_msec() - 3000
	elif _phase == 1 and elapsed > 3400:
		var me = w.players().filter(func(p): return p.is_local())[0]
		me._send_hit("sp", 0)
		_phase = 2
	elif _phase == 2 and elapsed > 4600:
		var boar = w.entities.get_node_or_null(NodePath(_mob_name))
		var hp: float = boar.hp if boar else -1.0
		print("[net] boar hp %d -> %d (server-applied, replicated)" % [_hp0, hp])
		if boar == null or hp >= _hp0:
			return _done(false, "networked hit")
		print("[net] networked hit: PASS")
		var me = w.players().filter(func(p): return p.is_local())[0]
		me.request_cosmetics({"neck": "scarf_sky"})
		_phase = 3
	elif _phase == 3 and elapsed > 6200:
		var me = w.players().filter(func(p): return p.is_local())[0]
		print("[net] now wearing %s" % str(me.cosmetics))
		return _done(me.cosmetics == {"neck": "scarf_sky"} and me.model.parts["cos_scarf"].visible
			and not me.model.parts["cos_headband"].visible, "wardrobe change through the server")
	return false


func _done(ok: bool, what: String) -> bool:
	print("[net] %s: %s" % [what, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
	return false
