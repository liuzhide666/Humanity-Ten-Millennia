extends PanelContainer
## V0.1.2 Track C2: Collapsible severity-sorted Outliner panel.
## Displays settlements, active situations, and automation guardrail alerts in strict severity order.

signal focus_settlement(settlement_id: String)

const COL_BG := Color("#1E1B18E8")
const COL_SURFACE := Color("#302A23")
const COL_TEXT := Color("#EDE6D6")
const COL_ACCENT := Color("#D9BB79")
const COL_WATER := Color("#638F9F")
const COL_OK := Color("#69866A")
const COL_ALERT := Color("#E28B7D")

var collapsed := false
var toggle_btn := Button.new()
var body_box := VBoxContainer.new()
var alert_list := VBoxContainer.new()
var settlement_list := VBoxContainer.new()

func _ready() -> void:
	custom_minimum_size = Vector2(268, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = COL_BG
	style.border_color = COL_ACCENT.darkened(0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "六邦关注列表"
	title.add_theme_color_override("font_color", COL_ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	toggle_btn.text = "收起"
	toggle_btn.pressed.connect(_on_toggle)
	header.add_child(toggle_btn)
	root.add_child(header)

	body_box.add_theme_constant_override("separation", 6)
	root.add_child(body_box)

	var alert_hdr := Label.new()
	alert_hdr.text = "优先预警（按严重度排序）"
	alert_hdr.add_theme_color_override("font_color", COL_ALERT)
	alert_hdr.add_theme_font_size_override("font_size", 13)
	body_box.add_child(alert_hdr)
	body_box.add_child(alert_list)

	var set_hdr := Label.new()
	set_hdr.text = "影子政体（★ 为执政邦）"
	set_hdr.add_theme_color_override("font_color", COL_WATER)
	set_hdr.add_theme_font_size_override("font_size", 13)
	body_box.add_child(set_hdr)
	body_box.add_child(settlement_list)

func _on_toggle() -> void:
	collapsed = not collapsed
	body_box.visible = not collapsed
	toggle_btn.text = "展开" if collapsed else "收起"

func update_outliner(alerts: Array, settlements: Array) -> void:
	for child in alert_list.get_children():
		child.queue_free()
	for child in settlement_list.get_children():
		child.queue_free()

	# Sort alerts descending by severity_rank (3=Critical, 2=Warning, 1=Info)
	var sorted_alerts := alerts.duplicate()
	sorted_alerts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("severity_rank", 1)) > int(b.get("severity_rank", 1))
	)
	if sorted_alerts.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "当前无紧急预警"
		empty_lbl.add_theme_color_override("font_color", COL_OK)
		empty_lbl.add_theme_font_size_override("font_size", 13)
		alert_list.add_child(empty_lbl)
	else:
		for item: Dictionary in sorted_alerts:
			var row := Label.new()
			var sev := int(item.get("severity_rank", 1))
			var prefix := "[危急] " if sev >= 3 else ("[警示] " if sev == 2 else "[提示] ")
			row.text = prefix + str(item.get("title", "未命名事件"))
			row.add_theme_color_override("font_color", COL_ALERT if sev >= 3 else (COL_ACCENT if sev == 2 else COL_TEXT))
			row.add_theme_font_size_override("font_size", 13)
			row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			alert_list.add_child(row)

	for s: Dictionary in settlements:
		var sid := str(s.get("id", ""))
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%s · 人口 %s · 储粮 %s" % [
			str(s.get("name", sid)),
			str(s.get("population", "未知")),
			str(s.get("grain_label", "UNKNOWN")),
		]
		btn.pressed.connect(func() -> void: focus_settlement.emit(sid))
		settlement_list.add_child(btn)
