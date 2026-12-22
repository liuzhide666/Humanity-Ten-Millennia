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
	var desk := lab.find_child("GranaryDesk", true, false) as Control
	if check(desk != null and desk.is_visible_in_tree(), "granary choices visible on first load"):
		var base_hash: String = lab.state.hash
		check(readable(desk, "ObservedStock", "6.703") and readable(desk, "ObservedConsumption", "27.562")
			and readable(desk, "ProjectedDemand", "31.581"), "separate live stock, consumption, and demand")
		if press(desk, "DraftSteady"):
			check(stable(lab, 306, base_hash), "selecting a draft does not advance or add a command")
			press(desk, "DraftFast")
			check(stable(lab, 306, base_hash), "comparing a different draft does not advance")
			press(desk, "DraftDiscard")
			check(stable(lab, 306, base_hash) and button(desk, "DraftSubmit").disabled, "discarded draft cannot submit")
			press(desk, "DraftSteady")
			lab.focus_polity("1")
			check(stable(lab, 306, base_hash), "inspecting a neighbor does not advance or change scientific view")
			press(lab, "CouncilDetailMode")
			lab.docket.choose(8)
			check(lab.docket.actions.is_visible_in_tree() and lab.docket.actions.get_child_count() > 0, "detailed decisions remain available past 200 quarters")
			press(lab, "CouncilDetailMode")
			check(stable(lab, 306, base_hash), "switching view does not apply the draft")
			await process_frame
			press(desk, "DraftSubmit")
			check(lab.state.quarter == 307 and lab.request.commands.size() == 1 and int(lab.request.commands[0].value) == 2
				and int(lab.request.commands[0].q) == 307, "confirm dispatches exactly one real V5 command and one quarter")
			var receipt_verified := false
			for receipt: Dictionary in lab.state.receipts:
				if int(receipt.id) == int(lab.request.commands[0].command_id) and receipt.status == "ShadowApplied" and int(receipt.q) == 307:
					receipt_verified = true
			check(receipt_verified, "the displayed receipt belongs to the confirmed order")
			check(readable(desk, "DraftReceipt", "第 307 季") and readable(desk, "DraftReceipt", "影子执行成功")
				and button(desk, "DraftSubmit").disabled, "actual receipt is readable and cannot double-submit")
			var first_receipt_count: int = lab.request.commands.size()
			button(desk, "DraftSubmit").pressed.emit()
			check(lab.state.quarter == 307 and lab.request.commands.size() == first_receipt_count, "repeat confirmation has no effect")
			press(desk, "AdvanceSeason")
			check(lab.state.quarter == 307, "same-frame wait cannot consume a second season")
			await process_frame
			press(desk, "AdvanceSeason")
			check(lab.state.quarter == 308 and lab.request.commands.size() == 1, "separate advance can observe without a new order")
			for i in 4:
				lab.advance(12)
			var slow_science: String = lab.state.science_hash
			check(lab.state.outcome.case.first_resolved_q == 320 and lab.state.outcome.case.climax_q == null, "steady route resolves without climax")
			lab.restart()
			press(desk, "DraftFast")
			await process_frame
			press(desk, "DraftSubmit")
			for i in 4:
				lab.advance(12)
			check(lab.state.outcome.case.first_resolved_q == 314 and lab.state.outcome.case.climax_q == 313, "fast route resolves earlier with a climax")
			check(lab.state.science_hash == slow_science, "both shadow choices preserve the same frozen final science")
			check(readable(desk, "RouteComparison", "320") and readable(desk, "RouteComparison", "314"),
				"completed branch comparison shows both observed outcomes")
			lab.restart()
			press(desk, "DraftFast")
			lab.restart()
			check(stable(lab, 306, base_hash) and button(desk, "DraftSubmit").disabled, "restart invalidates even a same-seed same-quarter draft")
	check(game.model.snapshot == baseline, "main science view is unchanged")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failures > 0))

