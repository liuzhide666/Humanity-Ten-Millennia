extends SceneTree
## Run with godot --headless --path godot-pre --script res://qa/music_a04.gd
const Director = preload("res://view/audio_director.gd")
var failed := false
var a
var path := "user://river_audio_%d.cfg" % Time.get_ticks_usec()

func test(value: bool, label: String) -> void:
	print("PASS " if value else "FAIL ", label)
	failed = failed or not value

func _initialize() -> void:
	run.call_deferred()

func launch() -> void:
	a = Director.new()
	a.settings_path = path
	root.add_child(a)

func players(bus: String) -> Array:
	return a.get_children().filter(func(p): return p.bus == bus and p.playing)

func run() -> void:
	launch()
	a.set_season_music(0)
	test(a.current_track == "music_river_reeds", "spring river variation")
	a.set_season_music(1)
	test(a.current_track == "music_river_paddles", "summer river variation")
	if not a.has_method("set_river_arrangement"):
		test(false, "switchable river arrangement")
		a.free()
		quit(1)
		return
	test(a.set_river_arrangement("original") and a.current_track == "music_morning_mist", "original available")
	test(not a.set_river_arrangement("typo") and a.current_track == "music_morning_mist", "unknown selection ignored")
	a.free()
	launch()
	a.set_season_music(0)
	test(a.current_track == "music_morning_mist", "arrangement reload")
	a.set_river_arrangement("seasonal")
	a.play_biome_ambience("amb_river")
	await create_timer(0.43).timeout
	paused = true
	var max_music := 0
	var max_ambience := 0
	for i in range(20):
		a.set_season_music(i)
		a.play_biome_ambience(["amb_river", "amb_fields", "amb_forest_birds", "amb_wind"][i % 4])
		await create_timer(0.07).timeout
		max_music = maxi(max_music, players("Music").size())
		max_ambience = maxi(max_ambience, players("Ambience").size())
	test(max_music <= 2 and max_ambience <= 3, "20 rapid changes while paused, peak music=%d ambience=%d" % [max_music,max_ambience])
	await create_timer(2.3).timeout
	test(players("Music").size()==1 and a.current_track=="music_winter_field" and players("Music")[0].stream.resource_path.ends_with("music_winter_field.ogg"), "winter alone")
	test(players("Ambience").size()==2 and a.grass.playing and a.fades.is_empty(), "highland wind and grass, no stale tween")
	var near: float = a.grass.volume_linear
	a.set_ambience_distance(0.5)
	var middle: float = a.grass.volume_linear
	a.set_ambience_distance(1.0)
	test(near > middle and middle > a.grass.volume_linear and near > 0.9, "grass decays independently with distance")
	a.play_biome_ambience("amb_fields")
	await create_timer(2.15).timeout
	test(players("Ambience").size()==1 and not a.grass.playing and a.grass.stream==null, "leave highlands, grass released")
	paused = false
	var sounds := []
	for status in ["QUEUED","APPLIED","REJECTED"]:
		test(a.play_receipt(status), status)
		sounds.append(a.sfx_player.stream)
	test(sounds[0] != sounds[1] and sounds[0] != sounds[2] and sounds[1] != sounds[2], "distinct feedback")
	test(a.play_receipt("Failed") and a.sfx_player.stream == sounds[2], "failed is not successful")
	test(not a.play_receipt("Approved") and not a.play_receipt("PARTIALLY_APPLIED"), "no premature success")
	test(a.play_pottery_completed("case1.q309") and not a.play_pottery_completed("case1.q309") and not a.play_pottery_completed(""), "one pottery hit per event")
	a.set_muted("Master",true)
	a.play_alert_deduped("silent")
	await create_timer(0.2).timeout
	test(a.duck_db==0.0, "muted alerts do not duck music")
	a.shutdown()
	a.set_season_music(2)
	a.play_biome_ambience("amb_wind")
	test(a.fades.is_empty() and a.get_children().all(func(p):return p.stream==null), "shutdown releases all streams")
	a.free()
	await create_timer(0.4).timeout
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(int(failed))
