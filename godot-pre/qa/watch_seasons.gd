extends SceneTree

var faults := 0
func _initialize()->void:run.call_deferred()

func expect(ok:bool,key:String)->void:
	print("PASS " if ok else "FAIL ",key)
	if not ok:faults+=1

func finish(lab)->void:
	for i in 200:
		if not lab.watching:return
		await process_frame
		await create_timer(.01).timeout
	expect(false,"watch deadline")

func run()->void:
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g._enter_granary()
	await process_frame
	var lab=g.lab
	var baseline=g.model.snapshot.duplicate(true)
	lab.open_plan.pressed.emit()
	await process_frame
	var four=lab.find_child("WatchYear",true,false)
	expect(four!=null and four.is_visible_in_tree(),"observe to first event")
	if four==null:g.drain_and_quit(1);return
	lab.plans.choose("Fast")
	expect(four.disabled and not lab.plans.draft.is_empty(),"draft blocks auto advance")
	lab.watch_year()
	await process_frame
	expect(not lab.watching and lab.state.quarter==306,"stale activation rejected")
	lab.plans.submit()
	await process_frame
	expect(lab.state.quarter==307,"first actual receipt")
	four.pressed.emit()
	four.pressed.emit()
	await finish(lab)
	expect(lab.state.quarter==311,"two activations, one watch")
	var serial=lab.state.hash
	var req=lab.request.duplicate(true)
	for q in range(308,312):
		req.turns=q
		lab.run_trial(req.duplicate(true))
	expect(lab.state.hash==serial,"same four native commits")
	await process_frame
	four.pressed.emit()
	await finish(lab)
	expect(lab.state.quarter==313 and lab.state.outcome.case.climax_q==313,"halt on first phase change")
	await process_frame
	four.pressed.emit()
	await finish(lab)
	expect(lab.state.quarter==314,"recovery event stops next watch")
	await process_frame
	four.pressed.emit()
	var key=InputEventKey.new()
	key.keycode=KEY_SPACE
	key.pressed=true
	root.push_input(key)
	await finish(lab)
	expect(lab.state.quarter==314,"keyboard interrupt before first commit")
	await process_frame
	four.pressed.emit()
	lab.fold()
	await finish(lab)
	expect(lab.state.quarter==314,"hidden panel cancels")
	expect(lab.request.commands.size()==1 and g.model.snapshot==baseline,"no extra commands or main write")
	g.drain_and_quit(int(faults>0))
