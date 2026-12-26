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
	var alert=lab.find_child("FocusActiveCrisis",true,false)
	if alert==null:
		print("FAIL crisis missing")
		quit(1)
		return
	await frames(6)
	var before=lab.state.hash
	await output("valley",where)
	await click(alert.get_global_rect().get_center())
	await frames(6)
	var card=lab.find_child("CompactSettlement",false,false)
	check(lab.focus_id==6 and not lab.side.visible and card!=null and card.is_visible_in_tree() and lab.state.hash==before and lab.request.commands.is_empty(),"focus and compact detail without order")
	var proposal=card.find_child("OpenProposal",true,false) if card!=null else null
	if not is_instance_valid(proposal):
		game.call("drain_and_quit",1)
		return
	await output("focus",where)
	await click(proposal.get_global_rect().get_center())
	await frames(3)
	check(lab.side.visible and not card.visible and not alert.visible,"explicit proposal opens and alerts preserve map space")
	await click(lab.plans.buttons.Steady.get_global_rect().get_center())
	check(lab.state.hash==before,"draft frozen")
	await click(lab.plans.apply.get_global_rect().get_center())
	await frames(4)
	check(lab.state.quarter==307 and lab.request.commands.size()==1 and game.model.version==0,"one quarter")
	await click(lab.open_plan.get_global_rect().get_center())
	await frames(5)
	check(alert.visible and alert.text.contains("307"),"live alert after closing the proposal")
	await output("after",where)
	game.queue_free()
	await create_timer(0.5).timeout
	quit(int(bad>0))
