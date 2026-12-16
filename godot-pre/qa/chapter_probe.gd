extends SceneTree
## Real button sequences in both public scripts. Only the local research horizon advances.
var failed:=false

func _initialize()->void:
	run.call_deferred()

func check(v:bool,key:String)->bool:
	print("PASS " if v else "FAIL ",key)
	failed=failed or not v
	return v

func press(c:Control,key:String)->void:
	for b in c.find_children("*","Button",true,false):
		if b.text==key and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return
	check(false,"button not available "+key)

func wait_for(lab:Control,turn:int)->void:
	while lab.state.quarter<turn:
		var delta=turn-int(lab.state.quarter)
		var q=lab.state.quarter
		press(lab,"推进 %d 季"%(12 if delta>=12 else (4 if delta>=4 else 1)))
		if q==lab.state.quarter:
			check(false,"quarter stalled")
			return

func run()->void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	var previous=game.model.version
	var d=lab.docket
	var samples=[]
	for kind in 2:
		lab.scenario.select(kind)
		press(lab,"重新开局")
		press(d,"日常")
		lab.reserve.value=20 if kind==1 else 42
		press(lab,"设储备率")
		if kind==0:
			press(d,"营建")
			press(d,"粮仓案 · 3 点")
			wait_for(lab,7)
			press(d,"水利案 · 4 点")
			wait_for(lab,15)
			press(d,"农事")
			d.percentage.value=48
			press(d,"重排劳作")
			wait_for(lab,17)
			d.actions.find_children("*","SpinBox",true,false)[0].value=62
			press(d,"设耕地目标")
			wait_for(lab,21)
			press(d,"营建")
			press(d,"住宅案 · 3 点")
			wait_for(lab,27)
			press(d,"居民")
			press(d,"选址考察 · 3 点")
			wait_for(lab,35)
			press(d,"提交迁徙方针")
			wait_for(lab,38)
			press(d,"提交定居方针")
			wait_for(lab,40)
			press(d,"营建")
			press(d,"道路案 · 3 点")
			wait_for(lab,48)
			press(d,"渡口案 · 4 点")
			wait_for(lab,58)
			press(d,"日常")
			press(lab,"提出连接")
		else:
			press(lab,"提出连接")
			press(lab,"自治 +5%")
			wait_for(lab,6)
			press(d,"营建")
			press(d,"道路案 · 3 点")
			wait_for(lab,13)
			press(d,"渡口案 · 4 点")
			wait_for(lab,24)
			press(d,"地方")
			press(d,"提交职责")
			wait_for(lab,26)
			press(d,"提交分组")
			wait_for(lab,28)
			press(d,"议政")
			press(d,"提交议事办法")
			wait_for(lab,32)
			press(d,"文明")
			d.actions.find_children("*","OptionButton",true,false)[0].select(3)
			press(d,"提交研究方向")
			wait_for(lab,35)
			press(d,"提交组织章程")
			wait_for(lab,39)
			press(d,"农事")
			d.labor.select(5)
			d.percentage.value=14
			press(d,"重排劳作")
		await process_frame
		wait_for(lab,70)
		press(d,"文明")
		check(lab.state.get("outcome",{}).get("chapter",{}).get("completed_q")!=null and lab.history.text.contains("进阶达成"),"visible civic chapter "+lab.state.scenario)
		check(lab.state.receipts.all(func(r):return r.status=="ShadowApplied"),"no synthetic or refused move")
		check(lab.state.history.size()==70 and lab.state.history.all(func(h):return h.ledger.reconciled),"all observed balances")
		var replay=lab.request.duplicate(true)
		var digest=lab.state.hash
		wait_for(lab,200)
		print("CIVIC_REPLAY ",JSON.stringify({"input":lab.request,"sha":lab.state.hash,"science":lab.state.science_hash,"outcome":lab.state.outcome}))
		samples.append(lab.state.science_hash)
		lab.run_trial(replay)
		check(lab.state.hash==digest and game.model.version==previous,"replay and no writes")
	check(samples.size()==2 and samples[0]==samples[1],"both scenarios preserve the same frozen world")
	game._toggle_proto()
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(failed))
