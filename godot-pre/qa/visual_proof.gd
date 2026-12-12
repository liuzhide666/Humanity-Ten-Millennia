extends SceneTree

const Preview := preload("res://preview.tscn")
const Geometry := preload("res://view/algorithms.gd")
var demo
var proof: Dictionary = {}
var frames: Array[float] = []
var last_frame := 0
var audit: Dictionary = {}
var deadline := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func wait_for(condition: Callable, label: String) -> bool:
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await process_frame
	failures.append(label)
	return false

func _check(value: bool, label: String) -> void:
	if not value:
		failures.append(label)

func _arg(name: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var index := args.find(name)
	return args[index+1] if index>=0 and index+1<args.size() else fallback

func _setup_window() -> void:
	var width := int(_arg("--width","1920"))
	var height := int(_arg("--height","1080"))
	var dpi := float(_arg("--dpi","1"))
	root.size = Vector2i(width,height)
	root.content_scale_size = Vector2i(width,height)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_factor = dpi
	proof["requested"] = {"width":width,"height":height,"scale_factor":dpi}

func _click(control: Control) -> bool:
	if not control.is_visible_in_tree() or bool(control.get("disabled")):
		return false
	var at := root.get_stretch_transform() * control.get_global_rect().get_center()
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = true
	Input.parse_input_event(event)
	var release := event.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame
	return true

func _frame_drawn() -> void:
	var now := Time.get_ticks_usec()
	if last_frame > 0:
		frames.append((now-last_frame)/1000.0)
	last_frame = now

func _capture(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(path)==OK,"native front buffer screenshot")
	proof["screenshot_size"]=[image.get_width(),image.get_height()]

func _profile_idle() -> void:
	for _frame: int in range(8):
		await RenderingServer.frame_post_draw
	frames.clear()
	last_frame = 0
	var started := Time.get_ticks_msec()
	RenderingServer.frame_post_draw.connect(_frame_drawn)
	while frames.size()<60 and Time.get_ticks_msec()<started+16000:
		await process_frame
	RenderingServer.frame_post_draw.disconnect(_frame_drawn)
	proof["idle_intervals_ms"] = frames.duplicate()
	proof["idle_draw_calls"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	proof["idle_primitives"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	frames.clear()
	last_frame = 0

func _run() -> void:
	var live := DisplayServer.get_name() != "headless"
	var quiet := _arg("--scenario","interactive") == "quiet"
	var baseline := _arg("--scenario","interactive") == "baseline"
	proof["scenario"] = _arg("--scenario","interactive")
	_setup_window()
	deadline = Time.get_ticks_msec()+110000
	demo = Preview.instantiate()
	root.add_child(demo)
	if not await wait_for(func() -> bool: return demo.model != null and demo.model.version == 0,
		"native initial snapshot unavailable"):
		_finish()
		return
	await process_frame
	await process_frame
	_check(demo.model.snapshot.protocol == "RENDER-SNAPSHOT-V2", "protocol identity")
	_check(demo.model.snapshot.population == "1200", "initial population")
	_check(demo.model.snapshot.settlements.size()==6, "six settlement identities")
	var sites: Dictionary = {}
	for item: Dictionary in demo.model.snapshot.settlements:
		sites[item.id] = true
		_check(item.age_quarters.size()==400 and item.last==null,"400 slots and no fabricated flows")
	for data: Dictionary in demo.fixed_map.sites:
		_check(sites.has(data.id), "static id agrees with science")
	_check(Geometry.plots(0, []).is_empty(), "zero residents generate zero dwellings")
	var chosen: Array[Vector2] = Geometry.plots(1300, [Vector2(2.5,0.0)])
	_check(chosen.size()>=12,"bounded golden-angle layout")
	for i: int in range(chosen.size()):
		for j: int in range(i+1,chosen.size()):
			_check(chosen[i].distance_to(chosen[j])>=1.3-0.00001,"collision")
	_check(Geometry.sample_indices([0.,8.,-5.,1.,0.,0.],1,{3:true})==[0,1,2,3,5],"chart extremes and event")
	var labels := Geometry.place_labels([
		{"id":"a","anchor":Vector2(110,80),"size":Vector2(95,43),"priority":80},
		{"id":"b","anchor":Vector2(113,80),"size":Vector2(95,43),"priority":10}],Rect2(0,0,230,160),{})
	_check(labels.has("a") and labels.has("b") and not labels.a.rect.intersects(labels.b.rect),"screen label separation")
	if _arg("--font-probe","yes") == "yes":
		var glyph_font: Font = demo.look.font("body")
		for sample: String in ["文明纪元","黄土台地","谷物储备","迁徙"]:
			for i: int in range(sample.length()):
				_check(glyph_font.has_char(sample.unicode_at(i)), "CJK "+sample)
		var numeric: Font = demo.look.font("numeric")
		var digit_width: float = numeric.get_string_size("0000",HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
		for digit: int in range(1,10):
			_check(is_equal_approx(digit_width,numeric.get_string_size(str(digit).repeat(4),HORIZONTAL_ALIGNMENT_LEFT,-1,18).x),"tabular digits")
		var icon: Texture2D = demo.look.icon("grain")
		_check(icon is DPITexture and icon.get_width()==24 and icon.get_height()==24,"Godot DPITexture source")
		proof["font_digit_width"] = digit_width
		proof["icon_native_type"] = icon.get_class()
	proof["modes"] = []
	if not quiet:
		var untouched: Dictionary = demo.model.snapshot.duplicate(true)
		for mode: int in range(5):
			if live:
				await _click(demo.map_view.mode_buttons[mode])
				_check(demo.map_view.mode == mode,"pointer activates map layer %d" % mode)
			else:
				demo.map_view.mode_buttons[mode].pressed.emit()
			_check(demo.map_view.mode==mode,"map mode command")
			proof.modes.append(demo.map_view.legend.text)
		_check(untouched==demo.model.snapshot,"map controls leave world byte view unchanged")
		demo.map_view.mode_buttons[0].pressed.emit()
		if live:
			_check(demo.map_view.boxes.has("102"),"test settlement has a visible label")
		if live and demo.map_view.boxes.has("102"):
			var box: Rect2 = demo.map_view.boxes["102"].rect
			var point: Vector2 = root.get_stretch_transform() * (demo.map_view.global_position+box.get_center())
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.global_position = point
			event.pressed = true
			Input.parse_input_event(event)
			var release := event.duplicate()
			release.pressed = false
			Input.parse_input_event(release)
			await process_frame
			_check(demo.selected=="102","map pointer selects real registry site")
		demo._select("101")
		demo.map_view.change_zoom(-6.0)
		demo.map_view.reset_camera()
		demo._switch_contrast()
		demo._switch_contrast()
		demo._switch_audio()
		demo._switch_audio()
		demo._switch_motion()
		demo._tab(1)
		demo._history()
		demo._history()
		demo._tab(0)
		_check(untouched==demo.model.snapshot,"local settings and panels preserve the science view")
	var click_ms := 0.0
	if not baseline:
		if live:
			var pressed := []
			demo.button_reserve.pressed.connect(func(): pressed.append(Time.get_ticks_usec()),CONNECT_ONE_SHOT)
			var begin := Time.get_ticks_usec()
			await _click(demo.button_reserve)
			_check(not pressed.is_empty(),"native button pointer routing")
			if not pressed.is_empty():
				click_ms = (int(pressed[0])-begin)/1000.0
		else:
			demo.button_reserve.pressed.emit()
		if not await wait_for(func() -> bool: return demo.model.events.size()==1,"reserve command admitted"):
			_finish()
			return
		_check(str(demo.model.events[0].receipt.status)=="QUEUED","queued receipt")
	if live:
		await _profile_idle()
		RenderingServer.frame_post_draw.connect(_frame_drawn)
	for _i: int in range(3):
		if live:
			await _click(demo.button_step)
		else:
			demo.button_step.pressed.emit()
		var expected := _i+1
		if not await wait_for(func() -> bool: return demo.model.version==expected and demo.model.quarters.size()==expected,
			"quarter %d and reliable receipt" % expected):
			_finish()
			return
	_check(demo.model.snapshot.public_reserve == baseline,"policy applied to authoritative view")
	_check(demo.model.snapshot.settlements[0].last.kcal_per_person_day!=null,"nutrition values after commit")
	demo._tab(0)
	if live:
		var till := Time.get_ticks_msec()+15000
		while frames.size()<60 and Time.get_ticks_msec()<till:
			await process_frame
		proof["interaction_intervals_ms"] = frames.duplicate()
		RenderingServer.frame_post_draw.disconnect(_frame_drawn)
	var screenshot := _arg("--png","")
	if live and not screenshot.is_empty():
		await _capture(screenshot)
	var all_modes := _arg("--mode-captures","")
	if live and not all_modes.is_empty():
		for mode: int in range(1,5):
			await _click(demo.map_view.mode_buttons[mode])
			_check(demo.map_view.mode==mode,"additional mode screen %d" % mode)
			demo._tab([0,1,0,2,3][mode])
			await _capture(all_modes.path_join("mode-%d.png" % mode))
	_check(demo.model.requested_through==3,"three quarters committed")
	var end := int(_arg("--end","12"))
	if end>3:
		_check(demo.model.advance(end-3),"advance another window")
		if not await wait_for(func() -> bool: return demo.model.version==end and demo.model.quarters.size()==end,
			"lossless journal and horizon %d" % end):
			_finish()
			return
	_check(demo.model.snapshot.public_reserve,"reserve policy expires")
	var expected_events := 0 if baseline else 3
	_check(demo.model.events.size()==expected_events,"queue/applied/expiry retained")
	if not baseline and not demo.model.events.is_empty():
		_check(demo.model.events[-1].receipt.reason_code=="DURATION_ELAPSED","true expiry receipt")
	proof["quarters_received"] = demo.model.quarters.size()
	var journal_folder := ProjectSettings.globalize_path(demo.model.journal_folder)
	var pages := DirAccess.get_files_at(journal_folder)
	var journal_quarters := 0
	var journal_events := 0
	for path: String in pages:
		var page: Variant = JSON.parse_string(FileAccess.get_file_as_string(journal_folder.path_join(path)))
		_check(page is Dictionary and page.reply=="JOURNAL","persisted raw native journal page")
		if page is Dictionary and page.reply=="JOURNAL":
			journal_quarters += page.data.quarters.size()
			journal_events += page.data.events.size()
	_check(journal_quarters==end and journal_events==expected_events,"raw page counts")
	proof["journal_pages"] = pages.size()
	proof["journal_folder"] = journal_folder
	proof["receipts"] = demo.model.events.map(func(event: Dictionary) -> Dictionary: return event.receipt)
	proof["ui_click_ms"] = click_ms
	proof["renderer"] = RenderingServer.get_current_rendering_method()
	proof["display"] = DisplayServer.get_name()
	proof["video_adapter"] = RenderingServer.get_video_adapter_name()
	proof["engine_memory_static_peak"] = Performance.get_monitor(Performance.MEMORY_STATIC_MAX)
	proof["rendered_texture_bytes"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	proof["rendered_video_bytes"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	proof["last_stock"] = demo.model.snapshot.grain_g
	demo.model.audit_ready.connect(func(data: Dictionary): audit = data)
	_check(demo.model.request_audit(),"authoritative audit request")
	await wait_for(func() -> bool: return not audit.is_empty(),"scientific audit ready")
	proof["audit"] = audit
	_check(audit.get("rng_streams")==end*12,"RNG stream count")
	_check(audit.get("tick")==end,"exact scientific version")
	if end==2000 and baseline:
		_check(audit.get("hashes",{}).get("H_snapshot")=="862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb","frozen no-policy world")
	var exported: String = demo.model.export_journal()
	_check(not exported.is_empty() and FileAccess.file_exists(exported), "raw journal file")
	proof["journal_path"] = exported
	_finish()

func _finish() -> void:
	proof["failures"] = failures
	var path := _arg("--proof","")
	if not path.is_empty():
		var file := FileAccess.open(path,FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(proof,"  ")+"\n")
	print(JSON.stringify({"N05_PRE": "PASS" if failures.is_empty() else "FAIL","failures":failures,
		"renderer":proof.get("renderer"),"audit":proof.get("audit")}))
	quit(0 if failures.is_empty() else 2)
