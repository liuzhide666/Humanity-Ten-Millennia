extends Control

signal site_selected(id: String)
signal camera_changed
signal blank

const Landscape := preload("res://view/landscape.gd")
const Geometry := preload("res://view/algorithms.gd")
const Appearance := preload("res://view/appearance.gd")
const MODES := ["地理生态","人口","粮食营养","生产资源","制度组织"]
const MODE_ICONS := ["forest","people","grain","tools","institution"]
const ARCHETYPE := ["官僚原型国家","再分配酋邦","议事联盟","平等公域","混合政体"]

var world: Node3D
var view: SubViewport
var label_layer: Control
var look
var map: Dictionary
var snapshot: Dictionary = {}
var chosen := "101"
var mode := 0
var last_migrations: Array = []
var boxes: Dictionary = {}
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
var drag_size := 0.0
var mode_buttons: Array[Button] = []
var legend: Label
var details: Label

func setup(static_data: Dictionary, appearance) -> void:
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
		view.scaling_3d_scale = 0.72
	surface.add_child(view)
	view.size_changed.connect(func() -> void:
		labels_dirty = true
		scene_dirty = true)
	world = Landscape.new()
	view.add_child(world)
	world.build(map)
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
	for i: int in range(MODES.size()):
		var button := Button.new()
		button.tooltip_text = MODES[i]+"  ·  "+str(i+1)
		button.icon = look.icon(MODE_ICONS[i])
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
	mode = clampi(index, 0, 4)
	for i: int in range(mode_buttons.size()):
		mode_buttons[i].set_pressed_no_signal(i == mode)
	legend.text = MODES[mode]+"   /   "+["地形、建筑与桥为示意，不代表实体数","聚落人口 · 高亮随人口变化","谷物存量 · 高亮随仓容利用率变化",
		"工具存量 · 生产与资源账户","制度原型 · 色彩只区分类别"][mode]
	_refresh_geometry()

func choose(id: String) -> void:
	if not sites.has(id):
		return
	chosen = id
	_refresh_geometry()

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

func change_zoom(amount: float) -> void:
	desired_zoom = clampf(desired_zoom + amount, 33, 92)
	camera_changed.emit()

func reset_camera() -> void:
	desired_pan = Vector2.ZERO
	desired_zoom = 69.0
	camera_changed.emit()

func _refresh_geometry() -> void:
	if not snapshot.is_empty():
		world.apply(snapshot,mode,chosen)
		relief_clock=0.0
		relief_pending=false
		scene_dirty = true
		_update_labels()

func _process(delta: float) -> void:
	if world == null or not is_visible_in_tree():
		return
	relief_clock+=delta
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
		var screen: Vector2 = world.camera.unproject_position(origin + Vector3(0, 1.1, 0))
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
	label_layer.queue_redraw()

func _paint_overlay() -> void:
	if look == null:
		return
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

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var before:=desired_zoom
			change_zoom(-6.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 6.0)
			desired_pan=(desired_pan+(event.position-size*0.5)/maxf(size.y,1.0)*(before-desired_zoom)*Vector2(1,1.196)).clamp(Vector2(-42,-34),Vector2(42,34))
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			held = event.pressed
			if event.double_click:
				var hit:=pick(event.position)
				if hit!="":
					var center:Vector3=world.anchors[hit]
					desired_pan=Vector2(center.x,center.z)
					desired_zoom=33
					camera_changed.emit()
			if held:
				drag_size = 0.0
			elif drag_size < 4.0:
				for id: String in boxes:
					if boxes[id].rect.has_point(event.position):
						site_selected.emit(id)
						return
				for id: String in anchor_points:
					if anchor_points[id].distance_to(event.position) < 24.0:
						site_selected.emit(id)
						return
				blank.emit()
	elif event is InputEventMouseMotion and held:
		drag_size += event.relative.length()
		if drag_size >= 4.0:
			var ratio := zoom/maxf(size.y,1.0)
			desired_pan = (desired_pan - event.relative*ratio*Vector2(1,1.196)).clamp(Vector2(-42,-34),Vector2(42,34))
			camera_changed.emit()
			accept_event()

func pick(point:Vector2)->String:
	for id in boxes:
		if boxes[id].rect.has_point(point): return id
	for id in anchor_points:
		if anchor_points[id].distance_to(point)<24: return id
	return ""

func _get_tooltip(at_position:Vector2)->String:
	var id:=pick(at_position)
	if id!="":
		for a in snapshot.settlements:
			if a.id==id:
				var cap:=float(a.stocks.granary_capacity_g)
				var g:=float(a.stocks.grain_g)
				return "%s     %s 人\n谷物 %.2f 吨   ·   仓容 %s\n单击查看   /   双击聚焦"%[sites[id].label,a.population,g/1e6,"%.0f%%"%(100*g/cap) if cap>0 else "—"]
	return ""
