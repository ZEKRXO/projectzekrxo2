class_name Avatar
extends Node3D
## A humanoid body for players and town folk: one of the skinned avatar bodies
## (assets/models/avatar_*.glb, built by tools/blender/avatar.py), wearing the
## clothes everyone wears plus the cosmetics in look.cosmetics, coloured from a
## look dictionary and animated by an AnimationTree that layers locomotion, an
## upper-body pose (guard, aim, cast) and one-shot actions that crossfade into
## each other.
##
## Bodies are lit like the world (shaders/avatar*.gdshader). Materials are
## shared by every avatar wearing the same thing; skin and hair colours and
## the hit flash, Art glow and death dissolve are per-character instance
## uniforms.
##
## Out of a fight a player stands at ease: the weapon rides on the back (daggers
## at the small of the back) and the idle is relaxed; anything that looks like
## fighting brings the weapon to hand at once (set_armed).
##
## Actions are time-warped: a move says when (in game time) each of the clip's
## key frames should play, so a swing's impact lands exactly on its hit time
## and a slow wind-up or a long follow-through is a matter of tuning numbers.
##
## The body faces +Z in its file; the inner pivot turns it to face -Z like
## every other model in the game.

const BODIES := {"f": "res://assets/models/avatar_f.glb", "m": "res://assets/models/avatar_m.glb"}
const LIBS := {"f": "res://assets/anim/humanoid_f.res", "m": "res://assets/anim/humanoid_m.res"}
const LIB := "h"

## Region bits on the body (see tools/blender/avatar.py).
enum { R_NECK, R_CHEST, R_BELLY, R_HIPS, R_UPPERARM, R_FOREARM_A, R_FOREARM_B, R_HANDS, R_THIGH_A, R_THIGH_B,
	R_CALF_A, R_CALF_B, R_FEET }

## Skin the clothes everyone wears always cover (never drawn): only the neck,
## the hands and the head show.
const CLOTHED := [R_CHEST, R_BELLY, R_HIPS, R_UPPERARM, R_FOREARM_A, R_FOREARM_B, R_THIGH_A, R_THIGH_B,
	R_CALF_A, R_CALF_B, R_FEET]

## Fine detail maps for the garment shader (tools/textures/gen_char_textures.py).
const CHAR_TEX := {"tex_cloth": "res://assets/textures/char/cloth.png",
	"tex_leather": "res://assets/textures/char/leather.png", "tex_metal": "res://assets/textures/char/metal.png",
	"tex_strand": "res://assets/textures/char/strand.png"}

## Bones the upper-body layer owns.
const UPPER := ["spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "clavicle_r",
	"upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]
const FINGER_ROOTS := ["thumb", "index", "middle", "ring", "pinky"]

## Natural speed (m/s) of each gait clip, to scale playback to the ground speed.
const WALK_NATURAL := 1.45
const JOG_NATURAL := 3.9
const SPRINT_NATURAL := 6.2

## Idle clip per weapon stance.
const STANCE_IDLE := {"unarmed": "Idle_Loop", "1h": "Sword_Idle", "2h": "Sword_Idle", "bow": "Idle_Loop",
	"staff": "Sword_Idle"}
## The ready stance (weapon in hand, standing still) takes the arms from the
## stance clip but stands this far back up toward the relaxed idle: the clip
## alone is a deep crouch, which read as ducking down whenever a fight began.
const READY_UPRIGHT := 0.6
const LOWER := ["pelvis", "spine_01", "spine_02", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r",
	"ball_l", "ball_r"]

## Weapons are modelled along +Y with the grip at the origin; the grip frame
## in each hand comes from the animation library (see build_anim_library.gd).
const BLADE_LEN := {"sword": 0.95, "dagger": 0.38, "greatsword": 1.35}

var look: Dictionary = {}
var body_type := "f"
var weapon_kind := ""
var dual := false
var stance := "unarmed"
## Weapon in hand and the fighting stance (true), or stowed and at ease.
var armed := true
## Players look around now and then while standing at ease (town folk run
## their own routines).
var fidget := false

var skeleton: Skeleton3D
var tree: AnimationTree
var _pivot: Node3D
var _shape: AvatarShape
var parts := {}                    # mesh name -> MeshInstance3D
var _mats: Array[ShaderMaterial] = []   # gear materials (blades, bows, staves)
var _fx_parts: Array[GeometryInstance3D] = []   # visible body parts, for the instance effects
var _face: ShaderMaterial
const FEMALE_TONE := Vector3(0.665, 0.497, 0.346)    # skin_f.png face average
var _back_push := 0.0                # how far a cloak or coat pushes the stowed weapon out

## Materials every avatar shares, by what they show.
static var _shared := {}
var _hand_r: BoneAttachment3D
var _hand_l: BoneAttachment3D
var _back: BoneAttachment3D
var _waist: BoneAttachment3D
var _stow_t := -1.0                 # counts down to letting go of the weapon on the back
var _still_t := 0.0
var _fidget_at := 12.0
var _weapon_r: Node3D
var _weapon_l: Node3D
var _grip_r := Transform3D.IDENTITY
var _grip_l := Transform3D.IDENTITY
var blade_mat: ShaderMaterial
var _bow_string: Array[MeshInstance3D] = []
var _arrow: Node3D
var _staff_tip: Node3D

# ---- state the owner sets every frame
var move_local := Vector2.ZERO      # ground velocity in the body's frame: x right, y forward (m/s)
var airborne := false
var vertical_speed := 0.0
var guard := false
var aim := 0.0                      # 0..1: bow drawn / staff raised (upper-body pose weight)
var aim_pitch := 0.0                # radians, + looks up
var time_scale := 1.0               # hit-stop
var expression := ""                # "", "fight", "hurt", "happy"

# ---- action playback
var _slot := 0                      # active action slot (0 = a, 1 = b)
var _act: Dictionary = {}
var _act_t := 0.0
var _prev: Dictionary = {}
var _prev_t := 0.0
var _w := 0.0                       # action weight now
var _w_target := 0.0
var _fade := 0.12
var _upper_only := false
var _act_mix: AnimationNodeBlend2
var _pose_w := 0.0
var _gait := "idle"
var _air := false
var _stance_now := ""

# ---- face and fx
var _blink_t := 2.0
var _blink := 0.0
var _flash := 0.0
var _glow := 0.0
var _glow_color := Color(0.42, 0.88, 0.82)
var _fade_t := -1.0
var _fade_len := 1.4
var _rng := RandomNumberGenerator.new()
var _pause_t := 0.0
var _fade_delay := 0.6


func build(look_in: Dictionary, weapon := "", dual_wield := false) -> void:
	var new_look := GameData.sanitize_look(look_in)
	var bt := "m" if str(new_look.get("body", "f")) == "m" else "f"
	_rng.randomize()
	if skeleton == null or bt != body_type:
		_make_body(bt)
	look = new_look
	apply_look()
	set_weapon(weapon, dual_wield)


## Characters draw on render layer 2, so ground decals (attack warnings)
## don't paint onto bodies.
static func char_layers(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = 2
	for c in n.get_children():
		char_layers(c)


## Load the body and its animation tree (again only when the body type changes).
func _make_body(bt: String) -> void:
	body_type = bt
	if _pivot:
		_pivot.free()
	parts.clear()
	_weapon_r = null
	_weapon_l = null
	_act = {}
	_prev = {}
	_w = 0.0
	_gait = "idle"
	_air = false
	_stance_now = ""
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	_pivot.rotation.y = PI
	add_child(_pivot)
	var scene: Node3D = (load(BODIES[body_type]) as PackedScene).instantiate()
	scene.name = "Body"
	_pivot.add_child(scene)
	skeleton = scene.find_child("Skeleton3D", true, false)
	for c in skeleton.get_children():
		if c is MeshInstance3D:
			parts[String(c.name)] = c
			c.visible = false
	_build_tree(scene)
	_attach_hands()
	_shape = AvatarShape.new()
	skeleton.add_child(_shape)


## Wear another set of cosmetics (slot -> id): re-dress without reloading the
## body, and refit the stowed weapon over the new clothes.
func set_cosmetics(worn: Dictionary) -> void:
	look["cosmetics"] = GameData.sanitize_worn(worn)
	if skeleton == null:
		return
	apply_look()
	set_weapon(weapon_kind, dual)


## Re-dress and re-colour from `look` without reloading the body: the creator
## calls this on every slider move.
func apply_look() -> void:
	for mi in parts.values():
		(mi as MeshInstance3D).visible = false
	_fx_parts.clear()
	_build_materials()
	_pivot.scale = Vector3.ONE * lerpf(0.93, 1.06, float(look.get("height", 0.5)))
	_shape.build = float(look.get("build", 0.5))
	_shape.head = float(look.get("head", 0.5))
	_fx_last = Vector4(-1, -1, -1, -1)


# ---------------------------------------------------------------- materials

func _c(key: String, fallback := Color.WHITE) -> Color:
	var v := str(look.get(key, ""))
	return Color.html(v) if Color.html_is_valid(v) else fallback


## A material for hand-held gear.
func _mat(color: Color, metal := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/char.gdshader")
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("metal", metal)
	_mats.append(m)
	return m


## The garment material for a colour set (piece -> [colour, trim colour,
## material, trim material], see GameData.BASE_OUTFIT), shared by everyone
## who wears the same thing.
static func garment_material(key: String, colors: Dictionary) -> ShaderMaterial:
	if _shared.has(key):
		return _shared[key]
	var pal := PackedColorArray()
	var trim := PackedColorArray()
	pal.resize(32)
	trim.resize(32)
	for piece in colors:
		var i := GameData.GARMENT_PIECES.find(piece)
		if i < 0 or i >= 32:
			continue
		var e: Array = colors[piece]
		var a := Color.html(str(e[0])).srgb_to_linear()
		var b := Color.html(str(e[1])).srgb_to_linear()
		# Raw floats (the uniform has no colour hint): linear rgb, kind in alpha.
		pal[i] = Color(a.r, a.g, a.b, (float(e[2]) + 0.1) / 8.0)
		trim[i] = Color(b.r, b.g, b.b, (float(e[3]) + 0.1) / 8.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/avatar.gdshader")
	m.set_shader_parameter("pal", pal)
	m.set_shader_parameter("pal_trim", trim)
	for k in CHAR_TEX:
		m.set_shader_parameter(k, load(CHAR_TEX[k]))
	_shared[key] = m
	return m


static func _shared_mat(key: String, shader: String) -> ShaderMaterial:
	if not _shared.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(shader)
		if key == "hair":
			m.set_shader_parameter("tex_strand", load(CHAR_TEX.tex_strand))
		elif key == "eyes":
			m.set_shader_parameter("eye_tex", load("res://assets/textures/char/eye.png"))
		_shared[key] = m
	return _shared[key]


func _build_materials() -> void:
	var skin := _c("skin", Color(1.0, 0.88, 0.8))
	# Skin: only what the clothes leave bare
	var mask := 0
	for r in CLOTHED:
		mask |= 1 << int(r)
	var body := _show("body", _shared_mat("skin", "res://shaders/avatar_skin.gdshader"))
	if body:
		body.set_instance_shader_parameter("skin", skin)
		body.set_instance_shader_parameter("hide_mask", mask)
	# Face: its own material (eyes, blinks and expressions are per character)
	_face = ShaderMaterial.new()
	_face.shader = load("res://shaders/face.gdshader")
	_face.set_shader_parameter("skin", skin)
	_face.set_shader_parameter("masculine", 1.0 if body_type == "m" else 0.0)
	_face.set_shader_parameter("eye_l", _c("eye_l"))
	_face.set_shader_parameter("eye_r", _c("eye_r"))
	var hair := _c("hair_color", Color(0.18, 0.16, 0.22))
	var lash := hair.darkened(0.6).lerp(Color(0.08, 0.06, 0.08), 0.6)
	_face.set_shader_parameter("lash", lash)
	_face.set_shader_parameter("brow", hair.darkened(0.25).lerp(lash, 0.3))
	_face.set_shader_parameter("lips", skin.darkened(0.35).lerp(Color(0.75, 0.3, 0.32), 0.4))
	_face.set_shader_parameter("skin_tex", load("res://assets/textures/char/skin_%s.png" % body_type))
	_face.set_shader_parameter("tex_tone", Vector3(0.643, 0.454, 0.318) if body_type == "m" else FEMALE_TONE)
	_show("head", _face)
	var eyes := _show("eyes", _shared_mat("eyes", "res://shaders/avatar_eye.gdshader"))
	if eyes:
		eyes.set_instance_shader_parameter("iris", _c("eye_l"))
	var brows := _show("brows", _shared_mat("hair", "res://shaders/avatar_hair.gdshader"))
	if brows:
		var bc := hair.darkened(0.45).lerp(Color(0.16, 0.11, 0.08), 0.45)
		brows.set_instance_shader_parameter("albedo", bc)
		brows.set_instance_shader_parameter("albedo2", bc)
		brows.set_instance_shader_parameter("gradient", 0.0)
	# Hair
	var hm := _show("hair_%d" % clampi(int(look.get("hair_style", 0)), 0, 5),
		_shared_mat("hair", "res://shaders/avatar_hair.gdshader"))
	if hm:
		# strands' shadows alias into a net on the forehead
		hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hm.set_instance_shader_parameter("albedo", hair)
		hm.set_instance_shader_parameter("albedo2", _c("hair_color2", hair))
		hm.set_instance_shader_parameter("gradient", 1.0 if bool(look.get("hair_gradient", false)) else 0.0)
	# Cosmetics, and the clothes everyone wears minus what they cover
	var hides := 0
	_back_push = 0.0
	var worn: Dictionary = look.get("cosmetics", {})
	for slot in worn:
		var id := str(worn[slot])
		var c := GameData.cosmetic(id)
		if c.is_empty():
			continue
		_show("cos_" + str(c.mesh), garment_material("cos:" + id, c.colors))
		for piece in GameData.COSMETIC_MESHES[c.mesh].hides:
			hides |= 1 << GameData.GARMENT_PIECES.find(piece)
		match str(c.mesh):
			"cloak":
				_back_push = maxf(_back_push, 0.045)
			"coat", "mantle":
				_back_push = maxf(_back_push, 0.025)
	var outfit := _show("outfit", garment_material("outfit", GameData.BASE_OUTFIT))
	if outfit:
		outfit.set_instance_shader_parameter("hide_pieces", hides)


## Show a part with a material; returns it (null if the model lacks it).
func _show(part: String, mat: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = parts.get(part)
	if mi == null:
		return null
	mi.visible = true
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_fx_parts.append(mi)
	return mi


# ---------------------------------------------------------------- animation tree

func _anim(clip: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = LIB + "/" + clip
	return a


func _upper_filter(node: AnimationNode) -> void:
	node.filter_enabled = true
	for b in UPPER:
		node.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
	for i in skeleton.get_bone_count():
		var bn := skeleton.get_bone_name(i)
		if bn.get_slice("_", 0) in FINGER_ROOTS:
			node.set_filter_path(NodePath("Armature/Skeleton3D:" + bn), true)


func _build_tree(scene: Node3D) -> void:
	tree = AnimationTree.new()
	tree.name = "AnimTree"
	scene.add_child(tree)
	tree.root_node = NodePath("..")
	var lib: AnimationLibrary = load(LIBS[body_type])
	tree.add_animation_library(LIB, lib)
	_grip_r = lib.get_meta("grip_r", Transform3D.IDENTITY)
	_grip_l = lib.get_meta("grip_l", Transform3D.IDENTITY)
	var bt := AnimationNodeBlendTree.new()

	# Idle per stance (a ready stance stands partly upright, see READY_UPRIGHT)
	var idle := AnimationNodeTransition.new()
	idle.xfade_time = 0.4
	var stances := ["unarmed", "1h", "2h", "bow", "staff"]
	for i in stances.size():
		var st: String = stances[i]
		idle.add_input(st)
		if STANCE_IDLE[st] == "Sword_Idle":
			var up := AnimationNodeBlend2.new()
			up.filter_enabled = true
			for b in LOWER:
				up.set_filter_path(NodePath("Armature/Skeleton3D:" + b), true)
			bt.add_node("idle_" + st, up)
			bt.add_node("idle_%s_ready" % st, _anim("Sword_Idle"))
			bt.add_node("idle_%s_tall" % st, _anim("Idle_Loop"))
			bt.connect_node("idle_" + st, 0, "idle_%s_ready" % st)
			bt.connect_node("idle_" + st, 1, "idle_%s_tall" % st)
		else:
			bt.add_node("idle_" + st, _anim(STANCE_IDLE[st]))
	bt.add_node("idle", idle)
	for i in stances.size():
		bt.connect_node("idle", i, "idle_" + stances[i])

	# Walk and jog blend spaces (x right, y forward), sprint
	var walk := AnimationNodeBlendSpace2D.new()
	walk.sync = true
	walk.add_blend_point(_anim("Walk_Fwd_Loop"), Vector2(0, 1), -1, "Walk_Fwd_Loop")
	walk.add_blend_point(_anim("Walk_Bwd_Loop"), Vector2(0, -1), -1, "Walk_Bwd_Loop")
	walk.add_blend_point(_anim("Walk_L_Loop"), Vector2(-1, 0), -1, "Walk_L_Loop")
	walk.add_blend_point(_anim("Walk_R_Loop"), Vector2(1, 0), -1, "Walk_R_Loop")
	bt.add_node("walk", walk)
	var jog := AnimationNodeBlendSpace2D.new()
	jog.sync = true
	var jog_pts := {"Jog_Fwd_Loop": Vector2(0, 1), "Jog_Fwd_L_Loop": Vector2(-0.7, 0.7), "Jog_Fwd_R_Loop": Vector2(0.7, 0.7),
		"Jog_Left_Loop": Vector2(-1, 0), "Jog_Right_Loop": Vector2(1, 0), "Jog_Bwd_Loop": Vector2(0, -1),
		"Jog_Bwd_L_Loop": Vector2(-0.7, -0.7), "Jog_Bwd_R_Loop": Vector2(0.7, -0.7)}
	for k in jog_pts:
		jog.add_blend_point(_anim(k), jog_pts[k], -1, k)
	bt.add_node("jog", jog)
	bt.add_node("sprint", _anim("Sprint_Loop"))
	var gait := AnimationNodeTransition.new()
	gait.xfade_time = 0.22
	for g in ["idle", "walk", "jog", "sprint"]:
		gait.add_input(g)
	bt.add_node("gait", gait)
	bt.connect_node("gait", 0, "idle")
	bt.connect_node("gait", 1, "walk")
	bt.connect_node("gait", 2, "jog")
	bt.connect_node("gait", 3, "sprint")
	bt.add_node("gait_speed", AnimationNodeTimeScale.new())
	bt.connect_node("gait_speed", 0, "gait")

	# Air
	var air := AnimationNodeTransition.new()
	air.xfade_time = 0.18
	air.add_input("ground")
	air.add_input("air")
	bt.add_node("air", air)
	bt.add_node("jump_loop", _anim("Jump_Loop"))
	bt.connect_node("air", 0, "gait_speed")
	bt.connect_node("air", 1, "jump_loop")

	# Upper-body pose: guard, bow aim (pitch blend), staff cast idle
	var pose := AnimationNodeTransition.new()
	pose.xfade_time = 0.15
	for p in ["guard", "aim", "cast"]:
		pose.add_input(p)
	bt.add_node("pose", pose)
	var guard_seek := AnimationNodeTimeSeek.new()
	bt.add_node("guard_anim", _anim("Sword_Block"))
	bt.add_node("guard_seek", guard_seek)
	bt.connect_node("guard_seek", 0, "guard_anim")
	var aim_bs := AnimationNodeBlendSpace1D.new()
	aim_bs.add_blend_point(_anim("Bow_Aim_Down"), -1.0, -1, "Bow_Aim_Down")
	aim_bs.add_blend_point(_anim("Bow_Aim_Neutral"), 0.0, -1, "Bow_Aim_Neutral")
	aim_bs.add_blend_point(_anim("Bow_Aim_Up"), 1.0, -1, "Bow_Aim_Up")
	bt.add_node("aim_bs", aim_bs)
	bt.add_node("cast_anim", _anim("Spell_Simple_Idle_Loop"))
	bt.connect_node("pose", 0, "guard_seek")
	bt.connect_node("pose", 1, "aim_bs")
	bt.connect_node("pose", 2, "cast_anim")
	var upper := AnimationNodeBlend2.new()
	_upper_filter(upper)
	bt.add_node("upper", upper)
	bt.connect_node("upper", 0, "air")
	bt.connect_node("upper", 1, "pose")

	# Actions: two slots that crossfade, each time-warped by a seek every frame
	var act := AnimationNodeTransition.new()
	act.xfade_time = 0.1
	act.allow_transition_to_self = false
	act.add_input("a")
	act.add_input("b")
	bt.add_node("act", act)
	for s in ["a", "b"]:
		bt.add_node("act_" + s, _anim("Idle_Loop"))
		bt.add_node("seek_" + s, AnimationNodeTimeSeek.new())
		bt.connect_node("seek_" + s, 0, "act_" + s)
	bt.connect_node("act", 0, "seek_a")
	bt.connect_node("act", 1, "seek_b")
	# A blend tree output feeds one input only, so full-body and upper-body
	# actions share this node and toggle its bone filter.
	_act_mix = AnimationNodeBlend2.new()
	_upper_filter(_act_mix)
	_act_mix.filter_enabled = false
	bt.add_node("act_mix", _act_mix)
	bt.connect_node("act_mix", 0, "upper")
	bt.connect_node("act_mix", 1, "act")
	bt.add_node("speed", AnimationNodeTimeScale.new())
	bt.connect_node("speed", 0, "act_mix")
	bt.connect_node("output", 0, "speed")
	tree.tree_root = bt
	tree.active = true
	# A Transition outputs nothing (the bind pose) until it is asked for a
	# state, so start every one on its first input.
	for t: Array in [["idle", "unarmed"], ["gait", "idle"], ["air", "ground"], ["pose", "guard"], ["act", "a"]]:
		_p(t[0] + "/transition_request", t[1])
	_p("gait_speed/scale", 1.0)
	_p("speed/scale", 1.0)
	for st in ["1h", "2h", "staff"]:
		_p("idle_%s/blend_amount" % st, READY_UPRIGHT)


func _p(param: String, value: Variant) -> void:
	tree.set("parameters/" + param, value)


func _transition(node: String, state: String) -> void:
	if tree.get("parameters/%s/current_state" % node) != state:
		tree.set("parameters/%s/transition_request" % node, state)


# ---------------------------------------------------------------- actions

## Play a one-shot (or looping) clip. knots: pairs [game_t, clip_t] that warp
## the clip in time (always include the start and the end). With no knots the
## clip plays at speed. upper: only the upper body plays it (walk while
## shooting or casting). hold: keep the last frame until stop_action().
func play_action(clip: String, knots: Array = [], upper := false, fade_in := 0.1, fade_out := 0.18,
		hold := false, loop := false) -> void:
	var lib: AnimationLibrary = tree.get_animation_library(LIB)
	if not lib.has_animation(clip):
		push_warning("Avatar: no clip " + clip)
		return
	var length := lib.get_animation(clip).length
	var ks: Array = knots
	if ks.is_empty():
		ks = [Vector2(0.0, 0.0), Vector2(length, length)]
	# Retire the current slot into "previous" so it keeps moving while it fades.
	if not _act.is_empty() and _w > 0.01:
		_prev = _act
		_prev_t = _act_t
		_slot = 1 - _slot
	var s := "a" if _slot == 0 else "b"
	var node: AnimationNodeAnimation = (tree.tree_root as AnimationNodeBlendTree).get_node("act_" + s)
	node.animation = LIB + "/" + clip
	_act = {"clip": clip, "knots": ks, "end": (ks[-1] as Vector2).x, "hold": hold, "loop": loop, "len": length,
		"fade_out": fade_out}
	_act_t = 0.0
	(tree.tree_root as AnimationNodeBlendTree).get_node("act").xfade_time = fade_in if _w > 0.01 else 0.0
	_transition("act", s)
	_p("seek_" + s + "/seek_request", _warp(ks, 0.0))
	_upper_only = upper
	_w_target = 1.0
	_fade = fade_in


func stop_action(fade_out := 0.2) -> void:
	if _act.is_empty():
		return
	_w_target = 0.0
	_fade = fade_out


func clip_length(clip: String) -> float:
	var lib: AnimationLibrary = tree.get_animation_library(LIB)
	return lib.get_animation(clip).length if lib.has_animation(clip) else 0.0


## Freeze briefly when struck (the attacker's hit-stop has its own timer).
func hit_pause(duration := 0.07) -> void:
	_pause_t = maxf(_pause_t, duration)


func is_acting() -> bool:
	return not _act.is_empty() and _w_target > 0.0 and not bool(_act.get("gesture", false))


## A small motion of the body's own (stowing the weapon, looking around) that
## any action from the owner replaces and that never counts as acting.
func _gesture(clip: String, knots: Array, upper: bool, fade_in := 0.2, fade_out := 0.3) -> void:
	play_action(clip, knots, upper, fade_in, fade_out)
	if not _act.is_empty():
		_act["gesture"] = true


func action_clip() -> String:
	return str(_act.get("clip", "")) if is_acting() else ""


func _warp(knots: Array, t: float) -> float:
	var n := knots.size()
	if t <= (knots[0] as Vector2).x:
		return (knots[0] as Vector2).y
	for i in range(1, n):
		var a: Vector2 = knots[i - 1]
		var b: Vector2 = knots[i]
		if t <= b.x:
			var f := (t - a.x) / maxf(b.x - a.x, 1e-5)
			return lerpf(a.y, b.y, f)
	return (knots[n - 1] as Vector2).y


func _process(delta: float) -> void:
	if tree == null:
		return
	_pause_t = maxf(_pause_t - delta, 0.0)
	var ts := minf(time_scale, 0.05) if _pause_t > 0.0 else time_scale
	var dt := delta * ts
	_update_actions(dt)
	_update_locomotion(delta)
	_update_ease(delta)
	_update_face(delta)
	_update_fx(delta)
	_update_bow()
	_p("speed/scale", ts)


func _update_actions(dt: float) -> void:
	if not _act.is_empty():
		_act_t += dt
		var t := _act_t
		if bool(_act.loop):
			t = fmod(_act_t, float(_act.end))
		var ct := _warp(_act.knots, t)
		_p(("seek_a" if _slot == 0 else "seek_b") + "/seek_request", clampf(ct, 0.0, float(_act.len)))
		if _act_t >= float(_act.end) and not bool(_act.hold) and not bool(_act.loop) and _w_target > 0.0:
			_w_target = 0.0
			_fade = float(_act.fade_out)
	if not _prev.is_empty():
		_prev_t += dt
		var pt := _warp(_prev.knots, minf(_prev_t, float(_prev.end)))
		_p(("seek_b" if _slot == 0 else "seek_a") + "/seek_request", clampf(pt, 0.0, float(_prev.len)))
		if _prev_t > float(_prev.end) + 0.5:
			_prev = {}
	var rate := dt / maxf(_fade, 0.001)
	_w = move_toward(_w, _w_target, rate)
	if _w <= 0.0 and _w_target <= 0.0:
		_act = {}
	if _act_mix.filter_enabled != _upper_only:
		_act_mix.filter_enabled = _upper_only
	_p("act_mix/blend_amount", _w)


func _update_locomotion(delta: float) -> void:
	# Idle by stance; at ease every stance idles like the unarmed one.
	var want_idle := stance if armed and stance in ["unarmed", "1h", "2h", "bow", "staff"] else "unarmed"
	if _stance_now != want_idle:
		_stance_now = want_idle
		_transition("idle", want_idle)
	# Air
	var want_air := airborne
	if want_air != _air:
		_air = want_air
		_transition("air", "air" if _air else "ground")
	# Gait
	var spd := move_local.length()
	var dir := move_local / spd if spd > 0.01 else Vector2(0, 1)
	var g := "idle"
	if spd > 0.35:
		g = "walk"
	if spd > 2.4:
		g = "jog"
	if spd > 6.4 and dir.y > 0.7:
		g = "sprint"
	if g != _gait:
		_gait = g
		_transition("gait", g)
	var nat := 1.0
	match g:
		"walk":
			nat = spd / WALK_NATURAL
			_p("walk/blend_position", dir)
		"jog":
			nat = spd / JOG_NATURAL
			_p("jog/blend_position", dir)
		"sprint":
			nat = spd / SPRINT_NATURAL
	_p("gait_speed/scale", clampf(nat, 0.6, 1.6))
	# Upper pose
	var want_pose := 0.0
	if guard:
		_transition("pose", "guard")
		_p("guard_seek/seek_request", 0.42)
		want_pose = 1.0
	elif aim > 0.0:
		_transition("pose", "aim" if stance == "bow" else "cast")
		_p("aim_bs/blend_position", clampf(aim_pitch / 0.7, -1.0, 1.0))
		want_pose = aim
	_pose_w = move_toward(_pose_w, want_pose, delta * 7.0)
	_p("upper/blend_amount", _pose_w)


# ---------------------------------------------------------------- face

func _update_face(delta: float) -> void:
	if _face == null:
		return
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink = 1.0
		_blink_t = _rng.randf_range(2.0, 5.0)
	_blink = maxf(_blink - delta * 7.0, 0.0)
	var b := 1.0 - absf(_blink * 2.0 - 1.0) if _blink > 0.0 else 0.0
	var ang := 0.0
	var mouth := 0.0
	match expression:
		"fight":
			ang = 1.0
		"hurt":
			ang = 0.6
			mouth = 0.6
			b = maxf(b, 0.45)
		"shout":
			ang = 1.0
			mouth = 1.0
		"dead":
			b = 1.0
	_face.set_shader_parameter("blink", b)
	_face.set_shader_parameter("angry", ang)
	_face.set_shader_parameter("mouth_open", mouth)


# ---------------------------------------------------------------- weapons

func _attach_hands() -> void:
	_hand_r = BoneAttachment3D.new()
	_hand_r.name = "HandR"
	_hand_r.bone_name = "hand_r"
	skeleton.add_child(_hand_r)
	_hand_l = BoneAttachment3D.new()
	_hand_l.name = "HandL"
	_hand_l.bone_name = "hand_l"
	skeleton.add_child(_hand_l)
	_back = BoneAttachment3D.new()
	_back.name = "Back"
	_back.bone_name = "spine_03"
	skeleton.add_child(_back)
	_waist = BoneAttachment3D.new()
	_waist.name = "Waist"
	_waist.bone_name = "pelvis"
	skeleton.add_child(_waist)


func set_weapon(kind: String, dual_wield := false) -> void:
	for n in [_weapon_r, _weapon_l]:
		if n:
			n.queue_free()
	_mats.clear()
	_weapon_r = null
	_weapon_l = null
	_arrow = null
	_staff_tip = null
	_bow_string.clear()
	weapon_kind = kind
	dual = dual_wield and kind in ["sword", "dagger"]
	var wdef: Dictionary = GameData.WEAPONS.get(kind, {})
	stance = str(wdef.get("stance", "unarmed")) if kind != "" else "unarmed"
	match kind:
		"":
			pass
		"bow":
			_weapon_l = _make_bow()
		"staff":
			_weapon_r = _make_staff()
		_:
			_weapon_r = _make_blade(_hand_r, _grip_r, kind)
			if dual:
				_weapon_l = _make_blade(_hand_l, _grip_l, kind)
	for pair: Array in [[_weapon_r, false], [_weapon_l, true]]:
		var h: Node3D = pair[0]
		if h:
			var sheath := _sheath_for(kind, pair[1])
			h.set_meta("hand", h.get_parent())
			h.set_meta("hand_xf", h.transform)
			h.set_meta("sheath", sheath[0])
			h.set_meta("sheath_xf", sheath[1])
	_stow_t = -1.0
	_place_weapons(not armed)
	char_layers.call_deferred(self)


## Weapon to hand (true) or away (false). Drawing is instant: whatever move
## called for the weapon is already playing. Putting it away reaches back over
## the shoulder and lets go there, unless instant.
func set_armed(on: bool, instant := false) -> void:
	if on == armed:
		return
	armed = on
	_stow_t = -1.0
	if on or instant or (_weapon_r == null and _weapon_l == null):
		if on and bool(_act.get("gesture", false)):
			stop_action(0.1)
		_place_weapons(not on)
		return
	if weapon_kind in ["sword", "greatsword", "staff"] and _act.is_empty():
		_gesture("Sword_Exit", [Vector2(0.0, 0.0), Vector2(0.3, 0.45), Vector2(0.55, 0.8), Vector2(0.9, 1.3)], true,
			0.2, 0.25)
		_stow_t = 0.55
	else:
		_stow_t = 0.15


func _place_weapons(stowed: bool) -> void:
	for h: Node3D in [_weapon_r, _weapon_l]:
		if h == null or not h.has_meta("hand"):
			continue
		var parent: Node3D = h.get_meta("sheath" if stowed else "hand")
		if h.get_parent() != parent:
			h.reparent(parent, false)
		h.transform = h.get_meta("sheath_xf" if stowed else "hand_xf")


## Where a stowed weapon rides: the attachment and its transform there. Built
## in the body's file frame (faces +Z, its right is -X) from the rest pose, so
## both bodies and every outfit get the same fit.
func _sheath_for(kind: String, left: bool) -> Array:
	var chest := skeleton.get_bone_global_rest(skeleton.find_bone("spine_03"))
	var hips := skeleton.get_bone_global_rest(skeleton.find_bone("pelvis"))
	var shoulder_y := skeleton.get_bone_global_rest(skeleton.find_bone("clavicle_r")).origin.y
	var side := 1.0 if left else -1.0
	var back_z := chest.origin.z - 0.215 - _back_push      # clear of a cloak or coat
	var bone := chest
	var parent: Node3D = _back
	var xf := Transform3D.IDENTITY
	match kind:
		"dagger":
			# Across the small of the back, grip at the hip.
			bone = hips
			parent = _waist
			xf = Transform3D(_flat_basis(Vector3(-side, -0.22, 0.0).normalized()),
				Vector3(side * 0.13, hips.origin.y + (0.03 if left else 0.08),
					hips.origin.z - 0.205 - (0.025 if left else 0.0) - _back_push * 0.6))
		"greatsword":
			xf = Transform3D(_flat_basis(Vector3(-side * 0.4, -1.0, 0.0).normalized()),
				Vector3(side * 0.18, shoulder_y + 0.14, back_z - 0.02))
		"staff":
			# Head up over the shoulder.
			var d := Vector3(side * 0.45, 1.0, 0.0).normalized()
			xf = Transform3D(_flat_basis(d), Vector3(0.0, chest.origin.y - 0.05, back_z) - d * 0.35)
		"bow":
			var limb := Vector3(side * 0.6, 1.0, 0.0).normalized()
			var string_side := Vector3(0, 0, -1)
			xf = Transform3D(Basis(string_side.cross(limb), string_side, limb),
				Vector3(0.0, chest.origin.y - 0.08, back_z - 0.02))
		_:
			# Swords: grip over the shoulder, blade down across the back
			# (a second sword crosses the first).
			xf = Transform3D(_flat_basis(Vector3(-side * 0.5, -1.0, 0.0).normalized()),
				Vector3(side * 0.17, shoulder_y + 0.08, back_z - (0.03 if left else 0.0)))
	return [parent, bone.affine_inverse() * xf]


## A blade along d with its flat against the back.
static func _flat_basis(d: Vector3) -> Basis:
	var z := Vector3(0, 0, 1)
	z = (z - d * z.dot(d)).normalized()
	return Basis(d.cross(z).normalized(), d, z)


## At ease: let go of the weapon mid-gesture, look around now and then.
func _update_ease(delta: float) -> void:
	if _stow_t >= 0.0:
		_stow_t -= delta
		if _stow_t < 0.0 and not armed:
			_place_weapons(true)
	var gesture := bool(_act.get("gesture", false))
	var moving := move_local.length() > 0.35 or airborne
	if gesture and not _upper_only and moving and _w_target > 0.0:
		stop_action(0.2)
	if not fidget or armed or moving or not _act.is_empty() or guard or aim > 0.0:
		_still_t = 0.0
		return
	_still_t += delta
	if _still_t > _fidget_at:
		_still_t = 0.0
		_fidget_at = _rng.randf_range(10.0, 20.0)
		_gesture("Idle_LookAround_Loop", [], false, 0.5, 0.5)


func _make_blade(hand: Node3D, grip: Transform3D, kind: String) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Weapon"
	hand.add_child(holder)
	holder.transform = grip
	var steel := _mat(Color(0.8, 0.82, 0.85), 1.0)
	steel.set_shader_parameter("roughness", 0.3)
	steel.set_shader_parameter("rim_strength", 0.0)
	blade_mat = steel
	var guard_m := _mat(Color(0.72, 0.6, 0.36), 1.0)
	guard_m.set_shader_parameter("rim_strength", 0.0)
	var grip_m := _mat(Color(0.25, 0.18, 0.14))
	grip_m.set_shader_parameter("roughness", 0.62)
	for pair in [["blade", steel], ["guard", guard_m], ["grip", grip_m]]:
		var m := Parts.get_mesh("w_%s_%s" % [kind, pair[0]])
		if m:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = pair[1]
			holder.add_child(mi)
	return holder


func _make_bow() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Bow"
	_hand_l.add_child(holder)
	# Limbs (bow z) along the grip, string side (bow y) back toward the archer.
	var limb := _grip_l.basis.y
	var string_side := -Vector3.UP
	string_side = (string_side - limb * string_side.dot(limb)).normalized()
	holder.transform = Transform3D(Basis(string_side.cross(limb), string_side, limb), _grip_l.origin)
	var wood := _mat(Color(0.45, 0.3, 0.19))
	wood.set_shader_parameter("roughness", 0.55)
	blade_mat = wood
	var trim := _mat(Color(0.3, 0.21, 0.15))
	trim.set_shader_parameter("roughness", 0.65)
	for pair in [["w_bow_limbs", wood], ["w_bow_grip", trim]]:
		var m := Parts.get_mesh(pair[0])
		if m:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.material_override = pair[1]
			holder.add_child(mi)
	var string_mat := _mat(Color(0.95, 0.93, 0.86))
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.004
	cyl.bottom_radius = 0.004
	cyl.height = 1.0
	cyl.radial_segments = 5
	for i in 2:
		var s := MeshInstance3D.new()
		s.mesh = cyl
		s.material_override = string_mat
		holder.add_child(s)
		_bow_string.append(s)
	_arrow = Node3D.new()
	_arrow.name = "Arrow"
	holder.add_child(_arrow)
	var am := Parts.get_mesh("w_arrow")
	if am:
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = _mat(Color(0.62, 0.48, 0.32))
		_arrow.add_child(mi)
	_arrow.visible = false
	return holder


func _make_staff() -> Node3D:
	var holder := Node3D.new()
	holder.name = "Staff"
	_hand_r.add_child(holder)
	holder.transform = _grip_r
	var wood := _mat(Color(0.36, 0.24, 0.16))
	wood.set_shader_parameter("roughness", 0.6)
	blade_mat = wood
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.018
	cyl.bottom_radius = 0.022
	cyl.height = 1.6
	cyl.radial_segments = 8
	shaft.mesh = cyl
	shaft.material_override = wood
	shaft.position = Vector3(0, 0.35, 0)
	holder.add_child(shaft)
	# Head: a ring cradling a glowing crystal
	var trim := _mat(Color(0.8, 0.68, 0.42), 1.0)
	trim.set_shader_parameter("rim_strength", 0.0)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.06
	tor.outer_radius = 0.085
	ring.mesh = tor
	ring.material_override = trim
	ring.position = Vector3(0, 1.2, 0)
	ring.rotation_degrees = Vector3(90, 0, 0)
	holder.add_child(ring)
	var crystal := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(0.07, 0.16, 0.07)
	crystal.mesh = pr
	var cm := _mat(Color(0.55, 0.85, 1.0))
	cm.set_shader_parameter("roughness", 0.15)
	cm.set_shader_parameter("emission", Color(0.25, 0.6, 0.9))
	crystal.material_override = cm
	crystal.position = Vector3(0, 1.22, 0)
	holder.add_child(crystal)
	_staff_tip = Node3D.new()
	_staff_tip.position = Vector3(0, 1.22, 0)
	holder.add_child(_staff_tip)
	return holder


## Blade base and tip in world space, for the swing trail.
func blade_points() -> Array:
	if _weapon_r == null or not weapon_kind in BLADE_LEN:
		return []
	var len: float = BLADE_LEN[weapon_kind]
	var t := _weapon_r.global_transform
	return [t * Vector3(0, 0.15, 0), t * Vector3(0, 0.15 + len, 0)]


## Which hand a spell leaves from: "" or "staff" (the staff head), "l" (the
## free hand) or "both" (between the hands). Set by the owner per move.
var cast_hand := ""


## Where spells and arrows leave from.
func muzzle() -> Vector3:
	if weapon_kind == "bow" and _hand_l:
		return _hand_l.global_position - global_basis.z * 0.12
	match cast_hand:
		"l":
			return _hand_l.global_position - global_basis.z * 0.15
		"both":
			return (_hand_l.global_position + _hand_r.global_position) * 0.5 - global_basis.z * 0.25
	if is_instance_valid(_staff_tip):
		return _staff_tip.global_position
	if _hand_r:
		return _hand_r.global_position
	return global_position + Vector3(0, 1.3, 0)


## Node that charge-up motes gather on.
func fx_anchor() -> Node3D:
	if weapon_kind == "bow":
		return _hand_l
	if weapon_kind == "staff":
		return _staff_tip if cast_hand in ["", "staff"] and is_instance_valid(_staff_tip) else _hand_l
	return _hand_r


func hand_position(right := true) -> Vector3:
	return (_hand_r if right else _hand_l).global_position


## Bow string: two pieces from the tips to the nock, which follows the right
## hand while it is near (drawing).
func _update_bow() -> void:
	if _bow_string.is_empty() or _weapon_l == null:
		return
	var tip_top := Vector3(0, 0.1, 0.61)
	var tip_bot := Vector3(0, 0.1, -0.61)
	var rest := Vector3(0, 0.1, 0)
	var nock := rest
	var hand := _weapon_l.global_transform.affine_inverse() * _hand_r.global_position
	var drawn := 0.0
	if hand.length() < 0.95 and hand.y > 0.12 and aim > 0.3:
		drawn = clampf(hand.y - 0.1, 0.0, 0.65)
		nock = Vector3(0, 0.1 + drawn, clampf(hand.z, -0.05, 0.05))
	_aim_string(_bow_string[0], tip_top, nock)
	_aim_string(_bow_string[1], tip_bot, nock)
	if _arrow:
		_arrow.visible = drawn > 0.15
		if _arrow.visible:
			var d := (rest - nock).normalized()
			_arrow.transform = Transform3D(_basis_y(d), nock)


func _aim_string(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var l := maxf(d.length(), 0.001)
	mi.transform = Transform3D(_basis_y(d / l).scaled_local(Vector3(1, l, 1)), (a + b) * 0.5)


static func _basis_y(y: Vector3) -> Basis:
	var x := Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.FORWARD
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	return Basis(x, y, z)


# ---------------------------------------------------------------- fx

func hit_flash() -> void:
	_flash = 1.0


func set_glow(amount: float, color := Color(0.42, 0.88, 0.82)) -> void:
	_glow = amount
	_glow_color = color


func dissolve(duration := 1.4, delay := 0.6) -> void:
	_fade_t = 0.0
	_fade_len = duration
	_fade_delay = delay
	expression = "dead"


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
	for mi in _fx_parts:
		mi.set_instance_shader_parameter("flash", _flash * 0.7)
		mi.set_instance_shader_parameter("glow", _glow)
		mi.set_instance_shader_parameter("glow_color", _glow_color)
		mi.set_instance_shader_parameter("fade", fade)
	for m in _mats:
		m.set_shader_parameter("flash", _flash * 0.7)
		m.set_shader_parameter("glow", _glow)
		m.set_shader_parameter("glow_color", _glow_color)
		m.set_shader_parameter("fade", fade)
