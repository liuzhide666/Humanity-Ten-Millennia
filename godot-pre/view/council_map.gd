extends Control
## Schematic only. Every edge, proposal and figure comes from the observed quarter.
signal inspected(id: String)
const GOLD := Color("ecc481")
const TEAL := Color("80cfc4")
const INK := Color("13282c")
var sites: Array = []
var observed: Dictionary = {}
var selected := 1

func _ready() -> void:
	custom_minimum_size = Vector2(337, 276)
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_static.json"))
	sites = meta.sites
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	tooltip_text = "示意布局，不是实测地形。细线为拓扑，金色虚线仅表示本方联系意向，不是已发生贸易。下图为执政邦期末粮食存量。"

func observe(result: Dictionary, focus_id: int) -> void:
	selected = focus_id
	observed = result
	queue_redraw()

func coordinate(id: int) -> Vector2:
	var xy: Array = sites[id - 1].position
	return Vector2(45.0 + (float(xy[0]) + 30.0) / 63.0 * (size.x - 100.0), 43.0 + (float(xy[1]) + 25.0) / 51.0 * 102.0)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		for i in range(1, sites.size()+1):
			if event.position.distance_to(coordinate(i)) <= 24.0:
				inspected.emit(str(i))
				accept_event()
				return

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if observed.is_empty() or sites.size() != 6:
		return
	var font := get_theme_default_font()
	draw_string(font, Vector2(12,20), "诸邦交通    /    拓扑示意 · 金线为单方意向", HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEAL)
	for p in observed.polities:
		var at := coordinate(int(p.id))
		for n in p.neighbors:
			if n > p.id:
				draw_line(at,coordinate(int(n)), Color("416066"),2.0,true)
	var tracked: Dictionary = observed.polities[selected - 1]
	for dest in tracked.links:
		draw_dashed_line(coordinate(selected),coordinate(int(dest)),GOLD,2.0,6.0)
	for i in range(1,7):
		var at := coordinate(i)
		var hue := GOLD if i==observed.player else TEAL
		if i==selected:
			draw_circle(at,17,Color(hue,0.25))
			draw_arc(at,16,0,TAU,36,hue,1.5,true)
		draw_circle(at,11,hue)
		draw_string(font,at+Vector2(-5,5),str(i),HORIZONTAL_ALIGNMENT_LEFT,-1,14,INK)
		var label := str(sites[i-1].label)
		var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		draw_string(font, at+Vector2(-width/2,30),label,HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("ecdfbf"))
	draw_line(Vector2(12,184),Vector2(size.x-12,184),Color("39504f"))
	var samples: Array = observed.chart
	if samples.is_empty():
		draw_string(font,Vector2(12,215),"首季后显示执政邦粮食曲线",HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEAL)
		return
	var lower := float(samples[0].value)
	var upper := lower
	for point in samples:
		upper = maxf(upper,float(point.value))
		lower = minf(lower,float(point.value))
	draw_string(font,Vector2(12,206),"执政邦存粮   %.1f – %.1f 吨   /  截至 %d 季" % [lower/1e6,upper/1e6,observed.quarter],HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEAL)
	var points := PackedVector2Array()
	for point in samples:
		var x := 14 + (size.x - 28) * (float(point.quarter)-1.0) / maxf(float(observed.quarter)-1.0,1.0)
		var y := 260.0 - 42.0 * (float(point.value)-lower)/maxf(upper-lower,1.0)
		points.append(Vector2(x,y))
		if point.is_crisis_event or point.is_policy_event:
			draw_circle(Vector2(x,y),3,Color("e99372") if point.is_crisis_event else GOLD)
	if points.size()>1:
		draw_polyline(points,TEAL,1.5,true)
	draw_circle(points[-1],3.2,TEAL)
