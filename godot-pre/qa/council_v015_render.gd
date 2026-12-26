extends SceneTree
## Real Compatibility renderer and physical pointer-path dispatch, not device certification.
var bad := 0

func _initialize() -> void:
	render.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok: bad += 1

func click(pos: Vector2) -> void:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = pos
		mouse.global_position = pos
		root.push_input(mouse, true)
		await process_frame

func frames(count: int) -> void:
	for i in count:
		await process_frame
	await RenderingServer.frame_post_draw

func output(prefix: String, where: String) -> void:
	var view := root.get_texture().get_image()
	check(view.save_png(where.path_join(prefix+".png")) == OK, "wrote "+prefix)

func render() -> void:
	var where := OS.get_environment("HTM_EVIDENCE")
	if where.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await frames(3)
	root.size = Vector2i(1366, 768)
	await frames(3)
	var enter := game.find_child("WelcomeGranary", true, false) as Button
	check(enter != null and enter.is_visible_in_tree(), "welcome has a direct rehearsal entry")
	await click(enter.get_global_rect().get_center())
	var lab = game.lab
	if lab.planning: lab.toggle_plans()
	var desk := lab.find_child("GranaryDesk", true, false) as Control
	check(desk.is_visible_in_tree() and lab.state.quarter == 306, "click opens reconstructed Q306, not a placeholder")
	for resolution in [Vector2i(1366, 768),Vector2i(1920, 1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size = resolution
		await frames(4)
		var bounds := root.get_visible_rect().grow(2)
		var visible_controls := 0
		for ctrl: Button in lab.find_children("*", "Button", true, false):
			if ctrl.is_visible_in_tree():
				visible_controls += 1
				check(bounds.encloses(ctrl.get_global_rect()), "usable button %s at %s" % [ctrl.text, resolution])
		check(root.size == resolution and visible_controls > 12, "requested pixels and actual focusable controls at " + str(resolution))
		var scene := lab.find_child("LandmarkViewport", true, false) as SubViewport
		var local := scene.get_texture().get_image()
		check(local != null and local.get_size().x >= 300, "rendered local 3D image "+str(resolution))
		if resolution.x == 1366 or resolution.x == 1920:
			await output("v015-granary-"+str(resolution.x),where)
			check(local.save_png(where.path_join("v015-granary-model-"+str(resolution.x)+".png")) == OK,"wrote native S6 asset image")
	var start: String = lab.state.hash
	var plans := lab.find_child("OpenSeasonBoard",true,false) as Button
	if lab.planning: lab.toggle_plans()
	else: await click(plans.get_global_rect().get_center())
	if lab.planning: lab.open_plan.pressed.emit()
	await frames(3)
	var road := lab.find_child("PlanRoad",true,false) as Button
	await click(road.get_global_rect().get_center())
	check(lab.plans.draft.get("action")=="road" and lab.state.hash==start,"real pointer drafts road without spending")
	for resolution in [Vector2i(1366,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size = resolution
		await frames(4)
		for ctrl: Button in lab.find_children("*","Button",true,false):
			if ctrl.is_visible_in_tree():
				check(root.get_visible_rect().grow(2).encloses(ctrl.get_global_rect()),"plan button %s at %s" % [ctrl.text,resolution])
		check(root.get_visible_rect().grow(2).encloses(lab.plans.get_global_rect()),"entire plan board fits")
		await output("plan-"+str(resolution.x),where)
	if lab.planning: lab.toggle_plans()
	else: await click(plans.get_global_rect().get_center())
	if lab.planning: lab.open_plan.pressed.emit()
	check(lab.plans.draft.is_empty() and lab.state.hash==start,"leave without committing")
	root.size = Vector2i(1366,768)
	await frames(4)
	await click(lab.board.get_global_rect().position + lab.board.coordinate(1))
	await frames(4)
	check(lab.focus_id == 1 and lab.state.hash == start, "map pointer shows S1 without advancing")
	await output("v015-riverside-1366", where)
	var alt_scene := lab.find_child("LandmarkViewport", true, false) as SubViewport
	check(alt_scene.get_texture().get_image().save_png(where.path_join("v015-riverside-model.png")) == OK, "wrote native S1 asset image")
	var choice := desk.find_child("DraftSteady", true, false) as Button
	await click(choice.get_global_rect().get_center())
	check(lab.state.quarter == 306, "pointer selects draft without stepping")
	var confirm := desk.find_child("DraftSubmit", true, false) as Button
	await click(confirm.get_global_rect().get_center())
	check(lab.state.quarter == 307 and game.model.version == 0, "real pointer confirms one isolated quarter")
	await frames(3)
	await output("v015-receipt-1366", where)
	var ab := desk.find_child("ReserveExperimentStart", true, false) as Button
	await click(ab.get_global_rect().get_center())
	var panel := lab.find_child("ReserveExperiment",true,false) as Control
	var run_ab := panel.find_child("ReserveExperimentRun",true,false) as Button
	await click(run_ab.get_global_rect().get_center())
	var expires := Time.get_ticks_msec() + 18000
	while panel.running and Time.get_ticks_msec() < expires:
		await process_frame
	check(not panel.result.is_empty() and lab.state.quarter == 307 and game.model.version == 0,
		"pointer runs a real isolated policy experiment without consuming the active season")
	await frames(3)
	await output("v015-policy-ab-1366",where)
	var return_ab := panel.find_child("ReserveExperimentClose",true,false) as Button
	await click(return_ab.get_global_rect().get_center())
	var mode := lab.find_child("CouncilDetailMode", true, false) as Button
	await click(mode.get_global_rect().get_center())
	await frames(3)
	await output("v015-workstations-1366", where)
	print("ADAPTER ",RenderingServer.get_video_adapter_name()," | ",RenderingServer.get_current_rendering_method(),
		" | ", DisplayServer.screen_get_dpi())
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(bad > 0))

