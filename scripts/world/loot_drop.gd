class_name LootDrop
extends Node3D
## Something on the ground to pick up: a monster's drop, a stack someone
## dropped, or a fallen character's belongings. Walk over it to take what
## fits in your bag. The server keeps what is inside; every peer shows a
## pouch under a beam of light in the colour of the best thing inside (taller
## for rarer weapons) and a label when you come close.

const BEAM_HEIGHT := {-1: 1.6, 0: 2.2, 1: 3.0, 2: 4.2, 3: 5.6, 4: 8.0, 9: 5.0}

# Server only
var items: Array = []
var aur := 0
var owner_peer := 0            # only this player may take it until free_at (0: anyone)
var free_at := 0.0
var expires_at := 0.0
var block_peer := 0            # the player who dropped it: not picked up again until they walk away

var tier := -1                 # best weapon rarity inside; -1 none; 9 = a fallen character's belongings
var label := ""
var _t := 0.0
var _gem: Node3D


func setup(data: Dictionary) -> void:
	name = data.node_name
	position = data.pos
	tier = int(data.get("tier", -1))
	label = str(data.get("label", ""))
	owner_peer = int(data.get("owner", 0))
	_t = randf() * TAU


func color() -> Color:
	if tier == 9:
		return Color(1.0, 0.42, 0.36)
	if tier >= 0 and tier < GameData.RARITY.size():
		return GameData.RARITY[tier].color
	return Color(1.0, 0.9, 0.62)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var col := color()
	var big := tier == 9
	var pouch := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.3 if big else 0.2
	sm.height = 0.42 if big else 0.3
	sm.radial_segments = 12
	sm.rings = 6
	pouch.mesh = sm
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.36, 0.24, 0.15) if big else Color(0.52, 0.36, 0.22)
	leather.roughness = 0.85
	pouch.material_override = leather
	pouch.position = Vector3(0, sm.height * 0.45, 0)
	add_child(pouch)
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.09 if big else 0.06
	nm.bottom_radius = 0.05 if big else 0.035
	nm.height = 0.12
	nm.radial_segments = 8
	neck.mesh = nm
	neck.material_override = leather
	neck.position = Vector3(0, sm.height * 0.95, 0)
	add_child(neck)
	# A small spinning gem above it in the drop's colour.
	_gem = MeshInstance3D.new()
	var gm := SphereMesh.new()
	gm.radius = 0.11
	gm.height = 0.3
	gm.radial_segments = 4
	gm.rings = 2
	(_gem as MeshInstance3D).mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = col
	gmat.emission_enabled = true
	gmat.emission = col
	gmat.emission_energy_multiplier = 2.5
	(_gem as MeshInstance3D).material_override = gmat
	(_gem as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gem.position = Vector3(0, 0.85, 0)
	add_child(_gem)
	# The beam.
	var beam := MeshInstance3D.new()
	var bh: float = BEAM_HEIGHT.get(tier, 2.0)
	# A soft upright ribbon that turns to face the camera (a thin cylinder
	# breaks up into dashes a few metres off).
	var qm := QuadMesh.new()
	qm.size = Vector2(0.75 if tier < 4 else 0.95, bh)
	beam.mesh = qm
	var bmat := ShaderMaterial.new()
	bmat.shader = _beam_shader()
	bmat.set_shader_parameter("color", col)
	beam.material_override = bmat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3(0, bh * 0.5 + 0.1, 0)
	add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 0.9 if tier < 2 else 1.6
	light.omni_range = 3.0
	light.position = Vector3(0, 0.8, 0)
	add_child(light)
	if label != "":
		var l := Label3D.new()
		l.text = label
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font = GameData.font_bold
		l.font_size = 30
		l.pixel_size = 0.004
		l.outline_size = 8
		l.outline_modulate = Color(0.05, 0.06, 0.1, 0.85)
		l.modulate = col.lerp(Color.WHITE, 0.35)
		l.position = Vector3(0, 1.25, 0)
		l.visibility_range_end = 14.0
		l.no_depth_test = false
		add_child(l)


static var _shader: Shader


static func _beam_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0);
void vertex() {
	// Stand upright and turn about the vertical to face the camera.
	vec3 up = MODEL_MATRIX[1].xyz;
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(normalize(up), to_cam));
	vec3 fwd = normalize(cross(side, normalize(up)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(up, 0.0),
		vec4(fwd, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float v = UV.y;                       // 0 at the top, 1 at the foot
	float core = exp(-x * x * 26.0);
	float halo = exp(-x * x * 4.0) * 0.28;
	float flicker = 0.9 + 0.1 * sin(TIME * 3.0 + v * 9.0);
	ALBEDO = color.rgb * (core * 1.5 + halo) * v * v * flicker;
}
"""
	return _shader


func _process(delta: float) -> void:
	_t += delta
	if _gem:
		_gem.rotation.y = _t * 1.8
		_gem.position.y = 0.85 + sin(_t * 2.2) * 0.06
