class_name Humanoid
extends Node3D
## Anime-style body built from primitives, driven by a look (see
## GameData.default_look) so the character creator can reshape it live, with
## procedural animation. The Blender-made modular body replaces the meshes
## later; the look and pose API (play_* / set_guard / set_glow) stay the same.

const PIVOTS := ["arm_r", "arm_l", "chest", "hips", "leg_l", "leg_r", "head", "sword"]

var look: Dictionary
var weapon_kind := "sword"
var offhand := false

var body: Node3D        # whole body offset (bob, jump, roll)
var hips: Node3D
var chest: Node3D
var head: Node3D
var arm_r: Node3D
var arm_l: Node3D
var leg_r: Node3D
var leg_l: Node3D
var sword: Node3D
var offhand_node: Node3D
var blade_mat: ShaderMaterial
var all_meshes: Array[MeshInstance3D] = []
var _body_mats: Array[ShaderMaterial] = []
var _flash := 0.0
var _bw := 1.0
var airborne := false

var speed_ratio := 0.0
var guard := false
var charging := 0.0          # 0..1 glow
var _phase := 0.0
var _time := 0.0
var time_scale := 1.0        # hit-stop freezes the action briefly

# Action playback
var _keys: Array = []        # [[t, pose_dict], ...]
var _action_t := 0.0
var _action_len := 0.0
var _spin := 0.0             # degrees of yaw spin applied over the action
var _roll := false
var _hop := 0.0


func _c(key: String, fallback := "#ffffff") -> Color:
	return Color.html(str(look.get(key, fallback)))


## Build (or rebuild) the body for a look. weapon: sword, dagger, greatsword,
## husk or warden. offhand adds a second blade (Twin Blades / Twin Fangs).
func build(new_look: Dictionary, weapon := "sword", with_offhand := false) -> void:
	for ch in get_children():
		ch.queue_free()
	all_meshes.clear()
	_body_mats.clear()
	look = GameData.sanitize_look(new_look)
	weapon_kind = weapon
	offhand = with_offhand
	var height := lerpf(0.92, 1.08, look.height)
	var build_w := lerpf(0.86, 1.2, look.build)
	var head_s := lerpf(0.9, 1.14, look.head)

	var skin_c := _c("skin")
	var hair_c := _c("hair_color")
	var coat_c := _c("outfit_color")
	var trim_c := _c("trim_color")
	var pants_c := Color.html(str(look.get("pants", coat_c.darkened(0.55).to_html(false))))
	var boots_c := Color.html(str(look.get("boots", "#4a3326")))
	var accent_c := Color.html(str(look.get("accent", trim_c.lerp(Color(0.42, 0.88, 0.82), 0.6).to_html(false))))

	_bw = build_w
	body = _node(self, "Body")
	body.scale = Vector3.ONE * height
	hips = _node(body, "Hips", Vector3(0, 0.92, 0))
	chest = _node(hips, "Chest", Vector3(0, 0.04, 0))
	head = _node(chest, "Head", Vector3(0, 0.6, 0))
	head.scale = Vector3.ONE * head_s
	arm_r = _node(chest, "ArmR", Vector3(0.25 * build_w, 0.5, 0))
	arm_l = _node(chest, "ArmL", Vector3(-0.25 * build_w, 0.5, 0))
	leg_r = _node(hips, "LegR", Vector3(0.1 * build_w, 0, 0))
	leg_l = _node(hips, "LegL", Vector3(-0.1 * build_w, 0, 0))

	var skin := _mat(skin_c, 0.008)
	var hair := _mat(hair_c, 0.01)
	if look.hair_gradient:
		hair.set_shader_parameter("albedo2", _c("hair_color2"))
		hair.set_shader_parameter("gradient", 1.0)
		hair.set_shader_parameter("grad_top", 0.02)
		hair.set_shader_parameter("grad_bottom", -0.16)
	var coat := _mat(coat_c)
	var trim := _mat(trim_c)
	var pants := _mat(pants_c)
	var boots := _mat(boots_c)
	var accent := Mats.toon(accent_c, true, 0.01, accent_c * 0.15)
	_body_mats.append(accent)

	# Torso (Blender kit parts, see tools/blender/character_parts.py)
	var outfit := int(look.outfit)
	_add(chest, Parts.get_mesh("torso"), coat)
	_add(chest, Parts.get_mesh("neckline"), skin)
	_add(hips, Parts.get_mesh("pelvis"), pants)
	_add(hips, Parts.get_mesh("belt"), trim)
	match outfit:
		0:  # Long coat: high collar, lapels, long flared tails
			_add(chest, Parts.get_mesh("collar"), coat)
			_add(chest, Parts.get_mesh("lapels"), trim)
			_add(hips, Parts.get_mesh("coat_tails"), coat)
			_add(hips, Parts.get_mesh("coat_hem"), trim)
		1:  # Tunic: pleated skirt and a sash
			_add(hips, Parts.get_mesh("skirt"), coat)
			_add(chest, Parts.get_mesh("sash"), trim)
		2:  # Light armour: breastplate and faulds
			_add(chest, Parts.get_mesh("breastplate"), trim)
			_add(hips, Parts.get_mesh("faulds"), trim)
			_add(chest, Parts.get_mesh("collar"), accent)
	# Arms
	for side in [arm_r, arm_l]:
		_add(side, Parts.get_mesh("pauldron_armour" if outfit == 2 else "pauldron"), trim)
		_add(side, Parts.get_mesh("arm_upper"), coat)
		_add(side, Parts.get_mesh("arm_fore"), coat if outfit == 0 else skin)
		_add(side, Parts.get_mesh("cuff"), trim)
		_add(side, Parts.get_mesh("hand_r" if side == arm_r else "hand_l"), skin)
	# Legs
	for side in [leg_r, leg_l]:
		_add(side, Parts.get_mesh("thigh"), pants)
		_add(side, Parts.get_mesh("shin"), pants)
		_add(side, Parts.get_mesh("boot"), boots)
	_build_head(skin, hair, skin_c)
	_build_weapon()


func _mat(c: Color, thickness := 0.012) -> ShaderMaterial:
	var m := Mats.toon(c, true, thickness)
	_body_mats.append(m)
	return m


func _build_head(skin: ShaderMaterial, hair: ShaderMaterial, skin_c: Color) -> void:
	_add(head, Parts.get_mesh("head"), skin)
	# Eyes: big anime eyes with iris colour, dark pupil and two highlights
	var eye_size := lerpf(0.85, 1.3, look.eye_size)
	var shape := int(look.eye_shape)
	var eye_scale := Vector3(0.9, 1.35, 0.4)
	var eye_tilt := 0.0
	if shape == 1:
		eye_scale = Vector3(1.05, 0.95, 0.4)
		eye_tilt = 12.0
	elif shape == 2:
		eye_scale = Vector3(1.0, 1.15, 0.4)
		eye_tilt = -6.0
	var white := Mats.toon(Color(0.98, 0.98, 1.0), false, 0.0, Color(0.25, 0.25, 0.28), 0.0)
	var dark := Mats.toon(Color(0.08, 0.07, 0.1), false)
	for sx in [-1.0, 1.0]:
		var iris_c := _c("eye_l" if sx < 0 else "eye_r")
		var eye := _node(head, "Eye", Vector3(0.056 * sx, 0.152, -0.124), Vector3(0, 0, eye_tilt * sx))
		eye.scale = Vector3.ONE * eye_size
		_add(eye, Mats.sphere(0.034, 12, 8), white, Vector3.ZERO, Vector3.ZERO, eye_scale * Vector3(1.15, 1.0, 1.0))
		_add(eye, Mats.sphere(0.028, 12, 8), Mats.toon(iris_c, false, 0.0, iris_c * 0.35), Vector3(0, -0.002, -0.006), Vector3.ZERO, eye_scale)
		_add(eye, Mats.sphere(0.013, 8, 6), dark, Vector3(0, 0.0, -0.011), Vector3.ZERO, eye_scale)
		_add(eye, Mats.sphere(0.007, 6, 4), Mats.toon(Color.WHITE, false, 0.0, Color(1, 1, 1)), Vector3(0.008, 0.012, -0.016))
		_add(eye, Mats.sphere(0.004, 6, 4), Mats.toon(Color.WHITE, false, 0.0, Color(1, 1, 1)), Vector3(-0.007, -0.01, -0.016))
		# Upper lash line
		_add(eye, Mats.box(Vector3(0.07, 0.009, 0.012)), dark, Vector3(0.002 * sx, 0.04 * eye_scale.y / 1.35, -0.008), Vector3(0, 0, -6.0 * sx))
		# Brow
		_add(head, Mats.box(Vector3(0.055, 0.01, 0.01)), Mats.toon(_c("hair_color").darkened(0.2), false),
			Vector3(0.06 * sx, 0.205, -0.132), Vector3(0, 0, (-10.0 if shape == 1 else 4.0) * sx))
	# Mouth hint
	_add(head, Mats.box(Vector3(0.026, 0.005, 0.006)), Mats.toon(skin_c.darkened(0.45), false), Vector3(0, 0.083, -0.1))
	_build_hair(hair)


func _build_hair(hair: ShaderMaterial) -> void:
	var mesh := Parts.get_mesh("hair_%d" % int(look.hair_style))
	_add(head, mesh, hair)
	if look.hair_gradient and mesh:
		# Two-tone: tips fade in over the lower part of whatever this style covers.
		var box := mesh.get_aabb()
		var top := box.position.y + box.size.y
		hair.set_shader_parameter("grad_top", lerpf(box.position.y, top, 0.62))
		hair.set_shader_parameter("grad_bottom", box.position.y + box.size.y * 0.08)


func _hair_tie() -> ShaderMaterial:
	return Mats.toon(_c("trim_color"), true, 0.006)


func _build_weapon() -> void:
	sword = _make_blade(arm_r, weapon_kind, "Sword")
	if offhand and weapon_kind in ["sword", "dagger"]:
		offhand_node = _make_blade(arm_l, weapon_kind, "Offhand")
		offhand_node.rotation_degrees = Vector3(-20, 0, 0)


func _make_blade(arm: Node3D, kind: String, n: String) -> Node3D:
	var root := _node(arm, n, Vector3(0, -0.57, 0))
	var holder := _node(root, "Holder", Vector3.ZERO, Vector3(-90, 0, 0))
	var steel := Color(0.86, 0.9, 0.95)
	var grip_col := Color(0.25, 0.18, 0.14)
	match kind:
		"husk":
			steel = Color(0.32, 0.3, 0.33)
		"warden":
			steel = Color(0.42, 0.4, 0.5)
	var bm := Mats.toon(steel, true, 0.006, Color(0, 0, 0), 0.6)
	if n == "Sword":
		blade_mat = bm
	var guard_mat := Mats.toon(_c("trim_color") if kind in ["sword", "dagger", "greatsword"] else Color(0.5, 0.42, 0.3), true, 0.006)
	_add(holder, Parts.get_mesh("w_%s_blade" % kind), bm)
	_add(holder, Parts.get_mesh("w_%s_guard" % kind), guard_mat)
	_add(holder, Parts.get_mesh("w_%s_grip" % kind), Mats.toon(grip_col, true, 0.004))
	return root


## Blade tip and base in world space, for the weapon swing trail.
func blade_points() -> Array:
	if sword == null:
		return []
	var holder := sword.get_child(0) as Node3D
	var len := 0.95
	match weapon_kind:
		"dagger": len = 0.45
		"greatsword": len = 1.5
		"warden": len = 1.35
	return [holder.global_transform * Vector3(0, 0.15, 0), holder.global_transform * Vector3(0, 0.15 + len, 0)]


func hit_flash() -> void:
	_flash = 1.0


func _node(parent: Node3D, n: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var nd := Node3D.new()
	nd.name = n
	nd.position = pos
	nd.rotation_degrees = rot
	parent.add_child(nd)
	return nd


func _add(parent: Node3D, m: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	if parent == chest or parent == hips:
		# Body build widens the torso without shearing the limbs.
		pos = Vector3(pos.x * _bw, pos.y, pos.z)
		scl = scl * Vector3(_bw, 1.0, lerpf(1.0, _bw, 0.6))
	var mi := Mats.mesh(m, mat, pos, rot, scl)
	parent.add_child(mi)
	all_meshes.append(mi)
	return mi


# ---------------------------------------------------------------- poses

const REST := {
	"arm_r": Vector3(28, 0, 10), "arm_l": Vector3(8, 0, -10), "chest": Vector3(0, 0, 0),
	"hips": Vector3.ZERO, "leg_l": Vector3.ZERO, "leg_r": Vector3.ZERO, "head": Vector3.ZERO,
	"sword": Vector3(-20, 0, 0),
}

## Wrist value that lines the blade up with the arm (an extended swing).
const EXT := Vector3(-90, 0, 0)

const POSES := {
	"slash_rl": [
		{"arm_r": Vector3(95, -85, 0), "chest": Vector3(0, -32, 0), "sword": EXT, "arm_l": Vector3(30, 0, -25)},
		{"arm_r": Vector3(88, 65, 0), "chest": Vector3(-6, 32, 0), "sword": EXT, "arm_l": Vector3(-10, 0, -35)},
		{"arm_r": Vector3(80, 85, 0), "chest": Vector3(-6, 38, 0), "sword": EXT},
	],
	"slash_lr": [
		{"arm_r": Vector3(100, 70, 0), "chest": Vector3(0, 32, 0), "sword": EXT, "arm_l": Vector3(20, 0, -20)},
		{"arm_r": Vector3(84, -78, 0), "chest": Vector3(-6, -30, 0), "sword": EXT, "arm_l": Vector3(-15, 0, -30)},
		{"arm_r": Vector3(78, -92, 0), "chest": Vector3(-6, -36, 0), "sword": EXT},
	],
	"overhead": [
		{"arm_r": Vector3(185, 0, 8), "arm_l": Vector3(160, 0, -8), "chest": Vector3(10, 0, 0), "sword": EXT},
		{"arm_r": Vector3(55, 8, 0), "arm_l": Vector3(50, 0, -8), "chest": Vector3(-18, 0, 0), "sword": EXT},
		{"arm_r": Vector3(38, 8, 0), "chest": Vector3(-20, 0, 0), "sword": EXT},
	],
	"heavy": [
		{"arm_r": Vector3(205, -25, 10), "arm_l": Vector3(170, -20, -10), "chest": Vector3(14, -28, 0), "sword": EXT},
		{"arm_r": Vector3(50, 20, 0), "arm_l": Vector3(45, 15, -10), "chest": Vector3(-24, 18, 0), "sword": EXT},
		{"arm_r": Vector3(30, 22, 0), "chest": Vector3(-26, 20, 0), "sword": EXT},
	],
	"rising": [
		{"arm_r": Vector3(10, 25, 15), "chest": Vector3(-14, -15, 0), "sword": EXT, "arm_l": Vector3(30, 0, -30)},
		{"arm_r": Vector3(165, -10, 0), "chest": Vector3(12, 10, 0), "sword": EXT, "arm_l": Vector3(-20, 0, -40)},
		{"arm_r": Vector3(185, -10, 0), "chest": Vector3(14, 12, 0), "sword": EXT},
	],
	"thrust": [
		{"arm_r": Vector3(60, -35, 45), "chest": Vector3(0, -40, 0), "sword": EXT, "arm_l": Vector3(70, 0, -10)},
		{"arm_r": Vector3(92, 0, 0), "chest": Vector3(-16, 20, 0), "sword": EXT, "arm_l": Vector3(-25, 0, -30),
			"leg_r": Vector3(-35, 0, 0), "leg_l": Vector3(30, 0, 0)},
		{"arm_r": Vector3(92, 0, 0), "chest": Vector3(-16, 22, 0), "sword": EXT,
			"leg_r": Vector3(-35, 0, 0), "leg_l": Vector3(30, 0, 0)},
	],
	"spin": [
		{"arm_r": Vector3(90, -70, 0), "arm_l": Vector3(70, 0, -70), "chest": Vector3(0, -20, 0), "sword": EXT},
		{"arm_r": Vector3(90, -80, 0), "arm_l": Vector3(70, 0, -80), "chest": Vector3(0, -10, 0), "sword": EXT},
		{"arm_r": Vector3(90, -80, 0), "arm_l": Vector3(60, 0, -70), "chest": Vector3(0, 0, 0), "sword": EXT},
	],
	"leap": [
		{"arm_r": Vector3(195, 0, 8), "arm_l": Vector3(175, 0, -8), "chest": Vector3(14, 0, 0), "sword": EXT,
			"leg_r": Vector3(-60, 0, 0), "leg_l": Vector3(-20, 0, 0)},
		{"arm_r": Vector3(40, 5, 0), "arm_l": Vector3(40, 0, -10), "chest": Vector3(-28, 0, 0), "sword": EXT,
			"leg_r": Vector3(-50, 0, 0), "leg_l": Vector3(40, 0, 0)},
		{"arm_r": Vector3(30, 5, 0), "chest": Vector3(-28, 0, 0), "sword": EXT,
			"leg_r": Vector3(-50, 0, 0), "leg_l": Vector3(40, 0, 0)},
	],
	"flurry": [
		{"arm_r": Vector3(100, -80, 0), "chest": Vector3(4, -30, 0), "sword": EXT},
		{"arm_r": Vector3(85, 60, 0), "chest": Vector3(-6, 28, 0), "sword": EXT},
		{"arm_r": Vector3(85, -60, 0), "chest": Vector3(-6, -28, 0), "sword": EXT},
	],
}

const GUARD_POSE := {"arm_r": Vector3(75, 45, -10), "arm_l": Vector3(65, -20, -10), "sword": Vector3(10, 0, 80),
	"chest": Vector3(-6, -12, 0)}
const CHARGE_POSE := {"arm_r": Vector3(45, -65, 35), "arm_l": Vector3(50, 0, -30), "sword": EXT,
	"chest": Vector3(-8, -30, 0)}


## Play an attack. hit_times are seconds from the start; the strike pose lands on
## each hit. windup is extra time spent in the wind-up pose before the first hit.
func play_attack(pose_name: String, hit_times: Array, duration: float, spin_deg := 0.0, hop := 0.0, from_windup := false) -> void:
	var p: Array = POSES.get(pose_name, POSES["slash_rl"])
	var first: float = hit_times[0]
	var keys: Array = []
	keys.append([0.0, p[0] if from_windup else {}])
	keys.append([max(first * 0.7, 0.03), p[0]])
	if pose_name == "flurry" or hit_times.size() > 1 and pose_name != "spin":
		for i in hit_times.size():
			var t: float = hit_times[i]
			keys.append([max(t - 0.06, first * 0.75), p[0] if i % 2 == 0 else p[1]])
			keys.append([t, p[1] if i % 2 == 0 else p[2]])
	else:
		keys.append([first, p[1]])
		keys.append([min(hit_times[-1] + 0.1, duration * 0.9), p[2]])
	keys.append([duration, {}])
	_keys = keys
	_action_t = 0.0
	_action_len = duration
	_spin = spin_deg
	_roll = false
	_hop = hop


## A mob attack: hold the wind-up pose (with a shiver) then strike.
func play_windup(pose_name: String, windup: float) -> void:
	var p: Array = POSES.get(pose_name, POSES["slash_rl"])
	_keys = [[0.0, {}], [windup * 0.6, p[0]], [windup, p[0]]]
	_action_t = 0.0
	_action_len = windup + 0.0001
	_spin = 0.0
	_roll = false
	_hop = 0.0


func play_dodge(duration: float) -> void:
	_keys = [[0.0, {}], [duration, {}]]
	_action_t = 0.0
	_action_len = duration
	_roll = true
	_spin = 0.0
	_hop = 0.0


func play_stagger() -> void:
	var p := {"chest": Vector3(22, 10, 0), "arm_r": Vector3(-10, 0, 40), "arm_l": Vector3(-10, 0, -40), "head": Vector3(15, 0, 0)}
	_keys = [[0.0, {}], [0.08, p], [0.45, {}]]
	_action_t = 0.0
	_action_len = 0.45
	_roll = false
	_spin = 0.0
	_hop = 0.0


func play_parry() -> void:
	var p := {"arm_r": Vector3(95, 35, -10), "sword": Vector3(20, 0, 95), "chest": Vector3(-4, -20, 0)}
	var p2 := {"arm_r": Vector3(110, -20, 0), "sword": EXT, "chest": Vector3(-4, 10, 0)}
	_keys = [[0.0, {}], [0.05, p], [0.16, p2], [0.4, {}]]
	_action_t = 0.0
	_action_len = 0.4
	_roll = false
	_spin = 0.0
	_hop = 0.0


func cancel_action() -> void:
	_keys = []
	_action_t = 0.0
	_action_len = 0.0


func is_acting() -> bool:
	return _keys.size() > 0 and _action_t < _action_len


func set_glow(amount: float, color: Color) -> void:
	charging = amount
	blade_mat.set_shader_parameter("emission", color * amount)
	blade_mat.set_shader_parameter("emission_energy", 2.5)


func _process(delta: float) -> void:
	if body == null:
		return
	_time += delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		for m in _body_mats:
			m.set_shader_parameter("flash", _flash * 0.8)
	_phase += delta * lerp(4.0, 11.0, clamp(speed_ratio, 0.0, 1.4))

	# Base pose: idle or locomotion, then guard / charge overlays.
	var pose := REST.duplicate()
	var s: float = clamp(speed_ratio, 0.0, 1.5)
	var swing := sin(_phase)
	pose["leg_l"] = Vector3(swing * 38.0 * s, 0, 0)
	pose["leg_r"] = Vector3(-swing * 38.0 * s, 0, 0)
	pose["arm_l"] = REST["arm_l"] + Vector3(-swing * 30.0 * s, 0, 0)
	pose["arm_r"] = REST["arm_r"] + Vector3(swing * 12.0 * s, 0, 0)
	pose["chest"] = Vector3(-8.0 * s + sin(_time * 1.8) * 1.5 * (1.0 - s), swing * 6.0 * s, 0)
	var bob := absf(cos(_phase)) * 0.05 * s + sin(_time * 1.8) * 0.006
	if guard:
		_overlay(pose, GUARD_POSE, 1.0)
	if charging > 0.01:
		_overlay(pose, CHARGE_POSE, clamp(charging * 3.0, 0.0, 1.0))
		pose["arm_r"] += Vector3(randf_range(-2, 2), randf_range(-2, 2), 0) * charging

	body.position = Vector3(0, bob, 0)
	body.rotation = Vector3.ZERO

	if airborne and _keys.is_empty():
		pose["leg_l"] = Vector3(-35, 0, 0)
		pose["leg_r"] = Vector3(10, 0, 0)
		pose["arm_l"] = Vector3(-30, 0, -45)
	if _keys.size() > 0:
		_action_t += delta * time_scale
		var t := _action_t
		if t >= _action_len:
			_keys = []
		else:
			var a: Array = _keys[0]
			var b: Array = _keys[-1]
			for i in range(_keys.size() - 1):
				if t >= _keys[i][0] and t <= _keys[i + 1][0]:
					a = _keys[i]
					b = _keys[i + 1]
					break
			var span: float = max(b[0] - a[0], 0.0001)
			var k: float = clamp((t - a[0]) / span, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			var pa := pose.duplicate()
			_overlay(pa, a[1], 1.0)
			var pb := pose.duplicate()
			_overlay(pb, b[1], 1.0)
			for key in PIVOTS:
				pose[key] = (pa[key] as Vector3).lerp(pb[key], k)
			var nt := t / _action_len
			if _spin != 0.0:
				body.rotation.y = deg_to_rad(-_spin * clamp(nt * 1.15, 0.0, 1.0))
			if _roll:
				body.rotation.x = -TAU * clamp(nt * 1.1, 0.0, 1.0)
				body.position.y = -0.45 * sin(nt * PI)
				pose["leg_l"] = Vector3(-70, 0, 0)
				pose["leg_r"] = Vector3(-80, 0, 0)
				pose["arm_l"] = Vector3(60, 0, -20)
				pose["chest"] = Vector3(-35, 0, 0)
			if _hop > 0.0:
				body.position.y += _hop * sin(clamp(nt * 1.6, 0.0, 1.0) * PI)

	arm_r.rotation_degrees = pose["arm_r"]
	arm_l.rotation_degrees = pose["arm_l"]
	chest.rotation_degrees = pose["chest"]
	hips.rotation_degrees = pose["hips"]
	leg_l.rotation_degrees = pose["leg_l"]
	leg_r.rotation_degrees = pose["leg_r"]
	head.rotation_degrees = pose["head"]
	sword.rotation_degrees = pose["sword"]


func _overlay(pose: Dictionary, over: Dictionary, w: float) -> void:
	for key in over:
		pose[key] = (pose[key] as Vector3).lerp(over[key], w)


## Death: swap every part to a glowing dissolve and let it fade into light.
func dissolve(duration := 2.2) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dissolve_light.gdshader")
	for mi in all_meshes:
		if is_instance_valid(mi):
			mi.material_override = mat
	var tw := create_tween()
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	var tw2 := create_tween()
	tw2.tween_property(body, "position:y", 0.6, duration).set_ease(Tween.EASE_OUT)
