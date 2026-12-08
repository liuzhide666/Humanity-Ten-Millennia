extends Control

const AGE_BANDS = preload("res://age_bands.gd")
const NAMES := ["河湾 · S1", "黄土台地 · S2", "沼泽边缘 · S3", "山麓 · S4", "冲积扇 · S5", "高地草原 · S6", "零人口", "开放末槽", "大额清算", "零需求"]
const FIXTURES := ["registry-S1", "registry-S2", "registry-S3", "registry-S4", "registry-S5", "registry-S6", "empty", "open-oldest", "wide-clearing", "zero-orders"]
const MAX_INPUT := (807 + 4 * 1024) * 8

var bridge: Object
var choose: OptionButton
var run: Button
var chart: Control
var demographics: Label
var ledger: Label
var random_result: Label
var status: Label
var result_bytes := PackedByteArray()
var fixture_name := ""
var args := PackedStringArray()

func _ready() -> void:
	args = OS.get_cmdline_user_args()
	_build_controls()
	if ClassDB.class_exists("HtmProbe") and ClassDB.can_instantiate("HtmProbe"):
		bridge = ClassDB.instantiate("HtmProbe")
	elif FileAccess.file_exists("res://ManagedProbe.cs"):
		var managed: Script = load("res://ManagedProbe.cs")
		if managed != null and managed.can_instantiate():
			bridge = managed.new()
			add_child(bridge as Node)
	if bridge == null:
		status.text = "候选桥接加载失败"
		run.disabled = true
		push_error(status.text)
		if args.has("--capture"):
			get_tree().quit(2)
		return
	if args.has("--capture"):
		_capture_session.call_deferred()

func _build_controls() -> void:
	var default_font := SystemFont.new()
	default_font.font_names = ["Noto Sans CJK SC", "Microsoft YaHei UI", "WenQuanYi Zen Hei", "Sans Serif"]
	theme = Theme.new()
	theme.default_font = default_font
	theme.default_font_size = 18
	theme.set_color("font_color", "Label", Color("e5ddc8"))
	for control_type in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color("2c3c31") if state == "normal" else Color("384d3d")
			box.border_color = Color("a58b55") if state == "focus" else Color("5c684b")
			box.set_border_width_all(1)
			box.set_corner_radius_all(5)
			box.content_margin_left = 14
			box.content_margin_right = 14
			theme.set_stylebox(state, control_type, box)
	var background := ColorRect.new()
	background.color = Color("222721")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margins := MarginContainer.new()
	add_child(margins)
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 38)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	margins.add_child(stack)
	var heading := _text("文明种子", 42)
	heading.add_theme_color_override("font_color", Color("ddc593"))
	stack.add_child(heading)
	stack.add_child(_text("原生原型 · 人口队列、粮食整数清算与随机流", 19))
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	stack.add_child(controls)
	choose = OptionButton.new()
	choose.custom_minimum_size = Vector2(215, 46)
	for name in NAMES:
		choose.add_item(name)
	controls.add_child(choose)
	run = Button.new()
	run.text = "运行本样例"
	run.custom_minimum_size = Vector2(168, 46)
	controls.add_child(run)
	run.pressed.connect(_run_selected)
	status = _text("请选择样例并运行。原型按固定输入执行一次计算。", 15)
	status.add_theme_color_override("font_color", Color("b6bd9d"))
	stack.add_child(status)
	var data_row := HBoxContainer.new()
	data_row.add_theme_constant_override("separation", 22)
	stack.add_child(data_row)
	demographics = _metric(data_row, "人口 · 人", "等待计算")
	ledger = _metric(data_row, "本次配额 · 克", "等待计算")
	random_result = _metric(data_row, "泊松抽样 · 次", "等待计算")
	stack.add_child(_text("更新后的年龄分布", 20))
	chart = AGE_BANDS.new()
	chart.custom_minimum_size.y = 175
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(chart)
	stack.add_child(_text("每柱为五年年龄段。末柱包含 99.75 岁及以上的开放槽。", 14))

func _text(value: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _metric(row: HBoxContainer, caption: String, value: String) -> Label:
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cell)
	cell.add_child(_text(caption, 15))
	var label := _text(value, 22)
	cell.add_child(label)
	return label

func _run_selected() -> void:
	result_bytes.clear()
	fixture_name = FIXTURES[choose.selected]
	var file := FileAccess.open("res://fixtures/%s.probe" % fixture_name, FileAccess.READ)
	if file == null or file.get_length() < 807 * 8 or file.get_length() > MAX_INPUT:
		_reject_sample("样例无法读取")
		return
	var input := file.get_buffer(file.get_length())
	var candidate: PackedByteArray = bridge.call("evaluate_probe", input)
	var order_count := input.decode_u64(805 * 8)
	if order_count < 0 or order_count > 1024 or candidate.size() != (417 + order_count) * 8 or candidate.slice(0, 8).get_string_from_ascii() != "HTMRES01":
		_reject_sample("候选计算拒绝了输入")
		return
	result_bytes = candidate
	var pop := 0
	for slot in range(400):
		pop += input.decode_u64((4 + slot) * 8)
	var granted := 0
	for offset in range(417 * 8, result_bytes.size(), 8):
		granted += result_bytes.decode_u64(offset)
	demographics.text = "%s → %s" % [pop, result_bytes.decode_u64(416 * 8)]
	ledger.text = str(granted)
	random_result.text = str(result_bytes.decode_u64(13 * 8))
	status.text = "样例 %s 已计算 · 出生、死亡和清算平局键来自冻结参考" % NAMES[choose.selected]
	chart.call("use_slices", result_bytes)

func _reject_sample(message: String) -> void:
	status.text = message
	for label in [demographics, ledger, random_result]:
		label.text = "—"
	chart.call("clear_slices")

func _arg(option: String) -> String:
	var index := args.find(option)
	return args[index + 1] if index >= 0 and index + 1 < args.size() else ""

func _capture_session() -> void:
	var selection := _arg("--fixture")
	if not selection.is_empty():
		var index := FIXTURES.find(selection)
		if index < 0:
			get_tree().quit(2)
			return
		choose.select(index)
	if DisplayServer.get_name() == "headless":
		run.pressed.emit()
		_finish_capture()
		return
	await RenderingServer.frame_post_draw
	var trace := _arg("--trace")
	if not trace.is_empty():
		var ready := FileAccess.open(trace + ".ready", FileAccess.WRITE)
		if ready == null:
			get_tree().quit(2)
			return
		var center := run.get_global_rect().get_center()
		ready.store_string(JSON.stringify({"elapsed_us": Time.get_ticks_usec(), "window": DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE), "button_x": center.x, "button_y": center.y}))
		ready.close()
	if not args.has("--external-click"):
		run.pressed.emit()
	for attempt in range(300):
		if not result_bytes.is_empty():
			break
		await get_tree().process_frame
	if result_bytes.is_empty():
		get_tree().quit(2)
		return
	await RenderingServer.frame_post_draw
	var image_path := _arg("--evidence-png")
	if not image_path.is_empty() and get_viewport().get_texture().get_image().save_png(image_path) != OK:
		get_tree().quit(2)
		return
	var frames: Array[int] = []
	var previous := Time.get_ticks_usec()
	for i in range(120):
		await RenderingServer.frame_post_draw
		var next := Time.get_ticks_usec()
		frames.append(next - previous)
		previous = next
	if not trace.is_empty():
		var file := FileAccess.open(trace, FileAccess.WRITE)
		if file == null:
			get_tree().quit(2)
			return
		file.store_string(JSON.stringify({"display": DisplayServer.get_name(), "rendering": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "frame_intervals_us": frames, "external_click": args.has("--external-click")}))
	_finish_capture()

func _finish_capture() -> void:
	if result_bytes.is_empty():
		get_tree().quit(2)
		return
	var capture := FileAccess.open(_arg("--capture"), FileAccess.WRITE)
	if capture == null:
		get_tree().quit(2)
		return
	capture.store_buffer(result_bytes)
	capture.close()
	print("N01_RESULT ", fixture_name, " ", result_bytes.size(), " bytes")
	get_tree().quit()
