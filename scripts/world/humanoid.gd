class_name Humanoid
extends Node3D
## Anime-style character: the Blender-made skinned body
## (assets/models/character_rig.glb, built by tools/blender/character_rig.py)
## with the rigid head, hair, face and weapons riding on its bones. Every frame
## a procedural locomotion pose (foot IK gait, hip twist, arm swing, stance
## carry, guard and charge overlays) is built, the current action clip
## (AnimClips) is layered over it, and Rig poses the skeleton.
## The look (GameData.default_look) reshapes it live for the character creator.

const RIG_SCENE := preload("res://assets/models/character_rig.glb")
const BLADE_LEN := {"sword": 0.95, "dagger": 0.45, "greatsword": 1.5, "warden": 1.35, "husk": 0.95}
const XFADE := 0.08
const LEG_KEYS := ["foot_r", "foot_l", "toe_r", "toe_l", "root"]
const BOW_TIP := Vector3(0, 0.1, 0.6)      # bow frame: limbs along z, string side +y
const BOW_REST := 0.12                     # string rest offset toward the archer
const FX_COLORS := {"gold": Color(1.0, 0.8, 0.38), "violet": Color(0.72, 0.5, 1.0), "green": Color(0.45, 1.0, 0.6),
	"red": Color(1.0, 0.36, 0.3), "white": Color(0.88, 0.97, 1.0)}

var look: Dictionary
var weapon_kind := "sword"
var offhand := false
var stance := "1h"

var body: Node3D            # spin, hop and the death float
var scaler: Node3D          # height and build
var skel: Skeleton3D
var rig: Rig
var head: Node3D            # rigid head root (face, hair, mob horns)
var chest: Node3D           # chest root for mob decorations
var palm_r: Node3D
var palm_l: Node3D
var sword: Node3D           # main weapon
var offhand_node: Node3D
var bow: Node3D
var _string_a: MeshInstance3D
var _string_b: MeshInstance3D
var _arrow: Node3D
var blade_mat: ShaderMaterial
var all_meshes: Array[MeshInstance3D] = []
var _body_mats: Array[ShaderMaterial] = []
var _parts := {}
var _mats := {}
var accent_color := Color(0.42, 0.88, 0.82)
var fx_tint := Color(0.88, 0.97, 1.0)   # light-attack trails and arcs
var mob := false

# Set by the owner every frame
var speed_ratio := 0.0
var airborne := false
var guard := false
var charging := 0.0
var time_scale := 1.0        # hit-stop freezes the action briefly

# Locomotion state
var _phase := 0.0
var _time := 0.0
var _move := Vector3(0, 0, -1)    # local move direction
var _last_pos := Vector3.ZERO
var _speed := 0.0                 # smoothed speed ratio
var _guard_w := 0.0
var _air_w := 0.0
var _charge_w := 0.0

# Action playback
var _clip: Dictionary = {}
var _clip_name := ""
var _act_t := 0.0
var _act_len := 0.0
var _hits: Array = []
var _start_ct := 0.0
var _windup := -1.0               # >= 0 while holding a mob's wind-up
var _hold_ct := 0.0
var _fx_i := 0
var _mark_i := 0
var _hold_end := false
var _lock_t := 0.0                # gameplay time the legs stay with the clip
var _prev_pose := {}
var _xfade := 0.0
var _last_pose := {}
var _legs_w := 0.0
var _spin_deg := 0.0
var _flash := 0.0
var _loose := 0.0
var _dissolving := false


func _c(key: String, fallback := "#ffffff") -> Color:
	return Color.html(str(look.get(key, fallback)))


## Build (or rebuild) the body for a look. weapon: sword, dagger, greatsword,
## bow, husk or warden. with_offhand adds a second blade (Twin Blades / Fangs).
func build(new_look: Dictionary, weapon := "sword", with_offhand := false) -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	all_meshes.clear()
	_body_mats.clear()
	_parts.clear()
	sword = null
	offhand_node = null
	bow = null
	look = GameData.sanitize_look(new_look)
	var height := lerpf(0.93, 1.07, look.height)
	var bw := lerpf(0.9, 1.12, look.build)
	var bz := lerpf(0.95, 1.07, look.build)
	var head_s := lerpf(0.9, 1.12, look.head)

	var skin_c := _c("skin")
	var coat_c := _c("outfit_color")
	var trim_c := _c("trim_color")
	var pants_c := Color.html(str(look.get("pants", coat_c.darkened(0.55).to_html(false))))
	var boots_c := Color.html(str(look.get("boots", "#4a3326")))
	accent_color = Color.html(str(look.get("accent", trim_c.lerp(Color(0.42, 0.88, 0.82), 0.6).to_html(false))))

	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	scaler = Node3D.new()
	scaler.name = "Scaler"
	scaler.scale = Vector3(height * bw, height, height * bz)
	body.add_child(scaler)
	var inst := RIG_SCENE.instantiate()
	scaler.add_child(inst)
	skel = inst.find_child("Skeleton3D", true, false) as Skeleton3D
	for ch in skel.get_children():
		if ch is MeshInstance3D:
			_parts[String(ch.name)] = ch
			ch.visible = false
	rig = Rig.new()
	rig.setup(skel)

	_mats = {
		"skin": _mat(skin_c, 0.008), "coat": _mat(coat_c), "trim": _mat(trim_c), "pants": _mat(pants_c),
		"boots": _mat(boots_c), "accent": Mats.toon(accent_color, true, 0.01, accent_color * 0.15),
	}
	_body_mats.append(_mats.accent)
	var outfit := int(look.get("outfit", 0))
	_show("torso", "coat")
	_show("neckline", "skin")
	_show("pelvis", "pants")
	_show("belt", "trim")
	match outfit:
		0:  # Long coat: high collar, lapels, long flared tails
			_show("collar", "coat")
			_show("lapels", "trim")
			_show("coat_tails", "coat")
			_show("coat_hem", "trim")
		1:  # Tunic: pleated skirt and a sash
			_show("skirt", "coat")
			_show("sash", "trim")
		2:  # Light armour: breastplate and faulds
			_show("breastplate", "trim")
			_show("faulds", "trim")
			_show("collar", "accent")
	_show("pauldron_armour" if outfit == 2 else "pauldron", "trim")
	_show("arm_upper", "coat")
	_show("arm_fore", "coat" if outfit == 0 else "skin")
	_show("cuff", "trim")
	_show("hands", "skin")
	_show("thigh", "pants")
	_show("shin", "pants")
	_show("boot", "boots")

	# Rigid parts ride on bones. The scaler's build widening is undone on them.
	var undo := Vector3(1.0 / bw, 1.0, 1.0 / bz)
	head = _attach("head", Vector3(0, 1.56, 0), undo * head_s)
	chest = _attach("chest", Vector3(0, 0.96, 0), undo)
	palm_r = _attach("hand_r", Vector3(0.25, 0.89, 0), undo)
	palm_l = _attach("hand_l", Vector3(-0.25, 0.89, 0), undo)
	_build_head(_mats.skin, skin_c)
	_build_weapon(weapon, with_offhand)
	_last_pos = global_position if is_inside_tree() else Vector3.ZERO
	# A dedicated server never draws anyone: skip posing there.
	set_process(not Net.dedicated)
	_clip = {}
	_windup = -1.0
	_update_pose(0.0)


func _mat(c: Color, thickness := 0.012) -> ShaderMaterial:
	var m := Mats.toon(c, true, thickness)
	_body_mats.append(m)
	return m


func _show(part: String, mat_key: String) -> void:
	var mi: MeshInstance3D = _parts.get(part)
	if mi == null:
		return
	mi.visible = true
	mi.material_override = _mats[mat_key]
	all_meshes.append(mi)


## A node that follows a bone, framed so that at rest it sits at `at` with the
## character's own axes.
func _attach(bone: String, at: Vector3, scl: Vector3) -> Node3D:
	var ba := BoneAttachment3D.new()
	ba.name = bone.capitalize().replace(" ", "") + "Bone"
	ba.bone_name = bone
	skel.add_child(ba)
	var n := Node3D.new()
	n.name = bone.capitalize().replace(" ", "")
	var rest: Transform3D = rig.rest_global[bone]
	n.transform = rest.affine_inverse() * Transform3D(Basis.from_scale(scl), at)
	ba.add_child(n)
	return n


func _build_head(skin: ShaderMaterial, skin_c: Color) -> void:
	_add(head, Parts.get_mesh("head"), skin)
	# Big anime eyes: white, an iris that darkens toward the top, pupil, two
	# highlights, a heavy upper lash line with a flick at the outer corner.
	var eye_size := lerpf(0.85, 1.3, look.eye_size)
	var shape := int(look.eye_shape)
	var eye_scale := Vector3(0.9, 1.3, 0.32)
	var eye_tilt := 0.0
	if shape == 1:      # sharp
		eye_scale = Vector3(1.05, 0.95, 0.32)
		eye_tilt = 10.0
	elif shape == 2:    # gentle
		eye_scale = Vector3(1.0, 1.15, 0.32)
		eye_tilt = -5.0
	var white := Mats.toon(Color(0.98, 0.98, 1.0), false, 0.0, Color(0.25, 0.25, 0.28), 0.0)
	var dark := Mats.toon(Color(0.1, 0.07, 0.1), false, 0.0, Color(0.02, 0.02, 0.03), 0.0)
	var shine := Mats.toon(Color.WHITE, false, 0.0, Color(1, 1, 1))
	var lash_c := _c("hair_color").darkened(0.55).lerp(Color(0.08, 0.06, 0.08), 0.6)
	var lash := Mats.toon(lash_c, false, 0.0, lash_c * 0.2, 0.0)
	var top_y := 0.034 * eye_scale.y
	for sx in [-1.0, 1.0]:
		var iris_c := _c("eye_l" if sx < 0 else "eye_r")
		var eye := Node3D.new()
		eye.position = Vector3(0.056 * sx, 0.15, -0.122)
		eye.rotation_degrees = Vector3(0, 0, eye_tilt * sx)
		eye.scale = Vector3.ONE * eye_size
		head.add_child(eye)
		_add(eye, Mats.sphere(0.034, 14, 10), white, Vector3.ZERO, Vector3.ZERO, eye_scale * Vector3(1.15, 1.0, 1.0))
		var iris := Mats.toon(iris_c, false, 0.0, iris_c * 0.3, 0.0)
		iris.set_shader_parameter("albedo2", iris_c.darkened(0.55))
		iris.set_shader_parameter("gradient", 1.0)
		iris.set_shader_parameter("grad_top", -0.012)
		iris.set_shader_parameter("grad_bottom", 0.022)
		_add(eye, Mats.sphere(0.027, 14, 10), iris, Vector3(0, -0.003, -0.007), Vector3.ZERO, eye_scale * Vector3(0.95, 1.05, 1.0))
		_add(eye, Mats.sphere(0.0115, 10, 8), dark, Vector3(0, -0.002, -0.012), Vector3.ZERO, eye_scale * Vector3(0.85, 1.05, 1.0))
		_add(eye, Mats.sphere(0.0075, 8, 6), shine, Vector3(0.009 * -sx, 0.012, -0.016))
		_add(eye, Mats.sphere(0.0038, 6, 4), shine, Vector3(-0.007 * -sx, -0.012, -0.016))
		# Upper lash: thick across the top, flicking out at the outer corner.
		_add(eye, Mats.box(Vector3(0.062, 0.011, 0.012)), lash, Vector3(0.002 * sx, top_y + 0.001, -0.006), Vector3(0, 0, -5.0 * sx))
		_add(eye, Mats.box(Vector3(0.024, 0.009, 0.01)), lash, Vector3(0.036 * sx, top_y - 0.006, -0.003), Vector3(0, 0, -28.0 * sx))
		# Lower lash hint at the outer half
		_add(eye, Mats.box(Vector3(0.022, 0.004, 0.006)), lash, Vector3(0.014 * sx, -top_y + 0.004, -0.008), Vector3(0, 0, 8.0 * sx))
		# Brow: thin, sitting well above the eye, gently arched.
		var brow_tilt: float = (6.0 if shape == 1 else -7.0) * sx
		_add(head, Mats.box(Vector3(0.05, 0.0085, 0.01)), Mats.toon(_c("hair_color").darkened(0.25), false),
			Vector3(0.058 * sx, 0.15 + top_y * eye_size + 0.03, -0.131), Vector3(0, 0, brow_tilt))
	# Mouth: a small soft line, and a faint blush under the eyes.
	_add(head, Mats.box(Vector3(0.022, 0.0045, 0.006)), Mats.toon(skin_c.darkened(0.42), false), Vector3(0, 0.083, -0.101))
	var blush := Mats.toon(skin_c.lerp(Color(1.0, 0.45, 0.45), 0.35), false, 0.0, Color(0, 0, 0), 0.0)
	for sx in [-1.0, 1.0]:
		_add(head, Mats.sphere(0.016, 8, 6), blush, Vector3(0.07 * sx, 0.112, -0.112), Vector3.ZERO, Vector3(1.3, 0.55, 0.3))
	_build_hair()


func _build_hair() -> void:
	var hair := _mat(_c("hair_color"), 0.01)
	var mesh := Parts.get_mesh("hair_%d" % int(look.hair_style))
	_add(head, mesh, hair)
	if look.hair_gradient and mesh:
		# Two-tone: tips fade in over the lower part of whatever this style covers.
		var box := mesh.get_aabb()
		var top := box.position.y + box.size.y
		hair.set_shader_parameter("albedo2", _c("hair_color2"))
		hair.set_shader_parameter("gradient", 1.0)
		hair.set_shader_parameter("grad_top", lerpf(box.position.y, top, 0.62))
		hair.set_shader_parameter("grad_bottom", box.position.y + box.size.y * 0.08)
	if mesh:
		var hb := mesh.get_aabb()
		hair.set_shader_parameter("sheen", 0.4)
		hair.set_shader_parameter("sheen_y", hb.position.y + hb.size.y * 0.8)


# ---------------------------------------------------------------- weapons

## Swap the weapon in hand without rebuilding the body.
func set_weapon(kind: String, with_offhand := false) -> void:
	if skel == null:
		return
	_build_weapon(kind, with_offhand)
	cancel_action()


func _build_weapon(kind: String, with_offhand: bool) -> void:
	for n in [sword, offhand_node, bow]:
		if n and is_instance_valid(n):
			for ch in n.find_children("*", "MeshInstance3D", true, false):
				all_meshes.erase(ch)
			n.queue_free()
	sword = null
	offhand_node = null
	bow = null
	_arrow = null
	weapon_kind = kind
	offhand = with_offhand and kind in ["sword", "dagger"]
	var wdef: Dictionary = GameData.WEAPONS.get(kind, {})
	stance = str(wdef.get("stance", "1h"))
	if kind == "bow":
		bow = _make_bow()
	else:
		sword = _make_blade(palm_r, kind, "Sword")
		if offhand:
			offhand_node = _make_blade(palm_l, kind, "Offhand")
	# Two-handed grip: the left hand sits below the right on the handle.
	rig.weapon_grip = Transform3D(Basis(), Vector3(0, 0, 0.19))


func _make_blade(palm: Node3D, kind: String, n: String) -> Node3D:
	var root := Node3D.new()
	root.name = n
	palm.add_child(root)
	var holder := Node3D.new()
	holder.name = "Holder"
	holder.rotation_degrees = Vector3(-90, 0, 0)
	root.add_child(holder)
	var steel := Color(0.86, 0.9, 0.95)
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
	_add(holder, Parts.get_mesh("w_%s_grip" % kind), Mats.toon(Color(0.25, 0.18, 0.14), true, 0.004))
	return root


## Bow in the left hand: limbs along the palm's z, string on the +y (archer)
## side. The string is two thin pieces re-aimed every frame so it can be drawn.
func _make_bow() -> Node3D:
	var root := Node3D.new()
	root.name = "Bow"
	palm_l.add_child(root)
	var wood := Mats.toon(Color(0.42, 0.28, 0.18), true, 0.006, Color(0, 0, 0), 0.4)
	blade_mat = wood
	var trim := Mats.toon(_c("trim_color"), true, 0.005)
	if Parts.has("w_bow_limbs"):
		_add(root, Parts.get_mesh("w_bow_limbs"), wood)
		_add(root, Parts.get_mesh("w_bow_grip"), trim)
	else:
		for sz in [-1.0, 1.0]:
			_add(root, Mats.box(Vector3(0.03, 0.04, 0.62)), wood, Vector3(0, 0.03, 0.3 * sz), Vector3(-12.0 * sz, 0, 0))
		_add(root, Mats.box(Vector3(0.045, 0.05, 0.14)), trim)
	var string_mat := Mats.toon(Color(0.92, 0.9, 0.84), false, 0.0, Color(0.3, 0.3, 0.3), 0.0)
	var cyl := Mats.cylinder(0.0045, 0.0045, 1.0)
	_string_a = Mats.mesh(cyl, string_mat)
	_string_b = Mats.mesh(cyl, string_mat)
	root.add_child(_string_a)
	root.add_child(_string_b)
	_arrow = Node3D.new()
	_arrow.name = "Arrow"
	root.add_child(_arrow)
	var shaft := Mats.toon(Color(0.62, 0.48, 0.32), true, 0.004)
	if Parts.has("w_arrow"):
		_add(_arrow, Parts.get_mesh("w_arrow"), shaft)
	else:
		_add(_arrow, Mats.cylinder(0.008, 0.008, 0.76), shaft, Vector3(0, 0.38, 0))
		_add(_arrow, Mats.cylinder(0.0, 0.02, 0.07), Mats.toon(Color(0.8, 0.84, 0.9), true, 0.004), Vector3(0, 0.79, 0))
	_arrow.visible = false
	return root


func _update_bow(pose: Dictionary) -> void:
	if bow == null or _string_a == null:
		return
	var top := BOW_TIP
	var bot := Vector3(BOW_TIP.x, BOW_TIP.y, -BOW_TIP.z)
	var rest := Vector3(0, BOW_REST, 0)
	var nock := rest
	var drawn := 0.0
	if float(pose.get("ikr_w", 0.0)) > 0.5 and _loose <= 0.0:
		# The string follows the right hand's fingers while drawing.
		var bow_frame := rig.palm("l")
		var hand := bow_frame.affine_inverse() * rig.palm("r").origin
		var d := clampf(hand.y - BOW_REST, 0.0, 0.62)
		if hand.length() < 0.9 and d > 0.04:
			drawn = d
			nock = Vector3(clampf(hand.x, -0.05, 0.05), BOW_REST + d, clampf(hand.z, -0.06, 0.06))
	_aim_string(_string_a, top, nock)
	_aim_string(_string_b, bot, nock)
	_arrow.visible = drawn > 0.12
	if _arrow.visible:
		# Nocked arrow: from the string through the grip.
		var dir := (Vector3(0, 0.0, 0) - nock).normalized()
		_arrow.transform = Transform3D(_basis_y(dir), nock)


func _aim_string(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len := maxf(d.length(), 0.001)
	var bs := _basis_y(d / len)
	mi.transform = Transform3D(bs.scaled_local(Vector3(1, len, 1)), (a + b) * 0.5)


static func _basis_y(y: Vector3) -> Basis:
	var x := Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)


## Blade tip and base in world space, for the weapon swing trail.
func blade_points() -> Array:
	if sword == null:
		return []
	var holder := sword.get_child(0) as Node3D
	var len: float = BLADE_LEN.get(weapon_kind, 0.95)
	return [holder.global_transform * Vector3(0, 0.15, 0), holder.global_transform * Vector3(0, 0.15 + len, 0)]


func hit_flash() -> void:
	_flash = 1.0


func _add(parent: Node3D, m: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := Mats.mesh(m, mat, pos, rot, scl)
	parent.add_child(mi)
	all_meshes.append(mi)
	return mi


# ---------------------------------------------------------------- actions

## Play an attack clip. hit_times are seconds from now; the clip's marks land
## on them. from_windup continues from a held mob wind-up.
func play_attack(clip_name: String, hit_times: Array, duration: float, from_windup := false) -> void:
	var start := _hold_ct if from_windup and clip_name == _clip_name and _windup >= 0.0 else 0.0
	_start(clip_name, hit_times, duration, start)
	var last := float(hit_times[-1]) if hit_times.size() > 0 else duration * 0.5
	_lock_t = minf(last + 0.1, duration)


## A mob attack: move into the wind-up pose and hold it (with a shiver) until
## play_attack strikes.
func play_windup(clip_name: String, windup: float) -> void:
	_start(clip_name, [], windup + 2.0, 0.0)
	if _clip.is_empty():
		return
	_windup = windup
	_hold_ct = 0.0
	var first := float(_clip.marks[0]) if (_clip.marks as Array).size() > 0 else float(_clip.len) * 0.4
	# Hold at the last key before the first strike: the wind-up pose.
	for tr in _clip.tracks.values():
		for k in tr:
			var kt := float(k[0])
			if kt < first - 0.001 and kt > _hold_ct:
				_hold_ct = kt
	_lock_t = windup + 2.0


func play_dodge(duration: float, backstep := false) -> void:
	_start("backstep" if backstep else "dodge", [], duration, 0.0)
	_lock_t = duration


func play_stagger() -> void:
	_start("stagger", [], 0.45, 0.0)
	_lock_t = 0.2


func play_parry() -> void:
	_start("parry_" + stance, [], 0.4, 0.0)
	_lock_t = 0.2


func cancel_action() -> void:
	_clip = {}
	_clip_name = ""
	_windup = -1.0


func is_acting() -> bool:
	return not _clip.is_empty() and _act_t < _act_len


func _start(clip_name: String, hits: Array, duration: float, start_ct: float) -> void:
	var c := Anim.get_clip(clip_name)
	if not _last_pose.is_empty():
		_prev_pose = _last_pose
		_xfade = XFADE if start_ct <= 0.0 else 0.0
	_clip = c
	_clip_name = clip_name
	_hits = hits
	_act_t = 0.0
	_act_len = maxf(duration, 0.05)
	_start_ct = start_ct
	_windup = -1.0
	_hold_end = false
	_fx_i = 0
	_mark_i = 0
	_loose = 0.0
	_spin_deg = 0.0
	if c.is_empty():
		return
	var fx: Array = c.fx
	while _fx_i < fx.size() and float(fx[_fx_i][0]) < start_ct:
		_fx_i += 1
	var marks: Array = c.marks
	while _mark_i < marks.size() and float(marks[_mark_i]) < start_ct:
		_mark_i += 1


func set_glow(amount: float, color: Color) -> void:
	charging = amount
	if blade_mat:
		blade_mat.set_shader_parameter("emission", color * amount)
		blade_mat.set_shader_parameter("emission_energy", 2.5)


## Death: slump, then every part turns into glowing light and fades away.
func dissolve(duration := 2.2) -> void:
	_start("death", [], 1.0, 0.0)
	_hold_end = true
	_dissolving = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dissolve_light.gdshader")
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_callback(func():
		for mi in all_meshes:
			if is_instance_valid(mi):
				mi.material_override = mat)
	tw.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	var tw2 := create_tween()
	tw2.tween_interval(0.35)
	tw2.tween_property(body, "position:y", 0.5, duration).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if skel == null:
		return
	_time += delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		for m in _body_mats:
			m.set_shader_parameter("flash", _flash * 0.8)
	# Where are we actually moving, in our own frame? (Works for remote copies too.)
	var gp := global_position
	var v := (gp - _last_pos) / maxf(delta, 0.0001)
	_last_pos = gp
	v.y = 0.0
	if v.length() > 0.4 and v.length() < 40.0:
		var local := global_transform.basis.inverse() * v
		local.y = 0.0
		_move = _move.lerp(local.normalized(), clampf(delta * 10.0, 0.0, 1.0)).normalized()
	_speed = lerpf(_speed, clampf(speed_ratio, 0.0, 1.6), clampf(delta * 9.0, 0.0, 1.0))
	_update_pose(delta)


func _update_pose(delta: float) -> void:
	var base := _base_pose(delta)
	var out := base
	body.rotation = Vector3.ZERO
	if not _dissolving:
		body.position = Vector3.ZERO
	if not _clip.is_empty():
		var dt := delta * time_scale
		_act_t += dt
		_loose = maxf(_loose - dt, 0.0)
		var ct: float
		if _windup >= 0.0:
			ct = lerpf(0.0, _hold_ct, clampf(_act_t / maxf(_windup * 0.6, 0.01), 0.0, 1.0))
		else:
			ct = Anim.warp(_clip, _act_t, _hits, _act_len, _start_ct)
		if _act_t >= _act_len and not _hold_end:
			_clip = {}
			_clip_name = ""
		else:
			ct = minf(ct, float(_clip.len))
			out = Anim.sample(_clip, ct, base)
			if _windup >= 0.0 and _act_t > _windup * 0.6:
				# Shiver while the strike is held back.
				var s := sin(_time * 55.0) * 2.5
				out["arm_r"] = (out.get("arm_r", Quaternion()) as Quaternion) * Anim.q(Vector3(s, s * 0.5, 0))
			_body_motion(ct)
			_emit_events(ct)
			# Once the swing is through, moving takes the legs back.
			var free := _act_t > _lock_t and _speed > 0.15
			_legs_w = clampf(_legs_w + (delta * 10.0 if free else -delta * 20.0), 0.0, 1.0)
			if _legs_w > 0.0:
				out = Anim.blend(out, base, _legs_w, LEG_KEYS)
	else:
		_legs_w = 0.0
	if _xfade > 0.0 and not _prev_pose.is_empty():
		out = Anim.blend(out, _prev_pose, _xfade / XFADE)
		_xfade = maxf(_xfade - delta * maxf(time_scale, 0.2), 0.0)
	rig.apply(out)
	_last_pose = out
	_update_bow(out)


func _body_motion(ct: float) -> void:
	var c := _clip
	if c.spin != 0.0:
		var sp: Vector2 = c.spin_span
		var k := clampf((ct - sp.x) / maxf(sp.y - sp.x, 0.01), 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		body.rotation.y = deg_to_rad(float(c.spin) * k)
	if c.hop != 0.0:
		var hp: Vector2 = c.hop_span
		var k := clampf((ct - hp.x) / maxf(hp.y - hp.x, 0.01), 0.0, 1.0)
		# Fast rise, brief hang, fast drop.
		body.position.y = float(c.hop) * sin(pow(k, 0.85) * PI)


func _emit_events(ct: float) -> void:
	var fx: Array = _clip.fx
	while _fx_i < fx.size() and ct >= float(fx[_fx_i][0]):
		var e: Array = fx[_fx_i]
		_fx_i += 1
		if time_scale > 0.0 and is_inside_tree():
			Vfx.play(str(e[1]), self, e[2] if e.size() > 2 else {})
	var marks: Array = _clip.marks
	while _mark_i < marks.size() and ct >= float(marks[_mark_i]):
		_mark_i += 1
		if bow:
			_loose = 0.12


## Colour for a clip's effect name ("gold", "accent", ...); light attacks use fx_tint.
func fx_color(key: String) -> Color:
	if key == "accent":
		return accent_color.lerp(Color.WHITE, 0.2)
	if FX_COLORS.has(key):
		return FX_COLORS[key]
	return fx_tint


# ---------------------------------------------------------------- locomotion

func _base_pose(delta: float) -> Dictionary:
	var st: Dictionary = AnimClips.STANCES.get(stance, AnimClips.STANCES["1h"])
	var r := {}
	_layer(r, st.idle, 1.0)
	var s := _speed
	var run := clampf((s - 0.55) / 0.4, 0.0, 1.0)     # 0 walk .. 1 run
	var w := clampf(s * 4.0, 0.0, 1.0)                 # 0 standing .. 1 moving
	_layer(r, st.run, w * float(st.run_w))
	if offhand:
		# Second blade: held low like the first, trailing behind on the run.
		r["hand_l"] = Vector3(-106, 0, 8).lerp(Vector3(-150, 0, 0), w)
		_add_v(r, "fore_l", Vector3(16, 0, 0))

	# Idle breathing
	_add_v(r, "torso", Vector3(sin(_time * 1.8) * 1.4 * (1.0 - w), sin(_time * 0.7) * 1.5 * (1.0 - w), 0))
	_add_v(r, "root", Vector3(0, sin(_time * 1.8) * 0.004 * (1.0 - w), 0))

	# Gait: the feet plant and swing along the move direction, never sliding.
	var sf := lerpf(0.62, 0.4, run)                     # share of the cycle a foot is planted
	var half := 0.07 + 0.27 * minf(s, 1.35)             # half a stride, metres
	var speed_ms := s * GameData.RUN_SPEED
	if speed_ms > 0.05:
		_phase = fmod(_phase + delta * speed_ms * sf / (2.0 * half) * 0.5, 1.0)
	var m := Vector3(_move.x, 0, _move.z).normalized() if _move.length() > 0.1 else Vector3(0, 0, -1)
	var lift := lerpf(0.09, 0.26, run)
	for side in ["r", "l"]:
		var sx := 1.0 if side == "r" else -1.0
		var u := fmod(_phase + (0.0 if side == "r" else 0.5), 1.0)
		var off := 0.0
		var y := 0.1
		var toe := 0.0
		if u < sf:
			off = lerpf(half, -half, u / sf)
			toe = -14.0 * run * smoothstep(0.6, 1.0, u / sf)        # push off
		else:
			var k := (u - sf) / (1.0 - sf)
			off = lerpf(-half, half, k * k * (3.0 - 2.0 * k))
			y += lift * sin(k * PI)
			toe = lerpf(-20.0 * run, 12.0, k)
		var idle_foot: Vector3 = r.get("foot_" + side, Vector3(0.11 * sx, 0.1, 0.0))
		var gait := Vector3(lerpf(0.11, 0.085, run) * sx, y, 0) + m * off
		r["foot_" + side] = idle_foot.lerp(gait, w)
		r["toe_" + side] = lerpf(float(r.get("toe_" + side, 0.0)), toe, w)
	var cyc := cos(_phase * TAU)
	var bounce := -lerpf(0.012, 0.045, run) * cos(_phase * TAU * 2.0 - sf * PI)
	_add_v(r, "root", Vector3(0, (-0.03 * run + bounce) * w, 0))
	# Lean into the move, twist hips with the stride, counter with the shoulders.
	var fwd := -m.z
	_add_v(r, "torso", Vector3(-(5.0 + 9.0 * run) * fwd * w, -11.0 * cyc * w, 5.0 * m.x * run * w))
	_add_v(r, "hips", Vector3(-3.0 * run * w, 9.0 * cyc * w, 0))
	_add_v(r, "head", Vector3((3.0 + 6.0 * run) * fwd * w, 6.0 * cyc * w, 0))
	# Arms swing against the legs; the carrying arm swings less.
	var carry_r := stance in ["1h", "2h"]
	var swing := (20.0 + 22.0 * run) * w
	var rw := 1.0 - float(st.run_w) * 0.75 if carry_r else 1.0
	var lw := 1.0 - float(st.run_w) * 0.75 if stance == "bow" else 1.0
	_add_v(r, "arm_r", Vector3(-swing * cyc * rw, 0, 4.0 * run * w))
	_add_v(r, "arm_l", Vector3(swing * cyc * lw, 0, -4.0 * run * w))
	_add_v(r, "fore_r", Vector3((15.0 + 45.0 * run) * w * rw, 0, 0))
	_add_v(r, "fore_l", Vector3((15.0 + 45.0 * run) * w * lw, 0, 0))

	# Guard, Art charge and air overlays
	_guard_w = move_toward(_guard_w, 1.0 if guard else 0.0, delta * 12.0)
	if _guard_w > 0.0:
		_layer(r, st.guard, _guard_w)
	_charge_w = move_toward(_charge_w, clampf(charging * 2.5, 0.0, 1.0), delta * 6.0)
	if _charge_w > 0.0:
		_layer(r, st.charge, _charge_w)
		_add_v(r, "arm_r", Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5), 0) * _charge_w)
	_air_w = move_toward(_air_w, 1.0 if airborne else 0.0, delta * 8.0)
	if _air_w > 0.0:
		_layer(r, {"foot_r": Vector3(0.12, 0.38, -0.16), "foot_l": Vector3(-0.12, 0.24, 0.12), "toe_r": -20.0,
			"toe_l": -30.0}, _air_w)
		_add_v(r, "arm_l", Vector3(10, 0, -25) * _air_w)
		_add_v(r, "torso", Vector3(-6, 0, 0) * _air_w)
	return _to_pose(r)


## Blend a raw (degree) pose layer over r by w.
static func _layer(r: Dictionary, layer: Dictionary, w: float) -> void:
	if w <= 0.0:
		return
	for k in layer:
		r[k] = Anim.lerp_value(r.get(k, _raw_default(k)), layer[k], w)


static func _raw_default(k: String) -> Variant:
	match k:
		"root", "ikr":
			return Vector3.ZERO if k == "root" else Vector3(0.1, 0.3, -0.25)
		"foot_r":
			return Vector3(0.11, 0.1, 0.0)
		"foot_l":
			return Vector3(-0.11, 0.1, 0.0)
		"toe_r", "toe_l", "lgrip", "ikr_w", "fk_legs":
			return 0.0
	return Vector3.ZERO


static func _add_v(r: Dictionary, k: String, v: Vector3) -> void:
	r[k] = (r.get(k, Vector3.ZERO) as Vector3) + v


## Raw degrees -> the Rig's pose format (quaternions, torso split).
static func _to_pose(r: Dictionary) -> Dictionary:
	var p := {}
	for k in r:
		var v: Variant = r[k]
		if k == "torso":
			var t: Vector3 = v
			p["spine"] = Anim.q(t * 0.4 + (r.get("spine", Vector3.ZERO) as Vector3))
			p["chest"] = Anim.q(t * 0.6 + (r.get("chest", Vector3.ZERO) as Vector3))
		elif k in Anim.BONES:
			if not (k in ["spine", "chest"] and r.has("torso")):
				p[k] = Anim.q(v)
		else:
			p[k] = v
	return p
