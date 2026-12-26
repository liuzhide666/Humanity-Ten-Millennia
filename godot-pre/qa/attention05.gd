extends SceneTree
## Real Compatibility renderer and physical pointer-path dispatch, not device certification.
var bad := 0
var active_view:Viewport
var graphics:=false

func _initialize() -> void:
	render.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok: bad += 1

func click(pos: Vector2) -> void:
	var move:=InputEventMouseMotion.new()
	move.position=pos
	move.global_position=pos
	active_view.push_input(move,true)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = pos
		mouse.global_position = pos
		mouse.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		active_view.push_input(mouse, true)
		await process_frame

func reach_scrolled_action(button: Button, scroll: ScrollContainer) -> bool:
	if button==null or not button.is_visible_in_tree(): return false
	if scroll==null: return false
	for i in 8:
		if scroll.get_global_rect().has_point(button.get_global_rect().get_center()): return true
		var point:=scroll.get_global_rect().get_center()
		for down in [true,false]:
			var wheel:=InputEventMouseButton.new()
			wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN if button.global_position.y>point.y else MOUSE_BUTTON_WHEEL_UP
			wheel.position=point
			wheel.global_position=point
			wheel.pressed=down
			active_view.push_input(wheel,true)
			await process_frame
		await frames(4)
	return scroll.get_global_rect().has_point(button.get_global_rect().get_center())

func frames(count: int) -> void:
	for i in count:
		await process_frame
	if graphics: await RenderingServer.frame_post_draw

func output(prefix: String, where: String) -> void:
	if not graphics: return
	var view := active_view.get_texture().get_image()
	check(view.save_png(where.path_join(prefix+".png")) == OK, "wrote "+prefix)

func render() -> void:
	var where:=OS.get_environment("HTM_EVIDENCE")
	var user_args:=OS.get_cmdline_user_args()
	var requested:=Vector2i(int(user_args[0]),int(user_args[1])) if user_args.size()>=2 else Vector2i(1366,768)
	graphics=DisplayServer.get_name()!="headless"
	if graphics and where.is_empty():
		quit(2)
		return
	if graphics:
		active_view=root
		root.size=requested
	else:
		var fixture:=SubViewport.new()
		fixture.size=requested
		fixture.gui_embed_subwindows=true
		root.add_child(fixture)
		fixture.notify_mouse_entered()
		active_view=fixture
	var game=load("res://preview.tscn").instantiate()
	active_view.add_child(game)
	await frames(6)
	var enter := game.find_child("WelcomeGranary", true, false) as Button
	if enter==null or not enter.is_visible_in_tree():
		check(false,"welcome has a direct rehearsal entry")
		game.call("drain_and_quit",1)
		return
	check(true,"welcome has a direct rehearsal entry")
	await click(enter.get_global_rect().get_center())
	var lab = game.lab
	if not lab.has_node("Valley"):
		print("FAIL no live panorama")
		game.call("drain_and_quit",1)
		return
	var map = lab.get_node("Valley")
	var alert=lab.find_child("FocusActiveCrisis",true,false)
	if alert==null:
		print("FAIL crisis missing")
		game.call("drain_and_quit",1)
		return
	await frames(6)
	var before=lab.state.hash
	var main_before:Dictionary=game.model.snapshot.duplicate(true)
	var shadow_start:Dictionary=lab.state.polities[5].council.duplicate(true)
	await output("valley",where)
	await click(alert.get_global_rect().get_center())
	await create_timer(.28).timeout
	check(lab.focus_id==6 and not lab.side.visible and lab.state.hash==before and lab.request.commands.is_empty(),"focus opens compact card without order")
	var open:=lab.find_child("OpenProposal",true,false) as Button
	if open==null or not open.is_visible_in_tree():
		game.call("drain_and_quit",1)
		return
	await output("focus",where)
	await click(open.get_global_rect().get_center())
	await frames(3)
	var accepted:String=lab.plans.figures.text
	check(accepted.contains("已观测") and accepted.contains("库存") and accepted.contains("实耗"),"matching original Q306 ledger shows observed quantities")
	for problem in ["wrong-site","stale-quarter","unreconciled","wrong-source"]:
		var malformed:Dictionary=lab.state.duplicate(true)
		var ledger:Dictionary=malformed.history[-1].ledger
		ledger.closing_g=987654321
		match problem:
			"wrong-site": ledger.settlement=104
			"stale-quarter": ledger.quarter=int(lab.state.quarter)-1
			"unreconciled": ledger.reconciled=false
			"wrong-source": ledger.source="unverified"
		lab.plans.refresh(malformed,6,lab.request.commands)
		var actual:String=lab.plans.figures.text
		check(actual.contains("未知") and not actual.contains("已观测") and not actual.contains("987"),
			"quarter board withholds the unverified home ledger: "+problem)
	lab.plans.refresh(lab.state,6,lab.request.commands)
	check(lab.plans.figures.text==accepted,"returning to the actual Q306 frame restores only its genuine ledger")
	var side_rect:Rect2=lab.side.get_global_rect()
	var scroll:ScrollContainer
	for x in lab.side.find_children("*","ScrollContainer",true,false):
		scroll=x
		break
	var confirm_button:Control=lab.plans.apply
	check(scroll!=null and not scroll.is_ancestor_of(confirm_button) and side_rect.encloses(confirm_button.get_global_rect()),
		"commit controls live in the visible fixed footer, not the clipped scroll body")
	var tab=lab.find_child("CraftTab",true,false)
	if tab==null:
		print("FAIL craft tab missing")
		game.call("drain_and_quit",1)
		return
	await click(tab.get_global_rect().get_center())
	await frames(4)
	await click(lab.plans.buttons.Pottery.get_global_rect().get_center())
	check(lab.state.hash==before and lab.plans.draft.value==2,"pottery draft")
	await output("craft",where)
	await click(lab.plans.apply.get_global_rect().get_center())
	await frames(3)
	check(lab.state.quarter==307 and lab.state.polities[5].council.knowledge[1]==1,"first pottery point")
	check(float(map.pulse)>0 and map.pulse_site=="106","actual receipt starts one mapped visual confirmation; no draft pulse")
	check(not lab.state.receipts.is_empty() and not lab.request.commands.is_empty() and lab.state.receipts.back().id==lab.request.commands.back().command_id
		and lab.state.receipts.back().status=="ShadowApplied","one original native accepted research receipt")
	var study:Button=lab.plans.buttons.Study
	check(await reach_scrolled_action(study,scroll),"native pointer/scroll path reaches the study priority at this actual viewport")
	await click(study.get_global_rect().get_center())
	check(lab.plans.draft.get("action")=="priority" and lab.plans.draft.get("value")==3,"a valid priority draft is selected before confirmation")
	await click(lab.plans.apply.get_global_rect().get_center())
	await frames(4)
	check(lab.state.quarter==308 and lab.state.polities[5].council.knowledge[1]==3 and game.model.version==0,"study priority doubles review")
	check(game.model.snapshot==main_before and lab.state.polities[5].council.priority==3 and shadow_start.priority!=3,
		"the two new confirmed actions change only the isolated governance priorities")
	check(lab.request.commands.size()==2 and int(lab.request.commands[0].q)==307 and int(lab.request.commands[1].q)==308,
		"opting into the compact card and new ledger tab does not add any extra commands")
	await output("after",where)
	map.change_zoom(-36)
	await frames(30)
	await output("near",where)
	print("CRAFTS_INTEGRATED_RESULT ",JSON.stringify({"actual_viewport":active_view.get_visible_rect().size,
		"graphical":graphics,"failed":bad,"commands":lab.request.commands,"quarter":lab.state.quarter,
		"knowledge":lab.state.polities[5].council.knowledge,"priority":lab.state.polities[5].council.priority,
		"core_unchanged":game.model.snapshot==main_before}))
	game.call("drain_and_quit",int(bad>0))
