extends Node
## Shared tuning data for combat, mobs and the world.
## Every number here is a placeholder to tune in playtests.

const PLAYER_BASE_HP := 120.0
const PLAYER_HP_PER_LEVEL := 12.0
const PLAYER_DAMAGE_PER_LEVEL := 0.05   # +5% damage per level
const STAMINA_MAX := 100.0
const STAMINA_REGEN := 28.0             # per second
const STAMINA_REGEN_DELAY := 0.6
const WALK_SPEED := 3.2
const RUN_SPEED := 6.0
const SPRINT_SPEED := 8.0
const SPRINT_COST := 14.0               # stamina per second
const DODGE_SPEED := 10.5
const DODGE_TIME := 0.38
const DODGE_IFRAME_START := 0.03
const DODGE_IFRAME_END := 0.28          # about 0.25 s of invincibility
const DODGE_COST := 22.0
const PARRY_WINDOW := 0.2
const BLOCK_REDUCTION := 0.75           # blocked hits deal 25%
const BLOCK_STAMINA_PER_DAMAGE := 0.9
const COUNTER_WINDOW := 1.2             # after being parried, take bonus damage
const COUNTER_BONUS := 1.5
const CRIT_CHANCE := 0.1
const CRIT_MULT := 1.5
const ART_CHARGE_PER_HIT := 0.18        # seconds of charge added to every Art per landed hit
const ART_CHARGE_PER_PARRY := 0.6
const AGGRESSOR_TIME := 600.0           # 10 minutes
const COMBAT_TIME := 30.0               # PvP blocks safe-zone protection for 30 s
const SAFE_ZONE_RADIUS := 20.0
const XP_PER_LEVEL := 100               # level n needs n * this

enum Guard { NONE, BLOCK, PARRY }
enum Brand { CLEAR, AGGRESSOR, BRANDED }

## Player attacks. "hits" are times (s) after start when a hit check happens.
## "cut" is the direction of the blade's path in the attacker's local space,
## used to orient the slash trail on whoever gets hit.
const PLAYER_ATTACKS := {
	"light1": {
		"name": "Slash", "damage": 11.0, "hits": [0.17], "duration": 0.42, "range": 2.4,
		"arc": 110.0, "stamina": 12.0, "poise": 12.0, "multi": false,
		"cut": Vector3(-1.0, -0.35, 0.0), "lunge": 2.0, "pose": "slash_rl",
	},
	"light2": {
		"name": "Return Slash", "damage": 11.0, "hits": [0.16], "duration": 0.42, "range": 2.4,
		"arc": 110.0, "stamina": 12.0, "poise": 12.0, "multi": false,
		"cut": Vector3(1.0, 0.25, 0.0), "lunge": 2.0, "pose": "slash_lr",
	},
	"light3": {
		"name": "Finishing Cut", "damage": 16.0, "hits": [0.22], "duration": 0.58, "range": 2.6,
		"arc": 80.0, "stamina": 14.0, "poise": 22.0, "multi": false,
		"cut": Vector3(-0.25, -1.0, 0.0), "lunge": 3.0, "pose": "overhead",
	},
	"heavy": {
		"name": "Heavy Strike", "damage": 28.0, "hits": [0.42], "duration": 0.85, "range": 2.8,
		"arc": 120.0, "stamina": 24.0, "poise": 40.0, "multi": false,
		"cut": Vector3(0.35, -1.0, 0.0), "lunge": 2.5, "pose": "heavy",
	},
}

## Arts (charged sword skills) for the one-handed sword. Slot 1 to 4.
const ARTS := [
	{
		"id": "rising_arc", "name": "Rising Arc", "charge": 0.6,
		"desc": "A fast upward cut that launches into the next swing.",
		"damage": 30.0, "hits": [0.14], "duration": 0.5, "range": 2.8, "arc": 90.0,
		"stamina": 10.0, "poise": 35.0, "multi": false,
		"cut": Vector3(0.2, 1.0, 0.0), "lunge": 3.0, "pose": "rising",
	},
	{
		"id": "lancers_line", "name": "Lancer's Line", "charge": 1.2,
		"desc": "Dash forward and drive the blade straight through.",
		"damage": 42.0, "hits": [0.24], "duration": 0.62, "range": 3.4, "arc": 40.0,
		"stamina": 14.0, "poise": 40.0, "multi": false, "thrust": true,
		"cut": Vector3(0.0, 0.0, -1.0), "lunge": 14.0, "lunge_time": 0.26, "pose": "thrust",
	},
	{
		"id": "gale_wheel", "name": "Gale Wheel", "charge": 1.8,
		"desc": "Three spinning cuts all around you. Multi-hit: cannot be parried.",
		"damage": 16.0, "hits": [0.18, 0.36, 0.54], "duration": 0.8, "range": 3.0, "arc": 360.0,
		"stamina": 18.0, "poise": 18.0, "multi": true,
		"cut": Vector3(-1.0, 0.0, 0.0), "lunge": 1.0, "pose": "spin",
	},
	{
		"id": "starfall_cleave", "name": "Starfall Cleave", "charge": 2.5,
		"desc": "Leap and bring the sword down like a falling star.",
		"damage": 70.0, "hits": [0.55], "duration": 1.0, "range": 3.4, "arc": 160.0,
		"stamina": 20.0, "poise": 80.0, "multi": false,
		"cut": Vector3(0.0, -1.0, 0.0), "lunge": 4.0, "lunge_time": 0.5, "pose": "leap",
	},
]

## Mob kinds. Attacks hit 20 to 40% of a fair-level player's HP.
const MOBS := {
	"husk": {
		"name": "Ashen Husk", "hp": 170.0, "speed": 3.4, "scale": 1.05, "level": 2,
		"aggro": 14.0, "leash": 32.0, "poise": 30.0, "xp": 45, "respawn": 40.0,
		"palette": "husk",
		"attacks": {
			"slash": {
				"name": "Rending Slash", "damage": 30.0, "windup": 0.75, "hits": [0.0], "duration": 0.7,
				"range": 2.5, "arc": 100.0, "multi": false, "cut": Vector3(-1.0, -0.5, 0.0),
				"pose": "slash_rl", "weight": 3,
			},
			"flurry": {
				"name": "Ash Flurry", "damage": 11.0, "windup": 0.95, "hits": [0.0, 0.18, 0.36], "duration": 0.9,
				"range": 2.5, "arc": 100.0, "multi": true, "cut": Vector3(1.0, -0.2, 0.0),
				"pose": "flurry", "weight": 2,
			},
		},
	},
	"warden": {
		"name": "The Hollow Warden", "hp": 1500.0, "speed": 3.0, "scale": 2.1, "level": 8,
		"aggro": 26.0, "leash": 38.0, "poise": 140.0, "xp": 650, "respawn": 180.0,
		"palette": "warden", "boss": true,
		"attacks": {
			"cleave": {
				"name": "Gate Cleave", "damage": 40.0, "windup": 1.0, "hits": [0.0], "duration": 0.9,
				"range": 5.0, "arc": 150.0, "multi": false, "cut": Vector3(-1.0, -0.6, 0.0),
				"pose": "heavy", "weight": 3,
			},
			"combo": {
				"name": "Threefold Ruin", "damage": 18.0, "windup": 1.1, "hits": [0.0, 0.3, 0.6], "duration": 1.2,
				"range": 4.6, "arc": 130.0, "multi": true, "cut": Vector3(1.0, -0.4, 0.0),
				"pose": "flurry", "weight": 2,
			},
			"slam": {
				"name": "Keystone Slam", "damage": 48.0, "windup": 1.4, "hits": [0.0], "duration": 1.1,
				"range": 6.0, "arc": 360.0, "multi": false, "cut": Vector3(0.0, -1.0, 0.0),
				"pose": "overhead", "weight": 1, "aoe": true,
			},
		},
	},
}

const PALETTES := {
	"player_a": {"skin": Color(1.0, 0.86, 0.76), "hair": Color(0.18, 0.16, 0.22), "coat": Color(0.16, 0.2, 0.32),
		"trim": Color(0.92, 0.94, 0.97), "pants": Color(0.12, 0.12, 0.16), "boots": Color(0.32, 0.22, 0.16),
		"accent": Color(0.42, 0.88, 0.82), "eyes": Color(0.25, 0.55, 0.85)},
	"player_b": {"skin": Color(0.98, 0.84, 0.74), "hair": Color(0.93, 0.78, 0.52), "coat": Color(0.62, 0.16, 0.2),
		"trim": Color(0.95, 0.92, 0.85), "pants": Color(0.16, 0.13, 0.12), "boots": Color(0.26, 0.18, 0.14),
		"accent": Color(0.98, 0.78, 0.36), "eyes": Color(0.75, 0.35, 0.2)},
	"player_c": {"skin": Color(0.88, 0.7, 0.58), "hair": Color(0.82, 0.86, 0.95), "coat": Color(0.22, 0.38, 0.26),
		"trim": Color(0.9, 0.95, 0.9), "pants": Color(0.14, 0.16, 0.14), "boots": Color(0.3, 0.24, 0.2),
		"accent": Color(0.62, 0.92, 0.5), "eyes": Color(0.4, 0.75, 0.45)},
	"player_d": {"skin": Color(1.0, 0.88, 0.8), "hair": Color(0.55, 0.32, 0.72), "coat": Color(0.9, 0.9, 0.94),
		"trim": Color(0.3, 0.34, 0.5), "pants": Color(0.2, 0.2, 0.28), "boots": Color(0.2, 0.2, 0.26),
		"accent": Color(0.75, 0.55, 0.98), "eyes": Color(0.6, 0.4, 0.9)},
	"husk": {"skin": Color(0.36, 0.34, 0.36), "hair": Color(0.12, 0.11, 0.12), "coat": Color(0.24, 0.22, 0.24),
		"trim": Color(0.5, 0.2, 0.16), "pants": Color(0.18, 0.17, 0.18), "boots": Color(0.14, 0.13, 0.14),
		"accent": Color(1.0, 0.35, 0.2), "eyes": Color(1.0, 0.3, 0.15)},
	"warden": {"skin": Color(0.45, 0.43, 0.48), "hair": Color(0.1, 0.1, 0.12), "coat": Color(0.3, 0.3, 0.36),
		"trim": Color(0.72, 0.6, 0.32), "pants": Color(0.2, 0.2, 0.24), "boots": Color(0.16, 0.16, 0.2),
		"accent": Color(0.55, 0.4, 1.0), "eyes": Color(0.7, 0.5, 1.0)},
}

const BRAND_COLORS := [Color(0.95, 0.97, 1.0), Color(1.0, 0.72, 0.2), Color(1.0, 0.22, 0.2)]
const BRAND_NAMES := ["Clear", "Aggressor", "Branded"]

const UI_PANEL := Color(0.96, 0.97, 0.99, 0.78)
const UI_PANEL_DARK := Color(0.08, 0.1, 0.14, 0.55)
const UI_LINE := Color(0.62, 0.66, 0.72, 0.9)
const UI_ACCENT := Color(0.42, 0.88, 0.82)
const UI_GOLD := Color(1.0, 0.8, 0.36)
const UI_DANGER := Color(1.0, 0.3, 0.26)
const UI_TEXT_DARK := Color(0.16, 0.18, 0.24)

var font_regular: Font
var font_bold: Font


func _ready() -> void:
	font_regular = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	font_bold = load("res://assets/fonts/Rajdhani-Bold.ttf")
	_setup_input()


func max_hp_for_level(level: int) -> float:
	return PLAYER_BASE_HP + PLAYER_HP_PER_LEVEL * float(level - 1)


func xp_to_next(level: int) -> int:
	return XP_PER_LEVEL * level


func palette_for_name(n: String) -> String:
	var keys := ["player_a", "player_b", "player_c", "player_d"]
	return keys[absi(n.hash()) % keys.size()]


func _setup_input() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("dodge", [KEY_SPACE])
	_key("sprint", [KEY_SHIFT])
	_key("walk", [KEY_CTRL])
	_key("art_1", [KEY_1])
	_key("art_2", [KEY_2])
	_key("art_3", [KEY_3])
	_key("art_4", [KEY_4])
	_key("lock_on", [KEY_Q])
	_key("lens", [KEY_TAB])
	_key("release_mouse", [KEY_ESCAPE])
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("block", MOUSE_BUTTON_RIGHT)
	_mouse("lock_on", MOUSE_BUTTON_MIDDLE)
	# Controller
	_joy_button("dodge", JOY_BUTTON_B)
	_joy_button("attack", JOY_BUTTON_X)
	_joy_button("lock_on", JOY_BUTTON_RIGHT_STICK)
	_joy_button("lens", JOY_BUTTON_START)
	_joy_button("sprint", JOY_BUTTON_LEFT_STICK)
	_joy_button("art_1", JOY_BUTTON_DPAD_UP)
	_joy_button("art_2", JOY_BUTTON_DPAD_RIGHT)
	_joy_button("art_3", JOY_BUTTON_DPAD_DOWN)
	_joy_button("art_4", JOY_BUTTON_DPAD_LEFT)
	_joy_axis("block", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)


func _key(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _joy_button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _joy_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


var _theme: Theme

## Frosted white/silver theme for buttons, fields and labels.
func ui_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font_regular
	t.default_font_size = 20
	var normal := _box(Color(0.96, 0.97, 0.99, 0.82), Color(0.62, 0.66, 0.72), 1)
	var hover := _box(Color(1, 1, 1, 0.95), UI_GOLD, 2)
	var pressed := _box(UI_GOLD.lightened(0.3), UI_GOLD, 2)
	var focus := _box(Color(0, 0, 0, 0), UI_ACCENT, 2)
	for k in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb: StyleBox = {"normal": normal, "hover": hover, "pressed": pressed, "focus": focus,
			"disabled": _box(Color(0.8, 0.82, 0.86, 0.5), Color(0.6, 0.62, 0.66), 1)}[k]
		t.set_stylebox(k, "Button", sb)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Button", UI_TEXT_DARK)
	t.set_font("font", "Button", font_bold)
	t.set_stylebox("normal", "LineEdit", _box(Color(0.96, 0.97, 0.99, 0.9), Color(0.62, 0.66, 0.72), 1))
	t.set_stylebox("focus", "LineEdit", _box(Color(0, 0, 0, 0), UI_ACCENT, 2))
	t.set_color("font_color", "LineEdit", UI_TEXT_DARK)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.4, 0.44, 0.5, 0.7))
	t.set_color("caret_color", "LineEdit", UI_TEXT_DARK)
	t.set_color("font_color", "Label", Color(1, 1, 1, 0.95))
	t.set_color("font_color", "CheckBox", UI_TEXT_DARK)
	t.set_color("font_hover_color", "CheckBox", UI_TEXT_DARK)
	t.set_color("font_pressed_color", "CheckBox", UI_TEXT_DARK)
	_theme = t
	return t


func _box(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	sb.anti_aliasing = true
	return sb
