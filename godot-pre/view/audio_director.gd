extends Node
## Mixer preferences are local to the player, independent of simulation saves.
## Phase 1 《八音》 dual-deck AudioStreamSynchronized engine with fixed bounded pools,
## hardware-clock bar quantization, and mono 3D spatial rig (zero dynamic player leaks).
const AUDIO_ROOT := "res://assets/packs/valley_012/audio/"
const RIVER_ROOT := "res://assets/packs/river_a04/audio/"
const CUSTOM_ROOT := "res://assets/packs/custom_audio/"
const CUSTOM_MANIFEST := "res://assets/packs/custom_audio/manifest.json"
const BAYIN_ROOT := "res://assets/packs/bayin_audio/"
const BAYIN_MANIFEST := "res://assets/packs/bayin_audio/audio_bayin_manifest.json"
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
const SFX_POOL_SIZE := 4
const SPATIAL_POOL_SIZE := 6

var custom_manifest: Dictionary = {}
var bayin_manifest: Dictionary = {}
var current_epoch_slot := "e01_neolithic"
var current_bayin_suite := ""
var stem_players: Dictionary = {}
var crisis_tween: Tween
var deck_tween: Tween
var stem_tween: Tween
var settings_path := "user://valley_mixer.cfg"
var settings := ConfigFile.new()
var last_alert_time: Dictionary = {}
var river_arrangement := "seasonal"

# Fixed pre-allocated player pools (2 Music + 3 Ambience + 4 UI ring + 1 Alert + 6 Spatial3D = 16).
var deck_a: AudioStreamPlayer
var deck_b: AudioStreamPlayer
var active_deck_idx := 0
var amb_deck_a: AudioStreamPlayer
var amb_deck_b: AudioStreamPlayer
var grass: AudioStreamPlayer
var grass_level := 0.0
var sfx_pool: Array[AudioStreamPlayer] = []
var sfx_pool_idx := 0
var pottery_player: AudioStreamPlayer
var pottery_events := {}
var sfx_player: AudioStreamPlayer
var alert_player: AudioStreamPlayer
var spatial_pool: Array[AudioStreamPlayer3D] = []

var current_track := ""
var tracks := {}
var fades := {}
var source_streams := {}
var bayin_streams := {}
var low_pass := AudioEffectLowPassFilter.new()
var distance := 0.0
var listener_alt_ratio := 0.0
var season := 0
var duck: Tween
var duck_db := 0.0

# Hardware-clock bar quantizer state (PLL-smoothed against mix-buffer jitter).
var clock_bpm := 60.0
var clock_bars := 4
var clock_elapsed_sec := 0.0
var clock_song_time := 0.0
var clock_last_bar_index := 0
var clock_drift_sec := 0.0
var pending_bayin_suite := ""
var pending_bayin_weights: Dictionary = {}
var pending_bar_target := -1.0
var bayin_stem_weights: Dictionary = {"ambient": 1.0, "economy": 0.0, "tension": 0.0, "war": 0.0}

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

	# Allocate fixed bounded player pools once (zero runtime node allocations).
	deck_a = _alloc_player("Music", "DeckA")
	deck_b = _alloc_player("Music", "DeckB")
	amb_deck_a = _alloc_player("Ambience", "AmbDeckA")
	amb_deck_b = _alloc_player("Ambience", "AmbDeckB")
	grass = _alloc_player("Ambience", "AmbGrass")
	sfx_pool.clear()
	for i in range(SFX_POOL_SIZE):
		sfx_pool.append(_alloc_player("UI", "UiSfx%d" % i))
	sfx_player = sfx_pool[0]
	pottery_player = sfx_pool[SFX_POOL_SIZE - 1]
	alert_player = _alloc_player("Alerts", "AlertPlayer")
	spatial_pool.clear()
	for i in range(SPATIAL_POOL_SIZE):
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "SpatialMono%d" % i
		p3.bus = "Ambience"
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p3.unit_size = 8.0
		p3.max_distance = 64.0
		add_child(p3)
		spatial_pool.append(p3)

	_load_custom_manifest()
	load_bayin_manifest()

func _process(delta: float) -> void:
	if shutting_down or pending_bayin_suite.is_empty():
		return
	var active := get_active_music_deck()
	if active == null or not active.playing:
		return
	var bar_dur := _bar_duration_sec(clock_bpm)
	var suite_dur := bar_dur * float(clock_bars)
	var hw := get_hardware_song_time(active)
	var st := step_bayin_clock(delta, hw, suite_dur, bar_dur)
	if float(st["elapsed_sec"]) >= pending_bar_target:
		var next_suite := pending_bayin_suite
		var next_weights := pending_bayin_weights.duplicate()
		pending_bayin_suite = ""
		pending_bayin_weights.clear()
		pending_bar_target = -1.0
		set_bayin_suite(next_suite, next_weights, false)

## Release queued streams and kill all active tweens before tearing down the audio device.
var shutting_down := false

func shutdown() -> void:
	if shutting_down:
		return
	shutting_down = true
	pending_bayin_suite = ""
	pending_bayin_weights.clear()
	pending_bar_target = -1.0
	for f in fades.values():
		if f != null and f.is_valid():
			f.kill()
	fades.clear()
	for tw in [duck, crisis_tween, deck_tween, stem_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	duck = null
	crisis_tween = null
	deck_tween = null
	stem_tween = null
	for p in get_children():
		if p is AudioStreamPlayer:
			p.stop()
			p.stream = null
			p.set_meta("track", "")
		elif p is AudioStreamPlayer3D:
			p.stop()
			p.stream = null
			p.set_meta("track", "")
	stem_players.clear()
	tracks.clear()
	source_streams.clear()
	bayin_streams.clear()
	pottery_events.clear()
	last_alert_time.clear()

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

func _alloc_player(bus: String, node_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = node_name
	player.bus = bus
	add_child(player)
	return player

func _pool_for_bus(bus: String) -> Array[AudioStreamPlayer]:
	if bus == "Music":
		return [deck_a, deck_b]
	if bus == "Ambience":
		return [amb_deck_a, amb_deck_b]
	return []

func get_active_music_deck() -> AudioStreamPlayer:
	return deck_a if active_deck_idx == 0 else deck_b

func _inactive_music_deck() -> AudioStreamPlayer:
	return deck_b if active_deck_idx == 0 else deck_a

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
		current_bayin_suite = ""
	elif _crossfade("Music", SEASONS[season]):
		current_track = SEASONS[season]
		current_bayin_suite = ""

var _distance_cutoff_hz := 18000.0
var _altitude_cutoff_hz := 16000.0

func _apply_ambience_lpf() -> void:
	low_pass.cutoff_hz = minf(_distance_cutoff_hz, _altitude_cutoff_hz)

func set_ambience_distance(ratio: float) -> void:
	if shutting_down or not is_finite(ratio):
		return
	distance = clampf(ratio, 0.0, 1.0)
	_distance_cutoff_hz = lerpf(8500.0 if season == 3 else 18000.0, 2200.0, distance)
	_apply_ambience_lpf()
	_apply_gain("Ambience")
	_grass_gain(grass_level)

## Height-driven low-pass filter for the wharf 3D spatial rig (monotonically decreasing).
func set_listener_altitude_ratio(ratio: float) -> float:
	if not is_finite(ratio):
		return low_pass.cutoff_hz
	listener_alt_ratio = clampf(ratio, 0.0, 1.0)
	_altitude_cutoff_hz = lerpf(16000.0, 1400.0, listener_alt_ratio)
	_apply_ambience_lpf()
	return low_pass.cutoff_hz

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
	if amb_name.begins_with("amb_bayin_"):
		play_bayin_ambience(amb_name)
		return
	if amb_name.begins_with("amb_") and tracks.get("Ambience") != amb_name:
		if _crossfade("Ambience", amb_name):
			_fade_grass(amb_name == "amb_wind")

func _stream(path: String) -> AudioStreamOggVorbis:
	if ResourceLoader.exists(path):
		return load(path) as AudioStreamOggVorbis
	# Source-only checkouts may run before the editor's first import.
	if FileAccess.file_exists(path) and (
		path.begins_with(RIVER_ROOT)
		or path.begins_with(BAYIN_ROOT)
		or path.begins_with(AUDIO_ROOT)
		or path.begins_with(KENNEY_ROOT)
	):
		if not source_streams.has(path):
			var loaded := AudioStreamOggVorbis.load_from_file(path)
			if loaded != null:
				loaded.take_over_path(path)
				source_streams[path] = loaded
		return source_streams.get(path)
	return null

func _replace_tween(key: String) -> Tween:
	if fades.has(key):
		var prev = fades[key]
		if prev != null and prev.is_valid():
			prev.kill()
	var fade := create_tween().set_ignore_time_scale(true)
	fades[key] = fade
	return fade

func _crossfade_stream(bus: String, name_id: String, stream: AudioStream, loop_audio: bool = true) -> bool:
	if shutting_down or stream == null:
		return false
	if tracks.get(bus) == name_id:
		return true
	var pool := _pool_for_bus(bus)
	if pool.is_empty():
		return false
	if loop_audio:
		_enable_loop(stream)
	tracks[bus] = name_id
	var incoming: AudioStreamPlayer = null
	var outgoing: Array[AudioStreamPlayer] = []
	for voice in pool:
		if voice.get_meta("track", "") == name_id and voice.stream != null:
			incoming = voice
		elif voice.playing or voice.stream != null:
			outgoing.append(voice)
	if bus == "Music" and deck_tween != null and deck_tween.is_valid():
		deck_tween.kill()
		deck_tween = null
	var fade := _replace_tween(bus)
	if incoming == null:
		for voice in pool:
			if not voice.playing and voice.stream == null:
				incoming = voice
				outgoing.erase(voice)
				break
	if incoming == null:
		# Both pool slots busy during rapid switching: recycle the quieter voice.
		var q_idx := 0 if outgoing[0].volume_linear <= outgoing[1].volume_linear else 1
		incoming = outgoing.pop_at(q_idx)
		fade.tween_property(incoming, "volume_linear", 0.0, 0.055)
		fade.tween_callback(_start_voice.bind(incoming, stream, name_id))
	elif incoming.get_meta("track", "") != name_id or incoming.stream == null:
		_start_voice(incoming, stream, name_id)
	if bus == "Music":
		active_deck_idx = 0 if incoming == deck_a else 1
		current_bayin_suite = ""
	fade.tween_property(incoming, "volume_linear", 1.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for player in outgoing:
		fade.parallel().tween_property(player, "volume_linear", 0.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fade.tween_callback(_retire.bind(bus, outgoing))
	return true

func _crossfade(bus: String, name_id: String) -> bool:
	if shutting_down:
		return false
	if tracks.get(bus) == name_id:
		return true
	var folder := AUDIO_ROOT
	if name_id in ["music_river_reeds", "music_river_paddles"]:
		folder = RIVER_ROOT
	elif name_id.begins_with("amb_bayin_") or name_id.begins_with("mus_"):
		folder = BAYIN_ROOT
	var stream := _stream(folder + name_id + ".ogg")
	if not stream:
		return false
	return _crossfade_stream(bus, name_id, stream, true)

func _enable_loop(stream: AudioStream) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD

func _start_voice(player: AudioStreamPlayer, stream: AudioStream, name_id: String) -> void:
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
		player.set_meta("track", "")

func _next_sfx_player() -> AudioStreamPlayer:
	var p := sfx_pool[sfx_pool_idx]
	# Reserve the last slot exclusively for pottery_player chimes.
	sfx_pool_idx = (sfx_pool_idx + 1) % (SFX_POOL_SIZE - 1)
	sfx_player = p
	return p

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
	if shutting_down or player == null:
		return false
	var folder := AUDIO_ROOT if sound.begins_with("sfx_") else KENNEY_ROOT
	if sound in RIVER_CUES:
		folder = RIVER_ROOT
	elif _bayin_has_asset(sound):
		folder = BAYIN_ROOT
	var stream := _stream(folder + sound + ".ogg")
	if not stream:
		return false
	player.stream = stream
	player.play()
	return true

func play_ui_sfx(sfx_name: String) -> void:
	var sound: String = {"confirmation_002":"sfx_applied", "error_001":"sfx_refused"}.get(sfx_name, sfx_name)
	_play(_next_sfx_player(), sound)

## Endorsement, partial application and expiry do not imply success.
func play_receipt(status: String) -> bool:
	match status.to_upper():
		"QUEUED": return _play(_next_sfx_player(), "sfx_queue")
		"APPLIED", "SHADOWAPPLIED": return _play(_next_sfx_player(), "sfx_applied")
		"REJECTED", "FAILED", "SHADOWFAILED", "EXECUTIONFAILED": return _play(_next_sfx_player(), "sfx_refused")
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

# ---------------------------------------------------------------------------
# Phase 1 《八音》 Dual-Deck AudioStreamSynchronized & Hardware Clock Quantizer
# ---------------------------------------------------------------------------

func load_bayin_manifest() -> bool:
	bayin_manifest = {}
	if not FileAccess.file_exists(BAYIN_MANIFEST):
		return false
	var text := FileAccess.get_file_as_string(BAYIN_MANIFEST)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary and parsed.get("schema", "") == "htm-bayin-audio-manifest-v1":
		bayin_manifest = parsed
		return true
	return false

func _bayin_has_asset(asset_id: String) -> bool:
	var assets = bayin_manifest.get("assets", {})
	return assets is Dictionary and assets.has(asset_id)

func _bayin_stream(asset_id: String) -> AudioStreamOggVorbis:
	if bayin_streams.has(asset_id):
		return bayin_streams[asset_id]
	var assets = bayin_manifest.get("assets", {})
	if not (assets is Dictionary) or not assets.has(asset_id):
		return null
	var fname := str(assets[asset_id].get("file", ""))
	if fname.is_empty() or not _is_safe_audio_filename(fname):
		return null
	var s := _stream(BAYIN_ROOT + fname)
	if s != null:
		bayin_streams[asset_id] = s
	return s

func build_bayin_sync_stream(suite_id: String, initial_weights: Dictionary = {}) -> AudioStreamSynchronized:
	var suites = bayin_manifest.get("suites", {})
	if not (suites is Dictionary) or not suites.has(suite_id):
		return null
	var entry: Dictionary = suites[suite_id]
	var stems: Dictionary = entry.get("stems", {})
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = STEM_KEYS.size()
	for i in range(STEM_KEYS.size()):
		var key: String = STEM_KEYS[i]
		var fname := str(stems.get(key, ""))
		var asset_id := fname.get_basename()
		var s := _bayin_stream(asset_id)
		if s == null:
			return null
		s.loop = true
		sync.set_sync_stream(i, s)
		var w := clampf(float(initial_weights.get(key, 1.0 if key == "ambient" else 0.0)), 0.0, 1.0)
		sync.set_sync_stream_volume(i, linear_to_db(maxf(w, 0.0001)))
	return sync

func _bar_duration_sec(bpm: float) -> float:
	return 4.0 * 60.0 / maxf(bpm, 20.0)

func get_hardware_song_time(player: AudioStreamPlayer) -> float:
	if player == null or not player.playing:
		return 0.0
	var raw := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return maxf(0.0, raw)

func quantize_next_bar_time(song_time: float, bar_duration_sec: float) -> float:
	var bd := maxf(bar_duration_sec, 0.1)
	return ceil(maxf(0.0, song_time) / bd) * bd

func reset_bayin_clock(bpm: float, bars: int) -> void:
	clock_bpm = maxf(bpm, 20.0)
	clock_bars = maxi(bars, 1)
	clock_elapsed_sec = 0.0
	clock_song_time = 0.0
	clock_last_bar_index = 0
	clock_drift_sec = 0.0

## Monotonic PLL-smoothed bar-quantizer clock step. Resistant to +/-15 ms audio mix jitter.
func step_bayin_clock(delta: float, measured_hw_time: float, suite_duration_sec: float, bar_duration_sec: float) -> Dictionary:
	var d := maxf(0.0, delta)
	var s_dur := maxf(suite_duration_sec, 0.1)
	var b_dur := maxf(bar_duration_sec, 0.1)
	clock_elapsed_sec += d
	var predicted_wrap := fposmod(clock_elapsed_sec, s_dur)
	var hw_wrap := fposmod(maxf(0.0, measured_hw_time), s_dur)
	# Signed shortest circular error in [-s_dur/2, +s_dur/2]
	var err := hw_wrap - predicted_wrap
	if err > s_dur * 0.5:
		err -= s_dur
	elif err < -s_dur * 0.5:
		err += s_dur
	# Gentle PLL correction rejects single-frame mix-buffer jitter while eliminating long-term drift.
	clock_elapsed_sec += err * clampf(d * 2.5, 0.0, 0.25)
	clock_drift_sec = absf(err)
	clock_song_time = fposmod(clock_elapsed_sec, s_dur)
	var bar_index := int(floor(clock_elapsed_sec / b_dur))
	var crossed_bar := bar_index > clock_last_bar_index
	if crossed_bar:
		clock_last_bar_index = bar_index
	return {
		"elapsed_sec": clock_elapsed_sec,
		"song_time": clock_song_time,
		"bar_index": bar_index,
		"crossed_bar": crossed_bar,
		"drift_sec": clock_drift_sec,
	}

func queue_bayin_suite(suite_id: String, stem_weights: Dictionary = {}) -> bool:
	if shutting_down:
		return false
	var suites = bayin_manifest.get("suites", {})
	if not (suites is Dictionary) or not suites.has(suite_id):
		return false
	pending_bayin_suite = suite_id
	pending_bayin_weights = stem_weights.duplicate()
	var bar_dur := _bar_duration_sec(clock_bpm)
	pending_bar_target = quantize_next_bar_time(maxf(clock_elapsed_sec, get_hardware_song_time(get_active_music_deck())), bar_dur)
	return true

func set_bayin_suite(suite_id: String, stem_weights: Dictionary = {}, quantized: bool = false) -> bool:
	if shutting_down:
		return false
	if quantized and not current_bayin_suite.is_empty() and current_bayin_suite != suite_id:
		return queue_bayin_suite(suite_id, stem_weights)
	var suites = bayin_manifest.get("suites", {})
	if not (suites is Dictionary) or not suites.has(suite_id):
		return false
	var weights := bayin_stem_weights.duplicate()
	for k in STEM_KEYS:
		if stem_weights.has(k):
			weights[k] = clampf(float(stem_weights[k]), 0.0, 1.0)
	bayin_stem_weights = weights
	if current_bayin_suite == suite_id and get_active_music_deck().stream is AudioStreamSynchronized:
		set_bayin_stem_weights(weights, 0.45)
		return true
	var sync := build_bayin_sync_stream(suite_id, weights)
	if sync == null:
		return false
	var entry: Dictionary = suites[suite_id]
	reset_bayin_clock(float(entry.get("bpm", 60.0)), int(entry.get("bars", 4)))
	current_bayin_suite = suite_id
	current_track = suite_id
	tracks["Music"] = suite_id

	var outgoing := get_active_music_deck()
	var incoming := _inactive_music_deck()
	active_deck_idx = 1 - active_deck_idx
	incoming.stop()
	incoming.stream = sync
	incoming.set_meta("track", suite_id)
	incoming.volume_linear = 0.0
	incoming.play()

	if deck_tween != null and deck_tween.is_valid():
		deck_tween.kill()
	# Cancel any competing legacy Music fade tween.
	if fades.has("Music"):
		var f = fades["Music"]
		if f != null and f.is_valid():
			f.kill()
		fades.erase("Music")
	deck_tween = create_tween().set_ignore_time_scale(true)
	deck_tween.tween_property(incoming, "volume_linear", 1.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if outgoing != null and (outgoing.playing or outgoing.stream != null):
		deck_tween.parallel().tween_property(outgoing, "volume_linear", 0.0, MUSIC_FADE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		deck_tween.tween_callback(_stop_deck.bind(outgoing))
	return true

func _stop_deck(deck: AudioStreamPlayer) -> void:
	if deck != null:
		deck.stop()
		deck.stream = null
		deck.set_meta("track", "")

func set_bayin_stem_weights(weights: Dictionary, fade_sec: float = 1.0) -> void:
	if shutting_down:
		return
	var active := get_active_music_deck()
	if active == null or not (active.stream is AudioStreamSynchronized):
		return
	var sync := active.stream as AudioStreamSynchronized
	var start_w := bayin_stem_weights.duplicate()
	var target_w := bayin_stem_weights.duplicate()
	for k in STEM_KEYS:
		if weights.has(k):
			target_w[k] = clampf(float(weights[k]), 0.0, 1.0)
	bayin_stem_weights = target_w
	if stem_tween != null and stem_tween.is_valid():
		stem_tween.kill()
	if fade_sec <= 0.001:
		_apply_sync_weights(sync, target_w)
		return
	stem_tween = create_tween().set_ignore_time_scale(true)
	stem_tween.tween_method(
		func(t: float) -> void:
			var interp := {}
			for k in STEM_KEYS:
				interp[k] = lerpf(float(start_w.get(k, 0.0)), float(target_w.get(k, 0.0)), t)
			_apply_sync_weights(sync, interp),
		0.0,
		1.0,
		fade_sec
	)

func _apply_sync_weights(sync: AudioStreamSynchronized, weights: Dictionary) -> void:
	for i in range(STEM_KEYS.size()):
		var w := clampf(float(weights.get(STEM_KEYS[i], 0.0)), 0.0, 1.0)
		sync.set_sync_stream_volume(i, linear_to_db(maxf(w, 0.0001)))

func play_bayin_ambience(amb_name: String) -> bool:
	var s := _bayin_stream(amb_name)
	if s == null:
		return false
	if _crossfade_stream("Ambience", amb_name, s, true):
		_fade_grass(false)
		return true
	return false

func play_bayin_sfx(sfx_name: String) -> bool:
	var s := _bayin_stream(sfx_name)
	if s == null or shutting_down:
		return false
	var p := _next_sfx_player()
	p.stream = s
	p.play()
	return true

func _is_ogg_vorbis_mono(stream: AudioStreamOggVorbis) -> bool:
	if stream == null or stream.packet_sequence == null:
		return false
	var packets := stream.packet_sequence.packet_data
	if packets.is_empty():
		return false
	var id_pkt: PackedByteArray = packets[0]
	# Vorbis identification header: [0]=0x01, [1..6]="vorbis", [11]=audio_channels
	if id_pkt.size() >= 12 and id_pkt[0] == 1:
		return int(id_pkt[11]) == 1
	return false

func _is_mono_asset(asset_name: String, stream: AudioStream) -> bool:
	if _bayin_has_asset(asset_name):
		return int(bayin_manifest["assets"][asset_name].get("channels", 2)) == 1
	if stream is AudioStreamWAV:
		return not (stream as AudioStreamWAV).stereo
	if stream is AudioStreamOggVorbis:
		return _is_ogg_vorbis_mono(stream as AudioStreamOggVorbis)
	return stream != null and stream.is_monophonic()

## Strictly mono 3D spatial playback on the bounded 6-voice AudioStreamPlayer3D pool.
func play_spatial_mono(slot_idx: int, asset_name: String, world_pos: Vector3, loop_stream: bool = false) -> bool:
	if shutting_down or slot_idx < 0 or slot_idx >= SPATIAL_POOL_SIZE:
		return false
	var stream: AudioStream = _bayin_stream(asset_name)
	if stream == null:
		return false
	if not _is_mono_asset(asset_name, stream):
		push_warning("Rejected non-mono stream '%s' on spatial_pool slot %d" % [asset_name, slot_idx])
		return false
	var play_stream: AudioStream = stream.duplicate() if stream is AudioStreamOggVorbis else stream
	if loop_stream:
		_enable_loop(play_stream)
	elif play_stream is AudioStreamOggVorbis:
		(play_stream as AudioStreamOggVorbis).loop = false
	var p3 := spatial_pool[slot_idx]
	p3.stop()
	p3.stream = play_stream
	p3.set_meta("track", asset_name)
	p3.global_position = world_pos
	p3.play()
	return true

func stop_spatial_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx >= SPATIAL_POOL_SIZE:
		return
	var p3 := spatial_pool[slot_idx]
	p3.stop()
	p3.stream = null
	p3.set_meta("track", "")

# ---------------------------------------------------------------------------
# Custom Audio Overrides (Leak #1, Bug #3, Bug #4 Fixed)
# ---------------------------------------------------------------------------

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

## Proper RIFF/WAVE header parser (Bug #3 fix: never dumps raw header bytes into PCM data).
func _parse_wav_bytes(raw: PackedByteArray) -> AudioStreamWAV:
	if raw.size() < 44:
		return null
	if raw.slice(0, 4).get_string_from_ascii() != "RIFF" or raw.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var pos := 12
	var audio_format := 0
	var num_channels := 0
	var sample_rate := 0
	var bits_per_sample := 0
	var pcm_data := PackedByteArray()
	while pos + 8 <= raw.size():
		var chunk_id := raw.slice(pos, pos + 4).get_string_from_ascii()
		var chunk_size := raw.decode_u32(pos + 4)
		var data_start := pos + 8
		var data_end := data_start + int(chunk_size)
		if data_end > raw.size():
			break
		if chunk_id == "fmt " and chunk_size >= 16:
			audio_format = raw.decode_u16(data_start)
			num_channels = raw.decode_u16(data_start + 2)
			sample_rate = raw.decode_u32(data_start + 4)
			bits_per_sample = raw.decode_u16(data_start + 14)
		elif chunk_id == "data":
			pcm_data = raw.slice(data_start, data_end)
		pos = data_end + (chunk_size & 1)
	if audio_format != 1 or num_channels < 1 or num_channels > 2 or sample_rate <= 0 or pcm_data.is_empty():
		return null
	var wav := AudioStreamWAV.new()
	if bits_per_sample == 8:
		wav.format = AudioStreamWAV.FORMAT_8_BITS
	elif bits_per_sample == 16:
		wav.format = AudioStreamWAV.FORMAT_16_BITS
	else:
		return null
	wav.stereo = (num_channels == 2)
	wav.mix_rate = sample_rate
	wav.data = pcm_data
	return wav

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
			stream = _parse_wav_bytes(f.get_buffer(f.get_length()))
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
	# Prefer Phase 1 《八音》 suite if available for this epoch slot.
	if set_bayin_suite(epoch_slot, stem_weights, false):
		return true
	# Seamless fallback to built-in valley_012 / river_a04.
	set_season_music(season)
	return false

## Play a named Stage-1 regional/ritual track from custom_audio/manifest.json["stage1_tracks"].
func play_stage1_track(track_id: String) -> bool:
	if shutting_down:
		return false
	var tmap = custom_manifest.get("stage1_tracks", {})
	if tmap is Dictionary and tmap.has(track_id):
		var entry = tmap[track_id]
		if entry is Dictionary:
			var stream := _custom_stream(str(entry.get("file", "")))
			if stream:
				return _play_custom_music_loop(track_id, stream)
	return false

func _try_play_stems(epoch_slot: String, stems: Dictionary, weights: Dictionary) -> bool:
	# Route custom stems through the dual-deck AudioStreamSynchronized (zero extra nodes).
	var loaded_streams: Array[AudioStream] = []
	var loaded_weights: Array[float] = []
	for k in STEM_KEYS:
		var fname := str(stems.get(k, ""))
		var stream := _custom_stream(fname)
		if stream != null:
			_enable_loop(stream)
			loaded_streams.append(stream)
			loaded_weights.append(clampf(float(weights.get(k, 1.0 if k == "ambient" else 0.0)), 0.0, 1.0))
	if loaded_streams.is_empty():
		return false
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = loaded_streams.size()
	for i in range(loaded_streams.size()):
		sync.set_sync_stream(i, loaded_streams[i])
		sync.set_sync_stream_volume(i, linear_to_db(maxf(loaded_weights[i], 0.0001)))
	return _play_custom_music_loop(epoch_slot + ":stems", sync)

## Leak #1 & Bug #4 fix: route custom looping music through dual-deck crossfader with loop=true.
func _play_custom_music_loop(track_id: String, stream: AudioStream) -> bool:
	if shutting_down or stream == null:
		return false
	if _crossfade_stream("Music", track_id, stream, not (stream is AudioStreamSynchronized)):
		current_track = track_id
		current_bayin_suite = ""
		return true
	return false

func play_custom_cue(cue_id: String, fallback_sfx: String = "") -> bool:
	if shutting_down or sfx_player == null:
		return false
	var cues = custom_manifest.get("cues", {})
	if cues is Dictionary and cues.has(cue_id):
		var stream := _custom_stream(str(cues[cue_id]))
		if stream:
			var p := _next_sfx_player()
			p.stream = stream
			p.play()
			return true
	if not fallback_sfx.is_empty():
		return _play(_next_sfx_player(), fallback_sfx)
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
	crisis_tween = null
	_set_duck(0.0)
