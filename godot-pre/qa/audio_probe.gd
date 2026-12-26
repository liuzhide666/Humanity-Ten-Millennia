extends SceneTree
## godot --headless --path godot-pre --script res://qa/audio_probe.gd
const Director = preload("res://view/audio_director.gd")
var failed := false

func check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var audio = Director.new()
	if not audio.has_method("set_muted"):
		audio.free()
		print("FAIL missing independent bus controls")
		quit(1)
		return
	var path := "user://audio_probe_%d.cfg" % Time.get_ticks_usec()
	audio.settings_path = path
	root.add_child(audio)
	for i in range(5):
		var bus = audio.BUSES[i]
		audio.set_volume(bus, 20 + i)
		audio.set_muted(bus, true)
		check(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)), bus + " mute")
		audio.set_muted(bus, i % 2 == 0)
	audio.free()
	for i in range(5):
		AudioServer.set_bus_mute(i, false)
		AudioServer.set_bus_volume_db(i, 0.0)
	audio = Director.new()
	audio.settings_path = path
	root.add_child(audio)
	for i in range(5):
		var bus = audio.BUSES[i]
		check(audio.is_muted(bus) == (i % 2 == 0) and abs(audio.get_volume(bus) - 20 - i) < 0.01, bus + " reload")
		audio.set_muted(bus, false)
	audio.set_volume("Master", 0)
	check(audio.get_volume("Master") == 0 and AudioServer.get_bus_volume_db(0) < -79, "zero volume")
	audio.set_volume("Master", 20)
	audio.set_ambience_distance(1.0)
	audio.set_volume("Ambience", 50)
	check(abs(AudioServer.get_bus_volume_db(2) - linear_to_db(0.5) + 12.0) < 0.01, "distance attenuation")
	audio.play_ui_sfx("click_002")
	check(audio.sfx_player.playing and audio.sfx_player.bus == &"UI", "Kenney UI route")
	audio.play_post_commit_save_chime()
	check(audio.sfx_player.stream.resource_path.ends_with("sfx_decree_seal.ogg"), "save chime asset")
	audio.set_season_music(0)
	audio.play_biome_ambience("amb_fields")
	await create_timer(0.15).timeout
	audio.set_season_music(2)
	audio.play_biome_ambience("amb_wind")
	await create_timer(0.15).timeout
	audio.set_season_music(3)
	audio.play_biome_ambience("amb_fields")
	check(audio.low_pass.cutoff_hz <= 2201, "ambience low pass")
	paused = true
	check(audio.play_alert_deduped("a") and not audio.play_alert_deduped("a") and audio.play_alert_deduped("b"), "event throttle")
	await create_timer(0.3).timeout
	check(AudioServer.get_bus_volume_db(1) < linear_to_db(0.21) - 2.0, "duck")
	await create_timer(2.0).timeout
	var count := 0
	for player in audio.get_children():
		if player.bus == &"Music" or player.bus == &"Ambience":
			if player.playing:
				count += 1
				check(player.stream.loop and player.stream.resource_path.get_file() in ["music_winter_field.ogg", "amb_fields.ogg"], "interrupted loop " + player.stream.resource_path)
	paused = false
	check(count == 2, "only active tracks playing")
	check(abs(AudioServer.get_bus_volume_db(1) - linear_to_db(0.21)) < 0.01, "duck released")
	await create_timer(1.85).timeout
	check(audio.alert_player.bus == &"Alerts", "Alerts route")
	check(audio.play_alert_deduped("a"), "4s cooldown expires")
	audio.free()
	await create_timer(0.5).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(int(failed))
