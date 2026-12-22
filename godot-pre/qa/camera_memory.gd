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
	var m=lab.valley
	var hash_before=lab.state.hash
	var file="user://test-camera.cfg"
	check(m.has_method("bookmark"),"camera memory installed")
	if m.has_method("bookmark"):
		for n in range(1,4):
			m.desired_pan=Vector2(n*4,-3*n)
			m.desired_zoom=40+n
			check(m.bookmark(n,true,file),"write slot %d"%n)
		for n in range(1,4):
			m.reset_camera()
			check(m.bookmark(n,false,file) and m.desired_pan==Vector2(n*4,-3*n) and m.desired_zoom==40+n,"restore slot %d"%n)
		var k=InputEventKey.new()
		k.keycode=KEY_F2
		k.pressed=true
		k.ctrl_pressed=true
		game._unhandled_key_input(k)
		m.reset_camera()
		k.ctrl_pressed=false
		game._unhandled_key_input(k)
		check(m.desired_zoom==43,"Ctrl+F2 then F2")
		m.reset_camera()
		m.motion=false
		m._process(.04)
		var camera=m.world.camera
		var point=Vector3(13,1.5,9)
		var cursor=camera.unproject_position(point)
		for step in 5:
			var ev=InputEventMouseButton.new()
			ev.button_index=MOUSE_BUTTON_WHEEL_UP
			ev.pressed=true
			ev.position=cursor
			m._gui_input(ev)
			m._process(.04)
			var drift=cursor.distance_to(camera.unproject_position(point))
			check(drift<=3,"zoom drift px "+str(drift))
		var saved_zoom=m.desired_zoom
		var cfg=ConfigFile.new()
		cfg.set_value("camera","1",Vector3(999,0,0))
		cfg.save(file)
		check(not m.bookmark(1,false,file) and m.desired_zoom==saved_zoom,"invalid data rejected")
		for i in 30:
			m.world.steer(Vector2.ZERO,72.9 if i%2 else 73.1)
			check(m.world.water_near,"stable water LOD")
		m.world.steer(Vector2.ZERO,78)
		check(not m.world.water_near,"far water")
		m.world.steer(Vector2.ZERO,69)
		check(m.world.water_near,"close water")
		check(lab.state.hash==hash_before and lab.state.quarter==306 and game.model.snapshot==baseline,"camera isolated")
	game.queue_free()
	await create_timer(.7).timeout
	quit(int(failures>0))
