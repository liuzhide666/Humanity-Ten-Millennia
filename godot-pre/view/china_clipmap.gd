extends Node3D
## V4.0 7-Ring Terrain Clipmap (gl_compatibility safe, zero Terrain3D hard dependency).

const CLIPMAP_SHADER := preload("res://view/shaders/china_clipmap.gdshader")
const DEM_PATH := "res://assets/packs/china_map/dem_height.png"
const FLOW_PATH := "res://assets/packs/china_map/flow_bathymetry.png"
const RING_COUNT := 7

var _rings: Array[MeshInstance3D] = []
var _shared_mat: ShaderMaterial

func _ready() -> void:
	_shared_mat = ShaderMaterial.new()
	_shared_mat.shader = CLIPMAP_SHADER
	if ResourceLoader.exists(DEM_PATH):
		_shared_mat.set_shader_parameter("dem_tex", load(DEM_PATH))
	if ResourceLoader.exists(FLOW_PATH):
		_shared_mat.set_shader_parameter("flow_tex", load(FLOW_PATH))
	_build_rings()

func _build_rings() -> void:
	for r in range(RING_COUNT):
		var outer: float = 16.0 * pow(2.0, float(r))
		var inner: float = 0.0 if r == 0 else outer * 0.5
		var subdiv: int = maxi(8, ((28 - r * 3) / 4) * 4)
		var mesh: ArrayMesh = _build_ring_mesh(outer, inner, subdiv)
		var inst := MeshInstance3D.new()
		inst.name = "ClipmapRing_%d" % r
		inst.mesh = mesh
		inst.material_override = _shared_mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)
		_rings.append(inst)

func _build_ring_mesh(outer_span: float, inner_span: float, subdiv: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_o: float = outer_span * 0.5
	var half_i: float = inner_span * 0.5
	var cell: float = outer_span / float(subdiv)
	var steps: int = subdiv
	for iz in range(steps):
		var z0: float = -half_o + float(iz) * cell
		var z1: float = z0 + cell
		var cz: float = (z0 + z1) * 0.5
		for ix in range(steps):
			var x0: float = -half_o + float(ix) * cell
			var x1: float = x0 + cell
			var cx: float = (x0 + x1) * 0.5
			if inner_span > 0.0 and absf(cx) < half_i and absf(cz) < half_i:
				continue
			var v00 := Vector3(x0, 0.0, z0)
			var v10 := Vector3(x1, 0.0, z0)
			var v01 := Vector3(x0, 0.0, z1)
			var v11 := Vector3(x1, 0.0, z1)
			st.set_normal(Vector3.UP)
			st.add_vertex(v00)
			st.set_normal(Vector3.UP)
			st.add_vertex(v10)
			st.set_normal(Vector3.UP)
			st.add_vertex(v11)
			st.set_normal(Vector3.UP)
			st.add_vertex(v00)
			st.set_normal(Vector3.UP)
			st.add_vertex(v11)
			st.set_normal(Vector3.UP)
			st.add_vertex(v01)
	return st.commit()

func is_ring_hollow(ring_idx: int) -> bool:
	if ring_idx <= 0 or ring_idx >= _rings.size():
		return false
	var m := _rings[ring_idx].mesh as ArrayMesh
	if m == null or m.get_surface_count() == 0:
		return false
	var arrays: Array = m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var full_span: float = 16.0 * pow(2.0, float(ring_idx))
	var half_i: float = full_span * 0.25
	for i in range(0, verts.size(), 3):
		var c: Vector3 = (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
		if absf(c.x) < half_i and absf(c.z) < half_i:
			return false
	return verts.size() > 0

func set_season_phase(phase_01: float) -> void:
	if _shared_mat != null:
		_shared_mat.set_shader_parameter("season_phase", clampf(phase_01, 0.0, 1.0))

func ring_count() -> int:
	return _rings.size()
