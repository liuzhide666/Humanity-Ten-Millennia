extends SceneTree
var errors:=0
func _initialize():run.call_deferred()
func check(ok:bool,title:String):
	print(("PASS " if ok else "FAIL ")+title)
	if not ok:errors+=1
func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_v2_desk()
	await process_frame
	var desk=game.v2_desk
	var ui=desk.hud
	check(ui.chart.cells.size()==64,"64 influence polygons")
	ui.rate=2
	ui.toggle_clock()
	ui.select_site(101)
	check(ui.running,"select during play")
	ui.market()
	check(ui.running,"inspect market in motion")
	for i in 4:ui._process(0.21)
	check(desk.snap.quarter==1 and ui.sheet.visible and ui.mode=="市货与实运","one timed tick retains market")
	ui.ledger()
	check(ui.recent.size()==1 and desk.snap.food_book.size()==64,"ledger follows tick")
	ui.projects()
	var found=false
	for b in ui.body.find_children("*","Button",true,false):
		if b.text.begins_with("榫卯"):
			b.pressed.emit()
			found=true
			break
	check(found,"joinery entry")
	if not found:
		game.drain_and_quit(1)
		return
	check(not ui.running and ui.has_draft(),"draft suspends clock")
	for i in 8:ui._process(0.25)
	check(desk.snap.quarter==1,"draft never expires silently")
	ui.confirm.pressed.emit()
	check(ui.running and desk.snap.commands==1 and ui.current_work()!=null,"command confirmed and clock resumed")
	ui.projects()
	for i in 4:ui._process(0.21)
	check(ui.current_work() is Dictionary and ui.current_work().done==1,"first paid season")
	ui.stop_clock()
	ui.step()
	check(ui.current_work()==null and desk.snap.quarter==3,"second paid season unlocks")
	ui.select_site(101)
	ui.inspect_action("S1-001")
	var t=ui.token
	ui.cancel()
	ui.commit("ToggleAutoPlay","old",t)
	check(desk.snap.commands==1,"stale confirmation ignored")
	ui.start_clock()
	ui.to_legacy()
	check(not ui.running,"legacy stops map clock")
	desk.open_map()
	ui.start_clock()
	game._toggle_v2_desk()
	check(not ui.running,"close stops map clock")
	game._toggle_v2_desk()
	desk.open_world("600001")
	ui.rate=2
	ui.cruise()
	for i in 24:ui._process(0.21)
	check(not ui.running and desk.snap.quarter<=4 and desk.snap.quarter>=1,"four-season budget or alert")
	ui.stop_clock()
	desk.open_world("600001")
	ui.browse(-1)
	ui.search_box.text="s1-04"
	ui.query="s1-04"
	ui.refilter()
	ui.tick_once()
	check(ui.query=="s1-04" and ui.filtered.size()>0,"search survives settlement")
	ui.cancel()
	ui.rate=2
	ui.toggle_clock()
	var q=desk.snap.quarter
	var timeout=Time.get_ticks_msec()+4200
	while Time.get_ticks_msec()<timeout and ui.running and desk.snap.quarter==q:await process_frame
	check(desk.snap.quarter==q+1,"engine frames advance the clock")
	ui.stop_clock()
	game.drain_and_quit(int(errors>0))
