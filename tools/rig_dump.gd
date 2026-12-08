extends SceneTree
func _init() -> void:
	var s: Node = load("res://assets/models/character_rig.glb").instantiate()
	_walk(s, 0)
	var sk: Skeleton3D = s.find_child("Skeleton3D", true, false)
	for i in sk.get_bone_count():
		var g := sk.get_bone_global_rest(i)
		print(sk.get_bone_name(i), " parent=", sk.get_bone_parent(i), " origin=", g.origin, " euler=", g.basis.get_euler() * 57.2958)
	quit()
func _walk(n: Node, d: int) -> void:
	var extra := ""
	if n is Node3D:
		extra = str((n as Node3D).transform)
	if n is MeshInstance3D:
		extra += " skin=" + str((n as MeshInstance3D).skin != null) + " surf=" + str((n as MeshInstance3D).mesh.get_surface_count())
	print("  ".repeat(d), n.name, " [", n.get_class(), "] ", extra)
	for c in n.get_children():
		_walk(c, d + 1)
