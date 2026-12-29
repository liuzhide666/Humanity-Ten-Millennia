extends SceneTree
var errors:=0
func _initialize():
	run.call_deferred()

func frames():
	for i in 4:await process_frame

func check(ok:bool,text:String):
	if not ok:
		errors+=1
		print("FAIL ",text)

func run():
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await frames()
	var welcome=game.find_child("WelcomeV2Millennia",true,false)
	if welcome!=null:welcome.pressed.emit()
	else:game._toggle_v2_desk()
	await frames()
	var ui=game.v2_desk.hud
	check(ui.is_visible_in_tree(),"desk visible")
	var snap=game.v2_desk.snap
	var initial=str(snap.digest)
	for wh in [Vector2i(1366,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size=wh
		await frames()
		print("LAYOUT ",wh," logical ",ui.size," top ",ui.top.get_rect()," foot ",ui.foot.get_rect()," watch ",ui.watch.get_rect())
		for panel in [ui.top,ui.foot,ui.watch,ui.rail]:
			check(Rect2(Vector2.ZERO,ui.size).encloses(panel.get_rect()),"outside "+str(panel.get_rect()))
		ui.inspect_action("S1-406")
		await frames()
		print("SHEET ",ui.sheet.get_rect()," content ",ui.body.size)
		check(Rect2(Vector2.ZERO,ui.size).encloses(ui.sheet.get_rect()),"sheet clipped")
		ui.cancel()
	for fn in [ui.local_overview,ui.granaries,ui.market,ui.politics,ui.civilization,ui.layers,ui.history,ui.military,ui.diplomacy]:
		fn.call()
		await frames()
		check(ui.body.size.x<=ui.sheet.size.x,"content width "+ui.mode)
		ui.cancel()
	ui.chart.reset_camera()
	for n in snap.nodes:
		var point=ui.chart._world_to_screen(n.x,n.y)
		check(ui.chart._pick_node(point)==int(n.id),"node "+str(n.id))
		ui.select_site(int(n.id))
		ui.cancel()
		if int(n.id)%16==0:await process_frame
	for i in 10:ui.chart.set_lens(i)
	ui.browse(-1)
	check(ui.filtered.size()==540,"index")
	for item in ui.actions.values():
		ui.inspect_action(item.id)
		check(ui.pending==item.id,"pending "+item.id)
		check(ui.confirm.disabled==(ui.checks[item.id]!=""),"guard "+item.id)
		ui.cancel()
		if int(item.id.right(3))%24==0:await process_frame
	check(initial==game.v2_desk.snap.digest,"preview mutated world")
	print("MAP_LAYOUT 64 nodes / 540 previews / 10 lenses / errors=",errors)
	game.drain_and_quit(int(errors>0))
