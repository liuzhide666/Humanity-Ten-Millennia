extends Node
# Two distinct launches on an isolated data directory. No user saves are touched by default.
var audit := {}

func run(game, mode: String) -> void:
	var tree := get_tree()
	var deadline := Time.get_ticks_msec() + 85000
	var drawer = game.get("drawer")
	if drawer == null:
		printerr("NO_DESKTOP_STORAGE_CONTROL")
		tree.quit(30)
		return
	if mode == "write":
		game.button_reserve.pressed.emit()
		while game.model.events.is_empty() and Time.get_ticks_msec()<deadline:
			await tree.process_frame
		if not game.model.advance(2):
			tree.quit(31)
			return
		while (game.model.version!=2 or game.model.quarters.size()!=2) and Time.get_ticks_msec()<deadline:
			await tree.process_frame
	game.store_button.pressed.emit()
	while drawer.busy and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	if not drawer.visible or drawer.busy:
		tree.quit(32)
		return
	if mode == "write":
		if drawer.save_buttons[0].disabled or not drawer.load_buttons[0].disabled:
			tree.quit(33)
			return
		drawer.save_buttons[0].pressed.emit()
	else:
		if drawer.load_buttons[0].disabled or not drawer.save_buttons[0].disabled:
			tree.quit(34)
			return
		drawer.load_buttons[0].pressed.emit()
		if drawer.confirm_slot!=1:
			tree.quit(35)
			return
		drawer.load_buttons[0].pressed.emit()
	while drawer.busy and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	if mode == "corrupt":
		var protected: bool = drawer.result.get("kind")=="ERROR" and game.model.version==0 and game.model.advance(1)
		while protected and game.model.version!=1 and Time.get_ticks_msec()<deadline:
			await tree.process_frame
		print("DESK_QA ",JSON.stringify({"mode":mode,"pass":protected and game.model.version==1,"result":drawer.result}))
		tree.quit(0 if protected and game.model.version==1 else 36)
		return
	if game.model.version!=2 or drawer.active!=1 or drawer.generation!="1":
		printerr(JSON.stringify(drawer.result))
		tree.quit(37)
		return
	while (game.model.quarters.size()!=2 or game.model.events.size()!=2) and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	game.model.audit_ready.connect(func(data: Dictionary): audit.merge(data,true))
	game.model.request_audit()
	while audit.is_empty() and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	var first: Dictionary=audit.duplicate(true)
	var ok: bool=first.get("hashes",{}).get("H_snapshot","?")==drawer.result.get("hash","") and game.model.command_id==1 and game.model.events.size()==2
	if mode=="read" and ok:
		audit.clear()
		game.button_horizon.pressed.emit()
		while (game.model.version!=2000 or game.model.quarters.size()!=2000) and Time.get_ticks_msec()<deadline:
			await tree.process_frame
		game.model.request_audit()
		while audit.is_empty() and Time.get_ticks_msec()<deadline:
			await tree.process_frame
		ok=game.model.events.size()==3 and game.model.quarters.size()==2000 and audit.get("hashes",{}).get("H_snapshot","")=="a3c47ed0e5700624eba77d28f69a536d9813f279d7c2f95092f58074a8f183f1" and audit.get("rng_history_sha256","")=="94c8d22b6e599efd2d37ac28d659d0c620169bebfe4196152cbceead5d468608"
	print("DESK_QA ",JSON.stringify({"mode":mode,"pass":ok,"result":drawer.result,"initial":first,"final":audit,"received":game.model.quarters.size(),"events":game.model.events.size(),"platform":OS.get_name(),"is_editor":OS.has_feature("editor")}))
	tree.quit(0 if ok else 38)
