class_name Moves
## Turns a move's timing numbers (GameData.WEAPONS) into what the game runs:
## the clip segments with their time warps, the hit times and the windows for
## chaining, cancelling and the end.
##
## A move names its clip and the clip time of the impact ("ic"), then says how
## long the wind-up ("wind") and the follow-through ("follow") take in game
## time. The last stretch of the swing before the impact ("swing" clip
## seconds) always plays at "snap" speed, so a slow, readable wind-up still
## ends in a sharp cut. A move can also be a sequence of such segments
## ("seq"), each with its own clip.
##
## Timeline: {"segs": [{"t0", "clip", "knots", "upper"}], "hits": [s],
##            "end": s, "chain": s, "cancel": s, "trail": Vector2}

const SNAP := 1.15
const SWING := 0.08

static var _cache := {}


## The timeline of weapon move `key` ("l0".."l4", "sp", "a0".."a3").
static func timeline(weapon: String, key: String) -> Dictionary:
	var ck := weapon + "/" + key
	if _cache.has(ck):
		return _cache[ck]
	var def := GameData.attack_def(weapon, key)
	var tl := build(def)
	_cache[ck] = tl
	return tl


static func build(def: Dictionary) -> Dictionary:
	if def.is_empty():
		return {}
	var segs: Array = []
	var hits: Array = []
	var t := 0.0
	var parts: Array = def.get("seq", [def])
	for p: Dictionary in parts:
		var seg := _segment(p, def)
		var knots: Array = seg.knots
		segs.append({"t0": t, "clip": str(p.get("clip", def.get("clip", ""))), "knots": knots,
			"upper": bool(p.get("upper", def.get("upper", false)))})
		for h in seg.hits:
			hits.append(t + float(h))
		t += (knots[-1] as Vector2).x - float(p.get("overlap", 0.0))
	var end: float = float(def.get("end", t))
	var last_hit: float = hits[-1] if not hits.is_empty() else end * 0.5
	var first_hit: float = hits[0] if not hits.is_empty() else 0.0
	var chain := float(def.get("chain", minf(last_hit + 0.12, end)))
	var cancel := float(def.get("cancel", minf(last_hit + 0.18, end)))
	var trail: Vector2 = def.get("trail", Vector2(maxf(first_hit - 0.14, 0.0), last_hit + 0.08))
	return {"segs": segs, "hits": hits, "end": end, "chain": chain, "cancel": cancel, "trail": trail}


## Knots and hit times (both relative to the segment start) of one segment.
static func _segment(p: Dictionary, def: Dictionary) -> Dictionary:
	if p.has("knots"):
		return {"knots": p.knots, "hits": p.get("hg", [])}
	var ic := float(p.get("ic", 0.0))
	var wind := float(p.get("wind", ic))
	var follow := float(p.get("follow", 0.2))
	var cs := float(p.get("cs", 0.0))             # clip start
	var ce := float(p.get("ce", ic + follow))     # clip end
	var swing := minf(float(p.get("swing", SWING)), ic - cs)
	var snap := float(p.get("snap", def.get("snap", SNAP)))
	var knots: Array = [Vector2(0.0, cs)]
	var a := wind - swing / snap
	if a > 0.02 and swing > 0.0:
		knots.append(Vector2(a, ic - swing))
	knots.append(Vector2(wind, ic))
	if ce > ic + 0.001:
		knots.append(Vector2(wind + follow, ce))
	var hits: Array = []
	var hc: Array = p.get("hc", [ic])
	for c in hc:
		hits.append(inverse(knots, float(c)))
	return {"knots": knots, "hits": hits}


## Game time at which a warp reaches clip time c.
static func inverse(knots: Array, c: float) -> float:
	for i in range(1, knots.size()):
		var a: Vector2 = knots[i - 1]
		var b: Vector2 = knots[i]
		if c <= b.y + 1e-5:
			var f := (c - a.y) / maxf(b.y - a.y, 1e-5)
			return lerpf(a.x, b.x, clampf(f, 0.0, 1.0))
	return (knots[-1] as Vector2).x


## Plain warp for clips played at a set speed between two clip times.
static func span(c0: float, c1: float, duration: float) -> Array:
	return [Vector2(0.0, c0), Vector2(duration, c1)]
