extends SceneTree
## Prints, for each attack clip, when the weapon tip moves fastest (the
## impact frames) so the knots in GameData can put those frames on the hit
## times. Uses the avatar body and its grip.
##   godot --headless --path . --script res://tools/import/analyze_swings.gd -- clip1,clip2,... [f|m]

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var body := args[1] if args.size() > 1 else "f"
	var scene: Node3D = (load("res://assets/models/avatar_%s.glb" % body) as PackedScene).instantiate()
	root.add_child(scene)
	var ap := AnimationPlayer.new()
	scene.add_child(ap)
	ap.root_node = NodePath("..")
	var lib: AnimationLibrary = load("res://assets/anim/humanoid_%s.res" % body)
	ap.add_animation_library("h", lib)
	var sk: Skeleton3D = scene.find_child("Skeleton3D", true, false)
	await process_frame
	var hr := sk.find_bone("hand_r")
	var grip: Transform3D = lib.get_meta("grip_r")
	for an in args[0].split(","):
		var a: Animation = lib.get_animation(an)
		if a == null:
			print(an, ": missing")
			continue
		ap.play("h/" + an)
		var dt := 1.0 / 60.0
		var prev := Vector3.INF
		var speeds := []
		var t := 0.0
		while t <= a.length + 0.0001:
			ap.seek(t, true)
			var g := sk.get_bone_global_pose(hr) * grip
			var tip := g * Vector3(0, 0.85, 0)
			if prev != Vector3.INF:
				speeds.append([t, prev.distance_to(tip) / dt, tip])
			prev = tip
			t += dt
		var peak := 0.0
		for s in speeds:
			peak = maxf(peak, s[1])
		var out := []
		for i in range(1, speeds.size() - 1):
			if speeds[i][1] >= speeds[i - 1][1] and speeds[i][1] > speeds[i + 1][1] and speeds[i][1] > peak * float(OS.get_environment("PEAK") if OS.get_environment("PEAK") != "" else "0.45"):
				var tp: Vector3 = speeds[i][2]
				out.append("%.2fs (%.1f m/s, tip y %.1f)" % [speeds[i][0], speeds[i][1], tp.y])
		print("%-22s len %.2f  peaks: %s" % [an, a.length, ", ".join(out)])
	quit()
