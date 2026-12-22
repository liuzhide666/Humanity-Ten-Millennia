extends SceneTree
var capture=preload("res://qa/capture_display.gd").new()
var game
var lab
var failures:=0
var full:=true
var render:=false

func _initialize()->void:run.call_deferred()

func check(b:bool,t:String)->void:
	print("PASS " if b else "FAIL ",t)
	if not b:failures+=1

func settle(count:=3)->void:
	for n in count:await process_frame
	if render: await RenderingServer.frame_post_draw

func shot(id:String)->void:
	await settle()
	if render:check(await capture.capture(id),"capture "+id)

func click(node:Control)->void:
	var pos:=node.get_global_rect().get_center()
	var mm:=InputEventMouseMotion.new()
	mm.position=pos
	mm.global_position=pos
	root.push_input(mm,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.position=pos
		ev.global_position=pos
		ev.button_index=MOUSE_BUTTON_LEFT
		ev.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
		ev.pressed=down
		root.push_input(ev,true)
		await process_frame
	await settle(2)
func run():
	root.add_child(capture)
	render=DisplayServer.get_name()!="headless"
	var sz=Vector2i(1366,768)
	if render and not capture.configure(root,sz,OS.get_environment("HTM_EVIDENCE")):quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=sz
	game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await settle(4)
	await click(game.find_child("WelcomeGranary",true,false))
	lab=game.lab
	var h=lab.state.hash
	await click(lab.shelves.get_node("OpenEpoch"))
	var w=lab.active_book
	check(w!=null,"open epoch via map")
	if not w:game.drain_and_quit(1);return
	await click(w.picks.field)
	await click(w.tabs[3])
	await click(w.picks.envoy)
	check(w.plan==["field","envoy"],"two domains selected")
	await shot("treaty")
	await click(w.commit)
	check(w.current.round==1 and w.current.trust==52,"season one")
	await click(w.picks.pact)
	await click(w.commit)
	check(w.current.pact==3,"season two")
	await click(w.tabs[2])
	await shot("autumn")
	await click(w.find_child("Book",true,false))
	await shot("annals")
	for size in [Vector2i(960,640),Vector2i(1366,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size=size
		await settle()
		w.choose(4)
		await settle()
		check(w.commit.get_global_rect().end.y<=size.y and w.sheet.position.x>=0 and w.sheet.get_global_rect().end.x<=size.x+1 and w.scroll.size.y>=64,"desk reachable "+str(size))
	await click(w.find_child("CloseEra",true,false))
	check(lab.active_book==null and lab.state.hash==h,"return to original")
	game.drain_and_quit(int(failures!=0))
