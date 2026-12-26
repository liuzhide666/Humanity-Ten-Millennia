extends Node
## Mixer preferences are local to the player, independent of simulation saves.
const AUDIO_ROOT := "res://assets/packs/valley_012/audio/"
const RIVER_ROOT := "res://assets/packs/river_a04/audio/"
const CUSTOM_ROOT := "res://assets/packs/custom_audio/"
const CUSTOM_MANIFEST := "res://assets/packs/custom_audio/manifest.json"
const RIVER_THEMES := {"original":"music_morning_mist", "sparse":"music_river_reeds", "dense":"music_river_paddles"}
const RIVER_CUES := ["sfx_queue", "sfx_applied", "sfx_refused", "sfx_pottery"]
const KENNEY_ROOT := "res://assets/packs/river_15/"
const BUSES := ["Master", "Music", "Ambience", "UI", "Alerts"]
const SEASONS := ["music_morning_mist", "music_morning_mist", "music_harvest_work", "music_winter_field"]
const ALERT_COOLDOWN_SEC := 4.0
const MUSIC_FADE_SEC := 2.0
const CRISIS_ATTENUATION_DB := -10.0
const CRISIS_ATTENUATION_SEC := 24.0
const STEM_KEYS := ["ambient", "economy", "tension", "war"]

var custom_manifest: Dictionary = {}
var current_epoch_slot := "e01_neolithic"
var stem_players: Dictionary = {}
var crisis_tween: Tween
var settings_path := "user://valley_mixer.cfg"
var settings := ConfigFile.new()
var last_alert_time: Dictionary = {}
var river_arrangement := "seasonal"
var grass: AudioStreamPlayer
var grass_level := 0.0
var pottery_player: AudioStreamPlayer
var pottery_events := {}
var current_track := ""
var tracks := {}
var fades := {}
var source_streams := {}
var sfx_player: AudioStreamPlayer
var alert_player: AudioStreamPlayer
var low_pass := AudioEffectLowPassFilter.new()
var distance := 0.0
var season := 0
var duck: Tween
var duck_db := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var result := settings.load(settings_path)
	if result != OK and result != ERR_FILE_NOT_FOUND:
		push_warning("Mixer settings read failed: %s" % error_string(result))
	for bus in BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			push_error("Missing audio bus " + bus)
			return
		var default_gain := db_to_linear(AudioServer.get_bus_volume_db(index)) * 100.0
		var gain = settings.get_value(bus, "percent", default_gain)
		if not (gain is float or gain is int) or not is_finite(gain):
			gain = default_gain
		settings.set_value(bus, "percent", clampf(gain, 0, 100))
		_apply_gain(bus)
		AudioServer.set_bus_mute(index, is_muted(bus))
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Ambience"), low_pass)
	var choice = settings.get_value("River", "arrangement", "seasonal")
	if choice is String and choice in RIVER_THEMES:
		river_arrangement = choice
	grass = _player("Ambience")
	pottery_player = _player("UI")
	sfx_player = _player("UI")
	alert_player = _player("Alerts")
	_load_custom_manifest()

## Release queued streams before tearing down the audio device. Child players stop
## during scene removal as well, but a same-frame engine exit races the mixer.
var shutting_down := false

func shutdown() -> void:
	if shutting_down:
		return
	shutting_down = true
	for f in fades.values():
		if f != null and f.is_valid():
			f.kill()
	fades.clear()
	if duck and duck.is_valid():
		duck.kill()
	for p in get_children():
		if p is AudioStreamPlayer:
			p.stop()
			p.stream = null
	tracks.clear()
	source_streams.clear()
	pottery_events.clear()

func _exit_tree() -> void:
	shutdown()
	if settings.has_section("Ambience"):
		distance = 0.0
		_apply_gain("Ambience")
	if settings.has_section("Music"):
		_set_duck(0.0)
	var index := AudioServer.get_bus_index("Ambience")
	if index >= 0:
		for i in range(AudioServer.get_bus_effect_count(index)):
			if AudioServer.get_bus_effect(index, i) == low_pass:
				AudioServer.remove_bus_effect(index, i)
				break

func _player(bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player

func _persist() -> void:
	var result := settings.save(settings_path)
	if result != OK:
		push_warning("Mixer settings write failed: %s" % error_string(result))

func is_muted(bus: String) -> bool:
	var muted = settings.get_value(bus, "mute", false)
	return muted is bool and muted

func set_muted(bus: String, muted: bool) -> void:
	if bus in BUSES:
		settings.set_value(bus, "mute", muted)
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), muted)
		_persist()

func get_volume(bus: String) -> float:
	return settings.get_value(bus, "percent", 0.0)

func set_volume(bus: String, percent: float) -> void:
	if bus in BUSES and is_finite(percent):
		settings.set_value(bus, "percent", clampf(percent, 0, 100))
		_apply_gain(bus)
		_persist()

func _apply_gain(bus: String) -> void:
	var db := linear_to_db(get_volume(bus) / 100.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), db + (duck_db if bus == "Music" else (-distance * 12.0 if bus == "Ambience" else 0.0)))

func _set_duck(db: float) -> void:
	duck_db = db
	_apply_gain("Music")

## The river pair shares a key and tempo. Only the spring/summer slots change.
func set_river_arrangement(mode: String) -> bool:
	if shutting_down or (mode != "seasonal" and not mode in RIVER_THEMES):
		return false
	river_arrangement = mode
	settings.set_value("River", "arrangement", mode)
	_persist()
	set_season_music(season)
	return true

func set_season_music(season_index: int) -> void:
	if shutting_down:
		return
	season = posmod(season_index, 4)
	set_ambience_distance(distance)
	var track: String = SEASONS[season]
	if season < 2:
		var mode := river_arrangement
		if mode == "seasonal":
			mode = "sparse" if season == 0 else "dense"
		track = RIVER_THEMES[mode]
	if _crossfade("Music", track):
		current_track = track
	elif _crossfade("Music", SEASONS[season]):
		current_track = SEASONS[season]

func set_ambience_distance(ratio: float) -> void:
	if shutting_down or not is_finite(ratio):
		return
	distance = clampf(ratio, 0.0, 1.0)
	low_pass.cutoff_hz = lerpf(8500.0 if season == 3 else 18000.0, 2200.0, distance)
	_apply_gain("Ambience")
	_grass_gain(grass_level)

func _grass_gain(level: float) -> void:
	grass_level = level
	grass.volume_linear = level * (1.0 - distance) * (1.0 - distance)

func _grass_end(enabled: bool) -> void:
	fades.erase("Grass")
	if not enabled:
		grass.stop()
		grass.stream = null

func _fade_grass(enabled: bool) -> void:
	if not enabled and not grass.stream:
		return
	if enabled and not grass.stream:
		var stream := _stream(RIVER_ROOT + "amb_highland_grass.ogg")
		if not stream:
			return
		stream.loop = true
		grass.stream = stream
		_grass_gain(0.0)
		grass.play()
	var fade := _replace_tween("Grass")
	fade.tween_method(_grass_gain, grass_level, 1.0 if enabled else 0.0, MUSIC_FADE_SEC)
	fade.tween_callback(_grass_end.bind(enabled))

func play_biome_ambience(amb_name: String) -> void:
	if amb_name.begins_with("amb_") and tracks.get("Ambience") != amb_name:
		if _crossfade("Ambience", amb_name):
			_fade_grass(amb_name == "amb_wind")

func _stream(path: String) -> AudioStreamOggVorbis:
	if ResourceLoader.exists(path):
		return load(path) as AudioStreamOggVorbis
	# Source-only checkouts may run before the editor's first import.
	if path.begins_with(RIVER_ROOT) and FileAccess.file_exists(path):
		if not source_streams.has(path):
			source_streams[path] = AudioStreamOggVorbis.load_from_file(path)
		return source_streams[path]
	return null

func _replace_tween(key: String) -> Tween:
	if fades.has(key):
		fades[key].kill()
	var fade := create_tween().set_ignore_time_scale(true)
	fades[key] = fade
	return fade

func _crossfade(bus: String, name_id: String) -> bool:
	if shutting_down:
		return false
	if tracks.get(bus) == name_id:
		return true
	var folder := RIVER_ROOT if name_id in ["music_river_reeds", "music_river_paddles"] else AUDIO_ROOT
	var stream := _stream(folder + name_id + ".ogg")
	if not stream:
		return false
	stream.loop = true
	tracks[bus] = name_id
	var incoming: AudioStreamPlayer
	var outgoing: Array[AudioStreamPlayer] = []
	for child in get_children():
		if child is AudioStreamPlayer and child != grass and child.bus == bus:
			if child.get_meta("track", "") == name_id:
				incoming = child
			else:
				outgoing.append(child)
	var fade := _replace_tween(bus)
	# Two voices per bus, even during repeated A/B/C switches. Free the quieter
	# voice with a short ramp before playing C. A newer request cancels that
	# pending replacement, so an A/B reversal keeps its playback position.
	if incoming == null:
		if outgoing.size() == 2:
			incoming = outgoing.pop_at(0 if outgoing[0].volume_linear <= outgoing[1].volume_linear else 1)
			fade.tween_property(incoming, "volume_linear", 0.0, 0.055)
			fade.tween_callback(_start_voice.bind(incoming, stream, name_id))
		else:
			incoming = _player(bus)
			_start_voice(incoming, stream, name_id)
	fade.tween_property(incoming, "volume_linear", 1.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for player in outgoing:
		fade.parallel().tween_property(player, "volume_linear", 0.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_callback(_retire.bind(bus, outgoing))
	return true

func _start_voice(player: AudioStreamPlayer, stream: AudioStreamOggVorbis, name_id: String) -> void:
	player.stop()
	player.stream = stream
	player.set_meta("track", name_id)
	player.volume_linear = 0.0
	player.play()

func _retire(bus: String, players: Array[AudioStreamPlayer]) -> void:
	fades.erase(bus)
	for player in players:
		player.stop()
		player.stream = null
		remove_child(player)
		player.queue_free()

func play_alert_deduped(event_id: String, sfx_name: String = "sfx_crisis_alert") -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	for key in last_alert_time.keys():
		if now - float(last_alert_time[key]) >= ALERT_COOLDOWN_SEC:
			last_alert_time.erase(key)
	if last_alert_time.has(event_id) or not _play(alert_player, sfx_name):
		return false
	last_alert_time[event_id] = now
	if not is_muted("Master") and get_volume("Master") > 0 and not is_muted("Alerts") and get_volume("Alerts") > 0 and (not duck or not duck.is_running()):
		duck = create_tween().set_ignore_time_scale(true)
		duck.tween_method(_set_duck, 0.0, -6.0, 0.12)
		duck.tween_interval(0.8)
		duck.tween_method(_set_duck, -6.0, 0.0, 0.55)
	return true

func _play(player: AudioStreamPlayer, sound: String) -> bool:
	if shutting_down:
		return false
	var folder := AUDIO_ROOT if sound.begins_with("sfx_") else KENNEY_ROOT
	if sound in RIVER_CUES:
		folder = RIVER_ROOT
	var stream := _stream(folder + sound + ".ogg")
	if not stream:
		return false
	player.stream = stream
	player.play()
	return true

func play_ui_sfx(sfx_name: String) -> void:
	var sound: String = {"confirmation_002":"sfx_applied", "error_001":"sfx_refused"}.get(sfx_name, sfx_name)
	_play(sfx_player, sound)

## Endorsement, partial application and expiry do not imply success.
func play_receipt(status: String) -> bool:
	match status.to_upper():
		"QUEUED": return _play(sfx_player, "sfx_queue")
		"APPLIED", "SHADOWAPPLIED": return _play(sfx_player, "sfx_applied")
		"REJECTED", "FAILED", "SHADOWFAILED", "EXECUTIONFAILED": return _play(sfx_player, "sfx_refused")
	return false

## Caller must identify a real completion transition, never a tab/view change.
func play_pottery_completed(event_id: String) -> bool:
	if event_id.is_empty() or pottery_events.has(event_id):
		return false
	if not _play(pottery_player, "sfx_pottery"):
		return false
	pottery_events[event_id] = true
	return true

## Call only after durable storage commit succeeds.
func play_post_commit_save_chime() -> void:
	play_ui_sfx("sfx_decree_seal")

func _is_safe_audio_filename(filename: String) -> bool:
	if filename.is_empty() or filename.contains("..") or filename.contains("/") or filename.contains("\\") or filename.contains(":"):
		return false
	var lower := filename.to_lower()
	return lower.ends_with(".ogg") or lower.ends_with(".wav") or lower.ends_with(".mp3")

func _load_custom_manifest() -> void:
	custom_manifest = {}
	if not FileAccess.file_exists(CUSTOM_MANIFEST):
		return
	var text := FileAccess.get_file_as_string(CUSTOM_MANIFEST)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary and parsed.get("schema", "") == "htm-custom-audio-manifest-v1":
		custom_manifest = parsed

func _custom_stream(filename: String) -> AudioStream:
	if not _is_safe_audio_filename(filename):
		return null
	var path := CUSTOM_ROOT + filename
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	if not FileAccess.file_exists(path):
		return null
	if source_streams.has(path):
		return source_streams[path]
	var lower := filename.to_lower()
	var stream: AudioStream = null
	if lower.ends_with(".ogg"):
		stream = AudioStreamOggVorbis.load_from_file(path)
	elif lower.ends_with(".mp3"):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var mp3 := AudioStreamMP3.new()
			mp3.data = f.get_buffer(f.get_length())
			stream = mp3
	elif lower.ends_with(".wav"):
		var f := FileAccess.open(path, FileAccess.READ)
		if f:
			var wav := AudioStreamWAV.new()
			wav.data = f.get_buffer(f.get_length())
			stream = wav
	if stream:
		source_streams[path] = stream
	return stream

func set_epoch_music(epoch_slot: String, stem_weights: Dictionary = {}) -> bool:
	if shutting_down:
		return false
	current_epoch_slot = epoch_slot
	var epochs = custom_manifest.get("epochs", {})
	if epochs is Dictionary and epochs.has(epoch_slot):
		var entry = epochs[epoch_slot]
		if entry is Dictionary:
			var stems = entry.get("stems", {})
			if stems is Dictionary and _try_play_stems(epoch_slot, stems, stem_weights):
				return true
			var single := str(entry.get("file", ""))
			var custom := _custom_stream(single)
			if custom:
				return _play_custom_music_loop(epoch_slot, custom)
	# Seamless fallback to built-in valley_012 / river_a04.
	set_season_music(season)
	return false

## Play a named Stage-1 regional/ritual track from custom_audio/manifest.json["stage1_tracks"].
func play_stage1_track(track_id: String) -> bool:
	if shutting_down:
		return false
	var tracks = custom_manifest.get("stage1_tracks", {})
	if tracks is Dictionary and tracks.has(track_id):
		var entry = tracks[track_id]
		if entry is Dictionary:
			var stream := _custom_stream(str(entry.get("file", "")))
			if stream:
				return _play_custom_music_loop(track_id, stream)
	return false

func _try_play_stems(epoch_slot: String, stems: Dictionary, weights: Dictionary) -> bool:
	var loaded := 0
	for k in STEM_KEYS:
		var fname := str(stems.get(k, ""))
		var stream := _custom_stream(fname)
		if stream:
			loaded += 1
			var player: AudioStreamPlayer = stem_players.get(k)
			if player == null:
				player = _player("Music")
				stem_players[k] = player
			var key := "%s:%s" % [epoch_slot, k]
			if player.get_meta("track", "") != key:
				player.stop()
				player.stream = stream
				player.set_meta("track", key)
				player.play()
			player.volume_linear = clampf(float(weights.get(k, 1.0 if k == "ambient" else 0.0)), 0.0, 1.0)
	return loaded > 0

func _play_custom_music_loop(track_id: String, stream: AudioStream) -> bool:
	var incoming := _player("Music")
	incoming.stream = stream
	incoming.set_meta("track", track_id)
	incoming.volume_linear = 0.0
	incoming.play()
	var fade := _replace_tween("Music")
	fade.tween_property(incoming, "volume_linear", 1.0, MUSIC_FADE_SEC)
	tracks["Music"] = track_id
	current_track = track_id
	return true

func play_custom_cue(cue_id: String, fallback_sfx: String = "") -> bool:
	if shutting_down or sfx_player == null:
		return false
	var cues = custom_manifest.get("cues", {})
	if cues is Dictionary and cues.has(cue_id):
		var stream := _custom_stream(str(cues[cue_id]))
		if stream:
			sfx_player.stream = stream
			sfx_player.play()
			return true
	if not fallback_sfx.is_empty():
		return _play(sfx_player, fallback_sfx)
	return false

## Trigger sustained crisis attenuation (-10 dB over 24s) to prevent listener fatigue.
func begin_crisis_attenuation() -> void:
	if shutting_down:
		return
	if crisis_tween and crisis_tween.is_valid():
		crisis_tween.kill()
	crisis_tween = create_tween().set_ignore_time_scale(true)
	crisis_tween.tween_method(_set_duck, 0.0, CRISIS_ATTENUATION_DB, CRISIS_ATTENUATION_SEC)

func end_crisis_attenuation() -> void:
	if crisis_tween and crisis_tween.is_valid():
		crisis_tween.kill()
	_set_duck(0.0)

