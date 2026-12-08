class_name Anim
## Keyframe clips for the Rig, plus pose blending.
##
## A raw clip (see AnimClips) is {"len", "marks", "keys", "mask"?, "loop"?}.
## keys = [[time, pose, ease?], ...]. A pose holds bone rotations as Vector3
## degrees (YXZ, character axes), "torso" (split 40/60 over spine/chest),
## "root", "foot_r"/"foot_l" ankle targets, "toe_r"/"toe_l", "lgrip", "ikr",
## "ikr_w", "fk_legs" and thigh/shin/foot rotations. A bone missing from a
## key keeps its previous key's value; {"_base": true} sends everything back to
## the base pose (locomotion). Eases: smooth (default), snap (fast then
## settle: strikes), in (slow then fast: wind-ups), lin, back (overshoot).
## "marks" are the clip times of each hit; playback warps them onto the
## gameplay hit times.

## Rotation keys. Feet are posed by IK, so "foot_r" / "foot_l" are ankle
## targets (Vector3 positions), and FK foot rotations use "footrot_r" / "_l".
const BONES := ["hips", "spine", "chest", "neck", "head", "arm_r", "fore_r", "hand_r", "arm_l", "fore_l", "hand_l",
	"thigh_r", "shin_r", "footrot_r", "thigh_l", "shin_l", "footrot_l"]

static var _compiled := {}


static func q(deg: Vector3) -> Quaternion:
	return Basis.from_euler(deg * (PI / 180.0), EULER_ORDER_YXZ).get_rotation_quaternion()


static func get_clip(clip_name: String) -> Dictionary:
	if _compiled.has(clip_name):
		return _compiled[clip_name]
	var raw: Dictionary = AnimClips.get_raw(clip_name)
	if raw.is_empty():
		return {}
	var c := compile(raw)
	_compiled[clip_name] = c
	return c


static func _convert(k: String, v: Variant) -> Variant:
	if v == null:
		return null
	if k in BONES and v is Vector3:
		return q(v)
	return v


static func compile(raw: Dictionary) -> Dictionary:
	var keys: Array = raw.keys
	# Expand "torso" into spine + chest.
	var poses: Array = []
	for key in keys:
		var p: Dictionary = (key[1] as Dictionary).duplicate()
		if p.has("torso"):
			var t: Vector3 = p.torso
			p.erase("torso")
			p["spine"] = t * 0.4
			p["chest"] = t * 0.6
		poses.append(p)
	var names := {}
	for p in poses:
		for k in p:
			if k != "_base":
				names[k] = true
	var tracks := {}
	for n in names:
		var tr: Array = []
		var prev: Variant = null
		for i in keys.size():
			var p: Dictionary = poses[i]
			var v: Variant = prev
			if p.has(n):
				v = _convert(n, p[n])
			elif p.get("_base", false):
				v = null
			tr.append([float(keys[i][0]), v, keys[i][2] if keys[i].size() > 2 else "smooth"])
			prev = v
		tracks[n] = tr
	return {"len": float(raw.len), "marks": raw.get("marks", []), "tracks": tracks, "loop": raw.get("loop", false),
		"mask": raw.get("mask", []), "spin": float(raw.get("spin", 0.0)), "hop": float(raw.get("hop", 0.0)),
		"spin_span": raw.get("spin_span", Vector2(0.0, 1.0)), "hop_span": raw.get("hop_span", Vector2(0.0, 1.0)),
		"fx": raw.get("fx", [])}


static func ease_k(k: float, mode: String) -> float:
	match mode:
		"snap":
			return 1.0 - pow(1.0 - k, 3.0)
		"in":
			return k * k
		"lin":
			return k
		"back":
			var c1 := 1.70158
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)
		"hold":
			return 0.0 if k < 1.0 else 1.0
	return k * k * (3.0 - 2.0 * k)


static func lerp_value(a: Variant, b: Variant, w: float) -> Variant:
	if a is Quaternion:
		return (a as Quaternion).slerp(b, w)
	if a is Vector3:
		return (a as Vector3).lerp(b, w)
	if a is float or a is int:
		return lerpf(float(a), float(b), w)
	return b if w > 0.5 else a


static func default_value(k: String) -> Variant:
	if k in BONES:
		return Quaternion()
	match k:
		"root":
			return Vector3.ZERO
		"foot_r":
			return Vector3(0.11, 0.1, 0.0)
		"foot_l":
			return Vector3(-0.11, 0.1, 0.0)
		"ikr":
			return Vector3(0.1, 0.3, -0.25)
	return 0.0


## Sample a compiled clip at time t over a base pose.
static func sample(c: Dictionary, t: float, base: Dictionary) -> Dictionary:
	var out := base.duplicate()
	for n in c.tracks:
		var tr: Array = c.tracks[n]
		var bv: Variant = base.get(n, default_value(n))
		var a: Array = tr[0]
		var b: Array = tr[0]
		if t >= float(tr[-1][0]):
			a = tr[-1]
			b = tr[-1]
		elif t > float(tr[0][0]):
			for i in range(tr.size() - 1):
				if t >= float(tr[i][0]) and t < float(tr[i + 1][0]):
					a = tr[i]
					b = tr[i + 1]
					break
		var va: Variant = a[1] if a[1] != null else bv
		var vb: Variant = b[1] if b[1] != null else bv
		var span := float(b[0]) - float(a[0])
		var k := 1.0 if span <= 0.0 else clampf((t - float(a[0])) / span, 0.0, 1.0)
		out[n] = lerp_value(va, vb, ease_k(k, str(b[2])))
	return out


## Blend pose b over a by w (only keys in mask, if one is given).
static func blend(a: Dictionary, b: Dictionary, w: float, mask: Array = []) -> Dictionary:
	if w <= 0.0:
		return a
	var out := a.duplicate()
	for k in b:
		if not mask.is_empty() and not k in mask:
			continue
		var va: Variant = a.get(k, default_value(k))
		out[k] = lerp_value(va, b[k], clampf(w, 0.0, 1.0))
	return out


## Map gameplay time onto clip time so the clip's marks land on the hit times.
## start_ct begins playback part-way in (a mob's strike after its held wind-up).
static func warp(c: Dictionary, t: float, hits: Array, duration: float, start_ct := 0.0) -> float:
	var marks: Array = c.marks
	var src: Array = [start_ct]
	var dst: Array = [0.0]
	for i in mini(marks.size(), hits.size()):
		var h := float(hits[i])
		var m := float(marks[i])
		if h > float(dst[-1]) + 0.001 and m > float(src[-1]) + 0.001:
			dst.append(h)
			src.append(m)
	if duration > float(dst[-1]) + 0.001:
		dst.append(duration)
		src.append(float(c.len))
	for i in range(dst.size() - 1):
		if t <= float(dst[i + 1]):
			var k := (t - float(dst[i])) / maxf(float(dst[i + 1]) - float(dst[i]), 0.0001)
			return lerpf(float(src[i]), float(src[i + 1]), k)
	return float(c.len) + (t - float(dst[-1]))
