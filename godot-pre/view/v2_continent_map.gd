extends Control
## Interactive pan/zoom/clickable 64-node continental map with 10 Paradox/Civ-style lenses,
## territory shading, river/road/trade edges, siege rings, wonders, and capitals.

signal node_selected(settlement_id: int)

const LENSES := [
	"政权疆域", "地形地貌", "中央控制", "粮价/MAPI", "人口分布",
	"外交阵营", "战线/堡垒", "忠诚/动荡", "水利/官道", "奇观/纪元"
]

const BIOME_COLORS := {
	"RiverBend": Color("#4d9170"),
	"AlluvialFan": Color("#7ca869"),
	"LoessTerrace": Color("#c4a86e"),
	"MarshEdge": Color("#557d73"),
	"Foothills": Color("#8b8568"),
	"DenseForest": Color("#2d6643"),
	"HighlandSteppe": Color("#9f9a69"),
	"MountainPass": Color("#767378"),
	"CoastalDelta": Color("#5fa196"),
	"IslandArc": Color("#7aa99e"),
}

var snap: Dictionary = {}
var lens_index := 0
var selected_id := 101
var hovered_id := -1
var zoom := 1.0
var target_zoom := 1.0
var pan := Vector2.ZERO
var pan_velocity := Vector2.ZERO
var dragging := false
var drag_moved := false
var last_mouse := Vector2.ZERO
var backdrop_tex: Texture2D
var pulse_t := 0.0

var node_by_id: Dictionary = {}
var polity_by_id: Dictionary = {}
var contested_ids: Dictionary = {}

func _ready() -> void:
	name = "V2ContinentMap"
	clip_contents = true
	custom_minimum_size = Vector2(560, 380)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var art_path := "res://assets/packs/v2_art/continent_relief.png"
	if ResourceLoader.exists(art_path):
		backdrop_tex = load(art_path) as Texture2D

func set_snapshot(data: Dictionary, cur_selected: int) -> void:
	snap = data
	selected_id = cur_selected
	node_by_id.clear()
	polity_by_id.clear()
	contested_ids.clear()
	for p in snap.get("polities", []):
		polity_by_id[int(p.id)] = p
	for n in snap.get("nodes", []):
		node_by_id[int(n.id)] = n
	for w in snap.get("wars", []):
		var cid := int(w.get("contested_node", 0))
		if cid > 0:
			contested_ids[cid] = w
	queue_redraw()

func set_lens(idx: int) -> void:
	lens_index = clampi(idx, 0, LENSES.size() - 1)
	queue_redraw()

func reset_camera() -> void:
	target_zoom = 1.0
	pan_velocity = Vector2.ZERO
	pan = Vector2.ZERO
	queue_redraw()

func _clamp_pan() -> void:
	var max_x := maxf(240.0, size.x * 0.65 * zoom)
	var max_y := maxf(180.0, size.y * 0.65 * zoom)
	pan.x = clampf(pan.x, -max_x, max_x)
	pan.y = clampf(pan.y, -max_y, max_y)

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	pulse_t += delta
	var dirty := false
	if absf(target_zoom - zoom) > 0.002:
		zoom = lerpf(zoom, target_zoom, minf(1.0, delta * 10.0))
		_clamp_pan()
		dirty = true
	if not dragging and pan_velocity.length() > 1.0:
		pan += pan_velocity * delta
		pan_velocity *= pow(0.06, delta)
		_clamp_pan()
		dirty = true
	# Keep subtle river current & trade caravan animations flowing smoothly.
	if dirty or not contested_ids.is_empty() or not (snap.get("edges", []) as Array).is_empty():
		queue_redraw()

func _world_to_screen(wx: float, wy: float) -> Vector2:
	var c := size * 0.5 + pan
	var scale_base := minf(size.x / 1120.0, size.y / 780.0) * zoom
	return Vector2(c.x + wx * scale_base, c.y - wy * scale_base)

func _pick_node(pos: Vector2) -> int:
	var best_id := -1
	var best_d := 22.0
	for id in node_by_id:
		var n: Dictionary = node_by_id[id]
		var sp := _world_to_screen(float(n.x), float(n.y))
		var d := sp.distance_to(pos)
		if d < best_d:
			best_d = d
			best_id = int(id)
	return best_id

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var old_tz := target_zoom
			target_zoom = clampf(target_zoom * 1.18, 0.65, 3.0)
			var ratio := target_zoom / old_tz
			pan = (pan - (mb.position - size * 0.5)) * ratio + (mb.position - size * 0.5)
			_clamp_pan()
			queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			var old_tz := target_zoom
			target_zoom = clampf(target_zoom / 1.18, 0.65, 3.0)
			var ratio := target_zoom / old_tz
			pan = (pan - (mb.position - size * 0.5)) * ratio + (mb.position - size * 0.5)
			_clamp_pan()
			queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				dragging = true
				drag_moved = false
				pan_velocity = Vector2.ZERO
				last_mouse = mb.position
			else:
				var was_click := dragging and not drag_moved
				dragging = false
				if was_click:
					var hit := _pick_node(mb.position)
					if hit > 0:
						selected_id = hit
						node_selected.emit(hit)
						queue_redraw()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if dragging:
			var delta_p := mm.position - last_mouse
			if delta_p.length() > 2.5:
				drag_moved = true
			pan += delta_p
			pan_velocity = delta_p * 28.0
			_clamp_pan()
			last_mouse = mm.position
			queue_redraw()
		else:
			var h := _pick_node(mm.position)
			if h != hovered_id:
				hovered_id = h
				if h > 0 and node_by_id.has(h):
					var n: Dictionary = node_by_id[h]
					var owner_p: Dictionary = polity_by_id.get(int(n.owner), {})
					tooltip_text = "[%d] %s\n归属：%s\n人口：%d | 驻军：%d\n控制：%.1f%% | 忠诚：%.1f%%\n粮价：%d 钱 | 官仓：%.1f t" % [
						int(n.id), str(n.name), str(owner_p.get("name", "?")),
						int(n.pop), int(n.troops),
						float(n.control_bps) / 100.0, float(n.loyalty_bps) / 100.0,
						int(n.local_grain_price), float(n.grain_g) / 1000000.0]
				else:
					tooltip_text = ""
				queue_redraw()

func _node_color(n: Dictionary) -> Color:
	var owner_id := int(n.owner)
	var p: Dictionary = polity_by_id.get(owner_id, {})
	var owner_col := Color.html(str(p.get("color", "#6e7b85")))
	match lens_index:
		0:
			return owner_col
		1:
			return BIOME_COLORS.get(str(n.biome), Color("#6d8b6f"))
		2:
			var c := clampf(float(n.control_bps) / 10000.0, 0.0, 1.0)
			return Color("#9c3d32").lerp(Color("#3fa36c"), c)
		3:
			var price := clampf((float(n.local_grain_price) - 8.0) / 28.0, 0.0, 1.0)
			return Color("#3a8f6f").lerp(Color("#d9534f"), price)
		4:
			var pop_r := clampf(float(n.pop) / 480.0, 0.0, 1.0)
			return Color("#355070").lerp(Color("#f4d35e"), pop_r)
		5:
			var pid := int(snap.get("player_polity_id", 1))
			if owner_id == pid:
				return Color("#3d9e6b")
			var rel = p.get("rel_to_player", null)
			if rel is Dictionary:
				if rel.get("at_war", false):
					return Color("#cf3434")
				if rel.get("allied", false):
					return Color("#42a5f5")
				var tr := clampf(float(rel.get("trust_bps", 3000)) / 10000.0, 0.0, 1.0)
				return Color("#a65a3c").lerp(Color("#73b879"), tr)
			return owner_col
		6:
			var f := float(n.fort)
			if contested_ids.has(int(n.id)):
				return Color("#e63946")
			return Color("#4d5d6b").lerp(Color("#d8b25c"), clampf(f / 3.0, 0.0, 1.0))
		7:
			var loy := clampf(float(n.loyalty_bps) / 10000.0, 0.0, 1.0)
			return Color("#c92a2a").lerp(Color("#2b8a3e"), loy)
		8:
			if bool(n.canal):
				return Color("#2e9cca")
			return Color("#7f6a53")
		_:
			if bool(n.wonder):
				return Color("#f0c14b")
			return owner_col.lightened(0.15)

func _draw() -> void:
	# Deep ocean / parchment backdrop transformed with camera pan & zoom
	draw_rect(Rect2(Vector2.ZERO, size), Color("#132630"), true)
	if backdrop_tex != null:
		var map_size := size * maxf(1.0, zoom)
		var map_pos := (size - map_size) * 0.5 + pan
		draw_texture_rect(backdrop_tex, Rect2(map_pos, map_size), false, Color(0.85, 0.85, 0.82, 0.90))
	else:
		# Soft cartographic sea grid
		var step := 64.0
		for x in range(0, int(size.x), int(step)):
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.045), 1.0)
		for y in range(0, int(size.y), int(step)):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.045), 1.0)

	# 1. Soft polity territory halos behind nodes (reads as borders immediately!)
	for id in node_by_id:
		var n: Dictionary = node_by_id[id]
		var sp := _world_to_screen(float(n.x), float(n.y))
		var col := _node_color(n)
		draw_circle(sp, 52.0 * zoom, Color(col.r, col.g, col.b, 0.24))
		draw_circle(sp, 34.0 * zoom, Color(col.r, col.g, col.b, 0.16))

	# 2. Topology edges (rivers with flowing shimmer, passes, roads, sea lanes)
	for ei in range((snap.get("edges", []) as Array).size()):
		var edge: Array = snap.get("edges", [])[ei]
		if edge.size() < 3:
			continue
		var a_id := int(edge[0])
		var b_id := int(edge[1])
		if not node_by_id.has(a_id) or not node_by_id.has(b_id):
			continue
		var a := _world_to_screen(float(node_by_id[a_id].x), float(node_by_id[a_id].y))
		var b := _world_to_screen(float(node_by_id[b_id].x), float(node_by_id[b_id].y))
		var kind := str(edge[2])
		var ecol := Color(0.82, 0.78, 0.65, 0.38)
		var width := 1.6
		if kind.contains("River"):
			ecol = Color(0.32, 0.68, 0.92, 0.72)
			width = 2.6
			draw_line(a, b, ecol, width, true)
			var flow_u := fmod(pulse_t * 0.22 + float(ei) * 0.19, 1.0)
			draw_circle(a.lerp(b, flow_u), 2.3, Color(0.76, 0.94, 1.0, 0.62))
			continue
		elif kind.contains("Sea") or kind.contains("Coast"):
			ecol = Color(0.55, 0.85, 0.95, 0.45)
			width = 1.8
		elif kind.contains("Pass") or kind.contains("Mountain"):
			ecol = Color(0.78, 0.56, 0.38, 0.55)
			width = 2.0
		draw_line(a, b, ecol, width, true)

	# 3. Trade routes arc overlay with animated merchant caravan markers
	for ri in range((snap.get("trade_routes", []) as Array).size()):
		var r: Dictionary = snap.get("trade_routes", [])[ri]
		if not bool(r.get("active", false)):
			continue
		var pf: Dictionary = polity_by_id.get(int(r.get("from", 0)), {})
		var pt: Dictionary = polity_by_id.get(int(r.get("to", 0)), {})
		var cf := int(pf.get("capital", 0))
		var ct := int(pt.get("capital", 0))
		if node_by_id.has(cf) and node_by_id.has(ct):
			var p1 := _world_to_screen(float(node_by_id[cf].x), float(node_by_id[cf].y))
			var p2 := _world_to_screen(float(node_by_id[ct].x), float(node_by_id[ct].y))
			draw_dashed_line(p1, p2, Color(0.98, 0.82, 0.36, 0.72), 1.8, 7.0)
			var cu := fmod(pulse_t * 0.18 + float(ri) * 0.31, 1.0)
			var cp := p1.lerp(p2, cu)
			draw_circle(cp, 3.8, Color(0.96, 0.82, 0.38, 0.95))
			draw_circle(cp, 6.2, Color(0.96, 0.82, 0.38, 0.25))

	# 3.5 Gilded double-line cartographic border & antique compass rose
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color("#9d8354"), false, 2.0)
	draw_rect(Rect2(Vector2(7, 7), size - Vector2(14, 14)), Color(0.92, 0.78, 0.52, 0.35), false, 1.0)
	var font := get_theme_default_font()
	var rose_c := Vector2(size.x - 42, 42)
	draw_circle(rose_c, 22.0, Color(0.08, 0.12, 0.12, 0.62))
	draw_arc(rose_c, 22.0, 0.0, TAU, 32, Color("#ebc685"), 1.2)
	draw_line(rose_c + Vector2(0, -18), rose_c + Vector2(0, 18), Color("#ebc685"), 1.4)
	draw_line(rose_c + Vector2(-18, 0), rose_c + Vector2(18, 0), Color("#c1c7b8"), 1.0)
	draw_string(font, rose_c + Vector2(-4, -24), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color("#ebc685"))

	# 4. Settlement nodes, badges, capitals, wonders & siege rings
	for id in node_by_id:
		var n: Dictionary = node_by_id[id]
		var sp := _world_to_screen(float(n.x), float(n.y))
		var col := _node_color(n)
		var p: Dictionary = polity_by_id.get(int(n.owner), {})
		var is_cap := int(p.get("capital", 0)) == int(id)
		var is_sel := int(id) == selected_id
		var is_hov := int(id) == hovered_id
		var r := (10.5 if is_cap else 7.5) * clampf(zoom, 0.85, 1.45)

		# Pulsing crimson siege ring
		if contested_ids.has(int(id)):
			var pulse_r := r + 6.0 + sin(pulse_t * 5.0) * 3.0
			draw_arc(sp, pulse_r, 0.0, TAU, 28, Color("#ff3b30"), 2.8, true)

		# Loyalty warning halo
		if int(n.loyalty_bps) < 5500:
			draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color("#f59f00"), 2.0, true)

		# Main node circle
		draw_circle(sp, r, col)
		draw_arc(sp, r, 0.0, TAU, 24,
			Color("#fff3bf") if is_sel else (Color("#ffffff") if is_hov else Color(0.08, 0.1, 0.12, 0.9)),
			2.8 if is_sel else 1.4, true)

		# Capital inner crown dot or Wonder star
		if bool(n.wonder):
			draw_circle(sp + Vector2(r * 0.75, -r * 0.75), 4.0, Color("#ffd43b"))
		elif is_cap:
			draw_circle(sp, r * 0.42, Color("#fff4c4"))

		# Canal / Fort / Troop micro tags
		var troops := int(n.troops)
		if troops > 0 and font != null:
			var t_rect := Rect2(sp + Vector2(-13, r + 2), Vector2(26, 14))
			draw_rect(t_rect, Color(0.12, 0.14, 0.18, 0.88), true)
			draw_rect(t_rect, Color("#d4a359"), false, 1.0)
			draw_string(font, t_rect.position + Vector2(3, 11), str(troops), HORIZONTAL_ALIGNMENT_CENTER, 20, 10, Color("#f8f9fa"))

		# Draw accurately centered labels for capitals, selected, hovered, or zoomed in
		if (is_cap or is_sel or is_hov or zoom >= 1.35) and font != null:
			var label := str(n.name)
			var fsz := 11 if is_cap or is_sel else 9
			var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			draw_string(font, sp + Vector2(-lw * 0.5 + 1.0, -r - 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.06, 0.08, 0.1, 0.9))
			draw_string(font, sp + Vector2(-lw * 0.5, -r - 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color("#fff8e1") if is_sel or is_cap else Color("#e6edf3"))

	# 5. Legend strip in bottom-left
	if font != null:
		draw_rect(Rect2(Vector2(8, size.y - 26), Vector2(280, 20)), Color(0.05, 0.09, 0.12, 0.72), true)
		draw_string(font, Vector2(14, size.y - 12), "镜头：%s · 滚轮缩放 · 拖拽平移 · 点击聚落" % LENSES[lens_index], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#e9ecef"))
