extends SceneTree
## Render three consecutive real decoder wraps per loop, without seeking or splicing.
## The captures are pre-fader float32 LE stereo. See qa/audio_loop_review.py.
const Director = preload("res://view/audio_director.gd")
const OLD := ["music_morning_mist","music_harvest_work","music_winter_field","amb_wind","amb_river","amb_fields","amb_settlement_murmur","amb_forest_birds","amb_wetland"]
const NEW := ["music_river_reeds","music_river_paddles","amb_highland_grass"]
const OUTPUT := "user://loop_captures"
var failed := false

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	print("Output ", ProjectSettings.globalize_path(OUTPUT), " @ ", AudioServer.get_mix_rate())
	var director = Director.new()
	for key in OLD+NEW:
		var path: String = (Director.AUDIO_ROOT if key in OLD else Director.RIVER_ROOT) + key + ".ogg"
		var source = director._stream(path)
		if not source or not record(source, key):
			print("FAIL ", key)
			failed = true
	director.free()
	quit(int(failed))

func record(source: AudioStreamOggVorbis, key: String) -> bool:
	var hz := int(AudioServer.get_mix_rate())
	if hz != 44100:
		return false
	var n := roundi(hz * source.get_length())
	var pad := roundi(hz * 0.65)
	var pos := 0
	source.loop = true
	var decoder := source.instantiate_playback()
	decoder.start()
	for i in range(1,4):
		var first := n*i - pad
		while pos < first:
			var step := mini(first-pos,65536)
			if decoder.mix_audio(1.0,step).size() != step:
				return false
			pos += step
		if decoder.get_loop_count() != i-1:
			return false
		var frames := decoder.mix_audio(1.0,2*pad)
		if decoder.get_loop_count() != i or frames.size() != 2*pad:
			return false
		var out := FileAccess.open("%s/%s_%d.f32" % [OUTPUT,key,i],FileAccess.WRITE)
		if not out or not out.store_buffer(frames.to_byte_array()):
			return false
		out.close()
		pos += frames.size()
	decoder.stop()
	print("PASS ",key, " 3 wraps, frames per loop=", n)
	return true
