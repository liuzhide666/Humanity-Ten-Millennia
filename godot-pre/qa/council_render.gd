extends SceneTree
## Live video adapter, viewport and input checks. Do not run in headless mode.
var failures := []
func _initialize():
	probe.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		failures.append(label)
		print("FAIL ",label)

func key(code: Key):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	Input.parse_input_event(event)
	await process_frame
	event=event.duplicate()
	event.pressed=false
	Input.parse_input_event(event)
	await process_frame

func click(ctrl:Control):
	for press in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=ctrl.get_global_rect().get_center()
		event.global_position=event.position
		event.pressed=press
		root.push_input(event,true)
		await process_frame

func save(folder:String,label:String):
	await RenderingServer.frame_post_draw
	var im = root.get_texture().get_image()
	check(im.get_size()==root.size,"frame size "+label)
	check(im.save_png(folder.path_join(label+".png"))==OK,"capture "+label)

func probe():
	var folder:=OS.get_environment("HTM_EVIDENCE")
	if folder.is_empty() or DisplayServer.get_name()=="headless":
		quit(13)
		return
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await key(KEY_G)
	var lab=game.lab
	if not lab.visible or lab.state.is_empty():
		print("FAIL keyboard did not open council ",lab.status.text)
		quit(14)
		return
	lab.act("reserve",4100)
	lab.act("link",2)
	lab.advance(12)
	lab.focus_polity("2")
	lab.log_mode.select(4)
	lab.render_log()
	for viewport in [Vector2i(1366,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size=viewport
		for frame in 4: await process_frame
		var box=root.get_visible_rect().grow(2)
		var frames: Array[float]=[]
		for frame in 10:
			var start=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			frames.append((Time.get_ticks_usec()-start)/1000.0)
		var panels=lab.find_children("*","Button",true,false)
		var action_button:Control
		for node in panels:
			if node.is_visible_in_tree() and not lab.outliner.is_ancestor_of(node):
				check(box.encloses(node.get_global_rect()),"control clipped "+str(viewport)+" "+node.text+" "+str(node.get_global_rect()))
				if node.text=="推进 1 季": action_button=node
		check(box.encloses(lab.history.get_global_rect()),"report clipped "+str(viewport))
		print("VIEW ",JSON.stringify({"requested":str(viewport),"actual":str(root.size),"logical":str(box),"dpi":DisplayServer.screen_get_dpi(),"backend":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"intervals_ms":frames,"history_rect":str(lab.history.get_global_rect()),"controls":panels.size()}))
		await save(folder,"council-%d"%viewport.x)
		var q=lab.state.quarter
		if action_button:
			await click(action_button)
		check(lab.state.quarter==q+1,"pointer advances precisely one quarter "+str(viewport))
		for section in [1,2,3,4,5,6,7,8,9,10,0]:
			var group: int = lab.docket.group_for(section)
			if group != lab.docket.group_for(lab.docket.selected):
				await click(lab.docket.workstations.get_child(group))
			var tab:Control=lab.docket.bar.get_child(section)
			await click(tab)
			for frame in 2: await process_frame
			check(section==lab.docket.selected,"wrong tab at "+str(viewport)+" "+tab.text)
			for node in lab.docket.find_children("*","Control",true,false):
				if node.is_visible_in_tree() and (node is Button or node is SpinBox):
					check(box.encloses(node.get_global_rect()),"docket clipped "+str(viewport)+" "+tab.text+" "+str(node.get_global_rect()))
			check(box.encloses(lab.history.get_global_rect()),"ledger clipped "+str(viewport)+" "+tab.text)
			if viewport.x==1366 and section in [1,2,5,7,9,10]:
				await save(folder,"docket-%d-%02d"%[viewport.x,section])
		lab.focus_polity("2")
		lab.log_mode.select(4)
		lab.render_log()
	root.size=Vector2i(1366,768)
	await key(KEY_ESCAPE)
	check(not lab.visible,"escape closes")
	game.start_world()
	for i in 5:
		game.map_view.mode_buttons[i].pressed.emit()
		check(game.map_view.mode==i,"map mode %d"%i)
	game.map_view.mode_buttons[0].pressed.emit()
	for frame in 8: await process_frame
	await save(folder,"valley-1366")
	var map=game.map_view
	var base=game.model.version
	for id in ["101","103","104","106"]:
		map.reset_camera()
		map.pan=Vector2.ZERO
		map.zoom=69
		map.world.steer(map.pan,map.zoom)
		map._update_labels()
		var hit:=InputEventMouseButton.new()
		hit.position=map.boxes[id].rect.get_center()
		hit.button_index=MOUSE_BUTTON_LEFT
		hit.pressed=true
		hit.double_click=true
		map._gui_input(hit)
		hit.double_click=false
		hit.pressed=false
		map._gui_input(hit)
		check(map.desired_zoom==33.0,"double-click zoom "+id)
		for i in 22:
			if map.zoom<=33.001:break
			await process_frame
		for i in 3: await process_frame
		check(map.world.valley_props.current_tier==2,"micro scene "+id)
		await save(folder,"near-"+id)
	check(base==game.model.version,"view scene checks cannot advance science")
	game.queue_free()
	await create_timer(0.65).timeout
	print("LAYOUT_ERRORS ",failures.size())
	quit(0 if failures.is_empty() else 1)
