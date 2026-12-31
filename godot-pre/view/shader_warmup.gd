extends Node
## V4.0 Loading-Screen Shader Warmup Stage (1-3 hidden frustum-culled frames).
## Compiles gl_compatibility shaders during startup to eliminate first-zoom stutter.

const SHADER_PATHS := [
	"res://view/shaders/china_map_lut.gdshader",
	"res://view/shaders/jfa_border.gdshader",
	"res://view/shaders/china_clipmap.gdshader",
	"res://view/shaders/ink_mist_transition.gdshader",
]

var _warmed_count: int = 0
var _frames_left: int = 0
var _holder: Control

func begin_warmup(parent_node: Node) -> void:
	_holder = Control.new()
	_holder.name = "ShaderWarmupStage"
	_holder.modulate.a = 0.01
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.size = Vector2(4, 4)
	parent_node.add_child(_holder)
	_warmed_count = 0
	for sp: String in SHADER_PATHS:
		if not ResourceLoader.exists(sp):
			continue
		var s: Shader = load(sp)
		if s == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = s
		if s.get_mode() == Shader.MODE_SPATIAL:
			var svp := SubViewport.new()
			svp.size = Vector2i(4, 4)
			svp.render_target_update_mode = SubViewport.UPDATE_ONCE
			var cam := Camera3D.new()
			cam.position = Vector3(0.0, 0.0, 2.0)
			var mesh_inst := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(1.0, 1.0)
			mesh_inst.mesh = quad
			mesh_inst.material_override = mat
			svp.add_child(cam)
			svp.add_child(mesh_inst)
			_holder.add_child(svp)
		else:
			var cr := ColorRect.new()
			cr.size = Vector2(2, 2)
			cr.material = mat
			_holder.add_child(cr)
		_warmed_count += 1
	_frames_left = 2
	set_process(true)

func _process(_delta: float) -> void:
	if _frames_left <= 0:
		return
	_frames_left -= 1
	if _frames_left == 0 and _holder != null:
		_holder.queue_free()
		_holder = null
		set_process(false)

func warmed_shader_count() -> int:
	return _warmed_count
