extends SceneTree

var failures := 0

func check(ok, name):
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", name)

func _initialize():
	run.call_deferred()

func run():
	if OS.get_environment("HTM_ISOLATED_QA")!="1":
		quit(2)
		return
	var m = load("res://front/menu.tscn").instantiate()
	var dimensions=OS.get_environment("HTM_TEST_SIZE").split("x")
	var requested=Vector2(float(dimensions[0]),float(dimensions[1])) if dimensions.size()==2 else Vector2(1366,768)
	m.set_anchors_preset(Control.PRESET_TOP_LEFT)
	m.position=Vector2.ZERO
	m.size=requested/minf(requested.x/1440.0,requested.y/900.0)
	root.add_child(m)
	if not m.native_ready():
		quit(2)
		return
	m.actor = 4
	m.bookmark = 0
	m.autosave = false
	m.open_china()
	await process_frame
	await process_frame
	if not m.has_method("toggle_aid"):
		check(false,"missing map relief entry")
		quit(1)
		return
	m.advance(40)
	m.advance(17)
	var initial = m.bridge.v4_china_snapshot_bin()
	var count = m.journal.logbook.size()
	m.toggle_clock()
	m.aid_button.pressed.emit()
	await process_frame
	await process_frame
	var p = m.aid
	check(not m.running and p.visible and not m.drawer.visible,"planning pauses clock")
	check(p.target()==1094 and m.map._selected_id==1094,"weakest is Yanmen")
	check(p.sources.has(1087) and not p.sources.has(1094),"eligible donor")
	var fits = m.get_global_rect().grow(1).encloses(p.get_global_rect()) and not p.get_global_rect().intersects(m.map.get_global_rect())
	for button in m.layer.find_children("*","Control",true,false):
		if button.is_visible_in_tree() and (button is BaseButton or button is Label):
			if not m.get_global_rect().grow(2).encloses(button.get_global_rect()):fits=false
	var share = m.map.size.x*m.map.size.y/(m.size.x*m.size.y)
	print("AID LAYOUT ",requested," panel=",p.get_global_rect()," map=",m.map.size," share=",share)
	check(fits and share>=.55,"compact panel fits")
	var donor = p.source()
	p.cycle_source(1)
	check(p.sources.size()==1 or p.source()!=donor,"compare donors")
	p.cycle_target(1)
	check(p.target()!=1094,"cycle receiver")
	m.map.focus(1094)
	m.map.focus(1001)
	check(p.target()==1094 and m.map._selected_id==1094,"foreign pick rejected")
	m.advance(1)
	m.toggle_clock()
	check(not m.running and m.state.quarter==57,"no advance while editing")
	check(m.journal.logbook.size()==count and initial==m.bridge.v4_china_snapshot_bin(),"free inspection")
	for i in p.sources.size():
		if p.source()==1087: break
		p.cycle_source(1)
	check(m.map.labels.draft==Vector2i(1087,1094) and m.map.labels.journey==Vector2i.ZERO,"preview only")
	var cap=m.map.capacities["1094"]
	m.map.capacities["1094"]=m.map.current[1094].grain+979999
	p.refresh()
	check(p.submit.disabled and m.map.labels.draft==Vector2i.ZERO,"short by 1 gram blocks preview")
	m.map.capacities["1094"]=m.map.current[1094].grain+980000
	p.refresh()
	check(not p.submit.disabled,"exact capacity accepted")
	m.map.capacities["1094"]=cap
	var held=m.map.current[1087].grain
	m.map.current[1087].grain=12999*m.map.current[1087].pop+1000000
	p.refresh()
	check(p.submit.disabled,"reserve floor")
	m.map.current[1087].grain=held
	p.refresh()
	p.submit.pressed.emit()
	check(m.asking() and "0.98" in m.ask.dialog_text,"explicit confirmation")
	m.ask.canceled.emit()
	check(p.visible and initial==m.bridge.v4_china_snapshot_bin() and m.journal.logbook.size()==count,"cancel is free")
	var src = m.map.current[1087].grain
	var dest = m.map.current[1094].grain
	p.submit.pressed.emit()
	m.ask.confirmed.emit()
	check(not p.visible and m.map.labels.draft==Vector2i.ZERO,"preview cleared after confirmation")
	check(m.map.labels.journey==Vector2i(1087,1094) and m.state.quarter==57,"actual receipt without advance")
	check(src-m.map.current[1087].grain==1000000 and m.map.current[1094].grain-dest==980000,"both sites accounted")
	check(m.journal.logbook.size()==count+1 and m.journal.logbook.back()==[-4,1087,1094],"one native order")
	m.advance(1)
	check("缺 0.000 千克" in m.hint.text,"next season food receipt")
	var x = JSON.parse_string(m.bridge.v4_china_site(1094))
	var control = ClassDB.instantiate("HtmWorld")
	control.v4_china_open(0)
	control.v4_china_step_r3(40)
	control.v4_china_step_r3(17)
	control.v4_china_step_r3(1)
	var y = JSON.parse_string(control.v4_china_site(1094))
	print("Yanmen control=",y.farm," relief=",x.farm)
	check(y.farm.need-y.farm.eaten==45082 and x.farm.eaten==x.farm.need,"Yanmen deficit 45082g to zero")
	m.save_record()
	var saved = m.journal.restore(m.journal.PATH)
	check(not saved.is_empty() and saved.engine.v4_china_snapshot_bin()==m.bridge.v4_china_snapshot_bin(),"replay same world")
	m.toggle_aid()
	m.open_ledger()
	check(m.ledger!=null and not p.visible and m.map.labels.draft==Vector2i.ZERO,"ledger closes preview")
	m.close_ledger()
	m.toggle_aid()
	m.toggle_aid()
	check(not p.visible and not m.running,"exit stays paused")
	m.audio.shutdown()
	await create_timer(.9).timeout
	m.free()
	print("aid failures=",failures)
	quit(int(failures!=0))
