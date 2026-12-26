extends SceneTree
## Activates actual controls wired to the Rust runtime. A plan is never counted as a building.
var failed := false
func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	print("PASS " if ok else "FAIL ",label)
	failed=failed or not ok
	return ok

func press(lab: Control, text: String)->bool:
	if lab.has_method("group_for"):
		var section: int = lab.SECTIONS.find(text)
		if section >= 0:
			var group: int = lab.group_for(section)
			if group != lab.group_for(lab.selected):
				(lab.workstations.get_child(group) as Button).pressed.emit()
	for b in lab.find_children("*","Button",true,false):
		if b.text==text and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			await process_frame
			return true
	return check(false,"missing action: "+text)

func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	var before=game.model.version
	if not check("docket" in lab and lab.state.get("protocol","")=="HTM-PROTO-REPLAY-V5-ISOLATED","new deliberation rules connected"):
		game.queue_free()
		await create_timer(0.6).timeout
		quit(1)
		return
	var d=lab.docket
	check(d.bar.get_child_count()==11,"daily lane plus ten systems")
	for i in range(1,11):
		await press(d,d.SECTIONS[i])
		check(d.selected==i and d.tip.text!="","section visible %d"%i)
		await process_frame
		if i==7:
			var count=0
			for option in d.actions.find_children("*","Button",true,false):
				count+=int(option.disabled)
			check(count==4,"diplomacy is not simulated")
	await press(d,"营建")
	await press(d,"渡口案 · 4 点")
	check(lab.state.receipts[-1].reason=="RequiresRoadPlan" and lab.history.text.contains("先审道路"),"missing predecessor, human-readable explanation")
	await press(d,"道路案 · 3 点")
	check(lab.state.polities[0].council.active.work==0,"pass is not completion")
	await press(lab,"推进 4 季")
	check(lab.state.polities[0].council.completed.has("Road"),"timed review completed")
	await press(d,"渡口案 · 4 点")
	await press(lab,"推进 12 季")
	await press(d,"交换")
	d.destination.select(2)
	d.percentage.value=58
	await press(d,"提交路线权重")
	check(lab.state.polities[0].route_priority_bps.get("3")==5800 and lab.state.polities[0].council.assessment.exchange_ready,"route priority and transport readiness")
	await press(d,"农事")
	d.labor.select(5)
	d.percentage.value=14
	await press(d,"重排劳作")
	check(lab.state.polities[0].council.labor_bps[5]==1400,"sector reallocation")
	await press(d,"文明")
	await press(d,"提交研究方向")
	await press(d,"知识优先")
	await press(lab,"推进 12 季")
	check(lab.state.polities[0].council.knowledge[0]>=24,"research milestone")
	await press(d,"地方")
	await press(d,"提交职责")
	await press(d,"议政")
	await press(d,"提交议事办法")
	await press(d,"居民")
	await press(d,"提交定居方针")
	var policy=lab.state.polities[0].council
	check(policy.office==1 and policy.assembly==1 and policy.settlement_policy==1,"three visible civic choices")
	await press(d,"委托")
	d.domain.select(1)
	d.tier.select(2)
	d.threshold.value=99
	await press(d,"确认分域授权")
	await press(lab,"推进 4 季")
	check(lab.state.paused and lab.resume_button.visible,"gate request confirmed, no extra tick")
	var held_quarter:int=lab.state.quarter
	var held_science:String=lab.state.science_hash
	await press(d,"人工接管")
	check(not lab.state.paused and lab.state.polities[0].mandates.is_empty(),"revocation and recovery")
	check(lab.state.quarter==held_quarter and lab.state.science_hash==held_science and lab.state.receipts[-1].status=="TakeoverApplied","docket uses the same current-quarter takeover")
	await press(lab,"推进 1 季")
	check(lab.state.quarter==held_quarter+1,"a separate time decision resumes play")
	var digest=lab.state.hash
	lab.run_trial(lab.request.duplicate(true))
	check(lab.state.hash==digest and game.model.version==before,"fresh repeat and main world unchanged")
	print("DOCKET_RESULT ", digest, " science=", lab.state.science_hash)
	game._toggle_proto()
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(failed))
