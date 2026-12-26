extends RefCounted

const ROOT := "res://assets/packs/neolithic_v01/"
const IX_BACKGROUND := 0
const IX_PANEL := 1
const IX_RAISED := 2
const IX_TEXT := 3
const IX_MUTED := 4
const IX_RULE := 5
const IX_SELECTED := 6
const IX_ALERT := 7

var high_contrast := false
var fonts := {}
var icons := {}
var new_icons := {}
var packaged_svg := {}

func color(token: int) -> Color:
	var normal := ["141c1d","202b2a","35423c","f5edda","c1c7b8","817053","ebc685","e28b7d"]
	var contrast := ["100f0e","211d19","392f24","fff7e7","e7ddc9","b99767","ffdb93","ffab9b"]
	return Color((contrast if high_contrast else normal)[token])

static var _shared_fallbacks := {}

func font(key: String) -> Font:
	if fonts.has(key):
		return fonts[key]
	var kind := "Serif" if key == "title" else "Sans"
	var path := ROOT + "fonts/HTMValley%s.otf" % kind
	var builtin: SystemFont
	if _shared_fallbacks.has(kind):
		builtin = _shared_fallbacks[kind]
	else:
		builtin = SystemFont.new()
		builtin.font_names = ["Noto %s CJK SC" % kind, "Microsoft YaHei", "SimSun", "Segoe UI", "Noto Sans", "Arial"]
		_shared_fallbacks[kind] = builtin
	var file_font: Font = load(path) if ResourceLoader.exists(path) else builtin
	if key == "numeric":
		if file_font != builtin and file_font.fallbacks.is_empty():
			file_font.fallbacks = [builtin]
		var numbers := FontVariation.new()
		numbers.base_font = file_font
		numbers.opentype_features = {"tnum":1}
		fonts[key] = numbers
	else:
		if file_font != builtin and file_font.fallbacks.is_empty():
			file_font.fallbacks = [builtin]
		fonts[key] = file_font
	return fonts[key]

func icon(name: String) -> Texture2D:
	if icons.has(name):
		return icons[name]
	if new_icons.is_empty():
		new_icons=JSON.parse_string(FileAccess.get_file_as_string("res://assets/packs/river_15/tabler.json"))
	if new_icons.has(name):
		icons[name]=DPITexture.create_from_string(new_icons[name],1.0)
		return icons[name]
	var path := ROOT + "icons/" + name + ".svg"
	var source := FileAccess.get_file_as_string(path)
	if source.is_empty():
		if packaged_svg.is_empty():
			var atlas := FileAccess.get_file_as_string(ROOT + "icons/svg-atlas.json")
			var parsed: Variant = JSON.parse_string(atlas)
			if parsed is Dictionary:
				packaged_svg = parsed
		source = packaged_svg.get(name, "")
	# Godot 4.7 DPITexture re-rasterizes using viewport oversampling.
	var texture := DPITexture.create_from_string(source, 1.0)
	icons[name] = texture
	return texture

func panel(bg: Color, edge: Color, radius: int = 6, inset: int = 0) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.bg_color = bg
	surface.border_color = edge
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(radius)
	if inset>=6:
		surface.shadow_color=Color(0.025,0.019,0.012,0.31)
		surface.shadow_size=3
		surface.shadow_offset=Vector2(0,2)
	for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		surface.set_content_margin(side, inset)
	return surface

func make_theme() -> Theme:
	var look := Theme.new()
	look.default_font = font("body")
	look.default_font_size = 15
	look.set_color("font_color", "Label", color(IX_TEXT))
	for kind: String in ["Button", "CheckButton"]:
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			var fill := color(IX_PANEL)
			if state == "hover" or state == "pressed":
				fill = color(IX_RAISED)
			var edge := color(IX_SELECTED) if state == "pressed" or state == "focus" else color(IX_RULE).darkened(0.26)
			var box := panel(fill, edge, 4, 8)
			if state == "pressed":
				box.bg_color=Color("#59482c") if not high_contrast else color(IX_RAISED)
				box.border_width_bottom=3
			if state == "focus":
				box.draw_center = false
				box.set_border_width_all(2)
			look.set_stylebox(state, kind, box)
		for token: String in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			look.set_color(token, kind, color(IX_TEXT))
		look.set_color("font_disabled_color", kind, color(IX_MUTED).darkened(0.22))
		look.set_color("icon_normal_color", kind, color(IX_SELECTED))
		look.set_color("icon_hover_color", kind, color(IX_TEXT))
		look.set_constant("h_separation", kind, 8)
	look.set_stylebox("panel", "TooltipPanel", panel(color(IX_RAISED), color(IX_RULE), 4, 10))
	look.set_color("font_color", "TooltipLabel", color(IX_TEXT))
	return look
