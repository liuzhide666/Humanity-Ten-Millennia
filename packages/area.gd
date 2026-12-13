extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var g=load("res://preview.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.start_world()
	await create_timer(4.0).timeout
	for state in ["default","detail"]:
		if state=="detail": g._select("101")
		await create_timer(0.3).timeout
		var rects=[]
		var area=0.0
		for parent in [g,g.map_view]:
			for n in parent.get_children():
				if n is Control and n.visible and n!=g.map_view and n!=g.backdrop and n!=g.map_view.label_layer and not n is SubViewportContainer:
					rects.append(str(n.get_rect()))
					area+=n.get_rect().get_area()
		for entry in g.map_view.boxes.values():
			rects.append(str(entry.rect))
			area+=entry.rect.get_area()
		print(state," ",g.map_view.size," ",rects," lower bound ",1-area/g.map_view.size.x/g.map_view.size.y)
	quit()
