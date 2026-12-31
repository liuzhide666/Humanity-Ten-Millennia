extends PanelContainer
## V4.0 Unified Single-Drawer Bamboo-Slip & Pine-Soot UI Shell.
## High-contrast archival reading surface: #EAE0C8 bamboo slip / #1E1A16 pine-soot ink (WCAG 13.17:1).
## Preserves map-click dominance (>= 65% unobstructed at 1366x768 closed, >= 52% open).

signal closed_requested()
signal action_submitted(item_id: String)

const BAMBOO_BG := Color("#EAE0C8")
const BAMBOO_ALT := Color("#DFD3B6")
const PINE_INK := Color("#1E1A16")
const LACQUER_FRAME := Color("#2B1815")
const CINNABAR_SEAL := Color("#A63429")
const BRONZE_RULE := Color("#786545")

var _title_lbl: Label
var _body_lbl: RichTextLabel
var _ledger_lbl: Label
var _seal_btn: Button
var _current_item_id: String = ""
var _era_style: int = 1

func _ready() -> void:
	custom_minimum_size = Vector2(368, 0)
	_apply_bamboo_style()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	add_child(vbox)

	var header := HBoxContainer.new()
	_title_lbl = Label.new()
	_title_lbl.text = "简牍账簿 · 四时上计"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_color_override("font_color", PINE_INK)
	_title_lbl.add_theme_font_size_override("font_size", 18)
	header.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "收卷"
	close_btn.pressed.connect(func(): closed_requested.emit())
	header.add_child(close_btn)
	vbox.add_child(header)

	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(0, 2)
	rule.color = BRONZE_RULE
	vbox.add_child(rule)

	_ledger_lbl = Label.new()
	_ledger_lbl.text = "期初 0 石 | 实收 0 石 | 仓损 0 石"
	_ledger_lbl.add_theme_color_override("font_color", PINE_INK)
	_ledger_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_ledger_lbl)

	_body_lbl = RichTextLabel.new()
	_body_lbl.bbcode_enabled = false
	_body_lbl.fit_content = true
	_body_lbl.custom_minimum_size = Vector2(340, 140)
	_body_lbl.add_theme_color_override("default_color", PINE_INK)
	vbox.add_child(_body_lbl)

	_seal_btn = Button.new()
	_seal_btn.text = "钤印施行"
	_seal_btn.add_theme_color_override("font_color", Color("#FAF4E6"))
	var seal_sb := StyleBoxFlat.new()
	seal_sb.bg_color = CINNABAR_SEAL
	seal_sb.border_color = BRONZE_RULE
	seal_sb.set_border_width_all(1)
	seal_sb.set_corner_radius_all(3)
	_seal_btn.add_theme_stylebox_override("normal", seal_sb)
	_seal_btn.pressed.connect(func():
		if not _current_item_id.is_empty():
			action_submitted.emit(_current_item_id)
	)
	vbox.add_child(_seal_btn)

func _apply_bamboo_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BAMBOO_BG
	sb.border_color = LACQUER_FRAME
	sb.set_border_width_all(3)
	sb.border_width_left = 6
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 14
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	add_theme_stylebox_override("panel", sb)

func show_entry(item_id: String, title_zh: String, desc_zh: String, ledger_line: String) -> void:
	_current_item_id = item_id
	if _title_lbl != null:
		_title_lbl.text = title_zh
	if _body_lbl != null:
		_body_lbl.text = desc_zh
	if _ledger_lbl != null:
		_ledger_lbl.text = ledger_line
	visible = true

func set_era_frame(era: int) -> void:
	_era_style = clampi(era, 1, 6)
	var border_col: Color = LACQUER_FRAME if _era_style >= 5 else (Color("#54614C") if _era_style == 3 else Color("#6E563B"))
	var sb: StyleBoxFlat = get_theme_stylebox("panel") as StyleBoxFlat
	if sb != null:
		sb.border_color = border_col

static func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)

static func _rel_lum(col: Color) -> float:
	return 0.2126 * _lin(col.r) + 0.7152 * _lin(col.g) + 0.0722 * _lin(col.b)

func contrast_ratio_wcag() -> float:
	var l1: float = _rel_lum(BAMBOO_BG)
	var l2: float = _rel_lum(PINE_INK)
	return (maxf(l1, l2) + 0.05) / (minf(l1, l2) + 0.05)
