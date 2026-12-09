extends SceneTree
## Builds the AnimationLibrary every humanoid (players, town folk) plays, from
## Quaternius' Universal Animation Library 1 and 2 (CC0), retargeted onto each
## avatar body: res://assets/anim/humanoid_f.res and humanoid_m.res. Only the
## clips the game uses are kept.
##
##   godot --headless --path . --script res://tools/import/build_anim_library.gd -- <UAL1.glb> <UAL2.glb>
##
## The source files are big (20 MB each) so they stay outside the repo; get
## them from quaternius.com (Unreal-Godot folder, the non-root-motion files).
##
## Retargeting: the bodies share the UAL bone names but not its rest pose, so
## each rotation key is re-expressed as the same world-space turn away from
## rest: q_t = Gtp^-1 * Gsp * q_s * Gs^-1 * Gt (G = global rest rotation, p =
## parent). Only the pelvis keeps a position track, scaled by leg length, so
## each body keeps its own proportions.

const TARGETS := {
	"res://assets/models/avatar_f.glb": "res://assets/anim/humanoid_f.res",
	"res://assets/models/avatar_m.glb": "res://assets/anim/humanoid_m.res",
}

const KEEP := [
	# locomotion
	"Idle_Loop", "Walk_Loop", "Walk_Fwd_Loop", "Walk_Bwd_Loop", "Walk_L_Loop", "Walk_R_Loop",
	"Jog_Fwd_Loop", "Jog_Bwd_Loop", "Jog_Left_Loop", "Jog_Right_Loop",
	"Jog_Fwd_L_Loop", "Jog_Fwd_R_Loop", "Jog_Bwd_L_Loop", "Jog_Bwd_R_Loop",
	"Sprint_Loop", "Jump_Start", "Jump_Loop", "Jump_Land", "Roll", "Dodge_Left", "Dodge_Right", "BackFlip",
	# sword family
	"Sword_Idle", "Sword_Enter", "Sword_Exit", "Sword_Block", "Sword_Attack", "Sword_Attack_Standing",
	"Sword_Regular_A", "Sword_Regular_A_Rec", "Sword_Regular_B", "Sword_Regular_B_Rec", "Sword_Regular_C",
	"Sword_Light_A", "Sword_Light_A_Rec", "Sword_Light_B", "Sword_Light_B_Rec", "Sword_Light_C", "Sword_Light_C_Rec", "Sword_Light_D",
	"Sword_Heavy_A", "Sword_Heavy_A_Rec", "Sword_Heavy_B", "Sword_Heavy_B_Rec", "Sword_Heavy_C", "Sword_Heavy_C_Rec", "Sword_Heavy_D",
	"Sword_Dash", "Sword_GroundPound", "Sword_UpperCut", "Sword_Aerial_A", "Sword_Aerial_A_Rec", "Sword_Aerial_B",
	# bow and magic
	"Bow_Notch", "Bow_Aim_Neutral", "Bow_Aim_Up", "Bow_Aim_Down", "Bow_Shoot", "Bow_RapidShoot_Loop",
	"Spell_Simple_Enter", "Spell_Simple_Idle_Loop", "Spell_Simple_Shoot", "Spell_Simple_Exit",
	"Spell_Double_Enter", "Spell_Double_Idle_Loop", "Spell_Double_Shoot_Loop", "Spell_Double_Exit", "OverhandThrow",
	# unarmed, shield, reactions
	"Kick", "Punch_Jab", "Punch_Cross", "Melee_Hook", "Melee_Uppercut", "Shield_Dash", "Idle_Shield_Loop", "Idle_Shield_Break",
	"Hit_Chest", "Hit_Head", "Hit_Shoulder_L", "Hit_Shoulder_R", "Hit_Stomach", "Hit_Knockback",
	"Death01", "Death02", "KipUp", "Celebration", "Drink", "Consume", "Interact", "PickUp_Kneeling",
	# town life
	"Idle_LookAround_Loop", "Idle_Talking_Loop", "Idle_FoldArms_Loop", "Idle_Tired_Loop", "Idle_Lantern_Loop", "Idle_No_Loop",
	"Walk_Formal_Loop", "Walk_Carry_Loop", "Yes", "Dance_Loop", "Fixing_Kneeling",
	"Sitting_Enter", "Sitting_Idle_Loop", "Sitting_Talking_Loop", "Sitting_Nodding_Loop", "Sitting_Exit", "GroundSit_Idle_Loop",
	"Counter_Idle_Loop", "Counter_Show", "Counter_Give",
	"Farm_Harvest", "Farm_Watering", "Farm_PlantSeed", "Fish_Cast", "Fish_OH_Idle_Loop", "Fish_Reel", "Mining_Loop", "TreeChopping_Loop",
]

## Clips that hold a pose rather than end, so they loop too.
const ALSO_LOOP := ["Sword_Idle", "Bow_Aim_Neutral", "Bow_Aim_Up", "Bow_Aim_Down", "Idle_Shield_Loop"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <UAL1.glb> <UAL2.glb>")
		quit(1)
		return
	var clips := {}
	var src_sk: Skeleton3D = null
	var scenes: Array = []
	for path in args:
		var scene := _load_glb(path)
		if scene == null:
			push_error("cannot read " + path)
			quit(1)
			return
		scenes.append(scene)
		if src_sk == null:
			src_sk = scene.find_child("Skeleton3D", true, false)
		var ap: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
		for an in ap.get_animation_list():
			if not an in KEEP or clips.has(an):
				continue
			var a: Animation = ap.get_animation(an).duplicate(true)
			if an.ends_with("_Loop") or an in ALSO_LOOP:
				a.loop_mode = Animation.LOOP_LINEAR
			_strip(a)
			clips[an] = a
	for an in KEEP:
		if not clips.has(an):
			push_warning("missing clip " + an)
	for target in TARGETS:
		var tscene := _load_glb(ProjectSettings.globalize_path(target))
		var tsk: Skeleton3D = tscene.find_child("Skeleton3D", true, false)
		var lib := AnimationLibrary.new()
		for an in clips:
			lib.add_animation(an, _retarget(clips[an], src_sk, tsk))
		_store_grips(lib, tscene, tsk)
		var out: String = TARGETS[target]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
		var err := ResourceSaver.save(lib, out, ResourceSaver.FLAG_COMPRESS)
		print("saved %d clips to %s (%s)" % [clips.size(), out, error_string(err)])
		tscene.free()
	for sc in scenes:
		sc.free()
	quit()


## Weapon grips in each hand's frame, read off the clenched fingers of a
## holding pose: the grip runs from the little finger to the index knuckle,
## centred between the knuckles and the curled middle joints. Y = grip axis
## (blade or bow limb direction), X = toward the curled fingers (the edge).
func _store_grips(lib: AnimationLibrary, scene: Node, sk: Skeleton3D) -> void:
	var ap := AnimationPlayer.new()
	scene.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library("h", lib)
	ap.play("h/Sword_Idle")
	ap.seek(0.5, true)
	sk.force_update_all_bone_transforms()
	for side in ["r", "l"]:
		var g := func(n: String) -> Transform3D: return sk.get_bone_global_pose(sk.find_bone(n + side))
		var hand: Transform3D = g.call("hand_")
		var inv := hand.affine_inverse()
		var idx: Vector3 = inv * (g.call("index_01_") as Transform3D).origin
		var pky: Vector3 = inv * (g.call("pinky_01_") as Transform3D).origin
		var mids := Vector3.ZERO
		for f in ["index_02_", "middle_02_", "ring_02_", "pinky_02_"]:
			mids += inv * (g.call(f) as Transform3D).origin
		mids /= 4.0
		var center := ((idx + pky) * 0.5).lerp(mids, 0.55)
		var y := (idx - pky).normalized()
		var x := (mids - y * mids.dot(y)).normalized()
		var z := x.cross(y).normalized()
		lib.set_meta("grip_" + side, Transform3D(Basis(x, y, z), center))
	ap.queue_free()


func _load_glb(path: String) -> Node:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK:
		return null
	return doc.generate_scene(st)


func _grot(sk: Skeleton3D, bone: int) -> Quaternion:
	if bone < 0:
		return Quaternion.IDENTITY
	return sk.get_bone_global_rest(bone).basis.get_rotation_quaternion()


## Re-express a source clip on the target skeleton (see the header).
func _retarget(src: Animation, s: Skeleton3D, t: Skeleton3D) -> Animation:
	var a: Animation = src.duplicate(true)
	var pel_s := s.find_bone("pelvis")
	var pel_t := t.find_bone("pelvis")
	var k := t.get_bone_global_rest(pel_t).origin.y / maxf(s.get_bone_global_rest(pel_s).origin.y, 0.01)
	for i in range(a.get_track_count() - 1, -1, -1):
		var path := String(a.track_get_path(i))
		var bone_name := path.get_slice(":", 1)
		var bs := s.find_bone(bone_name)
		var bt := t.find_bone(bone_name)
		var typ := a.track_get_type(i)
		if bs < 0 or bt < 0 or typ == Animation.TYPE_SCALE_3D:
			a.remove_track(i)
			continue
		var gs := _grot(s, bs)
		var gt := _grot(t, bt)
		var gsp := _grot(s, s.get_bone_parent(bs))
		var gtp := _grot(t, t.get_bone_parent(bt))
		if typ == Animation.TYPE_ROTATION_3D:
			var pre := gtp.inverse() * gsp
			var post := gs.inverse() * gt
			for key in a.track_get_key_count(i):
				var q: Quaternion = a.track_get_key_value(i, key)
				a.track_set_key_value(i, key, (pre * q * post).normalized())
		elif typ == Animation.TYPE_POSITION_3D:
			if bone_name != "pelvis":
				a.remove_track(i)
				continue
			var rest_s := s.get_bone_rest(bs).origin
			var rest_t := t.get_bone_rest(bt).origin
			for key in a.track_get_key_count(i):
				var p: Vector3 = a.track_get_key_value(i, key)
				var d_world := gsp * (p - rest_s) * k
				a.track_set_key_value(i, key, rest_t + gtp.inverse() * d_world)
		else:
			a.remove_track(i)
	return a


## Drop keys that never change (most finger tracks) and any root-bone motion,
## so the file stays small and nothing slides the character.
func _strip(a: Animation) -> void:
	for i in range(a.get_track_count() - 1, -1, -1):
		var path := String(a.track_get_path(i))
		if path.ends_with(":root"):
			a.remove_track(i)
			continue
		var n := a.track_get_key_count(i)
		if n < 2:
			continue
		var first: Variant = a.track_get_key_value(i, 0)
		var same := true
		for k in range(1, n):
			var v: Variant = a.track_get_key_value(i, k)
			if typeof(v) == TYPE_QUATERNION:
				if (v as Quaternion).angle_to(first) > 0.0005:
					same = false
					break
			elif typeof(v) == TYPE_VECTOR3:
				if (v as Vector3).distance_to(first) > 0.0002:
					same = false
					break
			else:
				same = false
				break
		if same:
			# keep one key so the bone still snaps to this clip's pose
			for k in range(n - 1, 0, -1):
				a.track_remove_key(i, k)
