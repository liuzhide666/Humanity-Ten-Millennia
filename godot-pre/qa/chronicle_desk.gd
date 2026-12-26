extends SceneTree
## Native V5 replays are the oracle. No handcrafted successful histories.
var failures := 0
var original_trial := {}

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok: failures += 1

func native(scenario: String, turns: int, moves: Array) -> Dictionary:
	var commands := []
	for move in moves:
		var order := {"command_id":commands.size()+1,"submitted_q":move[0]-1,"q":move[0],"action":move[1],"value":move[2]}
		if move[1]=="respond": order.situation_id=21
		commands.append(order)
	var request := {"scenario":scenario,"turns":turns,"player":6 if scenario=="granary_crisis" else 1,"seed":2026120601,"commands":commands}
	if original_trial.is_empty(): original_trial=request.duplicate(true)
	var output := []
	var code := OS.execute(ProjectSettings.globalize_path("res://civ-proto-sim"),["hex:"+JSON.stringify(request).to_utf8_buffer().hex_encode()],output)
	var state: Variant = JSON.parse_string("".join(output))
	expect(code==0 and state is Dictionary and state.get("quarter")==turns,"native %s at Q%d"%[scenario,turns])
	return state

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func run() -> void:
	var state := native("granary_crisis",350,[[307,"road",1],[308,"link",4],[312,"ford",1],[328,"unlink",4],[340,"research",1]])
	var frozen := state.duplicate(true)
	expect(state.history[315].council.assessment.exchange_ready and not state.history[349].council.assessment.exchange_ready,"fixture distinguishes deadline from live")
	var path := "res://view/chronicle_desk.gd"
	expect(ResourceLoader.exists(path),"interactive chronicle available")
	if failures: quit(1); return
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var desk = load(path).new()
	game.add_child(desk)
	await process_frame
	expect(not desk.visible,"hidden until opened")
	desk.present(state)
	await process_frame
	expect(desk.book.pages[316].goals.ford.first==316 and desk.book.pages[350].goals.ford.first==316,"deadline remains earned through unlink")
	expect(desk.book.pages[328].notes.contains("中断") and desk.book.pages[316].notes.contains("#3"),"setback and founding command traced")
	expect(desk.book.pages[315].goals.ford.first==0 and desk.book.pages[315].goals.ford.status=="进行中","no hindsight")
	expect(desk.book.pages[350].goals.guard.status=="未达成","climax counts without response")
	desk.find_child("GoalBooks",true,false).pressed.emit()
	expect(desk.goal=="books","selectable goal")
	desk.seek(316)
	key(KEY_LEFT)
	expect(desk.selected_q==315,"keyboard quarter")
	key(KEY_END)
	expect(desk.selected_q==350,"return to present")
	key(KEY_ESCAPE)
	expect(not desk.visible and state==frozen,"close and preserve entire packet")
	var slow := native("granary_crisis",350,[[307,"respond",2]])
	desk.present(slow)
	expect(desk.book.pages[307].notes.contains("易粮意向"),"accepted response preserves intent wording")
	expect(desk.book.pages[320].goals.guard.first==320 and desk.book.pages[319].goals.guard.first==0,"timely first response")
	expect(desk.book.pages[350].goals.thrift.first==0,"waiting does not earn thrift")
	slow.receipts.clear()
	desk.present(slow)
	expect(desk.book.pages[350].goals.guard.first==0,"missing response receipt cannot grant honor")
	var work := native("agriculture",90,[[1,"ford",1],[2,"road",1],[3,"research",1],[4,"priority",3],[17,"research",2],[31,"research",3],[50,"link",2],[54,"ford",1]])
	desk.present(work)
	var end: Dictionary=desk.book.pages[90]
	expect(desk.book.pages[1].notes.contains("先审道路") and desk.book.pages[17].notes.contains("转研"),"rejection and topic change")
	expect(end.goals.thrift.first==8 and end.goals.guard.status=="不适用","thrift requires review and guard needs case")
	expect(end.goals.books.first>0 and end.goals.master.first>0 and end.goals.dual.first>0,"three studies, mastery and mixed pursuit")
	var broken := work.duplicate(true)
	broken.history[7].ledger.settlement=106
	desk.present(broken)
	expect(not desk.book.pages.has(8) and desk.book.pages[90].goals.thrift.first==0,"foreign quarter breaks continuity")
	var on_time := native("granary_crisis",350,[[307,"research",1],[308,"priority",3],[320,"research",2],[332,"research",3]])
	desk.present(on_time)
	expect(desk.book.pages[342].goals.books.first==0 and desk.book.pages[343].goals.books.first==343,"third scroll exactly on deadline")
	var late := native("granary_crisis",350,[[307,"research",1],[308,"priority",3],[320,"research",2],[333,"research",3]])
	desk.present(late)
	expect(desk.book.pages[343].learned==2 and desk.book.pages[350].learned==3 and desk.book.pages[350].goals.books.status=="未达成","late completion cannot rewrite Q343")
	expect(desk.book.pages[343].goals.books.detail.contains("Q319") and not desk.book.pages[343].goals.books.detail.contains("Q344"),"first crossing, no future stamp")
	var long_run := native("autonomy",200,[[1,"link",2],[2,"institution",500],[6,"road",1],[13,"ford",1],[24,"office",1],[26,"district",1],[28,"assembly",1],[32,"research",3],[35,"civic_charter",1],[39,"labor_knowledge",1400],[120,"unlink",2]])
	desk.present(long_run)
	var chronicle: Dictionary=desk.book.pages.duplicate(true)
	expect(chronicle.size()==200 and chronicle[50].goals.chapter.first==long_run.outcome.chapter.completed_q and chronicle[49].goals.chapter.first==0,"200 native quarters and charter checkpoint")
	expect(chronicle[120].setback and chronicle[200].goals.chapter.first==50,"charter setback retains first honor")
	desk.present(long_run)
	expect(chronicle==desk.book.pages,"repeat presentation deterministic")
	desk.present(native("autonomy",0,[]))
	expect(desk.selected_q==0 and desk.book.pages.is_empty(),"empty opening")
	for shape in [Vector2(960,640),Vector2(1440,900)]:
		var host := Control.new()
		root.add_child(host)
		host.size=shape
		desk.reparent(host,false)
		desk.present(work)
		for i in 4: await process_frame
		expect(host.get_global_rect().encloses(desk.get_global_rect()),"frame fits "+str(shape))
		for b in desk.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and not desk.get_global_rect().encloses(b.get_global_rect()):
				expect(false,"overflow "+str(b.name))
		desk.reparent(root,false)
		host.queue_free()
	desk.queue_free()
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab = game.lab
	lab.scenario.select(2)
	lab.run_trial(original_trial)
	expect(lab.state.hash==state.hash,"map contains same native history")
	lab.toggle_plans()
	await process_frame
	var original := [lab.state.duplicate(true),lab.request.duplicate(true),game.model.snapshot.duplicate(true)]
	var opener = lab.find_child("OpenHistory",true,false)
	if not opener or not opener.is_visible_in_tree():
		expect(false,"history accessible from live map")
	else:
		opener.grab_focus()
		opener.pressed.emit()
		await process_frame
		expect(lab.active_book!=null and lab.active_book.is_visible_in_tree(),"map opens real history")
		if lab.active_book:
			var modal = lab.active_book
			modal.seek(316)
			modal.find_child("TracePetition",true,false).pressed.emit()
			expect(modal.selected_q==312,"jump to initiating receipt")
			key(KEY_END)
			key(KEY_UP)
			key(KEY_TAB)
			expect(modal.is_ancestor_of(root.gui_get_focus_owner()),"Tab remains inside modal")
			key(KEY_ESCAPE)
			await process_frame
			expect(lab.active_book==null and lab.planning and root.gui_get_focus_owner()==opener,"single Escape restores exact map focus")
			expect(original==[lab.state,lab.request,game.model.snapshot],"preview and navigation leave native request and science untouched")
	game.queue_free()
	await create_timer(.2).timeout
	print("CHRONICLE_FAILURES ",failures)
	await process_frame
	quit(int(failures>0))
