extends ScrollContainer
## Interactive Hearts of Iron 4-style National Focus Tree DAG renderer.
## Draws connector lines between prerequisites, mutual-exclusion icons,
## progress bars for active focuses, and clickable focus nodes.

signal focus_selected(focus_id: String)

var canvas: Control
var catalog: Dictionary = {}
var polity_data: Dictionary = {}
var node_rects: Dictionary = {}

const CARD_W := 152.0
const CARD_H := 58.0
const COL_GAP := 182.0
const ROW_GAP := 82.0
const MARGIN := Vector2(24, 38)

func _ready() -> void:
	name = "V2FocusTreeView"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas = Control.new()
	canvas.custom_minimum_size = Vector2(1180, 480)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_tree)
	canvas.gui_input.connect(_on_canvas_input)
	add_child(canvas)

func set_data(cat: Dictionary, pol: Dictionary) -> void:
	catalog = cat
	polity_data = pol
	_layout()
	canvas.queue_redraw()

func _layout() -> void:
	node_rects.clear()
	var lane_counts := {}
	for f in catalog.get("focuses", []):
		var b := int(f.branch_idx)
		var t := int(f.tier)
		var key := "%d_%d" % [b, t]
		var stack_idx := int(lane_counts.get(key, 0))
		lane_counts[key] = stack_idx + 1
		var x := MARGIN.x + t * COL_GAP
		var y := MARGIN.y + b * ROW_GAP + stack_idx * 18.0
		if stack_idx > 0:
			x += 12.0
			y += 14.0
		node_rects[str(f.id)] = Rect2(Vector2(x, y), Vector2(CARD_W, CARD_H))

func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			for fid in node_rects:
				if (node_rects[fid] as Rect2).has_point(mb.position):
					focus_selected.emit(str(fid))
					return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var found := ""
		for fid in node_rects:
			if (node_rects[fid] as Rect2).has_point(mm.position):
				found = str(fid)
				break
		if found != "":
			for f in catalog.get("focuses", []):
				if str(f.id) == found:
					var excl_txt := (" · 互斥：%s" % str(f.excl)) if str(f.excl) != "" else ""
					canvas.tooltip_text = "%s（%d 季）\n%s\n奖励：时代分 +%d · 财政 +%d · 粮 +%d t%s" % [
						str(f.title), int(f.duration_q), str(f.desc),
						int(f.era_score), int(f.treasury), int(f.grain_t), excl_txt]
					return
		canvas.tooltip_text = ""

func _draw_tree() -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color("#141b22"), true)
	# Branch lane headers
	var branches: Array = catalog.get("branches", [])
	for b in branches:
		var bi := int(b.index)
		var y := MARGIN.y + bi * ROW_GAP
		canvas.draw_rect(Rect2(Vector2(4, y - 6), Vector2(canvas.size.x - 8, ROW_GAP - 8)),
			Color(1, 1, 1, 0.025 if bi % 2 == 0 else 0.045), true)
		if font != null:
			canvas.draw_string(font, Vector2(10, y - 10), str(b.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#d4a359"))

	var completed := {}
	for cid in polity_data.get("focus_completed", []):
		completed[str(cid)] = true
	var active_id := str(polity_data.get("focus_active", ""))
	var elapsed := float(polity_data.get("focus_elapsed", 0))
	var total := maxf(1.0, float(polity_data.get("focus_total", 1)))

	# 1. Prerequisite connectors
	for f in catalog.get("focuses", []):
		var fid := str(f.id)
		if not node_rects.has(fid):
			continue
		var dst: Rect2 = node_rects[fid]
		var dst_p := Vector2(dst.position.x, dst.position.y + dst.size.y * 0.5)
		for req in f.get("prereq", []):
			var rid := str(req)
			if not node_rects.has(rid):
				continue
			var src: Rect2 = node_rects[rid]
			var src_p := Vector2(src.position.x + src.size.x, src.position.y + src.size.y * 0.5)
			var done := completed.has(rid)
			canvas.draw_line(src_p, dst_p, Color("#4ea87c") if done else Color(0.55, 0.62, 0.68, 0.55), 2.4 if done else 1.5, true)
		var excl := str(f.get("excl", ""))
		if excl != "" and fid < excl and node_rects.has(excl):
			var er: Rect2 = node_rects[excl]
			var p1 := dst.position + dst.size * 0.5
			var p2 := er.position + er.size * 0.5
			canvas.draw_dashed_line(p1, p2, Color("#e8590c"), 1.6, 5.0)

	# 2. Focus cards
	for f in catalog.get("focuses", []):
		var fid := str(f.id)
		if not node_rects.has(fid):
			continue
		var rect: Rect2 = node_rects[fid]
		var is_done := completed.has(fid)
		var is_active := fid == active_id
		var excl := str(f.get("excl", ""))
		var blocked_excl := excl != "" and completed.has(excl)
		var req_ok := true
		for req in f.get("prereq", []):
			if not completed.has(str(req)):
				req_ok = false
		var can_start := (not is_done) and (not blocked_excl) and req_ok and (active_id == "")

		var bg := Color("#1e2934")
		var border := Color("#455464")
		if is_done:
			bg = Color("#1e4635")
			border = Color("#51cf66")
		elif is_active:
			bg = Color("#4a3b1a")
			border = Color("#ffd43b")
		elif blocked_excl:
			bg = Color("#2e1e21")
			border = Color("#862e39")
		elif can_start:
			bg = Color("#22364a")
			border = Color("#74c0fc")

		canvas.draw_rect(rect, bg, true)
		canvas.draw_rect(rect, border, false, 2.0 if is_active or can_start else 1.2)
		if is_active:
			var frac := clampf(elapsed / total, 0.0, 1.0)
			canvas.draw_rect(Rect2(rect.position + Vector2(2, rect.size.y - 7), Vector2((rect.size.x - 4) * frac, 5)), Color("#fcc419"), true)
		if font != null:
			var state_txt := "已完成" if is_done else ("进行中 %d/%d" % [int(elapsed), int(total)] if is_active else ("互斥锁定" if blocked_excl else ("%d 季" % int(f.duration_q))))
			canvas.draw_string(font, rect.position + Vector2(8, 22), str(f.title), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, 13, Color("#f8f9fa"))
			canvas.draw_string(font, rect.position + Vector2(8, 41), state_txt, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 12, 10, Color("#ced4da"))
			if excl != "":
				canvas.draw_string(font, rect.position + Vector2(rect.size.x - 20, 18), "⇄", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffa94d"))
