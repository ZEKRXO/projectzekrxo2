class_name GrassField
extends Node3D
## Grass clumps round the camera, streamed in 16 m chunks: built when the
## camera comes near, dropped when it leaves. Each clump is three crossed
## cards of blades; they grow wherever the ground is meadow (not on roads,
## paving, fields, sand, water or steep rock), thinner under the woods and
## up high. Placement is seeded per chunk, so a chunk always grows the
## same grass. Client-only: the server never builds it.

const CH := 16.0
const RADIUS := 64.0
const PER_CHUNK := 460
const BUILDS_PER_FRAME := 2

var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _chunks := {}                  # Vector2i -> MultiMeshInstance3D (null while queued)
var _queue: Array[Vector2i] = []
var _centre := Vector2i(1 << 30, 1 << 30)


func _ready() -> void:
	_mesh = _clump_mesh()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/grass.gdshader")
	_mat.set_shader_parameter("blades", load("res://assets/textures/grass_blades.png"))
	_mat.set_shader_parameter("noise_tex", WorldBuilder.noise_tex())
	_mat.set_shader_parameter("fade_start", RADIUS - 24.0)
	_mat.set_shader_parameter("fade_end", RADIUS - 6.0)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := Vector2(cam.global_position.x, cam.global_position.z)
	var key := Vector2i(floori(cp.x / CH), floori(cp.y / CH))
	if key != _centre:
		_centre = key
		_refresh(cp, cam.global_position.y - Terrain.height_at(cp.x, cp.y) < 70.0)
	var budget := BUILDS_PER_FRAME
	while budget > 0 and not _queue.is_empty():
		var k: Vector2i = _queue.pop_front()
		if _chunks.has(k) and _chunks[k] == null:
			_chunks[k] = _build(k)
		budget -= 1


## Build every chunk in range now (for screenshots and the first frame).
func fill_now(at: Vector3) -> void:
	_centre = Vector2i(floori(at.x / CH), floori(at.z / CH))
	_refresh(Vector2(at.x, at.z), true)
	while not _queue.is_empty():
		var k: Vector2i = _queue.pop_front()
		if _chunks.has(k) and _chunks[k] == null:
			_chunks[k] = _build(k)


func _refresh(cp: Vector2, near_ground: bool) -> void:
	var want := {}
	if near_ground:
		var reach := RADIUS + CH * 0.75
		var r := int(ceil(reach / CH))
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var k := _centre + Vector2i(dx, dz)
				var mid := Vector2((k.x + 0.5) * CH, (k.y + 0.5) * CH)
				if mid.distance_to(cp) < reach:
					want[k] = mid.distance_to(cp)
	for k in _chunks.keys():
		if not want.has(k):
			var mmi: MultiMeshInstance3D = _chunks[k]
			if mmi:
				mmi.queue_free()
			_chunks.erase(k)
	var fresh: Array = []
	for k in want:
		if not _chunks.has(k):
			_chunks[k] = null
			fresh.append(k)
	fresh.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return float(want[a]) < float(want[b]))
	_queue.clear()
	for k in _chunks:
		if _chunks[k] == null and not fresh.has(k):
			fresh.append(k)
	for k in fresh:
		_queue.append(k)


func _build(k: Vector2i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k) + 4099
	var x0 := k.x * CH
	var z0 := k.y * CH
	var xfs: Array[Transform3D] = []
	var tints: Array[Color] = []
	for n in PER_CHUNK:
		var x := x0 + rng.randf() * CH
		var z := z0 + rng.randf() * CH
		var roll := rng.randf()
		var s := rng.randf_range(0.7, 1.3)
		var yaw := rng.randf() * TAU
		var tall := rng.randf_range(0.8, 1.25)
		var tint := rng.randf_range(0.86, 1.1)
		if not Layout.in_floor(Vector2(x, z), 3.0):
			continue
		var pc := Terrain.paint_at(x, z)
		var keep := 1.0 - clampf(maxf(maxf(pc.r, pc.g), maxf(pc.b * 0.9, pc.a)) * 1.7, 0.0, 1.0)
		if keep <= 0.0 or Terrain.is_wet(x, z):
			continue
		keep *= 1.0 - Terrain.forest_at(x, z) * 0.75
		var h := Terrain.height_at(x, z)
		if h > 60.0:
			keep *= 1.0 - smoothstep(60.0, 90.0, h)
		if roll > keep:
			continue
		var nrm := Terrain.normal_at(x, z)
		if nrm.y < 0.82:
			continue
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s * tall, s))
		xfs.append(Transform3D(basis, Vector3(x, h - 0.04, z)))
		tints.append(Color(tint, tint * rng.randf_range(0.97, 1.04), tint))
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		mm.set_instance_color(i, tints[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## Three cards of blades crossing at 60 degrees, leaning out a little at
## the top; normals point up so the grass takes the light like the ground.
static func _clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.85
	var h := 0.55
	for q in 3:
		var a := PI * q / 3.0 + 0.3
		var d := Vector3(cos(a), 0.0, sin(a)) * w * 0.5
		var out := Vector3(-sin(a), 0.0, cos(a)) * 0.08
		var u0 := [0.0, 0.3, 0.58][q] as float
		var u1 := u0 + 0.42
		var v := [
			[-d, Vector2(u0, 1.0)], [d, Vector2(u1, 1.0)], [d + Vector3(0, h, 0) + out, Vector2(u1, 0.0)],
			[-d, Vector2(u0, 1.0)], [d + Vector3(0, h, 0) + out, Vector2(u1, 0.0)], [-d + Vector3(0, h, 0) + out, Vector2(u0, 0.0)],
		]
		for e: Array in v:
			st.set_normal(Vector3.UP)
			st.set_uv(e[1])
			st.add_vertex(e[0])
	return st.commit()
