extends SceneTree
var has_failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	has_failed = has_failed or not ok
	return ok

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	var lab = game.lab
	var docket = lab.docket
	var desks: Node = docket.find_child("CouncilWorkstations", true, false)
	if check(desks != null and desks.get_child_count() == 4, "four workstations replace the single crowded row"):
		var q: int = lab.state.quarter
		var sha: String = lab.state.hash
		var roads := desks.get_child(1) as Button
		roads.pressed.emit()
		await process_frame
		check(lab.state.quarter == q and lab.state.hash == sha and docket.selected == 1, "opening building desk does not consume a quarter")
		var labels: PackedStringArray = []
		for node in docket.bar.get_children():
			if node.visible:
				labels.append(node.text)
		check(labels == PackedStringArray(["营建", "交换"]), "building desk only shows construction and exchange")
		var action: Button
		for node in docket.actions.find_children("*","Button",true,false):
			if node.is_visible_in_tree() and node.text.begins_with("道路案"):
				action = node
		if check(action != null, "real road order is reachable without browsing every system"):
			action.pressed.emit()
			check(lab.state.quarter == q + 1 and lab.state.polities[0].council.active.kind == "Road"
				and lab.state.receipts[-1].status == "ShadowApplied", "building desk dispatches the real blueprint and receipt")
		(docket.bar.get_child(5) as Button).pressed.emit()
		(desks.get_child(3) as Button).pressed.emit()
		roads.pressed.emit()
		check(docket.selected == 5 and lab.state.quarter == q + 1, "return to building desk retains exchange selection without stepping")
		check(game.model.version == 0, "workstations never advance the primary world")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(has_failed))

