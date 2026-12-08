extends Node
## Local account profile: the living character (if any), the Fallen wall and settings.
## Phase 1 keeps this on the player's PC. Later phases move characters to the
## server so permadeath can't be dodged by copying files.

var path := "user://profile.json"

var character: Dictionary = {}       # {} means no living character
var fallen: Array = []                # memorial entries, newest first
var settings := {"mouse_sensitivity": 0.0025, "invert_y": false, "last_ip": "127.0.0.1", "last_port": 24680}


func _ready() -> void:
	load_profile()


func has_character() -> bool:
	return not character.is_empty()


func create_character(char_name: String) -> void:
	char_name = char_name.strip_edges().substr(0, 16)
	if char_name.is_empty():
		char_name = "Wanderer"
	character = {"name": char_name, "level": 1, "xp": 0, "highest_floor": 1,
		"created": Time.get_datetime_string_from_system()}
	save_profile()


func record_progress(level: int, xp: int) -> void:
	if character.is_empty():
		return
	character.level = level
	character.xp = xp
	save_profile()


## Permadeath: the character is gone for good. Only the memorial remains.
func record_death(cause: String) -> void:
	if character.is_empty():
		return
	fallen.push_front({
		"name": character.name, "level": character.level,
		"floor": character.get("highest_floor", 1), "cause": cause,
		"date": Time.get_date_string_from_system(),
	})
	if fallen.size() > 50:
		fallen.resize(50)
	character = {}
	save_profile()


func save_profile() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Could not save profile")
		return
	f.store_string(JSON.stringify({"character": character, "fallen": fallen, "settings": settings}, "  "))


func load_profile() -> void:
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	character = data.get("character", {})
	fallen = data.get("fallen", [])
	var s: Dictionary = data.get("settings", {})
	for k in s:
		settings[k] = s[k]
	if character.has("level"):
		character.level = int(character.level)
		character.xp = int(character.xp)
