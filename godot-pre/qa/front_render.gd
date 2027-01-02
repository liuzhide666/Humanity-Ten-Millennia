extends SceneTree
## Run in an isolated profile with an actual viewport. A dummy frame cannot pass.
var directory := OS.get_environment("HTM_FRONT_CAPTURE")
var captured := 0

func _initialize():
	run.call_deferred()

func photograph(title: String):
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	if picture == null or picture.is_empty() or picture.get_size() != Vector2i(1366, 768):
		push_error("Missing 1366x768 viewport for " + title)
		return
	var colors := {}
	for y in range(100, 650, 12):
		for x in range(130, 1230, 12):
			colors[picture.get_pixel(x, y).to_rgba32()] = true
	if colors.size() < 64 or picture.save_png(directory.path_join(title + ".png")) != OK:
		push_error("Blank or unwritable frame " + title)
		return
	captured += 1
	print("CAPTURE ", title, " sampled colors=", colors.size())

func run():
	if directory.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("HTM_ISOLATED_QA") != "1":
		quit(2)
		return
	var m = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(m)
	await photograph("01-home")
	m.settings()
	await photograph("02-settings")
	m.start_page()
	await photograph("03-start")
	m.gallery()
	await photograph("04-art")
	m.browse(1)
	await photograph("05-terrain")
	m.detail = 2
	m.browse(1)
	await photograph("06-wharf")
	m.open_china()
	await photograph("07-campaign")
	m.map.focus(m.pid)
	m.switch_lens(2)
	await process_frame
	await process_frame
	var n=m.map.by_id[m.pid]
	var pointer=InputEventMouseMotion.new()
	pointer.position=Vector2(n.u,n.v)*m.map.size
	m.map._gui_input(pointer)
	await photograph("08-grain")
	if not m.tip.visible or m.tip.report.id!=m.pid:
		push_error("Report missing from grain capture")
		quit(1)
		return
	m.map._leave()
	m.advance(4)
	m.open_ledger()
	await photograph("09-ledger")
	m.audio.shutdown()
	await create_timer(0.75).timeout
	m.free()
	await process_frame
	print("frames=", captured)
	quit(int(captured != 9))
