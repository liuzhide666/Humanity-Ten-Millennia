extends SceneTree
var failed := false
func _initialize() -> void:
	run.call_deferred()
func check(ok:bool,label:String) -> void:
	print("PASS " if ok else "FAIL ",label)
	failed = failed or not ok
func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	if lab.state.is_empty():
		print(lab.status.text)
		quit(1)
		return
	lab.act("link",1)
	lab.reserve.value=41
	for b in lab.find_children("*","Button",true,false):
		if b.text=="设储备率": b.pressed.emit()
	print("REAL_WIRE ",lab.request," ",lab.state.receipts," ",lab.state.outcome)
	check(lab.state.polities[0].reserve_bps==4100,"scripted UI input to payload")
	check(lab.request.commands.size()==2 and lab.request.commands[1].submitted_q==1 and lab.request.commands[1].q==2 and lab.request.commands[1].command_id!=lab.request.commands[0].command_id,"stable IDs + submitted/effective quarters")
	var a={"q":2,"command_id":15,"submitted_q":0,"action":"reserve","value":2400}
	var b={"q":2,"command_id":13,"submitted_q":0,"action":"reserve","value":4300}
	var record={"scenario":"agriculture","seed":2026120601,"player":1,"turns":1,"commands":[a,b]}
	lab.run_trial(record.duplicate(true))
	check(lab.state.receipts.size()==2 and lab.state.receipts[0].status=="Queued" and lab.state.receipts[0].id==13,"pending opaque identity")
	record.turns=2
	lab.run_trial(record.duplicate(true))
	var before=lab.state.polities
	record.commands=[b,a,b]
	lab.run_trial(record.duplicate(true))
	check(before==lab.state.polities and before[0].reserve_bps==4300,"reordered and retransmitted")
	a.command_id=13
	record.commands=[a,b]
	lab.run_trial(record.duplicate(true))
	check(lab.state.polities[0].reserve_bps==3000 and lab.state.receipts[0].status=="Rejected","simultaneous ID conflict fails closed")
	record.commands=[]
	for n in 200:
		record.commands.append({"q":n+1,"command_id":n+1,"submitted_q":n,"action":"reserve","value":4000})
	record.turns=200
	lab.run_trial(record.duplicate(true))
	check(lab.state.quarter==200 and lab.state.schedule.size()==200 and lab.state.receipts.size()==200, "200-command file transport")
	check(game.model.version==0,"no writes to main session")
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(failed))
