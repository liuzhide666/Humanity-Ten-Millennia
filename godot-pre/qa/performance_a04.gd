extends SceneTree
# Repeatable live-camera run. Raw wall time, including actual blocking V5 calls.
func _initialize()->void: run.call_deferred()
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4 or DisplayServer.get_name()=="headless": quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(int(args[0]),int(args[1]))
	var warmup:=float(args[2])
	var run_sec:=float(args[3])
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	g._enter_granary()
	var lab=g.lab
	var cam=lab.valley
	var initial:Dictionary=g.model.snapshot.duplicate(true)
	var file:=FileAccess.open(OS.get_environment("HTM_EVIDENCE").path_join("frames.csv"),FileAccess.WRITE)
	file.store_line("elapsed_s,frame_us,mem_bytes,objects,nodes,draws,audio_children,q")
	print("DEVICE ",RenderingServer.get_video_adapter_name()," ",root.size," warmup=",warmup," duration=",run_sec)
	var ticks:=Time.get_ticks_usec()
	var last:=ticks
	var times:Array=[]
	var step:=0
	var mode:=0
	var marker:=0
	while true:
		await process_frame
		var now:=Time.get_ticks_usec()
		var elapsed:float=(now-ticks)*.000001-warmup
		var dt:=now-last
		last=now
		cam.desired_pan=Vector2(21*sin(elapsed*.18),17*cos(elapsed*.17))
		cam.desired_zoom=54+20*sin(elapsed*.24)
		if elapsed<0:continue
		times.append(dt)
		file.store_line("%.6f,%d,%d,%d,%d,%d,%d,%d"%[elapsed,dt,OS.get_static_memory_usage(),Performance.get_monitor(Performance.OBJECT_COUNT),get_node_count(),Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),g.audio.get_child_count(),lab.state.quarter])
		if elapsed>=marker:
			print("SAMPLE ",elapsed," ",lab.state.quarter," ",OS.get_static_memory_usage())
			file.flush()
			marker+=30
		if elapsed>=run_sec:break
		if elapsed>=mode*9:
			cam.set_mode(mode%12)
			mode+=1
		if elapsed>=step*25 and lab.state.quarter<350:
			lab.advance(1)
			step+=1
	times.sort()
	print("RESULT ",JSON.stringify({"frames":times.size(),"p50_ms":times[ceili(times.size()*.5)-1]/1000.0,"p95_ms":times[ceili(times.size()*.95)-1]/1000.0,"worst_10_us":times.slice(-10),"main_unchanged":initial==g.model.snapshot,"final_q":lab.state.quarter,"final_hash":lab.state.hash}))
	file.close()
	g.drain_and_quit(int(initial!=g.model.snapshot))
