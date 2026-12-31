extends Control
## V4.0 China 216-Node Interactive Map View (RG8 nearest-neighbor ID map + Dual 1D LUT).
## Replaces O(N^2) GDScript Voronoi baking with O(1) GPU lookup and zero-allocation lens switches.

signal node_selected(node_id: int)
signal node_hovered(node_id: int)
signal wharf_requested(node_id: int)

const MAP_SHADER := preload("res://view/shaders/china_map_lut.gdshader")
const META_PATH := "res://assets/packs/china_map/china_216_meta.json"
const ID_TEX_PATH := "res://assets/packs/china_map/province_id_rg8.png"
const DEM_TEX_PATH := "res://assets/packs/china_map/dem_height.png"
const FLOW_TEX_PATH := "res://assets/packs/china_map/flow_bathymetry.png"

const LENS_NAMES := [
	"政区", "控制", "隐漏", "粮价", "水文",
	"关隘", "矿盐", "户籍", "儒法", "兵势",
]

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
var _dragging: bool = false
var _last_mouse: Vector2 = Vector2.ZERO
var _rect_node: ColorRect
var _time_acc: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_meta()
	_init_luts()
	_build_surface()
	set_process(true)

func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if parsed is Dictionary:
		_nodes = parsed.get("nodes", [])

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
	if ResourceLoader.exists(ID_TEX_PATH):
		var id_tex: Texture2D = load(ID_TEX_PATH)
		_mat.set_shader_parameter("province_id_tex", id_tex)
		_id_image = id_tex.get_image()
		if _id_image != null:
			_mat.set_shader_parameter("tex_size", Vector2(float(_id_image.get_width()), float(_id_image.get_height())))
	if ResourceLoader.exists(DEM_TEX_PATH):
		_mat.set_shader_parameter("dem_height_tex", load(DEM_TEX_PATH))
	if ResourceLoader.exists(FLOW_TEX_PATH):
		_mat.set_shader_parameter("flow_bathymetry_tex", load(FLOW_TEX_PATH))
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
	if _mat == null:
		return
	var pan_uv := Vector2.ZERO
	if size.x > 1.0 and size.y > 1.0:
		pan_uv = Vector2(_pan.x / size.x, _pan.y / size.y)
	_mat.set_shader_parameter("zoom_scale", _zoom)
	_mat.set_shader_parameter("pan_uv", pan_uv)

func _process(delta: float) -> void:
	_time_acc += delta
	if _mat != null:
		_mat.set_shader_parameter("time_sec", _time_acc)

func set_lens(lens_idx: int) -> void:
	_active_lens = clampi(lens_idx, 0, LENS_NAMES.size() - 1)
	if _mat != null:
		_mat.set_shader_parameter("lens_mix", 0.85 if _active_lens > 0 else 0.55)
	for raw_n: Variant in _nodes:
		if raw_n is Dictionary:
			var n: Dictionary = raw_n
			var pid: int = int(n.get("id", 0))
			var col: Color = _lens_color(n, _active_lens)
			_set_lut_pixel(_lut_fill_img, pid, col)
	if _lut_fill_tex != null:
		_lut_fill_tex.update(_lut_fill_img)

func apply_binary_delta(packet: PackedByteArray) -> int:
	if packet.size() < 16:
		return 0
	var magic: String = packet.slice(0, 8).get_string_from_ascii()
	if magic != "HTMV4BIN":
		return 0
	var count: int = packet.decode_u32(8)
	var offset: int = 16
	var applied: int = 0
	for _i in range(count):
		if offset + 32 > packet.size():
			break
		var pid: int = packet.decode_u32(offset)
		var pol: int = packet.decode_u16(offset + 4)
		var ctrl_bps: int = packet.decode_u16(offset + 6)
		offset += 32
		if _active_lens == 1:
			var t: float = clampf(float(ctrl_bps) / 10000.0, 0.0, 1.0)
			_set_lut_pixel(_lut_fill_img, pid, Color("#3B6275").lerp(Color("#E7BF73"), t))
		else:
			_set_lut_pixel(_lut_fill_img, pid, _polity_color(pol))
		applied += 1
	if applied > 0 and _lut_fill_tex != null:
		_lut_fill_tex.update(_lut_fill_img)
	return applied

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
			_zoom = clampf(_zoom * 1.15, 0.85, 6.0)
			_sync_view_uniforms()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = clampf(_zoom / 1.15, 0.85, 6.0)
			_sync_view_uniforms()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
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
		if _dragging:
			_pan = (_pan + (mm.position - _last_mouse)).clamp(Vector2(-size.x * 0.5, -size.y * 0.5), Vector2(size.x * 0.5, size.y * 0.5))
			_last_mouse = mm.position
			_sync_view_uniforms()
		else:
			var hpid: int = pick_node_at(mm.position)
			if hpid != _hovered_id:
				_hovered_id = hpid
				_refresh_state_lut()
				node_hovered.emit(hpid)

func _refresh_state_lut() -> void:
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
		Color("#8E6E46"), Color("#567468"), Color("#7D5242"), Color("#4D6C7C"),
		Color("#8C7A47"), Color("#6B5F70"), Color("#4F7358"), Color("#99614C"),
	]
	return PALETTE[absi(pol_id) % PALETTE.size()]

func _lens_color(n: Dictionary, lens: int) -> Color:
	var elev: float = clampf(float(n.get("elevation_m", 200)) / 3600.0, 0.0, 1.0)
	match lens:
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
			return _polity_color(int(n.get("initial_polity_id", 1)))
