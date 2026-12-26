extends PanelContainer
## Editable tabletop landmarks. They do not read or write simulation state, population,
## world positions, RNG or any authoritative interpretation of the legacy world map.
signal inspected(site: String)

const LOCATIONS := ["河湾", "黄土台地", "沼泽边缘", "山麓", "冲积扇", "高地草原"]
var picker := OptionButton.new()
var board := SubViewportContainer.new()
var scene_view := SubViewport.new()
var title := Label.new()
var caption := Label.new()
var granary: Node3D
var basin: Node3D
var materials := {}
var mesh_box := BoxMesh.new()
var focus := 6

func _ready() -> void:
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("21332d")
	skin.border_color = Color("6b745b")
	skin.set_border_width_all(1)
	skin.set_corner_radius_all(7)
	skin.set_content_margin_all(8)
	add_theme_stylebox_override("panel", skin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color("f0cc8c"))
	title.add_theme_font_size_override("font_size", 16)
	row.add_child(title)
	picker.name = "LandmarkSite"
	picker.tooltip_text = "查看位置；可用方向键选择，不消耗季度。"
	for i in LOCATIONS.size():
		picker.add_item("S%d  %s" % [i + 1, LOCATIONS[i]], i + 1)
	picker.item_selected.connect(func(i): inspected.emit(str(picker.get_item_id(i))))
	row.add_child(picker)
	caption.add_theme_color_override("font_color", Color("b4ccbd"))
	caption.add_theme_font_size_override("font_size", 12)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(caption)
	board.custom_minimum_size.y = 220
	board.size_flags_horizontal = SIZE_EXPAND_FILL
	board.stretch = true
	board.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(board)
	scene_view.name = "LandmarkViewport"
	scene_view.own_world_3d = true
	scene_view.size = Vector2i(350, 220)
	scene_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	scene_view.msaa_3d = Viewport.MSAA_2X
	scene_view.gui_disable_input = true
	board.add_child(scene_view)
	scene_view.size_changed.connect(draw_once)
	create_scene()
	observe(focus)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		draw_once()

func draw_once() -> void:
	if is_visible_in_tree() and board.visible:
		scene_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func observe(site: int) -> void:
	if site < 1 or site > LOCATIONS.size():
		return
	focus = site
	if granary == null or basin == null:
		return
	picker.select(site - 1)
	granary.visible = site == 6
	basin.visible = site == 1
	board.visible = granary.visible or basin.visible
	match site:
		6:
			title.text = "高地草原 · 风障粮仓"
			caption.text = "布局示意 · 架空仓与等高田垄，不代表模型实建量。"
		1:
			title.text = "河湾 · 浅滩木埠"
			caption.text = "布局示意 · 岸线与渡口，不代表通行量或已经交易。"
		_:
			title.text = LOCATIONS[site - 1] + " · 查看观察记录"
			caption.text = "暂无本地简景；上方示意图仍可查看已知拓扑。"
	draw_once()

func create_scene() -> void:
	var scene := Node3D.new()
	scene_view.add_child(scene)
	var environment := WorldEnvironment.new()
	var lighting := Environment.new()
	lighting.background_mode = Environment.BG_COLOR
	lighting.background_color = Color("1a302c")
	lighting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lighting.ambient_light_color = Color("bfd5c6")
	lighting.ambient_light_energy = 0.57
	environment.environment = lighting
	scene.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-57, -39, 0)
	sun.light_color = Color("fff0c9")
	sun.light_energy = 1.23
	scene.add_child(sun)
	var camera := Camera3D.new()
	camera.position = Vector3(9.0, 11.2, 15.7)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 8.3
	scene.add_child(camera)
	camera.look_at(Vector3(0.0, 0.48, 0.0))
	camera.make_current()
	granary = group(scene, "HighlandGranary")
	basin = group(scene, "RiverBendLanding")
	highland(granary)
	riverside(basin)
	batch_static_parts(granary)
	batch_static_parts(basin)

# Keep named groups independently selectable. Merge only their static siblings
# with identical finishes, once at construction, leaving no per-frame work.
func batch_static_parts(parent: Node3D) -> void:
	var batches := {}
	for child in parent.get_children():
		if child is MeshInstance3D:
			var finish: Material = child.material_override
			if not batches.has(finish):
				batches[finish] = []
			batches[finish].append(child)
		elif child is Node3D:
			batch_static_parts(child)
	for finish in batches:
		var parts: Array = batches[finish]
		if parts.size() < 2:
			continue
		var builder := SurfaceTool.new()
		for part: MeshInstance3D in parts:
			builder.append_from(part.mesh, 0, part.transform)
			part.free()
		var combined := MeshInstance3D.new()
		combined.mesh = builder.commit()
		combined.material_override = finish
		parent.add_child(combined)

func group(parent: Node3D, id: String) -> Node3D:
	var node := Node3D.new()
	node.name = id
	parent.add_child(node)
	return node

func material(clay: String) -> Material:
	if not materials.has(clay):
		var pigment := StandardMaterial3D.new()
		pigment.albedo_color = Color(clay)
		# Still, rain-darkened finish. No clock, weather feed or inferred season.
		if clay in ["714735", "946444", "375e63", "226969"]:
			pigment.roughness = 0.24
			pigment.clearcoat_enabled = true
			pigment.clearcoat = 0.52
			pigment.clearcoat_roughness = 0.16
		else:
			pigment.roughness = 0.9
		materials[clay] = pigment
	return materials[clay]

func brick(parent: Node3D, pos: Vector3, dimensions: Vector3, hue: String, rz := 0.0) -> MeshInstance3D:
	var prop := MeshInstance3D.new()
	prop.mesh = mesh_box
	prop.material_override = material(hue)
	prop.position = pos
	prop.scale = dimensions
	prop.rotation.z = rz
	parent.add_child(prop)
	return prop

func disc(parent: Node3D, pos: Vector3, diameter: float, height: float, facets: int, hue: String, taper := 1.0) -> void:
	var cut := CylinderMesh.new()
	cut.top_radius = diameter / 2.0
	cut.bottom_radius = cut.top_radius * taper
	cut.height = height
	cut.radial_segments = facets
	var prop := MeshInstance3D.new()
	prop.mesh = cut
	prop.material_override = material(hue)
	prop.position = pos
	parent.add_child(prop)

func tabletop(parent: Node3D) -> void:
	disc(parent, Vector3(0, -0.63, 0), 9.2, 0.46, 10, "514437", 0.92)
	disc(parent, Vector3(0, -0.34, 0), 9.15, 0.20, 10, "9b7856", 1.0)

func highland(parent: Node3D) -> void:
	tabletop(parent)
	disc(parent, Vector3(0, -0.17, 0), 9.16, 0.19, 10, "71805a")
	disc(parent, Vector3(-1.15, 0.02, -0.72), 5.1, 0.74, 9, "9b8160", 1.25)
	disc(parent, Vector3(-1.15, 0.44, -0.72), 5.06, 0.12, 9, "a2a477")
	var crop := group(parent, "ContourFields")
	for i in range(6):
		var position := Vector3(1.2 + 0.26 * i, -0.05, 1.05 + 0.15 * i)
		var dimension := Vector3(0.15, 0.10, 3.0 - 0.17 * i)
		var line := brick(crop, position, dimension, "c4aa6e" if i % 2 else "5a704c")
		line.rotation.y = -0.42
	var house := group(parent, "StiltGranary")
	house.position = Vector3(-1.03, 0.48, -0.92)
	house.rotation.y = -0.23
	brick(house, Vector3(0, 0.60, 0), Vector3(1.85, 0.18, 1.38), "6d4837")
	for x in [-0.77, 0.77]:
		for z in [-0.55, 0.55]:
			brick(house, Vector3(x, 0.35, z), Vector3(0.15, 0.70, 0.18), "49382c")
	brick(house, Vector3(0, 0.98, 0), Vector3(1.66, 0.68, 1.23), "b58154")
	for i in range(8):
		var x := -0.73 + 0.20 * i
		brick(house, Vector3(x, 0.97, 0.624), Vector3(0.035, 0.76, 0.028), "72543a")
	brick(house, Vector3(0.23, 0.92, 0.661), Vector3(0.53, 0.49, 0.068), "4e3526")
	for sign_value in [-1, 1]:
		var side := float(sign_value)
		var angle := -side * 0.50
		brick(house, Vector3(side * 0.52, 1.53, 0), Vector3(1.24, 0.14, 1.56), "b29b5f", angle)
		for i in range(9):
			var rib := -0.73 + 0.18 * i
			brick(house, Vector3(side * 0.51, 1.61, rib), Vector3(1.23, 0.04, 0.058),
				"887244" if i % 2 else "d3b982", angle)
	brick(house, Vector3(0, 1.83, 0), Vector3(0.15, 0.13, 1.65), "745a37")
	for i in range(4):
		brick(house, Vector3(0.22, 0.08 + 0.13 * i, 1.34 - 0.15 * i),
			Vector3(0.52, 0.14, 0.24), "746044")
	# Cross ties, protruding beam ends and a dark lintel against the straw.
	for z in [-0.53, 0.53]:
		brick(house, Vector3(0, 0.48, z), Vector3(2.06, 0.15, 0.15), "714735")
		for x in [-0.96, 0.96]:
			brick(house, Vector3(x, 0.48, z), Vector3(0.16, 0.11, 0.12), "cb9658")
	brick(house, Vector3(0.23, 1.18, 0.72), Vector3(0.77, 0.085, 0.11), "714735")
	for y in [0.79, 1.08]:
		brick(house, Vector3(0.23, y, 0.71), Vector3(0.45, 0.05, 0.05), "ba824d")
	brick(house, Vector3(0.23, 0.93, 0.71), Vector3(0.47, 0.05, 0.045), "ba824d", 0.63)
	disc(parent, Vector3(-1.04, 0.504, -0.89), 2.23, 0.008, 10, "70734d")
	var windbreak := group(parent, "Windbreak")
	windbreak.position = Vector3(-2.75, 0.5, -0.44)
	windbreak.rotation.y = 0.22
	for i in range(6):
		brick(windbreak, Vector3(0, 0.38, -1.0 + i * 0.40), Vector3(0.12, 0.82, 0.11), "63442d")
	for y in [0.28, 0.60]:
		brick(windbreak, Vector3(0.055, y, 0), Vector3(0.08, 0.19, 2.28), "ad824d")
	for i in range(5):
		disc(parent, Vector3(-1.95 + i * 0.38, -0.02, 1.91 + 0.11 * i),
			0.49 if i % 2 else 0.32, 0.31 if i % 2 else 0.17, 6, "8e866d", 1.42)
	for x in [1.76, 2.39, 2.81]:
		pine(parent, Vector3(x, -0.075, -1.78 + (x - 2.3) * 0.69), 1.45 if x == 2.39 else 1.05)

func pine(parent: Node3D, foot: Vector3, h: float) -> void:
	disc(parent, foot + Vector3.UP * 0.24, 0.13, 0.48, 6, "614332")
	for i in range(3):
		disc(parent, foot + Vector3.UP * (0.28 + h * (0.22 + 0.23 * i)), 0.07,
			h * 0.55, 7, ["274d42", "39634b", "588358"][i], h * (9.2 - 1.4 * i))

func riverside(parent: Node3D) -> void:
	tabletop(parent)
	var water := group(parent, "ShallowRiver")
	disc(water, Vector3(0, -0.17, 0), 9.16, 0.19, 10, "226969")
	# These irregular shelves and quiet foam marks are static material highlights, not observed flow.
	disc(parent, Vector3(-1.71, -0.08, -0.49), 4.49, 0.26, 9, "b4a47e")
	disc(parent, Vector3(-1.86, 0.06, -0.51), 4.20, 0.18, 9, "7d9465")
	disc(parent, Vector3(2.31, -0.09, 0.62), 3.26, 0.23, 8, "b29875")
	disc(parent, Vector3(2.42, 0.025, 0.60), 2.91, 0.16, 8, "95a178")
	for i in range(8):
		var strip := brick(water, Vector3(-0.30 + (i % 3) * 0.25, -0.065, -2.69 + i * 0.70),
			Vector3(0.25 + (i % 3) * 0.065, 0.012, 0.034), "a5c7ad" if i % 2 else "70ac9e")
		strip.rotation.y = -0.36
	for i in range(6):
		var glint := brick(water, Vector3(-1.45 + 0.52 * i, -0.065, 2.71 + 0.27 * (i % 3)),
			Vector3(0.47, 0.012, 0.055), "90c8b7" if i % 2 else "5caba1")
		glint.rotation.y = -0.33
	for x in [2.05, 2.55, 3.06]:
		pine(parent, Vector3(x, 0.104, 0.13 + (x - 2.5) * 0.68), 1.35 if x == 2.55 else 0.91)
	for i in range(3):
		disc(parent, Vector3(2.04 + i * 0.43, 0.14, 1.18 + i * 0.06),
			0.46 if i == 1 else 0.29, 0.32 if i == 1 else 0.2, 6, "858371", 1.32)
	var dock := group(parent, "TimberLanding")
	dock.position = Vector3(-0.42, 0.0, 1.04)
	dock.rotation.y = -0.55
	for i in range(11):
		brick(dock, Vector3(i * 0.17 - 0.40, 0.20, 0), Vector3(0.152, 0.11, 0.98),
			"714735" if i % 2 else "946444")
	for z in [-0.33, 0.33]:
		brick(dock, Vector3(0.46, 0.09, z), Vector3(1.96, 0.11, 0.14), "54362a")
	for x in [-0.39, 0.47, 1.30]:
		for z in [-0.42, 0.42]:
			disc(dock, Vector3(x, 0.20, z), 0.14, 0.68, 7, "4b3326")
			disc(dock, Vector3(x, 0.44, z), 0.17, 0.065, 7, "dec18c")
			disc(dock, Vector3(x, 0.54, z), 0.14, 0.02, 7, "bc8754")
	brick(dock, Vector3(0.45, 0.36, -0.42), Vector3(1.91, 0.083, 0.08), "946444")
	var shed := group(parent, "BankShelter")
	shed.position = Vector3(-2.26, 0.13, -0.72)
	for x in [-0.52, 0.52]:
		for z in [-0.36, 0.36]:
			brick(shed, Vector3(x, 0.49, z), Vector3(0.10, 0.97, 0.10), "735542")
	brick(shed, Vector3(0, 0.99, 0), Vector3(1.23, 0.14, 0.96), "9f8d55", -0.11)
	for z in [-0.36, 0.36]:
		brick(shed, Vector3(0, 0.86, z), Vector3(1.38, 0.11, 0.11), "553528", -0.11)
	for i in range(6):
		brick(shed, Vector3(0, 1.07, -0.46 + i * 0.18), Vector3(1.31, 0.055, 0.06), "e0b976", -0.11)
	disc(shed, Vector3(0, 0.024, 0), 1.36, 0.008, 8, "556b4a")
	for k in range(4):
		var x := -2.83 + k * 0.38
		var z := 0.94 + k * 0.075
		disc(parent, Vector3(x, 0.20, z), 0.27, 0.11, 7, "979986")

