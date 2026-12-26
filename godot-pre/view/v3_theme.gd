extends RefCounted
## V3.0 Museum-Grade Historical Theme (Bronze / River-Jade / Warm Parchment / Cinnabar).
## Harmonizes with existing `appearance.gd` palette and bundled CJK Serif/Sans fonts.

const AppearanceScript := preload("res://view/appearance.gd")

const BG_OBSIDIAN := Color("#12191a")
const BG_SLATE := Color("#1b2625")
const CARD_BG := Color("#23302e")
const CARD_ALT := Color("#283734")
const CARD_LOCKED := Color("#1c2423")
const GOLD_EDGE := Color("#9d8354")
const GOLD_BRIGHT := Color("#ebc685")
const GOLD_DIM := Color("#66563c")
const TEXT_PARCHMENT := Color("#f5edda")
const TEXT_SAGE := Color("#c1c7b8")
const TEXT_DIM := Color("#8b9485")
const JADE := Color("#4e9e86")
const JADE_DARK := Color("#264f44")
const CINNABAR := Color("#c24938")
const CINNABAR_SOFT := Color("#e28b7d")
const AMBER := Color("#d9a441")

static func box(bg: Color, edge: Color, radius: int = 6, pad_h: int = 10, pad_v: int = 7, border_w: int = 1, shadow: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	if shadow:
		s.shadow_color = Color(0.02, 0.02, 0.015, 0.42)
		s.shadow_size = 6
		s.shadow_offset = Vector2(0, 3)
	return s

static func badge(bg: Color, edge: Color) -> StyleBoxFlat:
	return box(bg, edge, 4, 6, 2, 1, false)

static func apply_to(control: Control) -> Theme:
	var app := AppearanceScript.new()
	var t := app.make_theme()
	# Root panel frame
	t.set_stylebox("panel", "PanelContainer", box(BG_OBSIDIAN, GOLD_EDGE, 8, 12, 10, 2, true))
	# TabContainer & TabBar styling (antique bronze tabs with warm gold active underline)
	t.set_stylebox("panel", "TabContainer", box(BG_SLATE, GOLD_DIM, 6, 10, 10, 1, false))
	t.set_stylebox("tab_selected", "TabContainer", box(Color("#2f3e3b"), GOLD_BRIGHT, 5, 12, 7, 1, false))
	var sel_tab := t.get_stylebox("tab_selected", "TabContainer") as StyleBoxFlat
	if sel_tab != null:
		sel_tab.border_width_bottom = 3
	t.set_stylebox("tab_unselected", "TabContainer", box(Color("#162020"), GOLD_DIM.darkened(0.2), 5, 11, 6, 1, false))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color("#253331"), GOLD_EDGE, 5, 11, 6, 1, false))
	t.set_color("font_selected_color", "TabContainer", GOLD_BRIGHT)
	t.set_color("font_unselected_color", "TabContainer", TEXT_SAGE)
	t.set_color("font_hovered_color", "TabContainer", TEXT_PARCHMENT)
	# LineEdit search inputs
	t.set_stylebox("normal", "LineEdit", box(Color("#141d1e"), GOLD_DIM, 5, 10, 6, 1, false))
	t.set_stylebox("focus", "LineEdit", box(Color("#182324"), GOLD_BRIGHT, 5, 10, 6, 2, false))
	t.set_color("font_color", "LineEdit", TEXT_PARCHMENT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	# ProgressBar
	t.set_stylebox("background", "ProgressBar", box(Color("#101718"), GOLD_DIM, 4, 0, 0, 1, false))
	t.set_stylebox("fill", "ProgressBar", box(GOLD_BRIGHT.darkened(0.18), GOLD_BRIGHT, 3, 0, 0, 0, false))
	# Buttons refined hover/pressed
	t.set_stylebox("normal", "Button", box(Color("#22302e"), GOLD_DIM, 5, 10, 6, 1, false))
	t.set_stylebox("hover", "Button", box(Color("#30423e"), GOLD_BRIGHT, 5, 10, 6, 1, false))
	var pressed_b := box(Color("#4f3e24"), GOLD_BRIGHT, 5, 10, 6, 1, false)
	pressed_b.border_width_bottom = 3
	t.set_stylebox("pressed", "Button", pressed_b)
	t.set_stylebox("disabled", "Button", box(Color("#192120"), Color("#3e3a32"), 5, 10, 6, 1, false))
	t.set_color("font_color", "Button", TEXT_PARCHMENT)
	t.set_color("font_hover_color", "Button", Color("#fff8e8"))
	t.set_color("font_pressed_color", "Button", GOLD_BRIGHT)
	t.set_color("font_disabled_color", "Button", TEXT_DIM)
	# RichTextLabel / Label colors
	t.set_color("default_color", "RichTextLabel", TEXT_PARCHMENT)
	t.set_color("font_color", "Label", TEXT_PARCHMENT)
	# OptionButton dropdown
	t.set_stylebox("normal", "OptionButton", box(Color("#1d2928"), GOLD_DIM, 5, 10, 6, 1, false))
	t.set_stylebox("hover", "OptionButton", box(Color("#2b3c39"), GOLD_BRIGHT, 5, 10, 6, 1, false))
	control.theme = t
	return t

static var _app: RefCounted

static func _get_app() -> RefCounted:
	if _app == null:
		_app = AppearanceScript.new()
	return _app

static func style_title(lbl: Label, size_px: int = 20) -> void:
	lbl.add_theme_font_override("font", _get_app().font("title"))
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", GOLD_BRIGHT)

static func style_numeric(lbl: Label, size_px: int = 13, col: Color = TEXT_PARCHMENT) -> void:
	lbl.add_theme_font_override("font", _get_app().font("numeric"))
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", col)

static func make_seal_button(text: String, cb: Callable, accent: Color = CINNABAR) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_stylebox_override("normal", box(accent.darkened(0.25), GOLD_BRIGHT.darkened(0.15), 5, 12, 6, 1, false))
	b.add_theme_stylebox_override("hover", box(accent, GOLD_BRIGHT, 5, 12, 6, 1, false))
	b.add_theme_stylebox_override("pressed", box(accent.darkened(0.35), GOLD_BRIGHT, 5, 12, 6, 2, false))
	b.add_theme_color_override("font_color", Color("#fff6e4"))
	b.pressed.connect(cb)
	return b

static func make_pill(text: String, bg: Color, edge: Color, text_col: Color = TEXT_PARCHMENT) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", badge(bg, edge))
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", text_col)
	pc.add_child(lbl)
	return pc
