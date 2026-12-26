extends SceneTree

const Model:=preload("res://view/local_store_model.gd")
var errors:=0
func check(ok:bool,caption:String)->void:
	print("PASS " if ok else "FAIL ",caption)
	if not ok:errors+=1
func _initialize()->void: run.call_deferred()
func run()->void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._enter_granary()
	await process_frame
	var lab=game.lab
	var before=lab.state.duplicate(true)
	var main=game.model.snapshot.duplicate(true)
	lab.show_book("Store")
	await process_frame
	var ui=lab.active_book
	check(ui.has_method("suggest") and ui.has_method("fork_at"),"strategy preview and replay branching")
	if errors:game.drain_and_quit(1);return
	var start=ui.initial.duplicate(true)
	var distinct:=false
	var expected=ui.advice[0].rows.duplicate(true)
	ui.suggest(0)
	for i in 4:
		if i>0:ui.find_child("StoreSelf",true,false).pressed.emit()
		ui.commit()
		await process_frame
	check(ui.current.log==expected,"follow the first advice with explicit confirmations")
	ui.restart()
	await process_frame
	for round_id in 4:
		var original=ui.current.duplicate(true)
		var plans=ui.advice
		var totals:=[]
		for goal in 2:
			ui.find_child(["StoreLeast","StoreFair"][goal],true,false).pressed.emit()
			check(ui.current==original and ui.draft==plans[goal].draft,"advice changes draft only")
			var end=Model.replay(start,plans[goal].rows)
			check(not end.is_empty() and Model.valid(end) and end.log.size()==4,"forecast fully replays")
			var gaps:=[0,0,0]
			for entry in end.log:
				for k in 3:gaps[k]+=entry.asked[k]-entry.paid[k]
			check(gaps==plans[goal].gaps,"gaps from raw ledger")
			totals.append([gaps[0]+gaps[1]+gaps[2],gaps.max()])
		print("FORECAST ",round_id+1," ",totals)
		check(totals[0][0]<=totals[1][0] and totals[1][1]<=totals[0][1],"objectives ordered")
		distinct=distinct or totals[0]!=totals[1]
		ui.commit()
		await process_frame
	check(distinct,"at least one real tradeoff")
	var prior=ui.current.duplicate(true)
	check(not ui.fork_at(-1) and not ui.fork_at(4) and ui.current==prior,"invalid fork does nothing")
	ui.find_child("StoreFork2",true,false).pressed.emit()
	check(ui.current==Model.replay(start,prior.log.slice(0,2)) and ui.previous==prior,"two verified rounds restored")
	await process_frame
	ui.preset(0)
	for i in 2:
		ui.commit()
		await process_frame
	check(ui.current.log.size()==4 and ui.current!=prior and ui.previous==prior and Model.replay(start,ui.current.log)==ui.current,"branch and original can both replay")
	ui.current.log[3].paid[0]+=1
	check(not ui.fork_at(1),"tampered branch blocked even if earlier prefix intact")
	ui.dismiss()
	check(lab.state==before and game.model.snapshot==main and ui.advice.is_empty(),"experiment and preview discarded")
	game.drain_and_quit(int(errors!=0))
