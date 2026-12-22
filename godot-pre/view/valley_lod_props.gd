extends Node3D
## V0.1.2 Track C1: Deterministic 3D architectural & biome prop placer with zoom-band LOD hysteresis.
## Uses an isolated art_seed derived strictly from visual_seed (never reads or mutates scientific RNG V1).

const PACK_ROOT := "res://assets/packs/valley_012/models/"
const HYSTERESIS_BAND := 2.5
const Craft := preload("res://view/valley_craft.gd")
var architecture := {}

enum LodTier {
	MACRO,    # Far strategic zoom (>= 72)
	REGIONAL, # Mid zoom (38..72)
	MICRO,    # Close settlement zoom (< 38)
}

var current_tier: int = LodTier.REGIONAL
var macro_group := Node3D.new()
var regional_group := Node3D.new()
var micro_group := Node3D.new()
var loaded_scenes: Dictionary = {}
var placement_log: Array[Dictionary] = []
var batches: Dictionary = {}
var landmarks: Dictionary = {}
var swaying:Array[ShaderMaterial]=[]
var smoke:MultiMesh
var hearth:=Vector3.ZERO
var smoke_node:=MultiMeshInstance3D.new()
const WIND:=preload("res://view/bank_breeze.gdshader")

# Local offsets are measured on the same dry terraces as the stock proxies.
# Each radius includes eaves and is reserved even when a tier is hidden.
const MOTIFS := {
	"101": ["net_loft",0.17], "102": ["earth_lodge",0.28], "103": ["pile_house",-0.26],
	"104": ["stone_terrace",-0.24], "105": ["grain_racks",0.14], "106": ["shelter_yard",-0.15]
}
const SITE_RADIUS := 1.81
const OUTBUILDINGS := {
	"101": [["longhouse",-3.7,-3.3,0.18,0.66,1.65],["palisade_fence",0,-3.1,0,0.68,0.86]],
	"102": [["semi_subterranean",-3.7,-3.3,0.3,0.90,1.50],["field_terrace",-3.2,0,0.1,0.68,1.10]],
	"103": [["granary_shed",-3.7,-3.3,-0.3,0.94,1.38],["palisade_fence",0,-3.1,0,0.7,0.9]],
	"104": [["workshop",-3.7,-3.3,-0.4,0.92,1.49],["rock_ledge",-3.1,0,0.3,0.63,1.04]],
	"105": [["threshing_floor",-3.7,-3.3,0,0.73,1.65],["granary_shed",-3.1,0,0.7,0.76,1.12]],
	"106": [["round_house",-3.7,-3.3,1.2,0.93,1.4],["threshing_floor",-3.2,0,0,0.56,1.26]],
}

func build_props(anchors: Dictionary, height_fn: Callable, river_at_fn: Callable, half_fn: Callable, visual_seed: int, reserve: Callable, bank_reserve:Callable, claim: Callable = Callable()) -> void:
	add_child(macro_group)
	add_child(regional_group)
	add_child(micro_group)
	var rng := RandomNumberGenerator.new()
	rng.seed = visual_seed ^ 0x56414C4C
	# This crossing is a cartographic proxy only. Find the visible bank
	# intersections of the generated bed rather than spanning a nominal width.
	var crossing_z := -18.25
	var axis:=float(river_at_fn.call(crossing_z))
	var left:=axis
	var right:=axis
	for step in 90:
		if float(height_fn.call(left,crossing_z))>=-0.57:break
		left-=0.11
	for step in 90:
		if float(height_fn.call(right,crossing_z))>=-0.57:break
		right+=0.11
	var middle:=Vector3((left+right)*0.5,-1.07,crossing_z)
	_place_prop(regional_group,"wooden_bridge",middle,0,1.08,(right-left)/3.6)
	if anchors.has("101") and claim.is_valid():
		_build_landing(anchors["101"],height_fn,river_at_fn,claim)
	for id: String in anchors:
		var center: Vector3 = anchors[id]
		if reserve.call(Vector2(center.x,center.z),SITE_RADIUS):
			var pose := Transform3D(Basis(Vector3.UP,MOTIFS[id][1]),center)
			architecture[id] = Craft.new().compose(id,pose,SITE_RADIUS,height_fn,macro_group,micro_group)
			landmarks[id] = MOTIFS[id][0]
		for spec: Array in OUTBUILDINGS[id]:
			var point := center + Vector3(spec[1],0,spec[2])
			point.y=height_fn.call(point.x,point.z)
			if reserve.call(Vector2(point.x,point.z),spec[5]):
				_place_prop(regional_group,spec[0],point,spec[3],spec[4])
				if spec[0]=="workshop":
					hearth=point+Vector3(-0.55,1.42,0).rotated(Vector3.UP,spec[3])*float(spec[4])
		var pools := {"101":["tree_willow","grass_tuft"],"102":["rock_scree","shrub_bush"],
			"103":["tree_willow","shrub_bush"],"104":["tree_pine","rock_boulder"],
			"105":["tree_oak","rock_pebble_cluster"],"106":["grass_tuft","grass_tuft"]}
		for i in 12:
			var offset := Vector2.from_angle(rng.randf_range(0,TAU))*rng.randf_range(8.6,11.5)
			var x := center.x+offset.x
			var z := center.z+offset.y
			if reserve.call(Vector2(x,z),0.96):
				var pos := Vector3(x,height_fn.call(x,z)-0.07,z)
				_place_prop(regional_group if i%2==0 else micro_group,pools[id][i%2],pos,rng.randf_range(0,TAU),0.56)
	# Bank reeds are environmental detail, independent of any simulated flood.
	for i in 92:
		var z := rng.randf_range(-41,41)
		if absf(z-crossing_z)<1.8:continue
		var x := float(river_at_fn.call(z)) + (-1 if i%2 else 1)*(float(half_fn.call(z))+rng.randf_range(1.75,3.1))
		if bank_reserve.call(Vector2(x,z),0.46):
			_place_prop(micro_group,"reed_clump",Vector3(x,height_fn.call(x,z)-0.06,z),rng.randf_range(0,TAU),rng.randf_range(0.56,0.9))
	_commit_batches()
	_build_smoke()
	apply_lod_for_zoom(69.0)

# Locate the visible left bank at the river bend instead of assuming that
# half-width and shoreline coincide. All piles are bedded at sampled heights.
func _shore(z: float, height: Callable, river: Callable) -> float:
	var wet := float(river.call(z))
	var dry := wet-12.0
	for i in 16:
		var x := 0.5*(wet+dry)
		if float(height.call(x,z)) < -0.79:
			wet = x
		else:
			dry = x
	return 0.5*(wet+dry)

func _build_landing(site: Vector3, height: Callable, river: Callable, claim: Callable) -> void:
	var z := site.z
	var bank := Vector2(_shore(z,height,river),z)
	var dx := _shore(z+0.5,height,river)-_shore(z-0.5,height,river)
	var yaw := atan(dx)
	var center := bank+Vector2(cos(yaw),-sin(yaw))*0.64
	var radius := 1.95
	if claim.call(center,radius):
		var pose := Transform3D(Basis(Vector3.UP,yaw),Vector3(center.x,-0.39,center.y))
		architecture["quay"] = Craft.new().compose("quay",pose,radius,height,macro_group,micro_group)

func apply_lod_for_zoom(zoom: float) -> void:
	# Apply hysteresis to prevent visual flicker at zoom thresholds
	match current_tier:
		LodTier.MACRO:
			if zoom < 72.0 - HYSTERESIS_BAND:
				current_tier = LodTier.REGIONAL if zoom >= 38.0 - HYSTERESIS_BAND else LodTier.MICRO
		LodTier.REGIONAL:
			if zoom >= 72.0 + HYSTERESIS_BAND:
				current_tier = LodTier.MACRO
			elif zoom < 38.0 - HYSTERESIS_BAND:
				current_tier = LodTier.MICRO
		LodTier.MICRO:
			if zoom >= 38.0 + HYSTERESIS_BAND:
				current_tier = LodTier.MACRO if zoom >= 72.0 + HYSTERESIS_BAND else LodTier.REGIONAL

	macro_group.visible = true
	regional_group.visible = current_tier != LodTier.MACRO
	micro_group.visible = current_tier == LodTier.MICRO

func _place_prop(group:Node3D,id:String,pos:Vector3,yaw:float,factor:float,width:=-1.0)->void:
	# The import pipeline emits one mesh with named primitive materials per GLB.
	# The same mesh may be borrowed by many transforms, no per-tree nodes.
	if not batches.has(group): batches[group]={}
	if not batches[group].has(id):batches[group][id]=[]
	var basis:=Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3(width if width>0 else factor,factor,factor))
	batches[group][id].append(Transform3D(basis,pos))
	placement_log.append({"type":id,"pos":pos,"scale":factor})

func _mesh_for(id:String)->Mesh:
	if loaded_scenes.has(id):return loaded_scenes[id]
	var packed:=load(PACK_ROOT+id+".glb") as PackedScene
	if packed==null:
		push_error("Missing original "+id)
		return null
	var root:=packed.instantiate()
	var meshes:=root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D: meshes.append(root)
	if meshes.size()!=1:
		root.free()
		push_error(id+": imported mesh hierarchy changed")
		return null
	var model:=meshes[0] as MeshInstance3D
	var shape:Mesh=model.mesh
	if not model.transform.is_equal_approx(Transform3D.IDENTITY):
		push_error(id+": unhandled placement transform")
	if id in ["reed_clump","grass_tuft","shrub_bush","tree_pine","tree_oak","tree_willow"]:
		shape=shape.duplicate()
		for part in shape.get_surface_count():
			var original:=shape.surface_get_material(part) as StandardMaterial3D
			if original==null:continue
			var replacement:=ShaderMaterial.new()
			replacement.shader=WIND
			replacement.set_shader_parameter("natural_tint",original.albedo_color)
			replacement.set_shader_parameter("flex",0.021 if id.begins_with("tree") else 0.095)
			shape.surface_set_material(part,replacement)
			swaying.append(replacement)
	loaded_scenes[id]=shape
	root.free()
	return shape

func _commit_batches()->void:
	for group:Node3D in batches:
		for id:String in batches[group]:
			var shape:=_mesh_for(id)
			if shape==null:continue
			var placements:Array=batches[group][id]
			var multi:=MultiMesh.new()
			multi.transform_format=MultiMesh.TRANSFORM_3D
			multi.mesh=shape
			multi.instance_count=placements.size()
			for i:int in placements.size():multi.set_instance_transform(i,placements[i])
			var display:=MultiMeshInstance3D.new()
			display.multimesh=multi
			display.set_meta("prop",id)
			display.extra_cull_margin=0.25
			group.add_child(display)
	batches.clear()

func _build_smoke()->void:
	if hearth==Vector3.ZERO:return
	smoke=MultiMesh.new()
	smoke.transform_format=MultiMesh.TRANSFORM_3D
	smoke.use_colors=true
	var puff:=SphereMesh.new()
	puff.radius=0.5
	puff.height=1.0
	puff.radial_segments=7
	puff.rings=3
	smoke.mesh=puff
	smoke.instance_count=7
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	smoke_node.material_override=mat
	smoke_node.multimesh=smoke
	smoke_node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	micro_group.add_child(smoke_node)

func atmosphere(time:float,season:Color,moving:bool)->void:
	if current_tier==LodTier.MACRO: return
	for mat in swaying:
		mat.set_shader_parameter("breeze_clock",time)
		mat.set_shader_parameter("tint",season)
	if smoke!=null:
		smoke_node.visible=moving and current_tier==LodTier.MICRO
		if smoke_node.visible:
			for i:int in smoke.instance_count:
				var t:=fposmod(time*0.39+i/float(smoke.instance_count),1.0)
				var point:=hearth+Vector3(t*t*1.12+sin(time*1.1+t*4)*t*0.15,t*2.15,t*0.23)
				smoke.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*(0.11+t*0.64)),point))
				smoke.set_instance_color(i,Color(0.83,0.80,0.70,(1-t)*0.29))
