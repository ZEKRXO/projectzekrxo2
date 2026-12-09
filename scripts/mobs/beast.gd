class_name Beast
extends Node3D
## A monster or animal body: one of the CC0 animal and monster glTFs
## (Quaternius), re-coloured and dressed from its kind (tusks, a bristle mane,
## glowing antlers), with a toon look that matches the people. Animated by an
## AnimationTree that blends locomotion by speed and plays time-warped
## actions on top, the same way Avatar does, so a beast's bite lands exactly
## on its hit.
##
## The models face +Z in their files; the inner pivot turns them to face -Z
## like everything else.

const LIB := "b"
const KINDS := {
	"boar": {"scene": "res://assets/models/beasts/Boar.glb", "height": 1.05,
		"colors": {"Hide": Color(0.3, 0.22, 0.17), "Hooves": Color(0.12, 0.1, 0.09), "Snout": Color(0.42, 0.28, 0.25),
			"Tusk": Color(0.93, 0.89, 0.78), "Mane": Color(0.13, 0.1, 0.09), "Eye": Color(0.9, 0.3, 0.12)},
		"glow": ["Eye"], "clips": {"hurt": "HitReact", "roar": "Roar"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Run"}, "walk_speed": 1.2, "run_speed": 5.5},
	"wolf": {"scene": "res://assets/models/beasts/Wolf.glb", "height": 0.95,
		"colors": {"Main": Color(0.34, 0.35, 0.38), "Main_Light": Color(0.7, 0.71, 0.72), "Nose": Color(0.06, 0.06, 0.07),
			"Eyes_Black": Color(0.95, 0.7, 0.25)},
		"glow": ["Eyes_Black"], "clips": {"hurt": "Idle_HitReact1"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.4, "run_speed": 7.5},
	"warden": {"scene": "res://assets/models/beasts/Stag.glb", "height": 4.6,
		"colors": {"Material": Color(0.22, 0.24, 0.28), "Material.001": Color(0.16, 0.95, 0.85), "Material.003": Color(0.4, 0.42, 0.46),
			"Material.010": Color(0.12, 0.12, 0.15), "Material.011": Color(0.6, 1.0, 0.95)},
		"glow": ["Material.001", "Material.011"], "extras": "warden",
		"clips": {"hurt": "Idle_HitReact1", "roar": "Jump_toIdle"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 3.2, "run_speed": 9.0},
	"stag": {"scene": "res://assets/models/beasts/Stag.glb", "height": 1.9,
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.4, "run_speed": 8.0},
	"fox": {"scene": "res://assets/models/beasts/Fox.glb", "height": 0.55,
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.1, "run_speed": 6.0},
	"cow": {"scene": "res://assets/models/beasts/Cow.glb", "height": 1.45, "hide": [],
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.0, "run_speed": 5.0},
	"horse": {"scene": "res://assets/models/beasts/Horse.glb", "height": 1.7,
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.5, "run_speed": 8.0},
	"donkey": {"scene": "res://assets/models/beasts/Donkey.glb", "height": 1.3,
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Gallop"}, "walk_speed": 1.2, "run_speed": 5.5},
	"slime": {"scene": "res://assets/models/beasts/blob/GreenBlob.gltf", "height": 0.85, "blob": true,
		"clips": {"hurt": "HitRecieve"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Walk"}, "walk_speed": 1.6, "run_speed": 3.2},
	"spiky_slime": {"scene": "res://assets/models/beasts/blob/GreenSpikyBlob.gltf", "height": 1.0, "blob": true,
		"clips": {"hurt": "HitRecieve"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Walk"}, "walk_speed": 1.6, "run_speed": 3.2},
	"sporecap": {"scene": "res://assets/models/beasts/blob/Mushnub.gltf", "height": 1.1, "blob": true,
		"clips": {"hurt": "HitRecieve"},
		"loco": {"idle": "Idle", "walk": "Walk", "run": "Walk"}, "walk_speed": 1.2, "run_speed": 2.6},
}

static var _scale_cache := {}

var kind := ""
var kdef: Dictionary = {}
var skeleton: Skeleton3D
var tree: AnimationTree
var time_scale := 1.0
var move_speed := 0.0           # ground speed (m/s), set by the owner every frame
var expression := ""
var _pivot: Node3D
var _mats: Array[ShaderMaterial] = []
var _glow_mats: Array[ShaderMaterial] = []
var _loco := "idle"
var _act: Dictionary = {}
var _act_t := 0.0
var _w := 0.0
var _w_target := 0.0
var _fade := 0.12
var _slot := 0
var _flash := 0.0
var _glow := 0.0
var _glow_color := Color(1.0, 0.4, 0.25)
var _fade_t := -1.0
var _fade_len := 1.4
var _fade_delay := 0.6
var _pause_t := 0.0
var _height := 1.0
var _unit := 1.0                # world metres per model unit


func build(kind_name: String) -> void:
	kind = kind_name
	kdef = KINDS[kind]
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_pivot.rotation.y = PI
	add_child(_pivot)
	var scene: Node3D = (load(kdef.scene) as PackedScene).instantiate()
	scene.name = "Body"
	_pivot.add_child(scene)
	skeleton = scene.find_child("Skeleton3D", true, false)
	var ap: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	# Helper meshes some files carry (an icosphere target) are hidden.
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin == null and m.get_parent() is not BoneAttachment3D and not String(m.name).begins_with("Stag_Horns") \
				and m.mesh and m.mesh.get_aabb().size.length() > 0.0 and String(m.name).to_lower().contains("ico"):
			m.visible = false
	_height = float(kdef.height)
	var s := _model_scale(scene)
	_unit = s
	scene.scale = Vector3.ONE * s
	if kdef.has("length_scale"):
		scene.scale.z *= float(kdef.length_scale)
	_restyle(scene)
	Avatar.char_layers(scene)
	if kdef.get("extras", "") == "boar":
		_boar_extras()
	elif kdef.get("extras", "") == "warden":
		_warden_extras()
	_build_tree(scene, ap)


## Scale that makes the model kdef.height tall (measured once per file).
func _model_scale(scene: Node3D) -> float:
	var key := str(kdef.scene) + "@" + str(kdef.height)
	if _scale_cache.has(key):
		return _scale_cache[key]
	var box := AABB()
	var first := true
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.visible or m.mesh == null:
			continue
		var xf := scene.global_transform.affine_inverse() * m.global_transform if m.is_inside_tree() else _rel(scene, m)
		var b := xf * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var s := float(kdef.height) / maxf(box.size.y, 0.001)
	_scale_cache[key] = s
	return s


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## Replace every material with the toon shader in the kind's colours.
func _restyle(scene: Node3D) -> void:
	var colors: Dictionary = kdef.get("colors", {})
	var hide: Array = kdef.get("hide", [])
	var glow: Array = kdef.get("glow", [])
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			var mname := String(src.resource_name) if src else ""
			var col := Color(0.6, 0.6, 0.6)
			if src is BaseMaterial3D:
				col = (src as BaseMaterial3D).albedo_color
			if colors.has(mname):
				col = colors[mname]
			if mname in hide:
				var hm := ShaderMaterial.new()
				hm.shader = load("res://shaders/hidden.gdshader")
				m.set_surface_override_material(i, hm)
				continue
			var mat := _toon(col)
			if src is BaseMaterial3D and (src as BaseMaterial3D).albedo_texture and not colors.has(mname):
				mat.set_shader_parameter("albedo_tex", (src as BaseMaterial3D).albedo_texture)
				mat.set_shader_parameter("use_tex", 1.0)
				var tint: Color = kdef.get("tint", Color.WHITE)
				mat.set_shader_parameter("albedo", col * tint)
			if mname in glow:
				mat.set_shader_parameter("emission", col * 0.9)
				_glow_mats.append(mat)
			m.set_surface_override_material(i, mat)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _toon(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/char.gdshader")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("shade_tint", Color(0.55, 0.58, 0.82).lerp(color, 0.3))
	m.set_shader_parameter("shadow_lift", 0.1)
	m.set_shader_parameter("rim_strength", 0.25)
	var o := ShaderMaterial.new()
	o.shader = load("res://shaders/outline.gdshader")
	o.set_shader_parameter("thickness", 0.005 * clampf(_height, 0.8, 2.0) / maxf(_unit, 0.0001))
	o.set_shader_parameter("outline_color", color.darkened(0.8))
	o.set_shader_parameter("fade_height", _height * 1.3 + 0.4)
	m.set_shader_parameter("fade_height", _height * 1.3 + 0.4)
	m.next_pass = o
	_mats.append(m)
	return m


func _bone_attach(bone: String) -> BoneAttachment3D:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	return ba


## Tusks curling up from the jaw and a dark bristle mane down the back.
func _boar_extras() -> void:
	var tusk_m := _toon(Color(0.93, 0.89, 0.78))
	var bristle_m := _toon(Color(0.14, 0.1, 0.08))
	var head := _bone_attach("Head")
	for sx in [-1.0, 1.0]:
		var t := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 0.035
		c.height = 0.24
		c.radial_segments = 6
		t.mesh = c
		t.material_override = tusk_m
		head.add_child(t)
		t.set_meta("local", [Vector3(0.07 * sx, 0.05, 0.36), Vector3(-55, 0, -25 * sx)])
	var bones := ["Neck1", "Torso3", "Torso2", "Torso", "Back"]
	for i in bones.size():
		if skeleton.find_bone(bones[i]) < 0:
			continue
		var ba := _bone_attach(bones[i])
		for k in 3:
			var b := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.06
			c.height = 0.22 - 0.03 * absf(float(i) - 1.5)
			c.radial_segments = 4
			b.mesh = c
			b.material_override = bristle_m
			ba.add_child(b)
			b.set_meta("local", [Vector3(0.0, 0.0, -0.06 + 0.06 * k), Vector3(-15, 0, 0)])
	call_deferred("_place_extras")


## The giant stag of the Floor 1 arena: antlers of glowing crystal.
func _warden_extras() -> void:
	var crystal := _toon(Color(0.35, 1.0, 0.92))
	crystal.set_shader_parameter("emission", Color(0.2, 0.85, 0.8))
	_glow_mats.append(crystal)
	var head := _bone_attach("Head")
	for i in 6:
		var c := MeshInstance3D.new()
		var p := PrismMesh.new()
		p.size = Vector3(0.05, 0.22 + 0.04 * (i % 3), 0.05)
		c.mesh = p
		c.material_override = crystal
		head.add_child(c)
		var sx := -1.0 if i % 2 == 0 else 1.0
		c.set_meta("local", [Vector3(0.12 * sx, 0.28 + 0.06 * float(i / 2), 0.02 - 0.03 * float(i / 2)), Vector3(0, 0, -25 * sx)])
	call_deferred("_place_extras")


## Extras are placed in bone space, which needs the skeleton's world scale.
func _place_extras() -> void:
	if skeleton == null:
		return
	var inv := 1.0 / maxf(skeleton.global_basis.get_scale().x, 0.0001)
	for ba in skeleton.get_children():
		if ba is not BoneAttachment3D:
			continue
		for c in ba.get_children():
			if c.has_meta("local"):
				var l: Array = c.get_meta("local")
				c.position = (l[0] as Vector3) * inv
				c.rotation_degrees = l[1]
				c.scale = Vector3.ONE * inv


# ---------------------------------------------------------------- animation

func _build_tree(scene: Node3D, ap: AnimationPlayer) -> void:
	tree = AnimationTree.new()
	scene.add_child(tree)
	tree.root_node = tree.get_path_to(ap.get_parent()) if ap else NodePath("..")
	var lib := AnimationLibrary.new()
	if ap:
		for lname in ap.get_animation_library_list():
			var src := ap.get_animation_library(lname)
			for an in src.get_animation_list():
				var clean := String(an).get_slice("|", String(an).get_slice_count("|") - 1)
				var a := src.get_animation(an).duplicate() as Animation
				if clean in ["Idle", "Walk", "Gallop", "Run", "Charge", "WalkSlow", "Flying_Idle", "Fast_Flying", "Idle_2", "Idle_Headlow", "Idle_2_HeadLow", "Eating"]:
					a.loop_mode = Animation.LOOP_LINEAR
				lib.add_animation(clean, a)
		ap.active = false
	tree.add_animation_library(LIB, lib)
	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeTransition.new()
	loco.xfade_time = 0.25
	var names: Dictionary = kdef.loco
	for k in ["idle", "walk", "run"]:
		loco.add_input(k)
		var a := AnimationNodeAnimation.new()
		a.animation = LIB + "/" + str(names[k])
		bt.add_node("l_" + k, a)
	bt.add_node("loco", loco)
	bt.connect_node("loco", 0, "l_idle")
	bt.connect_node("loco", 1, "l_walk")
	bt.connect_node("loco", 2, "l_run")
	bt.add_node("loco_speed", AnimationNodeTimeScale.new())
	bt.connect_node("loco_speed", 0, "loco")
	var act := AnimationNodeTransition.new()
	act.xfade_time = 0.1
	act.add_input("a")
	act.add_input("b")
	bt.add_node("act", act)
	for s in ["a", "b"]:
		var a := AnimationNodeAnimation.new()
		a.animation = LIB + "/" + str(names.idle)
		bt.add_node("act_" + s, a)
		bt.add_node("seek_" + s, AnimationNodeTimeSeek.new())
		bt.connect_node("seek_" + s, 0, "act_" + s)
	bt.connect_node("act", 0, "seek_a")
	bt.connect_node("act", 1, "seek_b")
	bt.add_node("mix", AnimationNodeBlend2.new())
	bt.connect_node("mix", 0, "loco_speed")
	bt.connect_node("mix", 1, "act")
	bt.add_node("speed", AnimationNodeTimeScale.new())
	bt.connect_node("speed", 0, "mix")
	bt.connect_node("output", 0, "speed")
	tree.tree_root = bt
	tree.active = true
	# Transitions output nothing (the bind pose) until asked for a state.
	tree.set("parameters/loco/transition_request", _loco)
	tree.set("parameters/act/transition_request", "a")
	_p("loco_speed/scale", 1.0)
	_p("speed/scale", 1.0)


func _p(param: String, value: Variant) -> void:
	tree.set("parameters/" + param, value)


## The clip for a role ("hurt", "death", "roar"), falling back to sensible names.
func clip_for(role: String) -> String:
	var named: Dictionary = kdef.get("clips", {})
	if named.has(role) and has_clip(str(named[role])):
		return str(named[role])
	match role:
		"death":
			return "Death"
		"hurt":
			for c in ["HitReact", "Idle_HitReact1", "HitRecieve"]:
				if has_clip(c):
					return c
	return str(kdef.loco.idle)


## Swap the run cycle for another loop (a charge with the head down).
func set_run_override(clip: String) -> void:
	if tree == null:
		return
	var want := clip if clip != "" and has_clip(clip) else str(kdef.loco.run)
	var node := (tree.tree_root as AnimationNodeBlendTree).get_node("l_run") as AnimationNodeAnimation
	if node.animation != LIB + "/" + want:
		node.animation = LIB + "/" + want


func has_clip(clip: String) -> bool:
	return tree.get_animation_library(LIB).has_animation(clip)


func clip_length(clip: String) -> float:
	var lib := tree.get_animation_library(LIB)
	return lib.get_animation(clip).length if lib.has_animation(clip) else 0.0


## Play a one-shot clip, time-warped by knots [game_t, clip_t] (see Avatar).
func play_action(clip: String, knots: Array = [], fade_in := 0.12, fade_out := 0.2, hold := false) -> void:
	if not has_clip(clip):
		return
	var length := clip_length(clip)
	var ks: Array = knots if not knots.is_empty() else [Vector2(0, 0), Vector2(length, length)]
	if not _act.is_empty() and _w > 0.01:
		_slot = 1 - _slot
	var s := "a" if _slot == 0 else "b"
	((tree.tree_root as AnimationNodeBlendTree).get_node("act_" + s) as AnimationNodeAnimation).animation = LIB + "/" + clip
	_act = {"knots": ks, "end": (ks[-1] as Vector2).x, "len": length, "hold": hold, "fade_out": fade_out}
	_act_t = 0.0
	(tree.tree_root as AnimationNodeBlendTree).get_node("act").xfade_time = fade_in if _w > 0.01 else 0.0
	tree.set("parameters/act/transition_request", s)
	_p("seek_" + s + "/seek_request", (ks[0] as Vector2).y)
	_w_target = 1.0
	_fade = fade_in


func stop_action(fade_out := 0.2) -> void:
	_w_target = 0.0
	_fade = fade_out


func is_acting() -> bool:
	return not _act.is_empty() and _w_target > 0.0


func hit_pause(duration := 0.07) -> void:
	_pause_t = maxf(_pause_t, duration)


func hit_flash() -> void:
	_flash = 1.0


func set_glow(amount: float, color := Color(1.0, 0.4, 0.25)) -> void:
	_glow = amount
	_glow_color = color


func dissolve(duration := 1.4, delay := 0.6) -> void:
	_fade_t = 0.0
	_fade_len = duration
	_fade_delay = delay


func blade_points() -> Array:
	return []


func muzzle() -> Vector3:
	return global_position + Vector3(0, _height * 0.6, 0) - global_basis.z * _height * 0.5


func _process(delta: float) -> void:
	if tree == null:
		return
	_pause_t = maxf(_pause_t - delta, 0.0)
	var ts := minf(time_scale, 0.05) if _pause_t > 0.0 else time_scale
	var dt := delta * ts
	# Actions
	if not _act.is_empty():
		_act_t += dt
		var ct := _warp(_act.knots, _act_t)
		_p(("seek_a" if _slot == 0 else "seek_b") + "/seek_request", clampf(ct, 0.0, float(_act.len)))
		if _act_t >= float(_act.end) and not bool(_act.hold) and _w_target > 0.0:
			_w_target = 0.0
			_fade = float(_act.fade_out)
	_w = move_toward(_w, _w_target, dt / maxf(_fade, 0.001))
	if _w <= 0.0 and _w_target <= 0.0:
		_act = {}
	_p("mix/blend_amount", _w)
	# Locomotion by speed, played at a rate that matches the ground speed.
	var spd := move_speed
	var want := "idle"
	var rate := 1.0
	var walk := float(kdef.walk_speed)
	var run := float(kdef.run_speed)
	if spd > walk * 0.3:
		want = "walk"
		rate = spd / walk
	if spd > (walk + run) * 0.5:
		want = "run"
		rate = spd / run
	if want != _loco:
		_loco = want
		tree.set("parameters/loco/transition_request", want)
	_p("loco_speed/scale", clampf(rate, 0.5, 1.8))
	_p("speed/scale", ts)
	_update_fx(delta)


func _warp(knots: Array, t: float) -> float:
	if t <= (knots[0] as Vector2).x:
		return (knots[0] as Vector2).y
	for i in range(1, knots.size()):
		var a: Vector2 = knots[i - 1]
		var b: Vector2 = knots[i]
		if t <= b.x:
			return lerpf(a.y, b.y, (t - a.x) / maxf(b.x - a.x, 1e-5))
	return (knots[-1] as Vector2).y


var _fx_last := Vector4(-1, -1, -1, -1)


func _update_fx(delta: float) -> void:
	_flash = maxf(_flash - delta * 6.0, 0.0)
	var fade := 0.0
	if _fade_t >= 0.0:
		_fade_t += delta
		fade = clampf((_fade_t - _fade_delay) / _fade_len, 0.0, 1.0)
	var key := Vector4(_flash, _glow, fade, _glow_color.h)
	if key == _fx_last:
		return
	_fx_last = key
	for m in _mats:
		m.set_shader_parameter("flash", _flash * 0.7)
		m.set_shader_parameter("glow", _glow)
		m.set_shader_parameter("glow_color", _glow_color)
		m.set_shader_parameter("fade", fade)
		if m.next_pass:
			(m.next_pass as ShaderMaterial).set_shader_parameter("fade", fade)
