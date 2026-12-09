class_name Parts
## The Blender-made kits (tools/blender/*.py), looked up by part name.
## Character parts are modelled in the space of the Humanoid pivot they hang
## from; world parts sit on the ground at their origin, fronts facing -Z.

const PATHS := ["res://assets/models/character_parts.glb", "res://assets/models/world_parts.glb"]

static var _meshes := {}


static func get_mesh(part: String) -> Mesh:
	if _meshes.is_empty():
		_load()
	return _meshes.get(part)


static func has(part: String) -> bool:
	if _meshes.is_empty():
		_load()
	return _meshes.has(part)


static func _load() -> void:
	_meshes["_loaded"] = null
	for path in PATHS:
		var scene := load(path) as PackedScene
		if scene == null:
			push_error("Model kit missing: %s" % path)
			continue
		var root := scene.instantiate()
		_collect(root)
		root.free()


static func _collect(n: Node) -> void:
	if n is MeshInstance3D:
		_meshes[String(n.name)] = n.mesh
	for c in n.get_children():
		_collect(c)
