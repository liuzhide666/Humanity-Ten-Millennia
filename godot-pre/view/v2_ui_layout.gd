class_name V2UILayout
extends RefCounted
## Unified layout contract for 1280x720..2560x1440, 125%/150% DPI, max-3 crisis badges, and focus loop.

const SUPPORTED_RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]
const SUPPORTED_DPI_SCALES := [1.0, 1.25, 1.5]
const MAX_CRISIS_BADGES := 3

static func clamp_crisis_badges(badges: Array) -> Array:
	return badges.slice(0, MAX_CRISIS_BADGES)

static func check_controls_inside_viewport(root: Control, viewport_size: Vector2) -> Array[String]:
	var clipped: Array[String] = []
	var rect := Rect2(Vector2.ZERO, viewport_size)
	for node in root.find_children("*", "Button", true, false):
		var btn := node as Button
		if btn != null and btn.is_visible_in_tree():
			var r := btn.get_global_rect()
			if not rect.encloses(r):
				clipped.append("%s @ %s" % [btn.name, str(r)])
	return clipped
