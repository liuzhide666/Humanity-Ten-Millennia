extends Control
## V4.0 China 216-Node Interactive Map View (RG8 nearest-neighbor ID map + Dual 1D LUT).
## Replaces O(N^2) GDScript Voronoi baking with O(1) GPU lookup and zero-allocation lens switches.

signal node_selected(node_id: int)
signal pointer_moved(at: Vector2)
signal node_hovered(node_id: int)
signal wharf_requested(node_id: int)

const MAP_SHADER := preload("res://view/shaders/china_map_lut.gdshader")
const META_PATH := "res://assets/packs/china_map/china_216_meta.json"
const ID_TEX_PATH := "res://assets/packs/china_map/province_id_rg8.png"
const DEM_TEX_PATH := "res://assets/packs/china_map/dem_height.png"
const FLOW_TEX_PATH := "res://assets/packs/china_map/flow_bathymetry.png"

const LENS_NAMES := ["政区", "控制", "存粮", "户口", "高程", "关隘", "矿盐", "津渡", "地方钱库", "仓储"]
var capacities := {}
var labels: Control
var landscape := false
var mini
var current: Dictionary = {}
var by_id: Dictionary = {}
var polities: Array = []
var motion := true
var detail := 1
var elapsed := 0.0

var _nodes: Array = []
var _id_image: Image
var _lut_fill_img: Image
var _lut_state_img: Image
var _lut_fill_tex: ImageTexture
var _lut_state_tex: ImageTexture
var _mat: ShaderMaterial
var _selected_id: int = 1001
var _hovered_id: int = 0
var _active_lens: int = 0
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _last_size := Vector2.ZERO
var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO
var _rect_node: ColorRect
var _time_acc: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents=true
	mini=preload("res://front/village_view.gd").new()
	add_child(mini)
	_load_meta()
	_init_luts()
	_build_surface()
	labels = preload("res://front/place_names.gd").new()
	add_child(labels)
	resized.connect(_sync_view_uniforms)
	mouse_exited.connect(_leave)
	set_lens(0)

func _leave():
	_hovered_id = 0
	_refresh_state_lut()
	node_hovered.emit(0)

func quality(level: int, animate: bool):
	detail = clampi(level, 0, 2)
	motion = animate
	_mat.set_shader_parameter("detail", detail)
	set_process(motion and detail != 0)
	update_miniature()

func update_miniature():
	if by_id.has(_selected_id):
		mini.sync_view(by_id[_selected_id],int(capacities.get(str(_selected_id),0)),_zoom,detail)
	if labels:labels.queue_redraw()

func inspect_site(id):
	if not by_id.has(id):return
	_zoom=5.25
	focus(id,true)

func spin(direction):
	mini.spin(direction)
	labels.queue_redraw()

func set_landscape(enable):
	landscape=enable
	_mat.set_shader_parameter("lens_mix",0.0 if landscape else (.73 if _active_lens>0 else .34))
	labels.queue_redraw()


func focus(pid: int, center := false):
	if not by_id.has(pid): return
	_selected_id = pid
	if center:
		var n: Dictionary = by_id[pid]
		_pan = (Vector2(0.5,0.5) - Vector2(n.u,n.v)) * size
		_zoom = maxf(_zoom, 2.1)
		_sync_view_uniforms()
	_refresh_state_lut()
	node_selected.emit(pid)

func zoom_at(at: Vector2, factor: float):
	var old := _zoom
	_zoom = clampf(_zoom * factor, 1.0, 6.0)
	_pan += (at - size * 0.5) * (1.0 / _zoom - 1.0 / old)
	_sync_view_uniforms()

func camera_state() -> Dictionary:
	return {"zoom":_zoom,"center":_pan/size} if size.x>0 and size.y>0 else {}

func restore_camera(camera):
	if camera.is_empty() or size.x<=0 or size.y<=0:return
	_zoom=clampf(camera.zoom,1.0,6.0)
	_last_size=size
	_pan=camera.center*size
	_sync_view_uniforms()

func reset_view():
	_zoom = 1.0
	_pan = Vector2.ZERO
	_sync_view_uniforms()

func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if parsed is Dictionary:
		_nodes = parsed.get("nodes", [])
		polities = parsed.get("initial_polities", [])
		for n in _nodes: by_id[int(n.id)] = n

func _init_luts() -> void:
	_lut_fill_img = Image.create(256, 16, false, Image.FORMAT_RGBA8)
	_lut_state_img = Image.create(256, 16, false, Image.FORMAT_RGBA8)
	_lut_fill_img.fill(Color(0.65, 0.53, 0.36, 1.0))
	_lut_state_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	for raw_n: Variant in _nodes:
		if raw_n is Dictionary:
			var n: Dictionary = raw_n
			var pid: int = int(n.get("id", 0))
			var pol: int = int(n.get("initial_polity_id", 1))
			_set_lut_pixel(_lut_fill_img, pid, _polity_color(pol))
	_lut_fill_tex = ImageTexture.create_from_image(_lut_fill_img)
	_lut_state_tex = ImageTexture.create_from_image(_lut_state_img)

func _build_surface() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = MAP_SHADER
	_mat.set_shader_parameter("paper_tex", preload("res://assets/packs/river_15/brown_mud_leaves_01.jpg"))
	if ResourceLoader.exists(ID_TEX_PATH):
		var id_tex: Texture2D = load(ID_TEX_PATH)
		_mat.set_shader_parameter("province_id_tex", id_tex)
		_id_image = id_tex.get_image()
		if _id_image != null:
			_mat.set_shader_parameter("tex_size", Vector2(float(_id_image.get_width()), float(_id_image.get_height())))
	_mat.set_shader_parameter("relief_tex", preload("res://assets/packs/shanhe/relief.webp"))
	_mat.set_shader_parameter("lut_fill_tex", _lut_fill_tex)
	_mat.set_shader_parameter("lut_state_tex", _lut_state_tex)
	_sync_view_uniforms()
	_rect_node = ColorRect.new()
	_rect_node.material = _mat
	_rect_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect_node)
	_refresh_state_lut()

func _sync_view_uniforms() -> void:
	if _hovered_id: _leave()
	update_miniature()
	if _mat == null:
		return
	var pan_uv := Vector2.ZERO
	if size.x > 1.0 and size.y > 1.0:
		if _last_size.x>0 and _last_size.y>0 and size!=_last_size:
			_pan *= size / _last_size
		_last_size=size
		var bound := size * 0.5
		_pan = _pan.clamp(-bound, bound)
		pan_uv = _pan / size
	_mat.set_shader_parameter("zoom_scale", _zoom)
	_mat.set_shader_parameter("pan_uv", pan_uv)

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	elapsed += delta
	if elapsed < 1.0 / (30.0 if detail == 2 else 15.0): return
	_time_acc += elapsed
	elapsed = 0.0
	if _mat != null:
		_mat.set_shader_parameter("time_sec", _time_acc)

func set_lens(lens_idx: int) -> void:
	_active_lens = clampi(lens_idx, 0, LENS_NAMES.size() - 1)
	if _mat != null:
		set_landscape(false)
	for raw_n: Variant in _nodes:
		if raw_n is Dictionary:
			var n: Dictionary = raw_n
			var pid: int = int(n.get("id", 0))
			var col: Color = _lens_color(n, _active_lens)
			col.a=float(current.get(pid,{}).get("pol",n.initial_polity_id))/255.0
			_set_lut_pixel(_lut_fill_img, pid, col)
	if _lut_fill_tex != null:
		_lut_fill_tex.update(_lut_fill_img)

func apply_binary_delta(packet: PackedByteArray) -> int:
	if packet.size() < 16:
		return 0
	var magic: String = packet.slice(0, 8).get_string_from_ascii()
	if magic != "HTMV4BIN":
		return 0
	var count := packet.decode_u32(8)
	if packet.decode_u32(12) != 1 or count > by_id.size() or packet.size() != 16 + 32*count:
		return 0
	var incoming := {}
	for i in count:
		var off := 16 + 32*i
		var pid := packet.decode_u32(off)
		if not by_id.has(pid) or incoming.has(pid): return 0
		var pol := packet.decode_u16(off+4)
		var ctrl := packet.decode_u16(off+6)
		if pol < 1 or pol > polities.size() or ctrl > 10000: return 0
		if packet.decode_s64(off+8)<0 or packet.decode_s64(off+16)<0:return 0
		incoming[pid] = {"pol":pol, "control":ctrl, "pop":packet.decode_s64(off+8),
			"grain":packet.decode_s64(off+16), "coin":packet.decode_s64(off+24)}
	for pid in incoming:
		current[pid] = incoming[pid]
		var swatch=_lens_color(by_id[pid],_active_lens)
		swatch.a=float(incoming[pid].pol)/255.0
		_set_lut_pixel(_lut_fill_img,pid,swatch)
	if count > 0: _lut_fill_tex.update(_lut_fill_img)
	update_miniature()
	return count

func pick_node_at(local_pos: Vector2) -> int:
	if _id_image == null or size.x <= 1.0 or size.y <= 1.0:
		return 0
	var screen_uv := Vector2(local_pos.x / size.x, local_pos.y / size.y)
	var pan_uv := Vector2(_pan.x / size.x, _pan.y / size.y)
	var uv: Vector2 = (screen_uv - Vector2(0.5, 0.5)) / maxf(_zoom, 0.1) + Vector2(0.5, 0.5) - pan_uv
	if uv.x < 0.0 or uv.x >= 1.0 or uv.y < 0.0 or uv.y >= 1.0:
		return 0
	var px: int = clampi(int(uv.x * _id_image.get_width()), 0, _id_image.get_width() - 1)
	var py: int = clampi(int(uv.y * _id_image.get_height()), 0, _id_image.get_height() - 1)
	var c: Color = _id_image.get_pixel(px, py)
	return int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0/1.15)
		elif mb.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
			_dragging = mb.pressed
			if _dragging: _leave()
			_last_mouse = mb.position
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var pid: int = pick_node_at(mb.position)
			if pid > 0:
				_selected_id = pid
				_refresh_state_lut()
				node_selected.emit(pid)
				if mb.double_click:
					wharf_requested.emit(pid)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _dragging and mm.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
			_pan = (_pan + (mm.position - _last_mouse)/_zoom).clamp(Vector2(-size.x * 0.5, -size.y * 0.5), Vector2(size.x * 0.5, size.y * 0.5))
			_last_mouse = mm.position
			_sync_view_uniforms()
		else:
			pointer_moved.emit(mm.position)
			var hpid: int = pick_node_at(mm.position)
			if hpid != _hovered_id:
				_hovered_id = hpid
				_refresh_state_lut()
				node_hovered.emit(hpid)

func _refresh_state_lut() -> void:
	update_miniature()
	if _lut_state_img == null or _lut_state_tex == null:
		return
	_lut_state_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	if _selected_id > 0:
		_set_lut_pixel(_lut_state_img, _selected_id, Color(1.0, 0.0, 0.0, 1.0))
	if _hovered_id > 0:
		var prev: Color = _lut_state_img.get_pixel(_hovered_id % 256, _hovered_id / 256)
		_set_lut_pixel(_lut_state_img, _hovered_id, Color(prev.r, 1.0, prev.b, 1.0))
	_lut_state_tex.update(_lut_state_img)

func _set_lut_pixel(img: Image, pid: int, col: Color) -> void:
	if pid <= 0 or pid >= 4096:
		return
	img.set_pixel(pid % 256, pid / 256, col)

func _polity_color(pol_id: int) -> Color:
	const PALETTE := [
		Color("#997344"), Color("#287965"), Color("#b55734"), Color("#416991"),
		Color("#8C7A47"), Color("#6B5F70"), Color("#4F7358"), Color("#99614C"),
	]
	var c: Color = PALETTE[absi(pol_id) % PALETTE.size()]
	return c if pol_id <= 8 else c.lightened(0.32)

func _lens_color(n: Dictionary, lens: int) -> Color:
	var elev: float = clampf(float(n.get("elevation_m", 200)) / 3600.0, 0.0, 1.0)
	var d: Dictionary = current.get(int(n.id), {})
	if d.is_empty() and lens in [1,2,3,8]: return Color("#75736c")
	match lens:
		1: return Color("#3B6275").lerp(Color("#E7BF73"),d.control/10000.0)
		2: return Color("#b5573e").lerp(Color("#498f83"),clampf(d.grain/32000000.0,0,1))
		3: return Color("#45516e").lerp(Color("#f2c569"),clampf(d.pop/900.0,0,1))
		7: return Color("#70bbb7") if n.is_river_port else Color("#806e55")
		8: return Color("#544457").lerp(Color("#f6c77e"),clampf(d.coin/1200.0,0,1))
		9:
			var cap = capacities.get(str(int(n.id)),0)
			if cap <= 0 or d.is_empty(): return Color("#79766d")
			if d.grain > cap: return Color("#ffc46d")
			return Color("#9c4536").lerp(Color("#4ba590"),clampf(float(d.grain)/cap,0,1))
		4:
			return Color("#3A6970").lerp(Color("#A8875A"), elev)
		5:
			return Color("#C24938") if bool(n.get("is_pass", false)) else Color("#7A7362")
		6:
			if bool(n.get("is_mine", false)):
				return Color("#6E7B64")
			if bool(n.get("is_saltern", false)):
				return Color("#EAE0C8")
			return Color("#7E725E")
		_:
			return _polity_color(int(d.get("pol",n.initial_polity_id)))
