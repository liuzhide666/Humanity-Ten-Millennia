extends Node
# Opt-in probe on the exported scene. Writes only to the isolated user folder.
var audit := {}

func run(game) -> void:
	var tree := get_tree()
	var deadline := Time.get_ticks_msec()+90000
	if game.model.version!=0 or game.model.snapshot.population!="1200":
		tree.quit(10)
		return
	var font: Font = game.look.font("body")
	if not font.has_char(0x6587) or not game.look.icon("grain") is DPITexture:
		tree.quit(11)
		return
	game._toggle_proto()
	var pending = game.lab
	if not pending.visible or pending.state.get("quarter",-1)!=0:
		game.drain_and_quit(16)
		return
	pending.act("reserve",4100)
	pending.advance(20)
	if pending.state.outcome.status!="Completed" or game.model.version!=0:
		game.drain_and_quit(17)
		return
	var agenda=pending.state.hash
	game._toggle_proto()
	for i in range(5):
		game.map_view.mode_buttons[i].pressed.emit()
		if game.map_view.mode!=i:
			tree.quit(12)
			return
	game._select("102")
	game._history()
	game._history()
	game.button_reserve.pressed.emit()
	while game.model.events.is_empty() and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	if game.model.events.is_empty() or not game.model.advance(2000):
		tree.quit(13)
		return
	while (game.model.version!=2000 or game.model.quarters.size()!=2000) and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	game.model.audit_ready.connect(func(data: Dictionary): audit.merge(data,true))
	game.model.request_audit()
	while audit.is_empty() and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	var receipts: Array = game.model.events.map(func(e: Dictionary): return e.receipt.status)
	var ok := bool(audit.get("hashes",{}).get("H_snapshot","")=="a3c47ed0e5700624eba77d28f69a536d9813f279d7c2f95092f58074a8f183f1" and audit.get("rng_history_sha256","")=="94c8d22b6e599efd2d37ac28d659d0c620169bebfe4196152cbceead5d468608" and receipts==["QUEUED","APPLIED","CANCELLED"] and game.model.quarters.size()==2000 and game.selected=="102")
	var result := {"pass":ok,"isolated_council":agenda,"audit":audit,"received":game.model.quarters.size(),"receipts":receipts,
		"platform":OS.get_name(),"runtime":Engine.get_version_info().string,"display":DisplayServer.get_name(),
		"graphics":RenderingServer.get_video_adapter_name(),"native_loaded":ClassDB.class_exists("HtmWorld"),
		"exe":OS.get_executable_path(),"is_editor":OS.has_feature("editor")}
	var f:=FileAccess.open("user://offline-smoke.json", FileAccess.WRITE)
	if f==null:
		tree.quit(14)
		return
	f.store_string(JSON.stringify(result))
	f.close()
	print(JSON.stringify(result))
	game.drain_and_quit(0 if ok else 15)
