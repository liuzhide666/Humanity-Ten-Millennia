extends SceneTree
## Uses the actual council controls and an actual low-mandate check, not a manual pause.
var failed:=false

func _initialize()->void:
	run.call_deferred()

func check(v:bool,key:String)->bool:
	print("PASS " if v else "FAIL ",key)
	failed=failed or not v
	return v

func press(c:Control,title:String)->bool:
	for b in c.find_children("*","Button",true,false):
		if b.text==title and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	return check(false,"button available: "+title)

func run()->void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	var frozen=game.model.version
	lab.run_trial({"scenario":"agriculture","player":1,"seed":2026120601,"turns":12,
		"commands":[{"command_id":1,"submitted_q":0,"q":1,"action":"delegate_office","value":2,"threshold_bps":7200}]})
	await process_frame
	if check(lab.state.quarter==2 and lab.state.paused,"advance 12 stops at real trigger in quarter 2"):
		var science:String=lab.state.science_hash
		var ledger:Dictionary=lab.state.history[-1].ledger.duplicate(true)
		press(lab,"人工接管")
		check(lab.state.quarter==2 and not lab.state.paused,"manual takeover unlocks the same quarter")
		check(lab.state.science_hash==science and lab.state.history[-1].ledger==ledger,"no new science tick on takeover")
		check(lab.state.polities[0].mandates.is_empty() and lab.state.receipts[-1].status=="TakeoverApplied","delegate revoked with receipt")
		var entry:=preload("res://view/council_archive.gd").normalize(lab.request)
		check(not entry.is_empty(),"takeover is preserved in local replay")
		if check(not lab.state.paused,"manual control ready"):
			press(lab,"推进 1 季")
			check(lab.state.quarter==3 and not lab.state.paused,"player separately advances time")
	check(game.model.version==frozen,"main world never stepped")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failed))
