extends Control
## Actual noninteractive map paint for the isolated council. The original
## MapView owns HUD, picking, and label placement. This only projects native
## read-only values onto its 3D anchors, never writes a game command.

const MODES := ["nature","population","stocks","production","food_safety","topology","development",
	"polities","control","institutions","link_intent","situations"]
const TITLES := ["自然地理","人口分布","粮食库存","农业生产","粮食安全","交通拓扑","聚落发展",
	"政治共同体","行政控制度","制度发展","区域联系意向","历史情境"]
const PALE := Color("#E8E1CD")
const INK := Color("#101C1B")
const BRASS := Color("#D6B477")
const WATER := Color("#83b5b2")
const RISK := Color("#C57C65")
const GREEN := Color("#8EA88A")
const QUIET := Color("#b7b0a2")
const POLICY := Color("#bd9fb3")

const LensProjection := preload("res://view/council_map_projection.gd")
var _map: Control
var _source: Dictionary = {}
var _result: Dictionary = {}
var _mode := "nature"
var _last_anchors: Dictionary = {}
var _identity: Array=[]

func configure(scene_map: Control) -> void:
	_map=scene_map
	name="CouncilMapLens"
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	queue_redraw()

func observe(state: Dictionary) -> void:
	var identity: Array=[state.get("protocol"),state.get("quarter"),state.get("hash"),state.get("player")]
	if identity==_identity: return
	_identity=identity
	var hist: Variant = state.get("history")
	# Keep only the bounded current observation used for overlays.
	_source={"protocol":state.get("protocol"),"quarter":state.get("quarter"),
		"polities":state.get("polities",[]).duplicate(true) if state.get("polities") is Array else [],
		"history":[hist[-1].duplicate(true)] if hist is Array and not hist.is_empty() and hist[-1] is Dictionary else []}
	_refresh()

func select_mode(id: String) -> void:
	if not MODES.has(id) or id==_mode: return
	_mode=id
	_refresh()

func _refresh() -> void:
	_result=LensProjection.build(_mode,_source)
	queue_redraw()

func caption(id: String) -> String:
	for row in _result.get("markers",[]):
		if row.id==id: return _caption_for(row)
	return "" if _mode=="nature" else "未知"

func _caption_for(row: Dictionary) -> String:
	var prefix: String={"未知":"未知 · ","估算":"≈ ","影子议事":"◇ ","已观测":""}.get(row.provenance,"")
	return prefix+str(row.label)

func _process(_delta: float) -> void:
	if _mode == "nature" or not is_instance_valid(_map): return
	var points: Variant = _map.get("anchor_points")
	if points is Dictionary and points!=_last_anchors:
		_last_anchors=points.duplicate()
		queue_redraw()

func current_draw_data() -> Dictionary:
	var batch: Dictionary = {"mode":_mode,"markers":[],"edges":[]}
	if _mode=="nature" or not is_instance_valid(_map): return batch
	var points: Variant=_map.get("anchor_points")
	if not points is Dictionary: return batch
	var maximum:=1.0
	for sample in _result.get("markers",[]):
		maximum=maxf(maximum,float(sample.get("value_count",sample.get("value_g",0))))
	for row in _result.get("markers",[]):
		if not points.get(row.id) is Vector2 or not get_rect().has_area(): continue
		var at: Vector2=points[row.id]
		if not Rect2(Vector2.ZERO,size).grow(3).has_point(at): continue
		var item: Dictionary = row.duplicate()
		var state:=str(row.status)
		item["position"]=at
		item["style"]="unknown_dash" if state=="unknown" else GLYPHS.get(_mode,"unknown_dash")
		item["tint"]=QUIET if state=="unknown" else (RISK if state in ["low","attend"] else (BRASS if row.provenance=="影子议事" else GREEN))
		item["magnitude"]=_relative(row,maximum)
		item["label_text"]=_caption_for(row)
		batch.markers.append(item)
	for e in _result.get("edges",[]):
		if not points.get(e.a) is Vector2 or not points.get(e.b) is Vector2: continue
		var p0: Vector2=points[e.a]
		var p1: Vector2=points[e.b]
		if p0.distance_squared_to(p1)<2.0: continue
		var line: Dictionary=e.duplicate()
		line["p0"]=p0
		line["p1"]=p1
		line["style"]="dashed_arrow" if bool(e.directed) else "solid"
		line["tint"]=BRASS if bool(e.directed) else WATER
		batch.edges.append(line)
	return batch

const GLYPHS := {"population":"population_circle","stocks":"stock_bar","production":"terrace_steps",
	"food_safety":"triangle","topology":"junction","development":"palisade",
	"polities":"pennant","control":"authority_arc","institutions":"five_axes","link_intent":"open_link",
	"situations":"history_flag"}

func _relative(mark: Dictionary, maximum: float) -> float:
	if mark.has("value_count"): return clampf(float(mark.value_count)/maxf(maximum,1.0),0.0,1.0)
	if mark.has("value_g"): return clampf(float(mark.value_g)/maxf(maximum,1.0),0.0,1.0)
	if mark.has("value_bps"): return clampf(float(mark.value_bps)/10000.0,0.0,1.0)
	if mark.has("completed"): return clampf(float(mark.completed)/6.0,0.0,1.0)
	return 0.0

func _render_marker(mark: Dictionary) -> void:
	var at: Vector2=mark.position
	var c: Color=mark.tint
	var a: float=mark.magnitude
	match mark.style:
		"unknown_dash":
			for segment in 6:
				var start:=float(segment)*TAU/6.0
				draw_arc(at,7.0,start,start+0.57,6,c,1.2,true)
			draw_line(at+Vector2(-2,0),at+Vector2(2,0),c,1.3,true)
		"population_circle":
			draw_circle(at,4.4+sqrt(a)*5.8,c,true,-1,true)
			draw_circle(at,4.4+sqrt(a)*5.8,INK,false,1.3,true)
		"stock_bar":
			draw_rect(Rect2(at+Vector2(-10,-4),Vector2(20,8)),INK)
			if a>0: draw_rect(Rect2(at+Vector2(-9,-3),Vector2(18.0*a,6)),c)
			draw_rect(Rect2(at+Vector2(-10,-4),Vector2(20,8)),c,false,1.1)
		"terrace_steps":
			draw_polyline(PackedVector2Array([at+Vector2(-10,6),at+Vector2(-3,6),at+Vector2(-3,1),at+Vector2(3,1),at+Vector2(3,-4),at+Vector2(10,-4)]),c,1.6,true)
			draw_line(at+Vector2(-9,8),at+Vector2(-9+18.0*a,8),c,2.4,true)
		"triangle":
			var tri:=PackedVector2Array([at+Vector2(0,-11),at+Vector2(9,7),at+Vector2(-9,7),at+Vector2(0,-11)])
			for j in 3: draw_dashed_line(tri[j],tri[j+1],c,1.7,2.5,true,true)
			if mark.status=="low": draw_circle(at+Vector2(0,2),2.0,c,true,-1,true)
		"junction":
			draw_circle(at,5.3,INK,true,-1,true)
			draw_circle(at,5.3,c,false,1.1,true)
			draw_line(at+Vector2(-9,0),at+Vector2(9,0),c,1.4,true)
			draw_line(at+Vector2(0,-7),at+Vector2(0,7),c,1.4,true)
		"palisade":
			draw_line(at+Vector2(-9,5),at+Vector2(9,5),c,1.4,true)
			for j in 4:
				var pole:=at+Vector2(-8+5.0*j,5)
				draw_line(pole,pole-Vector2(0,11.0 if float(j)<a*4.0 else 6.0),c,1.6,true)
		"pennant":
			draw_line(at+Vector2(-7,-8),at+Vector2(-7,8),c,1.8,true)
			draw_colored_polygon(PackedVector2Array([at+Vector2(-6,-7),at+Vector2(10,-5),at+Vector2(5,-1),at+Vector2(-6,0)]),c)
			var notch:=float(int(mark.get("polity",0))%3)
			draw_line(at+Vector2(-3+notch,-6),at+Vector2(-1+notch,-2),INK,1.5,true)
		"authority_arc":
			draw_arc(at,8,-PI/2.0,TAU-PI/2.0,32,Color(c,0.30),1.4,true)
			if a>0: draw_arc(at,8,-PI/2.0,(TAU*a)-PI/2.0,32,c,2.6,true)
		"five_axes":
			var values: Array=mark.get("axes_bps",[])
			draw_line(at+Vector2(-12,8),at+Vector2(11,8),c,1.2,true)
			for j in mini(5,values.size()):
				var x:=float(-10+5*j)
				draw_line(at+Vector2(x,8),at+Vector2(x,8.0-16.0*float(values[j])/10000.0),c,2.0,true)
		"open_link":
			for sign_x in [-1,1]:
				var end:=at+Vector2(float(sign_x)*6.0,0)
				draw_circle(end,3.5,c,false,1.2,true)
			draw_line(at+Vector2(-3,0),at+Vector2(3,0),c,1.1,true)
		"history_flag":
			draw_line(at+Vector2(-5,-9),at+Vector2(-5,9),c,1.4,true)
			draw_polyline(PackedVector2Array([at+Vector2(-5,-8),at+Vector2(6,-8),at+Vector2(2,-4),at+Vector2(6,0),at+Vector2(-5,0)]),c,1.7,true)
			if a>0: draw_line(at+Vector2(-4,5),at+Vector2(-4+13.0*a,5),c,1.9,true)

func _draw() -> void:
	var p:=current_draw_data()
	for e in p.edges:
		var a: Vector2=e.p0
		var b: Vector2=e.p1
		draw_line(a,b,Color(INK,.55),5.0,true)
		if e.style=="solid":
			draw_line(a,b,Color(e.tint,.88),2.0,true)
		else:
			draw_dashed_line(a,b,Color(e.tint,.90),2.1,7.0,true,true)
			var along: Vector2=(b-a).normalized()
			var tip: Vector2=b-along*13.0
			draw_colored_polygon(PackedVector2Array([tip,tip-along*9.0+along.orthogonal()*4.6,tip-along*9.0-along.orthogonal()*4.6]),e.tint)
	# The real MapView already draws the same captions inside its collision-
	# placed labels; painting a second text layer would overlap those labels.
	for mark in p.markers: _render_marker(mark)
