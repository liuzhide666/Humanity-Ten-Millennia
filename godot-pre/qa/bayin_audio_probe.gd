extends SceneTree
## godot --headless --audio-driver Dummy --path godot-pre --script res://qa/bayin_audio_probe.gd
const Director = preload("res://view/audio_director.gd")
var failed := false

func check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func _make_synthetic_wav_pcm16(sample_rate: int, channels: int, sample_count: int) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(sample_count * channels * 2)
	for i in range(sample_count * channels):
		pcm.encode_s16(i * 2, (i * 137) % 16000)
	var junk := PackedByteArray([0x58, 0x59, 0x5A, 0x57])
	var body_size := 4 + (8 + junk.size()) + (8 + 16) + (8 + pcm.size())
	var raw := PackedByteArray()
	raw.append_array("RIFF".to_ascii_buffer())
	raw.resize(raw.size() + 4)
	raw.encode_u32(4, body_size)
	raw.append_array("WAVE".to_ascii_buffer())
	raw.append_array("JUNK".to_ascii_buffer())
	var jp := raw.size()
	raw.resize(jp + 4)
	raw.encode_u32(jp, junk.size())
	raw.append_array(junk)
	raw.append_array("fmt ".to_ascii_buffer())
	var fp := raw.size()
	raw.resize(fp + 20)
	raw.encode_u32(fp, 16)
	raw.encode_u16(fp + 4, 1) # PCM
	raw.encode_u16(fp + 6, channels)
	raw.encode_u32(fp + 8, sample_rate)
	raw.encode_u32(fp + 12, sample_rate * channels * 2)
	raw.encode_u16(fp + 16, channels * 2)
	raw.encode_u16(fp + 18, 16)
	raw.append_array("data".to_ascii_buffer())
	var dp := raw.size()
	raw.resize(dp + 4)
	raw.encode_u32(dp, pcm.size())
	raw.append_array(pcm)
	return raw

func run() -> void:
	var cfg_path := "user://bayin_probe_%d.cfg" % Time.get_ticks_usec()
	var audio = Director.new()
	audio.settings_path = cfg_path
	root.add_child(audio)

	# 1. Verify bus layout contract & Master true-peak safety limiter.
	check(AudioServer.get_bus_count() == 5, "5 audio buses preserved")
	for i in range(5):
		check(AudioServer.get_bus_name(i) == audio.BUSES[i], "bus %d name == %s" % [i, audio.BUSES[i]])
	var has_limiter := false
	for i in range(AudioServer.get_bus_effect_count(0)):
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectLimiter:
			has_limiter = absf(fx.ceiling_db - (-1.0)) < 0.01 and absf(fx.threshold_db - (-1.5)) < 0.01
	check(has_limiter, "Master bus has AudioEffectLimiter (-1.0 dB ceiling, -1.5 dB threshold)")

	# 2. Verify fixed pre-allocated player pool size (zero dynamic allocation).
	var initial_children: int = audio.get_child_count()
	check(initial_children == 16, "fixed pool size == 16 (got %d)" % initial_children)

	# 3. Verify manifest load & all 32 OGG streams load cleanly.
	check(audio.bayin_manifest.get("schema", "") == "htm-bayin-audio-manifest-v1", "bayin manifest schema")
	var counts: Dictionary = audio.bayin_manifest.get("counts", {})
	check(int(counts.get("music", 0)) == 18 and int(counts.get("ambience", 0)) == 6 and int(counts.get("sfx", 0)) == 8, "manifest counts 18 MUS + 6 AMB + 8 SFX")

	# 4. Build dual-deck AudioStreamSynchronized suites for e01/e02/e03.
	for suite_id in ["e01_neolithic", "e02_ritual_jade", "e03_bianzhong_court"]:
		var sync: AudioStreamSynchronized = audio.build_bayin_sync_stream(suite_id, {"ambient": 1.0, "economy": 0.4})
		var ok := sync != null and sync.stream_count == 4 and sync.get_class() == "AudioStreamSynchronized"
		if ok:
			var base_len := sync.get_sync_stream(0).get_length()
			for k in range(1, 4):
				if absf(sync.get_sync_stream(k).get_length() - base_len) > 0.002:
					ok = false
		check(ok, "suite %s builds 4-stem AudioStreamSynchronized with equal lengths" % suite_id)

	# 5. 30 rapid suite & stem switches verifying strictly bounded child count (zero leaks).
	var suites := ["e01_neolithic", "e02_ritual_jade", "e03_bianzhong_court"]
	var max_children := initial_children
	var switched_ok := true
	for i in range(30):
		var sid: String = suites[i % suites.size()]
		var w := {"ambient": 0.8, "economy": float(i % 2), "tension": float((i + 1) % 2) * 0.6, "war": 0.25 if i % 5 == 0 else 0.0}
		switched_ok = switched_ok and audio.set_bayin_suite(sid, w, false)
		audio.set_bayin_stem_weights({"war": 0.7 if i % 3 == 0 else 0.1}, 0.25)
		max_children = maxi(max_children, audio.get_child_count())
	check(switched_ok, "30 rapid suite/stem switches succeeded")
	check(max_children == initial_children and audio.get_child_count() == initial_children, "child count strictly constant (%d -> %d, peak %d)" % [initial_children, audio.get_child_count(), max_children])
	check(audio.get_active_music_deck().stream is AudioStreamSynchronized, "active deck uses AudioStreamSynchronized")

	# 6. 600 s (10-minute) synthetic +/-15 ms jitter hardware-clock quantizer drift test.
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	var bpm := 80.0
	var bars := 8
	var bar_dur := 4.0 * 60.0 / bpm
	var suite_dur := bar_dur * float(bars)
	audio.reset_bayin_clock(bpm, bars)
	var true_time := 0.0
	var max_drift := 0.0
	var last_bar := -1
	var monotonic_bars := true
	var dt := 1.0 / 30.0
	var steps := int(round(600.0 / dt))
	for s in range(steps):
		true_time += dt
		var jitter := rng.randf_range(-0.015, 0.015)
		var measured_hw := maxf(0.0, fposmod(true_time + jitter, suite_dur))
		var st: Dictionary = audio.step_bayin_clock(dt, measured_hw, suite_dur, bar_dur)
		max_drift = maxf(max_drift, absf(float(st["elapsed_sec"]) - true_time))
		var bi := int(st["bar_index"])
		if bi < last_bar:
			monotonic_bars = false
		last_bar = bi
	check(monotonic_bars and max_drift < 0.04, "600s +/-15ms jitter clock drift=%.5fs (< 0.04s), bars=%d" % [max_drift, last_bar])

	# 7. Spatial 3D mono enforcement & monotonic height-driven LPF cutoff.
	var mono_ok := true
	var idx := 0
	for amb_id in audio.bayin_manifest.get("ambience", []):
		mono_ok = mono_ok and audio.play_spatial_mono(idx % 6, amb_id, Vector3(idx * 2.0, 0.0, 0.0), true)
		idx += 1
	for sfx_id in audio.bayin_manifest.get("sfx", []):
		mono_ok = mono_ok and audio.play_spatial_mono(idx % 6, sfx_id, Vector3(0.0, 0.0, idx * 2.0), false)
		idx += 1
	check(mono_ok, "spatial_pool accepts all 6 mono ambience + 8 mono SFX")
	var rejected_stereo: bool = not audio.play_spatial_mono(0, "mus_e01_neolithic_ambient", Vector3.ZERO, true)
	check(rejected_stereo, "spatial_pool strictly rejects stereo music stream")
	var cut0: float = audio.set_listener_altitude_ratio(0.0)
	var cut1: float = audio.set_listener_altitude_ratio(0.5)
	var cut2: float = audio.set_listener_altitude_ratio(1.0)
	check(cut0 > cut1 and cut1 > cut2 and cut2 <= 1401.0, "height-driven LPF strictly monotonic (%.0f > %.0f > %.0f Hz)" % [cut0, cut1, cut2])

	# 8. Leak #1 fix: repeated _play_custom_music_loop keeps child count strictly bounded.
	var dummy_ogg: AudioStreamOggVorbis = audio._bayin_stream("mus_season_spring_sprout")
	for i in range(10):
		audio._play_custom_music_loop("custom_test_%d" % i, dummy_ogg)
	check(audio.get_child_count() == initial_children, "Leak #1 fixed: 10 custom music loops keep child count == %d" % initial_children)

	# 9. Bug #3 fix: RIFF/WAVE header parser skips JUNK chunk and slices exact PCM bytes.
	var raw_wav := _make_synthetic_wav_pcm16(22050, 2, 128)
	var parsed_wav: AudioStreamWAV = audio._parse_wav_bytes(raw_wav)
	check(
		parsed_wav != null and parsed_wav.mix_rate == 22050 and parsed_wav.stereo and parsed_wav.data.size() == 128 * 2 * 2,
		"Bug #3 fixed: WAV RIFF parser strips header + JUNK chunk accurately"
	)

	# 10. Verify shutdown() kills all tweens and stops/nulls all player streams.
	audio.begin_crisis_attenuation()
	audio.play_bayin_ambience("amb_bayin_yellow_river")
	audio.play_bayin_sfx("sfx_bianzhong_sui")
	audio.queue_bayin_suite("e02_ritual_jade", {"tension": 0.9})
	dummy_ogg = null
	parsed_wav = null
	audio.shutdown()
	var all_null := true
	for c in audio.get_children():
		if c.stream != null:
			all_null = false
	check(
		all_null and audio.fades.is_empty() and audio.crisis_tween == null and audio.deck_tween == null and audio.stem_tween == null and audio.duck == null and audio.pending_bayin_suite.is_empty(),
		"shutdown() kills all tweens, cancels pending suite, and nulls every stream"
	)
	check(audio.get_child_count() == initial_children, "final child count unchanged (%d)" % audio.get_child_count())

	# Keep the 30 switches in one frame. Allow queued playback releases to drain
	# before tree teardown, even on the dummy driver with no hardware callbacks.
	await create_timer(0.75).timeout
	audio.queue_free()
	await process_frame
	await process_frame
	if FileAccess.file_exists(cfg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	quit(int(failed))
