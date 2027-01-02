extends Control
## Labels share the pick transform. Redraw on navigation, never on water ticks.
var map
var symbols := {}
var centers := {}
var painted := 0
var journey := Vector2i.ZERO
var progress := 1.0
var travel: Tween

func relay(source=0,target=0):
	if travel and travel.is_valid():travel.kill()
	journey=Vector2i(source,target)
	progress=1.0
	queue_redraw()
	if source and map.motion:
		travel=create_tween()
		travel.tween_method(trace,0.0,1.0,0.78)

func trace(t):
	progress=t
	queue_redraw()

func project(id):
	var n=map.by_id[id]
	return (Vector2(n.u,n.v)*size-size*0.5+map._pan)*map._zoom+size*0.5

func draw_relay():
	var a=project(journey.x)
	var b=project(journey.y)
	var c=(a+b)*0.5+Vector2.UP*minf(72,a.distance_to(b)*0.26)
	var route=PackedVector2Array()
	for i in 33:
		var t=i/32.0
		route.append(a.lerp(c,t).lerp(c.lerp(b,t),t))
	draw_polyline(route,Color("#112120bf"),5,true)
	draw_polyline(route,Color("#ffdb95"),2,true)
	var here=route[roundi(progress*32)]
	draw_circle(here,6,Color("#713426"))
	draw_circle(here,4,Color("#fff3bc"))

func _ready():
	map=get_parent()
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for p in map.polities:centers[int(p.capital_node_id)]=true
	for id in ["stone_quay_dock","palisade_tower","stilt_granary"]:
		var path="res://assets/packs/map_reliefs/"+id+".png"
		if ResourceLoader.exists(path):symbols[id]=load(path)

func _draw():
	var font=get_theme_default_font()
	var used=[]
	painted=0
	if journey.x:draw_relay()
	draw_rect(Rect2(Vector2.ONE*3,size-Vector2.ONE*6),Color("#e6d5a183"),false,1)
	for corner in [Vector2(7,7),Vector2(size.x-7,7),Vector2(7,size.y-7),size-Vector2(7,7)]:
		var dir=(size*0.5-corner).sign()
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			draw_line(corner,corner+axis*dir*26,Color("#f2d596"),2)
		draw_circle(corner+dir*5,2,Color("#f2d596"))
	var z=map._zoom
	for pass_id in 4:
		if pass_id==3 and z<1.75:break
		for n in map._nodes:
			var pid=int(n.id)
			var active=pid==map._selected_id or pid==map._hovered_id
			var rank=0 if pid==map._selected_id else (1 if active else (2 if centers.has(pid) else 3))
			if rank!=pass_id:continue
			var at=(Vector2(n.u,n.v)*size-size*0.5+map._pan)*z+size*0.5
			if not Rect2(Vector2.ZERO,size).has_point(at):continue
			var fs=19 if active else (16 if rank==2 else 14)
			var name_zh=n.name_zh
			var width=font.get_string_size(name_zh,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
			var extent=Vector2(ceilf(width)+16,ceilf(font.get_height(fs))+6)
			var badge=Rect2()
			for dy in [8.0,-extent.y-8.0]:
				var pos=Vector2(at.x-extent.x*0.5,at.y+dy).clamp(Vector2(2,2),size-extent-Vector2(2,2)).round()
				var proposal=Rect2(pos,extent)
				var skip=false
				for r in used:
					if r.intersects(proposal.grow(3)):skip=true;break
				if not skip:
					badge=proposal
					break
			if not badge.has_area():continue
			used.append(badge)
			var color=Color("#ffe5a0") if active else Color("#f8f0d6")
			if active:
				draw_arc(at,8.5,0,TAU,28,Color("#18231e"),3,true)
				draw_arc(at,8.5,0,TAU,28,color,1.5,true)
			draw_circle(at,5.0 if active else 3.0,Color("#112625"))
			draw_circle(at,3.0 if active else 1.8,color)
			draw_rect(badge.grow(2),Color("#12211f55"))
			draw_rect(badge,Color("#813829fa") if rank==0 else Color("#102729ee"))
			if active:draw_rect(badge,color,false,1.0)
			draw_string(font,badge.position+Vector2(8,3+font.get_ascent(fs)),name_zh,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color)
			if badge.position.y>at.y and z>2.3 and map.detail>0 and (n.is_pass or n.is_river_port or rank==2):
				var key="palisade_tower" if n.is_pass else ("stone_quay_dock" if n.is_river_port else "stilt_granary")
				if symbols.has(key):draw_texture_rect(symbols[key],Rect2(at-Vector2(20,42),Vector2(40,40)),false)
			painted+=1
