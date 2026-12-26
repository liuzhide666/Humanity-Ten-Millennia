extends SceneTree
## Plays the actual frozen-source scenario using the available buttons.
var failed:=false

func _initialize()->void:
	run.call_deferred()

func check(v:bool,key:String)->bool:
	print("PASS " if v else "FAIL ",key)
	failed=failed or not v
	return v

func press(c:Control,title:String)->bool:
	await process_frame
	for b in c.find_children("*","Button",true,false):
		if b.text==title and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	return check(false,"button available: "+title)

func run()->void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	var main_tick=game.model.version
	var digs:=[]
	if check(lab.scenario.item_count==3,"calibrated third scenario can be selected"):
		for approach_index in [1,2]:
			lab.scenario.select(2)
			await press(lab,"重新开局")
			if not check(lab.state.get("quarter")==306 and lab.state.player==6 and lab.seed.value==2026120601,
				"real Q306 ingress at S6 without typing setup values"): break
			check(lab.situation.item_count==1 and lab.situation.get_selected_id()==21 and not lab.respond_button.disabled,"active historical crisis can be answered")
			lab.log_mode.select(6)
			lab.render_log()
			check(lab.history.text.contains("6.703") and lab.history.text.contains("27.562") and lab.history.text.contains("31.581"),"evidence panel compares stocks, consumption and estimate")
			await press(lab,"详细议事台")
			lab.approach.select(approach_index)
			await press(lab,"回应情境")
			check(lab.state.get("quarter")==307 and lab.state.receipts[-1].status=="ShadowApplied","actual choice received")
			for i in 4:
				await press(lab,"推进 12 季")
			var case_info=lab.state.outcome.get("case",{})
			check(lab.state.quarter==350 and case_info.get("first_resolved_q")==[320,314][approach_index-1],"observed resolution differs by approach")
			check(case_info.get("climax_q")==[null,313][approach_index-1],"phase evidence, not just a receipt")
			check(not preload("res://view/council_archive.gd").normalize(lab.request).is_empty(),"full plan and history horizon are eligible to record")
			digs.append(lab.state.science_hash)
			print("GRANARY_REPLAY ",JSON.stringify({"input":lab.request,"sha":lab.state.hash,"science":lab.state.science_hash,"outcome":lab.state.outcome}))
			if OS.get_environment("HTM_ISOLATED_QA")=="1":
				var intended:String=lab.state.hash
				await press(lab,"记下本局")
				check(lab.status.text.contains("已记录") and not lab.books.disabled,"archive verifies its actual disk record")
				lab.scenario.select(0)
				await press(lab,"重新开局")
				await press(lab,"续接记录")
				check(lab.state.hash==intended and lab.state.quarter==350 and lab.player.selected==5 and lab.scenario.selected==2,"fresh runner restores completed case from original commands")
		check(digs.size()==2 and digs[0]==digs[1],"same frozen final state")
	check(game.model.version==main_tick,"main world never stepped")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failed))
