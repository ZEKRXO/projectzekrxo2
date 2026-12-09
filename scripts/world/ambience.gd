class_name Ambience
extends Node3D
## Life in the air around you (clients only): leaves letting go of the
## broadleaf trees nearest the camera, drifting down and settling on the
## ground, and motes of pollen hanging in the light (dust in the Hollow).
##
## Wilds registers every broadleaf tree here as it builds the floor; a small
## pool of emitters is handed to the nearest of them as you move.

const EMITTERS := 12
const REACH := 40.0                 # only trees this close shed leaves
const CELL := 32.0
const LEAF_LIFE := 20.0
const LEAVES_PER_TREE := 10

## Leaf colours per kind: [tint a, tint b, size (m)].
const KINDS := {
	"broad": [Color(0.8, 0.66, 0.2), Color(0.68, 0.36, 0.12), 0.2],
	"green": [Color(0.5, 0.62, 0.2), Color(0.78, 0.68, 0.22), 0.19],
	"birch": [Color(0.92, 0.78, 0.24), Color(0.78, 0.62, 0.18), 0.15],
	"petal": [Color(1.0, 0.8, 0.88), Color(0.98, 0.66, 0.78), 0.11],
}

static var trees: Array = []        # [Vector3 crown centre, float radius, String kind, Vector3 ground (slope x, slope z, y)]
static var _grid := {}

var _pool: Array[GPUParticles3D] = []
var _owner_of: Array[int] = []      # tree index each emitter serves (-1: free)
var _mats := {}
var _t := 0.0
var _motes: GPUParticles3D
var _motes_mat: ShaderMaterial
var _under := false


static func clear() -> void:
	trees.clear()
	_grid.clear()


## Wilds: a broadleaf tree at trunk p (ground height y) with its crown
## centre height and radius.
static func add_tree(p: Vector2, ground_y: float, crown_y: float, r: float, kind: String) -> void:
	var gx := (Terrain.at(p + Vector2(1, 0)) - Terrain.at(p - Vector2(1, 0))) * 0.5
	var gz := (Terrain.at(p + Vector2(0, 1)) - Terrain.at(p - Vector2(0, 1))) * 0.5
	trees.append([Vector3(p.x, crown_y, p.y), r, kind, Vector3(gx, gz, ground_y)])
	var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not _grid.has(c):
		_grid[c] = []
	(_grid[c] as Array).append(trees.size() - 1)


func _ready() -> void:
	var tex: Texture2D = load("res://assets/textures/leaf.png")
	var proc_shader: Shader = load("res://shaders/leaf_fall.gdshader")
	var leaf_shader: Shader = load("res://shaders/leaf.gdshader")
	for kind: String in KINDS:
		var m := ShaderMaterial.new()
		m.shader = leaf_shader
		m.set_shader_parameter("leaf_tex", tex)
		m.set_shader_parameter("tint_a", KINDS[kind][0])
		m.set_shader_parameter("tint_b", KINDS[kind][1])
		var q := QuadMesh.new()
		var sz: float = KINDS[kind][2]
		q.size = Vector2(sz, sz)
		q.material = m
		_mats[kind] = q
	for i in EMITTERS:
		var e := GPUParticles3D.new()
		e.amount = LEAVES_PER_TREE
		e.lifetime = LEAF_LIFE
		e.preprocess = LEAF_LIFE           # a tree you walk up to already has leaves down
		e.randomness = 0.6
		e.fixed_fps = 30
		e.interpolate = true
		e.local_coords = false
		e.emitting = false
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.visibility_aabb = AABB(Vector3(-12, -16, -12), Vector3(24, 20, 24))
		var pm := ShaderMaterial.new()
		pm.shader = proc_shader
		e.process_material = pm
		e.draw_pass_1 = _mats["broad"]
		e.visible = false
		add_child(e)
		_pool.append(e)
		_owner_of.append(-1)
	_build_motes()


func _build_motes() -> void:
	_motes = GPUParticles3D.new()
	_motes.amount = 90
	_motes.lifetime = 7.0
	_motes.preprocess = 7.0
	_motes.local_coords = false
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.visibility_aabb = AABB(Vector3(-16, -8, -16), Vector3(32, 16, 32))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(11, 3.5, 11)
	pm.gravity = Vector3(0, 0.02, 0)
	pm.direction = Vector3(1, 0.2, 0.4)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.05
	pm.initial_velocity_max = 0.22
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 0.0))
	fade.add_point(Vector2(0.25, 1.0))
	fade.add_point(Vector2(0.75, 1.0))
	fade.add_point(Vector2(1.0, 0.0))
	var ct := CurveTexture.new()
	ct.curve = fade
	pm.scale_curve = ct
	_motes.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	_motes_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.93, 0.7, 1.0);
uniform float strength = 0.5;
void vertex() {
	// Face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = smoothstep(1.0, 0.0, d);
	ALBEDO = tint.rgb * a * a * strength;
}
"""
	_motes_mat.shader = sh
	q.material = _motes_mat
	_motes.draw_pass_1 = q
	add_child(_motes)


var _drift := Vector2.ZERO
var _drift_t := 0.0


func _process(delta: float) -> void:
	# Clouds drift with the wind (a small step now and then: each change
	# re-lights the sky a little at a time).
	_drift_t += delta
	if _drift_t > 0.5 and WorldBuilder.sky_material:
		_drift += Vector2(0.0011, 0.0005) * _drift_t
		_drift_t = 0.0
		WorldBuilder.sky_material.set_shader_parameter("drift", _drift)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var under := Dungeon.contains(at)
	if under != _under:
		_under = under
		# The Hollow: fewer, dimmer, cooler motes (dust in the torchlight).
		_motes_mat.set_shader_parameter("tint", Color(0.75, 0.8, 1.0) if under else Color(1.0, 0.93, 0.7))
		_motes_mat.set_shader_parameter("strength", 0.35 if under else 0.5)
		_motes.amount_ratio = 0.6 if under else 1.0
	_motes.global_position = at + Vector3(0, -0.5, 0) - cam.global_basis.z * 6.0
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	_assign(at, under)


## Hand the emitters to the trees nearest the camera; an emitter keeps its
## tree while that tree stays among the nearest.
func _assign(at: Vector3, under: bool) -> void:
	var want: Array[int] = []
	if not under and not trees.is_empty():
		var near: Array = []
		var c0 := Vector2i(floori(at.x / CELL), floori(at.z / CELL))
		var span := ceili(REACH / CELL)
		for dx in range(-span, span + 1):
			for dz in range(-span, span + 1):
				for i: int in _grid.get(c0 + Vector2i(dx, dz), []):
					var tc: Vector3 = trees[i][0]
					var d := Vector2(tc.x - at.x, tc.z - at.z).length()
					if d < REACH and absf(tc.y - at.y) < 40.0:
						near.append([d, i])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for k in mini(near.size(), EMITTERS):
			want.append(int(near[k][1]))
	# Free emitters whose tree dropped out.
	for e in EMITTERS:
		if _owner_of[e] >= 0 and not _owner_of[e] in want:
			_owner_of[e] = -1
			_pool[e].emitting = false
			_pool[e].visible = false
	for ti in want:
		if ti in _owner_of:
			continue
		var e := _owner_of.find(-1)
		if e < 0:
			break
		_owner_of[e] = ti
		var t: Array = trees[ti]
		var em := _pool[e]
		var pm := em.process_material as ShaderMaterial
		pm.set_shader_parameter("radius", float(t[1]))
		pm.set_shader_parameter("ground", t[3])
		pm.set_shader_parameter("fall", 0.7 + 0.25 * fmod(float(ti) * 0.618, 1.0))
		em.draw_pass_1 = _mats[str(t[2])]
		em.global_position = t[0]
		em.visible = true
		em.restart()
		em.emitting = true
