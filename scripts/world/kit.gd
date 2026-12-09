class_name Kit
## Meshes from the CC0 kits (assets/nature, assets/village: Quaternius'
## Stylized Nature and Medieval Village MegaKits), looked up by name and
## dressed in the game's own materials: soft foliage for leaves, textured cel
## shading for bark, rock, plaster, timber and tiles.

const NATURE := "res://assets/nature/%s.gltf"
const VILLAGE := "res://assets/village/%s.gltf"

## Leaf colours [dark, light] per leaf material.
const LEAVES := {
	"Leaves_NormalTree": [Color(0.12, 0.31, 0.21), Color(0.52, 0.76, 0.3)],
	"Leaves_TallThick": [Color(0.1, 0.28, 0.2), Color(0.45, 0.7, 0.28)],
	"Leaves_Pine": [Color(0.07, 0.22, 0.19), Color(0.28, 0.52, 0.3)],
	"Leaves_GiantPine": [Color(0.06, 0.2, 0.18), Color(0.26, 0.48, 0.28)],
	"Leaves_Birch": [Color(0.32, 0.44, 0.16), Color(0.86, 0.88, 0.42)],
	"Leaves_TwistedTree": [Color(0.2, 0.3, 0.17), Color(0.56, 0.64, 0.3)],
	"Leaves_CherryBlossom": [Color(0.8, 0.46, 0.62), Color(1.0, 0.82, 0.9)],
	"Leaves": [Color(0.14, 0.34, 0.2), Color(0.5, 0.74, 0.3)],
	"Grass": [Color(0.24, 0.44, 0.2), Color(0.62, 0.8, 0.36)],
}

static var _meshes := {}
static var _mats := {}
static var variants := {}            # "name@key" -> mesh with recoloured surfaces


static func path_of(part: String) -> String:
	var p := NATURE % part
	if ResourceLoader.exists(p):
		return p
	return VILLAGE % part


static func has(part: String) -> bool:
	return ResourceLoader.exists(NATURE % part) or ResourceLoader.exists(VILLAGE % part)


static func mesh(part: String) -> ArrayMesh:
	if _meshes.has(part):
		return _meshes[part]
	var scene := load(path_of(part)) as PackedScene
	if scene == null:
		push_error("Kit part missing: %s" % part)
		_meshes[part] = null
		return null
	var root := scene.instantiate()
	var src: MeshInstance3D = root.find_child("*", true, false) as MeshInstance3D
	if src == null:
		for c in root.find_children("*", "MeshInstance3D", true, false):
			src = c
			break
	var m := (src.mesh as ArrayMesh).duplicate() as ArrayMesh
	var box := m.get_aabb()
	for i in m.get_surface_count():
		m.surface_set_material(i, _material(m.surface_get_material(i), m, i, box, part))
	root.free()
	_meshes[part] = m
	return m


## A copy of a part with some materials swapped (roof colours, wall tints).
static func variant(part: String, key: String, swap: Dictionary) -> ArrayMesh:
	var vk := part + "@" + key
	if variants.has(vk):
		return variants[vk]
	var base := mesh(part)
	var m := base.duplicate() as ArrayMesh
	for i in m.get_surface_count():
		var mat := m.surface_get_material(i)
		var n := String(mat.get_meta("kit_name", "")) if mat else ""
		if swap.has(n):
			m.surface_set_material(i, swap[n])
	variants[vk] = m
	return m


static func _material(src: Material, m: ArrayMesh, surf: int, box: AABB, part: String) -> Material:
	var mname := String(src.resource_name) if src else ""
	var tex: Texture2D = null
	var col := Color.WHITE
	if src is BaseMaterial3D:
		tex = (src as BaseMaterial3D).albedo_texture
		col = (src as BaseMaterial3D).albedo_color
	var leafy := mname.begins_with("Leaves") or mname == "Grass" or mname == "Flowers" or mname.begins_with("Leaf_")
	if leafy:
		# Each model gets its own copy: the crown's shape is per model.
		var sb := _surface_aabb(m, surf)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/foliage.gdshader")
		mat.set_shader_parameter("tex", tex)
		var key := mname.trim_suffix("_C")
		if part.begins_with("Grass_Wheat"):
			mat.set_shader_parameter("tint_dark", Color(0.4, 0.33, 0.15))
			mat.set_shader_parameter("tint_light", Color(0.8, 0.66, 0.34))
		elif LEAVES.has(key):
			mat.set_shader_parameter("tint_dark", LEAVES[key][0])
			mat.set_shader_parameter("tint_light", LEAVES[key][1])
		if mname == "Flowers":
			mat.set_shader_parameter("use_tex_color", 1.0)
		var tree := sb.size.y > 2.5
		mat.set_shader_parameter("crown_y", sb.get_center().y)
		mat.set_shader_parameter("crown_bend", 0.78 if tree else 0.45)
		mat.set_shader_parameter("grad_lo", sb.position.y)
		mat.set_shader_parameter("grad_hi", sb.end.y)
		mat.set_shader_parameter("sway_height", maxf(box.end.y, 0.5))
		mat.set_shader_parameter("wind", 1.0 if tree else 0.6)
		mat.set_shader_parameter("alpha_cut", 0.4 if tex else 0.0)
		mat.set_shader_parameter("use_instance", 1.0)
		mat.set_meta("kit_name", mname)
		return mat
	var key2 := mname + ("@tex" if tex else "@flat")
	if _mats.has(key2):
		return _mats[key2]
	var k := ShaderMaterial.new()
	k.shader = load("res://shaders/kit.gdshader")
	k.set_shader_parameter("tex", tex)
	k.set_shader_parameter("use_tex", 1.0 if tex else 0.0)
	var tint := col
	if mname.begins_with("Bark"):
		tint = Color(0.88, 0.86, 0.84)
		if not mname.contains("Birch"):
			# The kit's bark is a saturated red; pull it halfway to a
			# grey-brown so trunks read as wood, not brick.
			k.set_shader_parameter("recolor_color", Color(0.44, 0.36, 0.3))
			k.set_shader_parameter("recolor", 0.55)
	elif mname.contains("WindowGlass"):
		tint = Color(0.36, 0.48, 0.6)
		k.set_shader_parameter("emission", Color(0.05, 0.07, 0.09))
	elif mname.contains("Rock") and not mname.contains("Trim"):
		tint = Color(0.92, 0.9, 0.88)
	k.set_shader_parameter("albedo", tint)
	k.set_meta("kit_name", mname)
	_mats[key2] = k
	return k


static func _surface_aabb(m: ArrayMesh, surf: int) -> AABB:
	var arr := m.surface_get_arrays(surf)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if v.is_empty():
		return m.get_aabb()
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	return box


## A tinted copy of a kit material (by its material name), shared per tint.
static func tinted(mname: String, recolor: Color, amount := 1.0, albedo := Color.WHITE) -> ShaderMaterial:
	var key := "%s#%s#%.2f#%s" % [mname, recolor.to_html(), amount, albedo.to_html()]
	if _mats.has(key):
		return _mats[key]
	var base: ShaderMaterial = null
	for k in _mats:
		if String(k).begins_with(mname + "@"):
			base = _mats[k]
			break
	var m: ShaderMaterial = base.duplicate() if base else ShaderMaterial.new()
	if base == null:
		m.shader = load("res://shaders/kit.gdshader")
	m.set_shader_parameter("recolor_color", recolor)
	m.set_shader_parameter("recolor", amount)
	m.set_shader_parameter("albedo", albedo)
	m.set_meta("kit_name", mname)
	_mats[key] = m
	return m
