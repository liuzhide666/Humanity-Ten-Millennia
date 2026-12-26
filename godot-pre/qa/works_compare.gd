extends SceneTree
## Presses the real V0.1.5 controls over the unchanged native runner and science bridge.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> bool:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failures += 1
	return value

func button(root_node: Node, key: String) -> Button:
	return root_node.find_child(key, true, false) as Button

func press(root_node: Node, key: String) -> bool:
	var node := button(root_node, key)
	if not check(node != null and node.is_visible_in_tree() and not node.disabled, "action available: " + key):
		return false
	node.pressed.emit()
	return true

func readable(root_node: Node, key: String, expects: String) -> bool:
	var node := root_node.find_child(key, true, false) as Label
	return node != null and node.is_visible_in_tree() and node.text.contains(expects)

func stable(lab, q: int, hash: String) -> bool:
	return lab.state.quarter == q and lab.state.hash == hash and lab.request.commands.is_empty()

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab = game.lab
	var baseline: Dictionary = game.model.snapshot.duplicate(true)
	lab.scenario.select(2)
	lab.restart()
	await process_frame
	var old:Dictionary=lab.state.duplicate(true)
	press(lab,"OpenSeasonBoard")
	lab.open_plan.pressed.emit()
	if press(lab,"CompareWorks"):
		var board=lab.plans
		var rows=board.schedule(old,["Road","Granary"],1)
		check(rows.size()>4 and rows[0].vote>0 and rows[0].review==0,"vote alone on first season")
		for r in rows:
			check(r.start+r.gain-r.spill-r.vote-r.review==r.balance and r.balance>=0,"balanced Q%d"%r.q)
		var dry=old.duplicate(true)
		dry.parameters.effort.per_quarter=0
		dry.polities[5].effort=0
		check(board.schedule(dry,["Road"],1).is_empty(),"no points no progress")
		check(board.schedule(old,["Road"],2).back().q<board.schedule(old,["Road"],1).back().q,"faster conditional estimate")
		press(lab,"PreferRoad")
		check(lab.state==old and lab.request.commands.is_empty(),"preview is read only")
		press(lab,"ApplyPlan")
		for i in 3:
			await process_frame
			lab.advance(1)
		check(lab.state.polities[5].council.completed.Road==rows[3].q and rows[3].balance==lab.state.polities[5].effort,"native road agrees at Q310")
		check(lab.request.commands.size()==1 and game.model.snapshot==baseline,"no auto-submit or world writes")
		for first in ["Road","Granary"]:
			lab.restart()
			await process_frame
			var order=[first,"Granary" if first=="Road" else "Road"]
			var forecast=board.schedule(lab.state,order,1)
			check(forecast.size()==8,"two projects planned")
			for row in forecast:
				await process_frame
				if row.vote>0:
					lab.act(row.kind.to_lower(),1)
				else:
					lab.advance(1)
				var home=lab.state.polities[5]
				check(lab.state.quarter==row.q and home.effort==row.balance and home.council.completed.has(row.kind)==row.done,"%s first native Q%d balance %d"%[first,row.q,row.balance])
	game.queue_free()
	await create_timer(.6).timeout
	quit(int(failures>0))
