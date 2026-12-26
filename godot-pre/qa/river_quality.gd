extends SceneTree

var failures:=0
func _initialize()->void: run.call_deferred()
func check(ok:bool,what:String)->void:
	print("PASS " if ok else "FAIL ",what)
	if not ok: failures+=1

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1367,769)
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var was_visible=game.map_view.visible
	game._enter_granary()
	await process_frame
	var lab=game.lab
	var m=lab.valley
	var w=m.world
	var initial=lab.state.hash
	var science=game.model.snapshot.duplicate(true)
	check(not game.map_view.visible,"masked main map is dormant")
	check(m.has_method("quality"),"independent 3D surface controls")
	check(w.has_method("_show_houses"),"batched dwelling updates")
	if failures>0:game.drain_and_quit(1);return
	m.motion=false
	m.focus_site("106")
	m.desired_zoom=33
	m.quality(0)
	for i in 4:await process_frame
	m._update_labels()
	var reference=m.anchor_points.duplicate()
	var path="user://test-display.cfg"
	for level in [1,2,3,0]:
		if level==1:
			lab.shelves.get_node("OpenQuality").pressed.emit()
		elif level==2:
			var key:=InputEventKey.new()
			key.keycode=KEY_F6
			key.pressed=true
			root.push_input(key,true)
		else:m.quality(level)
		for i in 3: await process_frame
		m._update_labels()
		check(m.profile==level and m.view.get_parent().stretch_shrink==[1,2,3,1][level],"surface profile "+str(level))
		var drift:=0.0
		for id in reference:
			drift=maxf(drift,reference[id].distance_to(m.anchor_points[id]))
		check(reference.size()==6 and drift<4.0,"six label anchors drift %.3f px"%drift)
		check(m.object_boxes.has("106:granary"),"granary remains selectable")
		for hit in m.object_boxes.values():
			if hit.kind=="granary":
				var projected=m.world.camera.unproject_position(w.districts["106"].granary.global_position)
				check(hit.anchor.distance_to(projected*m.size/Vector2(m.view.size))<0.1,"granary picking aligned")
		check(m.save_quality(path),"persist display settings")
		m.quality((level+1)%4)
		m.restore_quality(path)
		check(m.profile==level,"restore display settings")
	var bad:=ConfigFile.new()
	bad.set_value("display","level",9)
	bad.save(path)
	m.restore_quality(path)
	check(m.profile==0,"invalid display preference ignored")
	for id in w.districts:
		var host=w.districts[id].dwellings
		var slots=w.slots[id]
		var stable=host.get_children()
		var ok:bool=stable.size()==5 and not slots.is_empty()
		for amount in [0,1,9,200,3,w.last_dwellings[id]]:
			w._show_houses(host,amount)
			for part in stable:
				ok=ok and part.multimesh.visible_instance_count==min(amount,slots.size())
		check(ok and stable==host.get_children(),"growth bounded without allocations "+id)
		if DisplayServer.get_name()=="headless":
			print("SKIP dummy renderer cannot read MultiMesh transforms ",id)
			continue
		for idx in slots.size():
			var holder:=Node3D.new()
			var house=w._house(holder,slots[idx],w.anchors[id],float(idx)*1.19,Color(w.LOCAL_THATCH[id]))
			if id=="103":house.scale=Vector3.ONE*0.89
			for i in stable.size():
				var xf=stable[i].multimesh.get_instance_transform(idx)
				ok=ok and xf.is_equal_approx(house.transform*house.get_child(i).transform)
			holder.free()
		check(ok and stable==host.get_children(),"all instance transforms "+id)
	check(lab.state.hash==initial and game.model.snapshot==science,"no simulation side effects")
	game._toggle_proto()
	await process_frame
	check(game.map_view.visible==was_visible,"main map restored")
	game.drain_and_quit(int(failures!=0))
