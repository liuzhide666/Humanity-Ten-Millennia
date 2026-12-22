extends SceneTree
var failed := 0
var model

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, title: String) -> bool:
	print("PASS " if value else "FAIL ", title)
	if not value: failed += 1
	return value

func run() -> void:
	var response := []
	var request := {"scenario":"granary_crisis","player":6,"seed":2026120601,"turns":306,"commands":[]}
	var code := OS.execute(ProjectSettings.globalize_path("res://civ-proto-sim" + (".exe" if OS.get_name()=="Windows" else "")),["hex:"+JSON.stringify(request).to_utf8_buffer().hex_encode()],response)
	if not check(code==0 and response.size()>0, "native V5 runner available"):
		quit(1)
		return
	var raw: Dictionary = JSON.parse_string("".join(response))
	var frozen := raw.duplicate(true)
	if not check(ResourceLoader.exists("res://view/local_store_model.gd"), "local public store can open from observed ledger"):
		quit(1)
		return
	model = load("res://view/local_store_model.gd")
	var start: Dictionary = model.open(raw)
	if not check(start.get("base",{}).get("stock")==6703460 and start.base.capacity==250000000 and start.base.site==106 and start.store==0, "own native matched opening in grams, new store empty"):
		quit(1)
		return
	for field in ["capacity_g","closing_g","reconciled","source","settlement","quarter"]:
		var bad := raw.duplicate(true)
		bad.history[-1].ledger.erase(field)
		check(model.open(bad).is_empty(), "missing "+field+" fails closed")
	for value in [-1, 0.25, true, 9007199254740992, INF, NAN, "12"]:
		var bad := raw.duplicate(true)
		bad.history[-1].ledger.capacity_g = value
		check(model.open(bad).is_empty(),"invalid capacity "+str(value))
	var neighbor := raw.duplicate(true)
	neighbor.player=1
	check(model.open(neighbor).is_empty(),"foreign ledger blocked")
	var duplicate := raw.duplicate(true)
	duplicate.polities[0].members=[106]
	check(model.open(duplicate).is_empty(),"ambiguous ownership blocked")
	var divergent:=raw.duplicate(true)
	divergent.polities[-1].grain_g+=1
	check(model.open(divergent).is_empty(), "mismatched observer totals rejected")
	for bound in [0,1,99,9007199254740991]:
		var fixture:=raw.duplicate(true)
		fixture.polities[-1].grain_g=bound
		fixture.history[-1].ledger.closing_g=bound
		fixture.history[-1].ledger.capacity_g=bound
		var case_start: Dictionary=model.open(fixture)
		var edge: Dictionary=case_start
		for i in 4:
			edge=model.step(edge,model.draft(edge,model.limit(edge),i%2))
		check(model.valid(edge) and model.replay(case_start,edge.log)==edge,"exact endpoint replay "+str(bound))
	var plan: Array = model.draft(start,100000,0)
	var first: Dictionary = model.step(start,plan)
	var reverse := plan.duplicate(true)
	reverse.reverse()
	check(first == model.step(start,reverse), "reverse submission order equivalent")
	check(first.log[0].paid==[804415,100000,0] and first.log[0].orders[1].status=="partial" and first.log[0].orders[2].status=="empty","direct consumption and insufficient releases have exact receipts")
	check(model.step(start,model.draft(start,100000,1)).log[0].paid==[804415,0,100000],"priority reallocates scarce grain")
	check(model.step(first,plan).is_empty(), "stale commands cannot be executed twice")
	for change in [{"id":2},{"basis":"old"},{"site":101},{"actor":1},{"amount":-1},{"amount":0.5},{"amount":6703461},{"amount":9223372036854775807}]:
		var forged := plan.duplicate(true)
		forged[0].merge(change,true)
		check(model.step(start,forged).is_empty(), "reject malformed order "+str(change))
	var poisoned:=start.duplicate(true)
	poisoned.free=9223372036854775807
	check(model.step(poisoned,plan).is_empty(),"poisoned amount fails before arithmetic")
	var cap := raw.duplicate(true)
	cap.history[-1].ledger.capacity_g=50000
	check(model.step(model.open(cap),model.draft(model.open(cap),50001,1)).is_empty(),"reject over capacity")
	check(model.step(model.open(cap),model.draft(model.open(cap),50000,1)).log[0].orders[0].moved==50000,"capacity inclusive")
	var skip: Dictionary = model.step(start,model.draft(start,0,0))
	check(skip.log[0].orders[0].status=="skip" and skip.store==0 and skip.loss==235961,"zero order and post-consumption floor loss")
	var routes := []
	for policy in [0,1,2]:
		var trial := start
		for i in 4:
			var amount: int = [0,model.need(trial),model.limit(trial)][policy]
			var prior := trial.duplicate(true)
			trial = model.step(trial, model.draft(trial,amount,i%2))
			var row: Dictionary = trial.log[-1]
			check(trial.free+trial.store+trial.used+trial.loss==start.base.stock and row.residual==0 and trial.free>=0 and trial.store>=0 and trial.store<=trial.base.capacity,"route %d / turn %d conserved"%[policy,i+1])
			check(row.orders[0].moved==prior.free-trial.free-row.paid[0]-row.spoiled[0] and row.orders[0].moved==trial.store-prior.store+row.paid[1]+row.paid[2]+row.spoiled[1],"paired deposit")
		check(model.replay(start,trial.log)==trial and model.step(trial,plan).is_empty(),"four-round deterministic replay, horizon locked")
		var corrupt: Array = trial.log.duplicate(true)
		corrupt[0].paid[0]+=1
		check(model.replay(start,corrupt).is_empty(),"altered ledger fails replay")
		routes.append(trial.used)
		print("ROUTE ",policy," ",JSON.stringify(trial))
	check(routes[0]!=routes[1] and routes[1]!=routes[2],"strategies materially differ")
	check(raw==frozen and start.log.is_empty(),"native state and opening immutable")
	if check(ResourceLoader.exists("res://view/local_store.gd"),"overlay available"):
		await exercise_panel(raw)
	check(raw==frozen,"UI did not write back")
	quit(int(failed>0))

func tick() -> void:
	for i in 4: await process_frame

func screenshot(key: String) -> void:
	var out:=OS.get_environment("HTM_EVIDENCE")
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	check(shot.save_png(out.path_join("store-"+key+".png"))==OK, "capture "+key)

func click(button: Button) -> void:
	var center:=button.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=center
	motion.global_position=center
	root.push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed=down
		event.position=center
		event.global_position=center
		root.push_input(event,true)
		await process_frame

func exercise_panel(raw: Dictionary) -> void:
	var parent:=Control.new()
	root.add_child(parent)
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.theme=load("res://view/appearance.gd").new().make_theme()
	var ui=load("res://view/local_store.gd").new()
	parent.add_child(ui)
	check(not ui.visible,"overlay hidden initially")
	ui.present(raw)
	await tick()
	check(ui.is_visible_in_tree() and ui.submit.is_visible_in_tree() and ui.current.log.is_empty(),"overlay opens without executing commands")
	check(ui.panel.get_global_rect().encloses(ui.submit.get_global_rect()) and ui.get_global_rect().encloses(ui.panel.get_global_rect()),"overlay bounds fit viewport")
	await screenshot("opening")
	root.notify_mouse_entered()
	await click(ui.find_child("StoreReserve",true,false))
	check(ui.draft[0].amount>model.need(ui.current),"pointer can choose early storage")
	await click(ui.west)
	check(ui.priority==1,"pointer chooses west first")
	await click(ui.submit)
	check(ui.current.log.size()==1 and ui.current.log[0].orders[1].id==3,"pointer commits one round in priority order")
	ui.submit.pressed.emit()
	ui.submit.pressed.emit()
	check(ui.current.log.size()==2,"same-frame duplicate suppressed")
	await tick()
	await screenshot("mid")
	for i in 2:
		await click(ui.submit)
		await tick()
	check(ui.current.log.size()==4 and ui.note.text.contains("四轮账目一致") and not ui.submit.visible,"finished with verified full comparison")
	await screenshot("result")
	await click(ui.again)
	check(ui.current.log.is_empty() and ui.previous.log.size()==4,"retry retains previous result")
	var tab:=InputEventKey.new()
	tab.keycode=KEY_TAB
	tab.pressed=true
	for i in 12:
		root.push_input(tab,true)
		check(ui.is_ancestor_of(root.gui_get_focus_owner()),"focus trapped inside experiment")
	var escape:=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.pressed=true
	root.push_input(escape,true)
	check(not ui.visible and ui.current.is_empty(),"escape discards isolated trial")
	ui.present({})
	check(not ui.submit.visible and ui.current.is_empty(),"unknown source cannot act")
	ui.dismiss()
	parent.queue_free()
	await tick()
