extends Node3D
## V4.0 Origin-Reset Local 3D River Wharf Diorama (eliminates float32 Z-fighting).
## Displays uncompressed .glb modular structures + grounded mineral contact AO.

const MODELS_DIR := "res://assets/packs/v3_models/"
const DEFAULT_PROPS := [
	{"file": "stilt_granary.glb", "pos": Vector3(-3.75, 0.03, -1.8), "rot_y": 0.25},
	{"file": "stone_quay_dock.glb", "pos": Vector3(-1.05, 0.03, 1.35), "rot_y": 0.0},
	{"file": "reed_river_boat.glb", "pos": Vector3(2.55, -0.08, 4.10), "rot_y": -0.45},
	{"file": "pottery_kiln.glb", "pos": Vector3(3.35, 0.03, -0.55), "rot_y": -0.60},
	{"file": "liangzhu_jade_altar.glb", "pos": Vector3(0.6, 0.03, -3.85), "rot_y": 0.0},
]

var _loaded_props: int = 0
var _focus_node_id: int = 1001
var _orbit_yaw: float = 0.55
var _orbit_pitch: float = -0.64
var _orbit_dist: float = 12.2
var _cam: Camera3D

func _ready() -> void:
	_setup_lighting_and_ground()
	_setup_camera()
	_load_wharf_props()

func _setup_lighting_and_ground() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.78, 0.52, 0.0)
	sun.light_energy = 0.82
	sun.light_color = Color("#F5ECDC")
	sun.shadow_enabled = false
	sun.name = "Afternoon"
	add_child(sun)

	# Raised round wooden plinth. Each bank strip shares the same shore curve.
	plinth("Walnut",7.4,-0.52,0.55,Color("#38251c"))
	plinth("Brass",7.43,-0.25,0.055,Color("#b98b46"))
	plinth("Lake",7.34,-0.16,0.20,Color("#244c51"))
	bank_mesh()
	scatter_bank()
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("#142d2b")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("#e0d9c3")
	sky.environment.ambient_light_energy = 0.30
	add_child(sky)

func plinth(title,r,y,h,tint):
	var ring=CylinderMesh.new()
	ring.radial_segments=96
	ring.top_radius=r
	ring.bottom_radius=r
	ring.height=h
	var mesh=MeshInstance3D.new()
	mesh.name=title
	mesh.mesh=ring
	mesh.position.y=y
	var mat=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=0.58
	mesh.material_override=mat
	add_child(mesh)

func shore(x):
	return 1.41+0.44*sin(1.45*x)+0.15*sin(2.94*x)

func bank_mesh():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius=7.34
	for i in 144:
		var points=[]
		for j in 2:
			var a=PI*(float(i+j)/144.0-0.5)
			var x=radius*sin(a)
			var span=radius*cos(a)
			var z=minf(shore(x),span)
			points.append([Vector3(x,0.025,-span),Vector3(x,0.025,z),Vector3(x,-0.08,minf(z+0.25,span))])
		for k in 2:
			for v in [points[0][k],points[0][k+1],points[1][k],points[1][k],points[0][k+1],points[1][k+1]]:
				st.set_normal(Vector3.UP)
				st.set_color(Color("#9d9875") if k==0 else Color("#b29a72"))
				st.set_uv(Vector2(v.x,v.z)*0.23)
				st.add_vertex(v)
	var mat=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.emission_enabled=true
	mat.emission=Color("#443921")
	mat.emission_energy_multiplier=0.54
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture=preload("res://assets/packs/river_15/aerial_grass_rock.jpg")
	var earth=MeshInstance3D.new()
	earth.mesh=st.commit()
	earth.material_override=mat
	add_child(earth)

func scatter_bank():
	# Three instanced meshes for stones, reeds and reflected light.
	var rng=RandomNumberGenerator.new()
	rng.seed=41519
	for i in 3:
		var instances=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_colors=true
		instances.mesh=BoxMesh.new() if i==2 else PrismMesh.new()
		instances.instance_count=[95,145,58][i]
		var material=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		for j in instances.instance_count:
			var x=rng.randf_range(-6.72,6.72)
			if x>-2.9 and x<0.75:x+=3.7
			var z=shore(x)
			var pos=Vector3(x,0.04,z+rng.randf_range(-0.06,0.22))
			var scale_v=Vector3(0.33,0.18,0.36)
			var c=Color("#857761")
			if i==1:
				pos+=Vector3(0.0,0.12,-0.21)
				scale_v=Vector3(0.06,0.48,0.055)
				c=Color("#a39245")
			elif i==2:
				x=rng.randf_range(-6.2,6.2)
				pos=Vector3(x,-0.052,rng.randf_range(2.35,sqrt(48.0-x*x)))
				scale_v=Vector3(0.54,0.008,0.035)
				c=Color("#82a59c")
			var basis=Basis(Vector3.UP,rng.randf_range(-0.1,0.1) if i==2 else rng.randf_range(-2,2))
			instances.set_instance_transform(j,Transform3D(basis.scaled(scale_v*rng.randf_range(0.54,1.24)),pos))
			instances.set_instance_color(j,c.darkened(rng.randf_range(0.0,0.42)))
		var cluster=MultiMeshInstance3D.new()
		cluster.multimesh=instances
		cluster.material_override=material
		add_child(cluster)

func finish_model(model):
	var tones={"timber":"#64432f","stone":"#968671","thatch":"#b38a42","terracotta":"#a3492b","jade_cong":"#367266","rammed_earth":"#a47e55","jade_water":"#28514f","bronze":"#937348"}
	var materials={}
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var base=part.get_active_material(i)
			if not base or not tones.has(base.resource_name):continue
			var key=base.resource_name
			if not materials.has(key):
				var mat=StandardMaterial3D.new()
				mat.albedo_color=Color(tones[key])
				mat.roughness=0.74
				if key in ["stone","rammed_earth","timber","thatch"]:
					mat.emission_enabled=true
					mat.emission=mat.albedo_color
					mat.emission_energy_multiplier=0.43
					mat.albedo_color=mat.albedo_color.lightened(0.22)
					mat.albedo_texture=preload("res://assets/packs/river_15/brown_mud_leaves_01.jpg")
					mat.uv1_triplanar=true
					mat.uv1_scale=Vector3.ONE*0.35
				# The GLB includes a rectangular patch of water, separate from the boat.
				if key=="jade_water":
					mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.albedo_color=Color.TRANSPARENT
					mat.disable_receive_shadows=true
				materials[key]=mat
			part.set_surface_override_material(i,materials[key])

func _setup_camera() -> void:
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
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
				n3.scale=Vector3.ONE*[0.69,0.64,0.68,0.77,0.56][_loaded_props]
				finish_model(n3)
				n3.rotation.y = float(p["rot_y"])
				add_child(n3)
				_loaded_props += 1

func focus_settlement(node_id: int) -> void:
	_focus_node_id = node_id
	_orbit_yaw = 0.22 + float(node_id % 7) * 0.047
	_apply_orbit()

func orbit(delta_yaw: float, delta_pitch: float, zoom_factor: float = 1.0) -> void:
	_orbit_yaw += delta_yaw
	_orbit_pitch = clampf(_orbit_pitch + delta_pitch, -1.15, -0.18)
	_orbit_dist = clampf(_orbit_dist * zoom_factor, 6.0, 28.0)
	_apply_orbit()

func _apply_orbit() -> void:
	if _cam == null:
		return
	# Orthographic zoom keeps the brass rim in frame at the default scale.
	var target := Vector3(0.0, 0.64, 0.0)
	var direction := Vector3(cos(_orbit_pitch)*sin(_orbit_yaw), -sin(_orbit_pitch), cos(_orbit_pitch)*cos(_orbit_yaw))
	_cam.size = _orbit_dist
	_cam.position = target + direction * 24.0
	_cam.look_at(target, Vector3.UP)

func prop_count() -> int:
	return _loaded_props
