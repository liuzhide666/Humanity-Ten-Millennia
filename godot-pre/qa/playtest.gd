extends SceneTree

func _initialize():
	check.call_deferred()

func check():
	var g = load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	if g.get("landing") == null:
		printerr("FAIL_NO_START_OR_CONTINUOUS_CLOCK")
		quit(41)
		return
	assert(g.landing.visible)
	assert(not g.valid_seed("18446744073709551616"))
	assert(not g.valid_seed("01"))
	assert(g.valid_seed("18446744073709551615"))
	g.seed_box.text="18446744073709551616"
	g.start_world()
	assert(g.landing.visible)
	g.seed_box.text="3829"
	g.start_world()
	assert(not g.landing.visible and g.model.version==0)
	g.speed.selected=2
	g._pause()
	while g.model.version<5:
		await process_frame
	g._pause()
	while not g.idle():
		await process_frame
	var q=g.model.version
	await create_timer(0.65).timeout
	assert(q==g.model.version and q==g.model.quarters.size())
	g._advance(1)
	while not g.idle():
		await process_frame
	assert(g.model.version==q+1)
	g.ask_exit()
	assert(g.exit_dialog.visible)
	print("RIVER_PLAY_PASS ", q," ",g.model.version)
	g.drain_and_quit()
