extends SceneTree
## Presses the real V0.1.5 controls over the unchanged native runner and science bridge.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, label: String) -> bool:
	print("PASS " if value else "FAIL ", label)
	if not value:
		failures += 1
	return value

func button(root_node: Node, key: String) -> Button:
	return root_node.find_child(key, true, false) as Button

func press(root_node: Node, key: String) -> bool:
	var node := button(root_node, key)
	if not check(node != null and node.is_visible_in_tree() and not node.disabled, "action available: " + key):
		return false
	node.pressed.emit()
	return true

func readable(root_node: Node, key: String, expects: String) -> bool:
	var node := root_node.find_child(key, true, false) as Label
	return node != null and node.is_visible_in_tree() and node.text.contains(expects)

func stable(lab, q: int, hash: String) -> bool:
	return lab.state.quarter == q and lab.state.hash == hash and lab.request.commands.is_empty()

func run() -> void:
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab = game.lab
	var baseline: Dictionary = game.model.snapshot.duplicate(true)
	lab.scenario.select(2)
	lab.restart()
	await process_frame
	press(lab,"OpenSeasonBoard")
	await process_frame
	var h = lab.state.hash
	var world=lab.valley.world
	check(world.has_node("RiversideGroves"),"original clumped foliage geometry")
	check(world.has_method("set_relief"),"terrain fallback")
	check(lab.has_method("show_book"),"new desk navigation")
	if press(lab,"OpenEconomy"):
		await process_frame
		var desk=lab.active_book
		var ledger = lab.state.history[-1].ledger
		var row=desk.audit(ledger,106,306)
		check(row.grain==6703460 and row.people==574,"Q306 double reconciliation")
		for missing in ["production_g","spoilage_g","net_migration","settlement","source","births","inflow_g","quarter"]:
			var damaged=ledger.duplicate(true)
			damaged.erase(missing)
			check(desk.audit(damaged,106,306).is_empty(),"unknown "+missing)
		var wrong=ledger.duplicate(true)
		wrong.closing_g+=1
		check(desk.audit(wrong,106,306).is_empty(),"one gram mismatch")
		check(desk.audit(ledger,101,306).is_empty(),"foreign")
		check(desk.audit(ledger,106,307).is_empty(),"wrong quarter")
		check(desk.csv().strip_edges().split("\n").size()==307,"all 306 observations retained")
		if check(desk.has_method("backtest"),"retrospective forecast"):
			for n in [4,8,12]:
				var estimate=desk.forecast(ledger,106,306,n)
				var native=lab.state.polities[5].forecast["h%d"%n]
				check(estimate.stock==native.projected_grain_g and estimate.deficits==native.projected_deficit_quarters,"native comparison "+str(n))
				var scored=desk.backtest(n)
				check(scored.used==306-n and scored.missing==0,"mature windows "+str(n))
				print("BACKTEST ",n," ",scored)
			var broken=ledger.duplicate(true)
			broken.erase("capacity_g")
			check(desk.forecast(broken,106,306,4).is_empty(),"missing capacity")
			check(desk.loss(25,200)==0 and desk.loss(75,200)==2,"ties to even")
			var save=desk.log_rows
			desk.log_rows=save.duplicate(true)
			desk.log_rows[100].ledger.erase("production_g")
			check(desk.backtest(4).missing==2,"missing origin and missing outcome excluded")
			desk.log_rows=save
		var old=lab.state.polities[5].council.labor_bps
		for i in 6:
			for target in [100,1200,7999,8000]:
				var parts=desk.split_labor(old,i,target)
				check(parts[i]==target and parts.min()>=100 and parts.max()<=8000 and parts.reduce(func(a,b):return a+b)==10000,"bounds %d at %d"%[i,target])
		press(lab,"ShowLabor")
		desk.sector.select(3)
		desk.amount.value=18
		desk.draw_labor()
		var predicted=desk.split_labor(old,3,1800)
		press(lab,"QueueLabor")
		check(lab.state.hash==h and lab.request.commands.is_empty(),"draft not submitted")
		await process_frame
		press(lab,"ApplyPlan")
		print("DIFF ",lab.request,lab.state.receipts,predicted,lab.state.polities[5].council.labor_bps)
		check(lab.state.quarter==307 and lab.state.polities[5].council.labor_bps.map(func(a):return int(a))==predicted,"native labor split")
		check(lab.request.commands.size()==1 and game.model.snapshot==baseline,"no formal write")
	game.queue_free()
	await create_timer(.7).timeout
	quit(int(failures>0))
