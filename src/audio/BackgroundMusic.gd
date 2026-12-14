extends Node

## Global background music manager (Autoload: BackgroundMusic).
## Plays a soothing seamless ambient track continuously across scene changes,
## supports smooth fade on toggle, and persists the user's on/off preference.

signal music_toggled(enabled: bool)
signal volume_changed(percent: float)

const TRACK_PATH := "res://assets/audio/ambient_chess.wav"
const SETTINGS_PATH := "user://audio_settings.json"
const MAX_VOLUME_DB := -6.0
const MUTED_VOLUME_DB := -60.0
const FADE_DURATION_SEC := 0.35

var player: AudioStreamPlayer
var enabled: bool = true
var volume_percent: float = 65.0
var fade_tween: Tween

func _ready() -> void:
	_load_settings()

	player = AudioStreamPlayer.new()
	player.name = "AmbientMusicPlayer"
	player.bus = "Master"
	add_child(player)

	if DisplayServer.get_name() == "headless":
		return

	if ResourceLoader.exists(TRACK_PATH):
		var stream: AudioStream = load(TRACK_PATH)
		if stream is AudioStreamWAV:
			var wav := (stream as AudioStreamWAV).duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			var bytes_per_frame := (2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if wav.stereo else 1)
			if bytes_per_frame > 0:
				wav.loop_end = wav.data.size() / bytes_per_frame
			player.stream = wav
		else:
			player.stream = stream

	if enabled and player.stream != null:
		player.volume_db = MUTED_VOLUME_DB
		player.play()
		_fade_to(_target_db(), false)

func _target_db() -> float:
	if volume_percent <= 0.5:
		return MUTED_VOLUME_DB
	return linear_to_db(clampf(volume_percent / 100.0, 0.01, 1.0)) + MAX_VOLUME_DB

func is_enabled() -> bool:
	return enabled

func get_volume_percent() -> float:
	return volume_percent

func set_volume_percent(pct: float) -> void:
	var clamped := clampf(pct, 0.0, 100.0)
	if absf(clamped - volume_percent) < 0.01:
		return
	volume_percent = clamped
	if volume_percent > 0.5 and not enabled:
		enabled = true
		music_toggled.emit(true)
	_save_settings()
	volume_changed.emit(volume_percent)

	if DisplayServer.get_name() == "headless" or player == null or player.stream == null:
		return
	if enabled:
		if not player.playing:
			player.play()
		if fade_tween != null and fade_tween.is_valid():
			fade_tween.kill()
		player.volume_db = _target_db()

func toggle() -> void:
	set_enabled(not enabled)

func set_enabled(new_enabled: bool) -> void:
	if enabled == new_enabled:
		return
	enabled = new_enabled
	_save_settings()
	music_toggled.emit(enabled)

	if DisplayServer.get_name() == "headless" or player == null or player.stream == null:
		return

	if enabled:
		if not player.playing:
			player.volume_db = MUTED_VOLUME_DB
			player.play()
		_fade_to(_target_db(), false)
	else:
		_fade_to(MUTED_VOLUME_DB, true)

func _fade_to(target_db: float, stop_after: bool) -> void:
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = create_tween()
	fade_tween.tween_property(player, "volume_db", target_db, FADE_DURATION_SEC)
	if stop_after:
		fade_tween.tween_callback(func():
			if not enabled and player != null:
				player.stop()
		)

func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		if parsed.has("music_enabled"):
			enabled = bool(parsed["music_enabled"])
		if parsed.has("volume_percent"):
			volume_percent = clampf(float(parsed["volume_percent"]), 0.0, 100.0)

func _save_settings() -> void:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({
		"music_enabled": enabled,
		"volume_percent": snappedf(volume_percent, 1.0),
	}, "\t"))
	file.close()
