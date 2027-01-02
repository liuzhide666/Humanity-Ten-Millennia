extends Control
## Labels share the pick transform. Redraw on navigation, never on water ticks.
var map
var symbols := {}
var centers := {}
var painted := 0
var planning := 0
var draft := Vector2i.ZERO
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
		travel.tween_method(trace,0.0,1.0,1.45)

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
	# A moving grain seal denotes the just-settled order, not goods in transit.
	var here=a.lerp(c,progress).lerp(c.lerp(b,progress),progress)
	if progress<1:
		draw_circle(here,16,Color("#132723"))
		draw_circle(here,14,Color("#99502a"))
		draw_arc(here,14,0,TAU,28,Color("#ffe3a3"),1.5,true)
		draw_line(here+Vector2(0,-7),here+Vector2(0,9),Color("#ffdda1"),1.5)
		for side in [-1,1]:
			for i in 3:
				var base=here+Vector2(0,5-5*i)
				draw_line(base,base+Vector2(5*side,-4),Color("#ffe7a5"),2.5,true)
	else:
		draw_arc(here,12,0,TAU,32,Color("#ffdf8a"),2,true)

func draw_draft():
	var a=project(draft.x)
	var b=project(draft.y)
	var bulge=Vector2.UP if absf(b.x-a.x)>absf(b.y-a.y) else Vector2.LEFT
	var c=(a+b)*.5+bulge*minf(150,a.distance_to(b)*.55)
	var jade=Color("#abffe0")
	var edge=Color("#0e302b")
	var last=a
	for i in range(1,41):
		var t=i/40.0
		var pos=a.lerp(c,t).lerp(c.lerp(b,t),t)
		draw_line(last,pos,edge,6,true)
		if i%2:draw_line(last,pos,jade,3,true)
		last=pos
	for t in [.32,.65]:
		var pos=a.lerp(c,t).lerp(c.lerp(b,t),t)
		var u=(c.lerp(b,t)-a.lerp(c,t)).normalized()
		var v=u.orthogonal()
		draw_colored_polygon(PackedVector2Array([pos+u*8,pos-u*6+v*6,pos-u*6-v*6]),jade)

func _ready():
	map=get_parent()
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for p in map.polities:centers[int(p.capital_node_id)]=true
	for id in ["ford","village","stores","pass"]:
		var path="res://assets/packs/shanhe/"+id+".png"
		if ResourceLoader.exists(path):symbols[id]=load(path)

func _draw():
	var font=get_theme_default_font()
	var used=[]
	painted=0
	if draft.x:draw_draft()
	elif journey.x and not planning:draw_relay()
	draw_rect(Rect2(Vector2.ONE*3,size-Vector2.ONE*6),Color("#e6d5a183"),false,1)
	for corner in [Vector2(7,7),Vector2(size.x-7,7),Vector2(7,size.y-7),size-Vector2(7,7)]:
		var dir=(size*0.5-corner).sign()
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			draw_line(corner,corner+axis*dir*26,Color("#f2d596"),2)
		draw_circle(corner+dir*5,2,Color("#f2d596"))
	var z=map._zoom
	for pass_id in 4:
		if pass_id==3 and z<1.75 and not planning:break
		for n in map._nodes:
			var pid=int(n.id)
			var source=pid==draft.x
			var active=pid==map._selected_id or pid==map._hovered_id or source
			if planning and not active and map.current[pid].pol!=planning:continue
			var rank=0 if pid==map._selected_id else (1 if active else (2 if centers.has(pid) else 3))
			if rank!=pass_id:continue
			var at=(Vector2(n.u,n.v)*size-size*0.5+map._pan)*z+size*0.5
			if not Rect2(Vector2.ZERO,size).has_point(at):continue
			var fs=19 if active else (16 if rank==2 else 14)
			var village=Rect2()
			var near_site=rank==0 and map.mini.active
			if (rank==0 or source or (rank==2 and z>1.18) or (z>2.55 and rank!=1)) and (not planning or source or rank==0):
				var w=clampf(28+z*14,42,95)
				if rank==0 or source:w=clampf(z*42,55,150 if planning else 244)
				if rank==3:w*=.62
				var area=Rect2(at-Vector2(w*.5,w*.68),Vector2(w,w*.75))
				var free=area.position.y>=0 and area.position.x>=0 and area.end.x<=size.x
				for rect in used:
					if area.intersects(rect.grow(3)):free=false;break
				if free:village=area
			var name_zh=n.name_zh
			if planning and map.current[pid].pol==planning:
				var site=map.current[pid]
				var tag="发  " if source else ("收  " if rank==0 else "")
				name_zh=tag+name_zh
				if site.pop>0:name_zh+="  %.2f季"%(site.grain/(6500.0*site.pop))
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
			if village.has_area() and badge.position.y>at.y:
				var key=map.mini.choose(n,int(map.capacities.get(str(pid),0)))
				var picture=map.mini.get_texture() if near_site else symbols.get(key)
				if picture:
					used.append(village)
					draw_set_transform(at+Vector2(1,-village.size.y*.23),0,Vector2(1,.48))
					draw_circle(Vector2.ZERO,village.size.x*.44,Color("#14201470"))
					draw_set_transform(Vector2.ZERO)
					draw_texture_rect(picture,village,false)
			var color=Color("#ffe5a0") if active else Color("#f8f0d6")
			if source:color=Color("#adffda")
			elif planning and map.current[pid].grain<6500*map.current[pid].pop:color=Color("#ffc09b")
			if active:
				draw_arc(at,8.5,0,TAU,28,Color("#18231e"),3,true)
				draw_arc(at,8.5,0,TAU,28,color,1.5,true)
			draw_circle(at,5.0 if active else 3.0,Color("#112625"))
			draw_circle(at,3.0 if active else 1.8,color)
			draw_rect(badge.grow(2),Color("#12211f55"))
			draw_rect(badge,Color("#813829fa") if rank==0 else Color("#102729ee"))
			if active:draw_rect(badge,color,false,1.0)
			draw_string(font,badge.position+Vector2(8,3+font.get_ascent(fs)),name_zh,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color)
			painted+=1
