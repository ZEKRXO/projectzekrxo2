class_name Humanoid
extends Node3D
## Placeholder anime-style body built from primitives, with procedural
## animation. It will be swapped for the Blender-made modular body later;
## the pose API (play / set_guard / set_charging / locomotion) stays the same.

const PIVOTS := ["arm_r", "arm_l", "chest", "hips", "leg_l", "leg_r", "head", "sword"]

var palette: Dictionary
var weapon_kind := "sword"

var body: Node3D        # whole body offset (bob, jump, roll)
var hips: Node3D
var chest: Node3D
var head: Node3D
var arm_r: Node3D
var arm_l: Node3D
var leg_r: Node3D
var leg_l: Node3D
var sword: Node3D
var blade_mat: ShaderMaterial
var all_meshes: Array[MeshInstance3D] = []

var speed_ratio := 0.0
var guard := false
var charging := 0.0          # 0..1 glow
var _phase := 0.0
var _time := 0.0

# Action playback
var _keys: Array = []        # [[t, pose_dict], ...]
var _action_t := 0.0
var _action_len := 0.0
var _spin := 0.0             # degrees of yaw spin applied over the action
var _roll := false
var _hop := 0.0


func build(palette_key: String, weapon := "sword") -> void:
	palette = GameData.PALETTES[palette_key]
	weapon_kind = weapon
	body = _node(self, "Body")
	hips = _node(body, "Hips", Vector3(0, 0.92, 0))
	chest = _node(hips, "Chest", Vector3(0, 0.04, 0))
	head = _node(chest, "Head", Vector3(0, 0.6, 0))
	arm_r = _node(chest, "ArmR", Vector3(0.25, 0.5, 0))
	arm_l = _node(chest, "ArmL", Vector3(-0.25, 0.5, 0))
	leg_r = _node(hips, "LegR", Vector3(0.1, 0, 0))
	leg_l = _node(hips, "LegL", Vector3(-0.1, 0, 0))

	var skin := Mats.toon(palette.skin, true, 0.008)
	var hair := Mats.toon(palette.hair, true, 0.01)
	var coat := Mats.toon(palette.coat)
	var trim := Mats.toon(palette.trim)
	var pants := Mats.toon(palette.pants)
	var boots := Mats.toon(palette.boots)
	var accent := Mats.toon(palette.accent, true, 0.01, palette.accent * 0.15)

	# Torso and coat
	_add(chest, Mats.capsule(0.18, 0.62), coat, Vector3(0, 0.3, 0), Vector3.ZERO, Vector3(1, 1, 0.78))
	_add(chest, Mats.box(Vector3(0.2, 0.36, 0.05)), trim, Vector3(0, 0.36, -0.13))
	_add(chest, Mats.torus(0.07, 0.13), accent, Vector3(0, 0.58, 0), Vector3(0, 0, 0), Vector3(1, 1.4, 1))
	_add(hips, Mats.cylinder(0.19, 0.27, 0.42), coat, Vector3(0, -0.12, 0.01), Vector3.ZERO, Vector3(1, 1, 0.82))
	_add(hips, Mats.cylinder(0.2, 0.2, 0.06), trim, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1, 1, 0.82))
	# Shoulders, arms, hands
	for side in [arm_r, arm_l]:
		_add(side, Mats.sphere(0.09), trim, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.1, 0.8, 1.0))
		_add(side, Mats.capsule(0.06, 0.56), coat, Vector3(0, -0.27, 0))
		_add(side, Mats.cylinder(0.068, 0.068, 0.1), trim, Vector3(0, -0.44, 0))
		_add(side, Mats.sphere(0.062), skin, Vector3(0, -0.56, 0))
	# Legs and boots
	for side in [leg_r, leg_l]:
		_add(side, Mats.capsule(0.075, 0.82), pants, Vector3(0, -0.42, 0))
		_add(side, Mats.capsule(0.085, 0.34), boots, Vector3(0, -0.74, 0))
		_add(side, Mats.box(Vector3(0.13, 0.08, 0.24)), boots, Vector3(0, -0.88, -0.05))
	# Head: face, hair, eyes
	_add(head, Mats.capsule(0.04, 0.12), skin, Vector3(0, 0.02, 0))
	_add(head, Mats.sphere(0.165, 20, 12), skin, Vector3(0, 0.17, 0), Vector3.ZERO, Vector3(0.95, 1.05, 1.0))
	_add(head, Mats.sphere(0.18, 20, 12), hair, Vector3(0, 0.235, 0.035), Vector3.ZERO, Vector3(1.0, 0.88, 1.0))
	_add(head, Mats.capsule(0.13, 0.34), hair, Vector3(0, 0.09, 0.08), Vector3(12, 0, 0), Vector3(1.15, 1, 0.7))
	for i in 5:
		var x := -0.11 + 0.055 * i
		_add(head, Mats.prism(Vector3(0.07, 0.13, 0.04)), hair, Vector3(x, 0.235, -0.13), Vector3(180 - 18, 0, x * -90.0))
	for sx in [-1.0, 1.0]:
		_add(head, Mats.sphere(0.028, 10, 6), Mats.toon(palette.eyes, false, 0.0, palette.eyes * 0.35),
			Vector3(0.058 * sx, 0.155, -0.148), Vector3(0, 0, 0), Vector3(0.85, 1.35, 0.45))
		_add(head, Mats.sphere(0.009, 6, 4), Mats.toon(Color.WHITE, false, 0.0, Color(1, 1, 1)),
			Vector3(0.05 * sx + 0.008, 0.168, -0.158))
		_add(head, Mats.box(Vector3(0.055, 0.008, 0.01)), Mats.toon(palette.hair, false),
			Vector3(0.06 * sx, 0.2, -0.152), Vector3(0, 0, -8.0 * sx))
	_build_weapon()


func _build_weapon() -> void:
	sword = _node(arm_r, "Sword", Vector3(0, -0.57, 0))
	var holder := _node(sword, "Holder", Vector3.ZERO, Vector3(-90, 0, 0))
	var steel := Color(0.86, 0.9, 0.95)
	var grip_col := Color(0.25, 0.18, 0.14)
	if weapon_kind == "husk":
		steel = Color(0.32, 0.3, 0.33)
	elif weapon_kind == "warden":
		steel = Color(0.42, 0.4, 0.5)
	blade_mat = Mats.toon(steel, true, 0.006, Color(0, 0, 0), 0.6)
	var guard_mat := Mats.toon(palette.trim)
	var blade_len := 0.95
	var blade_w := 0.065
	if weapon_kind == "warden":
		blade_len = 1.25
		blade_w = 0.16
	_add(holder, Mats.cylinder(0.022, 0.022, 0.2), Mats.toon(grip_col), Vector3(0, -0.02, 0))
	_add(holder, Mats.sphere(0.035), guard_mat, Vector3(0, -0.13, 0))
	_add(holder, Mats.box(Vector3(0.24 if weapon_kind == "sword" else 0.18, 0.04, 0.06)), guard_mat, Vector3(0, 0.09, 0))
	_add(holder, Mats.box(Vector3(blade_w, blade_len, 0.016)), blade_mat, Vector3(0, 0.11 + blade_len * 0.5, 0))
	_add(holder, Mats.prism(Vector3(blade_w, 0.12, 0.016)), blade_mat, Vector3(0, 0.11 + blade_len + 0.06, 0))
	if weapon_kind == "husk":
		for i in 3:
			_add(holder, Mats.prism(Vector3(0.06, 0.08, 0.014)), blade_mat,
				Vector3(blade_w * 0.6, 0.35 + i * 0.22, 0), Vector3(0, 0, -90))


func _node(parent: Node3D, n: String, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var nd := Node3D.new()
	nd.name = n
	nd.position = pos
	nd.rotation_degrees = rot
	parent.add_child(nd)
	return nd


func _add(parent: Node3D, m: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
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

	if _keys.size() > 0:
		_action_t += delta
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
