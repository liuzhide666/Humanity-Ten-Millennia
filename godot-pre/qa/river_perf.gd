extends SceneTree
# Replay fixed poses, not elapsed-time motion, so frame costs are comparable.
func _initialize()->void: run.call_deferred()
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1366,768)
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g._enter_granary()
	await process_frame
	var m=g.lab.valley
	var initial=g.lab.state.hash
	var snapshot=g.model.snapshot.duplicate(true)
	m.motion=false
	var levels=OS.get_cmdline_user_args()
	if levels.is_empty():levels=["0"]
	for key in levels:
		if m.has_method("quality"):m.quality(int(key))
		var records:=[]
		for i in range(-12,60):
			m.desired_pan=Vector2(sin(i*.16)*15,cos(i*.16)*10)
			m.desired_zoom=55+21*cos(i*.17)
			if i%5==0 and i>=0:m.set_mode(int(i/5))
			var at:=Time.get_ticks_usec()
			await process_frame
			await RenderingServer.frame_post_draw
			if i>=0:
				records.append([Time.get_ticks_usec()-at,Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		print("BENCH ",JSON.stringify({"profile":key,"hash":g.lab.state.hash,"frames":records,"nodes":get_node_count(),"surface":str(m.view.size),"map":str(m.size),"memory":OS.get_static_memory_usage(),"gpu":RenderingServer.get_video_adapter_name()}))
	g.drain_and_quit(int(g.lab.state.hash!=initial or g.model.snapshot!=snapshot))
