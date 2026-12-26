extends Node3D
## A visual understory on hills beyond the reserved habitation discs.
## One isolated stream. No extra trees are counted in the world accounts.
var centres:=PackedVector3Array()
var batches:=0
var leaves:=StandardMaterial3D.new()
var needles:=StandardMaterial3D.new()

func grow(world:Node3D,seed_id:int)->void:
	name="RiversideGroves"
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id^0x574f4f44
	var pockets:={}
	var covered:={}
	for mark in world.occupied:
		var tile:=Vector2i(floori(mark.x/3.0),floori(mark.y/3.0))
		for j in range(-1,2):
			for i in range(-1,2):
				var key:=tile+Vector2i(i,j)
				if not covered.has(key):covered[key]=[]
				covered[key].append(mark)
	for i in 220:
		var x:=rng.randf_range(-62,62)
		var z:=rng.randf_range(-48,48)
		var high:bool=absf(x)>26
		if x>1 and z< -7 and not high:continue
		for n in rng.randi_range(5,18):
			var p:=Vector2(x+rng.randfn(0,2.3),z+rng.randfn(0,1.35))
			var bank:=absf(p.x-world.river_at(p.y))-float(world.river_half(p.y))
			if bank<3.5 or (bank>9.0 and not high and i%4!=0):continue
			var h:float=world.height(p.x,p.y)
			if h<0.04 or h>9.7:continue
			var site_clear:=true
			for a in world.anchors.values():
				if p.distance_squared_to(Vector2(a.x,a.z))<94.0:site_clear=false;break
			if not site_clear:continue
			var tile:=Vector2i(floori(p.x/3.0),floori(p.y/3.0))
			for disk in covered.get(tile,[]):
				if p.distance_squared_to(Vector2(disk.x,disk.y))<pow(disk.z+.65,2):site_clear=false;break
			if not site_clear:continue
			var cell:=Vector2i(floori(p.x),floori(p.y))
			if pockets.has(cell):continue
			pockets[cell]=true
			var size_factor:=rng.randf_range(.53,1.14)
			var shape:=Vector3(size_factor,size_factor*rng.randf_range(.86,1.24),size_factor)
			var tr:=Transform3D(Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled_local(shape),Vector3(p.x,h-.1,p.y))
			centres.append(tr.origin)
			var conifer:=high and (h>4.8 or p.x>0)
			var tint:=Color("305446").lerp(Color("829062"),rng.randf()) if conifer else Color("536e4b").lerp(Color("aab372"),rng.randf())
			var patch:=Vector3i(floori(p.x/28),floori(p.y/32),int(conifer))
			if not pockets.has(patch):pockets[patch]=[]
			pockets[patch].append([tr,tint])
	var pine:=_crown(true)
	var oak:=_crown(false)
	for key in pockets:
		if not key is Vector3i:continue
		var group:=MultiMesh.new()
		group.transform_format=MultiMesh.TRANSFORM_3D
		group.use_colors=true
		group.mesh=pine if key.z==1 else oak
		group.instance_count=pockets[key].size()
		for i in group.instance_count:
			group.set_instance_transform(i,pockets[key][i][0])
			group.set_instance_color(i,pockets[key][i][1])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=group
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		batches+=1

func _crown(pine:bool)->ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var layers:=[[.17,-.3],[.19,.29],[.65,.54],[.56,1.10],[.36,1.42],[.04,1.6]]
	if pine:layers=[[.13,-.38],[.15,.25],[.59,.33],[.24,1.03],[.42,1.04],[.025,2.05]]
	for n in layers.size()-1:
		for i in 7:
			for pair in [Vector2i(0,0),Vector2i(1,0),Vector2i(0,1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
				var l:int=n+pair.y
				var angle:float=TAU*(i+pair.x)/7.0+.18*l
				var d:float=layers[l][0]*(1.0+.13*cos(angle*3.0+l))
				tool.set_color(Color("544532") if l<=1 else Color("9ca683").lerp(Color.WHITE,l/5.0))
				tool.add_vertex(Vector3(d*cos(angle),layers[l][1],d*sin(angle)))
	tool.generate_normals()
	var mat:=needles if pine else leaves
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.94
	tool.set_material(mat)
	return tool.commit()

func tint(season:int)->void:
	leaves.albedo_color=[Color("e8f8ce"),Color("fff2c3"),Color("ffba79"),Color("c0c8be")][season]
	needles.albedo_color=[Color("ddf7e7"),Color("ecf1d2"),Color("ddcea5"),Color("a8bab4")][season]
