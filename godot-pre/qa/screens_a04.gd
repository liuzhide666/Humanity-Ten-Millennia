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

func coverage(id:String,threshold:float)->void:
	var viewport:=lab.valley.get_global_rect() as Rect2
	var masks:Array[Rect2]=[]
	for n in lab.find_children("*","Control",true,false):
		if n==lab.valley or not n.is_visible_in_tree() or n is SubViewportContainer:continue
		if n is Label and n.text.is_empty():continue
		if not (n is BaseButton or n is PanelContainer or n is Label or n is ColorRect or n is Panel or n.mouse_filter==Control.MOUSE_FILTER_STOP):continue
		var rect:Rect2=n.get_global_rect()
		if n is PanelContainer:rect=rect.grow(4)
		var p=n.get_parent()
		while p is Control:
			if p.clip_contents:rect=rect.intersection(p.get_global_rect())
			p=p.get_parent()
		rect=rect.intersection(viewport)
		if rect.has_area():masks.append(rect)
	var xs:Array[float]=[]
	for r in masks:
		xs.append(r.position.x)
		xs.append(r.end.x)
	xs.sort()
	var area:=0.0
	masks.sort_custom(func(a,b):return a.position.y<b.position.y)
	for i in range(1,xs.size()):
		if xs[i]==xs[i-1]:continue
		var top:=viewport.position.y
		for r in masks:
			if r.position.x>xs[i-1] or r.end.x<xs[i]:continue
			area+=maxf(0,r.end.y-maxf(top,r.position.y))*(xs[i]-xs[i-1])
			top=maxf(top,r.end.y)
	var ratio:=1.0-area/viewport.get_area()
	print("AREA ",id," ",viewport," ",ratio)
	check(ratio>=threshold,id+" map ratio >= "+str(threshold))

func run()->void:
	root.add_child(capture)
	var args:=OS.get_cmdline_user_args()
	var sz:=Vector2i(int(args[0]),int(args[1]))
	full=args.size()<3
	render=DisplayServer.get_name()!="headless"
	if render:
		if not capture.configure(root,sz,OS.get_environment("HTM_EVIDENCE")):quit(2);return
	else:
		root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
		root.size=sz
	game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await settle(5)
	if full:await shot("welcome")
	await click(game.find_child("WelcomeGranary",true,false))
	lab=game.lab
	if not lab.planning: game.drain_and_quit(1);return
	var first=lab.state.hash
	var main=game.model.snapshot.duplicate(true)
	var start=lab.state.science_hash
	print("REFERENCE ",first," ",start)
	check(root.size==sz,"real size "+str(sz))
	coverage("map",.90)
	await shot("river")
	for i in 6:
		lab.inspect_site(str(101+i))
		await settle()
		check(lab.compact_card.visible,"site "+str(i+1))
		coverage("site"+str(i+1),.80)
	if full:await shot("selected")
	lab.fold()
	await click(lab.open_plan)
	coverage("board",.65)
	check(lab.side.get_global_rect().encloses(lab.plans.apply.get_global_rect()),"apply reachable")
	await shot("proposal")
	lab.fold()
	for pair in [["Economy","accounts"],["Store","granary"],["History","annals"]]:
		await click(lab.find_child("Open"+pair[0],true,false))
		check(lab.active_book!=null,pair[0]+" via pointer")
		if lab.active_book==null:continue
		check(root.get_visible_rect().encloses(lab.active_book.get_global_rect()),"fits "+pair[0])
		if full or pair[0]=="Economy":await shot(pair[1])
		if pair[0]=="Economy" and full:
			for key in ["PopulationFlow","CompareSites","ShowLabor","Outlook"]:
				await click(lab.active_book.find_child(key,true,false))
				if key=="ShowLabor":
					lab.active_book.sector.select(3)
					lab.active_book.amount.value=18
				await shot(key)
		lab.back()
		await settle()
	check(lab.active_book==null and lab.state.hash==first and game.model.snapshot==main,"navigation read-only")
	if full:
		lab.valley.motion=false
		lab.valley.focus_site("101")
		lab.valley.desired_zoom=33
		await settle(6)
		await shot("bend")
		lab.valley.focus_site("106")
		await settle(6)
		await shot("highland")
		lab.valley.set_mode(5)
		await shot("routes")
	lab.advance(1)
	print("AFTER ",lab.state.hash," ",lab.state.science_hash)
	check(lab.state.quarter==307 and game.model.snapshot==main,"one isolated season")
	game.drain_and_quit(int(failures>0))
