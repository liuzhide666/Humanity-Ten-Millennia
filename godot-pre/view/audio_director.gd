extends Node
## Mixer preferences are local to the player, independent of simulation saves.
const AUDIO_ROOT := "res://assets/packs/valley_012/audio/"
const KENNEY_ROOT := "res://assets/packs/river_15/"
const BUSES := ["Master", "Music", "Ambience", "UI", "Alerts"]
const SEASONS := ["music_morning_mist", "music_morning_mist", "music_harvest_work", "music_winter_field"]
const ALERT_COOLDOWN_SEC := 4.0
const MUSIC_FADE_SEC := 2.0

var settings_path := "user://valley_mixer.cfg"
var settings := ConfigFile.new()
var last_alert_time: Dictionary = {}
var current_track := ""
var tracks := {}
var fades := {}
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
	sfx_player = _player("UI")
	alert_player = _player("Alerts")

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

func set_season_music(season_index: int) -> void:
	season = posmod(season_index, 4)
	set_ambience_distance(distance)
	if _crossfade("Music", SEASONS[season]):
		current_track = SEASONS[season]

func set_ambience_distance(ratio: float) -> void:
	distance = clampf(ratio, 0.0, 1.0)
	low_pass.cutoff_hz = lerpf(8500.0 if season == 3 else 18000.0, 2200.0, distance)
	_apply_gain("Ambience")

func play_biome_ambience(amb_name: String) -> void:
	if amb_name.begins_with("amb_"):
		_crossfade("Ambience", amb_name)

func _crossfade(bus: String, name_id: String) -> bool:
	if shutting_down:
		return false
	if tracks.get(bus) == name_id:
		return true
	var path := AUDIO_ROOT + name_id + ".ogg"
	if not ResourceLoader.exists(path):
		return false
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		return false
	stream.loop = true
	# Reuse an interrupted loop at its current position and gain. Kill all
	# previous callbacks before any player can be targeted again.
	if fades.has(bus):
		fades[bus].kill()
	tracks[bus] = name_id
	var incoming: AudioStreamPlayer
	var outgoing: Array[AudioStreamPlayer] = []
	for child in get_children():
		if child is AudioStreamPlayer and child.bus == bus:
			if child.stream == stream:
				incoming = child
			else:
				outgoing.append(child)
	if not incoming:
		incoming = _player(bus)
		incoming.stream = stream
		incoming.volume_linear = 0.0
		incoming.play()
	var fade := create_tween().set_parallel().set_ignore_time_scale(true)
	fades[bus] = fade
	fade.tween_property(incoming, "volume_linear", 1.0, MUSIC_FADE_SEC)
	for player in outgoing:
		fade.tween_property(player, "volume_linear", 0.0, MUSIC_FADE_SEC)
	fade.chain().tween_callback(_retire.bind(outgoing))
	return true

func _retire(players: Array[AudioStreamPlayer]) -> void:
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
	if not is_muted("Alerts") and get_volume("Alerts") > 0 and (not duck or not duck.is_running()):
		duck = create_tween().set_ignore_time_scale(true)
		duck.tween_method(_set_duck, 0.0, -6.0, 0.12)
		duck.tween_interval(0.8)
		duck.tween_method(_set_duck, -6.0, 0.0, 0.55)
	return true

func _play(player: AudioStreamPlayer, sound: String) -> bool:
	if shutting_down:
		return false
	var path := (AUDIO_ROOT if sound.begins_with("sfx_") else KENNEY_ROOT) + sound + ".ogg"
	if not ResourceLoader.exists(path):
		return false
	player.stream = load(path)
	player.play()
	return true

func play_ui_sfx(sfx_name: String) -> void:
	_play(sfx_player, sfx_name)

## Call only after durable storage commit succeeds.
func play_post_commit_save_chime() -> void:
	play_ui_sfx("sfx_decree_seal")
