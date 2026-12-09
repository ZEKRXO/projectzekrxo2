extends SceneTree
var _f := 0
var _c
func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		var profile := root.get_node("Profile")
		profile.path = "user://profile_shot2.json"
		profile.slots = [{}, {}]
		profile.trait_id = ""
		var s: Script = load("res://scripts/ui/creator.gd")
		_c = s.new()
		root.add_child(_c)
	if _f == 12:
		_c.look = root.get_node("GameData").sanitize_look(root.get_node("GameData").LOOK_PRESETS[int(OS.get_cmdline_user_args()[0])])
		_c.weapon = ["sword", "dagger", "greatsword"][int(OS.get_cmdline_user_args()[0]) % 3]
		_c._refresh_all()
		_c._yaw = PI - 0.3
	if _f == 40:
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/creator_%s.png" % OS.get_cmdline_user_args()[0])
		quit()
	return false
