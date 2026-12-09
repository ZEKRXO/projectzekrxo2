extends Node
## Local account profile: two character slots, the account-wide trait, the
## wardrobe of cosmetics, saved looks, the Fallen wall and settings. Phase 1-2
## keep this on the player's PC. Later phases move characters to the server so
## permadeath can't be dodged by copying files.

const SLOTS := 2

var path := "user://profile.json"
var slots: Array = [{}, {}]           # {} = empty slot
var active_slot := 0
var trait_id := ""                    # account-wide; survives death
var trait_rerolls := 0
var saved_looks: Array = []           # survive permadeath
## Cosmetics: account-wide, so they survive permadeath and carry to both
## slots. owned: ids unlocked; worn: slot -> id.
var wardrobe := {"owned": [], "worn": {}}
var fallen: Array = []                # memorial entries, newest first
var settings := {"mouse_sensitivity": 0.0025, "invert_y": false, "last_ip": "127.0.0.1", "last_port": 24680}

## The character in the active slot ({} if empty).
var character: Dictionary:
	get:
		return slots[active_slot]
	set(v):
		slots[active_slot] = v


func _ready() -> void:
	load_profile()


func has_character() -> bool:
	return not character.is_empty()


func create_character(char_name: String, look: Dictionary = {}, weapon := "sword") -> void:
	char_name = char_name.strip_edges().substr(0, 16)
	if char_name.is_empty():
		char_name = "Wanderer"
	if not GameData.WEAPONS.has(weapon):
		weapon = "sword"
	character = {"name": char_name, "level": 1, "xp": 0, "highest_floor": 1,
		"stat_points": 0, "stats": {"str": 0, "agi": 0, "vit": 0, "dex": 0, "int": 0},
		"look": GameData.sanitize_look(look if not look.is_empty() else GameData.default_look()),
		"weapon": weapon, "sigil": "", "parries": 0, "mastery": {},
		"created": Time.get_datetime_string_from_system()}
	var kit := GameData.starting_kit(weapon)
	for k in kit:
		character[k] = kit[k]
	save_profile()


## Roll the account's trait if it has none yet. Returns the trait.
func ensure_trait() -> String:
	if trait_id == "":
		trait_id = GameData.roll_trait()
		save_profile()
	return trait_id


func set_trait(t: String) -> void:
	if GameData.TRAITS.has(t):
		trait_id = t
		save_profile()


func record_progress(level: int, xp: int, stat_points: int, stats: Dictionary, sigil: String, parries: int,
		mastery: Dictionary = {}, weapon := "") -> void:
	if character.is_empty():
		return
	var c := character
	if not mastery.is_empty():
		c.mastery = mastery.duplicate()
	if GameData.WEAPONS.has(weapon):
		c.weapon = weapon
	c.level = level
	c.xp = xp
	c.stat_points = stat_points
	c.stats = stats.duplicate()
	c.sigil = sigil
	c.parries = parries
	save_profile()


## The bag, purse and weapon in hand, as the server last sent them.
func record_bag(inv: Array, aur: int, weapon_uid: int) -> void:
	if character.is_empty():
		return
	character.inv = inv.duplicate(true)
	character.aur = aur
	character.weapon_uid = weapon_uid
	save_profile()


func record_hotbar(hotbar: Array) -> void:
	if character.is_empty():
		return
	character.hotbar = hotbar.duplicate(true)
	save_profile()


## The saved hotbar, cleaned up (or the default one).
func load_hotbar(weapon_uid: int) -> Array:
	var raw: Array = character.get("hotbar", []) if not character.is_empty() else []
	if raw.is_empty():
		return GameData.default_hotbar(weapon_uid)
	return sanitize_hotbar(raw)


static func sanitize_hotbar(raw: Array) -> Array:
	var out: Array = []
	for i in GameData.HOTBAR_SIZE:
		var e = raw[i] if i < raw.size() else {}
		var clean := {}
		if typeof(e) == TYPE_DICTIONARY:
			match str(e.get("t", "")):
				"art":
					clean = {"t": "art", "i": clampi(int(e.get("i", 0)), 0, 3)}
				"item":
					if e.has("u"):
						clean = {"t": "item", "u": int(e.u)}
					elif GameData.ITEMS.has(str(e.get("id", ""))):
						clean = {"t": "item", "id": str(e.id)}
		out.append(clean)
	return out


## Permadeath: the character is gone for good. Only the memorial remains.
func record_death(cause: String) -> void:
	if character.is_empty():
		return
	var c := character
	fallen.push_front({
		"name": c.name, "level": c.level,
		"floor": c.get("highest_floor", 1), "cause": cause,
		"date": Time.get_date_string_from_system(),
		"sigil": c.get("sigil", ""),
	})
	if fallen.size() > 50:
		fallen.resize(50)
	character = {}
	save_profile()


## A cosmetic joins the wardrobe (bought or found). Returns false if it was
## already there.
func unlock_cosmetic(id: String) -> bool:
	if not GameData.COSMETICS.has(id) or id in wardrobe.owned:
		return false
	wardrobe.owned.append(id)
	save_profile()
	return true


## What the account wears now (only cosmetics it owns, nothing that clashes).
func set_worn(worn: Dictionary) -> void:
	wardrobe.worn = GameData.sanitize_worn(worn, wardrobe.owned)
	save_profile()


func save_look(look: Dictionary, look_name: String) -> void:
	var l := look.duplicate()
	l["name"] = look_name
	saved_looks.push_front(l)
	if saved_looks.size() > 12:
		saved_looks.resize(12)
	save_profile()


func save_profile() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("Could not save profile")
		return
	f.store_string(JSON.stringify({"slots": slots, "active_slot": active_slot, "trait": trait_id,
		"trait_rerolls": trait_rerolls, "saved_looks": saved_looks, "wardrobe": wardrobe, "fallen": fallen,
		"settings": settings}, "  "))


func load_profile() -> void:
	slots = [{}, {}]
	active_slot = 0
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	if data.has("slots"):
		var s: Array = data.slots
		for i in mini(s.size(), SLOTS):
			slots[i] = s[i] if typeof(s[i]) == TYPE_DICTIONARY else {}
	elif data.has("character"):
		slots[0] = data.character    # phase 1 save
	active_slot = clampi(int(data.get("active_slot", 0)), 0, SLOTS - 1)
	trait_id = str(data.get("trait", ""))
	trait_rerolls = int(data.get("trait_rerolls", 0))
	saved_looks = data.get("saved_looks", [])
	var wr = data.get("wardrobe", {})
	if typeof(wr) == TYPE_DICTIONARY:
		wardrobe.owned = GameData.sanitize_owned(wr.get("owned", []))
		wardrobe.worn = GameData.sanitize_worn(wr.get("worn", {}), wardrobe.owned)
	fallen = data.get("fallen", [])
	var st: Dictionary = data.get("settings", {})
	for k in st:
		settings[k] = st[k]
	for i in SLOTS:
		slots[i] = _fix_character(slots[i])


## Fill in fields older saves don't have, and turn JSON floats back into ints.
func _fix_character(c: Dictionary) -> Dictionary:
	if c.is_empty():
		return c
	c.level = int(c.get("level", 1))
	c.xp = int(c.get("xp", 0))
	c.stat_points = int(c.get("stat_points", GameData.STAT_POINTS_PER_LEVEL * (c.level - 1)))
	var st: Dictionary = c.get("stats", {})
	c.stats = {}
	for k in GameData.STAT_ORDER:
		c.stats[k] = int(st.get(k, 0))
	c.look = GameData.sanitize_look(c.get("look", {}))
	c.weapon = str(c.get("weapon", "sword"))
	c.sigil = str(c.get("sigil", ""))
	c.parries = int(c.get("parries", 0))
	var m: Dictionary = c.get("mastery", {})
	c.mastery = {}
	for k in m:
		if GameData.WEAPONS.has(k):
			c.mastery[k] = int(m[k])
	c.highest_floor = int(c.get("highest_floor", 1))
	# Saves from before the bag existed start with the starter kit.
	if not c.has("inv"):
		var kit := GameData.starting_kit(c.weapon)
		for k in kit:
			c[k] = kit[k]
	c.inv = GameData.sanitize_inv(c.inv)[0]
	c.aur = maxi(int(c.get("aur", 0)), 0)
	c.weapon_uid = int(c.get("weapon_uid", 0))
	c.hotbar = sanitize_hotbar(c.get("hotbar", []) if typeof(c.get("hotbar")) == TYPE_ARRAY else [])
	return c
