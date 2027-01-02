extends SceneTree
# Headless geometry and accounting check. Runs only in an isolated game copy.
var faults:=0
var checks:=0
func insist(pass_ok,where):
	checks+=1
	if not pass_ok:
		faults+=1
		if faults<8:print("FAIL ",where)
func _initialize():run.call_deferred()
func run():
	if OS.get_environment("HTM_ISOLATED_QA")!="1":
		quit(2)
		return
	var m=load("res://front/menu.tscn").instantiate()
	root.add_child(m)
	m.autosave=false
	m.actor=1
	m.bookmark=0
	m.open_china()
	await process_frame
	await process_frame
	var map=m.map
	var snapshot=m.bridge.v4_china_snapshot_bin()
	var seen={}
	map.quality(2,true)
	for n in map._nodes:
		var id=int(n.id)
		map.inspect_site(id)
		m.drawer.hide()
		var kind=map.mini.kind
		seen[kind]=int(seen.get(kind,0))+1
		insist(kind==("pass" if n.is_pass else ("ford" if n.is_river_port else "village")),str(id)+" scenery")
		insist(map.pick_node_at(map.size*.5)==id,str(id)+" centered")
		insist(map.mini.active and map.mini.subject!=null,str(id)+" model")
		var before=map.mini.subject.rotation.y
		map.spin(1)
		insist(absf(map.mini.subject.rotation.y-before)>.01,str(id)+" orbit")
		for scale in [3.3,2.4,1.0]:
			map.zoom_at(map.size*.5,scale/map._zoom)
			insist(map.pick_node_at(map.size*.5)==id,str(id)+" pick "+str(scale))
			insist(map.mini.active==(scale>3),str(id)+" lod")
		if id%8==0:await process_frame
	map.reset_view()
	for lens in 10:
		m.switch_lens(lens)
		for scenery in [false,true]:
			map.set_landscape(scenery)
			for n in map._nodes:
				insist(map.pick_node_at(map.labels.project(int(n.id)))==int(n.id),str(n.id)+" lens "+str(lens))
	insist(snapshot==m.bridge.v4_china_snapshot_bin() and m.journal.logbook.is_empty(),"presentation isolation")
	m.switch_lens(0)
	map.inspect_site(1001)
	m.confirm(1)
	m.ask.confirmed.emit()
	insist(map.mini.kind=="stores" and m.state.quarter==0,"order and mesh")
	insist(m.journal.logbook.size()==1,"one receipt")
	var control=ClassDB.instantiate("HtmWorld")
	control.v4_china_open(0)
	control.v4_river_order(1,1001,1,0)
	for i in 40:
		m.toggle_landscape()
		map.spin(1)
		m.advance(1)
		control.v4_china_step_r3(1)
		insist(m.bridge.v4_china_snapshot_bin()==control.v4_china_snapshot_bin(),"q"+str(i+1))
	insist(map.mini.kind=="stores","architecture persists")
	print("sites=",seen," checks=",checks," failures=",faults)
	m.audio.shutdown()
	await create_timer(.9).timeout
	m.free()
	quit(int(faults!=0))
