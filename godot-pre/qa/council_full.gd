extends SceneTree
## This probe drives buttons and checks the visible council. Use a fresh user data directory.
var failed := false
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok
	return ok

func press(lab: Control, label: String) -> bool:
	for item in lab.find_children("*","Button",true,false):
		if item.text == label and item.is_visible_in_tree() and not item.disabled:
			item.pressed.emit()
			await process_frame
			return true
	check(false,"button unavailable "+label)
	return false

func run():
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab = game.lab
	if not check(lab.visible and lab.log_mode.item_count >= 7 and lab.has_method("council_report"),"governance reports and council loaded"):
		game.queue_free()
		await create_timer(0.55).timeout
		quit(1)
		return
	var before=game.model.version
	for i in 2:
		lab.player.select(i)
		lab.scenario.select(i)
		lab.restart()
		await process_frame
		if not check(lab.state.get("quarter",-1)==0 and lab.state.player==i+1,"fresh scenario %d"%i):
			quit(1)
			return
		lab.destination.select(i)
		await press(lab,"提出连接")
		check(lab.state.receipts[-1].status=="Rejected" and lab.history.text.contains("不能连接自身"),"specific refusal")
		if i==0:
			lab.reserve.value=41
			await press(lab,"设储备率")
		else:
			lab.destination.select(0)
			await press(lab,"提出连接")
			await press(lab,"自治 +5%")
		for n in 2:
			await press(lab,"推进 12 季")
		await process_frame
		check(lab.state.outcome.status=="Completed","shadow agenda completed")
		check(lab.state.history[-1].ledger.reconciled,"ledger reconciled")
		check(lab.state.history.size()==int(lab.state.quarter),"no missing history")
		lab.focus_polity(str(5-i))
		lab.log_mode.select(4)
		lab.render_log()
		check(lab.history.text.contains("风险") and lab.history.text.contains("代价"),"AI alternatives visible")
		lab.log_mode.select(3)
		lab.render_log()
		check(lab.history.text.contains("期末") and lab.history.text.contains("损耗"),"measured balance visible")
		lab.log_mode.select(2)
		lab.render_log()
		check(lab.history.text.contains("12 季"),"forecast checked")
		lab.log_mode.select(6)
		lab.render_log()
		check(lab.history.text.contains("冷却"),"situations visible")
		lab.automation.select(2)
		await press(lab,"切换授权")
		await press(lab,"人工接管")
		check(lab.state.polities[i].automation=="Manual","takeover")
		check(game.model.version==before,"main science held")
		for step in 16:
			await press(lab,"推进 12 季")
			if lab.state.quarter==200: break
		check(lab.state.quarter==200 and lab.state.history.size()==200,"full 200 quarters")
		var digest=lab.state.hash
		lab.run_trial(lab.request.duplicate(true))
		check(lab.state.hash==digest,"second independent simulation")
		print("SCENARIO_RESULT ",lab.state.scenario," ",lab.state.hash," science=",lab.state.science_hash)
	game._toggle_proto()
	check(not lab.visible and game.model.version==before,"no leakage to frozen play")
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(failed))

