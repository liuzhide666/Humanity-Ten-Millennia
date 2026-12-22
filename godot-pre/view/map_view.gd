extends Control

signal site_selected(id: String)
signal object_selected(site: String, kind: String)
signal camera_changed
signal blank

const Landscape := preload("res://view/landscape.gd")
const Geometry := preload("res://view/algorithms.gd")
const Appearance := preload("res://view/appearance.gd")
const CouncilMapLens := preload("res://view/council_map_lens.gd")
const IrrigationProjection := preload("res://view/irrigation_study_projection.gd")
const CouncilProjection := preload("res://view/council_map_projection.gd")
const COUNCIL_ICONS := ["compass","people","grain","field","food","layers","build","society-1","institution","knowledge","migration","history"]
const COUNCIL_KEYS := ["1","2","3","4","5","6","7","8","9","0","-","="]
const MODES := ["地理生态","人口","粮食营养","生产资源","制度组织"]
const MODE_ICONS := ["forest","people","grain","tools","institution"]
const ARCHETYPE := ["官僚原型国家","再分配酋邦","议事联盟","平等公域","混合政体"]

var world: Node3D
var view: SubViewport
var label_layer: Control
var look
var map: Dictionary
var irrigation_record:Dictionary={}
var council_members:Dictionary={}
var council: Dictionary={}:
	set(value):
		council=value
		council_members=CouncilProjection.single_site_polities(value)
		irrigation_record={} if value.is_empty() else IrrigationProjection.project(value)
		if is_instance_valid(world):world.apply_irrigation_study(irrigation_record)
		if is_instance_valid(council_lens): council_lens.observe(value)
var council_lens: CouncilMapLens
var pulse:=0.0
var pulse_site:=""
var snapshot: Dictionary = {}
var chosen := "101"
var mode := 0
var last_migrations: Array = []
var boxes: Dictionary = {}
var object_boxes: Dictionary = {}
var placements: Dictionary = {}
var anchor_points: Dictionary = {}
var sites: Dictionary = {}
var labels_clock := 0.0
var relief_clock := 0.0
var relief_pending := false
var labels_dirty := true
var pan := Vector2.ZERO
var desired_pan := Vector2.ZERO
var zoom := 69.0
var desired_zoom := 69.0
var motion := true
var scene_dirty := true
var was_moving := true
var atmosphere_time := 0.0
var travel_phase := 0.0
var held := false
var _held_map_button: int = 0
var drag_size := 0.0
var mode_buttons: Array[Button] = []
var legend: Label
var details: Label

const PROFILES:=["自适应","轻量","省电","原生"]
const DISPLAY_CONFIG:="user://river-display-v1.cfg"
var profile:=0
var automatic_scale:=1.0

func quality(level:int)->void:
	if level<0 or level>=PROFILES.size():return
	profile=level
	var container:=view.get_parent() as SubViewportContainer
	container.stretch_shrink=[1,2,3,1][level]
	view.scaling_3d_scale=automatic_scale if level==0 else 1.0
	labels_dirty=true
	scene_dirty=true

func save_quality(path:String=DISPLAY_CONFIG)->bool:
	var cfg:=ConfigFile.new()
	cfg.set_value("display","level",profile)
	return cfg.save(path)==OK

func restore_quality(path:String=DISPLAY_CONFIG)->void:
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK:return
	var value:Variant=cfg.get_value("display","level",0)
	if value is int:quality(value)

# Use actual rounded viewport dimensions, including odd window widths.
func project_map(point:Vector3)->Vector2:
	return world.camera.unproject_position(point)*size/Vector2(view.size)

func setup(static_data: Dictionary, appearance, council_workspace := false) -> void:
	map = static_data
	look = appearance
	mouse_filter = Control.MOUSE_FILTER_STOP
	var surface := SubViewportContainer.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.stretch = true
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	view = SubViewport.new()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_3d = Viewport.MSAA_DISABLED
	# Only reduce the 3D surface on CPU rasterizers. Text and all picking
	# coordinates remain at window resolution.
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if "llvmpipe" in adapter or "lavapipe" in adapter:
		automatic_scale = 0.72
	view.scaling_3d_scale=automatic_scale
	surface.add_child(view)
	view.size_changed.connect(func() -> void:
		labels_dirty = true
		scene_dirty = true)
	world = Landscape.new()
	view.add_child(world)
	world.build(map)
	if council_workspace:
		council_lens=CouncilMapLens.new()
		add_child(council_lens)
		council_lens.configure(self)
	label_layer = Control.new()
	label_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label_layer.draw.connect(_paint_overlay)
	add_child(label_layer)
	for site: Dictionary in map.sites:
		sites[site.id] = site
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	toolbar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toolbar.offset_left=18
	toolbar.offset_top=-65
	toolbar.add_theme_constant_override("separation",6)
	for i: int in range(CouncilMapLens.MODES.size() if council_workspace else MODES.size()):
		var button := Button.new()
		button.name="RiverMapMode%02d"%i
		button.tooltip_text=CouncilMapLens.TITLES[i]
		button.icon=look.icon(COUNCIL_ICONS[i])
		button.add_theme_constant_override("icon_max_width", 20)
		button.custom_minimum_size = Vector2(44, 44)
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		button.toggle_mode = true
		button.button_pressed = i == 0
		button.pressed.connect(set_mode.bind(i))
		mode_buttons.append(button)
		toolbar.add_child(button)
	var zoom_strip := HBoxContainer.new()
	add_child(zoom_strip)
	zoom_strip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	zoom_strip.offset_left=-440
	zoom_strip.offset_top=-64
	for item: Array in [["minus","缩小",8.0],["plus","放大",-8.0],["focus","回到全图",0.0]]:
		var button := Button.new()
		button.icon = look.icon(item[0])
		button.tooltip_text = item[1]
		button.add_theme_constant_override("icon_max_width", 20)
		button.custom_minimum_size = Vector2(43, 39)
		if item[2] == 0.0:
			button.pressed.connect(reset_camera)
		else:
			button.pressed.connect(change_zoom.bind(float(item[2])))
		zoom_strip.add_child(button)
	legend = Label.new()
	legend.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	legend.offset_left = 273
	legend.offset_top = -37
	legend.add_theme_font_size_override("font_size", 14)
	legend.add_theme_stylebox_override("normal",look.panel(Color("#14211fe0"),Color("#947e52"),4,7))
	legend.offset_top=-62
	legend.offset_bottom=-23
	legend.add_theme_color_override("font_shadow_color", Color("#1e1b18"))
	legend.add_theme_constant_override("shadow_offset_y", 2)
	add_child(legend)
	set_mode(0)

func set_mode(index: int) -> void:
	var isolated:=is_instance_valid(council_lens) and not council.is_empty()
	mode=clampi(index,0,(CouncilMapLens.MODES.size() if isolated else MODES.size())-1)
	for i: int in mode_buttons.size():
		var control:=mode_buttons[i]
		control.visible=isolated or i<MODES.size()
		control.set_pressed_no_signal(i==mode)
		if not control.visible: continue
		var icon_key:String=COUNCIL_ICONS[i] if isolated else MODE_ICONS[i]
		control.icon=look.icon(icon_key)
		if isolated:
			var key:String=CouncilMapLens.MODES[i]
			control.tooltip_text="%s · %s\n%s"%[CouncilMapLens.TITLES[i],COUNCIL_KEYS[i],CouncilProjection.LEGENDS[key]]
		else:
			control.tooltip_text=MODES[i]+"  ·  "+str(i+1)
	if is_instance_valid(council_lens):
		council_lens.select_mode(CouncilMapLens.MODES[mode] if isolated else "nature")
	legend.clip_text=isolated
	legend.offset_left=624 if isolated else 273
	legend.offset_right=824 if isolated else 273
	if isolated:
		legend.text=CouncilMapLens.TITLES[mode]+(" · 原型地貌" if mode==0 else " · 详见图层提示")
	else:
		legend.text = MODES[mode]+"   /   "+["地形、建筑与桥为示意，不代表实体数","聚落人口 · 高亮随人口变化","谷物存量 · 高亮随仓容利用率变化",
			"工具存量 · 生产与资源账户","制度原型 · 色彩只区分类别"][mode]
	_refresh_geometry()

func choose(id: String) -> void:
	if not sites.has(id):
		return
	chosen = id
	_refresh_geometry()

func focus_site(id: String) -> bool:
	# Explicit watchlist / home navigation changes presentation only.
	if held or not is_instance_valid(world) or not world.anchors.has(id):
		return false
	var center: Vector3=world.anchors[id]
	desired_pan=Vector2(center.x,center.z).clamp(Vector2(-42,-34),Vector2(42,34))
	choose(id)
	camera_changed.emit()
	return true

func apply_frame(frame: Dictionary) -> void:
	snapshot = frame
	# Coalesce only 3D scenery. Labels, clocks and ledger remain current.
	if relief_clock>=0.25 or int(frame.version)==0:
		_refresh_geometry()
	else:
		relief_pending=true
		_update_labels()

func apply_migration(values: Array) -> void:
	last_migrations = values
	label_layer.queue_redraw()

func acknowledge_order(site: String) -> void:
	# A confirmed native reply may pulse only a current unambiguous anchor.
	if not motion or not council_members.has(site) or not world.anchors.has(site): return
	pulse_site=site
	pulse=1.0
	label_layer.queue_redraw()

# Mirror the orthographic camera's actual tilt instead of a rounded multiplier.
func ground_offset(pixels: Vector2, span: float) -> Vector2:
	var tilt := absf(world.camera.global_basis.z.y)
	return pixels * span / maxf(size.y,1.0) * Vector2(1,1/maxf(tilt,0.01))

func bookmark(slot:int, write:bool, path:String="user://valley-camera-v1.cfg") -> bool:
	if slot < 1 or slot > 3: return false
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path) and cfg.load(path)!=OK: return false
	if write:
		cfg.set_value("camera",str(slot),Vector3(desired_pan.x,desired_pan.y,desired_zoom))
		return cfg.save(path)==OK
	var v:Variant=cfg.get_value("camera",str(slot),null)
	if typeof(v)!=TYPE_VECTOR3 or not v.is_finite(): return false
	if absf(v.x)>42 or absf(v.y)>34 or v.z<33 or v.z>92: return false
	desired_pan=Vector2(v.x,v.y)
	desired_zoom=v.z
	camera_changed.emit()
	return true

func change_zoom(amount: float) -> void:
	desired_zoom = clampf(desired_zoom + amount, 33, 92)
	camera_changed.emit()

func reset_camera() -> void:
	desired_pan = Vector2.ZERO
	desired_zoom = 69.0
	camera_changed.emit()

func _refresh_geometry() -> void:
	if not snapshot.is_empty():
		world.apply(snapshot,mode if council.is_empty() else 0,chosen)
		relief_clock=0.0
		relief_pending=false
		scene_dirty = true
		_update_labels()

func _process(delta: float) -> void:
	if world == null or not is_visible_in_tree():
		return
	relief_clock+=delta
	if pulse>0.0:
		pulse=maxf(0.0,pulse-delta)
		label_layer.queue_redraw()
	if relief_pending and relief_clock>=0.25: _refresh_geometry()
	var amount := Geometry.blend_fraction(delta, 0.061) if motion else 1.0
	var camera_moved := pan.distance_to(desired_pan) > 0.015 or absf(zoom - desired_zoom) > 0.015
	if camera_moved:
		pan = pan.lerp(desired_pan, amount)
		zoom = lerpf(zoom, desired_zoom, amount)
		world.steer(pan,zoom)
		labels_dirty = true
	# The HUD still draws each frame. Only the 3D surface is cached.
	# At rest, water motion samples at 8 Hz, with no scientific clock inputs.
	atmosphere_time += delta
	if scene_dirty or camera_moved or was_moving != motion or (motion and atmosphere_time >= 1.0/8.0):
		world.motion = motion
		world.transition(atmosphere_time)
		if motion and not last_migrations.is_empty():
			travel_phase=fposmod(travel_phase+atmosphere_time*0.28,1.0)
			label_layer.queue_redraw()
		atmosphere_time = 0.0
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		scene_dirty = false
		was_moving = motion
	labels_clock += delta
	if labels_dirty and labels_clock > 0.050:
		labels_clock = 0.0
		_update_labels()

func _metric(item: Dictionary) -> String:
	if is_instance_valid(council_lens) and not council.is_empty():
		return council_lens.caption(item.id)
	match mode:
		1: return "%s 人" % item.population
		2: return "%.1f 吨" % (float(item.stocks.grain_g) / 1000000.0)
		3: return "%.1f 工具单位" % float(item.stocks.tools_units)
		4: return ARCHETYPE[int(item.archetype)]
	return "%.0f / %.0f 公顷" % [float(item.stocks.cultivated_ha),float(item.stocks.arable_ha)]

func _update_labels() -> void:
	if not is_instance_valid(view) or view.size.x <= 2 or snapshot.is_empty():
		return
	labels_dirty = false
	var entries: Array = []
	anchor_points.clear()
	for item: Dictionary in snapshot.settlements:
		var id: String = item.id
		var origin: Vector3 = world.anchors[id]
		var screen: Vector2 = project_map(origin + Vector3(0, 1.1, 0))
		anchor_points[id] = screen
		var title: String = sites[id].label
		var line := _metric(item)
		var width := maxf(look.font("title").get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x,
			look.font("numeric").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 28.0
		if mode==0: width=look.font("title").get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28
		entries.append({"id":id,"anchor":screen,"size":Vector2(width,32 if mode==0 else 49),"priority":5000 if id == chosen else int(item.population)})
	var bounds := Rect2(Vector2(68,86), size-Vector2(84,173))
	var layout := Geometry.place_labels(entries, bounds, placements)
	boxes.clear()
	for item: Dictionary in snapshot.settlements:
		var id: String = item.id
		if layout.has(id):
			placements[id] = layout[id].slot
			boxes[id] = {"rect":layout[id].rect,"metric":_metric(item)}
	_layout_map_objects()
	label_layer.queue_redraw()

func _layout_map_objects() -> void:
	object_boxes.clear()
	if council.is_empty() or mode!=0 or zoom>48.0 or not world.districts.has(chosen):return
	if chosen==IrrigationProjection.SITE and is_instance_valid(world.irrigation_study):
		_tag_model(chosen,"irrigation",world.irrigation_study.anchor,
			IrrigationProjection.short_caption(str(irrigation_record.get("phase","unknown"))),
			"示意水利工地 · 查看本地议事进展，不改实际耕地与水量","field")
	var district:Dictionary=world.districts[chosen]
	_tag_model(chosen,"granary",district.get("granary"),"粮仓",
		"示意粮仓 · 单击查看同季本地粮账；不会建造或调粮","granary")

func _tag_model(site:String,kind:String,node: Variant,caption:String,tip:String,icon_key:String) -> void:
	# Objects use their real scene anchors. Labels cannot intercept the
	# HUD or an existing settlement/rival object label.
	if not node is Node3D or not node.is_visible_in_tree() or world.camera.is_position_behind(node.global_position): return
	var point:Vector2=project_map(node.global_position)
	var available:=Rect2(Vector2(10,70),size-Vector2(20,148))
	if not available.has_point(point): return
	var w:=maxf(90.0,look.font("title").get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+43.0)
	for offset in [Vector2(14,-43),Vector2(13,14),Vector2(-w-16,-42),Vector2(-w-18,11),Vector2(-36,-59),Vector2(-42,30),Vector2(22,43),Vector2(-w-22,-62)]:
		var tag:=Rect2(point+offset,Vector2(w,31))
		if not available.encloses(tag): continue
		var overlap:=false
		for id in boxes:
			if boxes[id].rect.grow(4).intersects(tag):
				overlap=true
				break
		if overlap: continue
		for previous in object_boxes.values():
			if previous.rect.grow(4).intersects(tag):
				overlap=true
				break
		if overlap:continue
		object_boxes[site+":"+kind]={"site":site,"kind":kind,"anchor":point,"rect":tag,
			"scope":"ILLUSTRATIVE_SCENE_OBJECT","caption":caption,"tip":tip,"icon":icon_key}
		break

func _map_object_at(position: Vector2) -> Dictionary:
	for item in object_boxes.values():
		if item.rect.has_point(position): return item
	return {}

func _paint_map_objects() -> void:
	for entry in object_boxes.values():
		var tag: Rect2=entry.rect
		var anchor: Vector2=entry.anchor
		var tint:=Color("#aebc96") if entry.kind=="irrigation" else Color("#ebc788")
		var edge:=Vector2(clampf(anchor.x,tag.position.x,tag.end.x),clampf(anchor.y,tag.position.y,tag.end.y))
		label_layer.draw_line(anchor,edge,tint,1.55,true)
		label_layer.draw_circle(anchor,3.8,tint,true,-1.0,true)
		label_layer.draw_style_box(look.panel(Color("#273024f5"),tint,4),tag)
		var icon: Texture2D=look.icon(entry.icon)
		if icon: label_layer.draw_texture_rect(icon,Rect2(tag.position+Vector2(8,7),Vector2(16,16)),false)
		label_layer.draw_string(look.font("title"),tag.position+Vector2(31,21),entry.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,tint)


func _paint_overlay() -> void:
	if look == null:
		return
	# Native adjacency and intent are only painted by their verified lenses.
	# Do not reintroduce index-based or unverified endpoints on other modes.

	if motion and pulse>0.0 and council_members.has(pulse_site) and anchor_points.has(pulse_site):
		label_layer.draw_arc(anchor_points[pulse_site],24+52*(1-pulse),0,TAU,64,Color(1,0.8,0.42,pulse),3,true)
	for route: Dictionary in last_migrations:
		if not anchor_points.has(route.from_id) or not anchor_points.has(route.to_id):
			continue
		var a: Vector2 = anchor_points[route.from_id]
		var b: Vector2 = anchor_points[route.to_id]
		var tint := Color("#e3a28e")
		label_layer.draw_dashed_line(a, b, tint, 2.1, 6.0, true, true)
		if motion and int(route.people)>0:
			label_layer.draw_circle(a.lerp(b,travel_phase),3.4,Color("#ffeab5"),true,-1.0,true)
		var d := (b - a).normalized()
		label_layer.draw_polyline(PackedVector2Array([b - d * 12 + d.orthogonal() * 5, b, b - d * 12 - d.orthogonal() * 5]), tint, 2.0, true)
		label_layer.draw_string(look.font("numeric"), (a+b)*0.5 + Vector2(7,-9), str(int(route.people)), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, tint)
	for id: String in boxes:
		var box: Rect2 = boxes[id].rect
		var active := id == chosen
		var border: Color = look.color(Appearance.IX_SELECTED if active else Appearance.IX_RULE)
		var fill: Color = Color("#473619") if active else look.color(Appearance.IX_BACKGROUND)
		fill.a = 0.91 if active else 0.66
		var anchor: Vector2 = anchor_points[id]
		var contact := Vector2(clampf(anchor.x, box.position.x, box.end.x), clampf(anchor.y, box.position.y, box.end.y))
		label_layer.draw_line(anchor, contact, border, 1.3, true)
		label_layer.draw_circle(anchor, 3.0, border, true, -1.0, true)
		label_layer.draw_style_box(look.panel(fill,border,4), box)
		label_layer.draw_rect(Rect2(box.position + Vector2(0,7),Vector2(3,box.size.y-14)),Color(sites[id].accent))
		label_layer.draw_string(look.font("title"), box.position+Vector2(12,20), sites[id].label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, look.color(Appearance.IX_TEXT))
		if mode!=0: label_layer.draw_string(look.font("numeric"), box.position+Vector2(12,38), boxes[id].metric, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, look.color(Appearance.IX_MUTED))
	_paint_map_objects()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var before:=desired_zoom
			change_zoom(-6.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 6.0)
			desired_pan=(desired_pan+ground_offset(event.position-size*0.5,before-desired_zoom)).clamp(Vector2(-42,-34),Vector2(42,34))
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			var button: int=event.button_index
			if event.pressed:
				if held: return
				held=true
				_held_map_button=button
				drag_size=0.0
				if button==MOUSE_BUTTON_LEFT and event.double_click:
					var pick_id:=pick(event.position)
					if not pick_id.is_empty():
						var center:Vector3=world.anchors[pick_id]
						desired_pan=Vector2(center.x,center.z)
						desired_zoom=33
						camera_changed.emit()
				accept_event()
				return
			if not held or button!=_held_map_button: return
			held=false
			_held_map_button=0
			# Middle is a camera gesture, including a zero-distance release.
			# Only an intentional left click can select or close the proposal.
			if button==MOUSE_BUTTON_LEFT and drag_size<4.0:
				var object:=_map_object_at(event.position)
				if not object.is_empty():
					object_selected.emit(object.site,object.kind)
				else:
					var hit:=pick(event.position)
					if hit.is_empty(): blank.emit()
					else: site_selected.emit(hit)
			accept_event()
	elif event is InputEventMouseMotion and held:
		drag_size += event.relative.length()
		if drag_size >= 4.0:
			desired_pan = (desired_pan - ground_offset(event.relative,zoom)).clamp(Vector2(-42,-34),Vector2(42,34))
			camera_changed.emit()
			accept_event()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		held=false
		_held_map_button=0
		drag_size=0.0

func pick(point:Vector2)->String:
	for id in boxes:
		if boxes[id].rect.has_point(point): return id
	for id in anchor_points:
		if anchor_points[id].distance_to(point)<24: return id
	return ""

func _get_tooltip(at_position:Vector2)->String:
	var entry:=_map_object_at(at_position)
	if not entry.is_empty():return entry.tip
	var id:=pick(at_position)
	if id!="":
		for a in snapshot.settlements:
			if a.id==id:
				if not council.is_empty():
					return "%s · Q%d   %s\n单击查看详情 / 双击聚焦"%[sites[id].label,council.quarter,
						CouncilProjection.short_observation(council_members.get(id,{}))]
				var cap:=float(a.stocks.granary_capacity_g)
				var g:=float(a.stocks.grain_g)
				return "%s     %s 人\n谷物 %.2f 吨   ·   仓容 %s\n单击查看   /   双击聚焦"%[sites[id].label,a.population,g/1e6,"%.0f%%"%(100*g/cap) if cap>0 else "—"]
	return ""
