extends Node3D
## An original shallow race, earthen berm and pegged timber gate.
## Controller supplies shadow docket labels; mesh visibility can never enact work.
const StudyWater := preload("res://view/irrigation_study_water.gdshader")
var anchor:Node3D
var survey:Node3D
var cut:Node3D
var audited:Node3D
var water_mat:ShaderMaterial
var phase:="unknown"
var design_samples:Array[Vector3]=[]
var _near:=false

func compose(samples:Array[Vector3]) -> void:
	assert(samples.size()>=4)
	name="FanIrrigationStudy"
	design_samples.assign(samples)
	survey=Node3D.new(); survey.name="PeggedAlignment"; add_child(survey)
	cut=Node3D.new(); cut.name="BoundEarthenRace"; add_child(cut)
	audited=Node3D.new(); audited.name="RecordedGateAndWaterProxy"; add_child(audited)
	anchor=Node3D.new()
	anchor.name="IrrigationInspectAnchor"
	anchor.position=samples[1]+Vector3(0,0.22,0)
	add_child(anchor)
	var stake_transforms:Array[Transform3D]=[]
	var rope_transforms:Array[Transform3D]=[]
	var berm_transforms:Array[Transform3D]=[]
	var lined_transforms:Array[Transform3D]=[]
	var silt_transforms:Array[Transform3D]=[]
	var wet_transforms:Array[Transform3D]=[]
	var gate_transforms:Array[Transform3D]=[]
	var fill_transforms:Array[Transform3D]=[]
	for i in range(samples.size()-1):
		var a:=samples[i]
		var b:=samples[i+1]
		var forward:Vector3=(b-a).normalized()
		var normal:Vector3=Vector3(-forward.z,0,forward.x).normalized()
		for sign_value in [-1.0,1.0]:
			var side:Vector3=normal*sign_value
			if i%2==0 or i==samples.size()-2:
				for loc in [a] if i<samples.size()-2 else [a,b]:
					stake_transforms.append(_vertical(loc+side*0.61,Vector3(0.08,0.41,0.075),0.18))
			rope_transforms.append(_segment(a+side*0.61,b+side*0.61,0.032,0.021,0.24))
			berm_transforms.append(_segment(a+side*0.43,b+side*0.43,0.20,0.19,0.095))
			var shift:=side*0.49
			lined_transforms.append(_segment(a+shift,b+shift,0.12,0.105,0.20))
			if (i+int(sign_value))%2==0:
				fill_transforms.append(_vertical(a+side*0.68,Vector3(0.23,0.12,0.16),float(i)*0.71))
		silt_transforms.append(_segment(a,b,0.69,0.046,0.035))
		wet_transforms.append(_segment(a,b,0.48,0.053,0.079))
		if i==1:
			for sign_value in [-1.0,1.0]:
				gate_transforms.append(_vertical(a+normal*sign_value*0.46,Vector3(0.15,0.62,0.16),0.11))
			gate_transforms.append(_segment(a-normal*0.59,a+normal*0.59,0.11,0.14,0.56))
			gate_transforms.append(_segment(a-normal*0.36+forward*0.04,a+normal*0.36+forward*0.04,0.14,0.06,0.28))
	_batch(survey,"SurveyPegs",stake_transforms,_mat("#705033",0.91))
	_batch(survey,"PlantFiberCord",rope_transforms,_mat("#b19a63",0.98))
	_batch(cut,"PackedAlluvialEarth",berm_transforms,_mat("#8b6e50",0.96))
	_batch(cut,"PaleExcavatedSilt",silt_transforms,_mat("#655744",0.98))
	_batch(cut,"FootpathCobble",fill_transforms,_mat("#aaa08a",0.94))
	_batch(audited,"WetBankStones",lined_transforms,_mat("#807b62",0.91))
	_batch(audited,"PeggedTimberGate",gate_transforms,_mat("#66482f",0.86))
	water_mat=ShaderMaterial.new()
	water_mat.shader=StudyWater
	_batch(audited,"WaterIllustration",wet_transforms,water_mat)
	_update_visibility()

func _mat(hex:String,roughness:float) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(hex)
	mat.roughness=roughness
	return mat

func _segment(a:Vector3,b:Vector3,width:float,thickness:float,above:float) -> Transform3D:
	var align:=Basis.looking_at((b-a).normalized(),Vector3.UP)
	var dims:=Vector3(width,thickness,a.distance_to(b)+0.055)
	return Transform3D(align*Basis.from_scale(dims),(a+b)*0.5+Vector3.UP*above)

func _vertical(point:Vector3,dims:Vector3,angle:float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(dims),point+Vector3.UP*dims.y*0.48)

func _batch(parent:Node3D,caption:String,forms:Array[Transform3D],mat:Material) -> void:
	if forms.is_empty():return
	var blocks:=MultiMesh.new()
	blocks.transform_format=MultiMesh.TRANSFORM_3D
	blocks.mesh=BoxMesh.new()
	blocks.instance_count=forms.size()
	for i in forms.size():blocks.set_instance_transform(i,forms[i])
	var node:=MultiMeshInstance3D.new()
	node.name=caption
	node.multimesh=blocks
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin=0.23
	parent.add_child(node)

func observe(model:Dictionary) -> void:
	phase=str(model.get("phase","unknown"))
	_update_visibility()

func set_near(near:bool)->void:
	if near==_near:return
	_near=near
	_update_visibility()

func _update_visibility()->void:
	if not is_instance_valid(survey):return
	visible=_near
	survey.visible=phase in ["unknown","survey","reviewing"]
	cut.visible=phase in ["reviewing","reviewed"]
	audited.visible=phase=="reviewed"

func atmosphere(time:float,is_moving:bool)->void:
	if water_mat==null or not visible or phase!="reviewed":return
	water_mat.set_shader_parameter("visual_time",time)
	water_mat.set_shader_parameter("motion",1.0 if is_moving else 0.0)
