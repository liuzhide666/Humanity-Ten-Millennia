extends Node
## 5-Pass Relative-Offset R8G8 Jump Flood Algorithm (JFA) Border Compositor.
## Recomputes only on dirty quarters (frontier change / river diversion).

const JFA_SHADER := preload("res://view/shaders/jfa_border.gdshader")
const PASS_STEPS := [16.0, 8.0, 4.0, 2.0, 1.0]

var _width: int = 1024
var _height: int = 512
var _dirty: bool = true
var _last_pass_count: int = 0
var _pass_viewports: Array[SubViewport] = []
var _pass_materials: Array[ShaderMaterial] = []

func mark_dirty() -> void:
	_dirty = true

func is_dirty() -> bool:
	return _dirty

func build_seed_image(id_img: Image) -> Image:
	var w: int = mini(_width, id_img.get_width())
	var h: int = mini(_height, id_img.get_height())
	var seed := Image.create(w, h, false, Image.FORMAT_RG8)
	seed.fill(Color(1.0, 1.0, 0.0, 1.0)) # far neutral offset (+127)
	var sx: float = float(id_img.get_width()) / float(w)
	var sy: float = float(id_img.get_height()) / float(h)
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var c: Color = id_img.get_pixel(int(x * sx), int(y * sy))
			var cr: Color = id_img.get_pixel(int((x + 1) * sx), int(y * sy))
			var cd: Color = id_img.get_pixel(int(x * sx), int((y + 1) * sy))
			if c.r != cr.r or c.g != cr.g or c.r != cd.r or c.g != cd.g:
				seed.set_pixel(x, y, Color(128.0 / 255.0, 128.0 / 255.0, 0.0, 1.0))
	return seed

func clear_pipeline() -> void:
	for vp: SubViewport in _pass_viewports:
		if is_instance_valid(vp):
			vp.queue_free()
	_pass_viewports.clear()
	_pass_materials.clear()

func build_ping_pong_pipeline(seed_tex: Texture2D) -> Texture2D:
	clear_pipeline()
	var inv_res := Vector2(1.0 / float(_width), 1.0 / float(_height))
	var prev_tex: Texture2D = seed_tex
	for step_val in PASS_STEPS:
		var vp := SubViewport.new()
		vp.size = Vector2i(_width, _height)
		vp.transparent_bg = false
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var m := ShaderMaterial.new()
		m.shader = JFA_SHADER
		m.set_shader_parameter("prev_jfa_tex", prev_tex)
		m.set_shader_parameter("inv_resolution", inv_res)
		m.set_shader_parameter("step_px", step_val)
		m.set_shader_parameter("is_final_composite", false)
		var rect := ColorRect.new()
		rect.size = Vector2(float(_width), float(_height))
		rect.material = m
		vp.add_child(rect)
		add_child(vp)
		_pass_viewports.append(vp)
		_pass_materials.append(m)
		prev_tex = vp.get_texture()
	var final_mat := ShaderMaterial.new()
	final_mat.shader = JFA_SHADER
	final_mat.set_shader_parameter("prev_jfa_tex", prev_tex)
	final_mat.set_shader_parameter("inv_resolution", inv_res)
	final_mat.set_shader_parameter("is_final_composite", true)
	_pass_materials.append(final_mat)
	_last_pass_count = PASS_STEPS.size()
	_dirty = false
	return prev_tex

func create_pass_materials(seed_tex: Texture2D) -> Array[ShaderMaterial]:
	build_ping_pong_pipeline(seed_tex)
	return _pass_materials

func get_pass_viewport_count() -> int:
	return _pass_viewports.size()

func get_last_pass_count() -> int:
	return _last_pass_count

func _exit_tree() -> void:
	clear_pipeline()
