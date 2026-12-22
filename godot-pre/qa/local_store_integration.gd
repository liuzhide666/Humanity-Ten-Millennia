extends SceneTree
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ",label)
	failed=failed or not ok
	return ok

func key(code: Key) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=pressed
		root.push_input(event,true)
		await process_frame

func run() -> void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	lab.enter(2)
	lab.toggle_plans()
	await process_frame
	var state: Dictionary=lab.state.duplicate(true)
	var core: Dictionary=game.model.snapshot.duplicate(true)
	var request: Dictionary=lab.request.duplicate(true)
	check(lab.planning and state.quarter==306 and state.player==6,"Q306 live council workspace")
	await key(KEY_C)
	if check(lab.active_book!=null and lab.active_book.is_visible_in_tree() and lab.active_book.name=="LocalStore","C opens local store in parent"):
		var overlay=lab.active_book
		overlay.find_child("StoreReserve",true,false).pressed.emit()
		overlay.submit.pressed.emit()
		await process_frame
		check(overlay.current.log.size()==1 and overlay.current.base.hash==state.hash,"native basis bound and one round settled")
		await key(KEY_G)
		check(lab.visible and lab.active_book==overlay,"G cannot close the underlying council")
		await key(KEY_ESCAPE)
		check(lab.active_book==null and lab.planning and not overlay.visible,"Esc returns to unchanged planning workspace")
		lab.find_child("OpenStore",true,false).pressed.emit()
		check(lab.active_book==overlay and overlay.current.log.is_empty(),"shelf reopens a fresh exercise")
		lab.back()
		check(lab.active_book==null and not lab.desk_shade.visible,"parent back dismisses exercise")
	check(state==lab.state and request==lab.request and core==game.model.snapshot,"no mutation of native ledger, proposal stream or main world")
	game.queue_free()
	await create_timer(0.5).timeout
	quit(int(failed))
