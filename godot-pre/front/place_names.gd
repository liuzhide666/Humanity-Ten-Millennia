extends Control
## Labels share the pick transform. Redraw on navigation, never on water ticks.
var map
var symbols := {}
var centers := {}
var painted := 0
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
	var z=map._zoom
	for pass_id in 3:
		if pass_id==2 and z<1.75:break
		for n in map._nodes:
			var pid=int(n.id)
			var active=pid==map._selected_id or pid==map._hovered_id
			var rank=0 if active else (1 if centers.has(pid) else 2)
			if rank!=pass_id:continue
			var at=(Vector2(n.u,n.v)*size-size*0.5+map._pan)*z+size*0.5
			if not Rect2(Vector2.ZERO,size).has_point(at):continue
			var fs=19 if active else (16 if rank==1 else 14)
			var name_zh=n.name_zh
			var width=font.get_string_size(name_zh,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
			var badge=Rect2(Vector2(clampf(at.x-width*0.5-6,1,size.x-width-14),clampf(at.y+7,1,size.y-fs-13)),Vector2(width+12,fs+10))
			var skip=false
			for r in used:
				if r.intersects(badge.grow(3)):skip=true;break
			if skip:continue
			used.append(badge)
			var color=Color("#ffe5a0") if active else Color("#f8f0d6")
			draw_circle(at,5.0 if active else 3.0,Color("#112625"))
			draw_circle(at,3.0 if active else 1.8,color)
			draw_rect(badge,Color("#112522e8"))
			if active:draw_rect(badge,color,false,1.0)
			draw_string(font,badge.position+Vector2(6,5+font.get_ascent(fs)),name_zh,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,color)
			if z>2.3 and map.detail>0 and (n.is_pass or n.is_river_port or rank==1):
				var key="palisade_tower" if n.is_pass else ("stone_quay_dock" if n.is_river_port else "stilt_granary")
				if symbols.has(key):draw_texture_rect(symbols[key],Rect2(at-Vector2(20,42),Vector2(40,40)),false)
			painted+=1
