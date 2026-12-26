extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.start_world()
	await process_frame
	print("MAP ",g.map_view.size," WINDOW ",root.size)
	if g.map_view.size!=root.get_visible_rect().size or g.get("detail_sheet")==null:
		quit(21)
		return
	assert(not g.detail_sheet.visible)
	g._select("103")
	assert(g.detail_sheet.visible)
	g._history()
	assert(not g.detail_sheet.visible and g.recent_panel.visible)
	g.accounts(1)
	assert(g.book.visible and not g.recent_panel.visible)
	g._advance(4)
	while not g.idle(): await process_frame
	print("PASS ",g.total_line.text)
	quit(0)
