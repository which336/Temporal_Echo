# ========== Audio Manager ==========
extends Node

const BGM_AMBIENCE = "res://assets/audio/bgm/abandoned_passages.ogg"
const SFX_PATHS = {
	"record": "res://assets/audio/sfx/beep_message.ogg",
	"clone": "res://assets/audio/sfx/cogs.ogg",
	"rewind": "res://assets/audio/sfx/cogs.ogg",
	"freeze": "res://assets/audio/sfx/cogs.ogg",
	"interact": "res://assets/audio/sfx/beep_message.ogg",
	"door": "res://assets/audio/sfx/stone_door.ogg",
	"ghost": "res://assets/audio/sfx/ghost_scream.ogg",
	"step": "res://assets/audio/sfx/steps_platform.ogg",
	"land": "res://assets/audio/sfx/landing.ogg",
	"victory": "res://assets/audio/sfx/door_open.ogg",
}

var music_playing = false
var _music_player: AudioStreamPlayer
var _sfx_streams: Dictionary = {}

func _ready() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.volume_db = -18.0
	add_child(_music_player)
	_load_sfx_streams()

func play_menu_music() -> void:
	_play_music(BGM_AMBIENCE, -21.0)

func play_game_music() -> void:
	_play_music(BGM_AMBIENCE, -18.0)

func stop_music() -> void:
	if is_instance_valid(_music_player):
		_music_player.stream_paused = false
		_music_player.stop()
	music_playing = false

func pause_music() -> void:
	if is_instance_valid(_music_player) and _music_player.playing:
		_music_player.stream_paused = true

func resume_music() -> void:
	if is_instance_valid(_music_player):
		_music_player.stream_paused = false

func play_jump() -> void:
	_play_sfx("land", -16.0)

func play_record_start() -> void:
	_play_sfx("record", -10.0)

func play_clone_spawn() -> void:
	_play_sfx("clone", -12.0)

func play_timeline_switch() -> void:
	_play_sfx("rewind", -11.0)

func play_time_slow() -> void:
	_play_sfx("freeze", -14.0)

func play_interact() -> void:
	_play_sfx("interact", -12.0)

func play_door_open() -> void:
	_play_sfx("door", -9.0)

func play_stun() -> void:
	_play_sfx("ghost", -13.0)

func play_damage() -> void:
	_play_sfx("ghost", -8.0)

func play_ghost_alert() -> void:
	_play_sfx("ghost", -15.0)

func play_victory() -> void:
	_play_sfx("victory", -9.0)

func play_step() -> void:
	_play_sfx("step", -22.0)

func _load_sfx_streams() -> void:
	_sfx_streams.clear()
	for key in SFX_PATHS.keys():
		var stream = load(str(SFX_PATHS[key])) as AudioStream
		if stream:
			_sfx_streams[key] = stream

func _play_music(path: String, volume_db: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_music_player):
		return
	var stream = load(path) as AudioStream
	if not stream:
		return
	_set_stream_loop(stream, true)
	if _music_player.stream != stream:
		_music_player.stream = stream
	_music_player.volume_db = volume_db
	_music_player.stream_paused = false
	if not _music_player.playing:
		_music_player.play()
	music_playing = true

func _play_sfx(key: String, volume_db: float = -10.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var stream = _sfx_streams.get(key) as AudioStream
	if not stream:
		return
	var player = AudioStreamPlayer.new()
	player.name = "SFX_" + key
	player.stream = stream
	player.volume_db = volume_db
	add_child(player)
	player.finished.connect(func():
		if is_instance_valid(player):
			player.queue_free()
	)
	player.play()

func _set_stream_loop(stream: AudioStream, enabled: bool) -> void:
	for prop in stream.get_property_list():
		if str(prop.get("name", "")) == "loop":
			stream.set("loop", enabled)
			return
