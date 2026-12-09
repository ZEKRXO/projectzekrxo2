class_name GrassField
extends Node3D
## Grass clumps round the camera, streamed in chunks: built when the camera
## comes near, dropped when it leaves. Each clump is three crossed cards of
## blades; they grow wherever the ground is meadow (not on roads, paving,
## fields, sand, water or steep rock), thinner under the woods and up high.
## Placement is seeded per chunk, so a chunk always grows the same grass.
## Client-only: the server never builds it.
##
## Two layers: dense 16 m chunks out to 64 m, then (when the grass distance
## setting reaches further) a thinner layer of bigger clumps in 32 m chunks
## that fades in where the dense layer fades out, so far meadows stay green
## and soft for a fraction of the draws.

const CH := 16.0
const CH_FAR := 32.0
const NEAR := 64.0
const PER_CHUNK := 1500
const PER_CHUNK_FAR := 1100
const FAR_SCALE := 1.6
const BUILDS_PER_FRAME := 2

## How far grass reaches (m), from the graphics settings.
var radius := 64.0
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _mat_far: ShaderMaterial
var _chunks := {}                  # Vector3i(x, z, layer) -> MultiMeshInstance3D (null while queued)
var _queue: Array[Vector3i] = []
var _centre := Vector2i(1 << 30, 1 << 30)


func _ready() -> void:
	_mesh = _clump_mesh()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/grass.gdshader")
	_mat.set_shader_parameter("blades", load("res://assets/textures/grass_blades.png"))
	_mat.set_shader_parameter("noise_tex", WorldBuilder.noise_tex())
	_mat_far = _mat.duplicate()
	radius = Gfx.grass_distance()
	_update_fades()


## Change how far the grass reaches; chunks are rebuilt as needed.
func set_radius(r: float) -> void:
	r = clampf(r, 30.0, 220.0)
	if is_equal_approx(r, radius):
		return
	radius = r
	_update_fades()
	_centre = Vector2i(1 << 30, 1 << 30)


func _far_on() -> bool:
	return radius > NEAR + 6.0


func _update_fades() -> void:
	if _mat == null:
		return
	if _far_on():
		_mat.set_shader_parameter("fade_start", NEAR - 14.0)
		_mat.set_shader_parameter("fade_end", NEAR - 2.0)
		_mat_far.set_shader_parameter("fade_in_start", NEAR - 16.0)
		_mat_far.set_shader_parameter("fade_in_end", NEAR - 4.0)
		_mat_far.set_shader_parameter("fade_start", radius - 34.0)
		_mat_far.set_shader_parameter("fade_end", radius - 6.0)
	else:
		_mat.set_shader_parameter("fade_start", radius - 24.0)
		_mat.set_shader_parameter("fade_end", radius - 6.0)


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
		var k: Vector3i = _queue.pop_front()
		if _chunks.has(k) and _chunks[k] == null:
			_chunks[k] = _build(k)
		budget -= 1


## Build every chunk in range now (for screenshots and the first frame).
func fill_now(at: Vector3) -> void:
	_centre = Vector2i(floori(at.x / CH), floori(at.z / CH))
	_refresh(Vector2(at.x, at.z), true)
	while not _queue.is_empty():
		var k: Vector3i = _queue.pop_front()
		if _chunks.has(k) and _chunks[k] == null:
			_chunks[k] = _build(k)


func _refresh(cp: Vector2, near_ground: bool) -> void:
	var want := {}
	if near_ground:
		_want_layer(want, cp, 0, CH, minf(radius, NEAR) + CH * 0.75, -1.0)
		if _far_on():
			_want_layer(want, cp, 1, CH_FAR, radius + CH_FAR * 0.75, NEAR - 16.0 - CH_FAR * 0.75)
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
	fresh.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return float(want[a]) < float(want[b]))
	_queue.clear()
	for k in _chunks:
		if _chunks[k] == null and not fresh.has(k):
			fresh.append(k)
	for k in fresh:
		_queue.append(k)


## Chunks of one layer whose middle lies between `inner` and `reach` of the
## camera (inner < 0: no hole), with their distance for build order.
func _want_layer(want: Dictionary, cp: Vector2, layer: int, size: float, reach: float, inner: float) -> void:
	var c := Vector2i(floori(cp.x / size), floori(cp.y / size))
	var r := int(ceil(reach / size))
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := Vector3i(c.x + dx, c.y + dz, layer)
			var mid := Vector2((k.x + 0.5) * size, (k.y + 0.5) * size)
			var d := mid.distance_to(cp)
			if d < reach and d > inner:
				want[k] = d + layer * 20.0


func _build(k: Vector3i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k) + 4099
	var far := k.z == 1
	var size := CH_FAR if far else CH
	var x0 := k.x * size
	var z0 := k.y * size
	var xfs: Array[Transform3D] = []
	var tints: Array[Color] = []
	for n in (PER_CHUNK_FAR if far else PER_CHUNK):
		var x := x0 + rng.randf() * size
		var z := z0 + rng.randf() * size
		var roll := rng.randf()
		var s := rng.randf_range(0.8, 1.25) * (FAR_SCALE if far else 1.0)
		var yaw := rng.randf() * TAU
		var tall := rng.randf_range(0.7, 1.2)
		var tint := rng.randf_range(0.9, 1.08)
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
		# meadows come in patches: lush in some, thin and short in others,
		# so there is no even carpet of identical tufts
		var patch := _patch(x, z)
		keep *= lerpf(0.6, 1.0, patch)
		tall *= lerpf(0.6, 1.15, patch)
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
	mmi.material_override = _mat_far if far else _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


## 0..1 broad patchiness of the meadow at (x, z), the same on every peer.
static func _patch(x: float, z: float) -> float:
	var a := sin(x * 0.083 + cos(z * 0.051) * 1.7) * 0.5 + 0.5
	var b := sin(z * 0.097 + sin(x * 0.043) * 2.1) * 0.5 + 0.5
	var c := sin((x + z) * 0.21) * 0.5 + 0.5
	return clampf(a * 0.45 + b * 0.4 + c * 0.15, 0.0, 1.0)


## A patch of separate blades (no picture cards, so no clump outlines):
## thin tapered blades, each a little bent, of mixed heights, spread over
## a 0.6 m disc. UV.y runs 1 at the root to 0 at the tip; UV.x holds a
## per-blade random for colour.
static func _clump_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for b in 26:
		var r := sqrt(rng.randf()) * 0.3
		var a := rng.randf() * TAU
		var root := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var h := rng.randf_range(0.14, 0.34)
		var w := rng.randf_range(0.012, 0.022)
		var face := rng.randf() * TAU
		var side := Vector3(cos(face), 0.0, sin(face))
		var lean := Vector3(-sin(face), 0.0, cos(face)) * rng.randf_range(0.03, 0.12)
		var k := rng.randf()
		var mid := root + Vector3(0, h * 0.55, 0) + lean * 0.35
		var tip := root + Vector3(0, h, 0) + lean
		var pts := [root - side * w, root + side * w, mid + side * w * 0.6, mid - side * w * 0.6]
		var uvs := [Vector2(k, 1.0), Vector2(k, 1.0), Vector2(k, 0.45), Vector2(k, 0.45)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for i in tri:
				st.set_normal(Vector3.UP)
				st.set_uv(uvs[i])
				st.add_vertex(pts[i])
		for e in [[pts[3], uvs[3]], [pts[2], uvs[2]], [tip, Vector2(k, 0.0)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(e[1])
			st.add_vertex(e[0])
	return st.commit()
