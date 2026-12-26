extends SceneTree

var demo
var output:String

func _initialize()->void:
	review.call_deferred()

func snap(id:String)->void:
	for _i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png(output.path_join(id+".png"))!=OK:
		quit(4)

func review()->void:
	output=OS.get_cmdline_user_args()[0]
	root.size=Vector2i(1600,960)
	demo=preload("res://preview.tscn").instantiate()
	root.add_child(demo)
	while demo.model.version<0: await process_frame
	demo._switch_audio()
	demo._select("102")
	demo._advance(4)
	while demo.model.quarters.size()<4: await process_frame
	demo._select("101")
	await snap("valley")
	demo.drawer.display_slots()
	while demo.drawer.busy: await process_frame
	if demo.drawer.data[0]!=null:
		quit(3)
		return
	demo.drawer.save_buttons[0].pressed.emit()
	while demo.drawer.busy: await process_frame
	if demo.drawer.result.kind!="SAVED":
		quit(5)
		return
	demo.drawer.display_slots()
	while demo.drawer.busy: await process_frame
	await snap("saved")
	demo.drawer.dismiss()
	demo._tab(1)
	demo._history()
	await snap("history")
	demo._history()
	demo._tab(3)
	demo.map_view.change_zoom(-20)
	for _i in 12: await process_frame
	await snap("society")
	demo._switch_audio()
	print("RIVER_PRE ",demo.model.version," ",demo.drawer.generation," ",demo.model.quarters.size()," ",demo.cue_player.stream.get_length())
	quit(0)
