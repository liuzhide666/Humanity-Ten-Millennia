extends Control

const Geometry := preload("res://view/algorithms.gd")
var appearance
var values: Array = []
var marks: Dictionary = {}
var age_profile := false
var unit := ""
var accent := Color("#cfb476")

func profile(data: Array, show_ages: bool, labels: Dictionary, chart_unit: String) -> void:
	values = data
	marks = labels
	age_profile = show_ages
	unit = chart_unit
	queue_redraw()

func _draw() -> void:
	if appearance == null:
		return
	var width := maxf(40.0,size.x - 41.0)
	var height := maxf(28.0,size.y - 38.0)
	var graph := Rect2(Vector2(30,12),Vector2(width,height))
	var faint := Color("#74654d")
	var muted: Color = appearance.color(4)
	if values.is_empty():
		draw_string(appearance.font("body"), Vector2(14, size.y/2.0+5), "暂无已提交季度", HORIZONTAL_ALIGNMENT_LEFT,-1,13,muted)
		return
	var high := maxf(1.0,float(values.max()))
	for j: int in range(4):
		var y := graph.position.y + height * float(j)/3.0
		draw_line(Vector2(graph.position.x,y),Vector2(graph.end.x,y),faint.darkened(0.35),1.0,true)
		draw_string(appearance.font("numeric"),Vector2(1,y+4),str(roundi(high*(1.0-float(j)/3))),HORIZONTAL_ALIGNMENT_LEFT,-1,9,muted)
	if age_profile:
		var cell := width/values.size()
		for i: int in range(values.size()):
			var stem := height*float(values[i])/high
			draw_rect(Rect2(graph.position.x+i*cell,graph.end.y-stem,maxf(1.0,cell-3.0),stem),accent.darkened(float(i)*0.015))
		for tick: Array in [[0,"0岁"],[4,"20"],[8,"40"],[12,"60"],[16,"80"],[19,"近百岁"]]:
			draw_string(appearance.font("body"),Vector2(graph.position.x+tick[0]*cell-7,graph.end.y+14),tick[1],HORIZONTAL_ALIGNMENT_LEFT,-1,10,muted)
	else:
		var path := PackedVector2Array()
		for i: int in Geometry.sample_indices(values,maxi(1,int(width)/4),marks):
			path.append(Vector2(graph.position.x + width*float(i)/maxf(1.,values.size()-1.0),
				graph.end.y-height*float(values[i])/high))
		if path.size() == 1:
			draw_circle(path[0],3,accent,true,-1.0,true)
		elif path.size() > 1:
			draw_polyline(path,accent,2.0,true)
		for i: int in marks:
			if i < values.size():
				draw_circle(Vector2(graph.position.x+width*float(i)/maxf(1.,values.size()-1.0), graph.end.y-height*float(values[i])/high),3.8,Color("#e28b7d"),true,-1.0,true)
		draw_string(appearance.font("numeric"),Vector2(graph.position.x,graph.end.y+15),"Q1",HORIZONTAL_ALIGNMENT_LEFT,-1,10,muted)
		draw_string(appearance.font("numeric"),Vector2(graph.end.x-43,graph.end.y+15),"Q%d" % values.size(),HORIZONTAL_ALIGNMENT_LEFT,-1,10,muted)
