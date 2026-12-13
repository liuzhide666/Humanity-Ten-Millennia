extends SceneTree
func _initialize():
	run.call_deferred()

func run():
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	assert(g.model.snapshot.population=="1200")
	g.start_world()
	g.button_horizon.pressed.emit()
	var audit={}
	g.model.audit_ready.connect(func(v): audit.merge(v,true))
	while g.model.version<2000 or not g.idle():
		await process_frame
	g.model.request_audit()
	while audit.is_empty():
		await process_frame
	var pop=1200
	var grain=-1
	for row in g.model.quarters:
		var t=row.ledgers
		assert(int(t.pop_before)==pop and int(t.pop_after)==pop+int(t.births)-int(t.deaths))
		assert(grain==-1 or grain==int(t.grain_before_g))
		assert(int(t.grain_after_g)==int(t.grain_before_g)+int(t.produced_g)-int(t.consumed_g)-int(t.spoiled_g))
		pop=int(t.pop_after)
		grain=int(t.grain_after_g)
	print("2000 LEDGERS PASS")
	print(JSON.stringify([audit,g.model.snapshot.population,g.model.quarters.size(),g.model.events.size(),g.model.quarters.back().ledgers]))
	quit(0 if audit.hashes.H_snapshot=="862b508dbc5c7dbf1580236db902719549d81d22fa017e72ee7462fa8cdeb4bb" and g.model.snapshot.population=="2757" and g.model.events.is_empty() else 1)
