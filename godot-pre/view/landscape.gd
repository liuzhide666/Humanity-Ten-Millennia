extends Node3D

const Assets := "res://assets/packs/neolithic_v01/"
const Geometry := preload("res://view/algorithms.gd")
const IrrigationArt := preload("res://view/irrigation_study_scene.gd")
const ValleyProps := preload("res://view/valley_lod_props.gd")
const COLORS := [Color("#a4bd8d"), Color("#d8a571"), Color("#d8c275"), Color("#83b6ac"), Color("#bca4c6")]
const ARCHETYPE := [Color("#b6886e"), Color("#b4a156"), Color("#83a9b4"), Color("#90ac81"), Color("#ad9db6")]

var sites: Dictionary = {}
var districts: Dictionary = {}
var anchors: Dictionary = {}
var noise := FastNoiseLite.new()
var config: Dictionary
var terrain_material := ShaderMaterial.new()
var ground_tint := Color.WHITE
var water_material := ShaderMaterial.new()
var canopy_material := StandardMaterial3D.new()
var field_material := StandardMaterial3D.new()
var furrow_material := StandardMaterial3D.new()
var field_mesh := BoxMesh.new()
var furrow_mesh := MultiMesh.new()
var camera := Camera3D.new()
var motion := true
var target_season := 0
var target_color := Color.WHITE
var target_water := Color("#507981")
var last_dwellings := {}
var valley_props: Node3D
var irrigation_study:IrrigationArt
var _irrigation_checked:=false
var water_near := true
var groves:=preload("res://view/river_groves.gd").new()
var rich_relief:=true
var _irrigation_visible_in_study:=false
var current_span:=70.0
var occupied: Array[Vector3] = []
var anchor_failures:=PackedStringArray()
const LOCAL_THATCH := {"101":"c69c64","102":"ad7446","103":"a7935d","104":"906344","105":"d7ab61","106":"ad9169"}
var field_tint:=Color.WHITE
var slots := {}
var terraces: Array[Vector3] = []
var wind_time := 0.0

func _reserve(p: Vector2, radius: float) -> bool:
	if absf(p.x-river_at(p.y)) < river_half(p.y)+2.0+1.5*radius:
		return false
	return _claim(p,radius)

func _reserve_bank(p:Vector2,radius:float)->bool:
	if height(p.x,p.y)<-0.66:return false
	for corner in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		var edge:Vector2=p+corner*radius
		if height(edge.x,edge.y)<-0.84:return false
	return _claim(p,radius)

func _claim(p:Vector2,radius:float)->bool:
	for disk in occupied:
		if p.distance_squared_to(Vector2(disk.x,disk.y)) < pow(radius+disk.z,2):
			return false
	occupied.append(Vector3(p.x,p.y,radius))
	return true


func _utility(base:Vector2,desired:Vector2,radius:float,label:String)->Vector2:
	# Respect earlier reservations even if a terrace changes or is constrained.
	for n in 161:
		var offset:=desired+Vector2.from_angle(n*Geometry.GOLDEN_ANGLE)*sqrt(n*0.18)
		if offset.length()+radius<=8.9 and _reserve(base+offset,radius):return offset
	anchor_failures.append(label)
	return Vector2.INF

func build(map: Dictionary) -> void:
	config = JSON.parse_string(FileAccess.get_file_as_string(Assets + "terrain.json"))
	noise.seed = int(map.visual_seed)
	noise.frequency = 0.067
	noise.fractal_octaves = 4
	for site: Dictionary in map.sites:
		sites[site.id] = site
		var source := Vector2(float(site.position[0]), float(site.position[1]))
		anchors[site.id] = Vector3(source.x, height(source.x, source.y), source.y)
	for anchor: Vector3 in anchors.values():
		terraces.append(anchor)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#2a3430")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e4e3cd")
	env.ambient_light_energy = 0.59
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-46, -34, 0)
	sunlight.light_color = Color("#fff4df")
	sunlight.light_energy = 0.70
	sunlight.shadow_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	add_child(sunlight)
	terrain_material.shader = preload("res://assets/packs/river_15/alluvium.gdshader")
	terrain_material.set_shader_parameter("meadow",preload("res://assets/packs/river_15/aerial_grass_rock.jpg"))
	terrain_material.set_shader_parameter("forest",preload("res://assets/packs/river_15/forrest_ground_01.jpg"))
	terrain_material.set_shader_parameter("bank",preload("res://assets/packs/river_15/brown_mud_leaves_01.jpg"))
	terrain_material.set_shader_parameter("rocks",preload("res://assets/packs/panorama/aerial_ground_rock.jpg"))
	terrain_material.set_shader_parameter("silt",preload("res://assets/packs/panorama/mud_cracked_dry_riverbed_002.jpg"))
	_mesh_node(self, _terrain_mesh(), terrain_material)
	water_material.shader = load(Assets + "water.gdshader")
	water_material.set_shader_parameter("richness", 1.0 if sunlight.shadow_enabled else 0.58)
	_mesh_node(self, _river_mesh(), water_material)
	canopy_material.vertex_color_use_as_albedo = true
	field_material.vertex_color_use_as_albedo = true
	field_mesh.size = Vector3(2.05, 0.12, 2.25)
	var row := BoxMesh.new()
	row.size = Vector3(0.060, 0.018, 2.05)
	furrow_material.albedo_color = Color("#4f4937")
	furrow_material.roughness = 0.95
	furrow_mesh.transform_format = MultiMesh.TRANSFORM_3D
	furrow_mesh.mesh = row
	furrow_mesh.instance_count = 7
	for stripe: int in range(furrow_mesh.instance_count):
		furrow_mesh.set_instance_transform(stripe, Transform3D(Basis.IDENTITY,
			Vector3((stripe - 3) * 0.252, 0.077, 0)))
	valley_props = ValleyProps.new()
	add_child(valley_props)
	valley_props.build_props(anchors, height, river_at, river_half, int(map.visual_seed), _reserve, _reserve_bank, _claim)
	for id: String in sites:
		_create_district(id)
	for id: String in sites:
		districts[id].trees = _make_woodland(districts[id].ring.get_parent(),anchors[id],int(id))
	add_child(groves)
	groves.grow(self,int(map.visual_seed))
	set_relief(true)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.far = 200
	steer(Vector2.ZERO, 69.0)

func apply_irrigation_study(record:Dictionary) -> void:
	# Only the isolated council creates this proxy. Main map and frozen
	# spatial data keep their original layout and actual terrain entirely.
	_irrigation_visible_in_study=not record.is_empty()
	if record.is_empty():
		if is_instance_valid(irrigation_study):
			irrigation_study.observe({})
			irrigation_study.set_near(false)
		return
	if not _irrigation_checked:
		_irrigation_checked=true
		var design:=_irrigation_plot()
		if not design.is_empty():
			irrigation_study=IrrigationArt.new()
			add_child(irrigation_study)
			irrigation_study.compose(design)
	if is_instance_valid(irrigation_study):
		irrigation_study.observe(record)
		irrigation_study.set_near(water_near)

func _irrigation_plot() -> Array[Vector3]:
	if not anchors.has("105") or not districts.has("105"):return []
	var crops:Variant=districts["105"].get("field")
	if not crops is Array or crops.is_empty():return []
	var all_buckets:Dictionary={}
	var widest:=0.0
	const CELL:=2.0
	for entry in occupied:
		var cell:=Vector2i(floori(entry.x/CELL),floori(entry.y/CELL))
		if not all_buckets.has(cell):all_buckets[cell]=[]
		all_buckets[cell].append(entry)
		widest=maxf(widest,entry.z)
	var neighbors:=ceili((widest+.82)/CELL)
	# Search around the real farm proxies, with collision cells for current
	# meshes rather than painting across reserved terraces or under woods.
	for radius in [2.35,3.1,4.4,5.4,6.5,7.5,8.4,9.2]:
		for tile in crops:
			var t:Vector3=tile.global_position
			for ray in 20:
				var pointing:=TAU*float(ray)/20.0
				var origin:Vector2=Vector2(t.x,t.z)+Vector2.from_angle(pointing)*float(radius)
				for detail_step in [0.82,0.64]:
					for yaw in [0.15,-0.45,0.96,pointing+PI*0.5,pointing]:
						var samples:Array[Vector3]=[]
						var forward:=Vector2(sin(yaw),cos(yaw))
						var across:=forward.orthogonal()
						for n in 6:
							var flat:Vector2=origin+forward*(float(detail_step)*(float(n)-2.5))+across*(sin(0.63*n)*0.24)
							var y:=height(flat.x,flat.y)
							if y<-0.45 or (not samples.is_empty() and absf(y-samples[-1].y)>.72):break
							if not _clear_waterworks_cell(flat,all_buckets,neighbors):break
							samples.append(Vector3(flat.x,y,flat.y))
						if samples.size()==6:return samples
	return []

func _clear_waterworks_cell(point:Vector2,buckets:Dictionary,radius:int)->bool:
	var center:=Vector2i(floori(point.x/2.0),floori(point.y/2.0))
	for dz in range(-radius,radius+1):
		for dx in range(-radius,radius+1):
			for disk in buckets.get(center+Vector2i(dx,dz),[]):
				if point.distance_squared_to(Vector2(disk.x,disk.y))<pow(0.82+disk.z,2):return false
	return true

func river_at(z: float) -> float:
	return 8.5 * sin(z * 0.099 + 0.38) + 0.12 * z + 1.5

func river_half(z: float) -> float:
	return 2.4 + 1.1 * smoothstep(3.0, 46.0, z) + 0.40 * sin(z * 0.33 + 0.4)

func height(x: float, z: float) -> float:
	var dist := absf(x - river_at(z))
	var bank := smoothstep(river_half(z) - 0.4, river_half(z) + 7.2, dist)
	var low := 2.1 + 1.9 * noise.get_noise_2d(x * 0.8, z * 0.8)
	var flank := smoothstep(11.0, 48.0, absf(x + 0.1 * z))
	var peak := pow(clampf((noise.get_noise_2d(x * 0.51 + 380.0, z * 0.48 - 200.0) + 0.50), 0.0, 1.2), 1.4)
	var hills := flank * (1.8 + 13.8 * peak) * (0.85 + 0.35 * sin(z * 0.051 + 1.4))
	var ridge := 1.0 - absf(noise.get_noise_2d(1.7*x+45,z*0.95-27))
	var y := lerpf(-1.42,low + hills*(0.76+0.43*ridge*ridge),bank)
	for t in terraces:
		var d2 := (x-t.x)*(x-t.x)+(z-t.z)*(z-t.z)
		if d2 < 225:
			var dry := smoothstep(1.1,3.1,dist-river_half(z))
			y = lerpf(y,t.y,dry*(1.0-smoothstep(9.0,15.0,sqrt(d2))))
	return y

func set_relief(enabled:bool)->void:
	rich_relief=enabled
	groves.visible=enabled
	terrain_material.set_shader_parameter("valley_ink",enabled)
	water_material.set_shader_parameter("valley_ink",enabled)

func _terrain_mesh() -> ArrayMesh:
	var xyz := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var triangles := PackedInt32Array()
	var palette: Dictionary = config.palette
	# Shared grid. Dense river corridor, coarse outer ridges beyond the playable valley.
	const W := 213
	const H := 169
	for iy: int in range(H):
		for ix: int in range(W):
			var x := float(ix - 106)
			x = signf(x)*(minf(absf(x),44)*0.5+clampf(absf(x)-44,0,30)+maxf(absf(x)-74,0)*4.0)
			var z := float(iy - 84)
			z = signf(z)*(minf(absf(z),64)*0.75+maxf(absf(z)-64,0)*3.0)
			var y := height(x, z)
			xyz.append(Vector3(x, y, z))
			var normal := Vector3(height(x - 0.3, z) - height(x + 0.3, z), 0.6,
				height(x, z - 0.3) - height(x, z + 0.3)).normalized()
			normals.append(normal)
			var mottled := clampf(noise.get_noise_2d(x * 1.8, z * 1.4) * 0.8 + 0.46, 0.0, 1.0)
			var tint := Color(palette.lowland).lerp(Color(palette.dry_soil), mottled * 0.76)
			var scrub := clampf((noise.get_noise_2d(x + 109.0, z - 80.0) + 0.18) * 0.8, 0.0, 0.65)
			tint = tint.lerp(Color(palette.woodland), scrub)
			tint = tint.lerp(Color(palette.ridge), smoothstep(3.4, 10.8, y) * (0.85 - normal.y * 0.3))
			var near_bank := 1.0 - smoothstep(river_half(z), river_half(z) + 4.0, absf(x - river_at(z)))
			tint = tint.lerp(Color(palette.riparian), near_bank * 0.76)
			# Soft ecological boundaries around the six illustrative anchors.
			var point := Vector3(x,y,z)
			var loess := 1.0-smoothstep(6.0,26.0,point.distance_to(anchors["102"]))
			var marsh := 1.0-smoothstep(5.0,22.0,point.distance_to(anchors["103"]))
			var alpine := 1.0-smoothstep(4.0,27.0,point.distance_to(anchors["106"]))
			tint=tint.lerp(Color("#c19560"),loess*0.61)
			tint=tint.lerp(Color("#527c68"),marsh*0.66)
			tint=tint.lerp(Color("#879460"),alpine*0.64)
			tint=tint.lerp(Color("60705a"),0.18).lerp(Color("b19a71"),smoothstep(0.12,0.52,1.0-normal.y)*0.3)
			colors.append(tint)
	for iy: int in range(H - 1):
		for ix: int in range(W - 1):
			var a := iy * W + ix
			triangles.append_array(PackedInt32Array([a, a + 1, a + W, a + 1, a + W + 1, a + W]))
	var surfaces := []
	surfaces.resize(Mesh.ARRAY_MAX)
	surfaces[Mesh.ARRAY_VERTEX] = xyz
	surfaces[Mesh.ARRAY_NORMAL] = normals
	surfaces[Mesh.ARRAY_COLOR] = colors
	surfaces[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces)
	return mesh

func _river_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment: int in range(576):
		var z := -108.0 + segment * 0.375
		var far := z + 0.375
		for sample: Vector2 in [Vector2(-1, z), Vector2(1, z), Vector2(-1, far),
				Vector2(1, z), Vector2(1, far), Vector2(-1, far)]:
			var x := river_at(sample.y) + sample.x * (river_half(sample.y) + 2.38)
			surface.set_uv(Vector2(0.5+0.5*sample.x*(river_half(sample.y)+2.38)/(river_half(sample.y)+1.45), (sample.y+49.0)/99.0))
			surface.add_vertex(Vector3(x, -0.79, sample.y))
	surface.generate_normals()
	return surface.commit()

func _create_district(id: String) -> void:
	var center: Vector3 = anchors[id]
	var plot := Node3D.new()
	plot.position = center
	add_child(plot)
	var farms: Array[MeshInstance3D] = []
	for index: int in range(5):
		var span := Vector2(-4.8 + float(index % 3) * 2.64, 3.5 + floor(index / 3.0) * 2.64)
		if id == "103":
			span.x += 3.2
		if not _reserve(Vector2(center.x,center.z)+span,1.31):
			continue
		var tile := _mesh_node(plot, field_mesh, field_material)
		tile.position = Vector3(span.x, height(center.x+span.x, center.z+span.y) - center.y + 0.10, span.y)
		tile.rotation.y = -0.15 + 0.065 * (int(id)%4) + 0.035*sin(float(index))
		farms.append(tile)
		var furrows := MultiMeshInstance3D.new()
		furrows.multimesh = furrow_mesh
		furrows.material_override = furrow_material
		tile.add_child(furrows)
	var dwellings := Node3D.new()
	plot.add_child(dwellings)
	var base := Vector2(center.x,center.z)
	var granary_at:=_utility(base,Vector2(3.4,0),1.58,id+"/silo")
	var workshop_at:=_utility(base,Vector2(1.3,-3.95),0.87,id+"/workshop")
	var quarry_at:=_utility(base,Vector2(4.2,-2.7),1.16,id+"/quarry")
	var offsets: Array[Vector2] = []
	for i in 850:
		var pos := Vector2.from_angle(i*Geometry.GOLDEN_ANGLE+int(id))*sqrt(i*0.078)
		if _reserve(base+pos,0.76 if id=="103" else 0.85):
			offsets.append(pos)
			if offsets.size()==26:
				break
	slots[id] = offsets
	_batch_houses(id,dwellings)
	var ring := TorusMesh.new()
	ring.inner_radius = 1.75
	ring.outer_radius = 1.85
	ring.rings = 24
	ring.ring_segments = 7
	var marker := _mesh_node(plot, ring, _mat(COLORS[0], true))
	marker.position.y = 0.20
	var silo_shape := CylinderMesh.new()
	silo_shape.radial_segments = 8
	silo_shape.height = 1.3
	silo_shape.top_radius = 0.77
	silo_shape.bottom_radius = 0.88
	var silo := _mesh_node(plot, silo_shape, _mat(Color("#ac9068")))
	var floor_at:=0.0
	if granary_at.is_finite():
		floor_at=height(center.x+granary_at.x,center.z+granary_at.y)-center.y
		silo.position = Vector3(granary_at.x,0.65+floor_at,granary_at.y)
	var roof := CylinderMesh.new()
	roof.radial_segments = 8
	roof.top_radius = 0.0
	roof.bottom_radius = 0.99
	roof.height = 0.65
	var cap := _mesh_node(silo, roof, _mat(Color(config.proxy_materials.thatch)))
	cap.position.y = 0.9
	var workshop := _house(plot,workshop_at if workshop_at.is_finite() else Vector2.ZERO,center,0.5,Color("#897d62"))
	var stones := Node3D.new()
	plot.add_child(stones)
	if quarry_at.is_finite():
		stones.position=Vector3(quarry_at.x-4.23,height(center.x+quarry_at.x,center.z+quarry_at.y)-center.y,quarry_at.y+2.8)
	var rock := SphereMesh.new()
	rock.radial_segments = 5
	rock.rings = 3
	rock.radius = 0.36
	rock.height = 0.5
	for j: int in range(5):
		var stone := _mesh_node(stones, rock, _mat(Color(config.palette.rock)))
		stone.position = Vector3(3.7 + (j % 3) * 0.53, 0.15 + (j % 2) * 0.095, -2.55 - floor(j / 3.0) * 0.5)
		stone.scale = Vector3(1.2, 0.8, 0.78)
	districts[id] = {"dwellings":dwellings, "field":farms, "trees":null, "ring":marker,
		"silo_ground":floor_at,"silo_ok":granary_at.is_finite(),"workshop_ok":workshop_at.is_finite(),"quarry_ok":quarry_at.is_finite(),"granary":silo, "workshop":workshop, "quarry":stones}

func _make_woodland(parent: Node3D, origin: Vector3, id: int) -> MultiMesh:
	var crown := CylinderMesh.new()
	crown.top_radius = 0.07 if id==104 else 0.35
	crown.bottom_radius = 0.59
	crown.height = 1.81 if id==104 else 1.38
	crown.radial_segments = 6
	crown.rings = 1
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = crown
	multi.instance_count = 44 if id==106 else (138 if id==104 else 94)
	var visual := RandomNumberGenerator.new()
	visual.seed = noise.seed * 13 + id
	var index := 0
	for attempt in 800:
		if index >= multi.instance_count:
			break
		var distance := 7.0 + 13.4 * sqrt(visual.randf())
		var angle := visual.randf_range(-PI, PI)
		var x := cos(angle) * distance + (2.2 if id % 2 == 0 else -2.2)
		var z := sin(angle) * distance
		var abs_z := origin.z + z
		if not _reserve(Vector2(origin.x+x,abs_z),0.78):
			continue
		var y := height(origin.x + x, abs_z) - origin.y
		var factor := visual.randf_range(0.44, 1.33)
		var pose := Transform3D(Basis.from_scale(Vector3(factor, factor * 0.97, factor)),
			Vector3(x, y + factor * (0.81 if id==104 else 0.61), z))
		multi.set_instance_transform(index, pose)
		multi.set_instance_color(index, Color("#dee6bc").lerp(Color("#799573"),visual.randf()))
		index += 1
	multi.set_meta("placed",index)
	var shade:=MultiMesh.new()
	shade.transform_format=MultiMesh.TRANSFORM_3D
	var foot:=CylinderMesh.new()
	foot.height=0.022
	foot.radial_segments=8
	foot.top_radius=0.69
	foot.bottom_radius=0.69
	shade.mesh=foot
	shade.instance_count=multi.instance_count
	for i in multi.instance_count:
		var tr:=multi.get_instance_transform(i)
		tr.origin+=Vector3(-0.22,-tr.basis.x.length()*(0.81 if id==104 else 0.61)+0.045,0.18)
		shade.set_instance_transform(i,tr)
	var shadows:=MultiMeshInstance3D.new()
	shadows.multimesh=shade
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color(0.085,0.12,0.09,0.42)
	shadows.material_override=mat
	parent.add_child(shadows)
	multi.set_meta("shade",shade)
	var rendered := MultiMeshInstance3D.new()
	rendered.multimesh = multi
	rendered.material_override = canopy_material
	parent.add_child(rendered)
	return multi

# One batch per structural part and settlement. Population only reveals a
# prefix of pre-reserved sites. Workshops keep their individual meshes.
func _batch_houses(id:String,host:Node3D)->void:
	var positions:Array=slots[id]
	if positions.is_empty():return
	var origin:Vector3=anchors[id]
	var thatch:=Color(LOCAL_THATCH[id])
	var holder:=Node3D.new()
	var pattern:=_house(holder,Vector2.ZERO,origin,0.0,thatch)
	var poses:Array[Transform3D]=[]
	for i in positions.size():
		var p:Vector2=positions[i]
		var ground:=height(origin.x+p.x,origin.z+p.y)-origin.y
		var basis:=Basis(Vector3.UP,float(i)*1.19)
		if id=="103":basis=basis.scaled(Vector3.ONE*0.89)
		poses.append(Transform3D(basis,Vector3(p.x,ground,p.y)))
	for part:MeshInstance3D in pattern.get_children():
		var batch:=MultiMeshInstance3D.new()
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.mesh=part.mesh
		instances.use_colors=part.mesh is PrismMesh
		instances.instance_count=positions.size()
		instances.visible_instance_count=0
		batch.material_override=part.material_override
		if instances.use_colors:
			var material:=batch.material_override as StandardMaterial3D
			material.albedo_color=Color.WHITE
			material.vertex_color_use_as_albedo=true
			material.vertex_color_is_srgb=true
		for i in poses.size():
			instances.set_instance_transform(i,poses[i]*part.transform)
			if instances.use_colors:
				instances.set_instance_color(i,thatch.lightened(0.025*(i%4)))
		batch.multimesh=instances
		batch.visibility_range_end=part.visibility_range_end
		batch.visibility_range_end_margin=part.visibility_range_end_margin
		host.add_child(batch)
	holder.free()

func _show_houses(host:Node3D,count:int)->void:
	for part:MultiMeshInstance3D in host.get_children():
		part.multimesh.visible_instance_count=clampi(count,0,part.multimesh.instance_count)

func _house(parent: Node3D, position: Vector2, origin: Vector3, rotation: float, roof_color: Color) -> Node3D:
	var house := Node3D.new()
	house.position = Vector3(position.x, height(origin.x + position.x, origin.z + position.y) - origin.y, position.y)
	house.rotation.y = rotation
	parent.add_child(house)
	var walls := BoxMesh.new()
	walls.size = Vector3(0.91, 0.50, 0.80)
	var corner := _mesh_node(house, walls, _mat(Color(config.proxy_materials.earth_wall)))
	corner.position.y = 0.27
	var cover := PrismMesh.new()
	cover.size = Vector3(1.24, 0.62, 1.12)
	var roof := _mesh_node(house, cover, _mat(roof_color))
	roof.position.y = 0.76
	var door := BoxMesh.new()
	door.size = Vector3(0.23, 0.38, 0.030)
	var trim := _mesh_node(house, door, _mat(Color(config.proxy_materials.wood)))
	trim.position = Vector3(0, 0.20, 0.407)
	var beam:=BoxMesh.new()
	beam.size=Vector3(0.085,0.095,1.21)
	var pole:=_mesh_node(house,beam,trim.material_override)
	pole.position.y=1.045
	var beams:=_mesh_node(house,timber_frame(),trim.material_override)
	beams.visibility_range_end=74
	beams.visibility_range_end_margin=4
	return house

func apply(snapshot: Dictionary, mode: int, chosen: String) -> void:
	var committed: Variant = snapshot.last_completed_quarter
	target_season = int(committed) % 4 if committed != null else int(snapshot.season_next)
	groves.tint(target_season)
	target_color = [Color("#dfeddf"),Color("#f0f2d1"),Color("#f6e7c3"),Color("#c8d4d4")][target_season]
	var total_climate := 0.0
	for site: Dictionary in snapshot.settlements:
		var id: String = site.id
		if not districts.has(id):
			continue
		total_climate += float(site.climate_w)
		var district: Dictionary = districts[id]
		var stocks: Dictionary = site.stocks
		var scale := clampf(sqrt(float(stocks.cultivated_ha) / 70.0), 0.24, 0.85)
		for tile: MeshInstance3D in district.field:
			tile.visible = float(stocks.cultivated_ha) > 0.0
			tile.scale = Vector3(scale, 1.0, scale)
		var forestry: MultiMesh = district.trees
		forestry.visible_instance_count = roundi(int(forestry.get_meta("placed")) * clampf(float(stocks.forest_m3) / float(snapshot.forest_capacity_m3), 0.0, 1.0))
		forestry.get_meta("shade").visible_instance_count=forestry.visible_instance_count
		district.granary.visible = district.silo_ok and int(stocks.granary_capacity_g) > 0
		var silo_scale := 0.72 + clampf(log(1.0 + int(stocks.granary_capacity_g) / 10000000.0) * 0.22, 0.0, 0.82)
		district.granary.scale = Vector3.ONE * silo_scale
		district.granary.position.y = 0.65*silo_scale + district.silo_ground
		district.workshop.visible = district.workshop_ok and float(stocks.tools_units) > 0.0
		district.quarry.visible = district.quarry_ok and float(stocks.stone_deposit_kg) > 0.0
		var count := Geometry.dwelling_count(int(site.population))
		if int(last_dwellings.get(id, -1)) != count:
			_show_houses(district.dwellings,count)
			last_dwellings[id] = count
		var marker: MeshInstance3D = district.ring
		marker.visible=chosen==id or mode!=0
		var tint: Color = COLORS[mode]
		if mode == 4:
			tint = ARCHETYPE[int(site.archetype)]
		elif mode == 1:
			tint = tint.darkened(0.43 * (1.0 - clampf(float(site.population) / 750.0, 0.0, 1.0)))
		elif mode == 2:
			tint = tint.lightened(clampf(float(stocks.grain_g) / maxf(float(stocks.granary_capacity_g), 1.0), 0.0, 1.0) * 0.33)
		marker.material_override.albedo_color = tint
	target_water = Color("#385f63").lerp(Color("#69959e"),
		clampf(total_climate / maxf(float(snapshot.settlements.size()), 1.0) - 0.25, 0.0, 1.0))

func transition(delta: float) -> void:
	if motion:
		wind_time += delta
	water_material.set_shader_parameter("flow_time",wind_time)
	valley_props.atmosphere(wind_time,ground_tint,motion)
	if is_instance_valid(irrigation_study):irrigation_study.atmosphere(wind_time,motion)
	var amount := Geometry.blend_fraction(delta, 0.42) if motion else 1.0
	var palette: Dictionary = config.palette
	ground_tint = ground_tint.lerp(target_color, amount)
	terrain_material.set_shader_parameter("season",ground_tint)
	canopy_material.albedo_color = canopy_material.albedo_color.lerp(Color(palette.canopy[target_season]), amount)
	field_tint = field_tint.lerp(Color(palette.fields[target_season]),amount)
	field_material.albedo_color=field_tint
	# One shared row mesh: shoots emerge, ripen, then return to stubble.
	var season_height:float=[0.085,0.245,0.125,0.02][target_season]
	var stalk:=furrow_mesh.mesh as BoxMesh
	var next_height:=lerpf(stalk.size.y,season_height,amount)
	if absf(next_height-stalk.size.y)>0.001:
		stalk.size.y=next_height
		for i in furrow_mesh.instance_count:
			var t:=furrow_mesh.get_instance_transform(i)
			t.origin.y=0.067+next_height*0.5
			furrow_mesh.set_instance_transform(i,t)
	var ears:Color=[Color("#849b53"),Color("#c8b453"),Color("#daaa54"),Color("#735943")][target_season]
	furrow_material.albedo_color=furrow_material.albedo_color.lerp(ears,amount)
	var old: Variant = water_material.get_shader_parameter("water_tint")
	water_material.set_shader_parameter("water_tint", old.lerp(target_water, amount) if old is Color else target_water)
	water_material.set_shader_parameter("motion", 1.0 if motion else 0.0)

func steer(pan: Vector2, span: float) -> void:
	current_span=span
	if span >= 76.0: water_near=false
	elif span <= 70.0: water_near=true
	if is_instance_valid(irrigation_study):irrigation_study.set_near(_irrigation_visible_in_study and water_near)
	var focus := Vector3(pan.x, 1.5, pan.y)
	camera.position = focus + Vector3(0, 67.0, 44.0)
	camera.look_at(focus)
	camera.size = span
	terrain_material.set_shader_parameter("close_view",1.0-smoothstep(35.0,72.0,span))
	if valley_props != null:
		valley_props.apply_lod_for_zoom(span)

func _mat(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

func _mesh_node(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	return instance

# One shared joinery mesh. All coordinates are local to the earthen wall.
var joinery: ArrayMesh
func timber_frame() -> ArrayMesh:
	if joinery!=null: return joinery
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box:=BoxMesh.new()
	for x in [-0.425,-0.15,0.15,0.425]:
		box.size=Vector3(0.052,0.5,0.068)
		surface.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(x,0.25,0.402)))
	for y in [0.41,0.49]:
		box.size=Vector3(1.04,0.045,0.06)
		surface.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(0,y,0.439)))
	for sign_x in [-1,1]:
		box.size=Vector3(0.85,0.055,0.064)
		surface.append_from(box,0,Transform3D(Basis(Vector3.BACK,-sign_x*PI/4),Vector3(sign_x*0.30,0.76,0.555)))
		for row in [0.18,0.38,0.56]:
			box.size=Vector3(0.036,0.035,1.14)
			surface.append_from(box,0,Transform3D(Basis.IDENTITY,Vector3(sign_x*row,1.085-row,0)))
	joinery=surface.commit()
	return joinery
