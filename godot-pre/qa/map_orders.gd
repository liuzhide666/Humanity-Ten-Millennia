extends SceneTree
var failures := 0

func expect(ok:bool, label:String):
	print(("PASS " if ok else "FAIL ")+label)
	if not ok: failures+=1

func _initialize():
	run.call_deferred()

func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_v2_desk()
	await process_frame
	var desk=game.v2_desk
	var ui=desk.get_node_or_null("MapOrders")
	expect(ui!=null and ui.visible,"map-first HUD")
	if ui==null:
		game.drain_and_quit(1)
		return
	var before=str(desk.snap.digest)
	for i in range(6):
		ui.get_node("Rail/G%d"%i).pressed.emit()
		expect(ui.filtered.size()==90,"domain pair %d"%i)
	ui.local_site(101)
	ui.inspect_action("S1-001")
	ui.cancel()
	expect(before==desk.snap.digest and desk.snap.quarter==0,"cancel is inert")
	ui.inspect_action("S1-406")
	expect(ui.peer==0 and ui.confirm.disabled,"no implicit foreign recipient")
	ui.select_site(125)
	expect(ui.peer==3 and ui.site==101,"foreign pin preserves origin")
	ui.inspect_action("S1-406")
	var old=ui.balance()
	ui.confirm.pressed.emit()
	expect(desk.snap.commands==1 and desk.snap.quarter==0 and ui.balance()["信任"]>old["信任"],"gift reaches third polity")
	ui.inspect_action("S1-406")
	expect(ui.confirm.disabled,"cooldown reflected")
	ui.cancel()
	ui.inspect_action("S1-001")
	var gram=int(ui.node_data().grain_g)
	ui.confirm.pressed.emit()
	expect(int(ui.node_data().grain_g)==gram+4000000 and desk.snap.commands==2,"harvest applied once")
	ui.step()
	expect(desk.snap.quarter==1 and desk.snap.grain_err_g==0,"one quarter")
	var zero=JSON.parse_string(desk.bridge.call("v2_causal_step",0))
	expect(zero.has("error"),"zero step rejected")
	ui.to_legacy()
	expect(desk.tabs.is_visible_in_tree(),"legacy layout")
	desk.open_map()
	expect(ui.visible and desk.snap.quarter==1,"return without restarting")
	game.drain_and_quit(int(failures>0))
