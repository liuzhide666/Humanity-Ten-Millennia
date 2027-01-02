extends SceneTree
## Run via check.sh with isolated user storage only.
var faults := 0
func expect(ok, label):
	if not ok:
		faults += 1
		print("FAIL ", label)

func _initialize():
	run.call_deferred()

func run():
	if OS.get_environment("HTM_ISOLATED_QA") != "1":
		quit(2)
		return
	var m = load("res://front/menu.tscn").instantiate()
	root.add_child(m)
	m.autosave = false
	m.actor = 1
	m.bookmark = 0
	m.open_china()
	await process_frame
	await process_frame
	m.map.inspect_site(1001)
	m.drawer.hide()
	var event = InputEventMouseMotion.new()
	event.position = m.map.size * .5
	m.map._gui_input(event)
	await create_timer(.26).timeout
	expect(m.tip.visible and m.tip.report.get("id")==1001,"point to the real site")
	expect(m.tip.report.get("cap")==32.0 and m.map.mini.kind=="ford","initial capacity")
	var stock = m.tip.report.get("tons")
	var before = m.bridge.v4_china_site(1001)
	m.confirm(1)
	m.ask.canceled.emit()
	expect(m.bridge.v4_china_site(1001)==before,"no change in site accounts")
	expect(m.map.mini.kind=="ford" and m.journal.logbook.is_empty(),"no change on cancel")
	m.confirm(1)
	m.ask.confirmed.emit()
	var now = JSON.parse_string(m.bridge.v4_china_site(1001))
	var old = JSON.parse_string(before)
	expect(now.edicts==old.edicts-1 and now.treasury==old.treasury-48,"one charge")
	print("site 1001 edicts delta=",now.edicts-old.edicts," treasury delta=",now.treasury-old.treasury," capacity delta=",now.capacity-old.capacity)
	expect(m.tip.report.get("tons")==stock and m.tip.report.get("cap")==36.0,"expansion does not create grain")
	expect(m.map.mini.kind=="stores" and m.state.quarter==0,"same-quarter change")
	for q in range(1,17):
		m.map.spin(1)
		m.advance(1)
		await process_frame
		expect(m.tip.visible and m.tip.report.get("q")==q,"quarter "+str(q))
		expect(is_equal_approx(float(m.tip.report.get("tons",-1)),m.map.current[1001].grain/1e6),"account "+str(q))
		expect(m.map.mini.kind=="stores","standing granary")
	expect(is_zero_approx(sin(m.map.mini.subject.rotation.y*.5)),"full turn")
	var saved = m.bridge.v4_china_snapshot_bin()
	m.save_record()
	m.bridge = null
	m.home()
	m.start_page()
	m.read_record()
	await process_frame
	await process_frame
	m.inspect_village()
	expect(m.pid==1001 and m.map.mini.kind=="stores" and m.map.mini.active,"restored building")
	expect(m.state.quarter==16 and m.bridge.v4_china_snapshot_bin()==saved,"same restored world")
	var count = m.journal.logbook.size()
	for cycle in 24:
		m.map.quality(0,false)
		expect(not m.map.mini.active,"baked")
		m.map.quality(2,true)
		expect(m.map.mini.active and m.map.mini.kind=="stores","live")
		m.toggle_landscape()
		await process_frame
	expect(m.bridge.v4_china_snapshot_bin()==saved and count==m.journal.logbook.size(),"no added turns")
	print("hover quarters=16 quality cycles=24 failures=",faults)
	m.audio.shutdown()
	await create_timer(.9).timeout
	m.free()
	quit(int(faults!=0))
