extends Control

const WORKLOADS := ["bench-02", "bench-03-n1024"]
const QUARTERS := [2000, 400]

var engine: Object
var selected: OptionButton
var run: Button
var inspect: Button
var cancel: Button
var meter: ProgressBar
var status: Label
var details: RichTextLabel
var args := PackedStringArray()
var running := false
var started := 0
var previous_frame := 0
var input_events: Array[int] = []
var frames: Array[int] = []
var callbacks: Array[Vector4i] = []
var frame_times: Array[int] = []
var collect_profile := false
var result := ""

func _ready() -> void:
	args = OS.get_cmdline_user_args()
	_build_ui()
	if not ClassDB.class_exists("HtmScience"):
		status.text = "原生模拟模块未加载"
		run.disabled = true
		if not _arg("--capture").is_empty():
			get_tree().quit(2)
		return
	engine = ClassDB.instantiate("HtmScience")
	if _arg("--case") == "bench-03-n1024":
		selected.select(1)
	if not _arg("--capture").is_empty():
		_begin_test.call_deferred()

func _build_ui() -> void:
	theme = Theme.new()
	var font := SystemFont.new()
	font.font_names = ["Noto Sans CJK SC", "Microsoft YaHei UI", "Sans Serif"]
	theme.default_font = font
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", Color("eae3d5"))
	var bg := ColorRect.new()
	bg.color = Color("202723")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 46)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 17)
	margins.add_child(stack)
	var title := _text("文明种子", 46)
	title.add_theme_color_override("font_color", Color("dcca98"))
	stack.add_child(title)
	stack.add_child(_text("季度模拟 · N01-B 原生候选", 20))
	var menu := HBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	stack.add_child(menu)
	selected = OptionButton.new()
	selected.add_item("六聚落 · 500 年")
	selected.add_item("1,024 聚落 · 合成负载")
	selected.custom_minimum_size = Vector2(250, 48)
	menu.add_child(selected)
	run = _button(menu, "运行模拟", _run)
	inspect = _button(menu, "查看账户", _inspect)
	cancel = _button(menu, "取消运行", _cancel)
	cancel.disabled = true
	meter = ProgressBar.new()
	meter.show_percentage = false
	meter.custom_minimum_size.y = 12
	stack.add_child(meter)
	status = _text("请选择场景。季度计算在后台线程进行。", 18)
	stack.add_child(status)
	details = RichTextLabel.new()
	details.custom_minimum_size.y = 280
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.text = "运行结束后可查看人口、粮食账本与科学状态摘要。"
	stack.add_child(details)

func _text(value: String, size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	return label

func _button(row: HBoxContainer, value: String, member: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(125, 48)
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("334538") if state == "normal" else Color("4c6150")
		box.border_color = Color("6f785d")
		box.set_border_width_all(1)
		box.set_corner_radius_all(4)
		button.add_theme_stylebox_override(state, box)
	row.add_child(button)
	button.pressed.connect(member)
	return button

func _inspect() -> void:
	details.visible = not details.visible
	if running:
		input_events.append(Time.get_ticks_usec())

func _cancel() -> void:
	if running:
		engine.call("cancel")
		cancel.disabled = true
		status.text = "正在等待当前季度结束"

func _run() -> void:
	var key: String = WORKLOADS[selected.selected]
	var bytes := FileAccess.get_file_as_bytes("res://cases/%s.dat" % key)
	if bytes.is_empty() or not engine.call("start", bytes):
		status.text = "工作负载无法启动"
		if not _arg("--capture").is_empty():
			get_tree().quit(2)
		return
	result = ""
	details.visible = true
	details.text = "正在计算本场景。可隐藏或重新查看账户面板。"
	frames.clear()
	callbacks.clear()
	frame_times.clear()
	input_events.clear()
	started = Time.get_ticks_usec()
	previous_frame = started
	meter.max_value = QUARTERS[selected.selected]
	meter.value = 0
	running = true
	run.disabled = true
	selected.disabled = true
	cancel.disabled = false
	var trace := _arg("--trace")
	collect_profile = not trace.is_empty()
	if not trace.is_empty():
		_save_text(trace + ".busy", JSON.stringify({"start_us": started}))

func _process(_dt: float) -> void:
	if not running:
		return
	var begin := Time.get_ticks_usec() if collect_profile else 0
	var ticks: int = engine.call("quarter")
	meter.value = ticks
	status.text = "已完成 %d / %d 季度" % [ticks, int(meter.max_value)]
	var after_controls := Time.get_ticks_usec() if collect_profile else 0
	var response: String = engine.call("poll")
	if collect_profile:
		callbacks.append(Vector4i(begin - started, ticks, after_controls - begin, Time.get_ticks_usec() - after_controls))
	if response.is_empty():
		return
	running = false
	run.disabled = false
	selected.disabled = false
	cancel.disabled = true
	var parsed: Variant = JSON.parse_string(response)
	if typeof(parsed) != TYPE_DICTIONARY or parsed.has("error"):
		status.text = "未完成模拟 · %s" % str(parsed)
		if not _arg("--capture").is_empty():
			get_tree().quit(2)
		return
	result = response
	meter.value = int(parsed.tick)
	status.text = "已核算 %d 季度 · %d 个聚落 · %d 人" % [int(parsed.tick), int(parsed.settlements), int(parsed.population)]
	details.visible = true
	var rows: PackedStringArray = ["人口误差  %d     粮食误差  %d 克" % [int(parsed.ledger.pop_err), int(parsed.ledger.grain_err_g)], ""]
	for region: Dictionary in parsed.regions.slice(0, 6):
		rows.append("%s     %d 人     %d 千克粮食" % [region.name, int(region.population), int(region.grain_g / 1000.0)])
	rows.append("\nH_snapshot  %s" % parsed.hash)
	details.text = "\n".join(rows)
	if not _arg("--capture").is_empty():
		_finish_test.call_deferred()

func _capture_frame() -> void:
	if running:
		var now := Time.get_ticks_usec()
		frames.append(now - previous_frame)
		if collect_profile:
			frame_times.append(now - started)
		previous_frame = now

func _begin_test() -> void:
	if DisplayServer.get_name() == "headless":
		_run()
		return
	RenderingServer.frame_post_draw.connect(_capture_frame)
	await RenderingServer.frame_post_draw
	var trace := _arg("--trace")
	var do_run := run.get_global_rect().get_center()
	var do_inspect := inspect.get_global_rect().get_center()
	_save_text(trace + ".ready", JSON.stringify({"window": DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE), "button_x": do_run.x, "button_y": do_run.y, "inspect_x": do_inspect.x, "inspect_y": do_inspect.y}))
	if not args.has("--external-click"):
		_run()

func _finish_test() -> void:
	var completed := Time.get_ticks_usec()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image_path := _arg("--screenshot")
		if not image_path.is_empty() and get_viewport().get_texture().get_image().save_png(image_path) != OK:
			get_tree().quit(2)
			return
	var trace := _arg("--trace")
	if not trace.is_empty():
		var profile: Array = []
		for sample in callbacks:
			profile.append([sample.x, sample.y, sample.z, sample.w])
		_save_text(trace, JSON.stringify({"started_us": started, "completed_us": completed, "handled_while_busy_us": input_events, "busy_frame_intervals_us": frames, "busy_frame_end_since_start_us": frame_times, "callback_columns": ["offset_us", "tick", "controls_us", "poll_us"], "callbacks": profile, "display": DisplayServer.get_name(), "renderer": RenderingServer.get_video_adapter_name()}))
	var written := _save_text(_arg("--capture"), result)
	get_tree().quit(0 if written else 2)

func _save_text(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return true

func _arg(key: String) -> String:
	var index := args.find(key)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""

func _exit_tree() -> void:
	if running and is_instance_valid(engine):
		engine.call("cancel")
