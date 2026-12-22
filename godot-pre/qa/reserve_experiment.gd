extends SceneTree
## The experiment must use two real native worlds, not the shadow runner or an illustration.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
	return ok

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._enter_granary()
	var lab = game.lab
	if lab.planning:
		lab.back()
		await process_frame
	var start := lab.find_child("ReserveExperimentStart", true, false) as Button
	if check(start != null and start.is_visible_in_tree(), "separate optional native reserve experiment is reachable"):
		var main: Dictionary = game.model.snapshot.duplicate(true)
		var shadow: String = lab.state.hash
		start.pressed.emit()
		var panel: Control = lab.find_child("ReserveExperiment", true, false)
		var run_button := panel.find_child("ReserveExperimentRun", true, false) as Button
		var close_button := panel.find_child("ReserveExperimentClose", true, false) as Button
		check(panel.is_visible_in_tree() and not panel.running and panel.result.is_empty(), "opening explains global scope without running anything")
		run_button.pressed.emit()
		check(panel.running, "first explicit run starts")
		var first_id: int = panel.a.bridge.get_instance_id()
		run_button.pressed.emit()
		check(panel.a.bridge.get_instance_id() == first_id and panel.run_button.disabled, "duplicate press keeps the original pair")
		var stop_at := Time.get_ticks_msec() + 22000
		while panel.running and panel.samples.is_empty() and Time.get_ticks_msec() < stop_at:
			await process_frame
		check(panel.running and not panel.samples.is_empty() and panel.result.is_empty(), "partial results remain private")
		close_button.pressed.emit()
		await process_frame
		check(not panel.is_visible_in_tree() and not panel.running and panel.result.is_empty(), "close cancels isolated work without publishing a partial result")
		check(panel.a.is_empty() and panel.b.is_empty() and panel.samples.is_empty(), "cancel releases worlds and measured samples")
		run_button.pressed.emit()
		check(not panel.running, "hidden run ignored")
		start.pressed.emit()
		run_button.pressed.emit()
		var deadline := Time.get_ticks_msec()+22000
		while panel.running and Time.get_ticks_msec()<deadline:
			await process_frame
		var done: Dictionary = panel.result
		if check(not done.is_empty() and not panel.running, "native paired experiment finished in bounded time"):
			check(done.start_q == 306 and done.check_q == 311 and done.entry_a == done.entry_b
				and str(done.entry_a).length() == 64, "same full native checkpoint, plus actual expiration check")
			check(done.rows.size() == 4 and done.rows[0].q == 307 and done.rows[-1].q == 310, "exactly the actual four measured seasons")
			var expected := PackedStringArray(["QUEUED","APPLIED","CANCELLED"])
			check(PackedStringArray(done.receipts.map(func(e): return str(e.status))) == expected
				and done.receipts[-1].reason_code == "DURATION_ELAPSED", "real command receipt lifecycle and duration")
			var reconciled := true
			var policies := true
			for row: Dictionary in done.rows:
				reconciled = reconciled and row.a.residual_g == 0 and row.b.residual_g == 0
				policies = policies and row.a.enabled != row.b.enabled
			check(reconciled, "both published grain ledgers reconcile exactly")
			check(policies and done.after_a == done.after_b, "policy differs for four quarters and returns to baseline")
			print("RESERVE_EXPERIMENT ",JSON.stringify(done))
			await process_frame
			await process_frame
			print("EXP_LAYOUT ", panel.get_global_rect(), " ", panel.lines.get_global_rect())
			print(panel.hint.text)
			print(panel.lines.text)
			check(panel.hint.text.contains("Q310 到期") and panel.hint.text.contains("Q311") and panel.lines.text.contains("残差均为 0 克"), "expiry, verification and exact ledger residual visible")
			check(panel.lines.get_global_rect().end.y <= root.get_visible_rect().end.y, "results remain within viewport")
			for row: Dictionary in done.rows:
				var rendered: String = panel.lines.text.split("\n")[row.q - 306]
				var matching := rendered.begins_with("Q%d" % row.q)
				for field in ["grain_g", "consumed_g", "s6_grain_g", "s6_consumed_g"]:
					matching = matching and rendered.contains("%.3f / %.3f" % [row.a[field] / 1e6, row.b[field] / 1e6])
				check(matching, "published stock and consumption match both ledgers Q%d" % row.q)
			run_button.pressed.emit()
			check(panel.running and panel.result.is_empty() and panel.lines.text.is_empty(), "rerun clears previous publication")
			panel.until_time = 0
			await process_frame
			await process_frame
			check(not panel.running and panel.result.is_empty() and not run_button.disabled, "timeout never republishes prior data")
			run_button.pressed.emit()
			panel.hide()
			check(not panel.running and panel.a.is_empty() and panel.b.is_empty() and panel.result.is_empty(), "direct panel hide cancels both legs")
		check(game.model.snapshot == main and lab.state.hash == shadow and lab.request.commands.is_empty(),
			"both native legs leave the primary world and Q306 shadow draft untouched")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failures > 0))

