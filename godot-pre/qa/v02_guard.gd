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
	print("BASE ",JSON.stringify([lab.request,lab.state.hash,lab.SITES]))
	press(lab,"OpenSeasonBoard")
	for site in lab.valley.sites.values(): print("SITE ",site.id," ",site.position)
	check(lab.valley.sites.size()==6,"six map anchors")
	lab.open_plan.pressed.emit()
	press(lab,"PlanRoad")
	check(lab.plans.preview.text.contains("表决后预计余"),"pre-review balance visible")
	check(lab.plans.draft.actor==6 and lab.plans.draft.target==6 and lab.plans.draft.basis==lab.state.hash,"bound to actor target and snapshot")
	var original:Dictionary=lab.plans.draft.duplicate(true)
	var revision:String=lab.state.hash
	press(lab,"ApplyPlan")
	press(lab,"WaitSeason")
	check(lab.state.quarter==307 and lab.request.commands.size()==1,"one frame only advances once across controls")
	await process_frame
	lab.confirm_plan(original,revision)
	check(lab.state.quarter==307,"stale plan rejected")
	lab.advance(1)
	check(lab.state.quarter==308,"next frame advances")
	await process_frame
	var before:Dictionary=lab.request.duplicate(true)
	lab.next_id=10000
	lab.act("respond",2)
	check(lab.request==before,"exhausted sequence cannot spill into next actor")
	check(game.model.snapshot==baseline,"main world unchanged")
	game.queue_free()
	await create_timer(.7).timeout
	quit(int(failures>0))
