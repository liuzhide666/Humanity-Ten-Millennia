extends SceneTree
## Real Compatibility renderer and physical pointer-path dispatch, not device certification.
var bad := 0

func _initialize() -> void:
	render.call_deferred()

func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok: bad += 1

func click(pos: Vector2) -> void:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = pos
		mouse.global_position = pos
		root.push_input(mouse, true)
		await process_frame

func frames(count: int) -> void:
	for i in count:
		await process_frame
	await RenderingServer.frame_post_draw

func output(prefix: String, where: String) -> void:
	var view := root.get_texture().get_image()
	check(view.save_png(where.path_join(prefix+".png")) == OK, "wrote "+prefix)

func render() -> void:
	var where := OS.get_environment("HTM_EVIDENCE")
	if where.is_empty() or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var game = load("res://preview.tscn").instantiate()
	root.add_child(game)
	await frames(3)
	root.size = Vector2i(1366, 768)
	await frames(3)
	var enter := game.find_child("WelcomeGranary", true, false) as Button
	check(enter != null and enter.is_visible_in_tree(), "welcome has a direct rehearsal entry")
	await click(enter.get_global_rect().get_center())
	var lab = game.lab
	if not lab.has_node("Valley"):
		print("FAIL no live panorama")
		quit(1)
		return
	var map = lab.get_node("Valley")
	for res in [Vector2i(1366,768),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]:
		root.size=res
		await frames(5)
		check(map.visible and map.size.is_equal_approx(root.get_visible_rect().size) and root.size==res and lab.state.quarter==306,"full world "+str(res))
		await output("world-"+str(res.x),where)
		await click(lab.open_plan.get_global_rect().get_center())
		await frames(4)
		check(lab.plans.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(lab.side.get_global_rect()) and lab.side.size.x*lab.side.size.y<map.size.x*map.size.y*0.35,"side budget")
		for b in lab.plans.find_children("*","Button",true,false):
			if b.is_visible_in_tree(): check(lab.side.get_global_rect().encloses(b.get_global_rect()),b.name)
		await output("desk-"+str(res.x),where)
		await click(lab.open_plan.get_global_rect().get_center())
	root.size=Vector2i(1366,768)
	await frames(6)
	await click(map.boxes["104"].rect.get_center())
	await frames(5)
	var card=lab.find_child("CompactSettlement",false,false)
	check(lab.focus_id==4 and card!=null and card.is_visible_in_tree() and not lab.side.visible,"select S4 without opening proposal")
	var proposal=card.find_child("OpenProposal",true,false) if card!=null else null
	if not is_instance_valid(proposal):
		game.call("drain_and_quit",1)
		return
	await click(proposal.get_global_rect().get_center())
	await frames(3)
	check(lab.plans.is_visible_in_tree(),"explicit proposal opens")
	await click(lab.plans.buttons.Link.get_global_rect().get_center())
	check(lab.state.quarter==306 and lab.plans.draft.get("value")==4,"draft only")
	await output("route",where)
	await click(lab.plans.apply.get_global_rect().get_center())
	check(lab.state.quarter==307 and lab.state.polities[5].links.has(4.0) and game.model.version==0,"confirmed one link")
	await frames(3)
	await output("receipt",where)
	game.queue_free()
	await create_timer(0.6).timeout
	quit(int(bad>0))
