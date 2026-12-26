extends SceneTree
## Test registered model instances and terrain reservations after real scene startup.
var failed:=false
func check(value:bool,text:String)->bool:
	print("PASS " if value else "FAIL ",text)
	failed=failed or not value
	return value
func _initialize()->void:
	run.call_deferred()
func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start_world()
	await process_frame
	var land=game.map_view.world
	var props=land.valley_props
	var before=game.model.version
	var observed:Dictionary={}
	var groups=0
	for child in props.find_children("*","MultiMeshInstance3D",true,false):
		if not child.has_meta("prop"):continue
		groups+=1
		var id=child.get_meta("prop")
		observed[id]=observed.get(id,0)+child.multimesh.instance_count
	print("MODEL_GROUPS ",groups," INSTANCES ",JSON.stringify(observed)," ANCHORS ",land.anchors)
	if not check(groups>=18 and observed.get("reed_clump",0)>5,"real instanced hierarchy"):
		game.queue_free()
		await create_timer(0.55).timeout
		quit(1)
		return
	var representations=0
	for item in observed.values():representations+=item
	check(representations>2*groups,"fewer groups than individual proxy draws")
	check(observed.size()==19,"all nineteen asset types have an instanced representation")
	check(props.landmarks.size()==6,"six distinct landmark groups")
	check(land.anchor_failures.is_empty(),"all six sites reserve utilities on dry land")
	var overlaps:=0
	for i in land.occupied.size():
		var a:Vector3=land.occupied[i]
		for j in i:
			var b:Vector3=land.occupied[j]
			if Vector2(a.x,a.y).distance_to(Vector2(b.x,b.y))<a.z+b.z-0.001:
				overlaps+=1
	check(overlaps==0,"no registered disk overlaps")
	var wet=0
	for mark in props.placement_log:
		var point:Vector3=mark.pos
		if mark.type=="wooden_bridge":continue
		if point.y < -0.79 or absf(point.y-land.height(point.x,point.z))>0.16:wet+=1
	check(wet==0,"all non-bridge origins supported and dry")
	print("LAND_GEOMETRY ",JSON.stringify({"reservations":land.occupied.size(),"overlaps":overlaps,"floating_or_wet":wet,"landmarks":props.landmarks,"utilities_missing":land.anchor_failures}))
	for pair in [[75,0],[70,0],[69,1],[37,1],[35,2],[40,2],[41,1],[75,0]]:
		props.apply_lod_for_zoom(pair[0])
		check(props.current_tier==pair[1],"hysteresis "+str(pair[0]))
	land.motion=false
	var early=land.wind_time
	land.transition(3.0)
	check(land.wind_time==early,"reduced motion keeps visual time still")
	land.motion=true
	land.transition(0.125)
	check(land.wind_time>early and before==game.model.version,"appearance cannot advance a quarter")
	game.queue_free()
	await create_timer(0.55).timeout
	quit(int(failed))
