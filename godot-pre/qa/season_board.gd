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
	check(lab.state.get("quarter") == 306 and lab.state.get("player") == 6, "calibrated native Q306 / S6")
	var rev: String = lab.state.hash
	if press(lab,"OpenSeasonBoard"):
		lab.open_plan.pressed.emit()
		check(button(lab,"PlanFord").disabled,"ford needs prior road")
		press(lab,"PlanSteady")
		press(lab,"PlanRoad")
		lab.focus_polity("4")
		press(lab,"ClearPlan")
		check(stable(lab,306,rev) and button(lab,"ApplyPlan").disabled,"replacing and clearing costs nothing")
		press(lab,"PlanRoad")
		await process_frame
		press(lab,"ApplyPlan")
		button(lab,"ApplyPlan").pressed.emit()
		check(lab.state.quarter==307 and lab.request.commands.size()==1,"one explicit submit, duplicate ignored")
		check(lab.state.polities[5].council.active.kind=="Road" and lab.state.receipts[-1].id==lab.request.commands[-1].command_id,"native work and receipt")
		press(lab,"PlanLink")
		lab.focus_polity("2")
		check(button(lab,"ApplyPlan").disabled,"switching neighbor clears old link")
		lab.focus_polity("4")
		press(lab,"PlanLink")
		await process_frame
		press(lab,"ApplyPlan")
		check(lab.state.quarter==308 and lab.state.polities[5].links.has(4.0),"real S4 link")
		check(game.model.snapshot==baseline,"main world unchanged")
		for i in 2:
			await process_frame
			press(lab,"WaitSeason")
		check(lab.state.polities[5].council.completed.Road==310 and not button(lab,"PlanFord").disabled,"road reviewed Q310, ford unlocked")
		press(lab,"PlanFord")
		await process_frame
		press(lab,"ApplyPlan")
		for i in 5:
			await process_frame
			press(lab,"WaitSeason")
		check(lab.state.polities[5].council.completed.get("Ford")==315 and lab.state.quarter==316,"route chapter complete")
		for b in lab.hud.get_children():
			if b.text=="原议事桌": b.pressed.emit()
		check(lab.granary_desk.visible,"back to original desk")
	game.queue_free()
	await create_timer(0.7).timeout
	quit(int(failures>0))
