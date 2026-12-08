extends Node
## Sound effects: short positional one-shots from a small pool of players.
## Each name maps to one or more files in res://assets/sfx/ and a variant is
## picked at random with a little pitch spread, so repeats don't sound canned.
## Synthesized sounds come from tools/audio/synth_sfx.py; impacts and steps
## are Kenney's CC0 packs.

const SOUNDS := {
	"swing": ["swing_1.wav", "swing_2.wav", "swing_3.wav"],
	"swing_fast": ["swing_fast_1.wav", "swing_fast_2.wav"],
	"swing_heavy": ["swing_heavy_1.wav", "swing_heavy_2.wav"],
	"hit": ["impactPunch_medium_000.ogg", "impactPunch_medium_001.ogg", "impactPunch_medium_002.ogg"],
	"hit_big": ["impactPunch_heavy_000.ogg", "impactPunch_heavy_001.ogg"],
	"slice": ["knifeSlice.ogg", "knifeSlice2.ogg"],
	"block": ["impactMetal_medium_000.ogg", "impactMetal_medium_001.ogg"],
	"parry": ["parry.wav"],
	"dodge": ["dodge.wav"],
	"bow_draw": ["bow_draw.wav"],
	"bow_release": ["bow_release.wav"],
	"arrow_hit": ["arrow_hit.wav"],
	"cast": ["cast.wav"],
	"bolt": ["bolt.wav"],
	"fire_cast": ["fire_cast.wav"],
	"explosion": ["explosion.wav"],
	"frost": ["frost.wav"],
	"heal": ["heal.wav"],
	"lightning": ["lightning.wav"],
	"slam": ["slam.wav"],
	"art_ready": ["art_ready.wav"],
	"step_grass": ["footstep_grass_000.ogg", "footstep_grass_001.ogg", "footstep_grass_002.ogg", "footstep_grass_003.ogg",
		"footstep_grass_004.ogg"],
	"step_stone": ["footstep_concrete_000.ogg", "footstep_concrete_001.ogg", "footstep_concrete_002.ogg",
		"footstep_concrete_003.ogg"],
	"thud": ["impactSoft_heavy_000.ogg", "impactSoft_heavy_001.ogg"],
	"boar": ["boar.wav"],
	"wolf": ["wolf.wav"],
	"golem": ["golem.wav"],
}
const POOL := 24

var enabled := true
var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _next := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	enabled = DisplayServer.get_name() != "headless"
	if not enabled:
		return
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 6.0
		p.max_distance = 60.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_pool.append(p)
	for i in 4:
		var f := AudioStreamPlayer.new()
		add_child(f)
		_flat.append(f)


func _stream(file: String) -> AudioStream:
	if not _streams.has(file):
		_streams[file] = load("res://assets/sfx/" + file)
	return _streams[file]


## Play a sound at a world position.
func play(sound: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if not enabled or Net.dedicated or not SOUNDS.has(sound):
		return
	var files: Array = SOUNDS[sound]
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stop()
	p.stream = _stream(files[_rng.randi() % files.size()])
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * _rng.randf_range(0.93, 1.07)
	p.play()


## Play a sound with no position (UI, your own Art ready ping).
func play_flat(sound: String, volume_db := 0.0) -> void:
	if not enabled or not SOUNDS.has(sound):
		return
	var files: Array = SOUNDS[sound]
	for f in _flat:
		if not f.playing:
			f.stream = _stream(files[_rng.randi() % files.size()])
			f.volume_db = volume_db
			f.play()
			return
