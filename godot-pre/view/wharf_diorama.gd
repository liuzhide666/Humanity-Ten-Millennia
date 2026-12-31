extends Node3D
## V4.0 Origin-Reset Local 3D River Wharf Diorama (eliminates float32 Z-fighting).
## Displays uncompressed .glb modular structures + grounded mineral contact AO.

const MODELS_DIR := "res://assets/packs/v3_models/"
const DEFAULT_PROPS := [
	{"file": "stilt_granary.glb", "pos": Vector3(-3.2, 0.0, -1.8), "rot_y": 0.25},
	{"file": "stone_quay_dock.glb", "pos": Vector3(0.0, 0.0, 2.2), "rot_y": 0.0},
	{"file": "reed_river_boat.glb", "pos": Vector3(2.8, 0.0, 3.6), "rot_y": -0.45},
	{"file": "pottery_kiln.glb", "pos": Vector3(4.0, 0.0, -2.0), "rot_y": -0.60},
	{"file": "liangzhu_jade_altar.glb", "pos": Vector3(-0.2, 0.0, -5.2), "rot_y": 0.0},
]

var _loaded_props: int = 0
var _focus_node_id: int = 1001
var _orbit_yaw: float = 0.55
var _orbit_pitch: float = -0.42
var _orbit_dist: float = 12.5
var _cam: Camera3D

func _ready() -> void:
	_setup_lighting_and_ground()
	_setup_camera()
	_load_wharf_props()

func _setup_lighting_and_ground() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.78, 0.52, 0.0)
	sun.light_energy = 1.15
	sun.light_color = Color("#F5ECDC")
	sun.shadow_enabled = false
	sun.name = "Afternoon"
	add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(28.0, 24.0)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#e5cfab")
	gm.albedo_texture = load("res://assets/packs/river_15/aerial_grass_rock.jpg")
	gm.uv1_scale = Vector3(3, 3, 1)
	gm.roughness = 0.90
	gm.metallic = 0.0
	ground.material_override = gm
	add_child(ground)

	var water := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(28.0, 8.0)
	water.mesh = wm
	water.position = Vector3(0.0, 0.02, 5.2)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#3F6A6E")
	wmat.roughness = 0.72
	wmat.metallic = 0.0
	water.material_override = wmat
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("#1b312f")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("#e0e7eb")
	sky.environment.ambient_light_energy = 0.48
	add_child(sky)
	add_child(water)

func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.current = true
	_cam.near = 0.2
	_cam.far = 160.0
	add_child(_cam)
	_apply_orbit()

func _load_wharf_props() -> void:
	_loaded_props = 0
	for p: Dictionary in DEFAULT_PROPS:
		var path: String = MODELS_DIR + str(p["file"])
		if not ResourceLoader.exists(path):
			continue
		var res: Resource = load(path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				var n3: Node3D = inst
				n3.position = p["pos"]
				n3.rotation.y = float(p["rot_y"])
				add_child(n3)
				_loaded_props += 1

func focus_settlement(node_id: int) -> void:
	_focus_node_id = node_id
	_orbit_yaw = 0.45 + float(node_id % 7) * 0.12
	_apply_orbit()

func orbit(delta_yaw: float, delta_pitch: float, zoom_factor: float = 1.0) -> void:
	_orbit_yaw += delta_yaw
	_orbit_pitch = clampf(_orbit_pitch + delta_pitch, -1.15, -0.18)
	_orbit_dist = clampf(_orbit_dist * zoom_factor, 6.0, 28.0)
	_apply_orbit()

func _apply_orbit() -> void:
	if _cam == null:
		return
	var x: float = cos(_orbit_pitch) * sin(_orbit_yaw) * _orbit_dist
	var y: float = -sin(_orbit_pitch) * _orbit_dist
	var z: float = cos(_orbit_pitch) * cos(_orbit_yaw) * _orbit_dist
	_cam.position = Vector3(x, y, z)
	_cam.look_at(Vector3(0.0, 0.8, 0.0), Vector3.UP)

func prop_count() -> int:
	return _loaded_props
