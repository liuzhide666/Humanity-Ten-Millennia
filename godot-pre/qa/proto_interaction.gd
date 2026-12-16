extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab = game.lab
	assert(lab.visible and lab.state.quarter == 0)
	var version = game.model.version
	lab.act("reserve", 2600)
	assert(lab.state.quarter == 1 and lab.state.receipts.size() > 0)
	lab.log_mode.select(2)
	lab.focus_polity("2")
	assert(lab.history.text.contains("12 季"))
	assert(lab.focus_id == 2)
	lab.scenario.select(1)
	lab.player.select(2)
	lab.restart()
	assert(lab.state.scenario == "autonomy" and lab.state.player == 3)
	lab.act("institution", 100)
	assert(lab.state.quarter == 1)
	lab.advance(4)
	assert(lab.state.quarter > 1 or lab.state.paused)
	await process_frame
	assert(game.model.version == version)
	assert(lab.size.x <= root.get_visible_rect().size.x)
	game._toggle_proto()
	assert(not lab.visible)
	game.start_world()
	game._advance(1)
	while not game.idle():
		await process_frame
	assert(game.model.ledger_components(true).size() == 3)
	assert(game.model.ledger_components(false).size() == 2)
	game._show_metric(true)
	game.metric_tip.toggle_lock()
	assert(game.metric_tip.is_locked)
	game.metric_tip.unlock_and_hide()
	game._switch_audio()
	game._switch_audio()
	game._select("103")
	print("PROTO_INTERACTION_OK")
	game.drain_and_quit()
