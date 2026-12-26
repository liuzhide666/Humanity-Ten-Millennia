extends SceneTree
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
			await process_frame
			return true
	return check(false,"button available: "+title)

func run()->void:
	var game=load("res://preview.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._toggle_proto()
	await process_frame
	var lab=game.lab
	lab.focus_polity("4")
	lab.log_mode.select(2)
	lab.render_log()
	await press(lab,"推进 1 季")
	check(lab.focus_id==4 and lab.log_mode.selected==2 and lab.council_source.text.contains("S4"),"advance preserves focused polity and selected metric")
	lab.scenario.select(2)
	await press(lab,"重新开局")
	check(lab.focus_id==6 and lab.log_mode.selected==6,"a distinct start chooses its home polity and historical evidence")
	await press(lab,"详细议事台")
	lab.approach.select(1)
	await press(lab,"回应情境")
	check(lab.state.quarter==307 and lab.approach.selected==1,"the active crisis choice matches the recorded response")
	await press(lab,"推进 1 季")
	check(lab.state.quarter==308 and lab.approach.selected==1,"no implicit reset of response choice when time advances")
	game.queue_free()
	await create_timer(0.65).timeout
	quit(int(failed))
