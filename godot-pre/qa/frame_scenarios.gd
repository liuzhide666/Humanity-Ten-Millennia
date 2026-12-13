extends SceneTree
const Scene = preload("res://preview.tscn")
var demo
var audit := {}
var samples := {}
var last := 0
var frame_ms: Array[float] = []
var deadline := 0

func _initialize() -> void:
	run.call_deferred()

func record_draw() -> void:
	var now := Time.get_ticks_usec()
	if last > 0:
		frame_ms.append((now - last) / 1000.0)
	last = now

func run() -> void:
	var args := OS.get_cmdline_user_args()
	root.size = Vector2i(int(args[1]), int(args[2]))
	root.content_scale_factor = float(args[3])
	deadline = Time.get_ticks_msec() + 160000
	demo = Scene.instantiate()
	root.add_child(demo)
	for i in range(12):
		await process_frame
	if demo.model.version != 0:
		quit(2)
		return
	demo._switch_motion()
	for section in ["stationary","camera","quarter","fast","mode","panels","save"]:
		while demo.model.requested_through != demo.model.quarters.size():
			if Time.get_ticks_msec() > deadline:
				quit(3)
				return
			await process_frame
		var begin: int = demo.model.version
		frame_ms.clear()
		last = 0
		var draws := []
		var process_us := []
		var input_us := []
		RenderingServer.frame_post_draw.connect(record_draw)
		for i: int in range(33):
			var start := Time.get_ticks_usec()
			match section:
				"camera":
					demo.map_view.desired_pan = Vector2(6*sin(i*0.2),cos(i*0.2)*4)
					demo.map_view.desired_zoom = 65.0+5*sin(i*0.2)
				"quarter":
					if i%4 == 0 and demo.model.version == demo.model.requested_through:
						demo.model.advance(1)
				"fast":
					if i==0:
						demo.model.advance(1000)
				"mode":
					demo.map_view.mode_buttons[i%5].pressed.emit()
				"save":
					if i%8 == 0 and not demo.drawer.busy:
						if demo.drawer.visible:
							demo.drawer.dismiss()
						else:
							demo.drawer.display_slots()
				"panels":
					demo._select(str(101+(i%6)))
					demo._history()
			input_us.append(Time.get_ticks_usec()-start)
			await RenderingServer.frame_post_draw
			process_us.append(Performance.get_monitor(Performance.TIME_PROCESS)*1e6)
			draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		RenderingServer.frame_post_draw.disconnect(record_draw)
		samples[section] = {"intervals":frame_ms.duplicate(),"draws":draws,"process_us":process_us,"handler_us":input_us,
			"start":begin,"end":demo.model.version,"received":demo.model.quarters.size()}
	if demo.model.requested_through<2000:
		demo.model.advance(2000-demo.model.version)
	while demo.model.version != 2000 or demo.model.quarters.size() != 2000:
		if Time.get_ticks_msec() > deadline:
			quit(4)
			return
		await process_frame
	demo.model.audit_ready.connect(func(value: Dictionary): audit.merge(value,true))
	demo.model.request_audit()
	while audit.is_empty():
		if Time.get_ticks_msec() > deadline:
			quit(5)
			return
		await process_frame
	var f := FileAccess.open(args[0],FileAccess.WRITE)
	f.store_string(JSON.stringify({"samples":samples,"audit":audit,"texture_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"adapter":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),"root":str(root.size),"scale":root.content_scale_factor}, "  "))
	f.close()
	quit(0 if audit.hashes.H_snapshot=="862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb" else 6)
