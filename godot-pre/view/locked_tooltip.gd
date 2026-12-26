extends PanelContainer
## V0.1.2 Track C2: Two-layer lockable tooltip with real top-3 causal ledger attribution.
## Layer 1: Concise metric summary. Layer 2 (locked via Middle-Click or Alt): Top-3 real ledger causes.
## Never fabricates unavailable metrics: absent fields display explicit "UNKNOWN (数据缺失)".

const COL_BG := Color("#302A23F2")
const COL_BORDER := Color("#D9BB79")
const COL_TEXT := Color("#EDE6D6")
const COL_MUTED := Color("#C1C7B8")
const COL_ALERT := Color("#E28B7D")

var is_locked := false
var title_lbl := Label.new()
var summary_lbl := Label.new()
var lock_hint_lbl := Label.new()
var ledger_box := VBoxContainer.new()
var close_btn := Button.new()

func _ready() -> void:
	visible = false
	custom_minimum_size = Vector2(300, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = COL_BG
	style.border_color = COL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	add_child(vbox)

	var top := HBoxContainer.new()
	title_lbl.add_theme_color_override("font_color", COL_BORDER)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title_lbl)

	close_btn.text = "解锁"
	close_btn.visible = false
	close_btn.pressed.connect(unlock_and_hide)
	top.add_child(close_btn)
	vbox.add_child(top)

	summary_lbl.add_theme_color_override("font_color", COL_TEXT)
	summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(summary_lbl)

	lock_hint_lbl.text = "按中键或 Alt 锁定以查看台账明细"
	lock_hint_lbl.add_theme_color_override("font_color", COL_MUTED)
	lock_hint_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(lock_hint_lbl)

	ledger_box.visible = false
	ledger_box.add_theme_constant_override("separation", 3)
	vbox.add_child(ledger_box)

func show_metric(title: String, summary: String, top_causes: Array, screen_pos: Vector2) -> void:
	if is_locked:
		return
	title_lbl.text = title
	summary_lbl.text = summary if not summary.is_empty() else "UNKNOWN (数据缺失)"
	_rebuild_ledger(top_causes)
	reset_size()
	position = screen_pos + Vector2(14, 14)
	visible = true

func toggle_lock() -> void:
	if not visible:
		return
	if is_locked:
		unlock_and_hide()
		return
	is_locked = true
	ledger_box.visible = is_locked
	close_btn.visible = is_locked
	lock_hint_lbl.text = "已锁定 · 按绝对值列出至多三项收支" if is_locked else "按中键或 Alt 锁定以查看台账明细"

func unlock_and_hide() -> void:
	is_locked = false
	ledger_box.visible = false
	close_btn.visible = false
	visible = false

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
		toggle_lock()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ALT:
		toggle_lock()

func _rebuild_ledger(causes: Array) -> void:
	for c in ledger_box.get_children():
		c.queue_free()
	if causes.is_empty():
		var lbl := Label.new()
		lbl.text = "本季尚无完整收支记录"
		lbl.add_theme_color_override("font_color", COL_MUTED)
		lbl.add_theme_font_size_override("font_size", 12)
		ledger_box.add_child(lbl)
		return
	var count := mini(causes.size(), 3)
	for i in range(count):
		var item: Dictionary = causes[i]
		var delta := int(item.get("delta", 0))
		var sign_str := "+" if delta >= 0 else ""
		var row := Label.new()
		row.text = "%d. %s: %s%d (%s)" % [
			i + 1,
			str(item.get("label", "未知因子")),
			sign_str,
			delta,
			str(item.get("evidence_kind", "DIRECT_LEDGER_COMPONENT")),
		]
		row.add_theme_color_override("font_color", COL_ALERT if delta < 0 else COL_TEXT)
		row.add_theme_font_size_override("font_size", 12)
		ledger_box.add_child(row)
