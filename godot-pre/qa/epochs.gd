extends SceneTree
var failed:=0
func check(ok:bool,what:String):
	print("PASS " if ok else "FAIL ",what)
	if not ok:failed+=1
func _initialize():run.call_deferred()
func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._enter_granary()
	await process_frame
	var lab=game.lab
	var before=lab.state.duplicate(true)
	var main=game.model.snapshot.duplicate(true)
	var btn=lab.shelves.get_node_or_null("OpenEpoch")
	check(btn!=null,"entry in real campaign")
	if btn==null:game.drain_and_quit(1);return
	btn.pressed.emit()
	await process_frame
	var ui=lab.active_book
	var m=load("res://view/epoch_model.gd")
	var start=m.open(before)
	print("ACTOR ",before.player," SITES ",before.polities.map(func(r):return [r.id,r.members]))
	if start.is_empty():game.drain_and_quit(2);return
	check(start.actor==6 and start.q==306 and start.round==0,"S6 Q306")
	check(m.open({}).is_empty(),"unknown input")
	for p in [["field","field"],["guard","council"],["charter"],["unknown"],["pact"],["wheel"],["ration","council"]]:
		check(m.step(start,p).is_empty(),"reject "+str(p))
	var vote=m.step(start,["council"])
	check(vote.bill=="council" and vote.law=="" and m.step(vote,["field"]).law=="council","delayed legislation")
	var env=m.step(start,["envoy"])
	check(m.step(env,["pact"]).pact==3,"four active seasons including acceptance")
	ui.find_child("Plan_field",true,false).pressed.emit()
	check(ui.current==start and ui.plan==["field"],"draft immutable")
	ui.find_child("Undo",true,false).pressed.emit()
	check(ui.plan.is_empty(),"cancel")
	ui.find_child("Plan_field",true,false).pressed.emit()
	ui.find_child("Enact",true,false).pressed.emit()
	ui.find_child("Enact",true,false).pressed.emit()
	check(ui.current.round==1 and ui.current==m.step(start,["field"]),"no double commit same frame")
	var code=m.encode(ui.current)
	check(m.decode(start,code)==ui.current and m.decode(start,code+"0").is_empty(),"verified replay")
	lab.back()
	check(lab.state==before and game.model.snapshot==main,"isolated")
	game.drain_and_quit(int(failed!=0))
