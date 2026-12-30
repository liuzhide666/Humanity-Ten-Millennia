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
var cells:Dictionary={}
var geometry_key:=""
var season_tint:=Color.WHITE
var season_target:=Color.WHITE
const TONES=[Color("#e8f3da"),Color("#f5f3d9"),Color("#ffdfb4"),Color("#d4e0ed")]
var busy:Dictionary={}
var kilns:Dictionary={}
var project_icons=["neolithic_pit_hut","stilt_granary","jade_altar_terrace","irrigation_weir","palisade_tower","stone_quay_dock","pottery_kiln"]

var lens_index := 0
var selected_id := 101
var hovered_id := -1
var zoom := 1.0
var target_zoom := 1.0
var pan := Vector2.ZERO
var pan_velocity := Vector2.ZERO
var dragging := false
var drag_moved := false
var foreign_peer:=0
var reliefs:Dictionary={}
var near:=false
var medium:=false
var show_symbols:=true
var reduced:=false
var zoom_anchor:=Vector2.ZERO
var press_at:=Vector2.ZERO
var anim_deadline:=0.0
var last_mouse := Vector2.ZERO
var backdrop_tex: Texture2D
var pulse_t := 0.0

var node_by_id: Dictionary = {}
var polity_by_id: Dictionary = {}
var contested_ids: Dictionary = {}

func _ready() -> void:
	name = "V2ContinentMap"
	clip_contents = true
	for piece in ["stilt_granary","pottery_kiln","irrigation_weir","palisade_tower","rammed_earth_wall","neolithic_pit_hut","jade_altar_terrace","stone_quay_dock","reed_river_boat","copper_foundry","standing_stone_dial","liangzhu_jade_altar"]:
		var path="res://assets/packs/map_reliefs/"+piece+".png"
		if ResourceLoader.exists(path):reliefs[piece]=load(path)
	custom_minimum_size = Vector2(560, 380)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var art_path := "res://assets/packs/v2_art/continent_relief.png"
	if ResourceLoader.exists(art_path):
		backdrop_tex = load(art_path) as Texture2D

func set_snapshot(data: Dictionary, cur_selected: int) -> void:
	snap = data
	season_target=TONES[int(snap.get("quarter",0))%4]
	busy.clear()
	kilns.clear()
	for job in data.get("works",{}).get("active",{}).values():
		busy[int(job.site)]=job
	for book_id in data.get("food_book",{}):
		if data.food_book[book_id].get("kiln",false):kilns[int(book_id)]=true
	selected_id = cur_selected
	node_by_id.clear()
	polity_by_id.clear()
	contested_ids.clear()
	for p in snap.get("polities", []):
		polity_by_id[int(p.id)] = p
	for n in snap.get("nodes", []):
		node_by_id[int(n.id)] = n
	if geometry_key!=str(data.get("seed","")) or cells.is_empty():
		geometry_key=str(data.get("seed",""))
		bake_cells()
	for w in snap.get("wars", []):
		var cid := int(w.get("contested_node", 0))
		if cid > 0:
			contested_ids[cid] = w
	queue_redraw()

func set_lens(idx: int) -> void:
	lens_index = clampi(idx, 0, LENSES.size() - 1)
	queue_redraw()

func focus_site(id:int):
	if not node_by_id.has(id):return
	var n:Dictionary=node_by_id[id]
	zoom=1.65
	target_zoom=zoom
	pan_velocity=Vector2.ZERO
	pan=Vector2(-130,0)-Vector2(float(n.x),-float(n.y))*minf(size.x/1120.0,size.y/780.0)*zoom
	queue_redraw()

func reset_camera() -> void:
	target_zoom = 1.0
	zoom=1.0
	zoom_anchor=Vector2.ZERO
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
	if not reduced:pulse_t += delta
	season_tint=season_target if reduced else season_tint.lerp(season_target,1.0-exp(-3.5*delta))
	if zoom>1.8:near=true
	elif zoom<1.58:near=false
	if zoom>1.22:medium=true
	elif zoom<1.1:medium=false
	var dirty := false
	if not get_viewport().gui_get_focus_owner() is LineEdit:
		var axis=Vector2(int(Input.is_key_pressed(KEY_A))-int(Input.is_key_pressed(KEY_D)),int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S)))
		if axis!=Vector2.ZERO:
			pan+=axis.normalized()*delta*500
			_clamp_pan()
			dirty=true
	if absf(target_zoom - zoom) > 0.002:
		var old=zoom
		zoom = target_zoom if reduced else lerpf(zoom,target_zoom,minf(1.0,delta*12.0))
		pan=(pan-zoom_anchor)*(zoom/old)+zoom_anchor
		_clamp_pan()
		dirty = true
	if not dragging and pan_velocity.length() > 1.0:
		pan += pan_velocity * delta
		pan_velocity *= pow(0.06, delta)
		_clamp_pan()
		dirty = true
	# Keep subtle river current & trade caravan animations flowing smoothly.
	if dirty or (not reduced and pulse_t>=anim_deadline):
		anim_deadline=pulse_t+1.0/18.0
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
			zoom_anchor=mb.position-size*0.5
			target_zoom = clampf(target_zoom * 1.18, 0.65, 3.0)
			_clamp_pan()
			queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_anchor=mb.position-size*0.5
			target_zoom = clampf(target_zoom / 1.18, 0.65, 3.0)
			_clamp_pan()
			queue_redraw()
		elif mb.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				dragging = true
				drag_moved = mb.button_index==MOUSE_BUTTON_MIDDLE
				press_at=mb.position
				if mb.double_click:
					focus_site(_pick_node(mb.position))
					drag_moved=true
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
			if mm.position.distance_to(press_at)>5.0:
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
		var map_size := Vector2(16,9) * minf(size.x/1120.0,size.y/780.0)*96.0*zoom
		var map_pos := (size - map_size) * 0.5 + pan
		draw_texture_rect(backdrop_tex, Rect2(map_pos, map_size), false, season_tint)
	else:
		# Soft cartographic sea grid
		var step := 64.0
		for x in range(0, int(size.x), int(step)):
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.045), 1.0)
		for y in range(0, int(size.y), int(step)):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.045), 1.0)

	# Local influence cells. The underlying geography is unchanged.
	if lens_index!=1:
		var scale_map=minf(size.x/1120.0,size.y/780.0)*zoom
		draw_set_transform(size*0.5+pan,0,Vector2.ONE*scale_map)
		for id in cells:
			var tone=_node_color(node_by_id[id])
			var alpha=0.13 if lens_index==0 else 0.24
			if medium:alpha*=0.72
			draw_colored_polygon(cells[id],Color(tone,alpha))
			if lens_index==0 and int(node_by_id[id].owner)==foreign_peer:
				draw_polyline(cells[id],Color("#d6f3e368"),1.15/scale_map,true)
		draw_set_transform(Vector2.ZERO)
	if not reduced:
		for i in 6:
			var x=fposmod(173.0*i+pulse_t*(2+i%3)+pan.x*0.15,size.x+300)-150
			var y=size.y*(0.15+fmod(i*0.42,0.72))+sin(pulse_t*0.06+i)*15
			draw_set_transform(Vector2(x,y),-0.19,Vector2(2.7,0.55))
			for j in 4:draw_circle(Vector2.ZERO,29.0+j*13,Color(0.075,0.15,0.16,0.018))
		draw_set_transform(Vector2.ZERO)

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
		var width := 1.25
		if kind.contains("River"):
			var curve=PackedVector2Array()
			var offset=(b-a).orthogonal().normalized()*minf(12.0*zoom,a.distance_to(b)*0.18)
			for segment in 13:
				var u=segment/12.0
				curve.append(a.lerp(b,u)+offset*sin(u*TAU)*sin(u*PI))
			draw_polyline(curve,Color("#cfbd8990"),5.3*zoom,true)
			draw_polyline(curve,Color("#326c74"),3.2*zoom,true)
			draw_polyline(curve,Color("#9bcdc7"),1.3*zoom,true)
			if not reduced:
				var phase=fmod(pulse_t*0.19+ei*0.33,1.0)
				if kind.contains("Upstream"):phase=1.0-phase
				var part=clampi(int(phase*12),0,11)
				draw_circle(curve[part].lerp(curve[part+1],phase*12-part),1.6,Color("#e1f2dd"))
			continue
		elif kind.contains("Sea") or kind.contains("Coast"):
			ecol = Color(0.55, 0.85, 0.95, 0.45)
			width = 1.8
		elif kind.contains("Pass") or kind.contains("Mountain"):
			ecol = Color(0.78, 0.56, 0.38, 0.55)
			width = 2.0
		if medium and not kind.contains("Sea") and not kind.contains("Coast"):
			draw_line(a,b,Color("#241e194c"),width+2.3,true)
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
			if not r.get("shipment") is Dictionary or int(r.shipment.delivered)<=0:continue
			var cu := fmod(pulse_t * 0.18 + float(ri) * 0.31, 1.0)
			var cp := p1.lerp(p2, cu)
			if medium and reliefs.has("reed_river_boat") and show_symbols:
				draw_texture_rect(reliefs["reed_river_boat"],Rect2(cp-Vector2(14,14),Vector2(28,28)),false)
			else:draw_circle(cp, 3.8, Color(0.96, 0.82, 0.38, 0.95))
			draw_circle(cp, 6.2, Color(0.96, 0.82, 0.38, 0.25))

	# 3.5 Gilded double-line cartographic border & antique compass rose
	draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color("#9d8354"), false, 2.0)
	draw_rect(Rect2(Vector2(7, 7), size - Vector2(14, 14)), Color(0.92, 0.78, 0.52, 0.35), false, 1.0)
	var font := get_theme_default_font()
	var rose_c := Vector2(57,113)
	draw_circle(rose_c, 22.0, Color(0.08, 0.12, 0.12, 0.62))
	draw_arc(rose_c, 22.0, 0.0, TAU, 32, Color("#ebc685"), 1.2)
	draw_line(rose_c + Vector2(0, -18), rose_c + Vector2(0, 18), Color("#ebc685"), 1.4)
	draw_line(rose_c + Vector2(-18, 0), rose_c + Vector2(18, 0), Color("#c1c7b8"), 1.0)
	draw_string(font, rose_c + Vector2(-4, -24), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color("#ebc685"))

	# Illustrative landmarks derived from public settlement flags, never a building count.
	if show_symbols and not reliefs.is_empty():
		for id in node_by_id:
			var n:Dictionary=node_by_id[id]
			var cap=int(polity_by_id.get(int(n.owner),{}).get("capital",0))==int(id)
			if not (cap or near or int(id)==selected_id or (medium and (n.canal or n.fort))):continue
			var sp=_world_to_screen(n.x,n.y)
			var piece="neolithic_pit_hut"
			if n.wonder:piece="jade_altar_terrace"
			elif n.fort>=2:piece="rammed_earth_wall"
			elif n.capacity_g>30000000:piece="stilt_granary"
			elif n.pottery:piece="pottery_kiln"
			elif n.canal:piece="irrigation_weir"
			elif n.fort>0:piece="palisade_tower"
			if busy.has(int(id)):piece=project_icons[int(busy[int(id)].kind)]
			if kilns.has(int(id)):piece="pottery_kiln"
			if not reliefs.has(piece):continue
			var side=clampf(zoom*35.0,31.0,68.0)
			var region=Rect2(sp+Vector2(11,-side*0.6),Vector2.ONE*side)
			draw_texture_rect(reliefs[piece],Rect2(region.position+Vector2(2,3),region.size),false,Color("#17181077"))
			draw_texture_rect(reliefs[piece],region,false,Color("#f2d598bd") if busy.has(int(id)) else Color.WHITE)
			if kilns.has(int(id)) and not reduced:
				for f in 4:
					var t=fposmod(pulse_t*0.32+f*0.25+float(id),1.0)
					draw_circle(region.get_center()+Vector2(17*t+sin(t*7)*3,-side*0.29-29*t),2.2+t*5,Color(0.95,0.89,0.8,0.42*(1-t)))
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

		if not reduced and flash_site==int(id) and pulse_t-flash_start<1.2:
			var t=(pulse_t-flash_start)/1.2
			draw_arc(sp,r+5+35*t,0,TAU,40,Color(1,0.9,0.57,1-t),3.0,true)
		if busy.has(int(id)):
			var job=busy[int(id)]
			var seasons=int(snap.plans[int(job.kind)].seasons)
			for j in seasons:
				var start=-PI/2+TAU*j/seasons
				var c=Color("#aaf5d2") if j<int(job.done) else Color("#d09754")
				if job.hold!="":c=Color("#e67752")
				draw_arc(sp,r+13,start+0.08,start+TAU/seasons-0.08,24,c,3,true)
			if job.hold!="":draw_string(font,sp+Vector2(r+12,5),"待",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#ffdfab"))
		# Pulsing crimson siege ring
		if contested_ids.has(int(id)):
			var pulse_r := r + 6.0 + sin(pulse_t * 5.0) * 3.0
			draw_arc(sp, pulse_r, 0.0, TAU, 28, Color("#ff3b30"), 2.8, true)

		# Loyalty warning halo
		if int(n.loyalty_bps) < 5500:
			draw_arc(sp, r + 3.2, 0.0, TAU, 24, Color("#f59f00"), 2.0, true)

		# Main node circle
		draw_circle(sp,r+2.2,Color("#29291d"))
		if is_sel or (int(n.owner)==foreign_peer and is_cap):
			var ink=Color("#ffdc93") if is_sel else Color("#b2f8dc")
			for k in 4:
				var a=PI*0.5*k
				draw_arc(sp,r+8,a-0.54,a+0.54,12,ink,2.2,true)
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
		if (is_cap or is_sel or is_hov or medium) and font != null:
			var label := str(p.get("name",n.name)) if is_cap and not medium and not is_sel else str(n.name)
			var fsz := 15 if is_cap or is_sel else 12
			var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			draw_rect(Rect2(sp+Vector2(-lw*0.5-5,-r-fsz-8),Vector2(lw+10,fsz+6)),Color("#162726cc"))
			draw_string(font, sp + Vector2(-lw * 0.5 + 1.0, -r - 5.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(0.06, 0.08, 0.1, 0.9))
			draw_string(font, sp + Vector2(-lw * 0.5, -r - 6.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color("#fff8e1") if is_sel or is_cap else Color("#e6edf3"))

	if font!=null and get_parent().name!="MapOrders":
		draw_string(font, Vector2(14,size.y-12),LENSES[lens_index]+" · 滚轮缩放 / 拖拽平移",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#e9ecef"))

var flash_site:=0
var flash_start:=-10.0
func flash(site:int):
	flash_site=site
	flash_start=pulse_t
	queue_redraw()

func bake_cells():
	# Implicit Voronoi half-planes clipped to a limited radius around each site.
	cells.clear()
	for id in node_by_id:
		var a=node_by_id[id]
		var origin=Vector2(a.x,-a.y)
		var polygon=PackedVector2Array()
		for i in 16:polygon.append(origin+Vector2.from_angle(TAU*i/16.0)*66.0)
		for other in node_by_id:
			if other==id:continue
			var b=node_by_id[other]
			var diff=Vector2(b.x,-b.y)-origin
			if diff.length_squared()>17424 or diff.length_squared()<0.01:continue
			var mid=origin+diff*0.5
			var clip=PackedVector2Array()
			var prev=polygon[-1]
			var d0=(prev-mid).dot(diff)
			for vertex in polygon:
				var d1=(vertex-mid).dot(diff)
				if (d0<0)!=(d1<0):
					clip.append(prev.lerp(vertex,d0/(d0-d1)))
				if d1<0:clip.append(vertex)
				d0=d1
				prev=vertex
			polygon=clip
			if polygon.size()<3:break
		if polygon.size()>=3:cells[id]=polygon
