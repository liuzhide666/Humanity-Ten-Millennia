extends HBoxContainer
## V3.0 Interactive 3D Architectural Gallery & Museum Mural Hall.
## Loads all 12 real OBJ+MTL models from `res://assets/packs/v3_models/`, builds ArrayMesh surfaces,
## binds 2K PBR textures from `res://assets/packs/v2_pbr/` (with clean gl_compatibility material fallback),
## and displays curated Stage-1 historical murals.

const V3Theme := preload("res://view/v3_theme.gd")

const MAT_COLORS := {
	"rammed_earth": Color("#b89568"),
	"terracotta": Color("#bd633d"),
	"stone": Color("#9e998e"),
	"timber": Color("#7a5434"),
	"thatch": Color("#ad9456"),
	"bronze": Color("#c79947"),
	"jade_water": Color("#479e8f"),
}

const MAT_ROUGHNESS := {
	"rammed_earth": 0.90,
	"terracotta": 0.78,
	"stone": 0.82,
	"timber": 0.76,
	"thatch": 0.94,
	"bronze": 0.34,
	"jade_water": 0.28,
}

const MAT_METALLIC := {
	"bronze": 0.72,
	"jade_water": 0.12,
}

var models: Array = []
var selected_idx := 0
var yaw := 0.55
var pitch := 0.38
var cam_dist := 9.2
var auto_cam_dist := 9.2
var cam_target := Vector3(0.0, 1.55, 0.0)
var dragging := false
var last_pos := Vector2.ZERO
var auto_spin := true
var tex_cache: Dictionary = {}

var list_box: VBoxContainer
var sv: SubViewport
var cam: Camera3D
var turntable: Node3D
var title_lbl: Label
var meta_lbl: Label
var desc_lbl: Label
var pbr_status_lbl: Label
var mural_rect: TextureRect
var mural_caption_lbl: Label
var mural_idx := 0

const MURALS := [
	["res://assets/packs/v3_art/s1_pottery_kiln.jpg", "彩陶窑址与河畔聚落（公元前5500年风格）"],
	["res://assets/packs/v3_art/s1_river_barter.jpg", "石砌河港易物早市与束苇驳船"],
	["res://assets/packs/v2_art/era_splash_ancient.jpg", "初兴河谷农耕村社"],
	["res://assets/packs/v2_art/era_splash_bronze.jpg", "青铜礼乐与城邦奠基"],
]

func _ready() -> void:
	name = "器物建筑3D"
	add_theme_constant_override("separation", 12)
	_load_manifest()
	_build_ui()
	if not models.is_empty():
		_show_model(0)

func _load_manifest() -> void:
	var path := "res://assets/packs/v3_models/models_manifest.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		models = parsed.get("models", [])

func _build_ui() -> void:
	# Left column: 12 architectural exhibits + mural selector
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	left.add_theme_constant_override("separation", 6)
	add_child(left)

	var lh := Label.new()
	V3Theme.style_title(lh, 16)
	lh.text = "第一阶段 · 12 件 3D 建筑"
	left.add_child(lh)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 4)
	scroll.add_child(list_box)

	for i in range(models.size()):
		var m: Dictionary = models[i]
		var idx := i
		var b := Button.new()
		b.text = "[%d期] %s" % [int(m.get("phase", 0)), str(m.get("title", ""))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func(): _show_model(idx))
		list_box.add_child(b)

	var sep := HSeparator.new()
	left.add_child(sep)
	var mh := Label.new()
	mh.text = "博物历史长卷"
	mh.add_theme_font_size_override("font_size", 13)
	mh.add_theme_color_override("font_color", V3Theme.GOLD_BRIGHT)
	left.add_child(mh)
	mural_rect = TextureRect.new()
	mural_rect.custom_minimum_size = Vector2(236, 132)
	mural_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mural_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	left.add_child(mural_rect)
	mural_caption_lbl = Label.new()
	mural_caption_lbl.add_theme_font_size_override("font_size", 11)
	mural_caption_lbl.add_theme_color_override("font_color", V3Theme.TEXT_SAGE)
	mural_caption_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(mural_caption_lbl)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 6)
	left.add_child(mrow)
	var prev_m := Button.new()
	prev_m.text = "◀ 上幅"
	prev_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_m.pressed.connect(func():
		mural_idx = (mural_idx - 1 + MURALS.size()) % MURALS.size()
		_refresh_mural())
	mrow.add_child(prev_m)
	var next_m := Button.new()
	next_m.text = "下幅 ▶"
	next_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_m.pressed.connect(func():
		mural_idx = (mural_idx + 1) % MURALS.size()
		_refresh_mural())
	mrow.add_child(next_m)
	_refresh_mural()

	# Right column: interactive GLES3 SubViewport + placard
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	add_child(right)

	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", V3Theme.box(Color("#12191a"), V3Theme.GOLD_EDGE, 8, 4, 4, 2, true))
	right.add_child(frame)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.gui_input.connect(_on_vp_input)
	frame.add_child(svc)

	sv = SubViewport.new()
	sv.name = "Stage1ModelViewport"
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	sv.size = Vector2i(760, 440)
	sv.msaa_3d = Viewport.MSAA_2X
	svc.add_child(sv)

	# Warm museum environment (gl_compatibility safe, no shadows!)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#182122")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d8cbb5")
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, 38.0, 0.0)
	key_light.light_color = Color("#ffefd1")
	key_light.light_energy = 1.45
	key_light.shadow_enabled = false
	sv.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-18.0, -145.0, 0.0)
	rim_light.light_color = Color("#7db8ab")
	rim_light.light_energy = 0.65
	rim_light.shadow_enabled = false
	sv.add_child(rim_light)

	# Pedestal plinth disk
	var plinth := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 4.6
	cyl.bottom_radius = 4.95
	cyl.height = 0.28
	cyl.radial_segments = 48
	plinth.mesh = cyl
	plinth.position = Vector3(0.0, -0.14, 0.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color("#24302f")
	pmat.roughness = 0.72
	plinth.material_override = pmat
	sv.add_child(plinth)

	turntable = Node3D.new()
	turntable.name = "ModelTurntable"
	sv.add_child(turntable)

	cam = Camera3D.new()
	cam.fov = 38.0
	sv.add_child(cam)
	_update_cam()

	# Bottom placard with controls
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", V3Theme.box(V3Theme.CARD_BG, V3Theme.GOLD_DIM, 6, 14, 10, 1, false))
	right.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)

	var top_line := HBoxContainer.new()
	cv.add_child(top_line)
	title_lbl = Label.new()
	V3Theme.style_title(title_lbl, 18)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(title_lbl)
	var spin_btn := CheckButton.new()
	spin_btn.text = "自动旋转"
	spin_btn.button_pressed = true
	spin_btn.toggled.connect(func(on: bool): auto_spin = on)
	top_line.add_child(spin_btn)
	var rst := Button.new()
	rst.text = "复位视角"
	rst.pressed.connect(func():
		yaw = 0.55
		pitch = 0.38
		cam_dist = auto_cam_dist
		_update_cam())
	top_line.add_child(rst)

	meta_lbl = Label.new()
	V3Theme.style_numeric(meta_lbl, 12, V3Theme.GOLD_BRIGHT)
	cv.add_child(meta_lbl)
	desc_lbl = Label.new()
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_color_override("font_color", V3Theme.TEXT_PARCHMENT)
	cv.add_child(desc_lbl)
	pbr_status_lbl = Label.new()
	pbr_status_lbl.add_theme_font_size_override("font_size", 11)
	pbr_status_lbl.add_theme_color_override("font_color", V3Theme.JADE)
	cv.add_child(pbr_status_lbl)

func _refresh_mural() -> void:
	var item: Array = MURALS[mural_idx]
	var path := str(item[0])
	if ResourceLoader.exists(path):
		mural_rect.texture = load(path) as Texture2D
		mural_rect.tooltip_text = str(item[1])
		if mural_caption_lbl != null:
			mural_caption_lbl.text = str(item[1])

func _process(delta: float) -> void:
	if is_visible_in_tree() and auto_spin and not dragging:
		yaw += delta * 0.28
		_update_cam()

func _on_vp_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			dragging = mb.pressed
			last_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			cam_dist = clampf(cam_dist * 0.88, 3.8, 18.0)
			_update_cam()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			cam_dist = clampf(cam_dist * 1.12, 3.8, 18.0)
			_update_cam()
	elif event is InputEventMouseMotion and dragging:
		var mm := event as InputEventMouseMotion
		var d := mm.position - last_pos
		last_pos = mm.position
		yaw -= d.x * 0.0085
		pitch = clampf(pitch + d.y * 0.007, 0.08, 1.32)
		_update_cam()

func _update_cam() -> void:
	if cam == null:
		return
	var pos := cam_target + Vector3(
		cos(pitch) * sin(yaw) * cam_dist,
		sin(pitch) * cam_dist,
		cos(pitch) * cos(yaw) * cam_dist
	)
	cam.look_at_from_position(pos, cam_target, Vector3.UP)

func _load_texture_maybe(path: String) -> Texture2D:
	if tex_cache.has(path):
		return tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	elif FileAccess.file_exists(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var img := Image.new()
			if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		tex_cache[path] = tex
	return tex

func _asset_present(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)

func _make_material(mat_name: String, biome: String) -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = MAT_COLORS.get(mat_name, Color("#a89b84"))
	mat.roughness = float(MAT_ROUGHNESS.get(mat_name, 0.82))
	mat.metallic = float(MAT_METALLIC.get(mat_name, 0.0))
	var used_pbr := false
	# Keep jade_water as pure translucent jade color without overriding with rocky biome textures.
	if mat_name == "jade_water":
		return {"mat": mat, "pbr": false}
	var pbr_folder := ""
	if mat_name == "rammed_earth" and _asset_present("res://assets/packs/v2_pbr/rammed_earth/albedo.png"):
		pbr_folder = "res://assets/packs/v2_pbr/rammed_earth/"
	elif mat_name == "terracotta" and _asset_present("res://assets/packs/v2_pbr/terracotta/albedo.png"):
		pbr_folder = "res://assets/packs/v2_pbr/terracotta/"
	elif mat_name == "timber" and _asset_present("res://assets/packs/v2_pbr/river_timber/albedo.png"):
		pbr_folder = "res://assets/packs/v2_pbr/river_timber/"
	elif mat_name == "bronze" and _asset_present("res://assets/packs/v2_pbr/weathered_bronze/albedo.png"):
		pbr_folder = "res://assets/packs/v2_pbr/weathered_bronze/"
	elif mat_name == "stone" and _asset_present("res://assets/packs/v2_pbr/" + biome + "/albedo.png"):
		pbr_folder = "res://assets/packs/v2_pbr/" + biome + "/"
	if pbr_folder != "":
		var alb := _load_texture_maybe(pbr_folder + "albedo.png")
		if alb != null:
			mat.albedo_texture = alb
			# Avoid double-multiplying base albedo color against authored PBR albedo texture.
			mat.albedo_color = Color.WHITE
			mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
			used_pbr = true
		var nrm := _load_texture_maybe(pbr_folder + "normal.png")
		if nrm != null:
			mat.normal_enabled = true
			mat.normal_texture = nrm
			mat.normal_scale = 0.72
		var rgh := _load_texture_maybe(pbr_folder + "roughness.png")
		if rgh != null:
			mat.roughness_texture = rgh
			# Avoid double-multiplying scalar roughness against authored PBR roughness map.
			mat.roughness = 1.0
	return {"mat": mat, "pbr": used_pbr}

func _parse_obj_mesh(path: String, biome: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return {"mesh": null, "pbr": false}
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var norms: Array[Vector3] = []
	var buckets: Dictionary = {}
	var cur_mat := "rammed_earth"
	for raw_line in txt.split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with("v "):
			var p := line.split(" ", false)
			if p.size() >= 4:
				verts.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		elif line.begins_with("vt "):
			var p := line.split(" ", false)
			if p.size() >= 3:
				# Flip V for Godot top-left texture UV origin.
				uvs.append(Vector2(float(p[1]), 1.0 - float(p[2])))
		elif line.begins_with("vn "):
			var p := line.split(" ", false)
			if p.size() >= 4:
				norms.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
		elif line.begins_with("usemtl "):
			cur_mat = line.substr(7).strip_edges()
		elif line.begins_with("f "):
			var p := line.split(" ", false)
			if p.size() < 4:
				continue
			if not buckets.has(cur_mat):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				buckets[cur_mat] = st
			var st: SurfaceTool = buckets[cur_mat]
			# Reverse CCW OBJ winding to Godot 4 clockwise (CW) front-face winding while preserving outward normals.
			for i in [1, 3, 2]:
				var parts := p[i].split("/")
				var vi := int(parts[0]) - 1
				if parts.size() >= 2 and parts[1] != "":
					var ti := int(parts[1]) - 1
					if ti >= 0 and ti < uvs.size():
						st.set_uv(uvs[ti])
				if parts.size() >= 3 and parts[2] != "":
					var ni := int(parts[2]) - 1
					if ni >= 0 and ni < norms.size():
						st.set_normal(norms[ni])
				if vi >= 0 and vi < verts.size():
					st.add_vertex(verts[vi])
	var mesh := ArrayMesh.new()
	var any_pbr := false
	for mname in buckets:
		var st: SurfaceTool = buckets[mname]
		st.index()
		st.generate_tangents()
		var info := _make_material(str(mname), biome)
		if bool(info["pbr"]):
			any_pbr = true
		st.set_material(info["mat"] as Material)
		st.commit(mesh)
	return {"mesh": mesh, "pbr": any_pbr}

func _show_model(idx: int) -> void:
	if idx < 0 or idx >= models.size():
		return
	selected_idx = idx
	for c in turntable.get_children():
		turntable.remove_child(c)
		c.queue_free()
	var m: Dictionary = models[idx]
	var obj_path := "res://assets/packs/v3_models/" + str(m.get("file", ""))
	var biome := str(m.get("pbr_biome", "loess_terrace"))
	var res := _parse_obj_mesh(obj_path, biome)
	if res["mesh"] != null:
		var am := res["mesh"] as ArrayMesh
		var mi := MeshInstance3D.new()
		mi.mesh = am
		turntable.add_child(mi)
		var ab := am.get_aabb()
		cam_target = ab.get_center()
		var radius := maxf(ab.size.length() * 0.5, 2.2)
		auto_cam_dist = clampf(radius * 2.15, 6.2, 13.5)
		cam_dist = auto_cam_dist
		_update_cam()
	title_lbl.text = str(m.get("title", ""))
	meta_lbl.text = "阶段：第 %d 期 ｜ 顶点：%d ｜ 三角面：%d ｜ 对应地貌材质：%s ｜ 拖拽旋转 · 滚轮缩放" % [
		int(m.get("phase", 0)),
		int(m.get("vertices", 0)),
		int(m.get("triangles", 0)),
		biome,
	]
	desc_lbl.text = str(m.get("desc", ""))
	pbr_status_lbl.text = "材质状态：已挂载 2K PBR 贴图（albedo / normal / roughness + 切线空间）" if bool(res["pbr"]) else "材质状态：程序化博物色阶材质（CI 发布包内含完整 14 组 2K PBR 贴图集）"
